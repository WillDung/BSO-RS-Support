using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;

namespace os_sr_avqg
{
    public sealed class AuthenticatedBookingCaller
    {
        internal AuthenticatedBookingCaller(Guid actorId)
        {
            if (actorId == Guid.Empty) throw new ArgumentException("ACTOR_REQUIRED", nameof(actorId));
            ActorId = actorId;
        }

        public Guid ActorId { get; }
    }

    public sealed class CandidateBookingAuthorization
    {
        internal CandidateBookingAuthorization(Guid actorId, Guid candidateId, Guid? scopeId,
            int currentStatus, string candidateRowVersion, IEnumerable<InterviewMode> allowedModes,
            IEnumerable<int> allowedDurationsMinutes)
        {
            ActorId = actorId;
            CandidateId = candidateId;
            ScopeId = scopeId;
            CurrentStatus = currentStatus;
            CandidateRowVersion = candidateRowVersion ?? "";
            AllowedModes = Array.AsReadOnly((allowedModes ?? Array.Empty<InterviewMode>()).Distinct().ToArray());
            AllowedDurationsMinutes = Array.AsReadOnly(
                (allowedDurationsMinutes ?? Array.Empty<int>()).Distinct().ToArray());
        }

        public Guid ActorId { get; }
        public Guid CandidateId { get; }
        public Guid? ScopeId { get; }
        public int CurrentStatus { get; }
        public string CandidateRowVersion { get; }
        public IReadOnlyList<InterviewMode> AllowedModes { get; }
        public IReadOnlyList<int> AllowedDurationsMinutes { get; }
    }

    public interface ICandidateBookingAuthorizationStore
    {
        CandidateBookingAuthorization Resolve(AuthenticatedBookingCaller caller, Guid candidateId);
    }

    public sealed class CandidateBookingOperationStatus
    {
        internal CandidateBookingOperationStatus(Guid actorId, Guid? scopeId, Guid candidateId,
            Guid operationId, string expectedCandidateRowVersion, InterviewMode mode, string state,
            bool candidateTransitionCommitted, string? eventId, DateTime? selectedStartUtc,
            DateTime? selectedEndUtc, string? code)
        {
            ActorId = actorId;
            ScopeId = scopeId;
            CandidateId = candidateId;
            OperationId = operationId;
            ExpectedCandidateRowVersion = expectedCandidateRowVersion ?? "";
            Mode = mode;
            State = state ?? "";
            CandidateTransitionCommitted = candidateTransitionCommitted;
            EventId = eventId;
            SelectedStartUtc = selectedStartUtc;
            SelectedEndUtc = selectedEndUtc;
            Code = code;
        }

        public Guid ActorId { get; }
        public Guid? ScopeId { get; }
        public Guid CandidateId { get; }
        public Guid OperationId { get; }
        public string ExpectedCandidateRowVersion { get; }
        public InterviewMode Mode { get; }
        public string State { get; }
        public bool CandidateTransitionCommitted { get; }
        public string? EventId { get; }
        public DateTime? SelectedStartUtc { get; }
        public DateTime? SelectedEndUtc { get; }
        public string? Code { get; }
    }

    public interface IBookingOperationStatusReader
    {
        CandidateBookingOperationStatus? FindActiveOperation(
            AuthenticatedBookingCaller caller, Guid candidateId, Guid scopeId);
        CandidateBookingOperationStatus? ReadOperation(
            AuthenticatedBookingCaller caller, Guid candidateId, Guid operationId, Guid scopeId);
    }

    public interface ICalendarBookingCoordinatorFactory
    {
        CalendarBookingCoordinator Create(AuthenticatedBookingCaller caller);
    }

    public interface IBookingTransactionalIntentWriter
    {
        void CreateOrRead(AuthenticatedBookingCaller caller, CalendarBookingCommand command);
    }

    public interface IBookingTransactionalIntentVerifier
    {
        void VerifyExisting(AuthenticatedBookingCaller caller, CalendarBookingCommand command);
    }

    public sealed class CandidateBookingCapabilityV1
    {
        internal CandidateBookingCapabilityV1(Guid candidateId, bool enabled,
            string expectedCandidateRowVersion, string capabilityToken, DateTime? expiresAtUtc,
            IEnumerable<string> allowedModes, CandidateBookingOperationStatus? activeOperation)
        {
            ContractVersion = 1;
            CandidateId = candidateId;
            Enabled = enabled;
            ExpectedCandidateRowVersion = expectedCandidateRowVersion;
            CapabilityToken = capabilityToken;
            ExpiresAtUtc = expiresAtUtc.HasValue
                ? expiresAtUtc.Value.ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'",
                    CultureInfo.InvariantCulture)
                : "";
            AllowedModes = Array.AsReadOnly(allowedModes.ToArray());
            ActiveOperation = activeOperation == null ? null : ToResult(activeOperation);
        }

        public int ContractVersion { get; }
        public Guid CandidateId { get; }
        public bool Enabled { get; }
        public string ExpectedCandidateRowVersion { get; }
        public string CapabilityToken { get; }
        public string ExpiresAtUtc { get; }
        public IReadOnlyList<string> AllowedModes { get; }
        public CandidateBookingResultV1? ActiveOperation { get; }

        private static CandidateBookingResultV1 ToResult(CandidateBookingOperationStatus status) =>
            new CandidateBookingResultV1(status.CandidateId, status.OperationId, status.State,
                status.CandidateTransitionCommitted, status.EventId, status.SelectedStartUtc,
                status.SelectedEndUtc, status.Code);
    }

    public sealed class CandidateBookingSubmitV1
    {
        public CandidateBookingSubmitV1(Guid operationId, Guid candidateId,
            string expectedCandidateRowVersion, string capabilityToken, string mode, DateTime selectedStartUtc,
            DateTime selectedEndUtc)
        {
            OperationId = operationId;
            CandidateId = candidateId;
            ExpectedCandidateRowVersion = expectedCandidateRowVersion ?? "";
            CapabilityToken = capabilityToken ?? "";
            Mode = mode ?? "";
            SelectedStartUtc = selectedStartUtc;
            SelectedEndUtc = selectedEndUtc;
        }

        public int ContractVersion => 1;
        public Guid OperationId { get; }
        public Guid CandidateId { get; }
        public string ExpectedCandidateRowVersion { get; }
        public string CapabilityToken { get; }
        public string Mode { get; }
        public DateTime SelectedStartUtc { get; }
        public DateTime SelectedEndUtc { get; }
    }

    public sealed class CandidateBookingResultV1
    {
        internal CandidateBookingResultV1(Guid candidateId, Guid operationId, string state,
            bool candidateTransitionCommitted, string? eventId, DateTime? selectedStartUtc,
            DateTime? selectedEndUtc, string? code)
        {
            ContractVersion = 1;
            CandidateId = candidateId;
            OperationId = operationId;
            State = state;
            CandidateTransitionCommitted = candidateTransitionCommitted;
            EventId = eventId;
            SelectedStartUtc = FormatUtc(selectedStartUtc);
            SelectedEndUtc = FormatUtc(selectedEndUtc);
            Code = code;
        }

        public int ContractVersion { get; }
        public Guid CandidateId { get; }
        public Guid OperationId { get; }
        public string State { get; }
        public bool CandidateTransitionCommitted { get; }
        public string? EventId { get; }
        public string? SelectedStartUtc { get; }
        public string? SelectedEndUtc { get; }
        public string? Code { get; }

        internal static CandidateBookingResultV1 FromCoordinator(CalendarBookingCommand command,
            CalendarBookingResult result) =>
            new CandidateBookingResultV1(command.CandidateId, command.OperationId,
                result.State.ToString(), result.CandidateTransitionCommitted, result.EventId,
                result.State == CalendarBookingState.Confirmed ? command.SelectedStartUtc : null,
                result.State == CalendarBookingState.Confirmed ? command.SelectedEndUtc : null,
                result.Code);

        private static string? FormatUtc(DateTime? value)
        {
            if (!value.HasValue) return null;
            if (value.Value.Kind != DateTimeKind.Utc)
                throw new InvalidOperationException("BOOKING_RESULT_TIME_NOT_UTC");
            return value.Value.ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'",
                CultureInfo.InvariantCulture);
        }
    }

    public sealed class CandidateBookingContractException : Exception
    {
        public CandidateBookingContractException(string code) : base(code) { }
    }

    public sealed class CandidateBookingContractService
    {
        private const int MaximumCapabilityAgeSeconds = 120;
        private readonly ICandidateBookingAuthorizationStore authorization;
        private readonly IBookingOperationStatusReader statusReader;
        private readonly ICalendarBookingCoordinatorFactory coordinators;
        private readonly IBookingCapabilityGrantStore capabilityGrants;
        private readonly int waitingStatus;
        private readonly bool compositionEnabled;
        private readonly Func<DateTime> utcNow;
        private readonly IBookingTransactionalIntentWriter? transactionalIntents;

        public CandidateBookingContractService(ICandidateBookingAuthorizationStore authorization,
            IBookingOperationStatusReader statusReader,
            ICalendarBookingCoordinatorFactory coordinators,
            IBookingCapabilityGrantStore capabilityGrants, int waitingStatus,
            bool compositionEnabled, Func<DateTime>? utcNow = null)
        {
            this.authorization = authorization ?? throw new ArgumentNullException(nameof(authorization));
            this.statusReader = statusReader ?? throw new ArgumentNullException(nameof(statusReader));
            this.coordinators = coordinators ?? throw new ArgumentNullException(nameof(coordinators));
            this.capabilityGrants = capabilityGrants ??
                throw new ArgumentNullException(nameof(capabilityGrants));
            this.waitingStatus = waitingStatus;
            this.compositionEnabled = compositionEnabled;
            this.utcNow = utcNow ?? (() => DateTime.UtcNow);
        }

        internal CandidateBookingContractService(ICandidateBookingAuthorizationStore authorization,
            IBookingOperationStatusReader statusReader,
            ICalendarBookingCoordinatorFactory coordinators,
            IBookingCapabilityGrantStore capabilityGrants, int waitingStatus,
            bool compositionEnabled, IBookingTransactionalIntentWriter transactionalIntents,
            Func<DateTime>? utcNow = null)
            : this(authorization, statusReader, coordinators, capabilityGrants, waitingStatus,
                compositionEnabled, utcNow)
        {
            this.transactionalIntents = transactionalIntents ??
                throw new ArgumentNullException(nameof(transactionalIntents));
        }

        public CandidateBookingCapabilityV1 GetCapability(
            AuthenticatedBookingCaller caller, Guid candidateId)
        {
            var candidate = Authorize(caller, candidateId);
            CandidateBookingOperationStatus? active = null;
            if (candidate.ScopeId.HasValue)
                active = statusReader.FindActiveOperation(caller, candidateId, candidate.ScopeId.Value);
            if (active != null && (active.ActorId != caller.ActorId ||
                active.ScopeId != candidate.ScopeId || active.CandidateId != candidateId))
                throw new CandidateBookingContractException("BOOKING_OPERATION_SCOPE_MISMATCH");
            var modes = candidate.AllowedModes
                .Where(mode => mode == InterviewMode.Online || mode == InterviewMode.Onsite)
                .Select(mode => mode == InterviewMode.Online ? "Online" : "Onsite")
                .ToArray();
            var enabled = compositionEnabled && candidate.ScopeId.HasValue &&
                candidate.CurrentStatus == waitingStatus &&
                !string.IsNullOrWhiteSpace(candidate.CandidateRowVersion) &&
                modes.Length > 0 && candidate.AllowedDurationsMinutes.Count > 0 &&
                active == null;
            var now = utcNow();
            if (now.Kind != DateTimeKind.Utc)
                throw new CandidateBookingContractException("SERVER_CLOCK_INVALID");
            string token = "";
            DateTime? expiresAtUtc = null;
            if (enabled)
            {
                expiresAtUtc = now.AddSeconds(MaximumCapabilityAgeSeconds);
                token = capabilityGrants.Issue(caller, candidate, expiresAtUtc.Value, now);
            }
            return new CandidateBookingCapabilityV1(candidateId, enabled,
                enabled ? candidate.CandidateRowVersion : "", token,
                expiresAtUtc,
                enabled ? modes : Array.Empty<string>(), active);
        }

        public CandidateBookingResultV1 Submit(AuthenticatedBookingCaller caller,
            CandidateBookingSubmitV1 request)
        {
            if (request == null || request.ContractVersion != 1 ||
                request.OperationId == Guid.Empty || request.CandidateId == Guid.Empty)
                throw new CandidateBookingContractException("BOOKING_REQUEST_INVALID");
            var candidate = Authorize(caller, request.CandidateId);
            var mode = ParseMode(request.Mode);
            var command = new CalendarBookingCommand(request.OperationId, request.CandidateId,
                request.ExpectedCandidateRowVersion, mode, request.SelectedStartUtc,
                request.SelectedEndUtc);
            if (candidate.ScopeId.HasValue)
            {
                var existing = statusReader.ReadOperation(caller, request.CandidateId,
                    request.OperationId, candidate.ScopeId.Value);
                if (existing != null)
                {
                    if (existing.ActorId != caller.ActorId ||
                        existing.ScopeId != candidate.ScopeId ||
                        existing.CandidateId != request.CandidateId ||
                        existing.OperationId != request.OperationId ||
                        existing.ExpectedCandidateRowVersion != request.ExpectedCandidateRowVersion ||
                        existing.Mode != mode ||
                        existing.SelectedStartUtc != request.SelectedStartUtc ||
                        existing.SelectedEndUtc != request.SelectedEndUtc)
                        throw new CandidateBookingContractException("BOOKING_IDEMPOTENCY_CONFLICT");
                    if (transactionalIntents != null)
                    {
                        if (!(transactionalIntents is IBookingTransactionalIntentVerifier verifier))
                            throw new CandidateBookingContractException("BOOKING_REPLAY_VERIFICATION_UNAVAILABLE");
                        verifier.VerifyExisting(caller, command);
                    }
                    return new CandidateBookingResultV1(existing.CandidateId, existing.OperationId,
                        existing.State, existing.CandidateTransitionCommitted, existing.EventId,
                        existing.SelectedStartUtc, existing.SelectedEndUtc, existing.Code);
                }
            }
            if (candidate.ScopeId.HasValue)
            {
                var active = statusReader.FindActiveOperation(caller, request.CandidateId,
                    candidate.ScopeId.Value);
                if (active != null)
                {
                    if (active.ActorId != caller.ActorId ||
                        active.ScopeId != candidate.ScopeId ||
                        active.CandidateId != request.CandidateId)
                        throw new CandidateBookingContractException("BOOKING_OPERATION_SCOPE_MISMATCH");
                    throw new CandidateBookingContractException("BOOKING_OPERATION_ACTIVE");
                }
            }
            var now = utcNow();
            if (now.Kind != DateTimeKind.Utc)
                throw new CandidateBookingContractException("SERVER_CLOCK_INVALID");
            var durationMinutes = (request.SelectedEndUtc - request.SelectedStartUtc).TotalMinutes;
            if (!compositionEnabled || !candidate.ScopeId.HasValue ||
                candidate.CurrentStatus != waitingStatus ||
                !string.Equals(candidate.CandidateRowVersion,
                    request.ExpectedCandidateRowVersion, StringComparison.Ordinal) ||
                !candidate.AllowedModes.Contains(mode) ||
                !candidate.AllowedDurationsMinutes.Contains((int)durationMinutes) ||
                durationMinutes != Math.Truncate(durationMinutes) ||
                request.SelectedStartUtc.Kind != DateTimeKind.Utc ||
                request.SelectedEndUtc.Kind != DateTimeKind.Utc ||
                request.SelectedEndUtc <= request.SelectedStartUtc ||
                request.SelectedStartUtc.Minute % AvailabilitySettings.IntervalMinutes != 0 ||
                request.SelectedStartUtc.Second != 0 ||
                request.SelectedStartUtc.Ticks % TimeSpan.TicksPerSecond != 0 ||
                request.SelectedEndUtc.Minute % AvailabilitySettings.IntervalMinutes != 0 ||
                request.SelectedEndUtc.Second != 0 ||
                request.SelectedEndUtc.Ticks % TimeSpan.TicksPerSecond != 0)
                throw new CandidateBookingContractException("BOOKING_SELECTION_STALE_OR_INVALID");
            if (request.SelectedStartUtc <= now)
                throw new CandidateBookingContractException("BOOKING_SELECTION_STALE_OR_INVALID");
            if (!capabilityGrants.TryConsume(request.CapabilityToken, caller, candidate,
                mode, (int)durationMinutes, request.OperationId, now))
                throw new CandidateBookingContractException("BOOKING_CAPABILITY_EXPIRED_OR_CONSUMED");

            if (transactionalIntents != null)
            {
                transactionalIntents.CreateOrRead(caller, command);
                var persisted = statusReader.ReadOperation(caller, request.CandidateId,
                    request.OperationId, candidate.ScopeId!.Value);
                if (persisted == null || persisted.ActorId != caller.ActorId ||
                    persisted.ScopeId != candidate.ScopeId || persisted.CandidateId != request.CandidateId ||
                    persisted.OperationId != request.OperationId ||
                    persisted.ExpectedCandidateRowVersion != request.ExpectedCandidateRowVersion ||
                    persisted.Mode != mode || persisted.SelectedStartUtc != request.SelectedStartUtc ||
                    persisted.SelectedEndUtc != request.SelectedEndUtc ||
                    persisted.State != "Pending" || persisted.CandidateTransitionCommitted ||
                    !string.IsNullOrEmpty(persisted.EventId))
                    throw new CandidateBookingContractException("BOOKING_PERSISTENCE_MISMATCH");
                return new CandidateBookingResultV1(persisted.CandidateId, persisted.OperationId,
                    persisted.State, persisted.CandidateTransitionCommitted, persisted.EventId,
                    persisted.SelectedStartUtc, persisted.SelectedEndUtc, persisted.Code);
            }
            var result = coordinators.Create(caller).Book(command);
            return CandidateBookingResultV1.FromCoordinator(command, result);
        }

        public void RevokeCapability(AuthenticatedBookingCaller caller, Guid candidateId,
            string capabilityToken)
        {
            var candidate = Authorize(caller, candidateId);
            if (!candidate.ScopeId.HasValue)
                throw new CandidateBookingContractException("BOOKING_AUTHORIZATION_REQUIRED");
            capabilityGrants.Revoke(capabilityToken, caller, candidate);
        }

        public CandidateBookingResultV1 GetStatus(AuthenticatedBookingCaller caller,
            Guid candidateId, Guid operationId)
        {
            if (operationId == Guid.Empty)
                throw new CandidateBookingContractException("BOOKING_OPERATION_INVALID");
            var candidate = Authorize(caller, candidateId);
            if (!candidate.ScopeId.HasValue)
                throw new CandidateBookingContractException("BOOKING_OPERATION_NOT_FOUND");
            var status = statusReader.ReadOperation(caller, candidateId, operationId,
                candidate.ScopeId.Value);
            if (status == null || status.ActorId != caller.ActorId ||
                status.ScopeId != candidate.ScopeId ||
                status.CandidateId != candidateId || status.OperationId != operationId)
                throw new CandidateBookingContractException("BOOKING_OPERATION_NOT_FOUND");
            return new CandidateBookingResultV1(status.CandidateId, status.OperationId,
                status.State, status.CandidateTransitionCommitted, status.EventId,
                status.SelectedStartUtc, status.SelectedEndUtc, status.Code);
        }

        private CandidateBookingAuthorization Authorize(
            AuthenticatedBookingCaller caller, Guid candidateId)
        {
            if (caller == null || caller.ActorId == Guid.Empty || candidateId == Guid.Empty)
                throw new CandidateBookingContractException("BOOKING_AUTHORIZATION_REQUIRED");
            var candidate = authorization.Resolve(caller, candidateId);
            if (candidate == null || candidate.ActorId != caller.ActorId ||
                candidate.CandidateId != candidateId)
                throw new CandidateBookingContractException("BOOKING_AUTHORIZATION_REQUIRED");
            return candidate;
        }

        private static InterviewMode ParseMode(string value) =>
            value == "Online" ? InterviewMode.Online :
            value == "Onsite" ? InterviewMode.Onsite :
            throw new CandidateBookingContractException("BOOKING_MODE_INVALID");
    }
}
