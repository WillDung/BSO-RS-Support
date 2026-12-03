using System.Security.Cryptography;
using System.Text;

namespace OfflineBooking;

public enum CandidateWorkflowStatus
{
    WaitingManualScheduling,
    Round1Scheduled,
    Other
}

public enum InterviewMode
{
    Online,
    Offline
}

public enum AvailabilityState
{
    Free,
    Busy,
    Unknown
}

public enum BookingState
{
    Requested,
    InProgress,
    ExternalCreated,
    Confirmed,
    Failed,
    Indeterminate,
    ReconciliationRequired
}

public enum RoomResponse
{
    NotRequired,
    Accepted,
    Declined,
    NoResponse
}

public enum InvitationReadiness
{
    Ready,
    Pending,
    Failed
}

public sealed class CandidateRecord
{
    public CandidateRecord(
        Guid id,
        int version,
        CandidateWorkflowStatus status,
        Guid assignedTaId,
        bool assignedTaActive,
        bool hasValidLinkedCareer,
        string cvUrl,
        Guid? locationId = null,
        bool locationActive = false)
    {
        Id = id;
        Version = version;
        Status = status;
        AssignedTaId = assignedTaId;
        AssignedTaActive = assignedTaActive;
        HasValidLinkedCareer = hasValidLinkedCareer;
        CvUrl = cvUrl;
        LocationId = locationId;
        LocationActive = locationActive;
    }

    public Guid Id { get; }
    public int Version { get; private set; }
    public CandidateWorkflowStatus Status { get; private set; }
    public Guid AssignedTaId { get; }
    public bool AssignedTaActive { get; }
    public bool HasValidLinkedCareer { get; }
    public string CvUrl { get; }
    public Guid? LocationId { get; }
    public bool LocationActive { get; }

    internal void MarkRound1Scheduled()
    {
        Status = CandidateWorkflowStatus.Round1Scheduled;
        Version++;
    }
}

public sealed class BookingRequest
{
    public BookingRequest(
        Guid correlationId,
        Guid actorId,
        Guid candidateId,
        int expectedVersion,
        Guid taId,
        InterviewMode mode,
        Guid? locationId,
        DateTimeOffset start,
        DateTimeOffset end,
        string timeZoneId)
    {
        CorrelationId = correlationId;
        ActorId = actorId;
        CandidateId = candidateId;
        ExpectedVersion = expectedVersion;
        TaId = taId;
        Mode = mode;
        LocationId = locationId;
        Start = start;
        End = end;
        TimeZoneId = timeZoneId;
    }

    public Guid CorrelationId { get; }
    public Guid ActorId { get; }
    public Guid CandidateId { get; }
    public int ExpectedVersion { get; }
    public Guid TaId { get; }
    public InterviewMode Mode { get; }
    public Guid? LocationId { get; }
    public DateTimeOffset Start { get; }
    public DateTimeOffset End { get; }
    public string TimeZoneId { get; }

    public string Fingerprint()
    {
        var canonical = string.Join("|",
            CorrelationId.ToString("D"),
            ActorId.ToString("D"),
            CandidateId.ToString("D"),
            ExpectedVersion.ToString(System.Globalization.CultureInfo.InvariantCulture),
            TaId.ToString("D"),
            Mode.ToString(),
            LocationId?.ToString("D") ?? string.Empty,
            Start.ToUniversalTime().ToString("O", System.Globalization.CultureInfo.InvariantCulture),
            End.ToUniversalTime().ToString("O", System.Globalization.CultureInfo.InvariantCulture),
            TimeZoneId);
        return Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(canonical)));
    }
}

public sealed record AvailabilityObservation(
    Guid ResourceId,
    DateTimeOffset Start,
    DateTimeOffset End,
    AvailabilityState State);

public sealed class AvailabilityEvidence
{
    public AvailabilityEvidence(
        Guid correlationId,
        DateTimeOffset start,
        DateTimeOffset end,
        DateTimeOffset observedAt,
        DateTimeOffset expiresAt,
        bool trusted,
        bool complete,
        IEnumerable<AvailabilityObservation> observations)
    {
        CorrelationId = correlationId;
        Start = start;
        End = end;
        ObservedAt = observedAt;
        ExpiresAt = expiresAt;
        Trusted = trusted;
        Complete = complete;
        Observations = observations.ToArray();
    }

    public Guid CorrelationId { get; }
    public DateTimeOffset Start { get; }
    public DateTimeOffset End { get; }
    public DateTimeOffset ObservedAt { get; }
    public DateTimeOffset ExpiresAt { get; }
    public bool Trusted { get; }
    public bool Complete { get; }
    public IReadOnlyList<AvailabilityObservation> Observations { get; }
}

public sealed class BookingIntent
{
    internal BookingIntent(BookingRequest request, string fingerprint)
    {
        Request = request;
        Fingerprint = fingerprint;
        State = BookingState.Requested;
    }

    public BookingRequest Request { get; }
    public string Fingerprint { get; }
    public BookingState State { get; internal set; }
    public string? EventId { get; internal set; }
    public bool CreateAttempted { get; internal set; }
}

public sealed record BookingSchedule(
    Guid CandidateId,
    Guid CorrelationId,
    string EventId,
    InterviewMode Mode,
    DateTimeOffset Start,
    DateTimeOffset End);

public sealed record BookingHistory(
    Guid CandidateId,
    Guid ActorId,
    Guid CorrelationId,
    CandidateWorkflowStatus PreviousStatus,
    CandidateWorkflowStatus NewStatus,
    DateTimeOffset RecordedAt);

public sealed record BookingReceipt(Guid CorrelationId, string Fingerprint, BookingState State);

public sealed record BookingResult(BookingState? State, string Code, bool Replayed = false)
{
    public static BookingResult Rejected(string code) => new(null, code);
}

public sealed class BookingPolicy
{
    public const string ApprovedTimeZoneId = "SE Asia Standard Time";
    public static readonly TimeSpan Interval = TimeSpan.FromMinutes(15);

    private readonly HashSet<TimeSpan> allowedDurations;

    public BookingPolicy(IEnumerable<TimeSpan> allowedDurations, TimeSpan maximumEvidenceAge)
    {
        this.allowedDurations = allowedDurations.ToHashSet();
        if (this.allowedDurations.Count == 0 ||
            this.allowedDurations.Any(duration => duration <= TimeSpan.Zero ||
                duration.Ticks % Interval.Ticks != 0) ||
            maximumEvidenceAge <= TimeSpan.Zero)
            throw new ArgumentException("BOOKING_POLICY_INVALID");
        MaximumEvidenceAge = maximumEvidenceAge;
    }

    public TimeSpan MaximumEvidenceAge { get; }

    public bool AllowsDuration(TimeSpan duration) => allowedDurations.Contains(duration);

    public TimeZoneInfo ResolveTimeZone()
    {
        try
        {
            return TimeZoneInfo.FindSystemTimeZoneById(ApprovedTimeZoneId);
        }
        catch (TimeZoneNotFoundException)
        {
            return TimeZoneInfo.FindSystemTimeZoneById("Asia/Ho_Chi_Minh");
        }
    }
}

public interface IBookingAuthorization
{
    bool CanBook(Guid actorId, Guid candidateId);
}

public interface IBookingStore
{
    CandidateRecord? GetCandidate(Guid candidateId);
    BookingIntent? FindIntent(Guid correlationId);
    bool TryCreateIntent(BookingRequest request, out BookingIntent? intent, out string errorCode);
    bool HasConflict(
        Guid candidateId,
        DateTimeOffset start,
        DateTimeOffset end,
        Guid? exceptCorrelationId = null);
    void SetIntentState(Guid correlationId, BookingState state, string? eventId = null);
    bool TryMarkCreateAttempted(Guid correlationId);
    bool ConfirmAtomically(BookingIntent intent, MockCalendarEvent calendarEvent, DateTimeOffset now);
}

public interface IBookingCalendarProvider
{
    AvailabilityEvidence Recheck(BookingRequest request, DateTimeOffset now);
    MockCalendarEvent? FindByCorrelation(Guid correlationId);
    MockCalendarEvent Create(BookingRequest request);
    InvitationReadiness CheckInvitationReadiness(MockCalendarEvent calendarEvent);
    void AddCandidateAttendee(MockCalendarEvent calendarEvent);
}

public sealed class BookingOrchestrator(
    IBookingStore store,
    IBookingCalendarProvider calendar,
    IBookingAuthorization authorization,
    BookingPolicy policy)
{
    public BookingResult Book(BookingRequest request, DateTimeOffset now)
    {
        if (request is null || request.CorrelationId == Guid.Empty)
            return BookingResult.Rejected("BOOKING_REQUEST_INVALID");
        var fingerprint = request.Fingerprint();
        var existing = store.FindIntent(request.CorrelationId);
        if (existing is not null)
        {
            if (!StringComparer.Ordinal.Equals(existing.Fingerprint, fingerprint))
                return BookingResult.Rejected("IDEMPOTENCY_CONFLICT");
            if (existing.State is BookingState.Confirmed or BookingState.Failed)
                return new BookingResult(existing.State, existing.State.ToString().ToUpperInvariant(), true);
            return Resume(existing, now);
        }

        if (!RequestIsValid(request, now, out var errorCode))
            return BookingResult.Rejected(errorCode);
        var eligibilityError = CandidateEligibilityError(request);
        if (eligibilityError is not null)
            return BookingResult.Rejected(eligibilityError);

        if (!store.TryCreateIntent(request, out var intent, out errorCode))
            return BookingResult.Rejected(errorCode);
        return Resume(intent!, now);
    }

    private string? CandidateEligibilityError(BookingRequest request, Guid? exceptCorrelationId = null)
    {
        var candidate = store.GetCandidate(request.CandidateId);
        if (candidate is null)
            return "CANDIDATE_NOT_FOUND";
        if (!authorization.CanBook(request.ActorId, request.CandidateId))
            return "BOOKING_NOT_AUTHORIZED";
        if (candidate.Status != CandidateWorkflowStatus.WaitingManualScheduling)
            return "CANDIDATE_NOT_WAITING_MANUAL_SCHEDULING";
        if (candidate.Version != request.ExpectedVersion)
            return "STALE_VERSION";
        if (!candidate.AssignedTaActive || candidate.AssignedTaId != request.TaId)
            return "TA_INACTIVE_OR_UNASSIGNED";
        if (!candidate.HasValidLinkedCareer)
            return "LINKED_CAREER_INVALID";
        if (!IsHttpsUrl(candidate.CvUrl))
            return "CV_URL_INVALID";
        if (request.Mode == InterviewMode.Offline &&
            (request.LocationId is null || request.LocationId == Guid.Empty ||
             request.LocationId != candidate.LocationId || !candidate.LocationActive))
            return "ROOM_INACTIVE_OR_MISSING";
        if (request.Mode == InterviewMode.Online && request.LocationId is not null)
            return "ONLINE_ROOM_NOT_ALLOWED";
        if (store.HasConflict(request.CandidateId, request.Start, request.End, exceptCorrelationId))
            return "SCHEDULE_CONFLICT";
        return null;
    }

    private BookingResult Resume(BookingIntent intent, DateTimeOffset now)
    {
        if (intent.State == BookingState.Confirmed || intent.State == BookingState.Failed)
            return new BookingResult(intent.State, intent.State.ToString().ToUpperInvariant(), true);

        var calendarEvent = calendar.FindByCorrelation(intent.Request.CorrelationId);
        if (calendarEvent is null)
        {
            if (intent.CreateAttempted)
            {
                store.SetIntentState(intent.Request.CorrelationId, BookingState.Indeterminate);
                return new BookingResult(BookingState.Indeterminate, "CREATE_OUTCOME_UNRESOLVED");
            }

            if (!RequestIsValid(intent.Request, now, out _) ||
                CandidateEligibilityError(intent.Request, intent.Request.CorrelationId) is not null)
            {
                store.SetIntentState(intent.Request.CorrelationId, BookingState.Failed);
                return new BookingResult(BookingState.Failed, "BOOKING_PREREQUISITE_CHANGED");
            }

            var evidence = calendar.Recheck(intent.Request, now);
            if (!EvidenceIsFree(intent.Request, evidence, now))
            {
                store.SetIntentState(intent.Request.CorrelationId, BookingState.Failed);
                return new BookingResult(BookingState.Failed, "AVAILABILITY_NOT_VERIFIED_FREE");
            }

            store.SetIntentState(intent.Request.CorrelationId, BookingState.InProgress);
            if (!store.TryMarkCreateAttempted(intent.Request.CorrelationId))
            {
                store.SetIntentState(intent.Request.CorrelationId, BookingState.Indeterminate);
                return new BookingResult(BookingState.Indeterminate, "CREATE_OUTCOME_UNRESOLVED");
            }
            try
            {
                calendarEvent = calendar.Create(intent.Request);
            }
            catch (MockCalendarTimeoutException)
            {
                store.SetIntentState(intent.Request.CorrelationId, BookingState.Indeterminate);
                return new BookingResult(BookingState.Indeterminate, "CREATE_OUTCOME_UNRESOLVED");
            }
        }

        store.SetIntentState(intent.Request.CorrelationId, BookingState.ExternalCreated, calendarEvent.Id);
        if (intent.Request.Mode == InterviewMode.Offline &&
            calendarEvent.RoomResponse != RoomResponse.Accepted)
        {
            store.SetIntentState(intent.Request.CorrelationId,
                BookingState.ReconciliationRequired, calendarEvent.Id);
            return new BookingResult(BookingState.ReconciliationRequired,
                calendarEvent.RoomResponse == RoomResponse.Declined
                    ? "ROOM_DECLINED_RECONCILIATION_REQUIRED"
                    : "ROOM_RESPONSE_PENDING_RECONCILIATION_REQUIRED");
        }

        if (calendar.CheckInvitationReadiness(calendarEvent) != InvitationReadiness.Ready)
        {
            store.SetIntentState(intent.Request.CorrelationId,
                BookingState.ReconciliationRequired, calendarEvent.Id);
            return new BookingResult(BookingState.ReconciliationRequired,
                "INVITATION_READINESS_UNRESOLVED");
        }

        calendar.AddCandidateAttendee(calendarEvent);
        if (!store.ConfirmAtomically(intent, calendarEvent, now))
        {
            store.SetIntentState(intent.Request.CorrelationId,
                BookingState.ReconciliationRequired, calendarEvent.Id);
            return new BookingResult(BookingState.ReconciliationRequired,
                "PERSISTENCE_RECONCILIATION_REQUIRED");
        }

        return new BookingResult(BookingState.Confirmed, "CONFIRMED");
    }

    private bool RequestIsValid(BookingRequest request, DateTimeOffset now, out string code)
    {
        code = "BOOKING_REQUEST_INVALID";
        if (request is null || request.CorrelationId == Guid.Empty || request.ActorId == Guid.Empty ||
            request.CandidateId == Guid.Empty || request.TaId == Guid.Empty ||
            (request.Mode != InterviewMode.Online && request.Mode != InterviewMode.Offline) ||
            request.TimeZoneId != BookingPolicy.ApprovedTimeZoneId)
            return false;

        TimeSpan duration;
        TimeZoneInfo zone;
        try
        {
            zone = policy.ResolveTimeZone();
            duration = request.End - request.Start;
            var localStart = TimeZoneInfo.ConvertTime(request.Start, zone);
            var localEnd = TimeZoneInfo.ConvertTime(request.End, zone);
            if (request.Start.Offset != localStart.Offset || request.End.Offset != localEnd.Offset ||
                localStart.TimeOfDay.Ticks % BookingPolicy.Interval.Ticks != 0 ||
                localEnd.TimeOfDay.Ticks % BookingPolicy.Interval.Ticks != 0 ||
                request.Start <= now || duration <= TimeSpan.Zero ||
                !policy.AllowsDuration(duration) || duration.Ticks % BookingPolicy.Interval.Ticks != 0)
                return false;
        }
        catch (TimeZoneNotFoundException)
        {
            return false;
        }
        catch (InvalidTimeZoneException)
        {
            return false;
        }

        code = "BOOKING_REQUEST_INVALID";
        return true;
    }

    private bool EvidenceIsFree(BookingRequest request, AvailabilityEvidence evidence, DateTimeOffset now)
    {
        if (!evidence.Trusted || !evidence.Complete ||
            evidence.CorrelationId != request.CorrelationId ||
            evidence.Start != request.Start || evidence.End != request.End ||
            evidence.ObservedAt > now || evidence.ExpiresAt <= now ||
            now - evidence.ObservedAt > policy.MaximumEvidenceAge ||
            evidence.ExpiresAt - evidence.ObservedAt > policy.MaximumEvidenceAge)
            return false;

        var resourceIds = new List<Guid> { request.TaId };
        if (request.Mode == InterviewMode.Offline)
            resourceIds.Add(request.LocationId!.Value);
        if (evidence.Observations.Select(item => item.ResourceId).Distinct().Count() != resourceIds.Count ||
            evidence.Observations.Count != resourceIds.Count *
                (int)((request.End - request.Start).Ticks / BookingPolicy.Interval.Ticks))
            return false;

        foreach (var resourceId in resourceIds)
        {
            var observations = evidence.Observations
                .Where(item => item.ResourceId == resourceId)
                .OrderBy(item => item.Start)
                .ToArray();
            if (observations.Length != (request.End - request.Start).Ticks / BookingPolicy.Interval.Ticks)
                return false;

            var cursor = request.Start;
            foreach (var observation in observations)
            {
                if (observation.Start != cursor ||
                    observation.End - observation.Start != BookingPolicy.Interval ||
                    observation.State != AvailabilityState.Free)
                    return false;
                cursor = observation.End;
            }
            if (cursor != request.End)
                return false;
        }

        return true;
    }

    private static bool IsHttpsUrl(string value) =>
        Uri.TryCreate(value, UriKind.Absolute, out var uri) &&
        uri.Scheme == Uri.UriSchemeHttps && string.IsNullOrEmpty(uri.UserInfo);
}

public sealed class MockCalendarTimeoutException : Exception;
