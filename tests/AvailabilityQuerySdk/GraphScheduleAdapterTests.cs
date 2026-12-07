using System;
using System.Collections.Generic;
using System.Linq;
using os_sr_avqg;

internal static partial class Program
{
    private static void TestGraphScheduleAdapter()
    {
        var now = Utc("2026-12-01T01:00:00Z");
        var start = Utc("2026-12-02T02:00:00Z");
        var end = Utc("2026-12-02T10:00:00Z");
        var online = Query(InterviewMode.Online, start, end, 30, locationActive: null, roomEmail: null);
        var offline = Query(InterviewMode.Onsite, start, end, 30);

        var onlineRequest = GraphScheduleAdapter.CreateRequest(online, Settings(), now);
        Equal(1, onlineRequest.Schedules.Count, "Online queries exactly the TA calendar.");
        Equal("ta@example.invalid", onlineRequest.Schedules[0], "Online uses the authorized TA reference.");
        Equal("2026-12-02T09:00:00", onlineRequest.Start, "Graph request uses Vietnam-local start.");
        Equal("2026-12-02T17:00:00", onlineRequest.End, "Graph request uses Vietnam-local end.");
        Equal(AvailabilitySettings.TimeZoneId, onlineRequest.TimeZone, "Graph request timezone is explicit.");
        Equal(15, onlineRequest.AvailabilityViewInterval, "Graph request asks for 15-minute coverage.");
        var customDurationQuery = Query(InterviewMode.Online, start, end, 50,
            locationActive: null, roomEmail: null);
        Equal(15, GraphScheduleAdapter.CreateRequest(customDurationQuery,
            Settings(durations: new[] { 50 }), now).AvailabilityViewInterval,
            "A configured whole-minute custom duration does not alter the coverage interval.");
        var offlineRequest = GraphScheduleAdapter.CreateRequest(offline, Settings(), now);
        Equal(2, offlineRequest.Schedules.Count, "Offline queries both required calendars.");
        Equal("room@example.invalid", offlineRequest.Schedules[1], "Offline includes the authorized Room reference.");

        var ownerReportedOnlineFixture = Response(
            Calendar("ta@example.invalid", new string('0', 32),
                Item("2026-12-02T09:00:00", "2026-12-02T09:15:00", "free")));
        var onlineResult = GraphScheduleAdapter.Evaluate(online, ownerReportedOnlineFixture, Settings(), now);
        Equal(QueryState.Available, onlineResult.State,
            "The sanitized owner-reported Graph shape accepts complete TA-only coverage.");
        Equal(1, onlineResult.Slots.Count, "A fully free calendar is represented as one merged window.");
        Equal(Utc("2026-12-02T02:00:00Z"), onlineResult.Slots[0].StartUtc,
            "Vietnam-local 09:00 is serialized as UTC 02:00.");
        Equal(end, onlineResult.Slots[0].EndUtc, "The merged window preserves exact coverage boundaries.");

        const string lowerDays = "\"monday\",\"tuesday\",\"wednesday\",\"thursday\",\"friday\"";
        const string pascalDays = "\"Monday\",\"Tuesday\",\"Wednesday\",\"Thursday\",\"Friday\"";
        var pascalDaysResult = GraphScheduleAdapter.Evaluate(online,
            ownerReportedOnlineFixture.Replace(lowerDays, pascalDays), Settings(), now);
        Equal(QueryState.Available, pascalDaysResult.State, "PascalCase weekday names are accepted.");
        Equal(1, pascalDaysResult.Slots.Count, "Weekday casing does not change merged availability.");
        foreach (var invalidDays in new[]
        {
            "\"Monday\",\"monday\"", "\"Monday\",\"Monday\"", "\"Monday\",\"Funday\"",
            "\" Monday\"", "null", "1"
        })
            AssertGraphFailure(online, ownerReportedOnlineFixture.Replace(lowerDays, invalidDays),
                "PROVIDER_RESPONSE_INVALID", "Invalid or duplicate weekday");

        var hourQuery = Query(InterviewMode.Online, start, end, 60,
            locationActive: null, roomEmail: null);
        var hourResult = GraphScheduleAdapter.Evaluate(hourQuery,
            Response(Calendar("ta@example.invalid", new string('0', 32))), Settings(), now);
        Equal(QueryState.Available, hourResult.State,
            "A 60-minute interview can use complete 15-minute Graph coverage.");
        Equal(1, hourResult.Slots.Count,
            "Availability windows are independent of interview duration.");
        Equal(end, hourResult.Slots[0].EndUtc,
            "The merged window retains the full free interval.");
        var hourWithBusyInterval = GraphScheduleAdapter.Evaluate(hourQuery,
            Response(Calendar("ta@example.invalid", ViewWith(5, '2'))), Settings(), now);
        Equal(2, hourWithBusyInterval.Slots.Count,
            "An uncorroborated coarse busy interval splits the free windows.");
        Equal(false, hourWithBusyInterval.Slots.Any(slot =>
                slot.StartUtc < Utc("2026-12-02T03:30:00Z") &&
                slot.EndUtc > Utc("2026-12-02T03:15:00Z")),
            "Unknown coarse coverage is never exposed as free.");

        var fortyFiveMinuteQuery = Query(InterviewMode.Online, start, end, 45,
            locationActive: null, roomEmail: null);
        var fortyFiveMinuteResult = GraphScheduleAdapter.Evaluate(fortyFiveMinuteQuery,
            Response(Calendar("ta@example.invalid", new string('0', 32))), Settings(), now);
        Equal(QueryState.Available, fortyFiveMinuteResult.State,
            "A 45-minute interview is supported by three complete quarter-hour intervals.");
        Equal(1, fortyFiveMinuteResult.Slots.Count,
            "A 45-minute duration does not fragment the reported free window.");
        Equal(end, fortyFiveMinuteResult.Slots[0].EndUtc,
            "The available window ends exactly at the 17:00 local boundary.");
        var exactMinuteQuery = Query(InterviewMode.Online, start, end, 50,
            locationActive: null, roomEmail: null);
        var exactMinuteResult = GraphScheduleAdapter.Evaluate(exactMinuteQuery,
            Response(Calendar("ta@example.invalid", new string('2', 3) + new string('0', 29),
                Item("2026-12-02T09:07:00", "2026-12-02T09:43:00", "busy"))),
            Settings(durations: new[] { 50 }), now);
        Equal(QueryState.Available, exactMinuteResult.State,
            "A configured 50-minute duration accepts minute-precise scheduleItems.");
        var exactBusy = exactMinuteResult.Calendars.Single().Intervals
            .Single(interval => interval.State == "Busy");
        Equal(Utc("2026-12-02T02:07:00Z"), exactBusy.StartUtc,
            "Detailed Busy starts at the exact Graph minute, not a coverage boundary.");
        Equal(Utc("2026-12-02T02:43:00Z"), exactBusy.EndUtc,
            "Detailed Busy ends at the exact Graph minute, not a coverage boundary.");
        Equal(Utc("2026-12-02T02:43:00Z"), exactMinuteResult.Calendars.Single().Intervals
            .Single(interval => interval.State == "Free" &&
                interval.StartUtc == Utc("2026-12-02T02:43:00Z")).StartUtc,
            "A detailed Free interval resumes at the exact busy end minute.");
        var partialBusyItem = GraphScheduleAdapter.Evaluate(fortyFiveMinuteQuery,
            Response(Calendar("ta@example.invalid", new string('0', 32),
                Item("2026-12-02T09:45:00", "2026-12-02T10:00:00", "busy"))), Settings(), now);
        Equal(false, partialBusyItem.Slots.Any(slot =>
                slot.StartUtc < Utc("2026-12-02T03:00:00Z") &&
                slot.EndUtc > Utc("2026-12-02T02:45:00Z")),
            "The exact busy schedule-item interval is excluded from free windows.");

        var intersection = GraphScheduleAdapter.Evaluate(offline,
            Response(Calendar("room@example.invalid", ViewWith(4, '2'),
                Item("2026-12-02T10:00:00", "2026-12-02T10:15:00", "busy")),
                Calendar("ta@example.invalid", ViewWith(1, '4'),
                    Item("2026-12-02T09:30:00", "2026-12-02T10:00:00", "workingElsewhere"))),
            Settings(), now);
        Equal(QueryState.Available, intersection.State,
            "Offline returns slots only when both requested calendars are strictly free.");
        Equal(2, intersection.Slots.Count, "Busy, Unknown and Working Elsewhere intervals split windows.");
        Equal(false, intersection.Slots.Any(slot => slot.StartUtc <= Utc("2026-12-02T02:30:00Z") &&
                slot.EndUtc > Utc("2026-12-02T02:30:00Z")),
            "Working Elsewhere is not classified as Free.");
        Equal(false, intersection.Slots.Any(slot => slot.StartUtc <= Utc("2026-12-02T03:00:00Z") &&
                slot.EndUtc > Utc("2026-12-02T03:00:00Z")),
            "A busy Room interval is not classified as Free.");
        var reversedCalendars = GraphScheduleAdapter.Evaluate(offline,
            Response(Calendar("room@example.invalid", new string('0', 32),
                    Item("2026-12-02T10:00:00", "2026-12-02T10:15:00", "busy")),
                Calendar("ta@example.invalid", new string('0', 32),
                    Item("2026-12-02T09:00:00", "2026-12-02T09:15:00", "busy"))),
            Settings(), now);
        Equal("TA", reversedCalendars.Calendars[0].Role,
            "Graph response order does not change the TA calendar mapping.");
        Equal(start, reversedCalendars.Calendars[0].Intervals
            .Single(interval => interval.State == "Busy").StartUtc,
            "TA detail remains associated with the requested TA identity.");
        Equal("Room", reversedCalendars.Calendars[1].Role,
            "Graph response order does not change the Room calendar mapping.");
        Equal(Utc("2026-12-02T03:00:00Z"), reversedCalendars.Calendars[1].Intervals
            .Single(interval => interval.State == "Busy").StartUtc,
            "Room detail remains associated with the requested Room identity.");

        foreach (var status in new[] { "tentative", "busy", "oof", "workingElsewhere", "unknown" })
        {
            var result = GraphScheduleAdapter.Evaluate(online,
                Response(Calendar("ta@example.invalid", new string('0', 32),
                    Item("2026-12-02T09:00:00", "2026-12-02T09:15:00", status))),
                Settings(), now);
            Equal(false, result.Slots.Any(slot => slot.StartUtc <= Utc("2026-12-02T02:00:00Z") &&
                    slot.EndUtc > Utc("2026-12-02T02:00:00Z")),
                status + " schedule item never establishes strict Free.");
        }

        AssertGraphFailure(online, Response(), "PROVIDER_RESPONSE_INVALID", "Missing calendar coverage");
        AssertGraphFailure(offline,
            Response(Calendar("ta@example.invalid", new string('0', 32))),
            "PROVIDER_RESPONSE_INVALID", "Partial Offline calendar coverage");
        AssertGraphFailure(online,
            Response(Calendar("other@example.invalid", new string('0', 32))),
            "PROVIDER_RESPONSE_INVALID", "Calendar identity mismatch");
        AssertGraphFailure(online,
            Response(Calendar("ta@example.invalid", new string('0', 31))),
            "PROVIDER_RESPONSE_INVALID", "Missing quarter-hour interval coverage");
        AssertGraphFailure(online,
            Response(Calendar("ta@example.invalid", new string('0', 33))),
            "PROVIDER_RESPONSE_INVALID", "Extra quarter-hour interval coverage");
        AssertGraphFailure(online,
            Response(Calendar("ta@example.invalid", new string('0', 32)),
                Calendar("ta@example.invalid", new string('0', 32))),
            "PROVIDER_RESPONSE_INVALID", "Duplicate calendar identity");
        AssertGraphFailure(offline,
            Response(Calendar("ta@example.invalid", new string('0', 32)),
                Calendar("ta@example.invalid", new string('0', 32))),
            "PROVIDER_RESPONSE_INVALID", "Duplicate required calendar identity");
        AssertGraphFailure(online,
            Response(Calendar("ta@example.invalid", new string('0', 32)),
                Calendar("other@example.invalid", new string('0', 32))),
            "PROVIDER_RESPONSE_INVALID", "Extra calendar identity");
        AssertGraphFailure(online,
            Response(Calendar("ta@example.invalid", new string('5', 32))),
            "PROVIDER_RESPONSE_INVALID", "Unknown availabilityView code");
        AssertGraphFailure(online,
            Response(Calendar("ta@example.invalid", new string('0', 32), timeZone: "UTC")),
            "PROVIDER_TIMEZONE_UNSUPPORTED", "Mismatched calendar response timezone");
        AssertGraphFailure(online,
            Response(Calendar("ta@example.invalid", new string('0', 32),
                Item("2026-12-02T09:00:00", "2026-12-02T09:30:00", "maybe"))),
            "PROVIDER_RESPONSE_INVALID", "Unknown schedule item status");
        AssertGraphFailure(online,
            Response(Calendar("ta@example.invalid", new string('0', 32),
                Item("2026-12-02T09:00:00", "2026-12-02T09:30:00", "busy",
                    "Pacific Standard Time"))),
            "PROVIDER_TIMEZONE_UNSUPPORTED", "Unapproved schedule-item timezone");
        foreach (var suffix in new[] { "Z", ".0000000Z" })
            AssertGraphFailure(online,
                Response(Calendar("ta@example.invalid", new string('0', 32),
                    Item("2026-12-02T09:00:00" + suffix, "2026-12-02T09:15:00" + suffix, "busy"))),
                "PROVIDER_RESPONSE_INVALID", "UTC timestamp with conflicting local timezone");
        AssertGraphFailure(online,
            Response(Calendar("ta@example.invalid", new string('0', 32),
                Item("2026-12-02T09:00:00", "2026-12-02T09:15:00Z", "busy"))),
            "PROVIDER_RESPONSE_INVALID", "Conflicting UTC suffix on end only");
        var utcBusy = GraphScheduleAdapter.Evaluate(online,
            Response(Calendar("ta@example.invalid", new string('0', 32),
                Item("2026-12-02T09:00:00Z", "2026-12-02T09:15:00Z", "busy", "UTC"))),
            Settings(), now);
        Equal(QueryState.Available, utcBusy.State, "UTC schedule item with matching timezone is accepted.");
        Equal(false, utcBusy.Slots.Any(slot => slot.StartUtc == Utc("2026-12-02T09:00:00Z")),
            "UTC busy interval excludes its actual overlap.");

        var weekend = Query(InterviewMode.Online, Utc("2026-12-05T02:00:00Z"),
            Utc("2026-12-05T10:00:00Z"), 30, locationActive: null, roomEmail: null);
        ThrowsCategory(() => GraphScheduleAdapter.CreateRequest(weekend, Settings(), now),
            "INVALID_REQUEST", "Weekends do not produce Graph availability requests.");
        var wrongWindow = Query(InterviewMode.Online, start.AddMinutes(30), end, 30,
            locationActive: null, roomEmail: null);
        ThrowsCategory(() => GraphScheduleAdapter.CreateRequest(wrongWindow, Settings(), now),
            "INVALID_REQUEST", "Graph coverage must be exactly 09:00–17:00.");
        var invalidDuration = Query(InterviewMode.Online, start, end, 44,
            locationActive: null, roomEmail: null);
        ThrowsCategory(() => GraphScheduleAdapter.CreateRequest(invalidDuration, Settings(), now),
            "INVALID_REQUEST", "Durations absent from the verified configuration fail closed.");
        Equal("INVALID_REQUEST", GraphScheduleAdapter.Evaluate(online, ownerReportedOnlineFixture, Settings(),
            Utc("2026-12-03T00:00:00Z")).Error,
            "Expired request windows fail validation instead of producing stale results.");
        Equal("PROVIDER_PERMISSION", AvailabilityRules.ProviderFailure(403).Error,
            "Provider permission errors remain explicit and sanitized.");
    }

    private static void TestGraphResultHandoff()
    {
        var serializer = new BridgeJsonSerializer();
        var onlineQuery = Query(InterviewMode.Online, Start, End, 30,
            locationActive: null, roomEmail: null);
        var response = Response(Calendar("ta@example.invalid", new string('0', 32)));
        var envelope = new
        {
            operation = "Complete",
            caller = "writer",
            now = Now.ToString("o"),
            settings = ConfigurationSource().ToDictionary(pair => pair.Key, pair => pair.Value),
            query = new Dictionary<string, object>
            {
                ["os_sr_avqid"] = BridgeQueryId.ToString("D"),
                ["@odata.etag"] = "W/\"1\"",
                ["_ownerid_value"] = BsoUser.ToString("D"),
                ["_createdby_value"] = BsoUser.ToString("D"),
                ["os_sr_avq_corr"] = BridgeQueryId.ToString("D"),
                ["os_sr_avq_cat"] = Now.AddMinutes(-1).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'"),
                ["os_sr_avq_dead"] = Now.AddMinutes(11).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'"),
                ["os_sr_avq_stat"] = (int)QueryState.Pending,
                ["_os_sr_avq_ta_value"] = BsoUser.ToString("D"),
                ["os_sr_avq_mod"] = (int)InterviewMode.Online,
                ["os_sr_avq_strt"] = Start.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'"),
                ["os_sr_avq_end"] = End.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'"),
                ["os_sr_avq_dur"] = 30
            },
            payload = new Dictionary<string, object>
            {
                ["QueryId"] = BridgeQueryId.ToString("D"),
                ["ExpectedRowVersion"] = "W/\"1\"",
                ["CorrelationId"] = BridgeQueryId.ToString("D"),
                ["TerminalStatus"] = (int)QueryState.Failed,
                ["SlotsJson"] = "[]",
                ["ReasonCode"] = "",
                ["ErrorCode"] = "PROVIDER_UNAVAILABLE",
                ["QueriedAt"] = Now.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'"),
                ["ExpiresAt"] = Now.AddMinutes(10).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'"),
                ["ProviderResponse"] = response
            },
            references = new
            {
                ta = new { id = BsoUser.ToString("D"), statecode = 0, email = "ta@example.invalid" }
            }
        };
        var output = BridgeObject(serializer.DeserializeObject(CalendarBridge(
            serializer.Serialize(envelope), out var exit)));
        Equal(0, exit, "Graph result handoff runs without a network or write service.");
        Equal(true, output["accepted"], "Graph result passes the existing scoped, conditional handoff.");
        Equal(1, output["conditionalWrites"], "Graph result uses exactly one conditional write.");
        Equal("Applied", output["resultCode"], "Graph result reports Applied only after the guarded write.");
        var row = BridgeObject(output["row"]);
        Equal((int)QueryState.Available, row["os_sr_avq_stat"],
            "The result API derives availability from the raw Graph response, not Flow-supplied slots.");
        var onlineEvidence = AvailabilityEvidenceJson.ValidateCanonical(
            (string)row["os_sr_avq_slts"], onlineQuery, Settings());
        Equal(1, onlineEvidence.Slots.Count,
            "The result API persists the full merged free window.");
        Equal(false, row.ContainsKey("ProviderResponse"),
            "The raw provider response is never persisted to the request row.");
        envelope.payload["ProviderResponse"] = Response(Calendar("ta@example.invalid", new string('0', 32),
            Item("2026-12-02T09:00:00Z", "2026-12-02T09:15:00Z", "busy")));
        output = BridgeObject(serializer.DeserializeObject(CalendarBridge(
            serializer.Serialize(envelope), out exit)));
        Equal(0, exit, "Contradictory timestamp handoff completes without network access.");
        row = BridgeObject(output["row"]);
        Equal((int)QueryState.Failed, row["os_sr_avq_stat"],
            "Conflicting UTC and local time zone fails closed in the completion handler.");
        Equal(false, ((string)row["os_sr_avq_slts"]).Contains("\"windows\":["),
            "Conflicting timestamps never persist available windows.");
    }

    private static string Response(params string[] calendars) =>
        "{\"value\":[" + string.Join(",", calendars) + "]}";

    private static string Calendar(string address, string view, string? item = null,
        string timeZone = "SE Asia Standard Time")
    {
        var items = item == null ? "" : item;
        return "{\"scheduleId\":\"" + address + "\",\"availabilityView\":\"" + view +
            "\",\"scheduleItems\":[" + items + "],\"workingHours\":{\"timeZone\":{\"name\":\"" +
            timeZone + "\"},\"daysOfWeek\":[\"monday\",\"tuesday\",\"wednesday\",\"thursday\",\"friday\"]," +
            "\"startTime\":\"09:00:00\",\"endTime\":\"17:00:00\"}}";
    }

    private static string Item(string start, string end, string status, string timeZone = "SE Asia Standard Time") =>
        "{\"start\":{\"dateTime\":\"" + start + "\",\"timeZone\":\"" + timeZone +
        "\"},\"end\":{\"dateTime\":\"" + end + "\",\"timeZone\":\"" + timeZone +
        "\"},\"status\":\"" + status + "\"}";

    private static string ViewWith(int index, char value) =>
        new string('0', index) + value + new string('0', 31 - index);

    private static void AssertGraphFailure(AvailabilityQuery query, string response,
        string error, string description)
    {
        var result = GraphScheduleAdapter.Evaluate(query, response, Settings(),
            Utc("2026-12-01T01:00:00Z"));
        Equal(QueryState.Failed, result.State, description);
        Equal(error, result.Error, description + " has the expected safe failure.");
        Equal(0, result.Slots.Count, description + " never returns partial slots.");
    }
}
