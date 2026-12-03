using System;
using System.Collections.Generic;
using System.Linq;
using System.Reflection;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Query;
using os_sr_cact;

internal static partial class Program
{
    private sealed class Round1TestProvider : IRound1AvailabilityProvider
    {
        public bool IsOperational => true;
        public Func<Round1Selection, DateTime, Round1ProviderEvidence> Read = null!;
        public int Reads;
        public Round1ProviderEvidence Query(Round1Selection selection, DateTime now)
        { Reads++; return Read(selection, now); }
    }

    private static Round1ProviderEvidence FreeEvidence(Round1Selection selection, DateTime now,
        Round1BusyState firstRoomState = Round1BusyState.Free)
    {
        var start = TimeZoneInfo.ConvertTimeToUtc(selection.Date.Add(selection.Opens),
            TimeZoneInfo.FindSystemTimeZoneById(Round1Availability.TimeZoneId));
        var end = TimeZoneInfo.ConvertTimeToUtc(selection.Date.Add(selection.Closes),
            TimeZoneInfo.FindSystemTimeZoneById(Round1Availability.TimeZoneId));
        Round1ResourceEvidence Resource(Guid id, bool room)
        {
            var intervals = new List<Round1ProviderInterval>();
            for (var cursor = start; cursor < end; cursor = cursor.AddMinutes(15))
                intervals.Add(new Round1ProviderInterval(new DateTimeOffset(cursor).ToOffset(TimeSpan.FromHours(7)),
                    new DateTimeOffset(cursor.AddMinutes(15) < end ? cursor.AddMinutes(15) : end),
                    room && cursor == start ? firstRoomState : Round1BusyState.Free));
            return new Round1ResourceEvidence(id, selection.Correlation, now.AddSeconds(-1), now.AddSeconds(90),
                start, end, true, intervals);
        }
        return new Round1ProviderEvidence(selection, Guid.NewGuid(), Resource(selection.Room, true),
            Resource(selection.Ta, false), Round1CoverageStatus.Complete,
            Round1ProviderStatus.VerifiedFreeBusy);
    }

    private static void RejectAvailability(Action action, string code)
    {
        try { action(); throw new Exception("Expected " + code); }
        catch (OperationError error) { Check(error.Message == code, "Availability rejects " + code + ": " + error.Message); }
    }

    private static void TestRound1Availability()
    {
        var date = new DateTime(2026, 11, 16);
        var now = new DateTime(2026, 11, 16, 1, 0, 0, DateTimeKind.Utc);
        var selection = new Round1Selection(Actor, Candidate, Guid.NewGuid(), Guid.NewGuid(), date,
            TimeSpan.FromHours(9), TimeSpan.FromHours(17), Guid.NewGuid());
        var free = FreeEvidence(selection, now);
        var result = Round1Availability.Calculate(selection, free, now);
        Check(result.Slots.Count == 16 && result.Slots[0].StartUtc.Hour == 2 &&
            result.Slots.Last().EndUtc.Hour == 10 &&
            result.Slots.All(slot => slot.EndUtc - slot.StartUtc == TimeSpan.FromMinutes(30) &&
                slot.EvidenceCorrelation == selection.Correlation),
            "32 adjacent provider quarters produce exactly sixteen bound 30-minute UTC slots");
        Check(result.ToJson().Contains("\"date\":\"2026-11-16\"") &&
            result.ToJson().Contains("\"state\":\"Ready\"") &&
            result.ToJson().Contains("\"queryId\":\"" + selection.Correlation.ToString("D") + "\"") &&
            result.ToJson().Contains("\"evidenceCorrelationId\":\"" + selection.Correlation.ToString("D") + "\""),
            "Ready availability wire envelope includes local date, query ID and evidence correlation");
        var online = new Round1Selection(Actor, Candidate, Guid.Empty, selection.Ta, date,
            selection.Opens, selection.Closes, selection.Correlation, Round1InterviewMode.Online);
        Round1ProviderEvidence OnlineEvidence(Round1ResourceEvidence? ta, Round1ResourceEvidence? room = null) =>
            new Round1ProviderEvidence(online, Guid.NewGuid(), room, ta,
                Round1CoverageStatus.Complete, Round1ProviderStatus.VerifiedFreeBusy);
        var onlineResult = Round1Availability.Calculate(online, OnlineEvidence(free.Ta), now);
        Check(onlineResult.Slots.Count == 16 && onlineResult.Slots[0].StartUtc.Hour == 2 &&
            onlineResult.Slots.Last().EndUtc.Hour == 10 &&
            onlineResult.Intervals.Count == 16 &&
            onlineResult.ToJson().Contains("\"interviewType\":\"Online\"") &&
            onlineResult.ToJson().Contains("\"timeZone\":\"SE Asia Standard Time\"") &&
            onlineResult.ToJson().Contains("\"role\":\"TA\"") &&
            !onlineResult.ToJson().Contains("\"role\":\"Room\""),
            "Online uses complete TA evidence alone for sixteen Vietnam-time slots");
        var partialResult = Round1Availability.Calculate(online,
            new Round1ProviderEvidence(online, Guid.NewGuid(), null, free.Ta,
                Round1CoverageStatus.Partial, Round1ProviderStatus.SuggestionsOnly), now);
        Check(partialResult.CoverageStatus == Round1CoverageStatus.Partial &&
            partialResult.ProviderStatus == Round1ProviderStatus.SuggestionsOnly &&
            partialResult.Slots.Count == 0 &&
            partialResult.Intervals.All(interval => interval.State == Round1BusyState.Unknown) &&
            partialResult.ToJson().Contains("\"coverageStatus\":\"Partial\"") &&
            partialResult.ToJson().Contains("\"providerStatus\":\"SuggestionsOnly\""),
            "Partial suggestions never become free or selectable availability");
        var handoffType = typeof(Round1Availability).Assembly.GetType(
            "os_sr_cact.AsyncRound1AvailabilityProvider", throwOnError: true)!;
        var handoffVerifier = handoffType.GetMethod("TrustedResultHandoffVerified",
            BindingFlags.Static | BindingFlags.NonPublic)!;
        var resultWriter = Guid.Parse("00000000-0000-0000-0000-000000000009");
        var rotatedWriter = Guid.Parse("00000000-0000-0000-0000-000000000010");
        bool Trusted(Entity row, Guid writer) =>
            (bool)handoffVerifier.Invoke(null, new object[] { row, Actor, writer, now })!;
        var trustedResult = new Entity("os_sr_avq", Guid.NewGuid())
        {
            ["ownerid"] = new EntityReference("systemuser", Actor),
            ["createdby"] = new EntityReference("systemuser", Actor),
            ["modifiedby"] = new EntityReference("systemuser", resultWriter),
            ["createdon"] = now.AddMinutes(-2),
            ["os_sr_avq_qat"] = now.AddMinutes(-1),
            ["modifiedon"] = now,
            ["versionnumber"] = 2L,
            ["os_sr_avq_stat"] = new OptionSetValue(100000001)
        };
        Check(Trusted(trustedResult, resultWriter), "Exact configured result writer after requester creation is accepted.");
        Check(!Trusted(trustedResult, rotatedWriter), "A writer configuration drift rejects the existing writer.");
        trustedResult["modifiedby"] = new EntityReference("systemuser", rotatedWriter);
        Check(!Trusted(trustedResult, resultWriter) && Trusted(trustedResult, rotatedWriter),
            "Rotation rejects old-writer evidence and accepts only a fresh result from the new writer.");
        trustedResult["modifiedby"] = new EntityReference("systemuser", Actor);
        Check(!Trusted(trustedResult, resultWriter), "Requester cannot be the result writer.");
        trustedResult["modifiedby"] = new EntityReference("systemuser", Guid.NewGuid());
        trustedResult["modifiedonbehalfby"] = new EntityReference("systemuser", Guid.NewGuid());
        Check(!Trusted(trustedResult, resultWriter), "Impersonated result writes fail handoff validation.");
        var ta = free.Ta!;
        foreach (var unavailable in new[] { Round1BusyState.Busy, Round1BusyState.Unknown })
        {
            var intervals = ta.Intervals.Select((interval, index) => index == 0
                ? new Round1ProviderInterval(interval.Start, interval.End, unavailable) : interval);
            var blockedTa = new Round1ResourceEvidence(online.Ta, online.Correlation,
                ta.ObservedAt, ta.ExpiresAt, ta.Start, ta.End, true, intervals);
            var blockedResult = Round1Availability.Calculate(online, OnlineEvidence(blockedTa), now);
            Check(blockedResult.Slots.Count == 15 &&
                blockedResult.Intervals[0].State == unavailable &&
                blockedResult.ToJson().Contains("\"state\":\"" +
                    (unavailable == Round1BusyState.Busy ? "Busy" : "Unknown") + "\""),
                "Online rejects a complete slot containing TA " + unavailable);
        }
        RejectAvailability(() => Round1Availability.Calculate(online, OnlineEvidence(null), now),
            "AVAILABILITY_EVIDENCE_INCOMPLETE");
        var incompleteTa = new Round1ResourceEvidence(online.Ta, online.Correlation,
            ta.ObservedAt, ta.ExpiresAt, ta.Start, ta.End, true, ta.Intervals.Skip(1));
        RejectAvailability(() => Round1Availability.Calculate(online, OnlineEvidence(incompleteTa), now),
            "AVAILABILITY_EVIDENCE_INCOMPLETE");
        var staleTa = new Round1ResourceEvidence(online.Ta, online.Correlation,
            now.AddMinutes(-3), now.AddMinutes(-2), ta.Start, ta.End, true, ta.Intervals);
        RejectAvailability(() => Round1Availability.Calculate(online, OnlineEvidence(staleTa), now),
            "AVAILABILITY_EVIDENCE_STALE");
        var otherTa = new Round1ResourceEvidence(Guid.NewGuid(), online.Correlation,
            ta.ObservedAt, ta.ExpiresAt, ta.Start, ta.End, true, ta.Intervals);
        RejectAvailability(() => Round1Availability.Calculate(online, OnlineEvidence(otherTa), now),
            "AVAILABILITY_EVIDENCE_MISMATCH");
        RejectAvailability(() => Round1Availability.Calculate(online, OnlineEvidence(ta, free.Room), now),
            "AVAILABILITY_EVIDENCE_MISMATCH");
        RejectAvailability(() => new Round1Selection(Actor, Candidate, selection.Room, selection.Ta, date,
            selection.Opens, selection.Closes, selection.Correlation, Round1InterviewMode.Online),
            "AVAILABILITY_REQUEST_INVALID");
        RejectAvailability(() => new Round1Selection(Actor, Candidate, Guid.Empty, selection.Ta, date,
            selection.Opens, selection.Closes, selection.Correlation, Round1InterviewMode.Offline),
            "AVAILABILITY_REQUEST_INVALID");
        var onlineProvider = new Round1TestProvider { Read = (requested, _) => OnlineEvidence(ta) };
        RejectAvailability(() => Round1Availability.ValidateSave(online, onlineResult.Slots[0].StartUtc,
            onlineResult.Slots[0].EndUtc, onlineProvider, () => now), "AVAILABILITY_REQUEST_INVALID");
        Check(onlineProvider.Reads == 0, "Online availability cannot enable schedule writes");
        foreach (var unavailable in new[] { Round1BusyState.Busy, Round1BusyState.Tentative,
            Round1BusyState.OutOfOffice, Round1BusyState.Unknown, (Round1BusyState)99 })
        {
            var blocked = FreeEvidence(selection, now, unavailable);
            Check(Round1Availability.Calculate(selection, blocked, now).Slots.Count == 15,
                "Any unavailable first quarter excludes the entire first slot: " + unavailable);
            var taBlocked = new Round1ProviderEvidence(selection, Guid.NewGuid(), free.Room,
                new Round1ResourceEvidence(selection.Ta, selection.Correlation, now, now.AddMinutes(1),
                    free.Ta!.Start, free.Ta.End, true, blocked.Room!.Intervals),
                Round1CoverageStatus.Complete, Round1ProviderStatus.VerifiedFreeBusy);
            Check(Round1Availability.Calculate(selection, taBlocked, now).Slots.Count == 15,
                "The full-slot intersection independently checks TA " + unavailable);
        }
        var room = free.Room!;
        Round1ProviderEvidence WithRoom(Round1ResourceEvidence? replacement) =>
            new Round1ProviderEvidence(selection, Guid.NewGuid(), replacement, free.Ta,
                Round1CoverageStatus.Complete, Round1ProviderStatus.VerifiedFreeBusy);
        Round1ResourceEvidence CopyRoom(IEnumerable<Round1ProviderInterval> intervals,
            DateTime? observed = null, DateTime? expires = null, bool complete = true, Guid? correlation = null, Guid? id = null) =>
            new Round1ResourceEvidence(id ?? selection.Room, correlation ?? selection.Correlation,
                observed ?? now.AddSeconds(-1), expires ?? now.AddSeconds(90), room.Start, room.End, complete, intervals);
        foreach (var incomplete in new[] {
            WithRoom(null), WithRoom(CopyRoom(room.Intervals.Skip(1))),
            WithRoom(CopyRoom(room.Intervals.Concat(room.Intervals.Take(1)))),
            WithRoom(CopyRoom(room.Intervals, complete: false)) })
            RejectAvailability(() => Round1Availability.Calculate(selection, incomplete, now), "AVAILABILITY_EVIDENCE_INCOMPLETE");
        foreach (var stale in new[] {
            CopyRoom(room.Intervals, observed: now.AddSeconds(1)),
            CopyRoom(room.Intervals, observed: now.AddMinutes(-3)),
            CopyRoom(room.Intervals, expires: now),
            CopyRoom(room.Intervals, expires: now.AddMinutes(3)) })
            RejectAvailability(() => Round1Availability.Calculate(selection, WithRoom(stale), now), "AVAILABILITY_EVIDENCE_STALE");
        foreach (var mismatch in new[] {
            CopyRoom(room.Intervals, correlation: Guid.NewGuid()), CopyRoom(room.Intervals, id: Guid.NewGuid()) })
            RejectAvailability(() => Round1Availability.Calculate(selection, WithRoom(mismatch), now), "AVAILABILITY_EVIDENCE_MISMATCH");
        foreach (var other in new[] {
            new Round1Selection(Guid.NewGuid(), Candidate, selection.Room, selection.Ta, date, selection.Opens, selection.Closes, selection.Correlation),
            new Round1Selection(Actor, Guid.NewGuid(), selection.Room, selection.Ta, date, selection.Opens, selection.Closes, selection.Correlation),
            new Round1Selection(Actor, Candidate, selection.Room, selection.Ta, date.AddDays(1), selection.Opens, selection.Closes, selection.Correlation),
            new Round1Selection(Actor, Candidate, selection.Room, selection.Ta, date, selection.Opens, selection.Closes, Guid.NewGuid()) })
            RejectAvailability(() => Round1Availability.Calculate(selection,
                new Round1ProviderEvidence(other, Guid.NewGuid(), free.Room, free.Ta), now), "AVAILABILITY_EVIDENCE_MISMATCH");
        var lateNow = now.AddHours(1).AddMinutes(15);
        Check(Round1Availability.Calculate(selection, FreeEvidence(selection, lateNow), lateNow).Slots.Count == 15,
            "Past slot starts are excluded even when the remaining quarter is free");
        var overnight = new Round1Selection(Actor, Candidate, selection.Room, selection.Ta, date,
            TimeSpan.Zero, TimeSpan.FromHours(1), Guid.NewGuid());
        var beforeMidnight = now.AddHours(-9);
        Check(Round1Availability.Calculate(overnight, FreeEvidence(overnight, beforeMidnight), beforeMidnight)
            .Slots.All(slot => slot.StartUtc.Date == date.AddDays(-1)),
            "Local midnight windows normalize correctly across the UTC date boundary");
        var weekend = new Round1Selection(Actor, Candidate, selection.Room, selection.Ta, date.AddDays(5),
            selection.Opens, selection.Closes, Guid.NewGuid());
        Check(Round1Availability.Calculate(weekend, FreeEvidence(weekend, now), now).Slots.Count == 0,
            "Weekend responses never produce slots");
        var provider = new Round1TestProvider { Read = (requested, _) => FreeEvidence(requested, now.AddSeconds(2)) };
        var clocks = new Queue<DateTime>(new[] { now, now.AddSeconds(2) });
        var savedSlot = Round1Availability.ValidateSave(selection, result.Slots[0].StartUtc,
            result.Slots[0].EndUtc, provider, () => clocks.Dequeue());
        Check(provider.Reads == 1 && savedSlot.EvidenceCorrelation == selection.Correlation,
            "Save rechecks server provider and validates timestamps after the provider returns");
        provider.Read = (requested, clock) => FreeEvidence(requested, clock, Round1BusyState.Busy);
        RejectAvailability(() => Round1Availability.ValidateSave(selection, result.Slots[0].StartUtc,
            result.Slots[0].EndUtc, provider, () => now), "AVAILABILITY_SLOT_UNAVAILABLE");
        RejectAvailability(() => Round1Availability.ValidateSave(selection, result.Slots[0].StartUtc,
            result.Slots[0].EndUtc.AddMinutes(15), provider, () => now), "AVAILABILITY_SLOT_INVALID");

        Host SchedulingHost(string action)
        {
            var host = new Host(-1) { Status = ActionRequest.Waiting };
            SetScheduleAction(host, action, ActionRequest.Waiting);
            var nextDate = DateTime.UtcNow.Date.AddDays(2);
            host.Input["StartAt"] = nextDate.AddHours(2);
            host.Input["EndAt"] = nextDate.AddHours(action == Round1Availability.QueryAction ? 10 : 2).AddMinutes(
                action == Round1Availability.QueryAction ? 0 : 30);
            return host;
        }
        var capability = SchedulingHost(Round1Availability.CapabilitiesAction);
        new ApplyCandidateAction().Execute(capability);
        Check((string)capability.Output["ResultCode"] == "AvailabilityRead" &&
            (string)capability.Output["ScopedData"] ==
                "{\"schemaVersion\":1,\"providerOperational\":false,\"manualSchedulingOperational\":true,\"availabilityRequestEnabled\":false}" &&
            capability.Updates == 0 && capability.Receipt == null,
            "Production capability is server-controlled, explicitly false and read-only");
        var query = SchedulingHost(Round1Availability.QueryAction);
        Reject(() => new ApplyCandidateAction().Execute(query), "AVAILABILITY_ACCEPTANCE_DEV_ONLY");
        Check(query.ServiceOperations.Count == 0 &&
            query.Updates == 0 && query.Receipt == null,
            "Unscoped availability queries are rejected before any AVQ or Candidate access");
        var onlineQuery = SchedulingHost(Round1Availability.QueryAction);
        onlineQuery.Input["LocationId"] = Guid.Empty;
        onlineQuery.Input.Remove("Notes");
        var onlineRequest = new ActionRequest(Actor,
            onlineQuery.Input.ToDictionary(pair => pair.Key, pair => (object?)pair.Value), DateTime.UtcNow);
        Check(Round1Availability.FromRequest(onlineRequest).Mode == Round1InterviewMode.Online,
            "An empty LocationId is interpreted as TA-only Online availability context");
        Reject(() => new ApplyCandidateAction().Execute(onlineQuery), "AVAILABILITY_ACCEPTANCE_DEV_ONLY");
        Check(onlineQuery.ServiceOperations.Count == 0 &&
            onlineQuery.Updates == 0 && onlineQuery.Receipt == null,
            "Online availability also requires the authorized synthetic acceptance scope");
        var emptyRoomWrite = SchedulingHost("MarkRound1Scheduled");
        emptyRoomWrite.Input["LocationId"] = Guid.Empty;
        RejectAvailability(() => new ActionRequest(Actor,
            emptyRoomWrite.Input.ToDictionary(pair => pair.Key, pair => (object?)pair.Value), DateTime.UtcNow),
            "INVALID_SCHEDULE_REFERENCE");
        foreach (var promote in new[] { false, true })
        {
            var blockedSave = SchedulingHost("MarkRound1Scheduled");
            if (promote) blockedSave.ProposedRound1Schedule = ScheduleEntity(ActionRequest.ScheduleProposed);
            Reject(() => new ApplyCandidateAction().Execute(blockedSave), "AVAILABILITY_PROVIDER_UNAVAILABLE");
            Check(blockedSave.ScheduleCreates == 0 && blockedSave.ScheduleUpdates == 0 &&
                blockedSave.Updates == 0 && blockedSave.Histories == 0 && blockedSave.Receipt == null,
                "Unavailable provider blocks before any " + (promote ? "promotion" : "new schedule") + " write");
        }
        var denied = SchedulingHost(Round1Availability.CapabilitiesAction);
        denied.CandidateWriteAccess = false;
        Reject(() => new ApplyCandidateAction().Execute(denied), "NORMAL_SCHEDULE_WRITE_ACCESS_REQUIRED");
        var fabricated = SchedulingHost(Round1Availability.QueryAction);
        fabricated.Input["FreeBusy"] = "Free";
        Reject(() => new ApplyCandidateAction().Execute(fabricated), "AVAILABILITY_ACCEPTANCE_DEV_ONLY");
        var replay = SchedulingHost("MarkRound1Scheduled");
        var replayRequest = new ActionRequest(Actor,
            replay.Input.ToDictionary(pair => pair.Key, pair => (object?)pair.Value), DateTime.UtcNow);
        replay.Receipt = new Entity("os_sr_oprc", Guid.NewGuid())
        {
            ["os_sr_oprc_cand"] = new EntityReference("os_sr_cand", Candidate),
            ["os_sr_oprc_cact"] = "MarkRound1Scheduled", ["os_sr_oprc_ver"] = "1",
            ["os_sr_oprc_hash"] = replayRequest.Fingerprint,
            ["os_sr_oprc_prevstat"] = ActionRequest.Waiting, ["os_sr_oprc_newstat"] = ActionRequest.Scheduled
        };
        replay.Status = ActionRequest.Scheduled;
        new ApplyCandidateAction().Execute(replay);
        Check((string)replay.Output["ResultCode"] == "DuplicateReplay" && replay.ScheduleCreates == 0 &&
            replay.ScheduleUpdates == 0 && replay.Histories == 0,
            "Committed scheduling receipt replays without querying unavailable or expired provider evidence");

        foreach (var promote in new[] { false, true })
        {
            var manual = SchedulingHost(ActionRequest.ManualScheduleAction);
            manual.MainValues["OrganizationId"] = DevOrganization;
            manual.NormalCreatePolicyOrganizationId = DevOrganization;
            const string notes = "  Synthetic manual notes\r\n<literal text>  ";
            manual.Input["Notes"] = notes;
            var scheduleOwner = promote ? Guid.NewGuid() : Actor;
            if (promote)
            {
                manual.ProposedRound1Schedule = ScheduleEntity(ActionRequest.ScheduleProposed);
                manual.ProposedRound1Schedule["ownerid"] = new EntityReference("systemuser", scheduleOwner);
            }
            var previousId = manual.ProposedRound1Schedule?.Id;
            new ApplyCandidateAction().Execute(manual);
            Check(manual.Status == ActionRequest.Scheduled && manual.Histories == 1 &&
                manual.ScheduleCreates == (promote ? 0 : 1) && manual.ScheduleUpdates == (promote ? 1 : 0) &&
                manual.Round1Schedule!.GetAttributeValue<string>("os_sr_intv_nts") == notes &&
                (!promote || manual.Round1Schedule.Id == previousId) &&
                manual.Round1Schedule.GetAttributeValue<EntityReference>("ownerid")?.Id == scheduleOwner,
                "Explicit manual operation persists exact Notes, caller ownership and canonical " +
                (promote ? "proposed promotion" : "schedule creation"));
            Check(manual.CreatedHistory!.GetAttributeValue<string>("os_sr_csh_cact") == ActionRequest.ManualScheduleAction &&
                manual.CreatedHistory.GetAttributeValue<string>("os_sr_csh_rsn").Contains("availability not checked") &&
                manual.Receipt!.GetAttributeValue<string>("os_sr_oprc_cact") == ActionRequest.ManualScheduleAction,
                "Manual operation remains explicitly distinguishable in durable history and receipt");
            new ApplyCandidateAction().Execute(manual);
            Check((string)manual.Output["ResultCode"] == "DuplicateReplay" && manual.Histories == 1 &&
                manual.ScheduleCreates + manual.ScheduleUpdates == 1,
                "Manual replay does not duplicate a schedule, history or receipt");
            manual.Input["ActionType"] = "MarkRound1Scheduled";
            Reject(() => new ApplyCandidateAction().Execute(manual), "CORRELATION_CONFLICT");
        }
        foreach (var denial in new[] { "write", "read", "disabled", "organization", "scope", "ta", "room", "status", "time" })
        {
            var manual = SchedulingHost(ActionRequest.ManualScheduleAction);
            string error;
            switch (denial)
            {
                case "write": manual.CandidateWriteAccess = false; error = "NORMAL_SCHEDULE_WRITE_ACCESS_REQUIRED"; break;
                case "read": manual.CallerReadDeniedTables.Add("os_sr_cand"); error = "NORMAL_SCHEDULE_WRITE_ACCESS_REQUIRED"; break;
                case "disabled": manual.NormalCreatePolicyEnabled = false; error = "NORMAL_CREATE_DISABLED"; break;
                case "organization": manual.NormalCreatePolicyOrganizationId = Guid.NewGuid(); error = "NORMAL_CREATE_ORGANIZATION_REJECTED"; break;
                case "scope": manual.Input["SyntheticScopeId"] = Guid.NewGuid(); error = "MANUAL_SCHEDULE_NORMAL_CONTEXT_REQUIRED"; break;
                case "ta": manual.InactiveReferenceTable = "os_sr_ta"; error = "REFERENCE_NOT_AVAILABLE:InterviewerId"; break;
                case "room": manual.InactiveReferenceTable = "os_sr_loc"; error = "REFERENCE_NOT_AVAILABLE:LocationId"; break;
                case "status": manual.Status = ActionRequest.Answered; error = "STALE_EXPECTED_STATUS"; break;
                default: manual.Input["StartAt"] = DateTime.UtcNow.AddMinutes(-1); error = "INVALID_SCHEDULE_TIME"; break;
            }
            Reject(() => new ApplyCandidateAction().Execute(manual), error);
            Check(manual.ScheduleCreates == 0 && manual.ScheduleUpdates == 0 && manual.Updates == 0 &&
                manual.Histories == 0 && manual.Receipt == null, "Manual " + denial + " rejection occurs before writes");
        }
        foreach (var omit in new[] { false, true })
        {
            var manual = SchedulingHost(ActionRequest.ManualScheduleAction);
            manual.ProposedRound1Schedule = ScheduleEntity(ActionRequest.ScheduleProposed);
            manual.ProposedRound1Schedule["os_sr_intv_nts"] = "Existing synthetic notes";
            if (omit) manual.Input.Remove("Notes"); else manual.Input["Notes"] = " \r\n ";
            new ApplyCandidateAction().Execute(manual);
            Check(manual.Round1Schedule!.GetAttributeValue<string>("os_sr_intv_nts") ==
                (omit ? "Existing synthetic notes" : null),
                "Manual notes distinguish an omitted field from an explicitly blank value");
        }
    }

    private static void TestAvailabilityResultWriterConfiguration()
    {
            var type = typeof(Round1Availability).Assembly.GetType(
                "os_sr_cact.AvailabilityResultWriterConfiguration", throwOnError: true)!;
            var read = type.GetMethod("Read", BindingFlags.Static | BindingFlags.Public)!;
            var expectedWriter = Guid.Parse("00000000-0000-0000-0000-000000000009");
            var rotatedWriter = Guid.Parse("00000000-0000-0000-0000-000000000010");
            Guid Read(WriterSettingFixture fixture)
            {
                try { return (Guid)read.Invoke(null, new object[] { fixture.Service(), Actor })!; }
                catch (TargetInvocationException error) { throw error.InnerException ?? error; }
            }
            void Reject(WriterSettingFixture fixture, string description)
            {
                try
                {
                    Read(fixture);
                    throw new Exception("Expected AVAILABILITY_RESULT_WRITER_CONFIGURATION_REJECTED");
                }
                catch (OperationError error)
                {
                    Check(error.Message == "AVAILABILITY_RESULT_WRITER_CONFIGURATION_REJECTED", description);
                }
            }

            var valid = new WriterSettingFixture { Value = expectedWriter.ToString("D") };
            Check(Read(valid) == expectedWriter, "Only the active canonical current value resolves a writer.");
            Check(valid.Queries.Count == 2 &&
                valid.Queries[0].EntityName == "environmentvariabledefinition" &&
                valid.Queries[1].EntityName == "environmentvariablevalue",
                "Writer resolver performs two fixed environment-variable reads.");
            foreach (var query in valid.Queries)
                Check(query.TopCount == 2 && !query.ColumnSet.AllColumns,
                    "Writer resolver bounds and projects each configuration read.");

            Reject(new WriterSettingFixture { Value = expectedWriter.ToString("D"), DefinitionCount = 0 },
                "Missing writer definition rejects.");
            Reject(new WriterSettingFixture { Value = expectedWriter.ToString("D"), DefinitionCount = 2 },
                "Duplicate writer definitions reject.");
            Reject(new WriterSettingFixture { Value = expectedWriter.ToString("D"), DefinitionState = 1 },
                "Inactive writer definition rejects.");
            Reject(new WriterSettingFixture { ValueCount = 0 },
                "Missing current value rejects instead of using a definition default.");
            Reject(new WriterSettingFixture
                { ValueCount = 0, DefinitionDefaultValue = expectedWriter.ToString("D") },
                "A definition default without an active current value rejects.");
            Reject(new WriterSettingFixture { Value = expectedWriter.ToString("D"), ValueCount = 2 },
                "Duplicate current values reject.");
            Reject(new WriterSettingFixture { Value = expectedWriter.ToString("D"), ValueState = 1 },
                "Inactive current value rejects.");
            Reject(new WriterSettingFixture { Value = "not-a-guid" },
                "Malformed writer configuration rejects.");
            Reject(new WriterSettingFixture { Value = expectedWriter.ToString("D").ToUpperInvariant() },
                "Noncanonical writer GUID rejects.");
            Reject(new WriterSettingFixture { Value = Guid.Empty.ToString("D") },
                "Empty writer GUID rejects.");
            Reject(new WriterSettingFixture { Value = Actor.ToString("D") },
                "Requester cannot also be the configured writer.");
            Reject(new WriterSettingFixture { Value = expectedWriter.ToString("D"), ReadFault = true },
                "Configuration read faults reject without exposing the fault.");

            var now = new DateTime(2026, 11, 16, 1, 0, 0, DateTimeKind.Utc);
            var selection = new Round1Selection(Actor, Candidate, Guid.NewGuid(), Guid.NewGuid(),
                new DateTime(2026, 11, 16), TimeSpan.FromHours(9), TimeSpan.FromHours(17), Guid.NewGuid());
            var row = new Entity("os_sr_avq", selection.Correlation)
            {
                ["ownerid"] = new EntityReference("systemuser", Actor),
                ["createdby"] = new EntityReference("systemuser", Actor),
                ["createdon"] = now.AddMinutes(-2),
                ["modifiedby"] = new EntityReference("systemuser", expectedWriter),
                ["modifiedon"] = now,
                ["versionnumber"] = 2L,
                ["os_sr_avq_corr"] = selection.Correlation.ToString("D"),
                ["os_sr_avq_ta"] = new EntityReference("os_sr_ta", selection.Ta),
                ["os_sr_avq_loc"] = new EntityReference("os_sr_loc", selection.Room),
                ["os_sr_avq_mod"] = new OptionSetValue(100000001),
                ["os_sr_avq_strt"] = new DateTime(2026, 11, 16, 2, 0, 0, DateTimeKind.Utc),
                ["os_sr_avq_end"] = new DateTime(2026, 11, 16, 10, 0, 0, DateTimeKind.Utc),
                ["os_sr_avq_dur"] = 30,
                ["os_sr_avq_stat"] = new OptionSetValue(100000001),
                ["os_sr_avq_qat"] = now.AddMinutes(-1),
                ["os_sr_avq_exp"] = now.AddMinutes(3),
                ["os_sr_avq_dead"] = now.AddMinutes(5),
                ["os_sr_avq_slts"] =
                    "[{\"startUtc\":\"2026-11-16T02:00:00Z\",\"endUtc\":\"2026-11-16T02:30:00Z\"}]"
            };
            var queryService = Proxy<IOrganizationService>(call =>
            {
                if (call.MethodName != "RetrieveMultiple")
                    throw new InvalidOperationException("Availability reader must not write.");
                var query = (QueryExpression)call.Args[0];
                if (query.EntityName != "os_sr_avq") throw new InvalidOperationException("Unexpected query.");
                return new EntityCollection(new List<Entity> { row });
            });
            var providerType = typeof(Round1Availability).Assembly.GetType(
                "os_sr_cact.AsyncRound1AvailabilityProvider", throwOnError: true)!;
            var providerConstructor = providerType.GetConstructors(
                BindingFlags.Instance | BindingFlags.Public | BindingFlags.NonPublic).Single();
            var settings = new WriterSettingFixture { Value = expectedWriter.ToString("D") };
            var provider = (IRound1AvailabilityProvider)providerConstructor.Invoke(new object[]
            {
                queryService, Actor, (Func<IOrganizationService>)settings.Service
            });
            var startOrRead = providerType.GetMethod("StartOrRead", BindingFlags.Instance | BindingFlags.Public)!;
            var response = startOrRead.Invoke(provider, new object[] { selection, now })!;
            Check(response.GetType().GetProperty("State")!.GetValue(response)!.ToString() == "Ready",
                "StartOrRead consumes terminal evidence only when modifiedby equals the current writer.");
            Check(settings.ValueQueries == 1, "StartOrRead reads the current writer for each terminal result.");
            settings.Value = rotatedWriter.ToString("D");
            response = startOrRead.Invoke(provider, new object[] { selection, now })!;
            Check(response.GetType().GetProperty("ErrorCode")!.GetValue(response)?.ToString() ==
                "AVAILABILITY_RESULT_UNTRUSTED",
                "StartOrRead rejects old-writer evidence immediately after configuration rotation.");
            row["modifiedby"] = new EntityReference("systemuser", rotatedWriter);
            response = startOrRead.Invoke(provider, new object[] { selection, now })!;
            Check(response.GetType().GetProperty("State")!.GetValue(response)!.ToString() == "Ready",
                "A fresh result from the rotated writer is accepted without a cached fallback.");
            Check(!provider.IsOperational, "Availability remains non-operational.");
            try
            {
                provider.Query(selection, now);
                throw new Exception("Disabled provider Query must reject.");
            }
            catch (OperationError error)
            {
                Check(error.Message == "AVAILABILITY_PROVIDER_UNAVAILABLE",
                    "Query remains fail-closed and cannot enable booking.");
            }
        }

        private sealed class WriterSettingFixture
        {
            private static readonly Guid DefinitionId = Guid.Parse("00000000-0000-0000-0000-000000000011");
            public int DefinitionCount = 1, ValueCount = 1;
            public int DefinitionState, ValueState;
            public string? Value;
            public string? DefinitionDefaultValue;
            public bool ReadFault;
            public int ValueQueries;
            public List<QueryExpression> Queries = new List<QueryExpression>();

            public IOrganizationService Service() => Proxy<IOrganizationService>(call =>
            {
                if (call.MethodName != "RetrieveMultiple")
                    throw new InvalidOperationException("Only bounded configuration queries are expected.");
                if (ReadFault) throw new InvalidOperationException("SENSITIVE_SENTINEL");
                var query = (QueryExpression)call.Args[0];
                Queries.Add(query);
                Check(query.TopCount == 2 && !query.ColumnSet.AllColumns,
                    "Writer configuration query is fixed and bounded.");
                if (query.EntityName == "environmentvariabledefinition")
                {
                    Check(query.ColumnSet.Columns.SequenceEqual(new[] { "statecode" }) &&
                        query.Criteria.Conditions.Count == 1 &&
                        query.Criteria.Conditions[0].AttributeName == "schemaname" &&
                        query.Criteria.Conditions[0].Values.Contains("os_sr_avq_rwid"),
                        "Definition lookup uses only the fixed schema name and active-state projection.");
                    return new EntityCollection(Enumerable.Range(0, DefinitionCount).Select(index =>
                        new Entity(query.EntityName, index == 0 ? DefinitionId : Guid.NewGuid())
                        {
                            ["statecode"] = new OptionSetValue(DefinitionState),
                            ["defaultvalue"] = DefinitionDefaultValue
                        }).ToList());
                }
                if (query.EntityName == "environmentvariablevalue")
                {
                    ValueQueries++;
                    Check(query.ColumnSet.Columns.SequenceEqual(new[] { "statecode", "value" }) &&
                        query.Criteria.Conditions.Count == 1 &&
                        query.Criteria.Conditions[0].AttributeName == "environmentvariabledefinitionid" &&
                        query.Criteria.Conditions[0].Values.Contains(DefinitionId),
                        "Current-value lookup uses only the fixed definition ID and value/state projection.");
                    return new EntityCollection(Enumerable.Range(0, ValueCount).Select(_ =>
                        new Entity(query.EntityName, Guid.NewGuid())
                        {
                            ["statecode"] = new OptionSetValue(ValueState),
                            ["value"] = Value
                        }).ToList());
                }
                throw new InvalidOperationException("Unexpected configuration table.");
            });
        }
    }
