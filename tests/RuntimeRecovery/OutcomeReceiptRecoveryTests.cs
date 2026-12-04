using BsoRs.BookingRuntime;
using os_sr_cact;

static class OutcomeReceiptRecoveryTests
{
    static readonly DateTime Now = new DateTime(2030, 1, 1, 0, 0, 0, DateTimeKind.Utc);

    public static void Run(Action<bool, string> check)
    {
        var host = new Host();
        var request = Request(host, "ProceedToScheduling");
        var adapter = new OutcomeReceiptRecovery(host);
        var attemptKey = host.AttemptKey;
        check(host.Transaction(() => adapter.ReadHandle(attemptKey)).Status == ReceiptRecoveryStatus.Unresolved,
            "pending operation has no recoverable outcome");
        Throws(check, () => host.Capture(adapter, request), "unbound issued key fails before operation");
        check(host.Store.ReceiptWrites == 0 && host.Store.Writes == 0, "missing prebinding performs no writes");
        check(host.Prebind(request, attemptKey), "attempt independently prebound");
        var capture = host.Capture(adapter, request);
        check(capture.Handle != Guid.Empty && host.Bindings.Count == 1, "binding captured with operation");
        check(host.Store.Row != null && host.Store.Status == ActionRequest.Waiting, "receipt and mutation committed");
        var saved = host.Bindings[capture.Handle];
        check(saved.ActorId == request.Actor && saved.OrganizationId == host.OrganizationId &&
            saved.ScopeId == host.ScopeId && saved.Correlation == request.Correlation &&
            saved.Fingerprint == request.Fingerprint && saved.LegacyFingerprint == request.LegacyFingerprint &&
            saved.ResultCandidateId == host.Store.CandidateId, "minimal binding derived from request and result");
        check(typeof(OutcomeRequestBinding).GetProperties().All(p => !p.CanWrite), "binding immutable");
        var oldHost = new LegacyHost(request, host.Store);
        check(new OutcomeReceiptRecovery(oldHost).Read(request.Correlation).Status == ReceiptRecoveryStatus.Unresolved,
            "unchanged legacy host remains source-compatible but cannot prove current attempt");
        var provenHost = new ProvenLegacyHost(request, host.Store);
        check(new OutcomeReceiptRecovery(provenHost).Read(request.Correlation).Status == ReceiptRecoveryStatus.Recovered,
            "legacy TryBind and Read recover with trusted exact-attempt proof");
        provenHost.Proof = false;
        check(new OutcomeReceiptRecovery(provenHost).Read(request.Correlation).Status == ReceiptRecoveryStatus.Unresolved,
            "legacy path refuses missing attempt proof");
        provenHost.Proof = true;
        var identicalOtherAttempt = new ActionRequest(host.ActorId,
            new Dictionary<string, object>(request.Values), Now);
        provenHost.Request = identicalOtherAttempt;
        provenHost.CurrentAttempt = identicalOtherAttempt;
        check(new OutcomeReceiptRecovery(provenHost).Read(request.Correlation).Status == ReceiptRecoveryStatus.Unresolved,
            "legacy matching receipt from a different attempt is not proof");
        provenHost.Request = request;
        provenHost.CurrentAttempt = request;
        check(new OutcomeReceiptRecovery().ReadHandle(capture.Handle).Status == ReceiptRecoveryStatus.Unresolved,
            "default disabled");
        check(host.Transaction(() => new OutcomeReceiptRecovery(host).ReadHandle(attemptKey)).Status ==
            ReceiptRecoveryStatus.Recovered, "lost response recovered after restart");
        host.PrebindingAvailable = false;
        var prebindingReceiptReads = host.Store.ReceiptReads;
        check(host.Transaction(() => adapter.ReadHandle(attemptKey)).Status == ReceiptRecoveryStatus.Unresolved &&
            host.Store.ReceiptReads == prebindingReceiptReads,
            "missing or revoked prebinding prevents outcome lookup");
        host.PrebindingAvailable = true;
        check(capture.Handle == attemptKey, "recovery key known before submission");
        var duplicate = host.Capture(adapter, request);
        check(duplicate.Result.Replay && duplicate.Handle == capture.Handle && host.Bindings.Count == 1,
            "exact terminal replay reuses existing handle");
        var newReplayKey = host.IssueAttemptKey();
        check(host.Prebind(request, newReplayKey), "distinct exact-payload attempt prebound");
        var newReplay = host.Capture(adapter, request, newReplayKey);
        check(newReplay.Result.Replay && newReplay.Handle == Guid.Empty && host.Bindings.Count == 1 &&
            host.Transaction(() => adapter.ReadHandle(newReplayKey)).Status == ReceiptRecoveryStatus.Unresolved,
            "new attempt key does not adopt a previous success on replay");
        host.Bindings.Clear();
        check(host.Transaction(() => adapter.ReadHandle(attemptKey)).Status == ReceiptRecoveryStatus.Unresolved,
            "missing binding cannot recover handle");
        duplicate = host.Capture(adapter, request);
        check(duplicate.Result.Replay && duplicate.Handle == Guid.Empty && host.Bindings.Count == 0,
            "preexisting receipt replay remains successful without invented binding");
        host.Bindings.Add(capture.Handle, saved);
        host.BindingOverride = Clone(saved, fingerprint: new string('a', 64));
        check(host.Transaction(() => adapter.ReadHandle(attemptKey)).Status == ReceiptRecoveryStatus.Unresolved,
            "recovery refuses replaced handle mapping");
        duplicate = host.Capture(adapter, request);
        check(duplicate.Result.Replay && duplicate.Handle == Guid.Empty,
            "replay will not return handle whose lookup was replaced");
        host.BindingOverride = null;
        var changedInputs = new Dictionary<string, object>(request.Values)
        { ["ExpectedStatus"] = ActionRequest.Waiting };
        var changedRequest = new ActionRequest(host.ActorId, changedInputs, Now);
        provenHost.Request = changedRequest;
        provenHost.CurrentAttempt = changedRequest;
        check(new OutcomeReceiptRecovery(provenHost).Read(request.Correlation).Status == ReceiptRecoveryStatus.Unresolved,
            "legacy trusted changed attempt cannot match old receipt");
        var changedAttempt = host.IssueAttemptKey();
        check(host.Prebind(changedRequest, changedAttempt), "conflicting attempt independently prebound");
        Throws(check, () => host.Capture(adapter, changedRequest, changedAttempt), "different replay payload denied by engine");
        check(host.Transaction(() => new OutcomeReceiptRecovery(host).ReadHandle(changedAttempt)).Status ==
            ReceiptRecoveryStatus.Unresolved, "lost conflict response cannot recover old successful attempt");
        check(host.Transaction(() => adapter.ReadHandle(request.Correlation)).Status == ReceiptRecoveryStatus.Unresolved,
            "correlation alone is not a recovery key");
        Throws(check, () => host.Capture(adapter, changedRequest, attemptKey),
            "issued key cannot be reassigned to changed request");
        Throws(check, () => host.Capture(adapter, request, Guid.NewGuid()),
            "unissued attempt key rejected");
        check(host.Bindings.Count == 1 && host.Store.ReceiptWrites == 1, "conflicting replay has no new binding");
        check(host.Transaction(() => adapter.ReadHandle(Guid.Empty)).Status == ReceiptRecoveryStatus.Unresolved &&
            host.Transaction(() => adapter.ReadHandle(Guid.NewGuid())).Status == ReceiptRecoveryStatus.Unresolved,
            "empty and absent handles closed");

        var otherHandle = Guid.NewGuid();
        host.Bindings[otherHandle] = saved;
        check(host.Transaction(() => adapter.ReadHandle(otherHandle)).Status == ReceiptRecoveryStatus.Unresolved,
            "substituted handle rejected");
        host.Bindings.Remove(otherHandle);
        host.BindingOverride = Clone(saved, action: "RecordPass");
        check(host.Transaction(() => adapter.ReadHandle(capture.Handle)).Status == ReceiptRecoveryStatus.Unresolved,
            "substituted action rejected by actual receipt");
        host.BindingOverride = Clone(saved, fingerprint: new string('b', 64));
        check(host.Transaction(() => adapter.ReadHandle(capture.Handle)).Status == ReceiptRecoveryStatus.Unresolved,
            "substituted fingerprint rejected by receipt");
        host.BindingOverride = Clone(saved, fingerprint: "malformed");
        check(host.Transaction(() => adapter.ReadHandle(capture.Handle)).Status == ReceiptRecoveryStatus.Unresolved,
            "malformed fingerprint rejected");
        host.BindingOverride = Clone(saved, candidate: Guid.NewGuid());
        check(host.Transaction(() => adapter.ReadHandle(capture.Handle)).Status == ReceiptRecoveryStatus.Unresolved,
            "substituted candidate rejected");
        host.BindingOverride = Clone(saved, correlation: Guid.NewGuid());
        check(host.Transaction(() => adapter.ReadHandle(capture.Handle)).Status == ReceiptRecoveryStatus.Unresolved,
            "substituted correlation rejected");
        host.BindingOverride = null;
        host.Store.Row.Version = "2";
        check(host.Transaction(() => adapter.ReadHandle(capture.Handle)).Status == ReceiptRecoveryStatus.Unresolved,
            "unknown receipt version denied");
        host.Store.Row.Version = "1";
        var oldCandidate = host.Store.Row.Result.CandidateId;
        host.Store.Row.Result.CandidateId = Guid.NewGuid();
        check(host.Transaction(() => adapter.ReadHandle(capture.Handle)).Status == ReceiptRecoveryStatus.Unresolved,
            "receipt candidate mismatch denied");
        host.Store.Row.Result.CandidateId = oldCandidate;
        check(typeof(ReceiptRecoveryResult).GetProperties().Select(p => p.Name).OrderBy(n => n)
            .SequenceEqual(new[] { "CandidateId", "Status" }), "outward result is minimal");
        host.ActiveOrganization = Guid.NewGuid();
        check(host.Transaction(() => adapter.ReadHandle(capture.Handle)).Status == ReceiptRecoveryStatus.Unresolved,
            "wrong org rejected");
        host.ActiveOrganization = saved.OrganizationId;
        host.ActiveActor = Guid.NewGuid();
        check(host.Transaction(() => adapter.ReadHandle(capture.Handle)).Status == ReceiptRecoveryStatus.Unresolved,
            "wrong actor rejected");
        host.ActiveActor = saved.ActorId;
        host.ActiveScope = Guid.NewGuid();
        check(host.Transaction(() => adapter.ReadHandle(capture.Handle)).Status == ReceiptRecoveryStatus.Unresolved,
            "wrong scope rejected");
        host.ActiveScope = saved.ScopeId;
        host.Authorized = false;
        var reads = host.Store.ReceiptReads;
        check(host.Transaction(() => adapter.ReadHandle(capture.Handle)).Status == ReceiptRecoveryStatus.Unresolved &&
            host.Store.ReceiptReads == reads, "revocation prevents receipt probing");
        host.Authorized = true;
        var receipt = host.Store.Row;
        host.Store.Row = null;
        check(host.Transaction(() => adapter.ReadHandle(capture.Handle)).Status == ReceiptRecoveryStatus.Unresolved,
            "missing receipt unresolved");
        host.Store.Row = receipt;
        host.Store.DenyCandidate = true;
        Throws(check, () => host.Transaction(() => adapter.ReadHandle(capture.Handle)), "candidate access fault propagates");
        host.Store.DenyCandidate = false;
        host.Store.ThrowRead = true;
        Throws(check, () => host.Transaction(() => adapter.ReadHandle(capture.Handle)), "storage fault propagates");
        host.Store.ThrowRead = false;
        host.Store.DenyTransaction = true;
        Throws(check, () => host.Transaction(() => adapter.ReadHandle(capture.Handle)), "transaction fault propagates");
        host.Store.DenyTransaction = false;

        var bad = new Host { FailCapture = true };
        var badAdapter = new OutcomeReceiptRecovery(bad);
        var badRequest = Request(bad, "ProceedToScheduling");
        check(bad.Prebind(badRequest, bad.AttemptKey), "failed operation key prebound independently");
        Throws(check, () => bad.Capture(badAdapter, badRequest),
            "capture failure propagates");
        check(bad.Store.Row == null && bad.Store.Status == ActionRequest.Answered && bad.Bindings.Count == 0,
            "capture failure rolls back mutation receipt and binding");
        var reassignedValues = new Dictionary<string, object>(badRequest.Values)
        { ["ExpectedStatus"] = ActionRequest.Waiting };
        var reassigned = new ActionRequest(bad.ActorId, reassignedValues, Now);
        check(!bad.Prebind(reassigned, bad.AttemptKey), "rolled-back operation cannot reassign committed prebinding");
        Throws(check, () => bad.Capture(badAdapter, reassigned), "reassigned failed attempt cannot execute");
        check(bad.Store.Row == null && bad.Bindings.Count == 0, "reassignment after rollback cannot create receipt");
        var mapped = OutcomeReceiptRecovery.ReadExternal(() => bad.Transaction(() =>
        {
            badAdapter.CaptureAndExecute();
            return badAdapter.ReadHandle(Guid.NewGuid());
        }));
        check(mapped.Status == ReceiptRecoveryStatus.Unresolved && bad.Store.Row == null &&
            bad.Store.Status == ActionRequest.Answered && bad.Bindings.Count == 0,
            "external mapping occurs after rollback");
        host.Store.ThrowRead = true;
        check(OutcomeReceiptRecovery.ReadExternal(() => host.Transaction(() => adapter.ReadHandle(capture.Handle)))
            .Status == ReceiptRecoveryStatus.Unresolved, "storage faults externally uniform");
        host.Store.ThrowRead = false;
        var receiptFailure = new Host();
        receiptFailure.Store.FailReceipt = true;
        var receiptRequest = Request(receiptFailure, "ProceedToScheduling");
        check(receiptFailure.Prebind(receiptRequest, receiptFailure.AttemptKey), "receipt failure attempt prebound");
        Throws(check, () => receiptFailure.Capture(new OutcomeReceiptRecovery(receiptFailure),
            receiptRequest), "receipt failure propagates");
        check(receiptFailure.Store.Row == null && receiptFailure.Bindings.Count == 0 &&
            receiptFailure.Store.Status == ActionRequest.Answered, "receipt failure rolls back binding and state");

        var denied = new Host { Authorized = false };
        var deniedRequest = Request(denied, "ProceedToScheduling");
        check(denied.Prebind(deniedRequest, denied.AttemptKey), "denied attempt fixture prebound");
        Throws(check, () => denied.Capture(new OutcomeReceiptRecovery(denied), deniedRequest),
            "unauthorized capture denied");
        check(denied.Store.Row == null && denied.Store.Writes == 0, "unauthorized input no writes");
        var noHost = new OutcomeReceiptRecovery();
        Throws(check, () => noHost.CaptureAndExecute(), "capture disabled without host");

        var race = new Host();
        var raceRequest = Request(race, "ProceedToScheduling");
        var raceAdapter = new OutcomeReceiptRecovery(race);
        check(race.Prebind(raceRequest, race.AttemptKey), "racing requests share independently committed binding");
        var tasks = Enumerable.Range(0, 12).Select(_ => Task.Run(() =>
        {
            try { return race.Capture(raceAdapter, raceRequest); }
            catch (OperationError) { return null; }
        })).ToArray();
        Task.WaitAll(tasks);
        check(tasks.All(t => t.Result != null && t.Result.Handle != Guid.Empty) &&
            tasks.Select(t => t.Result.Handle).Distinct().Count() == 1 && race.Bindings.Count == 1 &&
            race.Store.ReceiptWrites == 1, "competing exact replays reuse one committed binding and receipt");

        var snapshotHost = new Host();
        var snapshotRequest = Request(snapshotHost, "ProceedToScheduling");
        var snapshotAdapter = new OutcomeReceiptRecovery(snapshotHost);
        check(snapshotHost.Prebind(snapshotRequest, snapshotHost.AttemptKey), "snapshot request prebound");
        var snapshot = snapshotHost.Capture(snapshotAdapter, snapshotRequest);
        var issuedHash = snapshotHost.Bindings[snapshot.Handle].Fingerprint;
        ((IDictionary<string, object>)snapshotRequest.Values)["ExpectedStatus"] = ActionRequest.Waiting;
        check(snapshotHost.Bindings[snapshot.Handle].Fingerprint == issuedHash &&
            snapshotHost.Transaction(() => snapshotAdapter.ReadHandle(snapshot.Handle)).Status == ReceiptRecoveryStatus.Recovered,
            "issued snapshot does not retain mutable request payload");

        foreach (var action in new[] { "CreateCandidate", "UpdateCandidate", "RecordCall",
            "ProceedToScheduling", "MarkRound1Scheduled", ActionRequest.ManualScheduleAction,
            "RecordPass", "RecordFail", "RequestReschedule", "CancelRound1" })
        {
            var h = new Host { ActiveScope = null };
            var r = Request(h, action);
            var a = new OutcomeReceiptRecovery(h);
            check(h.Prebind(r, h.AttemptKey), "attempt prebound " + action);
            var captured = h.Capture(a, r);
            int writes = h.Store.Writes;
            check(h.Transaction(() => new OutcomeReceiptRecovery(h).ReadHandle(captured.Handle)).CandidateId ==
                captured.Result.CandidateId, "real engine receipt recovered " + action);
            check(h.Store.Writes == writes, "recovery read only " + action);
            if (action == "UpdateCandidate")
            {
                h.Store.Row.Fingerprint = r.LegacyFingerprint;
                check(h.Transaction(() => a.ReadHandle(captured.Handle)).Status == ReceiptRecoveryStatus.Recovered,
                    "legacy update fingerprint accepted");
            }
            if (action == ActionRequest.ManualScheduleAction)
            {
                try { new ActionRequest(h.ActorId, Inputs(h, action, r.Correlation), Now.AddDays(1)); check(false, "past schedule"); }
                catch (OperationError e) { check(e.Message == "INVALID_SCHEDULE_TIME", "restart reconstruction rejects past schedule"); }
                check(h.Transaction(() => a.ReadHandle(captured.Handle)).Status == ReceiptRecoveryStatus.Recovered,
                    "past schedule recovers without reconstructing request");
            }
        }
    }

    static void Throws(Action<bool, string> check, Action action, string message)
    {
        try { action(); check(false, message); }
        catch (OperationError) { check(true, message); }
    }

    static OutcomeRequestBinding Clone(OutcomeRequestBinding b, string action = null,
        string fingerprint = null, Guid? candidate = null, Guid? correlation = null) =>
        new OutcomeRequestBinding(b.Handle, b.OrganizationId, b.ActorId, b.ScopeId, action ?? b.Action,
            correlation ?? b.Correlation, fingerprint ?? b.Fingerprint, b.LegacyFingerprint,
            b.RequestCandidateId, candidate ?? b.ResultCandidateId);

    static ActionRequest Request(Host h, string action) =>
        new ActionRequest(h.ActorId, Inputs(h, action, Guid.NewGuid()), Now);

    static Dictionary<string, object> Inputs(Host h, string action, Guid correlation)
    {
        var args = new Dictionary<string, object> { ["ActionType"] = action, ["CorrelationId"] = correlation };
        if (h.ScopeId.HasValue) args["SyntheticScopeId"] = h.ScopeId.Value;
        if (action == "CreateCandidate")
        { args["CandidateName"] = "Synthetic"; args["CandidateEmail"] = "synthetic@example.invalid"; }
        else
        { args["CandidateId"] = h.Store.CandidateId; args["ExpectedStatus"] = h.Store.Status; }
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
        h.Store.Status = action == "RecordCall" ? ActionRequest.NeedCall :
            action == "ProceedToScheduling" ? ActionRequest.Answered :
            ActionRequest.IsScheduleConfirmation(action) ? ActionRequest.Waiting :
            action == "RecordPass" || action == "RecordFail" || action == "RequestReschedule" ||
            action == "CancelRound1" ? ActionRequest.Scheduled : ActionRequest.NeedCall;
        if (action != "CreateCandidate") args["ExpectedStatus"] = h.Store.Status;
        return args;
    }

    class LegacyHost : IOutcomeReceiptRecoveryHost
    {
        public ActionRequest Request;
        readonly IOperationStore store;
        public LegacyHost(ActionRequest request, IOperationStore store) { Request = request; this.store = store; }
        public bool TryBind(Guid correlation, out ActionRequest request, out IOperationStore boundStore)
        { request = Request; boundStore = store; return true; }
    }

    sealed class ProvenLegacyHost : LegacyHost, IOutcomeReceiptRecoveryAttemptProofHost
    {
        public bool Proof = true;
        public ActionRequest CurrentAttempt;
        readonly ActionRequest committedAttempt;
        readonly IOperationStore committedStore;
        public ProvenLegacyHost(ActionRequest request, IOperationStore store) : base(request, store)
        { CurrentAttempt = request; committedAttempt = request; committedStore = store; }
        public bool ProvesReceiptForCurrentAttempt(Guid correlation, ActionRequest request, Receipt receipt) =>
            Proof && ReferenceEquals(request, CurrentAttempt) && ReferenceEquals(request, committedAttempt) &&
            request.Correlation == correlation && ReferenceEquals(committedStore.FindReceipt(correlation), receipt);
    }

    sealed class Host : IOutcomeReceiptRecoveryDurableHost, IOutcomeReceiptRecoverySession
    {
        readonly object gate = new object();
        readonly HashSet<Guid> issued = new HashSet<Guid>();
        readonly Dictionary<Guid, (Guid Org, Guid Actor, Guid? Scope, Guid Correlation, string Action, string Fingerprint, string Legacy)> attempts =
            new Dictionary<Guid, (Guid, Guid, Guid?, Guid, string, string, string)>();
        public readonly Dictionary<Guid, OutcomeRequestBinding> Bindings = new Dictionary<Guid, OutcomeRequestBinding>();
        public readonly Store Store = new Store();
        public Guid ActiveOrganization = Guid.NewGuid(), ActiveActor = Guid.NewGuid();
        public Guid? ActiveScope = Guid.NewGuid();
        public bool Authorized = true, FailCapture, PrebindingAvailable = true;
        public OutcomeRequestBinding BindingOverride;
        public ActionRequest CurrentRequest;
        public readonly Guid AttemptKey;
        Guid currentAttempt;
        public Host() { AttemptKey = IssueAttemptKey(); }
        public Guid IssueAttemptKey() { var key = Guid.NewGuid(); issued.Add(key); return key; }
        public bool Prebind(ActionRequest request, Guid key)
        {
            lock (gate)
            {
                if (!issued.Contains(key) || attempts.ContainsKey(key) || request.Actor != ActorId) return false;
                attempts.Add(key, Snapshot(request));
                return true;
            }
        }
        (Guid, Guid, Guid?, Guid, string, string, string) Snapshot(ActionRequest request) =>
            (OrganizationId, request.Actor, ScopeId, request.Correlation, request.Action,
                request.Fingerprint, request.LegacyFingerprint);
        public Guid OrganizationId => ActiveOrganization;
        public Guid ActorId => ActiveActor;
        public Guid? ScopeId => ActiveScope;
        IOperationStore IOutcomeReceiptRecoverySession.Store => Store;
        public bool TryBind(Guid correlation, out ActionRequest request, out IOperationStore store)
        { request = null; store = null; return false; }
        public bool TryOpen(out IOutcomeReceiptRecoverySession session) { session = this; return true; }
        public bool AuthorizeCapture(ActionRequest r) => Authorized;
        public bool AuthorizeRecovery(OutcomeRequestBinding b) => Authorized;
        public ActionRequest GetValidatedRequest() => CurrentRequest;
        public Guid GetAttemptKey() => currentAttempt;
        public bool VerifyPreboundAttempt(Guid key, ActionRequest request) =>
            PrebindingAvailable && issued.Contains(key) && attempts.TryGetValue(key, out var existing) && existing == Snapshot(request);
        public bool VerifyOutcomePrebinding(OutcomeRequestBinding binding) =>
            PrebindingAvailable && attempts.TryGetValue(binding.Handle, out var existing) &&
            existing == (binding.OrganizationId, binding.ActorId, binding.ScopeId, binding.Correlation,
                binding.Action, binding.Fingerprint, binding.LegacyFingerprint);
        public bool TryCapture(Guid handle, OutcomeRequestBinding binding)
        {
            if (FailCapture || Bindings.ContainsKey(handle)) return false;
            Bindings.Add(handle, binding); return true;
        }

        public OutcomeRequestBinding FindBinding(Guid handle) =>
            BindingOverride ?? (Bindings.TryGetValue(handle, out var binding) ? binding : null);
        public OutcomeCaptureResult Capture(OutcomeReceiptRecovery adapter, ActionRequest request, Guid? key = null) =>
            Transaction(() => { CurrentRequest = request; currentAttempt = key ?? AttemptKey; return adapter.CaptureAndExecute(); });
        public T Transaction<T>(Func<T> action)
        {
            lock (gate)
            {
                var row = Store.Row; var status = Store.Status; var writes = Store.Writes;
                var receipts = Store.ReceiptWrites; var correlation = Store.ReceiptCorrelation;
                var bindings = new Dictionary<Guid, OutcomeRequestBinding>(Bindings);
                try { return action(); }
                catch
                {
                    Store.Row = row; Store.Status = status; Store.Writes = writes; Store.ReceiptWrites = receipts;
                    Store.ReceiptCorrelation = correlation;
                    Bindings.Clear(); foreach (var pair in bindings) Bindings.Add(pair.Key, pair.Value);
                    throw;
                }
            }
        }
    }

    sealed class Store : IOperationStore
        {
            public Receipt Row;
            public int ReceiptReads, CandidateReads, Writes, ReceiptWrites;
            public int Status = ActionRequest.NeedCall;
            public readonly Guid CandidateId = Guid.NewGuid();
            public bool DenyCandidate, DenyTransaction, ThrowRead, FailReceipt;
            public void RequireTransaction() { if (DenyTransaction) throw new OperationError("TRANSACTION"); }
            public Receipt FindReceipt(Guid correlation)
            {
                ReceiptReads++;
                if (ThrowRead) throw new OperationError("STORAGE");
                return Row != null && correlation == ReceiptCorrelation ? Row : null;
            }
            public Guid ReceiptCorrelation;
            public CandidateState GetCandidate(Guid id)
            {
                CandidateReads++;
                if (DenyCandidate) throw new OperationError("ACCESS");
                return new CandidateState { Id = id, CandidateNumber = "SYNTHETIC-1", Status = Status, RowVersion = "1" };
            }
            public Guid CreateCandidate(ActionRequest r) { Writes++; return CandidateId; }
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
                ReceiptWrites++;
                ReceiptCorrelation = r.Correlation;
                Row = new Receipt { Action = r.Action, Version = "1", Fingerprint = r.Fingerprint, Result = result };
            }
    }
}
