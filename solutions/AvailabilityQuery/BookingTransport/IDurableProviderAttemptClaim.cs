using System;
using System.Linq;

namespace os_sr_avqg.BookingTransport
{
    public sealed class DurableProviderAttemptClaim
    {
        public DurableProviderAttemptClaim(Guid operationId, Guid candidateId, Guid actorId,
            Guid? scopeId, string candidateRowVersion, string intentRowVersion,
            string requestFingerprint, Guid requestReceiptCorrelationId,
            Guid careerId, Guid taReferenceId, Guid? roomReferenceId, InterviewMode mode,
            DateTime selectedStartUtc, DateTime selectedEndUtc)
        {
            OperationId = operationId;
            CandidateId = candidateId;
            ActorId = actorId;
            ScopeId = scopeId;
            CandidateRowVersion = candidateRowVersion ?? "";
            IntentRowVersion = intentRowVersion ?? "";
            RequestFingerprint = requestFingerprint ?? "";
            RequestReceiptCorrelationId = requestReceiptCorrelationId;
            CareerId = careerId;
            TaReferenceId = taReferenceId;
            RoomReferenceId = roomReferenceId;
            Mode = mode;
            SelectedStartUtc = selectedStartUtc;
            SelectedEndUtc = selectedEndUtc;
        }

        public Guid OperationId { get; }
        public Guid CandidateId { get; }
        public Guid ActorId { get; }
        public Guid? ScopeId { get; }
        public string CandidateRowVersion { get; }
        public string IntentRowVersion { get; }
        public string RequestFingerprint { get; }
        public Guid RequestReceiptCorrelationId { get; }
        public Guid CareerId { get; }
        public Guid TaReferenceId { get; }
        public Guid? RoomReferenceId { get; }
        public InterviewMode Mode { get; }
        public DateTime SelectedStartUtc { get; }
        public DateTime SelectedEndUtc { get; }

        public bool IsValid =>
            OperationId != Guid.Empty && CandidateId != Guid.Empty && ActorId != Guid.Empty &&
            !string.IsNullOrWhiteSpace(CandidateRowVersion) &&
            !string.IsNullOrWhiteSpace(IntentRowVersion) &&
            IsFingerprint(RequestFingerprint) &&
            RequestReceiptCorrelationId != Guid.Empty && CareerId != Guid.Empty &&
            TaReferenceId != Guid.Empty &&
            (Mode == InterviewMode.Online && !RoomReferenceId.HasValue ||
                Mode == InterviewMode.Onsite && RoomReferenceId.HasValue &&
                RoomReferenceId.Value != Guid.Empty) &&
            SelectedStartUtc.Kind == DateTimeKind.Utc &&
            SelectedEndUtc.Kind == DateTimeKind.Utc && SelectedEndUtc > SelectedStartUtc;

        private static bool IsFingerprint(string value) =>
            value.Length == 64 && value.All(Uri.IsHexDigit);
    }

    public interface IDurableProviderAttemptClaim
    {
        bool TryBeginProviderAttempt(Guid operationId);
    }

    public interface IDurableProviderAttemptClaimV2
    {
        bool TryBeginProviderAttempt(DurableProviderAttemptClaim claim);
    }
}
