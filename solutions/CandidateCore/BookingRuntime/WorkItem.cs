using System;

namespace BsoRs.BookingRuntime
{
    public enum WorkState { Requested, Leased, Claimed, ExternalCreated, Indeterminate, Confirmed, Failed }

    public sealed class WorkItem
    {
        public WorkItem(Guid operationId, Guid candidateId, Guid actorId, string fingerprint,
            Guid? scopeId, string intentVersion, Guid receiptCorrelationId, Guid queryCorrelationId,
            string referenceFingerprint, string version, WorkState state, long fence,
            Guid leaseId, DateTime leaseUntilUtc)
            : this(operationId, candidateId, actorId, fingerprint, scopeId, intentVersion,
                receiptCorrelationId, queryCorrelationId, referenceFingerprint, version, state,
                fence, leaseId, leaseUntilUtc, null)
        {
        }

        public WorkItem(Guid operationId, Guid candidateId, Guid actorId, string fingerprint,
            Guid? scopeId, string intentVersion, Guid receiptCorrelationId, Guid queryCorrelationId,
            string referenceFingerprint, string version, WorkState state, long fence,
            Guid leaseId, DateTime leaseUntilUtc, string externalEventId)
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
            Version = version;
            State = state;
            Fence = fence;
            LeaseId = leaseId;
            LeaseUntilUtc = leaseUntilUtc;
            ExternalEventId = externalEventId;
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
        public string Version { get; }
        public WorkState State { get; }
        public long Fence { get; }
        public Guid LeaseId { get; }
        public DateTime LeaseUntilUtc { get; }
        public string ExternalEventId { get; }
    }

    // Every mutating method must be a single durable transaction with the predicates
    // documented in P0_RUNTIME_C.md. A false result means no mutation occurred.
    public interface IWorkItemStore
    {
        WorkItem Read(Guid operationId);
        bool TryLease(WorkItem expected, Guid leaseId, DateTime nowUtc, DateTime untilUtc);
        bool TryReserve(WorkItem leased, DateTime nowUtc);
        bool TryMarkUncertain(WorkItem reserved, DateTime nowUtc);
        bool TryCommit(WorkItem reserved, OutcomeEvidence evidence, DateTime nowUtc);
    }

    // The handle is an untrusted lookup key to independently authenticated evidence.
    public interface IWorkItemCheckpointStore
    {
        bool IsCheckpointReady(WorkItem expected);
        bool TryCheckpoint(WorkItem expected, string evidenceHandle, string expectedEventId, DateTime nowUtc);
    }
}
