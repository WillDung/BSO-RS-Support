"use strict";

const assert = require("node:assert/strict");
const test = require("node:test");
const {
  createAvailabilityService,
  getAvailabilityPresentation,
  getSelectableSlots,
  parseGraphResponse,
  validateContiguousSlotSelection,
  validateExactMinuteSelection,
  validateRequest
} = require("../solutions/CandidateConsole/CustomPageSource/availability-contract");

const NOW = new Date("2025-12-01T00:00:00Z");
const REQUEST = Object.freeze({
  contractVersion: 1,
  requestId: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
  candidateId: "11111111-1111-4111-8111-111111111111",
  taId: "22222222-2222-4222-8222-222222222222",
  locationId: "33333333-3333-4333-8333-333333333333",
  interviewMode: "onsite",
  interviewDate: "2026-01-05",
  startUtc: "2026-01-05T02:00:00Z",
  endUtc: "2026-01-05T10:00:00Z"
});
const TA_CALENDAR = "ta-calendar@synthetic.invalid";
const ROOM_CALENDAR = "room-calendar@synthetic.invalid";

function graphSchedule(scheduleId, busyItems = [], busyViewCells = []) {
  const view = Array(32).fill("0");
  for (const index of busyViewCells) view[index] = "2";
  return {
    scheduleId,
    availabilityView: view.join(""),
    workingHours: { timeZone: { name: "SE Asia Standard Time" } },
    scheduleItems: busyItems.map(([start, end, status = "busy"]) => ({
      start: { dateTime: `2026-01-05T${start}:00`, timeZone: "SE Asia Standard Time" },
      end: { dateTime: `2026-01-05T${end}:00`, timeZone: "SE Asia Standard Time" },
      status,
      subject: "synthetic subject"
    }))
  };
}

function resources() {
  return {
    ta: { id: REQUEST.taId, active: true, calendarId: TA_CALENDAR },
    location: { id: REQUEST.locationId, active: true, calendarId: ROOM_CALENDAR }
  };
}

test("request contract carries record IDs only and validates online/onsite/date semantics", () => {
  assert.equal(validateRequest(REQUEST, NOW).locationId, REQUEST.locationId);
  const online = { ...REQUEST, interviewMode: "online", locationId: null };
  assert.equal(validateRequest(online, NOW).locationId, null);

  for (const invalid of [
    { ...REQUEST, roomEmail: ROOM_CALENDAR },
    { ...REQUEST, actorId: REQUEST.candidateId },
    { ...REQUEST, interviewMode: "online" },
    { ...REQUEST, interviewMode: "onsite", locationId: null },
    { ...REQUEST, interviewDate: "2026-01-10" },
    { ...REQUEST, startUtc: "2026-01-05T02:00:30Z" },
    { ...REQUEST, endUtc: "2026-01-05T09:59:00Z" },
    { ...REQUEST, taId: "not-a-guid" }
  ]) {
    assert.throws(() => validateRequest(invalid, NOW), { code: "INVALID_REQUEST" });
  }
});

test("authorization and ID-based reference resolution gate every Graph call", async () => {
  let resolveCalls = 0;
  let graphCalls = 0;
  const denied = createAvailabilityService({
    authorizeCaller: async (context) => context?.authorized === true,
    resolveReferences: async () => { resolveCalls++; return resources(); },
    getSchedule: async () => { graphCalls++; return { value: [] }; }
  }, { now: () => NOW, resultTtlMinutes: 5 });

  const result = await denied(REQUEST, { authorized: false });
  assert.equal(result.state, "Unknown");
  assert.equal(result.reason, "CALLER_NOT_AUTHORIZED");
  assert.equal(resolveCalls, 0);
  assert.equal(graphCalls, 0);

  const unwired = createAvailabilityService({}, { now: () => NOW, resultTtlMinutes: 5 });
  const unavailable = await unwired(REQUEST, { authorized: true });
  assert.equal(unavailable.state, "Unknown");
  assert.equal(unavailable.reason, "AUTHORIZATION_UNAVAILABLE");

  const mismatchedReference = await createAvailabilityService({
    authorizeCaller: async () => true,
    resolveReferences: async () => ({
      ta: { ...resources().ta, id: "44444444-4444-4444-8444-444444444444" },
      location: resources().location
    }),
    getSchedule: async () => { graphCalls++; return { value: [] }; }
  }, { now: () => NOW, resultTtlMinutes: 5 })(REQUEST, { authorized: true });
  assert.equal(mismatchedReference.reason, "REFERENCE_RESOLUTION_INVALID");
  assert.equal(graphCalls, 0);
});

test("Graph request resolves IDs server-side and returns minimized exact-minute evidence", async () => {
  let graphRequest;
  const availability = createAvailabilityService({
    authorizeCaller: async (context) => context?.authorized === true,
    resolveReferences: async (request) => {
      assert.equal(request.taId, REQUEST.taId);
      assert.equal(request.locationId, REQUEST.locationId);
      assert.equal("taEmail" in request, false);
      return resources();
    },
    getSchedule: async (request) => {
      graphRequest = request;
      return {
        value: [
          graphSchedule(TA_CALENDAR, [["10:07", "10:43"]], [4, 5, 6]),
          graphSchedule(ROOM_CALENDAR, [["10:20", "10:30"]], [5])
        ]
      };
    }
  }, { now: () => NOW, resultTtlMinutes: 5 });

  const result = await availability(REQUEST, { authorized: true });
  assert.equal(graphRequest.availabilityViewInterval, 15);
  assert.equal(graphRequest.startTime.dateTime, "2026-01-05T09:00:00");
  assert.deepEqual(result.resources.map((resource) => resource.role), ["TA", "Room"]);
  assert.equal("resourceId" in result.resources[0], false);
  const taBusy = result.resources[0].intervals.find((interval) => interval.state === "Busy");
  const roomBusy = result.resources[1].intervals.find((interval) => interval.state === "Busy");
  assert.deepEqual([taBusy.startUtc, taBusy.endUtc],
    ["2026-01-05T03:07:00Z", "2026-01-05T03:43:00Z"]);
  assert.deepEqual([roomBusy.startUtc, roomBusy.endUtc],
    ["2026-01-05T03:20:00Z", "2026-01-05T03:30:00Z"]);
  assert.deepEqual(result.commonFreeWindows, [
    { startUtc: "2026-01-05T02:00:00Z", endUtc: "2026-01-05T03:07:00Z" },
    { startUtc: "2026-01-05T03:43:00Z", endUtc: "2026-01-05T10:00:00Z" }
  ]);
  assert.equal(result.correlationId, REQUEST.requestId);
  assert.equal(result.expiresAtUtc, "2025-12-01T00:05:00Z");
  assert.doesNotMatch(JSON.stringify(result), /@|subject|location|calendarId/i);
  const presentation = getAvailabilityPresentation(result, REQUEST.requestId, NOW);
  assert.deepEqual(presentation.resources.map((resource) => resource.role), ["TA", "Room"]);
  assert.equal(presentation.manualOperationReady, false);

  const online = await createAvailabilityService({
    authorizeCaller: async () => true,
    resolveReferences: async () => ({ ta: resources().ta }),
    getSchedule: async () => ({ value: [graphSchedule(TA_CALENDAR)] })
  }, { now: () => NOW, resultTtlMinutes: 5 })({
    ...REQUEST, interviewMode: "online", locationId: null
  }, { authorized: true });
  assert.equal(online.state, "Available");
  assert.deepEqual(online.resources.map((resource) => resource.role), ["TA"]);
});

test("unknown coverage, mismatched calendars, incomplete responses, and timezone drift fail closed", () => {
  const expected = [
    { id: REQUEST.taId, role: "TA", calendarId: TA_CALENDAR },
    { id: REQUEST.locationId, role: "Room", calendarId: ROOM_CALENDAR }
  ];
  const queriedAt = "2025-12-01T00:00:00Z";
  const expiresAt = "2025-12-01T00:05:00Z";
  const incomplete = { value: [graphSchedule(TA_CALENDAR)] };
  assert.throws(() => parseGraphResponse(incomplete, validateRequest(REQUEST, NOW),
    expected, queriedAt, expiresAt), { code: "PROVIDER_RESPONSE_INVALID" });

  const mismatched = { value: [
    graphSchedule("other-calendar@synthetic.invalid"),
    graphSchedule(ROOM_CALENDAR)
  ] };
  assert.throws(() => parseGraphResponse(mismatched, validateRequest(REQUEST, NOW),
    expected, queriedAt, expiresAt), { code: "PROVIDER_RESPONSE_INVALID" });

  const unknown = graphSchedule(TA_CALENDAR, [], [4]);
  const parsedUnknown = parseGraphResponse({ value: [unknown,
    graphSchedule(ROOM_CALENDAR)] }, validateRequest(REQUEST, NOW), expected,
  queriedAt, expiresAt);
  assert.equal(parsedUnknown.commonFreeWindows[0].startUtc, "2026-01-05T02:00:00Z");
  assert.equal(parsedUnknown.commonFreeWindows[0].endUtc, "2026-01-05T03:00:00Z");

  const unsupportedZone = graphSchedule(TA_CALENDAR);
  unsupportedZone.workingHours.timeZone.name = "Unknown Zone";
  assert.throws(() => parseGraphResponse({ value: [unsupportedZone,
    graphSchedule(ROOM_CALENDAR)] }, validateRequest(REQUEST, NOW), expected,
  queriedAt, expiresAt), { code: "PROVIDER_RESPONSE_INVALID" });

  const erroredSchedule = graphSchedule(TA_CALENDAR);
  erroredSchedule.error = { code: "ErrorAccessDenied" };
  assert.throws(() => parseGraphResponse({ value: [erroredSchedule,
    graphSchedule(ROOM_CALENDAR)] }, validateRequest(REQUEST, NOW), expected,
  queriedAt, expiresAt), { code: "PROVIDER_RESPONSE_INVALID" });

  const unknownView = graphSchedule(TA_CALENDAR);
  unknownView.availabilityView = "4".repeat(32);
  const allUnknown = parseGraphResponse({ value: [unknownView,
    graphSchedule(ROOM_CALENDAR)] }, validateRequest(REQUEST, NOW), expected,
  queriedAt, expiresAt);
  assert.equal(allUnknown.state, "Unknown");
  assert.equal(allUnknown.reason, "INCOMPLETE_AVAILABILITY");
  assert.deepEqual(allUnknown.commonFreeWindows, []);
});

test("slot selection is aligned to 15-minute boundaries and custom times retain exact minutes", () => {
  const result = {
    state: "Available",
    contractVersion: 1,
    requestId: REQUEST.requestId,
    correlationId: REQUEST.requestId,
    queriedAtUtc: "2026-01-05T02:29:00Z",
    expiresAtUtc: "2026-01-05T02:34:00Z",
    commonFreeWindows: [
      { startUtc: "2026-01-05T02:43:00Z", endUtc: "2026-01-05T04:00:00Z" }
    ]
  };
  const now = new Date("2026-01-05T02:30:00Z");
  const slots = getSelectableSlots(result, 15, now);
  assert.deepEqual(slots[0], {
    startUtc: "2026-01-05T02:45:00Z",
    endUtc: "2026-01-05T03:00:00Z"
  });
  assert.equal(validateContiguousSlotSelection(result, slots.slice(0, 2), now), true);
  assert.equal(validateContiguousSlotSelection(result, [slots[0], slots[2]], now), false);
  assert.equal(validateContiguousSlotSelection(result, slots.slice(0, 2), now,
    "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"), false);
  assert.equal(validateExactMinuteSelection(result,
    "2026-01-05T03:07:00Z", "2026-01-05T03:43:00Z", now), true);
  assert.equal(validateExactMinuteSelection(result,
    "2026-01-05T02:15:00Z", "2026-01-05T02:30:00Z", now), false);
  assert.equal(validateExactMinuteSelection({ ...result, expiresAtUtc: "2026-01-05T02:30:00Z" },
    "2026-01-05T03:07:00Z", "2026-01-05T03:43:00Z", now), false);
  assert.equal(validateExactMinuteSelection({ ...result, expiresAtUtc: "2026-01-05T02:34:00" },
    "2026-01-05T03:07:00Z", "2026-01-05T03:43:00Z", now), false);
  assert.equal(getAvailabilityPresentation(result, "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
    now).selectableSlots.length, 0);
});

test("a started slot is no longer selectable even while availability remains fresh", () => {
  const result = {
    state: "Available",
    contractVersion: 1,
    requestId: REQUEST.requestId,
    correlationId: REQUEST.requestId,
    queriedAtUtc: "2026-01-05T02:44:00Z",
    expiresAtUtc: "2026-01-05T02:49:00Z",
    commonFreeWindows: [
      { startUtc: "2026-01-05T02:45:00Z", endUtc: "2026-01-05T03:30:00Z" }
    ]
  };
  const before = new Date("2026-01-05T02:44:59Z");
  const atStart = new Date("2026-01-05T02:45:00Z");
  const slots = getSelectableSlots(result, 15, before);
  assert.equal(slots[0].startUtc, "2026-01-05T02:45:00Z");
  assert.equal(validateContiguousSlotSelection(result, [slots[0]], before), true);
  assert.equal(getSelectableSlots(result, 15, atStart)[0].startUtc, "2026-01-05T03:00:00Z");
  assert.equal(validateContiguousSlotSelection(result, [slots[0]], atStart), false);
  assert.equal(validateContiguousSlotSelection(result, [slots[1]], atStart), true);
});

test("adapter errors are returned as explicit non-selectable Unknown results", async () => {
  const cases = [
    [{ authorizeCaller: async () => { throw new Error("sensitive auth detail"); } },
      "AUTHORIZATION_ERROR"],
    [{ authorizeCaller: async () => true,
      resolveReferences: async () => { throw new Error("sensitive reference detail"); } },
      "REFERENCE_RESOLUTION_ERROR"],
    [{ authorizeCaller: async () => true, resolveReferences: async () => resources(),
      getSchedule: async () => { throw new Error("sensitive provider detail"); } },
      "PROVIDER_ERROR"]
  ];
  for (const [adapters, reason] of cases) {
    const result = await createAvailabilityService(adapters,
      { now: () => NOW, resultTtlMinutes: 5 })(REQUEST, { authorized: true });
    assert.equal(result.state, "Unknown");
    assert.equal(result.reason, reason);
    assert.doesNotMatch(JSON.stringify(result), /sensitive/);
  }
});

test("Graph fractional timestamps and UTC without suffix preserve individual overlapping events", () => {
  const ta = graphSchedule(TA_CALENDAR, [["10:07", "10:43"], ["10:20", "10:30"]], [4, 5, 6]);
  ta.scheduleItems[0].start = { dateTime: "2026-01-05T03:07:00.0000000", timeZone: "UTC" };
  ta.scheduleItems[0].end = { dateTime: "2026-01-05T03:43:00.0000000Z", timeZone: "UTC" };
  const result = parseGraphResponse({ value: [ta, graphSchedule(ROOM_CALENDAR)] },
    validateRequest(REQUEST, NOW), [
      { id: REQUEST.taId, role: "TA", calendarId: TA_CALENDAR },
      { id: REQUEST.locationId, role: "Room", calendarId: ROOM_CALENDAR }
    ], "2025-12-01T00:00:00Z", "2025-12-01T00:05:00Z");
  assert.deepEqual(result.resources[0].events, [
    { startUtc: "2026-01-05T03:07:00Z", endUtc: "2026-01-05T03:43:00Z", state: "Busy" },
    { startUtc: "2026-01-05T03:20:00Z", endUtc: "2026-01-05T03:30:00Z", state: "Busy" }
  ]);
});

test("contradictory coverage cannot turn event gaps or free-view events into selectable time", () => {
  const expected = [
    { id: REQUEST.taId, role: "TA", calendarId: TA_CALENDAR },
    { id: REQUEST.locationId, role: "Room", calendarId: ROOM_CALENDAR }
  ];
  for (const ta of [
    graphSchedule(TA_CALENDAR, [["10:07", "10:43"]], []),
    graphSchedule(TA_CALENDAR, [["10:07", "10:43", "tentative"]], [4, 5, 6])
  ]) {
    const result = parseGraphResponse({ value: [ta, graphSchedule(ROOM_CALENDAR)] },
      validateRequest(REQUEST, NOW), expected,
      "2025-12-01T00:00:00Z", "2025-12-01T00:05:00Z");
    assert.ok(result.resources[0].intervals.some((interval) =>
      interval.state === "Unknown" && interval.startUtc === "2026-01-05T03:00:00Z" &&
      interval.endUtc === "2026-01-05T03:45:00Z"));
    assert.equal(result.resources[0].events[0].startUtc, "2026-01-05T03:07:00Z");
  }
});

test("invalid Graph wall times fail closed instead of rolling into another day", () => {
  for (const dateTime of ["2026-01-05T24:07:00", "2026-01-05T10:60:00",
    "2026-01-05T10:07:00.0000001", "2026-02-30T10:07:00"]) {
    const ta = graphSchedule(TA_CALENDAR, [["10:07", "10:43"]], [4, 5, 6]);
    ta.scheduleItems[0].start.dateTime = dateTime;
    assert.throws(() => parseGraphResponse({ value: [ta, graphSchedule(ROOM_CALENDAR)] },
      validateRequest(REQUEST, NOW), [
        { id: REQUEST.taId, role: "TA", calendarId: TA_CALENDAR },
        { id: REQUEST.locationId, role: "Room", calendarId: ROOM_CALENDAR }
      ], "2025-12-01T00:00:00Z", "2025-12-01T00:05:00Z"),
    { code: "PROVIDER_RESPONSE_INVALID" });
  }
});

test("a slow Graph response cannot receive a newly extended expiry at completion", async () => {
  let time = NOW;
  const result = await createAvailabilityService({
    authorizeCaller: async () => true,
    resolveReferences: async () => resources(),
    getSchedule: async () => {
      time = new Date(NOW.getTime() + 300001);
      return { value: [graphSchedule(TA_CALENDAR), graphSchedule(ROOM_CALENDAR)] };
    }
  }, { now: () => time, resultTtlMinutes: 5 })(REQUEST, {});
  assert.equal(result.state, "Unknown");
  assert.equal(result.reason, "RESULT_EXPIRED");
});
