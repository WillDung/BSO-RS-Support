const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");
const vm = require("node:vm");
const { spawn, execFileSync } = require("node:child_process");
const readline = require("node:readline");

const source = fs.readFileSync(path.join(__dirname, "..", "solutions", "CandidateConsole",
  "WebResources", "os_", "bso", "candidate-console.js"), "utf8");
const candidateId = "11111111-1111-4111-8111-111111111111";
const otherCandidateId = "22222222-2222-4222-8222-222222222222";
const operationId = "33333333-3333-4333-8333-333333333333";
const startUtc = "2026-12-10T02:00:00.000Z";
const endUtc = "2026-12-10T02:30:00.000Z";

function extractFunction(name) {
  const start = source.search(new RegExp(`^  (?:async )?function ${name}\\(`, "m"));
  assert.notEqual(start, -1, `Missing production function ${name}`);
  const end = source.indexOf("\n  }", start);
  assert.notEqual(end, -1, `Unterminated production function ${name}`);
  return source.slice(start, end + 4);
}

function capability(id = candidateId, enabled = true) {
  return {
    ContractVersion: 1,
    CandidateId: id,
    Enabled: enabled,
    ExpectedCandidateRowVersion: enabled ? 'W/"synthetic-row-version-7"' : "",
    CapabilityToken: enabled ? `${"A".repeat(42)}z` : "",
    ExpiresAtUtc: enabled ? new Date(Date.now() + 60_000).toISOString() : "",
    AllowedModes: enabled ? ["Online", "Onsite"] : [],
    ActiveOperation: null
  };
}

function result(state, {
  id = candidateId,
  opId = operationId,
  committed = false
} = {}) {
  return {
    ContractVersion: 1,
    CandidateId: id,
    OperationId: opId,
    State: state,
    Code: state.toUpperCase(),
    CandidateTransitionCommitted: committed,
    ...(state === "Confirmed" ? {
      EventId: "synthetic-event-id",
      SelectedStartUtc: startUtc,
      SelectedEndUtc: endUtc
    } : {})
  };
}

function harness({
  transport = null, mode = "offline", manual = false,
  candidateId: selectedCandidateId = candidateId, readback = null
} = {}) {
  const elements = new Map();
  const notices = [];
  const button = {
    disabled: true, textContent: "Confirm Booking", listeners: new Map(),
    addEventListener(type, handler) {
      if (!this.listeners.has(type)) this.listeners.set(type, []);
      this.listeners.get(type).push(handler);
    },
    async dispatch(type) {
      for (const handler of this.listeners.get(type) || []) {
        await handler({ preventDefault() {} });
      }
    }
  };
  const $ = (id) => {
    if (id === "scheduling-booking-confirm") return button;
    if (!elements.has(id)) elements.set(id, {
      id, value: "", disabled: false, dataset: {}, textContent: "",
      replaceChildren() {}, append() {}
    });
    return elements.get(id);
  };
  const selectedCandidate = { id: selectedCandidateId, status: "waiting" };
  const context = {
    busy: false,
    workspaceReady: true,
    referencesReady: true,
    referenceMode: "NORMAL",
    environmentPolicy: { syntheticDataOnly: false },
    selectedCandidate,
    selectedSchedule: null,
    scheduleMode: "new",
    scheduleRows: [],
    round1Availability: {
      generation: 0, checking: false, evidence: null, expiryTimer: null,
      debounceTimer: null, correlationId: null, state: "Idle"
    },
    TABLES: {
      candidate: { id: "id", status: "status" },
      interview: { start: "start", end: "end" }
    },
    STATUS: { waitingManualScheduling: "waiting", round1Scheduled: "scheduled" },
    window: {
      parent: { BsoRsCandidateBookingContract: transport },
      clearTimeout() {},
      setTimeout(resolve) { queueMicrotask(resolve); return 1; }
    },
    $,
    renderRound1SlotGrid() {},
    updateRound1AvailabilityControls() { context.updateRound1BookingControls(); },
    isCandidateCoreEnabled: () => true,
    isCandidateAllowedByDataMode: () => true,
    requiresTrustedScheduleAvailability: () => true,
    isManualRound1Scheduling: () => manual,
    selectedRound1InterviewType: () => mode,
    selectedVerifiedRound1Slot: () => ({ startUtc, endUtc }),
    setBusy(value) { context.busy = value; },
    isActiveSchedule: (schedule) => schedule.active === true,
    refreshCoreCandidate: async () => {
      if (readback) {
        const result = await readback(selectedCandidateId);
        context.selectedCandidate = {
          id: selectedCandidateId, status: result.CandidateStatus
        };
        context.scheduleRows = result.ScheduleRows.map((schedule) => ({
          active: schedule.Active, start: schedule.StartUtc, end: schedule.EndUtc
        }));
      } else {
        context.selectedCandidate = { id: selectedCandidateId, status: "scheduled" };
        context.scheduleRows = [{ active: true, start: startUtc, end: endUtc }];
      }
    },
    showNotice: (message) => notices.push(message),
    newCorrelationId: () => operationId
  };
  const bookingStateStart = source.indexOf("  const ROUND1_BOOKING_POLL_ATTEMPTS");
  const bookingStateEnd = source.indexOf("  const referenceRequests", bookingStateStart);
  assert.ok(bookingStateStart >= 0 && bookingStateEnd > bookingStateStart);
  vm.createContext(context);
  vm.runInContext([
    'const ROUND1_AVAILABILITY_STATE = Object.freeze({ idle: "Idle" });',
    source.slice(bookingStateStart, bookingStateEnd),
    ...[
      "round1BookingTransport", "validateRound1BookingCapability", "validateRound1BookingResult",
      "setRound1BookingStatus", "updateRound1BookingControls", "loadRound1BookingCapabilities",
      "completeRound1BookingResult", "pollRound1BookingStatus", "confirmRound1Booking",
      "bindRound1BookingEvents", "invalidateRound1Availability"
    ].map(extractFunction),
    "globalThis.__round1Booking = round1Booking;"
  ].join("\n"), context);
  context.bindRound1BookingEvents();
  return { context, button, notices, $ };
}

test("absent or disabled server capability leaves booking unavailable", async () => {
  const missing = harness();
  await missing.context.loadRound1BookingCapabilities();
  assert.equal(missing.button.disabled, true);
  assert.match(missing.$("scheduling-booking-status").textContent, /contract is not bound/);

  const calls = [];
  const disabled = harness({ transport: {
    ContractVersion: 1,
    getCapability: async (request) => {
      calls.push(request);
      return capability(candidateId, false);
    },
    submit: async () => { throw new Error("must not submit"); },
    getStatus: async () => { throw new Error("must not poll"); }
  } });
  await disabled.context.loadRound1BookingCapabilities();
  assert.deepEqual(JSON.parse(JSON.stringify(calls)), [{ CandidateId: candidateId }]);
  assert.equal(disabled.button.disabled, true);
  assert.match(disabled.$("scheduling-booking-status").textContent, /disabled by the server capability/);
});

test("actual Confirm Booking handler sends only the typed server command and confirms after readback", async () => {
  const commands = [];
  const statusReads = [];
  const ui = harness({ transport: {
    ContractVersion: 1,
    getCapability: async (request) => {
      assert.deepEqual(JSON.parse(JSON.stringify(request)), { CandidateId: candidateId });
      return capability();
    },
    submit: async (command) => {
      commands.push(command);
      return result("Pending");
    },
    getStatus: async (request) => {
      statusReads.push(request);
      return result("Confirmed", { committed: true });
    }
  } });
  await ui.context.loadRound1BookingCapabilities();
  assert.equal(ui.button.disabled, false, ui.$("scheduling-booking-status").textContent);
  await ui.button.dispatch("click");

  assert.equal(commands.length, 1);
  assert.deepEqual(Object.keys(commands[0]).sort(), [
    "CandidateId", "CapabilityToken", "ExpectedCandidateRowVersion", "Mode", "OperationId",
    "SelectedEndUtc", "SelectedStartUtc"
  ]);
  assert.deepEqual(JSON.parse(JSON.stringify(commands[0])), {
    OperationId: operationId,
    CandidateId: candidateId,
    ExpectedCandidateRowVersion: 'W/"synthetic-row-version-7"',
    CapabilityToken: `${"A".repeat(42)}z`,
    Mode: "Onsite",
    SelectedStartUtc: startUtc,
    SelectedEndUtc: endUtc
  });
  assert.deepEqual(JSON.parse(JSON.stringify(statusReads)), [
    { CandidateId: candidateId, OperationId: operationId }
  ]);
  assert.equal(ui.context.selectedCandidate.status, "scheduled");
  assert.equal(ui.context.__round1Booking.state, "Confirmed");
  assert.match(ui.$("scheduling-booking-status").textContent, /confirmed by Candidate and schedule readback/);
  assert.equal(ui.notices.length, 1);
});

test("failed server outcome does not update Candidate or retry the command", async () => {
  let submissions = 0;
  let readbacks = 0;
  const ui = harness({ transport: {
    ContractVersion: 1,
    getCapability: async () => capability(),
    submit: async () => {
      submissions++;
      return result("Failed");
    },
    getStatus: async () => { throw new Error("unexpected status read"); }
  } });
  ui.context.refreshCoreCandidate = async () => { readbacks++; };
  await ui.context.loadRound1BookingCapabilities();
  await ui.button.dispatch("click");

  assert.equal(submissions, 1);
  assert.equal(readbacks, 0);
  assert.equal(ui.context.selectedCandidate.status, "waiting");
  assert.equal(ui.context.__round1Booking.state, "Failed");
  assert.equal(ui.button.disabled, true);
});

test("confirmed server interval mismatch is quarantined without Candidate readback", async () => {
  let readbacks = 0;
  const ui = harness({ transport: {
    ContractVersion: 1,
    getCapability: async () => capability(),
    submit: async () => ({
      ...result("Confirmed", { committed: true }),
      SelectedStartUtc: "2026-12-10T03:00:00.000Z",
      SelectedEndUtc: "2026-12-10T03:30:00.000Z"
    }),
    getStatus: async () => { throw new Error("unexpected status read"); }
  } });
  ui.context.refreshCoreCandidate = async () => { readbacks++; };
  await ui.context.loadRound1BookingCapabilities();
  await ui.button.dispatch("click");

  assert.equal(readbacks, 0);
  assert.equal(ui.context.selectedCandidate.status, "waiting");
  assert.equal(ui.context.__round1Booking.state, "ReconciliationRequired");
  assert.match(ui.$("scheduling-booking-status").textContent, /Reconcile before any retry/);
});

test("failed Candidate readback retains the original operation for status-only reconciliation", async () => {
  let submissions = 0;
  let reads = 0;
  const ui = harness({ transport: {
    ContractVersion: 1,
    getCapability: async () => capability(),
    submit: async () => { submissions++; return result("Confirmed", { committed: true }); },
    getStatus: async () => { reads++; return result("ReconciliationRequired"); }
  } });
  ui.context.refreshCoreCandidate = async (id, beforeOpen) => {
    assert.equal(id, candidateId);
    assert.equal(beforeOpen(), true);
    ui.context.invalidateRound1Availability(true);
    throw new Error("synthetic readback failure");
  };
  await ui.context.loadRound1BookingCapabilities();
  await ui.button.dispatch("click");
  assert.equal(submissions, 1);
  assert.equal(ui.context.__round1Booking.operationId, operationId);
  assert.equal(ui.context.__round1Booking.state, "ReconciliationRequired");
  assert.match(ui.$("scheduling-booking-status").textContent, new RegExp(operationId));
  assert.equal(ui.button.textContent, "Check Booking Status");
  await ui.button.dispatch("click");
  assert.equal(submissions, 1);
  assert.equal(reads, 1);
});

test("readback failure cannot restore an operation after another Candidate selection", async () => {
  const ui = harness({ transport: {
    ContractVersion: 1,
    getCapability: async () => capability(),
    submit: async () => result("Confirmed", { committed: true }),
    getStatus: async () => { throw new Error("unexpected status read"); }
  } });
  ui.context.refreshCoreCandidate = async (id, beforeOpen) => {
    assert.equal(beforeOpen(), true);
    ui.context.invalidateRound1Availability(true);
    ui.context.selectedCandidate = { id: otherCandidateId, status: "waiting" };
    ui.context.invalidateRound1Availability(true);
    throw new Error("synthetic readback failure");
  };
  await ui.context.loadRound1BookingCapabilities();
  await ui.button.dispatch("click");
  assert.equal(ui.context.__round1Booking.operationId, null);
  assert.equal(ui.context.__round1Booking.state, "Unavailable");
  assert.doesNotMatch(ui.$("scheduling-booking-status").textContent, new RegExp(operationId));
});

test("uncertain outcomes use bounded status reads and never resubmit", async () => {
  let submissions = 0;
  let statusReads = 0;
  const ui = harness({ transport: {
    ContractVersion: 1,
    getCapability: async () => capability(),
    submit: async () => {
      submissions++;
      throw new Error("synthetic transport ambiguity");
    },
    getStatus: async () => {
      statusReads++;
      return result("Indeterminate");
    }
  } });
  await ui.context.loadRound1BookingCapabilities();
  await ui.button.dispatch("click");
  assert.equal(submissions, 1);
  assert.equal(statusReads, 5);
  assert.equal(ui.context.__round1Booking.state, "ReconciliationRequired");
  assert.equal(ui.button.textContent, "Check Booking Status");
  assert.match(ui.$("scheduling-booking-status").textContent, new RegExp(operationId));
  assert.match(ui.$("scheduling-booking-status").textContent, /designated support team.*Do not submit another booking/);
  assert.equal(ui.button.disabled, false);
  await ui.button.dispatch("click");
  assert.equal(submissions, 1);
  assert.equal(statusReads, 10);
  assert.equal(ui.context.__round1Booking.state, "ReconciliationRequired");
});

test("a stale failed status read cannot overwrite a new Candidate context", async () => {
  let rejectStatus;
  let submissions = 0;
  const ui = harness({ transport: {
    ContractVersion: 1,
    getCapability: async () => capability(),
    submit: async () => { submissions++; return result("Pending"); },
    getStatus: () => new Promise((resolve, reject) => { rejectStatus = reject; })
  } });
  await ui.context.loadRound1BookingCapabilities();
  const click = ui.button.dispatch("click");
  await new Promise((resolve) => setImmediate(resolve));
  ui.context.selectedCandidate = { id: otherCandidateId, status: "waiting" };
  ui.context.invalidateRound1Availability(true);
  const message = ui.$("scheduling-booking-status").textContent;
  rejectStatus(new Error("synthetic transport ambiguity"));
  await click;
  assert.equal(submissions, 1);
  assert.equal(ui.context.__round1Booking.state, "Unavailable");
  assert.equal(ui.$("scheduling-booking-status").textContent, message);
  assert.equal(ui.button.disabled, true);
});

test("reload with an active operation only checks status and requires operator reconciliation", async () => {
  let submissions = 0;
  const reads = [];
  const ui = harness({ transport: {
    ContractVersion: 1,
    getCapability: async () => ({
      ...capability(candidateId, false),
      ActiveOperation: { OperationId: operationId, State: "Indeterminate" }
    }),
    submit: async () => { submissions++; throw new Error("must not submit"); },
    getStatus: async (request) => { reads.push(request); throw new Error("unknown outcome"); }
  } });
  await ui.context.loadRound1BookingCapabilities();
  assert.equal(submissions, 0);
  assert.equal(ui.context.__round1Booking.state, "ReconciliationRequired");
  assert.equal(ui.button.textContent, "Check Booking Status");
  assert.match(ui.$("scheduling-booking-status").textContent, new RegExp(operationId));
  assert.match(ui.$("scheduling-booking-status").textContent, /Do not submit another booking/);
  await ui.button.dispatch("click");
  assert.equal(submissions, 0);
  assert.deepEqual(JSON.parse(JSON.stringify(reads)), [
    { CandidateId: candidateId, OperationId: operationId },
    { CandidateId: candidateId, OperationId: operationId }
  ]);
});

test("stale capability responses are ignored after Candidate context invalidation", async () => {
  let resolveCapability;
  const ui = harness({ transport: {
    ContractVersion: 1,
    getCapability: () => new Promise((resolve) => { resolveCapability = resolve; }),
    submit: async () => { throw new Error("must not submit"); },
    getStatus: async () => { throw new Error("must not poll"); }
  } });
  const pending = ui.context.loadRound1BookingCapabilities();
  ui.context.selectedCandidate = { id: otherCandidateId, status: "waiting" };
  ui.context.invalidateRound1Availability(true);
  resolveCapability(capability());
  await pending;

  assert.equal(ui.context.__round1Booking.capability, null);
  assert.equal(ui.button.disabled, true);
});

test("stale booking outcomes cannot update a different Candidate context", async () => {
  let resolveSubmit;
  let readbacks = 0;
  const ui = harness({ transport: {
    ContractVersion: 1,
    getCapability: async () => capability(),
    submit: () => new Promise((resolve) => { resolveSubmit = resolve; }),
    getStatus: async () => { throw new Error("must not poll stale operation"); }
  } });
  ui.context.refreshCoreCandidate = async () => { readbacks++; };
  await ui.context.loadRound1BookingCapabilities();
  const click = ui.button.dispatch("click");
  await new Promise((resolve) => setImmediate(resolve));
  ui.context.selectedCandidate = { id: otherCandidateId, status: "waiting" };
  ui.context.invalidateRound1Availability(true);
  resolveSubmit(result("Confirmed", { committed: true }));
  await click;

  assert.equal(readbacks, 0);
  assert.equal(ui.context.selectedCandidate.id, otherCandidateId);
  assert.equal(ui.context.__round1Booking.state, "Unavailable");
});

test("manual and synthetic scheduling scopes cannot submit a booking", async () => {
  let submissions = 0;
  const transport = {
    ContractVersion: 1,
    getCapability: async () => capability(),
    submit: async () => { submissions++; return result("Pending"); },
    getStatus: async () => result("Indeterminate")
  };
  const manual = harness({ transport, manual: true });
  await manual.context.loadRound1BookingCapabilities();
  assert.equal(manual.button.disabled, true);
  await manual.button.dispatch("click");
  assert.equal(submissions, 0);

  const synthetic = harness({ transport });
  synthetic.context.environmentPolicy.syntheticDataOnly = true;
  await synthetic.context.loadRound1BookingCapabilities();
  assert.equal(synthetic.button.disabled, true);
  await synthetic.button.dispatch("click");
  assert.equal(submissions, 0);
});

function startBookingBridge() {
  const project = path.join(__dirname, "BookingPersistence", "BookingPersistence.Tests.csproj");
  execFileSync("dotnet", ["build", project, "-c", "Release", "--nologo"], {
    stdio: "pipe"
  });
  const assembly = path.join(__dirname, "BookingPersistence", "bin", "Release",
    "net8.0", "BookingPersistence.Tests.dll");
  const child = spawn("dotnet", [assembly, "--booking-bridge"], {
    stdio: ["pipe", "pipe", "pipe"]
  });
  const output = readline.createInterface({ input: child.stdout });
  const pending = [];
  let stderr = "";
  child.stderr.setEncoding("utf8");
  child.stderr.on("data", (chunk) => { stderr += chunk; });
  output.on("line", (line) => {
    const resolve = pending.shift();
    if (!resolve) return;
    try {
      const envelope = JSON.parse(line);
      if (envelope.Error) resolve.reject(new Error(envelope.Error));
      else resolve.resolve(envelope.Result);
    } catch (error) {
      resolve.reject(new Error(`Invalid offline bridge response: ${error.message}`));
    }
  });
  child.on("exit", (code) => {
    while (pending.length) {
      pending.shift().reject(new Error(`Offline bridge exited (${code}): ${stderr}`));
    }
  });
  return {
    call(method, payload = {}) {
      return new Promise((resolve, reject) => {
        pending.push({ resolve, reject });
        child.stdin.write(`${JSON.stringify({ Method: method, Payload: payload })}\n`);
      });
    },
    close() {
      child.stdin.end();
      child.kill();
      output.close();
    }
  };
}

for (const mode of ["online", "offline"]) {
test(`actual Console ${mode} handler completes through the legacy offline service and SDK bridge`, async (t) => {
  const bridge = startBookingBridge();
  t.after(() => bridge.close());
  let responseLost = false;
  let statusReads = 0;
  let issuedCapability;
  const transport = {
    ContractVersion: 1,
    getCapability: async (request) => {
      issuedCapability = await bridge.call("getCapability", request);
      return issuedCapability;
    },
    submit: async (command) => {
      const response = await bridge.call("submit", command);
      if (!responseLost) {
        responseLost = true;
        throw new Error("SYNTHETIC_CLIENT_RESPONSE_LOST");
      }
      return response;
    },
    getStatus: (request) => {
      statusReads++;
      return bridge.call("getStatus", request);
    }
  };
  const ui = harness({
    transport,
    mode,
    candidateId,
    readback: (id) => bridge.call("readback", { CandidateId: id })
  });

  await ui.context.loadRound1BookingCapabilities();
  assert.equal(ui.button.disabled, false, ui.$("scheduling-booking-status").textContent);
  await ui.button.dispatch("click");

  assert.equal(responseLost, true);
  assert.equal(statusReads, 1);
  assert.equal(ui.context.__round1Booking.state, "Confirmed");
  assert.equal(ui.context.selectedCandidate.status, "scheduled");
  assert.match(ui.$("scheduling-booking-status").textContent,
    /confirmed by Candidate and schedule readback/);

  const diagnostics = await bridge.call("diagnostics");
  assert.equal(diagnostics.CreateCount, 1);
  assert.equal(diagnostics.ConditionalPatchCount, 1);
  assert.equal(diagnostics.CandidateStatus, 100010003);
  assert.equal(diagnostics.HistoryCount, 1);
  assert.equal(diagnostics.ReceiptCount, 2);
  assert.equal(diagnostics.ScheduleCount, 1);

  await assert.rejects(bridge.call("submit", {
    OperationId: operationId,
    CandidateId: candidateId,
    ExpectedCandidateRowVersion: issuedCapability.ExpectedCandidateRowVersion,
    CapabilityToken: issuedCapability.CapabilityToken,
    Mode: mode === "online" ? "Online" : "Onsite",
    SelectedStartUtc: "2026-12-10T02:15:00.000Z",
    SelectedEndUtc: "2026-12-10T02:45:00.000Z"
  }), /BOOKING_IDEMPOTENCY_CONFLICT|BOOKING_SELECTION_STALE_OR_INVALID/);
  const afterReplay = await bridge.call("diagnostics");
  assert.equal(afterReplay.CreateCount, 1);
  assert.equal(afterReplay.HistoryCount, 1);
});
}
