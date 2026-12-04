using System.Reflection;
using BsoRs.BookingRuntime;
using Microsoft.Xrm.Sdk;
using os_sr_cact;
using os_sr_cact.BookingRuntime;

internal static class Stage2Main
{
    private static void Main() => Program.Stage2Tests();
}

internal static partial class Program
{
    internal static void Stage2Tests()
    {
        var host = new CombinedHost();
        var input = SubmitInput(host.Capability(), "Online");
        host.Submit(input);
        var operation = (Guid)input["OperationId"];
        var request = new BookingIntentRequest
        {
            OperationId = operation, CandidateId = Candidate,
            ExpectedCandidateRowVersion = (string)input["ExpectedCandidateRowVersion"],
            ExpectedCandidateStatus = ActionRequest.Waiting, Mode = BookingMode.Online,
            StartUtc = (DateTime)input["SelectedStartUtc"], EndUtc = (DateTime)input["SelectedEndUtc"]
        };
        var worker = Guid.NewGuid();
        var context = Stage2Context.Create(worker);
        var policy = new Stage2Policy(host.Fixture, worker);
        var workSettings = new WorkItemStoreSettings
        {
            Enabled = true, AuthorizedWriterId = BookingWriter,
            StateValues = Enum.GetValues<WorkState>().ToDictionary(s => s, s => (int)s + 100)
        };
        var settings = new BookingPersistenceSettings
        {
            Enabled = true, SchemaApproved = true, ApiIdentityBound = true,
            AuthorizedIntegrationWriterId = BookingWriter, OnlineModeValue = 1, OfflineModeValue = 2,
            StateValues = Enum.GetValues<BookingPersistenceState>().ToDictionary(s => s, StateValue)
        };
        var persistence = new BookingPersistenceStore(host.Service, context,
            new FakeCoreStore(host.Fixture.Service, context), settings, host.Fixture.Resolver, policy);
        var now = DateTime.UtcNow;
        var store = new WorkItemDataverseStore(host.Service, context, policy, workSettings, () => now);
        var stage = new Stage2BookingTransaction(host.Service, context, persistence, store, ReservationSettings(), policy);
        WorkItem Read() => store.Read(operation);
        void Tx(Action action) => host.Fixture.Service.Transaction(action);
        WorkItem item = null!;
        Tx(() => item = Read());
        var lease = Guid.NewGuid();
        Tx(() => Check(store.TryLease(item, lease, now, now.AddMinutes(2)), "worker lease persisted"));
        Tx(() => item = Read());
        Tx(() => Check(store.TryReserve(item, now), "work reserved"));
        Tx(() => item = Read());
        var claim = ProviderClaim(host.Fixture, request);
        var outcome = Outcome(host.Fixture, request);
        var stale = new WorkItem(item.OperationId, item.CandidateId, item.ActorId, item.Fingerprint,
            item.ScopeId, item.IntentVersion, item.ReceiptCorrelationId, item.QueryCorrelationId,
            item.ReferenceFingerprint, item.Version, item.State, item.Fence + 1, item.LeaseId, item.LeaseUntilUtc);
        Tx(() => Check(!stage.TryClaim(stale, claim), "incorrect fence rejects claim"));
        var badClaim = CopyClaim(claim);
        badClaim.CareerId = Guid.NewGuid();
        try { Tx(() => stage.TryClaim(item, badClaim)); throw new Exception("forged claim accepted"); }
        catch (OperationError e) when (e.Message == "PROVIDER_ATTEMPT_BINDING_INVALID") { }
        Tx(() => Check(Read().Version == item.Version, "invalid persisted claim rolls back work CAS"));
        try
        {
            var otherContext = Stage2Context.Create(Guid.NewGuid());
            _ = new Stage2BookingTransaction(host.Service, otherContext, persistence, store, ReservationSettings(), policy);
            throw new Exception("different transaction context accepted");
        }
        catch (OperationError e) when (e.Message == "BOOKING_TRANSACTION_BINDING_INVALID") { }
        Check(true, "transaction objects must share actual SDK context");
        policy.Provenance = false;
        try { Tx(() => stage.TryClaim(item, claim)); throw new Exception("missing provenance accepted"); }
        catch (InvalidOperationException e) when (e.Message == "SYNTHETIC_PROVENANCE_MISSING") { }
        Check(host.Fixture.Service.GetByValue("os_sr_intv", "os_sr_intv_idem", operation.ToString("D"))
            .GetAttributeValue<OptionSetValue>("os_sr_intv_bkst")?.Value == StateValue(BookingPersistenceState.Requested),
            "provenance failure rolls back claim");
        policy.Provenance = true;
        Tx(() => Check(stage.TryClaim(item, claim), "actual V2 provider claim persisted"));
        Check(host.Fixture.Service.GetByValue("os_sr_intv", "os_sr_intv_idem", operation.ToString("D"))
            .GetAttributeValue<OptionSetValue>("os_sr_intv_bkst")?.Value == StateValue(BookingPersistenceState.ProviderAttemptStarted),
            "persisted intent reflects provider attempt");
        try { Tx(() => stage.TryClaim(item, claim)); throw new Exception("duplicate claim accepted"); }
        catch (OperationError) { }
        try { Tx(() => stage.TryCheckpoint(item, outcome)); throw new Exception("missing event proof accepted"); }
        catch (OperationError e) when (e.Message == "BOOKING_EVENT_PROOF_UNAVAILABLE") { }
        try { Tx(() => stage.TryCommit(item, Guid.NewGuid(), outcome, EvidenceDisposition.Confirmed)); throw new Exception("missing outcome proof accepted"); }
        catch (OperationError e) when (e.Message == "BOOKING_OUTCOME_PROOF_UNAVAILABLE") { }
        Tx(() => Check(Read().State == WorkState.Claimed &&
            host.Fixture.CandidateState().Status == ActionRequest.Waiting &&
            host.Fixture.Service.Count("os_sr_csh") == 0 &&
            host.Fixture.Service.Count("os_sr_oprc") == 1, "unavailable proof leaves business state unchanged"));
        Console.WriteLine($"PASS: {assertions} Stage2 synthetic core assertions");
    }

    private sealed class Stage2Policy : IWorkItemServerPolicy, IStage2BookingPolicy, IBookingWorkerActorPolicy
    {
        private readonly Fixture fixture;
        private readonly Guid worker;
        internal bool Provenance = true;
        internal Stage2Policy(Fixture fixture, Guid worker) { this.fixture = fixture; this.worker = worker; }
        public void RequireReady(IPluginExecutionContext c)
        {
            if (!fixture.Service.TransactionActive || c.InitiatingUserId != worker || c.UserId != BookingWriter)
                throw new InvalidOperationException("SYNTHETIC_WORKER_DENIED");
        }
        public void RequireAuthorized(IPluginExecutionContext c, WorkItemMutation m, WorkItem i) => RequireReady(c);
        public void RequireAtomicIntentAndReceipt(IPluginExecutionContext c, WorkItem i) => RequireReady(c);
        public void RequireDispatchQuiescence(IPluginExecutionContext c, WorkItem i)
        {
            RequireReady(c);
            throw new InvalidOperationException("SYNTHETIC_NOT_QUIESCENT");
        }
        public void RequireWorkerActor(IPluginExecutionContext c, Guid actor, Guid operation, Guid candidate)
        {
            RequireReady(c);
            if (actor != Actor || operation == Guid.Empty || candidate != Candidate || worker == actor)
                throw new InvalidOperationException("SYNTHETIC_WORKER_DENIED");
        }
        public void RequireCurrentProvenance(IPluginExecutionContext c, WorkItem i)
        {
            RequireReady(c);
            if (!Provenance) throw new InvalidOperationException("SYNTHETIC_PROVENANCE_MISSING");
        }
    }

    private class Stage2Context : DispatchProxy
    {
        private Guid worker;
        internal static IPluginExecutionContext Create(Guid worker)
        {
            var context = Create<IPluginExecutionContext, Stage2Context>();
            ((Stage2Context)(object)context).worker = worker;
            return context;
        }
        protected override object? Invoke(MethodInfo? m, object?[]? args) => m?.Name switch
        {
            "get_UserId" => BookingWriter, "get_InitiatingUserId" => worker,
            "get_IsInTransaction" => true, "get_Stage" => 30, "get_Mode" => 0, "get_Depth" => 1,
            _ => m?.ReturnType.IsValueType == true ? Activator.CreateInstance(m.ReturnType) : null
        };
    }
}
