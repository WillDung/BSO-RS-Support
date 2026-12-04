using Microsoft.Xrm.Sdk;
using os_sr_cact;

internal static class WorkerActorMain
{
    private static void Main() => Program.WorkerActorTests();
}

internal static partial class Program
{
    public static void WorkerActorTests()
    {
        var fixture = new Fixture();
        var request = Request(Guid.NewGuid());
        fixture.Store.BeginOrRead(request);
        var claim = ProviderClaim(fixture, request);
        var deniedPolicy = new WorkerPolicy(false);
        var approvedPolicy = new WorkerPolicy(true);
        var missing = WorkerStore(fixture, null);
        var denied = WorkerStore(fixture, deniedPolicy);
        var approved = WorkerStore(fixture, approvedPolicy);
        Reject(() => missing.TryBeginProviderAttempt(claim), "PROVIDER_ATTEMPT_BINDING_INVALID");
        Reject(() => denied.TryBeginProviderAttempt(claim), "TEST_WORKER_DENIED");
        claim.ActorId = Guid.NewGuid();
        Reject(() => approved.TryBeginProviderAttempt(claim), "PROVIDER_ATTEMPT_BINDING_INVALID");
        Check(approvedPolicy.Calls == 0, "forged actor rejected before worker policy");
        claim.ActorId = Actor;
        Check(approved.TryBeginProviderAttempt(claim), "trusted worker may claim bound intent");

        var outcome = Outcome(fixture, request);
        Reject(() => missing.RecordBoundExternalEvent(outcome), "UNTRUSTED_BOOKING_OUTCOME");
        Reject(() => denied.RecordBoundExternalEvent(outcome), "TEST_WORKER_DENIED");
        var calls = approvedPolicy.Calls;
        outcome.ActorId = Guid.NewGuid();
        Reject(() => approved.RecordBoundExternalEvent(outcome), "UNTRUSTED_BOOKING_OUTCOME");
        Check(approvedPolicy.Calls == calls, "forged outcome rejected before worker policy");
        outcome.ActorId = Actor;
        approved.RecordBoundExternalEvent(outcome);
        var confirmed = Outcome(fixture, request);
        var outcomeId = Guid.NewGuid();
        Reject(() => missing.TryCommitConfirmedOutcome(outcomeId, confirmed), "UNTRUSTED_BOOKING_OUTCOME");
        Reject(() => denied.TryCommitConfirmedOutcome(outcomeId, confirmed), "TEST_WORKER_DENIED");
        Check(approved.TryCommitConfirmedOutcome(outcomeId, confirmed).CandidateTransitionCommitted,
            "trusted worker commits bound confirmed outcome");
        Reject(() => missing.TryCommitConfirmedOutcome(outcomeId, confirmed), "UNTRUSTED_BOOKING_OUTCOME");

        var nonconfirmedFixture = new Fixture();
        var nonconfirmedRequest = Request(Guid.NewGuid());
        nonconfirmedFixture.Store.BeginOrRead(nonconfirmedRequest);
        var nonconfirmed = NonConfirmedOutcome(nonconfirmedFixture, Guid.NewGuid(), nonconfirmedRequest,
            BookingPersistenceState.Indeterminate, "SYNTHETIC_TIMEOUT");
        Reject(() => WorkerStore(nonconfirmedFixture, null).RecordNonConfirmedOutcome(nonconfirmed),
            "UNTRUSTED_BOOKING_OUTCOME");
        Reject(() => WorkerStore(nonconfirmedFixture, deniedPolicy).RecordNonConfirmedOutcome(nonconfirmed),
            "TEST_WORKER_DENIED");
        WorkerStore(nonconfirmedFixture, approvedPolicy).RecordNonConfirmedOutcome(nonconfirmed);
        Check(nonconfirmedFixture.Service.Count("os_sr_oprc") == 2,
            "trusted worker records bound indeterminate outcome");
        Console.WriteLine($"PASS: {assertions} worker actor policy assertions");
    }

    private static BookingPersistenceStore WorkerStore(Fixture fixture, IBookingWorkerActorPolicy? policy)
    {
        var context = PluginContextProxy.Create(Guid.Parse("40000000-0000-0000-0000-000000000001"), Actor);
        var settings = new BookingPersistenceSettings
        {
            Enabled = true, SchemaApproved = true, ApiIdentityBound = true, AuthorizedIntegrationWriterId = Actor,
            AllowLegacyUnfencedOutcomes = true,
            OnlineModeValue = 1, OfflineModeValue = 2,
            StateValues = Enum.GetValues<BookingPersistenceState>().ToDictionary(state => state, state => (int)state + 10)
        };
        return new BookingPersistenceStore(fixture.Service, context,
            new FakeCoreStore(fixture.Service, context), settings, fixture.Resolver, policy);
    }

    private sealed class WorkerPolicy : IBookingWorkerActorPolicy
    {
        private readonly bool allowed;
        public int Calls;
        public WorkerPolicy(bool allowed) => this.allowed = allowed;
        public void RequireWorkerActor(IPluginExecutionContext context, Guid actorId, Guid operationId, Guid candidateId)
        {
            Calls++;
            if (!allowed) throw new OperationError("TEST_WORKER_DENIED");
            Check(actorId == Actor && candidateId == Candidate && operationId != Guid.Empty,
                "policy receives persisted bound actor, candidate and operation");
        }
    }
}
