using BsoRs.BookingRuntime;
using os_sr_avqg;
using os_sr_avqg.BookingRuntime;

static class Program
{
    static int checks;
    static void Check(bool value, string label)
    {
        checks++;
        if (!value) throw new Exception(label);
    }

    static void Main()
    {
        var f = new Fixture();
        Check(f.ProductionWorker().Run(f.WorkerId, f.Item.OperationId) == WorkerResult.ReconciliationRequired,
            "public composition remains disabled");
        Check(f.Transport.Calls == 0 && f.Store.Commits == 0, "disabled bridge cannot access graph");

        f = new Fixture();
        f.Source.Deny = true;
        Check(f.Worker.Run(f.WorkerId, f.Item.OperationId) == WorkerResult.ReconciliationRequired,
            "unavailable trusted binding fails closed");
        Check(f.Transport.Creates == 0 && f.Store.Commits == 0, "denial makes no provider write");
        Check(f.Worker.Run(f.WorkerId, f.Item.OperationId) == WorkerResult.NotEligible,
            "reserved work is never redispatched");

        f = new Fixture();
        f.Source.WrongActor = true;
        Check(f.Worker.Run(f.WorkerId, f.Item.OperationId) == WorkerResult.ReconciliationRequired,
            "different actor fails binding");
        Check(f.Transport.Calls == 0, "mismatched actor cannot reach graph");

        f = new Fixture();
        f.Transport.UnknownCreate = true;
        Check(f.Worker.Run(f.WorkerId, f.Item.OperationId) == WorkerResult.ReconciliationRequired,
            "unknown provider create requires reconciliation");
        Check(f.Transport.Creates == 1 && f.Transport.Patches == 0 && f.Source.Checkpoints == 0,
            "unknown create never continues to a checkpoint or patch");
        Check(f.Worker.Run(f.WorkerId, f.Item.OperationId) == WorkerResult.NotEligible &&
            f.Transport.Creates == 1, "unknown create is not retried");

        f = new Fixture();
        f.Source.AllowCheckpoint = false;
        Check(f.Worker.Run(f.WorkerId, f.Item.OperationId) == WorkerResult.ReconciliationRequired,
            "missing checkpoint and verifier cannot complete");
        Check(f.Transport.Creates == 1 && f.Source.Checkpoints == 1 && f.Transport.Patches == 0,
            "unverified checkpoint stops attendee mutation");
        Check(f.Store.Commits == 0, "coordinator cannot commit candidate state");

        f = new Fixture();
        f.Source.AllowCheckpoint = true;
        Check(f.Worker.Run(f.WorkerId, f.Item.OperationId) == WorkerResult.ReconciliationRequired,
            "prepared Graph path cannot finalize without outcome bridge");
        Check(f.Transport.Creates == 1 && f.Source.Checkpoints == 1 &&
            f.Transport.Patches == 1 && f.Store.Commits == 0,
            "prepared path performs one create and conditional patch but no candidate commit");

        f = new Fixture();
        f.Transport.Existing = true;
        Check(f.Worker.Run(f.WorkerId, f.Item.OperationId) == WorkerResult.ReconciliationRequired,
            "preexisting correlated event needs reconciliation");
        Check(f.Transport.Creates == 0 && f.Transport.Patches == 0 && f.Source.Checkpoints == 0,
            "preexisting event cannot bypass the claimed create");
        Console.WriteLine($"RuntimeWorkerComposition: {checks} assertions passed");
    }
}

sealed class Fixture : IRuntimeAuthority, IServerOutcomeVerifier
{
    internal readonly Guid WorkerId = Guid.NewGuid();
    internal readonly DateTime Now = new DateTime(2030, 1, 1, 0, 0, 0, DateTimeKind.Utc);
    internal readonly WorkItem Item;
    internal readonly FakeStore Store;
    internal readonly FakeSource Source;
    internal readonly FakeTransport Transport;
    internal readonly Worker Worker;
    private readonly CoordinatorBookingDispatch dispatch;

    internal Fixture()
    {
        var operation = Guid.NewGuid();
        var candidate = Guid.NewGuid();
        var actor = Guid.NewGuid();
        var receipt = Guid.NewGuid();
        Item = new WorkItem(operation, candidate, actor, new string('a', 64), null, "intent-v1",
            receipt, Guid.NewGuid(), new string('b', 64), "v1", WorkState.Requested, 0,
            Guid.Empty, DateTime.SpecifyKind(DateTime.MinValue, DateTimeKind.Utc));
        var start = new DateTime(2030, 1, 7, 2, 0, 0, DateTimeKind.Utc);
        var query = new AvailabilityQuery(InterviewMode.Online, start, start.AddHours(8),
            60, true, "ta@example.invalid", null, null);
        var intent = new CalendarBookingIntent(operation, candidate, "candidate-v1", true,
            "candidate@example.invalid", Guid.NewGuid(), "https://example.invalid/synthetic",
            Guid.NewGuid(), null, InterviewMode.Online, start, start.AddHours(1), query,
            actor, null, "intent-v1", Item.Fingerprint, "candidate-v1", receipt, null, null, null);
        Store = new FakeStore(Item);
        Source = new FakeSource(intent);
        Transport = new FakeTransport(operation, start);
        var settings = new AvailabilitySettings(new[] { "example.invalid" }, new[] { 60 },
            new Dictionary<DayOfWeek, DailyBusinessHours>
            {
                [DayOfWeek.Monday] = new DailyBusinessHours(TimeSpan.FromHours(9), TimeSpan.FromHours(17))
            }, 0, 30, 30, Guid.NewGuid(), 20);
        var graph = new GraphCalendarBookingAdapter(Transport,
            new GraphCalendarBookingConfiguration("organizer@example.invalid", FakeTransport.PropertyId));
        dispatch = new CoordinatorBookingDispatch(graph, settings, Source, () => Now);
        Worker = new Worker(Store, this, new PreparedDispatch(dispatch), this, () => Now,
            TimeSpan.FromMinutes(1));
    }

    internal Worker ProductionWorker() => new Worker(Store, this, dispatch, this, () => Now,
        TimeSpan.FromMinutes(1));
    public bool MayRun(Guid workerId) => workerId == WorkerId;
    public bool MayRecover(Guid operatorId, WorkItem item) => false;
    public OutcomeEvidence ReadVerified(WorkItem reserved) => null!;
    public bool IsDispatchQuiescent(WorkItem reserved) => false;
}

sealed class PreparedDispatch : IBookingDispatch
{
    private readonly CoordinatorBookingDispatch dispatch;
    internal PreparedDispatch(CoordinatorBookingDispatch dispatch) => this.dispatch = dispatch;
    public void Dispatch(WorkItem reserved) => dispatch.DispatchPrepared(reserved);
}

sealed class FakeSource : ICoordinatorRuntimeSource
{
    private readonly CalendarBookingIntent intent;
    internal bool Deny, WrongActor, AllowCheckpoint;
    internal int Checkpoints;
    internal FakeSource(CalendarBookingIntent intent) => this.intent = intent;
    public CalendarBookingIntent ReadClaimedIntent(WorkItem claimed) =>
        WrongActor ? intent.WithActorId(Guid.NewGuid()) : intent;
    public bool IsCurrent(WorkItem claimed, CalendarBookingIntent candidate) => !Deny;
    public bool TryCheckpoint(WorkItem claimed, CalendarBookingIntent candidate, string eventId)
    {
        Checkpoints++;
        return AllowCheckpoint;
    }
}

sealed class FakeStore : IWorkItemStore
{
    private WorkItem item;
    internal int Commits;
    internal FakeStore(WorkItem item) => this.item = item;
    public WorkItem Read(Guid operationId) => item;
    public bool TryLease(WorkItem expected, Guid leaseId, DateTime nowUtc, DateTime untilUtc)
    {
        item = Copy(WorkState.Leased, expected.Fence + 1, leaseId, untilUtc);
        return true;
    }
    public bool TryReserve(WorkItem leased, DateTime nowUtc)
    {
        item = Copy(WorkState.Claimed, leased.Fence, leased.LeaseId, leased.LeaseUntilUtc);
        return true;
    }
    public bool TryMarkUncertain(WorkItem reserved, DateTime nowUtc)
    {
        item = Copy(WorkState.Indeterminate, reserved.Fence, reserved.LeaseId, reserved.LeaseUntilUtc);
        return true;
    }
    public bool TryCommit(WorkItem reserved, OutcomeEvidence evidence, DateTime nowUtc)
    {
        Commits++;
        return true;
    }
    private WorkItem Copy(WorkState state, long fence, Guid lease, DateTime expiry) =>
        new WorkItem(item.OperationId, item.CandidateId, item.ActorId, item.Fingerprint, item.ScopeId,
            item.IntentVersion, item.ReceiptCorrelationId, item.QueryCorrelationId,
            item.ReferenceFingerprint, Guid.NewGuid().ToString(), state, fence, lease, expiry);
}

sealed class FakeTransport : IGraphCalendarConditionalUpdateTransport
{
    internal static readonly Guid PropertyId = Guid.Parse("20000000-0000-0000-0000-000000000001");
    private readonly Guid operation;
    private readonly DateTime start;
    internal int Calls, Creates, Patches;
    internal bool UnknownCreate, Existing;
    internal FakeTransport(Guid operation, DateTime start) { this.operation = operation; this.start = start; }
    public GraphCalendarResponse Send(GraphCalendarRequest request)
    {
        Calls++;
        if (request.Method == "GET" && request.Path.Contains("/events?"))
            return new GraphCalendarResponse(200, Existing ? "{\"value\":[" + Event() + "]}" : "{\"value\":[]}");
        if (request.Method == "POST" && request.Path.Contains("getSchedule"))
            return new GraphCalendarResponse(200, "{\"value\":[{\"scheduleId\":\"ta@example.invalid\"," +
                "\"availabilityView\":\"" + new string('0', 32) + "\",\"scheduleItems\":[]," +
                "\"workingHours\":{\"timeZone\":{\"name\":\"SE Asia Standard Time\"}}}]}");
        if (request.Method == "POST")
        {
            Creates++;
            if (UnknownCreate) throw new TimeoutException();
            return new GraphCalendarResponse(201, "{\"id\":\"event-1\"}");
        }
        return new GraphCalendarResponse(200, Event());
    }
    public GraphCalendarResponse SendConditionalPatch(GraphCalendarRequest request, string entityTag)
    {
        Patches++;
        return new GraphCalendarResponse(200, "{}");
    }
    private string Event() =>
        "{\"id\":\"event-1\",\"transactionId\":\"" + operation + "\"," +
        "\"start\":{\"dateTime\":\"" + start.AddHours(7).ToString("yyyy-MM-dd'T'HH:mm:ss") +
        "\",\"timeZone\":\"SE Asia Standard Time\"},\"end\":{\"dateTime\":\"" +
        start.AddHours(8).ToString("yyyy-MM-dd'T'HH:mm:ss") +
        "\",\"timeZone\":\"SE Asia Standard Time\"},\"attendees\":[" +
        "{\"emailAddress\":{\"address\":\"ta@example.invalid\"},\"type\":\"required\"," +
        "\"status\":{\"response\":\"accepted\"}}" +
        (Patches == 0 ? "" : ",{\"emailAddress\":{\"address\":\"candidate@example.invalid\"}," +
        "\"type\":\"required\",\"status\":{\"response\":\"none\"}}") + "]," +
        "\"isOnlineMeeting\":true,\"onlineMeetingProvider\":\"teamsForBusiness\"," +
        "\"onlineMeeting\":{\"joinUrl\":\"https://teams.microsoft.com/l/meetup-join/synthetic\"}," +
        "\"isCancelled\":false,\"@odata.etag\":\"W/\\\"synthetic\\\"\"," +
        "\"singleValueExtendedProperties\":[{\"id\":\"String {" +
        PropertyId.ToString("D").ToUpperInvariant() + "} Name os_sr_bookingCorrelationId\",\"value\":\"" +
        operation + "\"}]}";
}
