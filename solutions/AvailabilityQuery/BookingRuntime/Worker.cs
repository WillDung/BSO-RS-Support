using System;

namespace BsoRs.BookingRuntime
{
    public sealed class Worker
    {
        private readonly IWorkItemStore store;
        private readonly IRuntimeAuthority authority;
        private readonly IBookingDispatch dispatch;
        private readonly IServerOutcomeVerifier verifier;
        private readonly Func<DateTime> clock;
        private readonly TimeSpan leaseDuration;

        public Worker(IWorkItemStore store, IRuntimeAuthority authority, IBookingDispatch dispatch,
            IServerOutcomeVerifier verifier, Func<DateTime> clock, TimeSpan leaseDuration)
        {
            this.store = store ?? throw new ArgumentNullException(nameof(store));
            this.authority = authority ?? throw new ArgumentNullException(nameof(authority));
            this.dispatch = dispatch ?? throw new ArgumentNullException(nameof(dispatch));
            this.verifier = verifier ?? throw new ArgumentNullException(nameof(verifier));
            this.clock = clock ?? throw new ArgumentNullException(nameof(clock));
            if (leaseDuration <= TimeSpan.Zero || leaseDuration > TimeSpan.FromMinutes(5))
                throw new ArgumentOutOfRangeException(nameof(leaseDuration));
            this.leaseDuration = leaseDuration;
        }

        public WorkerResult Run(Guid workerId, Guid operationId)
        {
            if (workerId == Guid.Empty || operationId == Guid.Empty) return WorkerResult.Invalid;
            try
            {
                if (!authority.MayRun(workerId)) return WorkerResult.Unauthorized;
                var checkpointStore = store as IWorkItemCheckpointStore;
                if (checkpointStore == null || !(verifier is IServerCheckpointEvidenceSource))
                    return WorkerResult.ReconciliationRequired;
                var item = store.Read(operationId);
                if (item == null) return WorkerResult.NotFound;
                var now = Now();
                if (!Valid(item, operationId)) return WorkerResult.Invalid;
                if (item.State != WorkState.Requested &&
                    !(item.State == WorkState.Leased && item.LeaseUntilUtc <= now))
                    return WorkerResult.NotEligible;
                var lease = Guid.NewGuid();
                var previous = item;
                var until = now.Add(leaseDuration);
                if (!store.TryLease(item, lease, now, until)) return WorkerResult.Contended;
                item = store.Read(operationId);
                now = Now();
                if (!Owns(item, operationId, lease, WorkState.Leased, now) ||
                    !SameBinding(previous, item) || previous.Fence == long.MaxValue ||
                    item.Fence != previous.Fence + 1 || item.LeaseUntilUtc != until)
                    return WorkerResult.ReconciliationRequired;
                if (!checkpointStore.IsCheckpointReady(item)) return WorkerResult.ReconciliationRequired;
                now = Now();
                if (!Owns(item, operationId, lease, WorkState.Leased, now))
                    return WorkerResult.ReconciliationRequired;
                previous = item;
                if (!store.TryReserve(item, now)) return WorkerResult.Contended;
                item = store.Read(operationId);
                now = Now();
                if (!Owns(item, operationId, lease, WorkState.Claimed, now) ||
                    !SameLease(previous, item)) return WorkerResult.ReconciliationRequired;
                if (!checkpointStore.IsCheckpointReady(item)) return MarkUncertain(item);
                var current = store.Read(operationId);
                now = Now();
                if (!Owns(current, operationId, lease, WorkState.Claimed, now) ||
                    !SameLease(item, current) || item.Version != current.Version)
                    return WorkerResult.ReconciliationRequired;
                item = current;
                try { dispatch.Dispatch(item); }
                catch (Exception) { return MarkUncertain(item); }
                return Finish(item);
            }
            catch (Exception) { return WorkerResult.ReconciliationRequired; }
        }

        internal WorkerResult Finish(WorkItem reserved)
        {
            try
            {
                var checkpointStore = store as IWorkItemCheckpointStore;
                var source = verifier as IServerCheckpointEvidenceSource;
                if (checkpointStore == null || source == null) return WorkerResult.ReconciliationRequired;
                var evidence = verifier.ReadVerified(reserved);
                var now = Now();
                if (!Matches(reserved, evidence) || now >= reserved.LeaseUntilUtc ||
                    !verifier.IsDispatchQuiescent(reserved))
                    return MarkUncertain(reserved);
                if (evidence.Disposition == EvidenceDisposition.Confirmed &&
                    reserved.ExternalEventId == null)
                {
                    var handle = source.GetCheckpointHandle(reserved, evidence);
                    if (string.IsNullOrWhiteSpace(handle) ||
                        !checkpointStore.TryCheckpoint(reserved, handle, evidence.EventId, Now()))
                        return MarkUncertain(reserved);
                    var checkpointed = store.Read(reserved.OperationId);
                    now = Now();
                    if (!Owns(checkpointed, reserved.OperationId, reserved.LeaseId,
                            WorkState.ExternalCreated, now) ||
                        !SameLease(reserved, checkpointed) ||
                        checkpointed.ExternalEventId != evidence.EventId)
                        return WorkerResult.ReconciliationRequired;
                    reserved = checkpointed;
                    if (!verifier.IsDispatchQuiescent(reserved)) return MarkUncertain(reserved);
                }
                now = Now();
                if (now >= reserved.LeaseUntilUtc || !store.TryCommit(reserved, evidence, now))
                    return WorkerResult.ReconciliationRequired;
                return evidence.Disposition == EvidenceDisposition.Confirmed
                    ? WorkerResult.Confirmed : WorkerResult.Failed;
            }
            catch (Exception) { return WorkerResult.ReconciliationRequired; }
        }

        private WorkerResult MarkUncertain(WorkItem item)
        {
            try { store.TryMarkUncertain(item, Now()); }
            catch (Exception) { }
            return WorkerResult.ReconciliationRequired;
        }

        internal DateTime Now()
        {
            var value = clock();
            if (value.Kind != DateTimeKind.Utc) throw new InvalidOperationException("CLOCK_INVALID");
            return value;
        }

        internal TimeSpan LeaseDuration => leaseDuration;
        internal bool HasDependencies(IWorkItemStore candidateStore, IRuntimeAuthority candidateAuthority) =>
            ReferenceEquals(store, candidateStore) && ReferenceEquals(authority, candidateAuthority);
        internal bool IsDispatchQuiescent(WorkItem item) => verifier.IsDispatchQuiescent(item);
        internal static bool Valid(WorkItem item, Guid operationId) =>
            item != null && item.OperationId == operationId && item.CandidateId != Guid.Empty &&
            item.ActorId != Guid.Empty && item.Fingerprint != null && item.Fingerprint.Length == 64 &&
            IsHex(item.Fingerprint) && !string.IsNullOrWhiteSpace(item.Version) &&
            (!item.ScopeId.HasValue || item.ScopeId.Value != Guid.Empty) &&
            !string.IsNullOrWhiteSpace(item.IntentVersion) &&
            item.ReceiptCorrelationId != Guid.Empty && item.QueryCorrelationId != Guid.Empty &&
            item.ReferenceFingerprint != null && item.ReferenceFingerprint.Length == 64 &&
            IsHex(item.ReferenceFingerprint) &&
            (item.ExternalEventId == null || !string.IsNullOrWhiteSpace(item.ExternalEventId)) &&
            (item.ExternalEventId == null || (item.State != WorkState.Requested && item.State != WorkState.Leased)) &&
            Enum.IsDefined(typeof(WorkState), item.State) && item.Fence >= 0 &&
            item.LeaseUntilUtc.Kind == DateTimeKind.Utc;

        private static bool IsHex(string value)
        {
            foreach (var c in value) if (!Uri.IsHexDigit(c)) return false;
            return true;
        }

        internal static bool Owns(WorkItem item, Guid operationId, Guid lease, WorkState state, DateTime now) =>
            Valid(item, operationId) && item.LeaseId == lease && item.State == state &&
            item.Fence > 0 && now < item.LeaseUntilUtc;

        internal static bool SameBinding(WorkItem first, WorkItem second) =>
            first.OperationId == second.OperationId && first.CandidateId == second.CandidateId &&
            first.ActorId == second.ActorId &&
            first.ScopeId == second.ScopeId && first.IntentVersion == second.IntentVersion &&
            first.ReceiptCorrelationId == second.ReceiptCorrelationId &&
            first.QueryCorrelationId == second.QueryCorrelationId &&
            first.ReferenceFingerprint == second.ReferenceFingerprint &&
            string.Equals(first.Fingerprint, second.Fingerprint, StringComparison.Ordinal);

        internal static bool SameLease(WorkItem first, WorkItem second) =>
            SameBinding(first, second) && first.LeaseId == second.LeaseId &&
            first.Fence == second.Fence && first.LeaseUntilUtc == second.LeaseUntilUtc;

        internal static bool Matches(WorkItem item, OutcomeEvidence evidence) =>
            evidence != null && evidence.OperationId == item.OperationId &&
            evidence.CandidateId == item.CandidateId && evidence.ActorId == item.ActorId &&
            evidence.ScopeId == item.ScopeId && evidence.IntentVersion == item.IntentVersion &&
            evidence.ReceiptCorrelationId == item.ReceiptCorrelationId &&
            evidence.QueryCorrelationId == item.QueryCorrelationId &&
            evidence.ReferenceFingerprint == item.ReferenceFingerprint &&
            evidence.LeaseId == item.LeaseId && evidence.Fence == item.Fence &&
            string.Equals(evidence.Fingerprint, item.Fingerprint, StringComparison.Ordinal) &&
            (evidence.Disposition == EvidenceDisposition.Confirmed &&
             !string.IsNullOrWhiteSpace(evidence.EventId) &&
             (item.ExternalEventId == null || item.ExternalEventId == evidence.EventId) ||
             evidence.Disposition == EvidenceDisposition.Failed &&
             string.IsNullOrEmpty(evidence.EventId) && item.ExternalEventId == null);
    }
}
