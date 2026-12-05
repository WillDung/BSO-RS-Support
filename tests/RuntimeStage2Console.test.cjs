const assert = require("node:assert/strict");
const { spawn, execFileSync } = require("node:child_process");
const fs = require("node:fs");
const path = require("node:path");
const readline = require("node:readline");
const test = require("node:test");
const vm = require("node:vm");

const root = path.join(__dirname, "..");
const source = fs.readFileSync(path.join(root, "solutions/CandidateConsole/WebResources/os_/bso/candidate-console.js"), "utf8");
const candidateId = "11111111-1111-4111-8111-111111111111";
const operationId = "33333333-3333-4333-8333-333333333333";
let bridgeBuilt = false;

function extract(name) {
  const start = source.search(new RegExp(`^  (?:async )?function ${name}\\(`, "m"));
  const end = source.indexOf("\n  }", start);
  assert.ok(start >= 0 && end > start, `Production handler missing: ${name}`);
  return source.slice(start, end + 4);
}

function startBridge() {
  const project = path.join(__dirname, "RuntimeStage2Combined/RuntimeStage2Combined.Tests.csproj");
  if (!bridgeBuilt) {
    execFileSync("dotnet", ["build", project, "-c", "Release", "--nologo"], { stdio: "inherit" });
    bridgeBuilt = true;
  }
  const assembly = path.join(__dirname, "RuntimeStage2Combined/bin/Release/net8.0/RuntimeStage2Combined.Tests.dll");
  const child = spawn("dotnet", [assembly, "--console-bridge"], { stdio: ["pipe", "pipe", "pipe"] });
  const pending = [];
  const lines = readline.createInterface({ input: child.stdout });
  let stderr = "";
  child.stderr.on("data", (chunk) => { stderr += chunk; });
  lines.on("line", (line) => {
    const next = pending.shift();
    if (!next) return;
    try {
      const envelope = JSON.parse(line);
      if (envelope.Error) next.reject(new Error(envelope.Error));
      else next.resolve(envelope.Result);
    } catch (error) {
      next.reject(error);
    }
  });
  child.on("exit", (code) => {
    while (pending.length) pending.shift().reject(new Error(`Bridge exited ${code}: ${stderr}`));
  });
  return {
    call(method, payload = {}) {
      return new Promise((resolve, reject) => {
        pending.push({ resolve, reject });
        child.stdin.write(`${JSON.stringify({ Method: method, Payload: payload })}\n`);
      });
    },
    close() { child.stdin.end(); lines.close(); child.kill(); }
  };
}

function consoleHarness(bridge, mode, startUtc, endUtc) {
  const elements = new Map();
  const button = {
    disabled: true, textContent: "", handler: null,
    addEventListener(type, handler) { if (type === "click") this.handler = handler; },
    async click() { await this.handler({ preventDefault() {} }); }
  };
  const $ = (id) => {
    if (id === "scheduling-booking-confirm") return button;
    if (!elements.has(id)) elements.set(id, { dataset: {}, textContent: "" });
    return elements.get(id);
  };
  let submits = 0;
  let reads = 0;
  let readbacks = 0;
  const requests = [];
  const transport = {
    ContractVersion: 1,
    getCapability: (request) => { requests.push(["getCapability", request]); return bridge.call("getCapability", request); },
    submit: (request) => { submits++; requests.push(["submit", request]); return bridge.call("submit", request); },
    getStatus: (request) => { reads++; requests.push(["getStatus", request]); return bridge.call("getStatus", request); }
  };
  const context = {
    busy: false, workspaceReady: true, referencesReady: true,
    referenceMode: "NORMAL", environmentPolicy: { syntheticDataOnly: false },
    selectedCandidate: { id: candidateId, status: "waiting" },
    selectedSchedule: null, scheduleMode: "new", scheduleRows: [],
    TABLES: { candidate: { id: "id", status: "status" }, interview: { start: "start", end: "end" } },
    STATUS: { waitingManualScheduling: "waiting", round1Scheduled: "scheduled" },
    window: { parent: { BsoRsCandidateBookingContract: transport },
      setTimeout(resolve) { queueMicrotask(resolve); return 1; } },
    $, updateRound1AvailabilityControls() { context.updateRound1BookingControls(); },
    isCandidateCoreEnabled: () => true, isCandidateAllowedByDataMode: () => true,
    requiresTrustedScheduleAvailability: () => true, isManualRound1Scheduling: () => false,
    selectedRound1InterviewType: () => mode === "Online" ? "online" : "offline",
    selectedVerifiedRound1Slot: () => ({ startUtc, endUtc }),
    setBusy(value) { context.busy = value; }, isActiveSchedule: () => false,
    refreshCoreCandidate: async () => { readbacks++; throw new Error("UNEXPECTED_READBACK"); },
    showNotice: () => { throw new Error("UNEXPECTED_CONFIRMATION"); },
    newCorrelationId: () => operationId
  };
  const stateStart = source.indexOf("  const ROUND1_BOOKING_POLL_ATTEMPTS");
  const stateEnd = source.indexOf("  const referenceRequests", stateStart);
  assert.ok(stateStart >= 0 && stateEnd > stateStart);
  vm.createContext(context);
  vm.runInContext([
    source.slice(stateStart, stateEnd),
    ...["round1BookingTransport", "validateRound1BookingCapability", "validateRound1BookingResult",
      "setRound1BookingStatus", "updateRound1BookingControls", "loadRound1BookingCapabilities",
      "completeRound1BookingResult", "pollRound1BookingStatus", "confirmRound1Booking",
      "bindRound1BookingEvents"].map(extract),
    "globalThis.__booking = round1Booking;"
  ].join("\n"), context);
  context.bindRound1BookingEvents();
  return { context, button, $, requests, counts: () => ({ submits, reads, readbacks }) };
}

for (const mode of ["Online", "Onsite"]) {
  test(`Console ${mode} submit and polling remain unresolved without worker dispatch`, async (t) => {
    const bridge = startBridge();
    t.after(() => bridge.close());
    const start = new Date();
    start.setUTCHours(2, 0, 0, 0);
    start.setUTCDate(start.getUTCDate() + 10);
    const end = new Date(start.getTime() + 30 * 60 * 1000);
    const ui = consoleHarness(bridge, mode, start.toISOString(), end.toISOString());
    await ui.context.loadRound1BookingCapabilities();
    assert.equal(ui.button.disabled, false, ui.$("scheduling-booking-status").textContent);
    await ui.button.click();
    assert.equal(ui.context.__booking.state, "ReconciliationRequired");
    assert.match(ui.$("scheduling-booking-status").textContent, /unresolved|Reconcile/i);
    assert.deepEqual(ui.counts(), { submits: 1, reads: 4, readbacks: 0 });
    assert.deepEqual(ui.requests.map(([method]) => method),
      ["getCapability", "submit", "getStatus", "getStatus", "getStatus", "getStatus"]);
    const command = ui.requests[1][1];
    assert.equal(command.CandidateId, candidateId);
    assert.equal(command.OperationId, operationId);
    assert.equal(command.Mode, mode);
    assert.equal(command.SelectedStartUtc, start.toISOString());
    assert.equal(command.SelectedEndUtc, end.toISOString());
    assert.ok(command.ExpectedCandidateRowVersion);
    assert.ok(command.CapabilityToken);
    for (const [, request] of ui.requests.slice(2)) {
      assert.deepEqual({ ...request }, { CandidateId: candidateId, OperationId: operationId });
    }
    const rows = await bridge.call("diagnostics");
    assert.deepEqual(rows, { CandidateStatus: 100010002, WorkCount: 1, IntentCount: 1,
      ReceiptCount: 1, ReservationCount: mode === "Online" ? 2 : 3, HistoryCount: 0 });
    await ui.button.click();
    assert.deepEqual(ui.counts(), { submits: 1, reads: 9, readbacks: 0 });
    for (const [, request] of ui.requests.slice(6)) {
      assert.deepEqual({ ...request }, { CandidateId: candidateId, OperationId: operationId });
    }
    assert.deepEqual(await bridge.call("diagnostics"), rows);
  });
}
