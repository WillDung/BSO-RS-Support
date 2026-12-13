#requires -Version 7.4
[CmdletBinding()]
param([string]$HistoricalPaginationArtifactPath)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$webRoot = Join-Path $root 'solutions\CandidateConsole\WebResources\os_\bso'
$htmlPath = Join-Path $webRoot 'candidate-console.html'
$scriptPath = Join-Path $webRoot 'candidate-console.js'
$configurationPath = Join-Path $webRoot 'candidate-console-environment.js'
$policyPath = Join-Path $webRoot 'candidate-console-policy.js'
$stylePath = Join-Path $webRoot 'candidate-console.css'
$html = Get-Content -LiteralPath $htmlPath -Raw
$script = Get-Content -LiteralPath $scriptPath -Raw
$configuration = Get-Content -LiteralPath $configurationPath -Raw
$policy = Get-Content -LiteralPath $policyPath -Raw
$style = Get-Content -LiteralPath $stylePath -Raw
$passed = 0

function Assert-Test {
    param([bool]$Condition, [string]$Name)
    if (-not $Condition) { throw "FAIL: $Name" }
    $script:passed++
}

Assert-Test ($html.Contains('id="workflow-path-badge"') -and
    $html.Contains('id="environment-mode-badge"') -and
    $html.Contains('id="real-data-badge"') -and
    $html.Contains('CANDIDATE CORE PATH') -and
    -not $html.Contains('PROTECTCANDIDATECORE') -and
    -not $script.Contains('PROTECTCANDIDATECORE')) 'Default to the Candidate Core path without the obsolete ProtectCandidateCore diagnostic'
Assert-Test (-not $html.Contains('REAL-DATA MODE') -and -not $script.Contains('REAL-DATA MODE') -and
    -not $script.Contains('REAL DATA NOT APPROVED') -and
    $script.Contains('? environmentPolicy.mode') -and
    $script.Contains('"PRODUCTION CONFIGURATION"') -and
    $script.Contains('"SYNTHETIC DATA ONLY"')) 'Label the environment mode neutrally without implying real-data authorization'
Assert-Test (-not $html.Contains('id="dev-fallback-control"') -and
    -not $html.Contains('id="dev-fallback-toggle"') -and
    $script -match 'function isDevFallbackEnabled\(\) \{\r?\n\s+return false;\r?\n\s+\}') `
    'Keep DEV direct writes unavailable from the owner-facing Console'
Assert-Test ($script -match 'function isDevConfiguration\(\) \{\r?\n\s+return isCandidateCoreEnabled\(\) && environmentPolicy\.mode === "DEV";\r?\n\s+\}\r?\n\r?\n\s+function isDevFallbackEnabled\(\)') `
    'Keep workflow path selection in the outer console scope'
Assert-Test ($configuration.Contains('mode: "UNCONFIGURED"') -and
    $configuration.Contains('candidateCoreEnabled: false') -and
    $configuration.Contains('devDirectWriteFallbackEnabled: false') -and
    $policy.Contains('actualUrl.origin.toLowerCase()') -and
    $policy.Contains('runtime.organizationId') -and
    $policy.Contains('directWriteFallbackAvailable: candidateOperationMode !== "SingleUserDev"') -and
    $policy.Contains('mode === "DEV" && configuration.devDirectWriteFallbackEnabled')) `
    'Fail closed on unconfigured settings, verify runtime identity, and make fallback DEV-only'
Assert-Test ($html.IndexOf('candidate-console-environment.js') -ge 0 -and
    $html.IndexOf('candidate-console-policy.js') -gt $html.IndexOf('candidate-console-environment.js') -and
    $html.IndexOf('candidate-console.js') -gt $html.IndexOf('candidate-console-policy.js') -and
    -not $script.Contains('DEV_ORIGIN') -and
    -not $configuration.Contains('crm4.dynamics.com')) `
    'Load environment configuration and policy before the console without embedding an environment URL'
Assert-Test ($script.Contains('fetch("/api/data/v9.2/os_sr_cact"') -and
    $script.Contains('credentials: "same-origin"') -and
    $script.Contains('const body = JSON.stringify(request);') -and
    $script.Contains('      body') -and
    $script.Contains('c.correlation')) 'Call the fixed Candidate Core API with a same-origin JSON request and resolve CreateCandidate by its correlation'
$coreInvokeStart = $script.IndexOf('async function sendCandidateCoreRequest')
$coreInvokeEnd = $script.IndexOf('async function invokeCandidateCore', $coreInvokeStart)
$coreInvoke = $script.Substring($coreInvokeStart, $coreInvokeEnd - $coreInvokeStart)
Assert-Test ($coreInvoke.Contains('const parameterNames = Object.keys(request);') -and
    $coreInvoke.Contains('CORE_API_ACTIONS.has(action)') -and
    $coreInvoke.Contains('CORE_API_PARAMETER_NAMES.has(name)') -and
    $coreInvoke.Contains('const request = { ...values, ActionType: action, CorrelationId: correlationId };')) `
    'Allow only supported actions and declared request fields; keep caller values from overriding action identity'
Assert-Test ($coreInvoke.Contains('CANDIDATE_CORE_OPERATION_REJECTED:') -and
    $coreInvoke.Contains('CREATE_CANDIDATE:)?(INPUT_VALIDATION|AUTHORIZATION|REFERENCE_VALIDATION|RECEIPT_READ|CANDIDATE_CREATE|CANDIDATE_READBACK|RECEIPT_CREATE') -and
    $coreInvoke.Contains('error.operationFailure =') -and
    $script.Contains('CANDIDATE_CORE_${action}_FAILED') -and
    -not $coreInvoke.Contains('console.error(errorMessage)')) `
    'Expose only allowlisted Candidate Core stage/code diagnostics and never log raw server error text'
foreach ($action in @(
    'CreateCandidate', 'UpdateCandidate', 'RecordCall', 'ProceedToScheduling', 'MarkRound1Scheduled',
    'RecordPass', 'RecordFail', 'RequestReschedule', 'CancelRound1'
)) {
    Assert-Test ($script.Contains("invokeCandidateCore(`"$action`"") -or
        $script.Contains("invokeCandidateCore(action")) "Route $action through Candidate Core"
}
Assert-Test ($script.Contains('if (!isDevFallbackEnabled()) return createCandidateThroughCore(event);') -and
    $script.Contains('if (!isDevFallbackEnabled()) return recordCallThroughCore(event);') -and
    $script.Contains('if (!isDevFallbackEnabled()) return createScheduleThroughCore(event);') -and
    $script.Contains('if (!isDevFallbackEnabled()) return cancelRound1ThroughCore(event);') -and
    $script.Contains('function isDevConfiguration()') -and
    $script.Contains('if (!isDevConfiguration())')) `
    'Never auto-fallback from Candidate Core; enable the retained direct-write path only by explicit DEV switch'
Assert-Test ($script.Contains('const forceSubmit = (buttonId, formId) => {') -and
    $script.Contains('form.requestSubmit();') -and
    $script.Contains('forceSubmit("create-button", "candidate-form");') -and
    $script.Contains('forceSubmit("save-candidate-profile", "edit-candidate-form");') -and
    $script.Contains('forceSubmit("submit-call", "call-form");') -and
    $script.Contains('forceSubmit("save-schedule", "scheduling-form");') -and
    $script.Contains('forceSubmit("confirm-cancellation", "cancellation-form");') -and
    $script.Contains('forceSubmit("save-interview-result", "interview-result-form");')) `
    'Force submit action buttons through requestSubmit so UCI click handling always reaches form submit handlers'
Assert-Test ($html.Contains('id="candidate-search"') -and
    $script.Contains('candidate[TABLES.candidate.number]') -and
    $script.Contains('candidate[TABLES.candidate.name]') -and
    $script.Contains('candidate[TABLES.candidate.email]')) 'Search by Candidate Number, Name, and Email'
Assert-Test ($html.Contains('id="candidate-status-filter"') -and
    $script.Contains('candidateServerFilter(searchText, statusFilter)') -and
    $script.Contains('candidateServerFilter') -and
    $script.Contains('STATUS.offerExtended') -and
    $script.Contains('STATUS.candidateFailed')) 'Apply All, Active, and status filters on the server'
Assert-Test ($script.Contains('const CANDIDATE_PAGE_SIZE = 10;') -and
    $script.Contains('Prefer: `odata.maxpagesize=${CANDIDATE_PAGE_SIZE}`') -and
    $script.Contains('`createdon desc,${filterAttribute(c.id)} asc`') -and
    $script.Contains('data["@odata.nextLink"]') -and
    $script.Contains('candidatePageRequests[candidatePageNumber - 1]')) `
    'Request stable server-side ten-row pages and follow only server-issued cursors'
Assert-Test ($script.Contains('CandidatePageNumber: pageNumber') -and
    $script.Contains('CandidateSearchText: searchText') -and
    $script.Contains('CandidateStatusFilter: statusFilter') -and
    $script.Contains('result.ScopedHasNextPage') -and
    $script.Contains('result.ScopedTotalCount')) `
    'Keep SingleUserDev list search and paging inside its scoped server read'
Assert-Test ($script.Contains('candidatePageNumber = 1;') -and
    $script.Contains('refreshCandidates({ resetPage: true })') -and
    $html.Contains('id="candidate-previous-page"') -and
    $html.Contains('id="candidate-next-page"') -and
    $html.Contains('id="candidate-page-info"')) `
    'Reset to page one when criteria change and expose Previous/Next navigation'
Assert-Test (-not $script.Contains('const visibleRows = rows.filter((candidate) =>') -and
    $html.Contains('id="refresh-button"')) 'Render only the server-filtered current page and expose Refresh'
Assert-Test ($html.Contains('<th scope="col">Position</th>') -and
    $html.Contains('<th scope="col">Candidate Source</th>') -and
    $html.Contains('<th scope="col">Assigned TA</th>') -and
    $script.Contains('formatted(candidate, TABLES.candidate.position)') -and
    $script.Contains('formatted(candidate, TABLES.candidate.source)') -and
    $script.Contains('formatted(candidate, TABLES.candidate.assignedTa)')) 'Show Candidate reference names in the list'
Assert-Test ($html.Contains('id="candidate-cv-url"') -and
    $html.Contains('id="candidate-assigned-ta"') -and
    $html.Contains('id="edit-candidate-form"') -and
    $html.Contains('id="edit-candidate-cv-url"') -and
    $html.Contains('id="edit-candidate-assigned-ta"') -and
    $script.Contains('"CandidateCvUrl"') -and $script.Contains('"AssignedTaId"') -and
    $script.Contains('invokeCandidateCore("UpdateCandidate", inputs, newCorrelationId())') -and
    $script.Contains('addDetailLink(details, "Candidate CV URL"') -and
    $script.Contains('getLookupName("os_sr_ta", candidate[TABLES.candidate.assignedTa])')) `
    'Create, view, and update Candidate CV URL and Assigned TA only through Candidate Core'
Assert-Test ($script.Contains('"ProfileFieldMask"') -and
    $script.Contains('const PROFILE_FIELD_ORDER = [') -and
    $script.Contains('canonicalProfileFieldMask(changedProfileFields)') -and
    $script.Contains('changedProfileFields.add(inputName);')) `
    'Declare and send the explicit changed-profile field mask through Candidate Core'
Assert-Test ($script.Contains('row.classList.add("selected")') -and
    $style.Contains('tr.candidate-row.selected')) 'Highlight the selected Candidate row'
Assert-Test ($script.Contains('invokeCandidateCore("RecordCall"') -and
    $script.Contains('invokeCandidateCore("ProceedToScheduling"') -and
    $script.Contains('newCorrelationId());') -and
    $script.Contains('showSchedulingPanelAfterSave') -and
    $script.Contains('The Call and comments were saved, but') -and
    $script.Contains('callSchedulingCorrelations.set(candidateId.toLowerCase(), schedulingCorrelationId)')) `
    'Sequence Answered call and scheduling transitions with distinct correlations and explicit partial failure'
Assert-Test ($html.Contains('id="call-entry-panel"') -and
    $html.Contains('id="call-form"') -and
    $html.Contains('id="call-outcome"')) 'Use the visible Record Call panel'
Assert-Test ($script -match 'function canRecordCall\(status\) \{\r?\n\s+return status === STATUS\.needCall;\r?\n\s+\}' -and
    $script.Contains('call.hidden = !canRecordCall(candidate[TABLES.candidate.status]);') -and
    $script.Contains('$("call-entry-panel").hidden = !callAllowed;') -and
    $script.Contains('$("submit-call").disabled = busy || !callAllowed;') -and
    $script.Contains('(!selectedCandidate || !canRecordCall(selectedCandidate[TABLES.candidate.status]) ||') -and
    $script.Contains('callRetryBlockedCandidates.has(candidateId.toLowerCase())') -and
    ([regex]::Matches($script, 'if \(!canRecordCall\(').Count -eq 2) -and
    -not $script.Contains('const terminal = [STATUS.offerExtended, STATUS.candidateFailed]')) `
    'Gate every Record Call surface on the Need Call Candidate state only'
Assert-Test ($html.Contains('Changed On / Created On') -and
    $script.Contains('history[h.changedAt] || history.createdon')) 'Show Status History time with Created On fallback'
Assert-Test ($html.Contains('data-action disabled') -and
    $script.Contains('if (busy || !selectedCandidate) return;')) 'Prevent call submission without a selection or during a request'
Assert-Test ($script.Contains('function isSyntheticInput(name, email)') -and
    $script.Contains('name.startsWith("[SYNTHETIC-E2E]")') -and
    $script.Contains('environmentPolicy.syntheticDataOnly && !isSyntheticInput(candidateName, candidateEmail)') -and
    $script.Contains('(!environmentPolicy.syntheticDataOnly || isSyntheticCandidateMarkers(candidate))') -and
    $script.Contains('\.invalid')) 'Apply the configured synthetic-only gate to candidate input and reads'
Assert-Test ($script.Contains('waitingManualScheduling: 100010002') -and
    $script.Contains('current[c.status] !== STATUS.answered') -and
    $script.Contains('[c.status]: STATUS.waitingManualScheduling')) 'Gate the explicit Answered-to-Waiting transition'
Assert-Test ($script.Contains('[history.previous]: STATUS.answered') -and
    $script.Contains('[history.current]: STATUS.waitingManualScheduling')) 'Record the Waiting transition in Status History'
Assert-Test ($html.Contains('id="schedule-round1-button"') -and
    $script.Contains('candidate[TABLES.candidate.status] === STATUS.waitingManualScheduling') -and
    $script.Contains('$("scheduling-panel").hidden = true;')) 'Expose Schedule Round 1 only from Waiting Manual Scheduling and close stale drafts on selection changes'
Assert-Test ($script.Contains('(scheduleMode === "reschedule"' ) -and
    $script.Contains('? !canRescheduleSchedule()') -and
    $script -match '\$\("cancellation-panel"\)\.hidden = true;\r?\n\s+setBusy\(false\);\r?\n\s+\$\("scheduling-panel"\)\.scrollIntoView') `
    'Recompute Save Schedule availability when opening a draft and use pending active schedule eligibility for rescheduling'
Assert-Test ($html.Contains('id="scheduling-candidate"') -and
    $html.Contains('id="scheduling-ta"') -and
    $html.Contains('id="scheduling-date"') -and
    $html.Contains('id="scheduling-time"') -and
    $html.Contains('id="scheduling-end-time"') -and
    $html.Contains('id="scheduling-location"') -and
    $html.Contains('id="scheduling-notes"')) 'Provide the compact Round 1 scheduling draft fields'
$schedulingOrder = @(
    $html.IndexOf('id="scheduling-method-field"'),
    $html.IndexOf('id="scheduling-candidate"'),
    $html.IndexOf('id="scheduling-ta"'),
    $html.IndexOf('id="scheduling-interview-type"'),
    $html.IndexOf('id="scheduling-location-field"'),
    $html.IndexOf('id="scheduling-date"'),
    $html.IndexOf('id="scheduling-duration"'),
    $html.IndexOf('id="scheduling-availability-status"'),
    $html.IndexOf('id="scheduling-time-selection-mode-field"'),
    $html.IndexOf('id="scheduling-slots-field"'),
    $html.IndexOf('id="scheduling-common-windows"'),
    $html.IndexOf('id="scheduling-calendar-details"'),
    $html.IndexOf('id="scheduling-time"'),
    $html.IndexOf('id="scheduling-end-time"'),
    $html.IndexOf('id="scheduling-booking-confirm"')
)
$sortedSchedulingOrder = @($schedulingOrder | Sort-Object)
Assert-Test (($schedulingOrder | Where-Object { $_ -lt 0 }).Count -eq 0 -and
    [string]::Join('|', $schedulingOrder) -ceq [string]::Join('|', $sortedSchedulingOrder) -and
    ([regex]::Matches($html, 'type="date"')).Count -eq 1 -and
    $html.Contains('id="scheduling-candidate" readonly') -and
    $html.Contains('id="scheduling-custom-duration" type="number" min="1" max="480" step="1"') -and
    $html.Contains('id="scheduling-time" type="time" step="60"') -and
    $html.Contains('id="scheduling-end-time" type="time" step="60"') -and
    $html.Contains('<select id="scheduling-ta" required>') -and
    $html.Contains('id="scheduling-time-selection-mode"') -and
    $html.Contains('Contiguous 15-minute Free slots') -and
    $html.Contains('Common Free Windows') -and
    -not $html.Contains('id="scheduling-check-availability"') -and
    -not $html.Contains('Verify availability') -and
    $html -match '(?s)id="scheduling-booking-confirm"[^>]*disabled') `
    'Keep dual-mode minute-precision scheduling controls in order without a separate Verify action'
Assert-Test ($script.Contains('waitingForInputs: "WaitingForInputs"') -and
    $script.Contains('providerUnavailable: "ProviderUnavailable"') -and
    $script.Contains('ROUND1_AVAILABILITY_DEBOUNCE_MS = 300') -and
    $script.Contains('function scheduleRound1Availability()') -and
    $script.Contains('function canRequestRound1Availability()') -and
    $script.Contains('return round1Availability.availabilityRequestEnabled || round1Availability.providerOperational;') -and
    $script.Contains('if (!canRequestRound1Availability())') -and
    $script.Contains('if (!current.complete || current.interviewType !== inputState.interviewType) return;') -and
    $script.Contains('if (generation !== round1Availability.generation) return;') -and
    $script.Contains('canRequestRound1Availability() && evidence') -and
    $script.Contains('return round1Availability.providerOperational ? selectedDisplayedRound1Slot() : null;') -and
    $script.Contains('function round1AvailabilityInputState()')) `
    'Separate scoped read requests from schedule writes while requiring complete inputs and fresh evidence'
Assert-Test ($html.Contains('id="schedule-history-rows"') -and
    $html.Contains('<th>Date/Time</th>') -and
    $script.Contains('function renderSchedulingDetails') -and
    $html.Contains('<th>Scheduling Status</th>') -and
    $html.Contains('<th>Status Changed At</th>') -and
    $html.Contains('<th>Cancellation / Reschedule Reason</th>') -and
    $script.Contains('&$orderby=createdon desc')) 'Show all Round 1 schedule history newest-first'
Assert-Test ($html.Contains('id="save-schedule"') -and
    $html.Contains('Manual schedule evidence only. No calendar availability check or calendar booking is performed.') -and
    $script.Contains('round1: 100000000') -and
    $script.Contains('round1Scheduled: 100010003')) 'Use the reconciled schedule round and Candidate status values without implying calendar booking'
Assert-Test ($script.Contains('loadLookupOptions("os_sr_ta"') -and
    $script.Contains('"candidate-assigned-ta"') -and
    $script.Contains('"scheduling-ta"') -and
    $script.Contains('loadLookupOptions("os_sr_loc", "scheduling-location"') -and
    $script.Contains('SINGLE_USER_DEV_REFERENCE_SCOPE_KEYS') -and
    $script.Contains('getSingleUserDevReferenceId(tableName).toLowerCase()') -and
    $script.Contains('select.value = expectedId') -and
    $script.Contains('readSingleUserDevRecords(tableLogicalName)') -and
    $script.Contains('Loading options...') -and
    $script.Contains('Options unavailable; use Refresh reference options to retry') -and
    $script.Contains('No active ${REFERENCE_OPTION_LABELS[tableName] || "reference"} records found') -and
    $script.Contains('isReferenceAllowedByDataMode(label)') -and
    $script.Contains('policy.allowsReference(label, environmentPolicy.syntheticDataOnly)')) `
    'Load active reference choices, pin SingleUserDev selections to approved profile IDs, and show lookup loading/error/empty states'
Assert-Test (-not $html.Contains('id="candidate-data-mode"') -and
    -not $html.Contains('id="reference-mode-status"') -and
    -not $script.Contains('candidate-data-mode') -and
    -not $script.Contains('dev-fallback-toggle') -and
    $html.Contains('id="refresh-references"') -and
    $script.Contains('let referenceMode = "NORMAL";') -and
    $script.Contains('referenceMode = "NORMAL";') -and
    $script.Contains('NORMAL_CANDIDATE_OPERATION_NOT_AUTHORIZED') -and
    $script.Contains('CANDIDATE_WORKSPACE_NOT_READY') -and
    $script.Contains('async function readNormalReferenceRecords') -and
    $script.Contains('referenceMode === "NORMAL") return filter;') -and
    $script.Contains('Promise.allSettled') -and
    $script.Contains('previousValues[index]')) `
    'Default to permission-bound NORMAL references, refresh them explicitly, and isolate unauthorized Candidate operations'
Assert-Test ($script.Contains('getActiveReference("os_sr_ta"') -and
    $script.Contains('getActiveReference("os_sr_loc"') -and
    $script.Contains('reference.statecode !== 0') -and
    $script.Contains('!isReferenceAllowedByDataMode(reference[metadata.PrimaryNameAttribute])')) `
    'Revalidate active TA and Location references against the same configured data policy before persistence'
$scheduleStart = $script.IndexOf('async function createSchedule(event)')
$scheduleEnd = $script.IndexOf('async function loadTableMetadata', $scheduleStart)
$scheduleFlow = $script.Substring($scheduleStart, $scheduleEnd - $scheduleStart)
$scheduleCreateIndex = $scheduleFlow.IndexOf('createRecord(interview.logicalName')
$scheduleReadbackIndex = $scheduleFlow.IndexOf('const saved = await retrieveInterviewRecord(', [Math]::Max(0, $scheduleCreateIndex))
$candidateUpdateIndex = $scheduleFlow.IndexOf('updateRecord(c.logicalName', [Math]::Max(0, $scheduleReadbackIndex))
$historyCreateIndex = $scheduleFlow.IndexOf('createRecord(history.logicalName', [Math]::Max(0, $candidateUpdateIndex))
Assert-Test ($scheduleStart -ge 0 -and $scheduleEnd -gt $scheduleStart -and
    $scheduleCreateIndex -ge 0 -and $scheduleReadbackIndex -gt $scheduleCreateIndex -and
    $candidateUpdateIndex -gt $scheduleReadbackIndex -and
    $historyCreateIndex -gt $candidateUpdateIndex -and
    $scheduleFlow.Contains('[c.status]: STATUS.round1Scheduled')) 'Persist and read back schedule before Candidate status and Status History'
Assert-Test ($script.Contains('async function retrieveInterviewRecord(recordId, candidateId, select, expectedReferences)') -and
    $script.Contains('return xrm().WebApi.retrieveRecord(interview.logicalName, recordId, select);') -and
    $script.Contains('return retrieveScopedSingle(interview.logicalName, select, filter);') -and
    $script.Contains('async function retrieveCandidateRecord(candidateId, select)')) `
    'Retain non-synthetic readback while routing synthetic schedule and Candidate readbacks through scoped queries'
Assert-Test ($script.Contains('scheduleRetryBlockedCandidateId') -and
    $script.Contains('Round 1 schedule state changed or is ambiguous') -and
    $script.Contains('No compensation or retry was performed')) 'Block duplicate submissions and report nontransactional partial failures without compensation'
Assert-Test (-not $script.Contains('WebApi.deleteRecord') -and
    -not $script.Contains('PublishAllXml')) 'Do not compensate by deleting persisted schedules or publish globally'
Assert-Test ($html.Contains('<dialog id="booking-context"') -and
    -not $html.Contains('id="candidate-status"') -and
    -not $html.Contains('call-dialog')) 'Expose no arbitrary status editor or call debug dialog'
Assert-Test ($html.Contains('id="record-interview-result-button"') -and
    $html.Contains('id="interview-result-form"') -and
    $html.Contains('<option value="100000001">Pass</option>') -and
    $html.Contains('<option value="100000002">Fail</option>') -and
    $html.Contains('id="interview-result-notes"') -and
    -not $html.Contains('<option value="100000000">Pending</option>')) 'Offer exactly Pass and Fail with optional notes'
Assert-Test ($script.Contains('offerExtended: 100010004') -and
    $script.Contains('candidateFailed: 100010005') -and
    $script.Contains('pending: 100000000') -and
    $script.Contains('pass: 100000001') -and
    $script.Contains('fail: 100000002')) 'Use status and result values reconciled from authoritative Choice metadata'
Assert-Test ($script.Contains('activeSchedules.length === 1') -and
    $script.Contains('selectedCandidate[TABLES.candidate.status] === STATUS.round1Scheduled') -and
    $script.Contains('isPendingInterviewResult(selectedSchedule)') -and
    $script.Contains('resultRetryBlockedCandidateId !== candidateId')) 'Show result action only for one persisted Round 1 schedule with Pending or unset result'
$resultStart = $script.IndexOf('async function recordInterviewResult(event)')
$resultEnd = $script.IndexOf('async function createSchedule(event)', $resultStart)
$resultFlow = $script.Substring($resultStart, $resultEnd - $resultStart)
$candidateReadIndex = $resultFlow.IndexOf('const current = await retrieveCandidateRecord(')
$scheduleVerifyIndex = $resultFlow.IndexOf('const schedules = await findRound1Schedules', [Math]::Max(0, $candidateReadIndex))
$scheduleUpdateIndex = $resultFlow.IndexOf('updateRecord(interview.logicalName', [Math]::Max(0, $scheduleVerifyIndex))
$resultReadbackIndex = $resultFlow.IndexOf('const saved = await retrieveInterviewRecord(', [Math]::Max(0, $scheduleUpdateIndex))
$candidateUpdateIndex = $resultFlow.IndexOf('updateRecord(c.logicalName', [Math]::Max(0, $resultReadbackIndex))
$resultHistoryIndex = $resultFlow.IndexOf('createRecord(history.logicalName', [Math]::Max(0, $candidateUpdateIndex))
Assert-Test ($resultStart -ge 0 -and $resultEnd -gt $resultStart -and
    $candidateReadIndex -ge 0 -and $scheduleVerifyIndex -gt $candidateReadIndex -and
    $scheduleUpdateIndex -gt $scheduleVerifyIndex -and
    $resultReadbackIndex -gt $scheduleUpdateIndex -and
    $candidateUpdateIndex -gt $resultReadbackIndex -and
    $resultHistoryIndex -gt $candidateUpdateIndex -and
    $resultFlow.Contains('STATUS.offerExtended') -and
    $resultFlow.Contains('STATUS.candidateFailed')) 'Persist and read back result before the exact Pass/Fail Candidate transition and Status History'
Assert-Test ($resultFlow.Contains('Math.floor(savedRecordedAt / 1000) === Math.floor(expectedRecordedAt / 1000)') -and
    $resultFlow.Contains('Number.isFinite(savedRecordedAt)') -and
    $resultFlow.Contains('failedReadbackChecks.join("_").toUpperCase()')) 'Compare User Local result timestamps at Dataverse second precision and log only failed check names'
Assert-Test ($resultFlow.Contains('resultRetryBlockedCandidateId = candidateId') -and
    $resultFlow.Contains('Interview result was persisted, but the Candidate status update failed or is uncertain') -and
    $resultFlow.Contains('Status History creation failed or is uncertain') -and
    -not $resultFlow.Contains('WebApi.deleteRecord')) 'Preserve partial result writes, refresh, warn safely, and never retry or compensate'
Assert-Test ($script.Contains('RecordRound1Pass') -and
    $script.Contains('RecordRound1Fail') -and
    $script.Contains('!canRecordInterviewResult()')) 'Record distinct Pass/Fail history operations and protect against duplicate submission'
Assert-Test ($html.Contains('id="reschedule-round1-button"') -and
    $html.Contains('id="cancel-round1-button"') -and
    $html.Contains('id="scheduling-reason"') -and
    $html.Contains('id="cancellation-reason"') -and
    $html.Contains('maxlength="1000" required') -and
    $script.Contains('canManageSchedule()') -and
    $script.Contains('isPendingInterviewResult(selectedSchedule)')) 'Gate reschedule and cancellation to one active pending schedule and require reason fields'
$rescheduleStart = $script.IndexOf('async function rescheduleRound1()')
$rescheduleEnd = $script.IndexOf('async function cancelRound1(event)', $rescheduleStart)
$rescheduleFlow = $script.Substring($rescheduleStart, $rescheduleEnd - $rescheduleStart)
$oldScheduleUpdateIndex = $rescheduleFlow.IndexOf('updateRecord(interview.logicalName')
$oldScheduleReadbackIndex = $rescheduleFlow.IndexOf('const superseded = await retrieveInterviewRecord(', [Math]::Max(0, $oldScheduleUpdateIndex))
$proposalCreateIndex = $rescheduleFlow.IndexOf('createRecord(interview.logicalName', [Math]::Max(0, $oldScheduleReadbackIndex))
$proposalReadbackIndex = $rescheduleFlow.IndexOf('const proposal = await retrieveInterviewRecord(', [Math]::Max(0, $proposalCreateIndex))
$rescheduleCandidateUpdateIndex = $rescheduleFlow.IndexOf('updateRecord(c.logicalName', [Math]::Max(0, $proposalReadbackIndex))
$rescheduleHistoryIndex = $rescheduleFlow.IndexOf('createRecord(history.logicalName', [Math]::Max(0, $rescheduleCandidateUpdateIndex))
Assert-Test ($oldScheduleUpdateIndex -ge 0 -and
    $oldScheduleReadbackIndex -gt $oldScheduleUpdateIndex -and
    $proposalCreateIndex -gt $oldScheduleReadbackIndex -and
    $proposalReadbackIndex -gt $proposalCreateIndex -and
    $rescheduleCandidateUpdateIndex -gt $proposalReadbackIndex -and
    $rescheduleHistoryIndex -gt $rescheduleCandidateUpdateIndex -and
    $rescheduleFlow.Contains('[interview.status]: SCHEDULE_STATUS.superseded') -and
    $rescheduleFlow.Contains('[c.status]: STATUS.needCall') -and
    $rescheduleFlow.Contains('[interview.status]: SCHEDULE_STATUS.proposed')) 'Preserve/supersede old schedule and read back a Proposed replacement before returning Candidate to Need Call'
$cancelStart = $script.IndexOf('async function cancelRound1(event)')
$cancelEnd = $script.IndexOf('async function loadTableMetadata', $cancelStart)
$cancelFlow = $script.Substring($cancelStart, $cancelEnd - $cancelStart)
$cancelUpdateIndex = $cancelFlow.IndexOf('updateRecord(interview.logicalName')
$cancelReadbackIndex = $cancelFlow.IndexOf('const cancelled = await retrieveInterviewRecord(', [Math]::Max(0, $cancelUpdateIndex))
$cancelCandidateUpdateIndex = $cancelFlow.IndexOf('updateRecord(c.logicalName', [Math]::Max(0, $cancelReadbackIndex))
$cancelHistoryIndex = $cancelFlow.IndexOf('createRecord(history.logicalName', [Math]::Max(0, $cancelCandidateUpdateIndex))
Assert-Test ($cancelUpdateIndex -ge 0 -and $cancelReadbackIndex -gt $cancelUpdateIndex -and
    $cancelCandidateUpdateIndex -gt $cancelReadbackIndex -and
    $cancelHistoryIndex -gt $cancelCandidateUpdateIndex -and
    $cancelFlow.Contains('[interview.status]: SCHEDULE_STATUS.cancelled') -and
    $cancelFlow.Contains('[c.status]: STATUS.needCall') -and
    $cancelFlow.Contains('Cancellation Reason')) 'Read back cancellation before Candidate transition and Status History'
Assert-Test ($script.Contains('scheduleRows.filter(isActiveSchedule).length === 1') -and
    $script.Contains('!scheduleRows.some((row) => row[TABLES.interview.status] === SCHEDULE_STATUS.proposed)') -and
    $script.Contains('SCHEDULE_STATUS.proposed') -and
    $script.Contains('function isKnownScheduleState') -and
    $script.Contains('scheduleStatusLabel')) 'Fail closed on ambiguous schedule states and promote only a Proposed replacement after re-contact'
Assert-Test (-not $script.Contains('WebApi.deleteRecord') -and
    $script.Contains('Do not retry blindly') -and
    $script.Contains('No compensation or retry was performed')) 'Preserve schedule history and report partial writes without retry or compensation'

$deploymentPath = Join-Path $root 'scripts\Deploy-BsoRsCandidateConsole.ps1'
$deployment = Get-Content -LiteralPath $deploymentPath -Raw
$deploymentTokens = $null
$deploymentParseErrors = $null
$deploymentAst = [System.Management.Automation.Language.Parser]::ParseFile(
    $deploymentPath,
    [ref]$deploymentTokens,
    [ref]$deploymentParseErrors
)
$layerHelperAst = $deploymentAst.Find({
    param($node)
    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $node.Name -eq 'Test-WebResourceLayerEquivalence'
}, $true)
$definitionHelperAst = $deploymentAst.Find({
    param($node)
    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $node.Name -eq 'Test-WebResourceDefinitionEquivalence'
}, $true)
$publishXmlHelperAst = $deploymentAst.Find({
    param($node)
    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $node.Name -eq 'New-CandidateConsolePublishParameterXml'
}, $true)
$phase22BDraftHelperAst = $deploymentAst.Find({
    param($node)
    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $node.Name -eq 'Test-Phase22BPublishableDraft'
}, $true)
$phase22BWindowHelperAst = $deploymentAst.Find({
    param($node)
    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $node.Name -eq 'Get-Phase22BWindowCheck'
}, $true)
$phase22BIdentityHelperAst = $deploymentAst.Find({
    param($node)
    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $node.Name -eq 'Test-Phase22BStableResourceIdentity'
}, $true)
$phase22BBackupHelperAst = $deploymentAst.Find({
    param($node)
    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $node.Name -eq 'Test-Phase22BRecoveryBackup'
}, $true)
if ($null -eq $layerHelperAst -or $null -eq $definitionHelperAst -or
    $null -eq $publishXmlHelperAst -or $null -eq $phase22BDraftHelperAst -or
    $null -eq $phase22BWindowHelperAst -or $null -eq $phase22BIdentityHelperAst -or
    $null -eq $phase22BBackupHelperAst) {
    throw 'Candidate Console publication helpers are missing.'
}
. ([scriptblock]::Create($layerHelperAst.Extent.Text))
. ([scriptblock]::Create($definitionHelperAst.Extent.Text))
. ([scriptblock]::Create($publishXmlHelperAst.Extent.Text))
. ([scriptblock]::Create($phase22BDraftHelperAst.Extent.Text))
. ([scriptblock]::Create($phase22BWindowHelperAst.Extent.Text))
. ([scriptblock]::Create($phase22BIdentityHelperAst.Extent.Text))
. ([scriptblock]::Create($phase22BBackupHelperAst.Extent.Text))
$approvedHash = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
$otherHash = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'
$matchingLayers = Test-WebResourceLayerEquivalence `
    -PublishedSha256 $approvedHash -CurrentSha256 $approvedHash `
    -EffectiveSha256 $approvedHash -ExpectedSha256 $approvedHash
$currentPublishedOnly = Test-WebResourceDefinitionEquivalence `
    -PublishedSha256 $approvedHash -CurrentSha256 $approvedHash -ExpectedSha256 $approvedHash
$componentStateOneEvidence = [pscustomobject]@{
    ComponentState = 1
    Sha256 = $approvedHash
}
$componentStateOneLayers = Test-WebResourceLayerEquivalence `
    -PublishedSha256 $approvedHash -CurrentSha256 $componentStateOneEvidence.Sha256 `
    -EffectiveSha256 $approvedHash -ExpectedSha256 $approvedHash
$publishedCurrentMismatch = Test-WebResourceLayerEquivalence `
    -PublishedSha256 $otherHash -CurrentSha256 $approvedHash `
    -EffectiveSha256 $approvedHash -ExpectedSha256 $approvedHash
$effectivePublishedMismatch = Test-WebResourceLayerEquivalence `
    -PublishedSha256 $approvedHash -CurrentSha256 $approvedHash `
    -EffectiveSha256 $otherHash -ExpectedSha256 $approvedHash
$missingEffectiveEvidence = Test-WebResourceLayerEquivalence `
    -PublishedSha256 $approvedHash -CurrentSha256 $approvedHash `
    -EffectiveSha256 $null -ExpectedSha256 $approvedHash
$missingPublishedEvidence = Test-WebResourceLayerEquivalence `
    -PublishedSha256 $null -CurrentSha256 $approvedHash `
    -EffectiveSha256 $approvedHash -ExpectedSha256 $approvedHash
Assert-Test ($matchingLayers.IsReconciled -and
    -not $currentPublishedOnly.PSObject.Properties['EffectiveEvidencePresent'] -and
    -not $publishedCurrentMismatch.IsReconciled -and
    -not $effectivePublishedMismatch.IsReconciled -and
    -not $missingEffectiveEvidence.IsReconciled -and
    -not $missingPublishedEvidence.IsReconciled) `
    'Require published, current, effective, and expected hashes to match; missing evidence fails closed'
Assert-Test ($currentPublishedOnly.IsReconciled -and
    $componentStateOneEvidence.ComponentState -eq 1 -and
    $componentStateOneLayers.IsReconciled -and
    $deployment.Contains('CurrentComponentState = $current.Row.componentstate') -and
    -not $layerHelperAst.Extent.Text.Contains('componentstate')) `
    'Do not treat RetrieveUnpublished existence or componentstate alone as a publication failure'
$publishableDraftState = [pscustomobject]@{
    CurrentSha256 = $approvedHash
    PublishedSha256 = $otherHash
    EffectiveSha256 = $otherHash
    CurrentComponentState = 1
    PublishedComponentState = 0
    CurrentVersionNumber = '15826422'
    PublishedVersionNumber = '15826421'
    CurrentETag = 'W/"15826422"'
    PublishedETag = 'W/"15826421"'
}
$validDraftCheck = Test-Phase22BPublishableDraft -State $publishableDraftState `
    -ExpectedCurrentSha256 $approvedHash -ExpectedPublishedSha256 $otherHash
$badDraftCheck = Test-Phase22BPublishableDraft -State $publishableDraftState `
    -ExpectedCurrentSha256 $otherHash -ExpectedPublishedSha256 $approvedHash
Assert-Test ($validDraftCheck.IsPublishable -and
    -not $badDraftCheck.IsPublishable -and
    $badDraftCheck.Failures -contains 'CURRENT_SOURCE_HASH_MISMATCH' -and
    $badDraftCheck.Failures -contains 'PUBLISHED_OR_SERVED_BASELINE_HASH_MISMATCH' -and
    $phase22BDraftHelperAst.Extent.Text.Contains('CurrentETag') -and
    $phase22BDraftHelperAst.Extent.Text.Contains('DRAFT_VERSION_IS_NOT_SINGLE_UNPUBLISHED_SUCCESSOR')) `
    'Allow only the pinned unpublished successor draft with matching ETags and unchanged served baseline'
$expectedStableResource = [pscustomobject]@{
    Name = 'os_/bso/candidate-console.html'
    DisplayName = 'Candidate Management Console'
    Type = 1
}
$validStableRow = [pscustomobject]@{
    webresourceid = 'd83e5079-ced1-f111-a05a-7c1e52376817'
    name = $expectedStableResource.Name
    displayname = $expectedStableResource.DisplayName
    webresourcetype = $expectedStableResource.Type
}
$wrongStableIdRow = $validStableRow.PSObject.Copy()
$wrongStableIdRow.webresourceid = 'aaaaaaaa-ced1-f111-a05a-7c1e52376817'
$wrongStableNameRow = $validStableRow.PSObject.Copy()
$wrongStableNameRow.name = 'os_/bso/other-resource.html'
$wrongStableTypeRow = $validStableRow.PSObject.Copy()
$wrongStableTypeRow.webresourcetype = 3
Assert-Test ((Test-Phase22BStableResourceIdentity -Row $validStableRow `
        -Resource $expectedStableResource -ResourceId $validStableRow.webresourceid) -and
    -not (Test-Phase22BStableResourceIdentity -Row $wrongStableIdRow `
        -Resource $expectedStableResource -ResourceId $validStableRow.webresourceid) -and
    -not (Test-Phase22BStableResourceIdentity -Row $wrongStableNameRow `
        -Resource $expectedStableResource -ResourceId $validStableRow.webresourceid) -and
    -not (Test-Phase22BStableResourceIdentity -Row $wrongStableTypeRow `
        -Resource $expectedStableResource -ResourceId $validStableRow.webresourceid) -and
    $deployment.Contains('Test-Phase22BStableResourceIdentity -Row $row')) `
    'Keep stable WebResource ID, exact name, display name, and type mandatory when allowing layer IDs to differ'
$backupTestDirectory = Join-Path $env:TEMP "bso-rs-phase22b-backup-test-$PID"
if (Test-Path -LiteralPath $backupTestDirectory) {
    throw 'Phase 2.2B backup test directory unexpectedly exists.'
}
[void][IO.Directory]::CreateDirectory($backupTestDirectory)
try {
    $backupTestIds = [ordered]@{
        'os_/bso/candidate-console.html' = 'd83e5079-ced1-f111-a05a-7c1e52376817'
        'os_/bso/candidate-console.css' = 'dbf3efa7-ced1-f111-a05a-002248a1ba20'
        'os_/bso/candidate-console.js' = '564803aa-ced1-f111-a05c-70a8a581cbfa'
    }
    $backupTestUniqueIds = [ordered]@{
        'os_/bso/candidate-console.html' = '3647598d-c53f-4e98-88d1-2f2bfbfb14cf'
        'os_/bso/candidate-console.css' = 'dd5427b1-ffec-4429-9242-41eccabd5431'
        'os_/bso/candidate-console.js' = 'fc5d887b-f80c-4d1e-99bb-559e2b213b70'
    }
    $backupTestPreviousHashes = [ordered]@{
        'os_/bso/candidate-console.html' = '674a070297198672eaad5e36d6e304fe81459f7a635cff923529fd852124d658'
        'os_/bso/candidate-console.css' = '9878bdb7fa25c172b80557534827a68edbd28c169f9f75ea543abef6d3ece629'
        'os_/bso/candidate-console.js' = '10dbff924e529cfa526f2e8992c88a21c41f279231849a4e2f8a5716d2d9fb7f'
    }
    $backupTestIdsByName = @{}
    $backupTestReleaseByName = @{}
    foreach ($resourceName in $backupTestIds.Keys) {
        $backupTestIdsByName[$resourceName] = @{
            WebResourceId = $backupTestIds[$resourceName]
            WebResourceIdUnique = $backupTestUniqueIds[$resourceName]
        }
        $backupTestReleaseByName[$resourceName] = @{
            previousSha256 = $backupTestPreviousHashes[$resourceName]
        }
    }
    $backupTestRows = [System.Collections.Generic.List[object]]::new()
    $backupTestResourceNames = @(
        'os_/bso/candidate-console.html',
        'os_/bso/candidate-console.css',
        'os_/bso/candidate-console.js'
    )
    foreach ($resourceName in $backupTestResourceNames) {
        $fileName = $resourceName.Split('/')[-1]
        $content = [Text.Encoding]::UTF8.GetBytes("synthetic backup for $fileName")
        $contentPath = Join-Path $backupTestDirectory $fileName
        [IO.File]::WriteAllBytes($contentPath, $content)
        $contentHash = [Convert]::ToHexString(
            [Security.Cryptography.SHA256]::HashData($content)
        ).ToLowerInvariant()
        $backupTestPreviousHashes[$resourceName] = $contentHash
        $backupTestReleaseByName[$resourceName].previousSha256 = $contentHash
        $backupTestRows.Add([ordered]@{
            Name = $resourceName
            File = $fileName
            WebResourceId = $backupTestIds[$resourceName]
            WebResourceIdUnique = $backupTestUniqueIds[$resourceName]
            PublishedVersionNumber = '15826421'
            CurrentSha256 = $contentHash
            PublishedSha256 = $contentHash
            ServedSha256 = $contentHash
            BackupSha256 = $contentHash
            Bytes = $content.LongLength
            CurrentComponentState = 0
            PublishedComponentState = 0
            DraftCount = 0
        })
    }
    $backupTestPublishXml = New-CandidateConsolePublishParameterXml -WebResourceIds @(
        $backupTestIds['os_/bso/candidate-console.html'],
        $backupTestIds['os_/bso/candidate-console.css'],
        $backupTestIds['os_/bso/candidate-console.js']
    )
    $backupTestManifest = [ordered]@{
        SchemaVersion = 1
        CapturePurpose = 'Read-only Phase 2.2B LIVE pre-release rollback capture'
        EnvironmentName = 'VN LMV IT'
        SolutionUniqueName = 'os_sr_bso_rs_support'
        AppUniqueName = 'srapp'
        NoProductionWrites = $true
        ResourceCount = 3
        Resources = @($backupTestRows)
        ScopedPublishXmlDryRun = $backupTestPublishXml
        RestoreProcedure = @(
            'Requires separate owner approval and fresh read of each resource by original ID and individual ETag.',
            'This capture/dry-run does not prove a LIVE restore; no rollback write was performed.'
        )
        CapturePathIsCreateNew = $true
        ResourceFilesMarkedReadOnly = $true
    }
    foreach ($resourceName in $backupTestResourceNames) {
        $row = @($backupTestRows | Where-Object Name -CEQ $resourceName)[0]
        $contentPath = Join-Path $backupTestDirectory $row.File
        $fileAttributes = [IO.File]::GetAttributes($contentPath)
        [IO.File]::SetAttributes(
            $contentPath,
            $fileAttributes -bor [IO.FileAttributes]::ReadOnly
        )
    }
    $backupTestManifestPath = Join-Path $backupTestDirectory 'backup-manifest.json'
    [IO.File]::WriteAllText(
        $backupTestManifestPath,
        (ConvertTo-Json -InputObject $backupTestManifest -Depth 8),
        [Text.UTF8Encoding]::new($false)
    )
    $manifestAttributes = [IO.File]::GetAttributes($backupTestManifestPath)
    [IO.File]::SetAttributes(
        $backupTestManifestPath,
        $manifestAttributes -bor [IO.FileAttributes]::ReadOnly
    )
    $backupTestManifestHash = (Get-FileHash -LiteralPath $backupTestManifestPath -Algorithm SHA256).
        Hash.ToLowerInvariant()
    $backupTestResult = Test-Phase22BRecoveryBackup `
        -ManifestPath $backupTestManifestPath `
        -ExpectedEnvironment 'VN LMV IT' `
        -ExpectedApp 'srapp' `
        -ExpectedSolution 'os_sr_bso_rs_support' `
        -ExpectedManifestSha256 $backupTestManifestHash `
        -ResourceIdentities $backupTestIdsByName `
        -ReleaseResources $backupTestReleaseByName `
        -ResourceNames $backupTestResourceNames `
        -RepositoryRoot $root
    $backupManifestHashMismatchRejected = $false
    try {
        $null = Test-Phase22BRecoveryBackup `
            -ManifestPath $backupTestManifestPath `
            -ExpectedEnvironment 'VN LMV IT' `
            -ExpectedApp 'srapp' `
            -ExpectedSolution 'os_sr_bso_rs_support' `
            -ExpectedManifestSha256 ('0' * 64) `
            -ResourceIdentities $backupTestIdsByName `
            -ReleaseResources $backupTestReleaseByName `
            -ResourceNames $backupTestResourceNames `
            -RepositoryRoot $root
    } catch {
        $backupManifestHashMismatchRejected = $_.Exception.Message -ceq
            'PHASE_2_2B_RECOVERY_BACKUP_MANIFEST_HASH_MISMATCH'
    }
    $backupBytesCorruptionRejected = $false
    $corruptPath = Join-Path $backupTestDirectory 'candidate-console.html'
    [IO.File]::SetAttributes($corruptPath, [IO.FileAttributes]::Normal)
    [IO.File]::WriteAllText($corruptPath, 'unexpected synthetic bytes')
    [IO.File]::SetAttributes($corruptPath, [IO.FileAttributes]::ReadOnly)
    try {
        $null = Test-Phase22BRecoveryBackup `
            -ManifestPath $backupTestManifestPath `
            -ExpectedEnvironment 'VN LMV IT' `
            -ExpectedApp 'srapp' `
            -ExpectedSolution 'os_sr_bso_rs_support' `
            -ExpectedManifestSha256 $backupTestManifestHash `
            -ResourceIdentities $backupTestIdsByName `
            -ReleaseResources $backupTestReleaseByName `
            -ResourceNames $backupTestResourceNames `
            -RepositoryRoot $root
    } catch {
        $backupBytesCorruptionRejected = $_.Exception.Message -like
            'PHASE_2_2B_RECOVERY_BACKUP_BYTES_MISMATCH:*'
    }
    Assert-Test ($backupTestResult.BackupBytesVerified -and
        $backupTestResult.ResourceCount -eq 3 -and
        $backupManifestHashMismatchRejected -and $backupBytesCorruptionRejected) `
        'Verify exact three-resource backup mapping, IDs, published baseline, bytes, and fail closed on corruption'
} finally {
    foreach ($file in Get-ChildItem -LiteralPath $backupTestDirectory -File) {
        [IO.File]::SetAttributes($file.FullName, [IO.FileAttributes]::Normal)
    }
    Remove-Item -LiteralPath $backupTestDirectory -Recurse -Force
}
$windowNow = [DateTimeOffset]::UtcNow
$windowObserved = $windowNow.AddMinutes(-1)
$windowEvidence = [pscustomobject]@{
    timeZone = 'Asia/Ho_Chi_Minh'
    exclusivePublisherCoordination = 'CONFIRMED_BY_OWNER_FOR_THIS_DEPLOYMENT'
    coordinationEvidence = 'OWNER_CONFIRMATION_IN_DEPLOYMENT_REQUEST'
    coordinationReceiptTimestampLocal = $windowObserved.
        ToOffset([TimeSpan]::FromHours(7)).ToString("yyyy-MM-dd'T'HH:mm:ss.fffzzz")
    coordinationObservedAtUtc = $windowObserved.
        ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'")
    start = $windowNow.AddHours(-1).ToOffset([TimeSpan]::FromHours(7)).ToString('o')
    end = $windowNow.AddHours(1).ToOffset([TimeSpan]::FromHours(7)).ToString('o')
}
$freshWindowAccepted = $false
try {
    $null = Get-Phase22BWindowCheck -Window $windowEvidence `
        -PublishingWindow 'CONFIRMED_ACTIVE_FOR_THIS_RELEASE'
    $freshWindowAccepted = $true
} catch { }
$staleWindowEvidence = [pscustomobject]@{
    timeZone = $windowEvidence.timeZone
    exclusivePublisherCoordination = $windowEvidence.exclusivePublisherCoordination
    coordinationEvidence = $windowEvidence.coordinationEvidence
    coordinationReceiptTimestampLocal = ($staleObserved = $windowNow.AddMinutes(-16)).
        ToOffset([TimeSpan]::FromHours(7)).ToString("yyyy-MM-dd'T'HH:mm:ss.fffzzz")
    coordinationObservedAtUtc = $staleObserved.
        ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'")
    start = $windowEvidence.start
    end = $windowEvidence.end
}
$staleWindowRejected = $false
try {
    $null = Get-Phase22BWindowCheck -Window $staleWindowEvidence `
        -PublishingWindow 'CONFIRMED_ACTIVE_FOR_THIS_RELEASE'
} catch {
    $staleWindowRejected = $_.Exception.Message -ceq
        'CANDIDATE_CONSOLE_PHASE_2_2B_COORDINATION_ATTESTATION_STALE'
}
Assert-Test ($freshWindowAccepted -and $staleWindowRejected -and
    $phase22BWindowHelperAst.Extent.Text.Contains('coordinationReceiptTimestampLocal') -and
    $phase22BWindowHelperAst.Extent.Text.Contains('FromMinutes(15)')) `
    'Require recent, timestamp-consistent publisher coordination immediately before publication'
$publishWebResourceId = '11111111-1111-1111-1111-111111111111'
$secondPublishWebResourceId = '55555555-5555-5555-5555-555555555555'
$publishWebResourceIdUnique = '22222222-2222-2222-2222-222222222222'
$publishSolutionComponentId = '33333333-3333-3333-3333-333333333333'
$parameterXml = New-CandidateConsolePublishParameterXml `
    -WebResourceIds @($publishWebResourceId, $secondPublishWebResourceId)
$expectedParameterXml = "<importexportxml><webresources><webresource>$publishWebResourceId</webresource><webresource>$secondPublishWebResourceId</webresource></webresources></importexportxml>"
$parameterXmlDocument = [xml]$parameterXml
$publishedResourceNodes = @($parameterXmlDocument.SelectNodes('/importexportxml/webresources/webresource'))
$nonWebResourceNodes = @($parameterXmlDocument.SelectNodes('//appmodules|//sitemaps|//sitemap'))
$wrongIdentityRejected = $false
try {
    [void](New-CandidateConsolePublishParameterXml `
        -WebResourceIds @('not-a-webresource-guid'))
} catch {
    $wrongIdentityRejected = $true
}
Assert-Test ($parameterXml -ceq $expectedParameterXml -and
    $publishedResourceNodes.Count -eq 2 -and
    $nonWebResourceNodes.Count -eq 0 -and
    -not $parameterXml.Contains($publishWebResourceIdUnique) -and
    -not $parameterXml.Contains($publishSolutionComponentId) -and
    $wrongIdentityRejected -and
    $deployment.Contains('$resourceId = [string]$matches[0].webresourceid') -and
    -not $deployment.Contains('$resourceId = [string]$matches[0].webresourceidunique') -and
    $deployment.Contains('$script:Journal.ParameterXml = $parameterXml') -and
    -not $deployment.Contains('-AppModuleId $target.AppId')) `
    'Build and journal WebResource-only PublishXml with exactly the selected resource IDs'
$publishCalls = [regex]::Matches($deployment, "Invoke-DataverseRequest -Method POST -Path 'PublishXml'")
$publishedReadbacks = [regex]::Matches($deployment, 'Assert-PublishedWebResourceReadback')
$rollbackDispatchIndex = $deployment.IndexOf(
    '$script:Journal.Result = ''CANDIDATE_CONSOLE_ROLLBACK_DISPATCHING'''
)
$rollbackPublishIndex = $deployment.IndexOf(
    "Invoke-DataverseRequest -Method POST -Path 'PublishXml'",
    $rollbackDispatchIndex
)
$rollbackReadbackIndex = $deployment.IndexOf(
    'Assert-PublishedWebResourceReadback',
    $rollbackPublishIndex
)
Assert-Test ($publishCalls.Count -eq 5 -and
    $publishedReadbacks.Count -eq 4 -and
    $publishedReadbacks[1].Index -gt $publishCalls[0].Index -and
    $publishedReadbacks[2].Index -gt $publishCalls[1].Index -and
    $rollbackPublishIndex -gt $rollbackDispatchIndex -and
    $rollbackReadbackIndex -gt $rollbackPublishIndex -and
    $deployment.Contains('PUBLISHED_GET_RECONCILED') -and
    $deployment.Contains('PUBLISH_ACCEPTED_RECONCILIATION_FAILED')) `
    'Require exact published-resource GET reconciliation after each scoped PublishXml'
$phase22BResumeStart = $deployment.IndexOf('        if ($ResumePhase22BPublishOnly) {')
$phase22BResumeEnd = $deployment.IndexOf('        if ($PublishOnly) {', $phase22BResumeStart)
$phase22BResumeBlock = if ($phase22BResumeStart -ge 0 -and
    $phase22BResumeEnd -gt $phase22BResumeStart) {
    $deployment.Substring($phase22BResumeStart, $phase22BResumeEnd - $phase22BResumeStart)
} else { '' }
Assert-Test ($phase22BResumeBlock -and
    -not $phase22BResumeBlock.Contains('-Method PATCH') -and
    [regex]::Matches(
        $phase22BResumeBlock,
        "Invoke-DataverseRequest -Method POST -Path 'PublishXml'"
    ).Count -eq 1 -and
    $phase22BResumeBlock.Contains('$phase22BUiRelease.status -cne ''READY_FOR_DEPLOYMENT''') -and
    $phase22BResumeBlock.Contains('$target.WebResourceIdentities[$_.Name].WebResourceId') -and
    $phase22BResumeBlock.Contains('$script:Counts.PATCH -ne 0') -and
    $phase22BResumeBlock.Contains('$script:Counts.POST -ne 1') -and
    $phase22BResumeBlock.Contains('-AllowPublishedUniqueIdChange') -and
    $phase22BResumeBlock.Contains('-ExpectedManifestSha256 ([string]$phase22BUiRelease.rollback.backupManifestSha256)') -and
    $phase22BResumeBlock.Contains('$script:Journal.RecoveryBackup = $recoveryBackup') -and
    $phase22BResumeBlock.Contains('resourceSha256.PSObject.') -and
    $phase22BResumeBlock.Contains('Properties[$availabilityName.Split(') -and
    $phase22BResumeBlock.Contains('PHASE_2_2B_PUBLISH_ONLY_OUTCOME_UNRECONCILED') -and
    $deployment.Contains('($currentUniqueId -ne $publishedUniqueId -and -not $AllowDistinctDraftUniqueId)') -and
    $deployment.Contains('(-not $AllowPublishedUniqueIdChange')) `
    'Constrain publish-only recovery to the exact three IDs, no PATCH, one scoped POST, and strict stable identity'
$publishOnlyWork = $deployment.IndexOf('$publishResourceIds =', $phase22BResumeEnd)
$publishOnlyStart = $deployment.LastIndexOf('        if ($PublishOnly) {', $publishOnlyWork)
$tokens = $null
$parseErrors = $null
$deploymentAst = [System.Management.Automation.Language.Parser]::ParseInput($deployment, [ref]$tokens, [ref]$parseErrors)
$publishOnlyIf = @($deploymentAst.FindAll({
    param($node)
    $node -is [System.Management.Automation.Language.IfStatementAst] -and
        $node.Extent.StartOffset -eq ($publishOnlyStart + 8)
}, $true))
$publishOnlyBlock = if ($parseErrors.Count -eq 0 -and $publishOnlyIf.Count -eq 1) {
    $publishOnlyIf[0].Extent.Text
} else { '' }
Assert-Test ($deployment.Contains('[switch]$PublishOnly') -and
    $deployment.Contains('($PublishOnly -and (-not $Apply -or -not $RefreshExisting -or -not $ReleaseNeutralProfile') -and
    $deployment.Contains("'os_/bso/candidate-console-environment.js' = '94a26871f7149458b2d7930049f2e06c2c3914d280ca40bcfc543fbfb9a00117'") -and
    $deployment.Contains("'os_/bso/candidate-console.html' = 'f28b26fa4b7c72ce7cd3fa08d9f25d831334633f0e411fe715d5aa4c7393ef79'") -and
    $deployment.Contains("'os_/bso/candidate-console-policy.js' = 'fbefadd65caa40f2e7f50aaeeb06be2b499822a0e7bc8522ebd131c14f61c0fd'") -and
    $deployment.Contains("'docs\SOLUTION_COMPONENT_INVENTORY.json'") -and
    $deployment.Contains("'docs\RELEASE_INPUT_MANIFEST.json'") -and
    $deployment.Contains("'solutions\Other\Solution.xml'") -and
    $deployment.Contains("'solutions\WebResources\os_\bso'") -and
    $deployment.Contains("'candidate-console*.data.xml'") -and
    $deployment.Contains('$canonicalCandidateConsoleNames.Count -ne 5') -and
    $deployment.Contains('CANDIDATE_CONSOLE_RESOURCE_INVENTORY_DRIFT') -and
    $deployment.Contains('Publish-only mode does not accept replacement content or a baseline snapshot path.') -and
    $deployment.Contains('if (-not ($PublishOnly -or $ReconcilePublishOnly) -and') -and
    $deployment.Contains('($hasEnvironmentResource -or $hasHtmlResource) -and -not $phase22UiRelease') -and
    $deployment.Contains('$runtimeCandidateConsoleNames') -and
    $deployment.Contains('Get-ChildItem -LiteralPath') -and
    $publishOnlyBlock -and
    -not $publishOnlyBlock.Contains('-Method PATCH') -and
    $publishOnlyBlock.Contains('$definitionEquivalence.IsReconciled') -and
    $publishOnlyBlock.Contains('EFFECTIVE_CONTENT_UNVERIFIED') -and
    $publishOnlyBlock.Contains('$publishResourceIds.Add($resourceId)') -and
    $publishOnlyBlock.Contains('CANDIDATE_CONSOLE_SOURCE_CONTENT_DRIFT:$($resource.Name)') -and
    $publishOnlyBlock.Contains('Stop-PublishOnlyPreflight') -and
    $publishOnlyBlock.Contains('TargetedResourceCount = $resources.Count') -and
    $publishOnlyBlock.Contains('ResourcePatchCount = $script:Counts.PATCH') -and
    $publishOnlyBlock.Contains('ResourcePostCount = 0') -and
    $publishOnlyBlock.Contains('$script:Counts.POST -ne [int]$publishAttempted') -and
    $publishOnlyBlock.Contains('PublishXmlCount = [int]$publishAttempted') -and
    $publishOnlyBlock.Contains('CANDIDATE_CONSOLE_PUBLICATION_OUTCOME_AMBIGUOUS') -and
    $publishOnlyBlock.Contains('CANDIDATE_CONSOLE_FULL_PUBLICATION_SET_RECONCILED') -and
    $publishOnlyBlock.Contains('$script:Journal.PrePublishHashes[$resource.Name] -cne $state.CurrentSha256') -and
    $publishOnlyBlock.Contains('SolutionMembershipFingerprintBefore = $solutionMembershipHashBefore') -and
    $publishOnlyBlock.Contains('$solutionMembershipHashAfter -cne $solutionMembershipHashBefore') -and
    $publishOnlyBlock.Contains('$runtimeCandidateConsoleNamesAfter') -and
    $publishOnlyBlock.Contains('SolutionMembershipUnchanged = $true') -and
    $publishOnlyBlock.Contains('SiteMapPatchCount = 0')) `
    'Inspect and pin the complete Candidate Console set, publish only matching unpublished resources once, then reconcile every hash'
$publishOnlyPostCalls = [regex]::Matches(
    $publishOnlyBlock,
    "Invoke-DataverseRequest -Method POST -Path 'PublishXml'"
)
$hashGateIndex = $publishOnlyBlock.IndexOf('if ($state.CurrentSha256 -cne $expectedHash)')
$publishDispatchIndex = $publishOnlyBlock.IndexOf("Invoke-DataverseRequest -Method POST -Path 'PublishXml'")
Assert-Test ($publishOnlyPostCalls.Count -eq 1 -and
    $hashGateIndex -ge 0 -and $publishDispatchIndex -gt $hashGateIndex -and
    $publishOnlyBlock.Contains('CANDIDATE_CONSOLE_PUBLICATION_OUTCOME_AMBIGUOUS') -and
    $publishOnlyBlock.Contains('AMBIGUOUS_RESPONSE_GET_RECONCILED') -and
    $publishOnlyBlock.Contains('ResourcePostCount = 0') -and
    $publishOnlyBlock.Contains('$script:Counts.POST -ne [int]$publishAttempted')) `
    'Reserve at most one PublishXml after integrity gates and reconcile ambiguous outcomes without retry'
$reconcileAnchor = $deployment.IndexOf('$navMember =')
$reconcileStart = $deployment.IndexOf('    if ($ReconcilePublishOnly) {', $reconcileAnchor)
$reconcileStop = $deployment.IndexOf('    if (-not $Apply -and -not $Continue) {', $reconcileStart)
$reconcileBlock = if ($reconcileStart -ge 0 -and $reconcileStop -gt $reconcileStart) {
    $deployment.Substring($reconcileStart, $reconcileStop - $reconcileStart)
} else { '' }
Assert-Test ($deployment.Contains('[switch]$ReconcilePublishOnly') -and
    $deployment.Contains('Read-only publication reconciliation requires the exact five-resource set and an existing journal.') -and
    $reconcileBlock -and
    -not $reconcileBlock.Contains('Invoke-DataverseRequest -Method POST') -and
    -not $reconcileBlock.Contains('Invoke-DataverseRequest -Method PATCH') -and
    $reconcileBlock.Contains('GET_ONLY') -and
    $reconcileBlock.Contains('Add-Member -NotePropertyName ReadOnlyReconciliation') -and
    $reconcileBlock.Contains('$script:Journal.PrePublishHashes.PSObject.Properties[') -and
    $reconcileBlock.Contains('EFFECTIVE_EVIDENCE_MISSING:$($resource.Name)') -and
    $reconcileBlock.Contains('HASH_MISMATCH:$($resource.Name)') -and
    $reconcileBlock.Contains('GET_RECONCILED_AFTER_AMBIGUOUS_RESPONSE') -and
    $reconcileBlock.Contains('CANDIDATE_CONSOLE_PUBLICATION_OUTCOME_AMBIGUOUS')) `
    'Provide a read-only reconciliation path that never retries the reserved ambiguous publication'
$resourceSelection = $deployment.IndexOf('$resources = @($allResources | Where-Object { $RefreshResourceNames -ccontains $_.Name })')
$publishLabel = $deployment.IndexOf('$publishLabel = "$($resources.Count) exact web resources scoped PublishXml"')
Assert-Test ($deployment.Contains('[string[]]$RefreshResourceNames = @()') -and
    $deployment.Contains('if ($Continue -or (-not $RefreshExisting -and -not $CreateNewResources))') -and
    $deployment.Contains('$RefreshResourceNames.Count -ne 5') -and
    $deployment.Contains('$selectedResourceNames') -and
    $resourceSelection -ge 0 -and $publishLabel -gt $resourceSelection -and
    $deployment.Contains('$publishEntry = @($script:Journal.Dispatches | Where-Object Name -CEQ $publishLabel)[0]') -and
    $deployment.Contains('foreach ($resourceId in $script:Journal.ResourceIds)')) `
    'Require the complete five-resource selection and scope PublishXml to only pending canonical web resources'
Assert-Test ($deployment.Contains('[switch]$CreateNewResources') -and
    $deployment.Contains('New-resource creation is restricted to the two exact Candidate Console configuration resources.') -and
    $deployment.Contains('$environmentConfiguration.environmentId -ine $target.EnvironmentId') -and
    $deployment.Contains('$environmentConfiguration.candidateOperationMode -notin @('''', ''BsoSynthetic'', ''SingleUserDev'')') -and
    $deployment.Contains('$null -ne $environmentConfiguration.PSObject.Properties[''availabilityEnabled'']') -and
    $deployment.Contains('Generated environment files must remain outside the repository.') -and
    $deployment.Contains('[string]$EnvironmentHtmlPath') -and
    $deployment.Contains('Generated HTML differs from the checked-in source except for the verified environment cache token.') -and
    $deployment.Contains('candidate-console-environment.js') -and
    $deployment.Contains('candidate-console-policy.js')) `
    'Restrict creation to the two configuration resources and verify the external DEV configuration before dispatch'
Assert-Test ($deployment.Contains('[switch]$ReleaseNeutralProfile') -and
    $deployment.Contains('Release-neutral refresh is restricted to the existing environment configuration and matching HTML resources.') -and
    $deployment.Contains('if ($ReleaseNeutralProfile -and -not $PublishOnly -and -not $ReconcilePublishOnly)') -and
    $deployment.Contains("if (`$ReleaseNeutralProfile -and -not `$PublishOnly -and -not `$ReconcilePublishOnly -and") -and
    $deployment.Contains('Release-neutral source baseline published/current bytes do not match the accepted baseline.') -and
    $deployment.Contains('-not $_.PublishedMatchesCurrent') -and
    $deployment.Contains('CANDIDATE_CONSOLE_SOURCE_BASELINE_UNRECONCILED') -and
    $deployment.Contains('$environmentConfiguration.mode -cne ''UNCONFIGURED''') -and
    $deployment.Contains('$environmentConfiguration.candidateCoreEnabled -ne $false') -and
    $deployment.Contains('$environmentConfiguration.syntheticDataOnly -ne $true') -and
    $deployment.Contains('$environmentConfiguration.devDirectWriteFallbackEnabled -ne $false') -and
    $deployment.Contains('$environmentConfiguration.diagnosticsMode -cne ''OFF''')) `
    'Permit only the exact fail-closed release-neutral configuration and HTML refresh'
Assert-Test ($deployment.Contains('[string]$BaselineSnapshotPath') -and
    $deployment.Contains('Baseline snapshot capture requires a new external path and a read-only release-neutral or exact Phase 2.2A/2.2B existing-resource preflight.') -and
    $deployment.Contains('PublishedContentBase64 = [Convert]::ToBase64String($publishedBytes)') -and
$deployment.Contains('CurrentContentBase64 = [Convert]::ToBase64String($remoteBytes)') -and
$deployment.Contains('PublishedMatchesCurrent') -and
    $deployment.Contains('CANDIDATE_CONSOLE_SOURCE_BASELINE_UNRECONCILED') -and
    $deployment.Contains('BaselineVersionsMatch = $baselineVersionsMatch')) `
    'Capture exact published and effective resource bytes outside the repository and block on version drift'
Assert-Test ($deployment.Contains('"%24select=webresourceid,name,displayname,webresourcetype,content,componentstate,modifiedon"') -and
    $deployment.Contains('PublishedComponentState = $published.componentstate') -and
    $deployment.Contains('PublishedModifiedOn = $published.modifiedon')) `
    'Select every published baseline property that the StrictMode snapshot reads'
Assert-Test ($deployment.Contains('$publishedMatchesCurrent = $null') -and
    -not $deployment.Contains('$publishedMatchesEffective')) `
    'Initialize the published/current comparison for refreshes without a baseline snapshot'
Assert-Test ($deployment.Contains('CANDIDATE_CONSOLE_CONFIG_RESOURCES_PREFLIGHT_READY') -and
    $deployment.Contains('if (-not $Continue -and -not $CreateNewResources -and -not $RefreshExisting)') -and
    $deployment.Contains('NOT_REQUIRED_EXISTING_NAVIGATION_RECONCILED') -and
    $deployment.Contains('Assert-PublishedWebResourceReadback')) `
    'Create only the selected configuration resources, preserve the sitemap, and reconcile published bytes'
Assert-Test ($deployment.Contains('if (-not $Continue -and -not $CreateNewResources -and -not $RefreshExisting)') -and
    $deployment.Contains('if ($CreateNewResources -or $RefreshExisting)') -and
    $deployment.Contains('PublishXmlScope = "$($resources.Count) exact web resources"') -and
    $deployment.Contains('PublishAllXml = 0') -and
    $deployment.Contains('AutomaticRetries = 0') -and
    -not $deployment.Contains("-Path 'PublishAllXml'") -and
    -not $deployment.Contains('-Path "PublishAllXml"')) `
    'Refresh selected WebResources only, with no app/sitemap publication, global publish, or retry'
Assert-Test ($deployment.Contains('[switch]$DevelopmentSourceAhead') -and
    $deployment.Contains("'os_/bso/candidate-console.html' = 'b432193ef8e6dff640847867d680fbfbd851a7e7548eee99b9281920da29e12d'") -and
    $deployment.Contains("'os_/bso/candidate-console-policy.js' = 'fbefadd65caa40f2e7f50aaeeb06be2b499822a0e7bc8522ebd131c14f61c0fd'") -and
    $deployment.Contains("'os_/bso/candidate-console.js' = 'd926e4ddc15ff33524b6cb33582d0bad527294b17eee6a58d8c27015ca9684e8'") -and
    $deployment.Contains('[string]$NormalModeReleaseManifestPath') -and
    $deployment.Contains("'NORMAL_MODE_SINGLEUSERDEV_PRESERVING'") -and
    $deployment.Contains("'EXTERNAL_TARGET_CONFIGURATION'") -and
    $deployment.Contains("'EXTERNAL_TARGET_HTML'") -and
    $deployment.Contains('Development source-ahead refresh requires the exact reviewed resource set and matching external DEV configuration.') -and
    $deployment.Contains('CANDIDATE_CONSOLE_NORMAL_MODE_RELEASE_PREFLIGHT_READY') -and
    $deployment.Contains('CANDIDATE_CONSOLE_NORMAL_MODE_RELEASE_PUBLISHED') -and
    $deployment.Contains('NORMAL_MODE_RELEASE_AUTHORIZATION_REQUIRED') -and
    $deployment.Contains('$environmentConfiguration.normalModeEnabled -ne $true') -and
    $deployment.Contains('SourceAheadReleaseScope = [string]$sourceAheadRelease.scope') -and
    $deployment.Contains('[string]::IsNullOrWhiteSpace($EnvironmentConfigurationPath)') -and
    $deployment.Contains('[string]::IsNullOrWhiteSpace($EnvironmentHtmlPath)') -and
    $deployment.Contains('$null -ne $environmentConfiguration.PSObject.Properties[''availabilityEnabled'']') -and
    $deployment.Contains('$RefreshResourceNames.Count -ne $allowedDevelopmentNames.Count') -and
    $deployment.Contains('CANDIDATE_CONSOLE_DEV_SOURCE_AHEAD_PREFLIGHT_READY') -and
    $deployment.Contains('CANDIDATE_CONSOLE_DEV_SOURCE_AHEAD_REFRESHED') -and
    $deployment.Contains('PublishXmlScope = "$($resources.Count) exact web resources"') -and
    $deployment.Contains('SiteMapPatchCount = 0') -and
    $deployment.Contains('AutomaticRetries = 0') -and
    $deployment.Contains('$_.Name -cne ''candidate-console-availability.js''') -and
    -not $deployment.Contains("Invoke-DataverseRequest -Method POST -Path 'PublishAllXml'") -and
    -not $deployment.Contains('PublishXmlCount = 0')) `
    'DEV source-ahead path pins only the reviewed HTML, policy, and JavaScript with scoped publication'
$normalOnlyManifestPath = Join-Path $root 'docs\CANDIDATE_CONSOLE_NORMAL_ONLY_RELEASE_MANIFEST.json'
$normalOnlyManifest = Get-Content -LiteralPath $normalOnlyManifestPath -Raw | ConvertFrom-Json
$normalOnlyHtmlPin = @($normalOnlyManifest.resources | Where-Object name -CEQ 'os_/bso/candidate-console.html')
$normalOnlyScriptPin = @($normalOnlyManifest.resources | Where-Object name -CEQ 'os_/bso/candidate-console.js')
$normalOnlyResourceNames = @($normalOnlyManifest.resources.name | Sort-Object -CaseSensitive)
$currentScriptHash = (Get-FileHash -LiteralPath $scriptPath -Algorithm SHA256).Hash.ToLowerInvariant()
Assert-Test ($deployment.Contains('docs\CANDIDATE_CONSOLE_NORMAL_ONLY_RELEASE_MANIFEST.json') -and
    $deployment.Contains("'NORMAL_ONLY_OWNER_UI'") -and
    $deployment.Contains('NORMAL_ONLY_UI_RELEASE_AUTHORIZATION_REQUIRED') -and
    $deployment.Contains('CANDIDATE_CONSOLE_NORMAL_ONLY_RELEASE_PREFLIGHT_READY') -and
    $deployment.Contains('CANDIDATE_CONSOLE_NORMAL_ONLY_RELEASE_PUBLISHED') -and
    $normalOnlyManifest.scope -ceq 'NORMAL_ONLY_OWNER_UI' -and
    $normalOnlyManifest.customApiChanges -eq 0 -and
    $normalOnlyManifest.environmentConfigurationChanges -eq 0 -and
    @($normalOnlyManifest.resources).Count -eq 2 -and
    [string]::Join('|', $normalOnlyResourceNames) -ceq
        'os_/bso/candidate-console.html|os_/bso/candidate-console.js' -and
    $normalOnlyHtmlPin.Count -eq 1 -and
    $normalOnlyHtmlPin[0].sha256 -ceq 'EXTERNAL_TARGET_HTML' -and
    $normalOnlyHtmlPin[0].templateSha256 -ceq
        'f34010688d14f556a277775622efed4c0271a2c04e95719b17e98eebcce117c1' -and
    $normalOnlyScriptPin.Count -eq 1 -and
    $normalOnlyScriptPin[0].sha256 -ceq
        'e75debd7bf87847dc0d96df3e9a16290a9c7915fd1480d18242ac70759114bae' -and
    $normalOnlyScriptPin[0].sha256 -ceq $normalOnlyScriptPin[0].deployedSha256 -and
    $normalOnlyManifest.uiContract.dataModeSelectorRemoved -eq $true -and
    $normalOnlyManifest.uiContract.defaultReferenceMode -ceq 'NORMAL' -and
    $normalOnlyManifest.uiContract.devDirectWriteFallbackEnabled -eq $false -and
    $normalOnlyManifest.outlookAvailability.providerTrust -ceq 'BLOCKED' -and
    $normalOnlyManifest.outlookAvailability.availabilityRequestsEnabled -eq $false -and
    $normalOnlyManifest.outlookAvailability.automaticScheduleSaveEnabled -eq $false -and
    $html.Contains("candidate-console.js?v=$($currentScriptHash.Substring(0, 12))")) `
    'Pin the NORMAL-only two-resource release, preserve blocked availability, and cache-bust the changed Console script'
$phase22AManifestPath = Join-Path $root 'docs\CANDIDATE_CONSOLE_PHASE_2_2A_RELEASE_MANIFEST.json'
$phase22AManifest = Get-Content -LiteralPath $phase22AManifestPath -Raw | ConvertFrom-Json
$phase22AResourceMap = @{}
foreach ($resource in $phase22AManifest.resources) {
    $phase22AResourceMap[[string]$resource.name] = $resource
}
$phase22AResourceNames = @($phase22AResourceMap.Keys | Sort-Object -CaseSensitive)
$phase22BManifestPath = Join-Path $root 'docs\CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_MANIFEST.json'
$phase22BManifestRaw = Get-Content -LiteralPath $phase22BManifestPath -Raw
$phase22BManifest = $phase22BManifestRaw | ConvertFrom-Json
$phase22BManifestJson = [System.Text.Json.JsonDocument]::Parse($phase22BManifestRaw)
$phase22BWindowJson = $phase22BManifestJson.RootElement.GetProperty(
    'exclusivePublishingWindowDetails'
)
$phase22BCoordinationReceiptLocal = $phase22BWindowJson.
    GetProperty('coordinationReceiptTimestampLocal').GetString()
$phase22BCoordinationObservedUtc = $phase22BWindowJson.
    GetProperty('coordinationObservedAtUtc').GetString()
$phase22BPreviousCoordinationUtc = $phase22BWindowJson.
    GetProperty('previousCoordinationObservedAtUtc').GetString()
$phase22BManifestJson.Dispose()
$phase22BResourceMap = @{}
foreach ($resource in $phase22BManifest.resources) {
    $phase22BResourceMap[[string]$resource.name] = $resource
}
$phase22BResourceNames = @($phase22BResourceMap.Keys | Sort-Object -CaseSensitive)
$phase22CLocalManifestPath = Join-Path $root 'docs\CANDIDATE_CONSOLE_PHASE_2_2C_LOCAL_MANIFEST.json'
$phase22CLocalManifest = Get-Content -LiteralPath $phase22CLocalManifestPath -Raw | ConvertFrom-Json
$phase22CLocalResourceMap = @{}
foreach ($resource in $phase22CLocalManifest.resources) {
    $phase22CLocalResourceMap[[string]$resource.name] = $resource
}
$currentHtmlHash = (Get-FileHash -LiteralPath $htmlPath -Algorithm SHA256).Hash.ToLowerInvariant()
$currentStyleHash = (Get-FileHash -LiteralPath $stylePath -Algorithm SHA256).Hash.ToLowerInvariant()
$currentScriptHash = (Get-FileHash -LiteralPath $scriptPath -Algorithm SHA256).Hash.ToLowerInvariant()
$phase22CReleaseManifestPath = Join-Path $root 'docs\CANDIDATE_CONSOLE_PHASE_2_2C_RELEASE_MANIFEST.json'
$phase22CReleaseManifest = Get-Content -LiteralPath $phase22CReleaseManifestPath -Raw | ConvertFrom-Json
$phase22CReleaseResourceMap = @{}
foreach ($resource in $phase22CReleaseManifest.resources) {
    $phase22CReleaseResourceMap[[string]$resource.name] = $resource
}
Assert-Test ($phase22CLocalManifest.scope -ceq 'PHASE_2_2C_AUTOMATIC_SLOT_DISCOVERY_UX' -and
    $phase22CLocalManifest.status -ceq 'LOCAL_ONLY_NOT_DEPLOYED' -and
    $phase22CLocalManifest.baseline.manifest -ceq 'CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_MANIFEST.json' -and
    $phase22CLocalManifest.baseline.releaseStatus -ceq 'PUBLISHED' -and
    $phase22CLocalManifest.deployment.eligible -eq $false -and
    $phase22CLocalManifest.availability.providerOperationalInVerifiedBaseline -eq $false -and
    $phase22CLocalManifest.availability.onlineTaOnlySupported -eq $false -and
    $phase22CLocalResourceMap['os_/bso/candidate-console.html'].sha256 -ceq $phase22CReleaseResourceMap['os_/bso/candidate-console.html'].sha256 -and
    $phase22CLocalResourceMap['os_/bso/candidate-console.css'].sha256 -ceq $phase22CReleaseResourceMap['os_/bso/candidate-console.css'].sha256 -and
    $phase22CLocalResourceMap['os_/bso/candidate-console.js'].sha256 -ceq $phase22CReleaseResourceMap['os_/bso/candidate-console.js'].sha256 -and
    $phase22CLocalResourceMap['os_/bso/candidate-console.html'].previousSha256 -ceq
        $phase22BResourceMap['os_/bso/candidate-console.html'].sha256 -and
    $phase22CLocalResourceMap['os_/bso/candidate-console.css'].previousSha256 -ceq
        $phase22BResourceMap['os_/bso/candidate-console.css'].sha256 -and
    $phase22CLocalResourceMap['os_/bso/candidate-console.js'].previousSha256 -ceq
        $phase22BResourceMap['os_/bso/candidate-console.js'].sha256 -and
    $phase22CLocalManifest.uiContract.availabilityAutomaticallyDebounced -eq $true -and
    $phase22CLocalManifest.uiContract.confirmBookingEnabled -eq $false -and
    $phase22CLocalManifest.uiContract.onlineScheduleWritesEnabled -eq $false -and
    $phase22CLocalManifest.uiContract.manualSchedulingPreserved -eq $true -and
    $html.Contains("candidate-console.js?v=$($currentScriptHash.Substring(0, 12))") -and
    $html.Contains("candidate-console.css?v=$($currentStyleHash.Substring(0, 12))")) `
    'Pin the separate local-only Phase 2.2C source, preserve Phase 2.2B ancestry, and validate cache tokens'
Assert-Test ($phase22CReleaseManifest.scope -ceq 'PHASE_2_2C_AUTOMATIC_SLOT_DISCOVERY_UI_ONLY' -and
    $phase22CReleaseManifest.status -ceq 'PUBLISHED' -and
    $phase22CReleaseManifest.sourceManifest -ceq 'CANDIDATE_CONSOLE_PHASE_2_2C_LOCAL_MANIFEST.json' -and
    $phase22CReleaseManifest.ancestor.manifest -ceq 'CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_MANIFEST.json' -and
    $phase22CReleaseManifest.deploymentHelperCompatibility -ceq 'SUPPORTED_PHASE_2_2C_MANIFEST' -and
    $phase22CReleaseManifest.preflight.deployerCompatibility -ceq
        'SUPPORTED_PHASE_2_2C_MANIFEST' -and
    $phase22CReleaseManifest.preflight.publisherCoordination -ceq
        'OWNER_ATTESTED_FOR_CURRENT_EXECUTION' -and
    $phase22CReleaseManifest.ancestor.resources[0].publishedVersion -ceq '15894657' -and
    $phase22CReleaseManifest.ancestor.resources[1].publishedVersion -ceq '15894647' -and
    $phase22CReleaseManifest.ancestor.resources[2].publishedVersion -ceq '15894652' -and
    $phase22CReleaseManifest.rollback.backupCapturedReadOnly -eq $true -and
    $phase22CReleaseManifest.rollback.backupManifestSha256 -ceq
        'ddecdbd01d8fa66d23e78fc7203e8430f159d3b72dc29d02ef91fa0084911a1f' -and
    $phase22CReleaseManifest.deployment.readyForDeployment -eq $false -and
    $phase22CReleaseManifest.deployment.eligible -eq $false -and
    $phase22CReleaseManifest.deployment.patchesDispatched -eq 3 -and
    $phase22CReleaseManifest.deployment.publishXmlDispatched -eq 1 -and
    $phase22CReleaseManifest.deployment.writesPerformed -eq $true -and
    $phase22CReleaseManifest.publication.result -ceq 'PUBLISHED_AND_INDEPENDENTLY_VERIFIED' -and
    $phase22CReleaseManifest.publication.ownerBrowserAcceptance -ceq 'PENDING' -and
    $phase22CReleaseResourceMap['os_/bso/candidate-console.html'].sha256 -ceq $phase22CLocalResourceMap['os_/bso/candidate-console.html'].sha256 -and
    $phase22CReleaseResourceMap['os_/bso/candidate-console.css'].sha256 -ceq $phase22CLocalResourceMap['os_/bso/candidate-console.css'].sha256 -and
    $phase22CReleaseResourceMap['os_/bso/candidate-console.js'].sha256 -ceq $phase22CLocalResourceMap['os_/bso/candidate-console.js'].sha256 -and
    $phase22CReleaseResourceMap['os_/bso/candidate-console.html'].cacheReferences.javascript -ceq
        "candidate-console.js?v=$($phase22CReleaseResourceMap['os_/bso/candidate-console.js'].sha256.Substring(0, 12))" -and
    $phase22CReleaseResourceMap['os_/bso/candidate-console.html'].cacheReferences.stylesheet -ceq
        "candidate-console.css?v=$($phase22CReleaseResourceMap['os_/bso/candidate-console.css'].sha256.Substring(0, 12))") `
    'Pin the published Phase 2.2C release and its independent verification evidence'
$polishManifest = Get-Content -LiteralPath (Join-Path $root 'docs\CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_LOCAL_MANIFEST.json') -Raw | ConvertFrom-Json
$polishReleaseManifest = Get-Content -LiteralPath (Join-Path $root 'docs\CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_RELEASE_MANIFEST.json') -Raw | ConvertFrom-Json
$phase22DManifest = Get-Content -LiteralPath (Join-Path $root 'docs\CANDIDATE_CONSOLE_PHASE_2_2D_LOCAL_MANIFEST.json') -Raw | ConvertFrom-Json
$polishMap = @{}
foreach ($resource in $polishManifest.resources) { $polishMap[[string]$resource.name] = $resource }
$phase22DMap = @{}
foreach ($resource in $phase22DManifest.resources) { $phase22DMap[[string]$resource.name] = $resource }
$combinedSource = Get-Content -LiteralPath (Join-Path $root 'docs\P0_RUNTIME_COMBINED_SOURCE_MANIFEST.json') -Raw | ConvertFrom-Json
$localSource = Get-Content -LiteralPath (Join-Path $root 'docs\CANDIDATE_CONSOLE_SYNTHETIC_LIST_LOCAL_MANIFEST.json') -Raw | ConvertFrom-Json
$handoffSource = Get-Content -LiteralPath (Join-Path $root 'docs\CANDIDATE_CONSOLE_CUSTOM_PAGE_HANDOFF_LOCAL_MANIFEST.json') -Raw | ConvertFrom-Json
$handoffSourceMap = @{}
foreach ($resource in $handoffSource.resources) { $handoffSourceMap[[string]$resource.name] = $resource.sha256 }
$freeBusyRelease = Get-Content -LiteralPath (Join-Path $root 'docs\CANDIDATE_CONSOLE_FREEBUSY_CUSTOM_PAGE_RELEASE_MANIFEST.json') -Raw | ConvertFrom-Json
$freeBusyReleaseMap = @{}
foreach ($resource in $freeBusyRelease.resources) { $freeBusyReleaseMap[[string]$resource.name] = $resource.sha256 }
$assistantV2Manifest = Get-Content -LiteralPath (Join-Path $root 'docs\CANDIDATE_CONSOLE_SCHEDULING_ASSISTANT_V2_LOCAL_MANIFEST.json') -Raw | ConvertFrom-Json
$assistantV2Map = @{}
foreach ($resource in $assistantV2Manifest.resources) { $assistantV2Map[[string]$resource.name] = $resource.sha256 }
Assert-Test ($polishManifest.status -ceq 'LOCAL_ONLY_NOT_DEPLOYED' -and
    $polishManifest.deployment.eligible -eq $false -and
    $polishManifest.deployment.helperCompatibility -ceq 'SUPPORTED_PHASE_2_2C_POLISH_MANIFEST' -and
    @($polishManifest.resources).Count -eq 3 -and
    @($polishManifest.resources | Where-Object {
        $_.previousSha256 -cne $phase22CReleaseResourceMap[[string]$_.name].sha256 -or
        $_.webResourceId -cne $phase22CReleaseResourceMap[[string]$_.name].webResourceId
    }).Count -eq 0 -and
    $polishReleaseManifest.status -ceq 'PUBLISHED' -and
    @($polishReleaseManifest.publication.resources | Where-Object {
        $_.sha256 -cne $polishMap[[string]$_.name].sha256
    }).Count -eq 0) `
    'Preserve the immutable Phase 2.2C polish source and published release pins'
Assert-Test ($phase22DManifest.status -ceq 'LOCAL_ONLY_NOT_DEPLOYED' -and
    $phase22DManifest.deployment.eligible -eq $false -and
    $phase22DManifest.ancestorManifest -ceq 'CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_RELEASE_MANIFEST.json' -and
    $phase22DManifest.deployment.blocker -ceq
        'LIVE_FLOW_DRAFT_AND_OFFICIAL_BSO_SYNTHETIC_SCOPE_UNAVAILABLE' -and
    @($phase22DManifest.resources).Count -eq 3 -and
    @($phase22DManifest.resources | Where-Object {
        $_.previousSha256 -cne $polishMap[[string]$_.name].sha256 -or
        $_.webResourceId -cne $polishMap[[string]$_.name].webResourceId
    }).Count -eq 0 -and
    $phase22DMap['os_/bso/candidate-console.html'].sha256 -ceq '5b04b546afd835f798c6b1cd0a4b8ba876f27df97573c6c91060aeb200ce6324' -and
    $phase22DMap['os_/bso/candidate-console.css'].sha256 -ceq 'c6a22d22af4213cc1a50ec9deb0546603feb4c4eb5be9a501d70b25c98c7c0aa' -and
    $phase22DMap['os_/bso/candidate-console.js'].sha256 -ceq 'de47a76594281b84ae56005fd1227d4de209a77cea903eeab1d96cbf107703a6' -and
    $phase22DMap['os_/bso/candidate-console.html'].cacheReferences.javascript -ceq 'candidate-console.js?v=de47a7659428' -and
    $phase22DMap['os_/bso/candidate-console.html'].cacheReferences.stylesheet -ceq 'candidate-console.css?v=c6a22d22af42' -and
    $combinedSource.deploymentEligible -eq $false -and
    $localSource.deploymentEligible -eq $false -and
    $localSource.ancestorManifest -ceq 'P0_RUNTIME_COMBINED_SOURCE_MANIFEST.json' -and
    $handoffSource.deploymentEligible -eq $false -and
    $handoffSource.ancestorManifest -ceq 'CANDIDATE_CONSOLE_SCHEDULING_2_4_RELEASE_MANIFEST.json' -and
    $handoffSourceMap['os_/bso/candidate-console.html'] -ceq 'f07bee35cf6a8f12b750deb7a048e253d228bf518c9b6b9295b8fdaceb48d9ff' -and
    $handoffSourceMap['os_/bso/candidate-console.css'] -ceq $currentStyleHash -and
    $handoffSourceMap['os_/bso/candidate-console.js'] -ceq 'bfb6865eff5870bb9aa2f464043b5f67ae4a18ba99212435f913a20ab68da6ee' -and
    $freeBusyReleaseMap['os_/bso/candidate-console.css'] -ceq $currentStyleHash -and
    $freeBusyReleaseMap['os_/bso/candidate-console.js'] -ceq 'eb21af546b7630ff8b3cebd49d8b439b3b87a3808701a54ce1d94069c7f38fe9' -and
    $freeBusyReleaseMap['os_/bso/candidate-console.html'] -ceq 'e0bbb322ae8c25a3583cfa2c0dd428818a6bd9cac9b4564d974ffb18a0ff6fe9' -and
    $assistantV2Manifest.deploymentEligible -eq $false -and
    $assistantV2Manifest.status -ceq 'LOCAL_ONLY_NOT_DEPLOYED' -and
    $assistantV2Map['os_/bso/candidate-console.html'] -ceq $currentHtmlHash -and
    $assistantV2Map['os_/bso/candidate-console.css'] -ceq $currentStyleHash -and
    $assistantV2Map['os_/bso/candidate-console.js'] -ceq $currentScriptHash -and
    $html.Contains("candidate-console.js?v=$($currentScriptHash.Substring(0, 12))")) `
    'Preserve historical Phase 2.2D, handoff and Free/Busy release pins and verify the local Scheduling Assistant V2 Console hashes'
Assert-Test ($deployment.Contains('[string]$CandidateConsoleReleaseManifestPath') -and
    $deployment.Contains('[string]$CandidateConsolePhase22CReleaseManifestPath') -and
    $deployment.Contains('Get-CandidateConsolePhase22CReleasePlan') -and
    $deployment.Contains('Test-CandidateConsoleReleaseState') -and
    $deployment.Contains('New-CandidateConsoleReleasePublishXml') -and
    $deployment.Contains('SUPPORTED_PHASE_2_2C_MANIFEST') -and
    $deployment.Contains('-AllowPublishedUniqueIdChange') -and
    -not $deployment.Contains("-Path 'PublishAllXml'")) `
    'Accept only the versioned 2.2B/2.2C release profiles and preserve exact-ID, state, and layer-safe identity gates'
Assert-Test ($phase22AManifest.scope -ceq 'PHASE_2_2A_UNIFIED_ROUND1_UI' -and
    $phase22AManifest.environmentName -ceq 'VN LMV IT' -and
    $phase22AManifest.appUniqueName -ceq 'srapp' -and
    $phase22AManifest.solutionUniqueName -ceq 'os_sr_bso_rs_support' -and
    $phase22AManifest.ownerAuthorization -ceq 'APPROVED_IN_DEPLOYMENT_REQUEST' -and
    @($phase22AManifest.resources).Count -eq 3 -and
    [string]::Join('|', $phase22AResourceNames) -ceq
        'os_/bso/candidate-console.css|os_/bso/candidate-console.html|os_/bso/candidate-console.js' -and
    $phase22AManifest.deployment.resourceCount -eq 3 -and
    $phase22AManifest.deployment.publishAllXml -eq 0 -and
    $phase22AManifest.deployment.candidateOrScheduleWrites -eq 0 -and
    $phase22AManifest.deployment.providerCalls -eq 0 -and
    $phase22AManifest.deployment.invitations -eq 0 -and
    $phase22AManifest.normalScheduling.providerTrust -ceq 'BLOCKED' -and
    $phase22AManifest.normalScheduling.availabilityRequestsEnabled -eq $false -and
    $phase22AManifest.normalScheduling.confirmBookingEnabled -eq $false -and
    $phase22AManifest.normalScheduling.onlineScheduleWritesEnabled -eq $false) `
    'Preserve the immutable three-resource Phase 2.2A release and its no-provider/no-booking contract'
Assert-Test ($phase22BManifest.scope -ceq 'PHASE_2_2B_INTERVIEW_TYPE_SEGMENTED_UI' -and
    $phase22BManifest.status -cin @('READY_FOR_DEPLOYMENT', 'PUBLISHED') -and
    $phase22BManifest.environmentName -ceq 'VN LMV IT' -and
    $phase22BManifest.appUniqueName -ceq 'srapp' -and
    $phase22BManifest.solutionUniqueName -ceq 'os_sr_bso_rs_support' -and
    $phase22BManifest.ownerDeploymentApproval -ceq 'APPROVED_IN_DEPLOYMENT_REQUEST' -and
    $phase22BManifest.exclusivePublishingWindow -ceq 'CONFIRMED_ACTIVE_FOR_THIS_RELEASE' -and
    $phase22BManifest.exclusivePublishingWindowDetails.start -ceq '2026-11-30T13:00:00+07:00' -and
    $phase22BManifest.exclusivePublishingWindowDetails.end -ceq '2027-11-30T13:00:00+07:00' -and
    $phase22BManifest.exclusivePublishingWindowDetails.timeZone -ceq 'Asia/Ho_Chi_Minh' -and
    $phase22BManifest.exclusivePublishingWindowDetails.exclusivePublisherCoordination -ceq
        'CONFIRMED_BY_OWNER_FOR_THIS_DEPLOYMENT' -and
    $phase22BCoordinationReceiptLocal -ceq
        '2026-11-30T14:46:55.618+07:00' -and
    $phase22BCoordinationObservedUtc -ceq '2026-11-30T07:46:55.618Z' -and
    $phase22BPreviousCoordinationUtc -ceq
        '2026-11-30T06:44:20.285Z' -and
    $phase22BManifest.deploymentHelperCompatibility -ceq 'SUPPORTED_PHASE_2_2B_MANIFEST' -and
    $phase22BManifest.latestReadOnlyPreflight.result -ceq
        'CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_PREFLIGHT_READY' -and
    $phase22BManifest.latestReadOnlyPreflight.coordinationAttestationFreshAtPreflight -eq $true -and
    $phase22BManifest.latestReadOnlyPreflight.productionWrites.patch -eq 0 -and
    $phase22BManifest.latestReadOnlyPreflight.productionWrites.publishXml -eq 0 -and
    $phase22BManifest.latestDeploymentAttempt.result -ceq 'PARTIAL_PATCHES_ACKNOWLEDGED_PUBLISH_NOT_DISPATCHED' -and
    $phase22BManifest.latestDeploymentAttempt.resourcePatchCount -eq 3 -and
    $phase22BManifest.latestDeploymentAttempt.publishXml -ceq 'NOT_DISPATCHED' -and
    $phase22BManifest.latestDeploymentAttempt.rollbackExecuted -eq $false -and
    $phase22BManifest.latestReadOnlyIdentityAudit.classification -ceq
        'EXPECTED_DRAFT_PUBLISHED_LAYER_ID_DISTINCTION' -and
    $phase22BManifest.latestReadOnlyIdentityAudit.publishXmlCount -eq 0 -and
    (($phase22BManifest.status -ceq 'READY_FOR_DEPLOYMENT' -and
        $phase22BManifest.publishOnlyRecoveryPreparation.latestCoordinationStatus -ceq
            'READY_FOR_DEPLOYMENT' -and
        $phase22BManifest.publishOnlyRecoveryPreparation.readyForDeployment -eq $true -and
        $phase22BManifest.publishOnlyRecoveryPreparation.publishXmlDispatched -eq $false) -or
     ($phase22BManifest.status -ceq 'PUBLISHED' -and
        $phase22BManifest.publishOnlyRecoveryPreparation.latestCoordinationStatus -ceq
            'PUBLISHED_VERIFIED' -and
        $phase22BManifest.publishOnlyRecoveryPreparation.readyForDeployment -eq $false -and
        $phase22BManifest.publishOnlyRecoveryPreparation.publishXmlDispatched -eq $true -and
        $phase22BManifest.latestPublishOnlyDeployment.result -ceq
            'PHASE_2_2B_PUBLISH_ONLY_RECONCILED' -and
        $phase22BManifest.latestPublishOnlyDeployment.publishXmlHttpStatus -eq 204 -and
        $phase22BManifest.latestPublishOnlyDeployment.publishXmlCount -eq 1 -and
        $phase22BManifest.latestPublishOnlyDeployment.resourcePatchCount -eq 0 -and
        $phase22BManifest.latestPublishOnlyDeployment.sixResourceInventoryReconciled -eq $true -and
        $phase22BManifest.latestPublishOnlyDeployment.allThreePublishedAndServedHashesMatchSource -eq $true -and
        $phase22BManifest.latestPublishOnlyDeployment.auditWrites -eq 0)) -and
    @($phase22BManifest.resources).Count -eq 3 -and
    [string]::Join('|', $phase22BResourceNames) -ceq
        'os_/bso/candidate-console.css|os_/bso/candidate-console.html|os_/bso/candidate-console.js' -and
    $phase22BResourceMap['os_/bso/candidate-console.html'].sha256 -ceq
        '1a35008a974c42e68ac80afedcb53f33dfc3fbf33a641ebea94a384921af1432' -and
    $phase22BResourceMap['os_/bso/candidate-console.css'].sha256 -ceq
        'b222deb57a2eab7d461b8baf2901091fc278a5921de54f198f2e5e0cc009abb3' -and
    $phase22BResourceMap['os_/bso/candidate-console.js'].sha256 -ceq
        '998badeab4e53c0e12bae99a221cf277d9022dc56325190bca33a51303e56709' -and
    $phase22BResourceMap['os_/bso/candidate-console.html'].previousSha256 -ceq
        $phase22AResourceMap['os_/bso/candidate-console.html'].sha256 -and
    $phase22BManifest.baseline.resources[0].webResourceId -ceq
        'd83e5079-ced1-f111-a05a-7c1e52376817' -and
    $phase22BManifest.baseline.resources[1].webResourceId -ceq
        'dbf3efa7-ced1-f111-a05a-002248a1ba20' -and
    $phase22BManifest.baseline.resources[2].webResourceId -ceq
        '564803aa-ced1-f111-a05c-70a8a581cbfa' -and
    $phase22BResourceMap['os_/bso/candidate-console.css'].previousSha256 -ceq
        $phase22AResourceMap['os_/bso/candidate-console.css'].sha256 -and
    $phase22BResourceMap['os_/bso/candidate-console.js'].previousSha256 -ceq
        $phase22AResourceMap['os_/bso/candidate-console.js'].sha256 -and
    $phase22BResourceMap['os_/bso/candidate-console.html'].cacheReferences.javascript -ceq
        'candidate-console.js?v=998badeab4e5' -and
    $phase22BResourceMap['os_/bso/candidate-console.html'].cacheReferences.stylesheet -ceq
        'candidate-console.css?v=b222deb57a2e' -and
    $phase22BManifest.uiContract.availabilityProviderCallsEnabled -eq $false -and
    $phase22BManifest.uiContract.confirmBookingEnabled -eq $false -and
    $phase22BManifest.uiContract.onlineScheduleWritesEnabled -eq $false -and
    $phase22BManifest.uiContract.manualSchedulingPreserved -eq $true -and
    $phase22BManifest.rollback.liveRollbackTested -eq $false) `
    'Pin the separate Phase 2.2B source, cache references, immutable 2.2A ancestry, and published release evidence'
Assert-Test ($deployment.Contains('[string]$CandidateConsolePhase22AReleaseManifestPath') -and
    $deployment.Contains('CANDIDATE_CONSOLE_PHASE_2_2A_RELEASE_PREFLIGHT_READY') -and
    $deployment.Contains('CANDIDATE_CONSOLE_PHASE_2_2A_RELEASE_PUBLISHED') -and
    $deployment.Contains('Get-ServedWebResourceState') -and
    $deployment.Contains('"?v=$($expectedHash.Substring(0, 12))"') -and
    $deployment.Contains('$state.CurrentSha256 -cne $pin[0].previousSha256') -and
    $deployment.Contains('$state.PublishedSha256 -cne $pin[0].previousSha256') -and
    $deployment.Contains('$state.EffectiveSha256 -cne $pin[0].previousSha256') -and
    $deployment.Contains('CURRENT_PUBLISHED_SERVED_GET_RECONCILED') -and
    $deployment.Contains('CurrentVersionNumber = $state.CurrentVersionNumber') -and
    $deployment.Contains('PublishedVersionNumber = $state.PublishedVersionNumber') -and
    $deployment.Contains('ServedSha256 = $state.EffectiveSha256') -and
    $deployment.Contains('PostPublishState = [ordered]@{}')) `
    'Require previous-baseline matching and current/published/served versioned readback for Phase 2.2A'
Assert-Test ($deployment.Contains('[string]$CandidateConsolePhase22BReleaseManifestPath') -and
    $deployment.Contains("'SUPPORTED_PHASE_2_2B_MANIFEST'") -and
    $deployment.Contains('CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_PREFLIGHT_READY') -and
    $deployment.Contains('CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_PUBLISHED') -and
    $deployment.Contains('CANDIDATE_CONSOLE_PHASE_2_2B_EXCLUSIVE_WINDOW_REQUIRED') -and
    $deployment.Contains('function Get-Phase22BWindowCheck') -and
    $deployment.Contains('$start.ToUniversalTime() -gt $checkedAt') -and
    $deployment.Contains('$checkedAt -ge $end.ToUniversalTime()') -and
    $deployment.Contains("'Asia/Ho_Chi_Minh'") -and
    $deployment.Contains("'CONFIRMED_BY_OWNER_FOR_THIS_DEPLOYMENT'") -and
    $deployment.Contains("'IMMEDIATE_PRE_PATCH'") -and
    $deployment.Contains("'IMMEDIATE_PRE_PUBLISHXML'") -and
    $deployment.Contains('CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_NOT_READY') -and
    $deployment.Contains('CANDIDATE_CONSOLE_PHASE_2_2B_PREWRITE_BASELINE_DRIFT') -and
    $deployment.Contains('CANDIDATE_CONSOLE_PHASE_2_2B_PREPUBLISH_DRIFT') -and
    $deployment.Contains('CANDIDATE_CONSOLE_PHASE_2_2B_CACHE_PIN_INVALID') -and
    $deployment.Contains('$preWriteState.PublishedSha256 -cne [string]$baselinePin.publishedSha256') -and
    $deployment.Contains('$preWriteState.EffectiveSha256 -cne [string]$baselinePin.servedSha256') -and
    $deployment.Contains('$prePublishState.PublishedSha256 -cne') -and
    $deployment.Contains('ExclusivePublishingWindowConfirmed = [bool]$ExclusivePublishingWindowConfirmed') -and
    $deployment.Contains('New-CandidateConsolePublishParameterXml') -and
    $deployment.Contains("Invoke-DataverseRequest -Method POST -Path 'PublishXml'") -and
    -not $deployment.Contains("-Path 'PublishAllXml'")) `
    'Support Phase 2.2B using exact resource pins, cache hashes, fresh layered reads, conditional PATCH and scoped PublishXml'
Assert-Test ($deployment.Contains('$phase22BResourceMap.ContainsKey($Resource.Name)') -and
    $deployment.Contains('$expectedIdentity = $target.WebResourceIdentities[$Resource.Name]') -and
    $deployment.Contains('-AllowDistinctDraftUniqueId:($null -ne $phase22BUiRelease)') -and
    $deployment.Contains('Test-Phase22BPublishableDraft `') -and
    $deployment.Contains('-not $phase22BDraftCheck.IsPublishable') -and
    $deployment.Contains('-not $state.PublishedMatchesCurrent') -and
    $deployment.Contains('$currentVersion -ne ($publishedVersion + 1)')) `
    'Apply Phase 2.2B identity pins only to the three pinned release resources'
$identityStateStart = $deployment.IndexOf('function Get-ExactWebResourceState {')
$identityStateEnd = $deployment.IndexOf('function Get-SolutionMembershipFingerprint', $identityStateStart)
$identityStateBlock = if ($identityStateStart -ge 0 -and $identityStateEnd -gt $identityStateStart) {
    $deployment.Substring($identityStateStart, $identityStateEnd - $identityStateStart)
} else { '' }
$identityAuditStart = $deployment.IndexOf('    if ($InspectPhase22BIdentity) {')
$identityAuditEnd = $deployment.IndexOf('    if ($DevelopmentSourceAhead) {', $identityAuditStart)
$identityAuditBlock = if ($identityAuditStart -ge 0 -and $identityAuditEnd -gt $identityAuditStart) {
    $deployment.Substring($identityAuditStart, $identityAuditEnd - $identityAuditStart)
} else { '' }
Assert-Test ($identityStateBlock.Contains('[switch]$AllowDistinctDraftUniqueId') -and
    $identityStateBlock.Contains('($currentUniqueId -ne $publishedUniqueId -and -not $AllowDistinctDraftUniqueId)') -and
    $identityStateBlock.Contains('CurrentWebResourceIdUnique = [string]$current.Row.webresourceidunique') -and
    $identityStateBlock.Contains('PublishedWebResourceIdUnique = [string]$published.webresourceidunique') -and
    $identityAuditBlock.Contains('-AllowDistinctDraftUniqueId:($resource.Name -in $resources.Name)') -and
    $identityAuditBlock.Contains('-AllowPublishedUniqueIdChange:($resource.Name -in $resources.Name)') -and
    $identityAuditBlock.Contains('CANDIDATE_CONSOLE_RESOURCE_INVENTORY_DRIFT') -and
    $identityAuditBlock.Contains('SOLUTION_MEMBERSHIP_MISMATCH') -and
    $identityAuditBlock.Contains('LAYER_HASH_MISMATCH') -and
    $identityAuditBlock.Contains('LAYER_STATE_MISMATCH') -and
    $identityAuditBlock.Contains('PHASE_2_2B_PUBLISHED_VERIFIED') -and
    $identityAuditBlock.Contains('MIXED_RELEASE_LAYER_STATE') -and
    $identityAuditBlock.Contains('candidate-console-availability.js') -and
    $identityAuditBlock.Contains('InApprovedThreeResourceReleaseScope = $isSelected') -and
    $identityAuditBlock.Contains('RequestCounts = $script:Counts') -and
    $identityAuditBlock.Contains('Writes = 0') -and
    $deployment.Contains('[switch]$InspectPhase22BIdentity') -and
    $deployment.Contains('if ($InspectPhase22BIdentity -and') -and
    $deployment.Contains('CANDIDATE_CONSOLE_PHASE_2_2B_IDENTITY_INSPECTION_RECONCILED')) `
    'Inspect draft/published IDs read-only while keeping distinct-ID allowance isolated to that mode'
$deploymentPath = Join-Path $root 'scripts\Deploy-BsoRsCandidateConsole.ps1'
$windowGateEvidencePath = Join-Path $env:TEMP "bso-rs-phase22b-window-gate-$PID.json"
$windowGateParameters = @{
    Apply = $true
    RefreshExisting = $true
    DevelopmentSourceAhead = $true
    RefreshResourceNames = @(
        'os_/bso/candidate-console.html',
        'os_/bso/candidate-console.css',
        'os_/bso/candidate-console.js'
    )
    CandidateConsolePhase22BReleaseManifestPath = $phase22BManifestPath
    EnvironmentName = 'VN LMV IT'
    OrganizationUrl = 'https://org14938ec2.crm4.dynamics.com'
    ExpectedEnvironmentId = '92e44afb-6c3a-eb1a-8154-4ed51e1e6e42'
    ExpectedOrganizationId = '0706072c-54ea-f011-872b-000d3ab60060'
    EvidencePath = $windowGateEvidencePath
}
$windowGateError = $null
try { & $deploymentPath @windowGateParameters } catch { $windowGateError = $_.Exception.Message }
Assert-Test ($windowGateError -ceq 'CANDIDATE_CONSOLE_PHASE_2_2B_EXCLUSIVE_WINDOW_REQUIRED' -and
    -not (Test-Path -LiteralPath $windowGateEvidencePath)) `
    'Reject Phase 2.2B APPLY without active-window attestation before authentication, evidence creation, or production writes'
Assert-Test ($deployment.Contains('$phase22BaselineCapture = $null -ne $phase22UiRelease') -and
    $deployment.Contains('$resources.Count -eq 3') -and
    $deployment.Contains('Read-only LIVE Phase 2.2A Candidate Console WebResource rollback capture') -and
    $deployment.Contains('Read-only LIVE Phase 2.2B Candidate Console WebResource rollback capture') -and
    $deployment.Contains('if (@($snapshot.Resources).Count -ne $snapshotResourceCount)') -and
    $deployment.Contains('NoProductionWrites = $true') -and
    $deployment.Contains('After separate owner approval only, re-read each resource by original WebResourceId')) `
    'Capture an exact three-resource Phase 2.2A rollback snapshot only during read-only preflight'
Assert-Test ($deployment.Contains('[string]$CandidatePaginationReleaseManifestPath') -and
    $deployment.Contains('docs\CANDIDATE_CORE_PAGINATION_1.0.10_RELEASE_MANIFEST.json') -and
    $deployment.Contains("'CANDIDATE_LIST_PAGINATION_AND_ANSWERED_TO_SCHEDULING'") -and
    $deployment.Contains('$candidatePaginationRelease.customApiChanges -ne $expectedApiChanges') -and
    $deployment.Contains('$expectedApiChanges = if ($recordCallPatch -or $schedulingUiPatch -or $schedulingEnginePatch -or $manualSchedulingPatch) { 0 } else { 5 }') -and
    $deployment.Contains('docs\CANDIDATE_CORE_RECORD_CALL_1.0.11_RELEASE_MANIFEST.json') -and
    $deployment.Contains("'RECORD_CALL_CORRECTION_1.0.11'") -and
    $deployment.Contains('CANDIDATE_PAGINATION_CONFIGURATION_NOT_PRESERVED') -and
    $deployment.Contains('CANDIDATE_CONSOLE_PAGINATION_RELEASE_PREFLIGHT_READY') -and
    $deployment.Contains('CANDIDATE_CONSOLE_PAGINATION_RELEASE_PUBLISHED') -and
    $deployment.Contains('$htmlPin[0].sha256 = $generatedHtmlHash')) `
    'Pin and publish only the two pagination Console resources while preserving the existing NORMAL configuration'
$sourceAheadUnchangedStart = $deployment.IndexOf('$developmentSourceAheadUnchangedNames = @(')
$sourceAheadUnchangedEnd = $deployment.IndexOf(')', $sourceAheadUnchangedStart)
$sourceAheadUnchangedBlock = if ($sourceAheadUnchangedStart -ge 0 -and
    $sourceAheadUnchangedEnd -gt $sourceAheadUnchangedStart) {
    $deployment.Substring($sourceAheadUnchangedStart, $sourceAheadUnchangedEnd - $sourceAheadUnchangedStart)
} else { '' }
Assert-Test ($deployment.Contains('$developmentSourceAheadUnchangedNames = @(') -and
    $sourceAheadUnchangedBlock.Contains("'os_/bso/candidate-console-environment.js'") -and
    -not $sourceAheadUnchangedBlock.Contains("'os_/bso/candidate-console-policy.js'") -and
    $deployment.Contains('Get-ExactWebResourceState') -and
    $deployment.Contains('SelectedForRefresh = $false') -and
    $deployment.Contains('[string]$configurationHash') -and
    $deployment.Contains('unchangedMembershipCount -ne 1') -and
    $deployment.Contains('CANDIDATE_CONSOLE_SOURCE_BASELINE_UNRECONCILED')) `
    'DEV source-ahead preflight proves the unselected live environment configuration before publication'
$paginationManifestPath = Join-Path $root 'docs\CANDIDATE_CORE_PAGINATION_1.0.10_RELEASE_MANIFEST.json'
$paginationManifest = Get-Content -LiteralPath $paginationManifestPath -Raw | ConvertFrom-Json
$paginationResources = @($paginationManifest.exactComponentDelta | Where-Object kind -eq 'WebResource')
$paginationResourceNames = @($paginationResources | ForEach-Object uniqueName | Sort-Object)
$paginationResourceMap = @{}
foreach ($resource in $paginationResources) { $paginationResourceMap[$resource.uniqueName] = $resource }
$recordCallManifest = Get-Content -LiteralPath (
    Join-Path $root 'docs\CANDIDATE_CORE_RECORD_CALL_1.0.11_RELEASE_MANIFEST.json'
) -Raw | ConvertFrom-Json
$recordCallResources = @{}
foreach ($resource in $recordCallManifest.resources) { $recordCallResources[$resource.name] = $resource }
$paginationArtifactPath = if ([string]::IsNullOrWhiteSpace($HistoricalPaginationArtifactPath)) {
    Join-Path $root 'solutions\CandidateCorePackage\bin\Release\os_sr_cact_pkg.1.0.10.nupkg'
} else { $HistoricalPaginationArtifactPath }
$paginationArtifactHash = (Get-FileHash -LiteralPath $paginationArtifactPath -Algorithm SHA256).Hash.ToLowerInvariant()
Assert-Test ($paginationManifest.release.artifactVersion -ceq '1.0.10' -and
    $paginationManifest.release.assemblyVersion -ceq '1.0.10.0' -and
    $paginationManifest.release.deployed -eq $false -and
    $paginationManifest.release.targetIdentityVerifiedThisTurn -is [bool] -and
    [string]::Join('|', $paginationResourceNames) -ceq
        'os_/bso/candidate-console.html|os_/bso/candidate-console.js' -and
    $paginationResourceMap['os_/bso/candidate-console.html'].sourceSha256 -ceq
        $recordCallResources['os_/bso/candidate-console.html'].previousTemplateSha256 -and
    $paginationResourceMap['os_/bso/candidate-console.js'].sourceSha256 -ceq
        $recordCallResources['os_/bso/candidate-console.js'].previousSha256 -and
    $paginationManifest.build.packageSha256 -ceq $paginationArtifactHash -and
    $paginationManifest.customApiContract.existingExecutePrivilege -ceq 'prvReados_sr_cand' -and
    $paginationManifest.rollback.sequence.Count -ge 4) `
    'Pin the 1.0.10 package, exact two-resource delta, additive API contract, and compatible rollback'
Assert-Test ($recordCallManifest.scope -ceq 'RECORD_CALL_CORRECTION_1.0.11' -and
    $recordCallManifest.customApiChanges -eq 0 -and
    $recordCallManifest.environmentConfigurationChanges -eq 0 -and
    $recordCallManifest.customApi.changeDecision.action -ceq 'NO_CHANGE' -and
    $recordCallResources.Count -eq 2 -and
    $recordCallResources['os_/bso/candidate-console.html'].templateSha256 -ceq
        '1ab36c9af984c46374bf0fdf5667bc3c66cdf0ba6fbdb6df111b61a91c92adf7' -and
    $recordCallResources['os_/bso/candidate-console.js'].sha256 -ceq
        'ae973d67820a6c8ab9a5ce3bb52442a6aaee635f8086d80e6c46f82799b7dfac') `
    'Pin the Record Call patch source while preserving the immutable 1.0.10 baseline'

$hash = (Get-FileHash -LiteralPath $scriptPath -Algorithm SHA256).Hash.ToLowerInvariant()
$version = [regex]::Match($html, 'candidate-console\.js\?v=([0-9a-f]+)')
Assert-Test ($version.Success -and $hash.StartsWith($version.Groups[1].Value)) 'Keep the script cache version tied to its content'
$styleHash = (Get-FileHash -LiteralPath $stylePath -Algorithm SHA256).Hash.ToLowerInvariant()
$styleVersion = [regex]::Match($html, 'candidate-console\.css\?v=([0-9a-f]{12})')
Assert-Test ($styleVersion.Success -and $styleHash.StartsWith($styleVersion.Groups[1].Value)) `
    'Keep the stylesheet cache version tied to its content'
$resourceVersions = @(
    @{ Path = $policyPath; Name = 'candidate-console-policy.js' }
)
foreach ($resource in $resourceVersions) {
    $resourceHash = (Get-FileHash -LiteralPath $resource.Path -Algorithm SHA256).Hash.ToLowerInvariant()
    $resourceVersion = [regex]::Match($html, "$([regex]::Escape($resource.Name))\?v=([0-9a-f]+)")
    Assert-Test ($resourceVersion.Success -and $resourceHash.StartsWith($resourceVersion.Groups[1].Value)) `
        "Keep $($resource.Name) cache version tied to its content"
}
$environmentVersion = [regex]::Match($html, 'candidate-console-environment\.js\?v=([0-9a-f]{12})')
Assert-Test ($environmentVersion.Success -and $configuration.Contains('mode: "UNCONFIGURED"')) `
    'Keep the checked-in disabled environment template separate from the externally bound cache version'

$siteMapPath = Join-Path $root 'solutions\AppModuleSiteMaps\srapp\AppModuleSiteMap.xml'
$siteMapXml = [xml](Get-Content -LiteralPath $siteMapPath -Raw)
$siteMapSubAreas = @($siteMapXml.AppModuleSiteMap.SiteMap.Area.Group.SubArea)
$siteMapTitles = @($siteMapSubAreas | ForEach-Object { $_.Titles.Title.Title })
Assert-Test ($siteMapSubAreas.Count -eq 6 -and
    $siteMapSubAreas[0].Id -ceq 'subarea_bso_candidate_management' -and
    $siteMapSubAreas[0].Url -ceq '$webresource:os_/bso/candidate-console.html' -and
    [string]::Join('|', $siteMapTitles) -ceq
        'Candidate Management|TA Directory|Positions|Candidate Sources|Locations|Recruitment Dashboard') `
    'Open srapp on Candidate Management first while preserving every reference page and dashboard'

Write-Output "Candidate Console static checks passed: $passed"
