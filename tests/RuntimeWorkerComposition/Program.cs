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
        Check(f.Worker.Run(f.WorkerId, f.Item.OperationId) == WorkerResult.ReconciliationRequired,
            "prepared path remains disabled without durable V2 claim");
        Check(f.Transport.Calls == 0 && f.Store.Commits == 0,
            "prepared path cannot reach provider or commit");
        Check(f.Worker.Run(f.WorkerId, f.Item.OperationId) == WorkerResult.NotEligible,
            "reserved work is never redispatched");
        VerifyReadback();
        VerifyLeaseExpiry();
        VerifyDispatchException();
        Console.WriteLine($"RuntimeWorkerComposition: {checks} assertions passed");
    }

    static void VerifyReadback()
    {
        var f = new Fixture();
        var intent = f.Source.Intent;
        var context = new ReferenceContext {
            OperationId = f.Item.OperationId, CandidateId = f.Item.CandidateId,
            QueryId = f.Item.QueryCorrelationId, ActorId = f.Item.ActorId, ScopeId = f.Item.ScopeId,
            CandidateVersion = intent.CandidateRowVersion, IntentVersion = f.Item.IntentVersion,
            QueryVersion = "query-v1", Mode = "Online", StartUtc = intent.SelectedStartUtc,
            EndUtc = intent.SelectedEndUtc, OrganizerMailbox = "organizer@example.invalid",
            OrganizerMailboxVersion = "v1", CandidateMailbox = intent.CandidateEmail,
            CandidateMailboxVersion = "v1", TaId = intent.TaReferenceId, TaVersion = "v1",
            TaMailbox = intent.Query.TaEmail, TaMailboxVersion = "v1",
            CareerId = intent.LinkedCareerId, CareerVersion = "v1", CvUrl = intent.CvUrl, CvVersion = "candidate-url-v1"
        };
        var resolver = new ReferenceResolver(context);
        var provenance = new ReferenceProvenance(resolver, new ReferenceKeys());
        var digest = provenance.CreateBound(new ReferenceLookup(f.Item.OperationId,
            f.Item.CandidateId, f.Item.QueryCorrelationId), f.Item.IntentVersion);
        var item = new WorkItem(f.Item.OperationId, f.Item.CandidateId, f.Item.ActorId,
            f.Item.Fingerprint, f.Item.ScopeId, f.Item.IntentVersion, f.Item.ReceiptCorrelationId,
            f.Item.QueryCorrelationId, digest, "v2", WorkState.ExternalCreated, 1, Guid.NewGuid(),
            f.Now.AddMinutes(1));
        var quiet = new Quiescence();
        var verifier = new CoordinatorOutcomeVerifier(f.Transport,
            new GraphCalendarBookingConfiguration("organizer@example.invalid", FakeTransport.PropertyId),
            f.Source, provenance, quiet);
        f.Transport.Patches = 1;
        var evidence = verifier.ReadVerified(item);
        Check(evidence != null && evidence.Disposition == EvidenceDisposition.Confirmed &&
            evidence.EventId == "event-1", "actual event readback establishes confirmed evidence");
        context.IntentVersion = "claim-v2";
        Check(verifier.ReadVerified(item) != null,
            "bound original version survives claim row version advancement");
        Check(f.Transport.Creates == 0, "verifier only reads provider");
        quiet.Value = false;
        var calls = f.Transport.Calls;
        Check(verifier.ReadVerified(item) == null && f.Transport.Calls == calls,
            "missing quiescence prevents provider readback");
        quiet.Value = true;
        f.Transport.Patches = 0;
        Check(verifier.ReadVerified(item) == null, "candidate attendee must be in provider readback");
        f.Transport.Patches = 1;
        f.Source.CheckpointId = "different-event";
        Check(verifier.ReadVerified(item) == null, "checkpoint must match exact readback event");
        f.Source.CheckpointId = "event-1";
        f.Source.ReadAllowed = false;
        calls = f.Transport.Calls;
        Check(verifier.ReadVerified(item) == null && f.Transport.Calls == calls,
            "provider I/O gate prevents a read");
        f.Source.ReadAllowed = true;
        f.Source.WrongActor = true;
        Check(verifier.ReadVerified(item) == null, "actor mismatch rejects readback");
        f.Source.WrongActor = false;
        f.Transport.OmitCancellation = true;
        Check(verifier.ReadVerified(item) == null, "missing cancellation state cannot prove confirmation");
        f.Transport.OmitCancellation = false;
        f.Transport.Cancelled = true;
        Check(verifier.ReadVerified(item) == null, "cancelled event cannot prove confirmation");
        f.Transport.Cancelled = false;
        context.CandidateMailbox = "other@example.invalid";
        Check(verifier.ReadVerified(item) == null, "changed trusted provenance fails closed");
    }

    static void VerifyLeaseExpiry()
    {
        var f = new Fixture();
        var expiry = f.Now.AddMinutes(1);
        var item = new WorkItem(f.Item.OperationId, f.Item.CandidateId, f.Item.ActorId,
            f.Item.Fingerprint, f.Item.ScopeId, f.Item.IntentVersion, f.Item.ReceiptCorrelationId,
            f.Item.QueryCorrelationId, f.Item.ReferenceFingerprint, "v2", WorkState.ExternalCreated,
            1, Guid.NewGuid(), expiry);
        var clock = f.Now;
        var verifier = new ExpiringVerifier(item, () => clock = expiry);
        var worker = new Worker(f.Store, f, new NeverDispatch(), verifier, () => clock,
            TimeSpan.FromMinutes(1));
        Check(worker.Finish(item) == WorkerResult.ReconciliationRequired && f.Store.Commits == 0,
            "lease expiring during proof cannot commit");
        Check(verifier.QuiescenceChecks == 2, "quiescence is checked around readback");
    }

    static void VerifyDispatchException()
    {
        var f = new Fixture();
        var worker = new Worker(f.Store, f, new InterruptedDispatch(f.Store, false), f,
            () => f.Now, TimeSpan.FromMinutes(1));
        Check(worker.Run(f.WorkerId, f.Item.OperationId) == WorkerResult.ReconciliationRequired &&
            f.Store.Read(f.Item.OperationId).State == WorkState.Indeterminate &&
            f.Store.Commits == 0, "checkpointed failure is persisted uncertain");

        f = new Fixture();
        worker = new Worker(f.Store, f, new InterruptedDispatch(f.Store, true), f,
            () => f.Now, TimeSpan.FromMinutes(1));
        Check(worker.Run(f.WorkerId, f.Item.OperationId) == WorkerResult.ReconciliationRequired &&
            f.Store.Read(f.Item.OperationId).State == WorkState.ExternalCreated &&
            f.Store.Commits == 0, "different lease is not overwritten after dispatch failure");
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
        Transport = new FakeTransport(operation, start);
        Source = new FakeSource(intent);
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

sealed class FakeSource : ICoordinatorVerificationSource
{
    private readonly CalendarBookingIntent intent;
    internal bool Deny, WrongActor, AllowCheckpoint;
    internal bool ReadAllowed = true;
    internal string CheckpointId = "event-1";
    internal int Checkpoints;
    internal FakeSource(CalendarBookingIntent intent) => this.intent = intent;
    internal CalendarBookingIntent Intent => intent;
    public CalendarBookingIntent ReadClaimedIntent(WorkItem claimed) =>
        WrongActor ? intent.WithActorId(Guid.NewGuid()) : intent;
    public bool IsCurrent(WorkItem claimed, CalendarBookingIntent candidate) => !Deny;
    public bool TryCheckpoint(WorkItem claimed, CalendarBookingIntent candidate, string eventId)
    {
        Checkpoints++;
        return AllowCheckpoint;
    }
    public string ReadCheckpointEventId(WorkItem item) => CheckpointId;
    public bool IsProviderReadAllowed() => ReadAllowed;
}

sealed class ReferenceResolver : IReferenceContextResolver
{
    private readonly ReferenceContext context;
    internal ReferenceResolver(ReferenceContext context) => this.context = context;
    public ReferenceContext Resolve(ReferenceLookup lookup) => context;
}

sealed class ReferenceKeys : IReferenceKeySource
{
    public byte[] GetKey() => Enumerable.Repeat((byte)42, 32).ToArray();
}

sealed class Quiescence : IDispatchQuiescence
{
    internal bool Value = true;
    public bool IsQuiescent(WorkItem item) => Value;
}

sealed class NeverDispatch : IBookingDispatch
{
    public void Dispatch(WorkItem item) => throw new InvalidOperationException();
}

sealed class InterruptedDispatch : IBookingDispatch
{
    private readonly FakeStore store;
    private readonly bool steal;
    internal InterruptedDispatch(FakeStore store, bool steal) { this.store = store; this.steal = steal; }
    public void Dispatch(WorkItem item)
    {
        store.Checkpoint(steal);
        throw new InvalidOperationException();
    }
}

sealed class ExpiringVerifier : IServerOutcomeVerifier
{
    private readonly WorkItem item;
    private readonly Action expire;
    internal int QuiescenceChecks;
    internal ExpiringVerifier(WorkItem item, Action expire) { this.item = item; this.expire = expire; }
    public bool IsDispatchQuiescent(WorkItem reserved)
    {
        QuiescenceChecks++;
        if (QuiescenceChecks == 2) expire();
        return true;
    }
    public OutcomeEvidence ReadVerified(WorkItem reserved) =>
        new OutcomeEvidence(item.OperationId, item.CandidateId, item.ActorId, item.Fingerprint,
            item.ScopeId, item.IntentVersion, item.ReceiptCorrelationId, item.QueryCorrelationId,
            item.ReferenceFingerprint, item.LeaseId, item.Fence, EvidenceDisposition.Confirmed,
            "event-1");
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
    internal void Checkpoint(bool steal) =>
        item = Copy(WorkState.ExternalCreated, steal ? item.Fence + 1 : item.Fence,
            steal ? Guid.NewGuid() : item.LeaseId, item.LeaseUntilUtc);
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
    internal bool UnknownCreate, Existing, OmitCancellation, Cancelled;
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
        (OmitCancellation ? "" : "\"isCancelled\":" + (Cancelled ? "true" : "false") + ",") +
        "\"@odata.etag\":\"W/\\\"synthetic\\\"\"," +
        "\"singleValueExtendedProperties\":[{\"id\":\"String {" +
        PropertyId.ToString("D").ToUpperInvariant() + "} Name os_sr_bookingCorrelationId\",\"value\":\"" +
        operation + "\"}]}";
}
