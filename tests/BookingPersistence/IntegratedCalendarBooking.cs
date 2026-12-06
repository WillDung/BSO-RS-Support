using System.Globalization;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Query;
using os_sr_cact;
using os_sr_avqg;
using os_sr_avqg.BookingTransport;

internal static partial class Program
{
    private static readonly Guid BookingWriter =
        Guid.Parse("10000000-0000-0000-0000-000000000006");
    private static readonly Guid BookingScope =
        Guid.Parse("10000000-0000-0000-0000-000000000007");
    private static readonly DateTime BookingNow = DateTime.UtcNow;

    private static void IntegratedCalendarBooking()
    {
        BookingCapabilityExpiresBeforeSubmit();
        BookingCapabilityPersistsAcrossServiceInstances();
        BookingCapabilityConsumptionIsAtomic();
        BookingCapabilityStoreFailsClosedWithoutApproval();
        ActiveOperationBlocksPreviouslyIssuedCapability();
        IntegratedCalendarBooking(InterviewMode.Onsite);
        IntegratedCalendarBooking(InterviewMode.Online);
        foreach (var scenario in new[] { "recovered", "absent", "ambiguous", "mismatched",
            "wrong-time", "wrong-attendee", "wrong-readback-id", "lookup-failure" })
            IntegratedCalendarBooking(InterviewMode.Online, scenario);
    }

    private static void BookingCapabilityPersistsAcrossServiceInstances()
    {
        var fixture = new Fixture(integrationWriter: BookingWriter);
        fixture.Resolver.ScopeId = BookingScope;
        var commands = new PersistedBookingCommands(fixture);
        var caller = new AuthenticatedBookingCaller(Actor);
        var authorization = commands.Resolve(caller, Candidate);
        var firstStore = fixture.NewCapabilityGrantStore();
        var supersededToken = firstStore.Issue(caller, authorization,
            BookingNow.AddSeconds(120), BookingNow);
        var token = firstStore.Issue(caller, authorization, BookingNow.AddSeconds(120), BookingNow);
        var restartedStore = fixture.NewCapabilityGrantStore();
        var operationId = Guid.NewGuid();

        Check(!restartedStore.TryConsume(supersededToken, caller, authorization,
            InterviewMode.Onsite, 30, Guid.NewGuid(), BookingNow),
            "new capability issuance invalidates the prior candidate grant");
        Check(restartedStore.TryConsume(token, caller, authorization, InterviewMode.Onsite,
            30, operationId, BookingNow),
            "capability grant survives service/store instance recreation");
        Check(restartedStore.TryConsume(token, caller, authorization, InterviewMode.Onsite,
            30, operationId, BookingNow) &&
            !restartedStore.TryConsume(token, caller, authorization, InterviewMode.Onsite,
                30, Guid.NewGuid(), BookingNow),
            "consumed capability is idempotent only for its bound operation");

        var revocableToken = firstStore.Issue(caller, authorization,
            BookingNow.AddSeconds(120), BookingNow);
        firstStore.Revoke(revocableToken, caller, authorization);
        Check(!restartedStore.TryConsume(revocableToken, caller, authorization, InterviewMode.Onsite,
            30, Guid.NewGuid(), BookingNow),
            "revoked persisted capability cannot be consumed");
    }

    private static void BookingCapabilityConsumptionIsAtomic()
    {
        var fixture = new Fixture(integrationWriter: BookingWriter);
        fixture.Resolver.ScopeId = BookingScope;
        var commands = new PersistedBookingCommands(fixture);
        var caller = new AuthenticatedBookingCaller(Actor);
        var authorization = commands.Resolve(caller, Candidate);
        var issuer = fixture.NewCapabilityGrantStore();
        var token = issuer.Issue(caller, authorization, BookingNow.AddSeconds(120), BookingNow);
        var firstStore = fixture.NewCapabilityGrantStore();
        var secondStore = fixture.NewCapabilityGrantStore();
        fixture.Service.CapabilityReadBarrier = new Barrier(2);
        var firstOperation = Guid.NewGuid();
        var secondOperation = Guid.NewGuid();
        var first = Task.Run(() => firstStore.TryConsume(token, caller, authorization,
            InterviewMode.Onsite, 30, firstOperation, BookingNow));
        var second = Task.Run(() => secondStore.TryConsume(token, caller, authorization,
            InterviewMode.Onsite, 30, secondOperation, BookingNow));

        Task.WaitAll(first, second);
        fixture.Service.CapabilityReadBarrier.Dispose();
        fixture.Service.CapabilityReadBarrier = null;
        Check(first.Result != second.Result,
            "row-version guarded capability consumption permits only one competing operation");
    }

    private static void BookingCapabilityStoreFailsClosedWithoutApproval()
    {
        var fixture = new Fixture(integrationWriter: BookingWriter);
        fixture.Resolver.ScopeId = BookingScope;
        var commands = new PersistedBookingCommands(fixture);
        var caller = new AuthenticatedBookingCaller(Actor);
        var authorization = commands.Resolve(caller, Candidate);
        var store = new DataverseBookingCapabilityGrantStore(
            fixture.Service, PluginContextProxy.Create(Actor, BookingWriter, 30),
            new BookingCapabilityGrantStoreSettings());
        try
        {
            store.Issue(caller, authorization, BookingNow.AddSeconds(120), BookingNow);
            throw new Exception("Expected disabled capability store");
        }
        catch (CandidateBookingContractException error)
        {
            Check(error.Message == "BOOKING_CAPABILITY_STORE_DISABLED" &&
                fixture.Service.Count("os_sr_bkgr") == 0,
                "capability store remains disabled until schema and identity gates are explicitly enabled");
        }
    }

    private static void ActiveOperationBlocksPreviouslyIssuedCapability()
    {
        var fixture = new Fixture(integrationWriter: BookingWriter);
        fixture.Resolver.ScopeId = BookingScope;
        var commands = new PersistedBookingCommands(fixture);
        var caller = new AuthenticatedBookingCaller(Actor);
        var authorization = commands.Resolve(caller, Candidate);
        var token = fixture.NewCapabilityGrantStore().Issue(caller, authorization,
            BookingNow.AddSeconds(120), BookingNow);
        var operationId = Guid.NewGuid();
        var active = new CandidateBookingOperationStatus(Actor, BookingScope, Candidate,
            Guid.NewGuid(), authorization.CandidateRowVersion, InterviewMode.Onsite,
            "Indeterminate", false, null, null, null, "OUTCOME_UNKNOWN");
        var api = new CandidateBookingContractService(commands,
            new ActiveBookingStatusReader(commands, active),
            new NeverCreateBookingCoordinatorFactory(), fixture.NewCapabilityGrantStore(),
            ActionRequest.Waiting, true, () => BookingNow);

        try
        {
            api.Submit(caller, new CandidateBookingSubmitV1(operationId, Candidate,
                authorization.CandidateRowVersion, token, "Onsite",
                new DateTime(2026, 12, 10, 2, 0, 0, DateTimeKind.Utc),
                new DateTime(2026, 12, 10, 2, 30, 0, DateTimeKind.Utc)));
            throw new Exception("Expected existing active booking rejection");
        }
        catch (CandidateBookingContractException error)
        {
            Check(error.Message == "BOOKING_OPERATION_ACTIVE" &&
                fixture.Service.Count("os_sr_intv") == 0,
                "previously issued capability cannot start a second operation while recovery is active");
        }
    }

    private sealed class ActiveBookingStatusReader : IBookingOperationStatusReader
    {
        private readonly IBookingOperationStatusReader inner;
        private readonly CandidateBookingOperationStatus active;

        public ActiveBookingStatusReader(IBookingOperationStatusReader inner,
            CandidateBookingOperationStatus active)
        {
            this.inner = inner;
            this.active = active;
        }

        public CandidateBookingOperationStatus? FindActiveOperation(
            AuthenticatedBookingCaller caller, Guid candidateId, Guid scopeId) => active;

        public CandidateBookingOperationStatus? ReadOperation(
            AuthenticatedBookingCaller caller, Guid candidateId, Guid operationId, Guid scopeId) =>
            inner.ReadOperation(caller, candidateId, operationId, scopeId);
    }

    private static void BookingCapabilityExpiresBeforeSubmit()
    {
        var fixture = new Fixture(integrationWriter: BookingWriter);
        fixture.Resolver.ScopeId = BookingScope;
        var commands = new PersistedBookingCommands(fixture);
        var caller = new AuthenticatedBookingCaller(Actor);
        var now = DateTime.UtcNow;
        var api = new CandidateBookingContractService(commands, commands,
            new NeverCreateBookingCoordinatorFactory(), fixture.NewCapabilityGrantStore(),
            ActionRequest.Waiting, true, () => now);
        var capability = api.GetCapability(caller, Candidate);
        now = now.AddSeconds(121);
        try
        {
            api.Submit(caller, new CandidateBookingSubmitV1(
                Guid.NewGuid(), Candidate, capability.ExpectedCandidateRowVersion,
                capability.CapabilityToken, "Onsite",
                new DateTime(2026, 12, 10, 2, 0, 0, DateTimeKind.Utc),
                new DateTime(2026, 12, 10, 2, 30, 0, DateTimeKind.Utc)));
            throw new Exception("Expected expired capability rejection");
        }
        catch (CandidateBookingContractException error)
        {
            Check(error.Message == "BOOKING_CAPABILITY_EXPIRED_OR_CONSUMED" &&
                fixture.Service.Count("os_sr_intv") == 0 &&
                fixture.Service.Count("os_sr_oprc") == 0,
                "expired server capability is rejected before intent creation or provider dispatch");
        }
    }

    private static void IntegratedCalendarBooking(InterviewMode mode, string scenario = "normal")
    {
        var fixture = new Fixture(integrationWriter: BookingWriter);
        fixture.Resolver.ScopeId = BookingScope;
        var commands = new PersistedBookingCommands(fixture);
        var lifecycle = new CandidateCoreCalendarBookingLifecycle(commands);
        var settings = new AvailabilitySettings(
            new[] { "example.invalid" },
            new[] { 30, 60 },
            new Dictionary<DayOfWeek, DailyBusinessHours>
            {
                [DayOfWeek.Monday] = new(TimeSpan.FromHours(9), TimeSpan.FromHours(17)),
                [DayOfWeek.Tuesday] = new(TimeSpan.FromHours(9), TimeSpan.FromHours(17)),
                [DayOfWeek.Wednesday] = new(TimeSpan.FromHours(9), TimeSpan.FromHours(17)),
                [DayOfWeek.Thursday] = new(TimeSpan.FromHours(9), TimeSpan.FromHours(17)),
                [DayOfWeek.Friday] = new(TimeSpan.FromHours(9), TimeSpan.FromHours(17))
            },
            15, 30, 10, BookingWriter, 25);
        var graphConfiguration = new GraphCalendarBookingConfiguration(
            "organizer@example.invalid",
            Guid.Parse("20000000-0000-0000-0000-000000000001"));
        var invoker = new SyntheticBookingInvoker(fixture.Service, graphConfiguration)
        {
            TimeoutScenario = scenario
        };
        var graphTransport = new ServerGraphCalendarTransport(
            graphConfiguration,
            new BookingGraphConnectorBinding("os_sr_syntheticGraph", true, 30),
            invoker);
        var provider = new GraphCalendarBookingAdapter(graphTransport, graphConfiguration);
        var caller = new AuthenticatedBookingCaller(Actor);
        var coordinators = new PersistedBookingCoordinatorFactory(provider, lifecycle, settings);
        var api = new CandidateBookingContractService(commands, commands, coordinators,
            fixture.NewCapabilityGrantStore(), ActionRequest.Waiting, true, () => BookingNow);
        var capability = api.GetCapability(caller, Candidate);
        var request = new CandidateBookingSubmitV1(
            Guid.NewGuid(), Candidate, capability.ExpectedCandidateRowVersion,
            capability.CapabilityToken,
            mode == InterviewMode.Online ? "Online" : "Onsite",
            new DateTime(2026, 12, 10, 2, 0, 0, DateTimeKind.Utc),
            new DateTime(2026, 12, 10, 3, 0, 0, DateTimeKind.Utc));

        Check(capability.ContractVersion == 1 && capability.Enabled &&
            capability.AllowedModes.Contains(request.Mode) &&
            DateTime.Parse(capability.ExpiresAtUtc, CultureInfo.InvariantCulture,
                DateTimeStyles.AdjustToUniversal) > BookingNow,
            mode + " capability maps the Console v1 contract and is server-scoped");
        var result = api.Submit(caller, request);
        var readback = api.GetStatus(caller, Candidate, request.OperationId);
        if (scenario != "normal" && scenario != "recovered")
        {
            var intent = fixture.Service.GetByValue("os_sr_intv", "os_sr_intv_idem",
                request.OperationId.ToString("D"));
            Check(result.State == "Indeterminate" && result.Code == "CREATE_OUTCOME_UNKNOWN" &&
                readback.State == "Indeterminate" &&
                fixture.CandidateState().Status == ActionRequest.Waiting &&
                fixture.Service.Count("os_sr_csh") == 0 &&
                invoker.CreateCount == 1 && invoker.PostCreateLookupCount == 1 &&
                invoker.ConditionalPatchCount == 0 &&
                !intent.Contains("os_sr_intv_evt"),
                scenario + " timeout preserves the unknown lock without event, attendee, or Candidate mutation");
            var callsBeforeRetry = invoker.ProviderCalls;
            var retry = api.Submit(caller, request);
            Check(retry.State == "Indeterminate" && invoker.ProviderCalls == callsBeforeRetry &&
                invoker.CreateCount == 1 && invoker.ConditionalPatchCount == 0,
                scenario + " replay does not redispatch or release the unknown operation");
            return;
        }
        Check(result.ContractVersion == 1 && result.State == "Confirmed" &&
            result.CandidateTransitionCommitted && readback.State == "Confirmed" &&
            readback.EventId == result.EventId &&
            fixture.CandidateState().Status == ActionRequest.Scheduled &&
            fixture.Service.Count("os_sr_csh") == 1 &&
            fixture.Service.Count("os_sr_oprc") == 2 &&
            fixture.Service.GetByValue("os_sr_intv", "os_sr_intv_idem",
                request.OperationId.ToString("D"))
                .GetAttributeValue<OptionSetValue>("os_sr_intv_bkst")?.Value ==
                StateValue(BookingPersistenceState.Confirmed),
            mode + " API booking commits Candidate, Schedule, History, and receipt; result=" +
            result.State + "/" + result.Code + ", Candidate=" + fixture.CandidateState().Status +
            ", providerCalls=" + invoker.ProviderCalls);
        Check(invoker.CreateCount == 1 && invoker.ConditionalPatchCount == 1 &&
            invoker.ProviderCalls > 0,
            mode + " uses one intercepted event create and one conditional attendee update");
        if (scenario == "recovered")
            Check(invoker.PostCreateLookupCount == 1,
                "recovered timeout performs exactly one post-create lookup");

        var callsBeforeReplay = invoker.ProviderCalls;
        var replay = api.Submit(caller, request);
        Check(replay.State == "Confirmed" &&
            replay.CandidateTransitionCommitted &&
            invoker.ProviderCalls == callsBeforeReplay &&
            invoker.CreateCount == 1 &&
            fixture.Service.Count("os_sr_csh") == 1 &&
            fixture.Service.Count("os_sr_oprc") == 2,
            mode + " terminal replay returns committed receipt without provider calls or writes; replay=" +
            replay.State + "/" + replay.Code + ", calls=" + callsBeforeReplay + "->" +
            invoker.ProviderCalls + ", histories=" + fixture.Service.Count("os_sr_csh") +
            ", receipts=" + fixture.Service.Count("os_sr_oprc"));
        var changed = new CandidateBookingSubmitV1(
            request.OperationId, request.CandidateId, request.ExpectedCandidateRowVersion,
            request.CapabilityToken, request.Mode,
            request.SelectedStartUtc.AddMinutes(15), request.SelectedEndUtc.AddMinutes(15));
        try
        {
            api.Submit(caller, changed);
            throw new Exception("Expected idempotency conflict");
        }
        catch (CandidateBookingContractException error)
        {
            Check(error.Message == "BOOKING_IDEMPOTENCY_CONFLICT" &&
                invoker.ProviderCalls == callsBeforeReplay,
                mode + " same-ID changed payload is rejected before provider I/O");
        }
    }

    private sealed class PersistedBookingCommands :
        ICandidateCoreBookingCommands, ICandidateBookingAuthorizationStore, IBookingOperationStatusReader
    {
        private readonly Fixture fixture;

        public PersistedBookingCommands(Fixture fixture) => this.fixture = fixture;

        public CandidateBookingAuthorization Resolve(
            AuthenticatedBookingCaller caller, Guid candidateId)
        {
            if (caller.ActorId != Actor || candidateId != Candidate)
                throw new CandidateBookingContractException("BOOKING_AUTHORIZATION_REQUIRED");
            var candidate = fixture.CandidateState();
            return new CandidateBookingAuthorization(caller.ActorId, candidateId,
                fixture.Resolver.ScopeId, candidate.Status, candidate.RowVersion,
                new[] { InterviewMode.Online, InterviewMode.Onsite }, new[] { 30, 60 });
        }

        public CandidateBookingOperationStatus? FindActiveOperation(
            AuthenticatedBookingCaller caller, Guid candidateId, Guid scopeId)
        {
            var schedule = fixture.Service.FindScheduleByCandidate(candidateId);
            return schedule == null ? null : ReadStatus(schedule, caller, scopeId);
        }

        public CandidateBookingOperationStatus? ReadOperation(
            AuthenticatedBookingCaller caller, Guid candidateId, Guid operationId, Guid scopeId)
        {
            Entity schedule;
            try
            {
                schedule = fixture.Service.GetByValue("os_sr_intv", "os_sr_intv_idem",
                    operationId.ToString("D"));
            }
            catch (InvalidOperationException)
            {
                return null;
            }
            if (schedule.GetAttributeValue<EntityReference>("os_sr_intv_cand")?.Id != candidateId)
                return null;
            return ReadStatus(schedule, caller, scopeId);
        }

        private CandidateBookingOperationStatus? ReadStatus(
            Entity schedule, AuthenticatedBookingCaller caller, Guid scopeId)
        {
            var candidateId = schedule.GetAttributeValue<EntityReference>("os_sr_intv_cand")!.Id;
            var operationId = Guid.Parse(schedule.GetAttributeValue<string>("os_sr_intv_idem")!);
            var actorId = schedule.GetAttributeValue<EntityReference>("ownerid")!.Id;
            var rowScope = Guid.TryParse(schedule.GetAttributeValue<string>("os_sr_intv_scop"),
                out var parsedScope) ? parsedScope : (Guid?)null;
            if (caller.ActorId != Actor || caller.ActorId != actorId || rowScope != scopeId)
                return null;
            var value = schedule.GetAttributeValue<OptionSetValue>("os_sr_intv_bkst")!.Value;
            var state = Enum.GetValues<BookingPersistenceState>()
                .Single(item => StateValue(item) == value);
            var publicState = state switch
            {
                BookingPersistenceState.Requested or BookingPersistenceState.ProviderAttemptStarted or
                    BookingPersistenceState.ExternalCreated => "Pending",
                _ => state.ToString()
            };
            var modeValue = schedule.GetAttributeValue<OptionSetValue>("os_sr_intv_mod")!.Value;
            var mode = modeValue == 1 ? InterviewMode.Online : InterviewMode.Onsite;
            var committed = state == BookingPersistenceState.Confirmed &&
                fixture.CandidateState().Status == ActionRequest.Scheduled;
            return new CandidateBookingOperationStatus(actorId, rowScope, candidateId,
                operationId, schedule.GetAttributeValue<string>("os_sr_intv_cvrv") ?? "",
                mode, publicState, committed,
                schedule.GetAttributeValue<string>("os_sr_intv_evt"),
                schedule.GetAttributeValue<DateTime?>("os_sr_intv_strt"),
                schedule.GetAttributeValue<DateTime?>("os_sr_intv_end"),
                schedule.GetAttributeValue<string>("os_sr_intv_err"));
        }

        public CalendarBookingIntent RequestRound1Booking(CalendarBookingCommand command)
        {
            var request = new BookingIntentRequest
            {
                OperationId = command.OperationId,
                CandidateId = command.CandidateId,
                ExpectedCandidateRowVersion = command.ExpectedCandidateRowVersion,
                ExpectedCandidateStatus = ActionRequest.Waiting,
                Mode = ToPersistenceMode(command.Mode),
                StartUtc = command.SelectedStartUtc,
                EndUtc = command.SelectedEndUtc
            };
            fixture.Service.Transaction(() => fixture.Store.BeginOrRead(request));
            var schedule = fixture.Service.GetByValue("os_sr_intv", "os_sr_intv_idem",
                command.OperationId.ToString("D"));
            var context = fixture.Resolver.Resolve(fixture.Service, command.CandidateId,
                request.Mode);
            var persistedState = schedule.GetAttributeValue<OptionSetValue>("os_sr_intv_bkst")?.Value;
            var query = new AvailabilityQuery(command.Mode, command.SelectedStartUtc,
                command.SelectedStartUtc.AddHours(8),
                (int)(command.SelectedEndUtc - command.SelectedStartUtc).TotalMinutes,
                context.TaActive, context.TaEmail,
                command.Mode == InterviewMode.Onsite ? context.RoomActive : null,
                command.Mode == InterviewMode.Onsite ? context.RoomEmail : null);

            return new CalendarBookingIntent(
                command.OperationId, command.CandidateId, command.ExpectedCandidateRowVersion,
                fixture.CandidateState().Status == ActionRequest.Waiting,
                context.CandidateEmail, context.CareerId, context.CvUrl,
                context.TaId, context.RoomId, command.Mode,
                command.SelectedStartUtc, command.SelectedEndUtc, query,
                Actor, context.ScopeId, schedule.RowVersion,
                schedule.GetAttributeValue<string>("os_sr_intv_bkhsh") ?? "",
                schedule.GetAttributeValue<string>("os_sr_intv_cvrv") ?? "",
                command.OperationId, ToBookingState(persistedState),
                schedule.GetAttributeValue<string>("os_sr_intv_evt"),
                schedule.GetAttributeValue<string>("os_sr_intv_err"));
        }

        public bool IsCurrent(CalendarBookingIntent intent)
        {
            var current = false;
            fixture.Service.Transaction(() =>
            {
                var candidate = fixture.CandidateState();
                var context = fixture.Resolver.Resolve(fixture.Service, intent.CandidateId,
                    ToPersistenceMode(intent.Mode));
                current = candidate.Status == ActionRequest.Waiting &&
                    string.Equals(candidate.RowVersion, intent.CandidateRowVersion, StringComparison.Ordinal) &&
                    context.CareerId == intent.LinkedCareerId &&
                    context.TaId == intent.TaReferenceId &&
                    context.RoomId == intent.RoomReferenceId &&
                    context.ScopeId == intent.ScopeId &&
                    string.Equals(context.CandidateEmail, intent.CandidateEmail, StringComparison.Ordinal) &&
                    string.Equals(context.CvUrl, intent.CvUrl, StringComparison.Ordinal);
            });
            return current;
        }

        public bool TryBeginProviderAttempt(DurableProviderAttemptClaim claim)
        {
            var coreClaim = new BookingProviderAttemptClaim
            {
                OperationId = claim.OperationId,
                CandidateId = claim.CandidateId,
                ActorId = claim.ActorId,
                ScopeId = claim.ScopeId,
                CandidateRowVersion = claim.CandidateRowVersion,
                IntentRowVersion = claim.IntentRowVersion,
                RequestFingerprint = claim.RequestFingerprint,
                RequestReceiptCorrelationId = claim.RequestReceiptCorrelationId,
                CareerId = claim.CareerId,
                TaReferenceId = claim.TaReferenceId,
                RoomReferenceId = claim.RoomReferenceId,
                Mode = ToPersistenceMode(claim.Mode),
                SelectedStartUtc = claim.SelectedStartUtc,
                SelectedEndUtc = claim.SelectedEndUtc
            };
            var claimed = false;
            fixture.Service.Transaction(() => claimed =
                fixture.Store.TryBeginProviderAttempt(coreClaim));
            return claimed;
        }

        public void RecordExternalEvent(CalendarBookingIntent intent, string eventId) =>
            fixture.Service.Transaction(() =>
                fixture.Store.RecordExternalEvent(intent.OperationId, eventId));

        public void RecordNonConfirmedOutcome(CalendarBookingIntent intent, string state, string code,
            string? eventId)
        {
            if (!Enum.TryParse<CalendarBookingState>(state, out var bookingState))
                throw new InvalidOperationException("BOOKING_STATE_INVALID");
            var persistenceState = bookingState switch
            {
                CalendarBookingState.Failed => BookingPersistenceState.Failed,
                CalendarBookingState.Indeterminate => BookingPersistenceState.Indeterminate,
                CalendarBookingState.ReconciliationRequired => BookingPersistenceState.ReconciliationRequired,
                _ => throw new InvalidOperationException("BOOKING_STATE_INVALID")
            };
            var correlation = StableOutcomeCorrelation(intent.OperationId, state, code);
            var persistedIntent = fixture.Service.GetByValue("os_sr_intv", "os_sr_intv_idem",
                intent.OperationId.ToString("D"));
            var outcome = new BookingNonConfirmedOutcome
            {
                OutcomeCorrelationId = correlation,
                OperationId = intent.OperationId,
                IntentId = persistedIntent.Id,
                IntentRowVersion = persistedIntent.RowVersion,
                CandidateId = intent.CandidateId,
                ActorId = intent.ActorId,
                ScopeId = intent.ScopeId,
                RequestFingerprint = intent.RequestFingerprint,
                RequestReceiptCorrelationId = intent.RequestReceiptCorrelationId,
                EventId = eventId,
                State = persistenceState,
                Code = code
            };
            if (persistedIntent.GetAttributeValue<EntityReference>("os_sr_intv_cand")?.Id != intent.CandidateId)
                throw new InvalidOperationException("BOOKING_INTENT_MISMATCH");
            fixture.Service.Transaction(() => fixture.Store.RecordNonConfirmedOutcome(outcome));
        }

        public bool RecordBookingOutcome(CalendarBookingIntent intent,
            CalendarBookingConfirmation confirmation)
        {
            if (confirmation.OperationId != intent.OperationId ||
                confirmation.CandidateId != intent.CandidateId ||
                confirmation.CandidateRowVersion != intent.CandidateRowVersion ||
                confirmation.Mode != intent.Mode ||
                !confirmation.CandidateAttendeePresent ||
                !confirmation.InternalAttendeesVerified)
                return false;
            var persistedIntent = fixture.Service.GetByValue("os_sr_intv", "os_sr_intv_idem",
                intent.OperationId.ToString("D"));
            var outcome = new BookingProviderOutcome
            {
                OperationId = confirmation.OperationId,
                IntentId = persistedIntent.Id,
                IntentRowVersion = persistedIntent.RowVersion,
                CandidateId = confirmation.CandidateId,
                ActorId = intent.ActorId,
                ScopeId = intent.ScopeId,
                RequestFingerprint = intent.RequestFingerprint,
                RequestReceiptCorrelationId = intent.RequestReceiptCorrelationId,
                EventId = confirmation.EventId,
                CandidateRowVersion = confirmation.CandidateRowVersion,
                Mode = ToPersistenceMode(confirmation.Mode)
            };
            BookingPersistenceResult? result = null;
            fixture.Service.Transaction(() => result =
                fixture.Store.TryCommitConfirmedOutcome(
                    StableOutcomeCorrelation(intent.OperationId, "Confirmed", confirmation.EventId),
                    outcome));
            return result?.CandidateTransitionCommitted == true;
        }

        private static BookingMode ToPersistenceMode(InterviewMode mode) =>
            mode == InterviewMode.Online ? BookingMode.Online :
            mode == InterviewMode.Onsite ? BookingMode.Offline :
            throw new InvalidOperationException("BOOKING_MODE_INVALID");

        private static CalendarBookingState? ToBookingState(int? value)
        {
            if (!value.HasValue) return null;
            var state = Enum.GetValues<BookingPersistenceState>()
                .SingleOrDefault(candidate => StateValue(candidate) == value.Value);
            return state switch
            {
                BookingPersistenceState.Confirmed => CalendarBookingState.Confirmed,
                BookingPersistenceState.Failed => CalendarBookingState.Failed,
                BookingPersistenceState.Indeterminate => CalendarBookingState.Indeterminate,
                BookingPersistenceState.ReconciliationRequired => CalendarBookingState.ReconciliationRequired,
                _ => null
            };
        }

        private static Guid StableOutcomeCorrelation(Guid operationId, string state, string value)
        {
            var bytes = SHA256.HashData(Encoding.UTF8.GetBytes(
                operationId.ToString("D") + "|" + state + "|" + value));
            var correlation = new Guid(bytes.AsSpan(0, 16));
            return correlation == operationId ? new Guid(bytes.AsSpan(16, 16)) : correlation;
        }
    }

    private sealed class PersistedBookingCoordinatorFactory : ICalendarBookingCoordinatorFactory
    {
        private readonly GraphCalendarBookingAdapter provider;
        private readonly CandidateCoreCalendarBookingLifecycle lifecycle;
        private readonly AvailabilitySettings settings;

        public PersistedBookingCoordinatorFactory(GraphCalendarBookingAdapter provider,
            CandidateCoreCalendarBookingLifecycle lifecycle, AvailabilitySettings settings)
        {
            this.provider = provider;
            this.lifecycle = lifecycle;
            this.settings = settings;
        }

        public CalendarBookingCoordinator Create(AuthenticatedBookingCaller caller)
        {
            if (caller.ActorId != Actor)
                throw new CandidateBookingContractException("BOOKING_AUTHORIZATION_REQUIRED");
            return new CalendarBookingCoordinator(provider, lifecycle, settings,
                () => BookingNow, lifecycle);
        }
    }

    private sealed class NeverCreateBookingCoordinatorFactory : ICalendarBookingCoordinatorFactory
    {
        public CalendarBookingCoordinator Create(AuthenticatedBookingCaller caller) =>
            throw new InvalidOperationException("BOOKING_COORDINATOR_MUST_NOT_BE_CREATED");
    }

    private sealed class SyntheticBookingInvoker : IHttpWithEntraIdActionInvoker
    {
        private const string EntityTag = "W/\"synthetic-1\"";
        private readonly FakeOrganizationService service;
        private readonly string correlationPropertyId;
        private Dictionary<string, object?>? calendarEvent;

        public SyntheticBookingInvoker(FakeOrganizationService service,
            GraphCalendarBookingConfiguration configuration)
        {
            this.service = service;
            correlationPropertyId = configuration.CorrelationPropertyId;
        }

        public string ConfiguredHost => ServerGraphCalendarTransport.GraphHost;
        public bool SupportsNoRedirects => true;
        public bool SupportsBoundedTimeout => true;
        public bool SupportsResponseSizeLimit => true;
        public bool PreservesConditionalHeaders => true;
        public int ProviderCalls { get; private set; }
        public int CreateCount { get; private set; }
        public int ConditionalPatchCount { get; private set; }
        public int PostCreateLookupCount { get; private set; }
        public string TimeoutScenario { get; set; } = "normal";

        public GraphConnectorActionResponse Invoke(GraphConnectorActionRequest request)
        {
            if (service.TransactionActive)
                throw new InvalidOperationException("PROVIDER_IO_INSIDE_TRANSACTION");
            ProviderCalls++;
            Check(request.ApiId == "/providers/Microsoft.PowerApps/apis/shared_webcontents" &&
                request.OperationId == "InvokeHttp" &&
                request.Host == ServerGraphCalendarTransport.GraphHost &&
                request.TimeoutSeconds is > 0 and <= 120 &&
                !request.FollowRedirects && request.RetryCount == 0 &&
                request.MaximumResponseBytes == ServerGraphCalendarTransport.MaximumResponseBytes,
                "provider call uses bounded fixed-host intercepted connector contract");

            var statusCode = 200;
            string body;
            if (request.Method == "POST" &&
                request.RelativeUrl.EndsWith("/calendar/getSchedule", StringComparison.Ordinal))
            {
                body = AvailabilityResponse(request.Body!);
            }
            else if (request.Method == "GET" &&
                request.RelativeUrl.Contains("/events?", StringComparison.Ordinal))
            {
                if (CreateCount > 0)
                {
                    PostCreateLookupCount++;
                    if (TimeoutScenario == "lookup-failure")
                        return Response(request, 503, "{}");
                }
                body = JsonSerializer.Serialize(new
                {
                    value = calendarEvent == null
                        ? Array.Empty<Dictionary<string, object?>>()
                        : TimeoutScenario == "ambiguous" && CreateCount > 0
                        ? new[] { calendarEvent, calendarEvent }
                        : new[] { calendarEvent }
                });
            }
            else if (request.Method == "POST" &&
                request.RelativeUrl.EndsWith("/calendar/events", StringComparison.Ordinal))
            {
                CreateCount++;
                if (TimeoutScenario != "absent")
                    calendarEvent = CreateEvent(request.Body!);
                if (TimeoutScenario == "mismatched")
                    calendarEvent!["transactionId"] = Guid.Empty.ToString("D");
                if (TimeoutScenario == "wrong-time")
                    calendarEvent!["start"] = new { dateTime = "2026-12-10T09:15:00",
                        timeZone = AvailabilitySettings.TimeZoneId };
                if (TimeoutScenario == "wrong-attendee")
                    calendarEvent!["attendees"] = Array.Empty<object>();
                if (TimeoutScenario != "normal") throw new TimeoutException();
                statusCode = 201;
                body = JsonSerializer.Serialize(calendarEvent);
            }
            else if (request.Method == "GET" &&
                request.RelativeUrl.Contains("/events/", StringComparison.Ordinal))
            {
                var readback = calendarEvent ??
                    throw new InvalidOperationException("SYNTHETIC_EVENT_MISSING");
                if (TimeoutScenario == "wrong-readback-id")
                    readback = new Dictionary<string, object?>(readback) { ["id"] = "other-event" };
                body = JsonSerializer.Serialize(readback);
            }
            else if (request.Method == "PATCH" &&
                request.RelativeUrl.Contains("/events/", StringComparison.Ordinal))
            {
                ConditionalPatchCount++;
                if (!request.Headers.TryGetValue("If-Match", out var ifMatch) ||
                    !string.Equals(ifMatch, EntityTag, StringComparison.Ordinal))
                    statusCode = 412;
                else
                {
                    calendarEvent = UpdateAttendees(request.Body!);
                    body = JsonSerializer.Serialize(calendarEvent);
                    return Response(request, 200, body);
                }
                body = "{}";
            }
            else
            {
                throw new InvalidOperationException("SYNTHETIC_GRAPH_REQUEST_UNEXPECTED");
            }
            return Response(request, statusCode, body);
        }

        private GraphConnectorActionResponse Response(GraphConnectorActionRequest request,
            int statusCode, string body) =>
            new(statusCode, body, request.RequestUri, 0);

        private static string AvailabilityResponse(string requestBody)
        {
            using var document = JsonDocument.Parse(requestBody);
            var schedules = document.RootElement.GetProperty("schedules")
                .EnumerateArray().Select(value => value.GetString()!).ToArray();
            var value = schedules.Select(schedule => new
            {
                scheduleId = schedule,
                availabilityView = new string('0', 32),
                scheduleItems = Array.Empty<object>(),
                workingHours = new
                {
                    timeZone = new { name = AvailabilitySettings.TimeZoneId }
                }
            });
            return JsonSerializer.Serialize(new { value });
        }

        private Dictionary<string, object?> CreateEvent(string requestBody)
        {
            using var document = JsonDocument.Parse(requestBody);
            var root = document.RootElement;
            var attendees = ReadAttendees(root.GetProperty("attendees"), accepted: true);
            var extension = root.GetProperty("singleValueExtendedProperties")[0];
            var online = root.TryGetProperty("isOnlineMeeting", out var onlineMeeting) &&
                onlineMeeting.GetBoolean();
            return new Dictionary<string, object?>
            {
                ["id"] = "synthetic-event",
                ["transactionId"] = root.GetProperty("transactionId").GetString(),
                ["start"] = ReadDateObject(root.GetProperty("start")),
                ["end"] = ReadDateObject(root.GetProperty("end")),
                ["attendees"] = attendees,
                ["isOnlineMeeting"] = online,
                ["onlineMeetingProvider"] = online ? "teamsForBusiness" : null,
                ["onlineMeeting"] = online ? new { joinUrl = "https://teams.microsoft.com/l/meetup-join/synthetic" } : null,
                ["singleValueExtendedProperties"] = new[]
                {
                    new
                    {
                        id = extension.GetProperty("id").GetString(),
                        value = extension.GetProperty("value").GetString()
                    }
                },
                ["@odata.etag"] = EntityTag
            };
        }

        private Dictionary<string, object?> UpdateAttendees(string requestBody)
        {
            using var document = JsonDocument.Parse(requestBody);
            var current = calendarEvent ??
                throw new InvalidOperationException("SYNTHETIC_EVENT_MISSING");
            var updated = new Dictionary<string, object?>(current)
            {
                ["attendees"] = ReadAttendees(document.RootElement.GetProperty("attendees"), accepted: true),
                ["@odata.etag"] = "W/\"synthetic-2\""
            };
            return updated;
        }

        private static object ReadDateObject(JsonElement value) => new
        {
            dateTime = value.GetProperty("dateTime").GetString(),
            timeZone = value.GetProperty("timeZone").GetString()
        };

        private static Dictionary<string, object?>[] ReadAttendees(JsonElement attendees, bool accepted) =>
            attendees.EnumerateArray().Select(attendee =>
            {
                var email = attendee.GetProperty("emailAddress").GetProperty("address").GetString()!;
                var type = attendee.GetProperty("type").GetString()!;
                return new Dictionary<string, object?>
                {
                    ["emailAddress"] = new { address = email },
                    ["type"] = type,
                    ["status"] = new
                    {
                        response = accepted ? "accepted" : "notResponded"
                    }
                };
            }).ToArray();
    }
}
