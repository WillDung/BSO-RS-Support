"use strict";

const GUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const UTC_MINUTE = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:00Z$/;
const GRAPH_TIMESTAMP = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.(\d{1,7}))?(Z)?$/;
const VN_TIME_ZONE = "SE Asia Standard Time";
const INTERVAL_MINUTES = 15;
const MAX_HORIZON_DAYS = 61;
const REQUEST_KEYS = [
  "candidateId",
  "contractVersion",
  "endUtc",
  "interviewDate",
  "interviewMode",
  "locationId",
  "requestId",
  "startUtc",
  "taId"
];
const ITEM_STATES = new Map([
  ["busy", "Busy"],
  ["tentative", "Tentative"],
  ["oof", "OutOfOffice"],
  ["workingElsewhere", "WorkingElsewhere"],
  ["unknown", "Unknown"]
]);

function failure(code) {
  const error = new Error(code);
  error.code = code;
  return error;
}

function parseUtcMinute(value) {
  if (typeof value !== "string" || !UTC_MINUTE.test(value)) return null;
  const timestamp = Date.parse(value);
  if (!Number.isFinite(timestamp) || new Date(timestamp).toISOString().replace(".000Z", "Z") !== value)
    return null;
  return timestamp;
}

function parseUtcBoundary(value) {
  if (typeof value !== "string" ||
      !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{3})?Z$/.test(value)) return null;
  const timestamp = Date.parse(value);
  return Number.isFinite(timestamp) &&
    new Date(timestamp).toISOString().replace(".000Z", "Z") === value ? timestamp : null;
}

function parseLocalDate(value) {
  if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(value)) return null;
  const [year, month, day] = value.split("-").map(Number);
  const date = new Date(Date.UTC(year, month - 1, day));
  if (date.toISOString().slice(0, 10) !== value) return null;
  return { year, month, day, date };
}

function expectedUtcWindow(interviewDate) {
  const local = parseLocalDate(interviewDate);
  if (!local) return null;
  const day = local.date.getUTCDay();
  if (day === 0 || day === 6) return null;
  return {
    start: Date.UTC(local.year, local.month - 1, local.day, 2, 0, 0),
    end: Date.UTC(local.year, local.month - 1, local.day, 10, 0, 0)
  };
}

function validateRequest(request, nowUtc = new Date()) {
  if (!request || typeof request !== "object" || Array.isArray(request) ||
      Object.keys(request).sort().join(",") !== REQUEST_KEYS.join(",")) {
    throw failure("INVALID_REQUEST");
  }
  if (request.contractVersion !== 1 ||
      !GUID.test(request.requestId || "") ||
      !GUID.test(request.candidateId || "") ||
      !GUID.test(request.taId || "") ||
      (request.locationId !== null && !GUID.test(request.locationId || "")) ||
      !["online", "onsite"].includes(request.interviewMode)) {
    throw failure("INVALID_REQUEST");
  }
  if (request.interviewMode === "online" && request.locationId !== null ||
      request.interviewMode === "onsite" && request.locationId === null) {
    throw failure("INVALID_REQUEST");
  }
  const window = expectedUtcWindow(request.interviewDate);
  const start = parseUtcMinute(request.startUtc);
  const end = parseUtcMinute(request.endUtc);
  const now = nowUtc instanceof Date ? nowUtc.getTime() : NaN;
  if (!window || !Number.isFinite(now) || start !== window.start || end !== window.end ||
      end <= now || end - now > MAX_HORIZON_DAYS * 86400000) {
    throw failure("INVALID_REQUEST");
  }
  return Object.freeze({
    ...request,
    candidateId: request.candidateId.toLowerCase(),
    requestId: request.requestId.toLowerCase(),
    taId: request.taId.toLowerCase(),
    locationId: request.locationId ? request.locationId.toLowerCase() : null,
    start,
    end
  });
}

function readGraphDateTime(value) {
  if (!value || typeof value !== "object" || Array.isArray(value) ||
      typeof value.dateTime !== "string" || typeof value.timeZone !== "string") {
    throw failure("PROVIDER_RESPONSE_INVALID");
  }
  const zone = value.timeZone;
  if (zone !== "UTC" && zone !== VN_TIME_ZONE)
    throw failure("PROVIDER_TIMEZONE_UNSUPPORTED");
  const match = GRAPH_TIMESTAMP.exec(value.dateTime);
  if (!match) throw failure("PROVIDER_RESPONSE_INVALID");
  const [, year, month, day, hour, minute, second, fraction = "", suffix] = match;
  if (suffix && zone !== "UTC" || Number(hour) > 23 || Number(minute) > 59 ||
      Number(second) > 59 || /[1-9]/.test(fraction.slice(3)))
    throw failure("PROVIDER_RESPONSE_INVALID");
  const date = new Date(Date.UTC(Number(year), Number(month) - 1, Number(day)));
  if (date.toISOString().slice(0, 10) !== `${year}-${month}-${day}`)
    throw failure("PROVIDER_RESPONSE_INVALID");
  const offsetMinutes = zone === "UTC" ? 0 : 7 * 60;
  return Date.UTC(Number(year), Number(month) - 1, Number(day),
    Number(hour), Number(minute) - offsetMinutes, Number(second),
    Number(fraction.padEnd(3, "0").slice(0, 3)));
}

function exactInterval(start, end, state) {
  return { startUtc: new Date(start).toISOString().replace(".000Z", "Z"),
    endUtc: new Date(end).toISOString().replace(".000Z", "Z"), state };
}

function normalizeCalendar(schedule, expected, request) {
  if (!schedule || typeof schedule !== "object" ||
      typeof schedule.scheduleId !== "string" ||
      schedule.error != null ||
      schedule.scheduleId.trim().toLowerCase() !== expected.calendarId.trim().toLowerCase() ||
      typeof schedule.availabilityView !== "string" ||
      !/^[0-4]+$/.test(schedule.availabilityView) ||
      schedule.availabilityView.length !== (request.end - request.start) / (INTERVAL_MINUTES * 60000) ||
      !Array.isArray(schedule.scheduleItems) ||
      !schedule.workingHours || !schedule.workingHours.timeZone ||
      schedule.workingHours.timeZone.name !== VN_TIME_ZONE) {
    throw failure("PROVIDER_RESPONSE_INVALID");
  }

  const items = schedule.scheduleItems.map((item) => {
    if (!item || typeof item !== "object" ||
        !ITEM_STATES.has(item.status) && item.status !== "free") {
      throw failure("PROVIDER_RESPONSE_INVALID");
    }
    const start = readGraphDateTime(item.start);
    const end = readGraphDateTime(item.end);
    if (end <= start || start >= request.end || end <= request.start)
      throw failure("PROVIDER_RESPONSE_INVALID");
    return { start: Math.max(start, request.start), end: Math.min(end, request.end),
      state: item.status === "free" ? null : ITEM_STATES.get(item.status) };
  });

  const boundaries = new Set([request.start, request.end]);
  for (const item of items) {
    boundaries.add(item.start);
    boundaries.add(item.end);
  }
  const cellDuration = INTERVAL_MINUTES * 60000;
  const unknownCells = new Set();
  for (let index = 0; index < schedule.availabilityView.length; index++) {
    const cellStart = request.start + index * cellDuration;
    const cellEnd = cellStart + cellDuration;
    boundaries.add(cellStart);
    boundaries.add(cellEnd);
    const blockers = items.filter((item) => item.state &&
      item.start < cellEnd && item.end > cellStart);
    const code = schedule.availabilityView[index];
    const compatible = {
      "1": ["Tentative"], "2": ["Busy"], "3": ["OutOfOffice"], "4": ["WorkingElsewhere"]
    };
    if (code === "0" ? blockers.length > 0 :
      !blockers.some((item) => compatible[code].includes(item.state)))
      unknownCells.add(index);
  }
  const ordered = [...boundaries].sort((a, b) => a - b);
  const intervals = [];
  for (let index = 0; index < ordered.length - 1; index++) {
    const start = ordered[index];
    const end = ordered[index + 1];
    if (start === end) continue;
    const active = items.filter((item) => item.start < end && item.end > start && item.state);
    const viewIndex = Math.floor((start - request.start) / cellDuration);
    const state = unknownCells.has(viewIndex) ? "Unknown" : active.length
      ? active.map((item) => item.state).sort((a, b) => stateRank(a) - stateRank(b))[0]
      : "Free";
    const previous = intervals[intervals.length - 1];
    if (previous && previous.state === state && parseUtcBoundary(previous.endUtc) === start) {
      previous.endUtc = new Date(end).toISOString().replace(".000Z", "Z");
    } else {
      intervals.push(exactInterval(start, end, state));
    }
  }
  return { role: expected.role, intervals,
    events: items.filter((item) => item.state).map((item) =>
      exactInterval(item.start, item.end, item.state)) };
}

function stateRank(state) {
  return ({ Busy: 0, Tentative: 1, OutOfOffice: 2, WorkingElsewhere: 3, Unknown: 4 })[state] ?? 5;
}

function buildCommonFreeWindows(calendars, start, end) {
  if (!calendars.length) throw failure("PROVIDER_RESPONSE_INVALID");
  const boundaries = new Set([start, end]);
  for (const calendar of calendars)
    for (const interval of calendar.intervals) {
      boundaries.add(parseUtcBoundary(interval.startUtc));
      boundaries.add(parseUtcBoundary(interval.endUtc));
    }
  const ordered = [...boundaries].sort((a, b) => a - b);
  const windows = [];
  for (let index = 0; index < ordered.length - 1; index++) {
    const segmentStart = ordered[index];
    const segmentEnd = ordered[index + 1];
    if (segmentStart >= segmentEnd || !calendars.every((calendar) =>
      calendar.intervals.some((interval) =>
        interval.state === "Free" &&
        parseUtcBoundary(interval.startUtc) <= segmentStart &&
        parseUtcBoundary(interval.endUtc) >= segmentEnd))) continue;
    const previous = windows[windows.length - 1];
    if (previous && parseUtcBoundary(previous.endUtc) === segmentStart)
      previous.endUtc = new Date(segmentEnd).toISOString().replace(".000Z", "Z");
    else windows.push(exactInterval(segmentStart, segmentEnd, "Free"));
  }
  return windows.map(({ startUtc, endUtc }) => ({ startUtc, endUtc }));
}

function parseGraphResponse(raw, request, expectedResources, queriedAtUtc, expiresAtUtc) {
  if (!raw || typeof raw !== "object" || !Array.isArray(raw.value) ||
      !Array.isArray(expectedResources) ||
      raw.value.length !== expectedResources.length ||
      expectedResources.length !== (request.interviewMode === "onsite" ? 2 : 1)) {
    throw failure("PROVIDER_RESPONSE_INVALID");
  }
  const expectedRoles = request.interviewMode === "onsite" ? ["TA", "Room"] : ["TA"];
  const queried = parseUtcBoundary(queriedAtUtc);
  const expiry = parseUtcBoundary(expiresAtUtc);
  if (!Number.isFinite(queried) || !Number.isFinite(expiry) ||
      expiry <= queried || expiry - queried > 300000)
    throw failure("PROVIDER_RESPONSE_INVALID");
  const expectedByRole = new Map(expectedResources.map((resource) => [resource.role, resource]));
  if (expectedByRole.size !== expectedRoles.length ||
      expectedRoles.some((role) => !expectedByRole.has(role))) {
    throw failure("REFERENCE_RESOLUTION_INVALID");
  }
  const remaining = new Set(expectedResources.map((resource) => resource.role));
  const calendars = raw.value.map((schedule) => {
    const resource = expectedResources.find((candidate) =>
      candidate.calendarId.toLowerCase() === String(schedule?.scheduleId || "").trim().toLowerCase());
    if (!resource || !remaining.delete(resource.role))
      throw failure("PROVIDER_RESPONSE_INVALID");
    return normalizeCalendar(schedule, resource, request);
  });
  if (remaining.size) throw failure("PROVIDER_RESPONSE_INVALID");
  calendars.sort((a, b) => expectedRoles.indexOf(a.role) - expectedRoles.indexOf(b.role));
  const commonFreeWindows = buildCommonFreeWindows(calendars, request.start, request.end);
  const hasUnknown = calendars.some((calendar) =>
    calendar.intervals.some((interval) => interval.state === "Unknown"));
  const result = {
    contractVersion: 1,
    requestId: request.requestId,
    correlationId: request.requestId,
    queriedAtUtc,
    expiresAtUtc,
    timeZone: VN_TIME_ZONE,
    state: commonFreeWindows.length ? "Available" :
      hasUnknown ? "Unknown" : "NoCommonFreeWindow",
    resources: calendars,
    commonFreeWindows
  };
  if (!commonFreeWindows.length && hasUnknown)
    result.reason = "INCOMPLETE_AVAILABILITY";
  return result;
}

function createAvailabilityService(adapters, options = {}) {
  const now = typeof options.now === "function" ? options.now : () => new Date();
  const ttlMinutes = options.resultTtlMinutes;
  return async function lookup(requestInput, callerContext) {
    let request;
    try {
      request = validateRequest(requestInput, now());
    } catch (error) {
      return unknownResult(requestInput?.requestId, "INVALID_REQUEST", now());
    }
    if (!adapters || typeof adapters.authorizeCaller !== "function")
      return unknownResult(request.requestId, "AUTHORIZATION_UNAVAILABLE", now());
    let authorized;
    try {
      authorized = await adapters.authorizeCaller(callerContext, request);
    } catch {
      return unknownResult(request.requestId, "AUTHORIZATION_ERROR", now());
    }
    if (authorized !== true)
      return unknownResult(request.requestId, "CALLER_NOT_AUTHORIZED", now());
    if (typeof adapters.resolveReferences !== "function")
      return unknownResult(request.requestId, "REFERENCE_RESOLUTION_UNAVAILABLE", now());
    let references;
    try {
      references = await adapters.resolveReferences(request, callerContext);
    } catch {
      return unknownResult(request.requestId, "REFERENCE_RESOLUTION_ERROR", now());
    }
    const expected = expectedResources(request, references);
    if (!expected)
      return unknownResult(request.requestId, "REFERENCE_RESOLUTION_INVALID", now());
    if (typeof adapters.getSchedule !== "function" ||
        !Number.isInteger(ttlMinutes) || ttlMinutes < 1 || ttlMinutes > 5)
      return unknownResult(request.requestId, "PROVIDER_UNAVAILABLE", now());
    const graphRequest = {
      schedules: expected.map((resource) => resource.calendarId),
      startTime: { dateTime: `${request.interviewDate}T09:00:00`, timeZone: VN_TIME_ZONE },
      endTime: { dateTime: `${request.interviewDate}T17:00:00`, timeZone: VN_TIME_ZONE },
      availabilityViewInterval: INTERVAL_MINUTES
    };
    const queriedAt = now();
    const expiresAt = new Date(queriedAt.getTime() + ttlMinutes * 60000);
    let raw;
    try {
      raw = await adapters.getSchedule(graphRequest, callerContext);
    } catch {
      return unknownResult(request.requestId, "PROVIDER_ERROR", now());
    }
    if (expiresAt <= now())
      return unknownResult(request.requestId, "RESULT_EXPIRED", now());
    try {
      return parseGraphResponse(raw, request, expected,
        queriedAt.toISOString().replace(".000Z", "Z"),
        expiresAt.toISOString().replace(".000Z", "Z"));
    } catch (error) {
      return unknownResult(request.requestId,
        ["PROVIDER_TIMEZONE_UNSUPPORTED", "PROVIDER_RESPONSE_INVALID",
          "REFERENCE_RESOLUTION_INVALID"].includes(error.code)
          ? error.code : "PROVIDER_RESPONSE_INVALID", now());
    }
  };
}

function expectedResources(request, references) {
  if (!references || typeof references !== "object") return null;
  const ta = references.ta;
  if (!validResolvedReference(ta, request.taId)) return null;
  const resources = [{ id: request.taId, role: "TA", calendarId: ta.calendarId }];
  if (request.interviewMode === "onsite") {
    if (!validResolvedReference(references.location, request.locationId)) return null;
    resources.push({ id: request.locationId, role: "Room",
      calendarId: references.location.calendarId });
  }
  return resources;
}

function validResolvedReference(reference, expectedId) {
  return reference && reference.active === true &&
    typeof reference.id === "string" &&
    reference.id.toLowerCase() === expectedId &&
    typeof reference.calendarId === "string" &&
    reference.calendarId.trim().length > 0;
}

function unknownResult(requestId, reason, now) {
  return {
    contractVersion: 1,
    requestId: GUID.test(requestId || "") ? requestId.toLowerCase() : null,
    correlationId: null,
    queriedAtUtc: now instanceof Date && Number.isFinite(now.getTime())
      ? now.toISOString().replace(".000Z", "Z") : null,
    expiresAtUtc: null,
    timeZone: VN_TIME_ZONE,
    state: "Unknown",
    reason,
    resources: [],
    commonFreeWindows: []
  };
}

function isFreshAvailabilityResult(result, expectedRequestId, nowUtc) {
  const now = nowUtc instanceof Date ? nowUtc.getTime() : NaN;
  const queried = parseUtcBoundary(result?.queriedAtUtc);
  const expiry = parseUtcBoundary(result?.expiresAtUtc);
  return result?.contractVersion === 1 && result.requestId === expectedRequestId &&
    result.correlationId === expectedRequestId && GUID.test(expectedRequestId || "") &&
    Number.isFinite(now) && Number.isFinite(queried) && Number.isFinite(expiry) &&
    queried <= now && expiry > now && expiry > queried && expiry - queried <= 300000;
}

function getAvailabilityPresentation(result, expectedRequestId, nowUtc = new Date()) {
  if (!isFreshAvailabilityResult(result, expectedRequestId, nowUtc)) {
    return {
      state: "Unknown",
      reason: "STALE_OR_UNCORRELATED",
      resources: [],
      commonFreeWindows: [],
      selectableSlots: [],
      manualOperationReady: false
    };
  }
  const knownState = ["Available", "NoCommonFreeWindow", "Unknown"].includes(result.state)
    ? result.state : "Unknown";
  const available = knownState === "Available";
  return {
    state: knownState,
    reason: result.reason || null,
    resources: Array.isArray(result.resources) ? result.resources.map((resource) => ({
      role: resource.role,
      intervals: Array.isArray(resource.intervals) ? resource.intervals : [],
      events: Array.isArray(resource.events) ? resource.events : []
    })) : [],
    commonFreeWindows: available && Array.isArray(result.commonFreeWindows)
      ? result.commonFreeWindows : [],
    selectableSlots: available
      ? getSelectableSlots(result, INTERVAL_MINUTES, nowUtc, expectedRequestId) : [],
    manualOperationReady: false
  };
}

function getSelectableSlots(result, slotMinutes = INTERVAL_MINUTES, nowUtc = new Date(),
  expectedRequestId = result?.requestId) {
  if (!result || result.state !== "Available" ||
      !Number.isInteger(slotMinutes) || slotMinutes !== INTERVAL_MINUTES ||
      !Array.isArray(result.commonFreeWindows) ||
      !isFreshAvailabilityResult(result, expectedRequestId, nowUtc)) return [];
  const slots = [];
  const duration = slotMinutes * 60000;
  const now = nowUtc.getTime();
  for (const window of result.commonFreeWindows) {
    const start = parseUtcBoundary(window.startUtc);
    const end = parseUtcBoundary(window.endUtc);
    if (start === null || end === null || end <= start) continue;
    const firstAlignedStart = Math.ceil(start / duration) * duration;
    for (let slotStart = firstAlignedStart; slotStart + duration <= end; slotStart += duration) {
      if (slotStart <= now) continue;
      slots.push({ startUtc: new Date(slotStart).toISOString().replace(".000Z", "Z"),
        endUtc: new Date(slotStart + duration).toISOString().replace(".000Z", "Z") });
    }
  }
  return slots;
}

function validateContiguousSlotSelection(result, selectedSlots, nowUtc = new Date(),
  expectedRequestId = result?.requestId) {
  if (!Array.isArray(selectedSlots) || selectedSlots.length === 0) return false;
  const allowed = new Set(getSelectableSlots(result, INTERVAL_MINUTES, nowUtc, expectedRequestId)
    .map((slot) => `${slot.startUtc}|${slot.endUtc}`));
  const slots = selectedSlots.map((slot) => ({
    start: parseUtcMinute(slot?.startUtc),
    end: parseUtcMinute(slot?.endUtc),
    key: `${slot?.startUtc}|${slot?.endUtc}`
  })).sort((a, b) => a.start - b.start);
  return slots.every((slot, index) => slot.start !== null && slot.end - slot.start ===
    INTERVAL_MINUTES * 60000 && allowed.has(slot.key) &&
    (index === 0 || slots[index - 1].end === slot.start));
}

function validateExactMinuteSelection(result, startUtc, endUtc, nowUtc = new Date(),
  expectedRequestId = result?.requestId) {
  const start = parseUtcMinute(startUtc);
  const end = parseUtcMinute(endUtc);
  const now = nowUtc instanceof Date ? nowUtc.getTime() : NaN;
  if (!result || result.state !== "Available" || !Number.isFinite(now) ||
      start === null || end === null || end <= start || start <= now ||
      !Array.isArray(result.commonFreeWindows) ||
      !isFreshAvailabilityResult(result, expectedRequestId, nowUtc)) return false;
  return result.commonFreeWindows.some((window) =>
    parseUtcBoundary(window.startUtc) !== null && parseUtcBoundary(window.endUtc) !== null &&
    parseUtcBoundary(window.startUtc) <= start && parseUtcBoundary(window.endUtc) >= end);
}

module.exports = {
  VN_TIME_ZONE,
  createAvailabilityService,
  getAvailabilityPresentation,
  getSelectableSlots,
  isFreshAvailabilityResult,
  parseGraphResponse,
  validateContiguousSlotSelection,
  validateExactMinuteSelection,
  validateRequest
};
