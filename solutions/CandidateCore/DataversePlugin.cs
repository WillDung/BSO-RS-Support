using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Net.Mail;
using System.Security.Cryptography;
using System.ServiceModel;
using System.Text;
using Microsoft.Crm.Sdk.Messages;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Messages;
using Microsoft.Xrm.Sdk.Metadata;
using Microsoft.Xrm.Sdk.Query;

namespace os_sr_cact
{
    internal interface IManualReservationBoundary
    {
        void BeforeExecution(IOrganizationService service, IPluginExecutionContext context, ActionRequest request);
        void AfterExecution(IOrganizationService service, IPluginExecutionContext context,
            ActionRequest request, ActionResult result, DataverseStore store);
    }

#if BOOKING_RUNTIME_SOURCE
    // The host must prove backfill, key activation, transaction isolation and
    // enrollment of every competing scheduling path before enabling this boundary.
    internal interface IManualReservationServerPolicy
    {
        void RequireReady(IPluginExecutionContext context);
    }

    internal sealed class DataverseManualReservationBoundary : IManualReservationBoundary
    {
        private readonly BookingRuntime.ReservationStoreSettings settings;
        private readonly IManualReservationServerPolicy policy;

        internal DataverseManualReservationBoundary(BookingRuntime.ReservationStoreSettings settings,
            IManualReservationServerPolicy policy)
        {
            this.settings = settings ?? throw new ArgumentNullException(nameof(settings));
            this.policy = policy ?? throw new ArgumentNullException(nameof(policy));
        }

        public void BeforeExecution(IOrganizationService service, IPluginExecutionContext context, ActionRequest request)
        {
            if (!ActionRequest.IsScheduleConfirmation(request.Action) &&
                request.Action != "RequestReschedule" && request.Action != "CancelRound1") return;
            if (!context.IsInTransaction || context.Stage != 30 || context.Mode != 0 ||
                context.Depth != 1 || context.UserId == Guid.Empty ||
                context.UserId != context.InitiatingUserId || context.InitiatingUserId != request.Actor)
                throw new OperationError("MANUAL_RESERVATION_TRANSACTION_REQUIRED");
            policy.RequireReady(context);
#if FLOW_BOOKING_SOURCE
            if (request.Action == "RequestReschedule" || request.Action == "CancelRound1")
            {
                var schedules = new QueryExpression("os_sr_intv") {
                    TopCount = 2, ColumnSet = new ColumnSet("os_sr_intv_bkst","os_sr_intv_evt","os_sr_intv_idem")
                };
                schedules.Criteria.AddCondition("os_sr_intv_cand", ConditionOperator.Equal, request.CandidateId!.Value);
                schedules.Criteria.AddCondition("os_sr_intv_rnd", ConditionOperator.Equal, ActionRequest.Round1);
                schedules.Criteria.AddCondition("os_sr_intv_stat", ConditionOperator.Equal, ActionRequest.ScheduleActive);
                var page = service.RetrieveMultiple(schedules);
                if (page.MoreRecords || page.Entities.Any(row => row.Contains("os_sr_intv_bkst") ||
                    row.Contains("os_sr_intv_evt") || row.Contains("os_sr_intv_idem")))
                    throw new OperationError("EXTERNAL_SCHEDULE_RECONCILIATION_REQUIRED");
            }
#endif
        }

        public void AfterExecution(IOrganizationService service, IPluginExecutionContext context,
            ActionRequest request, ActionResult result, DataverseStore store)
        {
            if (request.Action == "RequestReschedule" || request.Action == "CancelRound1")
            {
                var observed = request.ObservedSchedule;
                if ((observed != null && observed.CandidateId != request.CandidateId) ||
                    result.CandidateId != request.CandidateId)
                    throw new OperationError("MANUAL_RESERVATION_RELEASE_PROOF_UNAVAILABLE");
                try
                {
                    var claims = new BookingRuntime.DataverseReservationStore(service, context, settings);
                    var scheduleId = result.Replay ? claims.ReleasedSchedule(request.Correlation) :
                        store.UpdatedRound1ScheduleId;
                    if (scheduleId == Guid.Empty || (observed != null && observed.ScheduleId != scheduleId))
                        throw new OperationError("MANUAL_RESERVATION_RELEASE_PROOF_UNAVAILABLE");
                    claims.ReleaseManualSchedule(new BookingRuntime.ManualReleaseProof
                        {
                            Cancellation = request.Action == "CancelRound1",
                            ScheduleId = scheduleId, CandidateId = result.CandidateId,
                            ActorId = request.Actor, CorrelationId = request.Correlation,
                            Fingerprint = request.Fingerprint, ResultPending = ActionRequest.ResultPending,
                            Waiting = ActionRequest.Waiting, Scheduled = ActionRequest.Scheduled,
                            NeedCall = ActionRequest.NeedCall
                        }, result.Replay);
                }
                catch (BookingRuntime.ReservationStoreException error)
                {
                    throw new OperationError(error.Code);
                }
                return;
            }
            if (!ActionRequest.IsScheduleConfirmation(request.Action)) return;
            var schedule = store.GetCurrentRound1Schedule(result.CandidateId);
            if (schedule == null || schedule.Status != ActionRequest.ScheduleActive ||
                schedule.CandidateId != request.CandidateId ||
                schedule.InterviewerId != (Guid)request.Values["InterviewerId"]! ||
                schedule.LocationId != (Guid)request.Values["LocationId"]! ||
                schedule.StartAt != (DateTime)request.Values["StartAt"]! ||
                schedule.EndAt != (DateTime)request.Values["EndAt"]!)
                throw new OperationError("MANUAL_RESERVATION_SCHEDULE_BINDING_INVALID");
            var binding = new BookingRuntime.ReservationRequest
            {
                OperationId = request.Correlation,
                ScheduleId = schedule.Id,
                CandidateId = result.CandidateId,
                ActorId = request.Actor,
                OperationKind = BookingRuntime.ReservationOperationKind.ManualSchedule,
                Mode = BookingRuntime.ReservationMode.Offline,
                Round = 1,
                ExpectedScheduleStatusValue = ActionRequest.ScheduleActive,
                TeachingAssistantId = schedule.InterviewerId,
                RoomId = schedule.LocationId,
                StartUtc = schedule.StartAt,
                EndUtc = schedule.EndAt,
                RequestFingerprint = request.Fingerprint
            };
            try
            {
                var reservationStore = new BookingRuntime.DataverseReservationStore(service, context, settings);
                var reservation = result.Replay ? reservationStore.Verify(binding) : reservationStore.Acquire(binding);
                if (!result.Replay && reservation.Replay)
                    throw new OperationError("MANUAL_RESERVATION_UNEXPECTED_REPLAY");
            }
            catch (BookingRuntime.ReservationStoreException error)
            {
                throw new OperationError(error.Code);
            }
        }
    }
#endif

#if !CANDIDATE_V1_COMPAT
    // Independent source-only V2 entrypoints; no registration is implied.
    public sealed class ObservedRound1V2 : IPlugin
    {
        private readonly IManualReservationBoundary? reservationBoundary;
        private readonly Func<DateTime> utcNow;

        public ObservedRound1V2() : this(null, () => DateTime.UtcNow) { }

        internal ObservedRound1V2(IManualReservationBoundary? reservationBoundary, Func<DateTime> utcNow)
        {
            this.reservationBoundary = reservationBoundary;
            this.utcNow = utcNow;
        }

        public void Execute(IServiceProvider serviceProvider)
        {
            var context = (IPluginExecutionContext)serviceProvider.GetService(typeof(IPluginExecutionContext));
            var trace = (ITracingService)serviceProvider.GetService(typeof(ITracingService));
            try
            {
                var read = context.MessageName == "os_sr_obsread2";
                if ((!read && context.MessageName != "os_sr_obsact2") || context.Stage != 30 ||
                    context.Mode != 0 || !context.IsInTransaction || context.Depth != 1 ||
                    context.InitiatingUserId == Guid.Empty || context.UserId != context.InitiatingUserId ||
                    context.OrganizationId == Guid.Empty)
                    throw new OperationError("UNSUPPORTED_EXECUTION_CONTEXT");
                var input = context.InputParameters;
                var reschedule = !read && input.TryGetValue("ActionType", out var actionParameter) &&
                    actionParameter is string actionName && actionName == "RequestReschedule";
                var allowed = read
                    ? new[] { "CandidateId" }
                    : reschedule
                    ? new[] { "ActionType", "CorrelationId", "CandidateId", "ExpectedStatus",
                        "ScheduleId", "ScheduleVersion", "Reason", "InterviewerId", "LocationId",
                        "StartAt", "EndAt", "Notes" }
                    : new[] { "ActionType", "CorrelationId", "CandidateId", "ExpectedStatus",
                        "ResultNotes", "ScheduleId", "ScheduleVersion" };
                if (input.Keys.Any(key => !allowed.Contains(key, StringComparer.Ordinal)))
                    throw new OperationError("OBSERVED_INPUT_REJECTED");
                var candidateId = RequiredGuid(input, "CandidateId");
                ActionRequest? request = null;
                Guid scheduleId = Guid.Empty;
                if (!read)
                {
                    if (!input.TryGetValue("ActionType", out var actionValue) ||
                        !(actionValue is string action) ||
                        (action != "RecordPass" && action != "RecordFail" && action != "RequestReschedule"))
                        throw new OperationError("UNSUPPORTED_SCHEDULE_CONTRACT");
                    scheduleId = RequiredGuid(input, "ScheduleId");
                    if (!input.TryGetValue("ScheduleVersion", out var versionValue) ||
                        !(versionValue is string version))
                        throw new OperationError("INVALID_OBSERVED_SCHEDULE");
                    var fields = input.Where(pair => pair.Key != "ScheduleId" && pair.Key != "ScheduleVersion")
                        .ToDictionary(pair => pair.Key, pair => (object?)pair.Value, StringComparer.Ordinal);
                    request = ActionRequest.ForObservedScheduleV2(context.InitiatingUserId, fields,
                        scheduleId, version, utcNow());
                    if (request.ExpectedStatus != ActionRequest.Scheduled)
                        throw new OperationError("STALE_EXPECTED_STATUS");
                }

                var factory = (IOrganizationServiceFactory)serviceProvider.GetService(typeof(IOrganizationServiceFactory));
                var system = factory.CreateOrganizationService(null);
                RequireReadAccess(system, context.InitiatingUserId,
                    new EntityReference("os_sr_cand", candidateId), "CANDIDATE_READ_ACCESS_REQUIRED");
                var found = read
                    ? FindAuthorizedSchedule(system, context.InitiatingUserId, candidateId)
                    : scheduleId;
                if (!read) RequireReadAccess(system, context.InitiatingUserId,
                    new EntityReference("os_sr_intv", scheduleId), "SCHEDULE_READ_ACCESS_REQUIRED");

                var caller = factory.CreateOrganizationService(context.InitiatingUserId);
                var store = new DataverseStore(system, context, trace, request?.Action ?? "ObservedReadV2",
                    _ => { }, new AsyncRound1AvailabilityProvider(caller, context.InitiatingUserId),
                    observedScheduleAuthorization: id =>
                    {
                        if (id != found) throw new OperationError("STALE_OBSERVED_SCHEDULE");
                        RequireReadAccess(system, context.InitiatingUserId,
                            new EntityReference("os_sr_intv", id), "SCHEDULE_READ_ACCESS_REQUIRED");
                    },
                    observedRescheduleReferenceValidation: reschedule
                        ? (Action<ActionRequest>)(r => ApplyCandidateAction.ValidateCallerReferences(caller, r, trace))
                        : null);
                if (read)
                {
                    var observation = CandidateOperation.ReadObservedScheduleV2(candidateId, store);
                    if (observation.ScheduleId != found) throw new OperationError("STALE_OBSERVED_SCHEDULE");
                    context.OutputParameters["ResultCode"] = "Observed";
                    context.OutputParameters["CandidateId"] = observation.CandidateId;
                    context.OutputParameters["ScheduleId"] = observation.ScheduleId;
                    context.OutputParameters["ScheduleVersion"] = observation.Version;
                    return;
                }
                if (reschedule && reservationBoundary == null)
                    throw new OperationError("RESCHEDULE_BOUNDARY_UNAVAILABLE");
                if (reschedule) reservationBoundary!.BeforeExecution(system, context, request!);
                var result = CandidateOperation.Execute(request!, store);
                if (reschedule) reservationBoundary!.AfterExecution(system, context, request!, result, store);
                if (!result.Previous.HasValue || !result.HistoryId.HasValue)
                    throw new OperationError("RECEIPT_INTEGRITY_FAILURE");
                context.OutputParameters["ResultCode"] = result.Replay ? "DuplicateReplay" : "Applied";
                context.OutputParameters["CandidateId"] = result.CandidateId;
                context.OutputParameters["PreviousStatus"] = result.Previous.Value;
                context.OutputParameters["CurrentStatus"] = result.Current;
                context.OutputParameters["ScheduleId"] = scheduleId;
                context.OutputParameters["HistoryId"] = result.HistoryId.Value;
                context.OutputParameters["CorrelationId"] = request!.Correlation;
            }
            catch (OperationError error)
            {
                throw new InvalidPluginExecutionException(error.Message, error);
            }
            catch (FaultException<OrganizationServiceFault>)
            {
                throw new InvalidPluginExecutionException("DATAVERSE_OPERATION_REJECTED");
            }
        }

        private static Guid RequiredGuid(ParameterCollection input, string name)
        {
            if (!input.TryGetValue(name, out var value) || !(value is Guid id) || id == Guid.Empty)
                throw new OperationError("OBSERVED_INPUT_REJECTED");
            return id;
        }

        private static Guid FindAuthorizedSchedule(IOrganizationService service, Guid actor, Guid candidate)
        {
            var query = new QueryExpression("os_sr_intv") { ColumnSet = new ColumnSet(false), TopCount = 2 };
            query.Criteria.AddCondition("os_sr_intv_cand", ConditionOperator.Equal, candidate);
            query.Criteria.AddCondition("os_sr_intv_rnd", ConditionOperator.Equal, ActionRequest.Round1);
            var active = new FilterExpression(LogicalOperator.Or);
            active.AddCondition("os_sr_intv_stat", ConditionOperator.Null);
            active.AddCondition("os_sr_intv_stat", ConditionOperator.Equal, ActionRequest.ScheduleActive);
            query.Criteria.AddFilter(active);
            var rows = service.RetrieveMultiple(query);
            if (rows.MoreRecords || rows.Entities.Count != 1 || rows.Entities[0].Id == Guid.Empty)
                throw new OperationError("ACTIVE_SCHEDULE_REQUIRED");
            var id = rows.Entities[0].Id;
            RequireReadAccess(service, actor, new EntityReference("os_sr_intv", id),
                "SCHEDULE_READ_ACCESS_REQUIRED");
            return id;
        }

        private static void RequireReadAccess(IOrganizationService service, Guid actor,
            EntityReference target, string rejection)
        {
            var access = (RetrievePrincipalAccessResponse)service.Execute(new RetrievePrincipalAccessRequest
            {
                Principal = new EntityReference("systemuser", actor),
                Target = target
            });
            if ((access.AccessRights & AccessRights.ReadAccess) == 0)
                throw new OperationError(rejection);
        }
    }

#endif

    public sealed class ApplyCandidateAction : IPlugin
    {
        private readonly IManualReservationBoundary? manualReservationBoundary;

        public ApplyCandidateAction() { }

        internal ApplyCandidateAction(IManualReservationBoundary manualReservationBoundary)
        {
            this.manualReservationBoundary = manualReservationBoundary ??
                throw new ArgumentNullException(nameof(manualReservationBoundary));
        }

        public void Execute(IServiceProvider serviceProvider)
        {
            var context = (IPluginExecutionContext)serviceProvider.GetService(typeof(IPluginExecutionContext));
            var trace = (ITracingService)serviceProvider.GetService(typeof(ITracingService));
            string? action = null;
            var createCandidateStage = "INPUT_VALIDATION";
            try
            {
                if (context.MessageName == DevCandidateSlice.MessageName)
                {
                    throw new OperationError("DEV_SLICE_SUPERSEDED_SYNTHETIC_BOUNDARY");
                }
                if (context.MessageName != "os_sr_cact" || context.Stage != 30 || context.Mode != 0 ||
                    !context.IsInTransaction || context.UserId != context.InitiatingUserId || context.Depth != 1)
                    throw new OperationError("UNSUPPORTED_EXECUTION_CONTEXT");
                if (context.InputParameters.TryGetValue("ActionType", out var actionValue) &&
                    actionValue is string inputAction && inputAction == "CreateCandidate")
                    action = inputAction;
                var factory = (IOrganizationServiceFactory)serviceProvider.GetService(typeof(IOrganizationServiceFactory));
                var callerService = factory.CreateOrganizationService(context.InitiatingUserId);
                var availabilityProvider = new AsyncRound1AvailabilityProvider(
                    callerService, context.InitiatingUserId);
                SyntheticIsolation? isolation = null;
                var requestedAction = context.InputParameters.TryGetValue("ActionType", out var actionInput)
                    ? actionInput as string : null;
                context.InputParameters.TryGetValue("SyntheticScopeId", out var scopeInput);
                if (scopeInput != null && !(scopeInput is Guid))
                    throw new OperationError("SYNTHETIC_SCOPE_INVALID");
                var requestedScope = scopeInput is Guid scopeId && scopeId != Guid.Empty;
                if (requestedAction == ActionRequest.ManualScheduleAction && requestedScope)
                    throw new OperationError("MANUAL_SCHEDULE_NORMAL_CONTEXT_REQUIRED");
                var developmentOrganization = context.OrganizationId == DevCandidateSlice.DevelopmentOrganizationId;
                var normalAvailabilityRead = requestedAction == Round1Availability.QueryAction &&
                    !requestedScope && !developmentOrganization;
                var normalBusiness = !requestedScope && requestedAction != null &&
                    (CandidateOperation.MutationMatrix.ContainsKey(requestedAction) ||
                        requestedAction == Round1Availability.CapabilitiesAction || normalAvailabilityRead);
                var isSyntheticVerifier = requestedAction == SyntheticIsolation.VerifyAction;
                var isSingleUserDevVerifier = requestedAction == SyntheticIsolation.VerifySingleUserDevAction;
                var controlledAvailabilityRead = developmentOrganization && requestedScope &&
                    Round1Availability.IsReadAction(requestedAction);
                if (requestedAction == Round1Availability.QueryAction && !requestedScope &&
                    developmentOrganization)
                    throw new OperationError(developmentOrganization
                        ? "AVAILABILITY_SYNTHETIC_SCOPE_REQUIRED"
                        : "AVAILABILITY_ACCEPTANCE_DEV_ONLY");
                if (developmentOrganization)
                {
                    var controlService = factory.CreateOrganizationService(null);
                    if (isSingleUserDevVerifier)
                    {
                        CandidateActionInputAdapter.ValidateVerifier(context.InputParameters);
                        isolation = SyntheticIsolation.LoadSingleUserDev(controlService, context);
                        isolation.VerifySingleUserDevApiScope(controlService, callerService, context);
                        context.OutputParameters["ResultCode"] = "SingleUserDevVerified";
                        context.OutputParameters["IsolationContract"] = isolation.Contract();
                        return;
                    }
                    if (isSyntheticVerifier)
                    {
                        CandidateActionInputAdapter.ValidateVerifier(context.InputParameters);
                        isolation = SyntheticIsolation.Load(controlService, context);
                        isolation.VerifyApiScope(controlService, callerService, context);
                        context.OutputParameters["ResultCode"] = "SyntheticIsolationVerified";
                        context.OutputParameters["IsolationContract"] = isolation.Contract();
                        return;
                    }
                    if (normalBusiness)
                    {
                        isolation = null;
                    }
                    else
                    {
                        isolation = SyntheticIsolation.LoadForGuard(controlService, context);
                        if (isolation == null)
                            throw new OperationError(requestedScope
                                ? "SYNTHETIC_ACTOR_REJECTED" : "SYNTHETIC_PROFILE_REQUIRED");
                    }
                }
                else if (requestedScope || isSyntheticVerifier || isSingleUserDevVerifier)
                    throw new OperationError("SYNTHETIC_ORGANIZATION_REJECTED");
                if (SyntheticIsolation.IsSingleUserDevReadAction(requestedAction))
                {
                    if (isolation == null || !isolation.SingleUserDev)
                        throw new OperationError("SINGLE_USER_DEV_READ_REJECTED");
                    CandidateActionInputAdapter.ValidateSingleUserDevRead(
                        context.InputParameters, isolation.ScopeId);
                    var controlService = factory.CreateOrganizationService(null);
                    isolation.VerifySingleUserDevApiScope(controlService, callerService, context);
                    var scopedReadService = factory.CreateOrganizationService(null);
                    context.OutputParameters["ResultCode"] = "ScopedRead";
                    context.OutputParameters["ScopedData"] = isolation.ReadSingleUserDevData(
                        requestedAction!, scopedReadService, context.InputParameters,
                        out var hasNextPage, out var totalCount);
                    context.OutputParameters["ScopedHasNextPage"] = hasNextPage;
                    context.OutputParameters["ScopedTotalCount"] = totalCount;
                    return;
                }
                var request = CandidateActionInputAdapter.Create(context.InitiatingUserId, context.InputParameters, DateTime.UtcNow);
                if (isolation != null)
                {
                    var controlService = factory.CreateOrganizationService(null);
                    if (isolation.SingleUserDev)
                        isolation.VerifySingleUserDevApiScope(controlService, callerService, context);
                    else
                        isolation.VerifyApiScope(controlService, callerService, context);
                }
                isolation?.ValidateRequest(request, callerService);
                action = request.Action;
                if (action == "CreateCandidate") createCandidateStage = "REFERENCE_VALIDATION";
                ValidateCallerReferences(callerService, request, trace);
                string? authorizedCandidateVersion = null;
                if (normalBusiness && isolation == null)
                {
                    if (action == "CreateCandidate") createCandidateStage = "AUTHORIZATION";
                    authorizedCandidateVersion = NormalBusinessAuthorization.Require(service: factory.CreateOrganizationService(null),
                        organizationId: context.OrganizationId, actorId: context.InitiatingUserId,
                        action: request.Action, candidateId: request.CandidateId,
                        availabilityProvider: out var providerControl);
                    availabilityProvider = new AsyncRound1AvailabilityProvider(
                        callerService, context.InitiatingUserId, providerControl);
                }
                if (Round1Availability.IsReadAction(request.Action))
                {
                    var syntheticRead = controlledAvailabilityRead && isolation != null;
                    if (!normalBusiness && !syntheticRead)
                        throw new OperationError("AVAILABILITY_NORMAL_CONTEXT_REQUIRED");
                    if (syntheticRead)
                        availabilityProvider = new AsyncRound1AvailabilityProvider(
                            callerService, context.InitiatingUserId, AvailabilityProviderControl.Disabled,
                            allowSyntheticRequests: true);
                    var candidate = callerService.Retrieve("os_sr_cand", request.CandidateId!.Value,
                        new ColumnSet("os_sr_cand_stat"));
                    if (request.ExpectedStatus != ActionRequest.Waiting ||
                        candidate.GetAttributeValue<OptionSetValue>("os_sr_cand_stat")?.Value != ActionRequest.Waiting)
                        throw new OperationError("STALE_EXPECTED_STATUS");
                    if (request.Action == Round1Availability.CapabilitiesAction)
                        context.OutputParameters["ScopedData"] = "{\"schemaVersion\":1,\"providerOperational\":" +
                            (availabilityProvider.IsOperational ? "true" : "false") +
                            ",\"manualSchedulingOperational\":true,\"availabilityRequestEnabled\":" +
                            ((normalBusiness && availabilityProvider.IsOperational) || syntheticRead
                                ? "true" : "false") + "}";
                    else
                    {
                        var selection = Round1Availability.FromRequest(request);
                        context.OutputParameters["ScopedData"] =
                            availabilityProvider.StartOrRead(selection, DateTime.UtcNow).ToJson();
                    }
                    context.OutputParameters["ResultCode"] = "AvailabilityRead";
                    trace.Trace("os_sr_cact availability action={0} providerOperational={1}",
                        action, availabilityProvider.IsOperational);
                    return;
                }
                var systemService = factory.CreateOrganizationService(null);
                var store = new DataverseStore(systemService, context, trace, request.Action,
                    stage => createCandidateStage = stage, availabilityProvider, isolation,
                    authorizedCandidateVersion: authorizedCandidateVersion);
                var boundary = manualReservationBoundary;
#if FLOW_BOOKING_SOURCE
                if (boundary == null && normalBusiness && isolation == null &&
                    (ActionRequest.IsScheduleConfirmation(request.Action) ||
                     request.Action == "RequestReschedule" || request.Action == "CancelRound1"))
                    boundary = FlowRuntime.Manual(systemService, context);
#endif
                boundary?.BeforeExecution(systemService, context, request);
                var result = CandidateOperation.Execute(request, store);
                boundary?.AfterExecution(systemService, context, request, result, store);
                if (action == "CreateCandidate") createCandidateStage = "RESPONSE";
                context.OutputParameters["ResultCode"] = result.Replay ? "DuplicateReplay" : "Applied";
                if (result.Previous.HasValue) context.OutputParameters["PreviousStatus"] = result.Previous.Value;
                context.OutputParameters["CurrentStatus"] = result.Current;
                if (request.Action == "CreateCandidate")
                {
                    context.OutputParameters["CreatedCandidateId"] = result.CandidateId;
                    context.OutputParameters["CandidateNumber"] = result.CandidateNumber!;
                }
                if (result.CallId.HasValue) context.OutputParameters["CallLogId"] = result.CallId.Value;
                if (result.HistoryId.HasValue) context.OutputParameters["StatusHistoryId"] = result.HistoryId.Value;
                trace.Trace("os_sr_cact result={0} action={1}", result.Replay ? "DuplicateReplay" : "Applied", request.Action);
            }
            catch (OperationError error)
            {
                if (action == "CreateCandidate")
                {
                    var diagnostic = FormatCreateCandidateFailure(
                        error.Message, createCandidateStage);
                    trace.Trace("os_sr_cact rejected code={0}", diagnostic);
                    throw new InvalidPluginExecutionException(diagnostic);
                }
                trace.Trace("os_sr_cact rejected code={0}", error.Message);
                throw new InvalidPluginExecutionException(error.Message, error);
            }
            catch (FaultException<OrganizationServiceFault> error)
            {
                if (action == "CreateCandidate")
                {
                    var diagnostic = string.Format(CultureInfo.InvariantCulture,
                        "CANDIDATE_CORE_OPERATION_REJECTED:CREATE_CANDIDATE:{0}:0x{1:X8}",
                        createCandidateStage, error.Detail.ErrorCode);
                    trace.Trace("os_sr_cact rejected code={0}", diagnostic);
                    throw new InvalidPluginExecutionException(diagnostic);
                }
                trace.Trace("os_sr_cact Dataverse fault code={0}", error.Detail.ErrorCode);
                // Do not swallow a service fault or issue another service call inside a failed transaction.
                string code = error.Detail.ErrorCode == unchecked((int)0x80040237) ? "CORRELATION_OR_KEY_CONFLICT" :
                    error.Detail.ErrorCode == unchecked((int)0x80060882) ? "ROW_VERSION_CONFLICT" : "DATAVERSE_OPERATION_REJECTED";
                throw new InvalidPluginExecutionException(code);
            }
            catch (Exception)
            {
                if (action != "CreateCandidate") throw;
                var diagnostic = FormatCreateCandidateFailure("CANDIDATE_CORE_FAILURE:OTHER",
                    createCandidateStage);
                trace.Trace("os_sr_cact rejected code={0}", diagnostic);
                throw new InvalidPluginExecutionException(diagnostic);
            }
        }

        private static string FormatCreateCandidateFailure(string errorMessage, string stage)
        {
            if (stage != "INPUT_VALIDATION" && stage != "AUTHORIZATION" && stage != "REFERENCE_VALIDATION" &&
                stage != "RECEIPT_READ" && stage != "CANDIDATE_CREATE" &&
                stage != "CANDIDATE_READBACK" && stage != "RECEIPT_CREATE" && stage != "RESPONSE")
                stage = "RESPONSE";

            var parts = errorMessage.Split(':');
            string? safeCode = null;
            if (parts.Length == 3 && parts[0] == "DATAVERSE_OPERATION_REJECTED" &&
                uint.TryParse(parts[2].StartsWith("0x", StringComparison.OrdinalIgnoreCase)
                        ? parts[2].Substring(2) : "",
                    NumberStyles.HexNumber, CultureInfo.InvariantCulture, out var faultCode))
            {
                safeCode = "0x" + faultCode.ToString("X8", CultureInfo.InvariantCulture);
            }
            else if (parts.Length == 3 && parts[0] == "CANDIDATE_CORE_FAILURE" &&
                new[] { "TIMEOUT", "PLUGIN_EXECUTION", "INVALID_OPERATION", "SERVICE_FAULT", "OTHER" }
                    .Contains(parts[2], StringComparer.Ordinal))
            {
                safeCode = parts[2];
            }
            else if (errorMessage.StartsWith("REFERENCE_NOT_AVAILABLE:", StringComparison.Ordinal))
            {
                safeCode = "REFERENCE_NOT_AVAILABLE";
            }
            else if (parts.Length > 0 && parts[0].Length <= 64 &&
                parts[0][0] >= 'A' && parts[0][0] <= 'Z' &&
                parts[0].All(character =>
                    character == '_' || character >= 'A' && character <= 'Z' ||
                    character >= '0' && character <= '9'))
            {
                safeCode = parts[0];
            }

            safeCode ??= "INVALID_OPERATION";
            return string.Format(CultureInfo.InvariantCulture,
                "CANDIDATE_CORE_OPERATION_REJECTED:CREATE_CANDIDATE:{0}:{1}", stage, safeCode);
        }

        internal static void ValidateCallerReferences(
            IOrganizationService callerService,
            ActionRequest request,
            ITracingService trace)
        {
            foreach (var reference in new[]
            {
                (Input: "PositionId", Table: "os_sr_pos"),
                (Input: "CandidateSourceId", Table: "os_sr_csrc"),
                (Input: "AssignedTaId", Table: "os_sr_ta"),
                (Input: "InterviewerId", Table: "os_sr_ta"),
                (Input: "LocationId", Table: "os_sr_loc")
            })
            {
                if (!request.Values.TryGetValue(reference.Input, out var value) || !(value is Guid id))
                    continue;
                if (id == Guid.Empty && request.Action == Round1Availability.QueryAction &&
                    reference.Input == "LocationId")
                    continue;

                try
                {
                    var row = callerService.Retrieve(reference.Table, id, new ColumnSet("statecode"));
                    if (row.GetAttributeValue<OptionSetValue>("statecode")?.Value != 0)
                        throw new OperationError("REFERENCE_NOT_AVAILABLE:" + reference.Input);
                }
                catch (FaultException<OrganizationServiceFault> error)
                {
                    trace.Trace("CC_REFERENCE_VALIDATION_FAILED:{0}:0x{1:X8}",
                        reference.Input, error.Detail.ErrorCode);
                    if (request.Action == "CreateCandidate")
                        throw new OperationError(
                            "DATAVERSE_OPERATION_REJECTED:REFERENCE_VALIDATION:0x" +
                            error.Detail.ErrorCode.ToString("X8", CultureInfo.InvariantCulture), error);
                    throw new OperationError("REFERENCE_NOT_AVAILABLE:" + reference.Input, error);
                }
            }
        }
    }

    internal static class DevCandidateSlice
    {
        public const string MessageName = "os_sr_devcs";
        internal static readonly Guid DevelopmentOrganizationId = new Guid("0706072c-54ea-f011-872b-000d3ab60060");
        private const int NeedCallCandidate = 100010000;
        private const int CandidateAnswered = 100010001;
        private const int WaitingManualScheduling = 100010002;
        private const int CallAnswered = 100010000;
        private const int CallNoAnswer = 100010001;
        private const int CallBackRequested = 100010002;

        public static void Execute(
            IServiceProvider serviceProvider, IPluginExecutionContext context, ITracingService trace)
        {
            if (context.OrganizationId != DevelopmentOrganizationId)
                throw new OperationError("DEV_SLICE_ENVIRONMENT_REJECTED");
            if (context.Stage != 30 || context.Mode != 0 || !context.IsInTransaction ||
                context.UserId != context.InitiatingUserId || context.Depth != 1)
                throw new OperationError("DEV_SLICE_INPUT_REJECTED:CONTEXT");

            var action = ReadRequiredString(context.InputParameters, "ActionType");
            if (action != "CreateCandidate" && action != "RecordCall")
                throw new OperationError("DEV_SLICE_INPUT_REJECTED:ACTION");

            var allowedInputs = action == "CreateCandidate"
                ? new[] { "ActionType", "CorrelationId", "CandidateName", "CandidateEmail", "CandidatePhone", "PositionId", "CandidateSourceId" }
                : new[] { "ActionType", "CorrelationId", "CandidateId", "ExpectedStatus", "CallOutcome", "ContactedAt", "Notes" };
            foreach (var parameter in context.InputParameters)
                if (!ActionRequest.IsDeclaredInputName(parameter.Key) ||
                    (!allowedInputs.Contains(parameter.Key, StringComparer.Ordinal) && parameter.Value != null))
                    throw new OperationError("DEV_SLICE_INPUT_REJECTED:PARAMETER_SHAPE");

            var correlationId = ParseGuid(ReadRequiredString(context.InputParameters, "CorrelationId"),
                "DEV_SLICE_INPUT_REJECTED");
            var service = GetService(serviceProvider, context.InitiatingUserId, trace);
            Guid candidateId;
            if (action == "CreateCandidate")
            {
                var name = ReadRequiredString(context.InputParameters, "CandidateName").Trim();
                var email = ReadRequiredString(context.InputParameters, "CandidateEmail").Trim();
                var phone = ReadOptionalString(context.InputParameters, "CandidatePhone");
                var positionId = ReadOptionalGuid(context.InputParameters, "PositionId");
                var sourceId = ReadOptionalGuid(context.InputParameters, "CandidateSourceId");
                if (!IsSyntheticProfile(name, email) || name.Length > 200 || email.Length > 254 ||
                    (phone != null && phone.Length > 50))
                    throw new OperationError("DEV_SLICE_INPUT_REJECTED:SYNTHETIC_PROFILE");

                var row = new Entity("os_sr_cand")
                {
                    ["os_sr_cand_nm"] = name,
                    ["os_sr_cand_eml"] = email,
                    ["os_sr_cand_stat"] = new OptionSetValue(NeedCallCandidate),
                    ["os_sr_cand_corid"] = correlationId.ToString("D"),
                    ["ownerid"] = new EntityReference("systemuser", context.InitiatingUserId)
                };
                if (phone != null) row["os_sr_cand_phn"] = phone;
                if (positionId.HasValue) row["os_sr_cand_pos"] = new EntityReference("os_sr_pos", positionId.Value);
                if (sourceId.HasValue) row["os_sr_cand_csrc"] = new EntityReference("os_sr_csrc", sourceId.Value);

                candidateId = RunStage(trace, "DEV_SLICE_CANDIDATE_CREATE_FAILED", () => service.Create(row));
                var saved = RunStage(trace, "DEV_SLICE_CANDIDATE_READBACK_FAILED", () =>
                    service.Retrieve("os_sr_cand", candidateId, new ColumnSet(
                        "os_sr_cand_nm", "os_sr_cand_eml", "os_sr_cand_phn", "os_sr_cand_stat",
                        "os_sr_cand_cnum", "os_sr_cand_pos", "os_sr_cand_csrc", "ownerid")));
                if (saved.Id != candidateId ||
                    saved.GetAttributeValue<string>("os_sr_cand_nm") != name ||
                    saved.GetAttributeValue<string>("os_sr_cand_eml") != email ||
                    saved.GetAttributeValue<OptionSetValue>("os_sr_cand_stat")?.Value != NeedCallCandidate ||
                    string.IsNullOrWhiteSpace(saved.GetAttributeValue<string>("os_sr_cand_cnum")))
                    throw new OperationError("DEV_SLICE_CANDIDATE_READBACK_FAILED");
            }
            else
            {
                candidateId = ParseGuid(ReadRequiredString(context.InputParameters, "CandidateId"),
                    "DEV_SLICE_INPUT_REJECTED");
                var expectedStatus = ReadRequiredInt(context.InputParameters, "ExpectedStatus");
                var outcome = ReadRequiredInt(context.InputParameters, "CallOutcome");
                var contactedAt = ParseUtcDateTime(ReadRequiredString(context.InputParameters, "ContactedAt"));
                var notes = ReadOptionalString(context.InputParameters, "Notes");
                if (!IsSupportedStatus(expectedStatus) ||
                    (outcome != CallAnswered && outcome != CallNoAnswer && outcome != CallBackRequested) ||
                    (notes != null && notes.Length > 4000))
                    throw new OperationError("DEV_SLICE_INPUT_REJECTED:CALL_PARAMETERS");

                var candidate = RunStage(trace, "DEV_SLICE_CANDIDATE_READBACK_FAILED", () =>
                    service.Retrieve("os_sr_cand", candidateId,
                        new ColumnSet("os_sr_cand_nm", "os_sr_cand_eml", "os_sr_cand_stat")));
                var currentStatus = candidate.GetAttributeValue<OptionSetValue>("os_sr_cand_stat")?.Value;
                if (candidate.Id != candidateId ||
                    !IsSyntheticProfile(candidate.GetAttributeValue<string>("os_sr_cand_nm"),
                        candidate.GetAttributeValue<string>("os_sr_cand_eml")) ||
                    !currentStatus.HasValue || currentStatus.Value != expectedStatus)
                    throw new OperationError("DEV_SLICE_CANDIDATE_READBACK_FAILED");

                var call = new Entity("os_sr_call")
                {
                    ["os_sr_call_cand"] = new EntityReference("os_sr_cand", candidateId),
                    ["os_sr_call_out"] = new OptionSetValue(outcome),
                    ["os_sr_call_ctat"] = contactedAt,
                    ["os_sr_call_ctby"] = new EntityReference("systemuser", context.InitiatingUserId),
                    ["os_sr_call_corid"] = correlationId.ToString("D"),
                    ["ownerid"] = new EntityReference("systemuser", context.InitiatingUserId)
                };
                if (notes != null) call["os_sr_call_nts"] = notes;
                RunStage(trace, "DEV_SLICE_CALL_CREATE_FAILED", () => service.Create(call));

                if (outcome == CallAnswered && currentStatus.Value == NeedCallCandidate)
                {
                    var update = new Entity("os_sr_cand", candidateId)
                    {
                        ["os_sr_cand_stat"] = new OptionSetValue(CandidateAnswered)
                    };
                    RunStage(trace, "DEV_SLICE_STATUS_UPDATE_FAILED", () => service.Update(update));
                    var history = new Entity("os_sr_csh")
                    {
                        ["os_sr_csh_cand"] = new EntityReference("os_sr_cand", candidateId),
                        ["os_sr_csh_prevstat"] = new OptionSetValue(NeedCallCandidate),
                        ["os_sr_csh_newstat"] = new OptionSetValue(CandidateAnswered),
                        ["os_sr_csh_actr"] = new EntityReference("systemuser", context.InitiatingUserId),
                        ["os_sr_csh_chg"] = DateTime.UtcNow,
                        ["os_sr_csh_corid"] = correlationId.ToString("D"),
                        ["os_sr_csh_cact"] = "RecordCall",
                        ["os_sr_csh_rsn"] = "DEV Candidate Slice: RecordCall Answered",
                        ["ownerid"] = new EntityReference("systemuser", context.InitiatingUserId)
                    };
                    RunStage(trace, "DEV_SLICE_HISTORY_CREATE_FAILED", () => service.Create(history));
                }
            }

            try
            {
                context.OutputParameters["ResultCode"] = "Applied";
                context.OutputParameters["CandidateId"] = candidateId.ToString("D");
            }
            catch (Exception error)
            {
                trace.Trace("DEV_SLICE_STAGE:DEV_SLICE_RESPONSE_FAILED");
                throw new OperationError("DEV_SLICE_RESPONSE_FAILED", error);
            }
        }

        private static IOrganizationService GetService(IServiceProvider serviceProvider, Guid actor, ITracingService trace)
        {
            try
            {
                var factory = (IOrganizationServiceFactory)serviceProvider.GetService(typeof(IOrganizationServiceFactory));
                return factory.CreateOrganizationService(actor);
            }
            catch (FaultException<OrganizationServiceFault> error)
            {
                throw StageError(trace, "DEV_SLICE_RESPONSE_FAILED", error);
            }
            catch (Exception error)
            {
                throw new OperationError("DEV_SLICE_RESPONSE_FAILED", error);
            }
        }

        private static T RunStage<T>(ITracingService trace, string category, Func<T> operation)
        {
            trace.Trace("DEV_SLICE_STAGE:{0}", category);
            try
            {
                return operation();
            }
            catch (FaultException<OrganizationServiceFault> error)
            {
                throw StageError(trace, category, error);
            }
            catch (Exception error)
            {
                throw new OperationError(category, error);
            }
        }

        private static void RunStage(ITracingService trace, string category, Action operation)
        {
            RunStage(trace, category, () =>
            {
                operation();
                return true;
            });
        }

        private static OperationError StageError(
            ITracingService trace, string category, FaultException<OrganizationServiceFault> error)
        {
            var code = error.Detail == null ? 0 : error.Detail.ErrorCode;
            var safeCode = code == 0 ? category :
                category + ":0x" + unchecked((uint)code).ToString("X8", CultureInfo.InvariantCulture);
            trace.Trace("DEV_SLICE_FAILURE:{0}", safeCode);
            return new OperationError(safeCode, error);
        }

        private static string ReadRequiredString(ParameterCollection parameters, string name)
        {
            if (!parameters.TryGetValue(name, out var value) || !(value is string text) ||
                string.IsNullOrWhiteSpace(text))
                throw new OperationError("DEV_SLICE_INPUT_REJECTED:REQUIRED_VALUE");
            return text;
        }

        private static string? ReadOptionalString(ParameterCollection parameters, string name)
        {
            if (!parameters.TryGetValue(name, out var value) || value == null) return null;
            if (!(value is string text)) throw new OperationError("DEV_SLICE_INPUT_REJECTED:OPTIONAL_TEXT");
            return text;
        }

        private static int ReadRequiredInt(ParameterCollection parameters, string name)
        {
            if (!parameters.TryGetValue(name, out var value) || !(value is int number))
                throw new OperationError("DEV_SLICE_INPUT_REJECTED:REQUIRED_VALUE");
            return number;
        }

        private static Guid ParseGuid(string value, string errorCode)
        {
            if (!Guid.TryParse(value, out var id) || id == Guid.Empty)
                throw new OperationError(errorCode);
            return id;
        }

        private static Guid? ReadOptionalGuid(ParameterCollection parameters, string name)
        {
            var value = ReadOptionalString(parameters, name);
            if (value == null) return null;
            return ParseGuid(value, "DEV_SLICE_INPUT_REJECTED:OPTIONAL_LOOKUP");
        }

        private static DateTime ParseUtcDateTime(string value)
        {
            if (!DateTimeOffset.TryParse(value, CultureInfo.InvariantCulture, DateTimeStyles.None,
                out var timestamp) || timestamp.Offset != TimeSpan.Zero)
                throw new OperationError("DEV_SLICE_INPUT_REJECTED:CONTACTED_AT");
            return timestamp.UtcDateTime;
        }

        private static bool IsSyntheticProfile(string? name, string? email)
        {
            if (name == null || email == null) return false;
            var at = email.LastIndexOf('@');
            return name.StartsWith("[SYNTHETIC-E2E]", StringComparison.Ordinal) &&
                at > 0 && at < email.Length - 1 &&
                email.IndexOfAny(new[] { ' ', '\t', '\r', '\n' }) < 0 &&
                email.Substring(at + 1).EndsWith(".invalid", StringComparison.OrdinalIgnoreCase);
        }

        private static bool IsSupportedStatus(int status) =>
            status == NeedCallCandidate || status == CandidateAnswered || status == WaitingManualScheduling;
    }

    internal static class CandidateActionInputAdapter
    {
        public static void ValidateSingleUserDevRead(ParameterCollection parameters, Guid scopeId)
        {
            if (!parameters.TryGetValue("ActionType", out var actionValue) ||
                !(actionValue is string action) || !SyntheticIsolation.IsSingleUserDevReadAction(action) ||
                !parameters.TryGetValue("CorrelationId", out var correlationValue) ||
                !(correlationValue is Guid correlation) || correlation == Guid.Empty ||
                !parameters.TryGetValue("SyntheticScopeId", out var scopeValue) ||
                !(scopeValue is Guid scope) || scope != scopeId)
                throw new OperationError("SYNTHETIC_READ_INPUT_REJECTED");

            foreach (var parameter in parameters)
            {
                if (parameter.Key == "ActionType" || parameter.Key == "CorrelationId" ||
                    parameter.Key == "SyntheticScopeId")
                    continue;
                if (parameter.Key == "CandidateSearchText" || parameter.Key == "CandidateStatusFilter" ||
                    parameter.Key == "CandidatePageNumber")
                {
                    if (action != "ReadScopedCandidates") throw new OperationError("SYNTHETIC_READ_INPUT_REJECTED");
                    if (parameter.Key == "CandidateSearchText" && parameter.Value != null &&
                        (!(parameter.Value is string search) || search.Length > 254))
                        throw new OperationError("SYNTHETIC_READ_INPUT_REJECTED");
                    if (parameter.Key == "CandidateStatusFilter" && parameter.Value != null &&
                        (!(parameter.Value is string status) || status.Length > 16))
                        throw new OperationError("SYNTHETIC_READ_INPUT_REJECTED");
                    if (parameter.Key == "CandidatePageNumber" && parameter.Value != null &&
                        (!(parameter.Value is int page) || page < 0 || page > 10000))
                        throw new OperationError("SYNTHETIC_READ_INPUT_REJECTED");
                    continue;
                }
                if (!ActionRequest.IsDeclaredInputName(parameter.Key) ||
                    parameter.Value != null && !IsOptionalTransportDefault(parameter.Key, parameter.Value))
                    throw new OperationError("SYNTHETIC_READ_INPUT_REJECTED");
            }
        }

        public static void ValidateVerifier(ParameterCollection parameters)
        {
            if (!parameters.TryGetValue("CorrelationId", out var correlation) ||
                !(correlation is Guid id) || id == Guid.Empty)
                throw new OperationError("INVALID_CORRELATIONID");
            foreach (var parameter in parameters)
            {
                if (parameter.Key == "ActionType" || parameter.Key == "CorrelationId") continue;
                if (!ActionRequest.IsDeclaredInputName(parameter.Key))
                    throw new OperationError("SYNTHETIC_VERIFIER_INPUT_REJECTED");
                if (parameter.Value != null && !IsOptionalTransportDefault(parameter.Key, parameter.Value))
                    throw new OperationError("SYNTHETIC_VERIFIER_INPUT_REJECTED");
            }
        }

        private static bool IsOptionalTransportDefault(string name, object value) =>
            name == "ExpectedStatus" || name == "CallOutcome" || name == "CandidatePageNumber"
                ? value is int number && number == 0
                : name == "StartAt" || name == "EndAt" || name == "ContactedAt"
                    ? value is DateTime date && date == DateTime.MinValue
                    : name == "SyntheticScopeId" || name == "CandidateId" ||
                      name == "PositionId" || name == "CandidateSourceId" ||
                      name == "AssignedTaId" || name == "InterviewerId" ||
                      name == "LocationId"
                        ? value is Guid guid && guid == Guid.Empty
                        : value is string text && text.Length == 0;

        public static ActionRequest Create(Guid actor, ParameterCollection parameters, DateTime utcNow)
        {
            var input = new Dictionary<string, object?>(StringComparer.Ordinal);
            var hasAction = parameters.TryGetValue("ActionType", out var actionValue);
            if (hasAction) input["ActionType"] = actionValue;
            if (parameters.TryGetValue("CorrelationId", out var correlationValue))
                input["CorrelationId"] = correlationValue;

            var action = actionValue as string;
            if (action == null || !ActionRequest.IsSupportedAction(action))
                return new ActionRequest(actor, input, utcNow);

            foreach (var parameter in parameters)
            {
                if (!ActionRequest.IsDeclaredInputName(parameter.Key))
                    throw new OperationError("UNEXPECTED_INPUT:SDK_ADAPTER:OTHER");
            }

            if (action != "UpdateCandidate" &&
                parameters.TryGetValue("ProfileFieldMask", out var profileMask) &&
                profileMask != null &&
                (!(profileMask is string emptyMask) || emptyMask.Length != 0))
                throw new OperationError("PROFILE_FIELD_MASK_NOT_APPLICABLE");

            if (action != null)
            {
                foreach (var name in ActionRequest.ApplicableInputNames(action))
                {
                    if (name == "ActionType" || name == "CorrelationId") continue;
                    if (!parameters.TryGetValue(name, out var value)) continue;
                    if (name == "SyntheticScopeId" && (value == null || Equals(value, Guid.Empty))) continue;
                    input[name] = value;
                }
            }

            return new ActionRequest(actor, input, utcNow);
        }
    }

    internal sealed class DataverseStore : IOperationStore
    {
        private readonly IOrganizationService systemService;
        private readonly IPluginExecutionContext context;
        private readonly ITracingService trace;
        private readonly string action;
        private readonly Action<string> stageChanged;
        private readonly IRound1AvailabilityProvider availabilityProvider;
        private readonly SyntheticIsolation? isolation;
        private readonly Action<Guid>? observedScheduleAuthorization;
        private readonly Action<ActionRequest>? observedRescheduleReferenceValidation;
        private readonly string? authorizedCandidateVersion;

        public DataverseStore(
            IOrganizationService systemService,
            IPluginExecutionContext context,
            ITracingService trace,
            string action,
            Action<string> stageChanged,
            IRound1AvailabilityProvider availabilityProvider,
            SyntheticIsolation? isolation = null,
            Action<Guid>? observedScheduleAuthorization = null,
            Action<ActionRequest>? observedRescheduleReferenceValidation = null,
            string? authorizedCandidateVersion = null)
        {
            this.systemService = systemService;
            this.context = context;
            this.trace = trace;
            this.action = action;
            this.stageChanged = stageChanged;
            this.availabilityProvider = availabilityProvider;
            this.isolation = isolation;
            this.observedScheduleAuthorization = observedScheduleAuthorization;
            this.observedRescheduleReferenceValidation = observedRescheduleReferenceValidation;
            this.authorizedCandidateVersion = authorizedCandidateVersion;
        }

        public void RequireTransaction()
        {
            if (!context.IsInTransaction || context.UserId != context.InitiatingUserId)
                throw new OperationError("UNSUPPORTED_EXECUTION_CONTEXT");
        }

        public Receipt? FindReceipt(Guid correlation)
        {
            SetCreateCandidateStage("RECEIPT_READ");
            var query = new QueryExpression("os_sr_oprc")
            {
                ColumnSet = new ColumnSet("os_sr_oprc_cand", "os_sr_oprc_cact", "os_sr_oprc_hash",
                    "os_sr_oprc_ver", "os_sr_oprc_prevstat", "os_sr_oprc_newstat", "os_sr_oprc_callref", "os_sr_oprc_histref"),
                TopCount = 2
            };
            query.Criteria.AddCondition("os_sr_oprc_corid", ConditionOperator.Equal, correlation.ToString("D"));
            var rows = ExecuteAtStage("CC_READ_RECEIPT", () => systemService.RetrieveMultiple(query)).Entities;
            if (rows.Count == 0) return null;
            if (rows.Count != 1) throw new OperationError("RECEIPT_INTEGRITY_FAILURE");
            var row = rows[0];
            isolation?.ValidateRow(row);
            var candidate = row.GetAttributeValue<EntityReference>("os_sr_oprc_cand");
            if (candidate == null ||
                !row.Contains("os_sr_oprc_newstat") || string.IsNullOrEmpty(row.GetAttributeValue<string>("os_sr_oprc_hash")))
                throw new OperationError("RECEIPT_INTEGRITY_FAILURE");
            return new Receipt
            {
                Action = row.GetAttributeValue<string>("os_sr_oprc_cact"),
                Fingerprint = row.GetAttributeValue<string>("os_sr_oprc_hash"),
                Version = row.GetAttributeValue<string>("os_sr_oprc_ver"),
                Result = new ActionResult { CandidateId = candidate.Id,
                    Previous = row.Contains("os_sr_oprc_prevstat") ? row.GetAttributeValue<int>("os_sr_oprc_prevstat") : (int?)null,
                    Current = row.GetAttributeValue<int>("os_sr_oprc_newstat"),
                    CallId = ReadGuid(row, "os_sr_oprc_callref"), HistoryId = ReadGuid(row, "os_sr_oprc_histref") }
            };
        }

        private static Guid? ReadGuid(Entity row, string name)
        {
            var value = row.GetAttributeValue<string>(name);
            if (value == null) return null;
            if (!Guid.TryParseExact(value, "D", out var guid) || guid == Guid.Empty)
                throw new OperationError("RECEIPT_INTEGRITY_FAILURE");
            return guid;
        }

        public CandidateState GetCandidate(Guid id)
        {
            SetCreateCandidateStage("CANDIDATE_READBACK");
            EnsureCallerReadAccess(new EntityReference("os_sr_cand", id));
            var columns = action == "CreateCandidate"
                ? new ColumnSet("os_sr_cand_stat", "os_sr_cand_cnum", "versionnumber")
                : new ColumnSet("os_sr_cand_stat", "versionnumber");
            if (isolation != null) columns.AddColumns(isolation.VerificationColumns("os_sr_cand"));
            var row = ExecuteAtStage("CC_READ_CANDIDATE",
                () => systemService.Retrieve("os_sr_cand", id, columns));
            if (authorizedCandidateVersion != null &&
                !string.Equals(row.RowVersion, authorizedCandidateVersion, StringComparison.Ordinal))
                throw new OperationError("NORMAL_BUSINESS_AUTHORIZATION_STALE");
            isolation?.ValidateRow(row);
            if (!row.Contains("os_sr_cand_stat")) throw new OperationError("CANDIDATE_INTEGRITY_FAILURE");
            int status = row.GetAttributeValue<OptionSetValue>("os_sr_cand_stat").Value;
            if (status < ActionRequest.NeedCall || status > ActionRequest.Failed) throw new OperationError("INVALID_CANDIDATE_STATUS");
            return new CandidateState
            {
                Id = id,
                Status = status,
                RowVersion = row.RowVersion,
                CandidateNumber = action == "CreateCandidate"
                    ? row.GetAttributeValue<string>("os_sr_cand_cnum") ?? ""
                    : ""
            };
        }

        private void EnsureCallerReadAccess(EntityReference target)
        {
            var response = (RetrievePrincipalAccessResponse)ExecuteAtStage("CC_CHECK_PROTECTED_READ_ACCESS",
                () => systemService.Execute(new RetrievePrincipalAccessRequest
                {
                    Target = target,
                    Principal = new EntityReference("systemuser", context.InitiatingUserId)
                }));
            if ((response.AccessRights & AccessRights.ReadAccess) != AccessRights.ReadAccess)
                throw new OperationError("CALLER_READ_ACCESS_REQUIRED");
        }

        private void SetCreateCandidateStage(string stage)
        {
            if (action == "CreateCandidate") stageChanged(stage);
        }

        private Guid Create(Entity row, string action, string mutation, string stage)
        {
            EnsureAllowedMutation(action, mutation);
            if (row.Id == Guid.Empty) row.Id = Guid.NewGuid();
            return ExecuteAtStage(stage, () => systemService.Create(row));
        }

        private static void EnsureAllowedMutation(string action, string mutation)
        {
            if (!CandidateOperation.AllowsMutation(action, mutation))
                throw new OperationError("UNSUPPORTED_MUTATION:" + action + ":" + mutation);
        }

        private T ExecuteAtStage<T>(string stage, Func<T> operation)
        {
            trace.Trace("CC_STAGE:{0}", stage);
            try
            {
                return operation();
            }
            catch (FaultException<OrganizationServiceFault> error)
            {
                var faultCode = "0x" + error.Detail.ErrorCode.ToString("X8", CultureInfo.InvariantCulture);
                trace.Trace("CC_SERVICE_FAULT:{0}:{1}", stage, faultCode);
                throw new OperationError("DATAVERSE_OPERATION_REJECTED:" + stage + ":" + faultCode, error);
            }
            catch (Exception error)
            {
                var category = ExceptionCategory(error);
                trace.Trace("CC_SERVICE_FAILURE:{0}:{1}", stage, category);
                throw new OperationError("CANDIDATE_CORE_FAILURE:" + stage + ":" + category, error);
            }
        }

        private static string ExceptionCategory(Exception error)
        {
            if (error is TimeoutException) return "TIMEOUT";
            if (error is InvalidPluginExecutionException) return "PLUGIN_EXECUTION";
            if (error is InvalidOperationException) return "INVALID_OPERATION";
            if (error is FaultException) return "SERVICE_FAULT";
            return "OTHER";
        }

        private static void SetProfile(Entity row, ActionRequest request)
        {
            var map = new Dictionary<string, string>(StringComparer.Ordinal)
            {
                ["CandidateName"] = "os_sr_cand_nm", ["CandidateEmail"] = "os_sr_cand_eml",
                ["CandidatePhone"] = "os_sr_cand_phn", ["CandidateCvUrl"] = "os_sr_cand_cvurl",
                ["PositionId"] = "os_sr_cand_pos", ["CandidateSourceId"] = "os_sr_cand_csrc",
                ["AssignedTaId"] = "os_sr_cand_ta"
            };
            var lookupTables = new Dictionary<string, string>(StringComparer.Ordinal)
            {
                ["PositionId"] = "os_sr_pos",
                ["CandidateSourceId"] = "os_sr_csrc",
                ["AssignedTaId"] = "os_sr_ta"
            };
            foreach (var pair in map)
            {
                object? value;
                if (request.Action == "UpdateCandidate")
                {
                    if (!request.ProfilePatch.TryGetValue(pair.Key, out var patch) ||
                        !patch.IsSelected) continue;
                    value = patch.Value;
                }
                else if (!request.Values.TryGetValue(pair.Key, out value)) continue;
                if (value is Guid id) row[pair.Value] = new EntityReference(lookupTables[pair.Key], id);
                else row[pair.Value] = value;
            }
        }

        public Guid CreateCandidate(ActionRequest request)
        {
            SetCreateCandidateStage("CANDIDATE_CREATE");
            EnsureAllowedMutation(request.Action, "CANDIDATE_CREATE");
            var row = new Entity("os_sr_cand");
            if (isolation != null) row.Id = isolation.ScopeId;
            SetProfile(row, request);
            row["os_sr_cand_stat"] = new OptionSetValue(ActionRequest.NeedCall);
            row["os_sr_cand_corid"] = request.Correlation.ToString("D");
            row["ownerid"] = new EntityReference("systemuser", request.Actor);
            return Create(row, request.Action, "CANDIDATE_CREATE", "CC_CREATE_CANDIDATE");
        }

        public string GetCreatedCandidateNumber(ActionRequest request, Guid id)
        {
            SetCreateCandidateStage("CANDIDATE_READBACK");
            EnsureCallerReadAccess(new EntityReference("os_sr_cand", id));
            var columns = new ColumnSet("os_sr_cand_nm", "os_sr_cand_eml", "os_sr_cand_phn",
                "os_sr_cand_cvurl", "os_sr_cand_pos", "os_sr_cand_csrc", "os_sr_cand_ta",
                "os_sr_cand_stat", "os_sr_cand_corid", "os_sr_cand_cnum", "ownerid");
            var row = ExecuteAtStage("CC_READ_CANDIDATE",
                () => systemService.Retrieve("os_sr_cand", id, columns));
            isolation?.ValidateRow(row);

            if (row.Id != id ||
                row.GetAttributeValue<string>("os_sr_cand_nm") != (string)request.Values["CandidateName"]! ||
                row.GetAttributeValue<string>("os_sr_cand_eml") != (string)request.Values["CandidateEmail"]! ||
                !SameOptionalText(row.GetAttributeValue<string>("os_sr_cand_phn"),
                    request.Values.TryGetValue("CandidatePhone", out var phone) ? (string?)phone : null) ||
                !SameOptionalText(row.GetAttributeValue<string>("os_sr_cand_cvurl"),
                    request.Values.TryGetValue("CandidateCvUrl", out var cvUrl) ? (string?)cvUrl : null) ||
                !SameOptionalReference(row, "os_sr_cand_pos", "os_sr_pos", request, "PositionId") ||
                !SameOptionalReference(row, "os_sr_cand_csrc", "os_sr_csrc", request, "CandidateSourceId") ||
                !SameOptionalReference(row, "os_sr_cand_ta", "os_sr_ta", request, "AssignedTaId") ||
                row.GetAttributeValue<OptionSetValue>("os_sr_cand_stat")?.Value != ActionRequest.NeedCall ||
                row.GetAttributeValue<string>("os_sr_cand_corid") != request.Correlation.ToString("D") ||
                row.GetAttributeValue<EntityReference>("ownerid")?.LogicalName != "systemuser" ||
                row.GetAttributeValue<EntityReference>("ownerid")?.Id != request.Actor)
                throw new OperationError("CANDIDATE_CREATE_READBACK_INVALID");

            var candidateNumber = row.GetAttributeValue<string>("os_sr_cand_cnum");
            if (string.IsNullOrWhiteSpace(candidateNumber) || candidateNumber.Length > 100)
                throw new OperationError("CANDIDATE_NUMBER_UNAVAILABLE");
            return candidateNumber;
        }

        private static bool SameOptionalText(string? actual, string? expected) =>
            string.Equals(actual ?? "", expected ?? "", StringComparison.Ordinal);

        private static bool SameOptionalReference(
            Entity row, string attribute, string logicalName, ActionRequest request, string inputName)
        {
            var actual = row.GetAttributeValue<EntityReference>(attribute);
            var expected = request.Values.TryGetValue(inputName, out var value) && value is Guid id
                ? (Guid?)id : null;
            if (!expected.HasValue) return actual == null;
            return actual?.LogicalName == logicalName && actual.Id == expected.Value;
        }

        public void UpdateCandidate(ActionRequest request, CandidateState candidate, int status)
        {
            EnsureAllowedMutation(request.Action, "CANDIDATE_UPDATE");
            var row = new Entity("os_sr_cand", candidate.Id) { RowVersion = candidate.RowVersion };
            if (request.Action == "UpdateCandidate") SetProfile(row, request);
            else row["os_sr_cand_stat"] = new OptionSetValue(status);
            ExecuteAtStage("CC_UPDATE_CANDIDATE",
                () => systemService.Execute(new UpdateRequest { Target = row, ConcurrencyBehavior = ConcurrencyBehavior.IfRowVersionMatches }));
        }

        public Guid CreateCall(ActionRequest request, Guid candidateId)
        {
            EnsureAllowedMutation(request.Action, "CALL_LOG_CREATE");
            var row = new Entity("os_sr_call");
            row["os_sr_call_cand"] = new EntityReference("os_sr_cand", candidateId);
            row["os_sr_call_out"] = new OptionSetValue((int)request.Values["CallOutcome"]!);
            row["os_sr_call_ctat"] = (DateTime)request.Values["ContactedAt"]!;
            row["os_sr_call_ctby"] = new EntityReference("systemuser", request.Actor);
            row["os_sr_call_corid"] = request.Correlation.ToString("D");
            row["ownerid"] = new EntityReference("systemuser", request.Actor);
            if (request.Values.TryGetValue("Notes", out var notes)) row["os_sr_call_nts"] = notes;
            return Create(row, request.Action, "CALL_LOG_CREATE", "CC_CREATE_CALL_LOG");
        }

        public Guid CreateHistory(ActionRequest request, Guid candidateId, int previous, int current)
        {
            EnsureAllowedMutation(request.Action, "STATUS_HISTORY_CREATE");
            var row = new Entity("os_sr_csh");
            row["os_sr_csh_cand"] = new EntityReference("os_sr_cand", candidateId);
            row["os_sr_csh_prevstat"] = new OptionSetValue(previous);
            row["os_sr_csh_newstat"] = new OptionSetValue(current);
            row["os_sr_csh_actr"] = new EntityReference("systemuser", request.Actor);
            row["os_sr_csh_chg"] = DateTime.UtcNow;
            row["os_sr_csh_corid"] = request.Correlation.ToString("D");
            row["os_sr_csh_cact"] = request.Action;
            row["ownerid"] = new EntityReference("systemuser", request.Actor);
            if (request.Values.TryGetValue("Reason", out var reason)) row["os_sr_csh_rsn"] = reason;
            if (request.Action == ActionRequest.ManualScheduleAction)
                row["os_sr_csh_rsn"] = "Manual Scheduling - availability not checked. No Outlook meeting or invitation created.";
            return Create(row, request.Action, "STATUS_HISTORY_CREATE", "CC_CREATE_STATUS_HISTORY");
        }

        public InterviewScheduleState? GetCurrentRound1Schedule(Guid candidateId)
        {
            var query = new QueryExpression("os_sr_intv")
            {
                ColumnSet = new ColumnSet(false),
                TopCount = 2
            };
            query.Criteria.AddCondition("os_sr_intv_cand", ConditionOperator.Equal, candidateId);
            query.Criteria.AddCondition("os_sr_intv_rnd", ConditionOperator.Equal, ActionRequest.Round1);
            var active = new FilterExpression(LogicalOperator.Or);
            active.AddCondition("os_sr_intv_stat", ConditionOperator.Null);
            active.AddCondition("os_sr_intv_stat", ConditionOperator.Equal, ActionRequest.ScheduleActive);
            query.Criteria.AddFilter(active);
            return ReadUniqueSchedule(query, "ACTIVE_SCHEDULE_REQUIRED",
                new[] { ActionRequest.ScheduleActive });
        }

        public InterviewScheduleState? GetProposedRound1Schedule(Guid candidateId)
        {
            var query = new QueryExpression("os_sr_intv")
            {
                ColumnSet = new ColumnSet(false),
                TopCount = 2
            };
            query.Criteria.AddCondition("os_sr_intv_cand", ConditionOperator.Equal, candidateId);
            query.Criteria.AddCondition("os_sr_intv_rnd", ConditionOperator.Equal, ActionRequest.Round1);
            query.Criteria.AddCondition("os_sr_intv_stat", ConditionOperator.Equal, ActionRequest.ScheduleProposed);
            return ReadUniqueSchedule(query, "PROPOSED_SCHEDULE_AMBIGUOUS",
                new[] { ActionRequest.ScheduleProposed });
        }

        private static ColumnSet ScheduleColumns() => new ColumnSet(
            "os_sr_intv_cand", "os_sr_intv_rnd", "os_sr_intv_ta", "os_sr_intv_loc",
            "os_sr_intv_strt", "os_sr_intv_end", "os_sr_intv_nts", "os_sr_intv_stat",
            "os_sr_intv_res", "os_sr_intv_rsn", "os_sr_intv_chg", "versionnumber");

        private InterviewScheduleState? ReadUniqueSchedule(
            QueryExpression query, string ambiguityCode, int[] acceptedStatuses)
        {
            var resultPage = ExecuteAtStage("CC_READ_INTERVIEW_SCHEDULE_IDS",
                () => systemService.RetrieveMultiple(query));
            if (observedScheduleAuthorization != null && resultPage.MoreRecords)
                throw new OperationError(ambiguityCode);
            var identities = resultPage.Entities;
            if (identities.Count == 0) return null;
            foreach (var identity in identities)
            {
                if (identity.Id == Guid.Empty) throw new OperationError("SCHEDULE_INTEGRITY_FAILURE");
                observedScheduleAuthorization?.Invoke(identity.Id);
                EnsureCallerReadAccess(identity.ToEntityReference());
            }
            if (identities.Count > 1) throw new OperationError(ambiguityCode);
            var row = ExecuteAtStage("CC_READ_INTERVIEW_SCHEDULE",
                () => systemService.Retrieve("os_sr_intv", identities[0].Id, ScheduleColumns()));
            isolation?.ValidateRow(row);
            var result = row.GetAttributeValue<OptionSetValue>("os_sr_intv_res")?.Value;
            var status = row.GetAttributeValue<OptionSetValue>("os_sr_intv_stat")?.Value;
            var candidate = row.GetAttributeValue<EntityReference>("os_sr_intv_cand");
            var interviewer = row.GetAttributeValue<EntityReference>("os_sr_intv_ta");
            var location = row.GetAttributeValue<EntityReference>("os_sr_intv_loc");
            if (row.Id == Guid.Empty || candidate == null || candidate.LogicalName != "os_sr_cand" ||
                interviewer == null || interviewer.LogicalName != "os_sr_ta" ||
#if FLOW_BOOKING_SOURCE
                (location == null ? !ConfirmedOnline(row, status) : location.LogicalName != "os_sr_loc" || location.Id == Guid.Empty) ||
#else
                location == null || location.LogicalName != "os_sr_loc" ||
#endif
                row.GetAttributeValue<OptionSetValue>("os_sr_intv_rnd")?.Value != ActionRequest.Round1 ||
                !row.Contains("os_sr_intv_strt") || !row.Contains("os_sr_intv_end") ||
                (status.HasValue && !acceptedStatuses.Contains(status.Value)) ||
                (result.HasValue && result.Value != ActionRequest.ResultPending &&
                    result.Value != ActionRequest.ResultPass && result.Value != ActionRequest.ResultFail))
                throw new OperationError("SCHEDULE_INTEGRITY_FAILURE");
            return new InterviewScheduleState
            {
                Id = row.Id,
                CandidateId = candidate.Id,
                InterviewerId = interviewer.Id,
#if FLOW_BOOKING_SOURCE
                LocationId = location?.Id,
#else
                LocationId = location.Id,
#endif
                StartAt = row.GetAttributeValue<DateTime>("os_sr_intv_strt"),
                EndAt = row.GetAttributeValue<DateTime>("os_sr_intv_end"),
                Notes = row.GetAttributeValue<string>("os_sr_intv_nts") ?? "",
                Reason = row.GetAttributeValue<string>("os_sr_intv_rsn") ?? "",
                ChangedAt = row.Contains("os_sr_intv_chg")
                    ? row.GetAttributeValue<DateTime>("os_sr_intv_chg") : (DateTime?)null,
                Status = status,
                Result = result,
                RowVersion = row.RowVersion
            };
        }

#if FLOW_BOOKING_SOURCE
        private bool ConfirmedOnline(Entity row, int? status)
        {
            // Keep legacy/manual reads independent of proposed schema until a missing Location
            // needs a positive, version-matched Online confirmation. Never infer mode from null.
            if (status != ActionRequest.ScheduleActive || string.IsNullOrEmpty(row.RowVersion) ||
                action == "CancelRound1" || action == "RequestReschedule") return false;
            var evidence = systemService.Retrieve("os_sr_intv", row.Id, new ColumnSet(
                "versionnumber", "os_sr_intv_mod", "os_sr_intv_bkst", "os_sr_intv_evt", "os_sr_intv_idem"));
            return evidence.Id == row.Id && evidence.RowVersion == row.RowVersion &&
                evidence.GetAttributeValue<OptionSetValue>("os_sr_intv_mod")?.Value == 100064000 &&
                evidence.GetAttributeValue<OptionSetValue>("os_sr_intv_bkst")?.Value == 100064013 &&
                !string.IsNullOrWhiteSpace(evidence.GetAttributeValue<string>("os_sr_intv_evt")) &&
                Guid.TryParseExact(evidence.GetAttributeValue<string>("os_sr_intv_idem"), "D", out var id) && id != Guid.Empty;
        }
#endif

        public InterviewScheduleState CreateRound1Schedule(
            ActionRequest request, Guid candidateId, int scheduleStatus)
        {
            EnsureAllowedMutation(request.Action, "INTERVIEW_SCHEDULE_CREATE");
            if (!ActionRequest.IsScheduleConfirmation(request.Action) && request.Action != "RequestReschedule")
                throw new OperationError("UNSUPPORTED_MUTATION:" + request.Action + ":INTERVIEW_SCHEDULE_CREATE");
            if (scheduleStatus != ActionRequest.ScheduleActive &&
                !(request.Action == "RequestReschedule" && scheduleStatus == ActionRequest.ScheduleProposed))
                throw new OperationError("UNSUPPORTED_SCHEDULE_STATE");
            ValidateNormalScheduleAvailability(request);
            if (request.ObservedSchedule != null && request.Action == "RequestReschedule")
                (observedRescheduleReferenceValidation ??
                    throw new OperationError("REFERENCE_VALIDATION_UNAVAILABLE"))(request);

            var row = new Entity("os_sr_intv");
            SetScheduleInputs(row, request, candidateId);
            row["os_sr_intv_stat"] = new OptionSetValue(scheduleStatus);
            row["os_sr_intv_res"] = new OptionSetValue(ActionRequest.ResultPending);
            row["ownerid"] = new EntityReference("systemuser", request.Actor);
            var id = Create(row, request.Action, "INTERVIEW_SCHEDULE_CREATE", "CC_CREATE_INTERVIEW_SCHEDULE");
            return ReadBackSchedule(request, id, candidateId, scheduleStatus);
        }

#if BOOKING_RUNTIME_SOURCE
        internal Guid UpdatedRound1ScheduleId { get; private set; }
#endif
        public InterviewScheduleState UpdateRound1Schedule(
            ActionRequest request, InterviewScheduleState schedule, int scheduleStatus)
        {
            EnsureAllowedMutation(request.Action, "INTERVIEW_SCHEDULE_UPDATE");
            if (schedule.Id == Guid.Empty || schedule.CandidateId == Guid.Empty ||
                string.IsNullOrEmpty(schedule.RowVersion))
                throw new OperationError("ROW_VERSION_UNAVAILABLE");

            var row = new Entity("os_sr_intv", schedule.Id) { RowVersion = schedule.RowVersion };
            row["os_sr_intv_stat"] = new OptionSetValue(scheduleStatus);
            if (ActionRequest.IsScheduleConfirmation(request.Action) &&
                schedule.Status == ActionRequest.ScheduleProposed &&
                scheduleStatus == ActionRequest.ScheduleActive)
            {
                ValidateNormalScheduleAvailability(request);
                SetScheduleInputs(row, request, schedule.CandidateId);
            }
            else if (request.Action == "RequestReschedule" &&
                scheduleStatus == ActionRequest.ScheduleSuperseded)
            {
                row["os_sr_intv_rsn"] = request.Values["Reason"];
                row["os_sr_intv_chg"] = DateTime.UtcNow;
            }
            else if (request.Action == "CancelRound1" &&
                scheduleStatus == ActionRequest.ScheduleCancelled)
            {
                row["os_sr_intv_rsn"] = request.Values["Reason"];
                row["os_sr_intv_chg"] = DateTime.UtcNow;
            }
            else
            {
                throw new OperationError("UNSUPPORTED_SCHEDULE_STATE");
            }

            ExecuteAtStage("CC_UPDATE_INTERVIEW_SCHEDULE",
                () => systemService.Execute(new UpdateRequest
                {
                    Target = row,
                    ConcurrencyBehavior = ConcurrencyBehavior.IfRowVersionMatches
                }));
#if BOOKING_RUNTIME_SOURCE
            UpdatedRound1ScheduleId = schedule.Id;
#endif
            return ReadBackSchedule(request, schedule.Id, schedule.CandidateId, scheduleStatus);
        }

        private void ValidateNormalScheduleAvailability(ActionRequest request)
        {
            if (isolation != null || request.Action != "MarkRound1Scheduled") return;
            Round1Availability.ValidateSave(Round1Availability.FromRequest(request),
                (DateTime)request.Values["StartAt"]!, (DateTime)request.Values["EndAt"]!,
                availabilityProvider, () => DateTime.UtcNow);
        }

        private static void SetScheduleInputs(Entity row, ActionRequest request, Guid candidateId)
        {
            row["os_sr_intv_cand"] = new EntityReference("os_sr_cand", candidateId);
            row["os_sr_intv_rnd"] = new OptionSetValue(ActionRequest.Round1);
            row["os_sr_intv_ta"] = new EntityReference("os_sr_ta", (Guid)request.Values["InterviewerId"]!);
            row["os_sr_intv_loc"] = new EntityReference("os_sr_loc", (Guid)request.Values["LocationId"]!);
            row["os_sr_intv_strt"] = (DateTime)request.Values["StartAt"]!;
            row["os_sr_intv_end"] = (DateTime)request.Values["EndAt"]!;
            if (request.Values.TryGetValue("Notes", out var notes))
                row["os_sr_intv_nts"] = notes;
        }

        private InterviewScheduleState ReadBackSchedule(
            ActionRequest request, Guid id, Guid candidateId, int expectedStatus)
        {
            EnsureCallerReadAccess(new EntityReference("os_sr_intv", id));
            var row = ExecuteAtStage("CC_VERIFY_INTERVIEW_SCHEDULE",
                () => systemService.Retrieve("os_sr_intv", id, ScheduleColumns()));
            isolation?.ValidateRow(row);
            if (row.Id != id || row.GetAttributeValue<EntityReference>("os_sr_intv_cand")?.Id != candidateId ||
                row.GetAttributeValue<OptionSetValue>("os_sr_intv_rnd")?.Value != ActionRequest.Round1 ||
                row.GetAttributeValue<OptionSetValue>("os_sr_intv_stat")?.Value != expectedStatus)
                throw new OperationError("SCHEDULE_PERSISTENCE_NOT_CONFIRMED");

            var state = new InterviewScheduleState
            {
                Id = row.Id,
                CandidateId = candidateId,
                InterviewerId = row.GetAttributeValue<EntityReference>("os_sr_intv_ta")?.Id ?? Guid.Empty,
                LocationId = row.GetAttributeValue<EntityReference>("os_sr_intv_loc")?.Id ?? Guid.Empty,
                StartAt = row.GetAttributeValue<DateTime>("os_sr_intv_strt"),
                EndAt = row.GetAttributeValue<DateTime>("os_sr_intv_end"),
                Notes = row.GetAttributeValue<string>("os_sr_intv_nts") ?? "",
                Reason = row.GetAttributeValue<string>("os_sr_intv_rsn") ?? "",
                ChangedAt = row.Contains("os_sr_intv_chg")
                    ? row.GetAttributeValue<DateTime>("os_sr_intv_chg") : (DateTime?)null,
                Status = expectedStatus,
                Result = row.GetAttributeValue<OptionSetValue>("os_sr_intv_res")?.Value,
                RowVersion = row.RowVersion
            };
            if (state.InterviewerId == Guid.Empty || state.LocationId == Guid.Empty ||
                !row.Contains("os_sr_intv_strt") || !row.Contains("os_sr_intv_end"))
                throw new OperationError("SCHEDULE_PERSISTENCE_NOT_CONFIRMED");
            if ((request.Action == "RequestReschedule" && expectedStatus == ActionRequest.ScheduleSuperseded) ||
                (request.Action == "CancelRound1" && expectedStatus == ActionRequest.ScheduleCancelled))
            {
                if (!string.Equals(state.Reason, (string)request.Values["Reason"]!, StringComparison.Ordinal) ||
                    !state.ChangedAt.HasValue)
                    throw new OperationError("SCHEDULE_PERSISTENCE_NOT_CONFIRMED");
            }
            if (ActionRequest.IsScheduleConfirmation(request.Action) ||
                (request.Action == "RequestReschedule" && expectedStatus == ActionRequest.ScheduleProposed))
            {
                if (state.InterviewerId != (Guid)request.Values["InterviewerId"]! ||
                    state.LocationId != (Guid)request.Values["LocationId"]! ||
                    state.StartAt != (DateTime)request.Values["StartAt"]! ||
                    state.EndAt != (DateTime)request.Values["EndAt"]! ||
                    (request.Values.TryGetValue("Notes", out var notes) &&
                        !string.Equals(state.Notes, (string?)notes ?? "", StringComparison.Ordinal)))
                    throw new OperationError("SCHEDULE_PERSISTENCE_NOT_CONFIRMED");
            }
            return state;
        }

        public void RecordRound1Result(ActionRequest request, InterviewScheduleState schedule, int result)
        {
            EnsureAllowedMutation(request.Action, "INTERVIEW_SCHEDULE_UPDATE");
            if (schedule.Id == Guid.Empty || string.IsNullOrEmpty(schedule.RowVersion))
                throw new OperationError("ROW_VERSION_UNAVAILABLE");
            if (result != ActionRequest.ResultPass && result != ActionRequest.ResultFail)
                throw new OperationError("UNSUPPORTED_INTERVIEW_RESULT");
            var row = new Entity("os_sr_intv", schedule.Id) { RowVersion = schedule.RowVersion };
            row["os_sr_intv_res"] = new OptionSetValue(result);
            row["os_sr_intv_recat"] = DateTime.UtcNow;
            row["os_sr_intv_rnts"] = request.Values.TryGetValue("ResultNotes", out var notes) ? notes : null;
            ExecuteAtStage("CC_UPDATE_INTERVIEW_SCHEDULE",
                () => systemService.Execute(new UpdateRequest
                {
                    Target = row,
                    ConcurrencyBehavior = ConcurrencyBehavior.IfRowVersionMatches
                }));
        }

        public void CreateReceipt(ActionRequest request, ActionResult result)
        {
            SetCreateCandidateStage("RECEIPT_CREATE");
            EnsureAllowedMutation(request.Action, "RECEIPT_CREATE");
            var row = new Entity("os_sr_oprc");
            row["os_sr_oprc_nm"] = request.Correlation.ToString("D");
            row["os_sr_oprc_corid"] = request.Correlation.ToString("D");
            row["os_sr_oprc_cact"] = request.Action;
            row["os_sr_oprc_hash"] = request.Fingerprint;
            row["os_sr_oprc_ver"] = "1";
            row["os_sr_oprc_cand"] = new EntityReference("os_sr_cand", result.CandidateId);
            row["os_sr_oprc_newstat"] = result.Current;
            if (result.Previous.HasValue) row["os_sr_oprc_prevstat"] = result.Previous.Value;
            if (result.CallId.HasValue) row["os_sr_oprc_callref"] = result.CallId.Value.ToString("D");
            if (result.HistoryId.HasValue) row["os_sr_oprc_histref"] = result.HistoryId.Value.ToString("D");
            Create(row, request.Action, "RECEIPT_CREATE", "CC_CREATE_RECEIPT");
        }

        internal BookingPersistenceStore CreateBookingPersistenceStore(
            BookingPersistenceSettings settings,
            IBookingContextResolver contextResolver) =>
            new BookingPersistenceStore(systemService, context, this, settings, contextResolver);
    }

    internal enum BookingMode
    {
        Online,
        Offline
    }

    internal enum BookingPersistenceState
    {
        Requested,
        ProviderAttemptStarted,
        ExternalCreated,
        Confirmed,
        Failed,
        Indeterminate,
        ReconciliationRequired
    }

    internal sealed class BookingPersistenceSettings
    {
        public bool Enabled { get; set; }
        public bool AllowLegacyUnfencedOutcomes { get; set; }
        public bool SchemaApproved { get; set; }
        public bool ApiIdentityBound { get; set; }
        public Guid AuthorizedIntegrationWriterId { get; set; }
        public int OnlineModeValue { get; set; }
        public int OfflineModeValue { get; set; }
        public IReadOnlyDictionary<BookingPersistenceState, int> StateValues { get; set; } =
            new Dictionary<BookingPersistenceState, int>();
    }

    internal sealed class BookingProviderAttemptClaim
    {
        public Guid OperationId { get; set; }
        public Guid CandidateId { get; set; }
        public Guid ActorId { get; set; }
        public Guid? ScopeId { get; set; }
        public string CandidateRowVersion { get; set; } = "";
        public string IntentRowVersion { get; set; } = "";
        public string RequestFingerprint { get; set; } = "";
        public Guid RequestReceiptCorrelationId { get; set; }
        public Guid CareerId { get; set; }
        public Guid TaReferenceId { get; set; }
        public Guid? RoomReferenceId { get; set; }
        public BookingMode Mode { get; set; }
        public DateTime SelectedStartUtc { get; set; }
        public DateTime SelectedEndUtc { get; set; }
    }

    internal sealed class BookingIntentRequest
    {
        public Guid OperationId { get; set; }
        public Guid CandidateId { get; set; }
        public string ExpectedCandidateRowVersion { get; set; } = "";
        public int ExpectedCandidateStatus { get; set; }
        public BookingMode Mode { get; set; }
        public DateTime StartUtc { get; set; }
        public DateTime EndUtc { get; set; }
    }

    internal sealed class BookingContext
    {
        public Guid CandidateId { get; set; }
        public string CandidateEmail { get; set; } = "";
        public string CvUrl { get; set; } = "";
        public Guid CareerId { get; set; }
        public bool CareerActive { get; set; }
        public Guid TaId { get; set; }
        public bool TaActive { get; set; }
        public string TaEmail { get; set; } = "";
        public Guid? RoomId { get; set; }
        public bool RoomActive { get; set; }
        public string RoomEmail { get; set; } = "";
        public Guid? ScopeId { get; set; }
    }

    internal interface IBookingContextResolver
    {
        BookingContext Resolve(IOrganizationService service, Guid candidateId, BookingMode mode);
    }

    internal sealed class BookingProviderOutcome
    {
        public Guid OperationId { get; set; }
        public Guid IntentId { get; set; }
        public string IntentRowVersion { get; set; } = "";
        public Guid CandidateId { get; set; }
        public Guid ActorId { get; set; }
        public Guid? ScopeId { get; set; }
        public string RequestFingerprint { get; set; } = "";
        public Guid RequestReceiptCorrelationId { get; set; }
        public string EventId { get; set; } = "";
        public string CandidateRowVersion { get; set; } = "";
        public BookingMode Mode { get; set; }
        public BookingReferenceVersions? ReferenceVersions { get; set; }
    }

    internal sealed class BookingReferenceVersions
    {
        public string CvContract { get; set; } = "";
        public string CvUrl { get; set; } = "";
        public Guid TaId { get; set; }
        public string TaVersion { get; set; } = "";
        public Guid CareerId { get; set; }
        public string CareerVersion { get; set; } = "";
        public Guid? RoomId { get; set; }
        public string? RoomVersion { get; set; }
    }

    internal sealed class BookingNonConfirmedOutcome
    {
        public Guid OutcomeCorrelationId { get; set; }
        public Guid OperationId { get; set; }
        public Guid IntentId { get; set; }
        public string IntentRowVersion { get; set; } = "";
        public Guid CandidateId { get; set; }
        public Guid ActorId { get; set; }
        public Guid? ScopeId { get; set; }
        public string RequestFingerprint { get; set; } = "";
        public Guid RequestReceiptCorrelationId { get; set; }
        public string? EventId { get; set; }
        public BookingPersistenceState State { get; set; }
        public string Code { get; set; } = "";
        public BookingMode Mode { get; set; }
        public string CandidateRowVersion { get; set; } = "";
        public BookingReferenceVersions? ReferenceVersions { get; set; }
    }

    internal sealed class BookingPersistenceResult
    {
        public Guid OperationId { get; set; }
        public Guid ScheduleId { get; set; }
        public Guid CandidateId { get; set; }
        public bool Replay { get; set; }
        public bool Claimed { get; set; }
        public bool CandidateTransitionCommitted { get; set; }
    }

    internal interface IBookingWorkerActorPolicy
    {
        void RequireWorkerActor(IPluginExecutionContext context, Guid actorId, Guid operationId, Guid candidateId);
    }

    internal sealed class BookingPersistenceStore
    {
        private const string IntentTable = "os_sr_intv";
        private const string ReceiptTable = "os_sr_oprc";
        private readonly IOrganizationService service;
        private readonly IPluginExecutionContext context;
        private readonly IOperationStore coreStore;
        private readonly BookingPersistenceSettings settings;
        private readonly IBookingContextResolver contextResolver;
        private readonly IBookingWorkerActorPolicy? workerActorPolicy;

        public BookingPersistenceStore(
            IOrganizationService service,
            IPluginExecutionContext context,
            IOperationStore coreStore,
            BookingPersistenceSettings settings,
            IBookingContextResolver contextResolver,
            IBookingWorkerActorPolicy? workerActorPolicy = null)
        {
            this.service = service;
            this.context = context;
            this.coreStore = coreStore;
            this.settings = settings;
            this.contextResolver = contextResolver;
            this.workerActorPolicy = workerActorPolicy;
        }

        internal bool IsBoundTo(IOrganizationService service, IPluginExecutionContext context) =>
            ReferenceEquals(this.service, service) && ReferenceEquals(this.context, context);

        public BookingPersistenceResult BeginOrRead(BookingIntentRequest request)
        {
            RequireReady();
            RequireTransaction();
            ValidateRequest(request);
            var actor = context.InitiatingUserId;
            var intent = FindIntent(request.OperationId);
            if (intent != null)
            {
                var receipt = FindReceipt(request.OperationId);
                var replayContext = ContextFromIntent(intent);
                var replayFingerprint = Fingerprint(request, actor, replayContext);
                var persistedMode = intent.GetAttributeValue<OptionSetValue>("os_sr_intv_mod")?.Value;
                var expectedMode = request.Mode == BookingMode.Online
                    ? settings.OnlineModeValue
                    : settings.OfflineModeValue;
                var persistedStart = intent.GetAttributeValue<DateTime?>("os_sr_intv_strt");
                var persistedEnd = intent.GetAttributeValue<DateTime?>("os_sr_intv_end");
                var persistedActor = intent.GetAttributeValue<EntityReference>("ownerid")?.Id;
                if (receipt == null ||
                    receipt.GetAttributeValue<string>("os_sr_oprc_cact") != "RequestRound1Booking" ||
                    receipt.GetAttributeValue<string>("os_sr_oprc_hash") != replayFingerprint ||
                    receipt.GetAttributeValue<EntityReference>("os_sr_oprc_cand")?.Id != request.CandidateId ||
                    intent.GetAttributeValue<string>("os_sr_intv_idem") != request.OperationId.ToString("D") ||
                    intent.GetAttributeValue<EntityReference>("os_sr_intv_cand")?.Id != request.CandidateId ||
                    intent.GetAttributeValue<string>("os_sr_intv_bkhsh") != replayFingerprint ||
                    persistedActor != actor ||
                    persistedMode != expectedMode ||
                    !persistedStart.HasValue || persistedStart.Value.ToUniversalTime() != request.StartUtc ||
                    !persistedEnd.HasValue || persistedEnd.Value.ToUniversalTime() != request.EndUtc)
                    throw new OperationError("CORRELATION_CONFLICT");
                return Result(intent, request.OperationId, replay: true,
                    confirmed: StateValue(intent) == settings.StateValues[BookingPersistenceState.Confirmed]);
            }

            var candidate = coreStore.GetCandidate(request.CandidateId);
            if (candidate.Status != ActionRequest.Waiting ||
                request.ExpectedCandidateStatus != candidate.Status ||
                !string.Equals(request.ExpectedCandidateRowVersion, candidate.RowVersion, StringComparison.Ordinal))
                throw new OperationError("STALE_EXPECTED_STATUS");

            var resolved = contextResolver.Resolve(service, request.CandidateId, request.Mode);
            ValidateResolvedContext(request, resolved);
            var fingerprint = Fingerprint(request, actor, resolved);

            if (coreStore.GetCurrentRound1Schedule(request.CandidateId) != null ||
                coreStore.GetProposedRound1Schedule(request.CandidateId) != null)
                throw new OperationError("ACTIVE_SCHEDULE_CONFLICT");

            var schedule = new Entity(IntentTable);
            schedule["os_sr_intv_cand"] = new EntityReference("os_sr_cand", request.CandidateId);
            schedule["os_sr_intv_rnd"] = new OptionSetValue(ActionRequest.Round1);
            schedule["os_sr_intv_ta"] = new EntityReference("os_sr_ta", resolved.TaId);
            if (resolved.RoomId.HasValue)
                schedule["os_sr_intv_loc"] = new EntityReference("os_sr_loc", resolved.RoomId.Value);
            schedule["os_sr_intv_strt"] = request.StartUtc;
            schedule["os_sr_intv_end"] = request.EndUtc;
            schedule["os_sr_intv_res"] = new OptionSetValue(ActionRequest.ResultPending);
            schedule["os_sr_intv_stat"] = new OptionSetValue(ActionRequest.ScheduleProposed);
            schedule["os_sr_intv_mod"] = new OptionSetValue(
                request.Mode == BookingMode.Online ? settings.OnlineModeValue : settings.OfflineModeValue);
            schedule["os_sr_intv_idem"] = request.OperationId.ToString("D");
            schedule["os_sr_intv_bkst"] = State(BookingPersistenceState.Requested);
            schedule["os_sr_intv_bkhsh"] = fingerprint;
            schedule["os_sr_intv_cvrv"] = candidate.RowVersion;
            schedule["os_sr_intv_careid"] = resolved.CareerId.ToString("D");
            schedule["os_sr_intv_scop"] = resolved.ScopeId?.ToString("D");
            schedule["ownerid"] = new EntityReference("systemuser", actor);
            var scheduleId = service.Create(schedule);

            CreateReceipt(request.OperationId, "RequestRound1Booking", fingerprint,
                request.CandidateId, request.ExpectedCandidateStatus, request.ExpectedCandidateStatus);
            return new BookingPersistenceResult
            {
                OperationId = request.OperationId,
                ScheduleId = scheduleId,
                CandidateId = request.CandidateId
            };
        }

        public bool TryBeginProviderAttempt(Guid operationId)
        {
            throw new OperationError("PROVIDER_ATTEMPT_V2_CLAIM_REQUIRED");
        }

        public bool TryBeginProviderAttempt(BookingProviderAttemptClaim claim)
        {
            RequireReady();
            RequireTransaction();
            if (claim == null || claim.OperationId == Guid.Empty ||
                claim.CandidateId == Guid.Empty || claim.ActorId == Guid.Empty ||
                claim.RequestReceiptCorrelationId != claim.OperationId ||
                claim.CareerId == Guid.Empty || claim.TaReferenceId == Guid.Empty ||
                string.IsNullOrWhiteSpace(claim.CandidateRowVersion) ||
                string.IsNullOrWhiteSpace(claim.IntentRowVersion) ||
                string.IsNullOrEmpty(claim.RequestFingerprint) ||
                claim.RequestFingerprint.Length != 64 ||
                !claim.RequestFingerprint.All(Uri.IsHexDigit) ||
                claim.SelectedStartUtc.Kind != DateTimeKind.Utc ||
                claim.SelectedEndUtc.Kind != DateTimeKind.Utc ||
                claim.SelectedEndUtc <= claim.SelectedStartUtc ||
                claim.Mode == BookingMode.Online && claim.RoomReferenceId.HasValue ||
                claim.Mode == BookingMode.Offline &&
                    (!claim.RoomReferenceId.HasValue || claim.RoomReferenceId.Value == Guid.Empty) ||
                claim.Mode != BookingMode.Online && claim.Mode != BookingMode.Offline)
                throw new OperationError("PROVIDER_ATTEMPT_BINDING_INVALID");

            var intent = RequireIntent(claim.OperationId);
            var candidateId = intent.GetAttributeValue<EntityReference>("os_sr_intv_cand")?.Id;
            var actorId = intent.GetAttributeValue<EntityReference>("ownerid")?.Id;
            var scopeId = Guid.TryParseExact(intent.GetAttributeValue<string>("os_sr_intv_scop"),
                "D", out var persistedScope) ? persistedScope : (Guid?)null;
            var modeValue = intent.GetAttributeValue<OptionSetValue>("os_sr_intv_mod")?.Value;
            var expectedModeValue = claim.Mode == BookingMode.Online
                ? settings.OnlineModeValue
                : settings.OfflineModeValue;
            var persistedStart = intent.GetAttributeValue<DateTime?>("os_sr_intv_strt");
            var persistedEnd = intent.GetAttributeValue<DateTime?>("os_sr_intv_end");
            var persistedCandidateRowVersion = intent.GetAttributeValue<string>("os_sr_intv_cvrv");
            var receipt = FindReceipt(claim.RequestReceiptCorrelationId);
            var candidate = coreStore.GetCandidate(claim.CandidateId);
            var resolved = contextResolver.Resolve(service, claim.CandidateId, claim.Mode);
            ValidateResolvedContext(new BookingIntentRequest
            {
                CandidateId = claim.CandidateId,
                Mode = claim.Mode
            }, resolved);

            if (claim.ActorId != actorId ||
                claim.CandidateId != candidateId ||
                !string.Equals(claim.CandidateRowVersion, candidate.RowVersion, StringComparison.Ordinal) ||
                !string.Equals(claim.CandidateRowVersion, persistedCandidateRowVersion, StringComparison.Ordinal) ||
                !string.Equals(claim.IntentRowVersion, intent.RowVersion, StringComparison.Ordinal) ||
                !string.Equals(claim.RequestFingerprint,
                    intent.GetAttributeValue<string>("os_sr_intv_bkhsh"), StringComparison.Ordinal) ||
                receipt == null ||
                receipt.GetAttributeValue<string>("os_sr_oprc_cact") != "RequestRound1Booking" ||
                receipt.GetAttributeValue<string>("os_sr_oprc_hash") != claim.RequestFingerprint ||
                receipt.GetAttributeValue<EntityReference>("os_sr_oprc_cand")?.Id != claim.CandidateId ||
                scopeId != claim.ScopeId ||
                modeValue != expectedModeValue ||
                !persistedStart.HasValue || persistedStart.Value.ToUniversalTime() != claim.SelectedStartUtc ||
                !persistedEnd.HasValue || persistedEnd.Value.ToUniversalTime() != claim.SelectedEndUtc ||
                resolved.CareerId != claim.CareerId ||
                resolved.TaId != claim.TaReferenceId ||
                resolved.RoomId != claim.RoomReferenceId ||
                resolved.ScopeId != claim.ScopeId ||
                !string.Equals(intent.GetAttributeValue<string>("os_sr_intv_careid"),
                    claim.CareerId.ToString("D"), StringComparison.OrdinalIgnoreCase) ||
                StateValue(intent) != settings.StateValues[BookingPersistenceState.Requested] ||
                candidate.Status != ActionRequest.Waiting ||
                !string.Equals(intent.GetAttributeValue<string>("os_sr_intv_idem"),
                    claim.OperationId.ToString("D"), StringComparison.OrdinalIgnoreCase))
                throw new OperationError("PROVIDER_ATTEMPT_BINDING_INVALID");

            if (claim.ActorId != context.InitiatingUserId)
            {
                if (workerActorPolicy == null)
                    throw new OperationError("PROVIDER_ATTEMPT_BINDING_INVALID");
                workerActorPolicy.RequireWorkerActor(context, claim.ActorId, claim.OperationId, claim.CandidateId);
            }

            var update = new Entity(IntentTable, intent.Id) { RowVersion = intent.RowVersion };
            update["os_sr_intv_bkst"] = State(BookingPersistenceState.ProviderAttemptStarted);
            update["os_sr_intv_lsync"] = DateTime.UtcNow;
            service.Execute(new UpdateRequest
            {
                Target = update,
                ConcurrencyBehavior = ConcurrencyBehavior.IfRowVersionMatches
            });
            return true;
        }

        public void RecordExternalEvent(Guid operationId, string eventId)
        {
            RequireReady();
            RequireTransaction();
            RecordExternalEvent(RequireIntent(operationId), eventId);
        }

        private void RecordExternalEvent(Entity intent, string eventId)
        {
            if (string.IsNullOrWhiteSpace(eventId) || eventId.Length > 512)
                throw new OperationError("INVALID_EXTERNAL_EVENT");
            var existing = intent.GetAttributeValue<string>("os_sr_intv_evt");
            if (!string.IsNullOrEmpty(existing))
            {
                if (!string.Equals(existing, eventId, StringComparison.Ordinal))
                    throw new OperationError("EXTERNAL_EVENT_CONFLICT");
                return;
            }
            if (StateValue(intent) != settings.StateValues[BookingPersistenceState.ProviderAttemptStarted])
                throw new OperationError("BOOKING_STATE_CONFLICT");
            var update = new Entity(IntentTable, intent.Id) { RowVersion = intent.RowVersion };
            update["os_sr_intv_evt"] = eventId;
            update["os_sr_intv_bkst"] = State(BookingPersistenceState.ExternalCreated);
            service.Execute(new UpdateRequest
            {
                Target = update,
                ConcurrencyBehavior = ConcurrencyBehavior.IfRowVersionMatches
            });
        }

        internal void RecordBoundExternalEvent(BookingProviderOutcome binding)
        {
            RequireReady();
            RequireTransaction();
            if (binding == null || binding.OperationId == Guid.Empty ||
                binding.CandidateId == Guid.Empty || binding.IntentId == Guid.Empty ||
                string.IsNullOrWhiteSpace(binding.IntentRowVersion))
                throw new OperationError("UNTRUSTED_BOOKING_OUTCOME");
            var intent = RequireIntent(binding.OperationId);
            if (intent.Id != binding.IntentId ||
                !string.Equals(intent.RowVersion, binding.IntentRowVersion, StringComparison.Ordinal) ||
                binding.CandidateId != intent.GetAttributeValue<EntityReference>("os_sr_intv_cand")?.Id ||
                !HasValidOutcomeBinding(intent, binding.ActorId, binding.ScopeId,
                    binding.RequestFingerprint, binding.RequestReceiptCorrelationId) ||
                !string.Equals(binding.CandidateRowVersion,
                    intent.GetAttributeValue<string>("os_sr_intv_cvrv"), StringComparison.Ordinal) ||
                intent.GetAttributeValue<OptionSetValue>("os_sr_intv_mod")?.Value !=
                    (binding.Mode == BookingMode.Online ? settings.OnlineModeValue :
                     binding.Mode == BookingMode.Offline ? settings.OfflineModeValue : int.MinValue))
                throw new OperationError("UNTRUSTED_BOOKING_OUTCOME");
            RequireBoundActor(binding.ActorId, binding.OperationId, binding.CandidateId);
            RecordExternalEvent(intent, binding.EventId);
        }

        public void RecordNonConfirmedOutcome(BookingNonConfirmedOutcome outcome)
        {
            RequireReady();
            RequireTransaction();
            if (outcome == null || outcome.OutcomeCorrelationId == Guid.Empty ||
                outcome.OperationId == Guid.Empty ||
                outcome.OutcomeCorrelationId == outcome.OperationId ||
                outcome.CandidateId == Guid.Empty || outcome.IntentId == Guid.Empty ||
                string.IsNullOrWhiteSpace(outcome.IntentRowVersion))
                throw new OperationError("INVALID_BOOKING_OUTCOME");
            if (outcome.State != BookingPersistenceState.Failed &&
                outcome.State != BookingPersistenceState.Indeterminate &&
                outcome.State != BookingPersistenceState.ReconciliationRequired)
                throw new OperationError("INVALID_BOOKING_OUTCOME");
            if (string.IsNullOrEmpty(outcome.Code) || outcome.Code.Length > 40 ||
                outcome.Code.Any(character => !IsAsciiAlphaNumeric(character) && character != '_'))
                throw new OperationError("INVALID_BOOKING_OUTCOME");
            var intent = RequireIntent(outcome.OperationId);
            if (outcome.IntentId != intent.Id ||
                outcome.CandidateId != intent.GetAttributeValue<EntityReference>("os_sr_intv_cand")?.Id ||
                !HasValidOutcomeBinding(intent, outcome.ActorId, outcome.ScopeId,
                    outcome.RequestFingerprint, outcome.RequestReceiptCorrelationId) ||
                !string.Equals(outcome.EventId,
                    intent.GetAttributeValue<string>("os_sr_intv_evt"), StringComparison.Ordinal))
                throw new OperationError("UNTRUSTED_BOOKING_OUTCOME");
            RequireBoundActor(outcome.ActorId, outcome.OperationId, outcome.CandidateId);
            if (outcome.ReferenceVersions == null && !settings.AllowLegacyUnfencedOutcomes)
                throw new OperationError("BOOKING_TERMINAL_FENCE_UNAVAILABLE");
            var fingerprint = NonConfirmedFingerprint(outcome);
            var receipt = FindReceipt(outcome.OutcomeCorrelationId);
            if (receipt != null)
            {
                if (receipt.GetAttributeValue<string>("os_sr_oprc_cact") != "RecordBookingOutcome" ||
                    receipt.GetAttributeValue<string>("os_sr_oprc_hash") != fingerprint ||
                    receipt.GetAttributeValue<EntityReference>("os_sr_oprc_cand")?.Id !=
                        outcome.CandidateId ||
                    StateValue(intent) != settings.StateValues[outcome.State] ||
                    intent.GetAttributeValue<string>("os_sr_intv_err") != outcome.Code)
                    throw new OperationError("CORRELATION_CONFLICT");
                return;
            }
            if (!string.Equals(outcome.IntentRowVersion, intent.RowVersion, StringComparison.Ordinal))
                throw new OperationError("BOOKING_INTENT_VERSION_CONFLICT");
            if (StateValue(intent) == settings.StateValues[BookingPersistenceState.Confirmed])
                throw new OperationError("BOOKING_ALREADY_CONFIRMED");
            var currentState = StateValue(intent);
            var terminalStates = new[]
            {
                BookingPersistenceState.Failed,
                BookingPersistenceState.Indeterminate,
                BookingPersistenceState.ReconciliationRequired
            };
            if (terminalStates.Any(terminal => currentState == settings.StateValues[terminal]))
            {
                throw new OperationError("BOOKING_STATE_CONFLICT");
            }
            if (currentState != settings.StateValues[BookingPersistenceState.Requested] &&
                currentState != settings.StateValues[BookingPersistenceState.ProviderAttemptStarted] &&
                currentState != settings.StateValues[BookingPersistenceState.ExternalCreated])
                throw new OperationError("BOOKING_STATE_CONFLICT");
            if (outcome.ReferenceVersions != null)
            {
                var modeValue = outcome.Mode == BookingMode.Online ? settings.OnlineModeValue :
                    outcome.Mode == BookingMode.Offline ? settings.OfflineModeValue : int.MinValue;
                var persisted = ContextFromIntent(intent);
                var resolved = contextResolver.Resolve(service, outcome.CandidateId, outcome.Mode);
                ValidateResolvedContext(new BookingIntentRequest
                {
                    CandidateId = outcome.CandidateId, Mode = outcome.Mode
                }, resolved);
                var candidate = coreStore.GetCandidate(outcome.CandidateId);
                if (intent.GetAttributeValue<OptionSetValue>("os_sr_intv_mod")?.Value != modeValue ||
                    resolved.TaId != persisted.TaId || resolved.RoomId != persisted.RoomId ||
                    resolved.CareerId != persisted.CareerId || resolved.ScopeId != persisted.ScopeId ||
                    candidate.Status != ActionRequest.Waiting ||
                    string.IsNullOrWhiteSpace(outcome.CandidateRowVersion) ||
                    candidate.RowVersion != outcome.CandidateRowVersion ||
                    intent.GetAttributeValue<string>("os_sr_intv_cvrv") != outcome.CandidateRowVersion)
                    throw new OperationError("BOOKING_REFERENCE_CHANGED");
                FenceReferences(new BookingProviderOutcome
                {
                    CandidateId = outcome.CandidateId,
                    CandidateRowVersion = outcome.CandidateRowVersion,
                    Mode = outcome.Mode,
                    ReferenceVersions = outcome.ReferenceVersions
                }, resolved);
            }
            var update = new Entity(IntentTable, outcome.IntentId) { RowVersion = outcome.IntentRowVersion };
            update["os_sr_intv_bkst"] = State(outcome.State);
            update["os_sr_intv_err"] = outcome.Code;
            update["os_sr_intv_lsync"] = DateTime.UtcNow;
            service.Execute(new UpdateRequest
            {
                Target = update,
                ConcurrencyBehavior = ConcurrencyBehavior.IfRowVersionMatches
            });
            CreateReceipt(outcome.OutcomeCorrelationId, "RecordBookingOutcome", fingerprint,
                intent.GetAttributeValue<EntityReference>("os_sr_intv_cand")?.Id ?? Guid.Empty,
                ActionRequest.Waiting, ActionRequest.Waiting);
        }

        public BookingPersistenceResult TryCommitConfirmedOutcome(
            Guid outcomeCorrelationId, BookingProviderOutcome outcome)
        {
            RequireReady();
            RequireTransaction();
            if (outcomeCorrelationId == Guid.Empty || outcome == null ||
                outcome.OperationId == Guid.Empty || outcome.CandidateId == Guid.Empty ||
                outcomeCorrelationId == outcome.OperationId ||
                outcome.IntentId == Guid.Empty || string.IsNullOrWhiteSpace(outcome.IntentRowVersion) ||
                string.IsNullOrWhiteSpace(outcome.EventId))
                throw new OperationError("INVALID_BOOKING_OUTCOME");
            var outcomeFingerprint = OutcomeFingerprint(outcome);
            var intent = RequireIntent(outcome.OperationId);
            var persistedModeValue = intent.GetAttributeValue<OptionSetValue>("os_sr_intv_mod")?.Value;
            var outcomeModeValue = outcome.Mode == BookingMode.Online ? settings.OnlineModeValue :
                outcome.Mode == BookingMode.Offline ? settings.OfflineModeValue : int.MinValue;
            if (outcome.IntentId != intent.Id ||
                outcome.CandidateId != intent.GetAttributeValue<EntityReference>("os_sr_intv_cand")?.Id ||
                !string.Equals(outcome.EventId, intent.GetAttributeValue<string>("os_sr_intv_evt"), StringComparison.Ordinal) ||
                !string.Equals(outcome.CandidateRowVersion, intent.GetAttributeValue<string>("os_sr_intv_cvrv"), StringComparison.Ordinal) ||
                persistedModeValue != outcomeModeValue ||
                !HasValidOutcomeBinding(intent, outcome.ActorId, outcome.ScopeId,
                    outcome.RequestFingerprint, outcome.RequestReceiptCorrelationId))
                throw new OperationError("UNTRUSTED_BOOKING_OUTCOME");
            RequireBoundActor(outcome.ActorId, outcome.OperationId, outcome.CandidateId);
            if (outcome.ReferenceVersions == null && !settings.AllowLegacyUnfencedOutcomes)
                throw new OperationError("BOOKING_TERMINAL_FENCE_UNAVAILABLE");
            var priorReceipt = FindReceipt(outcomeCorrelationId);
            if (priorReceipt != null)
            {
                if (priorReceipt.GetAttributeValue<string>("os_sr_oprc_cact") != "RecordBookingOutcome" ||
                    priorReceipt.GetAttributeValue<string>("os_sr_oprc_hash") != outcomeFingerprint ||
                    priorReceipt.GetAttributeValue<EntityReference>("os_sr_oprc_cand")?.Id != outcome.CandidateId ||
                    StateValue(intent) != settings.StateValues[BookingPersistenceState.Confirmed] ||
                    intent.GetAttributeValue<OptionSetValue>("os_sr_intv_stat")?.Value != ActionRequest.ScheduleActive)
                    throw new OperationError("CORRELATION_CONFLICT");
                return new BookingPersistenceResult
                {
                    OperationId = outcome.OperationId,
                    CandidateId = outcome.CandidateId,
                    Replay = true,
                    CandidateTransitionCommitted = true
                };
            }

            if (!string.Equals(outcome.IntentRowVersion, intent.RowVersion, StringComparison.Ordinal))
                throw new OperationError("BOOKING_INTENT_VERSION_CONFLICT");
            if (outcome.CandidateId != intent.GetAttributeValue<EntityReference>("os_sr_intv_cand")?.Id ||
                !string.Equals(outcome.EventId, intent.GetAttributeValue<string>("os_sr_intv_evt"), StringComparison.Ordinal) ||
                StateValue(intent) != settings.StateValues[BookingPersistenceState.ExternalCreated] ||
                !HasValidOutcomeBinding(intent, outcome.ActorId, outcome.ScopeId,
                    outcome.RequestFingerprint, outcome.RequestReceiptCorrelationId))
                throw new OperationError("UNTRUSTED_BOOKING_OUTCOME");

            var persistedMode = intent.GetAttributeValue<OptionSetValue>("os_sr_intv_mod")?.Value;
            var expectedMode = outcome.Mode == BookingMode.Online
                ? settings.OnlineModeValue
                : outcome.Mode == BookingMode.Offline ? settings.OfflineModeValue : int.MinValue;
            var resolved = contextResolver.Resolve(service, outcome.CandidateId, outcome.Mode);
            ValidateResolvedContext(new BookingIntentRequest
            {
                CandidateId = outcome.CandidateId,
                Mode = outcome.Mode
            }, resolved);
            var persistedContext = ContextFromIntent(intent);
            if (persistedMode != expectedMode ||
                resolved.TaId != persistedContext.TaId ||
                resolved.RoomId != persistedContext.RoomId ||
                resolved.CareerId != persistedContext.CareerId ||
                resolved.ScopeId != persistedContext.ScopeId)
                throw new OperationError("BOOKING_REFERENCE_CHANGED");

            var candidate = coreStore.GetCandidate(outcome.CandidateId);
            var expectedVersion = intent.GetAttributeValue<string>("os_sr_intv_cvrv");
            if (candidate.Status != ActionRequest.Waiting ||
                !string.Equals(candidate.RowVersion, expectedVersion, StringComparison.Ordinal) ||
                !string.Equals(outcome.CandidateRowVersion, expectedVersion, StringComparison.Ordinal))
                throw new OperationError("STALE_EXPECTED_STATUS");

            var candidateVersion = outcome.CandidateRowVersion;
            if (outcome.ReferenceVersions != null)
                candidateVersion = FenceReferences(outcome, resolved);

            var candidateUpdate = new Entity("os_sr_cand", candidate.Id) { RowVersion = candidateVersion };
            candidateUpdate["os_sr_cand_stat"] = new OptionSetValue(ActionRequest.Scheduled);
            service.Execute(new UpdateRequest
            {
                Target = candidateUpdate,
                ConcurrencyBehavior = ConcurrencyBehavior.IfRowVersionMatches
            });

            var scheduleUpdate = new Entity(IntentTable, outcome.IntentId) { RowVersion = outcome.IntentRowVersion };
            scheduleUpdate["os_sr_intv_stat"] = new OptionSetValue(ActionRequest.ScheduleActive);
            scheduleUpdate["os_sr_intv_bkst"] = State(BookingPersistenceState.Confirmed);
            scheduleUpdate["os_sr_intv_bkat"] = DateTime.UtcNow;
            scheduleUpdate["os_sr_intv_lsync"] = DateTime.UtcNow;
            scheduleUpdate["os_sr_intv_err"] = "CONFIRMED";
            service.Execute(new UpdateRequest
            {
                Target = scheduleUpdate,
                ConcurrencyBehavior = ConcurrencyBehavior.IfRowVersionMatches
            });

            var actor = intent.GetAttributeValue<EntityReference>("ownerid")?.Id ?? Guid.Empty;
            if (actor == Guid.Empty) throw new OperationError("BOOKING_INTENT_INTEGRITY_FAILURE");
            service.Create(new Entity("os_sr_csh")
            {
                ["os_sr_csh_cand"] = new EntityReference("os_sr_cand", candidate.Id),
                ["os_sr_csh_prevstat"] = new OptionSetValue(ActionRequest.Waiting),
                ["os_sr_csh_newstat"] = new OptionSetValue(ActionRequest.Scheduled),
                ["os_sr_csh_actr"] = new EntityReference("systemuser", actor),
                ["os_sr_csh_chg"] = DateTime.UtcNow,
                ["os_sr_csh_corid"] = outcomeCorrelationId.ToString("D"),
                ["os_sr_csh_cact"] = "RecordBookingOutcome",
                ["ownerid"] = new EntityReference("systemuser", actor)
            });
            CreateReceipt(outcomeCorrelationId, "RecordBookingOutcome", outcomeFingerprint,
                candidate.Id, ActionRequest.Waiting, ActionRequest.Scheduled);
            return new BookingPersistenceResult
            {
                OperationId = outcome.OperationId,
                ScheduleId = intent.Id,
                CandidateId = candidate.Id,
                CandidateTransitionCommitted = true
            };
        }

        private string FenceReferences(BookingProviderOutcome outcome, BookingContext before)
        {
            var versions = outcome.ReferenceVersions!;
            if (versions.CvContract != "candidate-url-v1" ||
                !string.Equals(versions.CvUrl, before.CvUrl, StringComparison.Ordinal) ||
                versions.TaId != before.TaId || versions.CareerId != before.CareerId ||
                versions.RoomId != before.RoomId ||
                (outcome.Mode == BookingMode.Online && (versions.RoomId.HasValue || versions.RoomVersion != null)) ||
                (outcome.Mode == BookingMode.Offline && (!versions.RoomId.HasValue ||
                    string.IsNullOrWhiteSpace(versions.RoomVersion))) ||
                string.IsNullOrWhiteSpace(versions.TaVersion) ||
                string.IsNullOrWhiteSpace(versions.CareerVersion))
                throw new OperationError("BOOKING_REFERENCE_FENCE_BINDING_INVALID");

            var dependencies = new List<(string Table, Guid Id, string Version, string Field)>
            {
                ("os_sr_cand", outcome.CandidateId, outcome.CandidateRowVersion, "os_sr_cand_bkfenc"),
                ("os_sr_lgcar", versions.CareerId, versions.CareerVersion, "os_sr_lgcar_bkfenc"),
                ("os_sr_ta", versions.TaId, versions.TaVersion, "os_sr_ta_bkfenc")
            };
            if (versions.RoomId.HasValue)
                dependencies.Add(("os_sr_loc", versions.RoomId.Value, versions.RoomVersion!, "os_sr_loc_bkfenc"));
            dependencies = dependencies.OrderBy(row => row.Table, StringComparer.Ordinal)
                .ThenBy(row => row.Id).ToList();
            var token = Guid.NewGuid().ToString("D");
            foreach (var dependency in dependencies)
            {
                var response = (RetrieveEntityResponse)service.Execute(new RetrieveEntityRequest
                {
                    LogicalName = dependency.Table,
                    EntityFilters = EntityFilters.Entity | EntityFilters.Attributes,
                    RetrieveAsIfPublished = false
                });
                var metadata = response.EntityMetadata;
                var field = metadata?.Attributes?.OfType<StringAttributeMetadata>()
                    .SingleOrDefault(attribute => attribute.LogicalName == dependency.Field);
                if (metadata?.LogicalName != dependency.Table ||
                    metadata.IsOptimisticConcurrencyEnabled != true || field == null ||
                    field.IsValidForUpdate != true || field.MaxLength.GetValueOrDefault() < 36)
                    throw new OperationError("BOOKING_REFERENCE_FENCE_UNAVAILABLE");
                var update = new Entity(dependency.Table, dependency.Id) { RowVersion = dependency.Version };
                update[dependency.Field] = token;
                service.Execute(new UpdateRequest
                {
                    Target = update,
                    ConcurrencyBehavior = ConcurrencyBehavior.IfRowVersionMatches
                });
            }

            string? candidateVersion = null;
            foreach (var dependency in dependencies)
            {
                var row = service.Retrieve(dependency.Table, dependency.Id,
                    new ColumnSet(dependency.Field));
                if (row.Id != dependency.Id || string.IsNullOrWhiteSpace(row.RowVersion) ||
                    row.RowVersion == dependency.Version ||
                    row.GetAttributeValue<string>(dependency.Field) != token)
                    throw new OperationError("BOOKING_REFERENCE_FENCE_CONFLICT");
                if (dependency.Table == "os_sr_cand") candidateVersion = row.RowVersion;
            }
            var after = contextResolver.Resolve(service, outcome.CandidateId, outcome.Mode);
            ValidateResolvedContext(new BookingIntentRequest
            {
                CandidateId = outcome.CandidateId, Mode = outcome.Mode
            }, after);
            if (after.CandidateId != before.CandidateId || after.TaId != before.TaId ||
                after.RoomId != before.RoomId || after.CareerId != before.CareerId ||
                after.ScopeId != before.ScopeId || after.CandidateEmail != before.CandidateEmail ||
                after.TaEmail != before.TaEmail || after.RoomEmail != before.RoomEmail ||
                after.CvUrl != before.CvUrl || after.TaActive != before.TaActive ||
                after.RoomActive != before.RoomActive || after.CareerActive != before.CareerActive)
                throw new OperationError("BOOKING_REFERENCE_CHANGED");
            var candidate = service.Retrieve("os_sr_cand", outcome.CandidateId,
                new ColumnSet("os_sr_cand_cvurl", "os_sr_cand_stat"));
            if (candidate.RowVersion != candidateVersion ||
                candidate.GetAttributeValue<OptionSetValue>("os_sr_cand_stat")?.Value != ActionRequest.Waiting ||
                candidate.GetAttributeValue<string>("os_sr_cand_cvurl") != after.CvUrl)
                throw new OperationError("BOOKING_REFERENCE_CHANGED");
            return candidateVersion ?? throw new OperationError("BOOKING_REFERENCE_FENCE_CONFLICT");
        }

        private void RequireReady()
        {
            if (!settings.Enabled || !settings.SchemaApproved || !settings.ApiIdentityBound ||
                settings.AuthorizedIntegrationWriterId == Guid.Empty ||
                settings.StateValues == null || !Enum.GetValues(typeof(BookingPersistenceState))
                    .Cast<BookingPersistenceState>().All(settings.StateValues.ContainsKey) ||
                settings.StateValues.Values.Distinct().Count() != Enum.GetValues(typeof(BookingPersistenceState)).Length ||
                settings.OnlineModeValue == settings.OfflineModeValue)
                throw new OperationError("BOOKING_PERSISTENCE_DISABLED");
        }

        private void RequireTransaction()
        {
            if (!context.IsInTransaction || settings.AuthorizedIntegrationWriterId == Guid.Empty ||
                context.UserId != settings.AuthorizedIntegrationWriterId ||
                context.InitiatingUserId == Guid.Empty)
                throw new OperationError("UNSUPPORTED_EXECUTION_CONTEXT");
        }

#if FLOW_BOOKING_SOURCE
        internal Entity? FlowIntent(Guid operationId) => FindIntent(operationId);

        // Completion changes the fenced row versions. Read the committed receipt by
        // schedule correlation rather than recomputing it from post-commit versions.
        internal bool HasFlowCompletion(Guid scheduleId, Guid candidateId)
        {
            var receipt = FindReceipt(scheduleId);
            return receipt != null && receipt.GetAttributeValue<string>("os_sr_oprc_cact") == "RecordBookingOutcome" &&
                receipt.GetAttributeValue<EntityReference>("os_sr_oprc_cand")?.Id == candidateId &&
                receipt.GetAttributeValue<string>("os_sr_oprc_hash")?.Length == 64;
        }
#endif
        private Entity? FindIntent(Guid operationId)
        {
            var query = new QueryExpression(IntentTable)
            {
                ColumnSet = new ColumnSet("os_sr_intv_cand", "os_sr_intv_idem", "os_sr_intv_bkst",
                    "os_sr_intv_bkhsh", "os_sr_intv_cvrv", "os_sr_intv_evt", "os_sr_intv_mod",
                    "os_sr_intv_scop", "os_sr_intv_careid", "os_sr_intv_ta", "os_sr_intv_loc",
#if FLOW_BOOKING_SOURCE
                    "os_sr_intv_orgeml", "os_sr_intv_stat",
#endif
                    "os_sr_intv_strt", "os_sr_intv_end", "ownerid", "versionnumber"),
                TopCount = 2
            };
            query.Criteria.AddCondition("os_sr_intv_idem", ConditionOperator.Equal, operationId.ToString("D"));
            var rows = service.RetrieveMultiple(query).Entities;
            if (rows.Count > 1) throw new OperationError("BOOKING_INTENT_INTEGRITY_FAILURE");
            return rows.Count == 0 ? null : rows[0];
        }

        private Entity RequireIntent(Guid operationId) =>
            FindIntent(operationId) ?? throw new OperationError("BOOKING_INTENT_NOT_FOUND");

        internal Entity RequireStage2Claim(BookingProviderOutcome outcome, BookingPersistenceState state)
        {
            RequireReady();
            RequireTransaction();
            if (outcome == null || outcome.OperationId == Guid.Empty || outcome.CandidateId == Guid.Empty ||
                outcome.Mode != BookingMode.Online && outcome.Mode != BookingMode.Offline)
                throw new OperationError("UNTRUSTED_BOOKING_OUTCOME");
            var intent = RequireIntent(outcome.OperationId);
            var expectedMode = outcome.Mode == BookingMode.Online ? settings.OnlineModeValue : settings.OfflineModeValue;
            var existingEvent = intent.GetAttributeValue<string>("os_sr_intv_evt");
            if (intent.Id == Guid.Empty || string.IsNullOrWhiteSpace(intent.RowVersion) ||
                StateValue(intent) != settings.StateValues[state] ||
                intent.GetAttributeValue<EntityReference>("os_sr_intv_cand")?.Id != outcome.CandidateId ||
                intent.GetAttributeValue<OptionSetValue>("os_sr_intv_mod")?.Value != expectedMode ||
                !string.Equals(intent.GetAttributeValue<string>("os_sr_intv_cvrv"),
                    outcome.CandidateRowVersion, StringComparison.Ordinal) ||
                !HasValidOutcomeBinding(intent, outcome.ActorId, outcome.ScopeId,
                    outcome.RequestFingerprint, outcome.RequestReceiptCorrelationId) ||
                (state == BookingPersistenceState.ProviderAttemptStarted && !string.IsNullOrEmpty(existingEvent)) ||
                (state == BookingPersistenceState.ExternalCreated &&
                    !string.Equals(existingEvent, outcome.EventId, StringComparison.Ordinal)))
                throw new OperationError("UNTRUSTED_BOOKING_OUTCOME");
            RequireBoundActor(outcome.ActorId, outcome.OperationId, outcome.CandidateId);
            var candidate = coreStore.GetCandidate(outcome.CandidateId);
            if (candidate.Status != ActionRequest.Waiting ||
                !string.Equals(candidate.RowVersion, outcome.CandidateRowVersion, StringComparison.Ordinal))
                throw new OperationError("STALE_EXPECTED_STATUS");
            return intent;
        }

        private Entity? FindReceipt(Guid correlationId)
        {
            var query = new QueryExpression(ReceiptTable)
            {
                ColumnSet = new ColumnSet("os_sr_oprc_cact", "os_sr_oprc_hash", "os_sr_oprc_cand"),
                TopCount = 2
            };
            query.Criteria.AddCondition("os_sr_oprc_corid", ConditionOperator.Equal, correlationId.ToString("D"));
            var rows = service.RetrieveMultiple(query).Entities;
            if (rows.Count > 1) throw new OperationError("RECEIPT_INTEGRITY_FAILURE");
            return rows.Count == 0 ? null : rows[0];
        }

        private void CreateReceipt(Guid correlationId, string action, string fingerprint,
            Guid candidateId, int previous, int current)
        {
            service.Create(new Entity(ReceiptTable)
            {
                ["os_sr_oprc_nm"] = correlationId.ToString("D"),
                ["os_sr_oprc_corid"] = correlationId.ToString("D"),
                ["os_sr_oprc_cact"] = action,
                ["os_sr_oprc_hash"] = fingerprint,
                ["os_sr_oprc_ver"] = "1",
                ["os_sr_oprc_cand"] = new EntityReference("os_sr_cand", candidateId),
                ["os_sr_oprc_prevstat"] = previous,
                ["os_sr_oprc_newstat"] = current
            });
        }

        private OptionSetValue State(BookingPersistenceState state)
        {
            if (!settings.StateValues.TryGetValue(state, out var value))
                throw new OperationError("BOOKING_SCHEMA_MAPPING_REQUIRED");
            return new OptionSetValue(value);
        }

        private int StateValue(Entity intent)
        {
            var state = intent.GetAttributeValue<OptionSetValue>("os_sr_intv_bkst");
            return state?.Value ?? throw new OperationError("BOOKING_INTENT_INTEGRITY_FAILURE");
        }

        private bool HasValidOutcomeBinding(Entity intent, Guid actorId, Guid? scopeId,
            string requestFingerprint, Guid requestReceiptCorrelationId)
        {
            var operationId = Guid.TryParseExact(
                intent.GetAttributeValue<string>("os_sr_intv_idem"), "D", out var parsedOperation)
                ? parsedOperation : Guid.Empty;
            var persistedActor = intent.GetAttributeValue<EntityReference>("ownerid")?.Id ?? Guid.Empty;
            var persistedScope = Guid.TryParseExact(intent.GetAttributeValue<string>("os_sr_intv_scop"),
                "D", out var parsedScope) ? parsedScope : (Guid?)null;
            var receipt = FindReceipt(requestReceiptCorrelationId);
            return operationId != Guid.Empty &&
                actorId != Guid.Empty &&
                actorId == persistedActor &&
                scopeId == persistedScope &&
                requestReceiptCorrelationId == operationId &&
                string.Equals(requestFingerprint,
                    intent.GetAttributeValue<string>("os_sr_intv_bkhsh"), StringComparison.Ordinal) &&
                receipt != null &&
                receipt.GetAttributeValue<string>("os_sr_oprc_cact") == "RequestRound1Booking" &&
                receipt.GetAttributeValue<string>("os_sr_oprc_hash") == requestFingerprint &&
                receipt.GetAttributeValue<EntityReference>("os_sr_oprc_cand")?.Id ==
                    intent.GetAttributeValue<EntityReference>("os_sr_intv_cand")?.Id;
        }

        private void RequireBoundActor(Guid actorId, Guid operationId, Guid candidateId)
        {
            if (actorId == context.InitiatingUserId) return;
            if (workerActorPolicy == null)
                throw new OperationError("UNTRUSTED_BOOKING_OUTCOME");
            workerActorPolicy.RequireWorkerActor(context, actorId, operationId, candidateId);
        }

        private static void ValidateRequest(BookingIntentRequest request)
        {
            if (request.OperationId == Guid.Empty || request.CandidateId == Guid.Empty ||
                string.IsNullOrEmpty(request.ExpectedCandidateRowVersion) ||
                request.ExpectedCandidateStatus != ActionRequest.Waiting ||
                (request.Mode != BookingMode.Online && request.Mode != BookingMode.Offline) ||
                request.StartUtc.Kind != DateTimeKind.Utc || request.EndUtc.Kind != DateTimeKind.Utc ||
                request.EndUtc <= request.StartUtc)
                throw new OperationError("INVALID_BOOKING_REQUEST");
        }

        private static void ValidateResolvedContext(BookingIntentRequest request, BookingContext resolved)
        {
            if (resolved == null) throw new OperationError("BOOKING_REFERENCE_BINDING_UNAVAILABLE");
            var candidateEmailIsValid = IsValidEmail(resolved.CandidateEmail);
            var taEmailIsValid = IsValidEmail(resolved.TaEmail);
            var roomEmailIsValid = !resolved.RoomId.HasValue || IsValidEmail(resolved.RoomEmail);
            var cvIsValid = Uri.TryCreate(resolved.CvUrl, UriKind.Absolute, out var cvUri) &&
                string.Equals(cvUri.Scheme, Uri.UriSchemeHttps, StringComparison.OrdinalIgnoreCase) &&
                string.IsNullOrEmpty(cvUri.UserInfo);
            if (resolved.CandidateId != request.CandidateId ||
                resolved.CareerId == Guid.Empty || !resolved.CareerActive ||
                resolved.TaId == Guid.Empty || !resolved.TaActive || !candidateEmailIsValid || !taEmailIsValid ||
                !cvIsValid ||
                (request.Mode == BookingMode.Offline &&
                    (!resolved.RoomId.HasValue || !resolved.RoomActive || !roomEmailIsValid)) ||
                (request.Mode == BookingMode.Online && resolved.RoomId.HasValue))
                throw new OperationError("BOOKING_REFERENCE_BINDING_UNAVAILABLE");
        }

        private static bool IsValidEmail(string value)
        {
            if (string.IsNullOrWhiteSpace(value)) return false;
            try
            {
                var address = new MailAddress(value);
                return string.Equals(address.Address, value, StringComparison.OrdinalIgnoreCase);
            }
            catch (FormatException)
            {
                return false;
            }
        }

        private static string Fingerprint(BookingIntentRequest request, Guid actor, BookingContext context)
        {
            var value = string.Join("|", request.OperationId.ToString("D"), request.CandidateId.ToString("D"),
                request.ExpectedCandidateRowVersion, request.ExpectedCandidateStatus.ToString(CultureInfo.InvariantCulture),
                request.Mode.ToString(), request.StartUtc.ToString("o", CultureInfo.InvariantCulture),
                request.EndUtc.ToString("o", CultureInfo.InvariantCulture), actor.ToString("D"),
                context.TaId.ToString("D"), context.RoomId?.ToString("D") ?? "",
                context.CareerId.ToString("D"), context.ScopeId?.ToString("D") ?? "");
            using (var sha = SHA256.Create())
                return BitConverter.ToString(sha.ComputeHash(Encoding.UTF8.GetBytes(value))).Replace("-", "");
        }

        private static string OutcomeFingerprint(BookingProviderOutcome outcome)
        {
            if (outcome.ReferenceVersions != null)
                return FencedOutcomeFingerprint(outcome.OperationId.ToString("D"), outcome.CandidateId.ToString("D"),
                    outcome.IntentId.ToString("D"), outcome.IntentRowVersion, outcome.ActorId.ToString("D"),
                    outcome.ScopeId?.ToString("D") ?? "", outcome.RequestFingerprint,
                    outcome.RequestReceiptCorrelationId.ToString("D"), outcome.EventId, outcome.CandidateRowVersion,
                    outcome.Mode.ToString(), outcome.ReferenceVersions.CvContract, outcome.ReferenceVersions.CvUrl,
                    outcome.ReferenceVersions.TaId.ToString("D"), outcome.ReferenceVersions.TaVersion,
                    outcome.ReferenceVersions.CareerId.ToString("D"), outcome.ReferenceVersions.CareerVersion,
                    outcome.ReferenceVersions.RoomId?.ToString("D"), outcome.ReferenceVersions.RoomVersion);
            var value = string.Join("|", outcome.OperationId.ToString("D"), outcome.CandidateId.ToString("D"),
                outcome.IntentId.ToString("D"), outcome.IntentRowVersion,
                outcome.ActorId.ToString("D"), outcome.ScopeId?.ToString("D") ?? "",
                outcome.RequestFingerprint, outcome.RequestReceiptCorrelationId.ToString("D"),
                outcome.EventId, outcome.CandidateRowVersion, outcome.Mode.ToString());
            using (var sha = SHA256.Create())
                return BitConverter.ToString(sha.ComputeHash(Encoding.UTF8.GetBytes(value))).Replace("-", "");
        }

        private static string NonConfirmedFingerprint(BookingNonConfirmedOutcome outcome)
        {
            if (outcome.ReferenceVersions != null)
                return FencedOutcomeFingerprint(outcome.OperationId.ToString("D"), outcome.IntentId.ToString("D"),
                    outcome.IntentRowVersion, outcome.CandidateId.ToString("D"), outcome.ActorId.ToString("D"),
                    outcome.ScopeId?.ToString("D") ?? "", outcome.RequestFingerprint,
                    outcome.RequestReceiptCorrelationId.ToString("D"), outcome.EventId, outcome.State.ToString(),
                    outcome.Code, outcome.Mode.ToString(), outcome.ReferenceVersions.CvContract,
                    outcome.ReferenceVersions.CvUrl, outcome.CandidateRowVersion,
                    outcome.ReferenceVersions.TaId.ToString("D"), outcome.ReferenceVersions.TaVersion,
                    outcome.ReferenceVersions.CareerId.ToString("D"), outcome.ReferenceVersions.CareerVersion,
                    outcome.ReferenceVersions.RoomId?.ToString("D"), outcome.ReferenceVersions.RoomVersion);
            var value = string.Join("|", outcome.OperationId.ToString("D"),
                outcome.IntentId.ToString("D"), outcome.IntentRowVersion,
                outcome.CandidateId.ToString("D"), outcome.ActorId.ToString("D"),
                outcome.ScopeId?.ToString("D") ?? "", outcome.RequestFingerprint,
                outcome.RequestReceiptCorrelationId.ToString("D"), outcome.EventId ?? "",
                outcome.State.ToString(), outcome.Code);
            using (var sha = SHA256.Create())
                return BitConverter.ToString(sha.ComputeHash(Encoding.UTF8.GetBytes(value))).Replace("-", "");
        }

        private static string FencedOutcomeFingerprint(params string?[] fields)
        {
            var value = string.Concat(fields.Select(field => field == null
                ? "-1:" : field.Length.ToString(CultureInfo.InvariantCulture) + ":" + field));
            using (var sha = SHA256.Create())
                return BitConverter.ToString(sha.ComputeHash(new UTF8Encoding(false, true).GetBytes(value)))
                    .Replace("-", "");
        }

        private static bool IsAsciiAlphaNumeric(char value) =>
            (value >= 'A' && value <= 'Z') || (value >= 'a' && value <= 'z') ||
            (value >= '0' && value <= '9');

        private static BookingContext ContextFromIntent(Entity intent) =>
            new BookingContext
            {
                CandidateId = intent.GetAttributeValue<EntityReference>("os_sr_intv_cand")?.Id ?? Guid.Empty,
                TaId = intent.GetAttributeValue<EntityReference>("os_sr_intv_ta")?.Id ?? Guid.Empty,
                RoomId = intent.GetAttributeValue<EntityReference>("os_sr_intv_loc")?.Id,
                RoomActive = intent.GetAttributeValue<EntityReference>("os_sr_intv_loc") != null,
                CareerId = Guid.TryParseExact(intent.GetAttributeValue<string>("os_sr_intv_careid"), "D", out var careerId)
                    ? careerId : Guid.Empty,
                ScopeId = Guid.TryParseExact(intent.GetAttributeValue<string>("os_sr_intv_scop"), "D", out var scopeId)
                    ? scopeId : (Guid?)null
            };

        private static BookingPersistenceResult Result(
            Entity intent, Guid operationId, bool replay, bool confirmed = false) =>
            new BookingPersistenceResult
            {
                OperationId = operationId,
                ScheduleId = intent.Id,
                CandidateId = intent.GetAttributeValue<EntityReference>("os_sr_intv_cand")?.Id ?? Guid.Empty,
                Replay = replay,
                CandidateTransitionCommitted = confirmed
            };
    }

    // Superseded as the production security boundary; retained for inactive historical registrations.
    public sealed class ProtectCandidateCore : IPlugin
    {
        private const int MaximumParentContexts = 8;
        internal static readonly string[] DiagnosticWriteCodes = { "CANDIDATE_CREATE", "CANDIDATE_UPDATE",
            "CALL_LOG_CREATE", "STATUS_HISTORY_CREATE", "RECEIPT_CREATE" };
        private static readonly string[] ProjectTables = { "os_sr_cand", "os_sr_call", "os_sr_csh", "os_sr_oprc" };
        private static readonly string[] ProjectRelationships = { "os_sr_pos_cand", "os_sr_csrc_cand", "os_sr_ta_cand",
            "os_sr_cand_call", "os_sr_cand_csh", "os_sr_usr_call_ctby", "os_sr_usr_csh_actr", "os_sr_cand_oprc" };

        public void Execute(IServiceProvider serviceProvider)
        {
            var context = (IPluginExecutionContext)serviceProvider.GetService(typeof(IPluginExecutionContext));
            var trace = (ITracingService)serviceProvider.GetService(typeof(ITracingService));
            if (context.MessageName == "Associate" || context.MessageName == "Disassociate")
            {
                var relationship = context.InputParameters.Contains("Relationship") ? context.InputParameters["Relationship"] as Relationship : null;
                var targetReference = context.InputParameters.Contains("Target") ? context.InputParameters["Target"] as EntityReference : null;
                var related = context.InputParameters.Contains("RelatedEntities") ? context.InputParameters["RelatedEntities"] as EntityReferenceCollection : null;
                if (relationship != null && ProjectRelationships.Contains(relationship.SchemaName, StringComparer.OrdinalIgnoreCase))
                    throw Rejection(trace, "ASSOCIATION_PROJECT_RELATIONSHIP");
                if (targetReference != null && ProjectTables.Contains(targetReference.LogicalName, StringComparer.OrdinalIgnoreCase))
                    throw Rejection(trace, "ASSOCIATION_PROJECT_TABLE");
                if (related != null && related.Any(reference => ProjectTables.Contains(reference.LogicalName, StringComparer.OrdinalIgnoreCase)))
                    throw Rejection(trace, "ASSOCIATION_CONTAINS_PROJECT_TABLE");
                return;
            }
            var operation = RegisteredWriteCode(context.MessageName, context.PrimaryEntityName);
            if (operation == null)
                throw Rejection(trace, "UNSUPPORTED_PROTECTED_WRITE");
            if (context.Stage != 10 || context.Mode != 0 || !context.IsInTransaction ||
                context.Depth <= 1 || context.ParentContext == null)
                throw Rejection(trace, operation + ":PARENT_CONTEXT");
            if (context.UserId != context.InitiatingUserId)
                throw Rejection(trace, operation + ":CALLER_CONTEXT");
            if (!HasTrustedAncestor(context, operation, trace, out var searched, out var failure))
            {
                trace.Trace("CC_GUARD_TRUSTED_PARENT_NOT_FOUND:ANCESTOR_HOPS:{0}", searched);
                throw Rejection(trace, operation + ":TRUSTED_PARENT:" + failure);
            }
            trace.Trace("CC_GUARD_TRUSTED_PARENT_FOUND:ANCESTOR_HOPS:{0}", searched);
            trace.Trace("CC_GUARD_ALLOWED:{0}", operation);
        }

        private static string? RegisteredWriteCode(string messageName, string entityName)
        {
            if (messageName == "Create" && entityName == "os_sr_cand") return "CANDIDATE_CREATE";
            if (messageName == "Update" && entityName == "os_sr_cand") return "CANDIDATE_UPDATE";
            if (messageName == "Create" && entityName == "os_sr_call") return "CALL_LOG_CREATE";
            if (messageName == "Create" && entityName == "os_sr_csh") return "STATUS_HISTORY_CREATE";
            if (messageName == "Create" && entityName == "os_sr_oprc") return "RECEIPT_CREATE";
            if (messageName == "Update" && entityName == "os_sr_oprc") return "RECEIPT_UPDATE";
            return null;
        }

        private static bool HasTrustedAncestor(
            IPluginExecutionContext context, string operation, ITracingService trace,
            out int searched, out string failure)
        {
            var ancestor = context.ParentContext;
            searched = 0;
            failure = "PARENT_CONTEXT";
            while (ancestor != null && searched < MaximumParentContexts)
            {
                searched++;
                var predicate = TrustedParentFailure(ancestor, context, operation);
                trace.Trace("CC_GUARD_ANCESTOR:HOP:{0}:PREDICATE:{1}", searched, predicate ?? "TRUSTED");
                if (predicate == null) return true;
                if (searched == 1) failure = predicate;
                ancestor = ancestor.ParentContext;
            }
            if (ancestor != null) failure = "ANCESTOR_BOUND_EXCEEDED";
            return false;
        }

        private static string? TrustedParentFailure(
            IPluginExecutionContext ancestor, IPluginExecutionContext context, string operation)
        {
            if (ancestor.MessageName != "os_sr_cact") return "API_MESSAGE_MISMATCH";
            if (ancestor.Stage != 30) return "STAGE_MISMATCH";
            if (ancestor.Mode != 0) return "MODE_MISMATCH";
            if (!ancestor.IsInTransaction) return "TRANSACTION_MISMATCH";
            if (!(ancestor.Depth > 0 && ancestor.Depth < context.Depth)) return "DEPTH_MISMATCH";
            if (ancestor.UserId != context.UserId) return "USER_CONTEXT_MISMATCH";
            if (ancestor.InitiatingUserId != context.InitiatingUserId) return "INITIATING_USER_MISMATCH";
            if (!ancestor.InputParameters.TryGetValue("ActionType", out var action) || action == null)
                return "ACTIONTYPE_MISSING";
            if (!IsActionForOperation(ancestor, operation)) return "ACTIONTYPE_MISMATCH";
            return null;
        }

        private static bool IsActionForOperation(IPluginExecutionContext context, string operation)
        {
            if (!context.InputParameters.TryGetValue("ActionType", out var value) ||
                !(value is string action) || !ActionRequest.IsSupportedAction(action))
                return false;
            if (operation == "CANDIDATE_CREATE") return action == "CreateCandidate";
            if (operation == "CALL_LOG_CREATE") return action == "RecordCall";
            if (operation == "CANDIDATE_UPDATE")
                return action == "UpdateCandidate" || action == "RecordCall" || action == "ProceedToScheduling";
            if (operation == "STATUS_HISTORY_CREATE")
                return action == "RecordCall" || action == "ProceedToScheduling";
            return operation == "RECEIPT_CREATE" &&
                (action == "CreateCandidate" || action == "UpdateCandidate" ||
                 action == "RecordCall" || action == "ProceedToScheduling");
        }

        private static InvalidPluginExecutionException Rejection(ITracingService trace, string category)
        {
            var diagnostic = "DIRECT_WRITE_GUARD_REJECTED:" + category;
            trace.Trace("CC_GUARD_REJECTED:{0}", category);
            return new InvalidPluginExecutionException(diagnostic);
        }

    }
}
