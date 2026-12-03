using AvailabilityMode = os_sr_avqg.InterviewMode;
using BookingMode = OfflineBooking.InterviewMode;
using OfflineBooking;
using os_sr_avqg;

namespace OfflineBookingIntegration;

internal sealed record AvailabilityOptions(
    Guid ProviderId,
    Guid CandidateId,
    int CandidateVersion,
    Guid ActorId,
    Guid TaId,
    Guid? LocationId,
    BookingMode Mode,
    Guid CorrelationId,
    int DurationMinutes,
    DateOnly LocalDate,
    GraphScheduleRequest GraphRequest,
    IReadOnlyList<AvailableSlot> Slots);

internal sealed record BookingSlotSelection(
    BookingRequest Request,
    AvailableSlot EvaluatedSlot,
    GraphScheduleRequest GraphRequest,
    int AvailableSlotCount);

internal sealed class SyntheticGraphBookingProvider : IBookingCalendarProvider
{
    private static readonly TimeSpan Interval = TimeSpan.FromMinutes(15);
    private readonly Guid providerId = Guid.NewGuid();
    private readonly AvailabilitySettings settings;
    private readonly Guid taId;
    private readonly string taEmail;
    private readonly Guid roomId;
    private readonly string roomEmail;
    private readonly bool taActive;
    private readonly bool roomActive;
    private readonly MockGraphProvider lifecycle;
    private readonly List<string> effects = new();
    private BookingSlotSelection? selection;

    public SyntheticGraphBookingProvider(
        AvailabilitySettings settings,
        Guid taId,
        string taEmail,
        Guid roomId,
        string roomEmail,
        string? providerResponse,
        bool taActive = true,
        bool roomActive = true,
        RoomResponse roomResponse = RoomResponse.Accepted,
        InvitationReadiness invitationReadiness = InvitationReadiness.Ready,
        bool timeoutAfterCreate = false,
        TimeSpan? evidenceAge = null)
    {
        this.settings = settings;
        this.taId = taId;
        this.taEmail = taEmail;
        this.roomId = roomId;
        this.roomEmail = roomEmail;
        this.taActive = taActive;
        this.roomActive = roomActive;
        EvidenceAge = evidenceAge ?? TimeSpan.FromSeconds(5);
        CurrentProviderResponse = providerResponse;
        lifecycle = new MockGraphProvider(new Dictionary<Guid, AvailabilityState[]>(),
            roomResponse: roomResponse, invitationReadiness: invitationReadiness,
            timeoutAfterCreate: timeoutAfterCreate);
    }

    public string? CurrentProviderResponse { get; set; }
    public TimeSpan EvidenceAge { get; set; }
    public int RecheckCount { get; private set; }
    public int CreateAttemptCount => lifecycle.CreateAttemptCount;
    public int EventCount => lifecycle.EventCount;
    public int CandidateAttendeeAdds => lifecycle.CandidateAttendeeAdds;
    public IReadOnlyList<string> Effects => effects.AsReadOnly();
    public AvailabilityResult? LastAvailabilityResult { get; private set; }
    public AvailabilityEvidence? LastEvidence { get; private set; }
    public GraphScheduleRequest? LastGraphRequest { get; private set; }

    public AvailabilityOptions GetSelectableSlots(
        CandidateRecord candidate,
        Guid actorId,
        BookingMode mode,
        Guid correlationId,
        DateOnly localDate,
        int durationMinutes,
        DateTimeOffset now)
    {
        if (candidate.Status != CandidateWorkflowStatus.WaitingManualScheduling ||
            candidate.AssignedTaId != taId || !candidate.AssignedTaActive || !taActive ||
            (mode == BookingMode.Offline &&
             (candidate.LocationId != roomId || !candidate.LocationActive || !roomActive)) ||
            (mode != BookingMode.Online && mode != BookingMode.Offline) ||
            actorId == Guid.Empty || correlationId == Guid.Empty)
            throw new InvalidOperationException("BOOKING_SELECTION_CONTEXT_INVALID");

        var query = CreateQuery(candidate.Id, candidate.Version, candidate.AssignedTaId,
            mode, localDate, durationMinutes);
        var graphRequest = GraphScheduleAdapter.CreateRequest(query, settings, now.UtcDateTime);
        LastGraphRequest = graphRequest;
        var result = GraphScheduleAdapter.Evaluate(query, CurrentProviderResponse,
            settings, now.UtcDateTime);
        LastAvailabilityResult = result;
        if (result.State != QueryState.Available)
            throw new InvalidOperationException("AVAILABILITY_NOT_VERIFIED_FREE");

        return new AvailabilityOptions(providerId, candidate.Id, candidate.Version, actorId,
            taId, mode == BookingMode.Offline ? roomId : null, mode, correlationId,
            durationMinutes, localDate, graphRequest, result.Slots);
    }

    public BookingSlotSelection Select(AvailabilityOptions options, AvailableSlot slot)
    {
        if (options.ProviderId != providerId ||
            !options.Slots.Any(candidate => candidate.StartUtc == slot.StartUtc &&
                candidate.EndUtc == slot.EndUtc))
            throw new InvalidOperationException("SLOT_NOT_RETURNED_BY_EVALUATOR");

        var zone = settings.TimeZone;
        var start = TimeZoneInfo.ConvertTime(new DateTimeOffset(slot.StartUtc), zone);
        var end = TimeZoneInfo.ConvertTime(new DateTimeOffset(slot.EndUtc), zone);
        var request = new BookingRequest(options.CorrelationId, options.ActorId,
            options.CandidateId, options.CandidateVersion, options.TaId, options.Mode,
            options.LocationId, start, end, BookingPolicy.ApprovedTimeZoneId);
        selection = new BookingSlotSelection(request, slot, options.GraphRequest, options.Slots.Count);
        return selection;
    }

    public AvailabilityEvidence Recheck(BookingRequest request, DateTimeOffset now)
    {
        RecheckCount++;
        effects.Add("recheck");
        if (selection is null ||
            !StringComparer.Ordinal.Equals(selection.Request.Fingerprint(), request.Fingerprint()))
            return RejectedEvidence(request, now);

        AvailabilityQuery query;
        GraphScheduleRequest graphRequest;
        try
        {
            var localStart = TimeZoneInfo.ConvertTime(request.Start, settings.TimeZone);
            query = CreateQuery(request.CandidateId, request.ExpectedVersion, request.TaId,
                request.Mode, DateOnly.FromDateTime(localStart.DateTime),
                (int)(request.End - request.Start).TotalMinutes);
            graphRequest = GraphScheduleAdapter.CreateRequest(query, settings, now.UtcDateTime);
        }
        catch (AvailabilityFailure)
        {
            return RejectedEvidence(request, now);
        }

        LastGraphRequest = graphRequest;
        var result = GraphScheduleAdapter.Evaluate(query, CurrentProviderResponse,
            settings, now.UtcDateTime);
        LastAvailabilityResult = result;
        if (result.State != QueryState.Available ||
            !result.Slots.Any(slot =>
                slot.StartUtc == request.Start.UtcDateTime && slot.EndUtc == request.End.UtcDateTime))
            return RejectedEvidence(request, now);

        var observations = new List<AvailabilityObservation>();
        var resources = request.Mode == BookingMode.Offline
            ? new[] { request.TaId, request.LocationId!.Value }
            : new[] { request.TaId };
        foreach (var resourceId in resources)
        {
            var cursor = request.Start.ToUniversalTime();
            while (cursor < request.End.ToUniversalTime())
            {
                observations.Add(new AvailabilityObservation(resourceId, cursor, cursor + Interval,
                    AvailabilityState.Free));
                cursor += Interval;
            }
        }

        var observedAt = now - EvidenceAge;
        var evidence = new AvailabilityEvidence(request.CorrelationId, request.Start, request.End,
            observedAt, now + TimeSpan.FromMinutes(1), true, true, observations);
        LastEvidence = evidence;
        return evidence;
    }

    public MockCalendarEvent? FindByCorrelation(Guid correlationId) =>
        lifecycle.FindByCorrelation(correlationId);

    public MockCalendarEvent Create(BookingRequest request)
    {
        effects.Add("create");
        return lifecycle.Create(request);
    }

    public InvitationReadiness CheckInvitationReadiness(MockCalendarEvent calendarEvent) =>
        lifecycle.CheckInvitationReadiness(calendarEvent);

    public void AddCandidateAttendee(MockCalendarEvent calendarEvent) =>
        lifecycle.AddCandidateAttendee(calendarEvent);

    public MockCalendarEvent? EventFor(Guid correlationId) => lifecycle.EventFor(correlationId);

    private AvailabilityQuery CreateQuery(
        Guid candidateId,
        int candidateVersion,
        Guid requestedTaId,
        BookingMode mode,
        DateOnly localDate,
        int durationMinutes)
    {
        if (candidateId == Guid.Empty || candidateVersion < 1 || requestedTaId != taId)
            throw new AvailabilityFailure("INVALID_REQUEST");
        if (mode != BookingMode.Online && mode != BookingMode.Offline)
            throw new AvailabilityFailure("INVALID_REQUEST");

        var localStart = DateTime.SpecifyKind(
            localDate.ToDateTime(new TimeOnly(9, 0)), DateTimeKind.Unspecified);
        var localEnd = DateTime.SpecifyKind(
            localDate.ToDateTime(new TimeOnly(17, 0)), DateTimeKind.Unspecified);
        var startUtc = TimeZoneInfo.ConvertTimeToUtc(localStart, settings.TimeZone);
        var endUtc = TimeZoneInfo.ConvertTimeToUtc(localEnd, settings.TimeZone);
        var availabilityMode = mode == BookingMode.Online
            ? AvailabilityMode.Online
            : AvailabilityMode.Onsite;
        return new AvailabilityQuery(availabilityMode, startUtc, endUtc, durationMinutes,
            taActive, taEmail, mode == BookingMode.Offline ? roomActive : null,
            mode == BookingMode.Offline ? roomEmail : null);
    }

    private static AvailabilityEvidence RejectedEvidence(BookingRequest request, DateTimeOffset now) =>
        new(request.CorrelationId, request.Start, request.End, now, now,
            false, false, Array.Empty<AvailabilityObservation>());
}
