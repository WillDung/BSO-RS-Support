using BsoRs.BookingRuntime;
using Microsoft.Xrm.Sdk;
using System.Reflection;

static class CheckpointTests
{
    public static void Run(Action<bool, string> check)
    {
        var sdk = new SdkFake();
        var context = DispatchProxy.Create<IPluginExecutionContext, PluginContextProxy>();
        var proxy = (PluginContextProxy)(object)context;
        var writer = Guid.NewGuid();
        proxy.Values["UserId"] = writer;
        proxy.Values["InitiatingUserId"] = Guid.NewGuid();
        proxy.Values["IsInTransaction"] = true;
        proxy.Values["Mode"] = 0;
        proxy.Values["Stage"] = 30;
        proxy.Values["Depth"] = 1;
        var policy = new ServerPolicy();
        var settings = new WorkItemStoreSettings
        {
            Enabled = true, AuthorizedWriterId = writer,
            StateValues = Enum.GetValues<WorkState>().ToDictionary(s => s, s => (int)s + 100)
        };
        var now = new DateTime(2030, 1, 1, 0, 0, 0, DateTimeKind.Utc);
        var store = new WorkItemDataverseStore(sdk, context, policy, settings, () => now);
        var id = Guid.NewGuid();
        var item = new WorkItem(id, Guid.NewGuid(), Guid.NewGuid(), new string('a', 64),
            Guid.NewGuid(), "intent-v1", Guid.NewGuid(), Guid.NewGuid(), new string('c', 64),
            "", WorkState.Requested, 0, Guid.Empty, DateTime.SpecifyKind(DateTime.MinValue, DateTimeKind.Utc));
        store.EnqueueRequested(item);
        var adapter = new CheckpointProxy(store) { LoseCheckpointResponse = true };
        var auth = new CheckpointAuthority();
        var dispatch = new FakeDispatch();
        var verifier = new CheckpointVerifier();
        var worker = new Worker(adapter, auth, dispatch, verifier, () => now, TimeSpan.FromMinutes(1));
        var recovery = new Recovery(adapter, auth, worker);

        check(worker.Run(auth.WorkerId, id) == WorkerResult.ReconciliationRequired, "lost checkpoint response unresolved");
        var after = store.Read(id);
        check(after.State == WorkState.ExternalCreated && after.ExternalEventId == "synthetic-event",
            "lost checkpoint response retained durable event");
        check(policy.Held.Contains(id), "lost checkpoint response retains modeled reservation");
        check(dispatch.Count == 1 && adapter.Checkpoints == 1, "one dispatch and checkpoint attempt");
        check(worker.Run(auth.WorkerId, id) == WorkerResult.NotEligible, "no blind redispatch after lost checkpoint");
        var verification = new RecoveryVerificationReader(adapter, auth, verifier);
        auth.StatusAllowed = false;
        var readsBeforeVerification = adapter.Reads;
        check(verification.Read(auth.OperatorId, id) == RecoveryVerification.Unavailable &&
            adapter.Reads == readsBeforeVerification && verifier.Reads == 1,
            "verification denies before reading work or evidence");
        auth.StatusAllowed = true;
        check(verification.Read(auth.OperatorId, id) == RecoveryVerification.Confirmed,
            "authorized independent verification is read-only");
        verifier.Inner.EventId = "other-event";
        check(verification.Read(auth.OperatorId, id) == RecoveryVerification.Unverified,
            "verification rejects checkpoint event mismatch");
        verifier.Inner.EventId = "synthetic-event";
        check(store.Read(id).State == WorkState.ExternalCreated && dispatch.Count == 1,
            "verification does not finalize or redispatch");
        now = now.AddMinutes(1);
        verifier.Inner.Quiescent = false;
        check(recovery.Reconcile(auth.OperatorId, id) == WorkerResult.ReconciliationRequired,
            "recovery requires external quiescence");
        verifier.Inner.Quiescent = true;
        verifier.Inner.WrongField = "candidate";
        check(recovery.Reconcile(auth.OperatorId, id) == WorkerResult.ReconciliationRequired,
            "recovery rejects mismatched independent evidence");
        check(store.Read(id).ExternalEventId == "synthetic-event", "mismatch retains checkpoint and obligation");
        check(policy.Held.Contains(id), "mismatch retains modeled reservation");
        check(dispatch.Count == 1 && adapter.Checkpoints == 1, "reconciliation never redispatches or repeats checkpoint");

        var status = new RecoveryStatusReader(adapter, auth);
        var reads = adapter.Reads;
        auth.StatusAllowed = false;
        check(status.Read(auth.OperatorId, id) == RecoveryStatus.Unavailable && adapter.Reads == reads,
            "status denies before work read");
        auth.StatusAllowed = true;
        check(status.Read(auth.OperatorId, id) == RecoveryStatus.PendingReconciliation,
            "authorized status reports pending");
        check(status.Read(Guid.Empty, id) == RecoveryStatus.Unavailable, "status rejects anonymous actor");
        check(status.Read(auth.OperatorId, Guid.NewGuid()) == RecoveryStatus.Unavailable,
            "status absent indistinguishable from denial");
        check(dispatch.Count == 1 && adapter.Checkpoints == 1, "status is read-only");

        var lostDispatchId = Guid.NewGuid();
        store.EnqueueRequested(new WorkItem(lostDispatchId, Guid.NewGuid(), Guid.NewGuid(), new string('a', 64),
            Guid.NewGuid(), "intent-v1", Guid.NewGuid(), Guid.NewGuid(), new string('c', 64),
            "", WorkState.Requested, 0, Guid.Empty, DateTime.SpecifyKind(DateTime.MinValue, DateTimeKind.Utc)));
        var lostDispatch = new FakeDispatch { Throw = true };
        var dispatchWorker = new Worker(adapter, auth, lostDispatch, verifier, () => now, TimeSpan.FromMinutes(1));
        check(dispatchWorker.Run(auth.WorkerId, lostDispatchId) == WorkerResult.ReconciliationRequired,
            "lost provider response requires reconciliation");
        check(store.Read(lostDispatchId).State == WorkState.Indeterminate && policy.Held.Contains(lostDispatchId),
            "lost provider response retains modeled reservation");
        check(dispatchWorker.Run(auth.WorkerId, lostDispatchId) == WorkerResult.NotEligible && lostDispatch.Count == 1,
            "lost provider response is never blindly retried");

        var noHook = new NoCheckpointStore(new MemoryStore(Guid.NewGuid()));
        var noHookDispatch = new FakeDispatch();
        var noHookWorker = new Worker(noHook, auth, noHookDispatch, verifier, () => now, TimeSpan.FromMinutes(1));
        check(noHookWorker.Run(auth.WorkerId, noHook.Inner.Item.OperationId) == WorkerResult.ReconciliationRequired &&
            noHookDispatch.Count == 0 && noHook.Inner.Writes == 0, "missing checkpoint store fails before dispatch");
        var noEvidenceStore = new MemoryStore(Guid.NewGuid());
        var noEvidenceDispatch = new FakeDispatch();
        var noEvidenceWorker = new Worker(noEvidenceStore, auth, noEvidenceDispatch, new NoEvidenceSource(),
            () => now, TimeSpan.FromMinutes(1));
        check(noEvidenceWorker.Run(auth.WorkerId, noEvidenceStore.Item.OperationId) == WorkerResult.ReconciliationRequired &&
            noEvidenceDispatch.Count == 0 && noEvidenceStore.Writes == 0, "missing evidence source fails before dispatch");

        var noPolicyId = Guid.NewGuid();
        store.EnqueueRequested(new WorkItem(noPolicyId, Guid.NewGuid(), Guid.NewGuid(), new string('a', 64),
            Guid.NewGuid(), "intent-v1", Guid.NewGuid(), Guid.NewGuid(), new string('c', 64),
            "", WorkState.Requested, 0, Guid.Empty, DateTime.SpecifyKind(DateTime.MinValue, DateTimeKind.Utc)));
        var noPolicyStore = new WorkItemDataverseStore(sdk, context, new NoCheckpointPolicy(policy), settings, () => now);
        var noPolicyDispatch = new FakeDispatch();
        var noPolicyWorker = new Worker(noPolicyStore, auth, noPolicyDispatch, verifier, () => now, TimeSpan.FromMinutes(1));
        check(noPolicyWorker.Run(auth.WorkerId, noPolicyId) == WorkerResult.ReconciliationRequired,
            "missing checkpoint policy fails preflight");
        check(store.Read(noPolicyId).State == WorkState.Leased && !policy.Held.Contains(noPolicyId) &&
            noPolicyDispatch.Count == 0, "missing policy prevents claim and dispatch");
        try
        {
            noPolicyStore.TryReserve(store.Read(noPolicyId), now);
            check(false, "direct claim requires checkpoint policy");
        }
        catch (InvalidOperationException) { check(true, "direct claim requires checkpoint policy"); }

        var readinessId = Guid.NewGuid();
        store.EnqueueRequested(new WorkItem(readinessId, Guid.NewGuid(), Guid.NewGuid(), new string('a', 64),
            Guid.NewGuid(), "intent-v1", Guid.NewGuid(), Guid.NewGuid(), new string('c', 64),
            "", WorkState.Requested, 0, Guid.Empty, DateTime.SpecifyKind(DateTime.MinValue, DateTimeKind.Utc)));
        var readyChecks = 0;
        policy.ReadyAction = () => { if (++readyChecks == 3) policy.CheckpointReady = false; };
        var readinessDispatch = new FakeDispatch();
        var readinessWorker = new Worker(adapter, auth, readinessDispatch, verifier, () => now, TimeSpan.FromMinutes(1));
        check(readinessWorker.Run(auth.WorkerId, readinessId) == WorkerResult.ReconciliationRequired,
            "checkpoint readiness lost after claim fails closed");
        policy.ReadyAction = null;
        policy.CheckpointReady = true;
        check(store.Read(readinessId).State == WorkState.Claimed && policy.Held.Contains(readinessId) &&
            readinessDispatch.Count == 0, "readiness loss retains claim and reservation without dispatch");

        var mismatchId = Guid.NewGuid();
        store.EnqueueRequested(new WorkItem(mismatchId, Guid.NewGuid(), Guid.NewGuid(), new string('a', 64),
            Guid.NewGuid(), "intent-v1", Guid.NewGuid(), Guid.NewGuid(), new string('c', 64),
            "", WorkState.Requested, 0, Guid.Empty, DateTime.SpecifyKind(DateTime.MinValue, DateTimeKind.Utc)));
        verifier.Inner.WrongField = null;
        verifier.Inner.EventId = "different-event";
        adapter.LoseCheckpointResponse = false;
        var mismatchDispatch = new FakeDispatch();
        var mismatchWorker = new Worker(adapter, auth, mismatchDispatch, verifier, () => now, TimeSpan.FromMinutes(1));
        check(mismatchWorker.Run(auth.WorkerId, mismatchId) == WorkerResult.ReconciliationRequired,
            "worker rejects verifier and checkpoint evidence event mismatch");
        var mismatch = store.Read(mismatchId);
        check(mismatch.State == WorkState.Indeterminate && mismatch.ExternalEventId == null &&
            policy.Held.Contains(mismatchId) && mismatchDispatch.Count == 1,
            "event mismatch retains obligation and does not checkpoint");
    }

    sealed class CheckpointAuthority : IRuntimeAuthority, IRecoveryStatusAuthority
    {
        public readonly Guid WorkerId = Guid.NewGuid(), OperatorId = Guid.NewGuid();
        public bool StatusAllowed = true;
        public bool MayRun(Guid workerId) => workerId == WorkerId;
        public bool MayRecover(Guid operatorId, WorkItem item) => operatorId == OperatorId;
        public bool MayReadStatus(Guid operatorId, Guid operationId) => StatusAllowed && operatorId == OperatorId;
    }

    sealed class NoEvidenceSource : IServerOutcomeVerifier
    {
        public OutcomeEvidence ReadVerified(WorkItem item) => throw new InvalidOperationException();
        public bool IsDispatchQuiescent(WorkItem item) => false;
    }

    sealed class NoCheckpointPolicy : IWorkItemServerPolicy, IWorkItemReservationPolicy
    {
        readonly ServerPolicy inner;
        public NoCheckpointPolicy(ServerPolicy inner) { this.inner = inner; }
        public void RequireReady(IPluginExecutionContext context) => inner.RequireReady(context);
        public void RequireAuthorized(IPluginExecutionContext context, WorkItemMutation mutation, WorkItem item) =>
            inner.RequireAuthorized(context, mutation, item);
        public void RequireAtomicIntentAndReceipt(IPluginExecutionContext context, WorkItem item) =>
            inner.RequireAtomicIntentAndReceipt(context, item);
        public void RequireDispatchQuiescence(IPluginExecutionContext context, WorkItem item) =>
            inner.RequireDispatchQuiescence(context, item);
        public void RequireAtomicReservations(IPluginExecutionContext context, WorkItem item) =>
            inner.RequireAtomicReservations(context, item);
    }

    sealed class NoCheckpointStore : IWorkItemStore
    {
        public readonly MemoryStore Inner;
        public NoCheckpointStore(MemoryStore inner) { Inner = inner; }
        public WorkItem Read(Guid id) => Inner.Read(id);
        public bool TryLease(WorkItem item, Guid lease, DateTime now, DateTime until) => Inner.TryLease(item, lease, now, until);
        public bool TryReserve(WorkItem item, DateTime now) => Inner.TryReserve(item, now);
        public bool TryMarkUncertain(WorkItem item, DateTime now) => Inner.TryMarkUncertain(item, now);
        public bool TryCommit(WorkItem item, OutcomeEvidence evidence, DateTime now) => Inner.TryCommit(item, evidence, now);
    }

    sealed class CheckpointVerifier : IServerOutcomeVerifier, IServerCheckpointEvidenceSource
    {
        public readonly Verifier Inner = new Verifier();
        public int Reads;
        public OutcomeEvidence ReadVerified(WorkItem item) { Reads++; return Inner.ReadVerified(item); }
        public bool IsDispatchQuiescent(WorkItem item) => Inner.IsDispatchQuiescent(item);
        public string GetCheckpointHandle(WorkItem item, OutcomeEvidence evidence) => "synthetic-handle";
    }

    sealed class CheckpointProxy : IWorkItemStore, IWorkItemCheckpointStore
    {
        readonly WorkItemDataverseStore store;
        public bool LoseCheckpointResponse;
        public int Reads, Checkpoints;
        public CheckpointProxy(WorkItemDataverseStore store) { this.store = store; }
        public WorkItem Read(Guid id) { Reads++; return store.Read(id); }
        public bool TryLease(WorkItem item, Guid lease, DateTime now, DateTime until) =>
            store.TryLease(item, lease, now, until);
        public bool TryReserve(WorkItem item, DateTime now) => store.TryReserve(item, now);
        public bool TryMarkUncertain(WorkItem item, DateTime now) => store.TryMarkUncertain(item, now);
        public bool TryCommit(WorkItem item, OutcomeEvidence evidence, DateTime now) =>
            store.TryCommit(item, evidence, now);
        public bool IsCheckpointReady(WorkItem item) => store.IsCheckpointReady(item);
        public bool TryCheckpoint(WorkItem item, string handle, string expectedEventId, DateTime now)
        {
            Checkpoints++;
            var result = store.TryCheckpoint(item, handle, expectedEventId, now);
            if (LoseCheckpointResponse) throw new InvalidOperationException("lost synthetic response");
            return result;
        }
    }
}
