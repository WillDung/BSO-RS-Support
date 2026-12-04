using System.Reflection;
using BsoRs.BookingRuntime;
using Microsoft.Xrm.Sdk;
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
    internal static void CombinedBoundaryTests()
    {
        var fixture = new Fixture(integrationWriter: BookingWriter);
        fixture.Resolver.ScopeId = BookingScope;
        var commands = new PersistedBookingCommands(fixture);
        var writer = new MissingReservationIntentWriter(fixture);
        var composition = new CombinedComposition(fixture, commands, writer);
        var dispatcher = new BookingApiDispatcher(composition, BookingWriter);
        var factory = new ServiceFactory(fixture.Service);
        var capability = (CandidateBookingCapabilityV1)dispatcher.Execute(
            CombinedContext.Create("getCapability"), factory);
        Check(capability.Enabled && fixture.Service.Count("os_sr_bkgr") == 1,
            "dispatcher issues a persisted scoped capability");

        var operation = Guid.NewGuid();
        var input = new ParameterCollection
        {
            ["Method"] = "submit",
            ["CandidateId"] = Candidate,
            ["OperationId"] = operation,
            ["ExpectedCandidateRowVersion"] = capability.ExpectedCandidateRowVersion,
            ["CapabilityToken"] = capability.CapabilityToken,
            ["Mode"] = "Onsite",
            ["SelectedStartUtc"] = DateTime.UtcNow.Date.AddDays(10).AddHours(2),
            ["SelectedEndUtc"] = DateTime.UtcNow.Date.AddDays(10).AddHours(2).AddMinutes(30)
        };
        for (var attempt = 0; attempt < 2; attempt++)
        {
            try
            {
                fixture.Service.Transaction(() => dispatcher.Execute(
                    CombinedContext.Create(input), factory));
                throw new Exception("FAIL: missing reservation accepted");
            }
            catch (ReservationStoreException error)
            {
                Check(error.Code == "RESERVATION_STORE_DISABLED", "reservation is fail-closed");
            }
            Check(fixture.Service.Count("os_sr_intv") == 0 &&
                fixture.Service.Count("os_sr_oprc") == 0 &&
                fixture.Service.Count("os_sr_bkrs") == 0 &&
                fixture.CandidateState().Status == ActionRequest.Waiting,
                "reservation rejection rolls back intent, receipt and candidate changes");
        }
        Check(writer.Attempts == 2, "rolled-back grant permits the same request to reach the real reservation again");

        try
        {
            dispatcher.Execute(CombinedContext.Create(input, transaction: false), factory);
            throw new Exception("FAIL: invalid transaction accepted");
        }
        catch (CandidateBookingContractException error)
        {
            Check(error.Message == "BOOKING_API_CONTEXT_INVALID" && writer.Attempts == 2,
                "dispatcher rejects invalid context before mutation");
        }

        var dispatch = new NoDispatch();
        var worker = new Worker(new WorkItemDataverseStore(fixture.Service,
            CombinedContext.Create(input), new DenyWorkPolicy(), new WorkItemStoreSettings()),
            new AllowWorker(), dispatch, new NoEvidence(), () => DateTime.UtcNow,
            TimeSpan.FromMinutes(1));
        Check(worker.Run(Guid.NewGuid(), operation) == WorkerResult.ReconciliationRequired &&
            dispatch.Calls == 0 && fixture.Service.Count("os_sr_bkw") == 0,
            "unconfigured real work store blocks dispatch");

        PositiveReservationBoundary();
        Console.WriteLine($"PASS: {assertions} combined boundary assertions; full runtime E2E unavailable");
    }

    private static void PositiveReservationBoundary()
    {
        var fixture = new Fixture(integrationWriter: BookingWriter);
        fixture.Resolver.ScopeId = BookingScope;
        foreach (var key in new[] { $"CAND-{Candidate:D}-R01", $"TA-{Ta:D}", $"ROOM-{Room:D}" })
            fixture.Service.Create(new Entity("os_sr_bklk") { ["os_sr_bklk_key"] = key });
        var reservation = new EnabledReservation();
        var work = new SyntheticWorkHook();
        var context = CombinedContext.Create(new ParameterCollection());
        var commandDispatcher = new BookingCommandDispatcher(fixture.Service, fixture.Service,
            context, fixture.Store, new SyntheticAuthorization(), reservation, work, BookingWriter);
        var request = new BookingIntentRequest
        {
            OperationId = Guid.NewGuid(), CandidateId = Candidate,
            ExpectedCandidateRowVersion = fixture.CandidateState().RowVersion,
            ExpectedCandidateStatus = ActionRequest.Waiting, Mode = BookingMode.Offline,
            StartUtc = DateTime.UtcNow.Date.AddDays(10).AddHours(2),
            EndUtc = DateTime.UtcNow.Date.AddDays(10).AddHours(2).AddMinutes(30)
        };
        BookingPersistenceResult result = null!;
        fixture.Service.Transaction(() => result = commandDispatcher.BeginOrRead(request));
        Check(!result.Replay && fixture.Service.Count("os_sr_intv") == 1 &&
            fixture.Service.Count("os_sr_oprc") == 1 && fixture.Service.Count("os_sr_bkrs") == 3 &&
            fixture.CandidateState().Status == ActionRequest.Waiting,
            "real command dispatcher persists intent, receipt and three real reservation claims");
        fixture.Service.Transaction(() => result = commandDispatcher.BeginOrRead(request));
        Check(result.Replay && fixture.Service.Count("os_sr_bkrs") == 3 &&
            fixture.Service.Count("os_sr_intv") == 1 && fixture.Service.Count("os_sr_oprc") == 1 &&
            work.Enqueues == 1 && work.Verifications == 1,
            "command replay verifies existing reservations rather than recreating them");
        Check(fixture.Service.Count("os_sr_bkw") == 0,
            "synthetic work hook did not enqueue a work item");

        var rollback = new Fixture(integrationWriter: BookingWriter);
        rollback.Resolver.ScopeId = BookingScope;
        foreach (var key in new[] { $"CAND-{Candidate:D}-R01", $"TA-{Ta:D}", $"ROOM-{Room:D}" })
            rollback.Service.Create(new Entity("os_sr_bklk") { ["os_sr_bklk_key"] = key });
        var failingWork = new SyntheticWorkHook { FailEnqueue = true };
        var rollbackDispatcher = new BookingCommandDispatcher(rollback.Service, rollback.Service,
            context, rollback.Store, new SyntheticAuthorization(), reservation, failingWork, BookingWriter);
        request.OperationId = Guid.NewGuid();
        request.ExpectedCandidateRowVersion = rollback.CandidateState().RowVersion;
        try
        {
            rollback.Service.Transaction(() => rollbackDispatcher.BeginOrRead(request));
            throw new Exception("FAIL: missing work composition accepted");
        }
        catch (InvalidOperationException error) when (error.Message == "SYNTHETIC_WORK_UNAVAILABLE")
        {
            Check(failingWork.Enqueues == 1, "work failure follows successful reservation acquisition");
        }
        Check(rollback.Service.Count("os_sr_intv") == 0 &&
            rollback.Service.Count("os_sr_oprc") == 0 && rollback.Service.Count("os_sr_bkrs") == 0 &&
            !rollback.Service.GetByValue("os_sr_bklk", "os_sr_bklk_key", $"TA-{Ta:D}")
                .Contains("os_sr_bklk_tok") &&
            rollback.CandidateState().Status == ActionRequest.Waiting,
            "work failure rolls back intent, receipt, reservations and lock changes");
    }

    private sealed class CombinedComposition : IBookingApiComposition
    {
        private readonly Fixture fixture;
        private readonly PersistedBookingCommands commands;
        private readonly IBookingTransactionalIntentWriter writer;
        internal CombinedComposition(Fixture fixture, PersistedBookingCommands commands,
            IBookingTransactionalIntentWriter writer) =>
            (this.fixture, this.commands, this.writer) = (fixture, commands, writer);
        public BookingApiDependencies Create(IOrganizationService callerService,
            IOrganizationService writerService, IPluginExecutionContext context) => new()
        {
            Authorization = commands,
            StatusReader = commands,
            Grants = fixture.NewCapabilityGrantStore(),
            Intents = writer,
            WaitingStatus = ActionRequest.Waiting
        };
    }

    private sealed class MissingReservationIntentWriter : IBookingTransactionalIntentWriter
    {
        private readonly Fixture fixture;
        internal int Attempts;
        internal MissingReservationIntentWriter(Fixture fixture) => this.fixture = fixture;
        public void CreateOrRead(AuthenticatedBookingCaller caller, CalendarBookingCommand command)
        {
            Attempts++;
            var context = CombinedContext.Create(new ParameterCollection());
            var dispatcher = new BookingCommandDispatcher(fixture.Service, fixture.Service,
                context, fixture.Store, new SyntheticAuthorization(),
                new DisabledReservation(), new DisabledWorkItem(), BookingWriter);
            dispatcher.BeginOrRead(new BookingIntentRequest
            {
                OperationId = command.OperationId,
                CandidateId = command.CandidateId,
                ExpectedCandidateRowVersion = command.ExpectedCandidateRowVersion,
                ExpectedCandidateStatus = ActionRequest.Waiting,
                Mode = command.Mode == InterviewMode.Online ? BookingMode.Online : BookingMode.Offline,
                StartUtc = command.SelectedStartUtc,
                EndUtc = command.SelectedEndUtc
            });
        }
    }

    private sealed class SyntheticAuthorization : IBookingDispatchAuthorization
    {
        public void RequireCandidateAccess(IOrganizationService service,
            IPluginExecutionContext context, Guid candidateId)
        {
            if (context.InitiatingUserId != Actor || candidateId != Candidate)
                throw new InvalidOperationException("SYNTHETIC_ACCESS_DENIED");
        }
        public void RequireTrustedProviderOutcome(IPluginExecutionContext context) =>
            throw new InvalidOperationException("SYNTHETIC_OUTCOME_UNAVAILABLE");
    }

    private sealed class DisabledReservation : IBookingReservationComposition
    {
        public void Acquire(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore store, BookingIntentRequest request, BookingPersistenceResult intent) =>
            new DataverseReservationStore(service, context, new ReservationStoreSettings())
                .Acquire(new ReservationRequest());
        public void VerifyExisting(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore store, BookingIntentRequest request, BookingPersistenceResult intent) =>
            throw new InvalidOperationException("RESERVATION_UNAVAILABLE");
        public void VerifyForMutation(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore store, Guid operationId, Guid candidateId) =>
            throw new InvalidOperationException("RESERVATION_UNAVAILABLE");
    }

    private sealed class DisabledWorkItem : IBookingWorkItemComposition
    {
        public void Enqueue(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore store, BookingIntentRequest request, BookingPersistenceResult intent) =>
            throw new InvalidOperationException("WORK_ITEM_UNAVAILABLE");
        public void VerifyExisting(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore store, BookingIntentRequest request, BookingPersistenceResult intent) =>
            throw new InvalidOperationException("WORK_ITEM_UNAVAILABLE");
    }

    private sealed class SyntheticWorkHook : IBookingWorkItemComposition
    {
        internal int Enqueues, Verifications;
        internal bool FailEnqueue;
        public void Enqueue(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore store, BookingIntentRequest request, BookingPersistenceResult intent)
        {
            Enqueues++;
            if (FailEnqueue) throw new InvalidOperationException("SYNTHETIC_WORK_UNAVAILABLE");
        }
        public void VerifyExisting(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore store, BookingIntentRequest request, BookingPersistenceResult intent) => Verifications++;
    }

    private sealed class EnabledReservation : IBookingReservationComposition
    {
        private static DataverseReservationStore Store(IOrganizationService service,
            IPluginExecutionContext context) => new(service, context, new ReservationStoreSettings
        {
            Enabled = true, SchemaApproved = true, LockSchemaApproved = true,
            AuthorizedWriterId = BookingWriter, OnlineModeValue = 1, OfflineModeValue = 2,
            Round1OptionValue = ActionRequest.Round1, ProposedScheduleStatusValue = ActionRequest.ScheduleProposed,
            ActiveScheduleStatusValue = ActionRequest.ScheduleActive,
            CancelledScheduleStatusValue = ActionRequest.ScheduleCancelled,
            WithdrawnScheduleStatusValue = 100000003,
            RequestedStateValue = StateValue(BookingPersistenceState.Requested),
            ProviderAttemptStartedStateValue = StateValue(BookingPersistenceState.ProviderAttemptStarted),
            ExternalCreatedStateValue = StateValue(BookingPersistenceState.ExternalCreated),
            ConfirmedStateValue = StateValue(BookingPersistenceState.Confirmed),
            FailedStateValue = StateValue(BookingPersistenceState.Failed),
            IndeterminateStateValue = StateValue(BookingPersistenceState.Indeterminate),
            ReconciliationRequiredStateValue = 99999, MaximumIntervalMinutes = 120
        });

        private static ReservationRequest Bind(IOrganizationService service,
            BookingIntentRequest request, BookingPersistenceResult intent)
        {
            var schedule = service.Retrieve("os_sr_intv", intent.ScheduleId,
                new Microsoft.Xrm.Sdk.Query.ColumnSet(true));
            return new ReservationRequest
            {
                OperationId = request.OperationId, ScheduleId = intent.ScheduleId,
                CandidateId = request.CandidateId, ActorId = Actor, ScopeId = BookingScope,
                OperationKind = ReservationOperationKind.Booking, Mode = ReservationMode.Offline,
                Round = 1, ExpectedScheduleStatusValue = ActionRequest.ScheduleProposed,
                TeachingAssistantId = schedule.GetAttributeValue<EntityReference>("os_sr_intv_ta").Id,
                RoomId = schedule.GetAttributeValue<EntityReference>("os_sr_intv_loc").Id,
                StartUtc = request.StartUtc, EndUtc = request.EndUtc,
                RequestFingerprint = schedule.GetAttributeValue<string>("os_sr_intv_bkhsh")
            };
        }
        public void Acquire(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore store, BookingIntentRequest request, BookingPersistenceResult intent) =>
            Store(service, context).Acquire(Bind(service, request, intent));
        public void VerifyExisting(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore store, BookingIntentRequest request, BookingPersistenceResult intent) =>
            Store(service, context).Verify(Bind(service, request, intent));
        public void VerifyForMutation(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore store, Guid operationId, Guid candidateId) =>
            throw new InvalidOperationException("RESERVATION_MUTATION_UNAVAILABLE");
    }

    private sealed class ServiceFactory : IOrganizationServiceFactory
    {
        private readonly IOrganizationService service;
        internal ServiceFactory(IOrganizationService service) => this.service = service;
        public IOrganizationService CreateOrganizationService(Guid? userId)
        {
            if (userId != Actor && userId != BookingWriter)
                throw new InvalidOperationException("SYNTHETIC_IDENTITY_DENIED");
            return service;
        }
    }

    private class CombinedContext : DispatchProxy
    {
        private ParameterCollection inputs = null!;
        private bool transaction;
        internal static IPluginExecutionContext Create(string method) =>
            Create(new ParameterCollection { ["Method"] = method, ["CandidateId"] = Candidate });
        internal static IPluginExecutionContext Create(ParameterCollection inputs, bool transaction = true)
        {
            var context = Create<IPluginExecutionContext, CombinedContext>();
            var proxy = (CombinedContext)(object)context;
            proxy.inputs = inputs;
            proxy.transaction = transaction;
            return context;
        }
        protected override object? Invoke(MethodInfo? method, object?[]? args) => method?.Name switch
        {
            "get_MessageName" => BookingApiDispatcher.MessageName,
            "get_InputParameters" => inputs,
            "get_UserId" => BookingWriter,
            "get_InitiatingUserId" => Actor,
            "get_Stage" => 30,
            "get_Mode" => 0,
            "get_Depth" => 1,
            "get_IsInTransaction" => transaction,
            _ => method?.ReturnType.IsValueType == true ? Activator.CreateInstance(method.ReturnType) : null
        };
    }

    private sealed class DenyWorkPolicy : IWorkItemServerPolicy
    {
        public void RequireReady(IPluginExecutionContext context) => throw new InvalidOperationException();
        public void RequireAuthorized(IPluginExecutionContext context, WorkItemMutation mutation, WorkItem item) => throw new InvalidOperationException();
        public void RequireAtomicIntentAndReceipt(IPluginExecutionContext context, WorkItem item) => throw new InvalidOperationException();
        public void RequireDispatchQuiescence(IPluginExecutionContext context, WorkItem item) => throw new InvalidOperationException();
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
