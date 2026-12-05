#nullable disable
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
                    item.Fence != previous.Fence + 1 || item.LeaseUntilUtc != until)
                    return WorkerResult.ReconciliationRequired;
                return worker.Finish(item);
            }
            catch (Exception) { return WorkerResult.ReconciliationRequired; }
        }
    }
}
