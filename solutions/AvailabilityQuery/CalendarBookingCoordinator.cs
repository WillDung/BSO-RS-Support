using System;
using System.Globalization;
using System.Linq;
using System.Net.Mail;
using os_sr_avqg.BookingTransport;

namespace os_sr_avqg
{
    public enum CalendarBookingState
    {
        Confirmed,
        Failed,
        Indeterminate,
        ReconciliationRequired
    }

    public sealed class CalendarBookingCommand
    {
        public CalendarBookingCommand(Guid operationId, Guid candidateId,
            string expectedCandidateRowVersion, InterviewMode mode,
            DateTime selectedStartUtc, DateTime selectedEndUtc)
        {
            OperationId = operationId;
            CandidateId = candidateId;
            ExpectedCandidateRowVersion = expectedCandidateRowVersion ?? "";
            Mode = mode;
            SelectedStartUtc = selectedStartUtc;
            SelectedEndUtc = selectedEndUtc;
        }

        public Guid OperationId { get; }
        public Guid CandidateId { get; }
        public string ExpectedCandidateRowVersion { get; }
        public InterviewMode Mode { get; }
        public DateTime SelectedStartUtc { get; }
        public DateTime SelectedEndUtc { get; }
    }

    public sealed class CalendarBookingIntent
    {
        public CalendarBookingIntent(Guid operationId, Guid candidateId,
            string candidateRowVersion, bool candidateWaitingForScheduling,
            string candidateEmail, Guid linkedCareerId, string cvUrl,
            Guid taReferenceId, Guid? roomReferenceId, InterviewMode mode,
            DateTime selectedStartUtc, DateTime selectedEndUtc, AvailabilityQuery query)
            : this(operationId, candidateId, candidateRowVersion, candidateWaitingForScheduling,
                candidateEmail, linkedCareerId, cvUrl, taReferenceId, roomReferenceId, mode,
                selectedStartUtc, selectedEndUtc, query, Guid.Empty, null, "", "", "",
                Guid.Empty, null, null, null)
        {
        }

        public CalendarBookingIntent(Guid operationId, Guid candidateId,
            string candidateRowVersion, bool candidateWaitingForScheduling,
            string candidateEmail, Guid linkedCareerId, string cvUrl,
            Guid taReferenceId, Guid? roomReferenceId, InterviewMode mode,
            DateTime selectedStartUtc, DateTime selectedEndUtc, AvailabilityQuery query,
            Guid actorId, Guid? scopeId, string intentRowVersion, string requestFingerprint,
            string candidateRowVersionBinding, Guid requestReceiptCorrelationId,
            CalendarBookingState? persistedState, string? persistedEventId,
            string? persistedCode)
        {
            OperationId = operationId;
            CandidateId = candidateId;
            CandidateRowVersion = candidateRowVersion ?? "";
            CandidateWaitingForScheduling = candidateWaitingForScheduling;
            CandidateEmail = candidateEmail ?? "";
            LinkedCareerId = linkedCareerId;
            CvUrl = cvUrl ?? "";
            TaReferenceId = taReferenceId;
            RoomReferenceId = roomReferenceId;
            Mode = mode;
            SelectedStartUtc = selectedStartUtc;
            SelectedEndUtc = selectedEndUtc;
            Query = query ?? throw new ArgumentNullException(nameof(query));
            ActorId = actorId;
            ScopeId = scopeId;
            IntentRowVersion = intentRowVersion ?? "";
            RequestFingerprint = requestFingerprint ?? "";
            CandidateRowVersionBinding = candidateRowVersionBinding ?? "";
            RequestReceiptCorrelationId = requestReceiptCorrelationId;
            PersistedState = persistedState;
            PersistedEventId = persistedEventId;
            PersistedCode = persistedCode;
        }

        public Guid OperationId { get; }
        public Guid CandidateId { get; }
        public string CandidateRowVersion { get; }
        public bool CandidateWaitingForScheduling { get; }
        public string CandidateEmail { get; }
        public Guid LinkedCareerId { get; }
        public string CvUrl { get; }
        public Guid TaReferenceId { get; }
        public Guid? RoomReferenceId { get; }
        public InterviewMode Mode { get; }
        public DateTime SelectedStartUtc { get; }
        public DateTime SelectedEndUtc { get; }
        public AvailabilityQuery Query { get; }
        public Guid ActorId { get; }
        public Guid? ScopeId { get; }
        public string IntentRowVersion { get; }
        public string RequestFingerprint { get; }
        public string CandidateRowVersionBinding { get; }
        public Guid RequestReceiptCorrelationId { get; }
        public CalendarBookingState? PersistedState { get; }
        public string? PersistedEventId { get; }
        public string? PersistedCode { get; }

        public DurableProviderAttemptClaim CreateProviderAttemptClaim() =>
            new DurableProviderAttemptClaim(OperationId, CandidateId, ActorId, ScopeId,
                CandidateRowVersionBinding, IntentRowVersion, RequestFingerprint,
                RequestReceiptCorrelationId, LinkedCareerId, TaReferenceId, RoomReferenceId,
                Mode, SelectedStartUtc, SelectedEndUtc);

        public bool HasValidAttemptBinding =>
            CreateProviderAttemptClaim().IsValid &&
            CandidateRowVersionBinding == CandidateRowVersion;

        public CalendarBookingIntent WithPersistedReceipt(CalendarBookingState? state,
            string? eventId, string? code = null) =>
            new CalendarBookingIntent(OperationId, CandidateId, CandidateRowVersion,
                CandidateWaitingForScheduling, CandidateEmail, LinkedCareerId, CvUrl,
                TaReferenceId, RoomReferenceId, Mode, SelectedStartUtc, SelectedEndUtc, Query,
                ActorId, ScopeId, IntentRowVersion, RequestFingerprint,
                CandidateRowVersionBinding, RequestReceiptCorrelationId, state, eventId, code);

        public CalendarBookingIntent WithActorId(Guid actorId) =>
            new CalendarBookingIntent(OperationId, CandidateId, CandidateRowVersion,
                CandidateWaitingForScheduling, CandidateEmail, LinkedCareerId, CvUrl,
                TaReferenceId, RoomReferenceId, Mode, SelectedStartUtc, SelectedEndUtc, Query,
                actorId, ScopeId, IntentRowVersion, RequestFingerprint,
                CandidateRowVersionBinding, RequestReceiptCorrelationId, PersistedState,
                PersistedEventId, PersistedCode);
    }

    public sealed class CalendarBookingConfirmation
    {
        internal CalendarBookingConfirmation(Guid operationId, Guid candidateId,
            string candidateRowVersion, string eventId, InterviewMode mode,
            string? teamsJoinUrl)
        {
            OperationId = operationId;
            CandidateId = candidateId;
            CandidateRowVersion = candidateRowVersion;
            EventId = eventId;
            Mode = mode;
            TeamsJoinUrl = teamsJoinUrl;
            CandidateAttendeePresent = true;
            InternalAttendeesVerified = true;
        }

        public Guid OperationId { get; }
        public Guid CandidateId { get; }
        public string CandidateRowVersion { get; }
        public string EventId { get; }
        public InterviewMode Mode { get; }
        public string? TeamsJoinUrl { get; }
        public bool CandidateAttendeePresent { get; }
        public bool InternalAttendeesVerified { get; }
    }

    public sealed class CalendarBookingResult
    {
        internal CalendarBookingResult(CalendarBookingState state, string code,
            bool candidateTransitionCommitted, string? eventId = null)
        {
            State = state;
            Code = code;
            CandidateTransitionCommitted = candidateTransitionCommitted;
            EventId = eventId;
        }

        public CalendarBookingState State { get; }
        public string Code { get; }
        public bool CandidateTransitionCommitted { get; }
        public string? EventId { get; }
    }

    public interface ICalendarBookingLifecycle
    {
        CalendarBookingIntent BeginOrRead(CalendarBookingCommand command);
        bool IsCurrent(CalendarBookingIntent intent);
        void RecordExternalEvent(CalendarBookingIntent intent, string eventId);
        void RecordNonConfirmedOutcome(CalendarBookingIntent intent, string state, string code,
            string? eventId);
        bool TryCommitConfirmedOutcome(CalendarBookingIntent intent,
            CalendarBookingConfirmation confirmation);
    }

    public sealed class CalendarBookingCoordinator
    {
        private readonly GraphCalendarBookingAdapter provider;
        private readonly ICalendarBookingLifecycle lifecycle;
        private readonly AvailabilitySettings settings;
        private readonly Func<DateTime> utcNow;
        private readonly IDurableProviderAttemptClaimV2? attemptClaim;

        public CalendarBookingCoordinator(GraphCalendarBookingAdapter provider,
            ICalendarBookingLifecycle lifecycle, AvailabilitySettings settings,
            Func<DateTime>? utcNow = null)
            : this(provider, lifecycle, settings, utcNow, (IDurableProviderAttemptClaimV2?)null)
        {
        }

        public CalendarBookingCoordinator(GraphCalendarBookingAdapter provider,
            ICalendarBookingLifecycle lifecycle, AvailabilitySettings settings,
            Func<DateTime>? utcNow, IDurableProviderAttemptClaim? attemptClaim)
            : this(provider, lifecycle, settings, utcNow, (IDurableProviderAttemptClaimV2?)null)
        {
            _ = attemptClaim;
        }

        public CalendarBookingCoordinator(GraphCalendarBookingAdapter provider,
            ICalendarBookingLifecycle lifecycle, AvailabilitySettings settings,
            Func<DateTime>? utcNow, IDurableProviderAttemptClaimV2? attemptClaim)
        {
            this.provider = provider ?? throw new ArgumentNullException(nameof(provider));
            this.lifecycle = lifecycle ?? throw new ArgumentNullException(nameof(lifecycle));
            this.settings = settings ?? throw new ArgumentNullException(nameof(settings));
            this.utcNow = utcNow ?? (() => DateTime.UtcNow);
            this.attemptClaim = attemptClaim;
        }

        public CalendarBookingResult Book(CalendarBookingCommand command)
        {
            if (!ValidCommand(command))
                return Result(CalendarBookingState.Failed, "INVALID_REQUEST");

            CalendarBookingIntent intent;
            try
            {
                intent = lifecycle.BeginOrRead(command);
            }
            catch (Exception)
            {
                return Result(CalendarBookingState.Failed, "PERSISTENCE_UNAVAILABLE");
            }

            if (intent == null)
                return Result(CalendarBookingState.Failed, "BOOKING_PRECONDITION_FAILED");
            if (intent.PersistedState.HasValue)
                return Replay(command, intent);
            var validation = ValidateIntent(command, intent, utcNow());
            if (validation != null)
                return NonConfirmed(intent, CalendarBookingState.Failed, validation);
            if (!Current(intent))
                return NonConfirmed(intent, CalendarBookingState.Failed, "STALE_SELECTION");

            GraphCalendarEvent? calendarEvent;
            try
            {
                calendarEvent = provider.FindByCorrelation(intent.OperationId);
            }
            catch (GraphCalendarProviderFailure failure)
            {
                return NonConfirmed(intent, FailureState(failure), failure.Code);
            }

            var correlatedEventId = calendarEvent?.Id;
            if (calendarEvent == null)
            {
                AvailabilityResult availability;
                try
                {
                    availability = provider.RecheckAvailability(intent.Query, settings, utcNow);
                }
                catch (GraphCalendarProviderFailure failure)
                {
                    return NonConfirmed(intent, FailureState(failure), failure.Code);
                }
                if (availability.State != QueryState.Available ||
                    !availability.Slots.Any(slot => slot.StartUtc == intent.SelectedStartUtc &&
                        slot.EndUtc == intent.SelectedEndUtc))
                    return NonConfirmed(intent, CalendarBookingState.Failed,
                        availability.Error ?? "SLOT_NOT_FREE");

                if (!Current(intent))
                    return NonConfirmed(intent, CalendarBookingState.Failed, "STALE_SELECTION");

                try
                {
                    calendarEvent = provider.FindByCorrelation(intent.OperationId);
                }
                catch (GraphCalendarProviderFailure failure)
                {
                    return NonConfirmed(intent, FailureState(failure), failure.Code);
                }

                if (calendarEvent == null)
                {
                    if (!Current(intent))
                        return NonConfirmed(intent, CalendarBookingState.Failed, "STALE_SELECTION");
                    if (attemptClaim == null)
                        return Result(CalendarBookingState.ReconciliationRequired,
                            "PROVIDER_ATTEMPT_CLAIM_UNBOUND");

                    if (!intent.HasValidAttemptBinding)
                        return Result(CalendarBookingState.ReconciliationRequired,
                            "PROVIDER_ATTEMPT_BINDING_INVALID");
                    var claim = intent.CreateProviderAttemptClaim();

                    var claimSucceeded = false;
                    var claimOutcomeUnknown = false;
                    try
                    {
                        claimSucceeded = attemptClaim.TryBeginProviderAttempt(claim);
                    }
                    catch (Exception)
                    {
                        claimOutcomeUnknown = true;
                    }

                    if (!claimSucceeded)
                    {
                        try
                        {
                            calendarEvent = provider.FindByCorrelation(intent.OperationId);
                        }
                        catch (GraphCalendarProviderFailure)
                        {
                            return Result(CalendarBookingState.ReconciliationRequired,
                                "PROVIDER_ATTEMPT_RECONCILIATION_REQUIRED");
                        }
                        if (calendarEvent == null)
                            return Result(CalendarBookingState.ReconciliationRequired,
                                claimOutcomeUnknown
                                    ? "PROVIDER_ATTEMPT_CLAIM_UNCERTAIN"
                                    : "PROVIDER_ATTEMPT_ALREADY_CLAIMED");
                        correlatedEventId = calendarEvent.Id;
                    }
                    else
                    {
                        if (!Current(intent))
                            return Result(CalendarBookingState.ReconciliationRequired,
                                "STALE_SELECTION_AFTER_PROVIDER_CLAIM");
                        try
                        {
                            correlatedEventId = provider.CreateEvent(intent);
                        }
                        catch (GraphCalendarProviderFailure failure)
                        {
                            if (!failure.OutcomeUnknown)
                                return NonConfirmed(intent, CalendarBookingState.Failed, failure.Code);
                            try
                            {
                                calendarEvent = provider.FindByCorrelation(intent.OperationId);
                                if (calendarEvent == null || !VerifyRecoveredEvent(calendarEvent, intent))
                                    return NonConfirmed(intent, CalendarBookingState.Indeterminate,
                                        "CREATE_OUTCOME_UNKNOWN");
                                correlatedEventId = calendarEvent.Id;
                                var readback = provider.GetEvent(correlatedEventId);
                                if (readback.Id != correlatedEventId ||
                                    !VerifyRecoveredEvent(readback, intent))
                                    return NonConfirmed(intent, CalendarBookingState.Indeterminate,
                                        "CREATE_OUTCOME_UNKNOWN");
                                calendarEvent = readback;
                            }
                            catch (GraphCalendarProviderFailure)
                            {
                                return NonConfirmed(intent, CalendarBookingState.Indeterminate,
                                    "CREATE_OUTCOME_UNKNOWN");
                            }
                        }
                    }
                }
            }

            if (calendarEvent != null && !VerifyEvent(calendarEvent, intent))
                return NonConfirmed(intent, CalendarBookingState.ReconciliationRequired,
                    "EVENT_CORRELATION_MISMATCH", correlatedEventId);
            if (string.IsNullOrEmpty(correlatedEventId))
                return NonConfirmed(intent, CalendarBookingState.ReconciliationRequired,
                    "EVENT_REFERENCE_MISSING");
            var eventIdentifier = correlatedEventId!;
            try
            {
                lifecycle.RecordExternalEvent(intent, eventIdentifier);
            }
            catch (Exception)
            {
                return Result(CalendarBookingState.ReconciliationRequired,
                    "EVENT_REFERENCE_PERSISTENCE_FAILED", false, eventIdentifier);
            }

            try
            {
                calendarEvent = provider.GetEvent(eventIdentifier);
            }
            catch (GraphCalendarProviderFailure fallbackFailure)
            {
                return NonConfirmed(intent, FailureState(fallbackFailure),
                    fallbackFailure.Code, eventIdentifier);
            }
            if (calendarEvent.Id != eventIdentifier || !VerifyEvent(calendarEvent, intent) ||
                !provider.HasRequiredTa(calendarEvent, intent.Query.TaEmail!))
                return NonConfirmed(intent, CalendarBookingState.ReconciliationRequired,
                    "EVENT_READBACK_MISMATCH", eventIdentifier);

            string? joinUrl = null;
            if (intent.Mode == InterviewMode.Onsite)
            {
                try
                {
                    if (!provider.HasAcceptedRoom(calendarEvent, intent.Query.RoomEmail!))
                        return NonConfirmed(intent, CalendarBookingState.Indeterminate,
                            "ROOM_RESPONSE_PENDING", eventIdentifier);
                }
                catch (GraphCalendarProviderFailure fallbackFailure)
                {
                    return NonConfirmed(intent, FailureState(fallbackFailure),
                        fallbackFailure.Code, eventIdentifier);
                }
            }
            else
            {
                joinUrl = provider.VerifiedTeamsJoinUrl(calendarEvent);
                if (joinUrl == null)
                    return NonConfirmed(intent, CalendarBookingState.ReconciliationRequired,
                        "TEAMS_LINK_MISSING", eventIdentifier);
            }

            if (!Current(intent))
                return NonConfirmed(intent, CalendarBookingState.ReconciliationRequired,
                    "STALE_SELECTION", eventIdentifier);

            bool candidatePresent;
            try
            {
                candidatePresent = provider.HasCandidateAttendee(calendarEvent, intent.CandidateEmail);
                if (!provider.HasExpectedAttendees(calendarEvent, intent, candidatePresent))
                    return NonConfirmed(intent, CalendarBookingState.ReconciliationRequired,
                        "EVENT_ATTENDEE_MISMATCH", eventIdentifier);
                if (!candidatePresent)
                {
                    provider.AddCandidateAttendee(calendarEvent, intent);
                    calendarEvent = provider.GetEvent(eventIdentifier);
                    if (calendarEvent.Id != eventIdentifier || !VerifyEvent(calendarEvent, intent) ||
                        !provider.HasRequiredTa(calendarEvent, intent.Query.TaEmail!) ||
                        intent.Mode == InterviewMode.Onsite &&
                            !provider.HasAcceptedRoom(calendarEvent, intent.Query.RoomEmail!) ||
                        !provider.HasExpectedAttendees(calendarEvent, intent, true))
                        return NonConfirmed(intent, CalendarBookingState.Indeterminate,
                            "INVITATION_READBACK_UNCERTAIN", eventIdentifier);
                    if (intent.Mode == InterviewMode.Online)
                    {
                        joinUrl = provider.VerifiedTeamsJoinUrl(calendarEvent);
                        if (joinUrl == null)
                            return NonConfirmed(intent, CalendarBookingState.ReconciliationRequired,
                                "TEAMS_LINK_MISSING", eventIdentifier);
                    }
                    candidatePresent = provider.HasCandidateAttendee(calendarEvent,
                        intent.CandidateEmail);
                }
            }
            catch (GraphCalendarProviderFailure failure)
            {
                if (failure.Code == "ATTENDEE_UPDATE_CONCURRENCY_UNVERIFIED" ||
                    failure.Code == "ATTENDEE_UPDATE_CONFLICT")
                    return NonConfirmed(intent, CalendarBookingState.ReconciliationRequired,
                        failure.Code, eventIdentifier);
                var fallbackFailureCode = "INVITATION_READBACK_UNCERTAIN";
                try
                {
                    calendarEvent = provider.GetEvent(eventIdentifier);
                    candidatePresent = calendarEvent.Id == eventIdentifier &&
                        VerifyEvent(calendarEvent, intent) &&
                        provider.HasRequiredTa(calendarEvent, intent.Query.TaEmail!);
                    if (candidatePresent && intent.Mode == InterviewMode.Onsite)
                        candidatePresent = provider.HasAcceptedRoom(calendarEvent,
                            intent.Query.RoomEmail!);
                    else if (candidatePresent)
                    {
                        joinUrl = provider.VerifiedTeamsJoinUrl(calendarEvent);
                        candidatePresent = joinUrl != null;
                        if (!candidatePresent) fallbackFailureCode = "TEAMS_LINK_MISSING";
                    }
                    candidatePresent = candidatePresent &&
                        provider.HasCandidateAttendee(calendarEvent, intent.CandidateEmail) &&
                        provider.HasExpectedAttendees(calendarEvent, intent, true);
                }
                catch (GraphCalendarProviderFailure fallbackFailure)
                {
                    return NonConfirmed(intent, FailureState(fallbackFailure),
                        fallbackFailure.Code, eventIdentifier);
                }
                if (!candidatePresent)
                    return NonConfirmed(intent, CalendarBookingState.Indeterminate,
                        fallbackFailureCode, eventIdentifier);
            }

            if (!candidatePresent || !Current(intent))
                return NonConfirmed(intent, CalendarBookingState.ReconciliationRequired,
                    "STALE_SELECTION", eventIdentifier);

            var confirmation = new CalendarBookingConfirmation(intent.OperationId,
                intent.CandidateId, intent.CandidateRowVersion, eventIdentifier,
                intent.Mode, joinUrl);
            try
            {
                if (!lifecycle.TryCommitConfirmedOutcome(intent, confirmation))
                    return NonConfirmed(intent, CalendarBookingState.ReconciliationRequired,
                        "OUTCOME_NOT_COMMITTED", eventIdentifier);
            }
            catch (Exception)
            {
                return Result(CalendarBookingState.ReconciliationRequired,
                    "OUTCOME_PERSISTENCE_UNCERTAIN", false, eventIdentifier);
            }
            return Result(CalendarBookingState.Confirmed, "CONFIRMED", true, eventIdentifier);
        }

        private bool VerifyRecoveredEvent(GraphCalendarEvent calendarEvent, CalendarBookingIntent intent)
        {
            if (!VerifyEvent(calendarEvent, intent) ||
                !provider.HasRequiredTa(calendarEvent, intent.Query.TaEmail!))
                return false;
            var candidatePresent = provider.HasCandidateAttendee(calendarEvent, intent.CandidateEmail);
            return provider.HasExpectedAttendees(calendarEvent, intent, candidatePresent) &&
                (intent.Mode == InterviewMode.Onsite
                    ? provider.HasAcceptedRoom(calendarEvent, intent.Query.RoomEmail!)
                    : provider.VerifiedTeamsJoinUrl(calendarEvent) != null);
        }

        private CalendarBookingResult NonConfirmed(CalendarBookingIntent intent,
            CalendarBookingState state, string code, string? eventId = null)
        {
            try
            {
                lifecycle.RecordNonConfirmedOutcome(intent, state.ToString(), code, eventId);
            }
            catch (Exception)
            {
                return Result(CalendarBookingState.ReconciliationRequired,
                    "OUTCOME_PERSISTENCE_FAILED", false, eventId);
            }
            return Result(state, code, false, eventId);
        }

        private static CalendarBookingResult Replay(CalendarBookingCommand command,
            CalendarBookingIntent intent)
        {
            if (!intent.PersistedState.HasValue)
                return Result(CalendarBookingState.ReconciliationRequired, "TERMINAL_RECEIPT_INVALID");
            if (!Enum.IsDefined(typeof(CalendarBookingState), intent.PersistedState.Value))
                return Result(CalendarBookingState.ReconciliationRequired, "TERMINAL_RECEIPT_INVALID");
            if (intent.OperationId != command.OperationId || intent.CandidateId != command.CandidateId ||
                intent.CandidateRowVersion != command.ExpectedCandidateRowVersion ||
                intent.Mode != command.Mode || intent.SelectedStartUtc != command.SelectedStartUtc ||
                intent.SelectedEndUtc != command.SelectedEndUtc)
                return Result(CalendarBookingState.Failed, "IDEMPOTENCY_CONFLICT");

            if (intent.PersistedState == CalendarBookingState.Confirmed)
            {
                if (string.IsNullOrWhiteSpace(intent.PersistedEventId) ||
                    intent.RequestReceiptCorrelationId == Guid.Empty ||
                    !string.Equals(intent.PersistedCode, "CONFIRMED", StringComparison.Ordinal))
                    return Result(CalendarBookingState.ReconciliationRequired,
                        "CONFIRMED_RECEIPT_INVALID");
                return Result(CalendarBookingState.Confirmed, "CONFIRMED", true,
                    intent.PersistedEventId);
            }

            if (!IsSafeReceiptCode(intent.PersistedCode))
                return Result(CalendarBookingState.ReconciliationRequired,
                    "TERMINAL_RECEIPT_INVALID", false, intent.PersistedEventId);
            return Result(intent.PersistedState.Value, intent.PersistedCode!, false,
                intent.PersistedEventId);
        }

        private static bool IsSafeReceiptCode(string? code) =>
            code != null && code.Length > 0 && code.Length <= 40 &&
            code.All(character => character >= 'A' && character <= 'Z' ||
                character >= '0' && character <= '9' || character == '_');

        private bool Current(CalendarBookingIntent intent)
        {
            try { return lifecycle.IsCurrent(intent); }
            catch (Exception) { return false; }
        }

        private static bool ValidCommand(CalendarBookingCommand command) =>
            command != null && command.OperationId != Guid.Empty && command.CandidateId != Guid.Empty &&
            !string.IsNullOrWhiteSpace(command.ExpectedCandidateRowVersion) &&
            (command.Mode == InterviewMode.Online || command.Mode == InterviewMode.Onsite) &&
            command.SelectedStartUtc.Kind == DateTimeKind.Utc &&
            command.SelectedEndUtc.Kind == DateTimeKind.Utc &&
            command.SelectedEndUtc > command.SelectedStartUtc;

        private string? ValidateIntent(CalendarBookingCommand command,
            CalendarBookingIntent intent, DateTime nowUtc)
        {
            if (intent == null || intent.OperationId != command.OperationId ||
                intent.CandidateId != command.CandidateId || intent.Mode != command.Mode ||
                intent.CandidateRowVersion != command.ExpectedCandidateRowVersion ||
                intent.SelectedStartUtc != command.SelectedStartUtc ||
                intent.SelectedEndUtc != command.SelectedEndUtc ||
                !intent.CandidateWaitingForScheduling || intent.LinkedCareerId == Guid.Empty ||
                intent.TaReferenceId == Guid.Empty || intent.Query.Mode != intent.Mode ||
                intent.Query.TaEmail == null || !intent.Query.TaActive ||
                intent.Mode == InterviewMode.Onsite && (intent.RoomReferenceId == null ||
                    intent.RoomReferenceId == Guid.Empty || intent.Query.LocationActive != true ||
                    intent.Query.RoomEmail == null) ||
                intent.Mode == InterviewMode.Online && (intent.RoomReferenceId != null ||
                    intent.Query.LocationActive != null || intent.Query.RoomEmail != null))
                return "BOOKING_PRECONDITION_FAILED";

            if (!IsValidHttpsUrl(intent.CvUrl) || !IsValidMailbox(intent.CandidateEmail) ||
                intent.SelectedStartUtc < intent.Query.StartUtc ||
                intent.SelectedEndUtc > intent.Query.EndUtc ||
                intent.SelectedEndUtc - intent.SelectedStartUtc !=
                    TimeSpan.FromMinutes(intent.Query.DurationMinutes) ||
                AvailabilityRules.ValidateQuery(intent.Query, settings, nowUtc) != null)
                return "BOOKING_PRECONDITION_FAILED";
            return null;
        }

        internal static bool VerifyEvent(GraphCalendarEvent calendarEvent,
            CalendarBookingIntent intent) =>
            string.Equals(calendarEvent.TransactionId, intent.OperationId.ToString("D"),
                StringComparison.OrdinalIgnoreCase) &&
            string.Equals(calendarEvent.CorrelationId, intent.OperationId.ToString("D"),
                StringComparison.OrdinalIgnoreCase) &&
            calendarEvent.StartUtc == intent.SelectedStartUtc &&
            calendarEvent.EndUtc == intent.SelectedEndUtc;

        private static bool IsValidHttpsUrl(string value) =>
            Uri.TryCreate(value, UriKind.Absolute, out var uri) &&
            uri.Scheme == Uri.UriSchemeHttps && uri.UserInfo.Length == 0;

        private static bool IsValidMailbox(string value)
        {
            try
            {
                var address = new MailAddress(value.Trim()).Address;
                return string.Equals(address, value.Trim(), StringComparison.OrdinalIgnoreCase);
            }
            catch (FormatException) { return false; }
        }

        private static CalendarBookingState FailureState(GraphCalendarProviderFailure failure) =>
            failure.Code == "CORRELATION_AMBIGUOUS"
                ? CalendarBookingState.ReconciliationRequired
                : failure.OutcomeUnknown ? CalendarBookingState.Indeterminate : CalendarBookingState.Failed;

        private static CalendarBookingResult Result(CalendarBookingState state, string code,
            bool candidateChanged = false, string? eventId = null) =>
            new CalendarBookingResult(state, code, candidateChanged, eventId);
    }
}
