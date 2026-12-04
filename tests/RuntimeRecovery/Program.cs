using BsoRs.BookingRuntime;
using System.Threading;
using System.Threading.Tasks;

static class Program
{
    static int checks;
    static void Check(bool value, string name)
    {
        checks++;
        if (!value) throw new Exception("FAIL: " + name);
    }

    static void Main()
    {
        var f = new Fixture();
        Check(f.Worker.Run(f.WorkerId, f.Id) == WorkerResult.Confirmed, "confirmed");
        Check(f.Store.Commits == 1 && f.Dispatch.Count == 1, "one dispatch and transaction");
        Check(f.Worker.Run(f.WorkerId, f.Id) == WorkerResult.NotEligible, "no terminal redispatch");

        f = new Fixture { RunAllowed = false };
        Check(f.Worker.Run(f.WorkerId, f.Id) == WorkerResult.Unauthorized, "worker authorization");
        Check(f.Store.Writes == 0 && f.Dispatch.Count == 0, "unauthorized no writes");

        f = new Fixture();
        f.Dispatch.Throw = true;
        Check(f.Worker.Run(f.WorkerId, f.Id) == WorkerResult.ReconciliationRequired, "ambiguous dispatch");
        Check(f.Store.Item.State == WorkState.Indeterminate && f.Dispatch.Count == 1, "uncertain persisted");
        Check(f.Worker.Run(f.WorkerId, f.Id) == WorkerResult.NotEligible, "no retry");
        Check(f.Recovery.Reconcile(f.OperatorId, f.Id) == WorkerResult.NotEligible, "active lease recovery denied");
        f.Time = f.Time.AddMinutes(2);
        f.RecoverAllowed = false;
        Check(f.Recovery.Reconcile(f.OperatorId, f.Id) == WorkerResult.Unauthorized, "recovery authorization");
        Check(f.Store.Commits == 0, "unauthorized recovery no commit");
        f.RecoverAllowed = true;
        Check(f.Recovery.Reconcile(f.OperatorId, f.Id) == WorkerResult.Confirmed, "authorized recovery");
        Check(f.Store.Commits == 1 && f.Dispatch.Count == 1, "recovery never dispatches");
        Check(f.Recovery.Reconcile(f.OperatorId, f.Id) == WorkerResult.NotEligible, "recovery terminal");

        f = new Fixture();
        f.Verifier.Forge = true;
        Check(f.Worker.Run(f.WorkerId, f.Id) == WorkerResult.ReconciliationRequired, "forged evidence");
        Check(f.Store.Commits == 0 && f.Store.Item.State == WorkState.Indeterminate, "forgery not committed");

        f = new Fixture();
        f.Verifier.WrongScope = true;
        Check(f.Worker.Run(f.WorkerId, f.Id) == WorkerResult.ReconciliationRequired, "wrong scope evidence");
        Check(f.Store.Commits == 0, "wrong scope not committed");

        f = new Fixture();
        f.Verifier.WrongFence = true;
        Check(f.Worker.Run(f.WorkerId, f.Id) == WorkerResult.ReconciliationRequired, "wrong fence evidence");
        Check(f.Store.Commits == 0, "wrong fence not committed");

        f = new Fixture();
        f.Verifier.WrongReceipt = true;
        Check(f.Worker.Run(f.WorkerId, f.Id) == WorkerResult.ReconciliationRequired, "wrong receipt evidence");
        Check(f.Store.Commits == 0, "wrong receipt not committed");

        f = new Fixture();
        f.Verifier.WrongReferences = true;
        Check(f.Worker.Run(f.WorkerId, f.Id) == WorkerResult.ReconciliationRequired, "reference drift");
        Check(f.Store.Commits == 0, "reference drift not committed");

        foreach (var field in new[] { "candidate", "actor", "fingerprint", "intent", "query", "lease" })
        {
            f = new Fixture();
            f.Verifier.WrongField = field;
            Check(f.Worker.Run(f.WorkerId, f.Id) == WorkerResult.ReconciliationRequired, "forged " + field);
            Check(f.Store.Commits == 0, "forged " + field + " not committed");
        }

        f = new Fixture();
        f.Verifier.Unknown = true;
        Check(f.Worker.Run(f.WorkerId, f.Id) == WorkerResult.ReconciliationRequired, "unknown evidence");
        Check(f.Store.Commits == 0, "unknown has no candidate transition");

        f = new Fixture();
        f.Verifier.Fail = true;
        Check(f.Worker.Run(f.WorkerId, f.Id) == WorkerResult.Failed, "verified failure");
        Check(f.Store.CandidateTransitions == 0 && f.Store.Commits == 1, "failure no transition");

        f = new Fixture();
        f.Verifier.Quiescent = false;
        Check(f.Worker.Run(f.WorkerId, f.Id) == WorkerResult.ReconciliationRequired, "unfenced finalization closed");
        Check(f.Store.Commits == 0, "unfenced result not committed");

        f = new Fixture();
        f.Verifier.ThrowQuiescence = true;
        Check(f.Worker.Run(f.WorkerId, f.Id) == WorkerResult.ReconciliationRequired, "unavailable quiescence fails closed");
        Check(f.Dispatch.Count == 1 && f.Store.Commits == 0, "unavailable proof never redispatches or commits");
        f.Time = f.Time.AddMinutes(2);
        var oldFence = f.Store.Item.Fence;
        Check(f.Recovery.Reconcile(f.OperatorId, f.Id) == WorkerResult.ReconciliationRequired,
            "recovery fails closed when quiescence throws");
        Check(f.Store.Item.Fence == oldFence && f.Dispatch.Count == 1 && f.Store.Commits == 0,
            "recovery does not take over without proof");

        f = new Fixture();
        f.Dispatch.Throw = true;
        Check(f.Worker.Run(f.WorkerId, f.Id) == WorkerResult.ReconciliationRequired, "ambiguous worker dispatch");
        f.Time = f.Time.AddMinutes(2);
        Check(f.Recovery.Reconcile(f.WorkerId, f.Id) == WorkerResult.Unauthorized,
            "worker identity is not recovery operator");
        Check(f.Store.Item.State == WorkState.Indeterminate && f.Dispatch.Count == 1,
            "unauthorized recovery retains uncertainty");

        f = new Fixture();
        f.Store.Seed(WorkState.Claimed, 1, Guid.NewGuid(), f.Time.AddTicks(-1));
        f.Verifier.Quiescent = false;
        Check(f.Recovery.Reconcile(f.OperatorId, f.Id) == WorkerResult.ReconciliationRequired,
            "expired claim alone does not establish quiescence");
        Check(f.Store.Item.State == WorkState.Claimed && f.Store.Item.Fence == 1 && f.Dispatch.Count == 0,
            "unproven quiescence leaves claimed work unchanged");

        f = new Fixture();
        f.Store.FailCommit = true;
        Check(f.Worker.Run(f.WorkerId, f.Id) == WorkerResult.ReconciliationRequired, "transaction failure");
        Check(f.Store.Commits == 0 && f.Store.CandidateTransitions == 0 &&
            f.Store.Item.State == WorkState.Claimed, "transaction rollback");

        f = new Fixture();
        f.Dispatch.Action = () => f.Time = f.Time.AddMinutes(2);
        Check(f.Worker.Run(f.WorkerId, f.Id) == WorkerResult.ReconciliationRequired, "expiry after dispatch");
        Check(f.Store.Commits == 0 && f.Dispatch.Count == 1, "expired cannot commit");
        Check(f.Recovery.Reconcile(f.OperatorId, f.Id) == WorkerResult.Confirmed, "expired reserved recovery");
        Check(f.Dispatch.Count == 1 && f.Store.Item.Fence == 2, "fenced recovery no redispatch");

        f = new Fixture();
        f.Store.Seed(WorkState.Leased, 1, Guid.NewGuid(), f.Time.AddTicks(-1));
        Check(f.Worker.Run(f.WorkerId, f.Id) == WorkerResult.Confirmed, "expired unreserved reclaim");
        Check(f.Store.Item.Fence == 2 && f.Dispatch.Count == 1, "reclaim increments fence");

        f = new Fixture();
        f.Store.Seed(WorkState.Leased, 1, Guid.NewGuid(), f.Time);
        Check(f.Worker.Run(f.WorkerId, f.Id) == WorkerResult.Confirmed, "expiry equality reclaim");

        f = new Fixture();
        f.Store.Seed(WorkState.Claimed, 1, Guid.NewGuid(), f.Time.AddTicks(-1));
        Check(f.Worker.Run(f.WorkerId, f.Id) == WorkerResult.NotEligible, "reserved cannot be reclaimed by worker");
        Check(f.Dispatch.Count == 0, "reserved no blind retry");

        f = new Fixture();
        f.Store.Seed(WorkState.ExternalCreated, 1, Guid.NewGuid(), f.Time.AddTicks(-1));
        Check(f.Recovery.Reconcile(f.OperatorId, f.Id) == WorkerResult.Confirmed, "external-created recovery");
        Check(f.Dispatch.Count == 0 && f.Store.Commits == 1, "external-created readback only");

        f = new Fixture();
        var first = f.Store.Item;
        var lease = Guid.NewGuid();
        Check(f.Store.TryLease(first, lease, f.Time, f.Time.AddMinutes(1)), "lease acquired");
        var leased = f.Store.Item;
        Check(f.Store.TryReserve(leased, f.Time), "reserve acquired");
        var stale = f.Store.Item;
        f.Time = f.Time.AddMinutes(2);
        Check(f.Recovery.Reconcile(f.OperatorId, f.Id) == WorkerResult.Confirmed, "recovery wins");
        Check(!f.Store.TryCommit(stale, f.Verifier.ReadVerified(stale), f.Time), "stale fence denied");
        Check(f.Store.Commits == 1, "stale worker no second commit");

        f = new Fixture();
        var entered = new ManualResetEventSlim(false);
        var release = new ManualResetEventSlim(false);
        f.Dispatch.Action = () => { entered.Set(); release.Wait(); };
        var inFlight = Task.Run(() => f.Worker.Run(f.WorkerId, f.Id));
        Check(entered.Wait(TimeSpan.FromSeconds(5)), "dispatch started");
        f.Time = f.Time.AddMinutes(2);
        f.Verifier.Quiescent = false;
        Check(f.Recovery.Reconcile(f.OperatorId, f.Id) == WorkerResult.ReconciliationRequired, "in-flight recovery blocked");
        Check(f.Store.Commits == 0, "no commit without quiescence");
        release.Set();
        Check(inFlight.Result == WorkerResult.ReconciliationRequired, "in-flight stale commit rejected");
        f.Verifier.Quiescent = true;
        Check(f.Recovery.Reconcile(f.OperatorId, f.Id) == WorkerResult.Confirmed, "quiescent recovery");
        Check(f.Store.Commits == 1 && f.Dispatch.Count == 1, "external call not fenced by lease");

        f = new Fixture();
        var start = new ManualResetEventSlim(false);
        var tasks = Enumerable.Range(0, 16).Select(_ => Task.Run(() =>
        {
            start.Wait();
            return f.Worker.Run(f.WorkerId, f.Id);
        })).ToArray();
        start.Set();
        Task.WaitAll(tasks);
        Check(tasks.Count(t => t.Result == WorkerResult.Confirmed) == 1, "race one winner");
        Check(f.Dispatch.Count == 1 && f.Store.Commits == 1, "race single dispatch commit");

        f = new Fixture();
        f.Time = DateTime.SpecifyKind(f.Time, DateTimeKind.Unspecified);
        Check(f.Worker.Run(f.WorkerId, f.Id) == WorkerResult.ReconciliationRequired, "invalid clock fails closed");
        Check(f.Store.Writes == 0, "invalid clock no writes");
        WorkItemStoreTests.Run(Check);
        Console.WriteLine($"RuntimeRecovery: {checks} assertions passed");
    }
}

sealed class Fixture : IRuntimeAuthority
{
    public Guid Id = Guid.NewGuid(), WorkerId = Guid.NewGuid(), OperatorId = Guid.NewGuid();
    public DateTime Time = new DateTime(2030, 1, 1, 0, 0, 0, DateTimeKind.Utc);
    public bool RunAllowed = true, RecoverAllowed = true;
    public MemoryStore Store;
    public FakeDispatch Dispatch = new FakeDispatch();
    public Verifier Verifier = new Verifier();
    public Worker Worker;
    public Recovery Recovery;
    public Fixture()
    {
        Store = new MemoryStore(Id);
        Worker = new Worker(Store, this, Dispatch, Verifier, () => Time, TimeSpan.FromMinutes(1));
        Recovery = new Recovery(Store, this, Worker);
    }
    public bool MayRun(Guid workerId) => RunAllowed && workerId == WorkerId;
    public bool MayRecover(Guid operatorId, WorkItem item) => RecoverAllowed && operatorId == OperatorId;
}

sealed class FakeDispatch : IBookingDispatch
{
    public int Count;
    public bool Throw;
    public Action Action;
    public void Dispatch(WorkItem item)
    {
        Interlocked.Increment(ref Count);
        Action?.Invoke();
        if (Throw) throw new InvalidOperationException();
    }
}

sealed class Verifier : IServerOutcomeVerifier
{
    public bool Forge, Unknown, Fail, WrongScope, WrongFence, WrongReceipt, WrongReferences;
    public string WrongField;
    public bool Quiescent = true, ThrowQuiescence;
    public bool IsDispatchQuiescent(WorkItem item) =>
        ThrowQuiescence ? throw new InvalidOperationException("proof unavailable") : Quiescent;
    public OutcomeEvidence ReadVerified(WorkItem item) => new OutcomeEvidence(
        Forge ? Guid.NewGuid() : item.OperationId,
        WrongField == "candidate" ? Guid.NewGuid() : item.CandidateId,
        WrongField == "actor" ? Guid.NewGuid() : item.ActorId,
        WrongField == "fingerprint" ? new string('d', 64) : item.Fingerprint,
        WrongScope ? Guid.NewGuid() : item.ScopeId,
        WrongField == "intent" ? "other" : item.IntentVersion,
        WrongReceipt ? Guid.NewGuid() : item.ReceiptCorrelationId,
        WrongField == "query" ? Guid.NewGuid() : item.QueryCorrelationId,
        WrongReferences ? new string('b', 64) : item.ReferenceFingerprint,
        WrongField == "lease" ? Guid.NewGuid() : item.LeaseId,
        WrongFence ? item.Fence + 1 : item.Fence,
        Unknown ? EvidenceDisposition.Unknown : Fail ? EvidenceDisposition.Failed : EvidenceDisposition.Confirmed,
        Fail || Unknown ? null : "synthetic-event");
}

sealed class MemoryStore : IWorkItemStore
{
    readonly object gate = new object();
    long version;
    public WorkItem Item;
    public int Writes, Commits, CandidateTransitions;
    public bool FailCommit;
    public MemoryStore(Guid id) =>
        Item = new WorkItem(id, Guid.NewGuid(), Guid.NewGuid(), new string('a', 64),
            Guid.NewGuid(), "intent-v1", Guid.NewGuid(), Guid.NewGuid(), new string('c', 64),
            "0", WorkState.Requested, 0, Guid.Empty, DateTime.SpecifyKind(DateTime.MinValue, DateTimeKind.Utc));
    public void Seed(WorkState state, long fence, Guid lease, DateTime expiry)
    {
        lock (gate) Set(state, fence, lease, expiry);
    }
    public WorkItem Read(Guid id) { lock (gate) return Item.OperationId == id ? Item : null; }
    bool Current(WorkItem expected) => expected != null && expected.Version == Item.Version &&
        expected.OperationId == Item.OperationId;
    void Set(WorkState state, long fence, Guid lease, DateTime expiry) =>
        Item = new WorkItem(Item.OperationId, Item.CandidateId, Item.ActorId, Item.Fingerprint,
            Item.ScopeId, Item.IntentVersion, Item.ReceiptCorrelationId, Item.QueryCorrelationId,
            Item.ReferenceFingerprint, (++version).ToString(), state, fence, lease, expiry);
    public bool TryLease(WorkItem expected, Guid leaseId, DateTime now, DateTime until)
    {
        lock (gate)
        {
            if (!Current(expected) || leaseId == Guid.Empty || until <= now || Item.Fence == long.MaxValue ||
                !(Item.State == WorkState.Requested ||
                  (Item.State == WorkState.Leased || Item.State == WorkState.Claimed ||
                   Item.State == WorkState.ExternalCreated || Item.State == WorkState.Indeterminate) && Item.LeaseUntilUtc <= now))
                return false;
            var state = Item.State == WorkState.Requested || Item.State == WorkState.Leased
                ? WorkState.Leased : Item.State;
            Set(state, Item.Fence + 1, leaseId, until);
            Writes++;
            return true;
        }
    }
    bool IsCurrentLease(WorkItem expected, DateTime now) =>
        Current(expected) && Item.LeaseId == expected.LeaseId && Item.Fence == expected.Fence &&
        Item.LeaseUntilUtc == expected.LeaseUntilUtc && now < Item.LeaseUntilUtc;
    public bool TryReserve(WorkItem expected, DateTime now)
    {
        lock (gate)
        {
            if (!IsCurrentLease(expected, now) || Item.State != WorkState.Leased) return false;
            Set(WorkState.Claimed, Item.Fence, Item.LeaseId, Item.LeaseUntilUtc);
            Writes++;
            return true;
        }
    }
    public bool TryMarkUncertain(WorkItem expected, DateTime now)
    {
        lock (gate)
        {
            if (!IsCurrentLease(expected, now) || (Item.State != WorkState.Claimed &&
                Item.State != WorkState.ExternalCreated && Item.State != WorkState.Indeterminate)) return false;
            Set(WorkState.Indeterminate, Item.Fence, Item.LeaseId, Item.LeaseUntilUtc);
            Writes++;
            return true;
        }
    }
    public bool TryCommit(WorkItem expected, OutcomeEvidence evidence, DateTime now)
    {
        lock (gate)
        {
            if (!IsCurrentLease(expected, now) || (Item.State != WorkState.Claimed &&
                Item.State != WorkState.ExternalCreated && Item.State != WorkState.Indeterminate)) return false;
            if (FailCommit)
            {
                var previous = Item;
                var previousVersion = version;
                var previousTransitions = CandidateTransitions;
                try
                {
                    CandidateTransitions++;
                    Set(WorkState.Confirmed, Item.Fence, Item.LeaseId, Item.LeaseUntilUtc);
                    throw new InvalidOperationException();
                }
                catch
                {
                    Item = previous;
                    version = previousVersion;
                    CandidateTransitions = previousTransitions;
                    throw;
                }
            }
            if (evidence.Disposition == EvidenceDisposition.Confirmed) CandidateTransitions++;
            Set(evidence.Disposition == EvidenceDisposition.Confirmed ? WorkState.Confirmed : WorkState.Failed,
                Item.Fence, Item.LeaseId, Item.LeaseUntilUtc);
            Commits++;
            Writes++;
            return true;
        }
    }
}
