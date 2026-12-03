const assert = require("node:assert/strict");
const { spawn } = require("node:child_process");
const fs = require("node:fs");
const path = require("node:path");
const readline = require("node:readline");
const test = require("node:test");
const vm = require("node:vm");

const root = path.join(__dirname, "..", "..");
const resourceRoot = path.join(root, "solutions", "CandidateConsole", "WebResources", "os_", "bso");
const source = fs.readFileSync(path.join(resourceRoot, "candidate-console.js"), "utf8");
const html = fs.readFileSync(path.join(resourceRoot, "candidate-console.html"), "utf8");
const candidateId = "20000000-0000-0000-0000-000000000001";
const actorId = "20000000-0000-0000-0000-000000000002";
const taId = "20000000-0000-0000-0000-000000000003";
const roomId = "20000000-0000-0000-0000-000000000004";
const overlay = process.env.OFFLINE_BOOKING_PINNED_ROOT;
const availabilityGate = fs.readFileSync(path.join(root, "solutions", "CandidateCore",
  "AsyncRound1AvailabilityProvider.cs"), "utf8");

function extract(startText, endText = "\n  }") {
  const start = source.indexOf(startText);
  const end = source.indexOf(endText, start) + endText.length;
  assert.ok(start >= 0 && end > start, `Could not extract ${startText}`);
  return source.slice(start, end);
}

class BookingBridge {
  constructor() {
    assert.ok(overlay, "Set OFFLINE_BOOKING_PINNED_ROOT to the prepared exact-commit source overlay.");
    this.child = spawn("dotnet", [
      "run",
      "--project", path.join(__dirname, "CandidateConsoleOfflineBridge.csproj"),
      "--configuration", "Release",
      "--verbosity", "quiet",
      `--property:OfflineBookingProject=${path.join(overlay, "pr26", "solutions", "OfflineBooking", "OfflineBooking.csproj")}`,
      `--property:AvailabilitySourceDirectory=${path.join(overlay, "pr16", "solutions", "AvailabilityQuery")}`,
      `--property:AvailabilityIntegrationSourceDirectory=${path.join(overlay, "pr28", "tests", "OfflineBookingIntegration")}`
    ], { cwd: root, env: { ...process.env, DOTNET_CLI_TELEMETRY_OPTOUT: "1" } });
    this.lines = readline.createInterface({ input: this.child.stdout });
    this.output = "";
    this.pending = null;
    this.lines.on("line", (line) => {
      try {
        const response = JSON.parse(line);
        if (this.pending) {
          const pending = this.pending;
          this.pending = null;
          pending.resolve(response);
        }
      } catch {
        this.output += `${line}\n`;
      }
    });
    this.child.stderr.on("data", (chunk) => { this.output += chunk.toString(); });
    this.child.on("close", (code) => {
      if (this.pending) {
        const pending = this.pending;
        this.pending = null;
        pending.reject(new Error(`Offline .NET bridge exited (${code}).\n${this.output}`));
      }
    });
  }

  request(value) {
    assert.equal(this.pending, null, "Bridge requests must be serialized.");
    return new Promise((resolve, reject) => {
      this.pending = { resolve, reject };
      this.child.stdin.write(`${JSON.stringify(value)}\n`, (error) => {
        if (error && this.pending) {
          this.pending = null;
          reject(error);
        }
      });
    });
  }

  async close() {
    if (this.child.exitCode !== null) return;
    try { await this.request({ command: "stop" }); } catch { }
    this.child.stdin.end();
    await new Promise((resolve) => this.child.once("close", resolve));
  }
}

function createConsoleHarness(bridge, mode, availabilityScenario = "free") {
  const elements = new Map();
  function element(id) {
    if (!elements.has(id)) {
      elements.set(id, {
        id, value: "", checked: false, children: [], options: [], dataset: {},
        listeners: new Map(), disabled: false, hidden: false, required: false,
        append(...items) { this.children.push(...items); },
        appendChild(item) { this.children.push(item); },
        replaceChildren(...items) { this.children = items; },
        addEventListener(type, listener) {
          if (!this.listeners.has(type)) this.listeners.set(type, []);
          this.listeners.get(type).push(listener);
        },
        async dispatch(type) {
          const results = [];
          for (const listener of this.listeners.get(type) || []) results.push(listener({ target: this }));
          return Promise.all(results);
        },
        setAttribute(name, value) { this[name] = value; },
        reset() {}
      });
    }
    return elements.get(id);
  }

  const context = {
    busy: false,
    workspaceReady: true,
    referencesReady: true,
    referenceMode: "NORMAL",
    environmentPolicy: { syntheticDataOnly: false, candidateOperationMode: "BsoSynthetic" },
    selectedCandidate: {
      os_sr_candid: candidateId,
      os_sr_cand_stat: 100010002,
      _os_sr_cand_ta_value: taId
    },
    selectedSchedule: null,
    scheduleMode: "new",
    scheduleRetryBlockedCandidateId: null,
    round1Availability: {
      generation: 0, capabilityGeneration: 0, providerOperational: true,
      availabilityRequestEnabled: true, manualSchedulingOperational: false,
      checking: false, evidence: null, expiryTimer: null, debounceTimer: null,
      correlationId: null, state: "Idle"
    },
    window: { clearTimeout() {}, setTimeout() { return 1; } },
    AVAILABILITY_POLL_INTERVAL_MS: 1,
    AVAILABILITY_POLL_ATTEMPTS: 1,
    currentUserId: () => actorId,
    newCorrelationId: () => "20000000-0000-4000-8000-000000000005",
    $: element,
    document: { createElement: () => element(`created-${elements.size}`) },
    isCandidateCoreEnabled: () => true,
    isCandidateAllowedByDataMode: () => true,
    canManageSchedule: () => false,
    isActiveSchedule: () => true,
    scheduleRows: [],
    showNotice() {},
    hideNotice() {},
    logSafeFailure() {},
    updateCandidatePagination() {},
    reply: null,
    hasAuthorizedRound1Reference(selectId) {
      const value = element(selectId).value.toLowerCase();
      return element(selectId).options.some((option) => option.value.toLowerCase() === value && !option.disabled);
    },
    async sendCandidateCoreRequest(action, inputs, correlationId) {
      assert.equal(action, "GetRound1Availability");
      assert.equal(inputs.CandidateId, candidateId);
      assert.equal(inputs.InterviewerId, taId);
      assert.equal(inputs.LocationId, mode === "Offline" ? roomId : "00000000-0000-0000-0000-000000000000");
      const response = await bridge.request({
        command: "availability",
        mode,
        availabilityScenario,
        date: element("scheduling-date").value,
        durationMinutes: 45,
        correlationId
      });
      assert.equal(response.ok, true, response.error);
      return { result: { ResultCode: "AvailabilityRead", ScopedData: JSON.stringify(response) } };
    }
  };
  vm.createContext(context);
  vm.runInContext([
    extract("  const STATUS = {", "\n  };"),
    extract("  const TABLES = {", "\n  };"),
    'TABLES.candidate.id = "os_sr_candid";',
    extract("  const ROUND1_AVAILABILITY_STATE = Object.freeze({", "\n  });"),
    extract("  const ROUND1_AVAILABILITY_DEBOUNCE_MS = 300;", "\n"),
    ...[
      "normalizeGuid", "requiresTrustedScheduleAvailability", "canRequestRound1Availability",
      "selectedRound1InterviewType", "isManualRound1Scheduling", "round1GridIntervals", "renderRound1SlotGrid",
      "setRound1AvailabilityState", "round1Selection", "selectedDisplayedRound1Slot",
      "selectedVerifiedRound1Slot", "invalidateRound1Availability", "hasAuthorizedRound1Reference",
      "round1AvailabilityInputState", "updateRound1AvailabilityControls",
      "validateRound1Availability", "readRound1Availability", "pollRound1Availability",
      "selectRound1Slot", "scheduleRound1Availability", "round1SelectionChanged",
      "round1InterviewTypeChanged"
    ].map((name) => [
      "readRound1Availability", "pollRound1Availability"
    ].includes(name)
      ? extract(`  async function ${name}(`)
      : extract(`  function ${name}(`)),
    extract("  async function checkRound1Availability(")
  ].join("\n"), context);

  element("scheduling-date").value = "2026-12-10";
  element("scheduling-ta").value = taId;
  element("scheduling-ta").options = [{ value: taId, disabled: false }];
  element("scheduling-location").value = mode === "Offline" ? roomId : "";
  element("scheduling-location").options = [{ value: roomId, disabled: false }];
  element("scheduling-interview-type-online").checked = mode === "Online";
  element("scheduling-interview-type-offline").checked = mode === "Offline";
  element("scheduling-method").value = "automatic";
  element("scheduling-booking-confirm").disabled = true;

  return { context, element };
}

function attachMockBookingAdapter(harness, bridge) {
  const { context, element } = harness;
  const button = element("scheduling-booking-confirm");
  const status = element("scheduling-booking-status");
  button.textContent = "Confirm Mock Booking";
  status.textContent = "Mock only. No real calendar event or invitation will be created.";
  let inFlight = false;
  let confirmed = false;
  const sync = () => {
    button.disabled = inFlight || confirmed || !context.selectedVerifiedRound1Slot();
  };
  const render = context.renderRound1SlotGrid;
  context.renderRound1SlotGrid = () => {
    render();
    sync();
  };
  button.addEventListener("click", async () => {
    if (button.disabled || inFlight || !context.selectedVerifiedRound1Slot()) return;
    inFlight = true;
    sync();
    const result = await bridge.request({ command: "confirm" });
    if (result.state === "Confirmed") {
      confirmed = true;
      status.textContent = `Mock booking confirmed. Synthetic Candidate status: ${result.candidateStatus}.`;
    } else {
      status.textContent = `Mock booking not confirmed (${result.code}). Candidate status: ${result.candidateStatus}.`;
    }
    inFlight = false;
    sync();
    return result;
  });
  return { button, status, sync };
}

test("Candidate Console DOM handlers drive the pinned .NET 8 bridge and fail closed", async (t) => {
  assert.match(html, /id="scheduling-slot-grid"/);
  assert.match(html, /id="scheduling-booking-confirm"[^>]*disabled/);
  assert.match(availabilityGate, /public bool IsOperational => false;/);
  const bridge = new BookingBridge();
  t.after(() => bridge.close());

  for (const mode of ["Online", "Offline"]) {
    const ui = createConsoleHarness(bridge, mode);
    const mock = attachMockBookingAdapter(ui, bridge);
    assert.equal(mock.button.textContent, "Confirm Mock Booking");
    assert.equal(mock.button.disabled, true);

    await ui.context.checkRound1Availability();
    assert.equal(ui.context.round1Availability.state, "Available");
    assert.match(ui.element("scheduling-availability-status").textContent, /30 verified Free 45-minute slots/);
    assert.equal(ui.element("scheduling-slot-grid").children.length, 30);
    assert.ok(ui.element("scheduling-slot-grid").children.every((slot) => slot.dataset.state === "available"));

    const slot = ui.element("scheduling-slot-grid").children[1];
    assert.equal(slot.textContent, "09:15 - 10:00 (Available)");
    await slot.dispatch("click");
    assert.equal(ui.context.selectedVerifiedRound1Slot().startUtc, "2026-12-10T02:15:00.000Z");
    const selected = await bridge.request({
      command: "select",
      startUtc: ui.context.selectedVerifiedRound1Slot().startUtc
    });
    assert.equal(selected.ok, true, selected.error);
    assert.equal(selected.durationMinutes, 45);
    assert.equal(mock.button.disabled, false);

    const outcome = await mock.button.dispatch("click");
    assert.equal(outcome[0].state, "Confirmed");
    assert.equal(outcome[0].recheckCount, 1);
    assert.equal(outcome[0].createAttemptCount, 1);
    assert.equal(outcome[0].scheduleCount, 1);
    assert.equal(outcome[0].historyCount, 1);
    assert.equal(outcome[0].receiptCount, 1);
    assert.equal(outcome[0].candidateStatus, "Round1Scheduled");
    assert.equal(outcome[0].mockOnly, true);
    assert.match(mock.status.textContent, /Mock booking confirmed/);
    assert.equal(mock.button.disabled, true);

    const replay = await bridge.request({ command: "confirm" });
    assert.equal(replay.state, "Confirmed");
    assert.equal(replay.replayed, true);
    assert.equal(replay.createAttemptCount, 1);
    assert.equal(replay.scheduleCount, 1);
    console.log(`UI E2E mode=${mode}; duration=45m; slots=30; selected=09:15+07:00; rechecks=1; result=${outcome[0].state}; mockOnly=true`);
  }

  const ui = createConsoleHarness(bridge, "Offline");
  const mock = attachMockBookingAdapter(ui, bridge);
  await ui.context.checkRound1Availability();
  const firstSlot = ui.element("scheduling-slot-grid").children[1];
  await firstSlot.dispatch("click");
  const selected = await bridge.request({
    command: "select",
    startUtc: ui.context.selectedVerifiedRound1Slot().startUtc
  });
  assert.equal(selected.ok, true, selected.error);
  assert.equal(mock.button.disabled, false);

  ui.element("scheduling-date").value = "2026-12-11";
  ui.context.round1SelectionChanged();
  assert.equal(ui.context.selectedVerifiedRound1Slot(), null);
  assert.equal(mock.button.disabled, true);
  assert.equal(ui.context.round1Availability.evidence, null);

  const delayedUi = createConsoleHarness(bridge, "Offline");
  const delayedMock = attachMockBookingAdapter(delayedUi, bridge);
  const sendAvailability = delayedUi.context.sendCandidateCoreRequest;
  let markResponseReady;
  let releaseResponse;
  const responseReady = new Promise((resolve) => { markResponseReady = resolve; });
  delayedUi.context.sendCandidateCoreRequest = async (...args) => {
    const response = await sendAvailability(...args);
    markResponseReady();
    await new Promise((resolve) => { releaseResponse = resolve; });
    return response;
  };
  const pendingAvailability = delayedUi.context.checkRound1Availability();
  await responseReady;
  delayedUi.element("scheduling-date").value = "2026-12-11";
  delayedUi.context.round1SelectionChanged();
  releaseResponse();
  await pendingAvailability;
  assert.equal(delayedUi.context.round1Availability.evidence, null);
  assert.equal(delayedUi.context.selectedVerifiedRound1Slot(), null);
  assert.equal(delayedMock.button.disabled, true);

  for (const variant of ["mode", "date", "duration", "version"]) {
    const availability = await bridge.request({
      command: "availability",
      mode: "Offline",
      date: "2026-12-10",
      durationMinutes: 45,
      correlationId: "20000000-0000-4000-8000-000000000005"
    });
    assert.equal(availability.slots.length, 30);
    const selection = await bridge.request({
      command: "select",
      startUtc: availability.slots[1].startUtc
    });
    assert.equal(selection.ok, true, selection.error);
    const changed = await bridge.request({ command: "confirmVariant", variant });
    assert.notEqual(changed.state, "Confirmed", `${variant} change must not confirm`);
    assert.equal(changed.candidateStatus, "WaitingManualScheduling");
    assert.equal(changed.scheduleCount, 0);
    assert.equal(changed.historyCount, 0);
    assert.ok(changed.receiptCount <= 1);
    assert.notEqual(changed.receiptState, "Confirmed");
    assert.equal(changed.createAttemptCount, 0);
  }

  for (const scenario of ["busy", "malformed"]) {
    const unavailableUi = createConsoleHarness(bridge, "Online", scenario);
    const unavailableMock = attachMockBookingAdapter(unavailableUi, bridge);
    await unavailableUi.context.checkRound1Availability();
    assert.notEqual(unavailableUi.context.round1Availability.state, "Available");
    assert.equal(unavailableUi.context.round1Availability.evidence, null);
    assert.equal(unavailableUi.context.selectedVerifiedRound1Slot(), null);
    assert.equal(unavailableMock.button.disabled, true);
  }

  await ui.context.checkRound1Availability();
  const nextSlot = ui.element("scheduling-slot-grid").children[1];
  await nextSlot.dispatch("click");
  const refreshedSelection = await bridge.request({
    command: "select",
    startUtc: ui.context.selectedVerifiedRound1Slot().startUtc
  });
  assert.equal(refreshedSelection.ok, true, refreshedSelection.error);
  await bridge.request({ command: "calendarBusy" });
  const outcome = await mock.button.dispatch("click");
  assert.equal(outcome[0].state, "Failed");
  assert.equal(outcome[0].code, "AVAILABILITY_NOT_VERIFIED_FREE");
  assert.equal(outcome[0].candidateStatus, "WaitingManualScheduling");
  assert.equal(outcome[0].scheduleCount, 0);
  assert.equal(outcome[0].historyCount, 0);
  assert.equal(outcome[0].createAttemptCount, 0);
  assert.match(mock.status.textContent, /not confirmed/);
  assert.doesNotMatch(mock.status.textContent, /Mock booking confirmed/);
});
