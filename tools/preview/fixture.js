(() => {
  "use strict";
  const org = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb";
  const actor = "cccccccc-cccc-4ccc-8ccc-cccccccccccc";
  const identity = "https://preview.invalid";
  const metadata = {
    os_sr_cand: ["os_sr_candid", "os_sr_cand_nm", "os_sr_cands"],
    os_sr_call: ["os_sr_callid", "os_sr_call_ref", "os_sr_calls"],
    os_sr_csh: ["os_sr_cshid", "os_sr_csh_cact", "os_sr_cshs"],
    os_sr_intv: ["os_sr_intvid", "os_sr_intv_rnd", "os_sr_intvs"],
    os_sr_pos: ["os_sr_posid", "os_sr_pos_ttl", "os_sr_poses"],
    os_sr_csrc: ["os_sr_csrcid", "os_sr_csrc_nm", "os_sr_csrcs"],
    os_sr_ta: ["os_sr_taid", "os_sr_ta_nm", "os_sr_tas"],
    os_sr_loc: ["os_sr_locid", "os_sr_loc_nm", "os_sr_locs"]
  };
  const ids = {
    os_sr_pos: "11111111-1111-4111-8111-111111111111",
    os_sr_csrc: "22222222-2222-4222-8222-222222222222",
    os_sr_ta: "33333333-3333-4333-8333-333333333333",
    os_sr_loc: "44444444-4444-4444-8444-444444444444"
  };
  const refs = Object.fromEntries(Object.keys(ids).map(name => [name, [{
    [metadata[name][0]]: ids[name], [metadata[name][1]]: `Synthetic ${name.slice(6).toUpperCase()}`,
    statecode: 0
  }]]));
  refs.os_sr_ta.push({ os_sr_taid: "55555555-5555-4555-8555-555555555555", os_sr_ta_nm: "Synthetic TA Two", statecode: 0 });
  refs.os_sr_loc.push({ os_sr_locid: "66666666-6666-4666-8666-666666666666", os_sr_loc_nm: "Synthetic Room Two", statecode: 0 });
  const candidates = Array.from({ length: 23 }, (_, i) => ({
    os_sr_candid: `${String(i + 1).padStart(8, "0")}-aaaa-4aaa-8aaa-aaaaaaaaaaaa`,
    os_sr_cand_cnum: `CAND-SYNTHETIC-${String(i + 1).padStart(2, "0")}`,
    os_sr_cand_nm: `Synthetic Candidate ${i + 1}`,
    os_sr_cand_eml: `candidate${i + 1}@example.invalid`,
    os_sr_cand_stat: i === 21 ? 100010004 : 100010000,
    _os_sr_cand_ta_value: ids.os_sr_ta, createdon: "2026-01-01T00:00:00Z"
  }));
  const calls = [], histories = [], schedules = [], receipts = new Map(), continuations = new Map();
  const eligibility = new Map();
  let version = 1;
  let scenario = "success";
  const copy = value => JSON.parse(JSON.stringify(value));
  const makeId = () => crypto.randomUUID();
  const now = () => new Date().toISOString();
  const error = () => new Response(JSON.stringify({ error: {
    code: "0x80040265", message: "DATAVERSE_OPERATION_REJECTED"
  } }), { status: 400, headers: { "Content-Type": "application/json" } });
  const scenarioError = status => new Response(JSON.stringify({ error: {
    code: "0x80040265", message: "DATAVERSE_OPERATION_REJECTED"
  } }), { status, headers: { "Content-Type": "application/json" } });
  const json = body => new Response(JSON.stringify(body), { headers: { "Content-Type": "application/json" } });
  const context = {
    getClientUrl: () => identity, organizationSettings: { organizationId: org }, userSettings: { userId: actor }
  };
  window.GetGlobalContext = () => context;
  const find = (name, id) => {
    const data = name === "os_sr_cand" ? candidates : name === "os_sr_intv" ? schedules : refs[name];
    return data && data.find(row => row[metadata[name][0]].toLowerCase() === String(id).toLowerCase());
  };
  window.Xrm = {
    Utility: {
      getGlobalContext: () => context,
      getEntityMetadata: async name => {
        if (!metadata[name]) throw new Error("UNSUPPORTED_METADATA");
        const [PrimaryIdAttribute, PrimaryNameAttribute, EntitySetName] = metadata[name];
        return { PrimaryIdAttribute, PrimaryNameAttribute, EntitySetName };
      }
    },
    Navigation: { openAlertDialog: async () => ({}) },
    WebApi: {
      retrieveRecord: async (name, id) => {
        const row = metadata[name] && find(name, id);
        if (!row) throw new Error("NOT_FOUND");
        return copy(row);
      },
      retrieveMultipleRecords: async (name, query = "") => {
        if (refs[name]) return { entities: copy(refs[name]) };
        const data = { os_sr_call: calls, os_sr_csh: histories, os_sr_intv: schedules }[name];
        if (!data || typeof query !== "string" || !query.startsWith("?")) throw new Error("UNSUPPORTED_READ");
        const filter = new URLSearchParams(query.slice(1)).get("$filter") || "";
        const field = { os_sr_call: "_os_sr_call_cand_value", os_sr_csh: "_os_sr_csh_cand_value",
          os_sr_intv: "_os_sr_intv_cand_value" }[name];
        const candidateId = filter.match(new RegExp(`${field} eq ([0-9a-f-]{36})`, "i"))?.[1];
        if (!candidateId) throw new Error("CANDIDATE_FILTER_REQUIRED");
        const recordId = filter.match(new RegExp(`${metadata[name][0]} eq ([0-9a-f-]{36})`, "i"))?.[1];
        return { entities: copy(data.filter(row => row[field] === candidateId &&
          (!recordId || row[metadata[name][0]] === recordId))) };
      }
    }
  };
  function transition(candidate, next, action, correlation, reason = "") {
    const id = makeId();
    histories.push({ os_sr_cshid: id, _os_sr_csh_cand_value: candidate.os_sr_candid,
      os_sr_csh_prevstat: candidate.os_sr_cand_stat, os_sr_csh_newstat: next,
      os_sr_csh_cact: action, os_sr_csh_chg: now(), os_sr_csh_rsn: reason,
      os_sr_csh_corid: correlation });
    candidate.os_sr_cand_stat = next;
    return id;
  }
  function profileValid(p) {
    let cvValid = !p.CandidateCvUrl;
    if (p.CandidateCvUrl) {
      try {
        const url = new URL(p.CandidateCvUrl);
        cvValid = url.protocol === "https:" && !url.username && !url.password &&
          /^[a-z0-9.-]+\.invalid$/i.test(url.hostname);
      } catch { cvValid = false; }
    }
    return (!("CandidateName" in p) || typeof p.CandidateName === "string" && /^synthetic\b/i.test(p.CandidateName.trim())) &&
      (!("CandidateEmail" in p) || typeof p.CandidateEmail === "string" && /^[^@\s]+@[^@\s]+\.invalid$/i.test(p.CandidateEmail)) && cvValid;
  }
  function applyProfile(row, p) {
    const fields = { CandidateName: "os_sr_cand_nm", CandidateEmail: "os_sr_cand_eml",
      CandidatePhone: "os_sr_cand_phn", CandidateCvUrl: "os_sr_cand_cvurl",
      PositionId: "_os_sr_cand_pos_value", CandidateSourceId: "_os_sr_cand_csrc_value",
      AssignedTaId: "_os_sr_cand_ta_value" };
    const mask = p.ProfileFieldMask ? p.ProfileFieldMask.split(",") : Object.keys(fields);
    for (const key of mask) if (fields[key]) row[fields[key]] = p[key] || null;
  }
  function scheduleState(candidateId) {
    const rows = schedules.filter(s => s._os_sr_intv_cand_value === candidateId && s.os_sr_intv_rnd === 100000000);
    if (rows.some(s => s.os_sr_intv_stat != null &&
        ![100000000, 100000001, 100000002, 100000003].includes(s.os_sr_intv_stat))) return null;
    const active = rows.filter(s => s.os_sr_intv_stat == null || s.os_sr_intv_stat === 100000001);
    const proposed = rows.filter(s => s.os_sr_intv_stat === 100000000);
    return active.length > 1 || proposed.length > 1 ? null : { active: active[0], proposed: proposed[0] };
  }
  function scheduleInputsValid(p, manual) {
    const start = Date.parse(p.StartAt), end = Date.parse(p.EndAt);
    if (!find("os_sr_ta", p.InterviewerId) || !find("os_sr_loc", p.LocationId) ||
        typeof p.StartAt !== "string" || typeof p.EndAt !== "string" ||
        !/Z$/.test(p.StartAt) || !/Z$/.test(p.EndAt) ||
        !Number.isFinite(start) || !Number.isFinite(end) || start <= Date.now() || end <= start ||
        (p.Notes != null && (typeof p.Notes !== "string" || (manual ? p.Notes : p.Notes.trim()).length > 1000))) return false;
    const offset = manual ? 7 * 3600000 : 0;
    return new Date(start + offset).toISOString().slice(0, 10) === new Date(end + offset).toISOString().slice(0, 10);
  }
  function scheduleInputs(p, manual = false) {
    return { _os_sr_intv_ta_value: p.InterviewerId, _os_sr_intv_loc_value: p.LocationId,
      os_sr_intv_strt: p.StartAt, os_sr_intv_end: p.EndAt,
      os_sr_intv_nts: manual ? p.Notes || "" : (p.Notes || "").trim() };
  }
  function actionInputsValid(p) {
    const common = ["ActionType", "CandidateId", "ExpectedStatus", "CorrelationId"];
    const extras = {
      RequestReschedule: ["Reason", "InterviewerId", "LocationId", "StartAt", "EndAt", "Notes"],
      CancelRound1: ["Reason"], RecordPass: ["ResultNotes"], RecordFail: ["ResultNotes"]
    };
    if (!extras[p.ActionType]) return true;
    if (Object.keys(p).some(key => !common.includes(key) && !extras[p.ActionType].includes(key))) return false;
    if (["RequestReschedule", "CancelRound1"].includes(p.ActionType) &&
        (typeof p.Reason !== "string" || !p.Reason.trim() || p.Reason.trim().length > 1000)) return false;
    return p.ResultNotes == null || typeof p.ResultNotes === "string" && p.ResultNotes.trim().length <= 1000;
  }
  function action(p) {
    if (!p || typeof p.ActionType !== "string" || !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(p.CorrelationId || "") ||
        /^0{8}-0{4}-0{4}-0{4}-0{12}$/.test(p.CorrelationId) || !actionInputsValid(p)) return error();
    const payload = JSON.stringify(p);
    if (receipts.has(p.CorrelationId)) {
      const previous = receipts.get(p.CorrelationId);
      return previous.payload === payload ? json({ ...previous.result, ResultCode: "DuplicateReplay" }) : error();
    }
    const row = candidates.find(c => c.os_sr_candid === p.CandidateId);
    if (p.ActionType === "GetRound1SchedulingCapabilities") return json({
      ResultCode: "AvailabilityRead", ScopedData: JSON.stringify({ schemaVersion: 1, providerOperational: false,
        availabilityRequestEnabled: false, manualSchedulingOperational: true })
    });
    let result = { ResultCode: "Applied" };
    if (p.ActionType === "CreateCandidate") {
      if (!p.CandidateName || !p.CandidateEmail || !profileValid(p) ||
          (p.PositionId && p.PositionId !== ids.os_sr_pos) ||
          (p.CandidateSourceId && p.CandidateSourceId !== ids.os_sr_csrc) ||
          (p.AssignedTaId && p.AssignedTaId !== ids.os_sr_ta)) return error();
      const id = makeId(), number = `CAND-SYNTHETIC-${String(candidates.length + 1).padStart(2, "0")}`;
      const candidate = { os_sr_candid: id, os_sr_cand_cnum: number, os_sr_cand_stat: 100010000, createdon: now() };
      applyProfile(candidate, p); candidates.unshift(candidate);
      result.CreatedCandidateId = id; result.CandidateNumber = number;
    } else {
      if (!row || row.os_sr_cand_stat !== p.ExpectedStatus) return error();
      if (p.ActionType === "UpdateCandidate") {
        if (!profileValid(p) || (p.PositionId && p.PositionId !== ids.os_sr_pos) ||
            (p.CandidateSourceId && p.CandidateSourceId !== ids.os_sr_csrc) ||
            (p.AssignedTaId && p.AssignedTaId !== ids.os_sr_ta)) return error();
        applyProfile(row, p);
      } else if (p.ActionType === "RecordCall" && row.os_sr_cand_stat === 100010000 &&
          [100010000, 100010001, 100010002].includes(p.CallOutcome)) {
        const id = makeId();
        calls.push({ os_sr_callid: id, _os_sr_call_cand_value: row.os_sr_candid,
          os_sr_call_corid: p.CorrelationId, os_sr_call_out: p.CallOutcome,
          os_sr_call_ctat: p.ContactedAt, os_sr_call_nts: p.Notes || "" });
        if (p.CallOutcome === 100010000) transition(row, 100010001, p.ActionType, p.CorrelationId);
        result.CallLogId = id;
      } else if (p.ActionType === "ProceedToScheduling" && row.os_sr_cand_stat === 100010001) {
        transition(row, 100010002, p.ActionType, p.CorrelationId);
      } else if (p.ActionType === "RecordManualRound1Schedule" && row.os_sr_cand_stat === 100010002 &&
          scheduleInputsValid(p, true)) {
        const state = scheduleState(row.os_sr_candid);
        if (!state || state.active || (state.proposed && state.proposed.os_sr_intv_res != null &&
            state.proposed.os_sr_intv_res !== 100000000)) return error();
        if (state.proposed) Object.assign(state.proposed, scheduleInputs(p, true), { os_sr_intv_stat: 100000001 });
        else schedules.push({ os_sr_intvid: makeId(), _os_sr_intv_cand_value: row.os_sr_candid,
          ...scheduleInputs(p, true), os_sr_intv_rnd: 100000000, os_sr_intv_stat: 100000001,
          os_sr_intv_res: 100000000, createdon: now() });
        result.StatusHistoryId = transition(row, 100010003, p.ActionType, p.CorrelationId);
      } else if (["RecordPass", "RecordFail", "RequestReschedule", "CancelRound1"].includes(p.ActionType) &&
          row.os_sr_cand_stat === 100010003) {
        const state = scheduleState(row.os_sr_candid);
        if (!state || !state.active || state.proposed ||
            (state.active.os_sr_intv_res != null && state.active.os_sr_intv_res !== 100000000)) return error();
        if (p.ActionType === "RequestReschedule" && !scheduleInputsValid(p, false)) return error();
        if (p.ActionType === "RecordPass" || p.ActionType === "RecordFail") {
          state.active.os_sr_intv_res = p.ActionType === "RecordPass" ? 100000001 : 100000002;
          state.active.os_sr_intv_rnts = (p.ResultNotes || "").trim();
          state.active.os_sr_intv_recat = now();
          result.StatusHistoryId = transition(row, p.ActionType === "RecordPass" ? 100010004 : 100010005,
            p.ActionType, p.CorrelationId);
        } else {
          const reason = p.Reason.trim();
          Object.assign(state.active, { os_sr_intv_stat: p.ActionType === "CancelRound1" ? 100000002 : 100000003,
            os_sr_intv_rsn: reason, os_sr_intv_chg: now() });
          if (p.ActionType === "RequestReschedule") schedules.push({
            os_sr_intvid: makeId(), _os_sr_intv_cand_value: row.os_sr_candid, ...scheduleInputs(p),
            os_sr_intv_rnd: 100000000, os_sr_intv_stat: 100000000, os_sr_intv_res: 100000000,
            createdon: now()
          });
          result.StatusHistoryId = transition(row, 100010000, p.ActionType, p.CorrelationId, reason);
        }
      } else return error();
      result.CurrentStatus = row.os_sr_cand_stat;
    }
    receipts.set(p.CorrelationId, { payload, result: copy(result) });
    version++;
    return json(result);
  }
  const workspaceInputsValid = input => {
    if (!input || !["online", "offline"].includes(input.mode) ||
        !["mixed", "free", "ta-busy", "room-busy", "unknown"].includes(input.scenario) ||
        ![30, 45, 60].includes(input.duration) ||
        !find("os_sr_ta", input.taId) ||
        (input.mode === "offline" && !find("os_sr_loc", input.roomId)) ||
        typeof input.date !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(input.date)) return false;
    const parsed = new Date(`${input.date}T00:00:00+07:00`);
    return Number.isFinite(parsed.getTime()) &&
      new Date(parsed.getTime() + 7 * 3600000).toISOString().slice(0, 10) === input.date;
  };
  const lockKeys = ["offline-preview-uncertain-candidates", "offline-preview-core-uncertain-candidates"];
  const createLockKey = "offline-preview-uncertain-create";
  let storageUnsafe = false;
  try {
    const stored = sessionStorage.getItem(lockKeys[0]) || "[]";
    if (!Array.isArray(JSON.parse(stored))) throw new Error("INVALID_LOCK_STORAGE");
    sessionStorage.setItem(lockKeys[0], stored);
  } catch { storageUnsafe = true; }
  function candidateBlocked(candidateId) {
    if (storageUnsafe) return true;
    try { return sessionStorage.getItem(createLockKey) === "unidentified" || lockKeys.some(key => {
      const locks = JSON.parse(sessionStorage.getItem(key) || "[]");
      if (!Array.isArray(locks)) throw new Error("INVALID_LOCK_STORAGE");
      return locks.includes(candidateId);
    }); }
    catch { return true; }
  }
  function createBlocked() {
    if (storageUnsafe) return true;
    try { return sessionStorage.getItem(createLockKey) !== null; }
    catch { return true; }
  }
  function lockCreate(unidentified = false) {
    try { sessionStorage.setItem(createLockKey, unidentified ? "unidentified" : "pending"); }
    catch { storageUnsafe = true; }
  }
  function lockCandidate(candidateId) {
    if (!candidateId) return;
    try {
      const locks = new Set(JSON.parse(sessionStorage.getItem(lockKeys[0]) || "[]"));
      locks.add(candidateId);
      sessionStorage.setItem(lockKeys[0], JSON.stringify([...locks]));
    } catch { storageUnsafe = true; }
  }
  function workspaceStatus(input, index, candidateId) {
    const count = input.duration / 15;
    if (index < 0 || !Number.isInteger(index) || index + count > 32) return "unknown";
    const interval = n => {
      if (input.scenario === "unknown") return "unknown";
      if (input.scenario === "ta-busy" || input.scenario === "room-busy" && input.mode === "offline") return "busy";
      if (input.scenario !== "mixed") return "free";
      if (n >= 4 && n < 8 || n >= 20 && n < 24 || input.mode === "offline" && n >= 26 && n < 28) return "busy";
      return n >= 12 && n < 16 ? "unknown" : "free";
    };
    const values = Array.from({ length: count }, (_, n) => interval(index + n));
    const start = new Date(`${input.date}T00:00:00+07:00`).getTime() + (540 + index * 15) * 60000;
    const end = start + input.duration * 60000;
    if (schedules.some(row => row._os_sr_intv_cand_value !== candidateId &&
        (row.os_sr_intv_stat == null || [100000000, 100000001].includes(row.os_sr_intv_stat)) &&
        (row._os_sr_intv_ta_value === input.taId ||
          input.mode === "offline" && row._os_sr_intv_loc_value === input.roomId) &&
        Date.parse(row.os_sr_intv_strt) < end && Date.parse(row.os_sr_intv_end) > start)) return "busy";
    return values.includes("busy") ? "busy" : values.includes("unknown") ? "unknown" : "free";
  }
  function workspaceSnapshot(candidateId) {
    const candidate = find("os_sr_cand", candidateId);
    if (!candidate) throw new Error("CANDIDATE_NOT_FOUND");
    const state = scheduleState(candidateId);
    return copy({ candidate, version, schedules: schedules.filter(s => s._os_sr_intv_cand_value === candidateId),
      histories: histories.filter(h => h._os_sr_csh_cand_value === candidateId),
      receipts: Array.from(receipts, ([correlation, value]) => ({ correlation, result: value.result }))
        .filter(receipt => receipt.result.candidateId === candidateId),
      coreUncertain: candidateBlocked(candidateId),
      activeScheduleId: state?.active?.os_sr_intvid || null, validScheduleState: Boolean(state && !state.proposed),
      tas: refs.os_sr_ta.filter(r => r.statecode === 0), rooms: refs.os_sr_loc.filter(r => r.statecode === 0) });
  }
  window.previewFixture = Object.freeze({
    snapshot: workspaceSnapshot,
    markUncertain: lockCandidate,
    availability(candidateId, input) {
      const snapshot = workspaceSnapshot(candidateId);
      if (!workspaceInputsValid(input)) throw new Error("INVALID_INPUT");
      const request = copy(input);
      const slots = Array.from({ length: 32 }, (_, index) => {
        const status = workspaceStatus(request, index, candidateId);
        const start = new Date(`${request.date}T00:00:00+07:00`).getTime() + (540 + index * 15) * 60000;
        if (start <= Date.now()) return { index, status: "unknown" };
        if (status !== "free") return { index, status };
        const token = makeId();
        eligibility.set(token, { candidateId, version: snapshot.version, request, index,
          activeScheduleId: snapshot.activeScheduleId });
        return { index, status, token };
      });
      return { version: snapshot.version, slots };
    },
    book(candidateId, token, correlation, expectedScheduleId, reason = "") {
      if (candidateBlocked(candidateId)) throw new Error("STALE_OR_INVALID_ELIGIBILITY");
      const payload = JSON.stringify({ candidateId, token, correlation, expectedScheduleId, reason });
      if (receipts.has(correlation)) {
        const prior = receipts.get(correlation);
        if (prior.payload !== payload) throw new Error("RECEIPT_CONFLICT");
        return copy({ ...prior.result, duplicate: true });
      }
      if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(correlation || "") ||
          /^0{8}-0{4}-0{4}-0{4}-0{12}$/.test(correlation)) throw new Error("INVALID_CORRELATION");
      const evidence = eligibility.get(token), candidate = find("os_sr_cand", candidateId);
      const state = candidate && scheduleState(candidateId);
      if (!evidence || evidence.candidateId !== candidateId || evidence.version !== version ||
          !candidate || !state || state.proposed ||
          evidence.activeScheduleId !== (state.active?.os_sr_intvid || null) ||
          expectedScheduleId !== (state.active?.os_sr_intvid || null) ||
          !workspaceInputsValid(evidence.request) || workspaceStatus(evidence.request, evidence.index, candidateId) !== "free")
        throw new Error("STALE_OR_INVALID_ELIGIBILITY");
      const reschedule = Boolean(state.active);
      if (reschedule ? candidate.os_sr_cand_stat !== 100010003 ||
          state.active.os_sr_intv_res != null && state.active.os_sr_intv_res !== 100000000 ||
          typeof reason !== "string" || !reason.trim() || reason.trim().length > 1000 :
          candidate.os_sr_cand_stat !== 100010002) throw new Error("INVALID_STATE");
      const { request, index } = evidence;
      const start = new Date(`${request.date}T00:00:00+07:00`).getTime() + (540 + index * 15) * 60000;
      if (start <= Date.now()) throw new Error("STALE_OR_INVALID_ELIGIBILITY");
      if (scenario === "timeout") {
        lockCandidate(candidateId);
        throw new Error("PREVIEW_OUTCOME_UNCERTAIN");
      }
      if (scenario !== "success" && scenario !== "lost-response") throw new Error("PREVIEW_REJECTED");
      const timestamp = now(), id = makeId();
      const schedule = { os_sr_intvid: id, _os_sr_intv_cand_value: candidateId,
        _os_sr_intv_ta_value: request.taId, _os_sr_intv_loc_value: request.mode === "offline" ? request.roomId : null,
        os_sr_intv_strt: new Date(start).toISOString(), os_sr_intv_end: new Date(start + request.duration * 60000).toISOString(),
        os_sr_intv_nts: `SIMULATED ${request.mode} booking; no calendar event`,
        os_sr_intv_rnd: 100000000, os_sr_intv_stat: reschedule ? 100000000 : 100000001,
        os_sr_intv_res: 100000000, createdon: timestamp };
      if (reschedule) Object.assign(state.active, { os_sr_intv_stat: 100000003,
        os_sr_intv_rsn: reason.trim(), os_sr_intv_chg: timestamp });
      schedules.push(schedule);
      const historyId = transition(candidate, reschedule ? 100010000 : 100010003,
        reschedule ? "PreviewReschedule" : "PreviewBooking", correlation, reschedule ? reason.trim() : "");
      const result = { candidateId, scheduleId: id, historyId, status: candidate.os_sr_cand_stat,
        operation: reschedule ? "reschedule" : "booking", version: ++version };
      receipts.set(correlation, { payload, result: copy(result) });
      if (scenario === "lost-response") {
        lockCandidate(candidateId);
        throw new Error("PREVIEW_OUTCOME_UNCERTAIN");
      }
      return copy(result);
    }
  });
  const workspaceStyle = document.createElement("link");
  workspaceStyle.rel = "stylesheet"; workspaceStyle.href = "/workspace.css";
  document.head.appendChild(workspaceStyle);
  const workspaceScript = document.createElement("script");
  workspaceScript.src = "/workspace.js"; workspaceScript.defer = true;
  document.head.appendChild(workspaceScript);
  function list(url) {
    const filter = url.searchParams.get("$filter") || "";
    const term = filter.match(/contains\(os_sr_cand_cnum,'((?:[^']|'')*)'\)/)?.[1]?.replace(/''/g, "'").toLowerCase() || "";
    let rows = candidates.filter(row => !term || [row.os_sr_cand_cnum, row.os_sr_cand_nm, row.os_sr_cand_eml]
      .some(value => String(value || "").toLowerCase().includes(term)));
    if (filter.includes("os_sr_cand_stat ne 100010004")) rows = rows.filter(row => ![100010004, 100010005].includes(row.os_sr_cand_stat));
    const status = filter.match(/os_sr_cand_stat eq (\d+)/);
    if (status) rows = rows.filter(row => row.os_sr_cand_stat === Number(status[1]));
    const token = url.searchParams.get("$skiptoken");
    const next = token ? continuations.get(token) : null;
    if (token && (!next || next.filter !== filter)) return error();
    const offset = next?.offset || 0;
    const response = { value: copy(rows.slice(offset, offset + 10)), "@odata.count": rows.length };
    if (offset + 10 < rows.length) {
      const key = makeId(); continuations.set(key, { filter, offset: offset + 10 });
      const link = new URL(url); link.searchParams.set("$skiptoken", key);
      response["@odata.nextLink"] = link.toString();
    }
    return json(response);
  }
  // No network fallback: unsupported requests are rejected locally.
  window.fetch = async (input, options = {}) => {
    const url = new URL(typeof input === "string" ? input : input.url, location.href);
    const method = (options.method || "GET").toUpperCase();
    if (url.origin === identity && url.pathname === "/api/data/v9.2/os_sr_cands" && method === "GET") return list(url);
    if (url.origin === location.origin && url.pathname === "/api/data/v9.2/os_sr_cact" && method === "POST") {
      let payload;
      try { payload = JSON.parse(options.body); } catch { return error(); }
      const controlled = ["CreateCandidate", "UpdateCandidate", "RecordCall", "ProceedToScheduling",
        "RecordManualRound1Schedule", "RequestReschedule", "CancelRound1", "RecordPass", "RecordFail"]
        .includes(payload?.ActionType);
      if (payload?.ActionType === "CreateCandidate" && createBlocked()) return error();
      if (controlled && payload.CandidateId && candidateBlocked(payload.CandidateId)) return error();
      if (controlled && payload.CandidateId) document.dispatchEvent(
        new CustomEvent("preview-core-dispatch", { detail: { id: payload.CandidateId } }));
      if (controlled && scenario !== "success") {
        if (scenario === "timeout") {
          if (payload.ActionType === "CreateCandidate") lockCreate();
          else lockCandidate(payload.CandidateId);
          throw new TypeError("OFFLINE_PREVIEW_TIMEOUT");
        }
        if (scenario === "lost-response") {
          let response;
          try { response = action(payload); }
          catch (error) {
            if (payload.ActionType === "CreateCandidate") lockCreate(true);
            else lockCandidate(payload.CandidateId);
            throw error;
          }
          if (!response.ok) return response;
          if (payload.ActionType === "CreateCandidate") {
            lockCreate(true);
            try {
              const result = await response.clone().json();
              if (!result.CreatedCandidateId) throw new Error("CREATE_ID_UNAVAILABLE");
              lockCandidate(result.CreatedCandidateId);
              if (!storageUnsafe) lockCreate();
            } catch { lockCreate(true); }
          } else lockCandidate(payload.CandidateId);
          throw new TypeError("OFFLINE_PREVIEW_RESPONSE_LOST");
        }
        return scenarioError(scenario === "denied" ? 403 :
          ["busy", "unavailable", "unknown"].includes(scenario) ? 503 : 400);
      }
      try { return action(payload); } catch { return error(); }
    }
    return error();
  };
  window.open = () => null;
  document.addEventListener("DOMContentLoaded", () => {
    const panel = document.createElement("section");
    panel.setAttribute("aria-label", "Offline fixture scenario controls");
    const label = document.createElement("label");
    label.textContent = "OFFLINE SYNTHETIC action scenario (Candidate Core and preview booking): ";
    const select = document.createElement("select");
    select.id = "preview-action-scenario";
    for (const value of ["success", "validation", "conflict", "denied", "busy", "stale",
      "unavailable", "unknown", "timeout", "lost-response"]) {
      const option = document.createElement("option"); option.value = value; option.textContent = value;
      select.appendChild(option);
    }
    select.addEventListener("change", () => { scenario = select.value; });
    label.appendChild(select);
    const reset = document.createElement("button");
    reset.type = "button"; reset.id = "preview-reset"; reset.textContent = "Reset synthetic fixture";
    reset.addEventListener("click", () => location.reload());
    panel.append(label, reset);
    document.querySelector("main")?.prepend(panel);
  });
  document.addEventListener("click", event => {
    const link = event.target.closest("a[href]");
    if (link) {
      try {
        if (link.target === "_blank" || new URL(link.href, location.href).origin !== location.origin) event.preventDefault();
      }
      catch { event.preventDefault(); }
    }
  }, true);
  document.addEventListener("submit", event => {
    const form = event.target;
    if (form.id !== "candidate-form" && form.id !== "edit-candidate-form") return;
    const prefix = form.id === "candidate-form" ? "candidate" : "edit-candidate";
    const name = document.getElementById(`${prefix}-name`).value.trim();
    const email = document.getElementById(`${prefix}-email`).value.trim();
    const cv = document.getElementById(`${prefix}-cv-url`).value.trim();
    if (!profileValid({ CandidateName: name, CandidateEmail: email, CandidateCvUrl: cv })) {
      event.preventDefault(); event.stopImmediatePropagation();
      window.alert("OFFLINE PREVIEW: use a name beginning Synthetic, an .invalid email, and an empty or .invalid CV URL.");
    }
  }, true);
})();
