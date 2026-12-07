using System;

namespace BsoRs.BookingRuntime
{
    public interface IRuntimeAuthority
    {
        bool MayRun(Guid workerId);
        bool MayRecover(Guid operatorId, WorkItem item);
    }

    public interface IBookingDispatch
    {
        // One invocation at most after durable reservation. No provider retry.
        void Dispatch(WorkItem reserved);
    }

    public interface IServerOutcomeVerifier
    {
        // The implementation obtains and verifies evidence server-side, not from a request.
        OutcomeEvidence ReadVerified(WorkItem reserved);

        // Must prove old dispatchers cannot initiate or complete a future external write.
        bool IsDispatchQuiescent(WorkItem reserved);
    }

    public interface IServerCheckpointEvidenceSource
    {
        // Resolves previously obtained independent evidence outside a transaction.
        string GetCheckpointHandle(WorkItem reserved, OutcomeEvidence evidence);
    }

    public interface IRecoveryStatusAuthority
    {
        bool MayReadStatus(Guid operatorId, Guid operationId);
    }

    public enum RecoveryStatus { Unavailable, PendingReconciliation, Terminal }
    public enum RecoveryVerification { Unavailable, Unverified, Confirmed, Failed }

    public enum WorkerResult
    {
        Unauthorized, Invalid, NotFound, Contended, NotEligible, Reserved,
        ReconciliationRequired, Confirmed, Failed
    }
}
