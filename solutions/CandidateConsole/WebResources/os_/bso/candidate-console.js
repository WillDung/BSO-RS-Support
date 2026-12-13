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
  const OBSERVED_RESCHEDULE_OPERATIONAL = false;
  const SCHEDULING_CUSTOM_PAGE_ENABLED = true;
  const SCHEDULING_RETURN_STATE_KEY = "os_sr_bso_console_scheduling_return_v1";
  const SCHEDULING_RETURN_STATE_TTL_MS = 30 * 60 * 1000;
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
  let selectedSchedule = null;
  let proposedSchedule = null;
  let scheduleRows = [];
  let scheduleMode = "new";
  let scheduleRetryBlockedCandidateId = null;
  let resultRetryBlockedCandidateId = null;
  let observedResultSchedule = null;
  let observedReschedule = null;
  const callRetryBlockedCandidates = new Set();
  const callSchedulingCorrelations = new Map();
  let currentRows = [];
  let activityGeneration = 0;
  let candidatePageRequests = [null];
  let candidatePageNumber = 1;
  let candidateTotalCount = null;
  let candidateHasNextPage = false;
  let candidateListRequestId = 0;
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
  const ROUND1_BOOKING_POLL_ATTEMPTS = 5;
  const ROUND1_BOOKING_POLL_INTERVAL_MS = 500;
  const ROUND1_BOOKING_CAPABILITY_MAX_AGE_MS = 5 * 60 * 1000;
  const ROUND1_BOOKING_OPERATION_STATES = new Set([
    "Pending", "Confirmed", "Failed", "Indeterminate", "ReconciliationRequired"
  ]);
  const round1Booking = {
    generation: 0, candidateId: null, capability: null, operationId: null, command: null,
    state: "Unavailable"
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
      CANDIDATE_CREATE_FAILED: "Candidate create failed or its outcome is uncertain. The list was refreshed; verify before trying again.",
      CANDIDATE_READBACK_FAILED: "Candidate was created, but readback failed. Refresh to reconcile before trying again.",
      CALL_LOG_CREATE_FAILED: "Call Log create failed or its outcome is uncertain. Current data was refreshed; verify before trying again.",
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
    $("refresh-button").disabled = value || !isCandidateCoreEnabled();
    $("candidate-search").disabled = value;
    $("candidate-status-filter").disabled = value;
    $("refresh-references").disabled = value || environmentPolicy.allowed !== true;
    $("close-create-candidate").disabled = value;
    document.querySelectorAll("button[data-action]").forEach((button) => {
      button.disabled = value || !referencesReady || !workspaceReady || !isCandidateCoreEnabled() ||
        (button.id === "submit-call" &&
          (!selectedCandidate || !canRecordCall(selectedCandidate[TABLES.candidate.status]) ||
            callRetryBlockedCandidates.has(selectedCandidate[TABLES.candidate.id].toLowerCase()))) ||
        (button.id === "waiting-status-button" && button.hidden) ||
        (button.id === "schedule-round1-button" &&
          (button.hidden || !selectedCandidate ||
            selectedCandidate[TABLES.candidate.status] !== STATUS.waitingManualScheduling ||
            Boolean(selectedSchedule) ||
            scheduleRetryBlockedCandidateId === selectedCandidate[TABLES.candidate.id])) ||
        (button.id === "record-interview-result-button" &&
          (button.hidden || !canRecordInterviewResult())) ||
        (button.id === "save-schedule" &&
          ((requiresTrustedScheduleAvailability() && !isManualRound1Scheduling() && !selectedVerifiedRound1Slot()) || !selectedCandidate ||
            (scheduleMode === "reschedule"
              ? !canRescheduleSchedule()
              : selectedCandidate[TABLES.candidate.status] !== STATUS.waitingManualScheduling ||
                Boolean(selectedSchedule)) ||
            scheduleRetryBlockedCandidateId === selectedCandidate[TABLES.candidate.id])) ||
        (button.id === "save-interview-result" &&
          (!selectedCandidate || !canRecordInterviewResult())) ||
        (button.id === "reschedule-round1-button" &&
          (button.hidden || !canRescheduleSchedule())) ||
        (button.id === "cancel-round1-button" &&
          (button.hidden || !canManageSchedule())) ||
        (button.id === "confirm-cancellation" &&
          (!selectedCandidate || !canManageSchedule()));
    });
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

  async function sendObservedScheduleV2(endpoint, values, onDispatch) {
    if (!isCandidateCoreEnabled() || referenceMode !== "NORMAL" ||
        environmentPolicy.syntheticDataOnly || !workspaceReady || !referencesReady ||
        !["os_sr_obsread2", "os_sr_obsact2"].includes(endpoint)) {
      throw new Error("OBSERVED_SCHEDULE_UNAVAILABLE");
    }
    const body = JSON.stringify(values);
    if (onDispatch) onDispatch();
    const response = await fetch(`/api/data/v9.2/${endpoint}`, {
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
    const text = await response.text();
    let result;
    try { result = text ? JSON.parse(text) : null; }
    catch { throw new Error("OBSERVED_SCHEDULE_RESPONSE_INVALID"); }
    if (!response.ok) {
      const error = new Error("OBSERVED_SCHEDULE_REQUEST_REJECTED");
      error.httpStatus = response.status;
      throw error;
    }
    return result;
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

  async function refreshCoreCandidate(candidateId, beforeOpen = null) {
    await refreshCandidates();
    if (beforeOpen && !beforeOpen()) throw new Error("CANDIDATE_CORE_DETAIL_REFRESH_STALE");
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
      await refreshCandidates();
      if (candidateId) await openCandidate(candidateId);
    } catch (reconcileError) {
      logSafeFailure("CANDIDATE_CORE_RECONCILIATION_FAILED", reconcileError);
      showNotice(`${action} failed or its outcome is uncertain. Current server state could not be fully refreshed; do not retry until it is reconciled.${diagnostic}`, true);
      return;
    }
    if (action === "CreateCandidate" && error &&
        typeof error.operationFailure === "string" &&
        error.operationFailure.startsWith("AUTHORIZATION:")) {
      showNotice("Candidate creation was rejected by server authorization. Contact an administrator; no Candidate was created.", true);
      return;
    }
    const message = partialFailureMessage ||
      `${action} failed or its outcome is uncertain. Current server state was refreshed; verify it before retrying.`;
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
      return;
    }
    for (const candidate of rows) {
      const row = document.createElement("tr");
      row.className = "candidate-row";
      row.tabIndex = 0;
      if (selectedCandidate && selectedCandidate[TABLES.candidate.id] === candidate[TABLES.candidate.id]) {
        row.classList.add("selected");
      }
      row.addEventListener("click", () => {
        if (!busy) openCandidate(candidate[TABLES.candidate.id]);
      });
      row.addEventListener("keydown", (event) => {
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
      appendCell(row, choiceLabel(candidate, TABLES.candidate.status, STATUS_LABELS));
      appendCell(row, formatted(candidate, "_ownerid_value"));
      appendCell(row, formatDate(candidate.createdon));
      const actions = document.createElement("td");
      actions.className = "actions";
      const open = document.createElement("button");
      open.type = "button";
      open.className = "button button-secondary button-small";
      open.dataset.action = "";
      open.textContent = "Open";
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
    if (filter) query.set("$filter", filter);
    url.search = query.toString();
    return url;
  }

  async function readNormalCandidatePage(searchText, statusFilter, requestUrl) {
    const url = requestUrl
      ? candidateApiUrl(requestUrl)
      : initialCandidateApiUrl(searchText, statusFilter);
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
      busy || candidatePageNumber <= 1 || !isCandidateCoreEnabled();
    $("candidate-next-page").disabled =
      busy || !candidateHasNextPage || !isCandidateCoreEnabled();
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
    let page;
    try {
      page = environmentPolicy.candidateOperationMode === "SingleUserDev"
        ? await readSingleUserDevCandidatePage(searchText, statusFilter, candidatePageNumber)
        : await readNormalCandidatePage(searchText, statusFilter, pageRequest);
    } catch (error) {
      if (environmentPolicy.allowed === true && environmentPolicy.syntheticDataOnly) {
        blockSyntheticQuery();
      }
      throw error;
    }
    if (requestId !== candidateListRequestId) return;
    requireSyntheticCandidates(page.rows);
    candidateHasNextPage = page.hasNextPage;
    if (page.totalCount !== null) candidateTotalCount = page.totalCount;
    if (environmentPolicy.candidateOperationMode !== "SingleUserDev") {
      if (page.nextRequest) candidatePageRequests[candidatePageNumber] = page.nextRequest;
      else candidatePageRequests.length = candidatePageNumber;
    }
    renderCandidateRows(page.rows.filter(isCandidateAllowedByDataMode));
    updateCandidatePagination();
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
    details.replaceChildren();
    const lookups = await Promise.all([
      getLookupName("os_sr_pos", candidate[TABLES.candidate.position]),
      getLookupName("os_sr_csrc", candidate[TABLES.candidate.source]),
      getLookupName("os_sr_ta", candidate[TABLES.candidate.assignedTa])
    ]);
    if (generation !== activityGeneration) return;
    addDetailItem(details, "Candidate Number", candidate[TABLES.candidate.number]);
    addDetailItem(details, "Candidate Name", candidate[TABLES.candidate.name]);
    addDetailItem(details, "Email", candidate[TABLES.candidate.email]);
    addDetailItem(details, "Phone", candidate[TABLES.candidate.phone]);
    addDetailItem(details, "Status", choiceLabel(candidate, TABLES.candidate.status, STATUS_LABELS));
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
    if (generation !== activityGeneration) return null;
    const body = $("call-history-rows");
    body.replaceChildren();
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
    if (generation !== activityGeneration) return null;
    const body = $("status-history-rows");
    body.replaceChildren();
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
    if (generation !== activityGeneration) return null;
    const body = $("schedule-history-rows");
    body.replaceChildren();
    scheduleRows = rows;
    const activeSchedules = rows.filter(isActiveSchedule);
    const proposedSchedules = rows.filter((row) => row[interview.status] === SCHEDULE_STATUS.proposed);
    const unknownScheduleStates = rows.some((row) => !isKnownScheduleState(row));
    selectedSchedule = activeSchedules.length === 1 ? activeSchedules[0] : null;
    proposedSchedule = proposedSchedules.length === 1 ? proposedSchedules[0] : null;
    if (!rows.length) {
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
      if (generation !== activityGeneration) return null;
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
    const canSchedule = selectedCandidate &&
      selectedCandidate[TABLES.candidate.status] === STATUS.waitingManualScheduling &&
      isCandidateAllowedByDataMode(selectedCandidate) &&
      activeSchedules.length === 0 &&
      proposedSchedules.length <= 1 &&
      !unknownScheduleStates;
    $("schedule-round1-button").hidden = !canSchedule;
    $("schedule-round1-button").disabled = busy || !canSchedule ||
      scheduleRetryBlockedCandidateId === candidateId;
    const canRecord = selectedCandidate &&
      selectedCandidate[TABLES.candidate.status] === STATUS.round1Scheduled &&
      isCandidateAllowedByDataMode(selectedCandidate) &&
      activeSchedules.length === 1 &&
      proposedSchedules.length === 0 &&
      !unknownScheduleStates &&
      isPendingInterviewResult(selectedSchedule) &&
      resultRetryBlockedCandidateId !== candidateId;
    $("record-interview-result-button").hidden = !canRecord;
    $("record-interview-result-button").disabled = busy || !canRecord;
    if (canRecord) {
      $("record-interview-result-button").removeAttribute("title");
    } else if (resultRetryBlockedCandidateId === candidateId) {
      $("record-interview-result-button").title = "A previous submission needs reconciliation. Reload and verify the persisted result before another action.";
    } else {
      $("record-interview-result-button").removeAttribute("title");
    }
    if (selectedSchedule) {
      $("schedule-round1-button").title = "An active Round 1 schedule already exists.";
    } else if (scheduleRetryBlockedCandidateId === candidateId) {
      $("schedule-round1-button").title = "A previous submission needs reconciliation. Reload before trying again.";
    } else {
      $("schedule-round1-button").removeAttribute("title");
    }
    const canManage = Boolean(selectedCandidate &&
      selectedCandidate[TABLES.candidate.status] === STATUS.round1Scheduled &&
      isCandidateAllowedByDataMode(selectedCandidate) &&
      activeSchedules.length === 1 &&
      proposedSchedules.length === 0 &&
      !unknownScheduleStates &&
      isPendingInterviewResult(selectedSchedule));
    $("reschedule-round1-button").hidden = !canManage;
    $("cancel-round1-button").hidden = !canManage;
    $("reschedule-round1-button").disabled = busy || !canRescheduleSchedule();
    $("cancel-round1-button").disabled = busy || !canManage || !isDevFallbackEnabled();
    for (const id of ["reschedule-round1-button", "cancel-round1-button"]) {
      if (canManage && !isDevFallbackEnabled() &&
          (id === "cancel-round1-button" || !OBSERVED_RESCHEDULE_OPERATIONAL)) {
        $(id).title = "Unavailable until an authorized schedule-bound action is available.";
      } else {
        $(id).removeAttribute("title");
      }
    }
    return rows;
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

  function renderActivityTimeline(calls, histories, schedules) {
    const mount = $("activity-mount");
    mount.replaceChildren();
    const entries = [];
    const call = TABLES.call;
    const history = TABLES.history;
    const interview = TABLES.interview;
    for (const record of calls || []) {
      entries.push({
        date: record[call.contactedAt],
        label: `Call · ${choiceLabel(record, call.outcome, OUTCOME_LABELS) || "Recorded"}`,
        detail: record[call.notes]
      });
    }
    for (const record of histories || []) {
      const previous = STATUS_LABELS[record[history.previous]] || String(record[history.previous] ?? "");
      const current = STATUS_LABELS[record[history.current]] || String(record[history.current] ?? "");
      entries.push({
        date: record[history.changedAt] || record.createdon,
        label: `Status · ${previous} → ${current}`,
        detail: record[history.reason]
      });
    }
    for (const record of schedules || []) {
      const result = choiceLabel(record, interview.result, INTERVIEW_RESULT_LABELS);
      const interval = record[interview.start] && record[interview.end]
        ? `${formatDate(record[interview.start])} – ${formatDate(record[interview.end])}`
        : "";
      entries.push({
        date: record[interview.changedAt] || record[interview.resultRecordedAt] || record.createdon,
        label: `Round 1 · ${scheduleStatusLabel(record)}${result ? ` · ${result}` : ""}`,
        detail: [interval, record[interview.notes], record[interview.reason], record[interview.resultNotes]]
          .filter(Boolean).join(" · ")
      });
    }
    entries.sort((left, right) => Date.parse(right.date || "") - Date.parse(left.date || ""));
    if (!entries.length) {
      mount.textContent = "No activity recorded.";
      return;
    }
    const section = document.createElement("section");
    section.className = "activity-timeline";
    section.setAttribute("aria-label", "Recent activity");
    const list = document.createElement("ol");
    list.className = "activity-timeline__list";
    for (const entry of entries) {
      const item = document.createElement("li");
      item.className = "activity-timeline__item";
      const label = document.createElement("span");
      label.className = "activity-timeline__label";
      label.textContent = entry.label;
      item.appendChild(label);
      if (entry.date) {
        const time = document.createElement("time");
        time.className = "activity-timeline__time";
        time.dateTime = entry.date;
        time.textContent = formatDate(entry.date);
        item.appendChild(time);
      }
      if (entry.detail) {
        const detail = document.createElement("p");
        detail.textContent = entry.detail;
        item.appendChild(detail);
      }
      list.appendChild(item);
    }
    section.appendChild(list);
    mount.appendChild(section);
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
    return isDevFallbackEnabled() && hasManageableSchedule();
  }

  function canRescheduleSchedule() {
    return Boolean((isDevFallbackEnabled() ||
      (OBSERVED_RESCHEDULE_OPERATIONAL && referenceMode === "NORMAL" &&
        environmentPolicy.syntheticDataOnly === false)) &&
      hasManageableSchedule());
  }

  function hasManageableSchedule() {
    return Boolean(selectedCandidate &&
      selectedCandidate[TABLES.candidate.status] === STATUS.round1Scheduled &&
      isCandidateAllowedByDataMode(selectedCandidate) &&
      scheduleRows.filter(isActiveSchedule).length === 1 &&
      !scheduleRows.some((row) => !isKnownScheduleState(row)) &&
      !scheduleRows.some((row) => row[TABLES.interview.status] === SCHEDULE_STATUS.proposed) &&
      selectedSchedule &&
      isPendingInterviewResult(selectedSchedule));
  }

  async function openCandidate(candidateId) {
    const generation = ++activityGeneration;
    hideNotice();
    invalidateRound1Availability(true);
    $("open-booking-context").hidden = true;
    $("candidate-list-panel").hidden = true;
    $("open-create-candidate").hidden = true;
    $("detail-panel").hidden = false;
    $("detail-heading").textContent = "Loading candidate…";
    try {
      const candidate = currentRows.find((row) => row[TABLES.candidate.id] === candidateId) ||
        await retrieveCandidateRecord(candidateId);
      if (generation !== activityGeneration) return false;
      if (!isCandidateAllowedByDataMode(candidate)) throw new Error("CONSOLE_CANDIDATE_NOT_AVAILABLE");
      selectedCandidate = candidate;
      observedResultSchedule = null;
      observedReschedule = null;
      selectedSchedule = null;
      proposedSchedule = null;
      scheduleRows = [];
      $("scheduling-panel").hidden = true;
      $("edit-candidate-panel").hidden = true;
      $("edit-candidate-button").hidden = !isCandidateAllowedByDataMode(candidate);
      $("interview-result-panel").hidden = true;
      $("cancellation-panel").hidden = true;
      $("schedule-round1-button").hidden = true;
      $("record-interview-result-button").hidden = true;
      $("reschedule-round1-button").hidden = true;
      $("cancel-round1-button").hidden = true;
      $("detail-heading").textContent = candidate[TABLES.candidate.name] || "Candidate";
      $("detail-context").textContent =
        `${candidate[TABLES.candidate.number] || ""} · ${choiceLabel(candidate, TABLES.candidate.status, STATUS_LABELS)}`.trim();
      $("detail-panel").hidden = false;
      const callAllowed = canRecordCall(candidate[TABLES.candidate.status]);
      $("call-entry-panel").hidden = !callAllowed;
      $("call-candidate-label").textContent =
        `${candidate[TABLES.candidate.number] || ""} ${candidate[TABLES.candidate.name] || ""}`.trim();
      $("submit-call").disabled = busy || !callAllowed;
      const canMoveToWaiting = candidate[TABLES.candidate.status] === STATUS.answered;
      const canSchedule = candidate[TABLES.candidate.status] === STATUS.waitingManualScheduling &&
        isCandidateAllowedByDataMode(candidate);
      $("waiting-status-button").hidden = !canMoveToWaiting;
      $("waiting-status-button").disabled = busy || !canMoveToWaiting;
      $("schedule-round1-button").hidden = !canSchedule;
      $("schedule-round1-button").disabled = busy || !canSchedule;
      $("record-interview-result-button").hidden = true;
      $("interview-result-panel").hidden = true;
      renderCandidateRows(currentRows);
      const [, calls, histories, schedules] = await Promise.all([
        renderCandidateDetails(candidate, generation),
        renderCallHistory(candidateId, generation),
        renderStatusHistory(candidateId, generation),
        renderSchedulingDetails(candidateId, generation)
      ]);
      if (generation !== activityGeneration) return false;
      renderRecruitmentProgress(candidate[TABLES.candidate.status]);
      $("detail-panel").dataset.stage = candidate[TABLES.candidate.status] === STATUS.waitingManualScheduling
        ? "scheduling"
        : candidate[TABLES.candidate.status] === STATUS.round1Scheduled
          ? "interview"
          : candidate[TABLES.candidate.status] === STATUS.offerExtended ||
              candidate[TABLES.candidate.status] === STATUS.candidateFailed
            ? "result" : "contact";
      $("call-unavailable").hidden = callAllowed;
      if (!callAllowed) {
        const latestCall = calls && calls[0];
        $("call-summary").textContent = latestCall
          ? `Latest recorded call: ${choiceLabel(latestCall, TABLES.call.outcome, OUTCOME_LABELS)} · ${formatDate(latestCall[TABLES.call.contactedAt])}`
          : "No recorded call history available.";
      } else {
        $("call-summary").textContent = "";
      }
      renderActivityTimeline(calls, histories, schedules);
      $("open-booking-context").hidden = referenceMode !== "NORMAL" || environmentPolicy.syntheticDataOnly;
      $("interview-result-panel").hidden = true;
      $("detail-panel").scrollIntoView({ behavior: "smooth", block: "start" });
      return true;
    } catch {
      if (generation !== activityGeneration) return false;
      activityGeneration++;
      $("candidate-list-panel").hidden = false;
      $("open-create-candidate").hidden = false;
      $("detail-panel").hidden = true;
      logSafeFailure("DEV_DIRECT_WRITE_CANDIDATE_DETAIL_READ_FAILED");
      showNotice("Candidate details could not be loaded. Refresh and try again.", true);
      return false;
    }
  }

  async function reconcileAfterFailure(candidateId) {
    let reconciled = true;
    try {
      await refreshCandidates();
    } catch (error) {
      reconciled = false;
      logSafeFailure("DEV_DIRECT_WRITE_RECONCILIATION_FAILED", error);
    }
    const id = candidateId || (selectedCandidate && selectedCandidate[TABLES.candidate.id]);
    if (id && !(await openCandidate(id))) reconciled = false;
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
    const selects = ids.map((id) => $(id));
    const generation = referenceGeneration;
    const mode = referenceMode;
    const request = {};
    selects.forEach((select) => referenceRequests.set(select, request));
    const isCurrent = () => generation === referenceGeneration && mode === referenceMode &&
      selects.every((select) => referenceRequests.get(select) === request && $(select.id) === select);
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

  function round1CoverageInterval(date) {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) return [];
    const localNoon = new Date(`${date}T12:00:00+07:00`);
    if (!Number.isFinite(localNoon.getTime()) || localNoon.toISOString().slice(0, 10) !== date ||
        [0, 6].includes(localNoon.getUTCDay())) return [];
    return [{
      startUtc: new Date(`${date}T09:00:00+07:00`).toISOString(),
      endUtc: new Date(`${date}T17:00:00+07:00`).toISOString()
    }];
  }

  function round1DurationMinutes() {
    const selected = $("scheduling-duration").value;
    if (selected === "custom") {
      const value = Number($("scheduling-custom-duration").value);
      return Number.isInteger(value) && value >= 1 && value <= 480 ? value : null;
    }
    const value = Number(selected);
    return [30, 45, 60].includes(value) ? value : null;
  }

  function round1LocalTime(value) {
    return new Date(Date.parse(value) + 7 * 3600000).toISOString().slice(11, 16);
  }

  function round1DisplayTime(value) {
    const time = Date.parse(value);
    if (!Number.isFinite(time)) return "Unknown time";
    const local = new Date(time + 7 * 3600000).toISOString();
    return time % 60000 === 0 ? local.slice(11, 16) : local.slice(11, 19);
  }

  function round1TimeSelectionMode() {
    const mode = $("scheduling-time-selection-mode").value;
    return mode === "slots" || mode === "windows" ? mode : null;
  }

  function round1EvidenceIsCurrent() {
    const evidence = round1Availability.evidence;
    return round1Availability.state === ROUND1_AVAILABILITY_STATE.available &&
      canRequestRound1Availability() && evidence &&
      evidence.coverageStatus === "Complete" && evidence.providerStatus === "VerifiedFreeBusy" &&
      Date.parse(evidence.expiresAtUtc) > Date.now();
  }

  function renderRound1CalendarDetails() {
    const container = $("scheduling-calendar-details");
    const evidence = round1EvidenceIsCurrent() ? round1Availability.evidence : null;
    if (!evidence || !Array.isArray(evidence.calendars)) {
      container.hidden = true;
      container.replaceChildren();
      return;
    }
    const panels = evidence.calendars.map((calendar) => {
      const section = document.createElement("section");
      section.className = "round1-calendar";
      const heading = document.createElement("h4");
      heading.textContent = calendar.role === "TA" ? "Interviewer / TA" : "Meeting Room";
      section.appendChild(heading);
      const list = document.createElement("ul");
      for (const interval of calendar.intervals) {
        const item = document.createElement("li");
        item.className = "round1-interval";
        item.dataset.state = interval.state;
        item.textContent = `${round1DisplayTime(interval.startUtc)}-${round1DisplayTime(interval.endUtc)} ${interval.state}`;
        list.appendChild(item);
      }
      section.appendChild(list);
      return section;
    });
    container.className = "field field-wide round1-calendar-details";
    container.hidden = false;
    container.replaceChildren(...panels);
  }

  function round1IntervalIsVerified(start, end, evidence) {
    if (!evidence || !Array.isArray(evidence.windows) || !Array.isArray(evidence.calendars) ||
        !Number.isFinite(start) || !Number.isFinite(end) || end <= start ||
        !evidence.windows.some((window) =>
          Date.parse(window.startUtc) <= start && Date.parse(window.endUtc) >= end)) return false;
    for (const calendar of evidence.calendars) {
      if (!Array.isArray(calendar.intervals)) return false;
      const relevant = calendar.intervals.filter((interval) =>
        Date.parse(interval.startUtc) < end && Date.parse(interval.endUtc) > start);
      if (relevant.some((interval) => interval.state !== "Free")) return false;
      let coveredUntil = start;
      for (const interval of relevant.filter((item) => item.state === "Free")
        .sort((left, right) => Date.parse(left.startUtc) - Date.parse(right.startUtc))) {
        if (Date.parse(interval.startUtc) > coveredUntil) break;
        coveredUntil = Math.max(coveredUntil, Date.parse(interval.endUtc));
        if (coveredUntil >= end) break;
      }
      if (coveredUntil < end) return false;
    }
    return true;
  }

  function round1SelectedInterval() {
    const evidence = round1EvidenceIsCurrent() ? round1Availability.evidence : null;
    const mode = round1TimeSelectionMode();
    const date = $("scheduling-date").value;
    const coverage = round1CoverageInterval(date)[0];
    const startText = $("scheduling-time").value;
    const endText = $("scheduling-end-time").value;
    if (!evidence || !mode || !coverage || !/^(?:[01]\d|2[0-3]):[0-5]\d$/.test(startText) ||
        !/^(?:[01]\d|2[0-3]):[0-5]\d$/.test(endText)) return null;
    const start = new Date(`${date}T${startText}:00+07:00`);
    const end = new Date(`${date}T${endText}:00+07:00`);
    if (!Number.isFinite(start.getTime()) || !Number.isFinite(end.getTime()) ||
        start.getTime() <= Date.now() || end <= start ||
        start.toISOString() < coverage.startUtc || end.toISOString() > coverage.endUtc ||
        (end.getTime() - start.getTime()) % 60000 !== 0 ||
        (end.getTime() - start.getTime()) > 8 * 3600000 ||
        (mode === "slots" && start.getTime() % 900000 !== 0) ||
        !round1IntervalIsVerified(start.getTime(), end.getTime(), evidence)) return null;
    return {
      startUtc: start.toISOString(),
      endUtc: end.toISOString(),
      durationMinutes: (end.getTime() - start.getTime()) / 60000
    };
  }

  function renderRound1CommonWindows() {
    const list = $("scheduling-common-windows");
    const evidence = round1EvidenceIsCurrent() ? round1Availability.evidence : null;
    const duration = round1DurationMinutes();
    const interval = round1SelectedInterval();
    const buttons = evidence && Array.isArray(evidence.windows) && duration
      ? evidence.windows.filter((window) =>
        Date.parse(window.endUtc) - Date.parse(window.startUtc) >= duration * 60000)
        .map((window) => {
          const button = document.createElement("button");
          button.type = "button";
          button.className = "round1-window";
          const start = Math.ceil(Math.max(Date.parse(window.startUtc), Date.now()) / 60000) * 60000;
          const end = start + duration * 60000;
          const selectable = start < Date.parse(window.endUtc) && end <= Date.parse(window.endUtc);
          const windowMinutes = (Date.parse(window.endUtc) - Date.parse(window.startUtc)) / 60000;
          button.textContent = `${round1DisplayTime(window.startUtc)}-${round1DisplayTime(window.endUtc)} (${windowMinutes} min free; ${duration} min interview)`;
          button.disabled = !selectable || busy;
          button.setAttribute("aria-pressed", String(Boolean(interval &&
            interval.startUtc === new Date(start).toISOString() &&
            interval.endUtc === new Date(end).toISOString())));
          button.addEventListener("click", () => {
            if (button.disabled) return;
            $("scheduling-time").value = round1LocalTime(new Date(start).toISOString());
            $("scheduling-end-time").value = round1LocalTime(new Date(end).toISOString());
            round1TimeInputChanged();
          });
          return button;
        })
      : [];
    list.replaceChildren(...buttons);
  }

  function renderRound1AvailableSlots() {
    const list = $("scheduling-available-slots");
    const empty = $("scheduling-slots-empty");
    const evidence = round1EvidenceIsCurrent() ? round1Availability.evidence : null;
    const duration = round1DurationMinutes();
    const interval = round1SelectedInterval();
    const buttons = [];
    if (evidence && Array.isArray(evidence.windows) && duration) {
      const durationMs = duration * 60000;
      for (const window of evidence.windows) {
        const windowStart = Date.parse(window.startUtc);
        const windowEnd = Date.parse(window.endUtc);
        for (let start = Math.ceil(Math.max(windowStart, Date.now()) / 900000) * 900000;
          start + durationMs <= windowEnd; start += 900000) {
          const end = start + durationMs;
          if (!round1IntervalIsVerified(start, end, evidence)) continue;
          const button = document.createElement("button");
          button.type = "button";
          button.className = "round1-window";
          button.textContent = `${round1DisplayTime(new Date(start).toISOString())}-${round1DisplayTime(new Date(end).toISOString())} (${duration} min)`;
          button.disabled = busy;
          button.setAttribute("aria-pressed", String(Boolean(interval &&
            interval.startUtc === new Date(start).toISOString() &&
            interval.endUtc === new Date(end).toISOString())));
          button.addEventListener("click", () => {
            if (button.disabled) return;
            $("scheduling-time").value = round1LocalTime(new Date(start).toISOString());
            $("scheduling-end-time").value = round1LocalTime(new Date(end).toISOString());
            round1TimeInputChanged();
          });
          buttons.push(button);
        }
      }
    }
    list.replaceChildren(...buttons);
    empty.hidden = !(evidence && duration && buttons.length === 0);
  }

  function round1TimeSelectionModeChanged() {
    if (!requiresTrustedScheduleAvailability() || isManualRound1Scheduling()) return;
    $("scheduling-time").value = "";
    $("scheduling-end-time").value = "";
    round1TimeInputChanged();
  }

  function round1TimeInputChanged() {
    const interval = round1SelectedInterval();
    if (round1EvidenceIsCurrent()) {
      const status = $("scheduling-validation-status");
      status.hidden = false;
      status.dataset.state = interval ? "available" : "unknown";
      status.textContent = interval
        ? `Verified free for ${interval.durationMinutes} minutes on the selected TA and meeting room calendars.`
        : "This exact interval is Busy, Unknown, outside a verified common-free window, or invalid.";
    }
    renderRound1SlotGrid();
    updateRound1AvailabilityControls();
  }

  function renderRound1SlotGrid() {
    const mode = round1TimeSelectionMode();
    const manual = isManualRound1Scheduling();
    const available = requiresTrustedScheduleAvailability() && !manual && scheduleMode === "new" && mode;
    $("scheduling-time-selection-mode-field").hidden = !available;
    $("scheduling-slots-field").hidden = !available || mode !== "slots";
    $("scheduling-common-window-field").hidden = !available || mode !== "windows";
    $("scheduling-time").readOnly = Boolean(available && mode === "slots");
    $("scheduling-end-time").readOnly = Boolean(available && mode === "slots");
    if (available && mode === "slots") {
      $("scheduling-common-windows").replaceChildren();
      renderRound1AvailableSlots();
    } else {
      $("scheduling-available-slots").replaceChildren();
      $("scheduling-slots-empty").hidden = true;
      renderRound1CommonWindows();
    }
    renderRound1CalendarDetails();
  }

  function selectedRound1InterviewType() {
    if ($("scheduling-interview-type-online").checked) return "online";
    if ($("scheduling-interview-type-offline").checked) return "offline";
    return "";
  }

  function setRound1AvailabilityState(state, message) {
    if (!Object.values(ROUND1_AVAILABILITY_STATE).includes(state)) {
      throw new Error("ROUND1_AVAILABILITY_STATE_INVALID");
    }
    round1Availability.state = state;
    const status = $("scheduling-availability-status");
    status.dataset.state = state.toLowerCase();
    status.textContent = message;
    renderRound1SlotGrid();
  }

  function isManualRound1Scheduling() {
    return requiresTrustedScheduleAvailability() && $("scheduling-method").value === "manual";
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
      ["taId", $("scheduling-ta").value, "Interviewer / TA"]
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
        const roomId = normalizeGuid($("scheduling-location").value).toLowerCase();
        if (roomId === "00000000-0000-0000-0000-000000000000") messages.push("Select a valid Meeting Room.");
        else selection.roomId = roomId;
      } catch (error) {
        if (error.message !== "DEV_DIRECT_WRITE_INVALID_RECORD_REFERENCE") throw error;
        messages.push("Select a valid Meeting Room.");
      }
    }
    const date = $("scheduling-date").value;
    const midnight = new Date(`${date}T00:00:00+07:00`);
    const validDate = /^\d{4}-\d{2}-\d{2}$/.test(date) && Number.isFinite(midnight.getTime()) &&
      new Date(midnight.getTime() + 7 * 3600000).toISOString().slice(0, 10) === date;
    if (!validDate) messages.push("Enter a valid Interview Date.");
    const times = ["scheduling-time", "scheduling-end-time"].map((id, index) => {
      const time = $(id).value;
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
    $("save-schedule").textContent = manual ? "Save Manual Schedule" : "Validate & Confirm";
    for (const id of ["scheduling-time", "scheduling-end-time"]) {
      $(`${id}-field`).hidden = false;
      $(id).required = true;
      $(id).disabled = busy;
    }
    $("scheduling-manual-warning").hidden = !manual;
    $("scheduling-availability").hidden = manual;
    $("scheduling-duration").disabled = busy || manual;
    $("scheduling-custom-duration-field").hidden = manual || $("scheduling-duration").value !== "custom";
    $("scheduling-custom-duration").required = !manual && $("scheduling-duration").value === "custom";
    $("scheduling-custom-duration").disabled = busy || manual || $("scheduling-duration").value !== "custom";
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
      if (typeof round1Booking !== "undefined") {
        round1Booking.generation++;
        round1Booking.candidateId = null;
        round1Booking.capability = null;
        round1Booking.operationId = null;
        round1Booking.command = null;
        round1Booking.state = "Unavailable";
      }
    }
    window.clearTimeout(round1Availability.expiryTimer);
    round1Availability.expiryTimer = null;
    window.clearTimeout(round1Availability.debounceTimer);
    round1Availability.debounceTimer = null;
    if (!preserveManualTimes) {
      for (const id of ["scheduling-time", "scheduling-end-time"]) $(id).value = "";
    }
    $("scheduling-validation-status").hidden = true;
    $("scheduling-calendar-details").hidden = true;
    $("save-schedule").disabled = true;
    $("scheduling-availability-status").dataset.state = ROUND1_AVAILABILITY_STATE.idle.toLowerCase();
    renderRound1SlotGrid();
  }

  function round1Selection() {
    if (!selectedCandidate || scheduleMode === "reschedule") throw new Error("AVAILABILITY_CANDIDATE_INVALID");
    const interviewType = selectedRound1InterviewType();
    if (interviewType !== "online" && interviewType !== "offline")
      throw new Error("AVAILABILITY_INTERVIEW_TYPE_INVALID");
    const date = $("scheduling-date").value;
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
        : normalizeGuid($("scheduling-location").value).toLowerCase(),
      taId: normalizeGuid($("scheduling-ta").value).toLowerCase(), date, interviewType,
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
      const interval = round1SelectedInterval();
      if (!interval) return null;
      const window = evidence.windows.find((item) =>
        Date.parse(item.startUtc) <= Date.parse(interval.startUtc) &&
        Date.parse(item.endUtc) >= Date.parse(interval.endUtc));
      return window ? { ...interval, evidenceCorrelationId: evidence.correlationId } : null;
    } catch (error) {
      if (error.message !== "DEV_DIRECT_WRITE_INVALID_RECORD_REFERENCE" && !error.message.startsWith("AVAILABILITY_")) throw error;
      return null;
    }
  }

  function selectedVerifiedRound1Slot() {
    return round1Availability.providerOperational ? selectedDisplayedRound1Slot() : null;
  }

  function updateRound1AvailabilityControls() {
    renderRound1SlotGrid();
    if (scheduleMode === "reschedule" && !isDevFallbackEnabled()) {
      let valid = false;
      try {
        const selection = manualRound1Selection();
        valid = selection.startUtc.slice(0, 10) === selection.endUtc.slice(0, 10);
      }
      catch (error) {
        if (error.message !== "MANUAL_SCHEDULE_INPUT_INVALID" &&
            error.message !== "DEV_DIRECT_WRITE_INVALID_RECORD_REFERENCE") throw error;
      }
      for (const id of ["scheduling-interview-type-online", "scheduling-interview-type-offline",
        "scheduling-location", "scheduling-date", "scheduling-ta", "scheduling-time",
        "scheduling-end-time", "scheduling-reason", "scheduling-notes"]) $(id).disabled = busy;
      $("save-schedule").disabled = busy || !workspaceReady || !referencesReady ||
        !isCandidateCoreEnabled() || !canRescheduleSchedule() || !observedReschedule ||
        scheduleRetryBlockedCandidateId === (selectedCandidate && selectedCandidate[TABLES.candidate.id]) ||
        !valid || !$("scheduling-reason").value.trim();
      return;
    }
    if (!requiresTrustedScheduleAvailability()) {
      const selected = selectedCandidate;
      const workflowBlocked = !selected || !isCandidateCoreEnabled() || !workspaceReady || !referencesReady ||
        !isCandidateAllowedByDataMode(selected) ||
        (scheduleMode === "reschedule"
          ? !canRescheduleSchedule()
          : selected[TABLES.candidate.status] !== STATUS.waitingManualScheduling || Boolean(selectedSchedule)) ||
        scheduleRetryBlockedCandidateId === (selected && selected[TABLES.candidate.id]);
      $("save-schedule").disabled = busy || selectedRound1InterviewType() !== "offline" || workflowBlocked;
      $("scheduling-booking-confirm").disabled = true;
      if (typeof updateRound1BookingControls === "function") updateRound1BookingControls();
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
      $(id).disabled = busy;
    }
    $("scheduling-location").required = selectedRound1InterviewType() === "offline";
    for (const id of ["scheduling-time", "scheduling-end-time"]) $(id).disabled = busy;
    $("scheduling-duration").disabled = busy || manual;
    $("scheduling-custom-duration-field").hidden = manual || $("scheduling-duration").value !== "custom";
    $("scheduling-custom-duration").required = !manual && $("scheduling-duration").value === "custom";
    $("scheduling-custom-duration").disabled = busy || manual || $("scheduling-duration").value !== "custom";
    $("scheduling-manual-option").disabled = !round1Availability.manualSchedulingOperational;
    $("scheduling-calendar-details").hidden = manual || !round1EvidenceIsCurrent();
    $("scheduling-booking-confirm").disabled = true;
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
      if (scheduleRetryBlockedCandidateId === selectedCandidate[TABLES.candidate.id]) {
        blockers.push("A previous Schedule request needs reconciliation before another save.");
      }
    }
    if (scheduleMode === "reschedule") blockers.push("Reschedule is not supported by this scheduling confirmation form.");
    if (selectedSchedule) blockers.push("An active Round 1 Schedule already exists. Refresh Candidate details.");
    if (manual && !round1Availability.manualSchedulingOperational) {
      blockers.push("Server authorization for manual scheduling has not been confirmed. Reload Candidate details.");
    }
    $("save-schedule").disabled = blockers.length > 0 ||
      (manual ? !valid : !selectedVerifiedRound1Slot());
    const feedback = $("scheduling-validation-status");
    if (manual) {
      feedback.hidden = false;
      feedback.textContent = [...new Set(blockers.concat(manualMessages))].join(" ") ||
        "Ready to save Manual Scheduling - availability not checked.";
    } else if (!round1EvidenceIsCurrent()) {
      feedback.hidden = true;
    }
    if (typeof updateRound1BookingControls === "function") updateRound1BookingControls();
  }

  async function readRound1Availability(action, inputs, correlationId) {
    const { result } = await sendCandidateCoreRequest(action, inputs, correlationId);
    if (!result || result.ResultCode !== "AvailabilityRead" || typeof result.ScopedData !== "string") {
      throw new Error("AVAILABILITY_RESPONSE_INVALID");
    }
    const data = JSON.parse(result.ScopedData);
    const expectedVersion = action === "GetRound1SchedulingCapabilities" ? 1 : 2;
    if (!data || data.schemaVersion !== expectedVersion) throw new Error("AVAILABILITY_RESPONSE_INVALID");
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

  function round1BookingTransport() {
    try {
      const host = window.parent || window;
      const transport = host.BsoRsCandidateBookingContract;
      return transport && transport.ContractVersion === 1 &&
        typeof transport.getCapability === "function" &&
        typeof transport.submit === "function" &&
        typeof transport.getStatus === "function" ? transport : null;
    } catch {
      return null;
    }
  }

  function validateRound1BookingCapability(data, candidateId) {
    const utc = (value) => typeof value === "string" &&
      /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/.test(value) &&
      Number.isFinite(Date.parse(value)) && new Date(value).toISOString() === value;
    if (!data || data.ContractVersion !== 1 || data.CandidateId !== candidateId ||
        typeof data.Enabled !== "boolean" || !Object.hasOwn(data, "ActiveOperation") ||
        !Array.isArray(data.AllowedModes) ||
        data.AllowedModes.some((mode) => mode !== "Online" && mode !== "Onsite") ||
        new Set(data.AllowedModes).size !== data.AllowedModes.length) {
      throw new Error("BOOKING_CAPABILITY_INVALID");
    }
    let activeOperation = null;
    if (data.ActiveOperation !== null) {
      const operation = data.ActiveOperation;
      if (!operation || typeof operation.OperationId !== "string" ||
          !/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(operation.OperationId) ||
          !ROUND1_BOOKING_OPERATION_STATES.has(operation.State)) {
        throw new Error("BOOKING_CAPABILITY_INVALID");
      }
      activeOperation = { operationId: operation.OperationId.toLowerCase(), state: operation.State };
    }
    let expectedCandidateRowVersion = "";
    let expiresAtUtc = "";
    if (data.Enabled) {
      if (typeof data.ExpectedCandidateRowVersion !== "string" ||
          !data.ExpectedCandidateRowVersion.trim() || data.ExpectedCandidateRowVersion.length > 256 ||
          /[\u0000-\u001f\u007f]/.test(data.ExpectedCandidateRowVersion) ||
          typeof data.CapabilityToken !== "string" ||
          !/^[A-Za-z0-9_-]{43}$/.test(data.CapabilityToken) ||
          !utc(data.ExpiresAtUtc) ||
          Date.parse(data.ExpiresAtUtc) <= Date.now() ||
          Date.parse(data.ExpiresAtUtc) - Date.now() > ROUND1_BOOKING_CAPABILITY_MAX_AGE_MS ||
          data.AllowedModes.length === 0) {
        throw new Error("BOOKING_CAPABILITY_INVALID");
      }
      expectedCandidateRowVersion = data.ExpectedCandidateRowVersion;
      expiresAtUtc = data.ExpiresAtUtc;
    }
    return {
      enabled: data.Enabled, candidateId, expectedCandidateRowVersion,
      capabilityToken: data.Enabled ? data.CapabilityToken : "",
      expiresAtUtc, allowedModes: data.AllowedModes, activeOperation
    };
  }

  function validateRound1BookingResult(data, candidateId, operationId) {
    const utc = (value) => typeof value === "string" &&
      /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/.test(value) &&
      Number.isFinite(Date.parse(value)) && new Date(value).toISOString() === value;
    if (!data || data.ContractVersion !== 1 ||
        typeof data.CandidateId !== "string" || data.CandidateId.toLowerCase() !== candidateId ||
        typeof data.OperationId !== "string" || data.OperationId.toLowerCase() !== operationId ||
        !ROUND1_BOOKING_OPERATION_STATES.has(data.State) ||
        typeof data.CandidateTransitionCommitted !== "boolean" ||
        (data.Code != null && (typeof data.Code !== "string" ||
          !/^[A-Z][A-Z0-9_]{0,39}$/.test(data.Code))) ||
        (data.State === "Confirmed" &&
          (data.CandidateTransitionCommitted !== true ||
            typeof data.EventId !== "string" || !data.EventId.trim() ||
            !utc(data.SelectedStartUtc) || !utc(data.SelectedEndUtc) ||
            Date.parse(data.SelectedEndUtc) <= Date.parse(data.SelectedStartUtc))) ||
        (data.State !== "Confirmed" && data.CandidateTransitionCommitted)) {
      throw new Error("BOOKING_RESULT_INVALID");
    }
    return data;
  }

  function setRound1BookingStatus(state, message) {
    round1Booking.state = state;
    const status = $("scheduling-booking-status");
    status.dataset.state = state.toLowerCase();
    status.textContent = state === "ReconciliationRequired" && round1Booking.operationId
      ? `${message} Give operation ID ${round1Booking.operationId} to the designated support team. Do not submit another booking.`
      : message;
  }

  function updateRound1BookingControls() {
    const button = $("scheduling-booking-confirm");
    const candidateId = selectedCandidate &&
      String(selectedCandidate[TABLES.candidate.id] || "").toLowerCase();
    const operationPending = round1Booking.operationId &&
      round1Booking.candidateId === candidateId &&
      round1Booking.state !== "Failed" && round1Booking.state !== "Unavailable" &&
      round1Booking.state !== "Ready";
    if (operationPending) {
      button.textContent = "Check Booking Status";
      button.disabled = busy || !round1BookingTransport();
      return;
    }
    button.textContent = "Confirm Booking";
    const capability = round1Booking.capability;
    let mode = "";
    let slot = null;
    try {
      mode = selectedRound1InterviewType() === "online" ? "Online" : "Onsite";
      slot = selectedVerifiedRound1Slot();
    } catch {
      slot = null;
    }
    const canBook = !busy && referenceMode === "NORMAL" &&
      environmentPolicy.syntheticDataOnly !== true && requiresTrustedScheduleAvailability() &&
      !isManualRound1Scheduling() && scheduleMode === "new" && !selectedSchedule && selectedCandidate &&
      selectedCandidate[TABLES.candidate.status] === STATUS.waitingManualScheduling &&
      isCandidateCoreEnabled() && workspaceReady && referencesReady &&
      isCandidateAllowedByDataMode(selectedCandidate) && round1BookingTransport() &&
      round1Booking.candidateId === candidateId && capability && capability.enabled &&
      Date.parse(capability.expiresAtUtc) > Date.now() &&
      capability.allowedModes.includes(mode) && slot &&
      typeof slot.startUtc === "string" && typeof slot.endUtc === "string";
    button.disabled = !canBook;
  }

  async function loadRound1BookingCapabilities() {
    if (!selectedCandidate || referenceMode !== "NORMAL" ||
        environmentPolicy.syntheticDataOnly === true || scheduleMode !== "new") {
      setRound1BookingStatus("Unavailable",
        "Booking is disabled outside the authorized server booking scope.");
      updateRound1BookingControls();
      return;
    }
    const transport = round1BookingTransport();
    const candidateId = String(selectedCandidate[TABLES.candidate.id] || "").toLowerCase();
    const generation = ++round1Booking.generation;
    round1Booking.candidateId = candidateId;
    round1Booking.capability = null;
    round1Booking.operationId = null;
    round1Booking.command = null;
    setRound1BookingStatus("Pending", "Checking the server-authoritative booking capability...");
    updateRound1BookingControls();
    if (!transport) {
      setRound1BookingStatus("Unavailable",
        "Booking remains disabled because the server-authoritative booking contract is not bound.");
      updateRound1BookingControls();
      return;
    }
    try {
      const data = await transport.getCapability({ CandidateId: candidateId });
      if (generation !== round1Booking.generation ||
          !selectedCandidate || String(selectedCandidate[TABLES.candidate.id]).toLowerCase() !== candidateId) return;
      const capability = validateRound1BookingCapability(data, candidateId);
      round1Booking.capability = capability;
      if (capability.activeOperation) {
        round1Booking.operationId = capability.activeOperation.operationId;
        round1Booking.state = capability.activeOperation.state;
        setRound1BookingStatus(capability.activeOperation.state,
          "An existing booking operation must be reconciled before another booking can be submitted.");
        setBusy(true);
        try {
          await pollRound1BookingStatus(transport, candidateId, round1Booking.operationId,
            generation, null);
        } finally {
          setBusy(false);
        }
      } else if (capability.enabled) {
        setRound1BookingStatus("Ready",
          "Server capability verified. Select a current verified interval to request booking.");
      } else {
        setRound1BookingStatus("Unavailable",
          "Booking is disabled by the server capability. Manual Scheduling remains available.");
      }
    } catch {
      if (generation !== round1Booking.generation) return;
      round1Booking.capability = null;
      round1Booking.operationId = null;
      round1Booking.command = null;
      setRound1BookingStatus("Unavailable",
        "Booking capability could not be verified. No booking request was sent.");
    }
    updateRound1AvailabilityControls();
  }

  async function completeRound1BookingResult(result, candidateId, operationId, generation) {
    if (generation !== round1Booking.generation ||
        !selectedCandidate || String(selectedCandidate[TABLES.candidate.id]).toLowerCase() !== candidateId) return true;
    if (result.State === "Pending") {
      setRound1BookingStatus("Pending", "Booking is pending. The server outcome is being checked.");
      return false;
    }
    if (result.State === "Indeterminate") {
      setRound1BookingStatus("Indeterminate",
        "Booking outcome is uncertain. Do not submit another booking; reconciliation is in progress.");
      return false;
    }
    if (result.State === "Failed") {
      round1Booking.capability = null;
      round1Booking.operationId = null;
      round1Booking.command = null;
      setRound1BookingStatus("Failed",
        "The server reported booking failure. Candidate state was not advanced; refresh capability before another attempt.");
      return true;
    }
    if (result.State === "ReconciliationRequired") {
      setRound1BookingStatus("ReconciliationRequired",
        "Booking requires operator reconciliation. Do not retry or create another booking.");
      return true;
    }
    setRound1BookingStatus("Pending",
      "The server committed the booking outcome. Candidate state is being verified by readback.");
    const command = round1Booking.command;
    let readbackOpened = false;
    try {
      const selectedStartUtc = result.SelectedStartUtc;
      const selectedEndUtc = result.SelectedEndUtc;
      if (round1Booking.command &&
          (round1Booking.command.SelectedStartUtc !== selectedStartUtc ||
            round1Booking.command.SelectedEndUtc !== selectedEndUtc)) {
        throw new Error("BOOKING_READBACK_MISMATCH");
      }
      await refreshCoreCandidate(candidateId, () => {
        if (generation !== round1Booking.generation || !selectedCandidate ||
            String(selectedCandidate[TABLES.candidate.id]).toLowerCase() !== candidateId) return false;
        readbackOpened = true;
        return true;
      });
      const interview = TABLES.interview;
      const currentId = selectedCandidate &&
        String(selectedCandidate[TABLES.candidate.id]).toLowerCase();
      const activeSchedules = (scheduleRows || []).filter(isActiveSchedule);
      const startUtc = Date.parse(selectedStartUtc);
      const endUtc = Date.parse(selectedEndUtc);
      if (currentId !== candidateId ||
          selectedCandidate[TABLES.candidate.status] !== STATUS.round1Scheduled ||
          activeSchedules.length !== 1 ||
          Date.parse(activeSchedules[0][interview.start]) !== startUtc ||
          Date.parse(activeSchedules[0][interview.end]) !== endUtc) {
        throw new Error("BOOKING_READBACK_MISMATCH");
      }
      round1Booking.capability = null;
      setRound1BookingStatus("Confirmed",
        "Booking committed by the server and confirmed by Candidate and schedule readback.");
      showNotice("Booking was committed by the server and confirmed by Candidate readback.");
    } catch {
      const currentId = selectedCandidate &&
        String(selectedCandidate[TABLES.candidate.id]).toLowerCase();
      if (currentId !== candidateId ||
          (round1Booking.generation !== generation &&
            !(readbackOpened && round1Booking.generation === generation + 1 && !round1Booking.operationId))) return true;
      round1Booking.candidateId = candidateId;
      round1Booking.operationId = operationId;
      round1Booking.command = command;
      $("scheduling-panel").hidden = false;
      setRound1BookingStatus("ReconciliationRequired",
        "The booking outcome may be committed, but Candidate readback did not verify it. Reconcile before any retry.");
    }
    return true;
  }

  async function pollRound1BookingStatus(transport, candidateId, operationId, generation, initialResult) {
    let result = initialResult;
    for (let attempt = 0; attempt < ROUND1_BOOKING_POLL_ATTEMPTS; attempt++) {
      if (generation !== round1Booking.generation ||
          !selectedCandidate || String(selectedCandidate[TABLES.candidate.id]).toLowerCase() !== candidateId) return;
      if (attempt > 0) {
        await new Promise((resolve) => window.setTimeout(resolve, ROUND1_BOOKING_POLL_INTERVAL_MS));
      }
      if (!result) {
        try {
          const response = await transport.getStatus({ CandidateId: candidateId, OperationId: operationId });
          result = validateRound1BookingResult(response, candidateId, operationId);
        } catch {
          if (generation !== round1Booking.generation ||
              !selectedCandidate || String(selectedCandidate[TABLES.candidate.id]).toLowerCase() !== candidateId) return;
          setRound1BookingStatus("ReconciliationRequired",
            "Booking status could not be verified. Reconcile this operation before retrying.");
          return;
        }
      }
      const terminal = await completeRound1BookingResult(result, candidateId, operationId, generation);
      if (terminal) return;
      result = null;
    }
    if (generation === round1Booking.generation) {
      setRound1BookingStatus("ReconciliationRequired",
        "Booking remains unresolved after bounded status checks. Reconcile before any retry.");
    }
  }

  async function confirmRound1Booking(event) {
    if (event && typeof event.preventDefault === "function") event.preventDefault();
    const button = $("scheduling-booking-confirm");
    if (busy || button.disabled) return;
    const transport = round1BookingTransport();
    const candidateId = selectedCandidate &&
      String(selectedCandidate[TABLES.candidate.id] || "").toLowerCase();
    if (!transport || !candidateId) {
      setRound1BookingStatus("Unavailable",
        "Booking capability could not be verified. No booking request was sent.");
      updateRound1BookingControls();
      return;
    }
    const generation = round1Booking.generation;
    if (round1Booking.operationId && round1Booking.candidateId === candidateId) {
      setBusy(true);
      try {
        await pollRound1BookingStatus(transport, candidateId, round1Booking.operationId,
          generation, null);
      } finally {
        setBusy(false);
        updateRound1BookingControls();
      }
      return;
    }
    const capability = round1Booking.capability;
    const slot = selectedVerifiedRound1Slot();
    const mode = selectedRound1InterviewType() === "online" ? "Online" : "Onsite";
    if (referenceMode !== "NORMAL" || environmentPolicy.syntheticDataOnly === true ||
        !requiresTrustedScheduleAvailability() || isManualRound1Scheduling() ||
        scheduleMode !== "new" || selectedSchedule ||
        selectedCandidate[TABLES.candidate.status] !== STATUS.waitingManualScheduling ||
        !isCandidateCoreEnabled() || !workspaceReady || !referencesReady ||
        !isCandidateAllowedByDataMode(selectedCandidate) ||
        !capability || !capability.enabled || capability.candidateId !== candidateId ||
        Date.parse(capability.expiresAtUtc) <= Date.now() ||
        !capability.allowedModes.includes(mode) || !slot ||
        round1Booking.candidateId !== candidateId) {
      setRound1BookingStatus("Unavailable",
        "Booking capability or selected availability is no longer valid. Recheck before booking.");
      updateRound1AvailabilityControls();
      return;
    }
    const operationId = newCorrelationId().toLowerCase();
    const command = Object.freeze({
      OperationId: operationId,
      CandidateId: candidateId,
      ExpectedCandidateRowVersion: capability.expectedCandidateRowVersion,
      CapabilityToken: capability.capabilityToken,
      Mode: mode,
      SelectedStartUtc: slot.startUtc,
      SelectedEndUtc: slot.endUtc
    });
    round1Booking.operationId = operationId;
    round1Booking.command = command;
    round1Booking.state = "Pending";
    setRound1BookingStatus("Pending", "Booking request submitted. Waiting for the server outcome.");
    setBusy(true);
    updateRound1BookingControls();
    try {
      let initialResult = null;
      try {
        initialResult = validateRound1BookingResult(
          await transport.submit(command), candidateId, operationId);
      } catch {
        setRound1BookingStatus("Indeterminate",
          "The booking response was not verified. The same operation will be checked; it will not be resubmitted.");
      }
      await pollRound1BookingStatus(transport, candidateId, operationId, generation, initialResult);
    } finally {
      setBusy(false);
      updateRound1AvailabilityControls();
    }
  }

  function bindRound1BookingEvents() {
    $("scheduling-booking-confirm").addEventListener("click", confirmRound1Booking);
  }

  function validateRound1Availability(data, selection, correlationId) {
    const hasExactKeys = (value, keys) => value && typeof value === "object" && !Array.isArray(value) &&
      Object.keys(value).sort().join("|") === [...keys].sort().join("|");
    const resultKeys = ["schemaVersion", "state", "queryId", "candidateId", "actorId", "roomId",
      "taId", "date", "interviewType", "timeZone", "requestedCalendars", "coverageStatus",
      "providerStatus", "correlationId", "evidenceId", "observedAtUtc", "expiresAtUtc",
      "windows", "calendars"];
    const utc = (value) => typeof value === "string" &&
      /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{7}Z$/.test(value) &&
      Number.isFinite(Date.parse(value)) &&
      new Date(value).toISOString().slice(0, 19) === value.slice(0, 19);
    const now = Date.now();
    const interviewType = selection.interviewType === "online" ? "Online" : "Offline";
    const expectedCalendars = [{ role: "TA", referenceId: selection.taId }];
    if (selection.interviewType === "offline") {
      expectedCalendars.push({ role: "Room", referenceId: selection.roomId });
    }
    const expectedCoverage = round1CoverageInterval(selection.date)[0];
    const completeCoverage = data.coverageStatus === "Complete" &&
      data.providerStatus === "VerifiedFreeBusy";
    if (!hasExactKeys(data, resultKeys) || data.schemaVersion !== 2 ||
        data.state !== "Ready" || data.queryId !== correlationId ||
        ["candidateId", "actorId", "roomId", "taId", "date"].some((key) => data[key] !== selection[key]) ||
        data.interviewType !== interviewType || data.timeZone !== "SE Asia Standard Time" ||
        !expectedCoverage ||
        !Array.isArray(data.requestedCalendars) ||
        JSON.stringify(data.requestedCalendars) !== JSON.stringify(expectedCalendars) ||
        !completeCoverage ||
        data.correlationId !== correlationId || normalizeGuid(data.evidenceId) !== data.evidenceId ||
        data.evidenceId === "00000000-0000-0000-0000-000000000000" ||
        !utc(data.observedAtUtc) || !utc(data.expiresAtUtc) ||
        Date.parse(data.observedAtUtc) > now || now - Date.parse(data.observedAtUtc) > 120000 ||
        Date.parse(data.expiresAtUtc) <= now || Date.parse(data.expiresAtUtc) <= Date.parse(data.observedAtUtc) ||
        Date.parse(data.expiresAtUtc) - Date.parse(data.observedAtUtc) > 120000 ||
        !Array.isArray(data.windows) || data.windows.length > 200 ||
        !Array.isArray(data.calendars) || data.calendars.length !== expectedCalendars.length) {
      throw new Error("AVAILABILITY_EVIDENCE_INVALID");
    }
    const coverageStart = Date.parse(expectedCoverage.startUtc);
    const coverageEnd = Date.parse(expectedCoverage.endUtc);
    for (const [index, calendar] of data.calendars.entries()) {
      const expected = expectedCalendars[index];
      if (!hasExactKeys(calendar, ["role", "referenceId", "intervals"]) ||
          calendar.role !== expected.role ||
          normalizeGuid(calendar.referenceId).toLowerCase() !== expected.referenceId ||
          !Array.isArray(calendar.intervals) || calendar.intervals.length < 1 ||
          calendar.intervals.length > 200) throw new Error("AVAILABILITY_CALENDAR_INVALID");
      let previous = null;
      for (const interval of calendar.intervals) {
        if (!hasExactKeys(interval, ["startUtc", "endUtc", "state"]) ||
            !utc(interval.startUtc) || !utc(interval.endUtc) ||
            !["Free", "Busy", "Tentative", "OutOfOffice", "WorkingElsewhere", "Unknown"].includes(interval.state) ||
            Date.parse(interval.startUtc) < coverageStart ||
            Date.parse(interval.endUtc) <= Date.parse(interval.startUtc) ||
            Date.parse(interval.endUtc) > coverageEnd) throw new Error("AVAILABILITY_INTERVAL_INVALID");
        if (previous && (Date.parse(previous.startUtc) > Date.parse(interval.startUtc) ||
            Date.parse(previous.startUtc) === Date.parse(interval.startUtc) &&
            (Date.parse(previous.endUtc) > Date.parse(interval.endUtc) ||
              Date.parse(previous.endUtc) === Date.parse(interval.endUtc) &&
              previous.state > interval.state))) throw new Error("AVAILABILITY_INTERVAL_INVALID");
        previous = interval;
      }
      const coverage = calendar.intervals.slice().sort((left, right) =>
        Date.parse(left.startUtc) - Date.parse(right.startUtc) ||
        Date.parse(left.endUtc) - Date.parse(right.endUtc));
      let coveredUntil = coverageStart;
      for (const interval of coverage) {
        if (Date.parse(interval.startUtc) > coveredUntil) throw new Error("AVAILABILITY_INTERVAL_INVALID");
        coveredUntil = Math.max(coveredUntil, Date.parse(interval.endUtc));
      }
      if (coveredUntil < coverageEnd) throw new Error("AVAILABILITY_INTERVAL_INVALID");
      const free = calendar.intervals.filter((interval) => interval.state === "Free");
      if (free.some((interval, freeIndex) =>
        free.slice(freeIndex + 1).some((other) => Date.parse(interval.endUtc) > Date.parse(other.startUtc))) ||
          free.some((interval) => calendar.intervals.some((other) => other.state !== "Free" &&
            Date.parse(interval.startUtc) < Date.parse(other.endUtc) &&
            Date.parse(interval.endUtc) > Date.parse(other.startUtc)))) {
        throw new Error("AVAILABILITY_INTERVAL_INVALID");
      }
    }
    const intersections = data.calendars.map((calendar) =>
      calendar.intervals.filter((item) => item.state === "Free")
        .map((item) => ({ startUtc: Date.parse(item.startUtc), endUtc: Date.parse(item.endUtc) })));
    let common = intersections.shift() || [];
    for (const intervals of intersections) {
      const next = [];
      for (const left of common) for (const right of intervals) {
        const start = Math.max(left.startUtc, right.startUtc);
        const end = Math.min(left.endUtc, right.endUtc);
        if (start < end) next.push({ startUtc: start, endUtc: end });
      }
      common = next;
    }
    common.sort((left, right) => left.startUtc - right.startUtc || left.endUtc - right.endUtc);
    const merged = [];
    for (const interval of common) {
      const previous = merged[merged.length - 1];
      if (!previous || interval.startUtc > previous.endUtc) merged.push({ ...interval });
      else previous.endUtc = Math.max(previous.endUtc, interval.endUtc);
    }
    if (data.windows.length !== merged.length) throw new Error("AVAILABILITY_WINDOWS_INVALID");
    let previousEnd = coverageStart;
    for (const [index, window] of data.windows.entries()) {
      const expected = merged[index];
      if (!hasExactKeys(window, ["startUtc", "endUtc", "evidenceCorrelationId"]) ||
          !utc(window.startUtc) || !utc(window.endUtc) ||
          window.evidenceCorrelationId !== correlationId ||
          Date.parse(window.startUtc) !== expected.startUtc ||
          Date.parse(window.endUtc) !== expected.endUtc ||
          Date.parse(window.startUtc) < previousEnd ||
          Date.parse(window.endUtc) <= Date.parse(window.startUtc)) {
        throw new Error("AVAILABILITY_WINDOWS_INVALID");
      }
      previousEnd = Date.parse(window.endUtc);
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
            !Array.isArray(data.windows) || data.windows.length !== 0) {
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

  async function checkRound1Availability(preserveTimes = false) {
    if (busy || round1Availability.checking || !canRequestRound1Availability() ||
        !requiresTrustedScheduleAvailability()) return;
    const inputState = round1AvailabilityInputState();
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
    invalidateRound1Availability(false, preserveTimes);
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
      setRound1AvailabilityState(ROUND1_AVAILABILITY_STATE.available, data.windows.length
        ? `${data.windows.length} merged common-free window${data.windows.length === 1 ? "" : "s"} for ${requiredCalendars}. Choose a window or enter an exact start and end time.`
        : `Outlook details verified for ${requiredCalendars}; no common-free windows were returned.`);
      round1Availability.expiryTimer = window.setTimeout(() => {
        if (generation !== round1Availability.generation) return;
        invalidateRound1Availability();
        setRound1AvailabilityState(ROUND1_AVAILABILITY_STATE.unknown,
            inputState.interviewType === "online"
              ? "Availability evidence expired. Verify TA availability again."
              : "Availability evidence expired. Verify Room + TA availability again.");
        updateRound1AvailabilityControls();
      }, Date.parse(data.expiresAtUtc) - Date.now());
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
    if (!requiresTrustedScheduleAvailability()) return;
    invalidateRound1Availability(false, isManualRound1Scheduling());
    if (!isManualRound1Scheduling()) scheduleRound1Availability();
    updateRound1AvailabilityControls();
  }

  function hasAuthorizedRound1Reference(selectId) {
    const select = $(selectId);
    let value;
    try { value = normalizeGuid(select.value).toLowerCase(); }
    catch (error) {
      if (error.message !== "DEV_DIRECT_WRITE_INVALID_RECORD_REFERENCE") throw error;
      return false;
    }
    return Array.from(select.options || []).some((option) =>
      typeof option.value === "string" && option.value.toLowerCase() === value && !option.disabled);
  }

  function round1AvailabilityInputState() {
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
        scheduleRetryBlockedCandidateId === (selectedCandidate && selectedCandidate[TABLES.candidate.id])) {
      messages.push("A valid Candidate in Waiting Manual Scheduling is required.");
    }
    if (!workspaceReady) messages.push("The Candidate workspace is not ready.");
    if (!referencesReady) messages.push("Authorized Room and Interviewer references are not ready.");
    if (busy) messages.push("Wait for the current operation to finish.");
    if (isManualRound1Scheduling()) messages.push("Manual Scheduling does not request availability.");
    if (interviewType !== "online" && interviewType !== "offline") {
      messages.push("Select Online or Offline.");
    }

    const date = $("scheduling-date").value;
    const localToday = new Date(Date.now() + 7 * 3600000).toISOString().slice(0, 10);
    const dateValue = new Date(`${date}T12:00:00+07:00`);
    const validDate = /^\d{4}-\d{2}-\d{2}$/.test(date) && Number.isFinite(dateValue.getTime()) &&
      dateValue.toISOString().slice(0, 10) === date && date >= localToday &&
      ![0, 6].includes(dateValue.getUTCDay()) && round1CoverageInterval(date).length > 0;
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
    round1TimeInputChanged();
  }

  function configureSchedulingAvailability() {
    const required = requiresTrustedScheduleAvailability();
    $("scheduling-method").value = "automatic";
    $("scheduling-time-selection-mode").value = "windows";
    $("scheduling-method-field").hidden = !required;
    $("scheduling-manual-warning").hidden = true;
    $("scheduling-validation-status").hidden = true;
    invalidateRound1Availability(true);
    $("scheduling-time-field").hidden = false;
    $("scheduling-end-time-field").hidden = false;
    for (const id of ["scheduling-time", "scheduling-end-time"]) {
      $(id).disabled = false;
      $(id).required = true;
    }
    $("scheduling-location-label").textContent = "Meeting Room";
    $("scheduling-location-field").hidden = true;
    $("scheduling-location").required = false;
    $("scheduling-location").value = "";
    $("scheduling-availability").hidden = !required;
    $("scheduling-time-selection-mode-field").hidden = !required;
    $("scheduling-slots-field").hidden = true;
    $("scheduling-common-window-field").hidden = !required;
    $("scheduling-available-slots").replaceChildren();
    $("scheduling-slots-empty").hidden = true;
    $("scheduling-calendar-details").hidden = true;
    $("scheduling-duration").disabled = !required;
    $("scheduling-custom-duration-field").hidden =
      !required || $("scheduling-duration").value !== "custom";
    $("scheduling-custom-duration").required =
      required && $("scheduling-duration").value === "custom";
    $("scheduling-custom-duration").disabled =
      !required || $("scheduling-duration").value !== "custom";
    $("save-schedule").textContent = required ? "Validate & Confirm" : "Save Schedule";
    setRound1AvailabilityState(ROUND1_AVAILABILITY_STATE.idle,
      "Waiting for inputs. Select an interview type, date and authorized Interviewer / TA.");
    $("scheduling-booking-confirm").disabled = true;
    $("scheduling-dev-note").hidden = false;
    $("scheduling-dev-note").textContent = required
      ? "Saves the ATSugg schedule only. No Outlook meeting or email invitation is created."
      : "Manual schedule evidence only. No calendar availability check or calendar booking is performed.";
    if (required) {
      const assignedTa = selectedCandidate[TABLES.candidate.assignedTa];
      $("scheduling-ta").value = typeof assignedTa === "string" ? assignedTa.toLowerCase() : "";
    }
  }

  function round1InterviewTypeChanged() {
    const offline = selectedRound1InterviewType() === "offline";
    $("scheduling-location-field").hidden = !offline;
    $("scheduling-location").required = offline;
    if (!offline) $("scheduling-location").value = "";
    if (!requiresTrustedScheduleAvailability()) {
      invalidateRound1Availability(false, isManualRound1Scheduling());
      $("scheduling-dev-note").textContent = offline
        ? "Manual schedule evidence only. No calendar availability check or calendar booking is performed."
        : "Online scheduling is disabled until the data-model and authorized booking contracts are approved.";
      updateRound1AvailabilityControls();
      return;
    }
    round1SelectionChanged();
  }

  async function openSchedulingCustomPage() {
    if (!SCHEDULING_CUSTOM_PAGE_ENABLED || busy || !workspaceReady || !referencesReady ||
        !isCandidateCoreEnabled() || referenceMode !== "NORMAL" ||
        environmentPolicy.syntheticDataOnly || !selectedCandidate) return;
    const selected = selectedCandidate;
    const c = TABLES.candidate;
    const i = TABLES.interview;
    hideNotice();
    setBusy(true);
    try {
      const id = normalizeGuid(selected[c.id]).toLowerCase();
      if (id === "00000000-0000-0000-0000-000000000000") {
        throw new Error("SCHEDULING_PAGE_CONTEXT_INVALID");
      }
      const [candidate, schedules] = await Promise.all([
        retrieveCandidateRecord(id, `?$select=${[c.id, c.status, "statecode"].join(",")}`),
        retrieveAll(i.logicalName,
          `?$select=${[i.id, i.candidate, i.status].join(",")}` +
          `&$filter=${encodeURIComponent(`${relatedCandidateFilter(i, id, `${i.round} eq ${i.round1}`)} and statecode eq 0`)}`)
      ]);
      if (selected !== selectedCandidate || !isCandidateCoreEnabled() ||
          referenceMode !== "NORMAL" || environmentPolicy.syntheticDataOnly ||
          !isCandidateAllowedByDataMode(candidate) ||
          normalizeGuid(candidate[c.id]).toLowerCase() !== id || candidate.statecode !== 0 ||
          candidate[c.status] !== STATUS.waitingManualScheduling ||
          schedules.some((row) => normalizeGuid(row[i.candidate]).toLowerCase() !== id ||
            !isKnownScheduleState(row) || isActiveSchedule(row) ||
            row[i.status] === SCHEDULE_STATUS.proposed)) {
        throw new Error("SCHEDULING_PAGE_CONTEXT_INVALID");
      }
      const navigation = xrm().Navigation;
      if (!navigation || typeof navigation.navigateTo !== "function") {
        throw new Error("SCHEDULING_PAGE_NAVIGATION_UNAVAILABLE");
      }
      saveSchedulingReturnState(id);
      await navigation.navigateTo({
        pageType: "custom",
        name: "os_atsugground1availability_4d2f7",
        entityName: c.logicalName,
        recordId: id
      }, { target: 1 });
    } catch (error) {
      logSafeFailure("SCHEDULING_PAGE_OPEN_FAILED", error);
      clearSchedulingReturnState();
      showNotice("Scheduling could not be opened. Reload the Candidate details and verify the current schedule.", true);
    } finally {
      setBusy(false);
    }
  }

  function saveSchedulingReturnState(candidateId) {
    try {
      const store = window.sessionStorage;
      if (!store) return;
      store.setItem(SCHEDULING_RETURN_STATE_KEY, JSON.stringify({
        candidateId,
        search: $("candidate-search").value.trim().slice(0, 100),
        status: $("candidate-status-filter").value,
        savedAt: Date.now()
      }));
    } catch (error) {
      // Return-state is a convenience only; scheduling must still open without it.
    }
  }

  function clearSchedulingReturnState() {
    try {
      if (window.sessionStorage) window.sessionStorage.removeItem(SCHEDULING_RETURN_STATE_KEY);
    } catch (error) {
      // Nothing to clear when browser storage is unavailable.
    }
  }

  function takeSchedulingReturnState() {
    try {
      const store = window.sessionStorage;
      const raw = store && store.getItem(SCHEDULING_RETURN_STATE_KEY);
      if (!raw) return null;
      store.removeItem(SCHEDULING_RETURN_STATE_KEY);
      const state = JSON.parse(raw);
      if (!state || typeof state.candidateId !== "string" ||
          !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(state.candidateId) ||
          typeof state.savedAt !== "number" || Date.now() - state.savedAt > SCHEDULING_RETURN_STATE_TTL_MS ||
          typeof state.search !== "string" || typeof state.status !== "string") return null;
      return state;
    } catch (error) {
      return null;
    }
  }

  async function restoreSchedulingReturnState() {
    const state = takeSchedulingReturnState();
    if (!state || !workspaceReady) return;
    try {
      const statusFilter = $("candidate-status-filter");
      const filterChanged = state.search !== $("candidate-search").value.trim() ||
        state.status !== statusFilter.value;
      if (filterChanged) {
        $("candidate-search").value = state.search;
        if ([...statusFilter.options].some((option) => option.value === state.status)) {
          statusFilter.value = state.status;
        }
        await refreshCandidates({ resetPage: true });
      }
      await openCandidate(state.candidateId);
    } catch (error) {
      logSafeFailure("SCHEDULING_RETURN_RESTORE_FAILED", error);
    }
  }

  function showSchedulingPanel(mode = "new") {
    if (busy || !selectedCandidate) return;
    if (mode === "reschedule" ? !canRescheduleSchedule() :
        selectedCandidate[TABLES.candidate.status] !== STATUS.waitingManualScheduling ||
        !isCandidateAllowedByDataMode(selectedCandidate) ||
        scheduleRows.filter(isActiveSchedule).length > 0) {
      showNotice(mode === "reschedule"
        ? "Reschedule Round 1 requires exactly one active, pending Round 1 schedule."
        : "Schedule Round 1 is available only in Waiting Manual Scheduling with no active schedule.", true);
      return;
    }
    if (scheduleRetryBlockedCandidateId === selectedCandidate[TABLES.candidate.id]) {
      showNotice("A previous Round 1 schedule submission needs reconciliation. Refresh or reload before trying again.", true);
      return;
    }
    if (SCHEDULING_CUSTOM_PAGE_ENABLED && mode === "new" && !proposedSchedule &&
        referenceMode === "NORMAL" && !environmentPolicy.syntheticDataOnly) {
      void openSchedulingCustomPage();
      return;
    }
    scheduleMode = mode === "reschedule"
      ? "reschedule"
      : (proposedSchedule ? "promote" : "new");
    $("scheduling-form").reset();
    configureSchedulingAvailability();
    if (scheduleMode === "reschedule" && !isDevFallbackEnabled()) {
      $("scheduling-method").value = "manual";
      $("scheduling-method-field").hidden = true;
      round1SchedulingMethodChanged();
      $("scheduling-dev-note").textContent =
        "Proposes a replacement schedule only. No calendar availability check or booking is performed.";
    }
    $("scheduling-reason").required = scheduleMode === "reschedule";
    $("scheduling-reason-field").hidden = scheduleMode !== "reschedule";
    $("scheduling-heading").textContent = scheduleMode === "reschedule"
      ? "Reschedule Round 1"
      : scheduleMode === "promote"
        ? "Confirm Proposed Round 1 Schedule"
        : "Schedule Round 1";
    $("scheduling-candidate").value =
      `${selectedCandidate[TABLES.candidate.number] || ""} ${selectedCandidate[TABLES.candidate.name] || ""}`.trim();
    $("scheduling-panel").hidden = false;
    $("cancellation-panel").hidden = true;
    setBusy(false);
    $("scheduling-panel").scrollIntoView({ behavior: "smooth", block: "center" });
    $(requiresTrustedScheduleAvailability() ? "scheduling-location" : "scheduling-ta").focus();
    if (requiresTrustedScheduleAvailability() && scheduleMode !== "reschedule") void loadRound1SchedulingCapabilities();
    if (scheduleMode === "new" && typeof loadRound1BookingCapabilities === "function") {
      void loadRound1BookingCapabilities();
    }
  }

  function showCancellationPanel() {
    if (busy || !canManageSchedule()) {
      showNotice("Cancel Round 1 requires exactly one active, pending Round 1 schedule.", true);
      return;
    }
    $("cancellation-form").reset();
    $("cancellation-panel").hidden = false;
    $("scheduling-panel").hidden = true;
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
      resultRetryBlockedCandidateId !== selectedCandidate[TABLES.candidate.id]);
  }

  async function showInterviewResultPanel() {
    if (busy || !canRecordInterviewResult()) return;
    observedResultSchedule = null;
    const candidate = selectedCandidate;
    const schedule = selectedSchedule;
    let candidateId, scheduleId;
    try {
      candidateId = normalizeGuid(candidate[TABLES.candidate.id]).toLowerCase();
      scheduleId = normalizeGuid(schedule[TABLES.interview.id]).toLowerCase();
    } catch {
      showNotice("Result unavailable. Refresh the Candidate and Schedule before recording a result.", true);
      return;
    }
    const etag = typeof schedule["@odata.etag"] === "string"
      ? /^W\/"([0-9]+)"$/.exec(schedule["@odata.etag"]) : null;
    if (!etag) {
      showNotice("Result unavailable. Refresh the Candidate and Schedule before recording a result.", true);
      return;
    }
    setBusy(true);
    try {
      const observed = await sendObservedScheduleV2("os_sr_obsread2", { CandidateId: candidateId });
      if (selectedCandidate !== candidate || selectedSchedule !== schedule || !canRecordInterviewResult() ||
          !observed || observed.ResultCode !== "Observed" ||
          normalizeGuid(observed.CandidateId).toLowerCase() !== candidateId ||
          normalizeGuid(observed.ScheduleId).toLowerCase() !== scheduleId ||
          typeof observed.ScheduleVersion !== "string" || observed.ScheduleVersion !== etag[1]) {
        throw new Error("OBSERVED_SCHEDULE_CHANGED");
      }
      observedResultSchedule = { candidate, schedule, candidateId, scheduleId, version: observed.ScheduleVersion };
    } catch (error) {
      logSafeFailure("OBSERVED_SCHEDULE_READ_FAILED", error);
      showNotice("Result unavailable. Refresh and reconcile the Candidate and Schedule before recording a result.", true);
      return;
    } finally {
      setBusy(false);
    }
    $("interview-result-form").reset();
    $("interview-result-candidate").textContent =
      `${selectedCandidate[TABLES.candidate.number] || ""} ${selectedCandidate[TABLES.candidate.name] || ""}`.trim();
    $("interview-result-panel").hidden = false;
    $("interview-result-panel").scrollIntoView({ behavior: "smooth", block: "center" });
    $("interview-result-choice").focus();
  }

  async function showReschedulePanel() {
    if (isDevFallbackEnabled()) return showSchedulingPanel("reschedule");
    if (busy || !canRescheduleSchedule() ||
        scheduleRetryBlockedCandidateId === selectedCandidate[TABLES.candidate.id]) return;
    observedReschedule = null;
    const candidate = selectedCandidate;
    const schedule = selectedSchedule;
    try {
      const candidateId = normalizeGuid(candidate[TABLES.candidate.id]).toLowerCase();
      const scheduleId = normalizeGuid(schedule[TABLES.interview.id]).toLowerCase();
      const etag = typeof schedule["@odata.etag"] === "string"
        ? /^W\/"([0-9]+)"$/.exec(schedule["@odata.etag"]) : null;
      if (!etag) throw new Error("OBSERVED_SCHEDULE_CHANGED");
      setBusy(true);
      const observed = await sendObservedScheduleV2("os_sr_obsread2", { CandidateId: candidateId });
      if (selectedCandidate !== candidate || selectedSchedule !== schedule || !canRescheduleSchedule() ||
          !observed || observed.ResultCode !== "Observed" ||
          normalizeGuid(observed.CandidateId).toLowerCase() !== candidateId ||
          normalizeGuid(observed.ScheduleId).toLowerCase() !== scheduleId ||
          typeof observed.ScheduleVersion !== "string" || observed.ScheduleVersion !== etag[1])
        throw new Error("OBSERVED_SCHEDULE_CHANGED");
      observedReschedule = { candidate, schedule, candidateId, scheduleId, version: observed.ScheduleVersion };
    } catch (error) {
      logSafeFailure("OBSERVED_SCHEDULE_READ_FAILED", error);
      showNotice("Reschedule unavailable. Refresh and reconcile the Candidate and Schedule before rescheduling.", true);
      return;
    } finally {
      setBusy(false);
    }
    showSchedulingPanel("reschedule");
  }

  async function rescheduleThroughObservedV2() {
    if (busy || !selectedCandidate || !canRescheduleSchedule()) return;
    const observed = observedReschedule;
    if (!observed || observed.candidate !== selectedCandidate || observed.schedule !== selectedSchedule ||
        normalizeGuid(selectedCandidate[TABLES.candidate.id]).toLowerCase() !== observed.candidateId ||
        normalizeGuid(selectedSchedule[TABLES.interview.id]).toLowerCase() !== observed.scheduleId ||
        selectedSchedule["@odata.etag"] !== `W/"${observed.version}"` ||
        scheduleRetryBlockedCandidateId === selectedCandidate[TABLES.candidate.id]) {
      showNotice("Reschedule unavailable. Refresh the Candidate and Schedule before rescheduling.", true);
      return;
    }
    const reason = $("scheduling-reason").value.trim();
    let selection;
    try { selection = manualRound1Selection(); }
    catch (error) {
      showNotice("Enter a valid future replacement schedule and active references.", true);
      return;
    }
    if (!reason) {
      showNotice("Enter a Reschedule Reason.", true);
      return;
    }
    if (selection.startUtc.slice(0, 10) !== selection.endUtc.slice(0, 10)) {
      showNotice("The replacement interval must start and end on the same UTC date.", true);
      return;
    }
    const notes = $("scheduling-notes").value.trim() || undefined;
    const correlationId = newCorrelationId();
    let submitted = false;
    setBusy(true);
    try {
      const ta = await getActiveReference("os_sr_ta", selection.taId);
      const location = await getActiveReference("os_sr_loc", selection.roomId);
      if (selectedCandidate !== observed.candidate || selectedSchedule !== observed.schedule ||
          !canRescheduleSchedule() || selectedSchedule["@odata.etag"] !== `W/"${observed.version}"`)
        throw new Error("OBSERVED_SCHEDULE_CHANGED");
      const response = await sendObservedScheduleV2("os_sr_obsact2", {
        ActionType: "RequestReschedule", CorrelationId: correlationId,
        CandidateId: observed.candidateId, ExpectedStatus: STATUS.round1Scheduled,
        ScheduleId: observed.scheduleId, ScheduleVersion: observed.version,
        Reason: reason, InterviewerId: ta.id, LocationId: location.id,
        StartAt: selection.startUtc, EndAt: selection.endUtc,
        Notes: notes
      }, () => { submitted = true; });
      if (!response || !["Applied", "DuplicateReplay"].includes(response.ResultCode) ||
          normalizeGuid(response.CandidateId).toLowerCase() !== observed.candidateId ||
          normalizeGuid(response.ScheduleId).toLowerCase() !== observed.scheduleId ||
          normalizeGuid(response.CorrelationId).toLowerCase() !== correlationId.toLowerCase() ||
          Number(response.PreviousStatus) !== STATUS.round1Scheduled)
        throw new Error("CANDIDATE_CORE_RESULT_INVALID");
      normalizeGuid(response.HistoryId);
      assertCandidateCoreStatus(response, STATUS.needCall);
      observedReschedule = null;
      $("scheduling-form").reset();
      $("scheduling-panel").hidden = true;
      scheduleMode = "new";
      await refreshCoreCandidate(observed.candidateId);
      showNotice("Reschedule saved. The previous Schedule is Superseded, the replacement is Proposed, and the Candidate returned to Need Call Candidate.");
    } catch (error) {
      observedReschedule = null;
      if (submitted) scheduleRetryBlockedCandidateId = observed.candidateId;
      await reportCandidateCoreFailure("RequestReschedule", observed.candidateId, error, "", correlationId);
    } finally {
      setBusy(false);
    }
  }

  async function recordInterviewResultThroughCore(event) {
    event.preventDefault();
    if (busy || !selectedCandidate || !canRecordInterviewResult()) return;
    hideNotice();
    const c = TABLES.candidate;
    const candidateId = normalizeGuid(selectedCandidate[c.id]);
    const observed = observedResultSchedule;
    if (!observed || observed.candidate !== selectedCandidate || observed.schedule !== selectedSchedule ||
        observed.candidateId !== candidateId.toLowerCase() ||
        normalizeGuid(selectedSchedule[TABLES.interview.id]).toLowerCase() !== observed.scheduleId ||
        selectedSchedule["@odata.etag"] !== `W/"${observed.version}"`) {
      showNotice("Result unavailable. Refresh the Candidate and Schedule before recording a result.", true);
      return;
    }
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
    setBusy(true);
    const correlationId = newCorrelationId();
    let submitted = false;
    try {
      const response = await sendObservedScheduleV2("os_sr_obsact2", {
        ActionType: action, CorrelationId: correlationId,
        CandidateId: candidateId,
        ExpectedStatus: STATUS.round1Scheduled,
        ScheduleId: observed.scheduleId, ScheduleVersion: observed.version,
        ResultNotes: $("interview-result-notes").value.trim() || undefined
      }, () => { submitted = true; });
      if (!response || !["Applied", "DuplicateReplay"].includes(response.ResultCode) ||
          normalizeGuid(response.CandidateId).toLowerCase() !== observed.candidateId ||
          normalizeGuid(response.ScheduleId).toLowerCase() !== observed.scheduleId ||
          normalizeGuid(response.CorrelationId).toLowerCase() !== correlationId.toLowerCase() ||
          Number(response.PreviousStatus) !== STATUS.round1Scheduled)
        throw new Error("CANDIDATE_CORE_RESULT_INVALID");
      normalizeGuid(response.HistoryId);
      assertCandidateCoreStatus(response, expectedStatus);
      observedResultSchedule = null;
      $("interview-result-form").reset();
      $("interview-result-panel").hidden = true;
      await refreshCoreCandidate(candidateId);
      showNotice(result === INTERVIEW_RESULT.pass
        ? "Round 1 result saved: Pass. Candidate moved to Offer Extended."
        : "Round 1 result saved: Fail. Candidate moved to Candidate Failed.");
    } catch (error) {
      observedResultSchedule = null;
      if (submitted) resultRetryBlockedCandidateId = candidateId;
      await reportCandidateCoreFailure(action, candidateId, error, "", correlationId);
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
      await refreshCandidates();
      if (!(await openCandidate(candidateId))) {
        throw new Error("DEV_DIRECT_WRITE_INTERVIEW_RESULT_DETAIL_REFRESH_FAILED");
      }
      showNotice(result === INTERVIEW_RESULT.pass
        ? "Round 1 result saved: Pass. Candidate moved to Offer Extended."
        : "Round 1 result saved: Fail. Candidate moved to Candidate Failed.");
    } catch (error) {
      logSafeFailure(`DEV_DIRECT_WRITE_${category}`, error);
      if (resultUpdateAttempted) resultRetryBlockedCandidateId = candidateId;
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

  async function saveNormalRound1Schedule() {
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
        scheduleRetryBlockedCandidateId === selectedCandidate[TABLES.candidate.id]) {
      showNotice("Schedule not saved. Select a current verified Room + TA slot, or explicitly choose authorized Manual Scheduling with valid times.", true);
      return;
    }
    const action = manual ? "RecordManualRound1Schedule" : "MarkRound1Scheduled";
    if (!manual) {
      const selectedStart = slot.startUtc;
      const selectedEnd = slot.endUtc;
      const refreshedEvidence = await checkRound1Availability(true);
      const refreshedInterval = refreshedEvidence ? selectedVerifiedRound1Slot() : null;
      slot = refreshedInterval && refreshedInterval.startUtc === selectedStart &&
        refreshedInterval.endUtc === selectedEnd ? refreshedInterval : null;
      if (!slot) {
        showNotice("Schedule not saved. The exact selected interval is no longer verified free; choose another interval.", true);
        return;
      }
    }
    const timeWindow = manual ? selection : slot;
    const notes = manual ? $("scheduling-notes").value : $("scheduling-notes").value.trim();
    const correlationId = manual ? newCorrelationId() : round1Availability.evidence.queryId;
    let submitted = false;
    let confirmed = false;
    hideNotice();
    setBusy(true);
    try {
      await Promise.all([
        getActiveReference("os_sr_ta", selection.taId),
        getActiveReference("os_sr_loc", selection.roomId)
      ]);
      if (manual) {
        const current = manualRound1Selection();
        if (!isManualRound1Scheduling() || ["candidateId", "roomId", "taId", "date", "startUtc", "endUtc"]
            .some((key) => current[key] !== selection[key])) throw new Error("MANUAL_SCHEDULE_SELECTION_CHANGED");
      } else {
        const currentSlot = selectedVerifiedRound1Slot();
        if (isManualRound1Scheduling() || !currentSlot ||
            currentSlot.startUtc !== slot.startUtc || currentSlot.endUtc !== slot.endUtc ||
            currentSlot.evidenceCorrelationId !== slot.evidenceCorrelationId)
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
      $("scheduling-form").reset();
      $("scheduling-panel").hidden = true;
      scheduleMode = "new";
      showNotice(manual
        ? "Manual Scheduling \u2014 availability not checked. Round 1 Scheduled in ATSugg only; no Outlook meeting or invitation was created."
        : "Round 1 Scheduled. ATSugg record saved; no Outlook meeting or invitation was created.");
    } catch (error) {
      if (submitted) scheduleRetryBlockedCandidateId = selection.candidateId;
      await reportCandidateCoreFailure(action, selection.candidateId, error,
        submitted ? "Schedule persistence or refresh could not be confirmed. Reconcile the current Schedule and Status History before retrying."
          : "Schedule was not submitted. Review the selection, active references and application authorization before trying again.",
        correlationId);
    } finally {
      setBusy(false);
    }
    if (confirmed) {
      setBusy(true);
      try {
        await xrm().Navigation.openAlertDialog({ text: "Schedule saved successfully." });
      } catch (error) {
        logSafeFailure("SCHEDULE_SUCCESS_DIALOG_FAILED", error);
        showNotice("Schedule saved successfully, but the success dialog could not be displayed.", true);
      } finally {
        setBusy(false);
      }
    }
  }

  async function createScheduleThroughCore(event) {
    event.preventDefault();
    if (busy || !selectedCandidate) return;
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
    const start = localDateTime($("scheduling-date").value, $("scheduling-time").value);
    const end = localDateTime($("scheduling-date").value, $("scheduling-end-time").value);
    if (!start || !end || start.getTime() <= Date.now() || end <= start) {
      showNotice("Choose a future date and an End Time later than the Start Time on the same date.", true);
      return;
    }
    let action = "MarkRound1Scheduled";
    let expectedStatus = STATUS.round1Scheduled;
    const inputs = {};
    if (scheduleMode === "reschedule") {
      const reason = $("scheduling-reason").value.trim();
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
      const ta = await getActiveReference("os_sr_ta", $("scheduling-ta").value);
      const location = await getActiveReference("os_sr_loc", $("scheduling-location").value);
      inputs.InterviewerId = ta.id;
      inputs.LocationId = location.id;
      inputs.StartAt = start.toISOString();
      inputs.EndAt = end.toISOString();
      inputs.Notes = $("scheduling-notes").value.trim() || undefined;
      const { result } = await invokeCandidateCore(action, {
        CandidateId: candidateId,
        ExpectedStatus: selectedCandidate[c.status],
        ...inputs
      });
      assertCandidateCoreStatus(result, expectedStatus);
      $("scheduling-form").reset();
      $("scheduling-panel").hidden = true;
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
    if (selectedRound1InterviewType() !== "offline") {
      event.preventDefault();
      showNotice("Schedule not saved. Online scheduling is disabled until its data-model and authorized booking contracts are approved.", true);
      return;
    }
    if (scheduleMode === "reschedule" && !isDevFallbackEnabled()) {
      event.preventDefault();
      return rescheduleThroughObservedV2();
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
    const start = localDateTime($("scheduling-date").value, $("scheduling-time").value);
    const end = localDateTime($("scheduling-date").value, $("scheduling-end-time").value);
    if (!start || !end || start.getTime() <= Date.now() || end <= start) {
      showNotice("Choose a future date and an End Time later than the Start Time on the same date.", true);
      return;
    }
    if (selectedSchedule || scheduleRetryBlockedCandidateId === candidateId) {
      showNotice("A previous Round 1 schedule submission needs reconciliation. Refresh or reload before trying again.", true);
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
      const ta = await getActiveReference("os_sr_ta", $("scheduling-ta").value);
      const location = await getActiveReference("os_sr_loc", $("scheduling-location").value);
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
      const notes = $("scheduling-notes").value.trim();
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
      $("scheduling-form").reset();
      $("scheduling-panel").hidden = true;
      await refreshCandidates();
      if (!(await openCandidate(candidateId))) {
        throw new Error("DEV_DIRECT_WRITE_SCHEDULE_DETAIL_REFRESH_FAILED");
      }
      showNotice(scheduleMode === "promote"
        ? "Proposed Round 1 schedule confirmed and Candidate moved to Round 1 Scheduled."
        : "Round 1 schedule saved and Candidate moved to Round 1 Scheduled.");
    } catch (error) {
      logSafeFailure(`DEV_DIRECT_WRITE_${category}`, error);
      if (scheduleCreateAttempted) scheduleRetryBlockedCandidateId = candidateId;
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
    const reason = $("scheduling-reason").value.trim();
    const start = localDateTime($("scheduling-date").value, $("scheduling-time").value);
    const end = localDateTime($("scheduling-date").value, $("scheduling-end-time").value);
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

      const ta = await getActiveReference("os_sr_ta", $("scheduling-ta").value);
      const location = await getActiveReference("os_sr_loc", $("scheduling-location").value);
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
      const notes = $("scheduling-notes").value.trim();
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
      $("scheduling-form").reset();
      $("scheduling-panel").hidden = true;
      scheduleMode = "new";
      await refreshCandidates();
      if (!(await openCandidate(candidateId))) {
        throw new Error("DEV_DIRECT_WRITE_RESCHEDULE_DETAIL_REFRESH_FAILED");
      }
      showNotice("Round 1 rescheduled. The previous schedule is preserved as Superseded, the replacement is Proposed, and the Candidate returned to Need Call Candidate.");
    } catch (error) {
      logSafeFailure(`DEV_DIRECT_WRITE_${category}`, error);
      if (scheduleUpdateAttempted || proposalCreateAttempted) {
        scheduleRetryBlockedCandidateId = candidateId;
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
      await refreshCandidates();
      if (!(await openCandidate(candidateId))) {
        throw new Error("DEV_DIRECT_WRITE_CANCELLATION_DETAIL_REFRESH_FAILED");
      }
      showNotice("Round 1 schedule cancelled and preserved. Candidate returned to Need Call Candidate.");
    } catch (error) {
      logSafeFailure(`DEV_DIRECT_WRITE_${category}`, error);
      if (scheduleUpdateAttempted) scheduleRetryBlockedCandidateId = candidateId;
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
    if (await openCandidate(candidate[TABLES.candidate.id])) {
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
      $("booking-room").replaceChildren(...Array.from($("scheduling-location").options,
        (option) => option.cloneNode(true)));
      updateBookingContextControls();
      $("booking-context").showModal();
    } catch (error) {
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
    if (busy || $("candidate-create-panel").hidden || $("create-button").disabled) return;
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
      const { result } = await invokeCandidateCore("CreateCandidate", inputs, correlationId);
      candidateId = normalizeGuid(result.CreatedCandidateId);
      if (typeof result.CandidateNumber !== "string" ||
          !result.CandidateNumber.trim() || result.CandidateNumber.length > 100) {
        throw new Error("CANDIDATE_CORE_CREATE_RESPONSE_INVALID");
      }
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
    if (busy || $("candidate-create-panel").hidden || $("create-button").disabled) return;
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
      returnToCandidateList();
      $("candidate-search").value = "";
      $("candidate-status-filter").value = "";
      category = "CANDIDATE_LIST_REFRESH_FAILED";
      await refreshCandidates();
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
        ? "Candidate was created, but readback failed. Refresh to reconcile before trying again."
        : failureMessage(category, candidateCreated);
      showNotice(reconciled ? message : `${message} Reconciliation did not fully complete.`, true);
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
      $("call-notes").value = "";
      category = "CANDIDATE_LIST_REFRESH_FAILED";
      await refreshCandidates();
      category = "CANDIDATE_DETAIL_READ_FAILED";
      if (!(await openCandidate(candidateId))) {
        throw new Error("DEV_DIRECT_WRITE_CANDIDATE_DETAIL_READ_FAILED");
      }
      showNotice(outcome === OUTCOME.answered && previousStatus !== STATUS.needCall
        ? "Call recorded. Candidate status was preserved because it was not Need Call Candidate."
        : "Call recorded successfully.");
    } catch (error) {
      logSafeFailure(`DEV_DIRECT_WRITE_${category}`, error);
      const reconciled = await reconcileAfterFailure(candidateId);
      const partial = callCreated || statusUpdated;
      const message = failureMessage(category, partial);
      showNotice(reconciled ? message : `${message} Reconciliation did not fully complete.`, true);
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
      await refreshCandidates();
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

  function bindEvents() {
    bindRound1BookingEvents();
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
      const button = $(buttonId);
      const form = $(formId);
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
    $("scheduling-form").addEventListener("submit", createSchedule);
    for (const id of ["scheduling-interview-type-online", "scheduling-interview-type-offline"]) {
      $(id).addEventListener("change", round1InterviewTypeChanged);
    }
    for (const id of ["scheduling-location", "scheduling-date", "scheduling-ta"]) {
      $(id).addEventListener("input", round1SelectionChanged);
      $(id).addEventListener("change", round1SelectionChanged);
    }
    $("scheduling-method").addEventListener("change", round1SchedulingMethodChanged);
    $("scheduling-time-selection-mode").addEventListener("change", round1TimeSelectionModeChanged);
    for (const id of ["scheduling-time", "scheduling-end-time"]) {
      $(id).addEventListener("input", round1TimeInputChanged);
      $(id).addEventListener("change", round1TimeInputChanged);
    }
    $("scheduling-duration").addEventListener("change", () => {
      const duration = round1DurationMinutes();
      $("scheduling-custom-duration-field").hidden = $("scheduling-duration").value !== "custom";
      $("scheduling-custom-duration").required = $("scheduling-duration").value === "custom";
      $("scheduling-custom-duration").disabled = busy || $("scheduling-duration").value !== "custom";
      if (duration && $("scheduling-time").value) {
        const start = new Date(`${$("scheduling-date").value}T${$("scheduling-time").value}:00+07:00`);
        $("scheduling-end-time").value = round1LocalTime(new Date(start.getTime() + duration * 60000).toISOString());
      }
      renderRound1SlotGrid();
      round1TimeInputChanged();
    });
    $("scheduling-custom-duration").addEventListener("input", () => {
      renderRound1SlotGrid();
      updateRound1AvailabilityControls();
    });
    for (const id of ["scheduling-reason"]) {
      $(id).addEventListener("input", updateRound1AvailabilityControls);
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
      if (busy || (delta < 0 && candidatePageNumber <= 1) ||
          (delta > 0 && !candidateHasNextPage)) return;
      const previousPage = candidatePageNumber;
      candidatePageNumber += delta;
      try {
        await refreshCandidates();
      } catch (error) {
        candidatePageNumber = previousPage;
        updateCandidatePagination();
        logSafeFailure("CANDIDATE_LIST_PAGE_FAILED", error);
        showNotice("Candidate list page could not be loaded.", true);
      }
    };
    $("candidate-previous-page").addEventListener("click", () => changeCandidatePage(-1));
    $("candidate-next-page").addEventListener("click", () => changeCandidatePage(1));
    $("refresh-button").addEventListener("click", async () => {
      hideNotice();
      try {
        await refreshCandidates();
        if (selectedCandidate) await openCandidate(selectedCandidate[TABLES.candidate.id]);
      } catch {
        showNotice("Candidate list could not be refreshed.", true);
      }
    });
    $("close-detail").addEventListener("click", () => {
      activityGeneration++;
      $("candidate-list-panel").hidden = false;
      $("open-create-candidate").hidden = false;
      $("detail-panel").hidden = true;
      $("call-entry-panel").hidden = true;
      $("edit-candidate-panel").hidden = true;
      $("waiting-status-button").hidden = true;
      $("schedule-round1-button").hidden = true;
      $("record-interview-result-button").hidden = true;
      $("reschedule-round1-button").hidden = true;
      $("cancel-round1-button").hidden = true;
      $("scheduling-panel").hidden = true;
      $("cancellation-panel").hidden = true;
      $("interview-result-panel").hidden = true;
      $("detail-panel").dataset.stage = "";
      selectedCandidate = null;
      selectedSchedule = null;
      renderCandidateRows(currentRows);
    });
    $("waiting-status-button").addEventListener("click", moveToWaitingManualScheduling);
    $("schedule-round1-button").addEventListener("click", () => showSchedulingPanel("new"));
    $("record-interview-result-button").addEventListener("click", showInterviewResultPanel);
    $("reschedule-round1-button").addEventListener("click", () => { void showReschedulePanel(); });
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
    await restoreSchedulingReturnState();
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
      const row = document.createElement("tr");
      const cell = appendCell(row, "Candidate data is unavailable.");
      cell.colSpan = 11;
      cell.className = "empty";
      $("candidate-rows").replaceChildren(row);
    }
  }

  document.addEventListener("DOMContentLoaded", initialize);
})();
