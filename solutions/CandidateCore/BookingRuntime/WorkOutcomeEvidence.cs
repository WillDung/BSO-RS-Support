#nullable disable
using System;

namespace BsoRs.BookingRuntime
{
    public enum EvidenceDisposition { Unknown, Confirmed, Failed }

    // Produced only by a server-owned verifier; never deserialize this as client input.
    public sealed class OutcomeEvidence
    {
        public OutcomeEvidence(Guid operationId, Guid candidateId, Guid actorId,
            string fingerprint, Guid? scopeId, string intentVersion, Guid receiptCorrelationId,
            Guid queryCorrelationId, string referenceFingerprint, Guid leaseId, long fence,
            EvidenceDisposition disposition, string eventId)
        {
            OperationId = operationId;
            CandidateId = candidateId;
            ActorId = actorId;
            Fingerprint = fingerprint;
            ScopeId = scopeId;
            IntentVersion = intentVersion;
            ReceiptCorrelationId = receiptCorrelationId;
            QueryCorrelationId = queryCorrelationId;
            ReferenceFingerprint = referenceFingerprint;
            LeaseId = leaseId;
            Fence = fence;
            Disposition = disposition;
            EventId = eventId;
        }

        public Guid OperationId { get; }
        public Guid CandidateId { get; }
        public Guid ActorId { get; }
        public string Fingerprint { get; }
        public Guid? ScopeId { get; }
        public string IntentVersion { get; }
        public Guid ReceiptCorrelationId { get; }
        public Guid QueryCorrelationId { get; }
        public string ReferenceFingerprint { get; }
        public Guid LeaseId { get; }
        public long Fence { get; }
        public EvidenceDisposition Disposition { get; }
        public string EventId { get; }
    }
}
