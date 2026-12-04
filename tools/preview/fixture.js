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
  const candidates = Array.from({ length: 23 }, (_, i) => ({
    os_sr_candid: `${String(i + 1).padStart(8, "0")}-aaaa-4aaa-8aaa-aaaaaaaaaaaa`,
    os_sr_cand_cnum: `CAND-SYNTHETIC-${String(i + 1).padStart(2, "0")}`,
    os_sr_cand_nm: `Synthetic Candidate ${i + 1}`,
    os_sr_cand_eml: `candidate${i + 1}@example.invalid`,
    os_sr_cand_stat: i === 21 ? 100010004 : 100010000,
    _os_sr_cand_ta_value: ids.os_sr_ta, createdon: "2026-01-01T00:00:00Z"
  }));
  const calls = [], histories = [], schedules = [], receipts = new Map(), continuations = new Map();
  const copy = value => JSON.parse(JSON.stringify(value));
  const makeId = () => crypto.randomUUID();
  const now = () => new Date().toISOString();
  const error = () => new Response(JSON.stringify({ error: {
    code: "0x80040265", message: "DATAVERSE_OPERATION_REJECTED"
  } }), { status: 400, headers: { "Content-Type": "application/json" } });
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
  function action(p) {
    if (!p || typeof p.ActionType !== "string" || !/^[0-9a-f-]{36}$/i.test(p.CorrelationId || "")) return error();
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
          p.InterviewerId === ids.os_sr_ta && p.LocationId === ids.os_sr_loc &&
          Number.isFinite(Date.parse(p.StartAt)) && Date.parse(p.StartAt) > Date.now() &&
          Date.parse(p.EndAt) > Date.parse(p.StartAt) &&
          !schedules.some(s => s._os_sr_intv_cand_value === row.os_sr_candid && s.os_sr_intv_stat === 100000001)) {
        schedules.push({ os_sr_intvid: makeId(), _os_sr_intv_cand_value: row.os_sr_candid,
          _os_sr_intv_ta_value: p.InterviewerId, _os_sr_intv_loc_value: p.LocationId,
          os_sr_intv_rnd: 100000000, os_sr_intv_stat: 100000001, os_sr_intv_res: 100000000,
          os_sr_intv_strt: p.StartAt, os_sr_intv_end: p.EndAt, os_sr_intv_nts: p.Notes || "",
          os_sr_intv_chg: now(), createdon: now() });
        result.StatusHistoryId = transition(row, 100010003, p.ActionType, p.CorrelationId);
      } else if (["RecordPass", "RecordFail"].includes(p.ActionType) && row.os_sr_cand_stat === 100010003) {
        const schedule = schedules.find(s => s._os_sr_intv_cand_value === row.os_sr_candid && s.os_sr_intv_stat === 100000001 && s.os_sr_intv_res === 100000000);
        if (!schedule) return error();
        schedule.os_sr_intv_res = p.ActionType === "RecordPass" ? 100000001 : 100000002;
        schedule.os_sr_intv_rnts = p.ResultNotes || ""; schedule.os_sr_intv_recat = now();
        transition(row, p.ActionType === "RecordPass" ? 100010004 : 100010005, p.ActionType, p.CorrelationId);
      } else return error();
      result.CurrentStatus = row.os_sr_cand_stat;
    }
    receipts.set(p.CorrelationId, { payload, result: copy(result) });
    return json(result);
  }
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
      try { return action(JSON.parse(options.body)); } catch { return error(); }
    }
    return error();
  };
  window.open = () => null;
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
