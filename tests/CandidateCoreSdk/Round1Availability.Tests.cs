using System;
using System.Collections.Generic;
using System.Linq;
using System.Reflection;
using Microsoft.Xrm.Sdk;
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
        Check(result.Slots.Count == 1 && result.Slots[0].StartUtc.Hour == 2 &&
            result.Slots[0].EndUtc.Hour == 10 &&
            result.Slots[0].EndUtc - result.Slots[0].StartUtc == TimeSpan.FromHours(8) &&
            result.Slots[0].EvidenceCorrelation == selection.Correlation,
            "32 adjacent provider coverage intervals merge into one bound common-free window");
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
        Check(onlineResult.Slots.Count == 1 && onlineResult.Slots[0].StartUtc.Hour == 2 &&
            onlineResult.Slots[0].EndUtc.Hour == 10 &&
            onlineResult.Calendars[0].Intervals.Count == 32 &&
            onlineResult.ToJson().Contains("\"interviewType\":\"Online\"") &&
            onlineResult.ToJson().Contains("\"timeZone\":\"SE Asia Standard Time\"") &&
            onlineResult.ToJson().Contains("\"role\":\"TA\"") &&
            !onlineResult.ToJson().Contains("\"role\":\"Room\""),
            "Online uses complete TA evidence alone and retains detailed coverage intervals");
        var partialResult = Round1Availability.Calculate(online,
            new Round1ProviderEvidence(online, Guid.NewGuid(), null, free.Ta,
                Round1CoverageStatus.Partial, Round1ProviderStatus.SuggestionsOnly), now);
        Check(partialResult.CoverageStatus == Round1CoverageStatus.Partial &&
            partialResult.ProviderStatus == Round1ProviderStatus.SuggestionsOnly &&
            partialResult.Slots.Count == 0 &&
            partialResult.Calendars[0].Intervals.All(interval => interval.State == Round1BusyState.Unknown) &&
            partialResult.ToJson().Contains("\"coverageStatus\":\"Partial\"") &&
            partialResult.ToJson().Contains("\"providerStatus\":\"SuggestionsOnly\""),
            "Partial suggestions never become free or selectable availability");
        var handoffType = typeof(Round1Availability).Assembly.GetType(
            "os_sr_cact.AsyncRound1AvailabilityProvider", throwOnError: true)!;
        var handoffVerifier = handoffType.GetMethod("TrustedResultHandoffVerified",
            BindingFlags.Static | BindingFlags.NonPublic)!;
        var authorizationType = typeof(Round1Availability).Assembly.GetType(
            "os_sr_cact.NormalBusinessAuthorization", throwOnError: true)!;
        var policyParser = authorizationType.GetMethod("ParsePolicyValue",
            BindingFlags.Static | BindingFlags.NonPublic)!;
        var resultWriter = Guid.NewGuid();
        var v2Policy = policyParser.Invoke(null, new object[]
        {
            "v2|enabled=true|organizationId=" + Organization.ToString("D") +
            "|firstActor=" + Actor.ToString("D") + "|secondActor=" + SecondBusinessActor.ToString("D")
        })!;
        var v3Policy = policyParser.Invoke(null, new object[]
        {
            "v3|enabled=true|organizationId=" + Organization.ToString("D") +
            "|firstActor=" + Actor.ToString("D") + "|secondActor=" + SecondBusinessActor.ToString("D") +
            "|providerOperational=true|resultWriterUserId=" + resultWriter.ToString("D")
        })!;
        var v2Provider = v2Policy.GetType().GetProperty("AvailabilityProvider")!.GetValue(v2Policy)!;
        var v3Provider = v3Policy.GetType().GetProperty("AvailabilityProvider")!.GetValue(v3Policy)!;
        Check(!(bool)v2Provider.GetType().GetProperty("IsOperational")!.GetValue(v2Provider)! &&
            (bool)v3Provider.GetType().GetProperty("IsOperational")!.GetValue(v3Provider)! &&
            (Guid)v3Provider.GetType().GetProperty("ResultWriterUserId")!.GetValue(v3Provider)! == resultWriter,
            "Legacy NORMAL configuration stays provider-off; v3 requires an explicit operational flag and writer");
        bool Trusted(Entity row) => (bool)handoffVerifier.Invoke(null,
            new object[] { row, Actor, resultWriter, now })!;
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
        Check(Trusted(trustedResult), "Only the configured result writer after requester creation proves terminal handoff.");
        trustedResult["modifiedby"] = new EntityReference("systemuser", Guid.NewGuid());
        Check(!Trusted(trustedResult), "A different non-requester cannot impersonate the configured result writer.");
        trustedResult["modifiedby"] = new EntityReference("systemuser", Actor);
        Check(!Trusted(trustedResult), "Requester cannot be the result writer.");
        trustedResult["modifiedby"] = new EntityReference("systemuser", Guid.NewGuid());
        trustedResult["modifiedonbehalfby"] = new EntityReference("systemuser", Guid.NewGuid());
        Check(!Trusted(trustedResult), "Impersonated result writes fail handoff validation.");
        var ta = free.Ta!;
        foreach (var unavailable in new[] { Round1BusyState.Busy, Round1BusyState.Unknown })
        {
            var intervals = ta.Intervals.Select((interval, index) => index == 0
                ? new Round1ProviderInterval(interval.Start, interval.End, unavailable) : interval);
            var blockedTa = new Round1ResourceEvidence(online.Ta, online.Correlation,
                ta.ObservedAt, ta.ExpiresAt, ta.Start, ta.End, true, intervals);
            var blockedResult = Round1Availability.Calculate(online, OnlineEvidence(blockedTa), now);
            Check(blockedResult.Slots.Count == 1 &&
                blockedResult.Calendars[0].Intervals[0].State == unavailable &&
                blockedResult.ToJson().Contains("\"state\":\"" +
                    (unavailable == Round1BusyState.Busy ? "Busy" : "Unknown") + "\""),
                "Online excludes TA " + unavailable + " from common free windows");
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
            Round1BusyState.OutOfOffice, Round1BusyState.Unknown })
        {
            var blocked = FreeEvidence(selection, now, unavailable);
            Check(Round1Availability.Calculate(selection, blocked, now).Slots.Count == 1,
                "An unavailable detailed interval does not split unrelated common-free time: " + unavailable);
            var taBlocked = new Round1ProviderEvidence(selection, Guid.NewGuid(), free.Room,
                new Round1ResourceEvidence(selection.Ta, selection.Correlation, now, now.AddMinutes(1),
                    free.Ta!.Start, free.Ta.End, true, blocked.Room!.Intervals),
                Round1CoverageStatus.Complete, Round1ProviderStatus.VerifiedFreeBusy);
            Check(Round1Availability.Calculate(selection, taBlocked, now).Slots.Count == 1,
                "The common-free windows independently honor TA " + unavailable);
        }
        RejectAvailability(() => Round1Availability.Calculate(selection,
            FreeEvidence(selection, now, (Round1BusyState)99), now),
            "AVAILABILITY_EVIDENCE_INCOMPLETE");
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
        Check(Round1Availability.Calculate(selection, FreeEvidence(selection, lateNow), lateNow).Slots.Count == 1,
            "Merged evidence preserves the provider's full free-window boundaries.");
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
        string OperationalPolicy(Guid resultWriter) =>
            "v3|enabled=true|organizationId=" + Organization.ToString("D") +
            "|firstActor=" + Actor.ToString("D") + "|secondActor=" + SecondBusinessActor.ToString("D") +
            "|providerOperational=true|resultWriterUserId=" + resultWriter.ToString("D");
        var capability = SchedulingHost(Round1Availability.CapabilitiesAction);
        new ApplyCandidateAction().Execute(capability);
        Check((string)capability.Output["ResultCode"] == "AvailabilityRead" &&
            (string)capability.Output["ScopedData"] ==
                "{\"schemaVersion\":1,\"providerOperational\":false,\"manualSchedulingOperational\":true,\"availabilityRequestEnabled\":false}" &&
            capability.Updates == 0 && capability.Receipt == null,
            "Provider-off NORMAL capability preserves manual scheduling and disables availability requests");
        var query = SchedulingHost(Round1Availability.QueryAction);
        query.CandidateWriteAccess = false;
        query.CandidateOwnerId = Guid.NewGuid();
        new ApplyCandidateAction().Execute(query);
        Check((string)query.Output["ResultCode"] == "AvailabilityRead" &&
            ((string)query.Output["ScopedData"]).Contains("\"state\":\"Failed\"") &&
            ((string)query.Output["ScopedData"]).Contains("\"errorCode\":\"AVAILABILITY_PROVIDER_UNAVAILABLE\"") &&
            query.AvailabilityQueryCreates == 0 && query.Updates == 0 &&
            query.ScheduleCreates == 0 && query.ScheduleUpdates == 0 && query.Receipt == null,
            "Provider-off NORMAL availability fails closed without creating an AVQ request");
        var onlineQuery = SchedulingHost(Round1Availability.QueryAction);
        onlineQuery.Input["LocationId"] = Guid.Empty;
        onlineQuery.Input.Remove("Notes");
        onlineQuery.NormalPolicyValue = OperationalPolicy(Guid.NewGuid());
        var onlineRequest = new ActionRequest(Actor,
            onlineQuery.Input.ToDictionary(pair => pair.Key, pair => (object?)pair.Value), DateTime.UtcNow);
        Check(Round1Availability.FromRequest(onlineRequest).Mode == Round1InterviewMode.Online,
            "An empty LocationId is interpreted as TA-only Online availability context");
        new ApplyCandidateAction().Execute(onlineQuery);
        Check(onlineQuery.AvailabilityQueryCreates == 1 && onlineQuery.Updates == 0 &&
            onlineQuery.ScheduleCreates == 0 && onlineQuery.Receipt == null,
            "NORMAL Online availability uses the same read-only TA-only request path");
        var devQuery = SchedulingHost(Round1Availability.QueryAction);
        devQuery.MainValues["OrganizationId"] = DevOrganization;
        devQuery.NormalCreatePolicyOrganizationId = DevOrganization;
        Reject(() => new ApplyCandidateAction().Execute(devQuery), "AVAILABILITY_SYNTHETIC_SCOPE_REQUIRED");
        Check(devQuery.AvailabilityQueryCreates == 0 && devQuery.Updates == 0 &&
            devQuery.ScheduleCreates == 0 && devQuery.Receipt == null,
            "Unscoped DEV availability remains blocked before any AVQ or Candidate access");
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
        denied.CandidateOwnerId = Guid.NewGuid();
        Reject(() => new ApplyCandidateAction().Execute(denied), "NORMAL_BUSINESS_RECORD_ACCESS_REQUIRED");
        var fabricated = SchedulingHost(Round1Availability.QueryAction);
        fabricated.Input["FreeBusy"] = "Free";
        Reject(() => new ApplyCandidateAction().Execute(fabricated), "UNEXPECTED_INPUT:SDK_ADAPTER:OTHER");
        Check(fabricated.AvailabilityQueryCreates == 0 && fabricated.Updates == 0 &&
            fabricated.ScheduleCreates == 0 && fabricated.Receipt == null,
            "Browser-supplied availability is rejected before AVQ or business writes");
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
                case "write": manual.CandidateWriteAccess = false; manual.CandidateOwnerId = Guid.NewGuid(); error = "NORMAL_BUSINESS_RECORD_ACCESS_REQUIRED"; break;
                case "read": manual.CallerReadDeniedTables.Add("os_sr_cand"); error = "NORMAL_BUSINESS_RECORD_ACCESS_REQUIRED"; break;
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
}
