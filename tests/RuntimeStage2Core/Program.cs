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
        var clock = now;
        var store = new WorkItemDataverseStore(host.Service, context, policy, workSettings, () => clock);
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
        var beforeExpiryVersion = item.Version;
        try
        {
            Tx(() => store.ExecuteFenced(item, new[] { WorkState.Claimed }, WorkState.ExternalCreated,
                WorkItemMutation.Checkpoint, _ =>
                {
                    host.Service.Create(new Entity("os_sr_csh"));
                    clock = item.LeaseUntilUtc;
                }, false));
            throw new Exception("expired callback accepted");
        }
        catch (InvalidOperationException e) when (e.Message == "WORK_LEASE_EXPIRED") { }
        clock = now;
        Tx(() => Check(Read().State == WorkState.Claimed && Read().Version == beforeExpiryVersion &&
            host.Fixture.Service.Count("os_sr_csh") == 0,
            "post-callback lease expiry rolls back work CAS and callback write"));
        var claim = ProviderClaim(host.Fixture, request);
        var outcome = Outcome(host.Fixture, request);
        try
        {
            var otherContext = Stage2Context.Create(Guid.NewGuid());
            _ = new Stage2BookingTransaction(host.Service, otherContext, persistence, store, ReservationSettings(), policy);
            throw new Exception("different transaction context accepted");
        }
        catch (OperationError e) when (e.Message == "BOOKING_TRANSACTION_BINDING_INVALID") { }
        Check(true, "transaction objects must share actual SDK context");
        try { Tx(() => stage.TryCheckpoint(item, outcome)); throw new Exception("missing event proof accepted"); }
        catch (OperationError e) when (e.Message == "BOOKING_EVENT_PROOF_UNAVAILABLE") { }
        try { Tx(() => stage.TryCommit(item, Guid.NewGuid(), outcome, EvidenceDisposition.Confirmed)); throw new Exception("missing outcome proof accepted"); }
        catch (OperationError e) when (e.Message == "BOOKING_OUTCOME_PROOF_UNAVAILABLE") { }
        var authority = new SyntheticEvidenceAuthority(host.Fixture);
        var proofStore = new EvidenceProofStore(host.Service, context, new EvidenceProofSettings
        {
            Enabled = true, ServiceUserId = BookingWriter, IssuerUserId = worker,
            ConsumerUserId = worker, SigningKey = Enumerable.Repeat((byte)42, 32).ToArray()
        }, authority, () => clock);
        stage = new Stage2BookingTransaction(host.Service, context, persistence, store,
            ReservationSettings(), policy, proofStore);
        var intentBefore = host.Fixture.Service.GetByValue("os_sr_intv", "os_sr_intv_idem", operation.ToString("D"));
        var candidateBefore = host.Fixture.CandidateState();
        void Disabled(Action action)
        {
            try { Tx(action); throw new Exception("unsafe Stage2 operation accepted"); }
            catch (OperationError e) when (e.Message == "BOOKING_STAGE2_FENCING_UNAVAILABLE") { }
            Check(true, "Stage2 operation is hard-disabled");
        }
        var proofId = Guid.NewGuid();
        Tx(() => host.Service.Create(new Entity("os_sr_bke", proofId) { ["os_sr_bke_used"] = false }));
        var proofBefore = host.Fixture.Service.Get("os_sr_bke", proofId).RowVersion;
        var externalItem = new WorkItem(item.OperationId, item.CandidateId, item.ActorId, item.Fingerprint,
            item.ScopeId, item.IntentVersion, item.ReceiptCorrelationId, item.QueryCorrelationId,
            item.ReferenceFingerprint, item.Version, WorkState.ExternalCreated, item.Fence, item.LeaseId,
            item.LeaseUntilUtc);
        Disabled(() => stage.TryClaim(item, claim));
        Disabled(() => stage.BindEvidence(item, outcome, EvidenceDisposition.Confirmed,
            EvidencePurpose.Checkpoint, Guid.Empty));
        Disabled(() => stage.BindEvidence(externalItem, outcome, EvidenceDisposition.Confirmed,
            EvidencePurpose.Commit, Guid.NewGuid()));
        Disabled(() => stage.TryCheckpoint(item, outcome, proofId));
        Disabled(() => stage.TryCommit(externalItem, Guid.NewGuid(), outcome, EvidenceDisposition.Confirmed, proofId));
        Disabled(() => stage.TryCommit(externalItem, Guid.NewGuid(), outcome, EvidenceDisposition.Failed, proofId));
        Tx(() => Check(Read().Version == item.Version && Read().State == WorkState.Claimed &&
            host.Fixture.CandidateState().Status == ActionRequest.Waiting &&
            host.Fixture.CandidateState().RowVersion == candidateBefore.RowVersion &&
            host.Fixture.Service.GetByValue("os_sr_intv", "os_sr_intv_idem", operation.ToString("D")).RowVersion == intentBefore.RowVersion &&
            host.Fixture.Service.Get("os_sr_bke", proofId).RowVersion == proofBefore &&
            !host.Fixture.Service.Get("os_sr_bke", proofId).GetAttributeValue<bool>("os_sr_bke_used") &&
            host.Fixture.Service.Count("os_sr_csh") == 0 && host.Fixture.Service.Count("os_sr_oprc") == 1 &&
            authority.Calls == 0, "disabled operations leave work, intent, candidate, proof and receipts unchanged"));
        Console.WriteLine($"PASS: {assertions} Stage2 synthetic core assertions");
    }

    private sealed class SyntheticEvidenceAuthority : IEvidenceIssuanceAuthority
    {
        private readonly Fixture fixture;
        internal int Calls;
        internal SyntheticEvidenceAuthority(Fixture fixture) { this.fixture = fixture; }
        public void RequireIndependentProviderReadback(IPluginExecutionContext c, EvidenceBinding b, EvidencePurpose p)
        {
            if (!fixture.Service.TransactionActive) throw new InvalidOperationException("SYNTHETIC_TRANSACTION_MISSING");
            Calls++;
        }
        public void RequireDispatchQuiescence(IPluginExecutionContext c, EvidenceBinding b, EvidencePurpose p)
        {
            if (!fixture.Service.TransactionActive) throw new InvalidOperationException("SYNTHETIC_TRANSACTION_MISSING");
            Calls++;
        }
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
