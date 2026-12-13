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
const evaluationState = { item: undefined, resource: undefined, outputs: {}, bodies: {}, variables: {} };
const compiledExpressions = new Map();
let evaluationContext;

function evaluateNative(expression, { item, resource, outputs = {}, bodies = {}, variables = {} } = {}) {
  if (typeof expression !== "string" || !expression.startsWith("@")) return expression;
  Object.assign(evaluationState, { item, resource, outputs, bodies, variables });
  let script = compiledExpressions.get(expression);
  if (!script) {
    const code = expression.slice(1).replace(/\bif\(/g, "choose(").replace(/\?\[/g, "?.[");
    script = new vm.Script(`(${code})`);
    compiledExpressions.set(expression, script);
  }
  evaluationContext ??= vm.createContext(nativeFunctions());
  return script.runInContext(evaluationContext, { timeout: 1000 });
}

function nativeFunctions() {
  const ticks = (value) => {
    const fraction = value.match(/\.([0-9]{1,7})(?:Z)?$/)?.[1] || "";
    return BigInt(Date.parse(value)) * 10000n + BigInt(fraction.padEnd(7, "0").slice(3));
  };
  return {
    choose: (condition, yes, no) => condition ? yes : no,
    equals: (a, b) => a === b,
    not: (value) => !value,
    and: (...values) => values.every(Boolean),
    or: (...values) => values.some(Boolean),
    less: (a, b) => a < b,
    greater: (a, b) => a > b,
    greaterOrEquals: (a, b) => a >= b,
    lessOrEquals: (a, b) => a <= b,
    // The synthetic evaluator evaluates if() arguments eagerly; Power Automate evaluates only the chosen branch.
    length: (value) => value === undefined || value === null ? 0 : value.length,
    contains: (value, member) => value.includes(member),
    empty: (value) => value.length === 0,
    first: (value) => value[0],
    last: (value) => value[value.length - 1],
    toLower: (value) => value.toLowerCase(),
    int: (value) => Number(value),
    createArray: (...values) => values,
    concat: (...values) => values.join(""),
    string: (value) => typeof value === "string" ? value : JSON.stringify(value),
    range: (start, count) => Array.from({ length: count }, (_, index) => start + index),
    sub: (a, b) => a - b,
    div: (a, b) => typeof a === "bigint" || typeof b === "bigint" ? BigInt(a) / BigInt(b) : Math.trunc(a / b),
    variables: (name) => evaluationState.variables[name],
    sort: (values, key) => [...values].sort((a, b) => a[key] < b[key] ? -1 : a[key] > b[key] ? 1 : 0),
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
    item: () => evaluationState.item,
    items: (name) => {
      assert.equal(name, "For_each_partition_resource");
      return evaluationState.resource;
    },
    outputs: (name) => evaluationState.outputs[name],
    body: (name) => evaluationState.bodies[name]
  };
}

const toTicks = (value) => {
  const fraction = value.match(/\.([0-9]{1,7})(?:Z)?$/)?.[1] || "";
  return BigInt(Date.parse(value)) * 10000n + BigInt(fraction.padEnd(7, "0").slice(3));
};
const boundary = (utc) => ({ ticks: toTicks(utc), utc });

function evaluateDeep(value, context) {
  if (typeof value === "string") return evaluateNative(value, context);
  if (Array.isArray(value)) return value.map((entry) => evaluateDeep(entry, context));
  if (value && typeof value === "object")
    return Object.fromEntries(Object.entries(value).map(([key, entry]) => [key, evaluateDeep(entry, context)]));
  return value;
}

// Runs the named Select/Query/Compose/SetVariable actions in order against synthetic state.
function runActions(actionMap, names, context) {
  for (const name of names) {
    const action = actionMap[name];
    assert.ok(action, `missing action ${name}`);
    const evaluate = (expression, item) => evaluateDeep(expression, { ...context, item });
    if (action.type === "Select") {
      context.bodies[name] = evaluate(action.inputs.from).map((item) => evaluate(action.inputs.select, item));
    } else if (action.type === "Query") {
      context.bodies[name] = evaluate(action.inputs.from).filter((item) => evaluate(action.inputs.where, item));
    } else if (action.type === "Compose") {
      context.outputs[name] = evaluate(action.inputs);
    } else if (action.type === "SetVariable") {
      context.variables[action.inputs.name] = evaluate(action.inputs.value);
    } else {
      assert.fail(`Unsupported synthetic expression action: ${name}/${action.type}`);
    }
  }
  return context;
}

const partitionActionMap = () => findAction("For_each_partition_resource", definition.actions).actions;
const commonActionMap = () => findAction("Compute_common_free_windows", definition.actions).actions;
const request = { startUtc: "2026-01-12T02:00:00Z" };

const SEGMENT_STATE_ACTIONS = ["Select_partition_segments", "Select_partition_cell_overlap_index",
  "Select_partition_compatible_index", "Select_partition_active_any_index",
  "Select_partition_active_busy_index", "Select_partition_active_tentative_index",
  "Select_partition_active_outofoffice_index", "Select_partition_active_workingelsewhere_index",
  "Select_partition_segment_states"];
const MERGE_ACTIONS = ["Select_partition_run_start_index", "Filter_partition_run_starts",
  "Select_partition_run_end_index", "Filter_partition_run_ends", "Select_partition_merged_intervals"];

function partitionState(resource, startUtc, endUtc) {
  const context = runActions(partitionActionMap(), SEGMENT_STATE_ACTIONS, {
    resource, outputs: {}, bodies: { Parse_request_json_text: request },
    variables: { uniqueBoundaryPoints: [boundary(startUtc), boundary(endUtc)] }
  });
  return context.bodies.Select_partition_segment_states[0].state;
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

  const getSchedule = findAction("Invoke_getSchedule", definition.actions)
    .inputs.parameters["request/body"];
  const bodies = {
    Parse_request_json_text: request,
    Get_TA_by_ID: { os_sr_ta_eml: 'synthetic-calendar-with-"quote"' },
    Get_Room_by_ID: { os_sr_loc_rmeml: "synthetic-room" }
  };
  const graphBody = () => JSON.parse(evaluateNative(getSchedule, { bodies }));
  assert.deepEqual(graphBody().schedules, ['synthetic-calendar-with-"quote"']);
  assert.equal(graphBody().availabilityViewInterval, 15);
  assert.deepEqual(graphBody().startTime,
    { dateTime: `${request.interviewDate}T09:00:00`, timeZone: "SE Asia Standard Time" });
  assert.deepEqual(graphBody().endTime,
    { dateTime: `${request.interviewDate}T17:00:00`, timeZone: "SE Asia Standard Time" });
  bodies.Parse_request_json_text = { ...request, interviewMode: "onsite" };
  assert.deepEqual(graphBody().schedules, ['synthetic-calendar-with-"quote"', "synthetic-room"]);
});

test("partition boundary pipeline yields the sorted distinct ticks the former loops produced", () => {
  const partition = findAction("For_each_partition_resource", definition.actions).actions;
  const cells = Array.from({ length: 32 }, (_, index) => ({
    startUtc: new Date(Date.parse("2026-01-12T02:00:00Z") + index * 900000).toISOString().replace(".000Z", "Z"),
    endUtc: new Date(Date.parse("2026-01-12T02:00:00Z") + (index + 1) * 900000).toISOString().replace(".000Z", "Z")
  }));
  // Event edges coincide with cell edges and with each other to exercise de-duplication.
  const events = [
    { startUtc: "2026-01-12T03:07:00Z", endUtc: "2026-01-12T03:45:00Z", state: "Busy" },
    { startUtc: "2026-01-12T03:45:00Z", endUtc: "2026-01-12T04:00:00Z", state: "Tentative" },
    { startUtc: "2026-01-12T03:07:00Z", endUtc: "2026-01-12T03:20:00Z", state: "Busy" }
  ];
  for (const resource of [{ intervals: cells, events }, { intervals: cells, events: [] }]) {
    const evaluate = (action, item, outputs, bodies) => evaluateNative(action, { item, resource, outputs, bodies });
    const utc = evaluate(partition.Select_partition_boundary_utc.inputs.from)
      .map((item) => evaluate(partition.Select_partition_boundary_utc.inputs.select, item));
    const points = utc.map((item) => ({
      ticks: evaluate(partition.Select_partition_boundary_points.inputs.select.ticks, item),
      utc: evaluate(partition.Select_partition_boundary_points.inputs.select.utc, item)
    }));
    const outputs = {
      Sort_partition_boundary_points_by_ticks: evaluate(partition.Sort_partition_boundary_points_by_ticks.inputs
        .replace("body('Select_partition_boundary_points')", "body('P')"), undefined, {}, { P: points })
    };
    const candidates = evaluate(partition.Select_distinct_partition_boundary_candidates.inputs.from, undefined, outputs)
      .map((item) => evaluate(partition.Select_distinct_partition_boundary_candidates.inputs.select, item, outputs));
    const unique = candidates.filter((item) => item !== null);

    const expected = new Set([...cells.flatMap((cell) => [cell.startUtc, cell.endUtc]),
      ...resource.events.flatMap((event) => [event.startUtc, event.endUtc])]
      .map((value) => Date.parse(value)));
    assert.equal(utc.length, 2 * (cells.length + resource.events.length));
    assert.deepEqual(unique.map((point) => Date.parse(point.utc)), [...expected].sort((a, b) => a - b));
    assert.deepEqual(unique.map((point) => point.ticks), unique.map((point) => point.ticks)
      .slice().sort((a, b) => a < b ? -1 : a > b ? 1 : 0));
  }
  assert.equal(partition.Filter_distinct_partition_boundary_points.inputs.where, "@not(equals(item(), null))");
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

const oracle = require(path.join(__dirname, "..", "solutions", "CandidateConsole", "CustomPageSource",
  "availability-contract.js"));

function seededRandom(seed) {
  let state = seed >>> 0;
  return () => {
    state = (state + 0x6D2B79F5) >>> 0;
    let t = state;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const GRAPH_STATUS = { Busy: "busy", Tentative: "tentative", OutOfOffice: "oof", WorkingElsewhere: "workingElsewhere" };
const GRAPH_CODE = { Tentative: "1", Busy: "2", OutOfOffice: "3", WorkingElsewhere: "4" };

function syntheticCalendar(random, scheduleId) {
  const start = Date.parse("2026-01-12T02:00:00Z");
  const states = Object.keys(GRAPH_STATUS);
  const events = Array.from({ length: Math.floor(random() * 7) }, () => {
    const from = Math.floor(random() * 470);
    return { state: states[Math.floor(random() * states.length)],
      start: start + from * 60000, end: start + (from + 1 + Math.floor(random() * (480 - from))) * 60000 };
  });
  const corrupt = random() < 0.25;
  let view = "";
  for (let cell = 0; cell < 32; cell++) {
    const cellStart = start + cell * 900000;
    const covering = events.filter((event) => event.start < cellStart + 900000 && event.end > cellStart);
    view += corrupt && random() < 0.15 ? String(Math.floor(random() * 5)) :
      covering.length ? GRAPH_CODE[covering[Math.floor(random() * covering.length)].state] : "0";
  }
  return {
    scheduleId, availabilityView: view,
    scheduleItems: events.map((event) => ({
      status: GRAPH_STATUS[event.state],
      start: { dateTime: new Date(event.start).toISOString().replace("Z", "0000"), timeZone: "UTC" },
      end: { dateTime: new Date(event.end).toISOString().replace("Z", "0000"), timeZone: "UTC" }
    })),
    workingHours: { timeZone: { name: "SE Asia Standard Time" } }
  };
}

function flowPartition(availabilityView, events) {
  const cells = Array.from({ length: 32 }, (_, index) => ({
    startUtc: new Date(Date.parse("2026-01-12T02:00:00Z") + index * 900000).toISOString().replace(".000Z", "Z"),
    endUtc: new Date(Date.parse("2026-01-12T02:00:00Z") + (index + 1) * 900000).toISOString().replace(".000Z", "Z")
  }));
  const resource = { intervals: cells, events, availabilityView, invalidEvidence: false };
  const partition = partitionActionMap();
  const names = Object.keys(partition).filter((name) => /^(Select_partition_boundary|Sort_partition|Select_distinct_partition|Filter_distinct_partition|Set_unique_partition)/.test(name))
    .concat(SEGMENT_STATE_ACTIONS, MERGE_ACTIONS, ["Set_resource_partition"]);
  const context = runActions(partition, names, {
    resource, outputs: {}, bodies: { Parse_request_json_text: request }, variables: {}
  });
  return context.variables.resourceIntervals;
}

test("vectorized partition and common-window steps match the contract oracle on randomized calendars", () => {
  const random = seededRandom(20261213);
  const iso = (value) => Date.parse(value);
  for (let run = 0; run < 20; run++) {
    const onsite = run % 2 === 1;
    const rawRequest = {
      contractVersion: 1, requestId: "16cd3b3e-73a8-4a2d-b52d-3d3a6e5f91a1",
      candidateId: "136d8045-cb4c-4a78-8e05-ef85c7a6e213", taId: "1e080ca7-1108-4c7e-b25d-11e46674cc5b",
      locationId: onsite ? "2a8e1f6a-3d5b-4c35-9d0f-7a1b2c3d4e5f" : null,
      interviewMode: onsite ? "onsite" : "online", interviewDate: "2026-01-12",
      startUtc: "2026-01-12T02:00:00Z", endUtc: "2026-01-12T10:00:00Z"
    };
    const expectedResources = [{ role: "TA", calendarId: "ta-calendar-synthetic" }];
    const value = [syntheticCalendar(random, "ta-calendar-synthetic")];
    if (onsite) {
      expectedResources.push({ role: "Room", calendarId: "room-calendar-synthetic" });
      value.push(syntheticCalendar(random, "room-calendar-synthetic"));
    }
    const expected = oracle.parseGraphResponse({ value }, oracle.validateRequest(rawRequest, new Date("2026-01-01T00:00:00Z")),
      expectedResources, "2026-01-01T00:00:00Z", "2026-01-01T00:05:00Z");

    const partitioned = expected.resources.map((resource, index) => {
      const intervals = flowPartition(value[index].availabilityView, resource.events);
      assert.deepEqual(intervals.map((interval) => [iso(interval.startUtc), iso(interval.endUtc), interval.state]),
        resource.intervals.map((interval) => [iso(interval.startUtc), iso(interval.endUtc), interval.state]),
        `run ${run} resource ${resource.role}`);
      return { role: resource.role, intervals, events: resource.events };
    });

    const common = runActions(commonActionMap(), Object.keys(commonActionMap()), {
      outputs: {}, bodies: { Parse_request_json_text: request },
      variables: { partitionedResources: partitioned }
    }).variables.commonFreeWindows;
    assert.deepEqual(common.map((window) => [iso(window.startUtc), iso(window.endUtc)]),
      expected.commonFreeWindows.map((window) => [iso(window.startUtc), iso(window.endUtc)]),
      `run ${run} common windows`);
  }
});
