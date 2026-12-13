const test = require("node:test");
const assert = require("node:assert/strict");
const crypto = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const root = path.join(__dirname, "..", "solutions", "CandidateConsole", "WebResources", "os_", "bso");
const source = fs.readFileSync(path.join(root, "candidate-console.js"), "utf8");
const html = fs.readFileSync(path.join(root, "candidate-console.html"), "utf8");
const code = source.slice(source.indexOf("  function updateBookingContextControls()"),
  source.indexOf("  function showCandidateCreateForm()"));
const candidateId = "11111111-1111-4111-8111-111111111111";
const scheduleId = "22222222-2222-4222-8222-222222222222";

function harness({ manage = false, foreign = false, denyTA = false,
  changeSelectionDuringRead = false } = {}) {
  const elements = new Map();
  const reads = [];
  const notices = [];
  const node = () => ({
    value: "", children: [], options: [], open: false,
    append(...children) { this.children.push(...children); },
    replaceChildren(...children) { this.children = children; this.value = ""; },
    showModal() { this.open = true; }
  });
  const $ = (id) => {
    if (!elements.has(id)) elements.set(id, node());
    return elements.get(id);
  };
  const candidate = { id: candidateId, number: "T-100", name: "Synthetic", email: "test@example.invalid",
    ta: "ta-id", status: manage ? 2 : 1, statecode: 0 };
  const schedules = manage ? [{ id: scheduleId, candidate: foreign ? scheduleId : candidateId,
    status: 1, start: "start", end: "end", location: "room-id" }] : [];
  const context = vm.createContext({
    $, document: { createElement: node }, selectedCandidate: candidate, busy: false,
    workspaceReady: true, referencesReady: true, referenceMode: "NORMAL",
    environmentPolicy: { syntheticDataOnly: false }, isCandidateCoreEnabled: () => true,
    TABLES: {
      candidate: { id: "id", number: "number", name: "name", email: "email", assignedTa: "ta", status: "status" },
      interview: { logicalName: "interviews", id: "id", candidate: "candidate", location: "location",
        start: "start", end: "end", status: "status", round: "round", round1: 1, result: "result" }
    },
    STATUS: { waitingManualScheduling: 1, round1Scheduled: 2 },
    SCHEDULE_STATUS: { proposed: 0 },
    normalizeGuid: (id) => { if (!id) throw new Error("Missing ID"); return id; },
    retrieveCandidateRecord: async (id, query) => {
      reads.push([id, query]);
      if (changeSelectionDuringRead) context.selectedCandidate = { ...candidate, id: "33333333-3333-4333-8333-333333333333" };
      return candidate;
    },
    retrieveAll: async (table, query) => { reads.push([table, decodeURIComponent(query)]); return schedules; },
    relatedCandidateFilter: (_, id, tail) => `candidate eq ${id} and ${tail}`,
    isCandidateAllowedByDataMode: () => true, isKnownScheduleState: () => true,
    isActiveSchedule: (s) => s.status === 1, isPendingInterviewResult: () => true,
    getActiveReference: async () => { if (denyTA) throw new Error("Denied"); },
    getLookupName: async (table) => table === "os_sr_ta" ? "Assigned TA label" : "Existing Room label",
    scheduleStatusLabel: () => "Scheduled", formatDate: (date) => date,
    addOption: (select, value) => { if (!select.children.length) select.value = value; select.append(value); },
    showNotice: (message) => notices.push(message), hideNotice() {}, logSafeFailure() {},
    setBusy: (busy) => { context.busy = busy; }
  });
  vm.runInContext(code, context);
  return { $, reads, notices, context };
}

test("booking opens against exact authorized Candidate and applies Online/Offline requirements without enabling a write", async () => {
  const { $, reads, context } = harness();
  await context.showBookingContext();
  assert.equal($("booking-context").open, true);
  assert.deepEqual($("booking-operation").children, ["create"]);
  const shown = $("booking-context-details").children.map((term) => term.children[1].textContent);
  for (const value of [candidateId, "T-100", "Synthetic", "test@example.invalid", "Assigned TA label"]) {
    assert.ok(shown.includes(value));
  }
  assert.equal(reads[0][0], candidateId);
  assert.match(reads[1][1], new RegExp(`candidate eq ${candidateId} and round eq 1 and statecode eq 0`));
  $("booking-interview-type").value = "offline";
  context.updateBookingContextControls();
  assert.equal($("booking-room").required, true);
  assert.equal($("booking-room-field").hidden, false);
  $("booking-room").value = "room-id";
  $("booking-interview-type").value = "online";
  context.updateBookingContextControls();
  assert.equal($("booking-room-field").hidden, true);
  assert.equal($("booking-room").value, "");
  assert.match(html, /id="booking-check"[^>]+ disabled>/);
  assert.match(html, /id="booking-confirm"[^>]+ disabled>/);
});

test("existing schedule identifies Reschedule/Cancel context and denies foreign or inaccessible records", async () => {
  const { $, context } = harness({ manage: true });
  await context.showBookingContext();
  assert.deepEqual($("booking-operation").children, ["reschedule", "cancel"]);
  assert.ok($("booking-context-details").children.some((term) => term.children[1].textContent === scheduleId));
  $("booking-operation").value = "cancel";
  context.updateBookingContextControls();
  assert.equal($("booking-reason").required, true);
  assert.equal($("booking-check").hidden, true);
  for (const options of [{ manage: true, foreign: true }, { denyTA: true }]) {
    const denied = harness(options);
    await denied.context.showBookingContext();
    assert.equal(denied.$("booking-context").open, false);
    assert.match(denied.notices[0], /could not be verified/);
  }
});

test("stale Candidate selection cannot open booking context and confirmation stays disabled", async () => {
  const stale = harness({ changeSelectionDuringRead: true });
  await stale.context.showBookingContext();
  assert.equal(stale.$("booking-context").open, false);
  assert.match(stale.notices[0], /could not be verified/);
  assert.match(html, /id="booking-confirm"[^>]+ disabled>/);
});

function schedulingPageHarness({ enabled = true, scenario = "valid" } = {}) {
  const calls = [], notices = [], refreshes = [], failures = [], reads = [], store = new Map();
  const candidate = { id: scenario === "zero-id" ? "00000000-0000-0000-0000-000000000000" : candidateId,
    status: 1, statecode: 0 };
  const context = vm.createContext({
    SCHEDULING_CUSTOM_PAGE_ENABLED: enabled, busy: false, workspaceReady: true,
    referencesReady: true, referenceMode: "NORMAL",
    environmentPolicy: { syntheticDataOnly: false }, selectedCandidate: candidate,
    TABLES: {
      candidate: { logicalName: "os_sr_cand", id: "id", status: "status" },
      interview: { logicalName: "os_sr_intv", id: "id", candidate: "candidate",
        status: "status", round: "round", round1: 1 }
    },
    STATUS: { waitingManualScheduling: 1 }, SCHEDULE_STATUS: { proposed: 0 },
    normalizeGuid: (id) => {
      if (typeof id !== "string" || !/^[0-9a-f-]{36}$/.test(id)) throw new Error("INVALID_GUID");
      return id;
    },
    isCandidateCoreEnabled: () => true, isCandidateAllowedByDataMode: () => true,
    isKnownScheduleState: (row) => row.status >= 0 && row.status <= 3,
    isActiveSchedule: (row) => row.status === 1,
    relatedCandidateFilter: (_, id, tail) => `candidate eq ${id} and ${tail}`,
    retrieveCandidateRecord: async () => {
      reads.push("candidate");
      if (scenario === "denied") throw new Error("ACCESS_DENIED");
      if (scenario === "selection-changed") context.selectedCandidate = { ...candidate };
      if (scenario === "policy-changed") context.referenceMode = "CONFIGURED";
      return { ...candidate, id: scenario === "wrong-candidate" ? scheduleId : candidateId,
        status: scenario === "stale-status" ? 2 : 1 };
    },
    retrieveAll: async () => {
      reads.push("schedules");
      if (scenario === "active") return [{ candidate: candidateId, status: 1 }];
      if (scenario === "proposed") return [{ candidate: candidateId, status: 0 }];
      if (scenario === "unknown") return [{ candidate: candidateId, status: 4 }];
      if (scenario === "foreign") return [{ candidate: scheduleId, status: 2 }];
      return [];
    },
    xrm: () => ({ Navigation: { navigateTo: async (...args) => { calls.push(args); } } }),
    window: { sessionStorage: {
      getItem: (key) => (store.has(key) ? store.get(key) : null),
      setItem: (key, value) => { store.set(key, value); },
      removeItem: (key) => { store.delete(key); }
    } },
    $: (id) => ({ value: id === "candidate-search" ? " Nguyen " : "active" }),
    SCHEDULING_RETURN_STATE_KEY: "return-key", SCHEDULING_RETURN_STATE_TTL_MS: 30 * 60 * 1000,
    Date, JSON, Boolean, Error, Promise,
    refreshCoreCandidate: async (id) => { refreshes.push(id); },
    hideNotice() {}, showNotice: (...args) => notices.push(args),
    logSafeFailure: (...args) => failures.push(args),
    setBusy: (value) => { context.busy = value; }
  });
  const start = source.indexOf("  async function openSchedulingCustomPage()");
  const end = source.indexOf("  function showSchedulingPanel(", start);
  assert.ok(start >= 0 && end > start);
  vm.runInContext(source.slice(start, end), context);
  return { context, calls, notices, refreshes, failures, reads, store };
}

test("disabled Custom Page handoff cannot navigate; enabled handoff opens the Full Page for the revalidated Candidate only", async () => {
  const disabled = schedulingPageHarness({ enabled: false });
  await disabled.context.openSchedulingCustomPage();
  assert.equal(disabled.calls.length, 0);
  const ui = schedulingPageHarness();
  await ui.context.openSchedulingCustomPage();
  assert.equal(ui.calls.length, 1);
  assert.deepEqual(JSON.parse(JSON.stringify(ui.calls[0][0])), {
    pageType: "custom", name: "os_atsugground1availability_4d2f7",
    entityName: "os_sr_cand", recordId: candidateId
  });
  assert.deepEqual(JSON.parse(JSON.stringify(ui.calls[0][1])), { target: 1 });
  assert.deepEqual(ui.refreshes, []);
  assert.equal(ui.context.busy, false);
  assert.equal(ui.notices.length, 0);
  const saved = JSON.parse(ui.store.get("return-key"));
  assert.equal(saved.candidateId, candidateId);
  assert.equal(saved.search, "Nguyen");
  assert.equal(saved.status, "active");
  assert.match(source, /\{ target: 1 \}\);/);
  assert.doesNotMatch(source, /target: 2|position: 1, width/);
});

test("Full Page return state is single-use, expiring, validated and never stores a write payload", () => {
  const ui = schedulingPageHarness();
  const fresh = { candidateId, search: "a", status: "", savedAt: Date.now() };
  ui.store.set("return-key", JSON.stringify(fresh));
  assert.equal(ui.context.takeSchedulingReturnState().candidateId, candidateId);
  assert.equal(ui.store.has("return-key"), false);
  assert.equal(ui.context.takeSchedulingReturnState(), null);
  for (const bad of [{ ...fresh, savedAt: Date.now() - 31 * 60 * 1000 }, { ...fresh, candidateId: "x" },
    { ...fresh, status: 1 }]) {
    ui.store.set("return-key", JSON.stringify(bad));
    assert.equal(ui.context.takeSchedulingReturnState(), null);
  }
  ui.store.set("return-key", "{not json");
  assert.equal(ui.context.takeSchedulingReturnState(), null);
  assert.match(source, /await loadWorkspace\(\);\s+await restoreSchedulingReturnState\(\);/);
});

test("Custom Page handoff rejects inaccessible, stale or conflicting Candidate context", async () => {
  for (const scenario of ["denied", "selection-changed", "policy-changed", "wrong-candidate",
    "stale-status", "active", "proposed", "unknown", "foreign", "zero-id"]) {
    const ui = schedulingPageHarness({ scenario });
    await ui.context.openSchedulingCustomPage();
    assert.equal(ui.calls.length, 0, scenario);
    assert.equal(ui.refreshes.length, 0, scenario);
    assert.equal(ui.failures.length, 1, scenario);
    assert.equal(ui.notices.length, 1, scenario);
    assert.equal(ui.context.busy, false, scenario);
    if (scenario === "zero-id") assert.equal(ui.reads.length, 0);
  }
});

test("Custom Page handoff is enabled only by the approved Free/Busy release manifest", () => {
  const handoff = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "docs",
    "CANDIDATE_CONSOLE_CUSTOM_PAGE_HANDOFF_LOCAL_MANIFEST.json"), "utf8"));
  assert.equal(handoff.deploymentEligible, false);
  assert.equal(handoff.customPageHandoffEnabled, false);
  const released = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "docs",
    "CANDIDATE_CONSOLE_FREEBUSY_CUSTOM_PAGE_RELEASE_MANIFEST.json"), "utf8"));
  assert.equal(released.customPageHandoffEnabled, true);
  assert.equal(released.schedulingBindings.manualActionEnabled, false);
  const releasedJs = released.resources.find((resource) => resource.name.endsWith("candidate-console.js"));
  assert.equal(releasedJs.sha256, "eb21af546b7630ff8b3cebd49d8b439b3b87a3808701a54ce1d94069c7f38fe9");
  // The Full Page navigation source diverges from the published release, so it is pinned in a separate
  // local-only manifest and the historical release manifest stays unchanged.
  const manifest = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "docs",
    "CANDIDATE_CONSOLE_SCHEDULING_ASSISTANT_V2_LOCAL_MANIFEST.json"), "utf8"));
  assert.equal(manifest.status, "LOCAL_ONLY_NOT_DEPLOYED");
  assert.equal(manifest.deploymentEligible, false);
  assert.equal(manifest.navigation.target, 1);
  assert.equal(manifest.schedulingBindings.manualActionEnabled, false);
  assert.equal(manifest.resources.find((r) => r.name.endsWith("candidate-console.js")).previousSha256,
    releasedJs.sha256);
  assert.match(source, /const SCHEDULING_CUSTOM_PAGE_ENABLED = true;/);
  for (const resource of manifest.resources) {
    const bytes = fs.readFileSync(path.join(root, path.basename(resource.name)));
    assert.equal(crypto.createHash("sha256").update(bytes).digest("hex"), resource.sha256);
  }
  const js = manifest.resources.find((resource) => resource.name.endsWith("candidate-console.js"));
  assert.ok(html.includes(`candidate-console.js?v=${js.sha256.slice(0, 12)}`));
  // The click Event must not be passed as the scheduling mode, or the Custom Page route never opens.
  assert.match(source, /\$\("schedule-round1-button"\)\.addEventListener\("click", \(\) => showSchedulingPanel\("new"\)\);/);
});
