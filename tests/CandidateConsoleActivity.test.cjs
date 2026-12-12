const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");
const vm = require("node:vm");

const source = fs.readFileSync(path.join(__dirname, "..", "solutions", "CandidateConsole",
  "WebResources", "os_", "bso", "candidate-console.js"), "utf8");

function extract(startText, endText = "\n  }") {
  const start = source.indexOf(startText);
  const end = source.indexOf(endText, start) + endText.length;
  assert.ok(start >= 0 && end > start, startText);
  return source.slice(start, end);
}

class Element {
  constructor(tag = "div") {
    this.tagName = tag.toUpperCase();
    this.children = [];
    this.dataset = {};
    this.style = {};
    this.listeners = {};
    this.isConnected = true;
    this.className = "";
    this.classList = { add: (value) => { this.className += ` ${value}`; } };
  }
  set textContent(value) { this._text = String(value); this.children = []; }
  get textContent() { return this._text || this.children.map((child) => child.textContent).join(""); }
  get lastElementChild() { return this.children.at(-1); }
  get nextSibling() { return null; }
  appendChild(child) { child.parentNode = this; this.children.push(child); return child; }
  append(...children) { children.forEach((child) => this.appendChild(child)); }
  replaceChildren(...children) { this._text = ""; this.children = []; this.append(...children); }
  insertBefore(child) { return this.appendChild(child); }
  setAttribute(name, value) { this[name] = value; }
  removeAttribute(name) { delete this[name]; }
  addEventListener(type, fn) { this.listeners[type] = fn; }
  focus() { this.focused = true; }
  scrollIntoView() {}
}

function harness() {
  const elements = new Map();
  const $ = (id) => {
    if (!elements.has(id)) elements.set(id, new Element());
    return elements.get(id);
  };
  $("call-form").reset = () => { $("call-outcome").value = ""; $("call-notes").value = ""; };
  $("candidate-details").parentNode = new Element("section");
  const context = {
    $, document: { createElement: (tag) => new Element(tag), querySelectorAll: () => [] },
    schedulingPanel: $("scheduling-panel"), schedulingControl: $,
    activitySection: null, activityGeneration: 0, selectedCandidate: null,
    candidateDetailTargetId: null, callDraftCandidateId: null, detailDraftChanged: false,
    window: { confirm: () => true },
    currentRows: [], candidateListInitialized: false, busy: false, normalScheduleOwner: null,
    selectedSchedule: null, proposedSchedule: null,
    scheduleRows: [], referenceMode: "NORMAL", environmentPolicy: { allowed: true, syntheticDataOnly: false },
    callRetryBlockedCandidates: new Set(),
    hideNotice() {}, showNotice() {}, logSafeFailure() {}, invalidateRound1Availability() {},
    setBusy(value) { this.busy = value; },
    isCandidateAllowedByDataMode: () => true, isCandidateCoreEnabled: () => true,
    canRecordCall: (status) => status === 100010000, showCallPanel() {},
    getLookupName: async () => "", retrieveAll: async () => [],
    scheduleRetryBlockedCandidates: new Set(), resultRetryBlockedCandidates: new Set(),
    candidateCreateRetryBlocked: false,
    isPendingInterviewResult: () => true, relatedCandidateFilter: () => "synthetic",
  };
  context.retrieveCandidateRecord = async (id) => {
    const candidate = context.currentRows.find((row) => row.os_sr_candid === id);
    if (!candidate) throw new Error("synthetic candidate unavailable");
    return candidate;
  };
  vm.createContext(context);
  vm.runInContext([
    ...["STATUS_LABELS", "OUTCOME_LABELS", "STATUS", "INTERVIEW_RESULT_LABELS",
      "INTERVIEW_RESULT", "SCHEDULE_STATUS_LABELS", "SCHEDULE_STATUS", "TABLES"]
      .map((name) => extract(`  const ${name} = {`, "\n  };")),
    'TABLES.candidate.id = "os_sr_candid"; TABLES.call.id = "os_sr_callid";',
    ...["formatDate", "formatted", "choiceLabel", "appendCell", "createLoadingSkeleton", "candidateStatusBadge",
      "finishCandidateListLoading", "setCandidateListLoading", "setCandidateListMessage", "setHistoryMessage",
      "setDetailLoading", "finishDetailLoading", "setActivityMessage", "renderCandidateRows",
      "addDetailItem", "addDetailLink", "activityContainer", "renderActivityTimeline",
      "isActiveSchedule", "isKnownScheduleState",
      "scheduleStatusLabel", "updateCandidateScheduleActions", "clearCandidateDetail", "renderRecruitmentProgress"]
      .map((name) => extract(`  function ${name}(`)),
    ...["renderCandidateDetails", "renderCallHistory", "renderStatusHistory", "renderSchedulingDetails",
      "openCandidate"].map((name) => extract(`  async function ${name}(`))
  ].join("\n"), context);
  return { context, $ };
}

function deferred() {
  let resolve, reject;
  const promise = new Promise((ok, fail) => { resolve = ok; reject = fail; });
  return { promise, resolve, reject };
}

test("candidate badges show text and explicit semantic classes, including unknown values", async () => {
  const { context: c, $ } = harness();
  const statuses = [100010000, 100010001, 100010002, 100010003, 100010004, 100010005, 999];
  const suffixes = ["need-call", "answered", "waiting", "scheduled", "offer", "failed", "unknown"];
  statuses.forEach((status, index) => {
    const badge = c.candidateStatusBadge({ os_sr_cand_stat: status }, "os_sr_cand_stat");
    assert.equal(badge.className, `status-badge status-badge--${suffixes[index]}`);
    assert.ok(badge.textContent);
  });
  const candidate = { os_sr_candid: "synthetic", os_sr_cand_stat: 100010004 };
  c.renderCandidateRows([candidate]);
  assert.equal($("candidate-rows").children[0].children[7].children[0].textContent, "Offer Extended");
  await c.renderCandidateDetails(candidate);
  assert.equal($("candidate-details").children[4].children[1].children[0].className,
    "status-badge status-badge--offer");
});

test("row keyboard shortcuts do not intercept nested action buttons", () => {
  const { context: c, $ } = harness();
  const candidate = { os_sr_candid: "synthetic", os_sr_cand_stat: 100010000 };
  const opened = [];
  c.openCandidate = (id) => opened.push(id);
  c.renderCandidateRows([candidate]);
  const row = $("candidate-rows").children[0];
  const button = row.children.at(-1).children[1];
  let prevented = false;
  row.listeners.keydown({ key: " ", target: button, preventDefault() { prevented = true; } });
  row.listeners.keydown({ key: "Enter", target: button, preventDefault() { prevented = true; } });
  assert.equal(prevented, false);
  assert.equal(opened.length, 0);
  row.listeners.keydown({ key: "Enter", target: row, preventDefault() { prevented = true; } });
  assert.equal(prevented, true);
  assert.deepEqual(opened, ["synthetic"]);
});

test("opening a list row uses fresh Candidate state for action gates", async () => {
  const { context: c, $ } = harness();
  c.currentRows = [{ os_sr_candid: "first", os_sr_cand_stat: 100010000 }];
  c.retrieveCandidateRecord = async () => ({ os_sr_candid: "first", os_sr_cand_stat: 100010002 });
  assert.equal(await c.openCandidate("first"), true);
  assert.equal(c.selectedCandidate.os_sr_cand_stat, 100010002);
  assert.equal($("call-entry-panel").hidden, true);
  assert.equal($("schedule-round1-button").hidden, false);
});

test("timeline uses only persisted valid timestamps, sorts instants and renders text safely", () => {
  const { context: c } = harness();
  c.renderActivityTimeline([
    { os_sr_call_ctat: "2026-01-01T10:00:00+07:00", os_sr_call_out: 100010001 },
    { os_sr_call_ctat: "invalid", os_sr_call_out: 100010000 }
  ], [{ os_sr_csh_chg: "2026-01-01T04:00:00Z", os_sr_csh_prevstat: 100010000,
    os_sr_csh_newstat: 100010001 }], [{
    createdon: "2026-01-01T02:00:00Z", os_sr_intv_chg: "2026-01-01T05:00:00Z",
    os_sr_intv_stat: 100000002, os_sr_intv_res: 100000001,
    os_sr_intv_recat: "2026-01-01T06:00:00Z",
    "os_sr_intv_res@OData.Community.Display.V1.FormattedValue": "<script>literal</script>"
  }, { os_sr_intv_strt: "2026-01-02T00:00:00Z" }]);
  const items = c.activityContainer().children[0].children;
  assert.equal(items.length, 5);
  assert.deepEqual(items.map((item) => item.children[1].dateTime), [
    "2026-01-01T06:00:00Z", "2026-01-01T05:00:00Z", "2026-01-01T04:00:00Z",
    "2026-01-01T10:00:00+07:00", "2026-01-01T02:00:00Z"
  ]);
  assert.equal(items[0].children[0].textContent, "Round 1 result: <script>literal</script>");
  assert.equal(items[0].children[0].children.length, 0);
  assert.match(items[3].className, /activity-timeline__item--call/);
  c.renderActivityTimeline([], [], []);
  assert.equal(c.activityContainer().textContent, "No dated activity available.");
});

test("existing history reads feed timeline without extra queries and preserve tables", async () => {
  const { context: c, $ } = harness();
  const reads = [];
  c.retrieveAll = async (table, query) => {
    reads.push([table, query]);
    if (table === "os_sr_call") return [{ os_sr_call_ctat: "2026-01-01T01:00:00Z", os_sr_call_out: 100010001 }];
    if (table === "os_sr_csh") return [{ os_sr_csh_chg: "2026-01-01T02:00:00Z", os_sr_csh_newstat: 100010001 }];
    return [{ createdon: "2026-01-01T03:00:00Z", os_sr_intv_stat: 100000001 }];
  };
  c.currentRows = [{ os_sr_candid: "synthetic", os_sr_cand_stat: 100010000 }];
  assert.equal(await c.openCandidate("synthetic"), true);
  assert.deepEqual(reads.map(([table]) => table).sort(), ["os_sr_call", "os_sr_csh", "os_sr_intv"]);
  assert.equal($("call-history-rows").children.length, 1);
  assert.equal($("status-history-rows").children.length, 1);
  assert.equal($("schedule-history-rows").children.length, 1);
  assert.equal(c.activityContainer().children[0].children.length, 3);
});

test("late candidate reads cannot replace the newer timeline; failures remain explicit", async () => {
  const { context: c } = harness();
  let release;
  c.currentRows = [
    { os_sr_candid: "first", os_sr_cand_stat: 100010000 },
    { os_sr_candid: "second", os_sr_cand_stat: 100010000 }
  ];
  c.renderCandidateDetails = async () => {};
  c.renderCallHistory = (id) => id === "first"
    ? new Promise((resolve) => { release = resolve; })
    : Promise.resolve([{ os_sr_call_ctat: "2026-01-01T00:00:00Z", os_sr_call_out: 100010001 }]);
  c.renderStatusHistory = async () => [];
  c.renderSchedulingDetails = async () => [];
  const first = c.openCandidate("first");
  await new Promise(setImmediate);
  assert.equal(await c.openCandidate("second"), true);
  release([{ os_sr_call_ctat: "2026-01-03T00:00:00Z", os_sr_call_out: 100010000 }]);
  assert.equal(await first, false);
  assert.match(c.activityContainer().textContent, /No Answer/);
  c.renderCallHistory = async () => { throw new Error("synthetic failure"); };
  assert.equal(await c.openCandidate("second"), false);
  assert.equal(c.activityContainer().textContent, "Activity could not be loaded.");
});

test("late Candidate lookup cannot replace a newer completed selection", async () => {
  const { context: c, $ } = harness();
  const pending = deferred();
  c.currentRows = [{ os_sr_candid: "second", os_sr_cand_nm: "Second", os_sr_cand_stat: 100010000 }];
  c.retrieveCandidateRecord = (id) => id === "first" ? pending.promise : Promise.resolve(c.currentRows[0]);
  const first = c.openCandidate("first");
  assert.equal(await c.openCandidate("second"), true);
  pending.resolve({ os_sr_candid: "first", os_sr_cand_nm: "First", os_sr_cand_stat: 100010000 });
  assert.equal(await first, false);
  assert.equal(c.selectedCandidate.os_sr_candid, "second");
  assert.equal($("detail-heading").textContent, "Second");
});

test("late history and schedule reads cannot replace the current candidate's tables or gates", async () => {
  const { context: c, $ } = harness();
  let release;
  c.currentRows = [
    { os_sr_candid: "first", os_sr_cand_stat: 100010000 },
    { os_sr_candid: "second", os_sr_cand_stat: 100010000 }
  ];
  c.relatedCandidateFilter = (_, id) => id;
  c.retrieveAll = (table, query) => {
    if (query.includes("first")) return new Promise((resolve) => {
      if (table === "os_sr_intv") release = resolve;
      else resolve([]);
    });
    return Promise.resolve([]);
  };
  const first = c.openCandidate("first");
  await new Promise(setImmediate);
  assert.equal(await c.openCandidate("second"), true);
  release([{ createdon: "2026-01-03T00:00:00Z", os_sr_intv_stat: 100000001 }]);
  assert.equal(await first, false);
  assert.equal($("schedule-history-rows").textContent, "No Round 1 schedule.");
  assert.equal(c.scheduleRows.length, 0);
  assert.equal(c.selectedSchedule, null);
});

test("switching candidates immediately replaces prior history until new reads finish", async () => {
  const { context: c, $ } = harness();
  c.currentRows = [
    { os_sr_candid: "first", os_sr_cand_stat: 100010000 },
    { os_sr_candid: "second", os_sr_cand_stat: 100010000 }
  ];
  c.relatedCandidateFilter = (_, id) => id;
  const pending = [];
  c.retrieveAll = (table, query) => query.includes("second")
    ? new Promise((resolve) => pending.push(resolve))
    : Promise.resolve(table === "os_sr_call"
      ? [{ os_sr_call_ctat: "2026-01-01T00:00:00Z", os_sr_call_note: "First candidate" }]
      : [{ createdon: "2026-01-01T00:00:00Z" }]);
  assert.equal(await c.openCandidate("first"), true);
  const second = c.openCandidate("second");
  for (const [id, columns] of [
    ["call-history-rows", 3], ["status-history-rows", 4], ["schedule-history-rows", 12]
  ]) {
    assert.equal($(id).textContent, "Loading history…");
    assert.equal($(id).children[0].children[0].colSpan, columns);
  }
  await new Promise(setImmediate);
  pending.forEach((resolve) => resolve([]));
  assert.equal(await second, true);
  assert.equal($("call-history-rows").textContent, "No call history.");
  assert.equal($("status-history-rows").textContent, "No status history.");
  assert.equal($("schedule-history-rows").textContent, "No Round 1 schedule.");
});

test("failed history load replaces loading and ignores remaining late reads", async () => {
  const { context: c, $ } = harness();
  c.currentRows = [{ os_sr_candid: "synthetic", os_sr_cand_stat: 100010000 }];
  const pending = [];
  c.retrieveAll = (table) => table === "os_sr_csh"
    ? Promise.reject(new Error("synthetic read failure"))
    : new Promise((resolve) => pending.push(resolve));
  assert.equal(await c.openCandidate("synthetic"), false);
  pending.forEach((resolve) => resolve([]));
  await Promise.resolve();
  for (const id of ["call-history-rows", "status-history-rows", "schedule-history-rows"]) {
    assert.equal($(id).textContent, "History could not be loaded.");
  }
});

test("blocked initialization replaces loading without relaxing the policy gate", async () => {
  const { context: c, $ } = harness();
  c.environmentPolicy = { allowed: false, reason: "CONFIGURATION_MISSING" };
  c.isCandidateCoreEnabled = () => false;
  let metadataReads = 0;
  c.loadTableMetadata = async () => { metadataReads++; };
  vm.runInContext(extract("  async function loadCandidateWorkspace("), c);
  await c.loadCandidateWorkspace();
  assert.equal($("candidate-rows").textContent, "Candidate data is unavailable.");
  assert.equal($("create-button").disabled, true);
  assert.equal(metadataReads, 0);
});

test("failed synthetic proof replaces loading without starting metadata reads", async () => {
  const { context: c, $ } = harness();
  c.environmentPolicy = { allowed: true, syntheticDataOnly: true };
  c.referenceMode = "CONFIGURED";
  c.verifyServerIsolation = async () => { throw new Error("SYNTHETIC_VERIFIER_REJECTED:REJECTED"); };
  let metadataReads = 0;
  c.loadTableMetadata = async () => { metadataReads++; };
  vm.runInContext(extract("  async function loadCandidateWorkspace("), c);
  await c.loadCandidateWorkspace();
  assert.equal($("candidate-rows").textContent, "Candidate data is unavailable.");
  assert.equal($("refresh-button").disabled, true);
  assert.equal(metadataReads, 0);
});

test("close detail restores focus to the selected rendered candidate row", () => {
  const { context: c, $ } = harness();
  c.currentRows = [{ os_sr_candid: "synthetic", os_sr_cand_stat: 100010000 }];
  c.selectedCandidate = c.currentRows[0];
  vm.runInContext(extract('    $("close-detail").addEventListener("click", () => {', "\n    });"), c);
  $("close-detail").listeners.click();
  assert.equal($("detail-panel").hidden, true);
  assert.equal(c.selectedCandidate, null);
  assert.equal($("candidate-rows").children[0].focused, true);
});

test("switch clears all candidate context immediately and keeps stale actions closed until complete", async () => {
  const { context: c, $ } = harness();
  c.currentRows = [
    { os_sr_candid: "first", os_sr_cand_nm: "First", os_sr_cand_stat: 100010003 },
    { os_sr_candid: "second", os_sr_cand_nm: "Second", os_sr_cand_stat: 100010002 }
  ];
  c.relatedCandidateFilter = (_, id) => id;
  const schedule = { os_sr_intv_stat: 100000001, createdon: "2026-01-01T00:00:00Z" };
  const delayed = deferred();
  c.retrieveAll = (table, query) => query.includes("second") && table === "os_sr_intv"
    ? delayed.promise : Promise.resolve(query.includes("first") && table === "os_sr_intv" ? [schedule] : []);
  await c.openCandidate("first");
  assert.ok(c.selectedSchedule);
  assert.equal($("cancel-round1-button").hidden, false);
  const next = c.openCandidate("second");
  assert.equal(c.selectedCandidate, null);
  assert.equal(c.selectedSchedule, null);
  assert.equal(c.proposedSchedule, null);
  assert.equal(c.scheduleRows.length, 0);
  for (const id of ["schedule-round1-button", "record-interview-result-button",
    "cancel-round1-button", "reschedule-round1-button", "edit-candidate-button"]) {
    assert.equal($(id).hidden, true, id);
  }
  vm.runInContext(extract("  function showSchedulingPanel("), c);
  c.showSchedulingPanel();
  assert.notEqual($("scheduling-panel").hidden, false);
  await Promise.resolve();
  assert.equal(c.selectedCandidate, null);
  delayed.resolve([]);
  assert.equal(await next, true);
  assert.equal(c.selectedCandidate.os_sr_candid, "second");
  assert.equal($("schedule-round1-button").hidden, false);
  assert.equal($("schedule-round1-button").disabled, false);
});

test("candidate retrieval, lookup and partial history failures clear state and allow recovery", async () => {
  for (const failure of ["candidate", "lookup", "history"]) {
    const { context: c, $ } = harness();
    c.currentRows = [{ os_sr_candid: "first", os_sr_cand_nm: "First", os_sr_cand_stat: 100010003 }];
    c.retrieveAll = async (table) => table === "os_sr_intv"
      ? [{ os_sr_intv_stat: 100000001 }] : [];
    assert.equal(await c.openCandidate("first"), true);
    c.currentRows.push({ os_sr_candid: "second", os_sr_cand_nm: "Second", os_sr_cand_stat: 100010002 });
    const late = deferred();
    if (failure === "candidate") {
      c.currentRows.pop();
      c.retrieveCandidateRecord = async () => { throw new Error("synthetic read failure"); };
    } else if (failure === "lookup") {
      c.getLookupName = async () => { throw new Error("synthetic lookup failure"); };
      c.retrieveAll = () => late.promise;
    } else {
      c.retrieveAll = (table) => table === "os_sr_csh"
        ? Promise.reject(new Error("synthetic history failure")) : late.promise;
    }
    assert.equal(await c.openCandidate("second"), false, failure);
    late.resolve([{ os_sr_intv_stat: 100000001 }]);
    await Promise.resolve();
    assert.equal(c.selectedCandidate, null, failure);
    assert.equal(c.selectedSchedule, null, failure);
    assert.equal(c.proposedSchedule, null, failure);
    assert.equal(c.scheduleRows.length, 0, failure);
    assert.equal($("candidate-details").textContent, "", failure);
    assert.equal($("detail-heading").textContent, "Candidate", failure);
    assert.equal($("schedule-round1-button").hidden, true, failure);
    assert.equal($("cancel-round1-button").hidden, true, failure);
    assert.equal($("call-history-rows").textContent, "History could not be loaded.", failure);
    c.currentRows = [{ os_sr_candid: "second", os_sr_cand_stat: 100010002 }];
    c.retrieveCandidateRecord = async (id) => c.currentRows.find((row) => row.os_sr_candid === id);
    c.getLookupName = async () => "";
    c.retrieveAll = async () => [];
    assert.equal(await c.openCandidate("second"), true, failure);
    assert.equal($("schedule-round1-button").hidden, false, failure);
  }
});

test("closing during a candidate load invalidates all late reads and scheduling state", async () => {
  const { context: c, $ } = harness();
  const pending = deferred();
  c.currentRows = [{ os_sr_candid: "first", os_sr_cand_stat: 100010002 }];
  c.retrieveAll = (table) => table === "os_sr_intv" ? pending.promise : Promise.resolve([]);
  vm.runInContext(extract('    $("close-detail").addEventListener("click", () => {', "\n    });"), c);
  const load = c.openCandidate("first");
  $("close-detail").listeners.click();
  pending.resolve([{ os_sr_intv_stat: 100000001 }]);
  assert.equal(await load, false);
  assert.equal($("detail-panel").hidden, true);
  assert.equal(c.selectedCandidate, null);
  assert.equal(c.selectedSchedule, null);
  assert.equal(c.proposedSchedule, null);
  assert.equal(c.scheduleRows.length, 0);
  assert.equal(c.activityContainer().textContent, "");
  assert.equal($("schedule-round1-button").hidden, true);
});

test("refresh invalidates old details immediately, cannot reopen after switch and fails closed", async () => {
  const { context: c, $ } = harness();
  c.currentRows = [
    { os_sr_candid: "first", os_sr_cand_stat: 100010002 },
    { os_sr_candid: "second", os_sr_cand_stat: 100010000 }
  ];
  await c.openCandidate("first");
  vm.runInContext(extract('    $("refresh-button").addEventListener("click", async () => {', "\n    });"), c);
  const pending = deferred();
  c.refreshCandidates = () => pending.promise;
  const refreshing = $("refresh-button").listeners.click();
  assert.equal(c.selectedCandidate, null);
  assert.equal($("schedule-round1-button").hidden, true);
  assert.equal(await c.openCandidate("second"), true);
  pending.resolve();
  await refreshing;
  assert.equal(c.selectedCandidate.os_sr_candid, "second");
  c.refreshCandidates = async () => { throw new Error("synthetic refresh failure"); };
  await $("refresh-button").listeners.click();
  assert.equal(c.selectedCandidate, null);
  assert.equal($("candidate-details").textContent, "");
  assert.equal($("call-history-rows").textContent, "History could not be loaded.");
});

test("call drafts stay with the same candidate but are erased on switch and close", async () => {
  const { context: c, $ } = harness();
  c.currentRows = [{ os_sr_candid: "first", os_sr_cand_stat: 100010000 },
    { os_sr_candid: "second", os_sr_cand_stat: 100010000 }];
  await c.openCandidate("first");
  $("call-outcome").value = "100010001";
  $("call-notes").value = "Synthetic unsent note";
  await c.openCandidate("first");
  assert.equal($("call-notes").value, "Synthetic unsent note");
  await c.openCandidate("second");
  assert.equal($("call-notes").value, "");
  assert.equal($("call-outcome").value, "");
  $("call-notes").value = "Other synthetic note";
  vm.runInContext(extract('    $("close-detail").addEventListener("click", () => {', "\n    });"), c);
  $("close-detail").listeners.click();
  assert.equal($("call-notes").value, "");
});

test("busy write prevents close and refresh from reopening a different detail context", async () => {
  const { context: c, $ } = harness();
  c.currentRows = [{ os_sr_candid: "first", os_sr_cand_stat: 100010000 }];
  await c.openCandidate("first");
  vm.runInContext([
    extract('    $("close-detail").addEventListener("click", () => {', "\n    });"),
    extract('    $("refresh-button").addEventListener("click", async () => {', "\n    });")
  ].join("\n"), c);
  c.busy = true;
  $("close-detail").listeners.click();
  await $("refresh-button").listeners.click();
  assert.equal(c.selectedCandidate.os_sr_candid, "first");
  assert.notEqual($("detail-panel").hidden, true);
});

test("failed Candidate Core detail reconciliation never reports a successful refresh", async () => {
  const { context: c } = harness();
  const notices = [];
  c.refreshCandidates = async () => {};
  c.openCandidate = async () => false;
  c.showNotice = (...args) => notices.push(args);
  vm.runInContext(extract("  async function reportCandidateCoreFailure("), c);
  await c.reportCandidateCoreFailure("RecordCall", "first", new Error("synthetic"));
  assert.match(notices.at(-1)[0], /could not be fully refreshed/);
  assert.doesNotMatch(notices.at(-1)[0], /state was refreshed/);
});

test("failed reconciliation clears stale actions but preserves the call draft", async () => {
  for (const core of [true, false]) {
    const { context: c, $ } = harness();
    c.currentRows = [{ os_sr_candid: "first", os_sr_cand_stat: 100010000 }];
    assert.equal(await c.openCandidate("first"), true);
    $("call-notes").value = "Synthetic unsent draft";
    c.refreshCandidates = async () => { throw new Error("synthetic read failure"); };
    vm.runInContext(extract(core
      ? "  async function reportCandidateCoreFailure("
      : "  async function reconcileAfterFailure("), c);
    if (core) await c.reportCandidateCoreFailure("RecordCall", "FIRST", new Error("synthetic"));
    else assert.equal(await c.reconcileAfterFailure("FIRST"), false);
    assert.equal(c.selectedCandidate, null);
    assert.equal($("submit-call").disabled, true);
    assert.equal($("edit-candidate-button").hidden, true);
    assert.equal($("call-notes").value, "Synthetic unsent draft");
  }
});

test("uncertain Create remains blocked after dispatch and retains its draft", async () => {
  const { context: c, $ } = harness();
  let dispatches = 0;
  Object.assign(c, {
    isValidCandidateCvUrl: () => true,
    newCorrelationId: () => "synthetic",
    getSelectedActiveReference: async () => null,
    invokeCandidateCore: async (_action, _inputs, _correlation, onDispatch) => {
      dispatches++;
      onDispatch();
      throw new Error("synthetic uncertain response");
    },
    reportCandidateCoreFailure: async () => {},
    setBusy: (value) => { c.busy = value; }
  });
  $("candidate-create-panel").hidden = false;
  $("create-button").disabled = false;
  $("candidate-name").value = "Synthetic candidate";
  $("candidate-email").value = "candidate@example.invalid";
  $("candidate-phone").value = "";
  $("candidate-cv-url").value = "";
  vm.runInContext(extract("  async function createCandidateThroughCore("), c);
  await c.createCandidateThroughCore({ preventDefault() {} });
  await c.createCandidateThroughCore({ preventDefault() {} });
  assert.equal(dispatches, 1);
  assert.equal(c.candidateCreateRetryBlocked, true);
  assert.equal($("candidate-name").value, "Synthetic candidate");
});

test("superseded list failure does not block the active synthetic session", async () => {
  const { context: c, $ } = harness();
  const pending = deferred();
  let blocked = false;
  c.candidateListRequestId = 0;
  c.candidatePageNumber = 1;
  c.candidatePageRequests = [null];
  c.environmentPolicy = { allowed: true, syntheticDataOnly: true, candidateOperationMode: "SingleUserDev" };
  c.readSingleUserDevCandidatePage = () => pending.promise;
  c.updateCandidatePagination = () => {};
  c.blockSyntheticQuery = () => { blocked = true; };
  $("candidate-search").value = "";
  $("candidate-status-filter").value = "";
  vm.runInContext(extract("  async function refreshCandidates("), c);
  const refresh = c.refreshCandidates();
  c.candidateListRequestId++;
  pending.reject(new Error("synthetic old request failed"));
  assert.equal(await refresh, false);
  assert.equal(blocked, false);
});

test("page navigation is single-flight, but a newer search can supersede it", async () => {
  const { context: c, $ } = harness();
  const requests = [];
  Object.assign(c, {
    candidateListRequestId: 0, candidatePageNavigationRequestId: null,
    candidatePageNumber: 1, candidatePageRequests: [null, "page-two"],
    candidateTotalCount: null, candidateHasNextPage: true, CANDIDATE_PAGE_SIZE: 25,
    requireSyntheticCandidates() {},
    readNormalCandidatePage(search, status, pageRequest) {
      const request = deferred();
      requests.push({ search, pageRequest, ...request });
      return request.promise;
    }
  });
  $("candidate-search").value = "";
  $("candidate-status-filter").value = "";
  vm.runInContext([
    extract("  function updateCandidatePagination("),
    extract("  async function refreshCandidates("),
    extract("    const changeCandidatePage = async (delta) => {", '\n    $("candidate-next-page").addEventListener("click", () => changeCandidatePage(1));')
  ].join("\n"), c);

  const first = $("candidate-next-page").listeners.click();
  assert.equal($("candidate-next-page").disabled, true);
  assert.equal($("candidate-previous-page").disabled, true);
  await $("candidate-next-page").listeners.click();
  assert.equal(requests.length, 1);
  assert.equal(requests[0].pageRequest, "page-two");
  assert.equal(c.candidatePageNumber, 2);

  $("candidate-search").value = "new synthetic search";
  const search = c.refreshCandidates({ resetPage: true });
  requests[1].resolve({ rows: [], hasNextPage: true, totalCount: null, nextRequest: "new-page-two" });
  assert.equal(await search, true);
  const second = $("candidate-next-page").listeners.click();
  assert.equal(requests[2].pageRequest, "new-page-two");
  requests[0].reject(new Error("superseded"));
  await first;
  assert.equal($("candidate-next-page").disabled, true);
  await $("candidate-next-page").listeners.click();
  assert.equal(requests.length, 3);
  requests[2].resolve({ rows: [], hasNextPage: false, totalCount: null });
  await second;
  assert.equal(c.candidatePageNumber, 2);
  assert.equal($("candidate-previous-page").disabled, false);
});

test("failed active page navigation restores the previous page and controls", async () => {
  const { context: c, $ } = harness();
  const pending = deferred(), notices = [];
  Object.assign(c, {
    candidateListRequestId: 0, candidatePageNavigationRequestId: null,
    candidatePageNumber: 1, candidatePageRequests: [null, "page-two"],
    candidateTotalCount: null, candidateHasNextPage: true, CANDIDATE_PAGE_SIZE: 25,
    readNormalCandidatePage: () => pending.promise,
    showNotice: (...args) => notices.push(args)
  });
  $("candidate-search").value = "";
  $("candidate-status-filter").value = "";
  vm.runInContext([
    extract("  function updateCandidatePagination("),
    extract("  async function refreshCandidates("),
    extract("    const changeCandidatePage = async (delta) => {", '\n    $("candidate-next-page").addEventListener("click", () => changeCandidatePage(1));')
  ].join("\n"), c);
  const navigation = $("candidate-next-page").listeners.click();
  pending.reject(new Error("synthetic read failure"));
  await navigation;
  assert.equal(c.candidatePageNumber, 1);
  assert.equal($("candidate-next-page").disabled, false);
  assert.match(notices[0][0], /could not be loaded/);
});

test("a superseded list refresh never reopens an old row after search, including read failure", async () => {
  for (const fail of [false, true]) {
    const { context: c, $ } = harness();
    const pending = deferred();
    c.currentRows = [{ os_sr_candid: "first", os_sr_cand_stat: 100010000 }];
    await c.openCandidate("first");
    $("call-outcome").value = "100010001";
    $("call-notes").value = "Synthetic unsent draft";
    c.candidateListRequestId = 0;
    c.candidatePageNumber = 1;
    c.candidatePageRequests = [null];
    c.environmentPolicy = { allowed: true, syntheticDataOnly: true, candidateOperationMode: "SingleUserDev" };
    c.readSingleUserDevCandidatePage = () => pending.promise;
    c.updateCandidatePagination = () => {};
    c.blockSyntheticQuery = () => { throw new Error("stale request must not block"); };
    $("candidate-search").value = "";
    $("candidate-status-filter").value = "";
    vm.runInContext([
      extract("  async function refreshCandidates("),
      extract('    $("refresh-button").addEventListener("click", async () => {', "\n    });")
    ].join("\n"), c);
    const refresh = $("refresh-button").listeners.click();
    $("candidate-search").value = "new search";
    c.candidateListRequestId++;
    if (fail) pending.reject(new Error("synthetic stale read"));
    else pending.resolve({ rows: c.currentRows, hasNextPage: false, totalCount: 1 });
    await refresh;
    assert.equal(c.selectedCandidate, null);
    assert.equal(c.candidateDetailTargetId, null);
    assert.equal($("detail-panel").hidden, true);
    assert.equal(c.activityContainer().textContent, "Select a candidate.");
    assert.equal($("call-history-rows").textContent, "Select a candidate.");
    assert.equal($("call-notes").value, "Synthetic unsent draft");
    assert.equal(await c.openCandidate("first"), true);
    assert.equal($("call-notes").value, "Synthetic unsent draft");
    c.currentRows.push({ os_sr_candid: "second", os_sr_cand_stat: 100010000 });
    assert.equal(await c.openCandidate("second"), true);
    assert.equal($("call-notes").value, "");
    assert.equal($("call-outcome").value, "");
  }
});

test("repeated refresh and refresh during initial load recover the intended candidate", async () => {
  for (const initialLoad of [false, true]) {
    const { context: c, $ } = harness();
    const originalLoad = deferred(), firstRefresh = deferred(), secondRefresh = deferred();
    c.currentRows = [{ os_sr_candid: "first", os_sr_cand_stat: 100010000 }];
    if (initialLoad) c.retrieveAll = (table) => table === "os_sr_intv" ? originalLoad.promise : Promise.resolve([]);
    const opened = c.openCandidate("first");
    if (!initialLoad) await opened;
    let count = 0;
    c.refreshCandidates = () => ++count === 1 ? firstRefresh.promise : secondRefresh.promise;
    vm.runInContext(extract('    $("refresh-button").addEventListener("click", async () => {', "\n    });"), c);
    const first = $("refresh-button").listeners.click();
    const second = $("refresh-button").listeners.click();
    c.retrieveAll = async () => [];
    secondRefresh.resolve(true);
    await second;
    firstRefresh.resolve(false);
    await first;
    if (initialLoad) { originalLoad.resolve([]); assert.equal(await opened, false); }
    assert.equal(c.selectedCandidate.os_sr_candid, "first");
    assert.equal(c.activityContainer().textContent, "No dated activity available.");
    assert.equal($("call-history-rows").textContent, "No call history.");
  }
});

test("fresh availability check cannot write after a candidate switch or input change", async () => {
  for (const change of ["switch", "input"]) {
    const { context: c } = harness();
    const pending = deferred();
    const selection = { candidateId: "first", actorId: "actor", roomId: "room",
      taId: "ta", date: "2030-01-02", interviewType: "offline" };
    const slot = { startUtc: "2030-01-02T02:00:00Z", endUtc: "2030-01-02T02:30:00Z" };
    let writes = 0;
    c.selectedCandidate = { os_sr_candid: "first", os_sr_cand_stat: 100010002 };
    c.scheduleMode = "new";
    c.workspaceReady = c.referencesReady = true;
    c.isManualRound1Scheduling = () => false;
    c.selectedVerifiedRound1Slot = () => slot;
    c.round1Selection = () => ({ ...selection });
    c.checkRound1Availability = () => pending.promise;
    c.invokeCandidateCore = async () => { writes++; };
    vm.runInContext([
      extract("  function isSchedulingPresentationActive("),
      extract("  async function saveNormalRound1Schedule("),
      extract("  async function saveNormalRound1ScheduleOwned(")
    ].join("\n"), c);
    const save = c.saveNormalRound1Schedule();
    if (change === "switch") { c.activityGeneration++; c.selectedCandidate = null; }
    else selection.roomId = "different-room";
    pending.resolve({ slots: [slot] });
    await save;
    assert.equal(writes, 0, change);
  }
});

test("ambiguous schedule state hides and blocks forced scheduling actions", async () => {
  const { context: c, $ } = harness();
  c.currentRows = [{ os_sr_candid: "first", os_sr_cand_stat: 100010002 }];
  c.retrieveAll = async (table) => table === "os_sr_intv" ? [{ os_sr_intv_stat: 999 }] : [];
  assert.equal(await c.openCandidate("first"), true);
  assert.equal($("schedule-round1-button").hidden, true);
  c.canManageSchedule = () => false;
  c.scheduleMode = "new";
  vm.runInContext(extract("  function showSchedulingPanel("), c);
  c.showSchedulingPanel();
  assert.notEqual($("scheduling-panel").hidden, false);
  let notices = 0;
  c.showNotice = () => { notices++; };
  $("scheduling-panel").hidden = false;
  vm.runInContext([
    extract("  function isSchedulingPresentationActive("),
    extract("  async function createSchedule(")
  ].join("\n"), c);
  await c.createSchedule({ preventDefault() {} });
  assert.equal(notices, 0);
});

test("inline errors handle native invalid events, focus, corrections and reset", () => {
  const { context: c, $ } = harness();
  c.URL = URL;
  for (const id of ["candidate-name", "candidate-email", "candidate-cv-url", "call-outcome"]) {
    $(id).value = "";
    $(id).validity = { valid: true, typeMismatch: false };
  }
  vm.runInContext([
    extract("  const OUTCOME = {", "\n  };"),
    extract("  function isValidCandidateCvUrl("),
    extract("  function bindInlineValidation(")
  ].join("\n"), c);
  c.bindInlineValidation();
  $("candidate-name").listeners.invalid();
  assert.match($("candidate-name-error").textContent, /required/);
  assert.equal($("candidate-name")["aria-invalid"], "true");
  $("candidate-name").value = "Synthetic";
  $("candidate-name").listeners.input();
  assert.equal($("candidate-name-error").textContent, "");
  $("candidate-email").value = "bad";
  $("candidate-email").validity.typeMismatch = true;
  let stopped = false;
  $("candidate-form").listeners.submit({ preventDefault() {}, stopImmediatePropagation() { stopped = true; } });
  assert.equal(stopped, true);
  assert.equal($("candidate-email").focused, true);
  assert.match($("candidate-email-error").textContent, /valid email/);
  $("candidate-email").validity.typeMismatch = false;
  $("candidate-email").value = "test@example.invalid";
  $("candidate-email").listeners.input();
  $("candidate-cv-url").value = "http://example.invalid/";
  $("candidate-cv-url").listeners.input();
  $("candidate-form").listeners.submit({ preventDefault() {}, stopImmediatePropagation() {} });
  assert.equal($("candidate-cv-url").focused, true);
  assert.match($("candidate-cv-url-error").textContent, /HTTPS/);
  $("candidate-cv-url").value = "https://example.invalid/";
  $("candidate-cv-url").listeners.input();
  assert.equal($("candidate-cv-url-error").textContent, "");
  $("call-outcome").listeners.invalid();
  assert.match($("call-outcome-error").textContent, /outcome/);
  $("call-outcome").value = String(vm.runInContext("OUTCOME.answered", c));
  $("call-outcome").listeners.change();
  assert.equal($("call-outcome-error").textContent, "");
  $("candidate-name").value = "";
  $("candidate-name").listeners.invalid();
  $("candidate-form").listeners.reset();
  assert.equal($("candidate-name-error").textContent, "");
});

test("selection summary uses only chosen fields and current verified evidence", () => {
  const { context: c, $ } = harness();
  let manual = false, verified = null;
  c.requiresTrustedScheduleAvailability = () => true;
  c.isManualRound1Scheduling = () => manual;
  c.selectedRound1InterviewType = () => "offline";
  c.selectedVerifiedRound1Slot = () => verified;
  c.workspaceReady = c.referencesReady = true;
  c.round1Availability = { manualSchedulingOperational: true, evidence: null, checking: false };
  c.round1Selection = () => ({});
  c.manualRound1Selection = () => ({});
  c.renderRound1SlotGrid = () => {};
  c.scheduleMode = "new";
  $("scheduling-date").value = "2030-01-02";
  $("scheduling-location").value = "room";
  $("scheduling-location").options = [{ value: "room", textContent: "Synthetic Room" }];
  $("scheduling-ta").value = "ta";
  $("scheduling-ta").options = [{ value: "ta", textContent: "Synthetic TA" }];
  $("scheduling-time").value = "09:00";
  $("scheduling-end-time").value = "09:30";
  vm.runInContext(extract("  function updateRound1AvailabilityControls("), c);
  c.updateRound1AvailabilityControls();
  assert.match($("scheduling-selection-summary").textContent, /incomplete/);
  verified = { startUtc: "2030-01-02T02:00:00Z", endUtc: "2030-01-02T02:30:00Z" };
  c.updateRound1AvailabilityControls();
  assert.match($("scheduling-selection-summary").textContent, /Verified selected slot.*09:00–09:30.*UTC\+07:00/);
  assert.match($("scheduling-selection-summary").textContent, /Duration: 30 minutes/);
  verified = { startUtc: "2030-01-02T02:00:00Z", endUtc: "2030-01-02T01:30:00Z" };
  c.updateRound1AvailabilityControls();
  assert.match($("scheduling-selection-summary").textContent, /Selection invalid/);
  assert.doesNotMatch($("scheduling-selection-summary").textContent, /Duration:/);
  manual = true;
  $("scheduling-end-time").value = "10:30";
  c.updateRound1AvailabilityControls();
  assert.match($("scheduling-selection-summary").textContent, /Manual scheduling — availability not checked/);
  assert.match($("scheduling-selection-summary").textContent, /Duration: 90 minutes/);
  $("scheduling-end-time").value = "09:00";
  c.updateRound1AvailabilityControls();
  assert.match($("scheduling-selection-summary").textContent, /Selection invalid/);
  assert.doesNotMatch($("scheduling-selection-summary").textContent, /Duration:/);
  $("scheduling-end-time").value = "08:59";
  c.updateRound1AvailabilityControls();
  assert.match($("scheduling-selection-summary").textContent, /Selection invalid/);
  $("scheduling-end-time").value = "";
  c.updateRound1AvailabilityControls();
  assert.match($("scheduling-selection-summary").textContent, /Selection incomplete/);
  $("scheduling-end-time").value = "10:30";
  $("scheduling-ta").value = "";
  c.updateRound1AvailabilityControls();
  assert.match($("scheduling-selection-summary").textContent, /incomplete/);
});

test("SingleUserDev summary uses browser local time and actual DST elapsed duration", () => {
  const { context: c, $ } = harness();
  const oldTz = process.env.TZ;
  try {
    process.env.TZ = "America/New_York";
    c.requiresTrustedScheduleAvailability = () => false;
    c.selectedRound1InterviewType = () => "offline";
    c.workspaceReady = c.referencesReady = true;
    c.renderRound1SlotGrid = () => {};
    c.scheduleMode = "new";
    $("scheduling-date").value = "2030-03-10";
    $("scheduling-location").value = "room";
    $("scheduling-location").options = [{ value: "room", textContent: "Synthetic Room" }];
    $("scheduling-ta").value = "ta";
    $("scheduling-ta").options = [{ value: "ta", textContent: "Synthetic TA" }];
    $("scheduling-time").value = "01:30";
    $("scheduling-end-time").value = "03:30";
    vm.runInContext(extract("  function updateRound1AvailabilityControls("), c);
    c.updateRound1AvailabilityControls();
    assert.match($("scheduling-selection-summary").textContent, /browser local time/);
    assert.match($("scheduling-selection-summary").textContent, /Duration: 60 minutes/);
    assert.doesNotMatch($("scheduling-selection-summary").textContent, /UTC\+07:00/);
    $("scheduling-time").value = "02:30";
    $("scheduling-end-time").value = "04:00";
    c.updateRound1AvailabilityControls();
    assert.match($("scheduling-selection-summary").textContent, /03:30–04:00.*entered 02:30–04:00.*adjusted/);
    assert.match($("scheduling-selection-summary").textContent, /Duration: 30 minutes/);
    $("scheduling-end-time").value = "";
    c.updateRound1AvailabilityControls();
    assert.match($("scheduling-selection-summary").textContent, /incomplete.*browser local time/);
  } finally {
    if (oldTz === undefined) delete process.env.TZ;
    else process.env.TZ = oldTz;
  }
});
