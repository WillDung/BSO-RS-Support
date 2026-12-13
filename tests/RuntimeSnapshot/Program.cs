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
        var parse = typeof(AsyncRound1AvailabilityProvider).GetMethod("ParseEvidence",
            BindingFlags.NonPublic | BindingFlags.Static)!;
        var evidenceId = Guid.NewGuid();
        // Schema v2 requires complete calendar coverage and exact reported common-free
        // windows. Adjacent free segments merge; unknown coverage never becomes free.
        const string json = """
            {"schemaVersion":2,"windows":[
              {"startUtc":"2030-01-07T02:00:00.0000000Z","endUtc":"2030-01-07T02:30:00.0000000Z"},
              {"startUtc":"2030-01-07T02:45:00.0000000Z","endUtc":"2030-01-07T03:17:00.0000000Z"}
            ],"calendars":[{"role":"TA","intervals":[
              {"startUtc":"2030-01-07T02:00:00.0000000Z","endUtc":"2030-01-07T02:15:00.0000000Z","state":"Free"},
              {"startUtc":"2030-01-07T02:15:00.0000000Z","endUtc":"2030-01-07T02:30:00.0000000Z","state":"Free"},
              {"startUtc":"2030-01-07T02:30:00.0000000Z","endUtc":"2030-01-07T02:45:00.0000000Z","state":"Unknown"},
              {"startUtc":"2030-01-07T02:45:00.0000000Z","endUtc":"2030-01-07T03:17:00.0000000Z","state":"Free"},
              {"startUtc":"2030-01-07T03:17:00.0000000Z","endUtc":"2030-01-07T10:00:00.0000000Z","state":"Unknown"}
            ]}]}
            """;
        Round1ProviderEvidence Parse(string value) => (Round1ProviderEvidence)parse.Invoke(null,
            new object[] { value, selection, evidenceId, now.AddSeconds(-1), now.AddMinutes(1) })!;
        var evidence = Parse(json);
        var result = Round1Availability.Calculate(selection, evidence, now);
        Check(result.Calendars.Count == 1 && result.Calendars[0].Intervals.Count == 5 &&
            result.Calendars[0].Intervals[2].State == Round1BusyState.Unknown &&
            result.Slots.Count == 2 &&
            result.Slots[0].StartUtc == now.AddHours(1) &&
            result.Slots[0].EndUtc == now.AddHours(1).AddMinutes(30) &&
            result.Slots[1].StartUtc == now.AddHours(1).AddMinutes(45) &&
            result.Slots[1].EndUtc == now.AddHours(2).AddMinutes(17),
            "schema v2 merges adjacent free intervals, preserves unknown gaps and exact-minute boundaries");
        var ta = evidence.Ta!;
        var changed = ta.Intervals.Select((interval, index) => index == 3
            ? new Round1ProviderInterval(interval.Start, interval.End, Round1BusyState.Busy) : interval);
        var busy = new Round1ResourceEvidence(ta.Resource, ta.Correlation, ta.ObservedAt, ta.ExpiresAt,
            ta.Start, ta.End, true, changed);
        var busyEvidence = new Round1ProviderEvidence(selection, evidence.EvidenceId, null, busy,
            Round1CoverageStatus.Complete, Round1ProviderStatus.VerifiedFreeBusy);
        var busyResult = Round1Availability.Calculate(selection, busyEvidence, now);
        Check(busyResult.Slots.Count == 1 && busyResult.Slots[0].StartUtc == now.AddHours(1) &&
            busyResult.Slots[0].EndUtc == now.AddHours(1).AddMinutes(30),
            "busy interval excludes its entire window but not the separate free interval");
        try
        {
            Parse("[{\"startUtc\":\"2030-01-07T02:00:00Z\",\"endUtc\":\"2030-01-07T02:30:00Z\"}]");
            throw new Exception("legacy suggestions-only payload accepted");
        }
        catch (TargetInvocationException e) when (e.InnerException is OperationError error &&
            error.Message == "AVAILABILITY_RESULT_INVALID")
        { Check(true, "legacy suggestions-only payload rejected"); }
        try
        {
            // Change only the reported window end. Match the closing brace, not a
            // newline: calendar intervals have a following state field.
            const string originalWindowEnd = "\"endUtc\":\"2030-01-07T03:17:00.0000000Z\"}";
            const string changedWindowEnd = "\"endUtc\":\"2030-01-07T03:18:00.0000000Z\"}";
            var index = json.IndexOf(originalWindowEnd, StringComparison.Ordinal);
            Check(index >= 0 && index == json.LastIndexOf(originalWindowEnd, StringComparison.Ordinal),
                "contradictory fixture identifies exactly one reported window");
            var contradictory = json.Replace(originalWindowEnd, changedWindowEnd);
            Round1Availability.Calculate(selection, Parse(contradictory), now);
            throw new Exception("contradictory reported window accepted");
        }
        catch (OperationError e) when (e.Message == "AVAILABILITY_EVIDENCE_MISMATCH")
        { Check(true, "reported windows must equal the verified common-free intervals"); }
        try
        {
            Round1Availability.Calculate(selection, evidence, now.AddMinutes(2));
            throw new Exception("stale evidence accepted");
        }
        catch (OperationError e) when (e.Message == "AVAILABILITY_EVIDENCE_STALE")
        { Check(true, "stale evidence rejected"); }
    }
}
