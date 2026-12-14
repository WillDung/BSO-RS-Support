using BsoRs.BookingRuntime;
using Microsoft.Xrm.Sdk;
using os_sr_cact;
using os_sr_cact.BookingRuntime;

internal static partial class Program
{
    private static readonly Guid TrustedWorker = Guid.Parse("20000000-0000-0000-0000-0000000000a1");
    private static readonly Guid UntrustedWorker = Guid.Parse("20000000-0000-0000-0000-0000000000a2");

    // Test-only: accepts the persisted actor or one named worker, only for the exact bound
    // operation and candidate. It is not a production identity policy.
    private sealed class WorkerAwarePolicy : IBookingReservationBoundaryPolicy, IWorkItemServerPolicy,
        IBookingWorkerIdentityPolicy
    {
        private readonly Fixture fixture;
        internal readonly List<(Guid Actor, Guid Operation, Guid Candidate)> Authorizations = new();
        internal WorkerAwarePolicy(Fixture fixture) => this.fixture = fixture;
        public void Authorize(IPluginExecutionContext context, Guid actorId, Guid operationId, Guid candidateId)
        {
            Authorizations.Add((actorId, operationId, candidateId));
            if (context.InitiatingUserId != TrustedWorker || actorId != Actor || candidateId != Candidate)
                throw new OperationError("SYNTHETIC_WORKER_DENIED");
        }
        public void RequireWork(IPluginExecutionContext context, WorkItem item)
        {
            if (context.InitiatingUserId != item.ActorId)
                Authorize(context, item.ActorId, item.OperationId, item.CandidateId);
        }
        public void RequireSharedBoundary(IPluginExecutionContext context) => RequireReady(context);
        public void RequireProviderDispatchDisabled(IPluginExecutionContext context) => RequireReady(context);
        public void RequireReady(IPluginExecutionContext context)
        {
            if (!fixture.Service.TransactionActive || !context.IsInTransaction || context.UserId != BookingWriter ||
                (context.InitiatingUserId != Actor && context.InitiatingUserId != TrustedWorker))
                throw new OperationError("SYNTHETIC_CONTEXT_INVALID");
        }
        public void RequireAuthorized(IPluginExecutionContext context, WorkItemMutation mutation, WorkItem item)
        {
            RequireReady(context);
            if (item.ActorId != Actor || item.CandidateId != Candidate || item.ScopeId != BookingScope)
                throw new OperationError("SYNTHETIC_ACCESS_DENIED");
        }
        public void RequireAtomicIntentAndReceipt(IPluginExecutionContext context, WorkItem item) => RequireReady(context);
        public void RequireDispatchQuiescence(IPluginExecutionContext context, WorkItem item) =>
            throw new OperationError("SYNTHETIC_OUTCOME_UNAVAILABLE");
    }

    internal static void MutationProvenanceTests()
    {
        var fixture = new Fixture(integrationWriter: BookingWriter);
        fixture.Resolver.ScopeId = BookingScope;
        foreach (var key in new[] { $"CAND-{Candidate:D}-R01", $"TA-{Ta:D}", $"ROOM-{Room:D}" })
            fixture.Service.Create(new Entity("os_sr_bklk") { ["os_sr_bklk_key"] = key });
        var sdk = new SyntheticSdkBoundary(fixture.Service);
        var actorContext = CombinedContext.Create(new ParameterCollection(), BookingSdkDispatcher.MessageName, 2);
        var settings = ReservationSettings();
        var workSettings = new WorkItemStoreSettings
        {
            Enabled = true, AuthorizedWriterId = BookingWriter,
            StateValues = Enum.GetValues<WorkState>().ToDictionary(state => state, state => (int)state + 100)
        };
        var policy = new WorkerAwarePolicy(fixture);
        var resolver = new SnapshotResolverFactory(fixture);
        var referencePolicy = new DataverseBookingWorkReferencePolicy(resolver, new SnapshotKeys());
        var syntheticPolicy = new SyntheticPolicy(fixture);
        var dispatcher = new BookingCommandDispatcher(sdk, sdk, actorContext, fixture.Store, syntheticPolicy,
            new DataverseBookingReservationComposition(settings, syntheticPolicy),
            new DataverseBookingWorkItemComposition(settings, workSettings, syntheticPolicy, syntheticPolicy,
                referencePolicy), BookingWriter);
        var request = Request(Guid.NewGuid());
        fixture.Service.Transaction(() => dispatcher.BeginOrRead(request));

        var provenance = new BookingMutationProvenance(policy, referencePolicy, policy, workSettings);
        var fail = new DataverseBookingReservationComposition(settings, policy);
        var ready = new DataverseBookingReservationComposition(settings, policy, provenance);
        var workerContext = CombinedContext.Create(new ParameterCollection(), BookingSdkDispatcher.MessageName, 2,
            initiatingUser: TrustedWorker);
        var otherContext = CombinedContext.Create(new ParameterCollection(), BookingSdkDispatcher.MessageName, 2,
            initiatingUser: UntrustedWorker);

        Reject(() => fixture.Service.Transaction(() =>
            fail.VerifyForMutation(sdk, actorContext, fixture.Store, request.OperationId, request.CandidateId)),
            "BOOKING_PROVIDER_PROVENANCE_UNAVAILABLE");

        fixture.Service.Transaction(() =>
            ready.VerifyForMutation(sdk, actorContext, fixture.Store, request.OperationId, request.CandidateId));
        Check(policy.Authorizations.Count == 0, "persisted actor mutation needs no worker authorization");

        fixture.Service.Transaction(() =>
            ready.VerifyForMutation(sdk, workerContext, fixture.Store, request.OperationId, request.CandidateId));
        Check(policy.Authorizations.Count >= 1 && policy.Authorizations.All(a =>
                a.Actor == Actor && a.Operation == request.OperationId && a.Candidate == request.CandidateId),
            "trusted worker is authorized for the exact persisted actor, operation and candidate");

        Reject(() => fixture.Service.Transaction(() =>
            ready.VerifyForMutation(sdk, otherContext, fixture.Store, request.OperationId, request.CandidateId)),
            "SYNTHETIC_CONTEXT_INVALID");
        Reject(() => fixture.Service.Transaction(() =>
            ready.VerifyForMutation(sdk, workerContext, fixture.Store, Guid.NewGuid(), request.CandidateId)),
            "BOOKING_BINDING_INVALID");
        Reject(() => fixture.Service.Transaction(() =>
            ready.VerifyForMutation(sdk, workerContext, fixture.Store, request.OperationId, Guid.NewGuid())),
            "BOOKING_BINDING_INVALID");

        BookingWorkerBinding Binding(Guid? org = null, Guid? worker = null, Guid? writer = null,
            Guid? actor = null, Guid? scope = null) => new(org ?? Organization, writer ?? BookingWriter,
                worker ?? TrustedWorker, actor ?? Actor, scope ?? BookingScope);
        var shared = new SharedSchedulingBoundary(Organization, BookingWriter, pathsEnrolled: true,
            backfillComplete: true, keysActive: true, isolationVerified: true, providerDisabled: true);
        void Verify(BookingWorkerBinding binding, IPluginExecutionContext context) =>
            fixture.Service.Transaction(() => new DataverseBookingReservationComposition(settings, shared,
                new BookingMutationProvenance(binding, referencePolicy, policy, workSettings))
                .VerifyForMutation(sdk, context, fixture.Store, request.OperationId, request.CandidateId));
        Reject(() => new SharedSchedulingBoundary(Organization, BookingWriter)
            .RequireSharedBoundary(workerContext), "SHARED_SCHEDULING_BOUNDARY_UNAVAILABLE");
        Reject(() => new SharedSchedulingBoundary(Organization, BookingWriter, pathsEnrolled: true,
            backfillComplete: true, keysActive: true).RequireSharedBoundary(workerContext),
            "SHARED_SCHEDULING_BOUNDARY_UNAVAILABLE");
        Reject(() => shared.RequireReady(workerContext), "MANUAL_RESERVATION_TRANSACTION_REQUIRED");
        Reject(() => shared.RequireSharedBoundary(CombinedContext.Create(new ParameterCollection(),
            BookingSdkDispatcher.MessageName, transaction: false)), "SHARED_SCHEDULING_BOUNDARY_UNAVAILABLE");
        Reject(() => Verify(Binding(), otherContext), "BOOKING_WORKER_DENIED");
        Verify(Binding(), workerContext);
        Check(fixture.Service.Count("os_sr_bkw") == 1, "configured worker verifies existing work");
        Reject(() => Binding(worker: Guid.Empty), "BOOKING_WORKER_BINDING_INVALID");
        Reject(() => Binding(worker: Actor), "BOOKING_WORKER_BINDING_INVALID");
        Reject(() => Binding(worker: BookingWriter), "BOOKING_WORKER_BINDING_INVALID");
        Reject(() => Binding(scope: Guid.Empty), "BOOKING_WORKER_BINDING_INVALID");
        actorContext.InputParameters["WorkerId"] = TrustedWorker;
        Reject(() => Verify(Binding(), actorContext), "BOOKING_WORKER_DENIED");
        Reject(() => Verify(Binding(org: Guid.NewGuid()), workerContext), "BOOKING_WORKER_DENIED");
        Reject(() => Verify(Binding(writer: Guid.NewGuid()), workerContext), "BOOKING_WORKER_DENIED");
        Reject(() => Verify(Binding(worker: UntrustedWorker), workerContext), "BOOKING_WORKER_DENIED");
        Reject(() => Verify(Binding(actor: Guid.NewGuid()), workerContext), "BOOKING_WORKER_DENIED");
        Reject(() => Verify(Binding(scope: Guid.NewGuid()), workerContext), "BOOKING_WORKER_DENIED");

        resolver.Fail = true;
        Reject(() => fixture.Service.Transaction(() =>
            ready.VerifyForMutation(sdk, workerContext, fixture.Store, request.OperationId, request.CandidateId)),
            "BOOKING_WORK_BINDING_CONFLICT");
        resolver.Fail = false;

        resolver.Drift = true;
        Reject(() => Verify(Binding(), workerContext), "BOOKING_WORK_BINDING_CONFLICT");
        Reject(() => fixture.Service.Transaction(() =>
            ready.VerifyForMutation(sdk, workerContext, fixture.Store, request.OperationId, request.CandidateId)),
            "BOOKING_WORK_BINDING_CONFLICT");
        resolver.Drift = false;

        var row = fixture.Service.GetByValue("os_sr_bkw", "os_sr_bkw_corid", request.OperationId.ToString("D"));
        fixture.Service.Update(new Entity("os_sr_bkw", row.Id) { RowVersion = row.RowVersion,
            ["os_sr_bkw_inrv"] = "tampered" });
        Reject(() => fixture.Service.Transaction(() =>
            ready.VerifyForMutation(sdk, workerContext, fixture.Store, request.OperationId, request.CandidateId)),
            "BOOKING_WORK_BINDING_CONFLICT");
        Console.WriteLine($"PASS: {assertions} mutation provenance assertions");
    }
}
