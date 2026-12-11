"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const test = require("node:test");
const vm = require("node:vm");
const definition = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "automation",
  "SchedulingAvailabilityBridge", "definition.json"), "utf8"));

function findAction(name, actions) {
  for (const [key, action] of Object.entries(actions || {})) {
    if (key === name) return action;
    const found = findAction(name, action.actions) || findAction(name, action.else?.actions);
    if (found) return found;
  }
}

// Evaluate the checked-in partition expressions, not a second partition implementation.
// This small synthetic expression subset is not a Power Automate runtime/compiler.
function evaluateNative(expression, { item, resource, outputs = {}, bodies = {} } = {}) {
  if (typeof expression !== "string" || !expression.startsWith("@")) return expression;
  const ticks = (value) => {
    const fraction = value.match(/\.([0-9]{1,7})(?:Z)?$/)?.[1] || "";
    return BigInt(Date.parse(value)) * 10000n + BigInt(fraction.padEnd(7, "0").slice(3));
  };
  const code = expression.slice(1).replace(/\bif\(/g, "choose(").replace(/\?\[/g, "?.[");
  return vm.runInNewContext(`(${code})`, {
    choose: (condition, yes, no) => condition ? yes : no,
    equals: (a, b) => a === b,
    not: (value) => !value,
    and: (...values) => values.every(Boolean),
    or: (...values) => values.some(Boolean),
    less: (a, b) => a < b,
    greater: (a, b) => a > b,
    greaterOrEquals: (a, b) => a >= b,
    lessOrEquals: (a, b) => a <= b,
    length: (value) => value.length,
    contains: (value, member) => value.includes(member),
    empty: (value) => value.length === 0,
    first: (value) => value[0],
    last: (value) => value[value.length - 1],
    toLower: (value) => value.toLowerCase(),
    int: (value) => Number(value),
    createArray: (...values) => values,
    concat: (...values) => values.join(""),
    coalesce: (...values) => values.find((value) => value !== null && value !== undefined),
    replace: (value, before, after) => value.split(before).join(after),
    endsWith: (value, suffix) => value.endsWith(suffix),
    mod: (value, divisor) => Number(BigInt(value) % BigInt(divisor)),
    formatDateTime: (value, format) => {
      const iso = new Date(value.endsWith("Z") ? value : `${value}Z`).toISOString();
      assert.ok(["yyyy-MM-dd", "yyyy-MM-ddTHH:mm:ss"].includes(format));
      return iso.slice(0, format === "yyyy-MM-dd" ? 10 : 19);
    },
    convertToUtc: (value, zone) => {
      assert.ok(["UTC", "SE Asia Standard Time"].includes(zone));
      const normalized = value.endsWith("Z") ? value :
        `${value}${zone === "UTC" ? "Z" : "+07:00"}`;
      return new Date(normalized).toISOString().replace(".000Z", "Z");
    },
    utcNow: () => "2026-01-01T00:00:00Z",
    addDays: (value, days) => new Date(Date.parse(value) + days * 86400000).toISOString(),
    dayOfWeek: (value) => new Date(`${value}Z`).getUTCDay(),
    substring: (value, start, length) =>
      length === undefined ? value.slice(start) : value.slice(start, start + length),
    add: (a, b) => a + b,
    mul: (a, b) => a * b,
    ticks,
    addMinutes: (value, minutes) =>
      new Date(Date.parse(value) + minutes * 60000).toISOString(),
    item: () => item,
    items: (name) => {
      assert.equal(name, "For_each_partition_resource");
      return resource;
    },
    outputs: (name) => outputs[name],
    body: (name) => bodies[name]
  }, { timeout: 1000 });
}

function partitionState(resource, startUtc, endUtc) {
  const request = { startUtc: "2026-01-12T02:00:00Z" };
  const ticks = (value) => BigInt(Date.parse(value)) * 10000n;
  const outputs = {
    Compose_partition_segment: {
      startUtc, endUtc, startTicks: ticks(startUtc), endTicks: ticks(endUtc),
      cellIndex: Math.floor((Date.parse(startUtc) - Date.parse(request.startUtc)) / 900000)
    }
  };
  const bodies = { Parse_request_json_text: request };
  const evaluate = (expression, item) =>
    evaluateNative(expression, { item, resource, outputs, bodies });
  const pending = new Map(Object.entries(findAction("For_each_partition_segment", definition.actions).actions)
    .filter(([name]) => !["Compose_partition_segment", "Accumulate_or_flush_partition"].includes(name)));
  const complete = new Set(["Compose_partition_segment"]);
  while (pending.size) {
    let progressed = false;
    for (const [name, action] of pending) {
      if (!Object.keys(action.runAfter || {}).every((dependency) => complete.has(dependency))) continue;
      if (action.type === "Compose") {
        outputs[name] = evaluate(action.inputs);
      } else if (action.type === "Query") {
        bodies[name] = evaluate(action.inputs.from)
          .filter((item) => evaluate(action.inputs.where, item));
      } else if (action.type === "Select") {
        bodies[name] = evaluate(action.inputs.from)
          .map((item) => evaluate(action.inputs.select, item));
      } else {
        assert.fail(`Unsupported synthetic expression action: ${name}/${action.type}`);
      }
      pending.delete(name);
      complete.add(name);
      progressed = true;
    }
    assert.ok(progressed, "Partition expression dependency cycle");
  }
  return outputs.Compose_partition_state;
}

const busyEvent = {
  startUtc: "2026-01-12T03:07:00Z", endUtc: "2026-01-12T03:43:00Z", state: "Busy"
};
const coverage = `${"0".repeat(4)}222${"0".repeat(25)}`;

test("native expressions retain Free gaps at exact event boundaries inside busy coverage cells", () => {
  const resource = { events: [busyEvent], availabilityView: coverage, invalidEvidence: false };
  assert.equal(partitionState(resource, "2026-01-12T03:00:00Z", busyEvent.startUtc), "Free");
  assert.equal(partitionState(resource, busyEvent.startUtc, "2026-01-12T03:15:00Z"), "Busy");
  assert.equal(partitionState(resource, busyEvent.endUtc, "2026-01-12T03:45:00Z"), "Free");
});

test("native expressions never turn contradictory or unexplained coverage into Free", () => {
  const resource = { events: [busyEvent], availabilityView: "0".repeat(32), invalidEvidence: false };
  assert.equal(partitionState(resource, "2026-01-12T03:00:00Z", busyEvent.startUtc), "Unknown");
  assert.equal(partitionState(resource, busyEvent.endUtc, "2026-01-12T03:45:00Z"), "Unknown");
  assert.equal(partitionState({ ...resource, availabilityView: coverage, events: [] },
    "2026-01-12T03:00:00Z", busyEvent.startUtc), "Unknown");
  assert.equal(partitionState({ ...resource, availabilityView: coverage,
    events: [{ ...busyEvent, state: "Tentative" }] },
  "2026-01-12T03:00:00Z", busyEvent.startUtc), "Unknown");
});

test("native expressions retain individual overlapping event states without freeing a blocker", () => {
  const resource = { events: [
    busyEvent,
    { startUtc: "2026-01-12T03:10:00Z", endUtc: "2026-01-12T03:20:00Z", state: "Tentative" }
  ], availabilityView: coverage, invalidEvidence: false };
  assert.equal(partitionState(resource, "2026-01-12T03:10:00Z", "2026-01-12T03:15:00Z"), "Busy");
  assert.equal(partitionState({ ...resource, invalidEvidence: true },
    "2026-01-12T02:00:00Z", "2026-01-12T02:15:00Z"), "Unknown");
});

test("native request validation accepts ID-only Online input without GUID generation as parsing", () => {
  const request = {
    contractVersion: 1,
    requestId: "16cd3b3e-73a8-4a2d-b52d-3d3a6e5f91a1",
    candidateId: "136d8045-cb4c-4a78-8e05-ef85c7a6e213",
    taId: "1e080ca7-1108-4c7e-b25d-11e46674cc5b",
    locationId: null, interviewMode: "online", interviewDate: "2026-01-12",
    startUtc: "2026-01-12T02:00:00Z", endUtc: "2026-01-12T10:00:00Z"
  };
  const validationAction = findAction("Validate_request", definition.actions);
  assert.equal(validationAction.type, "Compose");
  const expression = validationAction.inputs;
  const validate = (value) =>
    evaluateNative(expression, { bodies: { Parse_request_json_text: value } });
  assert.equal(validate(request), true);
  assert.equal(validate({ ...request, requestId: "00000000-0000-0000-0000-000000000000" }), false);
  assert.equal(validate({ ...request, interviewMode: "onsite" }), false);
  assert.equal(validate({ ...request, startUtc: "2026-01-12T02:15:00Z" }), false);
  for (const key of ["requestId", "candidateId", "taId"]) {
    for (const invalid of ["136d8045-cb4c-4a78-8e05-ef85c7a6e21g",
      "136d8045_cb4c-4a78-8e05-ef85c7a6e213"]) {
      assert.equal(validate({ ...request, [key]: invalid }), false);
    }
  }
  const runtimeGate = findAction("Runtime_enabled_gate", definition.actions);
  const refusal = runtimeGate.else.actions.Set_request_or_runtime_refusal_result_override;
  const classifyRequest = (isValid) => {
    assert.equal(evaluateNative(runtimeGate.expression,
      { outputs: { Validate_request: isValid } }), false);
    return JSON.parse(evaluateNative(refusal.inputs.value,
      { outputs: { Validate_request: isValid } }));
  };
  assert.equal(classifyRequest(true).reason, "RUNTIME_DISABLED");
  assert.equal(classifyRequest(false).reason, "INVALID_REQUEST");

  const schedules = findAction("Invoke_getSchedule", definition.actions)
    .inputs.parameters["request/body"].schedules;
  const bodies = {
    Parse_request_json_text: request,
    Get_TA_by_ID: { os_sr_ta_eml: 'synthetic-calendar-with-"quote"' },
    Get_Room_by_ID: { os_sr_loc_rmeml: "synthetic-room" }
  };
  assert.deepEqual(Array.from(evaluateNative(schedules, { bodies })),
    ['synthetic-calendar-with-"quote"']);
  bodies.Parse_request_json_text = { ...request, interviewMode: "onsite" };
  assert.deepEqual(Array.from(evaluateNative(schedules, { bodies })),
    ['synthetic-calendar-with-"quote"', "synthetic-room"]);
});

test("native coverage validation rejects incomplete and invalid cells without schema patterns", () => {
  const expression = findAction("Find_invalid_calendar_coverage", definition.actions).inputs.where;
  const invalid = (availabilityView) => evaluateNative(expression, { item: { availabilityView } });
  assert.equal(invalid("01234".repeat(6) + "01"), false);
  for (const value of ["0".repeat(31), "0".repeat(33), "0".repeat(31) + "9"]) {
    assert.equal(invalid(value), true);
  }
});

test("native timestamp validation preserves milliseconds and rejects precision loss or false UTC", () => {
  const expression = findAction("Find_invalid_schedule_items", definition.actions).inputs.where;
  const invalid = (start, timeZone = "UTC") => evaluateNative(expression, {
    item: {
      start: { dateTime: start, timeZone },
      end: { dateTime: "2026-01-12T03:43:00.0000000Z", timeZone: "UTC" }
    },
    bodies: { Parse_request_json_text: {
      startUtc: "2026-01-12T02:00:00Z", endUtc: "2026-01-12T10:00:00Z"
    } }
  });
  assert.equal(invalid("2026-01-12T03:07:00.1230000Z"), false);
  assert.equal(invalid("2026-01-12T03:07:00.1230000"), false);
  assert.equal(invalid("2026-01-12T03:07:00.1230001Z"), true);
  assert.equal(invalid("2026-01-12T03:07:00Z", "SE Asia Standard Time"), true);
});

test("native authorization accepts both allowlisted invokers and rejects other or disabled identities", () => {
  const approved = ["136d8045-cb4c-4a78-8e05-ef85c7a6e213", "1e080ca7-1108-4c7e-b25d-11e46674cc5b"];
  const user = { systemuserid: approved[0], azureactivedirectoryobjectid: approved[1],
    isdisabled: false, accessmode: 0 };
  const expression = findAction("Verified_platform_caller_gate", definition.actions).expression;
  const authorize = (value, allowlist = approved) => evaluateNative(expression, { bodies: {
    Parse_approved_BSO_allowlist: allowlist, Get_invoker_systemuser: { value: [value] }
  } });
  assert.equal(authorize(user), true);
  assert.equal(authorize({ ...user, systemuserid: approved[1], accessmode: 2 }), true);
  assert.equal(authorize({ ...user, systemuserid: "16cd3b3e-73a8-4a2d-b52d-3d3a6e5f91a1" }), false);
  assert.equal(authorize({ ...user, isdisabled: true }), false);
  assert.equal(authorize({ ...user, accessmode: 1 }), false);
  assert.equal(authorize({ ...user, azureactivedirectoryobjectid: "" }), false);
  assert.equal(authorize(user, [approved[0], approved[0].toUpperCase()]), false);
});

test("native response expiry rejects the exact cutoff without extending the pre-provider TTL", () => {
  const expression = findAction("Reject_expired_response", definition.actions).expression;
  const expired = (queriedAt) => evaluateNative(expression, {
    outputs: { Capture_query_timestamp_before_provider: queriedAt }
  });
  assert.equal(expired("2025-12-31T23:55:01Z"), false);
  assert.equal(expired("2025-12-31T23:55:00Z"), true);
  assert.equal(expired("2025-12-31T23:54:59Z"), true);
});
