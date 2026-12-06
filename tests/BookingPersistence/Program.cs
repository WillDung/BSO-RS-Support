using System.Globalization;
using System.Reflection;
using System.ServiceModel;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Messages;
using Microsoft.Xrm.Sdk.Metadata;
using Microsoft.Xrm.Sdk.Query;
using os_sr_cact;
using os_sr_avqg;

internal static partial class Program
{
    private static int assertions;
    private static readonly Guid Actor = Guid.Parse("10000000-0000-0000-0000-000000000001");
    private static readonly Guid Candidate = Guid.Parse("11111111-1111-4111-8111-111111111111");
    private static readonly Guid Career = Guid.Parse("10000000-0000-0000-0000-000000000003");
    private static readonly Guid Ta = Guid.Parse("10000000-0000-0000-0000-000000000004");
    private static readonly Guid Room = Guid.Parse("10000000-0000-0000-0000-000000000005");

    private static int Main(string[] args)
    {
        if (args.Length == 1 && args[0] == "--booking-bridge")
            return RunBookingBridge();
        if (args.Length != 0) return 2;
        DisabledByDefault();
        RequestReplayAndFingerprintConflict();
        PersistedIntentTamperingRejected();
        CompetingProviderClaim();
        StaleCandidateRejected();
        StaleOutcomeAndReferenceDriftRejected();
        AmbiguousAttemptCannotRetry();
        ForgedOutcomeRejected();
        BoundCheckpointRequiresExactIntentVersion();
        ForgedNonConfirmedOutcomeRejected();
        FencedNonConfirmedOutcomes();
        ConfirmedOutcomeIsAtomicAndReplayable();
        TerminalOutcomeExpectedVersion();
        VersionedProviderClaimMatchesPersistedIntent();
        TransactionFaultRollsBackModeledWrites();
        ManualSchedulingRemainsSeparate();
        IntegratedCalendarBooking();
        Console.WriteLine($"PASS: {assertions} booking-persistence assertions");
        return 0;
    }

    private static void DisabledByDefault()
    {
        var store = new BookingPersistenceStore(null!, null!, null!,
            new BookingPersistenceSettings(), null!);
        Reject(() => store.BeginOrRead(Request(Guid.NewGuid())), "BOOKING_PERSISTENCE_DISABLED");
    }

    private static void BoundCheckpointRequiresExactIntentVersion()
    {
        var fixture = new Fixture();
        var request = Request(Guid.NewGuid());
        fixture.Store.BeginOrRead(request);
        fixture.Store.TryBeginProviderAttempt(ProviderClaim(fixture, request));
        var current = fixture.Service.GetByValue("os_sr_intv", "os_sr_intv_idem",
            request.OperationId.ToString("D"));
        var outcome = Outcome(fixture, request);
        outcome.IntentId = Guid.NewGuid();
        outcome.IntentRowVersion = current.RowVersion;
        Reject(() => fixture.Store.RecordBoundExternalEvent(outcome), "UNTRUSTED_BOOKING_OUTCOME");
        outcome.IntentId = current.Id;
        outcome.IntentRowVersion = "stale";
        Reject(() => fixture.Store.RecordBoundExternalEvent(outcome), "UNTRUSTED_BOOKING_OUTCOME");
        outcome.IntentRowVersion = current.RowVersion;
        fixture.Service.AfterReceiptRead = () =>
        {
            var changed = fixture.Service.Get("os_sr_intv", current.Id);
            changed["os_sr_intv_err"] = "SYNTHETIC_CONCURRENT_CHANGE";
            fixture.Service.Update(changed);
        };
        try
        {
            fixture.Store.RecordBoundExternalEvent(outcome);
            throw new Exception("Stale checkpoint accepted");
        }
        catch (FaultException<OrganizationServiceFault> error)
            when (error.Detail.Message == "ROW_VERSION_CONFLICT") { }
        var after = fixture.Service.Get("os_sr_intv", current.Id);
        Check(string.IsNullOrEmpty(after.GetAttributeValue<string>("os_sr_intv_evt")) &&
            after.GetAttributeValue<OptionSetValue>("os_sr_intv_bkst")?.Value ==
                StateValue(BookingPersistenceState.ProviderAttemptStarted),
            "checkpoint rejects intent changes between validation and CAS");
        outcome.IntentRowVersion = after.RowVersion;
        fixture.Store.RecordBoundExternalEvent(outcome);
        after = fixture.Service.Get("os_sr_intv", current.Id);
        Check(after.GetAttributeValue<string>("os_sr_intv_evt") == outcome.EventId &&
            after.RowVersion != outcome.IntentRowVersion, "checkpoint CAS advances the validated version");
    }

    private static void RequestReplayAndFingerprintConflict()
    {
        var fixture = new Fixture();
        var request = Request(Guid.NewGuid());
        var first = fixture.Store.BeginOrRead(request);
        var replay = fixture.Store.BeginOrRead(request);
        Check(!first.Replay && replay.Replay && first.ScheduleId == replay.ScheduleId,
            "exact booking request replays same intent");
        Check(fixture.Service.Count("os_sr_intv") == 1 &&
            fixture.Service.Count("os_sr_oprc") == 1 &&
            fixture.CandidateState().Status == ActionRequest.Waiting,
            "intent and receipt are durable without changing Candidate");
        Reject(() => fixture.Store.BeginOrRead(Request(Guid.NewGuid())), "ACTIVE_SCHEDULE_CONFLICT");

        request.StartUtc = request.StartUtc.AddMinutes(15);
        Reject(() => fixture.Store.BeginOrRead(request), "CORRELATION_CONFLICT");
        Check(fixture.Service.Count("os_sr_intv") == 1, "changed fingerprint creates no second intent");
    }

    private static void PersistedIntentTamperingRejected()
    {
        var fixture = new Fixture();
        var request = Request(Guid.NewGuid());
        fixture.Store.BeginOrRead(request);
        var intent = fixture.Service.GetByValue("os_sr_intv", "os_sr_intv_idem", request.OperationId.ToString("D"));
        var tampered = new Entity("os_sr_intv", intent.Id) { RowVersion = intent.RowVersion };
        tampered["ownerid"] = new EntityReference("systemuser", Guid.NewGuid());
        fixture.Service.Update(tampered);
        Reject(() => fixture.Store.BeginOrRead(request), "CORRELATION_CONFLICT");

        var changedHash = new Fixture();
        request = Request(Guid.NewGuid());
        changedHash.Store.BeginOrRead(request);
        intent = changedHash.Service.GetByValue("os_sr_intv", "os_sr_intv_idem", request.OperationId.ToString("D"));
        tampered = new Entity("os_sr_intv", intent.Id) { RowVersion = intent.RowVersion };
        tampered["os_sr_intv_bkhsh"] = "tampered";
        changedHash.Service.Update(tampered);
        Reject(() => changedHash.Store.BeginOrRead(request), "CORRELATION_CONFLICT");
        Check(fixture.Service.Count("os_sr_intv") == 1 &&
            changedHash.Service.Count("os_sr_intv") == 1,
            "replay rejects changed actor or persisted intent fingerprint");
    }

    private static void CompetingProviderClaim()
    {
        var fixture = new Fixture();
        var request = Request(Guid.NewGuid());
        fixture.Store.BeginOrRead(request);
        fixture.Service.ClaimReadBarrier = new Barrier(2);
        var secondStore = fixture.NewStore();
        var claim = ProviderClaim(fixture, request);
        var results = Task.WhenAll(
            Task.Run(() => TryClaim(fixture.Store, claim)),
            Task.Run(() => TryClaim(secondStore, claim))).GetAwaiter().GetResult();
        fixture.Service.ClaimReadBarrier = null;
        Check(results.Count(result => result) == 1,
            "only one concurrent provider claim wins (" + string.Join(",", results) + ")");
        Reject(() => fixture.Store.TryBeginProviderAttempt(request.OperationId),
            "PROVIDER_ATTEMPT_V2_CLAIM_REQUIRED");
    }

    private static bool TryClaim(BookingPersistenceStore store, BookingProviderAttemptClaim claim)
    {
        try { return store.TryBeginProviderAttempt(claim); }
        catch (FaultException<OrganizationServiceFault> error) when (error.Detail.ErrorCode == unchecked((int)0x80060882))
        {
            return false;
        }
    }

    private static void StaleCandidateRejected()
    {
        var fixture = new Fixture();
        var stale = Request(Guid.NewGuid());
        stale.ExpectedCandidateRowVersion = "old-version";
        Reject(() => fixture.Store.BeginOrRead(stale), "STALE_EXPECTED_STATUS");

        fixture.SetCandidateStatus(ActionRequest.Answered);
        Reject(() => fixture.Store.BeginOrRead(Request(Guid.NewGuid())), "STALE_EXPECTED_STATUS");
        Check(fixture.Service.Count("os_sr_intv") == 0, "stale status/version creates no intent");
    }

    private static void StaleOutcomeAndReferenceDriftRejected()
    {
        var stale = new Fixture();
        var staleRequest = Request(Guid.NewGuid());
        stale.Store.BeginOrRead(staleRequest);
        stale.Store.TryBeginProviderAttempt(ProviderClaim(stale, staleRequest));
        stale.Store.RecordExternalEvent(staleRequest.OperationId, "synthetic-event");
        stale.SetCandidateStatus(ActionRequest.Waiting);
        Reject(() => stale.Store.TryCommitConfirmedOutcome(Guid.NewGuid(), Outcome(stale, staleRequest)),
            "STALE_EXPECTED_STATUS");
        Check(stale.CandidateState().Status == ActionRequest.Waiting &&
            stale.Service.Count("os_sr_csh") == 0,
            "stale Candidate version cannot commit booking outcome");

        var changedReference = new Fixture();
        var request = Request(Guid.NewGuid());
        changedReference.Store.BeginOrRead(request);
        changedReference.Store.TryBeginProviderAttempt(ProviderClaim(changedReference, request));
        changedReference.Store.RecordExternalEvent(request.OperationId, "synthetic-event");
        changedReference.Resolver.CareerId = Guid.Parse("10000000-0000-0000-0000-000000000006");
        Reject(() => changedReference.Store.TryCommitConfirmedOutcome(Guid.NewGuid(), Outcome(changedReference, request)),
            "BOOKING_REFERENCE_CHANGED");
        Check(changedReference.CandidateState().Status == ActionRequest.Waiting,
            "changed server-resolved reference prevents Candidate transition");
    }

    private static void AmbiguousAttemptCannotRetry()
    {
        var fixture = new Fixture();
        var request = Request(Guid.NewGuid());
        fixture.Store.BeginOrRead(request);
        Check(fixture.Store.TryBeginProviderAttempt(ProviderClaim(fixture, request)),
            "first provider attempt is claimed");
        var outcomeId = Guid.NewGuid();
        var outcome = NonConfirmedOutcome(fixture, outcomeId, request,
            BookingPersistenceState.Indeterminate, "PROVIDER_TIMEOUT");
        fixture.Store.RecordNonConfirmedOutcome(outcome);
        Reject(() => fixture.Store.TryBeginProviderAttempt(request.OperationId),
            "PROVIDER_ATTEMPT_V2_CLAIM_REQUIRED");
        fixture.Store.RecordNonConfirmedOutcome(outcome);
        Check(fixture.Service.Count("os_sr_oprc") == 2, "indeterminate terminal receipt replays without duplication");
        Reject(() => fixture.Store.RecordNonConfirmedOutcome(
            NonConfirmedOutcome(fixture, outcomeId, request,
                BookingPersistenceState.Failed, "PROVIDER_REJECTED")),
            "CORRELATION_CONFLICT");
        Reject(() => fixture.Store.RecordExternalEvent(request.OperationId, "synthetic-event"),
            "BOOKING_STATE_CONFLICT");
    }

    private static void FencedNonConfirmedOutcomes()
    {
        foreach (var mode in new[] { BookingMode.Online, BookingMode.Offline })
        foreach (var state in new[] { BookingPersistenceState.Failed, BookingPersistenceState.Indeterminate,
            BookingPersistenceState.ReconciliationRequired })
        {
            var fixture = new Fixture(allowLegacyOutcomes: false);
            var request = Request(Guid.NewGuid());
            request.Mode = mode;
            fixture.Store.BeginOrRead(request);
            var outcome = NonConfirmedOutcome(fixture, Guid.NewGuid(), request, state, "SYNTHETIC");
            outcome.Mode = mode;
            outcome.CandidateRowVersion = request.ExpectedCandidateRowVersion;
            outcome.ReferenceVersions = new BookingReferenceVersions
            {
                CvContract = "candidate-url-v1", CvUrl = "https://example.invalid/synthetic-cv",
                TaId = Ta, TaVersion = fixture.Service.Get("os_sr_ta", Ta).RowVersion,
                CareerId = Career, CareerVersion = fixture.Service.Get("os_sr_lgcar", Career).RowVersion,
                RoomId = mode == BookingMode.Offline ? Room : null,
                RoomVersion = mode == BookingMode.Offline ? fixture.Service.Get("os_sr_loc", Room).RowVersion : null
            };
            fixture.Service.Transaction(() => fixture.Store.RecordNonConfirmedOutcome(outcome));
            Check(fixture.CandidateState().Status == ActionRequest.Waiting &&
                fixture.Service.Count("os_sr_csh") == 0 && fixture.Service.Count("os_sr_oprc") == 2 &&
                fixture.Service.Get("os_sr_intv", outcome.IntentId)
                    .GetAttributeValue<OptionSetValue>("os_sr_intv_bkst")?.Value == StateValue(state),
                mode + " " + state + " fences and records non-confirmed outcome without transition");
            fixture.Store.RecordNonConfirmedOutcome(outcome);
            outcome.ReferenceVersions.TaVersion = "tampered";
            Reject(() => fixture.Store.RecordNonConfirmedOutcome(outcome), "CORRELATION_CONFLICT");
        }

        static void WaitingReferenceWriters()
        {
            foreach (var rollback in new[] { false, true })
            foreach (var table in new[] { "os_sr_cand", "os_sr_lgcar", "os_sr_loc", "os_sr_ta" })
            {
                var fixture = new Fixture(allowLegacyOutcomes: false);
                var request = Request(Guid.NewGuid());
                fixture.Store.BeginOrRead(request);
                var outcome = NonConfirmedOutcome(fixture, Guid.NewGuid(), request,
                    BookingPersistenceState.Indeterminate, "SYNTHETIC");
                outcome.Mode = BookingMode.Offline;
                outcome.CandidateRowVersion = request.ExpectedCandidateRowVersion;
                outcome.ReferenceVersions = new BookingReferenceVersions
                {
                    CvContract = "candidate-url-v1", CvUrl = "https://example.invalid/synthetic-cv",
                    TaId = Ta, TaVersion = fixture.Service.Get("os_sr_ta", Ta).RowVersion,
                    CareerId = Career, CareerVersion = fixture.Service.Get("os_sr_lgcar", Career).RowVersion,
                    RoomId = Room, RoomVersion = fixture.Service.Get("os_sr_loc", Room).RowVersion
                };
                var queued = false;
                fixture.Service.AfterConditionalUpdate = target =>
                {
                    if (target.LogicalName != table || !target.Contains(table + "_bkfenc")) return;
                    fixture.Service.EnqueueIndependentUpdate(table, target.Id);
                    queued = true;
                    Check(fixture.Service.PendingIndependentCount == 1,
                        table + " independent writer waits while fence is held");
                };
                if (rollback) fixture.Service.FailOnReceiptAction = "RecordBookingOutcome";
                try
                {
                    fixture.Service.Transaction(() => fixture.Store.RecordNonConfirmedOutcome(outcome));
                    if (rollback) throw new Exception("Expected receipt fault");
                }
                catch (InvalidOperationException error) when (rollback && error.Message == "SYNTHETIC_RECEIPT_FAULT") { }
                var id = table == "os_sr_cand" ? Candidate : table == "os_sr_lgcar" ? Career :
                    table == "os_sr_loc" ? Room : Ta;
                var row = fixture.Service.Get(table, id);
                Check(queued && fixture.Service.PendingIndependentCount == 0 &&
                    (table == "os_sr_cand"
                        ? row.GetAttributeValue<string>("os_sr_cand_cvurl") == "https://example.invalid/changed-cv"
                        : row.GetAttributeValue<string>("synthetic_external") == "changed") &&
                    row.Contains(table + "_bkfenc") != rollback &&
                    fixture.Service.Count("os_sr_oprc") == (rollback ? 1 : 2),
                    table + " independent writer commits after modeled " + (rollback ? "rollback" : "commit"));
            }
        }

        WaitingReferenceWriters();
        var stale = new Fixture(allowLegacyOutcomes: false);
        var staleRequest = Request(Guid.NewGuid());
        stale.Store.BeginOrRead(staleRequest);
        var staleOutcome = NonConfirmedOutcome(stale, Guid.NewGuid(), staleRequest,
            BookingPersistenceState.Indeterminate, "SYNTHETIC");
        staleOutcome.Mode = BookingMode.Offline;
        staleOutcome.CandidateRowVersion = staleRequest.ExpectedCandidateRowVersion;
        staleOutcome.ReferenceVersions = new BookingReferenceVersions
        {
            CvContract = "candidate-url-v1", CvUrl = "https://example.invalid/synthetic-cv",
            TaId = Ta, TaVersion = "stale", CareerId = Career,
            CareerVersion = stale.Service.Get("os_sr_lgcar", Career).RowVersion,
            RoomId = Room, RoomVersion = stale.Service.Get("os_sr_loc", Room).RowVersion
        };
        try
        {
            stale.Service.Transaction(() => stale.Store.RecordNonConfirmedOutcome(staleOutcome));
            throw new Exception("Expected reference version conflict");
        }
        catch (FaultException<OrganizationServiceFault> error) when (error.Detail.Message == "ROW_VERSION_CONFLICT") { }
        Check(stale.CandidateState().Status == ActionRequest.Waiting &&
            stale.Service.Count("os_sr_oprc") == 1 && stale.Service.Count("os_sr_csh") == 0 &&
            !stale.Service.Get("os_sr_cand", Candidate).Contains("os_sr_cand_bkfenc") &&
            stale.Service.Get("os_sr_intv", staleOutcome.IntentId)
                .GetAttributeValue<OptionSetValue>("os_sr_intv_bkst")?.Value ==
                StateValue(BookingPersistenceState.Requested),
            "stale non-confirmed reference rolls back fences and leaves reconciliation state unchanged");

        var noCvIdentity = new Fixture(allowLegacyOutcomes: false);
        var cvRequest = Request(Guid.NewGuid());
        noCvIdentity.Store.BeginOrRead(cvRequest);
        var cvOutcome = NonConfirmedOutcome(noCvIdentity, Guid.NewGuid(), cvRequest,
            BookingPersistenceState.ReconciliationRequired, "SYNTHETIC");
        cvOutcome.Mode = BookingMode.Offline;
        cvOutcome.CandidateRowVersion = cvRequest.ExpectedCandidateRowVersion;
        cvOutcome.ReferenceVersions = new BookingReferenceVersions
        {
            TaId = Ta, TaVersion = noCvIdentity.Service.Get("os_sr_ta", Ta).RowVersion,
            CareerId = Career, CareerVersion = noCvIdentity.Service.Get("os_sr_lgcar", Career).RowVersion,
            RoomId = Room, RoomVersion = noCvIdentity.Service.Get("os_sr_loc", Room).RowVersion
        };
        Reject(() => noCvIdentity.Service.Transaction(() =>
            noCvIdentity.Store.RecordNonConfirmedOutcome(cvOutcome)),
            "BOOKING_REFERENCE_FENCE_BINDING_INVALID");
        Check(noCvIdentity.Service.Count("os_sr_oprc") == 1 &&
            !noCvIdentity.Service.Get("os_sr_cand", Candidate).Contains("os_sr_cand_bkfenc"),
            "missing external CV identity rejects without terminal writes");
    }

    private static void ForgedOutcomeRejected()
    {
        var fixture = new Fixture();
        var request = Request(Guid.NewGuid());
        fixture.Store.BeginOrRead(request);
        fixture.Store.TryBeginProviderAttempt(ProviderClaim(fixture, request));
        fixture.Store.RecordExternalEvent(request.OperationId, "synthetic-event");
        var outcome = Outcome(fixture, request);
        outcome.ActorId = Guid.NewGuid();
        Reject(() => fixture.Store.TryCommitConfirmedOutcome(Guid.NewGuid(), outcome),
            "UNTRUSTED_BOOKING_OUTCOME");
        outcome = Outcome(fixture, request);
        outcome.ScopeId = Guid.NewGuid();
        Reject(() => fixture.Store.TryCommitConfirmedOutcome(Guid.NewGuid(), outcome),
            "UNTRUSTED_BOOKING_OUTCOME");
        outcome = Outcome(fixture, request);
        outcome.RequestFingerprint = new string('0', 64);
        Reject(() => fixture.Store.TryCommitConfirmedOutcome(Guid.NewGuid(), outcome),
            "UNTRUSTED_BOOKING_OUTCOME");
        outcome = Outcome(fixture, request);
        outcome.RequestReceiptCorrelationId = Guid.NewGuid();
        Reject(() => fixture.Store.TryCommitConfirmedOutcome(Guid.NewGuid(), outcome),
            "UNTRUSTED_BOOKING_OUTCOME");
        Check(fixture.CandidateState().Status == ActionRequest.Waiting &&
            fixture.Service.Count("os_sr_csh") == 0,
            "outcome actor, scope, fingerprint, and request receipt must bind to persisted intent");
    }

    private static void ForgedNonConfirmedOutcomeRejected()
    {
        var fixture = new Fixture();
        var request = Request(Guid.NewGuid());
        fixture.Store.BeginOrRead(request);
        fixture.Store.TryBeginProviderAttempt(ProviderClaim(fixture, request));
        var forged = NonConfirmedOutcome(fixture, Guid.NewGuid(), request,
            BookingPersistenceState.Failed, "PROVIDER_REJECTED");
        forged.ActorId = Guid.NewGuid();
        Reject(() => fixture.Store.RecordNonConfirmedOutcome(forged),
            "UNTRUSTED_BOOKING_OUTCOME");
        Check(fixture.Service.Count("os_sr_oprc") == 1 &&
            fixture.Service.GetByValue("os_sr_intv", "os_sr_intv_idem", request.OperationId.ToString("D"))
                .GetAttributeValue<OptionSetValue>("os_sr_intv_bkst")?.Value ==
                StateValue(BookingPersistenceState.ProviderAttemptStarted),
            "fabricated non-confirmed outcome has no durable effect");
    }

    private static void ConfirmedOutcomeIsAtomicAndReplayable()
    {
        var fixture = new Fixture();
        var request = Request(Guid.NewGuid());
        fixture.Store.BeginOrRead(request);
        fixture.Store.TryBeginProviderAttempt(ProviderClaim(fixture, request));
        fixture.Store.RecordExternalEvent(request.OperationId, "synthetic-event");
        var outcomeId = Guid.NewGuid();
        var outcome = Outcome(fixture, request);
        var committed = fixture.Store.TryCommitConfirmedOutcome(outcomeId, outcome);
        var replay = fixture.Store.TryCommitConfirmedOutcome(outcomeId, outcome);
        Check(committed.CandidateTransitionCommitted && replay.Replay,
            "confirmed outcome commits once and terminal replay returns receipt");
        var state = fixture.Service.Get("os_sr_intv", committed.ScheduleId)
            .GetAttributeValue<OptionSetValue>("os_sr_intv_bkst")?.Value;
        var details = $"{fixture.CandidateState().Status}/{state}/{fixture.Service.Count("os_sr_csh")}/{fixture.Service.Count("os_sr_oprc")}";
        Check(fixture.CandidateState().Status == ActionRequest.Scheduled &&
            state == StateValue(BookingPersistenceState.Confirmed) &&
            fixture.Service.Count("os_sr_csh") == 1 &&
            fixture.Service.Count("os_sr_oprc") == 2,
            "schedule, Candidate, history, and receipt commit as one outcome: " + details);
        var requestReplay = fixture.Store.BeginOrRead(request);
        Check(requestReplay.Replay && requestReplay.CandidateTransitionCommitted,
            "original intent GUID replays after terminal commit");
    }

    private static void TerminalOutcomeExpectedVersion()
    {
        foreach (var mode in new[] { BookingMode.Online, BookingMode.Offline })
        {
            var fixture = new Fixture();
            var request = Request(Guid.NewGuid());
            request.Mode = mode;
            fixture.Store.BeginOrRead(request);
            fixture.Store.TryBeginProviderAttempt(ProviderClaim(fixture, request));
            fixture.Store.RecordExternalEvent(request.OperationId, "synthetic-event");
            var outcome = Outcome(fixture, request);
            var outcomeId = Guid.NewGuid();
            var originalId = outcome.IntentId;
            var originalVersion = outcome.IntentRowVersion;
            outcome.IntentId = Guid.NewGuid();
            Reject(() => fixture.Store.TryCommitConfirmedOutcome(outcomeId, outcome),
                "UNTRUSTED_BOOKING_OUTCOME");
            outcome.IntentId = originalId;
            outcome.IntentRowVersion = "stale";
            Reject(() => fixture.Store.TryCommitConfirmedOutcome(outcomeId, outcome),
                "BOOKING_INTENT_VERSION_CONFLICT");
            outcome.IntentRowVersion = originalVersion;
            fixture.Service.Transaction(() => fixture.Store.TryCommitConfirmedOutcome(outcomeId, outcome));
            Check(fixture.CandidateState().Status == ActionRequest.Scheduled &&
                fixture.Service.Count("os_sr_csh") == 1 && fixture.Service.Count("os_sr_oprc") == 2,
                mode + " terminal commit persists Candidate, history and receipt");
            Check(fixture.Store.TryCommitConfirmedOutcome(outcomeId, outcome).Replay,
                mode + " terminal replay uses original expected version");
            outcome.IntentRowVersion = "changed";
            Reject(() => fixture.Store.TryCommitConfirmedOutcome(outcomeId, outcome),
                "CORRELATION_CONFLICT");
            Check(fixture.Service.Count("os_sr_csh") == 1 && fixture.Service.Count("os_sr_oprc") == 2,
                mode + " replay adds no writes");
        }

        static void ReferenceFenceTransactions()
        {
            foreach (var mode in new[] { BookingMode.Online, BookingMode.Offline })
            {
                var fixture = new Fixture();
                var request = Request(Guid.NewGuid());
                request.Mode = mode;
                fixture.Store.BeginOrRead(request);
                fixture.Store.TryBeginProviderAttempt(ProviderClaim(fixture, request));
                fixture.Store.RecordExternalEvent(request.OperationId, "synthetic-event");
                var outcome = FencedOutcome(fixture, request);
                var outcomeId = Guid.NewGuid();
                var blocked = new List<string>();
                fixture.Service.AfterConditionalUpdate = target =>
                {
                    if (!target.Attributes.Keys.Any(k => k.EndsWith("_bkfenc"))) return;
                    try { fixture.Service.IndependentUpdate(target.LogicalName, target.Id); }
                    catch (InvalidOperationException error) when (error.Message == "SYNTHETIC_ROW_LOCKED")
                    {
                        blocked.Add(target.LogicalName);
                    }
                };
                fixture.Service.Transaction(() => fixture.Store.TryCommitConfirmedOutcome(outcomeId, outcome));
                Check(fixture.CandidateState().Status == ActionRequest.Scheduled &&
                    fixture.Service.Count("os_sr_csh") == 1 && fixture.Service.Count("os_sr_oprc") == 2 &&
                    fixture.Service.Get("os_sr_intv", outcome.IntentId)
                        .GetAttributeValue<OptionSetValue>("os_sr_intv_bkst")?.Value ==
                        StateValue(BookingPersistenceState.Confirmed) &&
                    fixture.Service.Get("os_sr_ta", Ta).Contains("os_sr_ta_bkfenc") &&
                    fixture.Service.Get("os_sr_lgcar", Career).Contains("os_sr_lgcar_bkfenc") &&
                    fixture.Service.Get("os_sr_cand", Candidate).Contains("os_sr_cand_bkfenc") &&
                    (mode == BookingMode.Online || fixture.Service.Get("os_sr_loc", Room).Contains("os_sr_loc_bkfenc")),
                    mode + " fenced outcome writes Candidate, schedule, history and receipt");
                Check(blocked.SequenceEqual(mode == BookingMode.Online
                    ? new[] { "os_sr_cand", "os_sr_lgcar", "os_sr_ta" }
                    : new[] { "os_sr_cand", "os_sr_lgcar", "os_sr_loc", "os_sr_ta" }),
                    mode + " competing updates are serialized in deterministic fence order");
                Check(fixture.Store.TryCommitConfirmedOutcome(outcomeId, outcome).Replay,
                    mode + " exact fenced receipt replays");
                if (mode == BookingMode.Online)
                {
                    outcome.ReferenceVersions!.RoomVersion = "";
                    Reject(() => fixture.Store.TryCommitConfirmedOutcome(outcomeId, outcome),
                        "CORRELATION_CONFLICT");
                    outcome.ReferenceVersions.RoomVersion = null;
                }
                outcome.ReferenceVersions!.CvUrl = "https://example.invalid/other";
                Reject(() => fixture.Store.TryCommitConfirmedOutcome(outcomeId, outcome),
                    "CORRELATION_CONFLICT");
                outcome.ReferenceVersions.CvUrl = "https://example.invalid/synthetic-cv";
                outcome.ReferenceVersions!.TaVersion = "changed";
                Reject(() => fixture.Store.TryCommitConfirmedOutcome(outcomeId, outcome),
                    "CORRELATION_CONFLICT");
            }

            foreach (var table in new[] { "os_sr_cand", "os_sr_lgcar", "os_sr_loc", "os_sr_ta" })
            {
                var fixture = new Fixture();
                var request = Request(Guid.NewGuid());
                fixture.Store.BeginOrRead(request);
                fixture.Store.TryBeginProviderAttempt(ProviderClaim(fixture, request));
                fixture.Store.RecordExternalEvent(request.OperationId, "synthetic-event");
                var outcome = FencedOutcome(fixture, request);
                fixture.Service.BeforeConditionalUpdate = target =>
                {
                    if (target.LogicalName != table || !target.Attributes.Keys.Any(k => k.EndsWith("_bkfenc"))) return;
                    fixture.Service.BeforeConditionalUpdate = null;
                    fixture.Service.IndependentUpdate(table, target.Id);
                };
                try
                {
                    fixture.Service.Transaction(() => fixture.Store.TryCommitConfirmedOutcome(Guid.NewGuid(), outcome));
                    throw new Exception("Expected reference conflict");
                }
                catch (FaultException<OrganizationServiceFault>) { }
                var id = table == "os_sr_cand" ? Candidate : table == "os_sr_lgcar" ? Career :
                    table == "os_sr_loc" ? Room : Ta;
                Check((table == "os_sr_cand"
                    ? fixture.Service.Get(table, id).GetAttributeValue<string>("os_sr_cand_cvurl") == "https://example.invalid/changed-cv"
                    : fixture.Service.Get(table, id).GetAttributeValue<string>("synthetic_external") == "changed") &&
                    fixture.CandidateState().Status == ActionRequest.Waiting &&
                    !fixture.Service.Get("os_sr_cand", Candidate).Contains("os_sr_cand_bkfenc") &&
                    !fixture.Service.Get("os_sr_lgcar", Career).Contains("os_sr_lgcar_bkfenc") &&
                    !fixture.Service.Get("os_sr_loc", Room).Contains("os_sr_loc_bkfenc") &&
                    !fixture.Service.Get("os_sr_ta", Ta).Contains("os_sr_ta_bkfenc") &&
                    fixture.Service.Get("os_sr_intv", outcome.IntentId)
                        .GetAttributeValue<OptionSetValue>("os_sr_intv_bkst")?.Value ==
                        StateValue(BookingPersistenceState.ExternalCreated) &&
                    fixture.Service.Count("os_sr_csh") == 0 && fixture.Service.Count("os_sr_oprc") == 1,
                    table + " competing commit survives terminal rollback");
            }

            var unsupported = new Fixture();
            var unsupportedRequest = Request(Guid.NewGuid());
            unsupported.Store.BeginOrRead(unsupportedRequest);
            unsupported.Store.TryBeginProviderAttempt(ProviderClaim(unsupported, unsupportedRequest));
            unsupported.Store.RecordExternalEvent(unsupportedRequest.OperationId, "synthetic-event");
            var unsupportedOutcome = FencedOutcome(unsupported, unsupportedRequest);
            unsupported.Service.UnsupportedFenceTable = "os_sr_loc";
            Reject(() => unsupported.Service.Transaction(() =>
                    unsupported.Store.TryCommitConfirmedOutcome(Guid.NewGuid(), unsupportedOutcome)),
                    "BOOKING_REFERENCE_FENCE_UNAVAILABLE");
            Check(!unsupported.Service.Get("os_sr_cand", Candidate).Contains("os_sr_cand_bkfenc") &&
                    !unsupported.Service.Get("os_sr_lgcar", Career).Contains("os_sr_lgcar_bkfenc") &&
                    unsupported.CandidateState().Status == ActionRequest.Waiting &&
                    unsupported.Service.Count("os_sr_oprc") == 1,
                    "unsupported metadata rolls back previously acquired fences");
            unsupported.Service.UnsupportedFenceTable = null;
            unsupportedOutcome.ReferenceVersions!.CvUrl = "https://example.invalid/other";
            Reject(() => unsupported.Service.Transaction(() =>
                    unsupported.Store.TryCommitConfirmedOutcome(Guid.NewGuid(), unsupportedOutcome)),
                    "BOOKING_REFERENCE_FENCE_BINDING_INVALID");
            unsupportedOutcome.ReferenceVersions.CvUrl = "https://example.invalid/synthetic-cv";
            unsupportedOutcome.ReferenceVersions!.TaId = Guid.NewGuid();
            Reject(() => unsupported.Service.Transaction(() =>
                    unsupported.Store.TryCommitConfirmedOutcome(Guid.NewGuid(), unsupportedOutcome)),
                    "BOOKING_REFERENCE_FENCE_BINDING_INVALID");

            var noLegacy = new Fixture(allowLegacyOutcomes: false);
            var noLegacyRequest = Request(Guid.NewGuid());
            noLegacy.Store.BeginOrRead(noLegacyRequest);
            noLegacy.Store.TryBeginProviderAttempt(ProviderClaim(noLegacy, noLegacyRequest));
            noLegacy.Store.RecordExternalEvent(noLegacyRequest.OperationId, "synthetic-event");
            Reject(() => noLegacy.Service.Transaction(() =>
                    noLegacy.Store.TryCommitConfirmedOutcome(Guid.NewGuid(), Outcome(noLegacy, noLegacyRequest))),
                    "BOOKING_TERMINAL_FENCE_UNAVAILABLE");

            var synchronous = new Fixture();
            var synchronousRequest = Request(Guid.NewGuid());
            synchronous.Store.BeginOrRead(synchronousRequest);
            synchronous.Store.TryBeginProviderAttempt(ProviderClaim(synchronous, synchronousRequest));
            synchronous.Store.RecordExternalEvent(synchronousRequest.OperationId, "synthetic-event");
            var synchronousOutcome = FencedOutcome(synchronous, synchronousRequest);
            synchronous.Service.AfterConditionalUpdate = target =>
            {
                    if (target.LogicalName != "os_sr_cand" || !target.Contains("os_sr_cand_bkfenc")) return;
                    var row = synchronous.Service.Get("os_sr_cand", Candidate);
                    row["os_sr_cand_stat"] = new OptionSetValue(ActionRequest.Scheduled);
                    synchronous.Service.Update(row);
            };
            Reject(() => synchronous.Service.Transaction(() =>
                    synchronous.Store.TryCommitConfirmedOutcome(Guid.NewGuid(), synchronousOutcome)),
                    "BOOKING_REFERENCE_CHANGED");
            Check(synchronous.CandidateState().Status == ActionRequest.Waiting &&
                    synchronous.Service.Count("os_sr_csh") == 0 &&
                    synchronous.Service.Count("os_sr_oprc") == 1,
                    "same-transaction Candidate status drift rolls back");

            foreach (var cv in new[] { "", "http://example.invalid/cv", "https://user@example.invalid/cv" })
            {
                var invalid = new Fixture(allowLegacyOutcomes: false);
                var invalidRequest = Request(Guid.NewGuid());
                invalid.Store.BeginOrRead(invalidRequest);
                invalid.Store.TryBeginProviderAttempt(ProviderClaim(invalid, invalidRequest));
                invalid.Store.RecordExternalEvent(invalidRequest.OperationId, "synthetic-event");
                var invalidOutcome = FencedOutcome(invalid, invalidRequest);
                invalid.Resolver.CvUrl = cv;
                Reject(() => invalid.Service.Transaction(() =>
                    invalid.Store.TryCommitConfirmedOutcome(Guid.NewGuid(), invalidOutcome)),
                    "BOOKING_REFERENCE_BINDING_UNAVAILABLE");
                Check(invalid.Service.Count("os_sr_oprc") == 1 &&
                    !invalid.Service.Get("os_sr_cand", Candidate).Contains("os_sr_cand_bkfenc"),
                    "invalid CV URL does not acquire a fence");
            }

            var wrongCandidate = new Fixture(allowLegacyOutcomes: false);
            var wrongRequest = Request(Guid.NewGuid());
            wrongCandidate.Store.BeginOrRead(wrongRequest);
            wrongCandidate.Store.TryBeginProviderAttempt(ProviderClaim(wrongCandidate, wrongRequest));
            wrongCandidate.Store.RecordExternalEvent(wrongRequest.OperationId, "synthetic-event");
            var wrongOutcome = FencedOutcome(wrongCandidate, wrongRequest);
            wrongOutcome.CandidateId = Guid.NewGuid();
            Reject(() => wrongCandidate.Service.Transaction(() =>
                wrongCandidate.Store.TryCommitConfirmedOutcome(Guid.NewGuid(), wrongOutcome)),
                "UNTRUSTED_BOOKING_OUTCOME");
        }

        static BookingProviderOutcome FencedOutcome(Fixture fixture, BookingIntentRequest request)
        {
            var outcome = Outcome(fixture, request);
            outcome.ReferenceVersions = new BookingReferenceVersions
            {
                CvContract = "candidate-url-v1", CvUrl = "https://example.invalid/synthetic-cv",
                TaId = Ta, TaVersion = fixture.Service.Get("os_sr_ta", Ta).RowVersion,
                CareerId = Career, CareerVersion = fixture.Service.Get("os_sr_lgcar", Career).RowVersion,
                RoomId = request.Mode == BookingMode.Offline ? Room : null,
                RoomVersion = request.Mode == BookingMode.Offline ? fixture.Service.Get("os_sr_loc", Room).RowVersion : null
            };
            return outcome;
        }

        ReferenceFenceTransactions();

        static void IndependentWriterMatrix()
        {
            foreach (var mode in new[] { BookingMode.Online, BookingMode.Offline })
            foreach (var state in new[] { BookingPersistenceState.Confirmed, BookingPersistenceState.Failed,
                BookingPersistenceState.Indeterminate, BookingPersistenceState.ReconciliationRequired })
            foreach (var table in mode == BookingMode.Online
                ? new[] { "os_sr_cand", "os_sr_lgcar", "os_sr_ta" }
                : new[] { "os_sr_cand", "os_sr_lgcar", "os_sr_loc", "os_sr_ta" })
            foreach (var timing in new[] { "before", "commit", "rollback" })
            {
                var fixture = new Fixture(allowLegacyOutcomes: false);
                var request = Request(Guid.NewGuid());
                request.Mode = mode;
                fixture.Store.BeginOrRead(request);
                var reservation = new Entity("os_sr_bkrs", Guid.NewGuid())
                {
                    ["os_sr_bkrs_opid"] = request.OperationId.ToString("D"),
                    ["os_sr_bkrs_key"] = "synthetic-active"
                };
                fixture.Service.Create(reservation);
                var reservationVersion = reservation.RowVersion;
                var confirmed = state == BookingPersistenceState.Confirmed;
                if (confirmed)
                {
                    fixture.Store.TryBeginProviderAttempt(ProviderClaim(fixture, request));
                    fixture.Store.RecordExternalEvent(request.OperationId, "synthetic-event");
                }
                var reference = FencedOutcome(fixture, request);
                var nonConfirmed = NonConfirmedOutcome(fixture, Guid.NewGuid(), request, state, "SYNTHETIC");
                nonConfirmed.Mode = mode;
                nonConfirmed.CandidateRowVersion = request.ExpectedCandidateRowVersion;
                nonConfirmed.ReferenceVersions = reference.ReferenceVersions;
                var id = table == "os_sr_cand" ? Candidate : table == "os_sr_lgcar" ? Career :
                    table == "os_sr_loc" ? Room : Ta;
                var original = fixture.Service.Get(table, id).RowVersion;
                var dependencies = (mode == BookingMode.Online
                    ? new[] { ("os_sr_cand", Candidate), ("os_sr_lgcar", Career), ("os_sr_ta", Ta) }
                    : new[] { ("os_sr_cand", Candidate), ("os_sr_lgcar", Career), ("os_sr_loc", Room), ("os_sr_ta", Ta) });
                var originalVersions = dependencies.ToDictionary(item => item.Item1,
                    item => fixture.Service.Get(item.Item1, item.Item2).RowVersion);
                string? fenced = null;
                string? statusVersion = null;
                var fired = false;
                fixture.Service.BeforeConditionalUpdate = target =>
                {
                    if (timing != "before" || target.LogicalName != table ||
                        !target.Contains(table + "_bkfenc")) return;
                    fixture.Service.BeforeConditionalUpdate = null;
                    fired = true;
                    fixture.Service.IndependentUpdate(table, id);
                };
                fixture.Service.AfterConditionalUpdate = target =>
                {
                    if (target.LogicalName == "os_sr_cand" && target.Contains("os_sr_cand_stat"))
                        statusVersion = fixture.Service.Get("os_sr_cand", Candidate).RowVersion;
                    if (timing == "before" || target.LogicalName != table ||
                        !target.Contains(table + "_bkfenc")) return;
                    fired = true;
                    fenced = fixture.Service.Get(table, id).RowVersion;
                    fixture.Service.EnqueueIndependentUpdate(table, id);
                    Check(fixture.Service.PendingIndependentCount == 1, "writer waits after fence");
                };
                if (timing == "rollback") fixture.Service.FailOnReceiptAction = "RecordBookingOutcome";
                try
                {
                    fixture.Service.Transaction(() =>
                    {
                        if (confirmed) fixture.Store.TryCommitConfirmedOutcome(Guid.NewGuid(), reference);
                        else fixture.Store.RecordNonConfirmedOutcome(nonConfirmed);
                    });
                    if (timing != "commit") throw new Exception("Expected modeled conflict");
                }
                catch (FaultException<OrganizationServiceFault> error)
                    when (timing == "before" && error.Detail.Message == "ROW_VERSION_CONFLICT") { }
                catch (InvalidOperationException error)
                    when (timing == "rollback" && error.Message == "SYNTHETIC_RECEIPT_FAULT") { }
                var row = fixture.Service.Get(table, id);
                var committed = timing == "commit";
                Check(fired && fixture.Service.PendingIndependentCount == 0 &&
                    row.RowVersion != original &&
                    (table == "os_sr_cand"
                        ? row.GetAttributeValue<string>("os_sr_cand_cvurl") == "https://example.invalid/changed-cv"
                        : row.GetAttributeValue<string>("synthetic_external") == "changed") &&
                    row.Contains(table + "_bkfenc") == committed &&
                    dependencies.All(item =>
                    {
                        var dependency = fixture.Service.Get(item.Item1, item.Item2);
                        return dependency.Contains(item.Item1 + "_bkfenc") == committed &&
                            (committed || item.Item1 == table ||
                                dependency.RowVersion == originalVersions[item.Item1]);
                    }) &&
                    (timing == "before" || (fenced != original &&
                        (!committed || (confirmed && table == "os_sr_cand") ||
                            fixture.Service.LastIndependentBeforeVersion == fenced) &&
                        (!committed || !confirmed || table != "os_sr_cand" ||
                            (statusVersion != fenced && fixture.Service.LastIndependentBeforeVersion == statusVersion)) &&
                        fixture.Service.LastIndependentAfterVersion == row.RowVersion &&
                        (committed ? fixture.Service.LastIndependentSawFence : !fixture.Service.LastIndependentSawFence) &&
                        (!committed ? fixture.Service.LastIndependentBeforeVersion == original : true))) &&
                    fixture.CandidateState().Status == (committed && confirmed ? ActionRequest.Scheduled : ActionRequest.Waiting) &&
                    fixture.Service.Count("os_sr_csh") == (committed && confirmed ? 1 : 0) &&
                    fixture.Service.Count("os_sr_oprc") == (committed ? 2 : 1) &&
                    fixture.Service.Count("os_sr_bkrs") == 1 &&
                    fixture.Service.Get("os_sr_bkrs", reservation.Id).RowVersion == reservationVersion &&
                    fixture.Service.Get("os_sr_bkrs", reservation.Id)
                        .GetAttributeValue<string>("os_sr_bkrs_key") == "synthetic-active" &&
                    fixture.Service.Get("os_sr_intv", reference.IntentId)
                        .GetAttributeValue<OptionSetValue>("os_sr_intv_bkst")?.Value ==
                        StateValue(committed ? state : confirmed ? BookingPersistenceState.ExternalCreated :
                            BookingPersistenceState.Requested) &&
                    (mode == BookingMode.Offline || !fixture.Service.Get("os_sr_loc", Room).Contains("os_sr_loc_bkfenc")),
                    mode + " " + state + " " + table + " " + timing + " serialized and atomic");
            }
        }

        IndependentWriterMatrix();
        var raced = new Fixture();
        var racedRequest = Request(Guid.NewGuid());
        raced.Store.BeginOrRead(racedRequest);
        raced.Store.TryBeginProviderAttempt(ProviderClaim(raced, racedRequest));
        raced.Store.RecordExternalEvent(racedRequest.OperationId, "synthetic-event");
        var racedOutcome = Outcome(raced, racedRequest);
        raced.Service.AfterReceiptRead = () =>
        {
            var intent = raced.Service.Get("os_sr_intv", racedOutcome.IntentId);
            intent["os_sr_intv_lsync"] = DateTime.UtcNow;
            raced.Service.Update(intent);
        };
        try
        {
            raced.Service.Transaction(() =>
                raced.Store.TryCommitConfirmedOutcome(Guid.NewGuid(), racedOutcome));
            throw new Exception("Expected intent CAS conflict");
        }
        catch (FaultException<OrganizationServiceFault>) { }
        Check(raced.CandidateState().Status == ActionRequest.Waiting &&
            raced.Service.Count("os_sr_csh") == 0 && raced.Service.Count("os_sr_oprc") == 1,
            "intent change after validation causes CAS conflict and modeled rollback");

        var candidateRace = new Fixture();
        var candidateRequest = Request(Guid.NewGuid());
        candidateRace.Store.BeginOrRead(candidateRequest);
        candidateRace.Store.TryBeginProviderAttempt(ProviderClaim(candidateRace, candidateRequest));
        candidateRace.Store.RecordExternalEvent(candidateRequest.OperationId, "synthetic-event");
        var candidateOutcome = Outcome(candidateRace, candidateRequest);
        candidateRace.Service.BeforeConditionalUpdate = target =>
        {
            if (target.LogicalName != "os_sr_cand") return;
            var candidate = candidateRace.Service.Get("os_sr_cand", Candidate);
            candidate["synthetic_change"] = true;
            candidateRace.Service.Update(candidate);
        };
        try
        {
            candidateRace.Service.Transaction(() =>
                candidateRace.Store.TryCommitConfirmedOutcome(Guid.NewGuid(), candidateOutcome));
            throw new Exception("Expected Candidate CAS conflict");
        }
        catch (FaultException<OrganizationServiceFault>) { }
        Check(candidateRace.CandidateState().Status == ActionRequest.Waiting &&
            candidateRace.Service.Count("os_sr_csh") == 0 &&
            candidateRace.Service.Count("os_sr_oprc") == 1,
            "Candidate change after validation causes CAS conflict and modeled rollback");

        var failed = new Fixture();
        var failedRequest = Request(Guid.NewGuid());
        failed.Store.BeginOrRead(failedRequest);
        var nonConfirmed = NonConfirmedOutcome(failed, Guid.NewGuid(), failedRequest,
            BookingPersistenceState.Failed, "PROVIDER_REJECTED");
        var version = nonConfirmed.IntentRowVersion;
        nonConfirmed.IntentRowVersion = "stale";
        Reject(() => failed.Store.RecordNonConfirmedOutcome(nonConfirmed),
            "BOOKING_INTENT_VERSION_CONFLICT");
        nonConfirmed.IntentRowVersion = version;
        failed.Service.Transaction(() => failed.Store.RecordNonConfirmedOutcome(nonConfirmed));
        failed.Store.RecordNonConfirmedOutcome(nonConfirmed);
        nonConfirmed.IntentRowVersion = "changed";
        Reject(() => failed.Store.RecordNonConfirmedOutcome(nonConfirmed), "CORRELATION_CONFLICT");
        Check(failed.Service.Count("os_sr_oprc") == 2 && failed.Service.Count("os_sr_csh") == 0,
            "non-confirmed exact replay adds no receipt or history");
    }

    private static void VersionedProviderClaimMatchesPersistedIntent()
    {
        var fixture = new Fixture(integrationWriter: Guid.Parse(
            "10000000-0000-0000-0000-000000000006"));
        var request = Request(Guid.NewGuid());
        fixture.Store.BeginOrRead(request);
        var claim = ProviderClaim(fixture, request);
        Check(claim.ActorId == Actor && fixture.Store.TryBeginProviderAttempt(claim),
            "V2 provider claim permits a distinct bound writer and initiating actor");

        var invalid = new Fixture();
        request = Request(Guid.NewGuid());
        invalid.Store.BeginOrRead(request);
        claim = ProviderClaim(invalid, request);
        var altered = CopyClaim(claim);
        altered.ActorId = Guid.NewGuid();
        Reject(() => invalid.Store.TryBeginProviderAttempt(altered),
            "PROVIDER_ATTEMPT_BINDING_INVALID");
        altered = CopyClaim(claim);
        altered.CandidateRowVersion = "stale-candidate-version";
        Reject(() => invalid.Store.TryBeginProviderAttempt(altered),
            "PROVIDER_ATTEMPT_BINDING_INVALID");
        altered = CopyClaim(claim);
        altered.IntentRowVersion = "stale-intent-version";
        Reject(() => invalid.Store.TryBeginProviderAttempt(altered),
            "PROVIDER_ATTEMPT_BINDING_INVALID");
        altered = CopyClaim(claim);
        altered.RequestFingerprint = new string('0', 64);
        Reject(() => invalid.Store.TryBeginProviderAttempt(altered),
            "PROVIDER_ATTEMPT_BINDING_INVALID");
        altered = CopyClaim(claim);
        altered.RequestReceiptCorrelationId = Guid.NewGuid();
        Reject(() => invalid.Store.TryBeginProviderAttempt(altered),
            "PROVIDER_ATTEMPT_BINDING_INVALID");
        altered = CopyClaim(claim);
        altered.CareerId = Guid.NewGuid();
        Reject(() => invalid.Store.TryBeginProviderAttempt(altered),
            "PROVIDER_ATTEMPT_BINDING_INVALID");
        altered = CopyClaim(claim);
        altered.TaReferenceId = Guid.NewGuid();
        Reject(() => invalid.Store.TryBeginProviderAttempt(altered),
            "PROVIDER_ATTEMPT_BINDING_INVALID");
        altered = CopyClaim(claim);
        altered.RoomReferenceId = Guid.NewGuid();
        Reject(() => invalid.Store.TryBeginProviderAttempt(altered),
            "PROVIDER_ATTEMPT_BINDING_INVALID");
        altered = CopyClaim(claim);
        altered.ScopeId = Guid.NewGuid();
        Reject(() => invalid.Store.TryBeginProviderAttempt(altered),
            "PROVIDER_ATTEMPT_BINDING_INVALID");
        altered = CopyClaim(claim);
        altered.SelectedStartUtc = altered.SelectedStartUtc.AddMinutes(15);
        Reject(() => invalid.Store.TryBeginProviderAttempt(altered),
            "PROVIDER_ATTEMPT_BINDING_INVALID");
        Check(invalid.Service.GetByValue("os_sr_intv", "os_sr_intv_idem",
                request.OperationId.ToString("D"))
                .GetAttributeValue<OptionSetValue>("os_sr_intv_bkst")?.Value ==
                StateValue(BookingPersistenceState.Requested),
            "rejected V2 claim fields never persist provider-attempt state");
    }

    private static void TransactionFaultRollsBackModeledWrites()
    {
        var fixture = new Fixture();
        var request = Request(Guid.NewGuid());
        fixture.Store.BeginOrRead(request);
        fixture.Store.TryBeginProviderAttempt(ProviderClaim(fixture, request));
        fixture.Store.RecordExternalEvent(request.OperationId, "synthetic-event");
        fixture.Service.FailOnReceiptAction = "RecordBookingOutcome";

        try
        {
            fixture.Service.Transaction(() =>
                fixture.Store.TryCommitConfirmedOutcome(Guid.NewGuid(), Outcome(fixture, request)));
            throw new Exception("Expected injected receipt fault");
        }
        catch (InvalidOperationException error) when (error.Message == "SYNTHETIC_RECEIPT_FAULT") { }

        var intent = fixture.Service.GetByValue("os_sr_intv", "os_sr_intv_idem", request.OperationId.ToString("D"));
        Check(fixture.CandidateState().Status == ActionRequest.Waiting &&
            intent.GetAttributeValue<OptionSetValue>("os_sr_intv_bkst")?.Value ==
            StateValue(BookingPersistenceState.ExternalCreated) &&
            fixture.Service.Count("os_sr_csh") == 0 &&
            fixture.Service.Count("os_sr_oprc") == 1,
            "modeled transaction fault rolls back Candidate, schedule, history, and outcome receipt");
    }

    private static void ManualSchedulingRemainsSeparate()
    {
        Check(ActionRequest.IsSupportedAction(ActionRequest.ManualScheduleAction) &&
            ActionRequest.IsScheduleConfirmation(ActionRequest.ManualScheduleAction),
            "existing manual scheduling action remains supported");
        Check(!ActionRequest.IsSupportedAction("RequestRound1Booking") &&
            !ActionRequest.IsSupportedAction("RecordBookingOutcome"),
            "new booking persistence operations are not registered as Candidate Core actions");
    }

    private static BookingIntentRequest Request(Guid operationId) => new()
    {
        OperationId = operationId,
        CandidateId = Candidate,
        ExpectedCandidateRowVersion = "1",
        ExpectedCandidateStatus = ActionRequest.Waiting,
        Mode = BookingMode.Offline,
        StartUtc = new DateTime(2026, 12, 10, 2, 0, 0, DateTimeKind.Utc),
        EndUtc = new DateTime(2026, 12, 10, 3, 0, 0, DateTimeKind.Utc)
    };

    private static BookingProviderOutcome Outcome(Fixture fixture, BookingIntentRequest request)
    {
        var intent = fixture.Service.GetByValue("os_sr_intv", "os_sr_intv_idem",
            request.OperationId.ToString("D"));
        return new BookingProviderOutcome
        {
            OperationId = request.OperationId,
            IntentId = intent.Id,
            IntentRowVersion = intent.RowVersion,
            CandidateId = request.CandidateId,
            ActorId = intent.GetAttributeValue<EntityReference>("ownerid")!.Id,
            ScopeId = fixture.Resolver.ScopeId,
            RequestFingerprint = intent.GetAttributeValue<string>("os_sr_intv_bkhsh")!,
            RequestReceiptCorrelationId = request.OperationId,
            EventId = intent.GetAttributeValue<string>("os_sr_intv_evt") ?? "synthetic-event",
            CandidateRowVersion = request.ExpectedCandidateRowVersion,
            Mode = request.Mode
        };
    }

    private static BookingNonConfirmedOutcome NonConfirmedOutcome(Fixture fixture,
        Guid outcomeCorrelationId, BookingIntentRequest request, BookingPersistenceState state,
        string code)
    {
        var intent = fixture.Service.GetByValue("os_sr_intv", "os_sr_intv_idem",
            request.OperationId.ToString("D"));
        return new BookingNonConfirmedOutcome
        {
            OutcomeCorrelationId = outcomeCorrelationId,
            OperationId = request.OperationId,
            IntentId = intent.Id,
            IntentRowVersion = intent.RowVersion,
            CandidateId = request.CandidateId,
            ActorId = intent.GetAttributeValue<EntityReference>("ownerid")!.Id,
            ScopeId = fixture.Resolver.ScopeId,
            RequestFingerprint = intent.GetAttributeValue<string>("os_sr_intv_bkhsh")!,
            RequestReceiptCorrelationId = request.OperationId,
            EventId = intent.GetAttributeValue<string>("os_sr_intv_evt"),
            State = state,
            Code = code
        };
    }

    private static BookingProviderAttemptClaim ProviderClaim(
        Fixture fixture, BookingIntentRequest request)
    {
        var intent = fixture.Service.GetByValue("os_sr_intv", "os_sr_intv_idem",
            request.OperationId.ToString("D"));
        return new BookingProviderAttemptClaim
        {
            OperationId = request.OperationId,
            CandidateId = request.CandidateId,
            ActorId = Actor,
            ScopeId = fixture.Resolver.ScopeId,
            CandidateRowVersion = fixture.CandidateState().RowVersion,
            IntentRowVersion = intent.RowVersion,
            RequestFingerprint = intent.GetAttributeValue<string>("os_sr_intv_bkhsh")!,
            RequestReceiptCorrelationId = request.OperationId,
            CareerId = fixture.Resolver.CareerId,
            TaReferenceId = fixture.Resolver.TaId,
            RoomReferenceId = request.Mode == BookingMode.Offline ? fixture.Resolver.RoomId : null,
            Mode = request.Mode,
            SelectedStartUtc = request.StartUtc,
            SelectedEndUtc = request.EndUtc
        };
    }

    private static BookingProviderAttemptClaim CopyClaim(BookingProviderAttemptClaim claim) => new()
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
        Mode = claim.Mode,
        SelectedStartUtc = claim.SelectedStartUtc,
        SelectedEndUtc = claim.SelectedEndUtc
    };

    private static int StateValue(BookingPersistenceState state) => (int)state + 10;

    private static void Reject(Action action, string expected)
    {
        try
        {
            action();
            throw new Exception("Expected rejection: " + expected);
        }
        catch (OperationError error)
        {
            Check(error.Message == expected, "rejected with " + expected);
        }
    }

    private static void Check(bool condition, string name)
    {
        if (!condition) throw new Exception("FAIL: " + name);
        assertions++;
    }

    private sealed class Fixture
    {
        public readonly FakeOrganizationService Service = new();
        private readonly Guid writer;
        public readonly FakeBookingContextResolver Resolver = new();
        private readonly BookingPersistenceSettings settings = new()
        {
            Enabled = true,
            AllowLegacyUnfencedOutcomes = true,
            SchemaApproved = true,
            ApiIdentityBound = true,
            AuthorizedIntegrationWriterId = Actor,
            OnlineModeValue = 1,
            OfflineModeValue = 2,
            StateValues = Enum.GetValues<BookingPersistenceState>()
                .ToDictionary(state => state, state => (int)state + 10)
        };

        public Fixture(Guid? integrationWriter = null, bool allowLegacyOutcomes = true)
        {
            writer = integrationWriter ?? Actor;
            settings.AuthorizedIntegrationWriterId = writer;
            settings.AllowLegacyUnfencedOutcomes = allowLegacyOutcomes;
            Service.Create(new Entity("os_sr_cand", Candidate)
            {
                ["os_sr_cand_stat"] = new OptionSetValue(ActionRequest.Waiting),
                ["os_sr_cand_cvurl"] = "https://example.invalid/synthetic-cv"
            });
            Service.Create(new Entity("os_sr_ta", Ta));
            Service.Create(new Entity("os_sr_loc", Room));
            Service.Create(new Entity("os_sr_lgcar", Career));
            Store = NewStore();
        }

        public BookingPersistenceStore Store { get; }
        public BookingPersistenceStore NewStore()
        {
            var context = PluginContextProxy.Create(Actor, writer);
            return new BookingPersistenceStore(Service, context,
                new FakeCoreStore(Service, context), settings, Resolver);
        }

        public DataverseBookingCapabilityGrantStore NewCapabilityGrantStore() =>
            new(Service, PluginContextProxy.Create(Actor, writer, 30),
                new BookingCapabilityGrantStoreSettings
                {
                    Enabled = true,
                    SchemaApproved = true,
                    UniqueCandidateKeyConfigured = true,
                    ApiIdentityBound = true,
                    AuthorizedWriterId = writer
                });

        public CandidateState CandidateState() =>
            new FakeCoreStore(Service, PluginContextProxy.Create(Actor, writer)).GetCandidate(Candidate);

        public void SetCandidateStatus(int status)
        {
            var candidate = Service.Get("os_sr_cand", Candidate);
            candidate["os_sr_cand_stat"] = new OptionSetValue(status);
            Service.Update(candidate);
        }
    }

    private sealed class FakeBookingContextResolver : IBookingContextResolver
    {
        public Guid CareerId { get; set; } = Career;
        public Guid TaId => Ta;
        public Guid RoomId => Room;
        public Guid? ScopeId { get; set; }
        public string CvUrl { get; set; } = "https://example.invalid/synthetic-cv";

        public BookingContext Resolve(IOrganizationService service, Guid candidateId, BookingMode mode) => new()
        {
            CandidateId = candidateId,
            CandidateEmail = "synthetic.candidate@example.invalid",
            CvUrl = CvUrl,
            CareerId = CareerId,
            CareerActive = true,
            TaId = Ta,
            TaActive = true,
            TaEmail = "synthetic.ta@example.invalid",
            RoomId = mode == BookingMode.Offline ? Room : null,
            RoomActive = mode == BookingMode.Offline,
            RoomEmail = mode == BookingMode.Offline ? "synthetic.room@example.invalid" : "",
            ScopeId = ScopeId
        };
    }

    private sealed class FakeCoreStore : IOperationStore
    {
        private readonly FakeOrganizationService service;
        private readonly IPluginExecutionContext context;

        public FakeCoreStore(FakeOrganizationService service, IPluginExecutionContext context)
        {
            this.service = service;
            this.context = context;
        }

        public void RequireTransaction()
        {
            if (!context.IsInTransaction || context.UserId != context.InitiatingUserId)
                throw new OperationError("UNSUPPORTED_EXECUTION_CONTEXT");
        }

        public Receipt? FindReceipt(Guid correlation) => null;
        public CandidateState GetCandidate(Guid id)
        {
            var row = service.Retrieve("os_sr_cand", id, new ColumnSet("os_sr_cand_stat"));
            return new CandidateState
            {
                Id = id,
                Status = row.GetAttributeValue<OptionSetValue>("os_sr_cand_stat")!.Value,
                RowVersion = row.RowVersion
            };
        }
        public Guid CreateCandidate(ActionRequest request) => throw new NotImplementedException();
        public string GetCreatedCandidateNumber(ActionRequest request, Guid id) => throw new NotImplementedException();
        public void UpdateCandidate(ActionRequest request, CandidateState candidate, int status) => throw new NotImplementedException();
        public Guid CreateCall(ActionRequest request, Guid candidateId) => throw new NotImplementedException();
        public Guid CreateHistory(ActionRequest request, Guid candidateId, int previous, int current) => throw new NotImplementedException();
        public InterviewScheduleState? GetCurrentRound1Schedule(Guid candidateId) => ReadSchedule(candidateId, ActionRequest.ScheduleActive);
        public InterviewScheduleState? GetProposedRound1Schedule(Guid candidateId) => ReadSchedule(candidateId, ActionRequest.ScheduleProposed);
        public InterviewScheduleState CreateRound1Schedule(ActionRequest request, Guid candidateId, int scheduleStatus) => throw new NotImplementedException();
        public InterviewScheduleState UpdateRound1Schedule(ActionRequest request, InterviewScheduleState schedule, int scheduleStatus) => throw new NotImplementedException();
        public void RecordRound1Result(ActionRequest request, InterviewScheduleState schedule, int result) => throw new NotImplementedException();
        public void CreateReceipt(ActionRequest request, ActionResult result) => throw new NotImplementedException();

        private InterviewScheduleState? ReadSchedule(Guid candidateId, int status)
        {
            var row = service.FindSchedule(candidateId, status);
            return row == null ? null : new InterviewScheduleState
            {
                Id = row.Id,
                CandidateId = candidateId,
                Status = status,
                RowVersion = row.RowVersion
            };
        }
    }

    private sealed class FakeOrganizationService : IOrganizationService
    {
        private readonly object gate = new();
        private readonly Dictionary<string, Dictionary<Guid, Entity>> rows = new(StringComparer.Ordinal);
        private long nextVersion;
        private Dictionary<string, Dictionary<Guid, Entity>>? transactionSnapshot;
        private readonly HashSet<(string, Guid)> transactionLocks = new();
        private readonly List<(string, Guid)> pendingIndependent = new();
        public int PendingIndependentCount => pendingIndependent.Count;
        public string? LastIndependentBeforeVersion { get; private set; }
        public string? LastIndependentAfterVersion { get; private set; }
        public bool LastIndependentSawFence { get; private set; }
        public Barrier? ClaimReadBarrier { get; set; }
        public Barrier? CapabilityReadBarrier { get; set; }
        public string? FailOnReceiptAction { get; set; }
        public string? UnsupportedFenceTable { get; set; }
        public Action? AfterReceiptRead { get; set; }
        public Action<Entity>? BeforeConditionalUpdate { get; set; }
        public Action<Entity>? AfterConditionalUpdate { get; set; }
        public Action<Entity>? AfterCreate { get; set; }
        public bool TransactionActive { get; private set; }

        public Guid Create(Entity entity)
        {
            lock (gate)
            {
                if (entity.LogicalName == "os_sr_oprc" &&
                    entity.GetAttributeValue<string>("os_sr_oprc_cact") == FailOnReceiptAction)
                    throw new InvalidOperationException("SYNTHETIC_RECEIPT_FAULT");
                if (entity.Id == Guid.Empty) entity.Id = Guid.NewGuid();
                if (!rows.TryGetValue(entity.LogicalName, out var table))
                    rows[entity.LogicalName] = table = new Dictionary<Guid, Entity>();
                if (table.ContainsKey(entity.Id)) throw new InvalidOperationException("SYNTHETIC_DUPLICATE_ID");
                if (entity.LogicalName == "os_sr_bkgr" && table.Values.Any(existing =>
                    existing.GetAttributeValue<EntityReference>("os_sr_bkgr_cand")?.Id ==
                    entity.GetAttributeValue<EntityReference>("os_sr_bkgr_cand")?.Id))
                    throw new FaultException<OrganizationServiceFault>(
                        new OrganizationServiceFault
                        {
                            ErrorCode = unchecked((int)0x80040237),
                            Message = "SYNTHETIC_UNIQUE_CANDIDATE_KEY"
                        });
                var created = Clone(entity);
                created.RowVersion = NextVersion();
                table.Add(created.Id, created);
                entity.RowVersion = created.RowVersion;
                AfterCreate?.Invoke(Clone(created));
                return created.Id;
            }
        }

        public void Update(Entity entity)
        {
            lock (gate)
            {
                if (!rows.TryGetValue(entity.LogicalName, out var table) ||
                    !table.TryGetValue(entity.Id, out var existing))
                    throw new InvalidOperationException("SYNTHETIC_ROW_NOT_FOUND");
                if (entity.RowVersion != existing.RowVersion)
                    throw ConcurrencyFault();
                foreach (var attribute in entity.Attributes) existing[attribute.Key] = attribute.Value;
                existing.RowVersion = NextVersion();
            }
        }

        public void Delete(string entityName, Guid id)
        {
            lock (gate) rows.GetValueOrDefault(entityName)?.Remove(id);
        }

        public void Associate(string entityName, Guid entityId, Relationship relationship,
            EntityReferenceCollection relatedEntities) => throw new NotSupportedException();

        public void Disassociate(string entityName, Guid entityId, Relationship relationship,
            EntityReferenceCollection relatedEntities) => throw new NotSupportedException();

        public Entity Retrieve(string entityName, Guid id, ColumnSet columnSet)
        {
            lock (gate)
            {
                var entity = Get(entityName, id);
                if (columnSet.AllColumns) return Clone(entity);
                var result = new Entity(entityName, id) { RowVersion = entity.RowVersion };
                foreach (var column in columnSet.Columns)
                    if (entity.Attributes.TryGetValue(column, out var value)) result[column] = value;
                return result;
            }
        }

        public OrganizationResponse Execute(OrganizationRequest request)
        {
            if (request is RetrieveEntityRequest metadataRequest)
            {
                var table = metadataRequest.LogicalName;
                var field = new StringAttributeMetadata { LogicalName = table + "_bkfenc" };
                typeof(AttributeMetadata).GetProperty("IsValidForUpdate")!.SetValue(field, true);
                typeof(StringAttributeMetadata).GetProperty("MaxLength")!.SetValue(field, 36);
                var metadata = new EntityMetadata { LogicalName = table };
                typeof(EntityMetadata).GetProperty("Attributes")!.SetValue(metadata, new AttributeMetadata[] { field });
                typeof(EntityMetadata).GetProperty("IsOptimisticConcurrencyEnabled")!.SetValue(metadata,
                    table != UnsupportedFenceTable);
                var response = new RetrieveEntityResponse();
                response.Results["EntityMetadata"] = metadata;
                return response;
            }
            if (request is UpdateRequest update)
            {
                if (update.ConcurrencyBehavior == ConcurrencyBehavior.IfRowVersionMatches)
                {
                    BeforeConditionalUpdate?.Invoke(update.Target);
                    Update(update.Target);
                    if (TransactionActive && update.Target.Attributes.Keys.Any(k => k.EndsWith("_bkfenc")))
                        transactionLocks.Add((update.Target.LogicalName, update.Target.Id));
                    AfterConditionalUpdate?.Invoke(update.Target);
                }
                else throw new InvalidOperationException("UNEXPECTED_CONCURRENCY_MODE");
                return new UpdateResponse();
            }
            throw new NotSupportedException(request.RequestName);
        }

        public EntityCollection RetrieveMultiple(QueryBase query)
        {
            var expression = (QueryExpression)query;
            Entity[] result;
            lock (gate)
            {
                result = rows.GetValueOrDefault(expression.EntityName)?.Values
                    .Where(entity => expression.Criteria.Conditions.All(condition =>
                        Matches(entity, condition)))
                    .Take(expression.TopCount ?? int.MaxValue)
                    .Select(Clone)
                    .ToArray() ?? Array.Empty<Entity>();
            }
            if (expression.EntityName == "os_sr_intv") ClaimReadBarrier?.SignalAndWait();
            if (expression.EntityName == "os_sr_bkgr") CapabilityReadBarrier?.SignalAndWait();
            if (expression.EntityName == "os_sr_oprc" && AfterReceiptRead != null)
            {
                var callback = AfterReceiptRead;
                AfterReceiptRead = null;
                callback();
            }
            return new EntityCollection(result);
        }

        private static bool Matches(Entity entity, ConditionExpression condition)
        {
            var exists = entity.Attributes.TryGetValue(condition.AttributeName, out var value);
            return condition.Operator switch
            {
                ConditionOperator.Equal => exists &&
                    (Equals(value, condition.Values[0]) ||
                    value is EntityReference reference && condition.Values[0] is Guid id &&
                    reference.Id == id),
                ConditionOperator.Null => !exists || value == null,
                ConditionOperator.GreaterThan => exists &&
                    Convert.ToDateTime(value, CultureInfo.InvariantCulture) >
                    Convert.ToDateTime(condition.Values[0], CultureInfo.InvariantCulture),
                ConditionOperator.LessThan => exists &&
                    Convert.ToDateTime(value, CultureInfo.InvariantCulture) <
                    Convert.ToDateTime(condition.Values[0], CultureInfo.InvariantCulture),
                _ => false
            };
        }

        public Entity Get(string logicalName, Guid id)
        {
            lock (gate)
                return rows.TryGetValue(logicalName, out var table) && table.TryGetValue(id, out var entity)
                    ? Clone(entity)
                    : throw new InvalidOperationException("SYNTHETIC_ROW_NOT_FOUND");
        }

        public Entity GetByValue(string logicalName, string attribute, object value)
        {
            lock (gate)
                return rows.GetValueOrDefault(logicalName)?.Values
                    .FirstOrDefault(row => row.Attributes.ContainsKey(attribute) &&
                        Equals(row.Attributes[attribute], value)) is Entity row
                    ? Clone(row)
                    : throw new InvalidOperationException("SYNTHETIC_ROW_NOT_FOUND");
        }

        public Entity? FindSchedule(Guid candidateId, int status)
        {
            lock (gate)
                return rows.GetValueOrDefault("os_sr_intv")?.Values.FirstOrDefault(row =>
                    row.GetAttributeValue<EntityReference>("os_sr_intv_cand")?.Id == candidateId &&
                    row.GetAttributeValue<OptionSetValue>("os_sr_intv_stat")?.Value == status) is Entity row
                    ? Clone(row) : null;
        }

        public Entity? FindScheduleByCandidate(Guid candidateId)
        {
            lock (gate)
                return rows.GetValueOrDefault("os_sr_intv")?.Values.FirstOrDefault(row =>
                    row.GetAttributeValue<EntityReference>("os_sr_intv_cand")?.Id == candidateId) is Entity row
                    ? Clone(row) : null;
        }

        public int Count(string logicalName)
        {
            lock (gate) return rows.GetValueOrDefault(logicalName)?.Count ?? 0;
        }

        public void Transaction(Action action)
        {
            if (TransactionActive) throw new InvalidOperationException("SYNTHETIC_NESTED_TRANSACTION");
            Dictionary<string, Dictionary<Guid, Entity>> snapshot;
            lock (gate)
                snapshot = rows.ToDictionary(table => table.Key,
                    table => table.Value.ToDictionary(row => row.Key, row => Clone(row.Value)), StringComparer.Ordinal);
            transactionSnapshot = snapshot;
            TransactionActive = true;
            try { action(); }
            catch
            {
                lock (gate) rows.Clear();
                lock (gate)
                    foreach (var table in snapshot) rows.Add(table.Key, table.Value);
                throw;
            }
            finally
            {
                TransactionActive = false;
                transactionSnapshot = null;
                transactionLocks.Clear();
                foreach (var pending in pendingIndependent)
                    IndependentUpdate(pending.Item1, pending.Item2);
                pendingIndependent.Clear();
            }
        }

        public void EnqueueIndependentUpdate(string table, Guid id)
        {
            if (!transactionLocks.Contains((table, id))) throw new InvalidOperationException("SYNTHETIC_ROW_NOT_LOCKED");
            pendingIndependent.Add((table, id));
        }

        public void IndependentUpdate(string table, Guid id)
        {
            if (transactionLocks.Contains((table, id))) throw new InvalidOperationException("SYNTHETIC_ROW_LOCKED");
            var row = Get(table, id);
            LastIndependentBeforeVersion = row.RowVersion;
            LastIndependentSawFence = row.Contains(table + "_bkfenc");
            if (table == "os_sr_cand") row["os_sr_cand_cvurl"] = "https://example.invalid/changed-cv";
            else row["synthetic_external"] = "changed";
            Update(row);
            LastIndependentAfterVersion = Get(table, id).RowVersion;
            if (TransactionActive)
            {
                if (transactionSnapshot == null) throw new InvalidOperationException("SYNTHETIC_TRANSACTION_REQUIRED");
                transactionSnapshot[table][id] = Get(table, id);
            }
        }

        private string NextVersion() => Interlocked.Increment(ref nextVersion).ToString();
        private static Entity Clone(Entity entity)
        {
            var clone = new Entity(entity.LogicalName, entity.Id) { RowVersion = entity.RowVersion };
            foreach (var attribute in entity.Attributes) clone[attribute.Key] = attribute.Value;
            return clone;
        }

        private static FaultException<OrganizationServiceFault> ConcurrencyFault() =>
            new(new OrganizationServiceFault { ErrorCode = unchecked((int)0x80060882), Message = "ROW_VERSION_CONFLICT" });
    }

    private class PluginContextProxy : DispatchProxy
    {
        private Guid actor;
        private Guid writer;
        private int stage;

        public static IPluginExecutionContext Create(Guid actor, Guid? writer = null, int stage = 0)
        {
            var context = DispatchProxy.Create<IPluginExecutionContext, PluginContextProxy>();
            var proxy = (PluginContextProxy)(object)context;
            proxy.actor = actor;
            proxy.writer = writer ?? actor;
            proxy.stage = stage;
            return context;
        }

        protected override object? Invoke(MethodInfo? targetMethod, object?[]? args)
        {
            if (targetMethod?.Name == "get_IsInTransaction") return true;
            if (targetMethod?.Name == "get_UserId") return writer;
            if (targetMethod?.Name == "get_InitiatingUserId") return actor;
            if (targetMethod?.Name == "get_Stage") return stage;
            var returnType = targetMethod?.ReturnType;
            return returnType == null || !returnType.IsValueType ? null : Activator.CreateInstance(returnType);
        }
    }
}
