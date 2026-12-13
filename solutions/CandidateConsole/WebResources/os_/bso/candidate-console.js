(() => {
  "use strict";

  const STATUS_LABELS = {
    100010000: "Need Call Candidate",
    100010001: "Candidate Answered",
    100010002: "Waiting Manual Scheduling",
    100010003: "Round 1 Scheduled",
    100010004: "Offer Extended",
    100010005: "Candidate Failed"
  };
  const OUTCOME_LABELS = {
    100010000: "Answered",
    100010001: "No Answer",
    100010002: "Call Back Requested"
  };
  const STATUS = {
    needCall: 100010000,
    answered: 100010001,
    waitingManualScheduling: 100010002,
    round1Scheduled: 100010003,
    offerExtended: 100010004,
    candidateFailed: 100010005
  };
  const CANDIDATE_PAGE_SIZE = 10;
  const AVAILABILITY_POLL_INTERVAL_MS = 2000;
  const AVAILABILITY_POLL_ATTEMPTS = 60;
  // Mirrors the Candidate Core RecordCall transition; the server remains authoritative.
  function canRecordCall(status) {
    return status === STATUS.needCall;
  }
  const INTERVIEW_RESULT_LABELS = {
    100000000: "Pending",
    100000001: "Pass",
    100000002: "Fail"
  };
  const INTERVIEW_RESULT = {
    pending: 100000000,
    pass: 100000001,
    fail: 100000002
  };
  const SCHEDULE_STATUS_LABELS = {
    100000000: "PROPOSED",
    100000001: "ACTIVE / SCHEDULED",
    100000002: "CANCELLED",
    100000003: "SUPERSEDED"
  };
  const SCHEDULE_STATUS = {
    proposed: 100000000,
    scheduled: 100000001,
    cancelled: 100000002,
    superseded: 100000003
  };
  const OUTCOME = {
    answered: 100010000,
    noAnswer: 100010001,
    callBackRequested: 100010002
  };
  const TABLES = {
    candidate: {
      logicalName: "os_sr_cand",
      entitySetName: "os_sr_cands",
      id: "",
      correlation: "os_sr_cand_corid",
      number: "os_sr_cand_cnum",
      name: "os_sr_cand_nm",
      email: "os_sr_cand_eml",
      phone: "os_sr_cand_phn",
      cvUrl: "os_sr_cand_cvurl",
      status: "os_sr_cand_stat",
      position: "_os_sr_cand_pos_value",
      positionNavigation: "os_sr_cand_pos",
      source: "_os_sr_cand_csrc_value",
      sourceNavigation: "os_sr_cand_csrc",
      assignedTa: "_os_sr_cand_ta_value",
      assignedTaNavigation: "os_sr_cand_ta"
    },
    call: {
      logicalName: "os_sr_call",
      entitySetName: "os_sr_calls",
      id: "",
      candidate: "_os_sr_call_cand_value",
      candidateNavigation: "os_sr_call_cand",
      correlation: "os_sr_call_corid",
      outcome: "os_sr_call_out",
      contactedAt: "os_sr_call_ctat",
      contactedByNavigation: "os_sr_call_ctby",
      notes: "os_sr_call_nts",
      reference: "os_sr_call_ref"
    },
    history: {
      logicalName: "os_sr_csh",
      entitySetName: "os_sr_cshs",
      id: "",
      candidate: "_os_sr_csh_cand_value",
      candidateNavigation: "os_sr_csh_cand",
      actorNavigation: "os_sr_csh_actr",
      correlation: "os_sr_csh_corid",
      previous: "os_sr_csh_prevstat",
      current: "os_sr_csh_newstat",
      action: "os_sr_csh_cact",
      changedAt: "os_sr_csh_chg",
      reason: "os_sr_csh_rsn"
    },
    interview: {
      logicalName: "os_sr_intv",
      entitySetName: "os_sr_intvs",
      id: "",
      candidate: "_os_sr_intv_cand_value",
      candidateNavigation: "os_sr_intv_cand",
      ta: "_os_sr_intv_ta_value",
      taNavigation: "os_sr_intv_ta",
      location: "_os_sr_intv_loc_value",
      locationNavigation: "os_sr_intv_loc",
      round: "os_sr_intv_rnd",
      round1: 100000000,
      start: "os_sr_intv_strt",
      end: "os_sr_intv_end",
      notes: "os_sr_intv_nts",
      result: "os_sr_intv_res",
      resultRecordedAt: "os_sr_intv_recat",
      resultNotes: "os_sr_intv_rnts",
      status: "os_sr_intv_stat",
      reason: "os_sr_intv_rsn",
      changedAt: "os_sr_intv_chg"
    }
  };

  let selectedCandidate = null;
  let candidateDetailTargetId = null;
  let detailDraftChanged = false;
  let callDraftCandidateId = null;
  let activityGeneration = 0;
  let activitySection = null;
  let selectedSchedule = null;
  let proposedSchedule = null;
  let scheduleRows = [];
  let scheduleMode = "new";
  let normalScheduleOwner = null;
  const scheduleRetryBlockedCandidates = new Set();
  const resultRetryBlockedCandidates = new Set();
  const callRetryBlockedCandidates = new Set();
  let candidateCreateRetryBlocked = false;
  const callSchedulingCorrelations = new Map();
  let currentRows = [];
  let candidatePageRequests = [null];
  let candidatePageNumber = 1;
  let candidateTotalCount = null;
  let candidateHasNextPage = false;
  let candidateListRequestId = 0;
  let candidateListInitialized = false;
  let candidatePageNavigationRequestId = null;
  let candidateSearchTimer = null;
  let busy = false;
  let syntheticQueryBlocked = false;
  let isolationExpiryTimer;
  let isolationVerificationPromise;
  let referenceMode = "NORMAL";
  let referenceGeneration = 0;
  const ROUND1_AVAILABILITY_STATE = Object.freeze({
    idle: "Idle", waitingForInputs: "WaitingForInputs", pending: "Pending", available: "Available",
    busy: "Busy", unknown: "Unknown", failed: "Failed", providerUnavailable: "ProviderUnavailable"
  });
  const ROUND1_AVAILABILITY_DEBOUNCE_MS = 300;
  const round1Availability = {
    generation: 0, capabilityGeneration: 0, providerOperational: false,
    availabilityRequestEnabled: false, manualSchedulingOperational: false,
    checking: false, evidence: null, expiryTimer: null, debounceTimer: null, correlationId: null,
    state: ROUND1_AVAILABILITY_STATE.idle
  };
  const referenceRequests = new WeakMap();
  let referencesReady = false;
  let workspaceReady = false;
  let environmentPolicy = Object.freeze({ allowed: false, reason: "CONFIGURATION_MISSING" });
  const CORE_API_ACTIONS = new Set([
    "CreateCandidate", "UpdateCandidate", "RecordCall", "ProceedToScheduling",
    "MarkRound1Scheduled", "RecordManualRound1Schedule", "RecordPass", "RecordFail", "RequestReschedule", "CancelRound1",
    "GetRound1SchedulingCapabilities", "GetRound1Availability"
  ]);
  const SINGLE_USER_DEV_READ_ACTIONS = Object.freeze({
    os_sr_cand: "ReadScopedCandidates",
    os_sr_pos: "ReadScopedPositions",
    os_sr_csrc: "ReadScopedSources",
    os_sr_ta: "ReadScopedTas",
    os_sr_loc: "ReadScopedLocations",
    os_sr_call: "ReadScopedCalls",
    os_sr_csh: "ReadScopedHistory",
    os_sr_intv: "ReadScopedSchedules"
  });
  const SINGLE_USER_DEV_REFERENCE_SCOPE_KEYS = Object.freeze({
    os_sr_pos: "positionId",
    os_sr_csrc: "sourceId",
    os_sr_ta: "taId",
    os_sr_loc: "locationId"
  });
  const REFERENCE_OPTION_LABELS = Object.freeze({
    os_sr_pos: "Position",
    os_sr_csrc: "Candidate Source",
    os_sr_ta: "TA",
    os_sr_loc: "Location"
  });
  const SINGLE_USER_DEV_CHOICE_ATTRIBUTES = new Set([
    "statecode", "os_sr_cand_stat", "os_sr_call_out", "os_sr_csh_prevstat",
    "os_sr_csh_newstat", "os_sr_intv_rnd", "os_sr_intv_res", "os_sr_intv_stat"
  ]);
  const CORE_API_PARAMETER_NAMES = new Set([
    "ActionType", "SyntheticScopeId", "CandidateId", "ExpectedStatus", "CorrelationId", "CandidateName",
    "CandidateEmail", "CandidatePhone", "CandidateCvUrl", "PositionId", "CandidateSourceId",
    "AssignedTaId", "ProfileFieldMask", "Reason",
    "CallOutcome", "ContactedAt", "Notes", "InterviewerId", "LocationId", "StartAt",
    "EndAt", "ResultNotes", "CandidateSearchText", "CandidateStatusFilter",
    "CandidatePageNumber"
  ]);
  const PROFILE_FIELD_ORDER = [
    "CandidateName", "CandidateEmail", "CandidatePhone", "PositionId",
    "CandidateSourceId", "CandidateCvUrl", "AssignedTaId"
  ];

  function canonicalProfileFieldMask(changedFields) {
    const changed = new Set(changedFields);
    return PROFILE_FIELD_ORDER.filter((field) => changed.has(field)).join(",");
  }

  const $ = (id) => document.getElementById(id);
  const schedulingPanel = $("scheduling-panel");
  const schedulingControl = (id) => id === "scheduling-panel"
    ? schedulingPanel : schedulingPanel.querySelector(`[id="${id}"]`);
  const globalContext = () => {
    if (typeof GetGlobalContext === "function") return GetGlobalContext();
    if (window.parent && window.parent.Xrm && window.parent.Xrm.Utility) {
      return window.parent.Xrm.Utility.getGlobalContext();
    }
    if (window.Xrm && window.Xrm.Utility) return window.Xrm.Utility.getGlobalContext();
    throw new Error("Model-driven app context is unavailable.");
  };
  const xrm = () => {
    if (!isCandidateCoreEnabled()) throw new Error("CONSOLE_DATA_ACCESS_BLOCKED");
    if (window.parent && window.parent.Xrm && window.parent.Xrm.WebApi) return window.parent.Xrm;
    if (window.Xrm && window.Xrm.WebApi) return window.Xrm;
    throw new Error("Model-driven app data services are unavailable.");
  };

  function showNotice(message, isError = false) {
    const notice = $("notice");
    notice.textContent = message;
    notice.classList.toggle("error", isError);
    notice.hidden = false;
  }

  function resolveEnvironmentPolicy(selectedMode = referenceMode) {
    try {
      const context = globalContext();
      const policy = window.BsoRsCandidateConsolePolicy;
      if (!policy || typeof policy.resolve !== "function") {
        return Object.freeze({ allowed: false, reason: "CONFIGURATION_POLICY_UNAVAILABLE" });
      }
      return policy.resolve(window.BsoRsCandidateConsoleConfiguration, {
        organizationUrl: context.getClientUrl(),
        organizationId: context.organizationSettings.organizationId
      }, selectedMode);
    } catch {
      return Object.freeze({ allowed: false, reason: "CONFIGURATION_CONTEXT_UNAVAILABLE" });
    }
  }

  function isCandidateCoreEnabled() {
    if (environmentPolicy.allowed !== true) return false;
    if (referenceMode === "NORMAL") return !environmentPolicy.syntheticDataOnly;
    if (!environmentPolicy.syntheticDataOnly) return false;
    if (syntheticQueryBlocked) return false;
    const policy = window.BsoRsCandidateConsolePolicy;
    try {
      return Boolean(policy && typeof policy.hasSyntheticIsolation === "function" &&
        policy.hasSyntheticIsolation() === true);
    } catch {
      return false;
    }
  }

  function isDevConfiguration() {
    return isCandidateCoreEnabled() && environmentPolicy.mode === "DEV";
  }

  function isDevFallbackEnabled() {
    return false;
  }

  function updateWorkflowPathLabel() {
    const supportedEnvironment = isCandidateCoreEnabled();
    $("workflow-path-badge").textContent = !supportedEnvironment
      ? environmentPolicy.allowed === true && environmentPolicy.syntheticDataOnly
        ? syntheticQueryBlocked ? "SYNTHETIC QUERY BLOCKED" : "SYNTHETIC DATA ACCESS BLOCKED"
        : environmentPolicy.reason === "BLOCK_UNRECOGNIZED_ENVIRONMENT"
          ? "BLOCK_UNRECOGNIZED_ENVIRONMENT"
          : "CONFIGURATION BLOCKED"
      : "CANDIDATE CORE PATH";
    $("environment-mode-badge").textContent = environmentPolicy.allowed === true
      ? environmentPolicy.mode
      : "ENVIRONMENT CONFIGURATION REQUIRED";
    $("real-data-badge").textContent = supportedEnvironment && !environmentPolicy.syntheticDataOnly
      ? "PRODUCTION CONFIGURATION"
      : "SYNTHETIC DATA ONLY";
    document.querySelectorAll("[data-workflow-label]").forEach((label) => {
      label.textContent = !supportedEnvironment
        ? environmentPolicy.allowed === true && environmentPolicy.syntheticDataOnly
          ? "Unavailable until synthetic data isolation is established"
          : "Unavailable until environment configuration is valid"
        : "Candidate Core / os_sr_cact";
    });
    if (referenceMode === "NORMAL" && environmentPolicy.syntheticDataOnly) {
      $("workflow-path-badge").textContent = "NORMAL REFERENCES ONLY";
      $("real-data-badge").textContent = "CANDIDATE OPERATIONS BLOCKED";
      document.querySelectorAll("[data-workflow-label]").forEach((label) => {
        label.textContent = "Normal Candidate operations are not authorized in this synthetic environment";
      });
    }
  }

  function currentUserId() {
    const userId = globalContext().userSettings.userId;
    if (typeof userId !== "string" ||
        !/^\{?[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\}?$/i.test(userId)) {
      throw new Error("DEV_DIRECT_WRITE_USER_CONTEXT_INVALID");
    }
    return userId.replace(/[{}]/g, "");
  }

  function isSyntheticCandidateMarkers(candidate) {
    return Boolean(candidate &&
      typeof candidate[TABLES.candidate.name] === "string" &&
      candidate[TABLES.candidate.name].startsWith("[SYNTHETIC-E2E]") &&
      typeof candidate[TABLES.candidate.email] === "string" &&
      /^[^@\s]+@[^@\s]+\.invalid$/i.test(candidate[TABLES.candidate.email]));
  }

  function isCandidateAllowedByDataMode(candidate) {
    return isCandidateCoreEnabled() &&
      (!environmentPolicy.syntheticDataOnly || isSyntheticCandidateMarkers(candidate));
  }

  function isReferenceAllowedByDataMode(label) {
    if (referenceMode === "NORMAL") return typeof label === "string" && Boolean(label.trim());
    const policy = window.BsoRsCandidateConsolePolicy;
    return Boolean(policy && typeof policy.allowsReference === "function" &&
      policy.allowsReference(label, environmentPolicy.syntheticDataOnly));
  }

  function isSyntheticInput(name, email) {
    return typeof name === "string" && name.startsWith("[SYNTHETIC-E2E]") &&
      typeof email === "string" && /^[^@\s]+@[^@\s]+\.invalid$/i.test(email);
  }

  function logSafeFailure(category, error) {
    if (environmentPolicy.diagnosticsMode !== "SAFE") return;
    const numericCode = Number(error && error.errorCode);
    const code = Number.isFinite(numericCode) && numericCode !== 0
      ? `:0x${(numericCode >>> 0).toString(16).padStart(8, "0").toUpperCase()}`
      : "";
    const operationFailure = error && typeof error.operationFailure === "string"
      ? `:${error.operationFailure}`
      : "";
    console.error(`${category}${code}${operationFailure}`);
  }

  function failureMessage(category, partial = false) {
    const messages = {
      CANDIDATE_CREATE_FAILED: "Candidate create failed or its outcome is uncertain. Authoritatively reconcile the outcome before retrying; a list refresh or reload alone does not confirm it.",
      CANDIDATE_READBACK_FAILED: "Candidate was created, but readback failed. Authoritatively reconcile the outcome before retrying; a refresh or reload alone does not confirm it.",
      CALL_LOG_CREATE_FAILED: "Call Log create failed or its outcome is uncertain. Authoritatively reconcile the outcome before retrying; a refresh or reload alone does not confirm it.",
      CANDIDATE_STATUS_UPDATE_FAILED: "Candidate status update failed after the Call Log write. Partial DEV data may exist; current data was refreshed.",
      STATUS_HISTORY_CREATE_FAILED: "Status History create failed after the Candidate status update. Partial DEV data exists; current data was refreshed.",
      CANDIDATE_READ_FAILED: "Candidate could not be read before the call. Current data was refreshed.",
      CANDIDATE_LIST_REFRESH_FAILED: "The write completed, but the Candidate list could not be refreshed.",
      CANDIDATE_DETAIL_READ_FAILED: "The write completed, but Candidate details could not be refreshed.",
      WAITING_STATUS_UPDATE_FAILED: "Candidate status update failed.",
      WAITING_STATUS_HISTORY_CREATE_FAILED: "Status History create failed after the Candidate status update.",
      DEV_DIRECT_WRITE_RECONCILIATION_FAILED: "The write failed and current data could not be fully refreshed."
    };
    const message = messages[category] || "The DEV write failed. Current data was refreshed where possible.";
    return partial ? `${message} Do not retry blindly.` : message;
  }

  function hideNotice() {
    $("notice").hidden = true;
    $("notice").textContent = "";
    $("notice").classList.remove("error");
  }

  function setBusy(value) {
    busy = value;
    for (const id of ["candidate-form", "call-form"]) {
      $(id).ariaBusy = value ? "true" : "false";
    }
    schedulingControl("scheduling-form").ariaBusy = value ? "true" : "false";
    $("refresh-button").disabled = value || !isCandidateCoreEnabled();
    $("candidate-search").disabled = value;
    $("candidate-status-filter").disabled = value;
    $("call-outcome").disabled = value;
    $("call-notes").disabled = value;
    $("refresh-references").disabled = value || environmentPolicy.allowed !== true;
    $("close-create-candidate").disabled = value;
    $("close-detail").disabled = value;
    document.querySelectorAll("button[data-action]").forEach((button) => {
      button.disabled = value || !referencesReady || !workspaceReady || !isCandidateCoreEnabled() ||
        (button.id === "create-button" && candidateCreateRetryBlocked) ||
        (button.id === "submit-call" &&
          (!selectedCandidate || !canRecordCall(selectedCandidate[TABLES.candidate.status]) ||
            callRetryBlockedCandidates.has(selectedCandidate[TABLES.candidate.id].toLowerCase()))) ||
        (button.id === "waiting-status-button" && button.hidden) ||
        (button.id === "schedule-round1-button" &&
          (button.hidden || !selectedCandidate ||
            selectedCandidate[TABLES.candidate.status] !== STATUS.waitingManualScheduling ||
            Boolean(selectedSchedule) ||
            scheduleRetryBlockedCandidates.has(selectedCandidate[TABLES.candidate.id].toLowerCase()))) ||
        (button.id === "record-interview-result-button" &&
          (button.hidden || !canRecordInterviewResult())) ||
        (button.id === "save-schedule" &&
          ((requiresTrustedScheduleAvailability() && !isManualRound1Scheduling() && !selectedVerifiedRound1Slot()) || !selectedCandidate ||
            (scheduleMode === "reschedule"
              ? !canManageSchedule()
              : selectedCandidate[TABLES.candidate.status] !== STATUS.waitingManualScheduling ||
                Boolean(selectedSchedule)) ||
            scheduleRetryBlockedCandidates.has(selectedCandidate[TABLES.candidate.id].toLowerCase()))) ||
        (button.id === "save-interview-result" &&
          (!selectedCandidate || !canRecordInterviewResult())) ||
        (button.id === "reschedule-round1-button" &&
          (button.hidden || !canManageSchedule())) ||
        (button.id === "cancel-round1-button" &&
          (button.hidden || !canManageSchedule())) ||
        (button.id === "confirm-cancellation" &&
          (!selectedCandidate || !canManageSchedule()));
    });
    $("create-button").title = candidateCreateRetryBlocked
      ? "A previous creation is uncertain. Reconcile it before starting a new session."
      : "";
    updateCandidatePagination();
    updateRound1AvailabilityControls();
  }

  function formatDate(value) {
    if (!value) return "";
    const date = new Date(value);
    return Number.isNaN(date.getTime()) ? "" : date.toLocaleString();
  }

  function sameInstant(actual, expected) {
    const actualTime = Date.parse(actual);
    const expectedTime = Date.parse(expected);
    return Number.isFinite(actualTime) && Number.isFinite(expectedTime) &&
      Math.floor(actualTime / 1000) === Math.floor(expectedTime / 1000);
  }

  function formatted(record, attribute, fallback = "") {
    const label = record[`${attribute}@OData.Community.Display.V1.FormattedValue`];
    return label == null ? fallback : String(label);
  }

  function choiceLabel(record, attribute, labels) {
    const label = formatted(record, attribute);
    if (label) return label;
    const value = record[attribute];
    return value == null ? "" : (labels[value] || String(value));
  }

  function newCorrelationId() {
    if (globalThis.crypto && typeof globalThis.crypto.randomUUID === "function") {
      return globalThis.crypto.randomUUID();
    }
    const bytes = new Uint8Array(16);
    globalThis.crypto.getRandomValues(bytes);
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    const hex = Array.from(bytes, (byte) => byte.toString(16).padStart(2, "0")).join("");
    return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
  }

  async function sendCandidateCoreRequest(action, values, correlationId, onDispatch) {
    if (referenceMode === "NORMAL" &&
        (environmentPolicy.syntheticDataOnly || Object.hasOwn(values, "SyntheticScopeId") ||
          !CORE_API_ACTIONS.has(action))) {
      throw new Error("NORMAL_CANDIDATE_OPERATION_NOT_AUTHORIZED");
    }
    if (CORE_API_ACTIONS.has(action) && (!workspaceReady || !referencesReady)) {
      throw new Error("CANDIDATE_WORKSPACE_NOT_READY");
    }
    const scopedRead = environmentPolicy.candidateOperationMode === "SingleUserDev" &&
      Object.values(SINGLE_USER_DEV_READ_ACTIONS).includes(action);
    if (environmentPolicy.allowed === true && environmentPolicy.syntheticDataOnly && !scopedRead) {
      await verifyServerIsolation();
    }
    if (!isCandidateCoreEnabled()) throw new Error("CANDIDATE_CORE_ENVIRONMENT_REJECTED");
    if (!CORE_API_ACTIONS.has(action) &&
        !(environmentPolicy.candidateOperationMode === "SingleUserDev" &&
          Object.values(SINGLE_USER_DEV_READ_ACTIONS).includes(action))) {
      throw new Error("CANDIDATE_CORE_ACTION_INVALID");
    }
    const request = { ...values, ActionType: action, CorrelationId: correlationId };
    if (environmentPolicy.syntheticDataOnly) {
      const scope = window.BsoRsCandidateConsolePolicy.getSyntheticScope();
      if (!scope) throw new Error("SYNTHETIC_VERIFIER_UNAVAILABLE");
      request.SyntheticScopeId = scope.scopeId;
    }
    const parameterNames = Object.keys(request);
    if (parameterNames.some((name) =>
      !CORE_API_PARAMETER_NAMES.has(name))) {
      throw new Error("CANDIDATE_CORE_PARAMETER_INVALID");
    }
    if (request.CandidateId) request.CandidateId = normalizeGuid(request.CandidateId);
    // Xrm.WebApi.online.execute emits an undefined Edm.Guid for this action when optional inputs are omitted.
    const body = JSON.stringify(request);
    if (onDispatch) onDispatch();
    const response = await fetch("/api/data/v9.2/os_sr_cact", {
      method: "POST",
      credentials: "same-origin",
      headers: {
        Accept: "application/json",
        "Content-Type": "application/json; charset=utf-8",
        "OData-MaxVersion": "4.0",
        "OData-Version": "4.0"
      },
      body
    });
    const responseText = await response.text();
    let result;
    try {
      result = responseText ? JSON.parse(responseText) : null;
    } catch {
      const error = new Error("CANDIDATE_CORE_RESPONSE_INVALID");
      error.httpStatus = response.status;
      throw error;
    }
    if (!response.ok) {
      const error = new Error("CANDIDATE_CORE_REQUEST_REJECTED");
      error.httpStatus = response.status;
      const errorCode = result && result.error && result.error.code;
      if (typeof errorCode === "string" && /^0x[0-9a-f]{8}$/i.test(errorCode)) {
        error.errorCode = Number.parseInt(errorCode.slice(2), 16);
      }
      const errorMessage = result && result.error && result.error.message;
      const operationFailure = typeof errorMessage === "string"
        ? errorMessage.match(/CANDIDATE_CORE_OPERATION_REJECTED:(?:CREATE_CANDIDATE:)?(INPUT_VALIDATION|AUTHORIZATION|REFERENCE_VALIDATION|RECEIPT_READ|CANDIDATE_CREATE|CANDIDATE_READBACK|RECEIPT_CREATE|RESPONSE):(0x[0-9a-f]{8}|TIMEOUT|PLUGIN_EXECUTION|INVALID_OPERATION|SERVICE_FAULT|OTHER|REFERENCE_NOT_AVAILABLE|NORMAL_CREATE_DISABLED|NORMAL_CREATE_ORGANIZATION_REJECTED|NORMAL_CREATE_CONFIGURATION_REJECTED|NORMAL_CREATE_PRIVILEGE_METADATA_REJECTED|NORMAL_CREATE_PRIVILEGE_REQUIRED|CANDIDATE_NUMBER_UNAVAILABLE|CANDIDATE_CREATE_READBACK_INVALID|CALLER_READ_ACCESS_REQUIRED)/i)
        : null;
      if (operationFailure) {
        const safeCode = operationFailure[2].startsWith("0x")
          ? `0x${operationFailure[2].slice(2).toUpperCase()}`
          : operationFailure[2];
        error.operationFailure = `${operationFailure[1]}:${safeCode}`;
      }
      if (action === "RecordManualRound1Schedule" || action === "MarkRound1Scheduled") {
        const safeSchedulingFailure = typeof errorMessage === "string" &&
          (/^(?:DATAVERSE_OPERATION_REJECTED|CANDIDATE_CORE_FAILURE):CC_(?:READ_RECEIPT|READ_CANDIDATE|CHECK_PROTECTED_READ_ACCESS|READ_INTERVIEW_SCHEDULE_IDS|READ_INTERVIEW_SCHEDULE|CREATE_INTERVIEW_SCHEDULE|UPDATE_INTERVIEW_SCHEDULE|VERIFY_INTERVIEW_SCHEDULE|UPDATE_CANDIDATE|CREATE_STATUS_HISTORY|CREATE_RECEIPT):(?:0x[0-9a-f]{8}|TIMEOUT|PLUGIN_EXECUTION|INVALID_OPERATION|SERVICE_FAULT|OTHER)$/i.test(errorMessage) ||
            /^(?:NORMAL_CREATE_DISABLED|NORMAL_CREATE_ORGANIZATION_REJECTED|NORMAL_CREATE_CONFIGURATION_REJECTED|NORMAL_SCHEDULE_WRITE_ACCESS_REQUIRED|CALLER_READ_ACCESS_REQUIRED|STALE_EXPECTED_STATUS|INVALID_TRANSITION|INVALID_SCHEDULE_REFERENCE|INVALID_SCHEDULE_TIME|MANUAL_SCHEDULE_NORMAL_CONTEXT_REQUIRED|ACTIVE_SCHEDULE_CONFLICT|SCHEDULE_STATE_AMBIGUOUS|SCHEDULE_INTEGRITY_FAILURE|SCHEDULE_PERSISTENCE_NOT_CONFIRMED|CORRELATION_CONFLICT|CORRELATION_OR_KEY_CONFLICT|RECEIPT_INTEGRITY_FAILURE|ROW_VERSION_CONFLICT|ROW_VERSION_UNAVAILABLE|AVAILABILITY_PROVIDER_UNAVAILABLE|DATAVERSE_OPERATION_REJECTED|REFERENCE_NOT_AVAILABLE:(?:InterviewerId|LocationId))$/.test(errorMessage));
        if (safeSchedulingFailure) error.operationFailure = errorMessage;
      }
      throw error;
    }
    return { correlationId, result };
  }

  async function invokeCandidateCore(action, values = {}, correlationId = newCorrelationId(), onDispatch) {
    if (!CORE_API_ACTIONS.has(action)) throw new Error("CANDIDATE_CORE_ACTION_INVALID");
    const { result } = await sendCandidateCoreRequest(action, values, correlationId, onDispatch);
    if (!result || !["Applied", "DuplicateReplay"].includes(result.ResultCode)) {
      throw new Error("CANDIDATE_CORE_RESULT_INVALID");
    }
    return { correlationId, result };
  }

  async function readSingleUserDevRecords(tableLogicalName) {
    if (environmentPolicy.candidateOperationMode !== "SingleUserDev") {
      throw new Error("SINGLE_USER_DEV_READ_UNAVAILABLE");
    }
    const action = SINGLE_USER_DEV_READ_ACTIONS[tableLogicalName];
    if (!action) throw new Error("SINGLE_USER_DEV_READ_TABLE_INVALID");
    const { result } = await sendCandidateCoreRequest(action, {}, newCorrelationId());
    if (!result || result.ResultCode !== "ScopedRead" || typeof result.ScopedData !== "string") {
      throw new Error("SINGLE_USER_DEV_READ_RESPONSE_INVALID");
    }
    return parseSingleUserDevRows(tableLogicalName, result.ScopedData);
  }

  function parseSingleUserDevRows(tableLogicalName, scopedData) {
    let rows;
    try {
      rows = JSON.parse(scopedData);
    } catch {
      throw new Error("SINGLE_USER_DEV_READ_RESPONSE_INVALID");
    }
    if (!Array.isArray(rows)) throw new Error("SINGLE_USER_DEV_READ_RESPONSE_INVALID");
    return rows.map((row) => {
      if (!row || typeof row !== "object" || Array.isArray(row) ||
          row.__logicalName !== tableLogicalName) {
        throw new Error("SINGLE_USER_DEV_READ_RESPONSE_INVALID");
      }
      const parsed = { ...row };
      delete parsed.__logicalName;
      for (const [name, value] of Object.entries(parsed)) {
        if (SINGLE_USER_DEV_CHOICE_ATTRIBUTES.has(name) && value !== null) {
          const number = Number(value);
          if (!Number.isSafeInteger(number)) throw new Error("SINGLE_USER_DEV_READ_RESPONSE_INVALID");
          parsed[name] = number;
        }
      }
      return parsed;
    });
  }

  async function readSingleUserDevCandidatePage(searchText, statusFilter, pageNumber) {
    const action = SINGLE_USER_DEV_READ_ACTIONS[TABLES.candidate.logicalName];
    if (!action || environmentPolicy.candidateOperationMode !== "SingleUserDev") {
      throw new Error("SINGLE_USER_DEV_READ_UNAVAILABLE");
    }
    const { result } = await sendCandidateCoreRequest(action, {
      CandidateSearchText: searchText,
      CandidateStatusFilter: statusFilter,
      CandidatePageNumber: pageNumber
    }, newCorrelationId());
    if (!result || result.ResultCode !== "ScopedRead" ||
        typeof result.ScopedData !== "string" ||
        typeof result.ScopedHasNextPage !== "boolean" ||
        !Number.isSafeInteger(result.ScopedTotalCount)) {
      throw new Error("SINGLE_USER_DEV_READ_RESPONSE_INVALID");
    }
    const rows = parseSingleUserDevRows(TABLES.candidate.logicalName, result.ScopedData);
    if (rows.length > CANDIDATE_PAGE_SIZE) {
      throw new Error("SINGLE_USER_DEV_READ_RESPONSE_INVALID");
    }
    return {
      rows,
      hasNextPage: result.ScopedHasNextPage,
      totalCount: result.ScopedTotalCount >= 0 ? result.ScopedTotalCount : null,
      nextRequest: null
    };
  }

  async function resolveCreatedCandidate(correlationId, expectedName, expectedEmail) {
    const c = TABLES.candidate;
    const correlation = String(correlationId).replace(/'/g, "''");
    const filter = candidateReferenceScope(candidateScope(`${c.correlation} eq '${correlation}'`));
    const rows = await retrieveAll(c.logicalName,
      `?$select=${candidateColumns().concat(c.correlation).join(",")}` +
      `&$filter=${encodeURIComponent(filter)}&$top=2`);
    requireSyntheticCandidates(rows);
    const matches = rows.filter((candidate) =>
      candidate[c.correlation] === correlationId &&
      candidate[c.name] === expectedName &&
      candidate[c.email] === expectedEmail &&
      isCandidateAllowedByDataMode(candidate)
    );
    if (matches.length !== 1 || matches[0][c.status] !== STATUS.needCall ||
        !matches[0][c.number]) {
      throw new Error("CANDIDATE_CORE_CREATE_READBACK_INVALID");
    }
    return matches[0];
  }

  async function refreshCoreCandidate(candidateId) {
    if (await refreshCandidates() === false) throw new Error("CANDIDATE_LIST_REFRESH_SUPERSEDED");
    if (!(await openCandidate(candidateId))) {
      throw new Error("CANDIDATE_CORE_DETAIL_REFRESH_FAILED");
    }
  }

  async function reportCandidateCoreFailure(action, candidateId, error, partialFailureMessage = "", correlationId = "") {
    logSafeFailure(`CANDIDATE_CORE_${action}_FAILED`, error);
    const details = [];
    if (error && Number.isInteger(error.httpStatus) && error.httpStatus >= 100 && error.httpStatus <= 599) {
      details.push(`HTTP ${error.httpStatus}`);
    }
    if (error && Number.isInteger(error.errorCode)) {
      details.push(`0x${(error.errorCode >>> 0).toString(16).padStart(8, "0").toUpperCase()}`);
    }
    if (error && typeof error.operationFailure === "string") details.push(error.operationFailure);
    if (/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(correlationId)) {
      details.push(`Correlation ${correlationId}`);
    }
    const diagnostic = details.length ? ` (${details.join("; ")})` : "";
    try {
      if (await refreshCandidates() === false) throw new Error("CANDIDATE_LIST_REFRESH_SUPERSEDED");
      if (candidateId && !(await openCandidate(candidateId))) {
        throw new Error("CANDIDATE_CORE_DETAIL_RECONCILIATION_FAILED");
      }
    } catch (reconcileError) {
      logSafeFailure("CANDIDATE_CORE_RECONCILIATION_FAILED", reconcileError);
      if (candidateId && (String(candidateDetailTargetId || "").toLowerCase() === candidateId.toLowerCase() ||
          (selectedCandidate && String(selectedCandidate[TABLES.candidate.id] || "").toLowerCase() === candidateId.toLowerCase()))) {
        activityGeneration++;
        clearCandidateDetail(true);
      }
      showNotice(`${action} failed or its outcome is uncertain. Current server state could not be fully refreshed; do not retry until it is reconciled.${diagnostic}`, true);
      return;
    }
    if (action === "CreateCandidate" && error &&
        typeof error.operationFailure === "string" &&
        error.operationFailure.startsWith("AUTHORIZATION:") && !candidateCreateRetryBlocked) {
      showNotice("Candidate creation was rejected by server authorization. Contact an administrator; no Candidate was created.", true);
      return;
    }
    const message = (action === "CreateCandidate" && candidateCreateRetryBlocked
      ? "Candidate creation may have been submitted. Creation is blocked for this session; authoritatively reconcile the outcome before retrying. Reload alone does not confirm it."
      : partialFailureMessage) ||
      `${action} failed or its outcome is uncertain. Authoritatively reconcile the outcome before retrying; a refresh or reload alone does not confirm it.`;
    showNotice(`${message}${diagnostic}`, true);
  }

  function assertCandidateCoreStatus(result, expectedStatus) {
    if (Number(result.CurrentStatus) !== expectedStatus) {
      throw new Error("CANDIDATE_CORE_STATUS_RESULT_MISMATCH");
    }
  }

  function normalizeGuid(value) {
    if (typeof value !== "string" ||
        !/^\{?[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\}?$/i.test(value)) {
      throw new Error("DEV_DIRECT_WRITE_INVALID_RECORD_REFERENCE");
    }
    return value.replace(/[{}]/g, "");
  }

  function sameOptionalGuid(actual, expected) {
    if (!actual && !expected) return true;
    return Boolean(actual && expected &&
      normalizeGuid(actual).toLowerCase() === normalizeGuid(expected).toLowerCase());
  }

  function isValidCandidateCvUrl(value) {
    if (!value) return true;
    try {
      const url = new URL(value);
      return url.protocol === "https:" && !url.username && !url.password;
    } catch {
      return false;
    }
  }

  async function retrieveAll(tableLogicalName, query) {
    try {
      if (!isCandidateCoreEnabled()) throw new Error("CONSOLE_DATA_ACCESS_BLOCKED");
      if (environmentPolicy.candidateOperationMode === "SingleUserDev") {
        const rows = await readSingleUserDevRecords(tableLogicalName);
        if (!isCandidateCoreEnabled()) throw new Error("CONSOLE_DATA_ACCESS_BLOCKED");
        return rows;
      }
      const api = xrm().WebApi;
      let response = await api.retrieveMultipleRecords(tableLogicalName, query);
      if (!isCandidateCoreEnabled()) throw new Error("CONSOLE_DATA_ACCESS_BLOCKED");
      const results = [...response.entities];
      while (response.nextLink) {
        response = await api.retrieveMultipleRecords(tableLogicalName, response.nextLink);
        if (!isCandidateCoreEnabled()) throw new Error("CONSOLE_DATA_ACCESS_BLOCKED");
        results.push(...response.entities);
      }
      return results;
    } catch (error) {
      if (environmentPolicy.allowed === true && environmentPolicy.syntheticDataOnly) {
        blockSyntheticQuery();
      }
      throw error;
    }
  }

  function blockSyntheticQuery() {
    syntheticQueryBlocked = true;
    updateWorkflowPathLabel();
    $("create-button").disabled = true;
    $("refresh-button").disabled = true;
    document.querySelectorAll("button[data-action]").forEach((button) => { button.disabled = true; });
    showNotice("Synthetic data could not be verified. Candidate Management is closed; contact support before retrying.", true);
  }

  function filterAttribute(value) {
    if (typeof value !== "string" || !/^[a-zA-Z_][a-zA-Z0-9_]*$/.test(value)) {
      throw new Error("CONSOLE_QUERY_ATTRIBUTE_INVALID");
    }
    return value;
  }

  function candidateScope(filter = "", navigation = "") {
    if (!environmentPolicy.syntheticDataOnly) return filter;
    const policy = window.BsoRsCandidateConsolePolicy;
    if (!policy || typeof policy.syntheticCandidateFilter !== "function") {
      throw new Error("SYNTHETIC_QUERY_POLICY_UNAVAILABLE");
    }
    const markers = policy.syntheticCandidateFilter(navigation);
    return filter ? `${filter} and ${markers}` : markers;
  }

  function referenceScope(filter, nameAttribute) {
    if (referenceMode === "NORMAL") return filter;
    if (!environmentPolicy.syntheticDataOnly) return filter;
    const policy = window.BsoRsCandidateConsolePolicy;
    if (!policy || typeof policy.syntheticReferenceFilter !== "function") {
      throw new Error("SYNTHETIC_QUERY_POLICY_UNAVAILABLE");
    }
    const marker = policy.syntheticReferenceFilter(nameAttribute);
    return filter ? `${filter} and ${marker}` : marker;
  }

  function candidateReferenceScope(filter) {
    if (!environmentPolicy.syntheticDataOnly) return filter;
    const policy = window.BsoRsCandidateConsolePolicy;
    if (!policy || typeof policy.syntheticReferenceFilter !== "function") {
      throw new Error("SYNTHETIC_QUERY_POLICY_UNAVAILABLE");
    }
    const c = TABLES.candidate;
    const references = [
      [c.position, c.positionNavigation, "os_sr_pos_ttl"],
      [c.source, c.sourceNavigation, "os_sr_csrc_nm"],
      [c.assignedTa, c.assignedTaNavigation, "os_sr_ta_nm"]
    ];
    const linked = references.map(([lookup, navigation, name]) =>
      `(${lookup} eq null or ${policy.syntheticReferenceFilter(name, navigation)})`);
    return [filter, ...linked].filter(Boolean).join(" and ");
  }

  function candidateColumns() {
    const c = TABLES.candidate;
    const columns = [
      c.id, c.number, c.name, c.email, c.phone, c.cvUrl, c.status, c.position, c.source,
      c.assignedTa, "createdon"
    ];
    if (!environmentPolicy.syntheticDataOnly) columns.push("_ownerid_value");
    return columns;
  }

  async function retrieveScopedSingle(tableName, select, filter) {
    const rows = await retrieveAll(tableName,
      `${select}&$filter=${encodeURIComponent(filter)}&$top=2`);
    if (rows.length !== 1) {
      blockSyntheticQuery();
      throw new Error("CONSOLE_SCOPED_RECORD_NOT_AVAILABLE");
    }
    return rows[0];
  }

  async function retrieveCandidateRecord(candidateId, select) {
    const c = TABLES.candidate;
    if (!environmentPolicy.syntheticDataOnly) {
      return select === undefined
        ? xrm().WebApi.retrieveRecord(c.logicalName, candidateId)
        : xrm().WebApi.retrieveRecord(c.logicalName, candidateId, select);
    }
    const filter = candidateReferenceScope(candidateScope(
      `${filterAttribute(c.id)} eq ${normalizeGuid(candidateId)}`));
    let columns = candidateColumns();
    if (select !== undefined) {
      if (!select.startsWith("?$select=") || select.includes("&")) {
        throw new Error("CONSOLE_QUERY_SELECT_INVALID");
      }
      columns = select.slice("?$select=".length).split(",");
      for (const marker of [c.name, c.email]) {
        if (!columns.includes(marker)) columns.push(marker);
      }
    }
    const candidate = await retrieveScopedSingle(c.logicalName, `?$select=${columns.join(",")}`, filter);
    requireSyntheticCandidates([candidate]);
    return candidate;
  }

  async function retrieveReferenceRecord(tableName, recordId, metadata, select, activeOnly) {
    if (!environmentPolicy.syntheticDataOnly) {
      return xrm().WebApi.retrieveRecord(tableName, recordId, select);
    }
    const idFilter = `${filterAttribute(metadata.PrimaryIdAttribute)} eq ${normalizeGuid(recordId)}`;
    const filter = referenceScope(activeOnly ? `${idFilter} and statecode eq 0` : idFilter,
      metadata.PrimaryNameAttribute);
    return retrieveScopedSingle(tableName, select, filter);
  }

  async function retrieveInterviewRecord(recordId, candidateId, select, expectedReferences) {
    const interview = TABLES.interview;
    if (!environmentPolicy.syntheticDataOnly) {
      return xrm().WebApi.retrieveRecord(interview.logicalName, recordId, select);
    }
    let filter = candidateScope(
      `${filterAttribute(interview.id)} eq ${normalizeGuid(recordId)} and ` +
      `${interview.candidate} eq ${normalizeGuid(candidateId)}`,
      interview.candidateNavigation
    );
    if (expectedReferences) {
      filter += ` and ${interview.ta} eq ${normalizeGuid(expectedReferences.ta)} and ` +
        `${interview.location} eq ${normalizeGuid(expectedReferences.location)}`;
    }
    return retrieveScopedSingle(interview.logicalName, select, filter);
  }

  function relatedCandidateFilter(table, candidateId, extra = "") {
    const id = environmentPolicy.syntheticDataOnly ? normalizeGuid(candidateId) : candidateId;
    const filter = `${table.candidate} eq ${id}${extra ? ` and ${extra}` : ""}`;
    return candidateScope(filter, table.candidateNavigation);
  }

  function requireSyntheticCandidates(rows) {
    if (environmentPolicy.syntheticDataOnly && rows.some((row) => !isSyntheticCandidateMarkers(row))) {
      blockSyntheticQuery();
      throw new Error("SYNTHETIC_CANDIDATE_RESPONSE_INVALID");
    }
  }

  function appendCell(row, value) {
    const cell = document.createElement("td");
    cell.textContent = value == null ? "" : String(value);
    row.appendChild(cell);
    return cell;
  }

  function createLoadingSkeleton(className) {
    const skeleton = document.createElement("span");
    skeleton.className = `loading-skeleton ${className}`;
    skeleton.setAttribute("aria-hidden", "true");
    return skeleton;
  }

  function candidateStatusBadge(record, attribute) {
    const badge = document.createElement("span");
    const classes = {
      [STATUS.needCall]: "status-badge--need-call",
      [STATUS.answered]: "status-badge--answered",
      [STATUS.waitingManualScheduling]: "status-badge--waiting",
      [STATUS.round1Scheduled]: "status-badge--scheduled",
      [STATUS.offerExtended]: "status-badge--offer",
      [STATUS.candidateFailed]: "status-badge--failed"
    };
    badge.className = `status-badge ${classes[record[attribute]] || "status-badge--unknown"}`;
    badge.textContent = choiceLabel(record, attribute, STATUS_LABELS) || "Unknown";
    return badge;
  }

  function finishCandidateListLoading(message = "") {
    $("candidate-list-panel").removeAttribute("aria-busy");
    $("candidate-list-loading").hidden = true;
    $("candidate-list-status").textContent = message;
  }

  function setCandidateListLoading() {
    $("candidate-list-panel").setAttribute("aria-busy", "true");
    $("candidate-list-loading").hidden = false;
    $("candidate-list-status").textContent = "Loading candidates.";
    if (candidateListInitialized) return;

    const body = $("candidate-rows");
    const widths = ["short", "medium", "long"];
    const rows = [];
    for (let rowIndex = 0; rowIndex < 4; rowIndex++) {
      const row = document.createElement("tr");
      row.className = "skeleton-row";
      row.setAttribute("aria-hidden", "true");
      for (let columnIndex = 0; columnIndex < 11; columnIndex++) {
        const cell = document.createElement("td");
        cell.appendChild(createLoadingSkeleton(
          `loading-skeleton--cell loading-skeleton--${widths[(rowIndex + columnIndex) % widths.length]}`
        ));
        row.appendChild(cell);
      }
      rows.push(row);
    }
    body.replaceChildren(...rows);
  }

  function setCandidateListMessage(message) {
    const row = document.createElement("tr");
    const cell = appendCell(row, message);
    cell.colSpan = 11;
    cell.className = "empty";
    $("candidate-rows").replaceChildren(row);
    candidateListInitialized = true;
    finishCandidateListLoading(message);
  }

  function setHistoryMessage(message) {
    for (const [id, columns] of [
      ["call-history-rows", 3],
      ["status-history-rows", 4],
      ["schedule-history-rows", 12]
    ]) {
      const row = document.createElement("tr");
      const cell = appendCell(row, message);
      cell.colSpan = columns;
      cell.className = "empty";
      const body = $(id);
      body.replaceChildren(row);
      if (message === "Loading history…") {
        body.setAttribute("aria-busy", "true");
        cell.appendChild(createLoadingSkeleton("loading-skeleton--history"));
      } else {
        body.removeAttribute("aria-busy");
      }
    }
  }

  function setDetailLoading() {
    $("detail-panel").setAttribute("aria-busy", "true");
    $("detail-loading-status").textContent = "Loading candidate details and activity.";
    const details = $("candidate-details");
    const items = [];
    for (let index = 0; index < 8; index++) {
      const item = document.createElement("div");
      item.className = "detail-item detail-item--skeleton";
      item.setAttribute("aria-hidden", "true");
      const label = document.createElement("dt");
      label.appendChild(createLoadingSkeleton("loading-skeleton--detail-label"));
      const value = document.createElement("dd");
      value.appendChild(createLoadingSkeleton("loading-skeleton--detail-value"));
      item.append(label, value);
      items.push(item);
    }
    details.replaceChildren(...items);
  }

  function finishDetailLoading(message = "") {
    $("detail-panel").removeAttribute("aria-busy");
    $("detail-loading-status").textContent = message;
  }

  function renderCandidateRows(rows) {
    currentRows = rows;
    const body = $("candidate-rows");
    body.replaceChildren();
    if (!rows.length) {
      const row = document.createElement("tr");
      const hasCriteria = Boolean($("candidate-search").value.trim() ||
        $("candidate-status-filter").value);
      const cell = appendCell(row, hasCriteria
        ? "No candidates match the current search and filter."
        : "No candidates found. Create one to get started.");
      cell.colSpan = 11;
      cell.className = "empty";
      body.appendChild(row);
      candidateListInitialized = true;
      finishCandidateListLoading(cell.textContent);
      return;
    }
    for (const candidate of rows) {
      const row = document.createElement("tr");
      row.className = "candidate-row";
      row.dataset.candidateId = candidate[TABLES.candidate.id];
      row.tabIndex = 0;
      if (selectedCandidate && selectedCandidate[TABLES.candidate.id] === candidate[TABLES.candidate.id]) {
        row.classList.add("selected");
      }
      row.addEventListener("click", () => {
        if (!busy) openCandidate(candidate[TABLES.candidate.id]);
      });
      row.addEventListener("keydown", (event) => {
        if (event.target !== row) return;
        if (event.key === "Enter" || event.key === " ") {
          event.preventDefault();
          if (!busy) openCandidate(candidate[TABLES.candidate.id]);
        }
      });
      appendCell(row, candidate[TABLES.candidate.number]);
      appendCell(row, candidate[TABLES.candidate.name]);
      appendCell(row, candidate[TABLES.candidate.email]);
      appendCell(row, candidate[TABLES.candidate.phone]);
      appendCell(row, formatted(candidate, TABLES.candidate.position));
      appendCell(row, formatted(candidate, TABLES.candidate.source));
      appendCell(row, formatted(candidate, TABLES.candidate.assignedTa));
      appendCell(row, "").appendChild(candidateStatusBadge(candidate, TABLES.candidate.status));
      appendCell(row, formatted(candidate, "_ownerid_value"));
      appendCell(row, formatDate(candidate.createdon));
      const actions = document.createElement("td");
      actions.className = "actions";
      const open = document.createElement("button");
      open.type = "button";
      open.className = "button button-secondary button-small";
      open.dataset.action = "";
      open.textContent = "Open";
      const candidateLabel = [candidate[TABLES.candidate.number], candidate[TABLES.candidate.name]]
        .filter((value) => typeof value === "string" && value.trim())
        .join(" ") || "candidate";
      open.setAttribute("aria-label", `Open candidate ${candidateLabel}`);
      open.disabled = busy;
      open.addEventListener("click", (event) => {
        event.stopPropagation();
        openCandidate(candidate[TABLES.candidate.id]);
      });
      const call = document.createElement("button");
      call.type = "button";
      call.className = "button button-primary button-small";
      call.dataset.action = "";
      call.textContent = "Record Call";
      call.setAttribute("aria-label", `Record call for candidate ${candidateLabel}`);
      call.hidden = !canRecordCall(candidate[TABLES.candidate.status]);
      call.disabled = busy;
      call.addEventListener("click", (event) => {
        event.stopPropagation();
        showCallPanel(candidate);
      });
      actions.append(open, call);
      row.appendChild(actions);
      body.appendChild(row);
    }
    candidateListInitialized = true;
    finishCandidateListLoading("Candidate list updated.");
  }

  function candidateServerFilter(searchText, statusFilter) {
    const c = TABLES.candidate;
    const filters = [];
    if (searchText) {
      const term = searchText.replace(/'/g, "''");
      filters.push(`(contains(${filterAttribute(c.number)},'${term}') or ` +
        `contains(${filterAttribute(c.name)},'${term}') or ` +
        `contains(${filterAttribute(c.email)},'${term}'))`);
    }
    if (statusFilter === "active") {
      filters.push(`${filterAttribute(c.status)} ne ${STATUS.offerExtended} and ` +
        `${filterAttribute(c.status)} ne ${STATUS.candidateFailed}`);
    } else if (statusFilter) {
      if (!Object.hasOwn(STATUS_LABELS, statusFilter)) {
        throw new Error("CANDIDATE_STATUS_FILTER_INVALID");
      }
      filters.push(`${filterAttribute(c.status)} eq ${Number(statusFilter)}`);
    }
    return filters.join(" and ");
  }

  function candidateApiUrl(candidateUrl) {
    const clientUrl = globalContext().getClientUrl();
    const url = new URL(candidateUrl, clientUrl);
    const expectedPath = new RegExp(
      `^/api/data/v9\\.[012]/${filterAttribute(TABLES.candidate.entitySetName)}$`
    );
    if (url.origin !== new URL(clientUrl).origin || !expectedPath.test(url.pathname) ||
        url.username || url.password || url.hash) {
      throw new Error("CANDIDATE_LIST_PAGING_RESPONSE_INVALID");
    }
    return url;
  }

  function initialCandidateApiUrl(searchText, statusFilter) {
    const c = TABLES.candidate;
    const url = candidateApiUrl(
      `/api/data/v9.2/${filterAttribute(c.entitySetName)}`
    );
    const query = new URLSearchParams();
    query.set("$select", candidateColumns().join(","));
    query.set("$orderby", `createdon desc,${filterAttribute(c.id)} asc`);
    query.set("$count", "true");
    const filter = candidateReferenceScope(candidateScope(candidateServerFilter(searchText, statusFilter)));
    if (environmentPolicy.syntheticDataOnly && !isCandidateCoreEnabled()) {
      throw new Error("CONSOLE_DATA_ACCESS_BLOCKED");
    }
    if (filter) query.set("$filter", filter);
    url.search = query.toString();
    return url;
  }

  async function readNormalCandidatePage(searchText, statusFilter, requestUrl) {
    const url = requestUrl
      ? candidateApiUrl(requestUrl)
      : initialCandidateApiUrl(searchText, statusFilter);
    if (requestUrl && environmentPolicy.syntheticDataOnly) {
      const expected = initialCandidateApiUrl(searchText, statusFilter);
      const allowed = new Set(["$filter", "$select", "$orderby", "$count", "$skiptoken"]);
      if ([...url.searchParams.keys()].some((key) => !allowed.has(key)) ||
          url.searchParams.getAll("$skiptoken").length !== 1 ||
          !url.searchParams.get("$skiptoken")) {
        throw new Error("CANDIDATE_LIST_PAGING_RESPONSE_INVALID");
      }
      for (const key of ["$filter", "$select", "$orderby", "$count"]) {
        const values = url.searchParams.getAll(key);
        const expectedValues = expected.searchParams.getAll(key);
        if (values.length !== expectedValues.length ||
            values.some((value, index) => value !== expectedValues[index])) {
          throw new Error("CANDIDATE_LIST_PAGING_RESPONSE_INVALID");
        }
      }
    }
    if (environmentPolicy.syntheticDataOnly && !isCandidateCoreEnabled()) {
      throw new Error("CONSOLE_DATA_ACCESS_BLOCKED");
    }
    const response = await fetch(url.toString(), {
      method: "GET",
      credentials: "same-origin",
      headers: {
        Accept: "application/json",
        "OData-MaxVersion": "4.0",
        "OData-Version": "4.0",
        Prefer: `odata.maxpagesize=${CANDIDATE_PAGE_SIZE}`
      }
    });
    let data;
    try {
      data = await response.json();
    } catch {
      throw new Error("CANDIDATE_LIST_RESPONSE_INVALID");
    }
    if (!response.ok || !data || !Array.isArray(data.value) ||
        data.value.length > CANDIDATE_PAGE_SIZE ||
        (data["@odata.nextLink"] != null && typeof data["@odata.nextLink"] !== "string")) {
      throw new Error("CANDIDATE_LIST_REQUEST_REJECTED");
    }
    const total = data["@odata.count"] == null ? null : Number(data["@odata.count"]);
    if (total !== null && (!Number.isSafeInteger(total) || total < 0)) {
      throw new Error("CANDIDATE_LIST_RESPONSE_INVALID");
    }
    return {
      rows: data.value,
      totalCount: total,
      hasNextPage: Boolean(data["@odata.nextLink"]),
      nextRequest: data["@odata.nextLink"] || null
    };
  }

  function updateCandidatePagination() {
    const total = candidateTotalCount;
    const pageCount = total == null ? null : Math.ceil(total / CANDIDATE_PAGE_SIZE);
    $("candidate-page-info").textContent = total === 0
      ? "0 candidates"
      : pageCount == null
        ? `Page ${candidatePageNumber}`
        : `Page ${candidatePageNumber} of ${pageCount} (${total} candidates)`;
    $("candidate-previous-page").disabled =
      busy || candidatePageNavigationRequestId === candidateListRequestId ||
      candidatePageNumber <= 1 || !isCandidateCoreEnabled();
    $("candidate-next-page").disabled =
      busy || candidatePageNavigationRequestId === candidateListRequestId ||
      !candidateHasNextPage || !isCandidateCoreEnabled();
  }

  async function refreshCandidates({ resetPage = false } = {}) {
    if (!isCandidateCoreEnabled()) throw new Error("CONSOLE_DATA_ACCESS_BLOCKED");
    if (resetPage) {
      candidatePageNumber = 1;
      candidatePageRequests = [null];
      candidateTotalCount = null;
      candidateHasNextPage = false;
    }
    const requestId = ++candidateListRequestId;
    const searchText = $("candidate-search").value.trim();
    const statusFilter = $("candidate-status-filter").value;
    const pageRequest = candidatePageRequests[candidatePageNumber - 1] || null;
    updateCandidatePagination();
    setCandidateListLoading();
    let rendered = false;
    try {
      let page;
      try {
        page = environmentPolicy.candidateOperationMode === "SingleUserDev"
          ? await readSingleUserDevCandidatePage(searchText, statusFilter, candidatePageNumber)
          : await readNormalCandidatePage(searchText, statusFilter, pageRequest);
      } catch (error) {
        if (requestId !== candidateListRequestId) return false;
        if (environmentPolicy.allowed === true && environmentPolicy.syntheticDataOnly) {
          blockSyntheticQuery();
        }
        throw error;
      }
      if (requestId !== candidateListRequestId) return false;
      if (!isCandidateCoreEnabled()) throw new Error("CONSOLE_DATA_ACCESS_BLOCKED");
      requireSyntheticCandidates(page.rows);
      candidateHasNextPage = page.hasNextPage;
      if (page.totalCount !== null) candidateTotalCount = page.totalCount;
      if (environmentPolicy.candidateOperationMode !== "SingleUserDev") {
        if (page.nextRequest) candidatePageRequests[candidatePageNumber] = page.nextRequest;
        else candidatePageRequests.length = candidatePageNumber;
      }
      renderCandidateRows(page.rows.filter(isCandidateAllowedByDataMode));
      updateCandidatePagination();
      rendered = true;
      return true;
    } finally {
      if (requestId === candidateListRequestId && !rendered) {
        if (!candidateListInitialized) {
          setCandidateListMessage("Candidate data is unavailable.");
        } else {
          finishCandidateListLoading("Candidate list could not be refreshed.");
        }
      }
    }
  }

  function addDetailItem(container, label, value) {
    const wrapper = document.createElement("div");
    wrapper.className = "detail-item";
    const term = document.createElement("dt");
    term.textContent = label;
    const detail = document.createElement("dd");
    detail.textContent = value || "";
    wrapper.append(term, detail);
    container.appendChild(wrapper);
  }

  function addDetailLink(container, label, value) {
    const wrapper = document.createElement("div");
    wrapper.className = "detail-item";
    const term = document.createElement("dt");
    term.textContent = label;
    const detail = document.createElement("dd");
    if (typeof value === "string" && value) {
      try {
        const url = new URL(value);
        if (url.protocol === "https:" && !url.username && !url.password) {
          const link = document.createElement("a");
          link.href = url.href;
          link.textContent = url.href;
          link.target = "_blank";
          link.rel = "noopener noreferrer";
          detail.appendChild(link);
        } else {
          detail.textContent = value;
        }
      } catch {
        detail.textContent = value;
      }
    }
    wrapper.append(term, detail);
    container.appendChild(wrapper);
  }

  async function getLookupName(tableLogicalName, id) {
    if (!id) return "";
    const entityMetadata = await xrm().Utility.getEntityMetadata(tableLogicalName);
    const primaryName = entityMetadata.PrimaryNameAttribute;
    const record = await retrieveReferenceRecord(tableLogicalName, id.replace(/[{}]/g, ""),
      entityMetadata, `?$select=${primaryName}`, false);
    if (environmentPolicy.syntheticDataOnly && !isReferenceAllowedByDataMode(record[primaryName])) {
      blockSyntheticQuery();
      throw new Error("SYNTHETIC_REFERENCE_RESPONSE_INVALID");
    }
    return record[primaryName] || "";
  }

  async function renderCandidateDetails(candidate, generation = activityGeneration) {
    const details = $("candidate-details");
    const lookups = await Promise.all([
      getLookupName("os_sr_pos", candidate[TABLES.candidate.position]),
      getLookupName("os_sr_csrc", candidate[TABLES.candidate.source]),
      getLookupName("os_sr_ta", candidate[TABLES.candidate.assignedTa])
    ]);
    if (generation !== activityGeneration) return;
    $("detail-context").textContent = [candidate[TABLES.candidate.number], lookups[0],
      STATUS_LABELS[candidate[TABLES.candidate.status]] || "Unknown status"].filter(Boolean).join(" · ");
    details.replaceChildren();
    addDetailItem(details, "Candidate Number", candidate[TABLES.candidate.number]);
    addDetailItem(details, "Candidate Name", candidate[TABLES.candidate.name]);
    addDetailItem(details, "Email", candidate[TABLES.candidate.email]);
    addDetailItem(details, "Phone", candidate[TABLES.candidate.phone]);
    addDetailItem(details, "Status", "");
    details.lastElementChild.lastElementChild.appendChild(candidateStatusBadge(candidate, TABLES.candidate.status));
    addDetailItem(details, "Position", lookups[0]);
    addDetailItem(details, "Candidate Source", lookups[1]);
    addDetailItem(details, "Assigned TA", lookups[2]);
    addDetailLink(details, "Candidate CV URL", candidate[TABLES.candidate.cvUrl]);
    addDetailItem(details, "Owner", formatted(candidate, "_ownerid_value"));
    addDetailItem(details, "Created On", formatDate(candidate.createdon));
  }

  async function renderCallHistory(candidateId, generation = activityGeneration) {
    const c = TABLES.call;
    const rows = await retrieveAll(c.logicalName,
      `?$select=${[c.id, c.outcome, c.contactedAt, c.notes, c.reference].join(",")}` +
      `&$filter=${encodeURIComponent(relatedCandidateFilter(c, candidateId))}` +
      `&$orderby=${c.contactedAt} desc`);
    if (generation !== activityGeneration) return rows;
    const body = $("call-history-rows");
    body.replaceChildren();
    body.removeAttribute("aria-busy");
    if (!rows.length) {
      const row = document.createElement("tr");
      const cell = appendCell(row, "No call history.");
      cell.colSpan = 3;
      cell.className = "empty";
      body.appendChild(row);
      return rows;
    }
    for (const call of rows) {
      const row = document.createElement("tr");
      appendCell(row, formatDate(call[c.contactedAt]));
      appendCell(row, choiceLabel(call, c.outcome, OUTCOME_LABELS));
      appendCell(row, call[c.notes]).style.whiteSpace = "pre-wrap";
      body.appendChild(row);
    }
    return rows;
  }

  async function renderStatusHistory(candidateId, generation = activityGeneration) {
    const h = TABLES.history;
    const rows = await retrieveAll(h.logicalName,
      `?$select=${[h.id, h.previous, h.current, h.changedAt, h.reason, "createdon"].join(",")}` +
      `&$filter=${encodeURIComponent(relatedCandidateFilter(h, candidateId))}` +
      `&$orderby=${h.changedAt} desc`);
    if (generation !== activityGeneration) return rows;
    const body = $("status-history-rows");
    body.replaceChildren();
    body.removeAttribute("aria-busy");
    if (!rows.length) {
      const row = document.createElement("tr");
      const cell = appendCell(row, "No status history.");
      cell.colSpan = 4;
      cell.className = "empty";
      body.appendChild(row);
      return rows;
    }
    for (const history of rows) {
      const row = document.createElement("tr");
      appendCell(row, STATUS_LABELS[history[h.previous]] || String(history[h.previous] ?? ""));
      appendCell(row, STATUS_LABELS[history[h.current]] || String(history[h.current] ?? ""));
      appendCell(row, formatDate(history[h.changedAt] || history.createdon));
      appendCell(row, history[h.reason]);
      body.appendChild(row);
    }
    return rows;
  }

  async function renderSchedulingDetails(candidateId, generation = activityGeneration) {
    const interview = TABLES.interview;
    const rows = await retrieveAll(interview.logicalName,
      `?$select=${[interview.id, interview.round, interview.start, interview.end, interview.notes, interview.ta, interview.location, interview.result, interview.resultRecordedAt, interview.resultNotes, interview.status, interview.reason, interview.changedAt, "createdon"].join(",")}` +
      `&$filter=${encodeURIComponent(relatedCandidateFilter(interview, candidateId,
        `${interview.round} eq ${interview.round1}`))}` +
      `&$orderby=createdon desc`);
    if (generation !== activityGeneration) return rows;
    const body = $("schedule-history-rows");
    scheduleRows = rows;
    const activeSchedules = rows.filter(isActiveSchedule);
    const proposedSchedules = rows.filter((row) => row[interview.status] === SCHEDULE_STATUS.proposed);
    const unknownScheduleStates = rows.some((row) => !isKnownScheduleState(row));
    selectedSchedule = activeSchedules.length === 1 ? activeSchedules[0] : null;
    proposedSchedule = proposedSchedules.length === 1 ? proposedSchedules[0] : null;
    if (!rows.length) {
      body.replaceChildren();
      body.removeAttribute("aria-busy");
      const row = document.createElement("tr");
      const cell = appendCell(row, "No Round 1 schedule.");
      cell.colSpan = 12;
      cell.className = "empty";
      body.appendChild(row);
    } else {
      const names = await Promise.all(rows.map((schedule) => Promise.all([
        getLookupName("os_sr_ta", schedule[interview.ta]),
        getLookupName("os_sr_loc", schedule[interview.location])
      ])));
      if (generation !== activityGeneration) return rows;
      body.replaceChildren();
      body.removeAttribute("aria-busy");
      rows.forEach((schedule, index) => {
        const row = document.createElement("tr");
        appendCell(row, choiceLabel(schedule, interview.round, { [interview.round1]: "Round 1" }));
        appendCell(row, names[index][0]);
        appendCell(row, `${formatDate(schedule[interview.start])} – ${formatDate(schedule[interview.end])}`);
        appendCell(row, names[index][1]);
        appendCell(row, scheduleStatusLabel(schedule));
        appendCell(row, formatDate(schedule[interview.changedAt]));
        appendCell(row, schedule[interview.notes]);
        appendCell(row, schedule[interview.reason]);
        appendCell(row, formatDate(schedule.createdon));
        appendCell(row, choiceLabel(schedule, interview.result, INTERVIEW_RESULT_LABELS) || "Pending");
        appendCell(row, formatDate(schedule[interview.resultRecordedAt]));
        appendCell(row, schedule[interview.resultNotes]);
        body.appendChild(row);
      });
      if (activeSchedules.length > 1 || proposedSchedules.length > 1 || unknownScheduleStates) {
        const warning = document.createElement("tr");
        const cell = appendCell(warning, "Schedule state is ambiguous. No scheduling action is available until the records are reconciled.");
        cell.colSpan = 12;
        cell.className = "empty";
        body.appendChild(warning);
      }
    }
    return rows;
  }

  function updateCandidateScheduleActions(candidateId) {
    const interview = TABLES.interview;
    const activeSchedules = scheduleRows.filter(isActiveSchedule);
    const proposedSchedules = scheduleRows.filter((row) => row[interview.status] === SCHEDULE_STATUS.proposed);
    const unknownScheduleStates = scheduleRows.some((row) => !isKnownScheduleState(row));
    const canSchedule = selectedCandidate &&
      selectedCandidate[TABLES.candidate.status] === STATUS.waitingManualScheduling &&
      isCandidateAllowedByDataMode(selectedCandidate) &&
      activeSchedules.length === 0 &&
      proposedSchedules.length <= 1 &&
      !unknownScheduleStates;
    $("schedule-round1-button").hidden = !canSchedule;
    $("schedule-round1-button").disabled = busy || !canSchedule ||
      scheduleRetryBlockedCandidates.has(candidateId.toLowerCase());
    const canRecord = selectedCandidate &&
      selectedCandidate[TABLES.candidate.status] === STATUS.round1Scheduled &&
      isCandidateAllowedByDataMode(selectedCandidate) &&
      activeSchedules.length === 1 &&
      proposedSchedules.length === 0 &&
      !unknownScheduleStates &&
      isPendingInterviewResult(selectedSchedule) &&
      !scheduleRetryBlockedCandidates.has(candidateId.toLowerCase()) &&
      !resultRetryBlockedCandidates.has(candidateId.toLowerCase());
    $("record-interview-result-button").hidden = !canRecord;
    $("record-interview-result-button").disabled = busy || !canRecord;
    if (canRecord) {
      $("record-interview-result-button").removeAttribute("title");
    } else if (resultRetryBlockedCandidates.has(candidateId.toLowerCase())) {
      $("record-interview-result-button").title = "A previous submission needs authoritative reconciliation before another action; reload alone does not confirm the outcome.";
    } else {
      $("record-interview-result-button").removeAttribute("title");
    }
    if (selectedSchedule) {
      $("schedule-round1-button").title = "An active Round 1 schedule already exists.";
    } else if (scheduleRetryBlockedCandidates.has(candidateId.toLowerCase())) {
      $("schedule-round1-button").title = "A previous submission needs authoritative reconciliation before retrying; reload alone does not confirm the outcome.";
    } else {
      $("schedule-round1-button").removeAttribute("title");
    }
    const canManage = Boolean(selectedCandidate &&
      selectedCandidate[TABLES.candidate.status] === STATUS.round1Scheduled &&
      isCandidateAllowedByDataMode(selectedCandidate) &&
      activeSchedules.length === 1 &&
      proposedSchedules.length === 0 &&
      !unknownScheduleStates &&
      !scheduleRetryBlockedCandidates.has(candidateId.toLowerCase()) &&
      !resultRetryBlockedCandidates.has(candidateId.toLowerCase()) &&
      isPendingInterviewResult(selectedSchedule));
    $("reschedule-round1-button").hidden = !canManage;
    $("cancel-round1-button").hidden = !canManage;
    $("reschedule-round1-button").disabled = busy || !canManage;
    $("cancel-round1-button").disabled = busy || !canManage;
  }

  function activityContainer() {
    if (!activitySection) {
      activitySection = document.createElement("section");
      activitySection.className = "activity-timeline";
      activitySection.setAttribute("aria-labelledby", "activity-heading");
      const heading = document.createElement("h3");
      heading.id = "activity-heading";
      heading.textContent = "Activity timeline";
      const content = document.createElement("div");
      content.className = "activity-timeline__content";
      content.setAttribute("role", "status");
      activitySection.append(heading, content);
      $("activity-mount").appendChild(activitySection);
    }
    return activitySection.lastElementChild;
  }

  function setActivityMessage(message, loading = false) {
    const content = activityContainer();
    content.textContent = message;
    if (loading) {
      content.setAttribute("aria-busy", "true");
      content.appendChild(createLoadingSkeleton("loading-skeleton--history"));
    } else {
      content.removeAttribute("aria-busy");
    }
  }

  function renderActivityTimeline(calls, history, schedules) {
    const events = [];
    function add(timestamp, type, label) {
      if (typeof timestamp !== "string" || !timestamp.trim()) return;
      const time = Date.parse(timestamp);
      if (!Number.isFinite(time)) return;
      events.push({ timestamp, time, type, label });
    }
    const c = TABLES.call, h = TABLES.history, i = TABLES.interview;
    for (const call of calls) {
      add(call[c.contactedAt], "call", `Call: ${choiceLabel(call, c.outcome, OUTCOME_LABELS) || "Unknown outcome"}`);
    }
    for (const entry of history) {
      const previous = choiceLabel(entry, h.previous, STATUS_LABELS) || "Unknown";
      const current = choiceLabel(entry, h.current, STATUS_LABELS) || "Unknown";
      add(entry[h.changedAt] || entry.createdon, "status", `Status: ${previous} → ${current}`);
    }
    for (const schedule of schedules) {
      add(schedule.createdon, "interview", "Round 1 schedule record created");
      add(schedule[i.changedAt], "interview", `Round 1 schedule state: ${scheduleStatusLabel(schedule) || "Unknown"}`);
      if (schedule[i.result] != null && schedule[i.result] !== INTERVIEW_RESULT.pending) {
        add(schedule[i.resultRecordedAt], "interview",
          `Round 1 result: ${choiceLabel(schedule, i.result, INTERVIEW_RESULT_LABELS) || "Unknown"}`);
      }
    }
    events.sort((a, b) => b.time - a.time);
    const content = activityContainer();
    content.removeAttribute("aria-busy");
    content.replaceChildren();
    if (!events.length) {
      content.textContent = "No dated activity available.";
      return;
    }
    const list = document.createElement("ol");
    list.className = "activity-timeline__list";
    for (const event of events) {
      const item = document.createElement("li");
      item.className = `activity-timeline__item activity-timeline__item--${event.type}`;
      const label = document.createElement("span");
      label.className = "activity-timeline__label";
      label.textContent = event.label;
      const time = document.createElement("time");
      time.className = "activity-timeline__time";
      time.dateTime = event.timestamp;
      time.textContent = formatDate(event.timestamp);
      item.append(label, time);
      list.appendChild(item);
    }
    content.appendChild(list);
  }

  function isActiveSchedule(schedule) {
    const status = schedule && schedule[TABLES.interview.status];
    return status == null || status === SCHEDULE_STATUS.scheduled;
  }

  function isKnownScheduleState(schedule) {
    const status = schedule && schedule[TABLES.interview.status];
    return status == null || Object.values(SCHEDULE_STATUS).includes(status);
  }

  function scheduleStatusLabel(schedule) {
    const status = schedule[TABLES.interview.status];
    return status == null
      ? "ACTIVE / SCHEDULED"
      : (SCHEDULE_STATUS_LABELS[status] ||
        choiceLabel(schedule, TABLES.interview.status, SCHEDULE_STATUS_LABELS));
  }

  function canManageSchedule() {
    return Boolean(selectedCandidate &&
      selectedCandidate[TABLES.candidate.status] === STATUS.round1Scheduled &&
      isCandidateAllowedByDataMode(selectedCandidate) &&
      scheduleRows.filter(isActiveSchedule).length === 1 &&
      !scheduleRows.some((row) => !isKnownScheduleState(row)) &&
      !scheduleRows.some((row) => row[TABLES.interview.status] === SCHEDULE_STATUS.proposed) &&
      selectedSchedule &&
      !scheduleRetryBlockedCandidates.has(selectedCandidate[TABLES.candidate.id].toLowerCase()) &&
      !resultRetryBlockedCandidates.has(selectedCandidate[TABLES.candidate.id].toLowerCase()) &&
      isPendingInterviewResult(selectedSchedule));
  }

  function clearCandidateDetail(preserveCallDraft = false) {
    if (!preserveCallDraft) {
      $("call-form").reset();
      callDraftCandidateId = null;
    }
    selectedCandidate = null;
    selectedSchedule = null;
    proposedSchedule = null;
    scheduleRows = [];
    invalidateRound1Availability(true);
    $("candidate-details").replaceChildren();
    finishDetailLoading();
    $("detail-heading").textContent = "Candidate";
    $("detail-context").textContent = "";
    $("recruitment-progress").replaceChildren();
    $("call-unavailable").hidden = true;
    $("call-summary").textContent = "";
    delete $("detail-panel").dataset.stage;
    $("call-candidate-label").textContent = "";
    $("booking-context-details").replaceChildren();
    if ($("booking-context").open) $("booking-context").close();
    for (const id of ["open-booking-context", "edit-candidate-button", "call-entry-panel",
      "waiting-status-button", "schedule-round1-button", "record-interview-result-button",
      "reschedule-round1-button", "cancel-round1-button",
      "edit-candidate-panel", "interview-result-panel", "cancellation-panel"]) {
      $(id).hidden = true;
    }
    for (const id of ["submit-call", "waiting-status-button", "schedule-round1-button",
      "record-interview-result-button", "reschedule-round1-button", "cancel-round1-button",
      "save-interview-result", "confirm-cancellation"]) {
      $(id).disabled = true;
    }
    schedulingPanel.hidden = true;
    schedulingControl("save-schedule").disabled = true;
  }

  function renderRecruitmentProgress(status) {
    const stages = ["Candidate", "Contact", "Scheduling", "Interview", "Result"];
    const currentByStatus = {
      [STATUS.needCall]: 1,
      [STATUS.answered]: 1,
      [STATUS.waitingManualScheduling]: 2,
      [STATUS.round1Scheduled]: 3,
      [STATUS.offerExtended]: 4,
      [STATUS.candidateFailed]: 4
    };
    const current = currentByStatus[status];
    const progress = $("recruitment-progress");
    progress.replaceChildren();
    for (const [index, label] of stages.entries()) {
      const step = document.createElement("li");
      const state = current === undefined ? "Unknown" :
        index < current ? "Completed" : index === current ? "Current" : "Pending";
      step.className = `recruitment-step recruitment-step--${state.toLowerCase()}`;
      if (state === "Current") step.setAttribute("aria-current", "step");
      step.textContent = `${state === "Completed" ? "✓ " : ""}${label} — ${state}`;
      if (index === current) step.textContent += `: ${STATUS_LABELS[status]}`;
      progress.appendChild(step);
    }
  }

  async function openCandidate(candidateId) {
    const generation = ++activityGeneration;
    candidateDetailTargetId = candidateId;
    hideNotice();
    clearCandidateDetail(callDraftCandidateId === candidateId);
    callDraftCandidateId = candidateId;
    $("candidate-list-panel").hidden = true;
    $("open-create-candidate").hidden = true;
    $("detail-panel").hidden = false;
    $("detail-heading").textContent = "Loading candidate…";
    setDetailLoading();
    $("detail-heading").focus();
    setHistoryMessage("Loading history…");
    setActivityMessage("Loading activity…", true);
    try {
      const candidate = await retrieveCandidateRecord(candidateId);
      if (generation !== activityGeneration) return false;
      if (!isCandidateAllowedByDataMode(candidate)) throw new Error("CONSOLE_CANDIDATE_NOT_AVAILABLE");
      $("detail-heading").textContent = candidate[TABLES.candidate.name] || "Candidate";
      $("detail-panel").hidden = false;
      renderCandidateRows(currentRows);
      const [, calls, history, schedules] = await Promise.all([
        renderCandidateDetails(candidate, generation),
        renderCallHistory(candidateId, generation),
        renderStatusHistory(candidateId, generation),
        renderSchedulingDetails(candidateId, generation)
      ]);
      if (generation !== activityGeneration) return false;
      finishDetailLoading("Candidate details loaded.");
      selectedCandidate = candidate;
      $("edit-candidate-button").hidden = false;
      const callAllowed = canRecordCall(candidate[TABLES.candidate.status]);
      $("call-entry-panel").hidden = !callAllowed;
      $("call-unavailable").hidden = callAllowed;
      const status = candidate[TABLES.candidate.status];
      $("detail-panel").dataset.stage = status === STATUS.waitingManualScheduling ? "scheduling" :
        status === STATUS.round1Scheduled ? "interview" :
        status === STATUS.offerExtended || status === STATUS.candidateFailed ? "result" : "contact";
      if (!callAllowed) {
        const latestCall = calls[0];
        $("call-summary").textContent = latestCall
          ? `Latest recorded call: ${choiceLabel(latestCall, TABLES.call.outcome, OUTCOME_LABELS)} · ${formatDate(latestCall[TABLES.call.contactedAt])}`
          : "No recorded call history available.";
      }
      renderRecruitmentProgress(candidate[TABLES.candidate.status]);
      $("call-candidate-label").textContent =
        `${candidate[TABLES.candidate.number] || ""} ${candidate[TABLES.candidate.name] || ""}`.trim();
      $("submit-call").disabled = busy || !callAllowed ||
        callRetryBlockedCandidates.has(candidateId.toLowerCase());
      const canMoveToWaiting = candidate[TABLES.candidate.status] === STATUS.answered;
      $("waiting-status-button").hidden = !canMoveToWaiting;
      $("waiting-status-button").disabled = busy || !canMoveToWaiting;
      updateCandidateScheduleActions(candidateId);
      renderCandidateRows(currentRows);
      renderActivityTimeline(calls, history, schedules);
      $("open-booking-context").hidden = referenceMode !== "NORMAL" || environmentPolicy.syntheticDataOnly;
      $("interview-result-panel").hidden = true;
      $("detail-panel").scrollIntoView({ behavior: "smooth", block: "start" });
      return true;
    } catch {
      if (generation !== activityGeneration) return false;
      activityGeneration++;
      clearCandidateDetail(true);
      setHistoryMessage("History could not be loaded.");
      setActivityMessage("Activity could not be loaded.");
      logSafeFailure("DEV_DIRECT_WRITE_CANDIDATE_DETAIL_READ_FAILED");
      showNotice("Candidate details could not be loaded. Refresh and try again.", true);
      return false;
    }
  }

  async function reconcileAfterFailure(candidateId) {
    let reconciled = true;
    try {
      if (await refreshCandidates() === false) throw new Error("CANDIDATE_LIST_REFRESH_SUPERSEDED");
    } catch (error) {
      reconciled = false;
      logSafeFailure("DEV_DIRECT_WRITE_RECONCILIATION_FAILED", error);
    }
    const id = candidateId || (selectedCandidate && selectedCandidate[TABLES.candidate.id]);
    if (reconciled && id && !(await openCandidate(id))) reconciled = false;
    if (!reconciled && id && (String(candidateDetailTargetId || "").toLowerCase() === id.toLowerCase() ||
        (selectedCandidate && String(selectedCandidate[TABLES.candidate.id] || "").toLowerCase() === id.toLowerCase()))) {
      activityGeneration++;
      clearCandidateDetail(true);
    }
    return reconciled;
  }

  function addOption(select, value, label) {
    const option = document.createElement("option");
    option.value = value;
    option.textContent = label;
    select.appendChild(option);
  }

  function setLookupPlaceholder(select, label) {
    select.replaceChildren();
    addOption(select, "", label);
  }

  function referenceXrm() {
    if (referenceMode !== "NORMAL") return xrm();
    // Native Dataverse reads enforce the signed-in caller's table and row permissions.
    if (resolveEnvironmentPolicy().allowed !== true) throw new Error("REFERENCE_CONTEXT_REJECTED");
    currentUserId();
    const service = window.parent && window.parent.Xrm || window.Xrm;
    if (!service || !service.WebApi || !service.Utility) {
      throw new Error("REFERENCE_DATA_SERVICES_UNAVAILABLE");
    }
    return service;
  }

  async function readNormalReferenceRecords(tableName, query, entitySetName) {
    if (referenceMode !== "NORMAL" || !SINGLE_USER_DEV_REFERENCE_SCOPE_KEYS[tableName]) {
      throw new Error("NORMAL_REFERENCE_TABLE_REJECTED");
    }
    const rows = [];
    const generation = referenceGeneration;
    const visited = new Set();
    let next = query;
    while (next) {
      if (visited.has(next)) throw new Error("REFERENCE_PAGING_RESPONSE_INVALID");
      visited.add(next);
      const response = await referenceXrm().WebApi.retrieveMultipleRecords(tableName, next);
      if (generation !== referenceGeneration || referenceMode !== "NORMAL") {
        throw new Error("REFERENCE_REQUEST_SUPERSEDED");
      }
      if (!response || !Array.isArray(response.entities)) throw new Error("REFERENCE_RESPONSE_INVALID");
      rows.push(...response.entities);
      if (response.nextLink && typeof response.nextLink !== "string") {
        throw new Error("REFERENCE_PAGING_RESPONSE_INVALID");
      }
      next = response.nextLink || "";
      if (next && !next.startsWith("?")) {
        const url = new URL(next, globalContext().getClientUrl());
        const expected = new URL(globalContext().getClientUrl());
        if (url.origin !== expected.origin ||
            !new RegExp(`^/api/data/v9\\.[012]/${filterAttribute(entitySetName)}$`).test(url.pathname)) {
          throw new Error("REFERENCE_PAGING_RESPONSE_INVALID");
        }
        next = url.search;
        if (!next) throw new Error("REFERENCE_PAGING_RESPONSE_INVALID");
      }
    }
    return rows;
  }

  function getSingleUserDevReferenceId(tableName) {
    const key = SINGLE_USER_DEV_REFERENCE_SCOPE_KEYS[tableName];
    const policy = window.BsoRsCandidateConsolePolicy;
    const scope = policy && typeof policy.getSyntheticScope === "function"
      ? policy.getSyntheticScope()
      : null;
    if (!key || !scope || !scope[key]) {
      throw new Error("SINGLE_USER_DEV_REFERENCE_SCOPE_UNAVAILABLE");
    }
    return normalizeGuid(scope[key]);
  }

  async function loadLookupOptions(tableName, selectIds, emptyLabels) {
    const ids = Array.isArray(selectIds) ? selectIds : [selectIds];
    const labels = Array.isArray(emptyLabels) ? emptyLabels : ids.map(() => emptyLabels);
    if (ids.length !== labels.length) throw new Error("REFERENCE_SELECTOR_CONFIGURATION_INVALID");
    const lookupSelect = (id) => id === "scheduling-ta" || id === "scheduling-location"
      ? schedulingControl(id) : $(id);
    const selects = ids.map(lookupSelect);
    const generation = referenceGeneration;
    const mode = referenceMode;
    const request = {};
    selects.forEach((select) => referenceRequests.set(select, request));
    const isCurrent = () => generation === referenceGeneration && mode === referenceMode &&
      selects.every((select) => referenceRequests.get(select) === request && lookupSelect(select.id) === select);
    const previousValues = selects.map((select) => select.value);
    selects.forEach((select) => {
      select.disabled = true;
      select.setAttribute("aria-busy", "true");
      setLookupPlaceholder(select, "Loading options...");
    });
    try {
      const metadata = await referenceXrm().Utility.getEntityMetadata(tableName);
      if (!isCurrent()) return;
      const primaryId = metadata.PrimaryIdAttribute;
      const primaryName = metadata.PrimaryNameAttribute;
      if (!primaryId || !primaryName || !metadata.EntitySetName) {
        throw new Error("CANDIDATE_REFERENCE_METADATA_INVALID");
      }
      const roomFilter = requiresTrustedScheduleAvailability() && tableName === "os_sr_loc"
        ? " and os_sr_loc_rmeml ne null" : "";
      const filter = referenceScope(`statecode eq 0${roomFilter}`, primaryName);
      filterAttribute(primaryId);
      filterAttribute(primaryName);
      const query = `?$select=${primaryId},${primaryName},statecode` +
        `&$filter=${encodeURIComponent(filter)}&$orderby=${primaryName} asc,${primaryId} asc`;
      const rows = referenceMode === "NORMAL"
        ? await readNormalReferenceRecords(tableName, query, metadata.EntitySetName)
        : await retrieveAll(tableName, query);
      if (!isCurrent()) return;
      const expectedId = referenceMode !== "NORMAL" && environmentPolicy.candidateOperationMode === "SingleUserDev"
        ? getSingleUserDevReferenceId(tableName).toLowerCase()
        : null;
      const normalizedRows = rows.map((row) => {
        const id = normalizeGuid(row && row[primaryId]).toLowerCase();
        const label = row && row[primaryName];
        if (row.statecode !== 0 || typeof label !== "string" || !label.trim() ||
            !isReferenceAllowedByDataMode(label) || (expectedId && id !== expectedId)) {
          throw new Error("CANDIDATE_REFERENCE_OPTION_INVALID");
        }
        return { id, label };
      });
      if (new Set(normalizedRows.map((row) => row.id)).size !== normalizedRows.length) {
        throw new Error("CANDIDATE_REFERENCE_OPTION_DUPLICATED");
      }
      if (referenceMode !== "NORMAL" && environmentPolicy.candidateOperationMode === "SingleUserDev" &&
          (normalizedRows.length !== 1 || normalizedRows[0].id !== expectedId)) {
        throw new Error("SINGLE_USER_DEV_REFERENCE_RESPONSE_INVALID");
      }
      selects.forEach((select, index) => {
        setLookupPlaceholder(select, normalizedRows.length
          ? labels[index]
          : `No active ${REFERENCE_OPTION_LABELS[tableName] || "reference"} records found`);
        for (const row of normalizedRows) addOption(select, row.id, row.label);
        if (expectedId) select.value = expectedId;
        else if (normalizedRows.some((row) => row.id === previousValues[index])) {
          select.value = previousValues[index];
        }
        select.disabled = normalizedRows.length === 0;
        select.removeAttribute("aria-busy");
      });
    } catch (error) {
      if (!isCurrent()) return;
      selects.forEach((select) => {
        setLookupPlaceholder(select, "Options unavailable; use Refresh reference options to retry");
        select.removeAttribute("aria-busy");
      });
      throw error;
    }
  }

  async function refreshReferenceOptions() {
    const generation = ++referenceGeneration;
    referencesReady = false;
    const results = await Promise.allSettled([
      loadLookupOptions("os_sr_pos", ["candidate-position", "edit-candidate-position"],
        ["No position selected", "No position selected"]),
      loadLookupOptions("os_sr_csrc", ["candidate-source", "edit-candidate-source"],
        ["No source selected", "No source selected"]),
      loadLookupOptions("os_sr_ta",
        ["candidate-assigned-ta", "edit-candidate-assigned-ta", "scheduling-ta"],
        ["No TA assigned", "No TA assigned", "Select interviewer"]),
      referenceMode === "NORMAL" && environmentPolicy.syntheticDataOnly
        ? Promise.resolve()
        : loadLookupOptions("os_sr_loc", "scheduling-location",
          requiresTrustedScheduleAvailability() ? "Select meeting room" : "Select location")
    ]);
    if (generation !== referenceGeneration) return;
    const failures = results.filter((result) => result.status === "rejected");
    failures.forEach((result) => logSafeFailure("REFERENCE_OPTIONS_LOAD_FAILED", result.reason));
    if (failures.length) throw new Error("REFERENCE_OPTIONS_LOAD_FAILED");
    referencesReady = true;
  }

  function requiresTrustedScheduleAvailability() {
    return referenceMode === "NORMAL" || environmentPolicy.syntheticDataOnly === false ||
      environmentPolicy.candidateOperationMode === "BsoSynthetic";
  }

  function canRequestRound1Availability() {
    return round1Availability.availabilityRequestEnabled || round1Availability.providerOperational;
  }

  function round1GridIntervals(date) {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) return [];
    const localNoon = new Date(`${date}T12:00:00+07:00`);
    if (!Number.isFinite(localNoon.getTime()) || localNoon.toISOString().slice(0, 10) !== date ||
        [0, 6].includes(localNoon.getUTCDay())) return [];
    const intervals = [];
    for (let minutes = 9 * 60; minutes < 17 * 60; minutes += 30) {
      const startHour = String(Math.floor(minutes / 60)).padStart(2, "0");
      const startMinute = String(minutes % 60).padStart(2, "0");
      const endMinutes = minutes + 30;
      const endHour = String(Math.floor(endMinutes / 60)).padStart(2, "0");
      const endMinute = String(endMinutes % 60).padStart(2, "0");
      const start = new Date(`${date}T${startHour}:${startMinute}:00+07:00`);
      const end = new Date(`${date}T${endHour}:${endMinute}:00+07:00`);
      intervals.push({
        startUtc: start.toISOString(),
        endUtc: end.toISOString(),
        startLabel: `${startHour}:${startMinute}`,
        endLabel: `${endHour}:${endMinute}`
      });
    }
    return intervals;
  }

  function renderRound1SlotGrid() {
    const grid = schedulingControl("scheduling-slot-grid");
    const selectedStart = schedulingControl("scheduling-slot").value;
    const intervals = round1GridIntervals(schedulingControl("scheduling-date").value);
    const state = round1Availability.state;
    const evidence = round1Availability.evidence;
    const hasCurrentEvidence = state === ROUND1_AVAILABILITY_STATE.available &&
      canRequestRound1Availability() && evidence &&
      evidence.coverageStatus === "Complete" && evidence.providerStatus === "VerifiedFreeBusy" &&
      Date.parse(evidence.expiresAtUtc) > Date.now();
    const buttons = intervals.map((interval) => {
      const slot = hasCurrentEvidence && Array.isArray(evidence.slots)
        ? evidence.slots.find((item) => item.startUtc === interval.startUtc && item.endUtc === interval.endUtc)
        : null;
      const slotState = [
        ROUND1_AVAILABILITY_STATE.waitingForInputs, ROUND1_AVAILABILITY_STATE.pending,
        ROUND1_AVAILABILITY_STATE.failed, ROUND1_AVAILABILITY_STATE.busy,
        ROUND1_AVAILABILITY_STATE.providerUnavailable
      ].includes(state)
        ? state
        : slot ? ROUND1_AVAILABILITY_STATE.available : ROUND1_AVAILABILITY_STATE.unknown;
      const button = document.createElement("button");
      button.type = "button";
      button.className = "round1-slot";
      button.dataset.state = slotState.toLowerCase();
      button.textContent = `${interval.startLabel} - ${interval.endLabel} (${slotState})`;
      button.disabled = slotState !== ROUND1_AVAILABILITY_STATE.available || busy;
      button.setAttribute("aria-pressed", String(selectedStart === interval.startUtc));
      button.addEventListener("click", () => {
        if (button.disabled || !slot) return;
        schedulingControl("scheduling-slot").value = slot.startUtc;
        selectRound1Slot(slot.startUtc);
        renderRound1SlotGrid();
      });
      return button;
    });
    grid.replaceChildren(...buttons);
  }

  function selectedRound1InterviewType() {
    if (schedulingControl("scheduling-interview-type-online").checked) return "online";
    if (schedulingControl("scheduling-interview-type-offline").checked) return "offline";
    return "";
  }

  function setRound1AvailabilityState(state, message) {
    if (!Object.values(ROUND1_AVAILABILITY_STATE).includes(state)) {
      throw new Error("ROUND1_AVAILABILITY_STATE_INVALID");
    }
    round1Availability.state = state;
    const status = schedulingControl("scheduling-availability-status");
    status.dataset.state = state.toLowerCase();
    status.textContent = message;
    renderRound1SlotGrid();
  }

  function isManualRound1Scheduling() {
    return requiresTrustedScheduleAvailability() && schedulingControl("scheduling-method").value === "manual";
  }

  function manualRound1Selection() {
    const selection = {};
    const messages = [];
    const interviewType = selectedRound1InterviewType();
    if (interviewType !== "offline") {
      messages.push(interviewType === "online"
        ? "Online scheduling is unavailable until its data-model and API contracts are approved."
        : "Select Online or Offline.");
    }
    for (const [key, value, label] of [
      ["candidateId", selectedCandidate && selectedCandidate[TABLES.candidate.id], "Candidate"],
      ["taId", schedulingControl("scheduling-ta").value, "Interviewer / TA"]
    ]) {
      try {
        const id = normalizeGuid(value).toLowerCase();
        if (id === "00000000-0000-0000-0000-000000000000") messages.push(`Select a valid ${label}.`);
        else selection[key] = id;
      } catch (error) {
        if (error.message !== "DEV_DIRECT_WRITE_INVALID_RECORD_REFERENCE") throw error;
        messages.push(`Select a valid ${label}.`);
      }
    }
    if (interviewType === "offline") {
      try {
        const roomId = normalizeGuid(schedulingControl("scheduling-location").value).toLowerCase();
        if (roomId === "00000000-0000-0000-0000-000000000000") messages.push("Select a valid Meeting Room.");
        else selection.roomId = roomId;
      } catch (error) {
        if (error.message !== "DEV_DIRECT_WRITE_INVALID_RECORD_REFERENCE") throw error;
        messages.push("Select a valid Meeting Room.");
      }
    }
    const date = schedulingControl("scheduling-date").value;
    const midnight = new Date(`${date}T00:00:00+07:00`);
    const validDate = /^\d{4}-\d{2}-\d{2}$/.test(date) && Number.isFinite(midnight.getTime()) &&
      new Date(midnight.getTime() + 7 * 3600000).toISOString().slice(0, 10) === date;
    if (!validDate) messages.push("Enter a valid Interview Date.");
    const times = ["scheduling-time", "scheduling-end-time"].map((id, index) => {
      const time = schedulingControl(id).value;
      if (!/^(?:[01]\d|2[0-3]):[0-5]\d$/.test(time)) {
        messages.push(`Enter a valid ${index === 0 ? "Start" : "End"} Time.`);
        return null;
      }
      return validDate ? new Date(`${date}T${time}:00+07:00`) : null;
    });
    if (times[0] && times[0].getTime() <= Date.now()) {
      messages.push("Start Time must be in the future in SE Asia Standard Time (UTC+07:00).");
    }
    if (times[0] && times[1] && times[1] <= times[0]) messages.push("End Time must be later than Start Time.");
    if (messages.length) {
      const error = new Error("MANUAL_SCHEDULE_INPUT_INVALID");
      error.validationMessages = messages;
      throw error;
    }
    return { ...selection, actorId: currentUserId().toLowerCase(), date,
      startUtc: times[0].toISOString(), endUtc: times[1].toISOString() };
  }

  function round1SchedulingMethodChanged() {
    if (!requiresTrustedScheduleAvailability()) return;
    invalidateRound1Availability();
    const manual = isManualRound1Scheduling();
    schedulingControl("save-schedule").textContent = manual ? "Save Manual Schedule" : "Save Schedule";
    for (const id of ["scheduling-time", "scheduling-end-time"]) {
      schedulingControl(`${id}-field`).hidden = !manual;
      schedulingControl(id).required = manual;
      schedulingControl(id).disabled = busy || !manual;
    }
    schedulingControl("scheduling-manual-warning").hidden = !manual;
    schedulingControl("scheduling-availability").hidden = manual;
    schedulingControl("scheduling-slot-field").hidden = manual;
    schedulingControl("scheduling-slot").required = !manual;
    round1SelectionChanged();
  }

  function invalidateRound1Availability(resetCapabilities = false, preserveManualTimes = false) {
    round1Availability.generation++;
    round1Availability.checking = false;
    round1Availability.evidence = null;
    round1Availability.correlationId = null;
    round1Availability.state = ROUND1_AVAILABILITY_STATE.idle;
    if (resetCapabilities) {
      round1Availability.capabilityGeneration++;
      round1Availability.providerOperational = false;
      round1Availability.availabilityRequestEnabled = false;
      round1Availability.manualSchedulingOperational = false;
    }
    window.clearTimeout(round1Availability.expiryTimer);
    round1Availability.expiryTimer = null;
    window.clearTimeout(round1Availability.debounceTimer);
    round1Availability.debounceTimer = null;
    if (!preserveManualTimes) {
      for (const id of ["scheduling-time", "scheduling-end-time"]) schedulingControl(id).value = "";
    }
    schedulingControl("scheduling-slot").value = "";
    schedulingControl("scheduling-slot").disabled = true;
    schedulingControl("save-schedule").disabled = true;
    schedulingControl("scheduling-availability-status").dataset.state = ROUND1_AVAILABILITY_STATE.idle.toLowerCase();
    renderRound1SlotGrid();
  }

  function round1Selection() {
    if (!selectedCandidate || scheduleMode === "reschedule") throw new Error("AVAILABILITY_CANDIDATE_INVALID");
    const interviewType = selectedRound1InterviewType();
    if (interviewType !== "online" && interviewType !== "offline")
      throw new Error("AVAILABILITY_INTERVIEW_TYPE_INVALID");
    const date = schedulingControl("scheduling-date").value;
    const start = new Date(`${date}T09:00:00+07:00`);
    const end = new Date(`${date}T17:00:00+07:00`);
    if (!/^\d{4}-\d{2}-\d{2}$/.test(date) || Number.isNaN(start.getTime()) ||
        new Date(start.getTime() + 7 * 3600000).toISOString().slice(0, 10) !== date) {
      throw new Error("AVAILABILITY_DATE_INVALID");
    }
    return {
      candidateId: normalizeGuid(selectedCandidate[TABLES.candidate.id]).toLowerCase(),
      actorId: currentUserId().toLowerCase(),
      roomId: interviewType === "online" ? "00000000-0000-0000-0000-000000000000"
        : normalizeGuid(schedulingControl("scheduling-location").value).toLowerCase(),
      taId: normalizeGuid(schedulingControl("scheduling-ta").value).toLowerCase(), date, interviewType,
      startUtc: start.toISOString(), endUtc: end.toISOString()
    };
  }

  function selectedDisplayedRound1Slot() {
    const evidence = round1Availability.evidence;
    if (!canRequestRound1Availability() || round1Availability.checking || !evidence ||
        evidence.coverageStatus !== "Complete" || evidence.providerStatus !== "VerifiedFreeBusy" ||
        Date.parse(evidence.expiresAtUtc) <= Date.now()) return null;
    try {
      const current = round1Selection();
      if (["candidateId", "actorId", "roomId", "taId", "date"].some((key) => current[key] !== evidence[key])) return null;
      return evidence.slots.find((slot) => slot.startUtc === schedulingControl("scheduling-slot").value &&
        Date.parse(slot.startUtc) > Date.now()) || null;
    } catch (error) {
      if (error.message !== "DEV_DIRECT_WRITE_INVALID_RECORD_REFERENCE" && !error.message.startsWith("AVAILABILITY_")) throw error;
      return null;
    }
  }

  function selectedVerifiedRound1Slot() {
    return round1Availability.providerOperational ? selectedDisplayedRound1Slot() : null;
  }

  function updateRound1AvailabilityControls() {
    const type = selectedRound1InterviewType();
    const trustedSummary = requiresTrustedScheduleAvailability();
    const manualSummary = !trustedSummary || isManualRound1Scheduling();
    const date = schedulingControl("scheduling-date").value;
    const selectedLabel = (id) => {
      const field = schedulingControl(id);
      if (!field.value) return "";
      const option = Array.from(field.options || []).find((item) => item.value === field.value);
      return option ? option.textContent : "";
    };
    const room = type === "offline" ? selectedLabel("scheduling-location") : "";
    const interviewer = selectedLabel("scheduling-ta");
    const verified = manualSummary ? null : selectedVerifiedRound1Slot();
    const localTime = (value) => Number.isFinite(Date.parse(value))
      ? new Date(Date.parse(value) + 7 * 3600000).toISOString().slice(11, 16) : "";
    const start = manualSummary ? schedulingControl("scheduling-time").value : verified ? localTime(verified.startUtc) : "";
    const end = manualSummary ? schedulingControl("scheduling-end-time").value : verified ? localTime(verified.endUtc) : "";
    const summary = schedulingControl("scheduling-selection-summary");
    const minutes = (time) => {
      const match = /^([01]\d|2[0-3]):([0-5]\d)$/.exec(time);
      return match ? Number(match[1]) * 60 + Number(match[2]) : NaN;
    };
    const localStart = !trustedSummary ? new Date(`${date}T${start}:00`) : null;
    const localEnd = !trustedSummary ? new Date(`${date}T${end}:00`) : null;
    const duration = manualSummary ? trustedSummary ? minutes(end) - minutes(start) :
      (localEnd.getTime() - localStart.getTime()) / 60000 :
      verified ? (Date.parse(verified.endUtc) - Date.parse(verified.startUtc)) / 60000 : NaN;
    const timeZone = trustedSummary ? "UTC+07:00" : "browser local time";
    if (!type || !date || !interviewer || (type === "offline" && !room) ||
        (!verified && !manualSummary) || (manualSummary && (!start || !end))) {
      summary.textContent = `Selection incomplete. Times are interpreted in ${timeZone}.`;
    } else if (!Number.isFinite(minutes(start)) || !Number.isFinite(minutes(end)) ||
        !Number.isFinite(duration) || duration <= 0 ||
        (!trustedSummary && [localStart, localEnd].some((value) =>
          value.getFullYear() !== Number(date.slice(0, 4)) ||
          value.getMonth() !== Number(date.slice(5, 7)) - 1 ||
          value.getDate() !== Number(date.slice(8, 10))))) {
      summary.textContent = `Selection invalid. End time must be after start time. Times are interpreted in ${timeZone}.`;
    } else {
      const localClock = (value) => `${String(value.getHours()).padStart(2, "0")}:${String(value.getMinutes()).padStart(2, "0")}`;
      const actualStart = trustedSummary ? start : localClock(localStart);
      const actualEnd = trustedSummary ? end : localClock(localEnd);
      const adjusted = actualStart !== start || actualEnd !== end
        ? `; entered ${start}–${end}, adjusted for local clock transition` : "";
      summary.textContent = `${manualSummary ? "Manual scheduling — availability not checked" : "Verified selected slot"}: ${type === "offline" ? `Offline, ${room}` : "Online"}, ${interviewer}, ${date} ${actualStart}–${actualEnd} (${timeZone}${adjusted}). Duration: ${duration} ${duration === 1 ? "minute" : "minutes"}.`;
    }
    if (!requiresTrustedScheduleAvailability()) {
      const selected = selectedCandidate;
      const workflowBlocked = !selected || !isCandidateCoreEnabled() || !workspaceReady || !referencesReady ||
        !isCandidateAllowedByDataMode(selected) ||
        (scheduleMode === "reschedule"
          ? !canManageSchedule()
          : selected[TABLES.candidate.status] !== STATUS.waitingManualScheduling || Boolean(selectedSchedule)) ||
        Boolean(selected && scheduleRetryBlockedCandidates.has(selected[TABLES.candidate.id].toLowerCase()));
      schedulingControl("save-schedule").disabled = busy || selectedRound1InterviewType() !== "offline" || workflowBlocked;
      schedulingControl("scheduling-booking-confirm").disabled = true;
      renderRound1SlotGrid();
      return;
    }
    const manual = isManualRound1Scheduling();
    let valid = false;
    let manualMessages = [];
    if (manual || selectedCandidate && selectedCandidate[TABLES.candidate.status] === STATUS.waitingManualScheduling) {
      try { if (manual) manualRound1Selection(); else round1Selection(); valid = true; }
      catch (error) {
        if (manual && error.message === "MANUAL_SCHEDULE_INPUT_INVALID") manualMessages = error.validationMessages;
        else if (error.message === "DEV_DIRECT_WRITE_INVALID_RECORD_REFERENCE") {
          if (manual) manualMessages = ["Authenticated user identity is unavailable. Reload Candidate details."];
        } else if (manual || !error.message.startsWith("AVAILABILITY_")) throw error;
      }
    }
    for (const id of ["scheduling-interview-type-online", "scheduling-interview-type-offline",
      "scheduling-location", "scheduling-date", "scheduling-ta", "scheduling-method", "scheduling-notes"]) {
      schedulingControl(id).disabled = busy;
    }
    schedulingControl("scheduling-location").required = selectedRound1InterviewType() === "offline";
    for (const id of ["scheduling-time", "scheduling-end-time"]) schedulingControl(id).disabled = busy || !manual;
    schedulingControl("scheduling-manual-option").disabled = !round1Availability.manualSchedulingOperational;
    schedulingControl("scheduling-slot").disabled = busy || manual || round1Availability.checking ||
      !round1Availability.evidence || round1Availability.evidence.slots.length === 0;
    schedulingControl("scheduling-booking-confirm").disabled = true;
    renderRound1SlotGrid();
    const blockers = [];
    if (selectedRound1InterviewType() === "online") {
      blockers.push("Online schedule writes are disabled.");
    }
    if (busy) blockers.push("A request is in progress. Wait for it to finish.");
    if (!workspaceReady) blockers.push("Candidate workspace is not ready.");
    if (!referencesReady) blockers.push("Room and TA references are not ready. Refresh references.");
    if (!isCandidateCoreEnabled()) blockers.push("Candidate Core is unavailable for this environment.");
    if (!selectedCandidate) blockers.push("Select a valid Candidate.");
    else {
      if (!isCandidateAllowedByDataMode(selectedCandidate)) blockers.push("Candidate is not authorized for the current data mode.");
      if (selectedCandidate[TABLES.candidate.status] !== STATUS.waitingManualScheduling) {
        blockers.push("Candidate must be in Waiting Manual Scheduling.");
      }
      if (scheduleRetryBlockedCandidates.has(selectedCandidate[TABLES.candidate.id].toLowerCase())) {
        blockers.push("A previous Schedule request needs reconciliation before another save.");
      }
    }
    if (scheduleMode === "reschedule") blockers.push("Reschedule is not supported by this scheduling confirmation form.");
    if (selectedSchedule) blockers.push("An active Round 1 Schedule already exists. Refresh Candidate details.");
    if (manual && !round1Availability.manualSchedulingOperational) {
      blockers.push("Server authorization for manual scheduling has not been confirmed. Reload Candidate details.");
    }
    schedulingControl("save-schedule").disabled = blockers.length > 0 ||
      (manual ? !valid : !selectedVerifiedRound1Slot());
    const feedback = schedulingControl("scheduling-validation-status");
    feedback.hidden = !manual;
    feedback.textContent = manual
      ? [...new Set(blockers.concat(manualMessages))].join(" ") ||
        "Ready to save Manual Scheduling - availability not checked."
      : "";
  }

  async function readRound1Availability(action, inputs, correlationId) {
    const { result } = await sendCandidateCoreRequest(action, inputs, correlationId);
    if (!result || result.ResultCode !== "AvailabilityRead" || typeof result.ScopedData !== "string") {
      throw new Error("AVAILABILITY_RESPONSE_INVALID");
    }
    const data = JSON.parse(result.ScopedData);
    if (!data || data.schemaVersion !== 1) throw new Error("AVAILABILITY_RESPONSE_INVALID");
    return data;
  }

  async function loadRound1SchedulingCapabilities() {
    const generation = round1Availability.capabilityGeneration;
    setRound1AvailabilityState(ROUND1_AVAILABILITY_STATE.pending, "Checking scheduling service capability...");
    try {
      const data = await readRound1Availability("GetRound1SchedulingCapabilities", {
        CandidateId: selectedCandidate[TABLES.candidate.id],
        ExpectedStatus: selectedCandidate[TABLES.candidate.status]
      }, newCorrelationId());
      if (generation !== round1Availability.capabilityGeneration) return;
      if (typeof data.providerOperational !== "boolean" ||
          typeof data.availabilityRequestEnabled !== "boolean" ||
          typeof data.manualSchedulingOperational !== "boolean") throw new Error("AVAILABILITY_RESPONSE_INVALID");
      round1Availability.providerOperational = data.providerOperational;
      round1Availability.availabilityRequestEnabled = data.availabilityRequestEnabled;
      round1Availability.manualSchedulingOperational = data.manualSchedulingOperational;
      round1SelectionChanged();
    } catch (error) {
      if (generation !== round1Availability.capabilityGeneration) return;
      logSafeFailure("ROUND1_CAPABILITY_READ_FAILED", error);
      round1Availability.providerOperational = false;
      round1Availability.availabilityRequestEnabled = false;
      round1Availability.manualSchedulingOperational = false;
      const onlineSelected = selectedRound1InterviewType() === "online";
      setRound1AvailabilityState(ROUND1_AVAILABILITY_STATE.failed, onlineSelected
        ? "Online scheduling is disabled until the data-model and authorized booking contracts are approved. Scheduling service capability could not be verified."
        : "Scheduling service capability could not be verified. No availability or saving is enabled. Reopen Schedule Round 1 to retry.");
      updateRound1AvailabilityControls();
    }
  }

  function validateRound1Availability(data, selection, correlationId) {
    const utc = (value) => typeof value === "string" && /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/.test(value) &&
      Number.isFinite(Date.parse(value)) && new Date(value).toISOString() === value;
    const now = Date.now();
    const interviewType = selection.interviewType === "online" ? "Online" : "Offline";
    const expectedCalendars = [{ role: "TA", referenceId: selection.taId }];
    if (selection.interviewType === "offline") {
      expectedCalendars.push({ role: "Room", referenceId: selection.roomId });
    }
    const expectedIntervals = round1GridIntervals(selection.date);
    const completeCoverage = data.coverageStatus === "Complete" &&
      data.providerStatus === "VerifiedFreeBusy";
    if (data.state !== "Ready" || data.queryId !== correlationId ||
        ["candidateId", "actorId", "roomId", "taId", "date"].some((key) => data[key] !== selection[key]) ||
        data.interviewType !== interviewType || data.timeZone !== "SE Asia Standard Time" ||
        !Array.isArray(data.requestedCalendars) ||
        JSON.stringify(data.requestedCalendars) !== JSON.stringify(expectedCalendars) ||
        !completeCoverage ||
        !Array.isArray(data.intervals) || data.intervals.length !== expectedIntervals.length ||
        data.correlationId !== correlationId || normalizeGuid(data.evidenceId) !== data.evidenceId ||
        data.evidenceId === "00000000-0000-0000-0000-000000000000" ||
        !utc(data.observedAtUtc) || !utc(data.expiresAtUtc) ||
        Date.parse(data.observedAtUtc) > now || now - Date.parse(data.observedAtUtc) > 120000 ||
        Date.parse(data.expiresAtUtc) <= now || Date.parse(data.expiresAtUtc) <= Date.parse(data.observedAtUtc) ||
        Date.parse(data.expiresAtUtc) - Date.parse(data.observedAtUtc) > 120000 ||
        !Array.isArray(data.slots) || data.slots.length > 16) throw new Error("AVAILABILITY_EVIDENCE_INVALID");
    const freeIntervals = [];
    for (const [index, interval] of data.intervals.entries()) {
      const expected = expectedIntervals[index];
      if (!interval || interval.startUtc !== expected.startUtc || interval.endUtc !== expected.endUtc ||
         !["Free", "Busy", "Unknown"].includes(interval.state)) {
        throw new Error("AVAILABILITY_INTERVAL_INVALID");
      }
      if (interval.state === "Free") freeIntervals.push(`${interval.startUtc}|${interval.endUtc}`);
    }
    const slotIntervals = data.slots.map((slot) => `${slot.startUtc}|${slot.endUtc}`);
    if (freeIntervals.length !== slotIntervals.length ||
        freeIntervals.some((interval, index) => interval !== slotIntervals[index])) {
      throw new Error("AVAILABILITY_INTERVAL_INVALID");
    }
    let previousEnd = 0;
    for (const slot of data.slots) {
      if (!slot || !utc(slot.startUtc) || !utc(slot.endUtc) ||
          slot.evidenceCorrelationId !== correlationId ||
          Date.parse(slot.endUtc) - Date.parse(slot.startUtc) !== 1800000 ||
          Date.parse(slot.startUtc) <= now || Date.parse(slot.startUtc) < previousEnd ||
          Date.parse(slot.startUtc) < Date.parse(selection.startUtc) ||
          Date.parse(slot.endUtc) > Date.parse(selection.endUtc) ||
          Date.parse(slot.startUtc) % 1800000 !== 0 ||
          [0, 6].includes(new Date(`${selection.date}T12:00:00+07:00`).getUTCDay())) {
        throw new Error("AVAILABILITY_SLOT_INVALID");
      }
      previousEnd = Date.parse(slot.endUtc);
    }
    return data;
  }

  async function pollRound1Availability(selection, correlationId, generation) {
    for (let attempt = 0; attempt < AVAILABILITY_POLL_ATTEMPTS; attempt++) {
      if (generation !== round1Availability.generation) return null;
      const data = await readRound1Availability("GetRound1Availability", {
        CandidateId: selection.candidateId, ExpectedStatus: STATUS.waitingManualScheduling,
        InterviewerId: selection.taId, LocationId: selection.roomId,
        StartAt: selection.startUtc, EndAt: selection.endUtc
      }, correlationId);
      if (generation !== round1Availability.generation) return null;
      if (data.state === "Ready") return validateRound1Availability(data, selection, correlationId);
      if (data.state === "Failed") {
        const code = typeof data.errorCode === "string" &&
          /^[A-Z][A-Z0-9_]{0,39}$/.test(data.errorCode) ? data.errorCode : "AVAILABILITY_PROVIDER_UNAVAILABLE";
        throw new Error(`AVAILABILITY_PROVIDER_FAILED:${code}`);
      }
      if (data.state === "Expired") throw new Error("AVAILABILITY_EVIDENCE_STALE");
      if (data.state === "Busy" || data.state === "Unknown") {
        if (data.queryId !== correlationId || data.correlationId !== correlationId ||
            ["candidateId", "actorId", "roomId", "taId", "date"]
              .some((key) => data[key] !== selection[key]) ||
            !Array.isArray(data.slots) || data.slots.length !== 0) {
          throw new Error("AVAILABILITY_RESPONSE_INVALID");
        }
        return data;
      }
      if (data.state !== "Pending") throw new Error("AVAILABILITY_RESPONSE_INVALID");
      setRound1AvailabilityState(ROUND1_AVAILABILITY_STATE.pending, "Checking availability...");
      await new Promise((resolve) => window.setTimeout(resolve, AVAILABILITY_POLL_INTERVAL_MS));
    }
    throw new Error("AVAILABILITY_TIMEOUT");
  }

  async function checkRound1Availability(owner = null) {
    const ownsPendingSchedule = owner !== null && owner === normalScheduleOwner;
    if ((busy && !ownsPendingSchedule) || round1Availability.checking || !canRequestRound1Availability() ||
        !requiresTrustedScheduleAvailability()) return;
    const inputState = round1AvailabilityInputState(ownsPendingSchedule);
    if (!inputState.complete || isManualRound1Scheduling()) {
      setRound1AvailabilityState(ROUND1_AVAILABILITY_STATE.waitingForInputs, inputState.message);
      updateRound1AvailabilityControls();
      return null;
    }
    let selection;
    try { selection = round1Selection(); }
    catch (error) {
      logSafeFailure("ROUND1_AVAILABILITY_INPUT_INVALID", error);
      showNotice(inputState.interviewType === "online"
        ? "Select Online, a valid Interview Date and authorized Interviewer / TA."
        : "Select Offline, a valid Meeting Room, Interview Date and authorized Interviewer / TA.", true);
      return;
    }
    invalidateRound1Availability();
    const generation = round1Availability.generation;
    const correlationId = newCorrelationId();
    round1Availability.correlationId = correlationId;
    round1Availability.checking = true;
    setRound1AvailabilityState(ROUND1_AVAILABILITY_STATE.pending, "Checking availability...");
    updateRound1AvailabilityControls();
    try {
      const data = await pollRound1Availability(selection, correlationId, generation);
      if (!data) return null;
      if (generation !== round1Availability.generation) return;
      if (data.state === "Busy") {
        setRound1AvailabilityState(ROUND1_AVAILABILITY_STATE.busy,
          "The provider reported the requested interval as Busy. No slots are selectable.");
        return null;
      }
      if (data.state === "Unknown") {
        setRound1AvailabilityState(ROUND1_AVAILABILITY_STATE.unknown,
          "Availability is Unknown. No slots are selectable without complete verified evidence.");
        return null;
      }
      round1Availability.evidence = data;
      const requiredCalendars = inputState.interviewType === "online" ? "TA"
        : "Meeting Room and TA";
      setRound1AvailabilityState(data.slots.length
        ? ROUND1_AVAILABILITY_STATE.available : ROUND1_AVAILABILITY_STATE.unknown, data.slots.length
        ? `${data.slots.length} verified Free 30-minute intervals for ${requiredCalendars}. Schedule saving remains disabled.`
        : "No verified free intervals were returned. Busy and Unknown intervals remain unselectable.");
      round1Availability.expiryTimer = window.setTimeout(() => {
        if (generation !== round1Availability.generation) return;
        invalidateRound1Availability();
        setRound1AvailabilityState(ROUND1_AVAILABILITY_STATE.unknown,
            inputState.interviewType === "online"
              ? "Availability evidence expired. Verify TA availability again."
              : "Availability evidence expired. Verify Room + TA availability again.");
        updateRound1AvailabilityControls();
      }, Math.min(Date.parse(data.expiresAtUtc), ...data.slots.map((slot) => Date.parse(slot.startUtc))) - Date.now());
      return data;
    } catch (error) {
      if (generation !== round1Availability.generation) return;
      logSafeFailure("ROUND1_AVAILABILITY_FAILED", error);
      const providerFailure = /^AVAILABILITY_PROVIDER_FAILED:([A-Z][A-Z0-9_]{0,39})$/.exec(error.message);
      setRound1AvailabilityState(ROUND1_AVAILABILITY_STATE.failed, providerFailure
        ? `Availability check failed (${providerFailure[1]}). No slots are available to select.`
        : error.message === "AVAILABILITY_EVIDENCE_STALE" || error.message === "AVAILABILITY_TIMEOUT"
          ? "Availability expired or timed out. No slots are available to select; check again."
          : "Outlook provider error or invalid response. No slots are available to select. Check availability again to retry.");
      return null;
    } finally {
      if (generation === round1Availability.generation) {
        round1Availability.checking = false;
        updateRound1AvailabilityControls();
      }
    }
  }

  function round1SelectionChanged() {
    if (!requiresTrustedScheduleAvailability()) {
      updateRound1AvailabilityControls();
      return;
    }
    invalidateRound1Availability(false, isManualRound1Scheduling());
    if (!isManualRound1Scheduling()) scheduleRound1Availability();
    updateRound1AvailabilityControls();
  }

  function hasAuthorizedRound1Reference(selectId) {
    const select = schedulingControl(selectId);
    let value;
    try { value = normalizeGuid(select.value).toLowerCase(); }
    catch (error) {
      if (error.message !== "DEV_DIRECT_WRITE_INVALID_RECORD_REFERENCE") throw error;
      return false;
    }
    return Array.from(select.options || []).some((option) =>
      typeof option.value === "string" && option.value.toLowerCase() === value && !option.disabled);
  }

  function round1AvailabilityInputState(ownsPendingSchedule = false) {
    const messages = [];
    const interviewType = selectedRound1InterviewType();
    if (selectedCandidate) {
      try { normalizeGuid(selectedCandidate[TABLES.candidate.id]); }
      catch (error) {
        if (error.message !== "DEV_DIRECT_WRITE_INVALID_RECORD_REFERENCE") throw error;
        messages.push("The selected Candidate context is invalid.");
      }
    }
    if (!selectedCandidate || !isCandidateCoreEnabled() || !isCandidateAllowedByDataMode(selectedCandidate) ||
        selectedCandidate[TABLES.candidate.status] !== STATUS.waitingManualScheduling ||
        scheduleMode === "reschedule" || selectedSchedule ||
        (selectedCandidate && scheduleRetryBlockedCandidates.has(selectedCandidate[TABLES.candidate.id].toLowerCase()))) {
      messages.push("A valid Candidate in Waiting Manual Scheduling is required.");
    }
    if (!workspaceReady) messages.push("The Candidate workspace is not ready.");
    if (!referencesReady) messages.push("Authorized Room and Interviewer references are not ready.");
    if (busy && !ownsPendingSchedule) messages.push("Wait for the current operation to finish.");
    if (isManualRound1Scheduling()) messages.push("Manual Scheduling does not request availability.");
    if (interviewType !== "online" && interviewType !== "offline") {
      messages.push("Select Online or Offline.");
    }

    const date = schedulingControl("scheduling-date").value;
    const localToday = new Date(Date.now() + 7 * 3600000).toISOString().slice(0, 10);
    const dateValue = new Date(`${date}T12:00:00+07:00`);
    const validDate = /^\d{4}-\d{2}-\d{2}$/.test(date) && Number.isFinite(dateValue.getTime()) &&
      dateValue.toISOString().slice(0, 10) === date && date >= localToday &&
      ![0, 6].includes(dateValue.getUTCDay()) && round1GridIntervals(date).length > 0;
    if (!validDate) messages.push("Select a valid future weekday Interview Date.");
    if (!hasAuthorizedRound1Reference("scheduling-ta")) {
      messages.push("Select an authorized active Interviewer / TA.");
    }
    if (interviewType === "offline" && !hasAuthorizedRound1Reference("scheduling-location")) {
      messages.push("Select an authorized active Meeting Room.");
    }

    return {
      complete: messages.length === 0,
      interviewType,
      date,
      message: messages.length
        ? `Waiting for inputs: ${[...new Set(messages)].join(" ")}`
        : "Inputs are complete."
    };
  }

  function scheduleRound1Availability() {
    if (isManualRound1Scheduling()) return;
    const inputState = round1AvailabilityInputState();
    const unavailableMessage = "Chưa thể kiểm tra lịch trống. Kết nối Outlook Free/Busy chưa được kích hoạt. Các khung giờ chưa được xác minh nên chưa thể chọn lịch tự động.";
    if (!canRequestRound1Availability()) {
      setRound1AvailabilityState(ROUND1_AVAILABILITY_STATE.providerUnavailable,
        unavailableMessage);
      return;
    }
    if (!inputState.complete) {
      setRound1AvailabilityState(ROUND1_AVAILABILITY_STATE.waitingForInputs,
        inputState.message);
      return;
    }
    const generation = round1Availability.generation;
    setRound1AvailabilityState(ROUND1_AVAILABILITY_STATE.idle,
      "Inputs are complete. Availability will be checked automatically.");
    round1Availability.debounceTimer = window.setTimeout(() => {
      round1Availability.debounceTimer = null;
      if (generation !== round1Availability.generation || busy ||
          !canRequestRound1Availability() || isManualRound1Scheduling()) return;
      const current = round1AvailabilityInputState();
      if (!current.complete || current.interviewType !== inputState.interviewType) return;
      return checkRound1Availability();
    }, ROUND1_AVAILABILITY_DEBOUNCE_MS);
  }

  function selectRound1Slot() {
    const slot = selectedDisplayedRound1Slot();
    const localTime = (value) => new Date(Date.parse(value) + 7 * 3600000).toISOString().slice(11, 16);
    schedulingControl("scheduling-time").value = slot ? localTime(slot.startUtc) : "";
    schedulingControl("scheduling-end-time").value = slot ? localTime(slot.endUtc) : "";
    updateRound1AvailabilityControls();
  }

  function configureSchedulingAvailability() {
    const required = requiresTrustedScheduleAvailability();
    schedulingControl("scheduling-method").value = "automatic";
    schedulingControl("scheduling-method-field").hidden = !required;
    schedulingControl("scheduling-manual-warning").hidden = true;
    schedulingControl("scheduling-validation-status").hidden = true;
    invalidateRound1Availability(true);
    schedulingControl("scheduling-time-field").hidden = required;
    schedulingControl("scheduling-end-time-field").hidden = required;
    for (const id of ["scheduling-time", "scheduling-end-time"]) {
      schedulingControl(id).disabled = required;
      schedulingControl(id).required = !required;
    }
    schedulingControl("scheduling-location-label").textContent = "Meeting Room";
    schedulingControl("scheduling-location-field").hidden = true;
    schedulingControl("scheduling-location").required = false;
    schedulingControl("scheduling-location").value = "";
    schedulingControl("scheduling-availability").hidden = !required;
    schedulingControl("scheduling-slot-field").hidden = !required;
    schedulingControl("scheduling-slot").required = required;
    schedulingControl("scheduling-slot").disabled = true;
    schedulingControl("save-schedule").textContent = "Save Schedule";
    setRound1AvailabilityState(ROUND1_AVAILABILITY_STATE.idle,
      "Waiting for inputs. Select an interview type, date and authorized Interviewer / TA.");
    schedulingControl("scheduling-booking-confirm").disabled = true;
    schedulingControl("scheduling-dev-note").hidden = false;
    schedulingControl("scheduling-dev-note").textContent = required
      ? "Saves the ATSugg schedule only. No Outlook meeting or email invitation is created."
      : "Manual schedule evidence only. No calendar availability check or calendar booking is performed.";
    if (required) {
      const assignedTa = selectedCandidate[TABLES.candidate.assignedTa];
      schedulingControl("scheduling-ta").value = typeof assignedTa === "string" ? assignedTa.toLowerCase() : "";
    }
  }

  function round1InterviewTypeChanged() {
    const offline = selectedRound1InterviewType() === "offline";
    schedulingControl("scheduling-location-field").hidden = !offline;
    schedulingControl("scheduling-location").required = offline;
    if (!offline) schedulingControl("scheduling-location").value = "";
    if (!requiresTrustedScheduleAvailability()) {
      invalidateRound1Availability(false, isManualRound1Scheduling());
      schedulingControl("scheduling-dev-note").textContent = offline
        ? "Manual schedule evidence only. No calendar availability check or calendar booking is performed."
        : "Online scheduling is disabled until the data-model and authorized booking contracts are approved.";
      updateRound1AvailabilityControls();
      return;
    }
    round1SelectionChanged();
  }

  function showSchedulingPanel(mode = "new") {
    if (busy || !selectedCandidate || !schedulingPanel.isConnected) return;
    if (mode === "reschedule" ? !canManageSchedule() :
        $("schedule-round1-button").hidden ||
        selectedCandidate[TABLES.candidate.status] !== STATUS.waitingManualScheduling ||
        !isCandidateAllowedByDataMode(selectedCandidate) ||
        scheduleRows.filter(isActiveSchedule).length > 0) {
      showNotice(mode === "reschedule"
        ? "Reschedule Round 1 requires exactly one active, pending Round 1 schedule."
        : "Schedule Round 1 is available only in Waiting Manual Scheduling with no active schedule.", true);
      return;
    }
    if (scheduleRetryBlockedCandidates.has(selectedCandidate[TABLES.candidate.id].toLowerCase())) {
      showNotice("A previous Round 1 schedule submission needs authoritative reconciliation before retrying; refresh or reload alone does not confirm the outcome.", true);
      return;
    }
    scheduleMode = mode === "reschedule"
      ? "reschedule"
      : (proposedSchedule ? "promote" : "new");
    schedulingControl("scheduling-form").reset();
    configureSchedulingAvailability();
    schedulingControl("scheduling-reason").required = scheduleMode === "reschedule";
    schedulingControl("scheduling-reason-field").hidden = scheduleMode !== "reschedule";
    schedulingControl("scheduling-heading").textContent = scheduleMode === "reschedule"
      ? "Reschedule Round 1"
      : scheduleMode === "promote"
        ? "Confirm Proposed Round 1 Schedule"
        : "Schedule Round 1";
    schedulingControl("scheduling-candidate").value =
      `${selectedCandidate[TABLES.candidate.number] || ""} ${selectedCandidate[TABLES.candidate.name] || ""}`.trim();
    schedulingPanel.hidden = false;
    $("cancellation-panel").hidden = true;
    setBusy(false);
    schedulingPanel.scrollIntoView({ behavior: "smooth", block: "center" });
    schedulingControl(requiresTrustedScheduleAvailability() ? "scheduling-location" : "scheduling-ta").focus();
    if (requiresTrustedScheduleAvailability() && scheduleMode !== "reschedule") void loadRound1SchedulingCapabilities();
  }

  function showCancellationPanel() {
    if (busy || !canManageSchedule()) {
      showNotice("Cancel Round 1 requires exactly one active, pending Round 1 schedule.", true);
      return;
    }
    $("cancellation-form").reset();
    $("cancellation-panel").hidden = false;
    schedulingPanel.hidden = true;
    setBusy(false);
    $("cancellation-panel").scrollIntoView({ behavior: "smooth", block: "center" });
    $("cancellation-reason").focus();
  }

  function localDateTime(dateValue, timeValue) {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(dateValue) || !/^\d{2}:\d{2}$/.test(timeValue)) {
      return null;
    }
    const dateTime = new Date(`${dateValue}T${timeValue}:00`);
    if (Number.isNaN(dateTime.getTime()) ||
        dateTime.getFullYear() !== Number(dateValue.slice(0, 4)) ||
        dateTime.getMonth() !== Number(dateValue.slice(5, 7)) - 1 ||
        dateTime.getDate() !== Number(dateValue.slice(8, 10))) {
      return null;
    }
    return dateTime;
  }

  async function getActiveReference(tableName, value) {
    const id = normalizeGuid(value);
    const metadata = await xrm().Utility.getEntityMetadata(tableName);
    if (!metadata.PrimaryIdAttribute || !metadata.PrimaryNameAttribute || !metadata.EntitySetName) {
      throw new Error("CANDIDATE_REFERENCE_METADATA_INVALID");
    }
    const reference = await retrieveReferenceRecord(tableName, id, metadata,
      `?$select=${[metadata.PrimaryIdAttribute, metadata.PrimaryNameAttribute, "statecode"].join(",")}`,
      true);
    if (reference.statecode !== 0 ||
        typeof reference[metadata.PrimaryNameAttribute] !== "string" ||
        !isReferenceAllowedByDataMode(reference[metadata.PrimaryNameAttribute])) {
      if (environmentPolicy.syntheticDataOnly) blockSyntheticQuery();
      throw new Error("CANDIDATE_REFERENCE_NOT_AVAILABLE");
    }
    return { id, entitySetName: metadata.EntitySetName };
  }

  async function getSelectedActiveReference(tableName, selectId) {
    const value = $(selectId).value;
    return value ? getActiveReference(tableName, value) : null;
  }

  async function findRound1Schedules(candidateId) {
    const interview = TABLES.interview;
    return retrieveAll(interview.logicalName,
      `?$select=${[interview.id, interview.round, interview.start, interview.result, interview.status, interview.reason, interview.changedAt].join(",")}` +
      `&$filter=${encodeURIComponent(relatedCandidateFilter(interview, candidateId,
        `${interview.round} eq ${interview.round1}`))}` +
      `&$orderby=createdon desc`);
  }

  function isPendingInterviewResult(schedule) {
    return Boolean(schedule &&
      (schedule[TABLES.interview.result] == null ||
        schedule[TABLES.interview.result] === INTERVIEW_RESULT.pending));
  }

  function canRecordInterviewResult() {
    return Boolean(selectedCandidate &&
      selectedCandidate[TABLES.candidate.status] === STATUS.round1Scheduled &&
      isCandidateAllowedByDataMode(selectedCandidate) &&
      selectedSchedule &&
      isActiveSchedule(selectedSchedule) &&
      isPendingInterviewResult(selectedSchedule) &&
      !resultRetryBlockedCandidates.has(selectedCandidate[TABLES.candidate.id].toLowerCase()) &&
      !scheduleRetryBlockedCandidates.has(selectedCandidate[TABLES.candidate.id].toLowerCase()));
  }

  function showInterviewResultPanel() {
    if (busy || !canRecordInterviewResult()) return;
    $("interview-result-form").reset();
    $("interview-result-candidate").textContent =
      `${selectedCandidate[TABLES.candidate.number] || ""} ${selectedCandidate[TABLES.candidate.name] || ""}`.trim();
    $("interview-result-panel").hidden = false;
    $("interview-result-panel").scrollIntoView({ behavior: "smooth", block: "center" });
    $("interview-result-choice").focus();
  }

  async function recordInterviewResultThroughCore(event) {
    event.preventDefault();
    if (busy || !selectedCandidate || !canRecordInterviewResult()) return;
    hideNotice();
    const c = TABLES.candidate;
    const candidateId = normalizeGuid(selectedCandidate[c.id]);
    const interview = TABLES.interview;
    const scheduleId = normalizeGuid(selectedSchedule[interview.id]);
    const result = Number($("interview-result-choice").value);
    if (!isCandidateCoreEnabled() || !isCandidateAllowedByDataMode(selectedCandidate)) {
      showNotice("Interview results are unavailable for this candidate under the configured data mode.", true);
      return;
    }
    if (![INTERVIEW_RESULT.pass, INTERVIEW_RESULT.fail].includes(result)) {
      showNotice("Choose Pass or Fail.", true);
      return;
    }

    const action = result === INTERVIEW_RESULT.pass ? "RecordPass" : "RecordFail";
    const expectedStatus = result === INTERVIEW_RESULT.pass
      ? STATUS.offerExtended
      : STATUS.candidateFailed;
    const notes = $("interview-result-notes").value.trim();
    setBusy(true);
    let submitted = false;
    try {
      const { result: response } = await invokeCandidateCore(action, {
        CandidateId: candidateId,
        ExpectedStatus: STATUS.round1Scheduled,
        ResultNotes: notes || undefined
      }, newCorrelationId(), () => { submitted = true; });
      assertCandidateCoreStatus(response, expectedStatus);
      await refreshCoreCandidate(candidateId);
      if (!selectedCandidate || normalizeGuid(selectedCandidate[c.id]) !== candidateId ||
          selectedCandidate[c.status] !== expectedStatus || !selectedSchedule ||
          normalizeGuid(selectedSchedule[interview.id]) !== scheduleId ||
          selectedSchedule[interview.result] !== result ||
          String(selectedSchedule[interview.resultNotes] ?? "").replace(/\r\n/g, "\n") !==
            notes.replace(/\r\n/g, "\n")) {
        throw new Error("INTERVIEW_RESULT_READBACK_MISMATCH");
      }
      $("interview-result-form").reset();
      $("interview-result-panel").hidden = true;
      showNotice(result === INTERVIEW_RESULT.pass
        ? "Round 1 result saved: Pass. Candidate moved to Offer Extended."
        : "Round 1 result saved: Fail. Candidate moved to Candidate Failed.");
    } catch (error) {
      if (submitted) resultRetryBlockedCandidates.add(candidateId.toLowerCase());
      await reportCandidateCoreFailure(action, candidateId, error);
    } finally {
      setBusy(false);
    }
  }

  async function recordInterviewResult(event) {
    if (!isDevFallbackEnabled()) return recordInterviewResultThroughCore(event);
    event.preventDefault();
    if (busy || !selectedCandidate || !canRecordInterviewResult()) return;
    hideNotice();
    const c = TABLES.candidate;
    const interview = TABLES.interview;
    const history = TABLES.history;
    const candidateId = normalizeGuid(selectedCandidate[c.id]);
    const scheduleId = normalizeGuid(selectedSchedule[interview.id]);
    if (!isDevConfiguration() || !isCandidateAllowedByDataMode(selectedCandidate)) {
      showNotice("Interview results are unavailable for this candidate under the configured data mode.", true);
      return;
    }
    const result = Number($("interview-result-choice").value);
    if (![INTERVIEW_RESULT.pass, INTERVIEW_RESULT.fail].includes(result)) {
      showNotice("Choose Pass or Fail.", true);
      return;
    }

    setBusy(true);
    let category = "INTERVIEW_RESULT_CANDIDATE_READ_FAILED";
    let resultUpdateAttempted = false;
    let resultReadbackConfirmed = false;
    let candidateStatusUpdateAttempted = false;
    let candidateStatusUpdated = false;
    let historyCreated = false;
    try {
      const current = await retrieveCandidateRecord(
        candidateId,
        `?$select=${[c.id, c.name, c.email, c.status].join(",")}`
      );
      if (!isCandidateAllowedByDataMode(current) || current[c.status] !== STATUS.round1Scheduled) {
        await reconcileAfterFailure(candidateId);
        showNotice("Candidate is no longer Round 1 Scheduled. No interview result was written.", true);
        return;
      }

      category = "INTERVIEW_RESULT_SCHEDULE_READ_FAILED";
      const schedules = await findRound1Schedules(candidateId);
      const activeSchedules = schedules.filter(isActiveSchedule);
      if (schedules.some((row) => !isKnownScheduleState(row)) ||
          activeSchedules.length !== 1 ||
          normalizeGuid(activeSchedules[0][interview.id]) !== scheduleId ||
          !isPendingInterviewResult(activeSchedules[0])) {
        await reconcileAfterFailure(candidateId);
        showNotice("Exactly one active pending Round 1 schedule could not be verified. No interview result was written.", true);
        return;
      }

      const recordedAt = new Date().toISOString();
      const notes = $("interview-result-notes").value.trim();
      const payload = {
        [interview.result]: result,
        [interview.resultRecordedAt]: recordedAt
      };
      if (notes) payload[interview.resultNotes] = notes;

      category = "INTERVIEW_RESULT_UPDATE_FAILED";
      resultUpdateAttempted = true;
      await xrm().WebApi.updateRecord(interview.logicalName, scheduleId, payload);

      category = "INTERVIEW_RESULT_READBACK_FAILED";
      const saved = await retrieveInterviewRecord(
        scheduleId,
        candidateId,
        `?$select=${[interview.id, interview.candidate, interview.round, interview.result, interview.resultRecordedAt, interview.resultNotes].join(",")}`
      );
      const savedRecordedAt = Date.parse(saved[interview.resultRecordedAt]);
      const expectedRecordedAt = Date.parse(recordedAt);
      const readbackChecks = {
        candidate: typeof saved[interview.candidate] === "string" &&
          normalizeGuid(saved[interview.candidate]) === candidateId,
        round: saved[interview.round] === interview.round1,
        result: saved[interview.result] === result,
        recordedAt: Number.isFinite(savedRecordedAt) &&
          Math.floor(savedRecordedAt / 1000) === Math.floor(expectedRecordedAt / 1000),
        notes: !notes || saved[interview.resultNotes] === notes
      };
      const failedReadbackChecks = Object.keys(readbackChecks)
        .filter((check) => !readbackChecks[check]);
      if (failedReadbackChecks.length) {
        category = `INTERVIEW_RESULT_READBACK_${failedReadbackChecks.join("_").toUpperCase()}_MISMATCH`;
        throw new Error("DEV_DIRECT_WRITE_INTERVIEW_RESULT_READBACK_MISMATCH");
      }
      resultReadbackConfirmed = true;

      category = "INTERVIEW_RESULT_CANDIDATE_STATUS_READ_FAILED";
      const beforeStatusUpdate = await retrieveCandidateRecord(
        candidateId,
        `?$select=${[c.id, c.name, c.email, c.status].join(",")}`
      );
      if (!isCandidateAllowedByDataMode(beforeStatusUpdate) ||
          beforeStatusUpdate[c.status] !== STATUS.round1Scheduled) {
        throw new Error("DEV_DIRECT_WRITE_CANDIDATE_STATUS_CHANGED_AFTER_RESULT");
      }
      const nextStatus = result === INTERVIEW_RESULT.pass
        ? STATUS.offerExtended
        : STATUS.candidateFailed;
      candidateStatusUpdateAttempted = true;

      category = "INTERVIEW_RESULT_CANDIDATE_STATUS_UPDATE_FAILED";
      await xrm().WebApi.updateRecord(c.logicalName, candidateId, {
        [c.status]: nextStatus
      });
      candidateStatusUpdated = true;

      category = "INTERVIEW_RESULT_STATUS_HISTORY_CREATE_FAILED";
      await xrm().WebApi.createRecord(history.logicalName, {
        [`${history.candidateNavigation}@odata.bind`]: `/${c.entitySetName}(${candidateId})`,
        [`${history.actorNavigation}@odata.bind`]: `/systemusers(${currentUserId()})`,
        [history.previous]: STATUS.round1Scheduled,
        [history.current]: nextStatus,
        [history.changedAt]: new Date().toISOString(),
        [history.correlation]: newCorrelationId(),
        [history.action]: result === INTERVIEW_RESULT.pass ? "RecordRound1Pass" : "RecordRound1Fail",
        [history.reason]: "DEV Candidate Management / Record Interview Result"
      });
      historyCreated = true;

      category = "INTERVIEW_RESULT_REFRESH_FAILED";
      $("interview-result-form").reset();
      $("interview-result-panel").hidden = true;
      if (await refreshCandidates() === false) throw new Error("CANDIDATE_LIST_REFRESH_SUPERSEDED");
      if (!(await openCandidate(candidateId))) {
        throw new Error("DEV_DIRECT_WRITE_INTERVIEW_RESULT_DETAIL_REFRESH_FAILED");
      }
      showNotice(result === INTERVIEW_RESULT.pass
        ? "Round 1 result saved: Pass. Candidate moved to Offer Extended."
        : "Round 1 result saved: Fail. Candidate moved to Candidate Failed.");
    } catch (error) {
      logSafeFailure(`DEV_DIRECT_WRITE_${category}`, error);
      if (resultUpdateAttempted) resultRetryBlockedCandidates.add(candidateId.toLowerCase());
      const reconciled = await reconcileAfterFailure(candidateId);
      let message;
      if (!resultUpdateAttempted) {
        message = "Interview result was not submitted. Verify the Candidate and schedule, then try again.";
      } else if (!resultReadbackConfirmed) {
        message = "Interview result update or readback is uncertain. Candidate status was not changed; refresh and reconcile before any retry.";
      } else if (!candidateStatusUpdateAttempted || !candidateStatusUpdated) {
        message = "Interview result was persisted, but the Candidate status update failed or is uncertain. The result remains; no Status History was fabricated. Reconcile before retrying.";
      } else if (!historyCreated) {
        message = "Interview result and Candidate status were persisted, but Status History creation failed or is uncertain. No compensation or retry was performed; reconcile the current state.";
      } else {
        message = "Interview result, Candidate status, and Status History were saved, but the UI refresh failed. Refresh to verify the current server state.";
      }
      showNotice(reconciled ? message : `${message} Server-state refresh was incomplete.`, true);
    } finally {
      setBusy(false);
    }
  }

  function isSchedulingPresentationActive() {
    return schedulingPanel.isConnected && !schedulingPanel.hidden;
  }

  async function saveNormalRound1Schedule() {
    if (busy || normalScheduleOwner || !isSchedulingPresentationActive() || $("schedule-round1-button").hidden) return;
    const manual = isManualRound1Scheduling();
    let slot = manual ? null : selectedVerifiedRound1Slot();
    let selection;
    try { selection = manual ? manualRound1Selection() : round1Selection(); }
    catch (error) {
      logSafeFailure("ROUND1_SELECTION_INVALID", error);
      showNotice(error.message === "MANUAL_SCHEDULE_INPUT_INVALID"
        ? `Schedule not saved. ${error.validationMessages.join(" ")}`
        : "Schedule not saved. Select Room, Date and TA, with valid future start/end times for manual scheduling.", true);
      return;
    }
    if ((manual ? !round1Availability.manualSchedulingOperational : !slot) ||
        !isCandidateCoreEnabled() || !workspaceReady || !referencesReady ||
        !selectedCandidate || !isCandidateAllowedByDataMode(selectedCandidate) ||
        selectedCandidate[TABLES.candidate.status] !== STATUS.waitingManualScheduling ||
        Boolean(selectedSchedule) || scheduleMode === "reschedule" ||
        scheduleRetryBlockedCandidates.has(selectedCandidate[TABLES.candidate.id].toLowerCase())) {
      showNotice("Schedule not saved. Select a current verified Room + TA slot, or explicitly choose authorized Manual Scheduling with valid times.", true);
      return;
    }
    const owner = { candidate: selectedCandidate, generation: activityGeneration };
    normalScheduleOwner = owner;
    try {
      setBusy(true);
      await saveNormalRound1ScheduleOwned(owner, manual, slot, selection);
    } finally {
      if (normalScheduleOwner === owner) {
        normalScheduleOwner = null;
        setBusy(false);
      }
    }
  }

  async function saveNormalRound1ScheduleOwned(owner, manual, slot, selection) {
    const action = manual ? "RecordManualRound1Schedule" : "MarkRound1Scheduled";
    if (!manual) {
      const candidate = selectedCandidate;
      const selectedStart = slot.startUtc;
      const refreshedEvidence = await checkRound1Availability(owner);
      if (normalScheduleOwner !== owner || !isSchedulingPresentationActive() || selectedCandidate !== candidate ||
          owner.generation !== activityGeneration ||
          isManualRound1Scheduling() || !isCandidateCoreEnabled() || !workspaceReady || !referencesReady ||
          !isCandidateAllowedByDataMode(candidate) ||
          candidate[TABLES.candidate.status] !== STATUS.waitingManualScheduling ||
          selectedSchedule || scheduleMode === "reschedule" ||
          scheduleRetryBlockedCandidates.has(candidate[TABLES.candidate.id].toLowerCase())) return;
      let current;
      try { current = round1Selection(); } catch { return; }
      if (["candidateId", "actorId", "roomId", "taId", "date", "interviewType"]
          .some((key) => current[key] !== selection[key])) return;
      slot = refreshedEvidence?.slots.find((candidate) => candidate.startUtc === selectedStart) || null;
      if (!slot) {
        showNotice("Schedule not saved. The selected slot is no longer available; select a current verified slot.", true);
        return;
      }
      schedulingControl("scheduling-slot").value = selectedStart;
    }
    const timeWindow = manual ? selection : slot;
    const notes = manual ? schedulingControl("scheduling-notes").value : schedulingControl("scheduling-notes").value.trim();
    const correlationId = manual ? newCorrelationId() : round1Availability.evidence.queryId;
    let submitted = false;
    let confirmed = false;
    hideNotice();
    try {
      await Promise.all([
        getActiveReference("os_sr_ta", selection.taId),
        getActiveReference("os_sr_loc", selection.roomId)
      ]);
      if (normalScheduleOwner !== owner || !isSchedulingPresentationActive() ||
          selectedCandidate !== owner.candidate ||
          activityGeneration !== owner.generation || !isCandidateCoreEnabled() ||
          !workspaceReady || !referencesReady || !isCandidateAllowedByDataMode(selectedCandidate) ||
          selectedCandidate[TABLES.candidate.status] !== STATUS.waitingManualScheduling ||
          selectedSchedule || scheduleMode === "reschedule" ||
          scheduleRetryBlockedCandidates.has(selection.candidateId.toLowerCase())) {
        throw new Error("SCHEDULE_CONTEXT_CHANGED");
      }
      if (manual) {
        const current = manualRound1Selection();
        if (!isManualRound1Scheduling() || ["candidateId", "roomId", "taId", "date", "startUtc", "endUtc"]
            .some((key) => current[key] !== selection[key])) throw new Error("MANUAL_SCHEDULE_SELECTION_CHANGED");
      } else if (isManualRound1Scheduling() || selectedVerifiedRound1Slot() !== slot) {
        throw new Error("AVAILABILITY_SELECTION_CHANGED");
      }
      const { result } = await invokeCandidateCore(action, {
        CandidateId: selection.candidateId, ExpectedStatus: STATUS.waitingManualScheduling,
        InterviewerId: selection.taId, LocationId: selection.roomId,
        StartAt: timeWindow.startUtc, EndAt: timeWindow.endUtc, Notes: notes
      }, correlationId, () => { submitted = true; });
      assertCandidateCoreStatus(result, STATUS.round1Scheduled);
      normalizeGuid(result.StatusHistoryId);
      await refreshCoreCandidate(selection.candidateId);
      const interview = TABLES.interview;
      const saved = scheduleRows.filter(isActiveSchedule);
      if (!selectedCandidate || normalizeGuid(selectedCandidate[TABLES.candidate.id]).toLowerCase() !== selection.candidateId ||
          selectedCandidate[TABLES.candidate.status] !== STATUS.round1Scheduled || saved.length !== 1 ||
          !sameOptionalGuid(saved[0][interview.ta], selection.taId) ||
          !sameOptionalGuid(saved[0][interview.location], selection.roomId) ||
          Date.parse(saved[0][interview.start]) !== Date.parse(timeWindow.startUtc) ||
          Date.parse(saved[0][interview.end]) !== Date.parse(timeWindow.endUtc) ||
          (saved[0][interview.notes] || "") !== (notes.trim() ? notes : "")) throw new Error("SCHEDULE_PERSISTENCE_NOT_CONFIRMED");
      confirmed = true;
      invalidateRound1Availability(true);
      schedulingControl("scheduling-form").reset();
      schedulingPanel.hidden = true;
      scheduleMode = "new";
      showNotice(manual
        ? "Manual Scheduling \u2014 availability not checked. Round 1 Scheduled in ATSugg only; no Outlook meeting or invitation was created."
        : "Round 1 Scheduled. ATSugg record saved; no Outlook meeting or invitation was created.");
    } catch (error) {
      if (submitted) scheduleRetryBlockedCandidates.add(selection.candidateId.toLowerCase());
      await reportCandidateCoreFailure(action, selection.candidateId, error,
        submitted ? "Schedule persistence or refresh could not be confirmed. Reconcile the current Schedule and Status History before retrying."
          : "Schedule was not submitted. Review the selection, active references and application authorization before trying again.",
        correlationId);
    }
    if (confirmed) {
      try {
        await xrm().Navigation.openAlertDialog({ text: "Schedule saved successfully." });
      } catch (error) {
        logSafeFailure("SCHEDULE_SUCCESS_DIALOG_FAILED", error);
        showNotice("Schedule saved successfully, but the success dialog could not be displayed.", true);
      }
    }
  }

  async function createScheduleThroughCore(event) {
    event.preventDefault();
    if (busy || !isSchedulingPresentationActive() || !selectedCandidate) return;
    if (selectedRound1InterviewType() !== "offline") {
      showNotice("Schedule not saved. Online scheduling is disabled until its data-model and authorized booking contracts are approved.", true);
      return;
    }
    if (requiresTrustedScheduleAvailability()) {
      return saveNormalRound1Schedule();
    }
    if (scheduleMode === "reschedule" && !canManageSchedule()) return;
    hideNotice();
    const c = TABLES.candidate;
    const candidateId = normalizeGuid(selectedCandidate[c.id]);
    if (!isCandidateCoreEnabled() || !isCandidateAllowedByDataMode(selectedCandidate)) {
      showNotice("Scheduling is unavailable for this candidate under the configured data mode.", true);
      return;
    }
    const start = localDateTime(schedulingControl("scheduling-date").value, schedulingControl("scheduling-time").value);
    const end = localDateTime(schedulingControl("scheduling-date").value, schedulingControl("scheduling-end-time").value);
    if (!start || !end || start.getTime() <= Date.now() || end <= start) {
      showNotice("Choose a future date and an End Time later than the Start Time on the same date.", true);
      return;
    }
    let action = "MarkRound1Scheduled";
    let expectedStatus = STATUS.round1Scheduled;
    const inputs = {};
    if (scheduleMode === "reschedule") {
      const reason = schedulingControl("scheduling-reason").value.trim();
      if (!reason) {
        showNotice("Enter a Reschedule Reason.", true);
        return;
      }
      action = "RequestReschedule";
      expectedStatus = STATUS.needCall;
      inputs.Reason = reason;
    } else if (selectedCandidate[c.status] !== STATUS.waitingManualScheduling) {
      showNotice("Round 1 can be scheduled only from Waiting Manual Scheduling.", true);
      return;
    }

    setBusy(true);
    try {
      const ta = await getActiveReference("os_sr_ta", schedulingControl("scheduling-ta").value);
      const location = await getActiveReference("os_sr_loc", schedulingControl("scheduling-location").value);
      inputs.InterviewerId = ta.id;
      inputs.LocationId = location.id;
      inputs.StartAt = start.toISOString();
      inputs.EndAt = end.toISOString();
      inputs.Notes = schedulingControl("scheduling-notes").value.trim() || undefined;
      const { result } = await invokeCandidateCore(action, {
        CandidateId: candidateId,
        ExpectedStatus: selectedCandidate[c.status],
        ...inputs
      });
      assertCandidateCoreStatus(result, expectedStatus);
      schedulingControl("scheduling-form").reset();
      schedulingPanel.hidden = true;
      scheduleMode = "new";
      await refreshCoreCandidate(candidateId);
      showNotice(action === "RequestReschedule"
        ? "Round 1 rescheduled. The previous schedule is preserved as Superseded, the replacement is Proposed, and the Candidate returned to Need Call Candidate."
        : "Round 1 schedule saved and Candidate moved to Round 1 Scheduled.");
    } catch (error) {
      await reportCandidateCoreFailure(action, candidateId, error);
    } finally {
      setBusy(false);
    }
  }

  async function createSchedule(event) {
    if (!isSchedulingPresentationActive()) {
      event.preventDefault();
      return;
    }
    if (scheduleMode !== "reschedule" && $("schedule-round1-button").hidden) {
      event.preventDefault();
      return;
    }
    if (selectedRound1InterviewType() !== "offline") {
      event.preventDefault();
      showNotice("Schedule not saved. Online scheduling is disabled until its data-model and authorized booking contracts are approved.", true);
      return;
    }
    if (requiresTrustedScheduleAvailability()) {
      event.preventDefault();
      if (busy || !selectedCandidate) return;
      return saveNormalRound1Schedule();
    }
    if (!isDevFallbackEnabled()) return createScheduleThroughCore(event);
    event.preventDefault();
    if (busy || !selectedCandidate) return;
    if (scheduleMode === "reschedule") {
      await rescheduleRound1();
      return;
    }
    hideNotice();
    const c = TABLES.candidate;
    const interview = TABLES.interview;
    const history = TABLES.history;
    let candidateId;
    try {
      candidateId = normalizeGuid(selectedCandidate[c.id]);
    } catch (error) {
      logSafeFailure("DEV_DIRECT_WRITE_INVALID_CANDIDATE_REFERENCE", error);
      showNotice("Candidate reference is invalid. Refresh the list and select the Candidate again.", true);
      return;
    }
    if (!isDevConfiguration() || !isCandidateAllowedByDataMode(selectedCandidate)) {
      showNotice("Scheduling is unavailable for this candidate under the configured data mode.", true);
      return;
    }
    if (selectedCandidate[c.status] !== STATUS.waitingManualScheduling) {
      showNotice("Round 1 can be scheduled only from Waiting Manual Scheduling.", true);
      return;
    }
    const start = localDateTime(schedulingControl("scheduling-date").value, schedulingControl("scheduling-time").value);
    const end = localDateTime(schedulingControl("scheduling-date").value, schedulingControl("scheduling-end-time").value);
    if (!start || !end || start.getTime() <= Date.now() || end <= start) {
      showNotice("Choose a future date and an End Time later than the Start Time on the same date.", true);
      return;
    }
    if (selectedSchedule || scheduleRetryBlockedCandidates.has(candidateId.toLowerCase())) {
      showNotice("An active Round 1 schedule exists or a previous submission needs authoritative reconciliation. Do not retry based on refresh or reload alone.", true);
      return;
    }

    setBusy(true);
    let category = "SCHEDULE_CANDIDATE_READ_FAILED";
    let scheduleCreateAttempted = false;
    let scheduleReadbackConfirmed = false;
    let statusUpdateAttempted = false;
    let statusUpdated = false;
    let historyCreated = false;
    try {
      const current = await retrieveCandidateRecord(
        candidateId,
        `?$select=${[c.id, c.name, c.email, c.status].join(",")}`
      );
      if (!isCandidateAllowedByDataMode(current)) {
        showNotice("Scheduling is limited to [SYNTHETIC-E2E] candidates with .invalid email addresses.", true);
        return;
      }
      if (current[c.status] !== STATUS.waitingManualScheduling) {
        await reconcileAfterFailure(candidateId);
        showNotice("Candidate status changed. No schedule was created; refresh and verify the current state.", true);
        return;
      }
      const existingSchedules = await findRound1Schedules(candidateId);
      const activeSchedules = existingSchedules.filter(isActiveSchedule);
      const proposals = existingSchedules.filter((row) => row[interview.status] === SCHEDULE_STATUS.proposed);
      if (existingSchedules.some((row) => !isKnownScheduleState(row)) ||
          activeSchedules.length || proposals.length > 1 ||
          (scheduleMode === "promote" && proposals.length !== 1) ||
          (scheduleMode === "promote" && !isPendingInterviewResult(proposals[0])) ||
          (scheduleMode === "new" && proposals.length !== 0)) {
        await reconcileAfterFailure(candidateId);
        showNotice("Round 1 schedule state changed or is ambiguous. No schedule was written; reconcile the Candidate state.", true);
        return;
      }
      const ta = await getActiveReference("os_sr_ta", schedulingControl("scheduling-ta").value);
      const location = await getActiveReference("os_sr_loc", schedulingControl("scheduling-location").value);
      const userId = currentUserId();
      const changedAt = new Date().toISOString();
      const payload = {
        [`${interview.candidateNavigation}@odata.bind`]: `/${c.entitySetName}(${candidateId})`,
        [`${interview.taNavigation}@odata.bind`]: `/${ta.entitySetName}(${ta.id})`,
        [`${interview.locationNavigation}@odata.bind`]: `/${location.entitySetName}(${location.id})`,
        [interview.round]: interview.round1,
        [interview.result]: INTERVIEW_RESULT.pending,
        [interview.status]: SCHEDULE_STATUS.scheduled,
        [interview.changedAt]: changedAt,
        [interview.start]: start.toISOString(),
        [interview.end]: end.toISOString()
      };
      const notes = schedulingControl("scheduling-notes").value.trim();
      if (notes) payload[interview.notes] = notes;

      category = "SCHEDULE_CREATE_FAILED";
      scheduleCreateAttempted = true;
      let persistedScheduleId = scheduleMode === "promote"
        ? normalizeGuid(proposals[0][interview.id])
        : null;
      if (persistedScheduleId) {
        delete payload[`${interview.candidateNavigation}@odata.bind`];
        delete payload[interview.result];
        await xrm().WebApi.updateRecord(interview.logicalName, persistedScheduleId, payload);
      } else {
        const result = await xrm().WebApi.createRecord(interview.logicalName, payload);
        persistedScheduleId = result && typeof result.id === "string" ? normalizeGuid(result.id) : null;
      }
      if (!persistedScheduleId) throw new Error("DEV_DIRECT_WRITE_SCHEDULE_ID_MISSING");

      category = "SCHEDULE_READBACK_FAILED";
      const saved = await retrieveInterviewRecord(
        persistedScheduleId,
        candidateId,
        `?$select=${[interview.id, interview.round, interview.result, interview.status, interview.changedAt, interview.candidate, interview.ta, interview.location, interview.start, interview.end, interview.notes].join(",")}`,
        { ta: ta.id, location: location.id }
      );
      if (normalizeGuid(saved[interview.candidate]) !== candidateId ||
          normalizeGuid(saved[interview.ta]) !== ta.id ||
          normalizeGuid(saved[interview.location]) !== location.id ||
          saved[interview.round] !== interview.round1 ||
          saved[interview.result] !== INTERVIEW_RESULT.pending ||
          saved[interview.status] !== SCHEDULE_STATUS.scheduled ||
          !sameInstant(saved[interview.changedAt], changedAt) ||
          Date.parse(saved[interview.start]) !== start.getTime() ||
          Date.parse(saved[interview.end]) !== end.getTime()) {
        throw new Error("DEV_DIRECT_WRITE_SCHEDULE_READBACK_MISMATCH");
      }
      scheduleReadbackConfirmed = true;

      category = "SCHEDULE_CANDIDATE_STATUS_UPDATE_FAILED";
      const beforeStatusUpdate = await retrieveCandidateRecord(
        candidateId,
        `?$select=${[c.id, c.name, c.email, c.status].join(",")}`
      );
      if (!isCandidateAllowedByDataMode(beforeStatusUpdate) ||
          beforeStatusUpdate[c.status] !== STATUS.waitingManualScheduling) {
        throw new Error("DEV_DIRECT_WRITE_CANDIDATE_STATUS_CHANGED_AFTER_SCHEDULE");
      }
      statusUpdateAttempted = true;
      await xrm().WebApi.updateRecord(c.logicalName, candidateId, {
        [c.status]: STATUS.round1Scheduled
      });
      statusUpdated = true;

      category = "SCHEDULE_STATUS_HISTORY_CREATE_FAILED";
      await xrm().WebApi.createRecord(history.logicalName, {
        [`${history.candidateNavigation}@odata.bind`]: `/${c.entitySetName}(${candidateId})`,
        [`${history.actorNavigation}@odata.bind`]: `/systemusers(${userId})`,
        [history.previous]: STATUS.waitingManualScheduling,
        [history.current]: STATUS.round1Scheduled,
        [history.changedAt]: new Date().toISOString(),
        [history.correlation]: newCorrelationId(),
        [history.action]: "ScheduleRound1",
        [history.reason]: "DEV Candidate Management / Schedule Round 1"
      });
      historyCreated = true;

      category = "SCHEDULE_REFRESH_FAILED";
      schedulingControl("scheduling-form").reset();
      schedulingPanel.hidden = true;
      if (await refreshCandidates() === false) throw new Error("CANDIDATE_LIST_REFRESH_SUPERSEDED");
      if (!(await openCandidate(candidateId))) {
        throw new Error("DEV_DIRECT_WRITE_SCHEDULE_DETAIL_REFRESH_FAILED");
      }
      showNotice(scheduleMode === "promote"
        ? "Proposed Round 1 schedule confirmed and Candidate moved to Round 1 Scheduled."
        : "Round 1 schedule saved and Candidate moved to Round 1 Scheduled.");
    } catch (error) {
      logSafeFailure(`DEV_DIRECT_WRITE_${category}`, error);
      if (scheduleCreateAttempted) scheduleRetryBlockedCandidates.add(candidateId.toLowerCase());
      const reconciled = await reconcileAfterFailure(candidateId);
      let message;
      if (!scheduleCreateAttempted) {
        message = "Schedule could not be submitted. No schedule write was attempted; verify the selected DEV references and try again.";
      } else if (!scheduleReadbackConfirmed) {
        message = "Schedule creation or readback is uncertain. Candidate status was not updated; refresh and reconcile before any retry.";
      } else if (!statusUpdateAttempted || !statusUpdated) {
        message = "Schedule was persisted, but the Candidate status update failed or is uncertain. The schedule remains; no Status History was fabricated. Reconcile before retrying.";
      } else if (!historyCreated) {
        message = "Schedule and Candidate status were persisted, but Status History creation failed or is uncertain. No compensation or retry was performed; reconcile the current state.";
      } else {
        message = "Schedule, Candidate status, and Status History were saved, but the UI refresh failed. Refresh to verify the current server state.";
      }
      showNotice(reconciled ? message : `${message} Server-state refresh was incomplete.`, true);
    } finally {
      setBusy(false);
    }
  }

  async function rescheduleRound1() {
    if (busy || !selectedCandidate || !canManageSchedule()) return;
    hideNotice();
    const c = TABLES.candidate;
    const interview = TABLES.interview;
    const history = TABLES.history;
    const candidateId = normalizeGuid(selectedCandidate[c.id]);
    const previousScheduleId = normalizeGuid(selectedSchedule[interview.id]);
    const reason = schedulingControl("scheduling-reason").value.trim();
    const start = localDateTime(schedulingControl("scheduling-date").value, schedulingControl("scheduling-time").value);
    const end = localDateTime(schedulingControl("scheduling-date").value, schedulingControl("scheduling-end-time").value);
    if (!reason) {
      showNotice("Enter a Reschedule Reason.", true);
      return;
    }
    if (!start || !end || start.getTime() <= Date.now() || end <= start) {
      showNotice("Choose a future date and an End Time later than the Start Time on the same date.", true);
      return;
    }
    if (!isDevConfiguration() || !isCandidateAllowedByDataMode(selectedCandidate)) {
      showNotice("Rescheduling is unavailable for this candidate under the configured data mode.", true);
      return;
    }

    setBusy(true);
    let category = "RESCHEDULE_CANDIDATE_READ_FAILED";
    let scheduleUpdateAttempted = false;
    let oldScheduleReadbackConfirmed = false;
    let proposalCreateAttempted = false;
    let proposalReadbackConfirmed = false;
    let candidateStatusUpdateAttempted = false;
    let candidateStatusUpdated = false;
    let historyCreated = false;
    try {
      const current = await retrieveCandidateRecord(
        candidateId,
        `?$select=${[c.id, c.name, c.email, c.status].join(",")}`
      );
      if (!isCandidateAllowedByDataMode(current) || current[c.status] !== STATUS.round1Scheduled) {
        await reconcileAfterFailure(candidateId);
        showNotice("Reschedule is available only while the synthetic Candidate is Round 1 Scheduled.", true);
        return;
      }

      category = "RESCHEDULE_SCHEDULE_READ_FAILED";
      const schedules = await findRound1Schedules(candidateId);
      const activeSchedules = schedules.filter(isActiveSchedule);
      if (schedules.some((row) => !isKnownScheduleState(row)) ||
          activeSchedules.length !== 1 ||
          normalizeGuid(activeSchedules[0][interview.id]) !== previousScheduleId ||
          !isPendingInterviewResult(activeSchedules[0])) {
        await reconcileAfterFailure(candidateId);
        showNotice("Exactly one active pending Round 1 schedule could not be verified. No reschedule was written.", true);
        return;
      }

      const ta = await getActiveReference("os_sr_ta", schedulingControl("scheduling-ta").value);
      const location = await getActiveReference("os_sr_loc", schedulingControl("scheduling-location").value);
      const userId = currentUserId();
      const changedAt = new Date().toISOString();
      category = "RESCHEDULE_OLD_SCHEDULE_UPDATE_FAILED";
      scheduleUpdateAttempted = true;
      await xrm().WebApi.updateRecord(interview.logicalName, previousScheduleId, {
        [interview.status]: SCHEDULE_STATUS.superseded,
        [interview.reason]: reason,
        [interview.changedAt]: changedAt
      });

      category = "RESCHEDULE_OLD_SCHEDULE_READBACK_FAILED";
      const superseded = await retrieveInterviewRecord(
        previousScheduleId,
        candidateId,
        `?$select=${[interview.id, interview.candidate, interview.round, interview.result, interview.status, interview.reason, interview.changedAt].join(",")}`
      );
      if (normalizeGuid(superseded[interview.candidate]) !== candidateId ||
          superseded[interview.round] !== interview.round1 ||
          superseded[interview.status] !== SCHEDULE_STATUS.superseded ||
          superseded[interview.reason] !== reason ||
          !sameInstant(superseded[interview.changedAt], changedAt) ||
          !isPendingInterviewResult(superseded)) {
        throw new Error("DEV_DIRECT_WRITE_SUPERSEDED_SCHEDULE_READBACK_MISMATCH");
      }
      oldScheduleReadbackConfirmed = true;

      const payload = {
        [`${interview.candidateNavigation}@odata.bind`]: `/${c.entitySetName}(${candidateId})`,
        [`${interview.taNavigation}@odata.bind`]: `/${ta.entitySetName}(${ta.id})`,
        [`${interview.locationNavigation}@odata.bind`]: `/${location.entitySetName}(${location.id})`,
        [interview.round]: interview.round1,
        [interview.result]: INTERVIEW_RESULT.pending,
        [interview.status]: SCHEDULE_STATUS.proposed,
        [interview.reason]: reason,
        [interview.changedAt]: changedAt,
        [interview.start]: start.toISOString(),
        [interview.end]: end.toISOString()
      };
      const notes = schedulingControl("scheduling-notes").value.trim();
      if (notes) payload[interview.notes] = notes;

      category = "RESCHEDULE_PROPOSAL_CREATE_FAILED";
      proposalCreateAttempted = true;
      const created = await xrm().WebApi.createRecord(interview.logicalName, payload);
      const proposalId = created && typeof created.id === "string" ? normalizeGuid(created.id) : null;
      if (!proposalId) throw new Error("DEV_DIRECT_WRITE_RESCHEDULE_PROPOSAL_ID_MISSING");

      category = "RESCHEDULE_PROPOSAL_READBACK_FAILED";
      const proposal = await retrieveInterviewRecord(
        proposalId,
        candidateId,
        `?$select=${[interview.id, interview.candidate, interview.round, interview.ta, interview.location, interview.result, interview.status, interview.reason, interview.changedAt, interview.start, interview.end].join(",")}`,
        { ta: ta.id, location: location.id }
      );
      if (normalizeGuid(proposal[interview.candidate]) !== candidateId ||
          normalizeGuid(proposal[interview.ta]) !== ta.id ||
          normalizeGuid(proposal[interview.location]) !== location.id ||
          proposal[interview.round] !== interview.round1 ||
          proposal[interview.result] !== INTERVIEW_RESULT.pending ||
          proposal[interview.status] !== SCHEDULE_STATUS.proposed ||
          proposal[interview.reason] !== reason ||
          !sameInstant(proposal[interview.changedAt], changedAt) ||
          Date.parse(proposal[interview.start]) !== start.getTime() ||
          Date.parse(proposal[interview.end]) !== end.getTime()) {
        throw new Error("DEV_DIRECT_WRITE_RESCHEDULE_PROPOSAL_READBACK_MISMATCH");
      }
      proposalReadbackConfirmed = true;

      category = "RESCHEDULE_CANDIDATE_STATUS_UPDATE_FAILED";
      const beforeStatusUpdate = await retrieveCandidateRecord(
        candidateId,
        `?$select=${[c.id, c.name, c.email, c.status].join(",")}`
      );
      if (!isCandidateAllowedByDataMode(beforeStatusUpdate) ||
          beforeStatusUpdate[c.status] !== STATUS.round1Scheduled) {
        throw new Error("DEV_DIRECT_WRITE_CANDIDATE_STATUS_CHANGED_DURING_RESCHEDULE");
      }
      candidateStatusUpdateAttempted = true;
      await xrm().WebApi.updateRecord(c.logicalName, candidateId, {
        [c.status]: STATUS.needCall
      });
      candidateStatusUpdated = true;

      category = "RESCHEDULE_STATUS_HISTORY_CREATE_FAILED";
      await xrm().WebApi.createRecord(history.logicalName, {
        [`${history.candidateNavigation}@odata.bind`]: `/${c.entitySetName}(${candidateId})`,
        [`${history.actorNavigation}@odata.bind`]: `/systemusers(${userId})`,
        [history.previous]: STATUS.round1Scheduled,
        [history.current]: STATUS.needCall,
        [history.changedAt]: new Date().toISOString(),
        [history.correlation]: newCorrelationId(),
        [history.action]: "RescheduleRound1",
        [history.reason]: `DEV Candidate Management / Reschedule Round 1: ${reason}`
      });
      historyCreated = true;

      category = "RESCHEDULE_REFRESH_FAILED";
      schedulingControl("scheduling-form").reset();
      schedulingPanel.hidden = true;
      scheduleMode = "new";
      if (await refreshCandidates() === false) throw new Error("CANDIDATE_LIST_REFRESH_SUPERSEDED");
      if (!(await openCandidate(candidateId))) {
        throw new Error("DEV_DIRECT_WRITE_RESCHEDULE_DETAIL_REFRESH_FAILED");
      }
      showNotice("Round 1 rescheduled. The previous schedule is preserved as Superseded, the replacement is Proposed, and the Candidate returned to Need Call Candidate.");
    } catch (error) {
      logSafeFailure(`DEV_DIRECT_WRITE_${category}`, error);
      if (scheduleUpdateAttempted || proposalCreateAttempted) {
        scheduleRetryBlockedCandidates.add(candidateId.toLowerCase());
      }
      const reconciled = await reconcileAfterFailure(candidateId);
      let message;
      if (!scheduleUpdateAttempted) {
        message = "Reschedule was not submitted. No schedule write was attempted; verify the Candidate and selected DEV references.";
      } else if (!oldScheduleReadbackConfirmed) {
        message = "The previous schedule update or readback is uncertain. No replacement was submitted and no Candidate status change was attempted.";
      } else if (!proposalCreateAttempted || !proposalReadbackConfirmed) {
        message = "The previous schedule is preserved as Superseded; replacement persistence is incomplete or uncertain. Candidate status was not changed. Do not retry blindly.";
      } else if (!candidateStatusUpdateAttempted || !candidateStatusUpdated) {
        message = "The superseded schedule and Proposed replacement were persisted, but the Candidate status update failed or is uncertain. No Status History was fabricated.";
      } else if (!historyCreated) {
        message = "Schedules and Candidate status were persisted, but Status History creation failed or is uncertain. No compensation or retry was performed.";
      } else {
        message = "Reschedule data was persisted, but the UI refresh failed. Refresh to verify the current server state.";
      }
      showNotice(reconciled ? message : `${message} Server-state refresh was incomplete.`, true);
    } finally {
      setBusy(false);
    }
  }

  async function cancelRound1ThroughCore(event) {
    event.preventDefault();
    if (busy || !selectedCandidate || !canManageSchedule()) return;
    hideNotice();
    const c = TABLES.candidate;
    const candidateId = normalizeGuid(selectedCandidate[c.id]);
    const reason = $("cancellation-reason").value.trim();
    if (!reason) {
      showNotice("Enter a Cancellation Reason.", true);
      return;
    }
    if (!isCandidateCoreEnabled() || !isCandidateAllowedByDataMode(selectedCandidate)) {
      showNotice("Cancellation is unavailable for this candidate under the configured data mode.", true);
      return;
    }
    setBusy(true);
    try {
      const { result } = await invokeCandidateCore("CancelRound1", {
        CandidateId: candidateId,
        ExpectedStatus: STATUS.round1Scheduled,
        Reason: reason
      });
      assertCandidateCoreStatus(result, STATUS.needCall);
      $("cancellation-form").reset();
      $("cancellation-panel").hidden = true;
      await refreshCoreCandidate(candidateId);
      showNotice("Round 1 schedule cancelled and preserved. Candidate returned to Need Call Candidate.");
    } catch (error) {
      await reportCandidateCoreFailure("CancelRound1", candidateId, error);
    } finally {
      setBusy(false);
    }
  }

  async function cancelRound1(event) {
    if (!isDevFallbackEnabled()) return cancelRound1ThroughCore(event);
    event.preventDefault();
    if (busy || !selectedCandidate || !canManageSchedule()) return;
    hideNotice();
    const c = TABLES.candidate;
    const interview = TABLES.interview;
    const history = TABLES.history;
    const candidateId = normalizeGuid(selectedCandidate[c.id]);
    const scheduleId = normalizeGuid(selectedSchedule[interview.id]);
    const reason = $("cancellation-reason").value.trim();
    if (!reason) {
      showNotice("Enter a Cancellation Reason.", true);
      return;
    }
    if (!isDevConfiguration() || !isCandidateAllowedByDataMode(selectedCandidate)) {
      showNotice("Cancellation is unavailable for this candidate under the configured data mode.", true);
      return;
    }

    setBusy(true);
    let category = "CANCELLATION_CANDIDATE_READ_FAILED";
    let scheduleUpdateAttempted = false;
    let scheduleReadbackConfirmed = false;
    let candidateStatusUpdateAttempted = false;
    let candidateStatusUpdated = false;
    let historyCreated = false;
    try {
      const current = await retrieveCandidateRecord(
        candidateId,
        `?$select=${[c.id, c.name, c.email, c.status].join(",")}`
      );
      if (!isCandidateAllowedByDataMode(current) || current[c.status] !== STATUS.round1Scheduled) {
        await reconcileAfterFailure(candidateId);
        showNotice("Cancel Round 1 is available only while the synthetic Candidate is Round 1 Scheduled.", true);
        return;
      }

      category = "CANCELLATION_SCHEDULE_READ_FAILED";
      const schedules = await findRound1Schedules(candidateId);
      const activeSchedules = schedules.filter(isActiveSchedule);
      if (schedules.some((row) => !isKnownScheduleState(row)) ||
          schedules.some((row) => row[interview.status] === SCHEDULE_STATUS.proposed) ||
          activeSchedules.length !== 1 ||
          normalizeGuid(activeSchedules[0][interview.id]) !== scheduleId ||
          !isPendingInterviewResult(activeSchedules[0])) {
        await reconcileAfterFailure(candidateId);
        showNotice("Exactly one active pending Round 1 schedule could not be verified. No cancellation was written.", true);
        return;
      }

      const changedAt = new Date().toISOString();
      const userId = currentUserId();
      category = "CANCELLATION_SCHEDULE_UPDATE_FAILED";
      scheduleUpdateAttempted = true;
      await xrm().WebApi.updateRecord(interview.logicalName, scheduleId, {
        [interview.status]: SCHEDULE_STATUS.cancelled,
        [interview.reason]: reason,
        [interview.changedAt]: changedAt
      });

      category = "CANCELLATION_SCHEDULE_READBACK_FAILED";
      const cancelled = await retrieveInterviewRecord(
        scheduleId,
        candidateId,
        `?$select=${[interview.id, interview.candidate, interview.round, interview.result, interview.status, interview.reason, interview.changedAt].join(",")}`
      );
      if (normalizeGuid(cancelled[interview.candidate]) !== candidateId ||
          cancelled[interview.round] !== interview.round1 ||
          cancelled[interview.status] !== SCHEDULE_STATUS.cancelled ||
          cancelled[interview.reason] !== reason ||
          !sameInstant(cancelled[interview.changedAt], changedAt) ||
          !isPendingInterviewResult(cancelled)) {
        throw new Error("DEV_DIRECT_WRITE_CANCELLED_SCHEDULE_READBACK_MISMATCH");
      }
      scheduleReadbackConfirmed = true;

      category = "CANCELLATION_CANDIDATE_STATUS_UPDATE_FAILED";
      const beforeStatusUpdate = await retrieveCandidateRecord(
        candidateId,
        `?$select=${[c.id, c.name, c.email, c.status].join(",")}`
      );
      if (!isCandidateAllowedByDataMode(beforeStatusUpdate) ||
          beforeStatusUpdate[c.status] !== STATUS.round1Scheduled) {
        throw new Error("DEV_DIRECT_WRITE_CANDIDATE_STATUS_CHANGED_DURING_CANCELLATION");
      }
      candidateStatusUpdateAttempted = true;
      await xrm().WebApi.updateRecord(c.logicalName, candidateId, {
        [c.status]: STATUS.needCall
      });
      candidateStatusUpdated = true;

      category = "CANCELLATION_STATUS_HISTORY_CREATE_FAILED";
      await xrm().WebApi.createRecord(history.logicalName, {
        [`${history.candidateNavigation}@odata.bind`]: `/${c.entitySetName}(${candidateId})`,
        [`${history.actorNavigation}@odata.bind`]: `/systemusers(${userId})`,
        [history.previous]: STATUS.round1Scheduled,
        [history.current]: STATUS.needCall,
        [history.changedAt]: new Date().toISOString(),
        [history.correlation]: newCorrelationId(),
        [history.action]: "CancelRound1",
        [history.reason]: `DEV Candidate Management / Cancel Round 1: ${reason}`
      });
      historyCreated = true;

      category = "CANCELLATION_REFRESH_FAILED";
      $("cancellation-form").reset();
      $("cancellation-panel").hidden = true;
      if (await refreshCandidates() === false) throw new Error("CANDIDATE_LIST_REFRESH_SUPERSEDED");
      if (!(await openCandidate(candidateId))) {
        throw new Error("DEV_DIRECT_WRITE_CANCELLATION_DETAIL_REFRESH_FAILED");
      }
      showNotice("Round 1 schedule cancelled and preserved. Candidate returned to Need Call Candidate.");
    } catch (error) {
      logSafeFailure(`DEV_DIRECT_WRITE_${category}`, error);
      if (scheduleUpdateAttempted) scheduleRetryBlockedCandidates.add(candidateId.toLowerCase());
      const reconciled = await reconcileAfterFailure(candidateId);
      let message;
      if (!scheduleUpdateAttempted) {
        message = "Cancellation was not submitted. No schedule write was attempted; verify the Candidate and reason.";
      } else if (!scheduleReadbackConfirmed) {
        message = "Schedule cancellation or readback is uncertain. Candidate status was not changed.";
      } else if (!candidateStatusUpdateAttempted || !candidateStatusUpdated) {
        message = "The schedule is preserved as Cancelled, but the Candidate status update failed or is uncertain. No Status History was fabricated.";
      } else if (!historyCreated) {
        message = "The schedule and Candidate status were persisted, but Status History creation failed or is uncertain. No compensation or retry was performed.";
      } else {
        message = "Cancellation was persisted, but the UI refresh failed. Refresh to verify the current server state.";
      }
      showNotice(reconciled ? message : `${message} Server-state refresh was incomplete.`, true);
    } finally {
      setBusy(false);
    }
  }

  async function loadTableMetadata(table) {
    const metadata = await xrm().Utility.getEntityMetadata(table.logicalName);
    table.id = metadata.PrimaryIdAttribute;
    if (!table.id || !metadata.EntitySetName) throw new Error("Table metadata is incomplete.");
    table.entitySetName = metadata.EntitySetName;
  }

  async function showCallPanel(candidate) {
    if (!isCandidateAllowedByDataMode(candidate)) {
      showNotice("This action is unavailable for the selected candidate under the configured data mode.", true);
      return;
    }
    if (!canRecordCall(candidate[TABLES.candidate.status])) {
      showNotice("Record Call is available only when the Candidate status is Need Call Candidate.", true);
      return;
    }
    if (await openCandidate(candidate[TABLES.candidate.id]) &&
        selectedCandidate && selectedCandidate[TABLES.candidate.id] === candidate[TABLES.candidate.id]) {
      $("call-entry-panel").scrollIntoView({ behavior: "smooth", block: "center" });
      $("call-outcome").focus();
    }
  }

  function updateBookingContextControls() {
    const operation = $("booking-operation").value;
    const cancel = operation === "cancel";
    const interviewType = $("booking-interview-type").value;
    const offline = !cancel && interviewType === "offline";
    const reasonRequired = operation === "reschedule" || cancel;
    $("booking-interview-type-field").hidden = cancel;
    $("booking-room-field").hidden = !offline;
    $("booking-room").disabled = !offline;
    $("booking-room").required = offline;
    if (!offline) $("booking-room").value = "";
    $("booking-reason-field").hidden = !reasonRequired;
    $("booking-reason").disabled = !reasonRequired;
    $("booking-reason").required = reasonRequired;
    $("booking-reason-label").textContent = cancel ? "Cancellation Reason (required)" : "Reschedule Reason (required)";
    $("booking-check").hidden = cancel;
    $("booking-confirm").textContent = operation === "reschedule" ? "Reschedule" : cancel ? "Cancel Booking" : "Create Schedule";
    $("booking-context-status").textContent = cancel
      ? "External cancellation is not connected. No calendar or Candidate records will change here."
      : `${offline ? "Offline requires Assigned TA and Meeting Room." : interviewType === "online"
        ? "Online requires Assigned TA only." : "Select Online or Offline. Both require Assigned TA."} ` +
        "Availability has not been checked. External booking is disabled; use the existing manual workflow if needed.";
  }

  async function showBookingContext() {
    if (busy || !workspaceReady || !referencesReady || !isCandidateCoreEnabled() ||
        referenceMode !== "NORMAL" || environmentPolicy.syntheticDataOnly || !selectedCandidate) return;
    const selected = selectedCandidate;
    const c = TABLES.candidate;
    const i = TABLES.interview;
    hideNotice();
    setBusy(true);
    try {
      const id = normalizeGuid(selected[c.id]).toLowerCase();
      const [candidate, schedules] = await Promise.all([
        retrieveCandidateRecord(id, `?$select=${[c.id, c.number, c.name, c.email, c.assignedTa, c.status, "statecode"].join(",")}`),
        retrieveAll(i.logicalName,
          `?$select=${[i.id, i.candidate, i.location, i.start, i.end, i.status, i.result].join(",")}` +
          `&$filter=${encodeURIComponent(`${relatedCandidateFilter(i, id, `${i.round} eq ${i.round1}`)} and statecode eq 0`)}`)
      ]);
      if (selected !== selectedCandidate || !isCandidateAllowedByDataMode(candidate) ||
          normalizeGuid(candidate[c.id]).toLowerCase() !== id || candidate.statecode !== 0 ||
          schedules.some((row) => normalizeGuid(row[i.candidate]).toLowerCase() !== id || !isKnownScheduleState(row))) {
        throw new Error("BOOKING_CONTEXT_MISMATCH");
      }
      const active = schedules.filter(isActiveSchedule);
      const proposed = schedules.filter((row) => row[i.status] === SCHEDULE_STATUS.proposed);
      const canCreate = candidate[c.status] === STATUS.waitingManualScheduling && !active.length && proposed.length <= 1;
      const canManage = candidate[c.status] === STATUS.round1Scheduled && active.length === 1 &&
        !proposed.length && isPendingInterviewResult(active[0]);
      if (!canCreate && !canManage) {
        showNotice("Booking context requires a Candidate waiting for scheduling or exactly one current Round 1 schedule with a pending result.", true);
        return;
      }
      const schedule = canManage ? active[0] : proposed[0];
      const ta = candidate[c.assignedTa];
      const [taName, roomName] = await Promise.all([
        ta ? getActiveReference("os_sr_ta", ta).then(() => getLookupName("os_sr_ta", ta)) : "",
        schedule && schedule[i.location] ? getLookupName("os_sr_loc", schedule[i.location]) : ""
      ]);
      if (selected !== selectedCandidate) throw new Error("BOOKING_CONTEXT_SELECTION_CHANGED");
      const details = $("booking-context-details");
      details.replaceChildren();
      for (const [label, value] of [
        ["Candidate ID", id], ["Candidate Number", candidate[c.number]], ["Candidate Name", candidate[c.name]],
        ["Candidate Email", candidate[c.email]], ["Assigned TA", taName || "Not assigned"],
        ["Schedule ID", schedule ? normalizeGuid(schedule[i.id]) : "No existing schedule"],
        ["Schedule Status", schedule ? scheduleStatusLabel(schedule) : ""],
        ["Schedule Start", schedule ? formatDate(schedule[i.start]) : ""],
        ["Schedule End", schedule ? formatDate(schedule[i.end]) : ""], ["Existing Room", roomName]
      ]) {
        const item = document.createElement("div");
        item.className = "detail-item";
        const term = document.createElement("dt");
        const description = document.createElement("dd");
        term.textContent = label;
        description.textContent = value || "-";
        item.append(term, description);
        details.append(item);
      }
      const operations = $("booking-operation");
      operations.replaceChildren();
      if (canManage) {
        addOption(operations, "reschedule", "Reschedule");
        addOption(operations, "cancel", "Cancel");
      } else {
        addOption(operations, "create", "Create Schedule");
      }
      $("booking-interview-type").value = "";
      $("booking-room").replaceChildren(...Array.from(schedulingControl("scheduling-location").options,
        (option) => option.cloneNode(true)));
      updateBookingContextControls();
      $("booking-context").showModal();
    } catch (error) {
      if (selected !== selectedCandidate) return;
      logSafeFailure("BOOKING_CONTEXT_READ_FAILED", error);
      showNotice("Booking context could not be verified. Reload the Candidate details and check that Assigned TA and the current schedule are accessible.", true);
    } finally {
      setBusy(false);
    }
  }

  function showCandidateCreateForm() {
    if (busy || $("open-create-candidate").disabled) return;
    hideNotice();
    $("candidate-browse-view").hidden = true;
    $("open-create-candidate").hidden = true;
    $("candidate-create-panel").hidden = false;
    $("candidate-name").focus();
  }

  function returnToCandidateList() {
    $("candidate-form").reset();
    $("candidate-create-panel").hidden = true;
    $("candidate-browse-view").hidden = false;
    $("open-create-candidate").hidden = false;
    const focusTarget = $("open-create-candidate").disabled ? "list-heading" : "open-create-candidate";
    $(focusTarget).focus();
  }

  async function createCandidateThroughCore(event) {
    event.preventDefault();
    if (busy || candidateCreateRetryBlocked || $("candidate-create-panel").hidden || $("create-button").disabled) return;
    hideNotice();
    const candidateName = $("candidate-name").value.trim();
    const candidateEmail = $("candidate-email").value.trim();
    const candidatePhone = $("candidate-phone").value.trim();
    const candidateCvUrl = $("candidate-cv-url").value.trim();
    if (!candidateName || !candidateEmail) {
      showNotice("Candidate Name and Email are required.", true);
      return;
    }
    if (!isValidCandidateCvUrl(candidateCvUrl)) {
      showNotice("Candidate CV URL must be an HTTPS URL without embedded credentials.", true);
      return;
    }
    if (environmentPolicy.syntheticDataOnly && !isSyntheticInput(candidateName, candidateEmail)) {
      showNotice("The configured data mode accepts only synthetic names and reserved .invalid email addresses.", true);
      return;
    }
    if (!isCandidateCoreEnabled()) {
      showNotice("Candidate Core is unavailable until valid environment configuration is loaded.", true);
      return;
    }

    setBusy(true);
    let candidateId = null;
    let coreInvoked = false;
    try {
      const c = TABLES.candidate;
      const correlationId = newCorrelationId();
      const [position, source, assignedTa] = await Promise.all([
        getSelectedActiveReference("os_sr_pos", "candidate-position"),
        getSelectedActiveReference("os_sr_csrc", "candidate-source"),
        getSelectedActiveReference("os_sr_ta", "candidate-assigned-ta")
      ]);
      const inputs = {
        CandidateName: candidateName,
        CandidateEmail: candidateEmail
      };
      if (candidatePhone) inputs.CandidatePhone = candidatePhone;
      if (candidateCvUrl) inputs.CandidateCvUrl = candidateCvUrl;
      if (position) inputs.PositionId = position.id;
      if (source) inputs.CandidateSourceId = source.id;
      if (assignedTa) inputs.AssignedTaId = assignedTa.id;
      coreInvoked = true;
      const { result } = await invokeCandidateCore("CreateCandidate", inputs, correlationId, () => {
        candidateCreateRetryBlocked = true;
      });
      candidateId = normalizeGuid(result.CreatedCandidateId);
      if (typeof result.CandidateNumber !== "string" ||
          !result.CandidateNumber.trim() || result.CandidateNumber.length > 100) {
        throw new Error("CANDIDATE_CORE_CREATE_RESPONSE_INVALID");
      }
      candidateCreateRetryBlocked = false;
      returnToCandidateList();
      $("candidate-search").value = "";
      $("candidate-status-filter").value = "";
      if (referenceMode !== "NORMAL") {
        await refreshCoreCandidate(candidateId);
        showNotice(`Candidate ${result.CandidateNumber} created successfully through Candidate Core.`);
        return;
      }
      $("detail-panel").hidden = true;
      try {
        await refreshCandidates({ resetPage: true });
      } catch (error) {
        logSafeFailure("CANDIDATE_CORE_CREATE_LIST_REFRESH_FAILED", error);
        showNotice(`Candidate ${result.CandidateNumber} was created, but the list could not be refreshed. Use Refresh to reload the list.`, true);
        return;
      }
      showNotice(`Candidate ${result.CandidateNumber} created successfully through Candidate Core.`);
    } catch (error) {
      if (coreInvoked) {
        if (error && typeof error.operationFailure === "string" &&
            error.operationFailure.startsWith("AUTHORIZATION:")) {
          candidateCreateRetryBlocked = false;
        }
        await reportCandidateCoreFailure("CreateCandidate", candidateId, error);
      } else {
        logSafeFailure("CANDIDATE_CORE_REFERENCE_REVALIDATION_FAILED", error);
        showNotice("A selected reference is no longer active or available under the configured data policy. Refresh and try again.", true);
      }
    } finally {
      setBusy(false);
    }
  }

  async function createCandidate(event) {
    if (!isDevFallbackEnabled()) return createCandidateThroughCore(event);
    event.preventDefault();
    if (busy || candidateCreateRetryBlocked || $("candidate-create-panel").hidden || $("create-button").disabled) return;
    hideNotice();
    const candidateName = $("candidate-name").value.trim();
    const candidateEmail = $("candidate-email").value.trim();
    const candidatePhone = $("candidate-phone").value.trim();
    const candidateCvUrl = $("candidate-cv-url").value.trim();
    if (!candidateName || !candidateEmail) {
      showNotice("Candidate Name and Email are required.", true);
      return;
    }
    if (!candidateName.startsWith("[SYNTHETIC-E2E]") ||
        !/^[^@\s]+@[^@\s]+\.invalid$/i.test(candidateEmail)) {
      showNotice("This DEV console accepts only [SYNTHETIC-E2E] names and reserved .invalid email addresses.", true);
      return;
    }
    if (!isValidCandidateCvUrl(candidateCvUrl)) {
      showNotice("Candidate CV URL must be an HTTPS URL without embedded credentials.", true);
      return;
    }
    if (!isDevConfiguration()) {
      showNotice("DEV direct writes are unavailable in this environment.", true);
      return;
    }
    setBusy(true);
    const c = TABLES.candidate;
    let category = "CANDIDATE_CREATE_FAILED";
    let candidateId = null;
    let candidateCreated = false;
    let writeDispatched = false;
    try {
      const payload = {
        [c.name]: candidateName,
        [c.email]: candidateEmail,
        [c.status]: STATUS.needCall
      };
      if (candidatePhone) payload[c.phone] = candidatePhone;
      if (candidateCvUrl) payload[c.cvUrl] = candidateCvUrl;
      const [position, source, assignedTa] = await Promise.all([
        getSelectedActiveReference("os_sr_pos", "candidate-position"),
        getSelectedActiveReference("os_sr_csrc", "candidate-source"),
        getSelectedActiveReference("os_sr_ta", "candidate-assigned-ta")
      ]);
      if (position) {
        payload[`${c.positionNavigation}@odata.bind`] =
          `/${position.entitySetName}(${position.id})`;
      }
      if (source) {
        payload[`${c.sourceNavigation}@odata.bind`] =
          `/${source.entitySetName}(${source.id})`;
      }
      if (assignedTa) {
        payload[`${c.assignedTaNavigation}@odata.bind`] =
          `/${assignedTa.entitySetName}(${assignedTa.id})`;
      }
      writeDispatched = true;
      candidateCreateRetryBlocked = true;
      const result = await xrm().WebApi.createRecord(c.logicalName, payload);
      candidateId = result && typeof result.id === "string" ? normalizeGuid(result.id) : null;
      candidateCreated = Boolean(candidateId);
      if (!candidateId) {
        category = "CANDIDATE_READBACK_FAILED";
        throw new Error("DEV_DIRECT_WRITE_CANDIDATE_ID_MISSING");
      }

      category = "CANDIDATE_READBACK_FAILED";
      const candidate = await retrieveCandidateRecord(
        candidateId,
        `?$select=${candidateColumns().join(",")}`
      );
      if (!isCandidateAllowedByDataMode(candidate) || candidate[c.status] !== STATUS.needCall ||
          !candidate[c.number]) {
        throw new Error("DEV_DIRECT_WRITE_CANDIDATE_READBACK_INVALID");
      }
      candidateCreateRetryBlocked = false;
      returnToCandidateList();
      $("candidate-search").value = "";
      $("candidate-status-filter").value = "";
      category = "CANDIDATE_LIST_REFRESH_FAILED";
      if (await refreshCandidates() === false) throw new Error("CANDIDATE_LIST_REFRESH_SUPERSEDED");
      category = "CANDIDATE_DETAIL_READ_FAILED";
      if (!(await openCandidate(candidate[c.id]))) {
        throw new Error("DEV_DIRECT_WRITE_CANDIDATE_DETAIL_READ_FAILED");
      }
      showNotice("Candidate created successfully.");
    } catch (error) {
      if (!writeDispatched) {
        logSafeFailure("DEV_DIRECT_WRITE_REFERENCE_REVALIDATION_FAILED", error);
        showNotice("A selected reference is no longer active or available under the configured data policy. Refresh and try again.", true);
        return;
      }
      logSafeFailure(`DEV_DIRECT_WRITE_${category}`, error);
      const reconciled = await reconcileAfterFailure(candidateId);
      const message = candidateCreated && category === "CANDIDATE_READBACK_FAILED"
        ? "Candidate was created, but readback failed. Authoritatively reconcile the outcome before retrying; a refresh or reload alone does not confirm it."
        : failureMessage(category, candidateCreated);
      const blocked = candidateCreateRetryBlocked
        ? " Creation is blocked for this session; authoritatively reconcile the outcome before retrying. Reload alone does not confirm it."
        : "";
      showNotice(`${message}${reconciled ? "" : " Server-state refresh was incomplete."}${blocked}`, true);
    } finally {
      setBusy(false);
    }
  }

  function setCurrentReferenceOption(selectId, referenceId) {
    const select = $(selectId);
    const id = referenceId ? normalizeGuid(referenceId) : "";
    const existing = Array.from(select.options).find((option) =>
      option.value.toLowerCase() === id.toLowerCase());
    if (id && !existing) {
      const option = document.createElement("option");
      option.value = id;
      option.textContent = "Current reference (not selectable by policy)";
      select.insertBefore(option, select.options[1] || null);
    }
    select.value = existing ? existing.value : id;
  }

  function showEditCandidatePanel() {
    if (busy || !selectedCandidate || !isCandidateAllowedByDataMode(selectedCandidate)) return;
    const c = TABLES.candidate;
    $("edit-candidate-name").value = selectedCandidate[c.name] || "";
    $("edit-candidate-email").value = selectedCandidate[c.email] || "";
    $("edit-candidate-phone").value = selectedCandidate[c.phone] || "";
    $("edit-candidate-cv-url").value = selectedCandidate[c.cvUrl] || "";
    setCurrentReferenceOption("edit-candidate-position", selectedCandidate[c.position]);
    setCurrentReferenceOption("edit-candidate-source", selectedCandidate[c.source]);
    setCurrentReferenceOption("edit-candidate-assigned-ta", selectedCandidate[c.assignedTa]);
    $("edit-candidate-panel").hidden = false;
    $("edit-candidate-panel").scrollIntoView({ behavior: "smooth", block: "start" });
    $("edit-candidate-name").focus();
  }

  async function updateCandidateThroughCore(event) {
    event.preventDefault();
    if (busy || !selectedCandidate) return;
    hideNotice();
    const c = TABLES.candidate;
    if (!isCandidateAllowedByDataMode(selectedCandidate)) {
      showNotice("Candidate Core is unavailable for this Candidate under the configured data mode.", true);
      return;
    }
    let candidateId;
    try {
      candidateId = normalizeGuid(selectedCandidate[c.id]);
    } catch (error) {
      logSafeFailure("CANDIDATE_CORE_INVALID_CANDIDATE_REFERENCE", error);
      showNotice("Candidate reference is invalid. Refresh and select the Candidate again.", true);
      return;
    }
    const candidateName = $("edit-candidate-name").value.trim();
    const candidateEmail = $("edit-candidate-email").value.trim();
    const candidatePhone = $("edit-candidate-phone").value.trim();
    const candidateCvUrl = $("edit-candidate-cv-url").value.trim();
    if (!candidateName || !candidateEmail) {
      showNotice("Candidate Name and Email are required.", true);
      return;
    }
    if (environmentPolicy.syntheticDataOnly && !isSyntheticInput(candidateName, candidateEmail)) {
      showNotice("The configured data mode accepts only synthetic names and reserved .invalid email addresses.", true);
      return;
    }
    if (!isValidCandidateCvUrl(candidateCvUrl)) {
      showNotice("Candidate CV URL must be an HTTPS URL without embedded credentials.", true);
      return;
    }

    const inputs = {
      CandidateId: candidateId,
      ExpectedStatus: Number(selectedCandidate[c.status])
    };
    const baseline = {};
    const changedProfileFields = new Set();
    const addTextChange = (inputName, attribute, value, optional) => {
      const current = optional
        ? (selectedCandidate[attribute] || null)
        : (selectedCandidate[attribute] || "");
      const next = optional ? (value || null) : value;
      if (current !== next) {
        if (next !== null) inputs[inputName] = next;
        baseline[attribute] = current;
        changedProfileFields.add(inputName);
      }
    };
    const addLookupChange = (inputName, attribute, selectId) => {
      const selectedId = $(selectId).value;
      const next = selectedId ? normalizeGuid(selectedId) : null;
      const current = selectedCandidate[attribute]
        ? normalizeGuid(selectedCandidate[attribute])
        : null;
      if (!sameOptionalGuid(current, next)) {
        if (next !== null) inputs[inputName] = next;
        baseline[attribute] = current;
        changedProfileFields.add(inputName);
      }
    };
    addTextChange("CandidateName", c.name, candidateName, false);
    addTextChange("CandidateEmail", c.email, candidateEmail, false);
    addTextChange("CandidatePhone", c.phone, candidatePhone, true);
    addTextChange("CandidateCvUrl", c.cvUrl, candidateCvUrl, true);
    addLookupChange("PositionId", c.position, "edit-candidate-position");
    addLookupChange("CandidateSourceId", c.source, "edit-candidate-source");
    addLookupChange("AssignedTaId", c.assignedTa, "edit-candidate-assigned-ta");
    inputs.ProfileFieldMask = canonicalProfileFieldMask(changedProfileFields);
    if (Object.keys(baseline).length === 0) {
      showNotice("No profile changes to save.");
      return;
    }
    if (!Number.isInteger(inputs.ExpectedStatus)) {
      showNotice("Candidate status could not be verified. Refresh the Candidate and try again.", true);
      return;
    }

    setBusy(true);
    let coreInvoked = false;
    try {
      const attributes = Object.keys(baseline);
      const latest = await retrieveCandidateRecord(
        candidateId,
        `?$select=${attributes.join(",")}`
      );
      for (const attribute of attributes) {
        const isLookup = [c.position, c.source, c.assignedTa].includes(attribute);
        const current = isLookup
          ? (latest[attribute] ? normalizeGuid(latest[attribute]) : null)
          : (latest[attribute] == null ? (baseline[attribute] == null ? null : "") : latest[attribute]);
        const expected = baseline[attribute];
        if (isLookup ? !sameOptionalGuid(current, expected) : current !== expected) {
          await refreshCoreCandidate(candidateId);
          showNotice("Candidate profile changed since it was opened. Review the refreshed values before saving.", true);
          return;
        }
      }

      await Promise.all([
        inputs.PositionId ? getActiveReference("os_sr_pos", inputs.PositionId) : null,
        inputs.CandidateSourceId ? getActiveReference("os_sr_csrc", inputs.CandidateSourceId) : null,
        inputs.AssignedTaId ? getActiveReference("os_sr_ta", inputs.AssignedTaId) : null
      ]);
      coreInvoked = true;
      await invokeCandidateCore("UpdateCandidate", inputs, newCorrelationId());
      await refreshCoreCandidate(candidateId);
      showNotice("Candidate profile updated through Candidate Core.");
    } catch (error) {
      if (coreInvoked) {
        await reportCandidateCoreFailure("UpdateCandidate", candidateId, error);
      } else {
        logSafeFailure("CANDIDATE_PROFILE_PRECHECK_FAILED", error);
        showNotice("Candidate profile could not be verified; no update was sent. Refresh and try again.", true);
      }
    } finally {
      setBusy(false);
    }
  }

  async function recordCallThroughCore(event) {
    event.preventDefault();
    if (busy || !selectedCandidate) return;
    hideNotice();
    const c = TABLES.candidate;
    let candidateId;
    try {
      candidateId = normalizeGuid(selectedCandidate[c.id]);
    } catch (error) {
      logSafeFailure("CANDIDATE_CORE_INVALID_CANDIDATE_REFERENCE", error);
      showNotice("Candidate reference is invalid. Refresh the list and select the Candidate again.", true);
      return;
    }
    if (!isCandidateCoreEnabled() || !isCandidateAllowedByDataMode(selectedCandidate)) {
      showNotice("Candidate Core is unavailable for this candidate under the configured data mode.", true);
      return;
    }
    if (!canRecordCall(selectedCandidate[c.status])) {
      showNotice("Record Call is available only when the Candidate status is Need Call Candidate.", true);
      return;
    }
    if (callRetryBlockedCandidates.has(candidateId.toLowerCase())) {
      showNotice("A previous Call submission failed or is uncertain. Reconcile Call history before recording another Call; do not resubmit.", true);
      return;
    }
    const outcome = Number($("call-outcome").value);
    if (![OUTCOME.noAnswer, OUTCOME.answered, OUTCOME.callBackRequested].includes(outcome)) {
      showNotice("Choose a supported call outcome.", true);
      return;
    }
    const notes = $("call-notes").value;
    const currentStatus = selectedCandidate[c.status];
    const expectedStatus = outcome === OUTCOME.answered && currentStatus === STATUS.needCall
      ? STATUS.answered
      : currentStatus;
    let showSchedulingPanelAfterSave = false;
    let confirmedSuccess = false;
    let callConfirmed = false;
    let action = "RecordCall";
    const correlationId = newCorrelationId();
    const schedulingCorrelationId = newCorrelationId();
    setBusy(true);
    callRetryBlockedCandidates.add(candidateId.toLowerCase());
    try {
      const { result } = await invokeCandidateCore("RecordCall", {
        CandidateId: candidateId,
        ExpectedStatus: currentStatus,
        CallOutcome: outcome,
        ContactedAt: new Date().toISOString(),
        Notes: notes.trim() ? notes : undefined
      }, correlationId);
      assertCandidateCoreStatus(result, expectedStatus);
      await verifyRecordedCall(candidateId, correlationId, result, outcome, notes);
      callConfirmed = true;
      if (outcome === OUTCOME.answered && currentStatus === STATUS.needCall) {
        action = "ProceedToScheduling";
        callSchedulingCorrelations.set(candidateId.toLowerCase(), schedulingCorrelationId);
        const schedulingResult = await invokeCandidateCore("ProceedToScheduling", {
          CandidateId: candidateId,
          ExpectedStatus: STATUS.answered
        }, schedulingCorrelationId);
        assertCandidateCoreStatus(schedulingResult.result, STATUS.waitingManualScheduling);
      }
      await refreshCoreCandidate(candidateId);
      if (outcome === OUTCOME.answered &&
          (!selectedCandidate || selectedCandidate[c.status] !== STATUS.waitingManualScheduling))
        throw new Error("CALL_SCHEDULING_STATUS_READBACK_MISMATCH");
      showSchedulingPanelAfterSave = outcome === OUTCOME.answered;
      $("call-form").reset();
      callRetryBlockedCandidates.delete(candidateId.toLowerCase());
      callSchedulingCorrelations.delete(candidateId.toLowerCase());
      confirmedSuccess = true;
      showNotice(showSchedulingPanelAfterSave
        ? "Candidate moved to Waiting Manual Scheduling; Call and comments verified."
        : "Call and comments verified.");
    } catch (error) {
      await reportCandidateCoreFailure(action, candidateId, error, callConfirmed
        ? "The Call and comments were saved, but the workflow refresh or scheduling transition failed or is uncertain. Do not record the Call again. If the refreshed status is Candidate Answered, use Move to Waiting Manual Scheduling."
        : "Call persistence could not be confirmed. Comments remain in the form. Reconcile Call history before retrying; do not submit another Call blindly.");
    } finally {
      setBusy(false);
    }
    if (showSchedulingPanelAfterSave) showSchedulingPanel();
    if (confirmedSuccess) {
      setBusy(true);
      try {
        await xrm().Navigation.openAlertDialog({ text: "Call saved successfully." });
      } catch (error) {
        logSafeFailure("CALL_SUCCESS_DIALOG_FAILED", error);
        showNotice("Call saved successfully, but the success dialog could not be displayed.", true);
      } finally {
        setBusy(false);
      }
    }
  }

  async function verifyRecordedCall(candidateId, correlationId, result, outcome, notes) {
    const call = TABLES.call;
    const callId = normalizeGuid(result.CallLogId);
    const rows = await retrieveAll(call.logicalName,
      `?$select=${[call.id, call.candidate, call.correlation, call.outcome, call.notes].join(",")}` +
      `&$filter=${encodeURIComponent(relatedCandidateFilter(call, candidateId,
        `${call.id} eq ${callId}`))}&$top=2`);
    const matches = rows.filter((row) =>
      String(row[call.id]).toLowerCase() === callId.toLowerCase() &&
      String(row[call.candidate]).toLowerCase() === candidateId.toLowerCase() &&
      (environmentPolicy.candidateOperationMode === "SingleUserDev" ||
        String(row[call.correlation]).toLowerCase() === correlationId.toLowerCase()) &&
      row[call.outcome] === outcome);
    const expectedNotes = notes.trim() ? notes : "";
    if (matches.length !== 1 ||
        String(matches[0][call.notes] ?? "").replace(/\r\n/g, "\n") !==
          expectedNotes.replace(/\r\n/g, "\n"))
      throw new Error("CALL_COMMENTS_READBACK_MISMATCH");
  }

  async function recordCall(event) {
    if (!isDevFallbackEnabled()) return recordCallThroughCore(event);
    event.preventDefault();
    if (busy || !selectedCandidate) return;
    hideNotice();
    const c = TABLES.candidate;
    const call = TABLES.call;
    const history = TABLES.history;
    let candidateId;
    try {
      candidateId = normalizeGuid(selectedCandidate[c.id]);
    } catch (error) {
      logSafeFailure("DEV_DIRECT_WRITE_INVALID_CANDIDATE_REFERENCE", error);
      showNotice("Candidate reference is invalid. Refresh the list and select the Candidate again.", true);
      return;
    }
    if (!isDevConfiguration()) {
      showNotice("DEV direct writes are unavailable in this environment.", true);
      return;
    }
    if (!isCandidateAllowedByDataMode(selectedCandidate)) {
      showNotice("DEV direct write is limited to [SYNTHETIC-E2E] candidates with .invalid email addresses.", true);
      return;
    }
    if (callRetryBlockedCandidates.has(candidateId.toLowerCase())) {
      showNotice("A previous Call submission failed or is uncertain. Reconcile Call history before recording another Call; do not resubmit.", true);
      return;
    }
    const outcome = Number($("call-outcome").value);
    if (![OUTCOME.noAnswer, OUTCOME.answered, OUTCOME.callBackRequested].includes(outcome)) {
      showNotice("Choose a supported DEV call outcome.", true);
      return;
    }
    let category = "CANDIDATE_READ_FAILED";
    let callCreated = false;
    let statusUpdated = false;
    setBusy(true);
    try {
      const current = await retrieveCandidateRecord(
        candidateId,
        `?$select=${[c.id, c.name, c.email, c.status].join(",")}`
      );
      if (!isCandidateAllowedByDataMode(current)) {
        showNotice("DEV direct write is limited to [SYNTHETIC-E2E] candidates with .invalid email addresses.", true);
        return;
      }
      const previousStatus = current[c.status];
      if ([STATUS.offerExtended, STATUS.candidateFailed].includes(previousStatus)) {
        showNotice("No further workflow actions are available for this Candidate in the current DEV scope.", true);
        return;
      }
      const correlationId = newCorrelationId();
      category = "CALL_LOG_CREATE_FAILED";
      const userId = currentUserId();
      const payload = {
        [`${call.candidateNavigation}@odata.bind`]: `/${c.entitySetName}(${candidateId})`,
        [`${call.contactedByNavigation}@odata.bind`]: `/systemusers(${userId})`,
        [call.outcome]: outcome,
        [call.contactedAt]: new Date().toISOString(),
        [call.correlation]: correlationId
      };
      const notes = $("call-notes").value.trim();
      if (notes) payload[call.notes] = notes;

      callRetryBlockedCandidates.add(candidateId.toLowerCase());
      await xrm().WebApi.createRecord(call.logicalName, payload);
      callCreated = true;

      if (outcome === OUTCOME.answered && previousStatus === STATUS.needCall) {
        category = "CANDIDATE_STATUS_UPDATE_FAILED";
        await xrm().WebApi.updateRecord(c.logicalName, candidateId, {
          [c.status]: STATUS.answered
        });
        statusUpdated = true;

        category = "STATUS_HISTORY_CREATE_FAILED";
        const historyPayload = {
          [`${history.candidateNavigation}@odata.bind`]: `/${c.entitySetName}(${candidateId})`,
          [`${history.actorNavigation}@odata.bind`]: `/systemusers(${userId})`,
          [history.previous]: STATUS.needCall,
          [history.current]: STATUS.answered,
          [history.changedAt]: new Date().toISOString(),
          [history.correlation]: correlationId,
          [history.action]: "RecordCall",
          [history.reason]: "DEV Candidate Management / Record Call"
        };
        await xrm().WebApi.createRecord(history.logicalName, historyPayload);
      }
      category = "CANDIDATE_LIST_REFRESH_FAILED";
      if (await refreshCandidates() === false) throw new Error("CANDIDATE_LIST_REFRESH_SUPERSEDED");
      category = "CANDIDATE_DETAIL_READ_FAILED";
      if (!(await openCandidate(candidateId))) {
        throw new Error("DEV_DIRECT_WRITE_CANDIDATE_DETAIL_READ_FAILED");
      }
      $("call-form").reset();
      callRetryBlockedCandidates.delete(candidateId.toLowerCase());
      showNotice(outcome === OUTCOME.answered && previousStatus !== STATUS.needCall
        ? "Call recorded. Candidate status was preserved because it was not Need Call Candidate."
        : "Call recorded successfully.");
    } catch (error) {
      logSafeFailure(`DEV_DIRECT_WRITE_${category}`, error);
      const reconciled = await reconcileAfterFailure(candidateId);
      const partial = callCreated || statusUpdated;
      const message = failureMessage(category, partial);
      showNotice(reconciled ? message : `${message} Server-state refresh was incomplete.`, true);
    } finally {
      setBusy(false);
    }
  }

  async function moveToWaitingManualSchedulingThroughCore() {
    if (busy || !selectedCandidate) return;
    hideNotice();
    const c = TABLES.candidate;
    const candidateId = normalizeGuid(selectedCandidate[c.id]);
    if (!isCandidateCoreEnabled() || !isCandidateAllowedByDataMode(selectedCandidate)) {
      showNotice("Candidate Core is unavailable for this candidate under the configured data mode.", true);
      return;
    }
    if (selectedCandidate[c.status] !== STATUS.answered) {
      showNotice("Only a Candidate Answered record can move to Waiting Manual Scheduling.", true);
      return;
    }
    setBusy(true);
    try {
      const key = candidateId.toLowerCase();
      const correlationId = callSchedulingCorrelations.get(key) || newCorrelationId();
      callSchedulingCorrelations.set(key, correlationId);
      const { result } = await invokeCandidateCore("ProceedToScheduling", {
        CandidateId: candidateId,
        ExpectedStatus: STATUS.answered
      }, correlationId);
      assertCandidateCoreStatus(result, STATUS.waitingManualScheduling);
      await refreshCoreCandidate(candidateId);
      if (!selectedCandidate || selectedCandidate[c.status] !== STATUS.waitingManualScheduling)
        throw new Error("CALL_SCHEDULING_STATUS_READBACK_MISMATCH");
      callSchedulingCorrelations.delete(key);
      showNotice("Candidate moved to Waiting Manual Scheduling through Candidate Core.");
    } catch (error) {
      await reportCandidateCoreFailure("ProceedToScheduling", candidateId, error);
    } finally {
      setBusy(false);
    }
  }

  async function moveToWaitingManualScheduling() {
    if (!isDevFallbackEnabled()) return moveToWaitingManualSchedulingThroughCore();
    if (busy || !selectedCandidate) return;
    hideNotice();
    const c = TABLES.candidate;
    const history = TABLES.history;
    let candidateId;
    try {
      candidateId = normalizeGuid(selectedCandidate[c.id]);
    } catch (error) {
      logSafeFailure("DEV_DIRECT_WRITE_INVALID_CANDIDATE_REFERENCE", error);
      showNotice("Candidate reference is invalid. Refresh the list and select the Candidate again.", true);
      return;
    }
    if (!isDevConfiguration() || !isCandidateAllowedByDataMode(selectedCandidate)) {
      showNotice("This transition is unavailable for this candidate under the configured data mode.", true);
      return;
    }

    setBusy(true);
    let category = "CANDIDATE_READ_FAILED";
    let statusUpdated = false;
    try {
      const current = await retrieveCandidateRecord(
        candidateId,
        `?$select=${[c.id, c.name, c.email, c.status].join(",")}`
      );
      if (!isCandidateAllowedByDataMode(current)) {
        showNotice("This transition is limited to [SYNTHETIC-E2E] candidates with .invalid email addresses.", true);
        return;
      }
      if (current[c.status] !== STATUS.answered) {
        const reconciled = await reconcileAfterFailure(candidateId);
        showNotice(
          reconciled
            ? "Move to Waiting Manual Scheduling is available only from Candidate Answered."
            : "Candidate status changed; reconciliation did not fully complete.",
          true
        );
        return;
      }

      const correlationId = newCorrelationId();
      const userId = currentUserId();
      category = "WAITING_STATUS_UPDATE_FAILED";
      await xrm().WebApi.updateRecord(c.logicalName, candidateId, {
        [c.status]: STATUS.waitingManualScheduling
      });
      statusUpdated = true;

      category = "WAITING_STATUS_HISTORY_CREATE_FAILED";
      await xrm().WebApi.createRecord(history.logicalName, {
        [`${history.candidateNavigation}@odata.bind`]: `/${c.entitySetName}(${candidateId})`,
        [`${history.actorNavigation}@odata.bind`]: `/systemusers(${userId})`,
        [history.previous]: STATUS.answered,
        [history.current]: STATUS.waitingManualScheduling,
        [history.changedAt]: new Date().toISOString(),
        [history.correlation]: correlationId,
        [history.action]: "MoveToWaitingManualScheduling",
        [history.reason]: "DEV Candidate Management / Move to Waiting Manual Scheduling"
      });

      category = "CANDIDATE_LIST_REFRESH_FAILED";
      if (await refreshCandidates() === false) throw new Error("CANDIDATE_LIST_REFRESH_SUPERSEDED");
      category = "CANDIDATE_DETAIL_READ_FAILED";
      if (!(await openCandidate(candidateId))) {
        throw new Error("DEV_DIRECT_WRITE_CANDIDATE_DETAIL_READ_FAILED");
      }
      showNotice("Candidate moved to Waiting Manual Scheduling.");
    } catch (error) {
      logSafeFailure(`DEV_DIRECT_WRITE_${category}`, error);
      const reconciled = await reconcileAfterFailure(candidateId);
      const partial = statusUpdated;
      const message = failureMessage(category, partial);
      showNotice(reconciled ? message : `${message} Reconciliation did not fully complete.`, true);
    } finally {
      setBusy(false);
    }
  }

  function bindInlineValidation() {
    const fields = ["candidate-name", "candidate-email", "candidate-cv-url", "call-outcome"];
    const message = (id) => {
      const field = $(id);
      const value = field.value.trim();
      if (id === "candidate-name" && !value) return "Candidate Name is required.";
      if (id === "candidate-email" && !value) return "Candidate Email is required.";
      if (id === "candidate-email" && field.validity && field.validity.typeMismatch) return "Enter a valid email address.";
      if (id === "candidate-cv-url" && !isValidCandidateCvUrl(value))
        return "Enter an HTTPS URL without embedded credentials.";
      if (id === "call-outcome" &&
          ![OUTCOME.noAnswer, OUTCOME.answered, OUTCOME.callBackRequested].includes(Number(value)))
        return "Choose a supported call outcome.";
      if (field.validity && !field.validity.valid) return field.validationMessage || "Check this field.";
      return "";
    };
    const display = (id) => {
      const text = message(id);
      $(`${id}-error`).textContent = text;
      if (text) $(id).setAttribute("aria-invalid", "true");
      else $(id).removeAttribute("aria-invalid");
      return !text;
    };
    for (const id of fields) {
      $(id).addEventListener("invalid", () => display(id));
      for (const event of ["input", "change"]) {
        $(id).addEventListener(event, () => {
          if ($(`${id}-error`).textContent) display(id);
        });
      }
    }
    for (const [formId, ids] of [
      ["candidate-form", fields.slice(0, 3)], ["call-form", ["call-outcome"]]
    ]) {
      $(formId).addEventListener("submit", (event) => {
        const invalid = ids.filter((id) => !display(id));
        if (invalid.length) {
          event.preventDefault();
          event.stopImmediatePropagation();
          $(invalid[0]).focus();
        }
      });
      $(formId).addEventListener("reset", () => {
        for (const id of ids) {
          $(`${id}-error`).textContent = "";
          $(id).removeAttribute("aria-invalid");
        }
      });
    }
  }

  function bindEvents() {
    bindInlineValidation();
    $("open-booking-context").addEventListener("click", showBookingContext);
    $("close-booking-context").addEventListener("click", () => $("booking-context").close());
    $("booking-context").addEventListener("close", () => {
      $("booking-context-details").replaceChildren();
      $("booking-reason").value = "";
    });
    $("booking-operation").addEventListener("change", () => {
    $("booking-reason").value = "";
    updateBookingContextControls();
    });
    $("booking-interview-type").addEventListener("change", updateBookingContextControls);
    $("refresh-references").addEventListener("click", async () => {
      if (busy) return;
      setBusy(true);
      hideNotice();
      try {
        await refreshReferenceOptions();
        showNotice("Active reference options refreshed.");
      } catch (error) {
        logSafeFailure("REFERENCE_REFRESH_FAILED", error);
        showNotice("Reference options could not be refreshed. Check access and use Refresh reference options to retry.", true);
      } finally {
        setBusy(false);
      }
    });
    const forceSubmit = (buttonId, formId) => {
      const lookup = formId === "scheduling-form" ? schedulingControl : $;
      const button = lookup(buttonId);
      const form = lookup(formId);
      button.addEventListener("click", (event) => {
        if (button.disabled || busy) return;
        event.preventDefault();
        form.requestSubmit();
      });
    };
    forceSubmit("create-button", "candidate-form");
    forceSubmit("save-candidate-profile", "edit-candidate-form");
    forceSubmit("submit-call", "call-form");
    forceSubmit("save-schedule", "scheduling-form");
    forceSubmit("confirm-cancellation", "cancellation-form");
    forceSubmit("save-interview-result", "interview-result-form");

    $("open-create-candidate").addEventListener("click", showCandidateCreateForm);
    $("close-create-candidate").addEventListener("click", () => {
      if (busy || $("candidate-create-panel").hidden) return;
      hideNotice();
      returnToCandidateList();
    });
    $("candidate-form").addEventListener("submit", createCandidate);
    $("edit-candidate-button").addEventListener("click", showEditCandidatePanel);
    $("edit-candidate-form").addEventListener("submit", updateCandidateThroughCore);
    $("call-form").addEventListener("submit", recordCall);
    schedulingControl("scheduling-form").addEventListener("submit", createSchedule);
    const activeSchedulingHandler = (handler) => (event) => {
      if (isSchedulingPresentationActive()) handler(event);
    };
    for (const id of ["scheduling-interview-type-online", "scheduling-interview-type-offline"]) {
      schedulingControl(id).addEventListener("change", activeSchedulingHandler(round1InterviewTypeChanged));
    }
    for (const id of ["scheduling-location", "scheduling-date", "scheduling-ta"]) {
      schedulingControl(id).addEventListener("input", activeSchedulingHandler(round1SelectionChanged));
      schedulingControl(id).addEventListener("change", activeSchedulingHandler(round1SelectionChanged));
    }
    schedulingControl("scheduling-slot").addEventListener("change", activeSchedulingHandler(selectRound1Slot));
    schedulingControl("scheduling-method").addEventListener("change", activeSchedulingHandler(round1SchedulingMethodChanged));
    for (const id of ["scheduling-time", "scheduling-end-time"]) {
      schedulingControl(id).addEventListener("input", activeSchedulingHandler(updateRound1AvailabilityControls));
    }
    $("cancellation-form").addEventListener("submit", cancelRound1);
    $("interview-result-form").addEventListener("submit", recordInterviewResult);
    $("candidate-search").addEventListener("input", () => {
      candidateListRequestId++;
      candidatePageNumber = 1;
      candidatePageRequests = [null];
      candidateTotalCount = null;
      candidateHasNextPage = false;
      updateCandidatePagination();
      if (candidateSearchTimer) clearTimeout(candidateSearchTimer);
      candidateSearchTimer = setTimeout(() => {
        candidateSearchTimer = null;
        refreshCandidates({ resetPage: true }).catch((error) => {
          logSafeFailure("CANDIDATE_LIST_SEARCH_FAILED", error);
          showNotice("Candidate list search could not be completed.", true);
        });
      }, 250);
    });
    $("candidate-status-filter").addEventListener("change", () => {
      candidateListRequestId++;
      candidatePageNumber = 1;
      candidatePageRequests = [null];
      candidateTotalCount = null;
      candidateHasNextPage = false;
      updateCandidatePagination();
      refreshCandidates({ resetPage: true }).catch((error) => {
        logSafeFailure("CANDIDATE_LIST_FILTER_FAILED", error);
        showNotice("Candidate list filter could not be completed.", true);
      });
    });
    const changeCandidatePage = async (delta) => {
      if (busy || candidatePageNavigationRequestId === candidateListRequestId ||
          (delta < 0 && candidatePageNumber <= 1) ||
          (delta > 0 && !candidateHasNextPage)) return;
      const previousPage = candidatePageNumber;
      candidatePageNumber += delta;
      const navigationRequestId = candidateListRequestId + 1;
      candidatePageNavigationRequestId = navigationRequestId;
      try {
        await refreshCandidates();
      } catch (error) {
        candidatePageNumber = previousPage;
        updateCandidatePagination();
        logSafeFailure("CANDIDATE_LIST_PAGE_FAILED", error);
        showNotice("Candidate list page could not be loaded.", true);
      } finally {
        if (candidatePageNavigationRequestId === navigationRequestId) {
          candidatePageNavigationRequestId = null;
          updateCandidatePagination();
        }
      }
    };
    $("candidate-previous-page").addEventListener("click", () => changeCandidatePage(-1));
    $("candidate-next-page").addEventListener("click", () => changeCandidatePage(1));
    $("refresh-button").addEventListener("click", async () => {
      if (busy) return;
      hideNotice();
      const candidateId = selectedCandidate && selectedCandidate[TABLES.candidate.id] || candidateDetailTargetId;
      const generation = ++activityGeneration;
      clearCandidateDetail(true);
      setHistoryMessage("Loading history…");
      activityContainer().textContent = "Loading activity…";
      try {
        const refreshed = await refreshCandidates();
        if (generation !== activityGeneration) return;
        if (refreshed === false) {
          candidateDetailTargetId = null;
          clearCandidateDetail(true);
          $("detail-panel").hidden = true;
          setHistoryMessage("Select a candidate.");
          activityContainer().textContent = "Select a candidate.";
        } else if (candidateId) {
          await openCandidate(candidateId);
        } else {
          setHistoryMessage("Select a candidate.");
          activityContainer().textContent = "Select a candidate.";
        }
      } catch {
        if (generation === activityGeneration) {
          setHistoryMessage("History could not be loaded.");
          activityContainer().textContent = "Activity could not be loaded.";
          showNotice("Candidate list could not be refreshed.", true);
        }
      }
    });
    $("detail-panel").addEventListener("input", (event) => {
      if (event.isTrusted && event.target.matches("input, select, textarea")) detailDraftChanged = true;
    });
    $("detail-panel").addEventListener("change", (event) => {
      if (event.isTrusted && event.target.matches("input, select, textarea")) detailDraftChanged = true;
    });
    $("booking-context").addEventListener("input", (event) => {
      if (event.isTrusted && event.target.matches("input, select, textarea")) detailDraftChanged = true;
    });
    $("booking-context").addEventListener("change", (event) => {
      if (event.isTrusted && event.target.matches("input, select, textarea")) detailDraftChanged = true;
    });
    $("detail-panel").addEventListener("click", (event) => {
      if (event.isTrusted && event.target.closest('button[aria-pressed="true"]')) detailDraftChanged = true;
    });
    $("close-detail").addEventListener("click", () => {
      if (busy) return;
      if (detailDraftChanged && !window.confirm("Discard unsaved Candidate form changes and return to the list?")) return;
      detailDraftChanged = false;
      const candidateId = selectedCandidate && selectedCandidate[TABLES.candidate.id] || candidateDetailTargetId;
      activityGeneration++;
      candidateDetailTargetId = null;
      clearCandidateDetail();
      $("detail-panel").hidden = true;
      $("candidate-list-panel").hidden = false;
      $("open-create-candidate").hidden = false;
      setHistoryMessage("");
      activityContainer().replaceChildren();
      renderCandidateRows(currentRows);
      const row = Array.from($("candidate-rows").children)
        .find((item) => item.dataset.candidateId === candidateId);
      if (row) {
        row.classList.add("selected");
        row.focus();
      } else {
        $("list-heading").focus();
      }
    });
    $("waiting-status-button").addEventListener("click", moveToWaitingManualScheduling);
    $("schedule-round1-button").addEventListener("click", showSchedulingPanel);
    $("record-interview-result-button").addEventListener("click", showInterviewResultPanel);
    $("reschedule-round1-button").addEventListener("click", () => showSchedulingPanel("reschedule"));
    $("cancel-round1-button").addEventListener("click", showCancellationPanel);
  }

  function verifyServerIsolation() {
    if (isolationVerificationPromise) return isolationVerificationPromise;
    const verification = verifyServerIsolationOnce();
    isolationVerificationPromise = verification.finally(() => {
      isolationVerificationPromise = null;
    });
    return isolationVerificationPromise;
  }

  async function verifyServerIsolationOnce() {
    const context = globalContext();
    const policy = window.BsoRsCandidateConsolePolicy;
    if (!policy || typeof policy.verifySyntheticIsolation !== "function") {
      throw new Error("SYNTHETIC_VERIFIER_UNAVAILABLE");
    }
    try {
      const proof = await policy.verifySyntheticIsolation(window.BsoRsCandidateConsoleConfiguration, {
        organizationUrl: context.getClientUrl(),
        organizationId: context.organizationSettings.organizationId,
        actorId: context.userSettings && context.userSettings.userId
      });
      if (Number.isFinite(Date.parse(proof.validUntil))) {
        window.clearTimeout(isolationExpiryTimer);
        isolationExpiryTimer = window.setTimeout(blockSyntheticQuery,
          Math.max(0, Date.parse(proof.validUntil) - Date.now()) + 1);
      }
      return proof;
    } catch (error) {
      blockSyntheticQuery();
      throw error;
    }
  }

  async function initialize() {
    $("create-button").disabled = true;
    bindEvents();
    referenceMode = "NORMAL";
    environmentPolicy = resolveEnvironmentPolicy(referenceMode);
    await loadWorkspace();
  }

  async function loadWorkspace() {
    referenceGeneration++;
    setBusy(true);
    referencesReady = false;
    workspaceReady = false;
    updateWorkflowPathLabel();
    try {
      if (referenceMode === "NORMAL" && environmentPolicy.allowed === true &&
          environmentPolicy.syntheticDataOnly) {
        await refreshReferenceOptions();
        const row = document.createElement("tr");
        const cell = appendCell(row, "Candidate operations are blocked by the current environment policy.");
        cell.colSpan = 11;
        $("candidate-rows").replaceChildren(row);
        showNotice("NORMAL Active references loaded. Candidate reads and writes remain blocked by the current environment policy.");
        return;
      }
      await loadCandidateWorkspace();
    } catch (error) {
      logSafeFailure("NORMAL_REFERENCE_INITIALIZATION_FAILED", error);
      setCandidateListMessage("Candidate data is unavailable.");
      showNotice("NORMAL reference options could not be loaded. Check access and use Refresh reference options to retry.", true);
    } finally {
      setBusy(false);
      updateWorkflowPathLabel();
    }
  }

  async function loadCandidateWorkspace() {
    if (environmentPolicy.allowed === true && environmentPolicy.syntheticDataOnly &&
        referenceMode !== "NORMAL") {
      try {
        await verifyServerIsolation();
      } catch (error) {
        $("create-button").disabled = true;
        $("refresh-button").disabled = true;
        document.querySelectorAll("button[data-action]").forEach((button) => { button.disabled = true; });
        const rejection = error && typeof error.message === "string"
          ? error.message.match(/^SYNTHETIC_VERIFIER_REJECTED:([A-Z][A-Z0-9_]{2,100})$/)
          : null;
        const message = rejection
          ? `Candidate Management is blocked: server-side synthetic isolation rejected this scope (${rejection[1]}). No Candidate data was loaded; contact support to reconcile the scoped DEV records.`
          : "Candidate Management is blocked until server-side synthetic data isolation is established: the verifier is unavailable or rejected this scope.";
        setCandidateListMessage("Candidate data is unavailable.");
        showNotice(message, true);
        return;
      }
    }
    if (!isCandidateCoreEnabled()) {
      $("create-button").disabled = true;
      $("refresh-button").disabled = true;
      document.querySelectorAll("button[data-action]").forEach((button) => {
        button.disabled = true;
      });
      setCandidateListMessage("Candidate data is unavailable.");
      showNotice(environmentPolicy.allowed === true && environmentPolicy.syntheticDataOnly
        ? "Candidate Management is blocked until server-side synthetic data isolation is established."
        : environmentPolicy.reason === "BLOCK_UNRECOGNIZED_ENVIRONMENT"
          ? "BLOCK_UNRECOGNIZED_ENVIRONMENT"
          : "Candidate Management is blocked because environment configuration is missing or invalid.", true);
      return;
    }
    let loadStage = "the model-driven app context";
    try {
      globalContext();
      loadStage = "Candidate, Call Log, and Status History metadata";
      await Promise.all([
        loadTableMetadata(TABLES.candidate),
        loadTableMetadata(TABLES.call),
        loadTableMetadata(TABLES.history),
        loadTableMetadata(TABLES.interview)
      ]);
      loadStage = "Position, Candidate Source, TA, and Location options";
      await refreshReferenceOptions();
      loadStage = "the Candidate list";
      const statusFilter = $("candidate-status-filter");
      statusFilter.replaceChildren();
      addOption(statusFilter, "", "All statuses");
      addOption(statusFilter, "active", "Active candidates");
      for (const [value, label] of Object.entries(STATUS_LABELS)) {
        addOption(statusFilter, value, label);
      }
      await refreshCandidates({ resetPage: true });
      workspaceReady = true;
    } catch (error) {
      if (environmentPolicy.syntheticDataOnly) blockSyntheticQuery();
      logSafeFailure("CANDIDATE_MANAGEMENT_INITIALIZATION_FAILED", error);
      const message = loadStage === "Position, Candidate Source, TA, and Location options"
        ? "Reference options could not be loaded. Use Refresh reference options to retry, or reload the Console."
        : `Candidate Management could not load ${loadStage}. Confirm app access and try again.`;
      showNotice(message, true);
      document.querySelectorAll("button[data-action]").forEach((button) => {
        button.disabled = true;
      });
      setCandidateListMessage("Candidate data is unavailable.");
    }
  }

  document.addEventListener("DOMContentLoaded", initialize);
})();
