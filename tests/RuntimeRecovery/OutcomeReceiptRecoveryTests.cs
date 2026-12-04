using BsoRs.BookingRuntime;
using os_sr_cact;

static class OutcomeReceiptRecoveryTests
{
    static readonly DateTime Now = new DateTime(2030, 1, 1, 0, 0, 0, DateTimeKind.Utc);

    public static void Run(Action<bool, string> check)
    {
        var actor = Guid.NewGuid();
        var org = Guid.NewGuid();
        var scope = Guid.NewGuid();
        var candidate = Guid.NewGuid();
        var correlation = Guid.NewGuid();
        var input = new Dictionary<string, object>
        {
            ["ActionType"] = "ProceedToScheduling", ["CorrelationId"] = correlation,
            ["CandidateId"] = candidate, ["ExpectedStatus"] = ActionRequest.Answered,
            ["SyntheticScopeId"] = scope
        };
        var original = new ActionRequest(actor, input, Now);
        var store = new Store(original, candidate);
        var host = new Host(org, actor, scope, original, store);
        var adapter = new OutcomeReceiptRecovery(host);
        var result = adapter.Read(correlation);
        check(result.Status == ReceiptRecoveryStatus.Recovered &&
              result.CandidateId == candidate, "lost response recovered from actual receipt types");
        check(store.Reads == 1 && store.CandidateReads == 1 && store.Writes == 0,
            "receipt recovery is read only");
        check(new OutcomeReceiptRecovery(new Host(org, actor, scope, original, store))
            .Read(correlation).Status == ReceiptRecoveryStatus.Recovered, "restart with trusted retained request");
        check(new OutcomeReceiptRecovery(null).Read(correlation).Status == ReceiptRecoveryStatus.Unresolved,
            "missing host fails closed");
        host.ActiveOrg = Guid.NewGuid();
        check(adapter.Read(correlation).Status == ReceiptRecoveryStatus.Unresolved, "wrong organization denied");
        host.ActiveOrg = org;
        host.ActiveActor = Guid.NewGuid();
        int readsBeforeDenial = store.Reads;
        check(adapter.Read(correlation).Status == ReceiptRecoveryStatus.Unresolved, "wrong actor denied");
        check(store.Reads == readsBeforeDenial, "unauthorized actor cannot probe receipt");
        host.ActiveActor = actor;
        host.ActiveScope = Guid.NewGuid();
        check(adapter.Read(correlation).Status == ReceiptRecoveryStatus.Unresolved, "wrong scope denied");
        host.ActiveScope = scope;
        check(adapter.Read(Guid.NewGuid()).Status == ReceiptRecoveryStatus.Unresolved,
            "correlation cannot enumerate");
        store.Row = null;
        check(adapter.Read(correlation).Status == ReceiptRecoveryStatus.Unresolved,
            "not found is unresolved not proof of nonexecution");
        store.Row = Store.ReceiptFor(original, candidate);
        var changed = new Dictionary<string, object>(input) { ["ExpectedStatus"] = ActionRequest.Waiting };
        host.Request = new ActionRequest(actor, changed, Now);
        check(adapter.Read(correlation).Status == ReceiptRecoveryStatus.Unresolved, "different payload denied");
        host.Request = original;
        var otherActor = Guid.NewGuid();
        var otherActorRequest = new ActionRequest(otherActor, input, Now);
        check(new OutcomeReceiptRecovery(new Host(org, otherActor, scope, otherActorRequest, store))
            .Read(correlation).Status == ReceiptRecoveryStatus.Unresolved, "receipt fingerprint binds actor");
        var otherScope = Guid.NewGuid();
        var scopeInput = new Dictionary<string, object>(input) { ["SyntheticScopeId"] = otherScope };
        var otherScopeRequest = new ActionRequest(actor, scopeInput, Now);
        check(new OutcomeReceiptRecovery(new Host(org, actor, otherScope, otherScopeRequest, store))
            .Read(correlation).Status == ReceiptRecoveryStatus.Unresolved, "receipt fingerprint binds scope");
        var actionInput = new Dictionary<string, object>(input) { ["ActionType"] = "CancelRound1",
            ["ExpectedStatus"] = ActionRequest.Scheduled, ["Reason"] = "synthetic" };
        var otherAction = new ActionRequest(actor, actionInput, Now);
        check(new OutcomeReceiptRecovery(new Host(org, actor, scope, otherAction, store))
            .Read(correlation).Status == ReceiptRecoveryStatus.Unresolved, "wrong action denied");
        store.Row.Version = "2";
        check(adapter.Read(correlation).Status == ReceiptRecoveryStatus.Unresolved, "unknown version denied");
        store.Row = Store.ReceiptFor(original, candidate);
        store.Row.Result.CandidateId = Guid.NewGuid();
        check(adapter.Read(correlation).Status == ReceiptRecoveryStatus.Unresolved, "candidate mismatch denied");
        store.Row = Store.ReceiptFor(original, candidate);
        store.DenyCandidate = true;
        try { adapter.Read(correlation); check(false, "candidate access denied"); }
        catch (OperationError) { check(true, "candidate access fault propagates"); }
        store.DenyCandidate = false;
        store.DenyTransaction = true;
        try { adapter.Read(correlation); check(false, "transaction required"); }
        catch (OperationError) { check(true, "transaction fault propagates"); }
        store.DenyTransaction = false;
        store.ThrowRead = true;
        try { adapter.Read(correlation); check(false, "uncertain read"); }
        catch (OperationError) { check(true, "uncertain storage fault propagates"); }
        store.ThrowRead = false;
        host.Request = null;
        check(adapter.Read(correlation).Status == ReceiptRecoveryStatus.Unresolved,
            "restart without trusted original request is unresolved");
        host.Request = original;
        check(typeof(ReceiptRecoveryResult).GetProperties().Select(p => p.Name).OrderBy(n => n)
            .SequenceEqual(new[] { "CandidateId", "Status" }), "outward result is minimal");

        var pendingStore = new Store(original, candidate) { Row = null, Status = ActionRequest.Answered };
        var pendingAdapter = new OutcomeReceiptRecovery(new Host(org, actor, scope, original, pendingStore));
        check(pendingAdapter.Read(correlation).Status == ReceiptRecoveryStatus.Unresolved,
            "in-flight missing receipt remains unresolved");
        CandidateOperation.Execute(original, pendingStore);
        check(pendingAdapter.Read(correlation).Status == ReceiptRecoveryStatus.Recovered,
            "committed receipt later becomes recoverable");

        var rollbackStore = new Store(original, candidate)
            { Row = null, Status = ActionRequest.Answered, FailReceipt = true };
        try { CandidateOperation.Execute(original, rollbackStore); check(false, "receipt failure"); }
        catch (OperationError) { check(true, "simulated receipt write failure"); }
        check(rollbackStore.Status == ActionRequest.Waiting, "simulated transaction changed state before rollback");
        rollbackStore.Status = ActionRequest.Answered;
        rollbackStore.Row = null;
        check(rollbackStore.Status == ActionRequest.Answered &&
              new OutcomeReceiptRecovery(new Host(org, actor, scope, original, rollbackStore))
                  .Read(correlation).Status == ReceiptRecoveryStatus.Unresolved,
            "simulated rollback restores state and receipt remains unresolved");

        var createInput = new Dictionary<string, object> {
            ["ActionType"] = "CreateCandidate", ["CorrelationId"] = Guid.NewGuid(),
            ["CandidateName"] = "Synthetic", ["CandidateEmail"] = "synthetic@example.invalid" };
        var create = new ActionRequest(actor, createInput, Now);
        var createStore = new Store(create, candidate);
        var createHost = new Host(org, actor, null, create, createStore);
        var created = new OutcomeReceiptRecovery(createHost).Read(create.Correlation);
        check(!create.CandidateId.HasValue && created.Status == ReceiptRecoveryStatus.Recovered &&
              created.CandidateId == candidate, "create uses receipt candidate and caller read");
        createStore.DenyCandidate = true;
        try { new OutcomeReceiptRecovery(createHost).Read(create.Correlation); check(false, "create access"); }
        catch (OperationError) { check(true, "create candidate access denied"); }

        var manualInput = new Dictionary<string, object> {
            ["ActionType"] = ActionRequest.ManualScheduleAction, ["CorrelationId"] = Guid.NewGuid(),
            ["CandidateId"] = candidate, ["ExpectedStatus"] = ActionRequest.Waiting,
            ["InterviewerId"] = Guid.NewGuid(), ["LocationId"] = Guid.NewGuid(),
            ["StartAt"] = Now.AddHours(1), ["EndAt"] = Now.AddHours(2) };
        var manual = new ActionRequest(actor, manualInput, Now);
        try { new ActionRequest(actor, manualInput, Now.AddDays(1)); check(false, "past schedule"); }
        catch (OperationError e) { check(e.Message == "INVALID_SCHEDULE_TIME", "past schedule revalidation fails"); }
        var manualStore = new Store(manual, candidate);
        check(new OutcomeReceiptRecovery(new Host(org, actor, null, manual, manualStore))
            .Read(manual.Correlation).Status == ReceiptRecoveryStatus.Recovered,
            "trusted retained manual request works after time passes");

        var updateInput = new Dictionary<string, object> {
            ["ActionType"] = "UpdateCandidate", ["CorrelationId"] = Guid.NewGuid(),
            ["CandidateId"] = candidate, ["ProfileFieldMask"] = "CandidatePhone",
            ["CandidatePhone"] = "synthetic" };
        var update = new ActionRequest(actor, updateInput, Now);
        var updateStore = new Store(update, candidate);
        updateStore.Row.Fingerprint = update.LegacyFingerprint;
        check(new OutcomeReceiptRecovery(new Host(org, actor, null, update, updateStore))
            .Read(update.Correlation).Status == ReceiptRecoveryStatus.Recovered, "legacy update replay parity");

        foreach (var action in new[] { "CreateCandidate", "UpdateCandidate", "RecordCall",
            "ProceedToScheduling", "MarkRound1Scheduled", ActionRequest.ManualScheduleAction,
            "RecordPass", "RecordFail", "RequestReschedule", "CancelRound1" })
        {
            int expected = action == "RecordCall" ? ActionRequest.NeedCall :
                action == "ProceedToScheduling" ? ActionRequest.Answered :
                action == "MarkRound1Scheduled" || action == ActionRequest.ManualScheduleAction ? ActionRequest.Waiting :
                action == "RecordPass" || action == "RecordFail" || action == "RequestReschedule" ||
                action == "CancelRound1" ? ActionRequest.Scheduled : ActionRequest.NeedCall;
            var args = new Dictionary<string, object> { ["ActionType"] = action, ["CorrelationId"] = Guid.NewGuid() };
            if (action == "CreateCandidate")
            { args["CandidateName"] = "Synthetic"; args["CandidateEmail"] = "synthetic@example.invalid"; }
            else
            { args["CandidateId"] = candidate; args["ExpectedStatus"] = expected; }
            if (action == "UpdateCandidate")
            { args["ProfileFieldMask"] = "CandidatePhone"; args["CandidatePhone"] = "synthetic"; }
            if (action == "RecordCall")
            { args["CallOutcome"] = ActionRequest.NeedCall; args["ContactedAt"] = Now; }
            if (ActionRequest.IsScheduleConfirmation(action) || action == "RequestReschedule")
            {
                args["InterviewerId"] = Guid.NewGuid(); args["LocationId"] = Guid.NewGuid();
                args["StartAt"] = Now.AddHours(1); args["EndAt"] = Now.AddHours(2);
            }
            if (action == "RequestReschedule" || action == "CancelRound1") args["Reason"] = "synthetic";
            var request = new ActionRequest(actor, args, Now);
            var executionStore = new Store(request, candidate) { Row = null, Status = expected };
            var executed = CandidateOperation.Execute(request, executionStore);
            int writes = executionStore.Writes;
            var recovered = new OutcomeReceiptRecovery(new Host(org, actor, null, request, executionStore))
                .Read(request.Correlation);
            check(recovered.Status == ReceiptRecoveryStatus.Recovered && recovered.CandidateId == executed.CandidateId,
                "CandidateOperation persisted receipt recovery " + action);
            check(executionStore.Writes == writes, "recovery does not execute " + action);
        }
    }

    sealed class Host : IOutcomeReceiptRecoveryHost
    {
        readonly Guid org, actor;
        readonly Guid? scope;
        readonly Store store;
        public Guid ActiveOrg, ActiveActor;
        public Guid? ActiveScope;
        public ActionRequest Request;
        public Host(Guid org, Guid actor, Guid? scope, ActionRequest request, Store store)
        {
            this.org = ActiveOrg = org; this.actor = ActiveActor = actor;
            this.scope = ActiveScope = scope; Request = request; this.store = store;
        }
        public bool TryBind(Guid correlation, out ActionRequest request, out IOperationStore result)
        {
            request = Request; result = store;
            return ActiveOrg == org && ActiveActor == actor && ActiveScope == scope &&
                Request != null && Request.Actor == ActiveActor && Request.Correlation == correlation &&
                ScopeOf(Request) == ActiveScope;
        }
        static Guid? ScopeOf(ActionRequest request) =>
            request.Values.TryGetValue("SyntheticScopeId", out var value) && value is Guid id && id != Guid.Empty
                ? id : (Guid?)null;
    }

    sealed class Store : IOperationStore
    {
        public Receipt Row;
        public int Reads, CandidateReads, Writes;
        public int Status = ActionRequest.NeedCall;
        Guid candidateId;
        public bool DenyCandidate, DenyTransaction, ThrowRead, FailReceipt;
        public Store(ActionRequest request, Guid candidate) { candidateId = candidate; Row = ReceiptFor(request, candidate); }
        public static Receipt ReceiptFor(ActionRequest request, Guid candidate) => new Receipt {
            Action = request.Action, Fingerprint = request.Fingerprint, Version = "1",
            Result = new ActionResult { CandidateId = candidate, Current = ActionRequest.Waiting }
        };
        public void RequireTransaction() { if (DenyTransaction) throw new OperationError("TRANSACTION"); }
        public Receipt FindReceipt(Guid correlation)
        {
            Reads++;
            if (ThrowRead) throw new OperationError("STORAGE");
            return Row;
        }
        public CandidateState GetCandidate(Guid id)
        {
            CandidateReads++;
            if (DenyCandidate) throw new OperationError("ACCESS");
            return new CandidateState { Id = id, CandidateNumber = "SYNTHETIC-1", Status = Status, RowVersion = "1" };
        }
        public Guid CreateCandidate(ActionRequest r) { Writes++; return candidateId; }
        public string GetCreatedCandidateNumber(ActionRequest r, Guid id) => "SYNTHETIC-1";
        public void UpdateCandidate(ActionRequest r, CandidateState c, int s) { Writes++; Status = s; }
        public Guid CreateCall(ActionRequest r, Guid id) { Writes++; return Guid.NewGuid(); }
        public Guid CreateHistory(ActionRequest r, Guid id, int p, int c) { Writes++; return Guid.NewGuid(); }
        public InterviewScheduleState GetCurrentRound1Schedule(Guid id) =>
            Status == ActionRequest.Scheduled ? new InterviewScheduleState { Id = Guid.NewGuid(), CandidateId = id } : null;
        public InterviewScheduleState GetProposedRound1Schedule(Guid id) => null;
        public InterviewScheduleState CreateRound1Schedule(ActionRequest r, Guid id, int s)
        { Writes++; return new InterviewScheduleState { Id = Guid.NewGuid(), CandidateId = id }; }
        public InterviewScheduleState UpdateRound1Schedule(ActionRequest r, InterviewScheduleState i, int s)
        { Writes++; return i; }
        public void RecordRound1Result(ActionRequest r, InterviewScheduleState i, int s) { Writes++; }
        public void CreateReceipt(ActionRequest r, ActionResult result)
        {
            Writes++;
            if (FailReceipt) throw new OperationError("SYNTHETIC_RECEIPT_FAILURE");
            Row = new Receipt { Action = r.Action, Version = "1", Fingerprint = r.Fingerprint, Result = result };
        }
    }
}
