const assert = require("node:assert/strict");
const crypto = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");
const vm = require("node:vm");

const source = fs.readFileSync(path.join(__dirname, "..", "solutions", "CandidateConsole",
  "WebResources", "os_", "bso", "candidate-console.js"), "utf8");
const html = fs.readFileSync(path.join(__dirname, "..", "solutions", "CandidateConsole",
  "WebResources", "os_", "bso", "candidate-console.html"), "utf8");
const css = fs.readFileSync(path.join(__dirname, "..", "solutions", "CandidateConsole",
  "WebResources", "os_", "bso", "candidate-console.css"), "utf8");
const releaseManifest = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "docs",
  "CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_MANIFEST.json"), "utf8"));
const phase22CLocalManifest = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "docs",
  "CANDIDATE_CONSOLE_PHASE_2_2C_LOCAL_MANIFEST.json"), "utf8"));
const phase22CReleaseManifest = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "docs",
  "CANDIDATE_CONSOLE_PHASE_2_2C_RELEASE_MANIFEST.json"), "utf8"));
const polishManifest = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "docs",
  "CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_LOCAL_MANIFEST.json"), "utf8"));
const polishReleaseManifest = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "docs",
  "CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_RELEASE_MANIFEST.json"), "utf8"));
const phase22DLocalManifest = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "docs",
  "CANDIDATE_CONSOLE_PHASE_2_2D_LOCAL_MANIFEST.json"), "utf8"));
const combinedSourceManifest = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "docs",
  "P0_RUNTIME_COMBINED_SOURCE_MANIFEST.json"), "utf8"));
const syntheticListLocalManifest = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "docs",
  "CANDIDATE_CONSOLE_SYNTHETIC_LIST_LOCAL_MANIFEST.json"), "utf8"));
const baselineManifest = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "docs",
  "CANDIDATE_CONSOLE_PHASE_2_2A_RELEASE_MANIFEST.json"), "utf8"));
const resourceDirectory = path.join(__dirname, "..", "solutions", "CandidateConsole",
  "WebResources", "os_", "bso");
const unavailableMessage = "Chưa thể kiểm tra lịch trống. Kết nối Outlook Free/Busy chưa được kích hoạt. Các khung giờ chưa được xác minh nên chưa thể chọn lịch tự động.";

function extract(startText, endText = "\n  }") {
  const start = source.indexOf(startText);
  const end = source.indexOf(endText, start) + endText.length;
  assert.ok(start >= 0 && end > start);
  return source.slice(start, end);
}

function harness(singleUserDev = false) {
  const elements = new Map(), notices = [], requests = [], reads = [], dialogs = [], errors = [], timers = [];
  const timerRecords = [], clearedTimers = new Set();
  const candidateId = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
  const taId = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb";
  function element(id) {
    if (!elements.has(id)) {
      const created = {
      id, value: "", checked: false, children: [], options: [], hidden: false, disabled: false,
      dataset: {}, replaceChildren(...children) { this.children = children; },
      appendChild(child) { this.children.push(child); },
      listeners: new Map(),
      addEventListener(type, listener) {
        if (!this.listeners.has(type)) this.listeners.set(type, []);
        this.listeners.get(type).push(listener);
      },
      dispatch(type) { for (const listener of this.listeners.get(type) || []) listener({ target: this }); },
      reset() {}, focus() {}, scrollIntoView() {}
      };
      if (id === "scheduling-duration") created.value = "30";
      if (id === "scheduling-custom-duration") created.value = "30";
      if (id === "scheduling-time-selection-mode") created.value = "windows";
      elements.set(id, created);
    }

    return elements.get(id);
  }
  let correlationSequence = 0;
  const context = {
    busy: false, referencesReady: true, workspaceReady: true,
    SCHEDULING_CUSTOM_PAGE_ENABLED: false,
    referenceMode: singleUserDev ? "CONFIGURED" : "NORMAL",
    environmentPolicy: { allowed: true, syntheticDataOnly: singleUserDev,
      candidateOperationMode: singleUserDev ? "SingleUserDev" : "BsoSynthetic" },
    selectedCandidate: { os_sr_candid: candidateId, os_sr_cand_stat: 100010002,
      _os_sr_cand_ta_value: taId },
    selectedSchedule: null, proposedSchedule: null, scheduleRows: [],
    scheduleMode: "new", scheduleRetryBlockedCandidateId: null,
    resultRetryBlockedCandidateId: null, observedResultSchedule: null, observedReschedule: null,
    round1Availability: { generation: 0, capabilityGeneration: 0, providerOperational: false,
      availabilityRequestEnabled: false, manualSchedulingOperational: false,
      checking: false, evidence: null, expiryTimer: null,
      debounceTimer: null, correlationId: null, state: "Idle" },
    window: { clearTimeout(id) { clearedTimers.add(id); }, setTimeout(fn, delay) {
      if (delay === 2000) queueMicrotask(fn);
      else {
        timers.push(fn);
        timerRecords.push({ id: timerRecords.length + 1, fn, delay, fired: false });
      }
      return timerRecords.length;
    } },
    AVAILABILITY_POLL_INTERVAL_MS: 2000,
    AVAILABILITY_POLL_ATTEMPTS: 60,
    currentUserId: () => "cccccccc-cccc-4ccc-8ccc-cccccccccccc",
    newCorrelationId: () => `dddddddd-dddd-4ddd-8ddd-${String(++correlationSequence).padStart(12, "0")}`,
    $: element,
    document: { createElement: (tag) => ({
      tagName: tag.toUpperCase(), dataset: {}, listeners: new Map(), children: [], disabled: false,
      className: "", textContent: "",
      appendChild(child) { this.children.push(child); },
      replaceChildren(...children) { this.children = children; },
      addEventListener(type, listener) {
        if (!this.listeners.has(type)) this.listeners.set(type, []);
        this.listeners.get(type).push(listener);
      },
      setAttribute(name, value) { this[name] = value; },
      dispatch(type) { for (const listener of this.listeners.get(type) || []) listener({ target: this }); }
    }), querySelectorAll: () => [element("save-schedule")] },
    showNotice: (...args) => notices.push(args), hideNotice() {},
    isCandidateCoreEnabled: () => true, isCandidateAllowedByDataMode: () => true,
    isDevFallbackEnabled: () => true, canManageSchedule: () => false,
    canRescheduleSchedule: () => false,
    isActiveSchedule: () => true, updateCandidatePagination() {},
    logSafeFailure: (...args) => errors.push(args),
    xrm: () => ({ Navigation: { openAlertDialog: async (value) => dialogs.push(value.text) } }),
    reply: () => ({ schemaVersion: 1, providerOperational: false,
      availabilityRequestEnabled: false, manualSchedulingOperational: true }),
    sendCandidateCoreRequest: async (...args) => {
      reads.push(args);
      return { result: { ResultCode: "AvailabilityRead", ScopedData: JSON.stringify(await context.reply(...args)) } };
    },
    getActiveReference: async () => ({}), refreshCoreCandidate: async () => {},
    reportCandidateCoreFailure: async (...args) => errors.push(args),
    invokeCandidateCore: async (...args) => {
      if (args[3]) args[3]();
      requests.push(args);
      throw new Error("UNEXPECTED_WRITE");
    }
  };
  vm.createContext(context);
  vm.runInContext([
    extract("  const STATUS = {", "\n  };"),
    extract("  const TABLES = {", "\n  };"),
    extract("  const INTERVIEW_RESULT = {", "\n  };"),
    'TABLES.candidate.id = "os_sr_candid";',
    'TABLES.interview.id = "os_sr_intvid";',
    extract("  const ROUND1_AVAILABILITY_STATE = Object.freeze({", "\n  });"),
    extract("  const ROUND1_AVAILABILITY_DEBOUNCE_MS = 300;", "\n"),
    extract("  function addOption("),
    extract("  function setLookupPlaceholder("),
    extract("  function normalizeGuid("),
    extract("  function sameOptionalGuid("),
    extract("  function assertCandidateCoreStatus("),
    extract("  function isPendingInterviewResult("),
    extract("  function canRecordInterviewResult("),
    extract("  async function sendObservedScheduleV2("),
    extract("  async function showInterviewResultPanel("),
    extract("  async function showReschedulePanel("),
    extract("  async function rescheduleThroughObservedV2("),
    extract("  async function recordInterviewResultThroughCore("),
    extract("  function requiresTrustedScheduleAvailability("),
    extract("  function canRequestRound1Availability("),
    extract("  function selectedRound1InterviewType("),
    ...["round1CoverageInterval", "round1DurationMinutes", "round1LocalTime", "round1DisplayTime",
      "round1TimeSelectionMode", "round1EvidenceIsCurrent", "renderRound1CalendarDetails",
      "round1IntervalIsVerified", "round1SelectedInterval", "renderRound1CommonWindows",
      "renderRound1AvailableSlots", "round1TimeSelectionModeChanged", "round1TimeInputChanged",
      "renderRound1SlotGrid", "setRound1AvailabilityState",
      "isManualRound1Scheduling", "manualRound1Selection", "round1SchedulingMethodChanged",
      "invalidateRound1Availability", "round1Selection", "selectedVerifiedRound1Slot",
      "selectedDisplayedRound1Slot",
      "updateRound1AvailabilityControls", "validateRound1Availability", "round1SelectionChanged",
      "hasAuthorizedRound1Reference", "round1AvailabilityInputState", "scheduleRound1Availability",
      "selectRound1Slot", "round1InterviewTypeChanged"].map((name) => extract(`  function ${name}(`)),
    ...["readRound1Availability", "loadRound1SchedulingCapabilities", "pollRound1Availability",
      "checkRound1Availability",
      "saveNormalRound1Schedule"].map((name) => extract(`  async function ${name}(`)),
    extract("  function configureSchedulingAvailability("),
    extract("  function setBusy("),
    extract("  function showSchedulingPanel("),
    extract("  async function createScheduleThroughCore("),
    extract("  async function createSchedule(")
  ].join("\n"), context);
  function fireTimer(delay) {
    const timer = [...timerRecords].reverse().find((item) =>
      item.delay === delay && !item.fired && !clearedTimers.has(item.id));
    assert.ok(timer, `No active timer for ${delay}ms`);
    timer.fired = true;
    return timer.fn();
  }
  return { context, element, notices, requests, reads, dialogs, errors, timers, timerRecords,
    clearedTimers, fireTimer, taId };
}

test("Result uses the observed schedule V2 contract and never falls back to V1", async () => {
  const ui = harness();
  const scheduleId = "eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee";
  const candidateId = ui.context.selectedCandidate.os_sr_candid;
  ui.context.selectedCandidate.os_sr_cand_stat = 100010003;
  ui.context.selectedSchedule = { os_sr_intvid: scheduleId, "@odata.etag": 'W/"42"',
    os_sr_intv_res: 100000000 };
  const calls = [];
  ui.context.fetch = async (url, options) => {
    calls.push({ url, body: JSON.parse(options.body) });
    const result = calls.length === 1
      ? { ResultCode: "Observed", CandidateId: candidateId, ScheduleId: scheduleId, ScheduleVersion: "42" }
      : { ResultCode: "Applied", CurrentStatus: 100010004, PreviousStatus: 100010003,
        CandidateId: candidateId, ScheduleId: scheduleId, CorrelationId: calls[1].body.CorrelationId,
        HistoryId: "ffffffff-ffff-4fff-8fff-ffffffffffff" };
    return { ok: true, text: async () => JSON.stringify(result) };
  };
  await ui.context.showInterviewResultPanel();
  assert.equal(ui.element("interview-result-panel").hidden, false);
  ui.element("interview-result-choice").value = "100000001";
  await ui.context.recordInterviewResultThroughCore({ preventDefault() {} });
  assert.equal(calls.length, 2);
  assert.equal(calls[0].url, "/api/data/v9.2/os_sr_obsread2");
  assert.equal(calls[1].url, "/api/data/v9.2/os_sr_obsact2");
  assert.equal(calls[1].body.ActionType, "RecordPass");
  assert.equal(calls[1].body.CandidateId, candidateId);
  assert.equal(calls[1].body.ScheduleId, scheduleId);
  assert.equal(calls[1].body.ScheduleVersion, "42");
  assert.equal(ui.requests.length, 0);
});

test("Result rejects missing, stale and changed observations without a write", async () => {
  for (const scenario of ["missing-etag", "stale-version", "wrong-schedule", "candidate-switch"]) {
    const ui = harness();
    const scheduleId = "eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee";
    const candidateId = ui.context.selectedCandidate.os_sr_candid;
    ui.context.selectedCandidate.os_sr_cand_stat = 100010003;
    ui.context.selectedSchedule = { os_sr_intvid: scheduleId, os_sr_intv_res: 100000000,
      "@odata.etag": scenario === "missing-etag" ? undefined : 'W/"42"' };
    let reads = 0;
    ui.context.fetch = async () => {
      reads++;
      if (scenario === "candidate-switch")
        ui.context.selectedCandidate = { os_sr_candid: "ffffffff-ffff-4fff-8fff-ffffffffffff", os_sr_cand_stat: 100010003 };
      return { ok: true, text: async () => JSON.stringify({
        ResultCode: "Observed", CandidateId: candidateId,
        ScheduleId: scenario === "wrong-schedule" ? "ffffffff-ffff-4fff-8fff-ffffffffffff" : scheduleId,
        ScheduleVersion: scenario === "stale-version" ? "43" : "42"
      }) };
    };
    await ui.context.showInterviewResultPanel();
    assert.equal(ui.context.observedResultSchedule, null, scenario);
    assert.equal(reads, scenario === "missing-etag" ? 0 : 1, scenario);
    assert.equal(ui.requests.length, 0, scenario);
  }
});

test("uncertain Result dispatch requires reconciliation and cannot be resubmitted", async () => {
  const ui = harness();
  const candidateId = ui.context.selectedCandidate.os_sr_candid;
  const scheduleId = "eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee";
  ui.context.selectedCandidate.os_sr_cand_stat = 100010003;
  ui.context.selectedSchedule = { os_sr_intvid: scheduleId, os_sr_intv_res: 100000000,
    "@odata.etag": 'W/"42"' };
  let calls = 0;
  ui.context.fetch = async () => {
    calls++;
    if (calls === 2) throw new Error("SYNTHETIC_NETWORK_FAILURE");
    return { ok: true, text: async () => JSON.stringify({
      ResultCode: "Observed", CandidateId: candidateId, ScheduleId: scheduleId, ScheduleVersion: "42"
    }) };
  };
  await ui.context.showInterviewResultPanel();
  ui.element("interview-result-choice").value = "100000001";
  await ui.context.recordInterviewResultThroughCore({ preventDefault() {} });
  assert.equal(ui.context.resultRetryBlockedCandidateId, candidateId);
  assert.equal(ui.context.observedResultSchedule, null);
  await ui.context.recordInterviewResultThroughCore({ preventDefault() {} });
  assert.equal(calls, 2);
});

test("unsupported schedule management cannot invoke legacy actions in the Core release path", () => {
  const context = {
    OBSERVED_RESCHEDULE_OPERATIONAL: false, referenceMode: "NORMAL",
    environmentPolicy: { syntheticDataOnly: false },
    selectedCandidate: { status: 1 }, selectedSchedule: { result: 0 },
    scheduleRows: [{ status: 1 }], STATUS: { round1Scheduled: 1 },
    TABLES: { candidate: { status: "status" }, interview: { status: "status" } },
    SCHEDULE_STATUS: { proposed: 2 },
    isDevFallbackEnabled: () => false, isCandidateAllowedByDataMode: () => true,
    isActiveSchedule: () => true, isKnownScheduleState: () => true,
    isPendingInterviewResult: () => true
  };
  vm.createContext(context);
  vm.runInContext([extract("  function canManageSchedule("),
    extract("  function canRescheduleSchedule("),
    extract("  function hasManageableSchedule(")].join("\n"), context);
  assert.equal(context.canManageSchedule(), false);
  assert.equal(context.canRescheduleSchedule(), false);
  context.isDevFallbackEnabled = () => true;
  assert.equal(context.canManageSchedule(), true);
  assert.equal(context.canRescheduleSchedule(), true);
});

test("Reschedule V2 submits the observed schedule without a legacy write and blocks uncertain retries", async () => {
  for (const uncertain of [false, true]) {
    const ui = harness();
    const candidateId = ui.context.selectedCandidate.os_sr_candid;
    const scheduleId = "eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee";
    ui.context.environmentPolicy.syntheticDataOnly = false;
    ui.context.isDevFallbackEnabled = () => false;
    ui.context.canRescheduleSchedule = () => true;
    ui.context.selectedCandidate.os_sr_cand_stat = 100010003;
    ui.context.selectedSchedule = { os_sr_intvid: scheduleId, "@odata.etag": 'W/"42"' };
    ui.context.getActiveReference = async (_, id) => {
      assert.equal(ui.element("scheduling-notes").disabled, true);
      ui.element("scheduling-notes").value = "changed during lookup";
      return { id };
    };
    const calls = [];
    ui.context.fetch = async (url, options) => {
      const body = JSON.parse(options.body);
      calls.push({ url, body });
      if (calls.length === 1) return { ok: true, text: async () => JSON.stringify({
        ResultCode: "Observed", CandidateId: candidateId, ScheduleId: scheduleId, ScheduleVersion: "42"
      }) };
      if (uncertain) throw new Error("SYNTHETIC_NETWORK_FAILURE");
      return { ok: true, text: async () => JSON.stringify({
        ResultCode: "Applied", CandidateId: candidateId, CorrelationId: body.CorrelationId,
        PreviousStatus: 100010003, CurrentStatus: 100010000,
        ScheduleId: scheduleId, HistoryId: "99999999-9999-4999-8999-999999999999"
      }) };
    };
    await ui.context.showReschedulePanel();
    ui.element("scheduling-interview-type-offline").checked = true;
    ui.element("scheduling-date").value = "2099-06-01";
    ui.element("scheduling-time").value = "12:33";
    ui.element("scheduling-end-time").value = "13:03";
    ui.element("scheduling-ta").value = ui.taId;
    ui.element("scheduling-location").value = "11111111-1111-4111-8111-111111111111";
    ui.element("scheduling-reason").value = "Synthetic reason";
    ui.element("scheduling-notes").value = "original notes";
    await ui.context.createSchedule({ preventDefault() {} });
    assert.equal(calls.length, 2);
    assert.equal(calls[1].url, "/api/data/v9.2/os_sr_obsact2");
    assert.equal(calls[1].body.ActionType, "RequestReschedule");
    assert.equal(calls[1].body.ScheduleId, scheduleId);
    assert.equal(calls[1].body.ScheduleVersion, "42");
    assert.equal(calls[1].body.StartAt, "2099-06-01T05:33:00.000Z");
    assert.equal(calls[1].body.Notes, "original notes");
    assert.equal(ui.requests.length, 0);
    if (uncertain) {
      assert.equal(ui.context.scheduleRetryBlockedCandidateId, candidateId);
      await ui.context.createSchedule({ preventDefault() {} });
      assert.equal(calls.length, 2);
    }
  }
});

test("Reschedule V2 rejects a same-local-day interval crossing a UTC date before dispatch", async () => {
  const ui = harness();
  const candidateId = ui.context.selectedCandidate.os_sr_candid;
  const scheduleId = "eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee";
  ui.context.environmentPolicy.syntheticDataOnly = false;
  ui.context.isDevFallbackEnabled = () => false;
  ui.context.canRescheduleSchedule = () => true;
  ui.context.selectedCandidate.os_sr_cand_stat = 100010003;
  ui.context.selectedSchedule = { os_sr_intvid: scheduleId, "@odata.etag": 'W/"42"' };
  let calls = 0;
  ui.context.fetch = async () => {
    calls++;
    return { ok: true, text: async () => JSON.stringify({
      ResultCode: "Observed", CandidateId: candidateId, ScheduleId: scheduleId, ScheduleVersion: "42"
    }) };
  };
  await ui.context.showReschedulePanel();
  ui.element("scheduling-interview-type-offline").checked = true;
  ui.element("scheduling-date").value = "2099-06-01";
  ui.element("scheduling-time").value = "06:30";
  ui.element("scheduling-end-time").value = "07:30";
  ui.element("scheduling-ta").value = ui.taId;
  ui.element("scheduling-location").value = "11111111-1111-4111-8111-111111111111";
  ui.element("scheduling-reason").value = "Synthetic reason";
  ui.context.updateRound1AvailabilityControls();
  assert.equal(ui.element("save-schedule").disabled, true);
  await ui.context.createSchedule({ preventDefault() {} });
  assert.equal(calls, 1);
  assert.equal(ui.context.scheduleRetryBlockedCandidateId, null);
});

test("Reschedule V2 rejects missing or changed schedule observations without dispatch", async () => {
  for (const scenario of ["missing-etag", "stale-version", "wrong-schedule", "candidate-switch"]) {
    const ui = harness();
    const candidateId = ui.context.selectedCandidate.os_sr_candid;
    const scheduleId = "eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee";
    ui.context.environmentPolicy.syntheticDataOnly = false;
    ui.context.isDevFallbackEnabled = () => false;
    ui.context.canRescheduleSchedule = () => true;
    ui.context.selectedCandidate.os_sr_cand_stat = 100010003;
    ui.context.selectedSchedule = { os_sr_intvid: scheduleId,
      "@odata.etag": scenario === "missing-etag" ? undefined : 'W/"42"' };
    let calls = 0;
    ui.context.fetch = async () => {
      calls++;
      if (scenario === "candidate-switch") ui.context.selectedCandidate = { os_sr_candid: "ffffffff-ffff-4fff-8fff-ffffffffffff" };
      return { ok: true, text: async () => JSON.stringify({
        ResultCode: "Observed", CandidateId: candidateId,
        ScheduleId: scenario === "wrong-schedule" ? "ffffffff-ffff-4fff-8fff-ffffffffffff" : scheduleId,
        ScheduleVersion: scenario === "stale-version" ? "43" : "42"
      }) };
    };
    await ui.context.showReschedulePanel();
    assert.equal(ui.context.observedReschedule, null, scenario);
    assert.equal(calls, scenario === "missing-etag" ? 0 : 1, scenario);
    assert.equal(ui.requests.length, 0, scenario);
  }
});

test("scheduling controls follow TA, room, date order with dual modes and one visible confirmation", () => {
  const positions = [
    'id="scheduling-method-field"', 'id="scheduling-candidate"', 'id="scheduling-ta"',
    'id="scheduling-interview-type"', 'id="scheduling-location-field"', 'id="scheduling-date"',
    'id="scheduling-duration"', 'id="scheduling-availability-status"',
    'id="scheduling-time-selection-mode"', 'id="scheduling-available-slots"',
    'id="scheduling-common-windows"',
    'id="scheduling-time"', 'id="scheduling-end-time"',
    'id="scheduling-booking-confirm"'
  ].map((id) => html.indexOf(id));
  assert.ok(positions.every((position) => position >= 0));
  assert.deepEqual(positions, [...positions].sort((a, b) => a - b));
  assert.equal((html.match(/type="date"/g) || []).length, 1);
  assert.match(html, /id="scheduling-candidate" readonly/);
  assert.match(html, /<select id="scheduling-ta" required>/);
  assert.doesNotMatch(html, /id="scheduling-check-availability"|Verify availability/i);
  assert.match(html, /id="scheduling-booking-confirm"[^>]*disabled/);
  assert.match(html, /id="scheduling-booking-confirm"[^>]*hidden/);
  assert.match(html, /option value="slots">Contiguous 15-minute Free slots/);
  assert.match(html, /option value="windows" selected>Common Free Windows/);
  assert.match(source,
    /scheduling-time-selection-mode"\)\.addEventListener\("change", round1TimeSelectionModeChanged\)/);
});

test("Interview Type uses a required native radio group with visible selected and focus states", () => {
  const group = html.match(/<fieldset id="scheduling-interview-type"[\s\S]*?<\/fieldset>/);
  assert.ok(group);
  assert.match(group[0], /<legend>Interview Type/);
  assert.equal((group[0].match(/type="radio"/g) || []).length, 2);
  assert.equal((group[0].match(/<label class="segmented-option">/g) || []).length, 2);
  for (const value of ["online", "offline"]) {
    assert.match(group[0], new RegExp(
      `type="radio" name="scheduling-interview-type"[\\s\\S]*?value="${value}" required`));
  }
  assert.match(css, /\.segmented-option input:checked\s*\+\s*span/);
  assert.match(css, /\.segmented-option input:focus-visible\s*\+\s*span/);
  assert.match(source, /for \(const id of \["scheduling-interview-type-online", "scheduling-interview-type-offline"\]\)\s*\{\s*\$\(id\)\.addEventListener\("change", round1InterviewTypeChanged\)/);
});

test("Phase 2.2B published release record preserves its immutable 2.2A ancestry", () => {
  assert.equal(releaseManifest.scope, "PHASE_2_2B_INTERVIEW_TYPE_SEGMENTED_UI");
  assert.ok(["READY_FOR_DEPLOYMENT", "PUBLISHED"].includes(releaseManifest.status));
  assert.equal(releaseManifest.ownerDeploymentApproval, "APPROVED_IN_DEPLOYMENT_REQUEST");
  assert.equal(releaseManifest.exclusivePublishingWindow, "CONFIRMED_ACTIVE_FOR_THIS_RELEASE");
  assert.equal(releaseManifest.exclusivePublishingWindowDetails.start, "2026-11-30T13:00:00+07:00");
  assert.equal(releaseManifest.exclusivePublishingWindowDetails.end, "2027-11-30T13:00:00+07:00");
  assert.equal(releaseManifest.exclusivePublishingWindowDetails.timeZone, "Asia/Ho_Chi_Minh");
  assert.equal(releaseManifest.exclusivePublishingWindowDetails.exclusivePublisherCoordination,
    "CONFIRMED_BY_OWNER_FOR_THIS_DEPLOYMENT");
  assert.equal(releaseManifest.latestReadOnlyPreflight.result,
    "CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_PREFLIGHT_READY");
  assert.equal(releaseManifest.latestReadOnlyPreflight.coordinationAttestationFreshAtPreflight,
    true);
  assert.deepEqual(releaseManifest.latestReadOnlyPreflight.productionWrites, { patch: 0, publishXml: 0 });
  assert.equal(releaseManifest.latestDeploymentAttempt.result,
    "PARTIAL_PATCHES_ACKNOWLEDGED_PUBLISH_NOT_DISPATCHED");
  assert.equal(releaseManifest.latestDeploymentAttempt.resourcePatchCount, 3);
  assert.equal(releaseManifest.latestDeploymentAttempt.publishXml, "NOT_DISPATCHED");
  assert.equal(releaseManifest.latestDeploymentAttempt.rollbackExecuted, false);
  assert.equal(releaseManifest.deploymentHelperCompatibility, "SUPPORTED_PHASE_2_2B_MANIFEST");
  assert.equal(releaseManifest.baseline.manifest, "CANDIDATE_CONSOLE_PHASE_2_2A_RELEASE_MANIFEST.json");
  assert.equal(releaseManifest.baseline.resources.length, 3);
  assert.equal(releaseManifest.baseline.allCurrentPublishedServedMatch, true);
  assert.equal(releaseManifest.baseline.allDraftCountsZero, true);
  assert.deepEqual(releaseManifest.resources.map(({ name }) => name), [
    "os_/bso/candidate-console.html",
    "os_/bso/candidate-console.css",
    "os_/bso/candidate-console.js"
  ]);
  const baselineHashes = new Map(baselineManifest.resources.map(({ name, sha256 }) => [name, sha256]));
  const expectedResourceIds = new Map([
    ["os_/bso/candidate-console.html", "d83e5079-ced1-f111-a05a-7c1e52376817"],
    ["os_/bso/candidate-console.css", "dbf3efa7-ced1-f111-a05a-002248a1ba20"],
    ["os_/bso/candidate-console.js", "564803aa-ced1-f111-a05c-70a8a581cbfa"]
  ]);
  for (const resource of releaseManifest.baseline.resources) {
    assert.equal(resource.webResourceId, expectedResourceIds.get(resource.name), resource.name);
    assert.equal(resource.currentSha256, resource.sha256, resource.name);
    assert.equal(resource.publishedSha256, resource.sha256, resource.name);
    assert.equal(resource.servedSha256, resource.sha256, resource.name);
    assert.equal(resource.draftCount, 0, resource.name);
  }
  const phase22BHashes = new Map([
    ["os_/bso/candidate-console.html", "1a35008a974c42e68ac80afedcb53f33dfc3fbf33a641ebea94a384921af1432"],
    ["os_/bso/candidate-console.css", "b222deb57a2eab7d461b8baf2901091fc278a5921de54f198f2e5e0cc009abb3"],
    ["os_/bso/candidate-console.js", "998badeab4e53c0e12bae99a221cf277d9022dc56325190bca33a51303e56709"]
  ]);
  for (const resource of releaseManifest.resources) {
    assert.equal(resource.sha256, phase22BHashes.get(resource.name), resource.name);
    assert.equal(resource.previousSha256, baselineHashes.get(resource.name), resource.name);
  }
  assert.equal(releaseManifest.resources[0].cacheReferences.javascript,
    `candidate-console.js?v=${releaseManifest.resources[2].sha256.slice(0, 12)}`);
  assert.equal(releaseManifest.resources[0].cacheReferences.stylesheet,
    `candidate-console.css?v=${releaseManifest.resources[1].sha256.slice(0, 12)}`);
});

test("Phase 2.2C source and published manifest preserve Phase 2.2B evidence", () => {
  assert.equal(phase22CLocalManifest.scope, "PHASE_2_2C_AUTOMATIC_SLOT_DISCOVERY_UX");
  assert.equal(phase22CLocalManifest.status, "LOCAL_ONLY_NOT_DEPLOYED");
  assert.equal(phase22CLocalManifest.baseline.manifest, "CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_MANIFEST.json");
  assert.equal(phase22CLocalManifest.baseline.releaseStatus, "PUBLISHED");
  assert.equal(phase22CLocalManifest.deployment.eligible, false);
  assert.equal(phase22CLocalManifest.availability.providerOperationalInVerifiedBaseline, false);
  assert.equal(phase22CLocalManifest.availability.onlineTaOnlySupported, false);
  assert.deepEqual(phase22CLocalManifest.resources.map(({ name }) => name), [
    "os_/bso/candidate-console.html",
    "os_/bso/candidate-console.css",
    "os_/bso/candidate-console.js"
  ]);
  const phase22BResources = new Map(releaseManifest.resources.map((resource) =>
    [resource.name, resource.sha256]));
  const phase22CResources = new Map(phase22CReleaseManifest.resources.map((resource) =>
    [resource.name, resource.sha256]));
  for (const resource of phase22CLocalManifest.resources) {
    assert.equal(resource.sha256, phase22CResources.get(resource.name), resource.name);
    assert.equal(resource.previousSha256, phase22BResources.get(resource.name), resource.name);
  }
  assert.equal(phase22CLocalManifest.resources[0].cacheReferences.javascript,
    `candidate-console.js?v=${phase22CLocalManifest.resources[2].sha256.slice(0, 12)}`);
  assert.equal(phase22CLocalManifest.resources[0].cacheReferences.stylesheet,
    `candidate-console.css?v=${phase22CLocalManifest.resources[1].sha256.slice(0, 12)}`);
  assert.equal(phase22CLocalManifest.uiContract.availabilityAutomaticallyDebounced, true);
  assert.equal(phase22CLocalManifest.uiContract.confirmBookingEnabled, false);
  assert.equal(phase22CLocalManifest.uiContract.onlineScheduleWritesEnabled, false);
  assert.equal(phase22CLocalManifest.uiContract.manualSchedulingPreserved, true);
  assert.equal(phase22CReleaseManifest.scope, "PHASE_2_2C_AUTOMATIC_SLOT_DISCOVERY_UI_ONLY");
  assert.equal(phase22CReleaseManifest.status, "PUBLISHED");
  assert.equal(phase22CReleaseManifest.sourceManifest, "CANDIDATE_CONSOLE_PHASE_2_2C_LOCAL_MANIFEST.json");
  assert.equal(phase22CReleaseManifest.ancestor.manifest,
    "CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_MANIFEST.json");
  assert.equal(phase22CReleaseManifest.preflight.deployerCompatibility,
    "SUPPORTED_PHASE_2_2C_MANIFEST");
  assert.equal(phase22CReleaseManifest.preflight.publisherCoordination,
    "OWNER_ATTESTED_FOR_CURRENT_EXECUTION");
  assert.equal(phase22CReleaseManifest.deployment.readyForDeployment, false);
  assert.equal(phase22CReleaseManifest.deployment.patchesDispatched, 3);
  assert.equal(phase22CReleaseManifest.deployment.publishXmlDispatched, 1);
  assert.equal(phase22CReleaseManifest.deployment.writesPerformed, true);
  assert.equal(phase22CReleaseManifest.publication.result, "PUBLISHED_AND_INDEPENDENTLY_VERIFIED");
  assert.equal(phase22CReleaseManifest.publication.ownerBrowserAcceptance, "PENDING");
  assert.deepEqual(phase22CReleaseManifest.resources.map(({ name }) => name),
    phase22CLocalManifest.resources.map(({ name }) => name));
  for (const [index, resource] of phase22CReleaseManifest.resources.entries()) {
    assert.equal(resource.sha256, phase22CLocalManifest.resources[index].sha256, resource.name);
    assert.equal(resource.webResourceId, phase22CLocalManifest.baseline.resources[index].webResourceId,
      resource.name);
  }
});

test("Phase 2.2C polish manifest remains pinned to the published release", () => {
  assert.equal(polishManifest.status, "LOCAL_ONLY_NOT_DEPLOYED");
  assert.equal(polishManifest.deployment.eligible, false);
  assert.equal(polishManifest.deployment.helperCompatibility, "SUPPORTED_PHASE_2_2C_POLISH_MANIFEST");
  assert.equal(polishManifest.ancestorManifest, "CANDIDATE_CONSOLE_PHASE_2_2C_RELEASE_MANIFEST.json");
  assert.deepEqual(polishManifest.resources.map(({ name }) => name),
    polishReleaseManifest.publication.resources.map(({ name }) => name));
  for (const [index, resource] of polishManifest.resources.entries()) {
    const published = polishReleaseManifest.publication.resources[index];
    assert.equal(resource.sha256, published.sha256, resource.name);
  }
});

test("Phase 2.2D historical pins remain intact and current source stays deployment-ineligible", () => {
  assert.equal(phase22DLocalManifest.status, "LOCAL_ONLY_NOT_DEPLOYED");
  assert.equal(phase22DLocalManifest.deployment.eligible, false);
  assert.equal(phase22DLocalManifest.ancestorManifest, "CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_RELEASE_MANIFEST.json");
  assert.deepEqual(phase22DLocalManifest.resources.map(({ name }) => name),
    polishManifest.resources.map(({ name }) => name));
  assert.deepEqual(phase22DLocalManifest.resources.map(({ sha256 }) => sha256), [
    "5b04b546afd835f798c6b1cd0a4b8ba876f27df97573c6c91060aeb200ce6324",
    "c6a22d22af4213cc1a50ec9deb0546603feb4c4eb5be9a501d70b25c98c7c0aa",
    "de47a76594281b84ae56005fd1227d4de209a77cea903eeab1d96cbf107703a6"
  ]);
  assert.equal(combinedSourceManifest.deploymentEligible, false);
  assert.equal(syntheticListLocalManifest.deploymentEligible, false);
  assert.equal(syntheticListLocalManifest.ancestorManifest, "P0_RUNTIME_COMBINED_SOURCE_MANIFEST.json");
  for (const [index, resource] of phase22DLocalManifest.resources.entries()) {
    const ancestor = polishManifest.resources[index];
    assert.equal(resource.webResourceId, ancestor.webResourceId);
    assert.equal(resource.previousSha256, ancestor.sha256);
    const current = crypto.createHash("sha256")
      .update(fs.readFileSync(path.join(resourceDirectory, path.basename(resource.name)))).digest("hex");
    assert.notEqual(current, resource.sha256, "new local source must not masquerade as the historical pin");
  }
  for (const [index, key] of [[1, "stylesheet"], [2, "javascript"]]) {
    const resource = phase22DLocalManifest.resources[index];
    const current = crypto.createHash("sha256")
      .update(fs.readFileSync(path.join(resourceDirectory, path.basename(resource.name)))).digest("hex");
    const historicalReference = `${path.basename(resource.name)}?v=${resource.sha256.slice(0, 12)}`;
    assert.equal(phase22DLocalManifest.resources[0].cacheReferences[key], historicalReference);
    assert.ok(html.includes(`${path.basename(resource.name)}?v=${current.slice(0, 12)}`));
  }
});

test("NORMAL scheduling defaults assigned TA with minute inputs and verified availability gating", () => {
  const ui = harness();
  ui.context.showSchedulingPanel();
  assert.equal(ui.element("scheduling-ta").value, ui.taId);
  assert.equal(ui.element("scheduling-location-label").textContent, "Meeting Room");
  assert.equal(ui.element("scheduling-location-field").hidden, true);
  assert.equal(ui.element("scheduling-location").required, false);
  assert.equal(ui.element("scheduling-availability").hidden, false);
  assert.equal(ui.element("scheduling-time-selection-mode-field").hidden, false);
  assert.equal(ui.element("scheduling-time-selection-mode").value, "windows");
  assert.equal(ui.element("save-schedule").textContent, "Validate & Confirm");
  assert.equal(ui.element("scheduling-slots-field").hidden, true);
  assert.equal(ui.element("scheduling-common-window-field").hidden, false);
  assert.equal(ui.element("scheduling-common-windows").children.length, 0);
  assert.equal(ui.element("scheduling-booking-confirm").disabled, true);
  for (const id of ["scheduling-time", "scheduling-end-time"]) {
    assert.equal(ui.element(id).disabled, false);
    assert.equal(ui.element(id).required, true);
    assert.equal(ui.element(`${id}-field`).hidden, false);
  }
  for (const busy of [true, false, false]) {
    ui.context.setBusy(busy);
    assert.equal(ui.element("save-schedule").disabled, true);
  }
  assert.equal(ui.requests.length, 0);
});

function readySelection(ui) {
  const date = new Date(Date.now() + 2 * 86400000);
  while ([0, 6].includes(date.getUTCDay())) date.setUTCDate(date.getUTCDate() + 1);
  setInterviewType(ui, "offline");
  ui.element("scheduling-date").value = date.toISOString().slice(0, 10);
  ui.element("scheduling-location").value = "eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee";
  ui.element("scheduling-ta").value = ui.taId;
  ui.element("scheduling-location").options.push({
    value: "eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee", disabled: false
  });
  ui.element("scheduling-ta").options.push({ value: ui.taId, disabled: false });
  ui.context.round1Availability.providerOperational = true;
  ui.context.round1Availability.availabilityRequestEnabled = true;
  return ui.context.round1Selection();
}

function setInterviewType(ui, type) {
  ui.element("scheduling-interview-type-online").checked = type === "online";
  ui.element("scheduling-interview-type-offline").checked = type === "offline";
}

function envelope(selection, correlationId, slots = true) {
  const now = Date.now();
  const stamp = (value) => value.replace(/\.(\d{3})Z$/, (_, fraction) => `.${fraction}0000Z`);
  const commonStart = stamp(selection.startUtc);
  const commonEnd = stamp(selection.endUtc);
  const detailState = slots ? "Free" : "Unknown";
  const requestedCalendars = [{ role: "TA", referenceId: selection.taId }];
  if (selection.interviewType === "offline") {
    requestedCalendars.push({ role: "Room", referenceId: selection.roomId });
  }
  const calendars = requestedCalendars.map((calendar) => ({
    ...calendar,
    intervals: [{ startUtc: commonStart, endUtc: commonEnd, state: detailState }]
  }));
  const windows = slots ? [{
    startUtc: commonStart, endUtc: commonEnd, evidenceCorrelationId: correlationId
  }] : [];
  const { startUtc, endUtc, ...contextSelection } = selection;
  return { schemaVersion: 2, state: "Ready", queryId: correlationId, ...contextSelection, correlationId,
    interviewType: selection.interviewType === "online" ? "Online" : "Offline",
    timeZone: "SE Asia Standard Time", requestedCalendars,
    coverageStatus: "Complete", providerStatus: "VerifiedFreeBusy",
    evidenceId: "ffffffff-ffff-4fff-8fff-ffffffffffff",
    observedAtUtc: stamp(new Date(now - 1000).toISOString()),
    expiresAtUtc: stamp(new Date(now + 60000).toISOString()),
    windows, calendars };
}

test("provider-backed response renders common windows, supports exact minute inputs and expires fail-closed", async () => {
  const ui = harness();
  readySelection(ui);
  ui.context.round1Availability.providerOperational = false;
  ui.context.reply = (_, inputs, correlationId) => envelope(ui.context.round1Selection(), correlationId);
  await ui.context.checkRound1Availability();
  assert.equal(ui.element("save-schedule").disabled, true);
  const availableButton = ui.element("scheduling-common-windows").children.find((button) => !button.disabled);
  assert.ok(availableButton);
  assert.match(availableButton.textContent, /^09:00-17:00 \(480 min free; 30 min interview\)$/);
  availableButton.dispatch("click");
  assert.equal(ui.element("scheduling-time").value, "09:00");
  assert.equal(ui.element("scheduling-end-time").value, "09:30");
  assert.equal(ui.element("save-schedule").disabled, true);
  assert.equal(ui.element("scheduling-booking-confirm").disabled, true);
  await ui.context.createSchedule({ preventDefault() {} });
  assert.equal(ui.requests.length, 0);
  ui.timers.at(-1)();
  assert.equal(ui.element("save-schedule").disabled, true);
  assert.equal(ui.context.round1Availability.evidence, null);
  assert.match(ui.element("scheduling-availability-status").textContent, /expired/);
});

test("15-minute mode offers only complete verified starts and keeps selection contiguous", async () => {
  const ui = harness();
  const selection = readySelection(ui);
  const stamp = (value) => value.replace(/\.(\d{3})Z$/, (_, fraction) => `.${fraction}0000Z`);
  const coverageStart = stamp(selection.startUtc);
  const coverageEnd = stamp(selection.endUtc);
  const start = stamp(new Date(`${selection.date}T10:07:00+07:00`).toISOString());
  const end = stamp(new Date(`${selection.date}T11:00:00+07:00`).toISOString());
  ui.context.reply = (_, _inputs, correlationId) => {
    const data = envelope(selection, correlationId, false);
    return {
      ...data,
      windows: [{ startUtc: start, endUtc: end, evidenceCorrelationId: correlationId }],
      calendars: data.calendars.map((calendar) => ({
        ...calendar,
        intervals: [
          { startUtc: coverageStart, endUtc: start, state: "Unknown" },
          { startUtc: start, endUtc: end, state: "Free" },
          { startUtc: end, endUtc: coverageEnd, state: "Unknown" }
        ]
      }))
    };
  };
  await ui.context.checkRound1Availability();
  ui.element("scheduling-time-selection-mode").value = "slots";
  ui.context.round1TimeSelectionModeChanged();
  const buttons = ui.element("scheduling-available-slots").children;
  assert.deepEqual(buttons.map((button) => button.textContent), [
    "10:15-10:45 (30 min)", "10:30-11:00 (30 min)"
  ]);
  assert.equal(ui.element("scheduling-time").readOnly, true);
  assert.equal(ui.element("scheduling-end-time").readOnly, true);
  buttons[0].dispatch("click");
  assert.equal(ui.element("scheduling-time").value, "10:15");
  assert.equal(ui.element("scheduling-end-time").value, "10:45");
  assert.equal(ui.context.round1SelectedInterval().durationMinutes, 30);
});

test("Common Free Windows keeps arbitrary minute inputs unrounded", async () => {
  const ui = harness();
  const selection = readySelection(ui);
  ui.context.reply = (_, _inputs, correlationId) => envelope(selection, correlationId);
  await ui.context.checkRound1Availability();
  ui.element("scheduling-time-selection-mode").value = "windows";
  ui.context.round1TimeSelectionModeChanged();
  ui.element("scheduling-time").value = "10:07";
  ui.element("scheduling-end-time").value = "10:37";
  ui.context.round1TimeInputChanged();
  const interval = ui.context.round1SelectedInterval();
  assert.equal(interval.startUtc, `${selection.date}T03:07:00.000Z`);
  assert.equal(interval.endUtc, `${selection.date}T03:37:00.000Z`);
  assert.equal(ui.element("scheduling-time").readOnly, false);
  assert.equal(ui.element("scheduling-end-time").readOnly, false);
});

test("TA, room and date changes invalidate evidence and schedule a fresh automatic check", async () => {
  for (const id of ["scheduling-ta", "scheduling-location", "scheduling-date"]) {
    const ui = harness();
    const selection = readySelection(ui);
    ui.context.reply = (_, _inputs, correlationId) => envelope(ui.context.round1Selection(), correlationId);
    await ui.context.checkRound1Availability();
    assert.ok(ui.context.round1Availability.evidence, id);

    if (id === "scheduling-date") {
      const next = new Date(`${selection.date}T12:00:00+07:00`);
      do { next.setUTCDate(next.getUTCDate() + 1); }
      while ([0, 6].includes(next.getUTCDay()));
      ui.element(id).value = next.toISOString().slice(0, 10);
    } else {
      const nextId = id === "scheduling-ta"
        ? "ffffffff-ffff-4fff-8fff-ffffffffffff"
        : "eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeef";
      ui.element(id).options.push({ value: nextId, disabled: false });
      ui.element(id).value = nextId;
    }

    const before = ui.reads.filter(([action]) => action === "GetRound1Availability").length;
    ui.context.round1SelectionChanged();
    assert.equal(ui.context.round1Availability.evidence, null, id);
    assert.equal(ui.element("scheduling-time").value, "", id);
    assert.equal(ui.timerRecords.at(-1).delay, 300, id);
    await ui.fireTimer(300);
    assert.equal(ui.reads.filter(([action]) => action === "GetRound1Availability").length, before + 1, id);
    assert.ok(ui.context.round1Availability.evidence, id);
  }
});

test("loading, no-slots, provider-error and late-response states fail closed", async () => {
  const ui = harness();
  const selection = readySelection(ui);
  let release;
  ui.context.reply = (_, inputs, correlationId) => new Promise((resolve) => {
    release = () => resolve(envelope(selection, correlationId));
  });

  const pending = ui.context.checkRound1Availability();
  assert.equal(ui.element("scheduling-common-windows").children.length, 0);
  assert.match(ui.element("scheduling-availability-status").textContent, /Checking availability/);
  assert.equal(ui.context.round1Availability.state, "Pending");
  assert.equal(ui.element("scheduling-common-windows").children.length, 0);
  ui.element("scheduling-date").value = "";
  ui.context.round1SelectionChanged();
  release();
  await pending;
  assert.equal(ui.context.round1Availability.evidence, null);
  readySelection(ui);
  ui.context.reply = (_, inputs, correlationId) => envelope(ui.context.round1Selection(), correlationId, false);
  await ui.context.checkRound1Availability();
  assert.match(ui.element("scheduling-availability-status").textContent, /no common-free windows/i);
  assert.equal(ui.element("scheduling-common-windows").children.length, 0);
  ui.context.reply = () => { throw new Error("PROVIDER_FAILED"); };
  await ui.context.checkRound1Availability();
  assert.match(ui.element("scheduling-availability-status").textContent, /provider error/);
  assert.equal(ui.context.round1Availability.evidence, null);
  assert.equal(ui.context.round1Availability.state, "Failed");
  assert.equal(ui.element("scheduling-common-windows").children.length, 0);
});

test("Online hides and clears Room, remains non-bookable, and Offline requires Room", async () => {
  const ui = harness();
  readySelection(ui);
  const date = ui.element("scheduling-date").value;
  const ta = ui.element("scheduling-ta").value;
  ui.element("scheduling-location").value = "eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee";
  ui.context.round1Availability.providerOperational = false;
  ui.context.round1Availability.availabilityRequestEnabled = false;
  ui.context.round1InterviewTypeChanged();
  setInterviewType(ui, "online");
  ui.context.round1InterviewTypeChanged();
  assert.equal(ui.element("scheduling-location-field").hidden, true);
  assert.equal(ui.element("scheduling-location").required, false);
  assert.equal(ui.element("scheduling-location").value, "");
  assert.equal(ui.element("scheduling-date").value, date);
  assert.equal(ui.element("scheduling-ta").value, ta);
  assert.equal(ui.context.round1Availability.state, "ProviderUnavailable");
  assert.equal(ui.element("scheduling-booking-confirm").disabled, true);
  const before = ui.reads.filter(([action]) => action === "GetRound1Availability").length;
  await ui.context.checkRound1Availability();
  assert.equal(ui.reads.filter(([action]) => action === "GetRound1Availability").length, before);
  assert.equal(ui.element("scheduling-availability-status").textContent, unavailableMessage);
  setInterviewType(ui, "offline");
  ui.context.round1Availability.availabilityRequestEnabled = true;
  ui.context.round1InterviewTypeChanged();
  assert.equal(ui.element("scheduling-location-field").hidden, false);
  assert.equal(ui.element("scheduling-location").required, true);
  assert.equal(ui.element("scheduling-location").value, "");
  assert.equal(ui.element("scheduling-date").value, date);
  assert.equal(ui.element("scheduling-ta").value, ta);
  assert.equal(ui.context.round1Availability.state, "WaitingForInputs");
});

test("Online submission is rejected before either scheduling write path", async () => {
  const ui = harness();
  readySelection(ui);
  setInterviewType(ui, "online");
  await ui.context.createSchedule({ preventDefault() {} });
  await ui.context.createScheduleThroughCore({ preventDefault() {} });
  assert.equal(ui.requests.length, 0);
  assert.equal(ui.reads.filter(([action]) => action === "GetRound1Availability").length, 0);
  assert.equal(ui.notices.length, 2);
  assert.ok(ui.notices.every(([message]) => /Online scheduling is disabled/.test(message)));
});

test("incomplete availability inputs wait and never schedule a provider request", () => {
  for (const missing of ["scheduling-location", "scheduling-ta"]) {
    const ui = harness();
    readySelection(ui);
    ui.context.round1Availability.availabilityRequestEnabled = true;
    ui.element(missing).value = "";
    ui.context.round1SelectionChanged();
    assert.equal(ui.context.round1Availability.state, "WaitingForInputs", missing);
    assert.equal(ui.timerRecords.some(({ delay }) => delay === 300), false, missing);
    assert.equal(ui.reads.filter(([action]) => action === "GetRound1Availability").length, 0, missing);
    assert.equal(ui.element("scheduling-common-windows").children.length, 0, missing);
  }
});

test("disabled provider reports ProviderUnavailable even before inputs are complete", () => {
  const ui = harness();
  readySelection(ui);
  ui.context.round1Availability.providerOperational = false;
  ui.context.round1Availability.availabilityRequestEnabled = false;
  ui.element("scheduling-ta").value = "";
  ui.context.round1SelectionChanged();
  assert.equal(ui.context.round1Availability.state, "ProviderUnavailable");
  assert.equal(ui.element("scheduling-availability-status").textContent, unavailableMessage);
  assert.equal(ui.timerRecords.some(({ delay }) => delay === 300), false);
  assert.equal(ui.reads.filter(([action]) => action === "GetRound1Availability").length, 0);
  assert.equal(ui.element("scheduling-common-windows").children.length, 0);
});

test("complete Online inputs remain ProviderUnavailable while trusted handoff is disabled", () => {
  const ui = harness();
  readySelection(ui);
  ui.context.round1Availability.providerOperational = false;
  ui.context.round1Availability.availabilityRequestEnabled = false;
  ui.context.round1Availability.availabilityRequestEnabled = false;
  setInterviewType(ui, "online");
  ui.context.round1InterviewTypeChanged();
  const inputs = ui.context.round1AvailabilityInputState();
  assert.equal(inputs.complete, true);
  assert.equal(inputs.interviewType, "online");
  assert.equal(ui.context.round1Availability.state, "ProviderUnavailable");
  assert.equal(ui.timerRecords.some(({ delay }) => delay === 300), false);
  assert.equal(ui.reads.filter(([action]) => action === "GetRound1Availability").length, 0);
});

test("Online availability sends TA-only context and keeps schedule writes disabled", async () => {
  const ui = harness();
  readySelection(ui);
  setInterviewType(ui, "online");
  const selection = ui.context.round1Selection();
  ui.context.reply = (_, _inputs, correlationId) => envelope(selection, correlationId);
  ui.context.round1InterviewTypeChanged();
  await ui.fireTimer(300);
  const request = ui.reads.find(([action]) => action === "GetRound1Availability");
  assert.ok(request);
  assert.equal(request[1].InterviewerId, ui.taId);
  assert.equal(request[1].LocationId, "00000000-0000-0000-0000-000000000000");
  assert.equal(ui.context.round1Availability.state, "Available");
  assert.equal(ui.element("save-schedule").disabled, true);
  assert.equal(ui.element("scheduling-booking-confirm").disabled, true);
});

test("complete Offline inputs debounce an automatic request with a fresh correlation", async () => {
  const ui = harness();
  let selection = readySelection(ui);
  ui.context.reply = (_, _inputs, correlationId) => envelope(selection, correlationId);
  const laterInputs = ui.context.round1AvailabilityInputState();
  assert.equal(laterInputs.complete, true, laterInputs.message);
  ui.context.round1SelectionChanged();
  const firstTimer = ui.timerRecords.at(-1);
  const generation = ui.context.round1Availability.generation;
  const nextDate = new Date(`${selection.date}T12:00:00+07:00`);
  nextDate.setUTCDate(nextDate.getUTCDate() + 1);
  while ([0, 6].includes(nextDate.getUTCDay())) nextDate.setUTCDate(nextDate.getUTCDate() + 1);
  ui.element("scheduling-date").value = nextDate.toISOString().slice(0, 10);
  selection = ui.context.round1Selection();
  ui.context.round1SelectionChanged();
  assert.ok(ui.context.round1Availability.generation > generation);
  assert.ok(ui.clearedTimers.has(firstTimer.id));
  assert.equal(ui.reads.filter(([action]) => action === "GetRound1Availability").length, 0);
  await firstTimer.fn();
  assert.equal(ui.reads.filter(([action]) => action === "GetRound1Availability").length, 0);
  await ui.fireTimer(300);
  const requests = ui.reads.filter(([action]) => action === "GetRound1Availability");
  assert.equal(requests.length, 1);
  assert.equal(requests[0][1].StartAt, selection.startUtc);
  assert.equal(ui.context.round1Availability.state, "Available");
  assert.equal(ui.context.round1Availability.correlationId, requests[0][2]);
  const firstCorrelation = requests[0][2];
  const laterDate = new Date(`${selection.date}T12:00:00+07:00`);
  laterDate.setUTCDate(laterDate.getUTCDate() + 1);
  while ([0, 6].includes(laterDate.getUTCDay())) laterDate.setUTCDate(laterDate.getUTCDate() + 1);
  ui.element("scheduling-date").value = laterDate.toISOString().slice(0, 10);
  selection = ui.context.round1Selection();
  const updatedInputs = ui.context.round1AvailabilityInputState();
  assert.equal(updatedInputs.complete, true, updatedInputs.message);
  ui.context.round1SelectionChanged();
  assert.ok(ui.timerRecords.some((timer) => timer.delay === 300 && !timer.fired &&
    !ui.clearedTimers.has(timer.id)));
  await ui.fireTimer(300);
  const refreshedRequests = ui.reads.filter(([action]) => action === "GetRound1Availability");
  assert.equal(refreshedRequests.length, 2);
  assert.notEqual(refreshedRequests[1][2], firstCorrelation);
});

test("ProviderUnavailable never invokes the provider for complete Offline inputs", () => {
  const ui = harness();
  readySelection(ui);
  ui.context.round1Availability.providerOperational = false;
  ui.context.round1Availability.availabilityRequestEnabled = false;
  assert.equal(ui.context.round1AvailabilityInputState().complete, true);
  ui.context.round1SelectionChanged();
  assert.equal(ui.context.round1Availability.state, "ProviderUnavailable");
  assert.equal(ui.element("scheduling-availability-status").textContent, unavailableMessage);
  assert.equal(ui.timerRecords.some(({ delay }) => delay === 300), false);
  assert.equal(ui.reads.filter(([action]) => action === "GetRound1Availability").length, 0);
  assert.equal(ui.element("scheduling-common-windows").children.length, 0);
  assert.equal(ui.element("scheduling-booking-confirm").disabled, true);
});

test("availability coverage is a weekday business-hours range with no fixed visual grid", () => {
  const ui = harness();
  const coverage = ui.context.round1CoverageInterval("2026-11-23");
  assert.equal(coverage.length, 1);
  assert.equal(new Date(coverage[0].startUtc).toISOString(), "2026-11-23T02:00:00.000Z");
  assert.equal(new Date(coverage[0].endUtc).toISOString(), "2026-11-23T10:00:00.000Z");
  assert.equal(ui.context.round1CoverageInterval("2026-11-21").length, 0);
  assert.equal(ui.context.round1CoverageInterval("2026-02-31").length, 0);
  assert.doesNotMatch(html, /round1-slot-grid|30-minute time blocks/);
});

test("selectable common windows use exact detailed Free evidence; unknown intervals stay blocked", async () => {
  const ui = harness();
  const selection = readySelection(ui);
  const stamp = (value) => value.replace(/\.(\d{3})Z$/, (_, fraction) => `.${fraction}0000Z`);
  const start = stamp(new Date(`${selection.date}T10:00:00+07:00`).toISOString());
  const split = stamp(new Date(`${selection.date}T10:15:00+07:00`).toISOString());
  const end = stamp(new Date(`${selection.date}T11:00:00+07:00`).toISOString());
  const coverageStart = stamp(selection.startUtc);
  const coverageEnd = stamp(selection.endUtc);
  const intervals = [
    { startUtc: coverageStart, endUtc: start, state: "Unknown" },
    { startUtc: start, endUtc: split, state: "Free" },
    { startUtc: split, endUtc: end, state: "Free" },
    { startUtc: end, endUtc: coverageEnd, state: "Unknown" }
  ];
  ui.context.reply = (_, inputs, correlationId) => {
    const data = envelope(selection, correlationId, false);
    return {
      ...data,
      windows: [{ startUtc: start, endUtc: end, evidenceCorrelationId: correlationId }],
      calendars: data.calendars.map((calendar) => ({ ...calendar, intervals }))
    };
  };
  await ui.context.checkRound1Availability();
  const buttons = ui.element("scheduling-common-windows").children;
  assert.equal(buttons.length, 1);
  assert.match(buttons[0].textContent, /^10:00-11:00 \(60 min free; 30 min interview\)$/);
  assert.equal(ui.element("scheduling-calendar-details").hidden, false);
  assert.equal(ui.element("scheduling-calendar-details").children[0].children[1].children.length, 4);
  assert.equal(ui.context.round1Availability.state, "Available");
  buttons[0].dispatch("click");
  assert.equal(ui.element("scheduling-time").value, "10:00");
  assert.equal(ui.element("scheduling-end-time").value, "10:30");
  ui.element("scheduling-time").value = "09:00";
  ui.element("scheduling-end-time").value = "09:30";
  ui.context.round1TimeInputChanged();
  assert.equal(ui.context.round1SelectedInterval(), null);
  assert.match(ui.element("scheduling-validation-status").textContent, /Busy, Unknown/);
  assert.equal(ui.element("scheduling-booking-confirm").disabled, true);
});

test("adjacent detailed intervals remain distinct while common-free windows merge", async () => {
  const ui = harness();
  const selection = readySelection(ui);
  ui.context.reply = (_, _inputs, correlationId) => {
    const data = envelope(selection, correlationId, false);
    const stamp = (value) => value.replace(/\.(\d{3})Z$/, (_, fraction) => `.${fraction}0000Z`);
    const coverageStart = stamp(selection.startUtc);
    const first = stamp(new Date(`${selection.date}T10:00:00+07:00`).toISOString());
    const middle = stamp(new Date(`${selection.date}T10:15:00+07:00`).toISOString());
    const end = stamp(new Date(`${selection.date}T11:00:00+07:00`).toISOString());
    const coverageEnd = stamp(selection.endUtc);
    const taIntervals = [
      { startUtc: coverageStart, endUtc: first, state: "Busy" },
      { startUtc: first, endUtc: middle, state: "Free" },
      { startUtc: middle, endUtc: end, state: "Free" },
      { startUtc: end, endUtc: coverageEnd, state: "Tentative" }
    ];
    const roomIntervals = [
      { startUtc: coverageStart, endUtc: first, state: "Unknown" },
      { startUtc: first, endUtc: end, state: "Free" },
      { startUtc: end, endUtc: coverageEnd, state: "Busy" }
    ];
    return { ...data, windows: [{ startUtc: first, endUtc: end,
      evidenceCorrelationId: correlationId }],
    calendars: data.calendars.map((calendar) => ({ ...calendar,
      intervals: calendar.role === "TA" ? taIntervals : roomIntervals })) };
  };
  await ui.context.checkRound1Availability();
  const buttons = ui.element("scheduling-common-windows").children;
  assert.equal(buttons.length, 1);
  assert.match(buttons[0].textContent, /^10:00-11:00/);
  const taDetail = ui.element("scheduling-calendar-details").children[0].children[1];
  assert.equal(taDetail.children.length, 4);
  assert.deepEqual(taDetail.children.slice(1, 3).map((item) => item.dataset.state), ["Free", "Free"]);
  const evidence = ui.context.round1Availability.evidence;
  assert.throws(() => ui.context.validateRound1Availability(
    { ...evidence, expiresAtUtc: new Date(Date.now() - 1).toISOString().replace(/\.(\d{3})Z$/, (_, fraction) => `.${fraction}0000Z`) }, selection,
    evidence.correlationId), /AVAILABILITY_EVIDENCE_INVALID/);
});

test("Busy and Unknown provider results never expose selectable slots", async () => {
  for (const state of ["Busy", "Unknown"]) {
    const ui = harness();
    const selection = readySelection(ui);
    ui.context.reply = (_, _inputs, correlationId) => ({
      schemaVersion: 2, state, queryId: correlationId, correlationId, ...selection, windows: []
    });
    await ui.context.checkRound1Availability();
    assert.equal(ui.context.round1Availability.state, state);
    assert.equal(ui.context.round1Availability.evidence, null);
    assert.equal(ui.element("scheduling-common-windows").children.length, 0);
  }
});

test("type, date, Room and TA changes invalidate evidence and clear selected slots", async () => {
  const mutations = [
    (ui) => {
      setInterviewType(ui, "online");
      ui.context.round1InterviewTypeChanged();
    },
    (ui) => {
      const nextDate = new Date(`${ui.element("scheduling-date").value}T12:00:00+07:00`);
      nextDate.setUTCDate(nextDate.getUTCDate() + 1);
      ui.element("scheduling-date").value = nextDate.toISOString().slice(0, 10);
      ui.context.round1SelectionChanged();
    },
    (ui) => {
      ui.element("scheduling-location").value = "ffffffff-ffff-4fff-8fff-ffffffffffff";
      ui.context.round1SelectionChanged();
    },
    (ui) => {
      ui.element("scheduling-ta").value = "99999999-9999-4999-8999-999999999999";
      ui.context.round1SelectionChanged();
    }
  ];
  for (const mutate of mutations) {
    const ui = harness();
    readySelection(ui);
    ui.context.reply = (_, inputs, correlationId) => envelope(ui.context.round1Selection(), correlationId);
    await ui.context.checkRound1Availability();
    ui.element("scheduling-time").value = "09:00";
    ui.element("scheduling-end-time").value = "09:30";
    const generation = ui.context.round1Availability.generation;
    mutate(ui);
    assert.ok(ui.context.round1Availability.generation > generation);
    assert.equal(ui.context.round1Availability.evidence, null);
    assert.equal(ui.context.round1Availability.correlationId, null);
    assert.equal(ui.element("scheduling-time").value, "");
    assert.equal(ui.element("scheduling-common-windows").children.length, 0);
    assert.equal(ui.element("scheduling-booking-confirm").disabled, true);
  }
});

test("async availability polls one correlated request until Ready", async () => {
  const ui = harness();
  const selection = readySelection(ui);
  const requests = [];
  ui.context.reply = (action, inputs, correlationId) => {
    requests.push({ action, inputs, correlationId });
    return requests.length === 1
      ? { schemaVersion: 2, state: "Pending", queryId: correlationId, windows: [] }
      : envelope(selection, correlationId);
  };
  await ui.context.checkRound1Availability();
  assert.equal(requests.length, 2);
  assert.ok(requests.every((request) => request.action === "GetRound1Availability"));
  assert.equal(requests[0].correlationId, requests[1].correlationId);
  assert.equal(ui.context.round1Availability.evidence.queryId, requests[0].correlationId);
  assert.ok(ui.element("scheduling-common-windows").children.length > 0);
});

test("async availability displays provider failures and bounds Pending polling", async () => {
  for (const state of ["Failed", "Expired"]) {
    const ui = harness();
    readySelection(ui);
    ui.context.reply = (_, inputs, correlationId) => ({
      schemaVersion: 2, state, queryId: correlationId,
      errorCode: "AVAILABILITY_RESULT_UNTRUSTED", windows: []
    });
    await ui.context.checkRound1Availability();
    assert.equal(ui.context.round1Availability.evidence, null);
    assert.match(ui.element("scheduling-availability-status").textContent,
      state === "Failed" ? /AVAILABILITY_RESULT_UNTRUSTED/ : /expired/);
  }

  const pending = harness();
  readySelection(pending);
  const requests = [];
  pending.context.reply = (_, inputs, correlationId) => {
    requests.push(correlationId);
    return { schemaVersion: 2, state: "Pending", queryId: correlationId, windows: [] };
  };
  await pending.context.checkRound1Availability();
  assert.equal(requests.length, 60);
  assert.ok(requests.every((correlationId) => correlationId === requests[0]));
  assert.match(pending.element("scheduling-availability-status").textContent, /timed out/);
  assert.equal(pending.context.round1Availability.evidence, null);
});

test("Room/Date/TA changes do not discard an in-flight capability response for the same Candidate", async () => {
  const ui = harness();
  let release;
  ui.context.reply = () => new Promise((resolve) => { release = resolve; });
  const pending = ui.context.loadRound1SchedulingCapabilities();
  ui.context.round1SelectionChanged();
  release({ schemaVersion: 1, providerOperational: false,
    availabilityRequestEnabled: false, manualSchedulingOperational: true });
  await pending;
  readySelection(ui);
  ui.context.updateRound1AvailabilityControls();
  ui.context.round1SelectionChanged();
  assert.equal(ui.timerRecords.some(({ delay }) => delay === 300), true);
});

test("strict availability evidence rejects stale, mismatched, malformed and incomplete windows", () => {
  const ui = harness();
  const selection = readySelection(ui), correlationId = ui.context.newCorrelationId();
  const stamp = (value) => value.replace(/\.(\d{3})Z$/, (_, fraction) => `.${fraction}0000Z`);
  const invalid = [
    { ...envelope(selection, correlationId), roomId: ui.taId },
    { ...envelope(selection, correlationId), expiresAtUtc: stamp(new Date(Date.now() - 1).toISOString()) },
    { ...envelope(selection, correlationId), correlationId: ui.taId },
    { ...envelope(selection, correlationId), interviewType: "Online" },
    { ...envelope(selection, correlationId), requestedCalendars: [{ role: "TA", referenceId: ui.taId }] },
    { ...envelope(selection, correlationId), coverageStatus: "Partial" },
    { ...envelope(selection, correlationId), providerStatus: "SuggestionsOnly" },
    { ...envelope(selection, correlationId), intervals: [] },
    { ...envelope(selection, correlationId), windows: [{ ...envelope(selection, correlationId).windows[0],
      endUtc: stamp(new Date(Date.parse(selection.startUtc) + 900000).toISOString()) }] }
  ];
  const unverifiedSlot = envelope(selection, correlationId);
  unverifiedSlot.calendars[0].intervals[0].state = "Unknown";
  invalid.push(unverifiedSlot);
  const overlapping = envelope(selection, correlationId);
  overlapping.windows.push(overlapping.windows[0]);
  invalid.push(overlapping);
  for (const data of invalid) {
    assert.throws(() => ui.context.validateRound1Availability(data, selection, correlationId), /AVAILABILITY_/);
  }
});

test("confirmed save sends exact refs, derived times and Notes, then verifies readback before one dialog", async () => {
  const ui = harness();
  const selection = readySelection(ui);
  const availabilityRequests = [];
  ui.context.reply = (action, inputs, correlationId) => {
    availabilityRequests.push({ action, inputs, correlationId });
    return envelope(selection, correlationId);
  };
  await ui.context.checkRound1Availability();
  const slot = {
    startUtc: new Date(`${selection.date}T09:00:00+07:00`).toISOString(),
    endUtc: new Date(`${selection.date}T09:30:00+07:00`).toISOString()
  };
  ui.element("scheduling-time").value = "09:00";
  ui.element("scheduling-end-time").value = "09:30";
  ui.context.round1TimeInputChanged();
  ui.element("scheduling-notes").value = "Synthetic <safe> notes";
  ui.context.invokeCandidateCore = async (action, inputs, correlationId) => {
    ui.requests.push({ action, inputs, correlationId });
    return { result: { ResultCode: "Applied", CurrentStatus: 100010003, StatusHistoryId: ui.taId } };
  };
  ui.context.refreshCoreCandidate = async () => {
    ui.context.selectedCandidate.os_sr_cand_stat = 100010003;
    ui.context.scheduleRows = [{
      _os_sr_intv_ta_value: selection.taId, _os_sr_intv_loc_value: selection.roomId,
      os_sr_intv_strt: slot.startUtc, os_sr_intv_end: slot.endUtc, os_sr_intv_nts: "Synthetic <safe> notes"
    }];
  };
  await ui.context.createSchedule({ preventDefault() {} });
  assert.equal(ui.requests.length, 1);
  assert.equal(availabilityRequests.length, 2);
  assert.notEqual(availabilityRequests[0].correlationId, availabilityRequests[1].correlationId);
  assert.equal(ui.requests[0].correlationId, availabilityRequests[1].correlationId);
  assert.equal(ui.requests[0].inputs.Notes, "Synthetic <safe> notes");
  assert.equal(ui.requests[0].inputs.StartAt, slot.startUtc);
  assert.equal(ui.requests[0].inputs.InterviewerId, selection.taId);
  assert.equal(ui.requests[0].inputs.LocationId, selection.roomId);
  assert.deepEqual(ui.dialogs, ["Schedule saved successfully."]);
  await ui.context.createSchedule({ preventDefault() {} });
  assert.equal(ui.requests.length, 1);
  assert.equal(ui.dialogs.length, 1);
});

test("HTTP failure or mismatched persisted schedule never shows success and blocks blind resubmission", async () => {
  for (const failedResponse of [true, false]) {
    const ui = harness();
    const selection = readySelection(ui);
    ui.context.reply = (_, inputs, correlationId) => envelope(selection, correlationId);
    await ui.context.checkRound1Availability();
    ui.element("scheduling-time").value = "09:00";
    ui.element("scheduling-end-time").value = "09:30";
    ui.context.round1TimeInputChanged();
    ui.context.invokeCandidateCore = async (_action, _inputs, _correlationId, onDispatch) => {
      onDispatch();
      if (failedResponse) throw new Error("HTTP_ERROR");
      return { result: { CurrentStatus: 100010003, StatusHistoryId: ui.taId } };
    };
    await ui.context.createSchedule({ preventDefault() {} });
    assert.equal(ui.dialogs.length, 0);
    assert.equal(ui.context.scheduleRetryBlockedCandidateId, selection.candidateId);
    assert.equal(ui.element("save-schedule").disabled, true);
  }
});

test("forced NORMAL Core or DEV-fallback form submission cannot bypass unavailable evidence", async () => {
  const ui = harness();
  ui.element("scheduling-time").value = "09:00";
  ui.element("scheduling-end-time").value = "09:30";
  ui.element("scheduling-time").value = "09:00";
  ui.element("scheduling-end-time").value = "09:30";
  for (const handler of ["createSchedule", "createScheduleThroughCore"]) {
    let prevented = false;
    await ui.context[handler]({ preventDefault() { prevented = true; } });
    assert.equal(prevented, true);
  }
  assert.equal(ui.requests.length, 0);
  assert.equal(ui.notices.length, 2);
  assert.ok(ui.notices.every(([message, error]) => error && message.startsWith("Schedule not saved.")));
});

test("SingleUserDev retains the existing manual scheduling controls", () => {
  const ui = harness(true);
  ui.context.showSchedulingPanel();
  assert.equal(ui.element("save-schedule").disabled, true);
  setInterviewType(ui, "offline");
  ui.context.round1InterviewTypeChanged();
  assert.equal(ui.element("scheduling-availability").hidden, true);
  assert.equal(ui.element("scheduling-common-window-field").hidden, true);
  assert.equal(ui.element("scheduling-dev-note").hidden, false);
  assert.equal(ui.element("scheduling-location-label").textContent, "Meeting Room");
  assert.equal(ui.element("scheduling-location-field").hidden, false);
  assert.equal(ui.element("scheduling-location").required, true);
  assert.equal(ui.element("save-schedule").disabled, false);
  for (const id of ["scheduling-time", "scheduling-end-time"]) {
    assert.equal(ui.element(id).disabled, false);
    assert.equal(ui.element(id).required, true);
    assert.equal(ui.element(`${id}-field`).hidden, false);
  }
  assert.equal(ui.element("save-schedule").disabled, false);
  assert.equal(ui.requests.length, 0);
});

test("non-synthetic configured mode cannot bypass the NORMAL availability gate", async () => {
  const ui = harness();
  ui.context.referenceMode = "CONFIGURED";
  await ui.context.createSchedule({ preventDefault() {} });
  ui.context.setBusy(false);
  assert.equal(ui.element("save-schedule").disabled, true);
  assert.equal(ui.requests.length, 0);
  assert.equal(ui.notices.length, 1);
});

test("manual fallback requires verified capability, explicit method and future SE Asia inputs", async () => {
  const ui = harness();
  readySelection(ui);
  ui.context.round1Availability.providerOperational = false;
  ui.context.round1Availability.availabilityRequestEnabled = false;
  ui.element("scheduling-method").value = "manual";
  ui.context.round1SchedulingMethodChanged();
  ui.element("scheduling-time").value = "09:00";
  ui.element("scheduling-end-time").value = "10:00";
  ui.context.updateRound1AvailabilityControls();
  assert.equal(ui.element("save-schedule").disabled, true);
  await ui.context.loadRound1SchedulingCapabilities();
  assert.equal(ui.element("scheduling-manual-warning").hidden, false);
  assert.equal(ui.element("scheduling-availability").hidden, true);
  assert.equal(ui.element("scheduling-common-window-field").hidden, true);
  assert.equal(ui.element("scheduling-time").required, true);
  assert.equal(ui.element("save-schedule").disabled, false);
  assert.equal(ui.context.round1Availability.debounceTimer, null);
  assert.equal(ui.context.round1Availability.evidence, null);
  assert.equal(ui.context.manualRound1Selection().startUtc,
    `${ui.element("scheduling-date").value}T02:00:00.000Z`);
  ui.element("scheduling-end-time").value = "08:30";
  ui.context.updateRound1AvailabilityControls();
  assert.equal(ui.element("save-schedule").disabled, true);
  await ui.context.createSchedule({ preventDefault() {} });
  assert.equal(ui.requests.length, 0);
  ui.element("scheduling-method").value = "automatic";
  ui.context.round1SchedulingMethodChanged();
  assert.equal(ui.element("scheduling-time").value, "");
  assert.equal(ui.element("scheduling-time").disabled, false);
  assert.equal(ui.element("save-schedule").disabled, true);
});

test("manual Save uses a distinct action, preserves Notes and confirms persistence before success", async () => {
  const ui = harness();
  const selection = readySelection(ui);
  ui.context.round1Availability.providerOperational = false;
  await ui.context.loadRound1SchedulingCapabilities();
  ui.element("scheduling-method").value = "manual";
  ui.context.round1SchedulingMethodChanged();
  ui.element("scheduling-time").value = "09:00";
  ui.element("scheduling-end-time").value = "10:00";
  const notes = "  Synthetic manual notes\r\n<literal text>  ";
  ui.element("scheduling-notes").value = notes;
  let release;
  ui.context.invokeCandidateCore = async (action, inputs, correlationId) => {
    ui.requests.push({ action, inputs, correlationId });
    await new Promise((resolve) => { release = resolve; });
    return { result: { ResultCode: "Applied", CurrentStatus: 100010003, StatusHistoryId: ui.taId } };
  };
  ui.context.refreshCoreCandidate = async () => {
    const inputs = ui.requests[0].inputs;
    ui.context.selectedCandidate.os_sr_cand_stat = 100010003;
    ui.context.scheduleRows = [{
      _os_sr_intv_ta_value: selection.taId, _os_sr_intv_loc_value: selection.roomId,
      os_sr_intv_strt: inputs.StartAt, os_sr_intv_end: inputs.EndAt, os_sr_intv_nts: notes
    }];
  };
  const pending = ui.context.createSchedule({ preventDefault() {} });
  await new Promise((resolve) => setImmediate(resolve));
  assert.equal(ui.element("scheduling-time").disabled, true);
  await ui.context.createSchedule({ preventDefault() {} });
  assert.equal(ui.requests.length, 1);
  assert.equal(ui.dialogs.length, 0);
  assert.equal(ui.requests[0].action, "RecordManualRound1Schedule");
  assert.equal(ui.requests[0].inputs.Notes, notes);
  assert.equal(ui.requests[0].inputs.StartAt, `${selection.date}T02:00:00.000Z`);
  assert.equal(ui.requests[0].inputs.EndAt, `${selection.date}T03:00:00.000Z`);
  release();
  await pending;
  assert.deepEqual(ui.dialogs, ["Schedule saved successfully."]);
  assert.ok(ui.notices.some(([text]) => text.includes("Manual Scheduling \u2014 availability not checked")));
  assert.equal(ui.reads.filter(([action]) => action === "GetRound1Availability").length, 0);
});

test("uncertain manual persistence never reports success or retries through the automatic path", async () => {
  const ui = harness();
  readySelection(ui);
  ui.context.round1Availability.providerOperational = false;
  await ui.context.loadRound1SchedulingCapabilities();
  ui.element("scheduling-method").value = "manual";
  ui.context.round1SchedulingMethodChanged();
  ui.element("scheduling-time").value = "09:00";
  ui.element("scheduling-end-time").value = "10:00";
  await ui.context.createSchedule({ preventDefault() {} });
  await ui.context.createSchedule({ preventDefault() {} });
  assert.equal(ui.requests.length, 1);
  assert.equal(ui.requests[0][0], "RecordManualRound1Schedule");
  assert.equal(ui.dialogs.length, 0);
  assert.equal(ui.element("save-schedule").disabled, true);
});

async function manualTransportHarness(response) {
  const ui = harness();
  const selection = readySelection(ui);
  await ui.context.loadRound1SchedulingCapabilities();
  ui.element("scheduling-method").value = "manual";
  ui.context.round1SchedulingMethodChanged();
  ui.element("scheduling-time").value = "09:00";
  ui.element("scheduling-end-time").value = "10:00";
  ui.context.environmentPolicy.candidateOperationMode = "NORMAL";
  ui.context.refreshCandidates = async () => {};
  ui.context.openCandidate = async () => true;
  ui.context.fetch = async (url, options) => {
    assert.equal(url, "/api/data/v9.2/os_sr_cact");
    ui.requests.push(JSON.parse(options.body));
    if (response instanceof Error) throw response;
    return response;
  };
  vm.runInContext([
    extract("  const CORE_API_ACTIONS = new Set([", "\n  ]);"),
    extract("  const CORE_API_PARAMETER_NAMES = new Set([", "\n  ]);"),
    extract("  async function sendCandidateCoreRequest("),
    extract("  async function invokeCandidateCore("),
    extract("  async function reportCandidateCoreFailure(")
  ].join("\n"), ui.context);
  return { ...ui, selection };
}

test("real manual transport retains HTTP, safe schedule stage and correlation without retrying", async () => {
  const ui = await manualTransportHarness({
    ok: false, status: 400,
    text: async () => JSON.stringify({ error: {
      code: "0x80040265",
      message: "DATAVERSE_OPERATION_REJECTED:CC_CREATE_INTERVIEW_SCHEDULE:0x80040265"
    } })
  });
  await ui.context.createSchedule({ preventDefault() {} });
  assert.equal(ui.requests.length, 1);
  assert.equal(ui.requests[0].ActionType, "RecordManualRound1Schedule");
  assert.equal(ui.requests[0].CandidateId, ui.selection.candidateId);
  assert.equal(ui.requests[0].LocationId, ui.selection.roomId);
  assert.equal(ui.requests[0].InterviewerId, ui.selection.taId);
  assert.equal(ui.requests[0].StartAt, `${ui.selection.date}T02:00:00.000Z`);
  assert.equal(ui.requests[0].EndAt, `${ui.selection.date}T03:00:00.000Z`);
  const message = ui.notices.at(-1)[0];
  assert.match(message, /HTTP 400/);
  assert.match(message, /CC_CREATE_INTERVIEW_SCHEDULE:0x80040265/);
  assert.ok(message.includes(ui.requests[0].CorrelationId));
  assert.equal(ui.dialogs.length, 0);
  assert.equal(ui.context.scheduleRetryBlockedCandidateId, ui.selection.candidateId);
  await ui.context.createSchedule({ preventDefault() {} });
  assert.equal(ui.requests.length, 1);
});

test("real transport preflight rejection does not falsely mark a manual mutation as dispatched", async () => {
  const ui = await manualTransportHarness();
  ui.context.environmentPolicy.syntheticDataOnly = true;
  await ui.context.createSchedule({ preventDefault() {} });
  assert.equal(ui.requests.length, 0);
  assert.equal(ui.context.scheduleRetryBlockedCandidateId, null);
  assert.match(ui.notices.at(-1)[0], /Schedule was not submitted/);
  assert.equal(ui.dialogs.length, 0);
});

test("manual failure feedback excludes raw provider text and preserves non-JSON HTTP status", async () => {
  for (const rawMessage of ["Synthetic private name synthetic@example.invalid", null]) {
    const ui = await manualTransportHarness({
      ok: false, status: 503,
      text: async () => rawMessage === null ? "<html>private upstream failure</html>"
        : JSON.stringify({ error: { code: "0x80040265", message: rawMessage } })
    });
    await ui.context.createSchedule({ preventDefault() {} });
    const message = ui.notices.at(-1)[0];
    assert.match(message, /HTTP 503/);
    assert.doesNotMatch(message, /synthetic@example|private|<html>/);
    assert.equal(ui.dialogs.length, 0);
    assert.equal(ui.context.scheduleRetryBlockedCandidateId, ui.selection.candidateId);
  }
});

test("real manual transport network failure remains ambiguous and never resubmits automatically", async () => {
  const ui = await manualTransportHarness(new Error("Synthetic private upstream connection detail"));
  await ui.context.createSchedule({ preventDefault() {} });
  assert.equal(ui.context.scheduleRetryBlockedCandidateId, ui.selection.candidateId);
  assert.match(ui.notices.at(-1)[0], /Reconcile/);
  assert.doesNotMatch(ui.notices.at(-1)[0], /private upstream/);
  assert.equal(ui.dialogs.length, 0);
  await ui.context.createSchedule({ preventDefault() {} });
  assert.equal(ui.requests.length, 1);
});

test("manual disabled feedback identifies missing Room and past Start without automatic validation", async () => {
  const ui = await manualTransportHarness();
  ui.context.Date = class extends Date {
    static now() { return Date.parse("2026-11-18T05:36:36.815Z"); }
  };
  ui.element("scheduling-date").value = "2026-11-18";
  ui.element("scheduling-time").value = "12:33";
  ui.element("scheduling-end-time").value = "13:33";
  ui.element("scheduling-location").value = "";
  ui.context.updateRound1AvailabilityControls();
  assert.equal(ui.element("save-schedule").disabled, true);
  assert.match(ui.element("scheduling-validation-status").textContent, /Meeting Room/);
  assert.match(ui.element("scheduling-validation-status").textContent, /Start Time.*future/);
  ui.element("scheduling-location").value = ui.selection.roomId;
  ui.element("scheduling-time").value = "13:03";
  ui.element("scheduling-end-time").value = "13:20";
  ui.context.round1Selection = () => { throw new Error("AUTOMATIC_VALIDATION_MUST_NOT_RUN"); };
  ui.context.updateRound1AvailabilityControls();
  assert.equal(ui.element("save-schedule").disabled, false);
  assert.match(ui.element("scheduling-validation-status").textContent, /Ready.*availability not checked/);
  assert.equal(ui.context.round1Availability.providerOperational, false);
  assert.equal(ui.context.round1Availability.evidence, null);
  assert.equal(ui.requests.length, 0);
});

test("each manual field and workflow gate explains why Save is disabled", async () => {
  const cases = [
    [(ui) => { ui.element("scheduling-location").value = ""; }, /Meeting Room/],
    [(ui) => { ui.element("scheduling-location").value = "invalid"; }, /Meeting Room/],
    [(ui) => { ui.element("scheduling-ta").value = "00000000-0000-0000-0000-000000000000"; }, /TA/],
    [(ui) => { ui.element("scheduling-date").value = "2030-02-31"; }, /Interview Date/],
    [(ui) => { ui.element("scheduling-time").value = ""; }, /Start Time/],
    [(ui) => { ui.element("scheduling-end-time").value = ""; }, /End Time/],
    [(ui) => { ui.element("scheduling-end-time").value = "09:00"; }, /End Time.*later/],
    [(ui) => { ui.context.selectedCandidate.os_sr_candid = "invalid"; }, /Candidate/],
    [(ui) => { ui.context.selectedCandidate.os_sr_cand_stat = 100010003; }, /Waiting Manual Scheduling/],
    [(ui) => { ui.context.isCandidateAllowedByDataMode = () => false; }, /Candidate.*data mode/],
    [(ui) => { ui.context.scheduleMode = "reschedule"; }, /Reschedule/],
    [(ui) => { ui.context.selectedSchedule = {}; }, /active Round 1 Schedule/],
    [(ui) => { ui.context.scheduleRetryBlockedCandidateId = ui.selection.candidateId; }, /reconcil/],
    [(ui) => { ui.context.round1Availability.manualSchedulingOperational = false; }, /server.*manual scheduling/i],
    [(ui) => { ui.context.busy = true; }, /request.*progress/],
    [(ui) => { ui.context.workspaceReady = false; }, /workspace/],
    [(ui) => { ui.context.referencesReady = false; }, /references/],
    [(ui) => { ui.context.isCandidateCoreEnabled = () => false; }, /Candidate Core/]
  ];
  for (const [invalidate, expected] of cases) {
    const ui = await manualTransportHarness();
    invalidate(ui);
    ui.context.updateRound1AvailabilityControls();
    assert.equal(ui.element("save-schedule").disabled, true, String(expected));
    assert.match(ui.element("scheduling-validation-status").textContent, expected);
    assert.equal(ui.requests.length, 0);
  }
});

test("actual required-field events recalculate manual Save without erasing explicit times", async () => {
  const ui = await manualTransportHarness();
  ui.context.Date = class extends Date {
    static now() { return Date.parse("2026-11-18T05:36:36.815Z"); }
  };
  const start = source.indexOf('    $("scheduling-form").addEventListener');
  const end = source.indexOf('    $("cancellation-form").addEventListener', start);
  assert.ok(start >= 0 && end > start);
  vm.runInContext(source.slice(start, end), ui.context);
  setInterviewType(ui, "online");
  ui.element("scheduling-interview-type-online").dispatch("change");
  assert.equal(ui.element("scheduling-location-field").hidden, true);
  assert.equal(ui.element("scheduling-location").value, "");
  assert.equal(ui.element("save-schedule").disabled, true);
  setInterviewType(ui, "offline");
  ui.element("scheduling-interview-type-offline").dispatch("change");
  assert.equal(ui.element("scheduling-location-field").hidden, false);
  assert.equal(ui.element("scheduling-location").required, true);
  ui.element("scheduling-location").value = "";
  ui.context.updateRound1AvailabilityControls();
  assert.equal(ui.element("save-schedule").disabled, true);
  ui.element("scheduling-location").value = ui.selection.roomId;
  ui.element("scheduling-location").dispatch("input");
  assert.equal(ui.element("save-schedule").disabled, false);
  ui.element("scheduling-location").dispatch("change");
  assert.equal(ui.element("scheduling-time").value, "09:00");
  assert.equal(ui.element("scheduling-end-time").value, "10:00");
  ui.element("scheduling-date").value = "";
  ui.element("scheduling-date").dispatch("input");
  assert.equal(ui.element("save-schedule").disabled, true);
  ui.element("scheduling-date").value = "2026-11-21";
  ui.element("scheduling-date").dispatch("change");
  ui.element("scheduling-ta").dispatch("change");
  ui.element("scheduling-time").value = "00:05";
  ui.element("scheduling-time").dispatch("input");
  ui.element("scheduling-end-time").value = "00:22";
  ui.element("scheduling-end-time").dispatch("input");
  assert.equal(ui.element("save-schedule").disabled, false);
  assert.equal(ui.context.manualRound1Selection().startUtc, "2026-11-20T17:05:00.000Z");
  assert.equal(ui.context.manualRound1Selection().endUtc, "2026-11-20T17:22:00.000Z");
  assert.equal(ui.reads.filter(([action]) => action === "GetRound1Availability").length, 0);
  ui.element("scheduling-method").value = "automatic";
  ui.element("scheduling-method").dispatch("change");
  assert.equal(ui.element("scheduling-time").value, "");
  assert.equal(ui.element("save-schedule").disabled, true);
  assert.equal(ui.requests.length, 0);
});
