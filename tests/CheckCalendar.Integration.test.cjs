"use strict";

const assert = require("node:assert/strict");
const crypto = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");
const { createSimulatedIsolatedPolicy, createUi } = require("./helpers/AvailabilityConsoleHarness.cjs");
const { runFlow } = require("./helpers/AvailabilityFlowHarness.cjs");
const { invokeGuard } = require("./helpers/AvailabilityGuardBridge.cjs");
const { IDS, buildFixture, providerResult } = require("./helpers/CheckCalendarFixtures.cjs");

const schema = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "solutions", "Entities",
  "os_sr_avq", "AvailabilityQuery.schema.json"), "utf8")).table;
const flow = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "solutions", "AvailabilityQuery",
  "os_sr_avchk.clientdata.json"), "utf8")).properties.definition;
const TERMINAL_FIELDS = [
  "os_sr_avq_corr", "os_sr_avq_err", "os_sr_avq_exp", "os_sr_avq_qat",
  "os_sr_avq_rsn", "os_sr_avq_slts", "os_sr_avq_stat"
];

function getAvailabilityEvidence(terminal) {
  return JSON.parse(terminal.os_sr_avq_slts);
}

function getWindows(terminal) {
  const evidence = getAvailabilityEvidence(terminal);
  return Array.isArray(evidence) ? evidence : evidence.windows;
}

test("Console cache checks distinguish source scripts from target-bound environment configuration", () => {
  const directory = path.join(__dirname, "..", "solutions", "CandidateConsole",
    "WebResources", "os_", "bso");
  const html = fs.readFileSync(path.join(directory, "candidate-console.html"), "utf8");
  for (const script of ["candidate-console-policy.js", "candidate-console.js"]) {
    const pattern = new RegExp(`src="${script.replace(/\./g, "\\.")}(?:\\?[^"]*)?"`, "g");
    const matches = html.match(pattern) || [];
    assert.equal(matches.length, 1, `${script} must have exactly one versioned reference`);
    const hash = crypto.createHash("sha256").update(fs.readFileSync(path.join(directory, script)))
      .digest("hex").slice(0, 12);
    assert.equal(matches[0], `src="${script}?v=${hash}"`, `${script} cache token must match its source`);
  }
  const environmentReferences = html.match(
    /src="candidate-console-environment\.js\?v=([a-f0-9]{12})"/g) || [];
  assert.equal(environmentReferences.length, 1,
    "The target-bound environment resource must retain one versioned reference.");
  const environment = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "docs",
    "CANDIDATE_CONSOLE_NORMAL_MODE_RELEASE_MANIFEST.json"), "utf8"))
    .resources.find((resource) => resource.name === "os_/bso/candidate-console-environment.js");
  assert.equal(environment.sha256, "EXTERNAL_TARGET_CONFIGURATION",
    "The deployment manifest intentionally does not store generated target configuration.");
  assert.match(fs.readFileSync(path.join(directory, "candidate-console-environment.js"), "utf8"),
    /mode:\s*"UNCONFIGURED"/,
    "The checked-in environment file is a template, not the target-bound cache source.");
});

async function exercise({ onsite = false, roomBusy = false, empty = false, fault,
  drift = false, timezone, duplicate = false, referenceChangedBeforeProvider,
  duration = 60, freeIntervals, itemStatus, scheduleItems, responseMutation,
  directRequest = false } = {}) {
  const fixture = buildFixture();
  const references = structuredClone(fixture.references);
  let persisted;
  let original;
  let graphResponse;
  let providerAttempts = 0;
  const graphRequests = [];
  const terminalWrites = [];
  const completionResults = [];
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
      return createQuery(payload);
    },
    read(id, table) {
      assert.equal(table, schema.logicalName);
      assert.equal(id, IDS.query);
      return structuredClone(persisted);
    }
  });

  function createQuery(payload) {
    const admitted = guard("Create", payload);
    assert.equal(admitted.accepted, true, admitted.error);
    persisted = { ...admitted.row, os_sr_avqid: IDS.query };
    assert.equal(persisted.os_sr_avq_stat, 100000000);
    original = structuredClone(persisted);
    return { id: IDS.query };
  }

  if (directRequest) {
    const payload = {
      os_sr_avqid: IDS.query,
      os_sr_avq_corr: IDS.query,
      "os_sr_avq_ta@odata.bind": `/os_sr_tas(${references.ta.id})`,
      os_sr_avq_mod: onsite ? 100000001 : 100000000,
      os_sr_avq_strt: fixture.start.toISOString(),
      os_sr_avq_end: fixture.end.toISOString(),
      os_sr_avq_dur: duration
    };
    if (onsite) payload["os_sr_avq_loc@odata.bind"] = `/os_sr_locs(${references.location.id})`;
    createQuery(payload);
  } else {
    await ui.submit();
    assert.equal(ui.calls.creates.length, 1);
    assert.match(ui.get("availability-result").textContent, /pending/i);
    assert.equal(ui.calls.timers.length, 1);
    if (duplicate) {
      await ui.submit();
      assert.equal(ui.calls.creates.length, 1, "Pending submissions must not create another request.");
    }
  }
  if (referenceChangedBeforeProvider === "ta") references.ta.email = "other-ta@example.invalid";
  if (referenceChangedBeforeProvider === "location") references.location.roomEmail = "other-room@example.invalid";

  const flowResult = await runFlow({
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
      assert.deepEqual(Object.keys(parameters).sort(),
        ["request/body", "request/method", "request/url"]);
      assert.equal(parameters["request/method"], "POST");
      assert.equal(parameters["request/url"], "/v1.0/me/calendar/getSchedule");
      const request = JSON.parse(parameters["request/body"]);
      const requestedSchedules = [
        references.ta.email,
        ...(onsite ? [references.location.roomEmail] : [])
      ];
      assert.deepEqual(request.schedules, requestedSchedules);
      assert.equal(request.availabilityViewInterval, 15);
      assert.deepEqual(request.startTime, {
        dateTime: `${fixture.localStart.slice(0, 10)}T09:00:00`,
        timeZone: "SE Asia Standard Time"
      });
      assert.deepEqual(request.endTime, {
        dateTime: `${fixture.localStart.slice(0, 10)}T17:00:00`,
        timeZone: "SE Asia Standard Time"
      });
      graphRequests.push(request);
      connectorCalls.push({ operation: "InvokeHttp", actionName, entity: "graph" });
      if (drift) references.ta.email = "changed@example.invalid";
      if (fault) {
        const error = new Error("SYNTHETIC_PROVIDER_BODY_NOT_FOR_PERSISTENCE");
        error.statusCode = fault;
        throw error;
      }
      graphResponse = providerResult(fixture, {
        schedules: request.schedules, roomBusy, empty, freeIntervals, itemStatus, scheduleItems, timezone
      });
      if (responseMutation === "malformed") {
        graphResponse.value[0].availabilityView = graphResponse.value[0].availabilityView.slice(1);
      } else if (responseMutation === "wrongIdentity") {
        graphResponse.value[0].scheduleId = "unexpected@example.invalid";
      } else if (responseMutation === "missingCalendar") {
        graphResponse.value.pop();
      } else if (responseMutation === "duplicateCalendar") {
        graphResponse.value.push(structuredClone(graphResponse.value[0]));
      } else if (responseMutation === "extraCalendar") {
        graphResponse.value.push({
          ...structuredClone(graphResponse.value[0]),
          scheduleId: "extra@example.invalid"
        });
      } else if (["contradictoryUtc", "utcBusy", "localBusy"].includes(responseMutation)) {
        const day = fixture.localStart.slice(0, 10);
        const utc = responseMutation === "utcBusy";
        const local = responseMutation === "localBusy";
        graphResponse.value[0].scheduleItems = [{
          start: { dateTime: `${day}T${utc ? "02" : "09"}:00:00${local ? "" : "Z"}`,
            timeZone: utc ? "UTC" : "SE Asia Standard Time" },
          end: { dateTime: `${day}T${utc ? "02" : "09"}:15:00${local ? "" : "Z"}`,
            timeZone: utc ? "UTC" : "SE Asia Standard Time" },
          status: "busy"
        }];
      }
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
      completionResults.push(admitted.resultCode);
      return { ResultCode: admitted.resultCode };
    }
  });

  assert.equal(providerAttempts, 1);
  assert.equal(terminalWrites.length, 1, "The Flow must persist exactly one acknowledged terminal result.");
  assert.equal(flowResult.outputs.Write_terminal_result.body.ResultCode, "Applied");
  assert.deepEqual(completionResults, ["Applied"]);
  const terminal = terminalWrites[0];
  const validStates = schema.choices.os_sr_avq_stat.map((choice) => choice.value);
  assert.equal(validStates.includes(terminal.os_sr_avq_stat), true);
  for (const [key, value] of Object.entries(original)) {
    if (!TERMINAL_FIELDS.includes(key) && key !== "@odata.etag") assert.deepEqual(persisted[key], value);
  }
  assert.equal(Date.parse(terminal.os_sr_avq_exp) - Date.parse(terminal.os_sr_avq_qat), 600000);
  assert.doesNotMatch(JSON.stringify(Object.values(persisted)), /@|SYNTHETIC_PROVIDER/);
  if (!directRequest) {
    await ui.calls.timers.shift()();
    assert.equal(ui.calls.timers.length, 0);
    assert.equal(ui.calls.creates.length, 1);
  }
  assert.equal(connectorCalls.every((call) =>
    ["os_sr_avqs", "os_sr_tas", "os_sr_locs", "graph"].includes(call.entity)), true);
  return {
    ui, terminal, fixture, connectorCalls, graphRequests, graphResponse, completionResults, flowResult
  };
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
  test(`The guarded Graph evaluator returns schema-v2 ${onsite ? "TA and room" : "TA"} availability evidence`,
    async () => {
      const result = await exercise({ onsite, duplicate: true });
      assert.equal(result.terminal.os_sr_avq_stat, 100000001);
      assert.equal(result.terminal.os_sr_avq_rsn, null);
      assert.equal(result.terminal.os_sr_avq_err, null);
      const evidence = getAvailabilityEvidence(result.terminal);
      assert.equal(evidence.schemaVersion, 2);
      assert.deepEqual(evidence.windows.map((window) =>
        [Date.parse(window.startUtc), Date.parse(window.endUtc)]),
      [[result.fixture.start.getTime(), result.fixture.slotEnd.getTime()]]);
      assert.deepEqual(evidence.calendars.map((calendar) => calendar.role),
        onsite ? ["TA", "Room"] : ["TA"]);
      assert.ok(evidence.calendars.every((calendar) =>
        calendar.intervals.some((interval) => interval.state === "Unknown")));
      assert.deepEqual(result.graphRequests[0].schedules, [
        result.fixture.references.ta.email,
        ...(onsite ? [result.fixture.references.location.roomEmail] : [])
      ]);
      assert.equal(result.graphRequests[0].availabilityViewInterval, 15);
      assert.equal(result.graphResponse.value[0].availabilityView.length, 32);
      assert.equal(result.flowResult.outputs.Write_terminal_result.body.ResultCode, "Applied");
      assert.equal(result.ui.get("availability-result").textContent,
        "Availability result could not be verified.",
        "The separate legacy availability panel must fail closed on the v2 evidence contract.");
    });
}

test("With simulated isolation: 45-minute duration retains its merged free window", async () => {
  const { terminal, fixture, graphRequests, graphResponse, ui, flowResult } = await exercise({
    duration: 45, freeIntervals: [1, 2, 3, 4, 5]
  });
  const windows = getWindows(terminal);
  assert.equal(windows.length, 1);
  assert.equal(Date.parse(windows[0].startUtc), fixture.start.getTime() + 15 * 60000);
  assert.equal(Date.parse(windows[0].endUtc), fixture.start.getTime() + 90 * 60000);
  assert.ok(Date.parse(windows[0].endUtc) - Date.parse(windows[0].startUtc) >= 45 * 60000);
  assert.equal(graphRequests[0].availabilityViewInterval, 15);
  assert.equal(graphResponse.value[0].availabilityView.length, 32);
  assert.equal(flowResult.outputs.Write_terminal_result.body.ResultCode, "Applied");
  assert.equal(ui.get("availability-result").textContent, "Availability result could not be verified.");
});

test("The actual Graph evaluator rejects unknown, malformed, and mismatched coverage", async () => {
  const busyRoom = await exercise({ onsite: true, roomBusy: true });
  assert.equal(busyRoom.terminal.os_sr_avq_stat, 100000002);
  assert.equal(busyRoom.terminal.os_sr_avq_rsn, "NO_COMMON_SLOT");
  assert.deepEqual(getWindows(busyRoom.terminal), []);
  assert.equal(busyRoom.completionResults[0], "Applied");

  const noFreeIntervals = await exercise({ empty: true });
  assert.equal(noFreeIntervals.terminal.os_sr_avq_stat, 100000002);
  assert.equal(noFreeIntervals.terminal.os_sr_avq_rsn, "NO_COMMON_SLOT");
  assert.deepEqual(getWindows(noFreeIntervals.terminal), []);

  const unknown = await exercise({ itemStatus: "unknown" });
  assert.equal(unknown.terminal.os_sr_avq_stat, 100000002);
  assert.deepEqual(getWindows(unknown.terminal), []);

  for (const itemStatus of ["busy", "tentative", "workingElsewhere"]) {
    const occupied = await exercise({ itemStatus, freeIntervals: [0, 1, 2, 3] });
    assert.equal(occupied.terminal.os_sr_avq_stat, 100000002, itemStatus);
    assert.deepEqual(getWindows(occupied.terminal), [], itemStatus);
  }

  for (const responseMutation of [
    "malformed", "wrongIdentity", "missingCalendar", "duplicateCalendar", "extraCalendar",
    "contradictoryUtc"
  ]) {
    const result = await exercise({ onsite: true, responseMutation });
    assert.equal(result.terminal.os_sr_avq_stat, 100000003, responseMutation);
    assert.equal(result.terminal.os_sr_avq_err, "PROVIDER_RESPONSE_INVALID", responseMutation);
    assert.deepEqual(getWindows(result.terminal), [], responseMutation);
    assert.equal(result.completionResults[0], "Applied", responseMutation);
  }
});

test("Matching UTC and local schedule items both exclude the occupied interval", async () => {
  for (const responseMutation of ["utcBusy", "localBusy"]) {
    const result = await exercise({ responseMutation, freeIntervals: [0, 1, 2, 3], duration: 30 });
    const windows = getWindows(result.terminal);
    assert.equal(result.terminal.os_sr_avq_stat, 100000001, responseMutation);
    assert.equal(windows.some((window) =>
      Date.parse(window.startUtc) <= result.fixture.start.getTime() &&
      Date.parse(window.endUtc) > result.fixture.start.getTime()),
      false, responseMutation);
  }
});

test("The guarded Graph evaluator preserves exact-minute scheduleItems and Free windows", async () => {
  const fixture = buildFixture();
  const result = await exercise({
    directRequest: true,
    duration: 50,
    freeIntervals: Array.from({ length: 29 }, (_, index) => index + 3),
    scheduleItems: [{
      start: { dateTime: `${fixture.localStart.slice(0, 10)}T09:07:00`,
        timeZone: "SE Asia Standard Time" },
      end: { dateTime: `${fixture.localStart.slice(0, 10)}T09:43:00`,
        timeZone: "SE Asia Standard Time" },
      status: "busy"
    }]
  });
  const evidence = getAvailabilityEvidence(result.terminal);
  const intervals = evidence.calendars.find((calendar) => calendar.role === "TA").intervals;
  const busy = intervals.find((interval) => interval.state === "Busy");
  assert.equal(Date.parse(busy.startUtc), fixture.start.getTime() + 7 * 60000);
  assert.equal(Date.parse(busy.endUtc), fixture.start.getTime() + 43 * 60000);
  assert.ok(evidence.windows.some((window) =>
    Date.parse(window.startUtc) === fixture.start.getTime() + 43 * 60000));
});

for (const scenario of [
  { options: { fault: 429 }, error: "PROVIDER_THROTTLED", display: /Calendar service is busy/ },
  { options: { drift: true }, error: "PROVIDER_RESPONSE_INVALID", display: /Availability data could not be verified/ },
  { options: { timezone: "Pacific Standard Time" }, error: "PROVIDER_TIMEZONE_UNSUPPORTED",
    display: /timezone could not be verified/ }
]) {
  test(`With simulated isolation: complete path fails closed with ${scenario.error}`, async () => {
    const { terminal, ui } = await exercise(scenario.options);
    assert.equal(terminal.os_sr_avq_stat, 100000003);
    assert.equal(terminal.os_sr_avq_rsn, null);
    assert.equal(terminal.os_sr_avq_err, scenario.error);
    assert.deepEqual(getWindows(terminal), []);
    assert.match(ui.get("availability-result").textContent, scenario.display);
    assert.doesNotMatch(ui.get("availability-result").textContent, /@|SYNTHETIC_PROVIDER/);
  });
}

for (const [reference, target, changedAddress] of [
  ["ta", "ta", "other-ta@example.invalid"],
  ["location", "room", "other-room@example.invalid"]
]) {
  test(`Characterization: same-ID ${reference} mailbox changed before Graph request uses the new address`,
    async () => {
      const { graphRequests } = await exercise({
        onsite: true, referenceChangedBeforeProvider: reference
      });
      assert.equal(graphRequests.length, 1);
      assert.equal(graphRequests[0].schedules[target === "ta" ? 0 : 1], changedAddress);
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
