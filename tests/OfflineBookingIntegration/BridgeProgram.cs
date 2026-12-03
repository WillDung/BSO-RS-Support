using System.Globalization;
using System.Text.Json;
using OfflineBooking;
using OfflineBookingIntegration;
using os_sr_avqg;
using BookingMode = OfflineBooking.InterviewMode;

var now = new DateTimeOffset(2026, 12, 3, 5, 0, 0, TimeSpan.Zero);
Fixture? fixture = null;

while (Console.ReadLine() is { } line)
{
    try
    {
        using var request = JsonDocument.Parse(line);
        var command = request.RootElement.GetProperty("command").GetString();
        if (command == "stop")
        {
            Write(new { ok = true, stopped = true });
            break;
        }

        switch (command)
        {
            case "availability":
                var mode = ParseMode(request.RootElement.GetProperty("mode").GetString());
                var availabilityScenario = request.RootElement.TryGetProperty("availabilityScenario", out var scenario)
                    ? scenario.GetString()
                    : "free";
                fixture = CreateFixture(
                    mode,
                    DateOnly.ParseExact(request.RootElement.GetProperty("date").GetString()!,
                        "yyyy-MM-dd", CultureInfo.InvariantCulture),
                    request.RootElement.GetProperty("durationMinutes").GetInt32(),
                    Guid.Parse(request.RootElement.GetProperty("correlationId").GetString()!),
                    now,
                    ProviderResponse(mode, availabilityScenario));
                Write(Availability(fixture));
                break;
            case "select":
                if (fixture is null) throw new InvalidOperationException("AVAILABILITY_REQUIRED");
                var start = DateTime.Parse(request.RootElement.GetProperty("startUtc").GetString()!,
                    CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal | DateTimeStyles.AdjustToUniversal);
                var slot = fixture.Options.Slots.SingleOrDefault(item => item.StartUtc == start);
                if (slot is null) throw new InvalidOperationException("SLOT_NOT_RETURNED_BY_EVALUATOR");
                fixture.Selection = fixture.Provider.Select(fixture.Options, slot);
                Write(new
                {
                    ok = true,
                    selected = true,
                    startUtc = UtcText(slot.StartUtc),
                    endUtc = UtcText(slot.EndUtc),
                    durationMinutes = (int)(slot.EndUtc - slot.StartUtc).TotalMinutes,
                    mode = fixture.Selection.Request.Mode.ToString()
                });
                break;
            case "calendarBusy":
                if (fixture is null) throw new InvalidOperationException("AVAILABILITY_REQUIRED");
                fixture.Provider.CurrentProviderResponse = GraphResponse(
                    fixture.Selection?.Request.Mode ?? fixture.Options.Mode, busyTa: true);
                Write(new { ok = true, changed = true });
                break;
            case "confirm":
                if (fixture?.Selection is null) throw new InvalidOperationException("SLOT_SELECTION_REQUIRED");
                var result = fixture.Orchestrator.Book(fixture.Selection.Request, now);
                var calendarEvent = fixture.Provider.EventFor(fixture.Selection.Request.CorrelationId);
                Write(new
                {
                    ok = true,
                    state = result.State?.ToString(),
                    code = result.Code,
                    replayed = result.Replayed,
                    candidateStatus = fixture.Store.GetCandidate(fixture.Selection.Request.CandidateId)?.Status.ToString(),
                    scheduleCount = fixture.Store.Schedules.Count,
                    historyCount = fixture.Store.Histories.Count,
                    receiptCount = fixture.Store.Receipts.Count,
                    recheckCount = fixture.Provider.RecheckCount,
                    createAttemptCount = fixture.Provider.CreateAttemptCount,
                    eventId = calendarEvent?.Id,
                    mockOnly = true
                });
                break;
            case "confirmVariant":
                if (fixture?.Selection is null) throw new InvalidOperationException("SLOT_SELECTION_REQUIRED");
                var variantRequest = Variant(
                    fixture.Selection.Request,
                    request.RootElement.GetProperty("variant").GetString());
                var variantResult = fixture.Orchestrator.Book(variantRequest, now);
                Write(new
                {
                    ok = true,
                    state = variantResult.State?.ToString(),
                    code = variantResult.Code,
                    candidateStatus = fixture.Store.GetCandidate(variantRequest.CandidateId)?.Status.ToString(),
                    scheduleCount = fixture.Store.Schedules.Count,
                    historyCount = fixture.Store.Histories.Count,
                    receiptCount = fixture.Store.Receipts.Count,
                    receiptState = fixture.Store.Receipts.SingleOrDefault()?.State.ToString(),
                    recheckCount = fixture.Provider.RecheckCount,
                    createAttemptCount = fixture.Provider.CreateAttemptCount,
                    mockOnly = true
                });
                break;
            default:
                throw new InvalidOperationException("BRIDGE_COMMAND_INVALID");
        }
    }
    catch (Exception)
    {
        Write(new { ok = false, error = "OFFLINE_BRIDGE_REJECTED" });
    }
}

static void Write<T>(T value) =>
    Console.Out.WriteLine(JsonSerializer.Serialize(value));

static BookingMode ParseMode(string? mode) => mode switch
{
    "Online" => BookingMode.Online,
    "Offline" => BookingMode.Offline,
    _ => throw new InvalidOperationException("BOOKING_MODE_INVALID")
};

static string ProviderResponse(BookingMode mode, string? scenario) => scenario switch
{
    "free" => GraphResponse(mode),
    "busy" => GraphResponse(mode, busyTa: true),
    "malformed" => "{\"value\":[",
    _ => throw new InvalidOperationException("AVAILABILITY_SCENARIO_INVALID")
};

static BookingRequest Variant(BookingRequest request, string? variant) => variant switch
{
    "mode" => new BookingRequest(request.CorrelationId, request.ActorId, request.CandidateId,
        request.ExpectedVersion, request.TaId, BookingMode.Online, null, request.Start,
        request.End, request.TimeZoneId),
    "date" => new BookingRequest(request.CorrelationId, request.ActorId, request.CandidateId,
        request.ExpectedVersion, request.TaId, request.Mode, request.LocationId,
        request.Start.AddDays(1), request.End.AddDays(1), request.TimeZoneId),
    "duration" => new BookingRequest(request.CorrelationId, request.ActorId, request.CandidateId,
        request.ExpectedVersion, request.TaId, request.Mode, request.LocationId,
        request.Start, request.End.AddMinutes(15), request.TimeZoneId),
    "version" => new BookingRequest(request.CorrelationId, request.ActorId, request.CandidateId,
        request.ExpectedVersion + 1, request.TaId, request.Mode, request.LocationId,
        request.Start, request.End, request.TimeZoneId),
    _ => throw new InvalidOperationException("BOOKING_VARIANT_INVALID")
};

static object Availability(Fixture fixture)
{
    var request = fixture.Provider.LastGraphRequest!;
    var options = fixture.Options;
    var intervals = Enumerable.Range(0, 32).Select(index =>
    {
        var start = TimeZoneInfo.ConvertTimeToUtc(
            options.LocalDate.ToDateTime(new TimeOnly(9, 0)).AddMinutes(index * 15),
            TimeZoneInfo.FindSystemTimeZoneById(BookingPolicy.ApprovedTimeZoneId));
        return new
        {
            startUtc = UtcText(start),
            endUtc = UtcText(start.AddMinutes(15)),
            state = "Free"
        };
    }).ToArray();
    return new
    {
        ok = true,
        schemaVersion = 1,
        state = "Ready",
        queryId = options.CorrelationId.ToString("D"),
        correlationId = options.CorrelationId.ToString("D"),
        evidenceId = "20000000-0000-0000-0000-000000000006",
        candidateId = options.CandidateId.ToString("D"),
        actorId = options.ActorId.ToString("D"),
        roomId = (options.LocationId ?? Guid.Empty).ToString("D"),
        taId = options.TaId.ToString("D"),
        date = options.LocalDate.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture),
        interviewType = options.Mode == BookingMode.Online ? "Online" : "Offline",
        timeZone = BookingPolicy.ApprovedTimeZoneId,
        requestedCalendars = options.Mode == BookingMode.Online
            ? new[] { new { role = "TA", referenceId = options.TaId.ToString("D") } }
            : new[]
            {
                new { role = "TA", referenceId = options.TaId.ToString("D") },
                new { role = "Room", referenceId = options.LocationId!.Value.ToString("D") }
            },
        coverageStatus = "Complete",
        providerStatus = "VerifiedFreeBusy",
        observedAtUtc = DateTimeOffset.UtcNow.AddSeconds(-1).ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'", CultureInfo.InvariantCulture),
        expiresAtUtc = DateTimeOffset.UtcNow.AddMinutes(1).ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'", CultureInfo.InvariantCulture),
        intervals,
        mode = options.Mode.ToString(),
        candidateStatus = fixture.Store.GetCandidate(options.CandidateId)!.Status.ToString(),
        durationMinutes = options.DurationMinutes,
        calendarCount = request.Schedules.Count,
        intervalMinutes = request.AvailabilityViewInterval,
        start = request.Start,
        end = request.End,
        slots = options.Slots.Select(slot => new
        {
            startUtc = UtcText(slot.StartUtc),
            endUtc = UtcText(slot.EndUtc),
            evidenceCorrelationId = options.CorrelationId.ToString("D")
        }).ToArray(),
        mockOnly = true
    };
}

static string UtcText(DateTime value) =>
    DateTime.SpecifyKind(value, DateTimeKind.Utc)
        .ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'", CultureInfo.InvariantCulture);

static Fixture CreateFixture(
    BookingMode mode,
    DateOnly localDate,
    int durationMinutes,
    Guid correlationId,
    DateTimeOffset now,
    string providerResponse)
{
    if (durationMinutes != 45)
        throw new InvalidOperationException("FIXTURE_DURATION_UNSUPPORTED");

    var candidateId = FixtureIds.Candidate;
    var actorId = FixtureIds.Actor;
    var taId = FixtureIds.Ta;
    var roomId = FixtureIds.Room;
    var store = new InMemoryBookingStore();
    store.AddCandidate(new CandidateRecord(candidateId, 1,
        CandidateWorkflowStatus.WaitingManualScheduling, taId, true,
        true, "https://example.invalid/synthetic/cv",
        mode == BookingMode.Offline ? roomId : null, mode == BookingMode.Offline));
    var settings = Settings();
    var provider = new SyntheticGraphBookingProvider(settings, taId,
        "ta@example.invalid", roomId, "room@example.invalid",
        providerResponse);
    var options = provider.GetSelectableSlots(store.GetCandidate(candidateId)!,
        actorId, mode, correlationId, localDate, durationMinutes, now);
    var authorization = new SyntheticBookingAuthorization();
    authorization.Allow(actorId, candidateId);
    var policy = new BookingPolicy([TimeSpan.FromMinutes(durationMinutes)], TimeSpan.FromMinutes(2));
    var orchestrator = new BookingOrchestrator(store, provider, authorization, policy);
    return new Fixture(store, provider, orchestrator, options);
}

static AvailabilitySettings Settings() =>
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

static DailyBusinessHours BusinessHours() =>
    new(TimeSpan.FromHours(9), TimeSpan.FromHours(17));

static string GraphResponse(BookingMode mode, bool busyTa = false)
{
    var calendars = new List<string>
    {
        Calendar("ta@example.invalid", busyTa ? new string('2', 32) : new string('0', 32))
    };
    if (mode == BookingMode.Offline)
        calendars.Add(Calendar("room@example.invalid", new string('0', 32)));
    return "{\"value\":[" + string.Join(",", calendars) + "]}";
}

static string Calendar(string address, string view) =>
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

sealed class Fixture(
    InMemoryBookingStore store,
    SyntheticGraphBookingProvider provider,
    BookingOrchestrator orchestrator,
    AvailabilityOptions options)
{
    public InMemoryBookingStore Store { get; } = store;
    public SyntheticGraphBookingProvider Provider { get; } = provider;
    public BookingOrchestrator Orchestrator { get; } = orchestrator;
    public AvailabilityOptions Options { get; } = options;
    public BookingSlotSelection? Selection { get; set; }
}

static class FixtureIds
{
    public static readonly Guid Candidate = Guid.Parse("20000000-0000-0000-0000-000000000001");
    public static readonly Guid Actor = Guid.Parse("20000000-0000-0000-0000-000000000002");
    public static readonly Guid Ta = Guid.Parse("20000000-0000-0000-0000-000000000003");
    public static readonly Guid Room = Guid.Parse("20000000-0000-0000-0000-000000000004");
}
