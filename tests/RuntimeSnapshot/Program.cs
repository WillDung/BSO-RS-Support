using BsoRs.BookingRuntime;
using Microsoft.Xrm.Sdk;
using os_sr_cact;
using os_sr_cact.BookingRuntime;
using System.Reflection;

internal static class SnapshotMain
{
    private static void Main() => Program.SnapshotTests();
}

internal static partial class Program
{
    internal static void SnapshotTests()
    {
        TestAvailabilityGrid();
        var fixture = new Fixture(integrationWriter: BookingWriter);
        fixture.Resolver.ScopeId = BookingScope;
        foreach (var key in new[] { $"CAND-{Candidate:D}-R01", $"TA-{Ta:D}", $"ROOM-{Room:D}" })
            fixture.Service.Create(new Entity("os_sr_bklk") { ["os_sr_bklk_key"] = key });
        var sdk = new SyntheticSdkBoundary(fixture.Service);
        var context = CombinedContext.Create(new ParameterCollection(), BookingSdkDispatcher.MessageName, 2);
        var settings = ReservationSettings();
        var workSettings = new WorkItemStoreSettings
        {
            Enabled = true,
            AuthorizedWriterId = BookingWriter,
            StateValues = Enum.GetValues<WorkState>().ToDictionary(state => state, state => (int)state + 100)
        };
        var boundary = new SyntheticPolicy(fixture);
        var references = new SnapshotResolverFactory(fixture);
        var policy = new DataverseBookingWorkReferencePolicy(references, new SnapshotKeys());
        var dispatcher = new BookingCommandDispatcher(sdk, sdk, context, fixture.Store, boundary,
            new DataverseBookingReservationComposition(settings, boundary),
            new DataverseBookingWorkItemComposition(settings, workSettings, boundary, boundary, policy),
            BookingWriter);
        var request = Request(Guid.NewGuid());

        references.Fail = true;
        try
        {
            fixture.Service.Transaction(() => dispatcher.BeginOrRead(request));
            throw new Exception("Snapshot failure was accepted");
        }
        catch (InvalidOperationException ex) when (ex.Message == "REFERENCE_PROVENANCE_UNAVAILABLE")
        {
            Check(fixture.Service.Count("os_sr_intv") == 0 &&
                fixture.Service.Count("os_sr_oprc") == 0 &&
                fixture.Service.Count("os_sr_bkrs") == 0 &&
                fixture.Service.Count("os_sr_bkw") == 0,
                "snapshot failure rolls back intent, receipt, reservations and work");
        }

        references.Fail = false;
        fixture.Service.Transaction(() => dispatcher.BeginOrRead(request));
        var row = fixture.Service.GetByValue("os_sr_bkw", "os_sr_bkw_corid", request.OperationId.ToString("D"));
        var intent = fixture.Service.GetByValue("os_sr_intv", "os_sr_intv_idem", request.OperationId.ToString("D"));
        var originalVersion = row.GetAttributeValue<string>("os_sr_bkw_inrv");
        var fingerprint = row.GetAttributeValue<string>("os_sr_bkw_rfhsh");
        Check(originalVersion == intent.RowVersion && fingerprint.Length == 64 &&
            fixture.Service.Count("os_sr_bkrs") == 3, "Stage 1 persists bound digest with authoritative version");

        fixture.Service.Transaction(() => dispatcher.BeginOrRead(request));
        Check(fixture.Service.Count("os_sr_bkw") == 1 &&
            fixture.Service.GetByValue("os_sr_bkw", "os_sr_bkw_corid", request.OperationId.ToString("D"))
                .GetAttributeValue<string>("os_sr_bkw_rfhsh") == fingerprint,
            "replay verifies existing snapshot without replacing work");

        WorkItem? work = null;
        fixture.Service.Transaction(() =>
            work = new WorkItemDataverseStore(sdk, context, boundary, workSettings).Read(request.OperationId));
        Check(work != null && policy.Resolve(sdk, context, work)?.IntentVersion == originalVersion,
            "persisted work verifies against fresh server reference");

        var oldDigest = new ReferenceProvenance(references.Create(sdk, context), new SnapshotKeys()).Create(
            new ReferenceLookup(work!.OperationId, work.CandidateId, work.QueryCorrelationId));
        row = fixture.Service.GetByValue("os_sr_bkw", "os_sr_bkw_corid", request.OperationId.ToString("D"));
        fixture.Service.Update(new Entity("os_sr_bkw", row.Id) { RowVersion = row.RowVersion,
            ["os_sr_bkw_rfhsh"] = oldDigest });
        Reject(() => fixture.Service.Transaction(() => dispatcher.BeginOrRead(request)),
            "BOOKING_WORK_BINDING_CONFLICT");
        row = fixture.Service.GetByValue("os_sr_bkw", "os_sr_bkw_corid", request.OperationId.ToString("D"));
        fixture.Service.Update(new Entity("os_sr_bkw", row.Id) { RowVersion = row.RowVersion,
            ["os_sr_bkw_rfhsh"] = fingerprint, ["os_sr_bkw_inrv"] = "tampered" });
        Reject(() => fixture.Service.Transaction(() => dispatcher.BeginOrRead(request)),
            "BOOKING_WORK_BINDING_CONFLICT");
        row = fixture.Service.GetByValue("os_sr_bkw", "os_sr_bkw_corid", request.OperationId.ToString("D"));
        fixture.Service.Update(new Entity("os_sr_bkw", row.Id) { RowVersion = row.RowVersion,
            ["os_sr_bkw_inrv"] = originalVersion });

        var update = new Entity("os_sr_intv", intent.Id) { RowVersion = intent.RowVersion,
            ["os_sr_intv_synthetic"] = "changed" };
        fixture.Service.Update(update);
        var current = policy.Resolve(sdk, context, work!);
        Check(current != null && current.IntentVersion != originalVersion,
            "mutable intent version changes without replacing enqueue snapshot");
        references.Drift = true;
        Check(policy.Resolve(sdk, context, work!) == null, "changed reference fails closed");
        references.Drift = false;
        var old = new WorkItem(work!.OperationId, work.CandidateId, work.ActorId, work.Fingerprint,
            work.ScopeId, work.IntentVersion, work.ReceiptCorrelationId, work.QueryCorrelationId,
            new ReferenceProvenance(references.Create(sdk, context), new SnapshotKeys()).Create(
                new ReferenceLookup(work.OperationId, work.CandidateId, work.QueryCorrelationId)),
            work.Version, work.State, work.Fence, work.LeaseId, work.LeaseUntilUtc);
        Check(!policy.Verify(sdk, context, old), "legacy digest is rejected");
        var notTransactional = CombinedContext.Create(new ParameterCollection(), transaction: false);
        Check(!policy.Verify(sdk, notTransactional, work), "nontransactional verification fails closed");
        Console.WriteLine($"PASS: {assertions} snapshot transaction assertions");
    }

    private static void TestAvailabilityGrid()
    {
        var date = new DateTime(2030, 1, 7);
        var now = new DateTime(2030, 1, 7, 1, 0, 0, DateTimeKind.Utc);
        var selection = new Round1Selection(Guid.NewGuid(), Guid.NewGuid(), Guid.Empty,
            Guid.NewGuid(), date, TimeSpan.FromHours(9), TimeSpan.FromHours(17),
            Guid.NewGuid(), Round1InterviewMode.Online);
        var type = typeof(AsyncRound1AvailabilityProvider);
        var parse = type.GetMethod("ParseSlots", BindingFlags.NonPublic | BindingFlags.Static)!;
        var create = type.GetMethod("CreateEvidence", BindingFlags.NonPublic | BindingFlags.Static)!;
        const string json = "[{\"startUtc\":\"2030-01-07T02:00:00Z\",\"endUtc\":\"2030-01-07T02:30:00Z\"}," +
            "{\"startUtc\":\"2030-01-07T02:30:00Z\",\"endUtc\":\"2030-01-07T03:00:00Z\"}," +
            "{\"startUtc\":\"2030-01-07T02:45:00Z\",\"endUtc\":\"2030-01-07T03:15:00Z\"}]";
        var parsed = parse.Invoke(null, new object[] { json, selection })!;
        var evidence = (Round1ProviderEvidence)create.Invoke(null,
            new[] { (object)selection, Guid.NewGuid(), now.AddSeconds(-1), now.AddMinutes(1), parsed })!;
        var result = Round1Availability.Calculate(selection, evidence, now);
        Check(result.Intervals.Count == 31 && result.Slots.Count == 3 &&
            result.Slots.Any(slot => slot.StartUtc == now.AddHours(1).AddMinutes(45)) &&
            result.Intervals[1].State == Round1BusyState.Unknown,
            "quarter-hour starts preserve exact suggestions without inferring an omitted overlap");
        var ta = evidence.Ta!;
        var changed = ta.Intervals.Select((interval, index) => index == 3
            ? new Round1ProviderInterval(interval.Start, interval.End, Round1BusyState.Busy) : interval);
        var busy = new Round1ResourceEvidence(ta.Resource, ta.Correlation, ta.ObservedAt, ta.ExpiresAt,
            ta.Start, ta.End, true, changed);
        var busyEvidence = new Round1ProviderEvidence(selection, evidence.EvidenceId, null, busy,
            Round1CoverageStatus.Complete, Round1ProviderStatus.VerifiedFreeBusy,
            evidence.ExactFreeStarts);
        var busyResult = Round1Availability.Calculate(selection, busyEvidence, now);
        Check(busyResult.Slots.Count == 1 && busyResult.Slots[0].StartUtc == now.AddHours(1),
            "busy quarter excludes overlapping alternatives but not adjacent intervals");
        try
        {
            parse.Invoke(null, new object[] {
                "[{\"startUtc\":\"2030-01-07T02:10:00Z\",\"endUtc\":\"2030-01-07T02:40:00Z\"}]", selection });
            throw new Exception("off-grid suggestion accepted");
        }
        catch (TargetInvocationException e) when (e.InnerException is OperationError error &&
            error.Message == "AVAILABILITY_RESULT_INVALID") { Check(true, "off-grid suggestion rejected"); }
        try
        {
            Round1Availability.Calculate(selection, evidence, now.AddMinutes(2));
            throw new Exception("stale suggestion accepted");
        }
        catch (OperationError e) when (e.Message == "AVAILABILITY_EVIDENCE_STALE")
        { Check(true, "stale evidence rejected"); }
    }

    // Test-only synthetic source; production still requires an authorized resolver.
    private sealed class SnapshotResolverFactory : IBookingReferenceResolverFactory, IReferenceContextResolver
    {
        private readonly Fixture fixture;
        internal bool Fail;
        internal bool Drift;
        internal SnapshotResolverFactory(Fixture fixture) => this.fixture = fixture;
        public IReferenceContextResolver Create(IOrganizationService service, IPluginExecutionContext context) => this;
        public ReferenceContext Resolve(ReferenceLookup lookup)
        {
            if (Fail) throw new InvalidOperationException();
            var intent = fixture.Service.GetByValue("os_sr_intv", "os_sr_intv_idem", lookup.OperationId.ToString("D"));
            return new ReferenceContext
            {
                OperationId = lookup.OperationId, CandidateId = lookup.CandidateId, QueryId = lookup.QueryId,
                ActorId = Actor, ScopeId = BookingScope, CandidateVersion = "1", IntentVersion = intent.RowVersion,
                QueryVersion = "1", Mode = "onsite",
                StartUtc = new DateTime(2030, 1, 1, 9, 0, 0, DateTimeKind.Utc),
                EndUtc = new DateTime(2030, 1, 1, 9, 30, 0, DateTimeKind.Utc),
                OrganizerMailbox = "organizer@example.invalid", OrganizerMailboxVersion = "1",
                CandidateMailbox = "candidate@example.invalid", CandidateMailboxVersion = "1",
                TaId = Ta, TaVersion = "1", TaMailbox = "ta@example.invalid", TaMailboxVersion = "1",
                RoomId = Room, RoomVersion = "1", RoomMailbox = "room@example.invalid", RoomMailboxVersion = "1",
                CareerId = Career, CareerVersion = "1",
                CvUrl = Drift ? "https://example.invalid/changed" : "https://example.invalid/cv", CvVersion = "candidate-url-v1"
            };
        }
    }

    private sealed class SnapshotKeys : IReferenceKeySource
    {
        public byte[] GetKey() => Enumerable.Repeat((byte)42, 32).ToArray();
    }
}
