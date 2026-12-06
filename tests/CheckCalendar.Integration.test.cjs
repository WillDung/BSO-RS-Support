"use strict";

const assert = require("node:assert/strict");
const crypto = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");
const { createSimulatedIsolatedPolicy, createUi } = require("./helpers/AvailabilityConsoleHarness.cjs");
const { runFlow } = require("./helpers/AvailabilityFlowHarness.cjs");
const { assertGuardAvailable, invokeGuard } = require("./helpers/AvailabilityGuardBridge.cjs");
const { IDS, buildFixture, providerResult } = require("./helpers/CheckCalendarFixtures.cjs");

const schema = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "solutions", "Entities",
  "os_sr_avq", "AvailabilityQuery.schema.json"), "utf8")).table;
const flow = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "solutions", "AvailabilityQuery",
  "os_sr_avchk.clientdata.json"), "utf8")).properties.definition;
const TERMINAL_FIELDS = [
  "os_sr_avq_corr", "os_sr_avq_err", "os_sr_avq_exp", "os_sr_avq_qat",
  "os_sr_avq_rsn", "os_sr_avq_slts", "os_sr_avq_stat"
];

test("Console template cache tokens match the current executable resources", () => {
  const directory = path.join(__dirname, "..", "solutions", "CandidateConsole",
    "WebResources", "os_", "bso");
  const html = fs.readFileSync(path.join(directory, "candidate-console.html"), "utf8");
  for (const script of [
    "candidate-console-environment.js", "candidate-console-policy.js",
    "candidate-console.js"
  ]) {
    const pattern = new RegExp(`src="${script.replace(/\./g, "\\.")}(?:\\?[^"]*)?"`, "g");
    const matches = html.match(pattern) || [];
    assert.equal(matches.length, 1, `${script} must have exactly one versioned reference`);
    const hash = crypto.createHash("sha256").update(fs.readFileSync(path.join(directory, script)))
      .digest("hex").slice(0, 12);
    assert.equal(matches[0], `src="${script}?v=${hash}"`, `${script} cache token must match its source`);
  }
  const css = "candidate-console.css";
  const cssHash = crypto.createHash("sha256").update(fs.readFileSync(path.join(directory, css)))
    .digest("hex").slice(0, 12);
  assert.equal((html.match(/href="candidate-console\.css(?:\?[^"]*)?"/g) || []).length, 1);
  assert.ok(html.includes(`href="${css}?v=${cssHash}"`));
  assert.doesNotMatch(html, /(?:src|href)="candidate-console-availability\.js(?:\?[^"]*)?"/);
});

test("Graph fixture supplies one hour of common availability or no common interval", () => {
  const schedules = ["ta@example.invalid", "room@example.invalid"];
  const open = providerResult({ schedules });
  assert.deepEqual(open.value.map((calendar) => calendar.scheduleId), schedules);
  assert.deepEqual(open.value.map((calendar) => calendar.availabilityView), [
    "0000" + "2".repeat(28), "0000" + "2".repeat(28)
  ]);
  assert.deepEqual(open.value.map((calendar) => calendar.workingHours.timeZone.name),
    ["SE Asia Standard Time", "SE Asia Standard Time"]);
  const busyRoom = providerResult({ schedules, roomBusy: true });
  assert.equal(busyRoom.value[1].availabilityView, "2".repeat(32));
  assert.ok(providerResult({ schedules, empty: true }).value.every(
    (calendar) => calendar.availabilityView === "2".repeat(32)));
  assert.equal(providerResult({ schedules, timezone: "Pacific Standard Time" })
    .value[0].workingHours.timeZone.name, "Pacific Standard Time");
});

async function exercise({ onsite = false, roomBusy = false, empty = false, fault,
  drift = false, timezone, duplicate = false, referenceChangedBeforeProvider,
  duration = 60, incompleteCoverage = false } = {}) {
  assertGuardAvailable();
  const fixture = buildFixture();
  const references = structuredClone(fixture.references);
  let persisted;
  let original;
  let graphResponse;
  let providerAttempts = 0;
  const readStates = [];
  const providerInputs = [];
  const terminalWrites = [];
  const connectorCalls = [];
  const guard = (operation, payload, expectedEtag) => invokeGuard({
    operation, payload, query: persisted, references,
    now: fixture.now, expectedEtag,
    settings: fixture.settings, caller: operation === "Create" ? "requester" : "writer"
  });
  const ui = await createUi({
    policy: createSimulatedIsolatedPolicy(),
    requestId: IDS.query,
    clock: () => Date.parse(fixture.now),
    values: {
      "availability-mode": onsite ? "100000001" : "100000000",
      "availability-start": fixture.localStart,
      "availability-end": fixture.localEnd,
      "availability-duration": String(duration)
    },
    create(table, payload) {
      assert.equal(table, schema.logicalName);
      assert.equal(payload.os_sr_avq_mod, onsite ? 100000001 : 100000000);
      assert.equal(payload.os_sr_avq_strt, fixture.start.toISOString());
      assert.equal(payload.os_sr_avq_end, fixture.end.toISOString());
      assert.equal(payload.os_sr_avq_dur, duration);
      const admitted = guard("Create", payload);
      assert.equal(admitted.accepted, true, admitted.error);
      persisted = { ...admitted.row, os_sr_avqid: IDS.query };
      assert.equal(persisted.os_sr_avq_stat, 100000000);
      original = structuredClone(persisted);
      return { id: IDS.query };
    },
    read(id, table) {
      assert.equal(table, schema.logicalName);
      assert.equal(id, IDS.query);
      readStates.push(persisted.os_sr_avq_stat);
      return structuredClone(persisted);
    }
  });

  await ui.submit();
  assert.equal(ui.calls.creates.length, 1);
  assert.deepEqual(readStates, [100000000], "Submit reads the Pending row immediately.");
  assert.match(ui.get("availability-result").textContent, /pending/i);
  assert.equal(ui.calls.timers.length, 1);
  if (duplicate) {
    await ui.submit();
    assert.equal(ui.calls.creates.length, 1, "Pending submissions must not create another request.");
    assert.deepEqual(readStates, [100000000], "Duplicate submission must not read or restart polling.");
  }
  if (referenceChangedBeforeProvider === "ta") references.ta.email = "other-ta@example.invalid";
  if (referenceChangedBeforeProvider === "location") references.location.roomEmail = "other-room@example.invalid";

  await runFlow({
    query: persisted,
    parameters: fixture.parameters,
    now: fixture.now,
    async getItem(parameters, actionName) {
      connectorCalls.push({ operation: "GetItem", actionName, entity: parameters.entityName });
      if (parameters.entityName === "os_sr_avqs") {
        assert.equal(parameters.recordId, IDS.query);
        return structuredClone(persisted);
      }
      if (parameters.entityName === "os_sr_tas") {
        assert.equal(parameters.recordId, references.ta.id);
        return {
          os_sr_taid: references.ta.id, statecode: references.ta.statecode,
          os_sr_ta_eml: references.ta.email
        };
      }
      assert.equal(parameters.entityName, "os_sr_locs");
      assert.equal(parameters.recordId, references.location.id);
      return {
        os_sr_locid: references.location.id, statecode: references.location.statecode,
        os_sr_loc_rmeml: references.location.roomEmail
      };
    },
    async graph(parameters, actionName) {
      providerAttempts++;
      assert.equal(actionName, "Find_meeting_times");
      assert.deepEqual(Object.keys(parameters).sort(), [
        "request/body", "request/method", "request/url"
      ].sort());
      assert.equal(parameters["request/method"], "POST");
      assert.equal(parameters["request/url"], "/v1.0/me/calendar/getSchedule");
      const request = JSON.parse(parameters["request/body"]);
      assert.deepEqual(request, {
        schedules: [references.ta.email, ...(onsite ? [references.location.roomEmail] : [])],
        startTime: { dateTime: `${fixture.localStart}:00`, timeZone: "SE Asia Standard Time" },
        endTime: { dateTime: `${fixture.localEnd}:00`, timeZone: "SE Asia Standard Time" },
        availabilityViewInterval: 15
      });
      providerInputs.push({
        ta: request.schedules[0],
        room: request.schedules[1] || ""
      });
      if (drift) references.ta.email = "changed@example.invalid";
      if (fault) {
        const error = new Error("SYNTHETIC_PROVIDER_BODY_NOT_FOR_PERSISTENCE");
        error.statusCode = fault;
        throw error;
      }
      graphResponse = providerResult({ schedules: request.schedules, roomBusy, empty, timezone });
      if (incompleteCoverage)
        graphResponse.value[0].availabilityView = graphResponse.value[0].availabilityView.slice(0, -1);
      return graphResponse;
    },
    async completeQuery(parameters, actionName) {
      connectorCalls.push({ operation: "PerformUnboundAction", actionName, entity: "os_sr_avqs" });
      assert.equal(parameters.actionName, "os_sr_avq_complete");
      assert.equal(parameters["item/QueryId"], IDS.query);
      const inputs = Object.fromEntries(Object.entries(parameters)
        .filter(([key]) => key.startsWith("item/")).map(([key, value]) => [key.slice(5), value]));
      assert.deepEqual(Object.keys(inputs).sort(), [
        "QueryId", "ExpectedRowVersion", "CorrelationId", "TerminalStatus",
        "SlotsJson", "ReasonCode", "ErrorCode", "QueriedAt", "ExpiresAt", "ProviderResponse"
      ].sort());
      assert.equal(inputs.ExpectedRowVersion, persisted["@odata.etag"]);
      if (graphResponse) assert.deepEqual(JSON.parse(inputs.ProviderResponse), graphResponse);
      else assert.equal(inputs.ProviderResponse, null);
      const admitted = guard("Complete", inputs);
      assert.equal(admitted.accepted, true, admitted.error);
      assert.equal(admitted.resultCode, "Applied");
      assert.equal(admitted.conditionalWrites, 1);
      const patch = Object.fromEntries(TERMINAL_FIELDS.map(key => [key, admitted.row[key]]));
      terminalWrites.push(patch);
      persisted = admitted.row;
      return { ResultCode: admitted.resultCode };
    }
  });

  assert.equal(providerAttempts, 1);
  assert.equal(connectorCalls.filter((call) => call.operation === "PerformUnboundAction").length, 1);
  assert.equal(terminalWrites.length, 1, "The Flow must persist exactly one acknowledged terminal result.");
  const terminal = terminalWrites[0];
  const validStates = schema.choices.os_sr_avq_stat.map((choice) => choice.value);
  assert.equal(validStates.includes(terminal.os_sr_avq_stat), true);
  for (const [key, value] of Object.entries(original)) {
    if (!TERMINAL_FIELDS.includes(key) && key !== "@odata.etag") assert.deepEqual(persisted[key], value);
  }
  assert.equal(Date.parse(terminal.os_sr_avq_exp) - Date.parse(terminal.os_sr_avq_qat), 600000);
  assert.doesNotMatch(JSON.stringify(Object.values(persisted)), /@|SYNTHETIC_PROVIDER/);
  await ui.calls.timers.shift()();
  assert.equal(ui.calls.timers.length, 0);
  assert.equal(ui.calls.creates.length, 1);
  assert.equal(ui.calls.reads.length, 2, "One initial read and one terminal poll are expected.");
  assert.deepEqual(readStates, [100000000, terminal.os_sr_avq_stat]);
  assert.equal(connectorCalls.every((call) =>
    ["os_sr_avqs", "os_sr_tas", "os_sr_locs"].includes(call.entity)), true);
  return { ui, terminal, fixture, connectorCalls, providerInputs };
}

test("Console payload and existing Pending trigger agree with the schema", () => {
  const trigger = Object.values(flow.triggers);
  assert.equal(trigger.length, 1);
  assert.equal(trigger[0].inputs.parameters["subscriptionRequest/entityname"], schema.logicalName);
  assert.equal(trigger[0].inputs.parameters["subscriptionRequest/message"], 1);
  assert.equal(trigger[0].inputs.parameters["subscriptionRequest/filterexpression"],
    "os_sr_avq_stat eq 100000000");
  assert.equal(schema.ownership, "UserOwned");
  assert.deepEqual(schema.choices.os_sr_avq_stat.map((choice) => choice.label),
    ["Pending", "Available", "NoSlots", "Failed"]);
});

test("The actual policy blocks synthetic availability until isolation is established", async () => {
  const ui = await createUi();
  await ui.submit();
  await ui.refresh();
  assert.equal(ui.calls.references.length, 0);
  assert.equal(ui.calls.creates.length, 0);
  assert.equal(ui.calls.reads.length, 0);
  assert.equal(ui.get("availability-submit").disabled, true);
});

for (const onsite of [false, true]) {
  test(`With simulated isolation: ${onsite ? "Onsite" : "Online"} Console -> real guard -> actual Flow -> real guard -> visible slots`,
    async () => {
      const result = await exercise({ onsite, duplicate: true });
      assert.equal(result.terminal.os_sr_avq_stat, 100000001);
      assert.equal(result.terminal.os_sr_avq_rsn, null);
      assert.equal(result.terminal.os_sr_avq_err, null);
      assert.equal(result.terminal.os_sr_avq_slts, result.fixture.canonicalSlots);
      const children = result.ui.get("availability-result").children;
      assert.equal(children[0].textContent, "Available slots:");
      assert.equal(children[1].children.length, 1);
      assert.match(children[1].children[0].textContent, /09:00.*10:00.*Vietnam time/);
    });
}

for (const duration of [30, 45]) {
  test(`With simulated isolation: ${duration}-minute slots retain duration on quarter-hour starts`,
    async () => {
      const { terminal, ui, fixture } = await exercise({ duration });
      assert.equal(terminal.os_sr_avq_stat, 100000001);
      const slots = JSON.parse(terminal.os_sr_avq_slts);
      const expectedCount = duration === 30 ? 3 : 2;
      assert.equal(slots.length, expectedCount);
      for (const [index, slot] of slots.entries()) {
        assert.equal(Date.parse(slot.startUtc), fixture.start.getTime() + index * 900000);
        assert.equal(Date.parse(slot.endUtc) - Date.parse(slot.startUtc), duration * 60000);
      }
      assert.equal(ui.get("availability-result").children[1].children.length, expectedCount);
    });
}

for (const scenario of [{ onsite: true, roomBusy: true }, { empty: true }]) {
  test(scenario.roomBusy ? "With simulated isolation: a busy room is excluded from the complete path" :
    "With simulated isolation: no free Graph intervals produce safe NoSlots in Console", async () => {
    const { terminal, ui } = await exercise(scenario);
    assert.equal(terminal.os_sr_avq_stat, 100000002);
    assert.equal(terminal.os_sr_avq_rsn, "NO_COMMON_SLOT");
    assert.equal(terminal.os_sr_avq_err, null);
    assert.equal(terminal.os_sr_avq_slts, "[]");
    assert.match(ui.get("availability-result").textContent, /No common slots/);
  });
}

for (const scenario of [
  { options: { fault: 429 }, error: "PROVIDER_THROTTLED", display: /Calendar service is busy/ },
  { options: { drift: true }, error: "PROVIDER_RESPONSE_INVALID", display: /Availability data could not be verified/ },
  { options: { incompleteCoverage: true }, error: "PROVIDER_RESPONSE_INVALID",
    display: /Availability data could not be verified/ },
  { options: { timezone: "Pacific Standard Time" }, error: "PROVIDER_TIMEZONE_UNSUPPORTED",
    display: /timezone could not be verified/ }
]) {
  test(`With simulated isolation: ${scenario.options.incompleteCoverage ? "incomplete coverage" :
    "complete path"} fails closed with ${scenario.error}`, async () => {
    const { terminal, ui } = await exercise(scenario.options);
    assert.equal(terminal.os_sr_avq_stat, 100000003);
    assert.equal(terminal.os_sr_avq_rsn, null);
    assert.equal(terminal.os_sr_avq_err, scenario.error);
    assert.equal(terminal.os_sr_avq_slts, "[]");
    assert.match(ui.get("availability-result").textContent, scenario.display);
    assert.doesNotMatch(ui.get("availability-result").textContent, /@|SYNTHETIC_PROVIDER/);
  });
}

for (const [reference, target, changedAddress] of [
  ["ta", "ta", "other-ta@example.invalid"],
  ["location", "room", "other-room@example.invalid"]
]) {
  test(`Characterization: same-ID ${reference} mailbox changed after Create reaches the local Graph callback`,
    async () => {
      const { providerInputs } = await exercise({ onsite: true, referenceChangedBeforeProvider: reference });
      assert.equal(providerInputs.length, 1);
      assert.equal(providerInputs[0][target], changedAddress);
    });
}

test("With simulated isolation: an invalid Console window never reaches Dataverse or Graph", async () => {
  const ui = await createUi({
    policy: createSimulatedIsolatedPolicy(),
    values: { "availability-start": "2099-01-05T09:00+07:00" }
  });
  await ui.submit();
  assert.equal(ui.calls.creates.length, 0);
  assert.equal(ui.calls.reads.length, 0);
});
