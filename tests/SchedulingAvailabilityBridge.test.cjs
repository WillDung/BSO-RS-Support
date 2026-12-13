"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");
const { runFlow } = require("./helpers/AvailabilityFlowHarness.cjs");

const root = path.resolve(__dirname, "..");
const sourceDir = path.join(root, "automation", "SchedulingAvailabilityBridge");
const definition = JSON.parse(fs.readFileSync(path.join(sourceDir, "definition.json"), "utf8"));
const candidate = JSON.parse(fs.readFileSync(path.join(sourceDir, "source-candidate.json"), "utf8"));
const oracle = require(path.join(root, "solutions", "CandidateConsole", "CustomPageSource",
  "availability-contract.js"));

function collectActions(actions, found = new Map()) {
  for (const [name, action] of Object.entries(actions || {})) {
    found.set(name, action);
    if (action.actions) collectActions(action.actions, found);
    if (action.else?.actions) collectActions(action.else.actions, found);
  }
  return found;
}

function assertRunAfterReferences(actions) {
  for (const [name, action] of Object.entries(actions || {})) {
    for (const dependency of Object.keys(action.runAfter || {})) {
      assert.ok(Object.hasOwn(actions, dependency),
        `${name} refers to missing sibling action ${dependency}`);
    }
    if (action.actions) assertRunAfterReferences(action.actions);
    if (action.else?.actions) assertRunAfterReferences(action.else.actions);
  }
}

const actions = Object.fromEntries(collectActions(definition.actions));

function syntheticRequest() {
  return oracle.validateRequest({
    contractVersion: 1,
    requestId: "16cd3b3e-73a8-4a2d-b52d-3d3a6e5f91a1",
    candidateId: "136d8045-cb4c-4a78-8e05-ef85c7a6e213",
    taId: "1e080ca7-1108-4c7e-b25d-11e46674cc5b",
    locationId: null,
    interviewMode: "online",
    interviewDate: "2026-01-12",
    startUtc: "2026-01-12T02:00:00Z",
    endUtc: "2026-01-12T10:00:00Z"
  }, new Date("2026-01-01T00:00:00Z"));
}

function syntheticSchedule(availabilityView, startDateTime = "2026-01-12T03:07:00.0000000",
  endDateTime = "2026-01-12T03:43:00.0000000") {
  return {
    value: [{
      scheduleId: "ta-calendar-synthetic",
      availabilityView,
      scheduleItems: [{
        status: "busy",
        start: { dateTime: startDateTime, timeZone: "UTC" },
        end: { dateTime: endDateTime, timeZone: "UTC" }
      }],
      workingHours: { timeZone: { name: "SE Asia Standard Time" } }
    }]
  };
}

function evaluateSynthetic(raw) {
  const queriedAtUtc = "2026-01-01T00:00:00Z";
  return oracle.parseGraphResponse(raw, syntheticRequest(),
    [{ role: "TA", calendarId: "ta-calendar-synthetic" }],
    queriedAtUtc, "2026-01-01T00:05:00Z");
}

async function runProviderGateModel(providerValid) {
  const providerLoop = actions.For_each_calendar;
  const partitionLoop = actions.For_each_partition_resource;
  const commonWindows = actions.Compute_common_free_windows;
  const providerRefusal = actions.Validate_provider_coverage_and_identity.else.actions
    .Set_invalid_provider_result_override;
  const response = definition.actions.Respond_with_complete_result_json_text;
  const availableResult = JSON.stringify({ contractVersion: 1, state: "Available" });
  const initialize = (name, type, value, previous) => ({
    type: "InitializeVariable",
    inputs: { variables: [{ name, type, value }] },
    runAfter: previous ? { [previous]: ["Succeeded"] } : {}
  });
  const record = (name, value, previous) => ({
    type: "AppendToArrayVariable",
    inputs: { name, value },
    runAfter: previous ? { [previous]: ["Succeeded"] } : {}
  });

  return runFlow({
    definition: {
      actions: {
        Initialize_resultJson: initialize("resultJson", "string", availableResult),
        Initialize_resultOverrideJson: initialize("resultOverrideJson", "string", "",
          "Initialize_resultJson"),
        Initialize_processedCalendars: initialize("processedCalendars", "array", [],
          "Initialize_resultOverrideJson"),
        Initialize_resourceEvidence: initialize("resourceEvidence", "array", [],
          "Initialize_processedCalendars"),
        Initialize_partitionWork: initialize("partitionWork", "array", [],
          "Initialize_resourceEvidence"),
        Initialize_commonWork: initialize("commonWork", "array", [],
          "Initialize_partitionWork"),
        Try_request: {
          type: "Scope",
          runAfter: { Initialize_commonWork: ["Succeeded"] },
          actions: {
            Parse_getSchedule_response: {
              type: "ParseJson",
              inputs: {
                content: { value: [{ scheduleId: "ta-synthetic" }, { scheduleId: "room-synthetic" }] },
                schema: { type: "object" }
              },
              runAfter: {}
            },
            Validate_provider_coverage_and_identity: {
              type: "If",
              expression: "@parameters('providerValid')",
              actions: {},
              else: { actions: { Set_invalid_provider_result_override: providerRefusal } },
              runAfter: { Parse_getSchedule_response: ["Succeeded"] }
            },
            For_each_calendar: {
              type: "Foreach",
              foreach: providerLoop.foreach,
              operationOptions: "Sequential",
              actions: {
                Record_calendar: record("processedCalendars",
                  "@items('For_each_calendar')?['scheduleId']"),
                Add_resource_evidence: record("resourceEvidence",
                  "@items('For_each_calendar')?['scheduleId']", "Record_calendar")
              },
              runAfter: providerLoop.runAfter
            },
            For_each_partition_resource: {
              type: "Foreach",
              foreach: partitionLoop.foreach,
              operationOptions: "Sequential",
              actions: {
                Record_partition_work: record("partitionWork",
                  "@items('For_each_partition_resource')")
              },
              runAfter: partitionLoop.runAfter
            },
            Compute_common_free_windows: {
              type: commonWindows.type,
              expression: commonWindows.expression,
              actions: { Record_common_work: record("commonWork", "computed") },
              else: { actions: {} },
              runAfter: commonWindows.runAfter
            }
          }
        },
        Catch_request_or_provider_failure: {
          type: "Scope",
          actions: {},
          runAfter: definition.actions.Catch_request_or_provider_failure.runAfter
        },
        Response_probe: {
          type: "Compose",
          inputs: response.inputs.body.resulttext,
          runAfter: response.runAfter
        }
      }
    },
    query: {},
    parameters: { providerValid },
    now: "2026-01-01T00:00:00Z"
  });
}

async function runFinalResponseModel({
  resultOverrideJson = "",
  resultJson = JSON.stringify({ contractVersion: 1, state: "Available" }),
  tryAction = { type: "Compose", inputs: "completed" },
  catchAction = { type: "Compose", inputs: "handled" },
  graph
} = {}) {
  const response = definition.actions.Respond_with_complete_result_json_text;
  const initialize = (name, value, previous) => ({
    type: "InitializeVariable",
    inputs: { variables: [{ name, type: "string", value }] },
    runAfter: previous ? { [previous]: ["Succeeded"] } : {}
  });
  return runFlow({
    definition: {
      actions: {
        Initialize_resultJson: initialize("resultJson", resultJson),
        Initialize_resultOverrideJson: initialize("resultOverrideJson", resultOverrideJson,
          "Initialize_resultJson"),
        Try_request: {
          ...tryAction,
          runAfter: { Initialize_resultOverrideJson: ["Succeeded"] }
        },
        Catch_request_or_provider_failure: {
          ...catchAction,
          runAfter: catchAction.runAfter ??
            definition.actions.Catch_request_or_provider_failure.runAfter
        },
        Response_probe: {
          type: "Compose",
          inputs: response.inputs.body.resulttext,
          runAfter: response.runAfter
        }
      }
    },
    query: {},
    parameters: {},
    now: "2026-01-01T00:00:00Z",
    ...(graph ? { graph } : {})
  });
}

test("Power Apps V2 accepts only JSON-text input matching the v1 oracle", () => {
  const [triggerName, trigger] = Object.entries(definition.triggers)[0];
  assert.equal(triggerName, "manual");
  assert.equal(trigger.type, "Request");
  assert.equal(trigger.kind, "PowerAppV2");
  assert.deepEqual(trigger.inputs.schema, {
    type: "object",
    required: ["text"],
    properties: {
      text: {
        title: "requestJson",
        type: "string",
        "x-ms-content-hint": "TEXT",
        "x-ms-dynamically-added": true
      }
    }
  });
  assert.equal(trigger.inputs.schema.secureData, undefined);
  assert.deepEqual(trigger.runtimeConfiguration.secureData.properties, ["inputs", "outputs"]);
  assert.equal(actions.Parse_request_json_text.inputs.content, "@triggerBody()?['text']");

  const responseActions = Object.values(actions).filter((action) => action.type === "Response");
  assert.equal(responseActions.length, 1);
  const responseSchema = {
    type: "object",
    required: ["resulttext"],
    properties: {
      resulttext: {
        title: "resultText",
        type: "string",
        "x-ms-content-hint": "TEXT",
        "x-ms-dynamically-added": true
      }
    }
  };
  for (const response of responseActions) {
    assert.deepEqual(response.inputs.schema, responseSchema);
  }

  const requestSchema = actions.Parse_request_json_text.inputs.schema;
  const requestKeys = Object.keys(requestSchema.properties).sort();
  assert.deepEqual(requestKeys, [
    "candidateId", "contractVersion", "endUtc", "interviewDate", "interviewMode",
    "locationId", "requestId", "startUtc", "taId"
  ]);
  assert.deepEqual(requestSchema.required.slice().sort(), requestKeys);
  assert.equal(requestSchema.additionalProperties, false);

  const request = {
    contractVersion: 1,
    requestId: "16cd3b3e-73a8-4a2d-b52d-3d3a6e5f91a1",
    candidateId: "136d8045-cb4c-4a78-8e05-ef85c7a6e213",
    taId: "1e080ca7-1108-4c7e-b25d-11e46674cc5b",
    locationId: null,
    interviewMode: "online",
    interviewDate: "2026-01-12",
    startUtc: "2026-01-12T02:00:00Z",
    endUtc: "2026-01-12T10:00:00Z"
  };
  assert.equal(oracle.validateRequest(request, new Date("2026-01-01T00:00:00Z")).end -
    oracle.validateRequest(request, new Date("2026-01-01T00:00:00Z")).start,
  8 * 60 * 60 * 1000);
  assert.throws(() => oracle.validateRequest({ ...request, extra: true },
    new Date("2026-01-01T00:00:00Z")), /INVALID_REQUEST/);
});

test("oracle accepts UTC suffixless timestamps and preserves exact 10:07–10:43 boundaries", () => {
  const busyView = `${"0".repeat(4)}${"2".repeat(3)}${"0".repeat(25)}`;
  const result = evaluateSynthetic(syntheticSchedule(busyView));
  assert.equal(result.state, "Available");
  assert.deepEqual(result.resources[0].events, [{
    startUtc: "2026-01-12T03:07:00Z",
    endUtc: "2026-01-12T03:43:00Z",
    state: "Busy"
  }]);
  assert.deepEqual(result.resources[0].intervals, [
    { startUtc: "2026-01-12T02:00:00Z", endUtc: "2026-01-12T03:07:00Z", state: "Free" },
    { startUtc: "2026-01-12T03:07:00Z", endUtc: "2026-01-12T03:43:00Z", state: "Busy" },
    { startUtc: "2026-01-12T03:43:00Z", endUtc: "2026-01-12T10:00:00Z", state: "Free" }
  ]);
  assert.deepEqual(result.commonFreeWindows, [
    { startUtc: "2026-01-12T02:00:00Z", endUtc: "2026-01-12T03:07:00Z" },
    { startUtc: "2026-01-12T03:43:00Z", endUtc: "2026-01-12T10:00:00Z" }
  ]);
});

test("oracle keeps free-view cells contradicted by a Busy event Unknown", () => {
  const result = evaluateSynthetic(syntheticSchedule("0".repeat(32)));
  const contradicted = result.resources[0].intervals.filter((interval) =>
    interval.startUtc >= "2026-01-12T03:00:00Z" &&
    interval.endUtc <= "2026-01-12T03:45:00Z");
  assert.ok(contradicted.length > 0);
  assert.ok(contradicted.every((interval) => interval.state === "Unknown"));
  assert.equal(result.commonFreeWindows.some((window) =>
    window.startUtc < "2026-01-12T03:45:00Z" &&
    window.endUtc > "2026-01-12T03:00:00Z"), false);
});

test("oracle rejects nonzero sub-millisecond Graph timestamp precision", () => {
  const raw = syntheticSchedule(`${"0".repeat(4)}${"2".repeat(3)}${"0".repeat(25)}`,
    "2026-01-12T03:07:00.0000001", "2026-01-12T03:43:00.0000000");
  assert.throws(() => evaluateSynthetic(raw), /PROVIDER_RESPONSE_INVALID/);
});

test("execution and caller gates fail closed before any record lookup", () => {
  assert.equal(candidate.runtimeEnabled, false);
  const runtimeGate = actions.Runtime_enabled_gate;
  const callerGate = actions.Verified_platform_caller_gate;
  assert.equal(actions.Validate_request.type, "Compose");
  assert.match(runtimeGate.expression, /outputs\('Validate_request'\)/);
  assert.match(runtimeGate.expression, /equals\(false, true\)/);
  assert.match(callerGate.expression, /Parse_approved_BSO_allowlist/);
  assert.equal(definition.parameters.approvedBsoUserIds.type, "Array");
  assert.deepEqual(definition.parameters.approvedBsoUserIds.defaultValue, []);
  assert.equal(candidate.connections.shared_commondataserviceforapps.bindingState,
    "EXISTING_REFERENCE_NAMED_BUT_BINDING_UNVERIFIED_IN_THIS_BRIDGE");
  assert.equal(actions.Get_invoker_systemuser.inputs.host.operationId, "ListRecords");
  assert.equal(callerGate.runAfter.Get_invoker_systemuser[0],
    "Succeeded");
  assert.deepEqual(runtimeGate.actions.Parse_approved_BSO_allowlist.runAfter, {});
  assert.deepEqual(actions.Get_Candidate_by_ID.runAfter, {});
  assert.deepEqual(actions.Process_if_no_refusal.runAfter.Verified_platform_caller_gate,
    ["Succeeded"]);
  assert.match(actions.Process_if_no_refusal.expression,
    /empty\(variables\('resultOverrideJson'\)\)/);
  assert.ok(Object.hasOwn(callerGate.actions, "Get_Candidate_by_ID"));
  assert.ok(Object.hasOwn(callerGate.actions, "Get_TA_by_ID"));
  assert.ok(Object.hasOwn(callerGate.actions, "Validate_caller_scoped_references"));
  assert.ok(Object.hasOwn(actions.Process_if_no_refusal.actions, "Invoke_getSchedule"));
  assert.deepEqual(actions.Get_TA_by_ID.runAfter.Get_Candidate_by_ID, ["Succeeded"]);
  for (const name of ["Get_Candidate_by_ID", "Get_TA_by_ID", "Get_Room_by_ID",
    "Invoke_getSchedule", "Get_invoker_systemuser"]) {
    assert.ok(Object.hasOwn(actions, name));
  }
  assert.equal(actions.Get_Candidate_by_ID.inputs.host.connectionName,
    "shared_commondataserviceforapps");
  assert.equal(actions.Get_TA_by_ID.inputs.host.connectionName,
    "shared_commondataserviceforapps");
  assert.equal(actions.Get_Room_by_ID.inputs.host.connectionName,
    "shared_commondataserviceforapps");
  assert.equal(candidate.connections.shared_commondataserviceforapps.connectionReferenceLogicalName,
    "os_sr_avchk_dataverse_cr");
  assert.equal(candidate.connections.shared_commondataserviceforapps.runtimeSource, "invoker");
  assert.equal(candidate.connections.shared_commondataserviceforapps.bindingState,
    "EXISTING_REFERENCE_NAMED_BUT_BINDING_UNVERIFIED_IN_THIS_BRIDGE");
  assert.equal(candidate.connections.shared_commondataserviceforapps.newConnectionCreated, false);
  assert.doesNotMatch(JSON.stringify(definition), /x-ms-user-id|headers/i);
});

test("native action graph respects nesting and single-variable initialization limits", () => {
  function checkNesting(collection, depth = 1) {
    for (const [name, action] of Object.entries(collection || {})) {
      assert.ok(depth <= 8, `${name} exceeds eight native action levels`);
      if (action.type === "InitializeVariable") {
        assert.equal(action.inputs.variables.length, 1, `${name} must initialize one variable`);
      }
      checkNesting(action.actions, depth + 1);
      checkNesting(action.else?.actions, depth + 1);
    }
  }
  checkNesting(definition.actions);
  const declared = new Set(Object.values(actions).filter((action) =>
    action.type === "InitializeVariable").map((action) => action.inputs.variables[0].name));
  for (const [name, action] of Object.entries(actions)) {
    if (["SetVariable", "AppendToArrayVariable", "AppendToStringVariable",
      "IncrementVariable", "DecrementVariable"].includes(action.type)) {
      assert.ok(declared.has(action.inputs.name), `${name} uses an uninitialized variable`);
    }
  }
  for (const [, name] of JSON.stringify(definition).matchAll(/variables\('([^']+)'\)/g)) {
    assert.ok(declared.has(name), `${name} must be initialized before the request scope`);
  }
  assert.deepEqual(actions.Validate_request.runAfter.Parse_request_json_text, ["Succeeded"]);
  assert.equal(actions.Validate_request.else, undefined);
  assert.equal(actions.Initialize_resultOverrideJson.inputs.variables[0].value, "");
});

test("refusal gates preserve fail-closed results and permit only one final response", () => {
  const runtimeRefusal =
    actions.Runtime_enabled_gate.else.actions.Set_request_or_runtime_refusal_result_override;
  assert.equal(runtimeRefusal.type, "SetVariable");
  assert.equal(runtimeRefusal.inputs.name, "resultOverrideJson");
  assert.match(runtimeRefusal.inputs.value, /outputs\('Validate_request'\)/);
  assert.match(runtimeRefusal.inputs.value, /INVALID_REQUEST/);
  assert.match(runtimeRefusal.inputs.value, /RUNTIME_DISABLED/);

  const callerRefusal =
    actions.Verified_platform_caller_gate.else.actions.Set_caller_unauthorized_result_override;
  assert.equal(JSON.parse(callerRefusal.inputs.value).reason, "CALLER_NOT_AUTHORIZED");
  const referenceRefusal = actions.Validate_caller_scoped_references.else.actions
    .Set_unreadable_references_result_override;
  assert.equal(JSON.parse(referenceRefusal.inputs.value).reason, "REFERENCE_UNAVAILABLE");
  const providerRefusal = actions.Validate_provider_coverage_and_identity.else.actions
    .Set_invalid_provider_result_override;
  assert.equal(JSON.parse(providerRefusal.inputs.value).reason, "PROVIDER_RESPONSE_INVALID");

  assert.equal(actions.Validate_request.actions, undefined);
  assert.deepEqual(actions.Validate_provider_coverage_and_identity.actions, {});
  assert.deepEqual(actions.Process_if_no_refusal.actions.Respond_with_complete_result_json_text,
    undefined);
  assert.deepEqual(actions.Process_if_no_refusal.actions.For_each_calendar.runAfter
    .Validate_provider_coverage_and_identity, ["Succeeded"]);
  assert.match(actions.For_each_calendar.foreach,
    /if\(empty\(variables\('resultOverrideJson'\)\)/);
  assert.match(actions.For_each_calendar.foreach, /json\('\[\]'\)/);
  assert.equal(actions.Compute_common_free_windows.type, "If");
  assert.equal(actions.Compute_common_free_windows.expression,
    "@empty(variables('resultOverrideJson'))");
  assert.deepEqual(actions.Compute_common_free_windows.else.actions, {});
  assert.equal(Object.values(actions).filter((action) => action.type === "Terminate").length, 0);
  assert.ok(Object.hasOwn(definition.actions, "Respond_with_complete_result_json_text"));
  assert.deepEqual(definition.actions.Respond_with_complete_result_json_text.runAfter, {
    Try_request: ["Succeeded", "Failed", "TimedOut", "Skipped"],
    Catch_request_or_provider_failure: ["Succeeded", "Failed", "TimedOut", "Skipped"]
  });
});

test("provider refusal skips calendar and partition work while preserving its sanitized result", async () => {
  const refused = await runProviderGateModel(false);
  assert.equal(refused.statuses.Try_request, "Succeeded");
  assert.equal(refused.statuses.Catch_request_or_provider_failure, "Skipped");
  assert.deepEqual(refused.variables.processedCalendars, []);
  assert.deepEqual(refused.variables.partitionWork, []);
  assert.deepEqual(refused.variables.commonWork, []);
  assert.equal(refused.statuses.Record_common_work, "Skipped");
  assert.equal(JSON.parse(refused.outputs.Response_probe).reason,
    "PROVIDER_RESPONSE_INVALID");

  const valid = await runProviderGateModel(true);
  assert.equal(valid.statuses.Try_request, "Succeeded");
  assert.deepEqual(valid.variables.processedCalendars,
    ["ta-synthetic", "room-synthetic"]);
  assert.deepEqual(valid.variables.partitionWork,
    ["ta-synthetic", "room-synthetic"]);
  assert.deepEqual(valid.variables.commonWork, ["computed"]);
  assert.equal(JSON.parse(valid.outputs.Response_probe).state, "Available");
});

test("final response rejects stale results when Try or Catch fails, times out, or is skipped", async () => {
  const successful = await runFinalResponseModel();
  assert.equal(successful.statuses.Try_request, "Succeeded");
  assert.equal(successful.statuses.Catch_request_or_provider_failure, "Skipped");
  assert.equal(JSON.parse(successful.outputs.Response_probe).state, "Available");

  const failedCatch = await runFinalResponseModel({
    tryAction: { type: "Compose", inputs: "@int('invalid')" },
    catchAction: { type: "Compose", inputs: "@int('also-invalid')" }
  });
  assert.equal(failedCatch.statuses.Try_request, "Failed");
  assert.equal(failedCatch.statuses.Catch_request_or_provider_failure, "Failed");
  assert.equal(JSON.parse(failedCatch.outputs.Response_probe).reason,
    "REQUEST_OR_PROVIDER_FAILURE");

  const skippedCatch = await runFinalResponseModel({
    tryAction: { type: "Compose", inputs: "@int('invalid')" },
    catchAction: {
      type: "Compose",
      inputs: "not run",
      runAfter: { Try_request: ["Succeeded"] }
    }
  });
  assert.equal(skippedCatch.statuses.Try_request, "Failed");
  assert.equal(skippedCatch.statuses.Catch_request_or_provider_failure, "Skipped");
  assert.equal(JSON.parse(skippedCatch.outputs.Response_probe).reason,
    "REQUEST_OR_PROVIDER_FAILURE");

  const timeout = new Error("synthetic timeout");
  timeout.status = "TimedOut";
  const timedOut = await runFinalResponseModel({
    tryAction: {
      type: "OpenApiConnection",
      inputs: {
        host: { operationId: "InvokeHttp" },
        parameters: {},
        retryPolicy: { type: "none" }
      }
    },
    graph: async () => { throw timeout; }
  });
  assert.equal(timedOut.statuses.Try_request, "TimedOut");
  assert.equal(timedOut.statuses.Catch_request_or_provider_failure, "Succeeded");
  assert.equal(JSON.parse(timedOut.outputs.Response_probe).reason,
    "REQUEST_OR_PROVIDER_FAILURE");
});

test("native expressions have balanced calls and quoted strings", () => {
  function check(value, location = "definition") {
    if (value && typeof value === "object") {
      for (const [key, child] of Object.entries(value)) check(child, `${location}.${key}`);
    } else if (typeof value === "string" && value.startsWith("@")) {
      let quoted = false;
      let depth = 0;
      for (let index = 1; index < value.length; index += 1) {
        const character = value[index];
        if (character === "'") {
          if (quoted && value[index + 1] === "'") index += 1;
          else quoted = !quoted;
        } else if (!quoted && character === "(") depth += 1;
        else if (!quoted && character === ")") {
          depth -= 1;
          assert.ok(depth >= 0, `${location} has an extra closing parenthesis`);
        }
      }
      assert.equal(quoted, false, `${location} has an unterminated string`);
      assert.equal(depth, 0, `${location} has an unclosed call`);
    }
  }
  check(definition);
});

test("invoker authorization uses eq-userid and a two-ID allowlist before business reads", () => {
  const lookup = actions.Get_invoker_systemuser;
  assert.equal(lookup.inputs.parameters.entityName, "systemusers");
  assert.equal(lookup.inputs.parameters["$select"],
    "systemuserid,azureactivedirectoryobjectid,isdisabled,accessmode");
  assert.equal(lookup.inputs.parameters["$top"], 2);
  assert.match(lookup.inputs.parameters.fetchXml,
    /<fetch top="2">.*<condition attribute="systemuserid" operator="eq-userid"\s*\/>/);
  const allowlist = actions.Parse_approved_BSO_allowlist;
  assert.equal(allowlist.inputs.content, "@parameters('approvedBsoUserIds')");
  assert.equal(allowlist.inputs.schema.minItems, 2);
  assert.equal(allowlist.inputs.schema.maxItems, 2);
  assert.equal(allowlist.inputs.schema.uniqueItems, true);
  assert.equal(allowlist.inputs.schema.items.pattern, undefined);
  assert.match(actions.Verified_platform_caller_gate.expression,
    /equals\(length\(first\(body\('Parse_approved_BSO_allowlist'\)\)\), 36\)/);
  assert.deepEqual(lookup.runAfter.Parse_approved_BSO_allowlist, ["Succeeded"]);
  assert.match(actions.Verified_platform_caller_gate.expression,
    /equals\(length\(body\('Get_invoker_systemuser'\)\?\['value'\]\), 1\)/);
  assert.match(actions.Verified_platform_caller_gate.expression,
    /equals\(first\(body\('Get_invoker_systemuser'\)\?\['value'\]\)\?\['isdisabled'\], false\)/);
  assert.match(actions.Verified_platform_caller_gate.expression,
    /contains\(createArray\(0, 2\), int\(first\(body\('Get_invoker_systemuser'\)/);
  assert.equal(JSON.parse(actions.Verified_platform_caller_gate.else.actions
    .Set_caller_unauthorized_result_override.inputs.value).reason, "CALLER_NOT_AUTHORIZED");
  assert.equal(lookup.inputs.retryPolicy.type, "none");
});

test("Dataverse reads are ID-based and Graph uses the existing 15-minute connector operation", () => {
  assert.deepEqual([
    actions.Get_Candidate_by_ID.inputs.parameters.entityName,
    actions.Get_TA_by_ID.inputs.parameters.entityName,
    actions.Get_Room_by_ID.inputs.parameters.entityName
  ], ["os_sr_cands", "os_sr_tas", "os_sr_locs"]);
  assert.equal(actions.Get_Candidate_by_ID.inputs.parameters.recordId,
    "@body('Parse_request_json_text')?['candidateId']");
  assert.equal(actions.Get_TA_by_ID.inputs.parameters.recordId,
    "@body('Parse_request_json_text')?['taId']");
  assert.equal(actions.Get_Room_by_ID.inputs.parameters.recordId,
    "@body('Parse_request_json_text')?['locationId']");
  assert.equal(actions.Invoke_getSchedule.inputs.host.operationId, "InvokeHttp");
  assert.equal(actions.Invoke_getSchedule.inputs.host.connectionName, "shared_webcontents");
  assert.equal(actions.Invoke_getSchedule.inputs.parameters["request/method"], "POST");
  assert.equal(actions.Invoke_getSchedule.inputs.parameters["request/url"],
    "/v1.0/me/calendar/getSchedule");
  assert.match(actions.Invoke_getSchedule.inputs.parameters["request/body"], /^@concat\(/);
  assert.match(actions.Invoke_getSchedule.inputs.parameters["request/body"], /"availabilityViewInterval":15\}/);
  assert.match(actions.Invoke_getSchedule.inputs.parameters["request/body"], /createArray\(/);
  assert.equal(actions.Invoke_getSchedule.inputs.retryPolicy.type, "none");
  assert.equal(candidate.connections.shared_webcontents.connectionReferenceLogicalName,
    "new_sharedwebcontents_8b646");
  assert.equal(candidate.connections.shared_webcontents.newConnectionCreated, false);
});

test("provider response preserves exact events and computes conservative partitions and intersections", () => {
  const schema = actions.Parse_getSchedule_response.inputs.schema;
  assert.equal(schema.properties.value.items.properties.availabilityView.pattern, undefined);
  assert.match(actions.Find_invalid_calendar_coverage.inputs.where,
    /equals\(length\(item\(\)\?\['availabilityView'\]\), 32\)/);
  assert.deepEqual(actions.Validate_provider_coverage_and_identity.runAfter,
    { Find_invalid_calendar_coverage: ["Succeeded"] });
  assert.equal(schema.properties.value.items.properties.scheduleItems.maxItems, 256);
  assert.equal(schema.properties.value.items.properties.scheduleItems.items
    .properties.start.properties.dateTime.pattern, undefined);
  assert.match(actions.Find_invalid_schedule_items.inputs.where,
    /equals\(mod\(ticks\(item\(\)\?\['start'\]\?\['dateTime'\]\), 10000\), 0\)/);
  assert.match(actions.Find_invalid_schedule_items.inputs.where, /endsWith/);
  assert.doesNotMatch(JSON.stringify(definition), /"pattern(?:Properties)?"\s*:/);

  const select = actions.Select_minimized_exact_events.inputs.select;
  assert.deepEqual(Object.keys(select).sort(), ["endUtc", "startUtc", "state"]);
  assert.match(select.startUtc, /convertToUtc\(/);
  assert.match(select.endUtc, /convertToUtc\(/);
  assert.doesNotMatch(select.startUtc, /yyyy-MM-ddTHH:mm:ssZ/);
  assert.match(select.state, /OutOfOffice/);
  assert.match(select.state, /WorkingElsewhere/);

  assert.deepEqual(Object.keys(actions.Append_minimized_resource.inputs.value).sort(),
    ["availabilityView", "events", "intervals", "invalidEvidence", "role"]);
  assert.equal(actions.Append_minimized_resource.inputs.value.events,
    "@body('Select_minimized_exact_events')");
  assert.equal(actions.Select_availability_cell_intervals.type, "Select");
  assert.equal(actions.Select_availability_cell_intervals.inputs.from, "@range(0, 32)");
  assert.equal(actions.Append_minimized_resource.inputs.value.intervals,
    "@body('Select_availability_cell_intervals')");
  const cell = actions.Select_availability_cell_intervals.inputs.select;
  assert.match(cell.startUtc, /addMinutes\(.+mul\(item\(\), 15\)/);
  assert.match(cell.endUtc, /addMinutes\(.+mul\(add\(item\(\), 1\), 15\)/);
  assert.match(cell.state, /'Free'.*'Tentative'.*'Busy'.*'OutOfOffice'.*'WorkingElsewhere'/);

  assert.equal(actions.Sort_partition_boundary_points_by_ticks.inputs,
    "@sort(body('Select_partition_boundary_points'), 'ticks')");
  assert.equal(actions.Set_unique_partition_boundaries.inputs.name, "uniqueBoundaryPoints");
  for (const removed of ["For_each_availability_cell", "For_each_coarse_cell_boundary",
    "For_each_event_boundary", "For_each_sorted_partition_boundary"]) {
    assert.equal(actions[removed], undefined, `${removed} must stay a single-step Select/Filter`);
  }
  assert.deepEqual(actions.Select_partition_segments.runAfter,
    { Set_unique_partition_boundaries: ["Succeeded"] });
  assert.equal(actions.Select_partition_segments.inputs.from,
    "@range(0, sub(length(variables('uniqueBoundaryPoints')), 1))");
  assert.equal(actions.Set_resource_partition.inputs.name, "resourceIntervals");
  assert.deepEqual(actions.Find_unknown_resource_intervals.runAfter,
    { Set_resource_partition: ["Succeeded"] });
  assert.match(actions.Select_partition_active_busy_index.inputs.select, /ticks\(/);
  assert.match(actions.Select_partition_cell_overlap_index.inputs.select, /cellStartTicks/);
  assert.match(actions.Select_partition_compatible_index.inputs.select, /\['expected'\]/);
  assert.equal(actions.Append_partitioned_resource.inputs.value.role,
    "@items('For_each_partition_resource')?['role']");
  assert.deepEqual(Object.keys(actions.Append_partitioned_resource.inputs.value).sort(),
    ["events", "intervals", "role"]);
  assert.equal(actions.Compute_common_free_windows.type, "If");
  assert.equal(actions.Select_common_segments.inputs.from,
    "@range(0, sub(length(variables('uniqueCommonBoundaryPoints')), 1))");
  assert.match(actions.Select_common_free_index_resource0.inputs.select, /'Free'/);
  assert.equal(actions.Set_common_free_windows.inputs.name, "commonFreeWindows");
  for (const removed of ["For_each_partition_segment", "Accumulate_or_flush_partition",
    "For_each_common_intersection_segment", "For_each_sorted_common_boundary"]) {
    assert.equal(actions[removed], undefined, `${removed} must stay a single-step Select/Filter`);
  }
  assert.equal(actions.Compose_available_result.inputs.state, "Available");
  assert.equal(actions.Compose_unknown_result.inputs.reason, "INCOMPLETE_AVAILABILITY");
  assert.equal(actions.Compose_no_common_window_result.inputs.state, "NoCommonFreeWindow");
  assert.equal(actions.Compose_available_result.inputs.queriedAtUtc,
    "@outputs('Capture_query_timestamp_before_provider')");
  assert.deepEqual(actions.Compose_available_result.inputs.commonFreeWindows,
    "@variables('commonFreeWindows')");
});

test("WDL action references, run-history protection, and sanitized failures are structural", () => {
  assertRunAfterReferences(definition.actions);
  assert.equal(actions.Set_unknown_sanitized_failure_result.type, "SetVariable");
  assert.equal(actions.Set_unknown_sanitized_failure_result.inputs.name, "resultJson");
  assert.match(actions.Set_unknown_sanitized_failure_result.inputs.value,
    /REQUEST_OR_PROVIDER_FAILURE/);
  assert.doesNotMatch(actions.Set_unknown_sanitized_failure_result.inputs.value,
    /@body\(|@outputs\(|@triggerBody\(/);
  assert.equal(actions.Respond_with_complete_result_json_text.inputs.body.resultJson, undefined);
  assert.match(actions.Respond_with_complete_result_json_text.inputs.body.resulttext,
    /resultOverrideJson/);
  for (const [name, action] of Object.entries(actions)) {
    if (action.type !== "Response") continue;
    assert.equal(action.inputs.body.resultJson, undefined, `${name} must not expose resultJson`);
    assert.equal(typeof action.inputs.body.resulttext, "string", `${name} exposes resulttext`);
    assert.deepEqual(action.inputs.schema.required, ["resulttext"]);
    assert.equal(action.inputs.schema.properties.resulttext.title, "resultText");
  }

  for (const [name, action] of Object.entries(actions)) {
    assert.notEqual(action.type, "JavaScript", `${name} must be a native WDL action`);
    if (["If", "Foreach", "Scope", "InitializeVariable", "SetVariable",
      "AppendToArrayVariable", "Terminate"].includes(action.type)) {
      assert.equal(action.runtimeConfiguration?.secureData, undefined,
        `${name} must not use unsupported secureData`);
    }
  }
  for (const name of [
    "Parse_request_json_text", "Get_Candidate_by_ID", "Get_TA_by_ID", "Get_Room_by_ID",
    "Get_invoker_systemuser", "Invoke_getSchedule", "Parse_getSchedule_response",
    "Select_minimized_exact_events", "Compose_available_result",
    "Compose_unknown_result"
  ]) {
    const expected = ["Compose", "ParseJson", "Response"].includes(actions[name].type)
      ? ["inputs"] : ["inputs", "outputs"];
    assert.deepEqual(actions[name].runtimeConfiguration.secureData.properties,
      expected, `${name} should use supported run-history protection`);
  }
});

test("source candidate contains no private mailbox, tenant, or connector URL values", () => {
  const content = [
    fs.readFileSync(path.join(sourceDir, "definition.json"), "utf8"),
    fs.readFileSync(path.join(sourceDir, "source-candidate.json"), "utf8"),
    fs.readFileSync(path.join(sourceDir, "README.md"), "utf8")
  ].join("\n");
  assert.doesNotMatch(content, /[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}/i);
  assert.doesNotMatch(content, /[a-z0-9-]+\.crm\d*\.dynamics\.com/i);
  assert.doesNotMatch(content, /login\.microsoftonline\.com|clientSecret|accessToken/i);
  assert.match(content, /SOURCE_CANDIDATE_ONLY_NOT_EXPORTED_OR_DEPLOYABLE/);
});
