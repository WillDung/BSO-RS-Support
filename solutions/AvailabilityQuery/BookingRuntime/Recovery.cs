using System;

namespace BsoRs.BookingRuntime
{
    public sealed class Recovery
    {
        private readonly IWorkItemStore store;
        private readonly IRuntimeAuthority authority;
        private readonly Worker worker;

        public Recovery(IWorkItemStore store, IRuntimeAuthority authority, Worker worker)
        {
            this.store = store ?? throw new ArgumentNullException(nameof(store));
            this.authority = authority ?? throw new ArgumentNullException(nameof(authority));
            this.worker = worker ?? throw new ArgumentNullException(nameof(worker));
            if (!worker.HasDependencies(store, authority))
                throw new ArgumentException("RECOVERY_DEPENDENCIES_MISMATCH");
        }

        public WorkerResult Reconcile(Guid operatorId, Guid operationId)
        {
            if (operatorId == Guid.Empty || operationId == Guid.Empty) return WorkerResult.Invalid;
            try
            {
                var item = store.Read(operationId);
                if (item == null) return WorkerResult.NotFound;
                if (!Worker.Valid(item, operationId)) return WorkerResult.Invalid;
                if (!authority.MayRecover(operatorId, item)) return WorkerResult.Unauthorized;
                var now = worker.Now();
                if ((item.State != WorkState.Claimed && item.State != WorkState.ExternalCreated &&
                    item.State != WorkState.Indeterminate) ||
                    item.LeaseUntilUtc > now)
                    return WorkerResult.NotEligible;
                if (!worker.IsDispatchQuiescent(item)) return WorkerResult.ReconciliationRequired;
                var lease = Guid.NewGuid();
                var previous = item;
                var until = now.Add(worker.LeaseDuration);
                if (!store.TryLease(item, lease, now, until)) return WorkerResult.Contended;
                item = store.Read(operationId);
                now = worker.Now();
                if (!Worker.Owns(item, operationId, lease, previous.State, now) ||
                    !Worker.SameBinding(previous, item) || previous.Fence == long.MaxValue ||
                    item.Fence != previous.Fence + 1 || item.LeaseUntilUtc != until ||
                    previous.ExternalEventId != item.ExternalEventId)
                    return WorkerResult.ReconciliationRequired;
                return worker.Finish(item);
            }
            catch (Exception) { return WorkerResult.ReconciliationRequired; }
        }

    }

    public sealed class RecoveryStatusReader
    {
    private readonly IWorkItemStore store;
    private readonly IRecoveryStatusAuthority authority;

    public RecoveryStatusReader(IWorkItemStore store, IRecoveryStatusAuthority authority)
    {
        this.store = store ?? throw new ArgumentNullException(nameof(store));
        this.authority = authority ?? throw new ArgumentNullException(nameof(authority));
    }

    public RecoveryStatus Read(Guid operatorId, Guid operationId)
    {
        if (operatorId == Guid.Empty || operationId == Guid.Empty) return RecoveryStatus.Unavailable;
        try
        {
            if (!authority.MayReadStatus(operatorId, operationId)) return RecoveryStatus.Unavailable;
            var item = store.Read(operationId);
            if (!Worker.Valid(item, operationId)) return RecoveryStatus.Unavailable;
            return item.State == WorkState.Confirmed || item.State == WorkState.Failed
                ? RecoveryStatus.Terminal : RecoveryStatus.PendingReconciliation;
        }
        catch (Exception) { return RecoveryStatus.Unavailable; }
    }
    }

    public sealed class RecoveryVerificationReader
    {
    private readonly IWorkItemStore store;
    private readonly IRecoveryStatusAuthority authority;
    private readonly IServerOutcomeVerifier verifier;

    public RecoveryVerificationReader(IWorkItemStore store, IRecoveryStatusAuthority authority,
        IServerOutcomeVerifier verifier)
    {
        this.store = store ?? throw new ArgumentNullException(nameof(store));
        this.authority = authority ?? throw new ArgumentNullException(nameof(authority));
        this.verifier = verifier ?? throw new ArgumentNullException(nameof(verifier));
    }

    public RecoveryVerification Read(Guid operatorId, Guid operationId)
    {
        if (operatorId == Guid.Empty || operationId == Guid.Empty) return RecoveryVerification.Unavailable;
        try
        {
            if (!authority.MayReadStatus(operatorId, operationId)) return RecoveryVerification.Unavailable;
            var item = store.Read(operationId);
            if (!Worker.Valid(item, operationId)) return RecoveryVerification.Unavailable;
            if (item.State != WorkState.Claimed && item.State != WorkState.ExternalCreated &&
                item.State != WorkState.Indeterminate) return RecoveryVerification.Unverified;
            var evidence = verifier.ReadVerified(item);
            if (!Worker.Matches(item, evidence)) return RecoveryVerification.Unverified;
            return evidence.Disposition == EvidenceDisposition.Confirmed
                ? RecoveryVerification.Confirmed : RecoveryVerification.Failed;
        }
        catch (Exception) { return RecoveryVerification.Unavailable; }
    }
    }
}
