using System.Reflection;
using BsoRs.BookingRuntime;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Query;
using os_sr_avqg;
using os_sr_avqg.BookingRuntime;
using os_sr_cact;
using os_sr_cact.BookingRuntime;

internal static class CombinedMain
{
    private static void Main() => Program.CombinedBoundaryTests();
}

internal static partial class Program
{
    private static readonly Guid Organization = Guid.Parse("10000000-0000-0000-0000-000000000010");
    private static readonly Guid Role = Guid.Parse("10000000-0000-0000-0000-000000000011");

    internal static void CombinedBoundaryTests()
    {
        CombinedSubmit("Online", 2);
        CombinedSubmit("Onsite", 3);
        RollbackAndRetry();
        DisabledReservationRollsBack();
        MissingWorkMetadataRollsBack();
        MissingBoundaryGuaranteesRollBack();
        ReplayRejectsMissingEvidence();
        InvalidContextAndAccessAreRejected();
        ChangedScopeRejectsIssuedGrant();
        DisabledWorkerDoesNotDispatch();
        Console.WriteLine($"PASS: {assertions} combined source transaction assertions; worker/provider E2E unavailable");
    }

    private static void CombinedSubmit(string mode, int claimCount)
    {
        var host = new CombinedHost();
        var capability = host.Capability();
        Check(capability.Enabled && host.Fixture.Service.Count("os_sr_bkgr") == 1,
            mode + " capability grant is persisted");
        var input = SubmitInput(capability, mode);
        var result = host.Submit(input);
        Check(result.State == "Pending" && !result.CandidateTransitionCommitted &&
            host.Grant().GetAttributeValue<string>("os_sr_bkgr_opid") == ((Guid)input["OperationId"]).ToString("D") &&
            host.Fixture.Service.Count("os_sr_intv") == 1 &&
            host.Fixture.Service.Count("os_sr_oprc") == 1 &&
            host.Fixture.Service.Count("os_sr_bkrs") == claimCount &&
            host.Fixture.Service.Count("os_sr_bkw") == 1 &&
            host.Fixture.CandidateState().Status == ActionRequest.Waiting,
            mode + " grant consumption, intent, receipt, reservations and work commit together");
        var work = host.Fixture.Service.GetByValue("os_sr_bkw", "os_sr_bkw_corid",
            ((Guid)input["OperationId"]).ToString("D"));
        var intent = host.Fixture.Service.GetByValue("os_sr_intv", "os_sr_intv_idem",
            ((Guid)input["OperationId"]).ToString("D"));
        var originalQuery = work.GetAttributeValue<string>("os_sr_bkw_qcorid");
        var originalReference = work.GetAttributeValue<string>("os_sr_bkw_rfhsh");
        Check(work.GetAttributeValue<EntityReference>("os_sr_bkw_cand")?.Id == Candidate &&
            work.GetAttributeValue<EntityReference>("os_sr_bkw_usr")?.Id == Actor &&
            work.GetAttributeValue<string>("os_sr_bkw_scop") == BookingScope.ToString("D") &&
            work.GetAttributeValue<string>("os_sr_bkw_rccorid") == ((Guid)input["OperationId"]).ToString("D") &&
            work.GetAttributeValue<string>("os_sr_bkw_inrv") == intent.RowVersion &&
            work.GetAttributeValue<string>("os_sr_bkw_rchsh") == intent.GetAttributeValue<string>("os_sr_intv_bkhsh") &&
            Guid.TryParse(originalQuery, out var queryId) && queryId != Guid.Empty &&
            originalReference?.Length == 64,
            mode + " work binds persisted intent and a future query correlation");
        result = host.Submit(input);
        var replay = host.Fixture.Service.GetByValue("os_sr_bkw", "os_sr_bkw_corid",
            ((Guid)input["OperationId"]).ToString("D"));
        Check(result.State == "Pending" && host.Fixture.Service.Count("os_sr_bkw") == 1 &&
            host.Fixture.Service.Count("os_sr_intv") == 1 &&
            host.Fixture.Service.Count("os_sr_oprc") == 1 &&
            host.Fixture.Service.Count("os_sr_bkrs") == claimCount &&
            replay.GetAttributeValue<string>("os_sr_bkw_qcorid") == originalQuery &&
            replay.GetAttributeValue<string>("os_sr_bkw_rfhsh") == originalReference,
            mode + " exact replay verifies persisted claims and work without new writes");
        var changed = new ParameterCollection();
        foreach (var pair in input) changed[pair.Key] = pair.Value;
        changed["SelectedStartUtc"] = ((DateTime)changed["SelectedStartUtc"]).AddMinutes(15);
        changed["SelectedEndUtc"] = ((DateTime)changed["SelectedEndUtc"]).AddMinutes(15);
        try
        {
            host.Submit(changed);
            throw new Exception("FAIL: changed request replay accepted");
        }
        catch (CandidateBookingContractException error)
        {
            Check(error.Message == "BOOKING_IDEMPOTENCY_CONFLICT" &&
                host.Fixture.Service.Count("os_sr_bkw") == 1 &&
                host.Fixture.Service.Count("os_sr_bkrs") == claimCount,
                mode + " changed request is rejected without new work or claims");
        }
    }

    private static void RollbackAndRetry()
    {
        var host = new CombinedHost();
        var capability = host.Capability();
        var input = SubmitInput(capability, "Onsite");
        host.Service.FailCreateTable = "os_sr_bkw";
        try
        {
            host.Submit(input);
            throw new Exception("FAIL: work creation fault was accepted");
        }
        catch (InvalidOperationException error) when (error.Message == "SYNTHETIC_CREATE_FAULT")
        {
            Check(host.WorkCreateAttempts == 1, "synthetic SDK fault occurs at real work-row creation");
        }
        Check(host.Fixture.Service.Count("os_sr_bkgr") == 1 &&
            string.IsNullOrEmpty(host.Grant().GetAttributeValue<string>("os_sr_bkgr_opid")) &&
            host.Fixture.Service.Count("os_sr_intv") == 0 &&
            host.Fixture.Service.Count("os_sr_oprc") == 0 &&
            host.Fixture.Service.Count("os_sr_bkrs") == 0 &&
            host.Fixture.Service.Count("os_sr_bkw") == 0 &&
            !host.Fixture.Service.GetByValue("os_sr_bklk", "os_sr_bklk_key", $"TA-{Ta:D}")
                .Contains("os_sr_bklk_tok") &&
            host.Fixture.CandidateState().Status == ActionRequest.Waiting,
            "work-row fault rolls back grant consumption, intent, receipt, locks and claims");
        host.Service.FailCreateTable = null;
        var result = host.Submit(input);
        Check(result.State == "Pending" && host.Fixture.Service.Count("os_sr_bkw") == 1 &&
            host.Fixture.Service.Count("os_sr_bkrs") == 3,
            "same grant and operation succeed after synthetic rollback");
    }

    private static void DisabledReservationRollsBack()
    {
        var host = new CombinedHost(reservationEnabled: false);
        var input = SubmitInput(host.Capability(), "Onsite");
        for (var attempt = 0; attempt < 2; attempt++)
        {
            try
            {
                host.Submit(input);
                throw new Exception("FAIL: disabled reservation accepted");
            }
            catch (ReservationStoreException error)
            {
                Check(error.Code == "RESERVATION_STORE_DISABLED", "disabled reservation rejects submit");
            }
            Check(string.IsNullOrEmpty(host.Grant().GetAttributeValue<string>("os_sr_bkgr_opid")) &&
                host.Fixture.Service.Count("os_sr_intv") == 0 &&
                host.Fixture.Service.Count("os_sr_oprc") == 0 &&
                host.Fixture.Service.Count("os_sr_bkrs") == 0 &&
                host.Fixture.Service.Count("os_sr_bkw") == 0 &&
                host.Fixture.CandidateState().Status == ActionRequest.Waiting,
                "disabled reservation rolls back grant and all business rows");
        }
    }

    private static void MissingWorkMetadataRollsBack()
    {
        var host = new CombinedHost();
        var input = SubmitInput(host.Capability(), "Onsite");
        host.Service.WorkKeyActive = false;
        try
        {
            host.Submit(input);
            throw new Exception("FAIL: inactive work key accepted");
        }
        catch (InvalidOperationException error) when (error.Message == "WORK_KEY_UNAVAILABLE")
        {
            Check(string.IsNullOrEmpty(host.Grant().GetAttributeValue<string>("os_sr_bkgr_opid")) &&
                host.Fixture.Service.Count("os_sr_intv") == 0 &&
                host.Fixture.Service.Count("os_sr_oprc") == 0 &&
                host.Fixture.Service.Count("os_sr_bkrs") == 0 &&
                host.Fixture.Service.Count("os_sr_bkw") == 0,
                "inactive key rejects work and rolls back earlier writes");
        }
        host.Service.WorkKeyActive = true;
        Check(host.Submit(input).State == "Pending", "same grant works after synthetic metadata is restored");
    }

    private static void MissingBoundaryGuaranteesRollBack()
    {
        foreach (var providerDisabled in new[] { false, true })
        {
            var host = new CombinedHost();
            var input = SubmitInput(host.Capability(), "Onsite");
            host.Policy.SharedBoundaryAvailable = !providerDisabled;
            host.Policy.ProviderDisabled = providerDisabled;
            try
            {
                host.Submit(input);
                throw new Exception("FAIL: missing boundary guarantee accepted");
            }
            catch (OperationError error) when (error.Message == "SHARED_SCHEDULING_BOUNDARY_UNAVAILABLE")
            {
                Check(string.IsNullOrEmpty(host.Grant().GetAttributeValue<string>("os_sr_bkgr_opid")) &&
                    host.Fixture.Service.Count("os_sr_intv") == 0 &&
                    host.Fixture.Service.Count("os_sr_oprc") == 0 &&
                    host.Fixture.Service.Count("os_sr_bkrs") == 0 &&
                    host.Fixture.Service.Count("os_sr_bkw") == 0,
                    "missing shared boundary or disabled-provider guarantee rolls back");
            }
        }
    }

    private static void ChangedScopeRejectsIssuedGrant()
    {
        var host = new CombinedHost();
        var input = SubmitInput(host.Capability(), "Onsite");
        host.Fixture.Resolver.ScopeId = Guid.NewGuid();
        host.ApiSettings.ScopeResolver = new DataverseBookingScopeLoader(Organization, Actor,
            Candidate, host.Fixture.Resolver.ScopeId.Value);
        input["ScopeId"] = BookingScope; // A client cannot restore the old binding.
        try
        {
            host.Submit(input);
            throw new Exception("FAIL: grant reused after scope change");
        }
        catch (CandidateBookingContractException error)
        {
            Check(error.Message == "BOOKING_CAPABILITY_EXPIRED_OR_CONSUMED" &&
                string.IsNullOrEmpty(host.Grant().GetAttributeValue<string>("os_sr_bkgr_opid")) &&
                host.Fixture.Service.Count("os_sr_intv") == 0 && host.WorkCreateAttempts == 0,
                "scope drift invalidates the grant before intent or work creation");
        }
    }

    private static void InvalidContextAndAccessAreRejected()
    {
        var host = new CombinedHost();
        var input = SubmitInput(host.Capability(), "Onsite");
        try
        {
            host.InvalidContextSubmit(input);
            throw new Exception("FAIL: nontransactional API context accepted");
        }
        catch (CandidateBookingContractException error)
        {
            Check(error.Message == "BOOKING_API_CONTEXT_INVALID" &&
                string.IsNullOrEmpty(host.Grant().GetAttributeValue<string>("os_sr_bkgr_opid")) &&
                host.Fixture.Service.Count("os_sr_intv") == 0,
                "invalid context rejected before mutation");
        }
        host.Service.CandidateWriteAccess = false;
        try
        {
            host.Submit(input);
            throw new Exception("FAIL: missing Candidate write access accepted");
        }
        catch (CandidateBookingContractException error)
        {
            Check(error.Message == "BOOKING_AUTHORIZATION_REQUIRED" &&
                string.IsNullOrEmpty(host.Grant().GetAttributeValue<string>("os_sr_bkgr_opid")) &&
                host.Fixture.Service.Count("os_sr_intv") == 0,
                "missing caller write access rejects before mutation");
        }
    }

    private static void ReplayRejectsMissingEvidence()
    {
        var noWork = new CombinedHost();
        var input = SubmitInput(noWork.Capability(), "Onsite");
        noWork.Submit(input);
        var row = noWork.Fixture.Service.GetByValue("os_sr_bkw", "os_sr_bkw_corid",
            ((Guid)input["OperationId"]).ToString("D"));
        noWork.Fixture.Service.Delete("os_sr_bkw", row.Id);
        try
        {
            noWork.Submit(input);
            throw new Exception("FAIL: missing work accepted on replay");
        }
        catch (OperationError error) when (error.Message == "BOOKING_WORK_BINDING_CONFLICT")
        {
            Check(noWork.Fixture.Service.Count("os_sr_bkw") == 0 &&
                noWork.Fixture.Service.Count("os_sr_intv") == 1 &&
                noWork.Fixture.Service.Count("os_sr_bkrs") == 3,
                "replay rejects missing work rather than recreating it");
        }

        var noClaim = new CombinedHost();
        input = SubmitInput(noClaim.Capability(), "Onsite");
        noClaim.Submit(input);
        var claims = noClaim.Fixture.Service.RetrieveMultiple(
            new QueryExpression("os_sr_bkrs") { ColumnSet = new ColumnSet(true) }).Entities;
        noClaim.Fixture.Service.Delete("os_sr_bkrs", claims[0].Id);
        try
        {
            noClaim.Submit(input);
            throw new Exception("FAIL: incomplete reservations accepted on replay");
        }
        catch (ReservationStoreException error) when (error.Code == "RESERVATION_REPLAY_CONFLICT")
        {
            Check(noClaim.Fixture.Service.Count("os_sr_bkrs") == 2 &&
                noClaim.Fixture.Service.Count("os_sr_bkw") == 1,
                "replay rejects incomplete reservations without replacing them");
        }
    }

    private static void DisabledWorkerDoesNotDispatch()
    {
        var fixture = new Fixture(integrationWriter: BookingWriter);
        var context = CombinedContext.Create(new ParameterCollection());
        var dispatch = new NoDispatch();
        var worker = new Worker(new WorkItemDataverseStore(fixture.Service, context,
            new SyntheticPolicy(fixture), new WorkItemStoreSettings()),
            new AllowWorker(), dispatch, new NoEvidence(), () => DateTime.UtcNow, TimeSpan.FromMinutes(1));
        Check(worker.Run(Guid.NewGuid(), Guid.NewGuid()) == WorkerResult.ReconciliationRequired &&
            dispatch.Calls == 0 && fixture.Service.Count("os_sr_bkw") == 0,
            "disabled work store prevents worker dispatch");
    }

    private static ParameterCollection SubmitInput(CandidateBookingCapabilityV1 capability, string mode)
    {
        var start = DateTime.UtcNow.Date.AddDays(10).AddHours(2);
        return new ParameterCollection
        {
            ["Method"] = "submit", ["CandidateId"] = Candidate, ["OperationId"] = Guid.NewGuid(),
            ["ExpectedCandidateRowVersion"] = capability.ExpectedCandidateRowVersion,
            ["CapabilityToken"] = capability.CapabilityToken, ["Mode"] = mode,
            ["SelectedStartUtc"] = start, ["SelectedEndUtc"] = start.AddMinutes(30)
        };
    }

    private sealed class CombinedHost
    {
        internal readonly Fixture Fixture = new(integrationWriter: BookingWriter);
        internal readonly SyntheticSdkBoundary Service;
        internal readonly SyntheticPolicy Policy;
        private readonly BookingApiDispatcher api;
        internal readonly BookingApiSettings ApiSettings;
        private readonly ServiceFactory factory;
        internal int WorkCreateAttempts;

        internal CombinedHost(bool reservationEnabled = true)
        {
            Fixture.Resolver.ScopeId = BookingScope;
            foreach (var key in new[] { $"CAND-{Candidate:D}-R01", $"TA-{Ta:D}", $"ROOM-{Room:D}" })
                Fixture.Service.Create(new Entity("os_sr_bklk") { ["os_sr_bklk_key"] = key });
            Service = new SyntheticSdkBoundary(Fixture.Service)
                { ActorId = Actor, RoleId = Role, CandidateId = Candidate };
            factory = new ServiceFactory(Service);
            var settings = ReservationSettings();
            settings.Enabled = reservationEnabled;
            var workSettings = new WorkItemStoreSettings
            {
                Enabled = true, AuthorizedWriterId = BookingWriter,
                StateValues = Enum.GetValues<WorkState>().ToDictionary(state => state, state => (int)state + 100)
            };
            var boundary = Policy = new SyntheticPolicy(Fixture);
            Service.Dispatch = request =>
            {
                if (request.RequestName != BookingSdkDispatcher.MessageName) return null;
                if (!Fixture.Service.TransactionActive) throw new InvalidOperationException("SYNTHETIC_TRANSACTION_REQUIRED");
                var context = CombinedContext.Create(request.Parameters, BookingSdkDispatcher.MessageName, 2);
                var shared = new SharedSchedulingBoundary(Organization, BookingWriter,
                    pathsEnrolled: Policy.SharedBoundaryAvailable, backfillComplete: true,
                    keysActive: true, isolationVerified: true, providerDisabled: Policy.ProviderDisabled);
                var commands = new BookingCommandDispatcher(Service, Service, context, Fixture.Store,
                    boundary, new DataverseBookingReservationComposition(settings, shared),
                    new DataverseBookingWorkItemComposition(settings, workSettings, boundary, shared), BookingWriter);
                new BookingSdkDispatcher(commands).Execute(context);
                var response = new OrganizationResponse();
                foreach (var pair in context.OutputParameters) response.Results[pair.Key] = pair.Value;
                return response;
            };
            Service.OnCreate = entity => { if (entity.LogicalName == "os_sr_bkw") WorkCreateAttempts++; };
            ApiSettings = new BookingApiSettings
            {
                Enabled = true, SchemaApproved = true, IdentityBound = true, UniqueGrantKeyConfigured = true,
                OrganizationId = Organization, ActorId = Actor, WriterId = BookingWriter, RoleId = Role,
                ScopeResolver = new DataverseBookingScopeLoader(Organization, Actor, Candidate, BookingScope),
                WaitingStatus = ActionRequest.Waiting,
                ScheduledStatus = ActionRequest.Scheduled, OnlineModeValue = 1, OnsiteModeValue = 2,
                ActiveScheduleStatus = ActionRequest.ScheduleActive,
                AllowedModes = new[] { InterviewMode.Online, InterviewMode.Onsite },
                AllowedDurations = new[] { 30, 60 },
                StateValues = Enum.GetValues<BookingPersistenceState>()
                    .ToDictionary(state => state.ToString(), StateValue)
            };
            api = new BookingApiDispatcher(new DataverseBookingApiComposition(ApiSettings), BookingWriter);
        }

        internal CandidateBookingCapabilityV1 Capability()
        {
            object? result = null;
            Fixture.Service.Transaction(() => result = api.Execute(CombinedContext.Create(
                new ParameterCollection { ["Method"] = "getCapability", ["CandidateId"] = Candidate }), factory));
            return (CandidateBookingCapabilityV1)result!;
        }

        internal CandidateBookingResultV1 Submit(ParameterCollection input)
        {
            object? result = null;
            Fixture.Service.Transaction(() => result = api.Execute(CombinedContext.Create(input), factory));
            return (CandidateBookingResultV1)result!;
        }

        internal Entity Grant()
        {
            var query = new QueryExpression("os_sr_bkgr") { ColumnSet = new ColumnSet(true) };
            return Fixture.Service.RetrieveMultiple(query).Entities.Single();
        }

        internal void InvalidContextSubmit(ParameterCollection input) =>
            api.Execute(CombinedContext.Create(input, transaction: false), factory);
    }

    private static ReservationStoreSettings ReservationSettings() => new()
    {
        Enabled = true, SchemaApproved = true, LockSchemaApproved = true,
        AuthorizedWriterId = BookingWriter, OnlineModeValue = 1, OfflineModeValue = 2,
        Round1OptionValue = ActionRequest.Round1, ProposedScheduleStatusValue = ActionRequest.ScheduleProposed,
        ActiveScheduleStatusValue = ActionRequest.ScheduleActive,
        CancelledScheduleStatusValue = ActionRequest.ScheduleCancelled, WithdrawnScheduleStatusValue = 100000003,
        RequestedStateValue = StateValue(BookingPersistenceState.Requested),
        ProviderAttemptStartedStateValue = StateValue(BookingPersistenceState.ProviderAttemptStarted),
        ExternalCreatedStateValue = StateValue(BookingPersistenceState.ExternalCreated),
        ConfirmedStateValue = StateValue(BookingPersistenceState.Confirmed),
        FailedStateValue = StateValue(BookingPersistenceState.Failed),
        IndeterminateStateValue = StateValue(BookingPersistenceState.Indeterminate),
        ReconciliationRequiredStateValue = StateValue(BookingPersistenceState.ReconciliationRequired),
        MaximumIntervalMinutes = 120
    };

    // Test-only identity/transaction boundary. It models no concurrent manual path;
    // it does not establish a trusted deployment policy or authorize activation.
    private sealed class SyntheticPolicy : IBookingDispatchAuthorization,
        IBookingReservationBoundaryPolicy, IWorkItemServerPolicy
    {
        private readonly Fixture fixture;
        internal bool SharedBoundaryAvailable = true;
        internal bool ProviderDisabled = true;
        internal SyntheticPolicy(Fixture fixture) => this.fixture = fixture;
        public void RequireCandidateAccess(IOrganizationService service, IPluginExecutionContext context, Guid candidateId)
        {
            if (context.InitiatingUserId != Actor || candidateId != Candidate)
                throw new InvalidOperationException("SYNTHETIC_ACCESS_DENIED");
        }
        public void RequireTrustedProviderOutcome(IPluginExecutionContext context) =>
            throw new InvalidOperationException("SYNTHETIC_OUTCOME_UNAVAILABLE");
        public void RequireSharedBoundary(IPluginExecutionContext context)
        {
            RequireReady(context);
            if (!SharedBoundaryAvailable) throw new InvalidOperationException("SYNTHETIC_BOUNDARY_UNAVAILABLE");
        }
        public void RequireProviderDispatchDisabled(IPluginExecutionContext context)
        {
            RequireReady(context);
            if (!ProviderDisabled) throw new InvalidOperationException("SYNTHETIC_BOUNDARY_UNAVAILABLE");
        }
        public void RequireReady(IPluginExecutionContext context)
        {
            if (!fixture.Service.TransactionActive || !context.IsInTransaction ||
                context.UserId != BookingWriter || context.InitiatingUserId != Actor)
                throw new InvalidOperationException("SYNTHETIC_CONTEXT_INVALID");
        }
        public void RequireAuthorized(IPluginExecutionContext context, WorkItemMutation mutation, WorkItem item)
        {
            RequireReady(context);
            if (item.ActorId != Actor || item.CandidateId != Candidate || item.ScopeId != BookingScope)
                throw new InvalidOperationException("SYNTHETIC_ACCESS_DENIED");
        }
        public void RequireAtomicIntentAndReceipt(IPluginExecutionContext context, WorkItem item)
        {
            RequireReady(context);
            fixture.Service.GetByValue("os_sr_intv", "os_sr_intv_idem", item.OperationId.ToString("D"));
            fixture.Service.GetByValue("os_sr_oprc", "os_sr_oprc_corid", item.OperationId.ToString("D"));
        }
        public void RequireDispatchQuiescence(IPluginExecutionContext context, WorkItem item) =>
            throw new InvalidOperationException("SYNTHETIC_OUTCOME_UNAVAILABLE");
    }

    private sealed class ServiceFactory : IOrganizationServiceFactory
    {
        private readonly IOrganizationService service;
        internal ServiceFactory(IOrganizationService service) => this.service = service;
        public IOrganizationService CreateOrganizationService(Guid? userId) =>
            userId == Actor || userId == BookingWriter ? service :
            throw new InvalidOperationException("SYNTHETIC_IDENTITY_DENIED");
    }

    private class CombinedContext : DispatchProxy
    {
        private ParameterCollection inputs = null!;
        private readonly ParameterCollection outputs = new();
        private readonly ParameterCollection shared = new();
        internal IPluginExecutionContext? Parent { get; set; }
        internal Guid EffectiveUser { get; set; } = BookingWriter;
        private string message = null!;
        private int depth;
        private bool transaction;
        private Guid initiating = Actor;
        internal static IPluginExecutionContext Create(ParameterCollection inputs,
            string message = BookingApiDispatcher.MessageName, int depth = 1, bool transaction = true,
            Guid? initiatingUser = null)
        {
            var context = Create<IPluginExecutionContext, CombinedContext>();
            var proxy = (CombinedContext)(object)context;
            proxy.inputs = inputs;
            proxy.message = message;
            proxy.depth = depth;
            proxy.transaction = transaction;
            proxy.initiating = initiatingUser ?? Actor;
            return context;
        }
        protected override object? Invoke(MethodInfo? method, object?[]? args) => method?.Name switch
        {
            "get_MessageName" => message,
            "get_InputParameters" => inputs,
            "get_OutputParameters" => outputs,
            "get_SharedVariables" => shared,
            "get_ParentContext" => Parent,
            "get_UserId" => EffectiveUser,
            "get_InitiatingUserId" => initiating,
            "get_OrganizationId" => Organization,
            "get_Stage" => 30,
            "get_Mode" => 0,
            "get_Depth" => depth,
            "get_IsInTransaction" => transaction,
            _ => method?.ReturnType.IsValueType == true ? Activator.CreateInstance(method.ReturnType) : null
        };
    }

    private sealed class AllowWorker : IRuntimeAuthority
    {
        public bool MayRun(Guid workerId) => true;
        public bool MayRecover(Guid operatorId, WorkItem item) => false;
    }
    private sealed class NoDispatch : IBookingDispatch
    {
        internal int Calls;
        public void Dispatch(WorkItem item) => Calls++;
    }
    private sealed class NoEvidence : IServerOutcomeVerifier
    {
        public OutcomeEvidence ReadVerified(WorkItem item) => throw new InvalidOperationException();
        public bool IsDispatchQuiescent(WorkItem item) => false;
    }
}
