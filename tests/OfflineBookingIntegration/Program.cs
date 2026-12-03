using System.Text.Json;
using BookingMode = OfflineBooking.InterviewMode;
using OfflineBooking;
using OfflineBookingIntegration;
using os_sr_avqg;

return new IntegrationScenarios().Run();

sealed class IntegrationScenarios
{
    private static readonly DateTimeOffset Now =
        new(2026, 12, 3, 5, 0, 0, TimeSpan.Zero);
    private static readonly DateOnly InterviewDate = new(2026, 12, 10);
    private static readonly Guid CandidateId = Guid.Parse("20000000-0000-0000-0000-000000000001");
    private static readonly Guid ActorId = Guid.Parse("20000000-0000-0000-0000-000000000002");
    private static readonly Guid TaId = Guid.Parse("20000000-0000-0000-0000-000000000003");
    private static readonly Guid RoomId = Guid.Parse("20000000-0000-0000-0000-000000000004");
    private static readonly Guid CorrelationId = Guid.Parse("20000000-0000-0000-0000-000000000005");

    private int passed;

    public int Run()
    {
        Scenario("Online: Graph TA-only selection through atomic booking", OnlineSuccess);
        Scenario("Offline: Graph TA and Room selection through atomic booking", OfflineSuccess);
        Scenario("changed Free/Busy between selection and create fails closed", ChangedCalendar);
        Scenario("busy, tentative, unknown, missing, wrong-calendar, and stale evidence reject", InvalidEvidence);
        Scenario("wrong slot, candidate version, and reference changes reject", SelectionBinding);
        Scenario("replay, fingerprint conflict, and timeout reconcile without duplicates", IdempotencyAndTimeout);
        Scenario("room decline and persistence failure reconcile safely", Reconciliation);
        Scenario("live availability remains off and manual scheduling remains present", ProductionGatesUnchanged);

        Console.WriteLine($"Passed {passed} integrated offline scenarios.");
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
        var fixture = CreateFixture(BookingMode.Online);
        AssertSelection(fixture, 1, "ta@example.invalid");

        var result = fixture.Orchestrator.Book(fixture.Selection.Request, Now);
        AssertConfirmed(fixture, result, BookingMode.Online);
        Equal(1, fixture.Provider.LastGraphRequest!.Schedules.Count, "Online checks only TA");
        Equal("ta@example.invalid", fixture.Provider.LastGraphRequest.Schedules[0],
            "Online schedule id is the selected TA reference");
        Equal(30, fixture.Provider.LastAvailabilityResult!.Slots.Count,
            "fresh evaluator returns the complete available slot list at recheck");
        PrintEndToEnd(fixture);
    }

    private static void OfflineSuccess()
    {
        var fixture = CreateFixture(BookingMode.Offline);
        AssertSelection(fixture, 2, "ta@example.invalid", "room@example.invalid");

        var result = fixture.Orchestrator.Book(fixture.Selection.Request, Now);
        AssertConfirmed(fixture, result, BookingMode.Offline);
        Equal(2, fixture.Provider.LastGraphRequest!.Schedules.Count, "Offline checks TA and Room");
        Equal("room@example.invalid", fixture.Provider.LastGraphRequest.Schedules[1],
            "Offline schedule includes the selected Room reference");
        PrintEndToEnd(fixture);
    }

    private static void ChangedCalendar()
    {
        var fixture = CreateFixture(BookingMode.Online);
        fixture.Provider.CurrentProviderResponse =
            GraphResponse(BookingMode.Online, taView: ViewWith(1, '2'));

        var result = fixture.Orchestrator.Book(fixture.Selection.Request, Now);
        Equal(BookingState.Failed, result.State, "changed calendar booking state");
        Equal("AVAILABILITY_NOT_VERIFIED_FREE", result.Code, "changed calendar rejection");
        Equal(1, fixture.Provider.RecheckCount, "selection is freshly re-evaluated");
        Equal(0, fixture.Provider.CreateAttemptCount, "changed calendar creates no event");
        Equal(0, fixture.Provider.EventCount, "changed calendar leaves no event");
        Equal(CandidateWorkflowStatus.WaitingManualScheduling,
            fixture.Store.GetCandidate(CandidateId)!.Status, "changed calendar leaves Candidate unchanged");
    }

    private static void InvalidEvidence()
    {
        var cases = new (string Name, Func<string> Response, TimeSpan? EvidenceAge)[]
        {
            ("busy", () => GraphResponse(BookingMode.Online, taView: ViewWith(1, '2')), null),
            ("tentative", () => GraphResponse(BookingMode.Online, taView: ViewWith(1, '1')), null),
            ("unknown", () => GraphResponse(BookingMode.Online, taView: ViewWith(1, '4')), null),
            ("missing calendar", () => "{\"value\":[]}", null),
            ("wrong calendar", () => GraphResponse(BookingMode.Online,
                taAddress: "other@example.invalid"), null),
            ("stale evidence", () => GraphResponse(BookingMode.Online),
                TimeSpan.FromMinutes(3))
        };

        foreach (var item in cases)
        {
            var fixture = CreateFixture(BookingMode.Online);
            fixture.Provider.CurrentProviderResponse = item.Response();
            if (item.EvidenceAge.HasValue)
                fixture.Provider.EvidenceAge = item.EvidenceAge.Value;

            var result = fixture.Orchestrator.Book(fixture.Selection.Request, Now);
            Equal(BookingState.Failed, result.State, item.Name + " state");
            Equal(0, fixture.Provider.CreateAttemptCount, item.Name + " does not create");
            Equal(0, fixture.Store.Schedules.Count, item.Name + " does not persist a Schedule");
        }

        var missingRoom = CreateFixture(BookingMode.Offline);
        missingRoom.Provider.CurrentProviderResponse = "{\"value\":[" +
            Calendar("ta@example.invalid", new string('0', 32)) + "]}";
        var missingRoomResult = missingRoom.Orchestrator.Book(missingRoom.Selection.Request, Now);
        Equal(BookingState.Failed, missingRoomResult.State, "missing Offline Room coverage");
        Equal(0, missingRoom.Provider.CreateAttemptCount, "missing Room coverage creates no event");
    }

    private static void SelectionBinding()
    {
        var wrongSlot = CreateFixture(BookingMode.Online);
        var original = wrongSlot.Selection.Request;
        var shifted = new BookingRequest(original.CorrelationId, original.ActorId,
            original.CandidateId, original.ExpectedVersion, original.TaId, original.Mode,
            original.LocationId, original.Start.AddMinutes(15), original.End.AddMinutes(15),
            original.TimeZoneId);
        var wrongSlotResult = wrongSlot.Orchestrator.Book(shifted, Now);
        Equal(BookingState.Failed, wrongSlotResult.State, "unselected slot state");
        Equal(0, wrongSlot.Provider.CreateAttemptCount, "unselected slot creates no event");

        var staleVersion = CreateFixture(BookingMode.Online);
        var staleRequest = WithRequest(staleVersion.Selection.Request, expectedVersion: 2);
        Equal("STALE_VERSION", staleVersion.Orchestrator.Book(staleRequest, Now).Code,
            "candidate version is bound to the selected slot");
        Equal(0, staleVersion.Provider.CreateAttemptCount, "stale version creates no event");

        var changedTa = CreateFixture(BookingMode.Online);
        var changedTaRequest = WithRequest(changedTa.Selection.Request, taId:
            Guid.Parse("20000000-0000-0000-0000-000000000099"));
        Equal("TA_INACTIVE_OR_UNASSIGNED",
            changedTa.Orchestrator.Book(changedTaRequest, Now).Code,
            "candidate TA reference is bound to the selected slot");
        Equal(0, changedTa.Provider.CreateAttemptCount, "changed TA creates no event");

        var changedRoom = CreateFixture(BookingMode.Offline);
        var changedRoomRequest = WithRequest(changedRoom.Selection.Request, locationId:
            Guid.Parse("20000000-0000-0000-0000-000000000098"));
        Equal("ROOM_INACTIVE_OR_MISSING",
            changedRoom.Orchestrator.Book(changedRoomRequest, Now).Code,
            "candidate Room reference is bound to the selected slot");
        Equal(0, changedRoom.Provider.CreateAttemptCount, "changed Room creates no event");
    }

    private static void IdempotencyAndTimeout()
    {
        var replay = CreateFixture(BookingMode.Online);
        var first = replay.Orchestrator.Book(replay.Selection.Request, Now);
        Equal(BookingState.Confirmed, first.State, "initial booking");
        var repeated = replay.Orchestrator.Book(replay.Selection.Request, Now.AddDays(1));
        Equal(BookingState.Confirmed, repeated.State, "exact replay state");
        True(repeated.Replayed, "exact replay is marked");
        Equal(1, replay.Provider.EventCount, "replay does not duplicate event");
        Equal("IDEMPOTENCY_CONFLICT",
            replay.Orchestrator.Book(WithRequest(replay.Selection.Request, expectedVersion: 2), Now).Code,
            "changed fingerprint is rejected");
        Equal(1, replay.Provider.CreateAttemptCount, "fingerprint conflict does not create");

        var timeout = CreateFixture(BookingMode.Online, timeoutAfterCreate: true);
        var uncertain = timeout.Orchestrator.Book(timeout.Selection.Request, Now);
        Equal(BookingState.Indeterminate, uncertain.State, "timeout-after-create is indeterminate");
        Equal(1, timeout.Provider.EventCount, "mock event exists before timeout");
        var reconciled = timeout.Orchestrator.Book(timeout.Selection.Request, Now);
        Equal(BookingState.Confirmed, reconciled.State, "correlated event reconciles");
        Equal(1, timeout.Provider.EventCount, "timeout reconciliation has no duplicate");
        Equal(1, timeout.Provider.CreateAttemptCount, "timeout reconciliation does not retry create");
        Equal(1, timeout.Provider.RecheckCount, "initial create is rechecked once");
    }

    private static void Reconciliation()
    {
        var declinedRoom = CreateFixture(BookingMode.Offline, roomResponse: RoomResponse.Declined);
        var decline = declinedRoom.Orchestrator.Book(declinedRoom.Selection.Request, Now);
        Equal(BookingState.ReconciliationRequired, decline.State, "declined Room requires reconciliation");
        Equal(0, declinedRoom.Provider.CandidateAttendeeAdds, "Candidate is not invited before Room acceptance");
        Equal(0, declinedRoom.Store.Schedules.Count, "declined Room has no Schedule");
        Equal(BookingState.ReconciliationRequired, declinedRoom.Store.Receipts.Single().State,
            "declined Room receipt records reconciliation");

        var persistence = CreateFixture(BookingMode.Offline);
        persistence.Store.FailNextConfirmation();
        var failed = persistence.Orchestrator.Book(persistence.Selection.Request, Now);
        Equal(BookingState.ReconciliationRequired, failed.State, "failed persistence requires reconciliation");
        Equal(CandidateWorkflowStatus.WaitingManualScheduling,
            persistence.Store.GetCandidate(CandidateId)!.Status, "failed persistence leaves Candidate unchanged");
        Equal(0, persistence.Store.Schedules.Count, "failed persistence is atomic");
        Equal(0, persistence.Store.Histories.Count, "failed persistence has no partial History");
        Equal(1, persistence.Provider.EventCount, "external mock event remains for reconciliation");

        var reconciled = persistence.Orchestrator.Book(persistence.Selection.Request, Now);
        Equal(BookingState.Confirmed, reconciled.State, "persistence retry reconciles same event");
        Equal(1, persistence.Provider.EventCount, "persistence reconciliation has no duplicate event");
        Equal(1, persistence.Provider.CreateAttemptCount, "persistence reconciliation does not recreate");
        Equal(1, persistence.Store.Schedules.Count, "reconciled Schedule");
        Equal(1, persistence.Store.Histories.Count, "reconciled History");
        Equal(BookingState.Confirmed, persistence.Store.Receipts.Single().State, "reconciled Receipt");

        var invitationPending = CreateFixture(BookingMode.Online,
            invitationReadiness: InvitationReadiness.Pending);
        var invitation = invitationPending.Orchestrator.Book(invitationPending.Selection.Request, Now);
        Equal(BookingState.ReconciliationRequired, invitation.State, "invitation readiness is fail closed");
        Equal(0, invitationPending.Provider.CandidateAttendeeAdds,
            "Candidate is not invited before readiness");
    }

    private static void ProductionGatesUnchanged()
    {
        var root = FindRepositoryRoot();
        var availability = File.ReadAllText(Path.Combine(root, "solutions", "CandidateCore",
            "AsyncRound1AvailabilityProvider.cs"));
        var operation = File.ReadAllText(Path.Combine(root, "solutions", "CandidateCore", "Operation.cs"));
        True(availability.Contains("public bool IsOperational => false;", StringComparison.Ordinal),
            "live availability remains disabled");
        True(operation.Contains("ManualScheduleAction = \"RecordManualRound1Schedule\"",
            StringComparison.Ordinal), "the separate manual scheduling action remains present");
    }

    private static Fixture CreateFixture(
        BookingMode mode,
        RoomResponse roomResponse = RoomResponse.Accepted,
        InvitationReadiness invitationReadiness = InvitationReadiness.Ready,
        bool timeoutAfterCreate = false)
    {
        var store = new InMemoryBookingStore();
        store.AddCandidate(new CandidateRecord(CandidateId, 1,
            CandidateWorkflowStatus.WaitingManualScheduling, TaId, true,
            true, "https://example.invalid/synthetic/cv", RoomId, true));

        var provider = new SyntheticGraphBookingProvider(Settings(), TaId,
            "ta@example.invalid", RoomId, "room@example.invalid",
            GraphResponse(mode), roomResponse: roomResponse,
            invitationReadiness: invitationReadiness,
            timeoutAfterCreate: timeoutAfterCreate);
        var options = provider.GetSelectableSlots(store.GetCandidate(CandidateId)!,
            ActorId, mode, CorrelationId, InterviewDate, 45, Now);
        Equal(30, options.Slots.Count, "the evaluator exposes 30 fully covered 45-minute starts");
        var selected = provider.Select(options, options.Slots[1]);
        var authorization = new SyntheticBookingAuthorization();
        authorization.Allow(ActorId, CandidateId);
        var policy = new BookingPolicy([TimeSpan.FromMinutes(45)], TimeSpan.FromMinutes(2));
        var orchestrator = new BookingOrchestrator(store, provider, authorization, policy);
        return new Fixture(store, provider, orchestrator, selected, options);
    }

    private static void AssertSelection(Fixture fixture, int calendarCount, params string[] calendars)
    {
        var request = fixture.Selection.Request;
        Equal(fixture.Options.CandidateId, request.CandidateId, "Candidate binding");
        Equal(fixture.Options.CandidateVersion, request.ExpectedVersion, "candidate version binding");
        Equal(fixture.Options.ActorId, request.ActorId, "actor binding");
        Equal(fixture.Options.TaId, request.TaId, "TA reference binding");
        Equal(fixture.Options.LocationId, request.LocationId, "Room reference binding");
        Equal(fixture.Options.Mode, request.Mode, "mode binding");
        Equal(fixture.Options.CorrelationId, request.CorrelationId, "correlation binding");
        Equal(fixture.Options.LocalDate, DateOnly.FromDateTime(request.Start.DateTime),
            "local date binding");
        Equal(fixture.Options.DurationMinutes,
            (int)(request.End - request.Start).TotalMinutes, "selected duration binding");
        Equal(fixture.Selection.EvaluatedSlot.StartUtc, request.Start.UtcDateTime,
            "selected start is the exact evaluator result");
        Equal(fixture.Selection.EvaluatedSlot.EndUtc, request.End.UtcDateTime,
            "selected end is the exact evaluator result");
        Equal(45, (int)(request.End - request.Start).TotalMinutes,
            "selected duration");
        Equal(BookingPolicy.ApprovedTimeZoneId, request.TimeZoneId, "selected timezone");
        True(request.Mode is BookingMode.Online or BookingMode.Offline,
            "booking mode is explicit");
        Equal(new DateTime(2026, 12, 10), request.Start.DateTime.Date,
            "selection binds the requested local date");
        Equal(9, request.Start.Hour, "selected slot starts at 09 local");
        Equal(15, request.Start.Minute, "selection is an actual 15-minute grid result");
        Equal(calendarCount, fixture.Selection.GraphRequest.Schedules.Count, "Graph request calendar count");
        Equal(15, fixture.Selection.GraphRequest.AvailabilityViewInterval, "Graph request interval");
        Equal("2026-12-10T09:00:00", fixture.Selection.GraphRequest.Start, "Graph request local start");
        Equal("2026-12-10T17:00:00", fixture.Selection.GraphRequest.End, "Graph request local end");
        Equal(AvailabilitySettings.TimeZoneId, fixture.Selection.GraphRequest.TimeZone,
            "Graph request timezone");
        SequenceEqual(calendars, fixture.Selection.GraphRequest.Schedules, "Graph request reference binding");
    }

    private static void AssertConfirmed(Fixture fixture, BookingResult result, BookingMode mode)
    {
        var request = fixture.Selection.Request;
        Equal(BookingState.Confirmed, result.State, "booking state");
        Equal(1, fixture.Provider.RecheckCount, "immediate pre-create availability recheck");
        SequenceEqual(new[] { "recheck", "create" }, fixture.Provider.Effects,
            "fresh evaluator recheck happens immediately before mock event creation");
        Equal(BookingState.Confirmed, fixture.Store.Receipts.Single().State, "confirmed receipt");
        var receipt = fixture.Store.Receipts.Single();
        Equal(request.CorrelationId, receipt.CorrelationId, "receipt correlation");
        Equal(request.Fingerprint(), receipt.Fingerprint, "receipt request fingerprint");
        Equal(1, fixture.Store.Schedules.Count, "atomic schedule count");
        var calendarEvent = fixture.Provider.EventFor(request.CorrelationId)!;
        var schedule = fixture.Store.Schedules.Single();
        Equal(CandidateId, schedule.CandidateId, "schedule Candidate binding");
        Equal(request.CorrelationId, schedule.CorrelationId, "schedule correlation");
        Equal(calendarEvent.Id, schedule.EventId, "schedule event binding");
        Equal(mode, schedule.Mode, "schedule mode binding");
        Equal(request.Start, schedule.Start, "schedule start binding");
        Equal(request.End, schedule.End, "schedule end binding");
        Equal(1, fixture.Store.Histories.Count, "atomic history count");
        var history = fixture.Store.Histories.Single();
        Equal(ActorId, history.ActorId, "history actor");
        Equal(request.CorrelationId, history.CorrelationId, "history correlation");
        Equal(CandidateWorkflowStatus.WaitingManualScheduling, history.PreviousStatus,
            "history previous status");
        Equal(CandidateWorkflowStatus.Round1Scheduled, history.NewStatus, "history new status");
        Equal(Now, history.RecordedAt, "history timestamp");
        Equal(2, fixture.Store.GetCandidate(CandidateId)!.Version, "Candidate version increments atomically");
        Equal(CandidateWorkflowStatus.Round1Scheduled,
            fixture.Store.GetCandidate(CandidateId)!.Status, "Candidate advances only after confirmation");

        Equal(CorrelationId, calendarEvent.TransactionId, "event carries the stable operation correlation");
        Equal(mode == BookingMode.Offline ? RoomResponse.Accepted : RoomResponse.NotRequired,
            calendarEvent.RoomResponse, "mock resource acceptance matches mode");
        Equal(InvitationReadiness.Ready, calendarEvent.InvitationReadiness,
            "mock invitation readiness is confirmed before Candidate invitation");
        Equal(mode == BookingMode.Offline ? 1 : 0, calendarEvent.ResourceAttendees.Count,
            "resource attendance follows the selected mode");
        SequenceEqual(new[] { AttendeeRole.Candidate, AttendeeRole.Ta }.OrderBy(role => role),
            calendarEvent.RequiredAttendees.OrderBy(role => role), "Candidate and TA are the only required attendees");
        Equal(0, calendarEvent.OptionalAttendees.Count, "no BSO is added as an attendee");
        True(calendarEvent.CandidateAdded, "Candidate invitation is added only after readiness");
        Equal(1, fixture.Provider.CreateAttemptCount, "one mock event creation");

        var observations = fixture.Provider.LastAvailabilityResult!;
        Equal(QueryState.Available, observations.State, "fresh Graph result remains available");
        Equal(30, fixture.Selection.AvailableSlotCount, "selection was chosen from evaluator output");
        var evidence = fixture.Provider.LastEvidence!;
        Equal(request.CorrelationId, evidence.CorrelationId, "availability evidence correlation");
        Equal(request.Start, evidence.Start, "availability evidence exact start");
        Equal(request.End, evidence.End, "availability evidence exact end");
        True(evidence.Trusted && evidence.Complete, "fresh evaluator evidence is complete");
        True(evidence.ObservedAt <= Now && evidence.ExpiresAt > Now, "availability evidence is fresh");
        var resources = mode == BookingMode.Offline ? new[] { TaId, RoomId } : new[] { TaId };
        Equal(resources.Length * 3, evidence.Observations.Count,
            "45-minute slots require three quarter-hours for each required resource");
        foreach (var resourceId in resources)
        {
            var intervals = evidence.Observations.Where(item => item.ResourceId == resourceId)
                .OrderBy(item => item.Start).ToArray();
            Equal(3, intervals.Length, "full quarter-hour count per resource");
            Equal(request.Start.ToUniversalTime(), intervals[0].Start, "coverage starts with selected slot");
            Equal(request.End.ToUniversalTime(), intervals[^1].End, "coverage reaches selected slot end");
            True(intervals.All(item => item.End - item.Start == TimeSpan.FromMinutes(15) &&
                item.State == AvailabilityState.Free), "every required interval is strictly free");
        }
    }

    private static void PrintEndToEnd(Fixture fixture)
    {
        var request = fixture.Selection.Request;
        Console.WriteLine($"E2E mode={request.Mode}; calendars={fixture.Selection.GraphRequest.Schedules.Count}; " +
            $"selectable={fixture.Selection.AvailableSlotCount}; selected={request.Start:yyyy-MM-dd HH:mm zzz}; " +
            $"duration={(int)(request.End - request.Start).TotalMinutes}m; rechecks={fixture.Provider.RecheckCount}; " +
            $"result=CONFIRMED; event={fixture.Provider.EventFor(request.CorrelationId)!.Id}");
    }

    private static BookingRequest WithRequest(
        BookingRequest request,
        int? expectedVersion = null,
        Guid? taId = null,
        Guid? locationId = null) =>
        new(request.CorrelationId, request.ActorId, request.CandidateId,
            expectedVersion ?? request.ExpectedVersion, taId ?? request.TaId, request.Mode,
            locationId ?? request.LocationId, request.Start, request.End, request.TimeZoneId);

    private static string GraphResponse(
        BookingMode mode,
        string? taView = null,
        string? roomView = null,
        string taAddress = "ta@example.invalid",
        string roomAddress = "room@example.invalid")
    {
        var calendars = new List<string>
        {
            Calendar(taAddress, taView ?? new string('0', 32))
        };
        if (mode == BookingMode.Offline)
            calendars.Add(Calendar(roomAddress, roomView ?? new string('0', 32)));
        return "{\"value\":[" + string.Join(",", calendars) + "]}";
    }

    private static string Calendar(string address, string view) =>
        JsonSerializer.Serialize(new
        {
            scheduleId = address,
            availabilityView = view,
            scheduleItems = Array.Empty<object>(),
            workingHours = new
            {
                daysOfWeek = new[] { "monday", "tuesday", "wednesday", "thursday", "friday" },
                startTime = "09:00:00",
                endTime = "17:00:00",
                timeZone = new { name = BookingPolicy.ApprovedTimeZoneId }
            }
        });

    private static string ViewWith(int index, char value) =>
        new string('0', index) + value + new string('0', 31 - index);

    private static AvailabilitySettings Settings() =>
        new(new[] { "example.invalid" },
            new[] { 30, 45, 60 },
            new Dictionary<DayOfWeek, DailyBusinessHours>
            {
                [DayOfWeek.Monday] = BusinessHours(),
                [DayOfWeek.Tuesday] = BusinessHours(),
                [DayOfWeek.Wednesday] = BusinessHours(),
                [DayOfWeek.Thursday] = BusinessHours(),
                [DayOfWeek.Friday] = BusinessHours()
            },
            0, 61, 10, Guid.Parse("20000000-0000-0000-0000-000000000006"), 25);

    private static DailyBusinessHours BusinessHours() =>
        new(TimeSpan.FromHours(9), TimeSpan.FromHours(17));

    private static string FindRepositoryRoot()
    {
        for (var directory = new DirectoryInfo(AppContext.BaseDirectory);
             directory is not null;
             directory = directory.Parent)
        {
            if (File.Exists(Path.Combine(directory.FullName, "solutions", "CandidateCore",
                "AsyncRound1AvailabilityProvider.cs")))
                return directory.FullName;
        }
        throw new DirectoryNotFoundException("Repository root not found.");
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
        SyntheticGraphBookingProvider Provider,
        BookingOrchestrator Orchestrator,
        BookingSlotSelection Selection,
        AvailabilityOptions Options);
}
