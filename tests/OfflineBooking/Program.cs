using OfflineBooking;

var runner = new BookingScenarios();
return runner.Run();

sealed class BookingScenarios
{
    private static readonly DateTimeOffset Now =
        new(2026, 12, 3, 5, 0, 0, TimeSpan.Zero);
    private static readonly Guid CandidateId = Guid.Parse("10000000-0000-0000-0000-000000000001");
    private static readonly Guid ActorId = Guid.Parse("10000000-0000-0000-0000-000000000002");
    private static readonly Guid TaId = Guid.Parse("10000000-0000-0000-0000-000000000003");
    private static readonly Guid RoomId = Guid.Parse("10000000-0000-0000-0000-000000000004");

    private int passed;

    public int Run()
    {
        Scenario("Online confirms with TA and Candidate only", OnlineSuccess);
        Scenario("Offline confirms with TA, Candidate, and Room", OfflineSuccess);
        Scenario("Busy and Unknown fail closed", BusyAndUnknown);
        Scenario("45-minute slot requires complete quarter-hour evidence", FullQuarterHourCoverage);
        Scenario("stale and incomplete evidence fail closed", StaleAndIncompleteEvidence);
        Scenario("eligibility, authority, mode, version, and conflict gates", EligibilityGates);
        Scenario("room decline and no response require reconciliation", RoomOutcomes);
        Scenario("invitation readiness is mock-only and fail closed", InvitationReadinessGate);
        Scenario("timeout-after-create reconciles without duplicate create", TimeoutReconciliation);
        Scenario("replay is idempotent and changed fingerprint conflicts", ReplayAndConflict);
        Scenario("confirmation failure leaves Candidate unchanged for reconciliation", PersistenceReconciliation);

        Console.WriteLine($"Passed {passed} offline booking scenarios.");
        return 0;
    }

    private void Scenario(string name, Action test)
    {
        test();
        passed++;
        Console.WriteLine($"PASS {name}");
    }

    private static void OnlineSuccess()
    {
        var fixture = CreateFixture(InterviewMode.Online);
        var request = Request(fixture, InterviewMode.Online);

        var result = fixture.Orchestrator.Book(request, Now);
        Equal(BookingState.Confirmed, result.State, "Online state");
        Equal(CandidateWorkflowStatus.Round1Scheduled, fixture.Store.GetCandidate(CandidateId)!.Status,
            "Online Candidate status");
        Equal(2, fixture.Store.GetCandidate(CandidateId)!.Version, "Online Candidate version");
        Equal(1, fixture.Store.Schedules.Count, "Online schedule count");
        Equal(1, fixture.Store.Histories.Count, "Online history count");
        Equal(BookingState.Confirmed, fixture.Store.Receipts.Single().State, "Online receipt");
        var calendarEvent = fixture.Calendar.EventFor(request.CorrelationId)!;
        SequenceEqual(new[] { AttendeeRole.Candidate, AttendeeRole.Ta },
            calendarEvent.RequiredAttendees.OrderBy(role => role), "Online required attendees");
        Equal(0, calendarEvent.ResourceAttendees.Count, "Online room resources");
        Equal(0, calendarEvent.OptionalAttendees.Count, "Optional BSO attendees");
        Equal(3, fixture.Calendar.LastEvidence!.Observations.Count, "Online TA quarter coverage");
        Equal(1, fixture.Calendar.CreateAttemptCount, "Online event count");
    }

    private static void OfflineSuccess()
    {
        var fixture = CreateFixture(InterviewMode.Offline);
        var request = Request(fixture, InterviewMode.Offline);

        var result = fixture.Orchestrator.Book(request, Now);
        Equal(BookingState.Confirmed, result.State, "Offline state");
        var calendarEvent = fixture.Calendar.EventFor(request.CorrelationId)!;
        SequenceEqual(new[] { AttendeeRole.Candidate, AttendeeRole.Ta },
            calendarEvent.RequiredAttendees.OrderBy(role => role), "Offline required attendees");
        SequenceEqual(new[] { AttendeeRole.Room }, calendarEvent.ResourceAttendees,
            "Offline resource attendee");
        Equal(6, fixture.Calendar.LastEvidence!.Observations.Count, "Offline TA + Room coverage");
        Equal(1, fixture.Store.Schedules.Count, "Offline schedule count");
    }

    private static void BusyAndUnknown()
    {
        foreach (var state in new[] { AvailabilityState.Busy, AvailabilityState.Unknown })
        {
            var fixture = CreateFixture(InterviewMode.Online, taStates: [AvailabilityState.Free, state,
                AvailabilityState.Free]);
            var result = fixture.Orchestrator.Book(Request(fixture, InterviewMode.Online), Now);
            Equal(BookingState.Failed, result.State, $"{state} result");
            Equal(CandidateWorkflowStatus.WaitingManualScheduling,
                fixture.Store.GetCandidate(CandidateId)!.Status, $"{state} Candidate status");
            Equal(0, fixture.Calendar.CreateAttemptCount, $"{state} must not create");
            Equal(0, fixture.Store.Schedules.Count, $"{state} schedule count");
        }
    }

    private static void FullQuarterHourCoverage()
    {
        var fixture = CreateFixture(InterviewMode.Offline);
        var request = Request(fixture, InterviewMode.Offline);
        Equal(TimeSpan.FromMinutes(45), request.End - request.Start, "test duration");

        var result = fixture.Orchestrator.Book(request, Now);
        Equal(BookingState.Confirmed, result.State, "45-minute booking state");
        foreach (var resourceId in new[] { TaId, RoomId })
        {
            var quarters = fixture.Calendar.LastEvidence!.Observations
                .Where(item => item.ResourceId == resourceId)
                .OrderBy(item => item.Start)
                .ToArray();
            Equal(3, quarters.Length, "45-minute quarter count");
            Equal(request.Start, quarters[0].Start, "first quarter starts at request start");
            Equal(request.End, quarters[^1].End, "last quarter ends at request end");
            True(quarters.All(item => item.End - item.Start == TimeSpan.FromMinutes(15) &&
                item.State == AvailabilityState.Free), "all quarters must be strictly Free");
        }

        var partial = CreateFixture(InterviewMode.Online,
            taStates: [AvailabilityState.Free, AvailabilityState.Free]);
        var partialResult = partial.Orchestrator.Book(
            Request(partial, InterviewMode.Online), Now);
        Equal(BookingState.Failed, partialResult.State, "partial 45-minute evidence");
        Equal(0, partial.Calendar.CreateAttemptCount, "partial coverage must not create");
    }

    private static void StaleAndIncompleteEvidence()
    {
        foreach (var fixture in new[]
        {
            CreateFixture(InterviewMode.Online, observationAge: TimeSpan.FromMinutes(3)),
            CreateFixture(InterviewMode.Online, complete: false),
            CreateFixture(InterviewMode.Online, trusted: false)
        })
        {
            var result = fixture.Orchestrator.Book(Request(fixture, InterviewMode.Online), Now);
            Equal(BookingState.Failed, result.State, "untrusted evidence state");
            Equal(CandidateWorkflowStatus.WaitingManualScheduling,
                fixture.Store.GetCandidate(CandidateId)!.Status, "untrusted Candidate state");
            Equal(0, fixture.Calendar.CreateAttemptCount, "untrusted evidence create count");
        }
    }

    private static void EligibilityGates()
    {
        var unauthorized = CreateFixture(InterviewMode.Online, grantActor: false);
        Equal("BOOKING_NOT_AUTHORIZED",
            unauthorized.Orchestrator.Book(Request(unauthorized, InterviewMode.Online), Now).Code,
            "authorization");

        var inactiveTa = CreateFixture(InterviewMode.Online, taActive: false);
        Equal("TA_INACTIVE_OR_UNASSIGNED",
            inactiveTa.Orchestrator.Book(Request(inactiveTa, InterviewMode.Online), Now).Code,
            "active TA");

        var noCareer = CreateFixture(InterviewMode.Online, validCareer: false);
        Equal("LINKED_CAREER_INVALID",
            noCareer.Orchestrator.Book(Request(noCareer, InterviewMode.Online), Now).Code,
            "linked career");

        var noHttpsCv = CreateFixture(InterviewMode.Online, cvUrl: "http://example.invalid/synthetic");
        Equal("CV_URL_INVALID",
            noHttpsCv.Orchestrator.Book(Request(noHttpsCv, InterviewMode.Online), Now).Code,
            "HTTPS CV URL");

        var onlineWithRoom = CreateFixture(InterviewMode.Online);
        Equal("ONLINE_ROOM_NOT_ALLOWED",
            onlineWithRoom.Orchestrator.Book(
                Request(onlineWithRoom, InterviewMode.Online, locationId: RoomId), Now).Code,
            "Online room policy");

        var noRoom = CreateFixture(InterviewMode.Offline, locationActive: false);
        Equal("ROOM_INACTIVE_OR_MISSING",
            noRoom.Orchestrator.Book(Request(noRoom, InterviewMode.Offline), Now).Code,
            "Offline room policy");

        var staleVersion = CreateFixture(InterviewMode.Online, candidateVersion: 2);
        Equal("STALE_VERSION",
            staleVersion.Orchestrator.Book(Request(staleVersion, InterviewMode.Online), Now).Code,
            "expected version");

        var wrongStatus = CreateFixture(InterviewMode.Online,
            candidateStatus: CandidateWorkflowStatus.Other);
        Equal("CANDIDATE_NOT_WAITING_MANUAL_SCHEDULING",
            wrongStatus.Orchestrator.Book(Request(wrongStatus, InterviewMode.Online), Now).Code,
            "Candidate workflow status");

        var invalidZone = CreateFixture(InterviewMode.Online);
        var invalidZoneRequest = Request(invalidZone, InterviewMode.Online, timeZoneId: "UTC");
        Equal("BOOKING_REQUEST_INVALID",
            invalidZone.Orchestrator.Book(invalidZoneRequest, Now).Code, "approved timezone");

        var conflicting = CreateFixture(InterviewMode.Online);
        conflicting.Store.AddExistingSchedule(new BookingSchedule(CandidateId, Guid.NewGuid(),
            "synthetic-existing-schedule", InterviewMode.Online,
            Request(conflicting, InterviewMode.Online).Start,
            Request(conflicting, InterviewMode.Online).End));
        Equal("SCHEDULE_CONFLICT",
            conflicting.Orchestrator.Book(Request(conflicting, InterviewMode.Online), Now).Code,
            "conflicting schedule");
    }

    private static void RoomOutcomes()
    {
        foreach (var roomResponse in new[] { RoomResponse.Declined, RoomResponse.NoResponse })
        {
            var fixture = CreateFixture(InterviewMode.Offline, roomResponse: roomResponse);
            var result = fixture.Orchestrator.Book(Request(fixture, InterviewMode.Offline), Now);
            Equal(BookingState.ReconciliationRequired, result.State, $"{roomResponse} state");
            Equal(CandidateWorkflowStatus.WaitingManualScheduling,
                fixture.Store.GetCandidate(CandidateId)!.Status, $"{roomResponse} Candidate");
            Equal(0, fixture.Calendar.CandidateAttendeeAdds,
                $"{roomResponse} must not invite Candidate");
            Equal(0, fixture.Store.Schedules.Count, $"{roomResponse} schedule count");
            Equal(BookingState.ReconciliationRequired, fixture.Store.Receipts.Single().State,
                $"{roomResponse} receipt");
        }
    }

    private static void InvitationReadinessGate()
    {
        var fixture = CreateFixture(InterviewMode.Online,
            invitationReadiness: InvitationReadiness.Pending);
        var result = fixture.Orchestrator.Book(Request(fixture, InterviewMode.Online), Now);
        Equal(BookingState.ReconciliationRequired, result.State, "invitation readiness state");
        Equal(CandidateWorkflowStatus.WaitingManualScheduling,
            fixture.Store.GetCandidate(CandidateId)!.Status, "invitation readiness Candidate");
        Equal(0, fixture.Calendar.CandidateAttendeeAdds,
            "Candidate attendee is not added while readiness is unresolved");
        Equal(0, fixture.Store.Schedules.Count, "invitation readiness schedule count");
    }

    private static void TimeoutReconciliation()
    {
        var fixture = CreateFixture(InterviewMode.Online, timeoutAfterCreate: true);
        var request = Request(fixture, InterviewMode.Online);

        var first = fixture.Orchestrator.Book(request, Now);
        Equal(BookingState.Indeterminate, first.State, "timeout state");
        Equal(CandidateWorkflowStatus.WaitingManualScheduling,
            fixture.Store.GetCandidate(CandidateId)!.Status, "timeout Candidate");
        Equal(1, fixture.Calendar.EventCount, "event was created before timeout");
        Equal(1, fixture.Calendar.CreateAttemptCount, "timeout create attempt");

        fixture.Calendar.HideNextLookup(request.CorrelationId);
        var missingLookup = fixture.Orchestrator.Book(request, Now);
        Equal(BookingState.Indeterminate, missingLookup.State, "unresolved lookup state");
        Equal(1, fixture.Calendar.CreateAttemptCount, "no blind retry after lookup miss");
        Equal(CandidateWorkflowStatus.WaitingManualScheduling,
            fixture.Store.GetCandidate(CandidateId)!.Status, "lookup miss Candidate");

        var reconciled = fixture.Orchestrator.Book(request, Now);
        Equal(BookingState.Confirmed, reconciled.State, "correlated event recovery");
        Equal(1, fixture.Calendar.EventCount, "no duplicate event");
        Equal(1, fixture.Calendar.CreateAttemptCount, "no repeated create");
        Equal(1, fixture.Store.Schedules.Count, "reconciled schedule");
    }

    private static void ReplayAndConflict()
    {
        var fixture = CreateFixture(InterviewMode.Online);
        var request = Request(fixture, InterviewMode.Online);
        Equal(BookingState.Confirmed, fixture.Orchestrator.Book(request, Now).State,
            "initial booking");

        var replay = fixture.Orchestrator.Book(request, Now + TimeSpan.FromDays(10));
        Equal(BookingState.Confirmed, replay.State, "replay state");
        True(replay.Replayed, "exact request is marked replayed");
        Equal(1, fixture.Calendar.EventCount, "replay event count");
        Equal(1, fixture.Calendar.CreateAttemptCount, "replay create count");
        Equal(1, fixture.Calendar.CandidateAttendeeAdds, "replay invitation count");

        var changed = Request(fixture, InterviewMode.Online, expectedVersion: 2,
            correlationId: request.CorrelationId);
        Equal("IDEMPOTENCY_CONFLICT", fixture.Orchestrator.Book(changed, Now).Code,
            "changed fingerprint/version");
        var changedMode = Request(fixture, InterviewMode.Online, expectedVersion: 1,
            correlationId: request.CorrelationId, timeZoneId: "UTC");
        Equal("IDEMPOTENCY_CONFLICT", fixture.Orchestrator.Book(changedMode, Now).Code,
            "changed invalid request fingerprint");
        Equal(1, fixture.Calendar.EventCount, "conflict event count");
    }

    private static void PersistenceReconciliation()
    {
        var fixture = CreateFixture(InterviewMode.Offline);
        var request = Request(fixture, InterviewMode.Offline);
        fixture.Store.FailNextConfirmation();

        var failed = fixture.Orchestrator.Book(request, Now);
        Equal(BookingState.ReconciliationRequired, failed.State, "persistence failure state");
        Equal(CandidateWorkflowStatus.WaitingManualScheduling,
            fixture.Store.GetCandidate(CandidateId)!.Status, "persistence failure Candidate");
        Equal(0, fixture.Store.Schedules.Count, "persistence failure schedule");
        Equal(0, fixture.Store.Histories.Count, "persistence failure history");
        Equal(BookingState.ReconciliationRequired, fixture.Store.Receipts.Single().State,
            "persistence failure receipt");
        Equal(1, fixture.Calendar.EventCount, "external event remains for reconciliation");

        var competingRequest = Request(fixture, InterviewMode.Offline);
        Equal("SCHEDULE_CONFLICT", fixture.Orchestrator.Book(competingRequest, Now).Code,
            "outstanding intent reserves its interval");
        Equal(1, fixture.Calendar.EventCount, "conflicting intent must not create another event");
        Equal(1, fixture.Calendar.CandidateAttendeeAdds,
            "conflicting intent must not invite the Candidate");

        var reconciled = fixture.Orchestrator.Book(request, Now);
        Equal(BookingState.Confirmed, reconciled.State, "reconciled persistence state");
        Equal(1, fixture.Calendar.EventCount, "reconciliation must not duplicate event");
        Equal(1, fixture.Calendar.CreateAttemptCount, "reconciliation create attempts");
        Equal(1, fixture.Calendar.CandidateAttendeeAdds, "reconciliation attendee add");
        Equal(CandidateWorkflowStatus.Round1Scheduled,
            fixture.Store.GetCandidate(CandidateId)!.Status, "atomic confirmed Candidate");
        Equal(1, fixture.Store.Schedules.Count, "atomic confirmed schedule");
        Equal(1, fixture.Store.Histories.Count, "atomic confirmed history");
        Equal(BookingState.Confirmed, fixture.Store.Receipts.Single().State,
            "atomic confirmed receipt");
    }

    private static Fixture CreateFixture(
        InterviewMode mode,
        AvailabilityState[]? taStates = null,
        AvailabilityState[]? roomStates = null,
        TimeSpan? observationAge = null,
        bool trusted = true,
        bool complete = true,
        bool grantActor = true,
        bool taActive = true,
        bool validCareer = true,
        string cvUrl = "https://example.invalid/synthetic/cv",
        bool locationActive = true,
        int candidateVersion = 1,
        CandidateWorkflowStatus candidateStatus = CandidateWorkflowStatus.WaitingManualScheduling,
        RoomResponse roomResponse = RoomResponse.Accepted,
        InvitationReadiness invitationReadiness = InvitationReadiness.Ready,
        bool timeoutAfterCreate = false)
    {
        var store = new InMemoryBookingStore();
        store.AddCandidate(new CandidateRecord(CandidateId, candidateVersion, candidateStatus,
            TaId, taActive, validCareer, cvUrl, RoomId, locationActive));

        var authorization = new SyntheticBookingAuthorization();
        if (grantActor)
            authorization.Allow(ActorId, CandidateId);

        var available = new Dictionary<Guid, AvailabilityState[]>
        {
            [TaId] = taStates ?? [AvailabilityState.Free, AvailabilityState.Free, AvailabilityState.Free]
        };
        if (mode == InterviewMode.Offline)
            available[RoomId] = roomStates ??
                [AvailabilityState.Free, AvailabilityState.Free, AvailabilityState.Free];

        var calendar = new MockGraphProvider(available, observationAge, trusted, complete,
            roomResponse, invitationReadiness, timeoutAfterCreate);
        var policy = new BookingPolicy([TimeSpan.FromMinutes(45)], TimeSpan.FromMinutes(2));
        return new Fixture(store, calendar, new BookingOrchestrator(store, calendar, authorization, policy));
    }

    private static BookingRequest Request(
        Fixture fixture,
        InterviewMode mode,
        int expectedVersion = 1,
        Guid? locationId = null,
        string timeZoneId = BookingPolicy.ApprovedTimeZoneId,
        Guid? correlationId = null)
    {
        var start = new DateTimeOffset(2026, 12, 10, 9, 0, 0, TimeSpan.FromHours(7));
        return new BookingRequest(correlationId ?? Guid.NewGuid(), ActorId, CandidateId, expectedVersion, TaId,
            mode, mode == InterviewMode.Offline ? RoomId : locationId,
            start, start + TimeSpan.FromMinutes(45), timeZoneId);
    }

    private static void True(bool condition, string message)
    {
        if (!condition)
            throw new InvalidOperationException(message);
    }

    private static void Equal<T>(T expected, T actual, string message)
    {
        if (!EqualityComparer<T>.Default.Equals(expected, actual))
            throw new InvalidOperationException($"{message}: expected {expected}; got {actual}");
    }

    private static void SequenceEqual<T>(IEnumerable<T> expected, IEnumerable<T> actual, string message)
    {
        if (!expected.SequenceEqual(actual))
            throw new InvalidOperationException($"{message}: sequences differ");
    }

    private sealed record Fixture(
        InMemoryBookingStore Store,
        MockGraphProvider Calendar,
        BookingOrchestrator Orchestrator);
}
