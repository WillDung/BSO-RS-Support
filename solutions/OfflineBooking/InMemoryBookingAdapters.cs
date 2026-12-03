namespace OfflineBooking;

public sealed class MockCalendarEvent(
    string id,
    Guid transactionId,
    BookingRequest request,
    RoomResponse roomResponse,
    InvitationReadiness invitationReadiness)
{
    private readonly List<AttendeeRole> requiredAttendees = [AttendeeRole.Ta];
    private readonly List<AttendeeRole> resourceAttendees =
        request.Mode == InterviewMode.Offline ? [AttendeeRole.Room] : [];

    public string Id { get; } = id;
    public Guid TransactionId { get; } = transactionId;
    public InterviewMode Mode { get; } = request.Mode;
    public DateTimeOffset Start { get; } = request.Start;
    public DateTimeOffset End { get; } = request.End;
    public RoomResponse RoomResponse { get; } = roomResponse;
    public InvitationReadiness InvitationReadiness { get; } = invitationReadiness;
    public IReadOnlyList<AttendeeRole> RequiredAttendees => requiredAttendees;
    public IReadOnlyList<AttendeeRole> ResourceAttendees => resourceAttendees;
    public IReadOnlyList<AttendeeRole> OptionalAttendees { get; } = [];
    public bool CandidateAdded { get; private set; }

    internal void AddCandidate()
    {
        if (!CandidateAdded)
        {
            requiredAttendees.Add(AttendeeRole.Candidate);
            CandidateAdded = true;
        }
    }
}

public enum AttendeeRole
{
    Candidate,
    Ta,
    Room,
    Bso
}

public sealed class InMemoryBookingStore : IBookingStore
{
    private readonly object gate = new();
    private readonly Dictionary<Guid, CandidateRecord> candidates = new();
    private readonly Dictionary<Guid, BookingIntent> intents = new();
    private readonly Dictionary<Guid, BookingReceipt> receipts = new();
    private readonly List<BookingSchedule> schedules = [];
    private readonly List<BookingHistory> histories = [];
    private bool failNextConfirmation;

    public IReadOnlyList<BookingSchedule> Schedules
    {
        get { lock (gate) return schedules.ToArray(); }
    }

    public IReadOnlyList<BookingHistory> Histories
    {
        get { lock (gate) return histories.ToArray(); }
    }

    public IReadOnlyList<BookingReceipt> Receipts
    {
        get { lock (gate) return receipts.Values.ToArray(); }
    }

    public void AddCandidate(CandidateRecord candidate)
    {
        lock (gate)
            candidates.Add(candidate.Id, candidate);
    }

    public CandidateRecord? GetCandidate(Guid candidateId)
    {
        lock (gate)
            return candidates.GetValueOrDefault(candidateId);
    }

    public BookingIntent? FindIntent(Guid correlationId)
    {
        lock (gate)
            return intents.GetValueOrDefault(correlationId);
    }

    public bool TryCreateIntent(BookingRequest request, out BookingIntent? intent, out string errorCode)
    {
        lock (gate)
        {
            var fingerprint = request.Fingerprint();
            if (intents.TryGetValue(request.CorrelationId, out intent))
            {
                errorCode = StringComparer.Ordinal.Equals(intent.Fingerprint, fingerprint)
                    ? "IDEMPOTENT_REPLAY"
                    : "IDEMPOTENCY_CONFLICT";
                return errorCode == "IDEMPOTENT_REPLAY";
            }

            var candidate = candidates.GetValueOrDefault(request.CandidateId);
            if (candidate is null)
            {
                errorCode = "CANDIDATE_NOT_FOUND";
                return false;
            }
            if (candidate.Status != CandidateWorkflowStatus.WaitingManualScheduling ||
                candidate.Version != request.ExpectedVersion)
            {
                errorCode = "STALE_VERSION";
                return false;
            }
            if (HasConflictLocked(request.CandidateId, request.Start, request.End))
            {
                errorCode = "SCHEDULE_CONFLICT";
                return false;
            }

            intent = new BookingIntent(request, fingerprint);
            intents.Add(request.CorrelationId, intent);
            receipts.Add(request.CorrelationId,
                new BookingReceipt(request.CorrelationId, fingerprint, BookingState.Requested));
            errorCode = string.Empty;
            return true;
        }
    }

    public bool HasConflict(
        Guid candidateId,
        DateTimeOffset start,
        DateTimeOffset end,
        Guid? exceptCorrelationId = null)
    {
        lock (gate)
            return HasConflictLocked(candidateId, start, end, exceptCorrelationId);
    }

    public void AddExistingSchedule(BookingSchedule schedule)
    {
        lock (gate)
            schedules.Add(schedule);
    }

    public void SetIntentState(Guid correlationId, BookingState state, string? eventId = null)
    {
        lock (gate)
        {
            if (!intents.TryGetValue(correlationId, out var intent))
                return;
            if ((intent.State is BookingState.Confirmed or BookingState.Failed) &&
                state != intent.State)
                return;
            intent.State = state;
            if (eventId is not null)
                intent.EventId = eventId;
            receipts[correlationId] = new BookingReceipt(correlationId, intent.Fingerprint, state);
        }
    }

    public bool TryMarkCreateAttempted(Guid correlationId)
    {
        lock (gate)
        {
            if (!intents.TryGetValue(correlationId, out var intent) || intent.CreateAttempted)
                return false;
            intent.CreateAttempted = true;
            return true;
        }
    }

    public bool ConfirmAtomically(BookingIntent intent, MockCalendarEvent calendarEvent, DateTimeOffset now)
    {
        lock (gate)
        {
            if (failNextConfirmation)
            {
                failNextConfirmation = false;
                return false;
            }

            var request = intent.Request;
            var candidate = candidates.GetValueOrDefault(request.CandidateId);
            if (candidate is null ||
                candidate.Status != CandidateWorkflowStatus.WaitingManualScheduling ||
                candidate.Version != request.ExpectedVersion ||
                HasConflictLocked(request.CandidateId, request.Start, request.End,
                    request.CorrelationId) ||
                calendarEvent.TransactionId != request.CorrelationId ||
                !calendarEvent.CandidateAdded ||
                !calendarEvent.RequiredAttendees.Contains(AttendeeRole.Ta) ||
                !calendarEvent.RequiredAttendees.Contains(AttendeeRole.Candidate) ||
                (request.Mode == InterviewMode.Offline &&
                 (!calendarEvent.ResourceAttendees.Contains(AttendeeRole.Room) ||
                  calendarEvent.RoomResponse != RoomResponse.Accepted)))
                return false;

            var previousStatus = candidate.Status;
            schedules.Add(new BookingSchedule(candidate.Id, request.CorrelationId, calendarEvent.Id,
                request.Mode, request.Start, request.End));
            candidate.MarkRound1Scheduled();
            histories.Add(new BookingHistory(candidate.Id, request.ActorId, request.CorrelationId,
                previousStatus, candidate.Status, now));
            intent.State = BookingState.Confirmed;
            intent.EventId = calendarEvent.Id;
            receipts[request.CorrelationId] =
                new BookingReceipt(request.CorrelationId, intent.Fingerprint, BookingState.Confirmed);
            return true;
        }
    }

    public void FailNextConfirmation()
    {
        lock (gate)
            failNextConfirmation = true;
    }

    private bool HasConflictLocked(
        Guid candidateId,
        DateTimeOffset start,
        DateTimeOffset end,
        Guid? exceptCorrelationId = null)
    {
        if (schedules.Any(schedule => schedule.CandidateId == candidateId &&
            start < schedule.End && schedule.Start < end))
            return true;

        return intents.Values.Any(intent =>
            intent.Request.CandidateId == candidateId &&
            intent.Request.CorrelationId != exceptCorrelationId &&
            (intent.State is BookingState.Requested or BookingState.InProgress or
                BookingState.ExternalCreated or BookingState.Indeterminate or
                BookingState.ReconciliationRequired) &&
            start < intent.Request.End && intent.Request.Start < end);
    }
}

public sealed class SyntheticBookingAuthorization : IBookingAuthorization
{
    private readonly HashSet<(Guid ActorId, Guid CandidateId)> grants = [];

    public void Allow(Guid actorId, Guid candidateId) => grants.Add((actorId, candidateId));

    public bool CanBook(Guid actorId, Guid candidateId) => grants.Contains((actorId, candidateId));
}

public sealed class MockGraphProvider : IBookingCalendarProvider
{
    private readonly Dictionary<Guid, AvailabilityState[]> availability;
    private readonly Dictionary<Guid, MockCalendarEvent> events = [];
    private readonly HashSet<Guid> hiddenLookupOnce = [];
    private readonly TimeSpan observationAge;
    private readonly bool trusted;
    private readonly bool complete;
    private bool timeoutAfterCreate;

    public MockGraphProvider(
        IReadOnlyDictionary<Guid, AvailabilityState[]> availability,
        TimeSpan? observationAge = null,
        bool trusted = true,
        bool complete = true,
        RoomResponse roomResponse = RoomResponse.Accepted,
        InvitationReadiness invitationReadiness = InvitationReadiness.Ready,
        bool timeoutAfterCreate = false)
    {
        this.availability = availability.ToDictionary(pair => pair.Key, pair => pair.Value);
        this.observationAge = observationAge ?? TimeSpan.FromSeconds(5);
        this.trusted = trusted;
        this.complete = complete;
        RoomResponseOnCreate = roomResponse;
        InvitationReadinessOnCreate = invitationReadiness;
        this.timeoutAfterCreate = timeoutAfterCreate;
    }

    public RoomResponse RoomResponseOnCreate { get; }
    public InvitationReadiness InvitationReadinessOnCreate { get; }
    public int RecheckCount { get; private set; }
    public int LookupCount { get; private set; }
    public int CreateAttemptCount { get; private set; }
    public int EventCount => events.Count;
    public int CandidateAttendeeAdds { get; private set; }
    public AvailabilityEvidence? LastEvidence { get; private set; }

    public void HideNextLookup(Guid correlationId) => hiddenLookupOnce.Add(correlationId);

    public AvailabilityEvidence Recheck(BookingRequest request, DateTimeOffset now)
    {
        RecheckCount++;
        var observations = new List<AvailabilityObservation>();
        var resourceIds = new List<Guid> { request.TaId };
        if (request.Mode == InterviewMode.Offline)
            resourceIds.Add(request.LocationId!.Value);

        foreach (var resourceId in resourceIds)
        {
            if (!availability.TryGetValue(resourceId, out var states))
                continue;
            var cursor = request.Start;
            foreach (var state in states)
            {
                observations.Add(new AvailabilityObservation(resourceId, cursor,
                    cursor + BookingPolicy.Interval, state));
                cursor += BookingPolicy.Interval;
            }
        }

        LastEvidence = new AvailabilityEvidence(request.CorrelationId, request.Start, request.End,
            now - observationAge, now + TimeSpan.FromMinutes(1), trusted, complete, observations);
        return LastEvidence;
    }

    public MockCalendarEvent? FindByCorrelation(Guid correlationId)
    {
        LookupCount++;
        if (hiddenLookupOnce.Remove(correlationId))
            return null;
        return events.GetValueOrDefault(correlationId);
    }

    public MockCalendarEvent Create(BookingRequest request)
    {
        CreateAttemptCount++;
        if (events.TryGetValue(request.CorrelationId, out var existing))
            return existing;

        var calendarEvent = new MockCalendarEvent(
            "synthetic-event-" + request.CorrelationId.ToString("N"),
            request.CorrelationId,
            request,
            request.Mode == InterviewMode.Offline ? RoomResponseOnCreate : RoomResponse.NotRequired,
            InvitationReadinessOnCreate);
        events.Add(request.CorrelationId, calendarEvent);

        if (timeoutAfterCreate)
        {
            timeoutAfterCreate = false;
            throw new MockCalendarTimeoutException();
        }
        return calendarEvent;
    }

    public InvitationReadiness CheckInvitationReadiness(MockCalendarEvent calendarEvent) =>
        calendarEvent.InvitationReadiness;

    public void AddCandidateAttendee(MockCalendarEvent calendarEvent)
    {
        if (calendarEvent.CandidateAdded)
            return;
        calendarEvent.AddCandidate();
        CandidateAttendeeAdds++;
    }

    public MockCalendarEvent? EventFor(Guid correlationId) => events.GetValueOrDefault(correlationId);
}
