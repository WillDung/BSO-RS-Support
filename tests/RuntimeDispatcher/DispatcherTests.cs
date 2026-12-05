using System.Reflection;
using Microsoft.Xrm.Sdk;
using os_sr_cact;
using os_sr_cact.BookingRuntime;
using os_sr_avqg;
using os_sr_avqg.BookingRuntime;

internal static class DispatcherRunner
{
    private static void Main() => Program.DispatcherTests();
}

internal static partial class Program
{
    internal static void DispatcherTests()
    {
        var fixture = new Fixture(integrationWriter: BookingWriter);
        fixture.Resolver.ScopeId = BookingScope;
        var firstContext = RuntimeContext.Create("os_sr_bkcmd", Actor, BookingWriter);
        var secondContext = RuntimeContext.Create("os_sr_bkcmd", Actor, BookingWriter);
        var authorization = new DispatchAuthorization();
        var reservation = new Reservation();
        var workItems = new WorkItems();
        BookingCommandDispatcher NewDispatcher(IPluginExecutionContext context) =>
            new(fixture.Service, fixture.Service, context, fixture.NewStore(),
                authorization, reservation, workItems, BookingWriter);
        var request = Request(Guid.NewGuid());
        BookingPersistenceResult? first = null;
        fixture.Service.Transaction(() => first = NewDispatcher(firstContext).BeginOrRead(request));
        BookingPersistenceResult? replay = null;
        fixture.Service.Transaction(() => replay = NewDispatcher(secondContext).BeginOrRead(request));
        Check(first != null && replay != null && replay.Replay &&
            first.ScheduleId == replay.ScheduleId && reservation.Count == 1 &&
            reservation.VerifyCount == 1 && workItems.Count == 1 && workItems.VerifyCount == 1 &&
            authorization.Contexts.Count == 2 && !ReferenceEquals(
                authorization.Contexts[0], authorization.Contexts[1]),
            "exact request replay uses fresh SDK contexts and same intent");
        request.StartUtc = request.StartUtc.AddMinutes(15);
        Reject(() => fixture.Service.Transaction(() => NewDispatcher(
            RuntimeContext.Create("os_sr_bkcmd", Actor, BookingWriter)).BeginOrRead(request)),
            "CORRELATION_CONFLICT");
        authorization.Deny = true;
        Reject(() => fixture.Service.Transaction(() => NewDispatcher(secondContext).BeginOrRead(request)),
            "BOOKING_ACCESS_DENIED");
        authorization.Deny = false;
        Reject(() => fixture.Service.Transaction(() => NewDispatcher(secondContext)
            .TryBeginProviderAttempt(new BookingProviderAttemptClaim { CandidateId = Candidate })),
            "OUTCOME_NOT_TRUSTED");
        authorization.TrustedOutcome = true;
        Reject(() => fixture.Service.Transaction(() => NewDispatcher(secondContext)
            .Confirm(Guid.NewGuid(), new BookingProviderOutcome { CandidateId = Candidate })),
            "BOOKING_TERMINAL_FENCE_UNAVAILABLE");
        Reject(() => fixture.Service.Transaction(() => NewDispatcher(secondContext)
            .RecordNonConfirmed(new BookingNonConfirmedOutcome { CandidateId = Candidate })),
            "BOOKING_TERMINAL_FENCE_UNAVAILABLE");
        authorization.TrustedOutcome = false;
        Reject(() => new BookingCommandDispatcher(fixture.Service, fixture.Service,
            firstContext, fixture.NewStore(), authorization, null!, workItems, BookingWriter),
            "BOOKING_RESERVATION_UNAVAILABLE");
        Reject(() => new BookingCommandDispatcher(fixture.Service, fixture.Service,
            firstContext, fixture.NewStore(), authorization, reservation, null!, BookingWriter),
            "BOOKING_WORK_ITEM_UNAVAILABLE");

        var rollback = new Fixture(integrationWriter: BookingWriter);
        var failedReservation = new Reservation { Fail = true };
        Reject(() => rollback.Service.Transaction(() =>
            new BookingCommandDispatcher(rollback.Service, rollback.Service, firstContext,
                rollback.NewStore(), authorization, failedReservation, workItems, BookingWriter)
                .BeginOrRead(Request(Guid.NewGuid()))), "RESERVATION_CONFLICT");
        Check(rollback.Service.Count("os_sr_intv") == 0 &&
            rollback.Service.Count("os_sr_oprc") == 0,
            "reservation failure rolls back intent and receipt");
        var failedWork = new WorkItems { Fail = true };
        Reject(() => rollback.Service.Transaction(() =>
            new BookingCommandDispatcher(rollback.Service, rollback.Service, firstContext,
                rollback.NewStore(), authorization, new Reservation(), failedWork, BookingWriter)
                .BeginOrRead(Request(Guid.NewGuid()))), "OUTBOX_UNAVAILABLE");
        Check(rollback.Service.Count("os_sr_intv") == 0 &&
            rollback.Service.Count("os_sr_oprc") == 0,
            "outbox failure rolls back intent and receipt");

        TypedSdkDispatch();
        DataverseCompositionTests();
        ApiTransactionAndAuthorization();
        ApiIntentFailureRollsBackGrant();
        ReceiptRecoveryTests();
        ObservedV2Tests();
        Console.WriteLine($"PASS: {assertions} runtime-dispatcher assertions");
    }

    private static void TypedSdkDispatch()
    {
        var fixture = new Fixture(integrationWriter: BookingWriter);
        var authorization = new DispatchAuthorization();
        var reservation = new Reservation();
        var work = new WorkItems();
        var request = Request(Guid.NewGuid());
        IPluginExecutionContext NewContext()
        {
            var context = RuntimeContext.Create("os_sr_bkcmd", Actor, BookingWriter);
            context.InputParameters["Command"] = "Begin";
            context.InputParameters["OperationId"] = request.OperationId;
            context.InputParameters["CandidateId"] = request.CandidateId;
            context.InputParameters["CandidateRowVersion"] = request.ExpectedCandidateRowVersion;
            context.InputParameters["ExpectedStatus"] = request.ExpectedCandidateStatus;
            context.InputParameters["Mode"] = "Offline";
            context.InputParameters["StartUtc"] = request.StartUtc;
            context.InputParameters["EndUtc"] = request.EndUtc;
            return context;
        }
        void Dispatch(IPluginExecutionContext context) => fixture.Service.Transaction(() =>
            new BookingSdkDispatcher(new BookingCommandDispatcher(fixture.Service,
                fixture.Service, context, fixture.NewStore(), authorization, reservation,
                work, BookingWriter)).Execute(context));
        var first = NewContext();
        var second = NewContext();
        Dispatch(first);
        Dispatch(second);
        Check(first.OutputParameters["Replay"] is false && second.OutputParameters["Replay"] is true &&
            Equals(first.OutputParameters["ScheduleId"], second.OutputParameters["ScheduleId"]) &&
            !ReferenceEquals(authorization.Contexts[0], authorization.Contexts[1]),
            "typed SDK dispatch parses primitives and replays across fresh contexts");
        var bad = NewContext();
        bad.InputParameters["CandidateId"] = "not-a-guid";
        Reject(() => Dispatch(bad), "BOOKING_COMMAND_INVALID");
        var verify = NewContext();
        verify.InputParameters["Command"] = "Verify";
        Dispatch(verify);
        Check(verify.OutputParameters["Replay"] is true && reservation.Count == 1 && work.Count == 1,
            "verify checks existing booking without creating reservation or work");
        var missing = NewContext();
        missing.InputParameters["Command"] = "Verify";
        missing.InputParameters["OperationId"] = Guid.NewGuid();
        Reject(() => Dispatch(missing), "BOOKING_REPLAY_NOT_FOUND");
        Check(fixture.Service.Count("os_sr_intv") == 1 && fixture.Service.Count("os_sr_oprc") == 1,
            "missing verify creates no intent or receipt");
    }

    private static void ApiIntentFailureRollsBackGrant()
    {
        var fixture = new Fixture(integrationWriter: BookingWriter);
        fixture.Resolver.ScopeId = BookingScope;
        var composition = new ApiComposition(fixture) { FailIntent = true };
        var dispatcher = new BookingApiDispatcher(composition, BookingWriter);
        var services = new RuntimeServiceFactory(fixture.Service);
        var context = RuntimeContext.Create("os_sr_bkapi", Actor, BookingWriter);
        context.InputParameters["Method"] = "getCapability";
        context.InputParameters["CandidateId"] = Candidate;
        CandidateBookingCapabilityV1? capability = null;
        fixture.Service.Transaction(() => capability =
            (CandidateBookingCapabilityV1)dispatcher.Execute(context, services));
        var start = DateTime.UtcNow.Date.AddDays(2).AddHours(10);
        var submit = RuntimeContext.Create("os_sr_bkapi", Actor, BookingWriter);
        submit.InputParameters["Method"] = "submit";
        submit.InputParameters["CandidateId"] = Candidate;
        submit.InputParameters["OperationId"] = Guid.NewGuid();
        submit.InputParameters["ExpectedCandidateRowVersion"] = capability!.ExpectedCandidateRowVersion;
        submit.InputParameters["CapabilityToken"] = capability.CapabilityToken;
        submit.InputParameters["Mode"] = "Onsite";
        submit.InputParameters["SelectedStartUtc"] = start;
        submit.InputParameters["SelectedEndUtc"] = start.AddMinutes(30);
        try
        {
            fixture.Service.Transaction(() => dispatcher.Execute(submit, services));
            throw new Exception("Expected intent failure");
        }
        catch (CandidateBookingContractException error)
        {
            Check(error.Message == "SYNTHETIC_INTENT_FAILURE" &&
                fixture.Service.Count("os_sr_intv") == 0,
                "failed intent aborts transaction");
        }
        composition.FailIntent = false;
        CandidateBookingResultV1? result = null;
        fixture.Service.Transaction(() => result =
            (CandidateBookingResultV1)dispatcher.Execute(submit, services));
        Check(result?.State == "Pending" && fixture.Service.Count("os_sr_intv") == 1,
            "grant consumption rolled back on failed intent");
    }

    private static void ApiTransactionAndAuthorization()
    {
        var fixture = new Fixture(integrationWriter: BookingWriter);
        fixture.Resolver.ScopeId = BookingScope;
        var composition = new ApiComposition(fixture);
        var dispatcher = new BookingApiDispatcher(composition, BookingWriter);
        var services = new RuntimeServiceFactory(fixture.Service);
        var capabilityContext = RuntimeContext.Create("os_sr_bkapi", Actor, BookingWriter);
        capabilityContext.InputParameters["Method"] = "getCapability";
        capabilityContext.InputParameters["CandidateId"] = Candidate;
        CandidateBookingCapabilityV1? capability = null;
        fixture.Service.Transaction(() => capability =
            (CandidateBookingCapabilityV1)dispatcher.Execute(capabilityContext, services));
        Check(capability != null && capability.Enabled &&
            capability.CapabilityToken.Length == 43, "durable capability issued in API transaction");
        var start = DateTime.UtcNow.Date.AddDays(2).AddHours(10);
        var submitContext = RuntimeContext.Create("os_sr_bkapi", Actor, BookingWriter);
        submitContext.InputParameters["Method"] = "submit";
        submitContext.InputParameters["CandidateId"] = Candidate;
        submitContext.InputParameters["OperationId"] = Guid.NewGuid();
        submitContext.InputParameters["ExpectedCandidateRowVersion"] = capability!.ExpectedCandidateRowVersion;
        submitContext.InputParameters["CapabilityToken"] = capability.CapabilityToken;
        submitContext.InputParameters["Mode"] = "Onsite";
        submitContext.InputParameters["SelectedStartUtc"] = start;
        submitContext.InputParameters["SelectedEndUtc"] = start.AddMinutes(30);
        CandidateBookingResultV1? result = null;
        fixture.Service.Transaction(() => result =
            (CandidateBookingResultV1)dispatcher.Execute(submitContext, services));
        Check(result?.State == "Pending" && !result.CandidateTransitionCommitted &&
            fixture.Service.Count("os_sr_intv") == 1 && fixture.Service.Count("os_sr_oprc") == 1 &&
            composition.ProviderCalls == 0, "API commits intent only without provider I/O");

        var replay = RuntimeContext.Create("os_sr_bkapi", Actor, BookingWriter);
        foreach (var item in submitContext.InputParameters) replay.InputParameters[item.Key] = item.Value;
        fixture.Service.Transaction(() => result =
            (CandidateBookingResultV1)dispatcher.Execute(replay, services));
        Check(result?.State == "Pending" && composition.IntentCalls == 1 &&
            composition.Contexts.Count == 3 &&
            !ReferenceEquals(composition.Contexts[1], composition.Contexts[2]),
            "exact API replay reads durable intent in a fresh context");
        replay.InputParameters["SelectedStartUtc"] = start.AddMinutes(15);
        try
        {
            fixture.Service.Transaction(() => dispatcher.Execute(replay, services));
            throw new Exception("Expected conflict");
        }
        catch (CandidateBookingContractException error)
        {
            Check(error.Message == "BOOKING_IDEMPOTENCY_CONFLICT", "changed replay is rejected");
        }
        var badContext = RuntimeContext.Create("os_sr_bkapi", Guid.Empty, BookingWriter);
        try
        {
            dispatcher.Execute(badContext, services);
            throw new Exception("Expected context rejection");
        }
        catch (CandidateBookingContractException error)
        {
            Check(error.Message == "BOOKING_API_CONTEXT_INVALID", "unauthenticated context rejected");
        }
    }

    private sealed class DispatchAuthorization : IBookingDispatchAuthorization
    {
        public readonly List<IPluginExecutionContext> Contexts = new();
        public bool Deny;
        public bool TrustedOutcome;
        public void RequireCandidateAccess(IOrganizationService callerService,
            IPluginExecutionContext context, Guid candidateId)
        {
            if (Deny || candidateId != Candidate || context.InitiatingUserId != Actor)
                throw new OperationError("BOOKING_ACCESS_DENIED");
            Contexts.Add(context);
        }
        public void RequireTrustedProviderOutcome(IPluginExecutionContext context)
        {
            if (!TrustedOutcome) throw new OperationError("OUTCOME_NOT_TRUSTED");
        }
    }

    private sealed class Reservation : IBookingReservationComposition
    {
        public int Count;
        public int VerifyCount;
        public bool Fail;
        public void Acquire(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore store, BookingIntentRequest request, BookingPersistenceResult intent)
        {
            Count++;
            if (Fail) throw new OperationError("RESERVATION_CONFLICT");
        }
        public void VerifyExisting(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore store, BookingIntentRequest request, BookingPersistenceResult intent)
        {
            VerifyCount++;
            if (Fail) throw new OperationError("RESERVATION_CONFLICT");
        }
        public void VerifyForMutation(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore store, Guid operationId, Guid candidateId)
        {
            if (Fail) throw new OperationError("RESERVATION_CONFLICT");
        }
    }

    private sealed class ApiComposition : IBookingApiComposition, IBookingTransactionalIntentWriter,
        IBookingTransactionalIntentVerifier
    {
        private readonly Fixture fixture;
        public readonly List<IPluginExecutionContext> Contexts = new();
        public int IntentCalls;
        public bool FailIntent;
        public int ProviderCalls => 0;
        public ApiComposition(Fixture fixture) => this.fixture = fixture;
        public BookingApiDependencies Create(IOrganizationService callerService,
            IOrganizationService writerService, IPluginExecutionContext context)
        {
            Contexts.Add(context);
            var commands = new PersistedBookingCommands(fixture);
            return new BookingApiDependencies
            {
                Authorization = commands,
                StatusReader = commands,
                Grants = fixture.NewCapabilityGrantStore(),
                Intents = this,
                WaitingStatus = ActionRequest.Waiting
            };
        }
        public void CreateOrRead(AuthenticatedBookingCaller caller, CalendarBookingCommand command)
        {
            if (!fixture.Service.TransactionActive) throw new Exception("Transaction required");
            IntentCalls++;
            if (FailIntent) throw new CandidateBookingContractException("SYNTHETIC_INTENT_FAILURE");
            fixture.Store.BeginOrRead(new BookingIntentRequest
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
        public void VerifyExisting(AuthenticatedBookingCaller caller, CalendarBookingCommand command)
        {
            var result = fixture.Store.BeginOrRead(new BookingIntentRequest
            {
                OperationId = command.OperationId,
                CandidateId = command.CandidateId,
                ExpectedCandidateRowVersion = command.ExpectedCandidateRowVersion,
                ExpectedCandidateStatus = ActionRequest.Waiting,
                Mode = command.Mode == InterviewMode.Online ? BookingMode.Online : BookingMode.Offline,
                StartUtc = command.SelectedStartUtc,
                EndUtc = command.SelectedEndUtc
            });
            if (!result.Replay) throw new CandidateBookingContractException("BOOKING_REPLAY_NOT_FOUND");
        }
    }

    private sealed class WorkItems : IBookingWorkItemComposition
    {
        public int Count;
        public int VerifyCount;
        public bool Fail;
        public void Enqueue(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore store, BookingIntentRequest request, BookingPersistenceResult intent)
        {
            Count++;
            if (Fail) throw new OperationError("OUTBOX_UNAVAILABLE");
        }
        public void VerifyExisting(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore store, BookingIntentRequest request, BookingPersistenceResult intent) =>
            VerifyCount++;
    }

    private sealed class RuntimeServiceFactory : IOrganizationServiceFactory
    {
        private readonly IOrganizationService service;
        public RuntimeServiceFactory(IOrganizationService service) => this.service = service;
        public IOrganizationService CreateOrganizationService(Guid? userId) => service;
    }

    private class RuntimeContext : DispatchProxy
    {
        private string message = "";
        private Guid actor;
        private Guid writer;
        private readonly ParameterCollection input = new();
        private readonly ParameterCollection output = new();
        public static IPluginExecutionContext Create(string message, Guid actor, Guid writer)
        {
            var context = DispatchProxy.Create<IPluginExecutionContext, RuntimeContext>();
            var proxy = (RuntimeContext)(object)context;
            proxy.message = message;
            proxy.actor = actor;
            proxy.writer = writer;
            return context;
        }
        protected override object? Invoke(MethodInfo? method, object?[]? args) =>
            method?.Name switch
            {
                "get_MessageName" => message,
                "get_UserId" => writer,
                "get_InitiatingUserId" => actor,
                "get_IsInTransaction" => true,
                "get_Stage" => 30,
                "get_Mode" => 0,
                "get_Depth" => 1,
                "get_InputParameters" => input,
                "get_OutputParameters" => output,
                _ => method?.ReturnType.IsValueType == true
                    ? Activator.CreateInstance(method.ReturnType) : null
            };
    }
}
