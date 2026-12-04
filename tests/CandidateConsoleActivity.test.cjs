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
  $("candidate-details").parentNode = new Element("section");
  const context = {
    $, document: { createElement: (tag) => new Element(tag), querySelectorAll: () => [] },
    activitySection: null, activityGeneration: 0, selectedCandidate: null,
    currentRows: [], busy: false, selectedSchedule: null, proposedSchedule: null,
    scheduleRows: [], referenceMode: "NORMAL", environmentPolicy: { allowed: true, syntheticDataOnly: false },
    hideNotice() {}, showNotice() {}, logSafeFailure() {}, invalidateRound1Availability() {},
    isCandidateAllowedByDataMode: () => true, isCandidateCoreEnabled: () => true,
    canRecordCall: (status) => status === 100010000, showCallPanel() {},
    getLookupName: async () => "", retrieveAll: async () => [],
    scheduleRetryBlockedCandidateId: null, resultRetryBlockedCandidateId: null,
    isPendingInterviewResult: () => true, relatedCandidateFilter: () => "synthetic",
  };
  vm.createContext(context);
  vm.runInContext([
    ...["STATUS_LABELS", "OUTCOME_LABELS", "STATUS", "INTERVIEW_RESULT_LABELS",
      "INTERVIEW_RESULT", "SCHEDULE_STATUS_LABELS", "SCHEDULE_STATUS", "TABLES"]
      .map((name) => extract(`  const ${name} = {`, "\n  };")),
    'TABLES.candidate.id = "os_sr_candid"; TABLES.call.id = "os_sr_callid";',
    ...["formatDate", "formatted", "choiceLabel", "appendCell", "candidateStatusBadge",
      "setCandidateListMessage", "setHistoryMessage", "renderCandidateRows", "addDetailItem", "addDetailLink",
      "activityContainer", "renderActivityTimeline", "isActiveSchedule", "isKnownScheduleState",
      "scheduleStatusLabel"].map((name) => extract(`  function ${name}(`)),
    ...["renderCandidateDetails", "renderCallHistory", "renderStatusHistory", "renderSchedulingDetails",
      "openCandidate"].map((name) => extract(`  async function ${name}(`))
  ].join("\n"), context);
  return { context, $ };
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
  assert.equal(await c.openCandidate("second"), true);
  release([{ os_sr_call_ctat: "2026-01-03T00:00:00Z", os_sr_call_out: 100010000 }]);
  assert.equal(await first, false);
  assert.match(c.activityContainer().textContent, /No Answer/);
  c.renderCallHistory = async () => { throw new Error("synthetic failure"); };
  assert.equal(await c.openCandidate("second"), false);
  assert.equal(c.activityContainer().textContent, "Activity could not be loaded.");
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
