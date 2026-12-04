using System.Reflection;
using BsoRs.BookingRuntime;
using Microsoft.Crm.Sdk.Messages;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Query;
using os_sr_cact;
using os_sr_cact.BookingRuntime;

internal static partial class Program
{
    private static void ReceiptRecoveryTests()
    {
        var now = new DateTime(2030, 1, 1, 0, 0, 0, DateTimeKind.Utc);
        var organization = Guid.NewGuid();
        var handle = new string('A', 43);
        foreach (var action in new[] { "CreateCandidate", "RecordCall",
            ActionRequest.ManualScheduleAction, "RecordPass" })
        {
            var input = new Dictionary<string, object?>
            {
                ["ActionType"] = action, ["CorrelationId"] = Guid.NewGuid()
            };
            if (action == "CreateCandidate")
            {
                input["CandidateName"] = "Synthetic";
                input["CandidateEmail"] = "synthetic@example.invalid";
            }
            else
            {
                input["CandidateId"] = Candidate;
                input["ExpectedStatus"] = action == "RecordCall" ? ActionRequest.NeedCall :
                    action == "RecordPass" ? ActionRequest.Scheduled : ActionRequest.Waiting;
            }
            if (action == "RecordCall")
            {
                input["CallOutcome"] = ActionRequest.NeedCall;
                input["ContactedAt"] = now;
            }
            if (action == ActionRequest.ManualScheduleAction)
            {
                input["InterviewerId"] = Ta;
                input["LocationId"] = Room;
                input["StartAt"] = now.AddHours(1);
                input["EndAt"] = now.AddHours(2);
            }
            var request = new ActionRequest(Actor, input, now);
            var store = new RecoveryReadStore(request);
            var source = new RecoverySource(handle, new TrustedRecoverySnapshot(organization, Actor, null, request));
            var policy = new RecoveryPolicy();
            var fixture = new Fixture();
            IReceiptRecoveryTransaction NewTransaction() => new RecoveryTransaction(fixture.Service,
                RecoveryContext.Create(organization, Actor), source, policy, store);
            var api = new ReceiptRecoveryApi(NewTransaction());
            Check(api.Read(handle).Status == ReceiptRecoveryStatus.Recovered &&
                api.Read(handle).CandidateId == Candidate && store.Writes == 0,
                action + " recovers minimal authorized receipt without mutation");
            Check(new ReceiptRecoveryApi(NewTransaction()).Read(handle).Status == ReceiptRecoveryStatus.Recovered,
                action + " recovers with fresh context after restart");
            Check(api.Read(new string('B', 43)).Status == ReceiptRecoveryStatus.Unresolved,
                action + " unknown handle unresolved");
            source.Snapshot = null;
            Check(api.Read(handle).Status == ReceiptRecoveryStatus.Unresolved,
                action + " missing durable original unresolved");
            source.Snapshot = new TrustedRecoverySnapshot(organization, Actor, null, request);
            policy.Deny = true;
            var reads = store.Reads;
            Check(api.Read(handle).Status == ReceiptRecoveryStatus.Unresolved && store.Reads == reads,
                action + " revoked authorization cannot read receipts");
            policy.Deny = false;
            store.Receipt!.Fingerprint = "different";
            Check(api.Read(handle).Status == ReceiptRecoveryStatus.Unresolved,
                action + " changed fingerprint unresolved");
            store.Receipt = RecoveryReadStore.ReceiptFor(request);
            store.Receipt.Action = "DifferentAction";
            Check(api.Read(handle).Status == ReceiptRecoveryStatus.Unresolved,
                action + " changed action unresolved");
            store.Receipt = RecoveryReadStore.ReceiptFor(request);
            store.Receipt.Version = "2";
            Check(api.Read(handle).Status == ReceiptRecoveryStatus.Unresolved,
                action + " unsupported receipt version unresolved");
            if (request.CandidateId.HasValue)
            {
                store.Receipt = RecoveryReadStore.ReceiptFor(request);
                store.Receipt.Result.CandidateId = Guid.NewGuid();
                Check(api.Read(handle).Status == ReceiptRecoveryStatus.Unresolved,
                    action + " wrong receipt candidate unresolved");
            }
            store.Receipt = RecoveryReadStore.ReceiptFor(request);
            store.Fault = true;
            try { NewTransaction().Read(handle); Check(false, "transaction fault must escape"); }
            catch (OperationError e) { Check(e.Message == "SYNTHETIC_STORAGE_FAILURE",
                action + " transaction propagates storage fault"); }
            Check(api.Read(handle).Status == ReceiptRecoveryStatus.Unresolved,
                action + " storage failure sanitized outside transaction");
            store.Fault = false;
            store.Receipt = null;
            Check(api.Read(handle).Status == ReceiptRecoveryStatus.Unresolved,
                action + " missing receipt is not evidence of nonexecution");
            if (action == ActionRequest.ManualScheduleAction)
            {
                try { _ = new ActionRequest(Actor, input, now.AddDays(1)); Check(false, "past schedule"); }
                catch (OperationError e) { Check(e.Message == "INVALID_SCHEDULE_TIME", "past schedule rejected"); }
                store.Receipt = RecoveryReadStore.ReceiptFor(request);
                Check(new ReceiptRecoveryApi(NewTransaction()).Read(handle).Status == ReceiptRecoveryStatus.Recovered,
                    "trusted already validated manual request is not backdated or revalidated");
            }
        }

        var scopedInput = new Dictionary<string, object?> { ["ActionType"] = "RecordPass",
            ["CorrelationId"] = Guid.NewGuid(), ["CandidateId"] = Candidate,
            ["ExpectedStatus"] = ActionRequest.Scheduled, ["SyntheticScopeId"] = BookingScope };
        var scoped = new ActionRequest(Actor, scopedInput, now);
        var scopedStore = new RecoveryReadStore(scoped);
        var scopedSource = new RecoverySource(handle,
            new TrustedRecoverySnapshot(organization, Actor, BookingScope, scoped));
        var scopedPolicy = new RecoveryPolicy();
        var service = new Fixture().Service;
        ReceiptRecoveryResult Read(Guid org, Guid actor) => new ReceiptRecoveryApi(
            new RecoveryTransaction(service, RecoveryContext.Create(org, actor), scopedSource,
                scopedPolicy, scopedStore)).Read(handle);
        Check(Read(organization, Actor).Status == ReceiptRecoveryStatus.Recovered, "matching scope recovered");
        var malformed = new ReceiptRecoveryApi(new RecoveryTransaction(service,
            RecoveryContext.Create(organization, Actor), scopedSource, scopedPolicy, scopedStore));
        Check(malformed.Read("invalid!").Status == ReceiptRecoveryStatus.Unresolved,
            "malformed handle denied");
        Check(Read(Guid.NewGuid(), Actor).Status == ReceiptRecoveryStatus.Unresolved &&
            Read(organization, Guid.NewGuid()).Status == ReceiptRecoveryStatus.Unresolved,
            "wrong authenticated organization and actor denied");
        scopedSource.Snapshot = new TrustedRecoverySnapshot(organization, Actor, Guid.NewGuid(), scoped);
        Check(Read(organization, Actor).Status == ReceiptRecoveryStatus.Unresolved, "scope substitution denied");
        scopedSource.Snapshot = new TrustedRecoverySnapshot(organization, Actor, BookingScope, scoped);
        scopedStore.DenyCandidate = true;
        Check(Read(organization, Actor).Status == ReceiptRecoveryStatus.Unresolved,
            "candidate access failure sanitized");
        var sdk = RecoverySdk.Create(scoped);
        var actualStore = new CallerRecoveryOperationStoreFactory(new RecoveryTrace());
        try { actualStore.Create(sdk, RecoveryContext.Create(organization, Actor), scopedSource.Snapshot!);
            Check(false, "scoped store must be disabled"); }
        catch (OperationError) { Check(true, "scoped actual store fails closed"); }
        var inputUnscoped = new Dictionary<string, object?> { ["ActionType"] = "RecordPass",
            ["CorrelationId"] = Guid.NewGuid(), ["CandidateId"] = Candidate,
            ["ExpectedStatus"] = ActionRequest.Scheduled };
        var unscoped = new ActionRequest(Actor, inputUnscoped, now);
        sdk = RecoverySdk.Create(unscoped);
        var host = new CandidateReceiptRecoveryDispatcher(sdk, RecoveryContext.Create(organization, Actor),
            new RecoverySource(handle, new TrustedRecoverySnapshot(organization, Actor, null, unscoped)),
            new RecoveryPolicy(), actualStore);
        Check(host.Read(handle).Status == ReceiptRecoveryStatus.Recovered,
            "actual DataverseStore reads receipt and checks caller access at synthetic SDK boundary");
    }

    private sealed class RecoverySource : ITrustedRecoverySnapshotSource
    {
        private readonly string handle;
        internal TrustedRecoverySnapshot? Snapshot;
        internal RecoverySource(string handle, TrustedRecoverySnapshot snapshot) =>
            (this.handle, Snapshot) = (handle, snapshot);
        public TrustedRecoverySnapshot? Load(IOrganizationService service, IPluginExecutionContext context, string value) =>
            value == handle ? Snapshot : null;
    }

    private sealed class RecoveryPolicy : IRecoveryAuthorization
    {
        internal bool Deny;
        public void RequireCurrentAccess(IOrganizationService service, IPluginExecutionContext context,
            TrustedRecoverySnapshot snapshot)
        {
            if (Deny) throw new OperationError("SYNTHETIC_DENIED");
        }
    }

    private sealed class RecoveryTransaction : IReceiptRecoveryTransaction, IRecoveryOperationStoreFactory
    {
        private readonly IOrganizationService service;
        private readonly IPluginExecutionContext context;
        private readonly ITrustedRecoverySnapshotSource source;
        private readonly IRecoveryAuthorization policy;
        private readonly IOperationStore store;
        internal RecoveryTransaction(IOrganizationService service, IPluginExecutionContext context,
            ITrustedRecoverySnapshotSource source, IRecoveryAuthorization policy, IOperationStore store) =>
            (this.service, this.context, this.source, this.policy, this.store) =
            (service, context, source, policy, store);
        public ReceiptRecoveryResult Read(string handle) =>
            new CandidateReceiptRecoveryDispatcher(service, context, source, policy, this).Read(handle);
        public IOperationStore Create(IOrganizationService service, IPluginExecutionContext context,
            TrustedRecoverySnapshot snapshot) => store;
    }

    private class RecoveryContext : DispatchProxy
    {
        private Guid organization;
        private Guid actor;
        internal static IPluginExecutionContext Create(Guid org, Guid actor)
        {
            var result = Create<IPluginExecutionContext, RecoveryContext>();
            var proxy = (RecoveryContext)(object)result;
            proxy.organization = org;
            proxy.actor = actor;
            return result;
        }
        protected override object? Invoke(MethodInfo? method, object?[]? args) => method?.Name switch
        {
            "get_OrganizationId" => organization, "get_InitiatingUserId" => actor, "get_UserId" => actor,
            "get_Stage" => 30, "get_Mode" => 0, "get_Depth" => 1, "get_IsInTransaction" => true,
            _ => throw new NotSupportedException(method?.Name)
        };
    }

    private sealed class RecoveryTrace : ITracingService
    {
        public void Trace(string format, params object[] args) { }
    }

    private class RecoverySdk : DispatchProxy
    {
        private ActionRequest request = null!;
        internal static IOrganizationService Create(ActionRequest request)
        {
            var service = Create<IOrganizationService, RecoverySdk>();
            ((RecoverySdk)(object)service).request = request;
            return service;
        }
        protected override object? Invoke(MethodInfo? method, object?[]? args)
        {
            if (method?.Name == "RetrieveMultiple" && args![0] is QueryExpression query &&
                query.EntityName == "os_sr_oprc")
            {
                var row = new Entity("os_sr_oprc");
                row["os_sr_oprc_cand"] = new EntityReference("os_sr_cand", Candidate);
                row["os_sr_oprc_cact"] = request.Action;
                row["os_sr_oprc_hash"] = request.Fingerprint;
                row["os_sr_oprc_ver"] = "1";
                row["os_sr_oprc_newstat"] = ActionRequest.Passed;
                return new EntityCollection(new List<Entity> { row });
            }
            if (method?.Name == "Execute" && args![0] is RetrievePrincipalAccessRequest)
            {
                var result = new RetrievePrincipalAccessResponse();
                result.Results["AccessRights"] = AccessRights.ReadAccess;
                return result;
            }
            if (method?.Name == "Retrieve" && (string)args![0]! == "os_sr_cand" &&
                (Guid)args[1]! == Candidate)
            {
                var candidate = new Entity("os_sr_cand", Candidate);
                candidate["os_sr_cand_stat"] = new OptionSetValue(ActionRequest.Passed);
                return candidate;
            }
            throw new NotSupportedException(method?.Name);
        }
    }

    private sealed class RecoveryReadStore : IOperationStore
    {
        internal Receipt? Receipt;
        internal int Reads;
        internal int Writes;
        internal bool Fault, DenyCandidate;
        internal RecoveryReadStore(ActionRequest request) => Receipt = ReceiptFor(request);
        internal static Receipt ReceiptFor(ActionRequest request) => new()
        {
            Action = request.Action, Fingerprint = request.Fingerprint, Version = "1",
            Result = new ActionResult { CandidateId = Candidate }
        };
        public void RequireTransaction() { }
        public Receipt? FindReceipt(Guid correlation)
        {
            Reads++;
            if (Fault) throw new OperationError("SYNTHETIC_STORAGE_FAILURE");
            return Receipt;
        }
        public CandidateState GetCandidate(Guid id)
        {
            if (DenyCandidate) throw new OperationError("SYNTHETIC_DENIED");
            return new CandidateState { Id = id };
        }
        public Guid CreateCandidate(ActionRequest r) { Writes++; throw new NotSupportedException(); }
        public string GetCreatedCandidateNumber(ActionRequest r, Guid id) => throw new NotSupportedException();
        public void UpdateCandidate(ActionRequest r, CandidateState c, int s) { Writes++; throw new NotSupportedException(); }
        public Guid CreateCall(ActionRequest r, Guid id) { Writes++; throw new NotSupportedException(); }
        public Guid CreateHistory(ActionRequest r, Guid id, int p, int c) { Writes++; throw new NotSupportedException(); }
        public InterviewScheduleState? GetCurrentRound1Schedule(Guid id) => throw new NotSupportedException();
        public InterviewScheduleState? GetProposedRound1Schedule(Guid id) => throw new NotSupportedException();
        public InterviewScheduleState CreateRound1Schedule(ActionRequest r, Guid id, int s) => throw new NotSupportedException();
        public InterviewScheduleState UpdateRound1Schedule(ActionRequest r, InterviewScheduleState s, int v) => throw new NotSupportedException();
        public void RecordRound1Result(ActionRequest r, InterviewScheduleState s, int v) => throw new NotSupportedException();
        public void CreateReceipt(ActionRequest r, ActionResult result) { Writes++; throw new NotSupportedException(); }
    }
}
