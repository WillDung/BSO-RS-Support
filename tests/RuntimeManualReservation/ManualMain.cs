using System.Reflection;
using Microsoft.Crm.Sdk.Messages;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Query;
using os_sr_cact;
using os_sr_cact.BookingRuntime;

internal static class ManualMain
{
    private static readonly Guid Actor = Guid.Parse("10000000-0000-0000-0000-000000000001");
    private static readonly Guid Ta = Guid.Parse("20000000-0000-0000-0000-000000000001");
    private static readonly Guid Room = Guid.Parse("30000000-0000-0000-0000-000000000001");
    private static readonly DateTime Start = new(2030, 1, 4, 9, 7, 0, DateTimeKind.Utc);
    private static int assertions;

    private static void Main()
    {
        var db = NewDatabase();
        var first = Request(ActionRequest.ManualScheduleAction, Guid.NewGuid(), Start, Start.AddMinutes(23));
        var overlap = Request(ActionRequest.ManualScheduleAction, Guid.NewGuid(), Start.AddMinutes(22), Start.AddMinutes(40));
        var adjacent = Request(ActionRequest.ManualScheduleAction, Guid.NewGuid(), Start.AddMinutes(23), Start.AddMinutes(40));
        Seed(db, first); Seed(db, overlap); Seed(db, adjacent);
        var context = Context(true);
        var policy = new Policy();
        var boundary = new DataverseManualReservationBoundary(Settings(), policy);
        using (var tx = Begin(db))
        {
            var service = new ReadAccessService(tx);
            Apply(boundary, service, context, first, false);
            Commit(tx);
        }
        Check(Count(db) == 3, "off-grid manual schedule acquires three shared claims");
        using (var tx = Begin(db))
        {
            Apply(boundary, new ReadAccessService(tx), context, first, true);
            var missing = Request(ActionRequest.ManualScheduleAction, first.CandidateId!.Value,
                Start, Start.AddMinutes(23));
            Reject(() => Apply(boundary, new ReadAccessService(tx), context, missing, true),
                "RESERVATION_NOT_FOUND");
            var changed = Request(ActionRequest.ManualScheduleAction, first.CandidateId.Value,
                Start.AddMinutes(1), Start.AddMinutes(23));
            Reject(() => Apply(boundary, new ReadAccessService(tx), context, changed, true),
                "MANUAL_RESERVATION_SCHEDULE_BINDING_INVALID");
            Commit(tx);
        }
        Check(Count(db) == 3, "replay verifies existing claims without creating new ones");
        using (var tx = Begin(db))
        {
            Reject(() => Apply(boundary, new ReadAccessService(tx), context, overlap, false), "RESERVATION_CONFLICT");
        }
        Check(Count(db) == 3, "overlap fails closed without committing partial claims");
        using (var tx = Begin(db))
        {
            Apply(boundary, new ReadAccessService(tx), context, adjacent, false);
            Commit(tx);
        }
        Check(Count(db) == 6, "half-open adjacent intervals do not conflict");
        using (var tx = Begin(db))
        {
            var service = new ReadAccessService(tx);
            Reject(() => boundary.BeforeExecution(service, context,
                Request("CancelRound1", first.CandidateId!.Value, Start, Start.AddMinutes(23))),
                "MANUAL_RESERVATION_RELEASE_PROOF_UNAVAILABLE");
            Reject(() => boundary.BeforeExecution(service, context,
                Request("RequestReschedule", first.CandidateId!.Value, Start, Start.AddMinutes(23))),
                "MANUAL_RESERVATION_RELEASE_PROOF_UNAVAILABLE");
            Reject(() => boundary.BeforeExecution(service, context,
                Request("MarkRound1Scheduled", first.CandidateId!.Value, Start, Start.AddMinutes(23))),
                "SHARED_SCHEDULING_BOUNDARY_UNAVAILABLE");
            Reject(() => boundary.BeforeExecution(service, Context(false), first),
                "MANUAL_RESERVATION_TRANSACTION_REQUIRED");
            policy.Ready = false;
            Reject(() => boundary.BeforeExecution(service, context, first), "TEST_POLICY_NOT_READY");
        }
        Check(Count(db) == 6, "unsafe release and unready policy retain claims");
        Check(policy.Calls >= 6, "trusted policy checked at the scheduling boundary");
        Console.WriteLine($"PASS: {assertions} manual reservation integration assertions");
    }

    private static void Apply(DataverseManualReservationBoundary boundary, IOrganizationService service,
        IPluginExecutionContext context, ActionRequest request, bool replay)
    {
        boundary.BeforeExecution(service, context, request);
        var store = new DataverseStore(service, context, new TraceSink(), request.Action, _ => { },
            new UnavailableRound1AvailabilityProvider());
        boundary.AfterExecution(service, context, request,
            new ActionResult { CandidateId = request.CandidateId!.Value, Replay = replay }, store);
    }

    private static ActionRequest Request(string action, Guid candidate, DateTime start, DateTime end)
    {
        var values = new Dictionary<string, object?>
        {
            ["ActionType"] = action, ["CorrelationId"] = Guid.NewGuid(), ["CandidateId"] = candidate,
            ["ExpectedStatus"] = action == "CancelRound1" || action == "RequestReschedule"
                ? ActionRequest.Scheduled : ActionRequest.Waiting
        };
        if (action != "CancelRound1")
        {
            values["InterviewerId"] = Ta; values["LocationId"] = Room;
            values["StartAt"] = start; values["EndAt"] = end;
        }
        if (action == "CancelRound1" || action == "RequestReschedule") values["Reason"] = "synthetic";
        return new ActionRequest(Actor, values, Start.AddDays(-1));
    }

    private static ReservationStoreSettings Settings() => new()
    {
        Enabled = true, SchemaApproved = true, LockSchemaApproved = true, AuthorizedWriterId = Actor,
        OnlineModeValue = 11, OfflineModeValue = 12, Round1OptionValue = ActionRequest.Round1,
        ProposedScheduleStatusValue = ActionRequest.ScheduleProposed, ActiveScheduleStatusValue = ActionRequest.ScheduleActive,
        CancelledScheduleStatusValue = ActionRequest.ScheduleCancelled, WithdrawnScheduleStatusValue = ActionRequest.ScheduleSuperseded,
        RequestedStateValue = 21, ProviderAttemptStartedStateValue = 22, ExternalCreatedStateValue = 23,
        ConfirmedStateValue = 24, FailedStateValue = 25, IndeterminateStateValue = 26,
        ReconciliationRequiredStateValue = 27, MaximumIntervalMinutes = 120
    };

    private static void Seed(object db, ActionRequest request)
    {
        var row = new Entity("os_sr_intv", Guid.NewGuid()) { RowVersion = "1" };
        row["os_sr_intv_cand"] = new EntityReference("os_sr_cand", request.CandidateId!.Value);
        row["os_sr_intv_rnd"] = new OptionSetValue(ActionRequest.Round1);
        row["os_sr_intv_stat"] = new OptionSetValue(ActionRequest.ScheduleActive);
        row["os_sr_intv_ta"] = new EntityReference("os_sr_ta", Ta);
        row["os_sr_intv_loc"] = new EntityReference("os_sr_loc", Room);
        row["os_sr_intv_strt"] = (DateTime)request.Values["StartAt"]!;
        row["os_sr_intv_end"] = (DateTime)request.Values["EndAt"]!;
        row["ownerid"] = new EntityReference("systemuser", Actor);
        Invoke(db, "SeedSchedule", row);
    }

    private static object NewDatabase() => Activator.CreateInstance(
        typeof(Program).GetNestedType("FakeDataverse", BindingFlags.NonPublic)!, true)!;
    private static Transaction Begin(object db) =>
        new((IOrganizationService)Invoke(db, "Begin", (object?)null)!);
    private static void Commit(Transaction tx) => Invoke(tx.Inner, "Commit");
    private static int Count(object db) => (int)db.GetType().GetProperty("ReservationCount")!.GetValue(db)!;
    private static object? Invoke(object target, string name, params object?[] args) =>
        target.GetType().GetMethod(name)!.Invoke(target, args);

    private static IPluginExecutionContext Context(bool transaction)
    {
        var result = DispatchProxy.Create<IPluginExecutionContext, ContextProxy>();
        ((ContextProxy)(object)result).Transaction = transaction;
        return result;
    }
    public class ContextProxy : DispatchProxy
    {
        public bool Transaction { get; set; }
        protected override object? Invoke(MethodInfo? method, object?[]? args) => method?.Name switch
        {
            "get_IsInTransaction" => Transaction, "get_UserId" => Actor, "get_InitiatingUserId" => Actor,
            "get_Stage" => 30, "get_Mode" => 0, "get_Depth" => 1,
            _ => method?.ReturnType.IsValueType == true ? Activator.CreateInstance(method.ReturnType) : null
        };
    }
    private sealed class Policy : IManualReservationServerPolicy
    {
        public bool Ready = true;
        public int Calls;
        public void RequireReady(IPluginExecutionContext context)
        {
            Calls++;
            if (!Ready) throw new OperationError("TEST_POLICY_NOT_READY");
        }
    }
    private sealed class TraceSink : ITracingService
    {
        public void Trace(string format, params object[] args) { }
    }
    private class ReadAccessService : IOrganizationService
    {
        private readonly IOrganizationService inner;
        public ReadAccessService(IOrganizationService inner) => this.inner = inner;
        public Guid Create(Entity entity) => inner.Create(entity);
        public void Update(Entity entity) => inner.Update(entity);
        public void Delete(string name, Guid id) => inner.Delete(name, id);
        public Entity Retrieve(string name, Guid id, ColumnSet columns) => inner.Retrieve(name, id, columns);
        public EntityCollection RetrieveMultiple(QueryBase query) => inner.RetrieveMultiple(query);
        public OrganizationResponse Execute(OrganizationRequest request)
        {
            if (request is not RetrievePrincipalAccessRequest) return inner.Execute(request);
            var response = new RetrievePrincipalAccessResponse();
            response.Results["AccessRights"] = AccessRights.ReadAccess;
            return response;
        }
        public void Associate(string name, Guid id, Relationship relationship, EntityReferenceCollection entities) =>
            inner.Associate(name, id, relationship, entities);
        public void Disassociate(string name, Guid id, Relationship relationship, EntityReferenceCollection entities) =>
            inner.Disassociate(name, id, relationship, entities);
    }
    private sealed class Transaction : ReadAccessService, IDisposable
    {
        public IOrganizationService Inner { get; }
        public Transaction(IOrganizationService inner) : base(inner) => Inner = inner;
        public void Dispose() => ((IDisposable)Inner).Dispose();
    }
    private static void Reject(Action action, string code)
    {
        try { action(); }
        catch (OperationError error) when (error.Message == code) { assertions++; return; }
        throw new Exception("Expected " + code);
    }
    private static void Check(bool value, string message)
    {
        if (!value) throw new Exception(message);
        assertions++;
    }
}
