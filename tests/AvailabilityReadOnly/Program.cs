using BsoRs.AvailabilityReadOnly;
using os_sr_avqg;

var count = 0;
void Check(bool condition, string description)
{
    count++;
    if (!condition) throw new Exception(description);
}
var now = new DateTime(2026, 12, 1, 1, 0, 0, DateTimeKind.Utc);
var start = new DateTime(2026, 12, 2, 2, 0, 0, DateTimeKind.Utc);
var end = start.AddHours(8);
var settings = new AvailabilitySettings(
    new[] { "example.invalid" }, new[] { 30, 45 },
    new Dictionary<DayOfWeek, DailyBusinessHours>
    {
        [DayOfWeek.Wednesday] = new(TimeSpan.FromHours(9), TimeSpan.FromHours(17))
    }, 0, 30, 10, Guid.Parse("11111111-1111-1111-1111-111111111111"), 50);
AvailabilityQuery Query(InterviewMode mode, int duration = 30) =>
    new(mode, start, end, duration, true, "ta@example.invalid",
        mode == InterviewMode.Onsite ? true : null,
        mode == InterviewMode.Onsite ? "room@example.invalid" : null);
string Calendar(string address, string view) =>
    "{\"scheduleId\":\"" + address + "\",\"availabilityView\":\"" + view +
    "\",\"scheduleItems\":[],\"workingHours\":{\"timeZone\":{\"name\":\"SE Asia Standard Time\"}}}";
string Response(params string[] calendars) => "{\"value\":[" + string.Join(",", calendars) + "]}";
var free = new string('0', 32);
var busy = new string('2', 32);
var online = Query(InterviewMode.Online);
var onsite = Query(InterviewMode.Onsite, 45);
var request = ReadOnlyAvailability.CreateRequest(online, settings, now);
Check(request.Schedules.Count == 1 && request.Schedules[0] == "ta@example.invalid", "Online request");
Check(ReadOnlyAvailability.CreateRequest(onsite, settings, now).Schedules.Count == 2, "Onsite request");
var onlinePreview = ReadOnlyAvailability.CalculatePreview(online, Response(Calendar("ta@example.invalid", free)), settings, now);
Check(onlinePreview.Result.State == QueryState.Available && onlinePreview.Result.Slots.Count == 31, "Online free slots");
Check(onlinePreview.Result.Slots[0].StartUtc == start && onlinePreview.Result.Slots[0].EndUtc == start.AddMinutes(30), "Online slot boundaries");
Check(!onlinePreview.IsVerified, "Caller data is untrusted");
var onsitePreview = ReadOnlyAvailability.CalculatePreview(onsite, Response(
    Calendar("ta@example.invalid", free), Calendar("room@example.invalid", free)), settings, now);
Check(onsitePreview.Result.State == QueryState.Available && onsitePreview.Result.Slots.Count == 30, "Onsite full-duration intersection");
Check(!onsitePreview.IsVerified, "Onsite preview is untrusted");
var blocked = ReadOnlyAvailability.CalculatePreview(onsite, Response(
    Calendar("ta@example.invalid", free), Calendar("room@example.invalid", busy)), settings, now);
Check(blocked.Result.State == QueryState.NoSlots && blocked.Result.Slots.Count == 0, "Busy room excludes slots");
var oneBusyInterval = free.Substring(0, 4) + "2" + free.Substring(5);
var partial = ReadOnlyAvailability.CalculatePreview(onsite, Response(
    Calendar("ta@example.invalid", free), Calendar("room@example.invalid", oneBusyInterval)), settings, now);
Check(partial.Result.State == QueryState.Available && partial.Result.Slots.Count == 27,
    "Busy quarter-hour excludes all overlapping 45-minute slots");
Check(!partial.Result.Slots.Any(slot => slot.StartUtc <= start.AddHours(1) &&
    slot.EndUtc > start.AddHours(1)), "No returned slot overlaps busy interval");
var unknownInterval = free.Substring(0, 4) + "4" + free.Substring(5);
var unknown = ReadOnlyAvailability.CalculatePreview(onsite, Response(
    Calendar("ta@example.invalid", free), Calendar("room@example.invalid", unknownInterval)), settings, now);
Check(unknown.Result.Slots.Count == 27, "Working elsewhere is not free");
var busyItem = Calendar("ta@example.invalid", free).Replace("\"scheduleItems\":[]",
    "\"scheduleItems\":[{\"start\":{\"dateTime\":\"2026-12-02T09:00:00\",\"timeZone\":\"SE Asia Standard Time\"}," +
    "\"end\":{\"dateTime\":\"2026-12-02T09:15:00\",\"timeZone\":\"SE Asia Standard Time\"},\"status\":\"busy\"}]");
var itemPreview = ReadOnlyAvailability.CalculatePreview(online, Response(busyItem), settings, now);
Check(itemPreview.Result.Slots.Count == 30 && itemPreview.Result.Slots[0].StartUtc == start.AddMinutes(15),
    "A busy schedule item overrides the free view");
var withContext = Response(Calendar("ta@example.invalid", free)).Replace("{\"value\":",
    "{\"@odata.context\":\"https://graph.example.invalid/v1.0/$metadata#Collection(scheduleInformation)\",\"value\":");
var contextPreview = ReadOnlyAvailability.CalculatePreview(online, withContext, settings, now);
Check(contextPreview.Result.State == QueryState.Available && contextPreview.Result.Slots.Count == 31,
    "Valid optional OData context does not alter calculation");
Check(!contextPreview.IsVerified && ReadOnlyAvailability.VerifiedResult().State == QueryState.Failed,
    "OData context is not evidence of provider origin");
string WorkingHours(string fields) => withContext.Replace("\"workingHours\":{\"timeZone\":",
    "\"workingHours\":{" + fields + "\"timeZone\":");
foreach (var fields in new[]
{
    "\"daysOfWeek\":[\"monday\",\"wednesday\",\"friday\"],\"startTime\":\"08:00:00.0000000\",\"endTime\":\"17:00:00.0000000\",",
    "\"daysOfWeek\":[\"Sunday\",\"Monday\",\"Tuesday\",\"Wednesday\",\"Thursday\",\"Friday\",\"Saturday\"],",
    "\"daysOfWeek\":[\"MONDAY\",\"tUeSdAy\"],",
    "\"daysOfWeek\":[],\"startTime\":\"00:00\",\"endTime\":\"23:59:60.123456789012\","
})
{
    var validHours = ReadOnlyAvailability.CalculatePreview(online, WorkingHours(fields), settings, now);
    Check(validHours.Result.State == QueryState.Available && validHours.Result.Slots.Count == 31 &&
        !validHours.IsVerified, "Valid workingHours fields remain an untrusted preview");
}
foreach (var fields in new[]
{
    "\"daysOfWeek\":null,",
    "\"daysOfWeek\":\"monday\",",
    "\"daysOfWeek\":[1],",
    "\"daysOfWeek\":[\"monday\",\"monday\"],",
    "\"daysOfWeek\":[\"monday\",\"Monday\"],",
    "\"daysOfWeek\":[\"notaday\"],",
    "\"daysOfWeek\":[\" Monday\"],",
    "\"daysOfWeek\":[\"monday\"],\"daysOfWeek\":[\"tuesday\"],",
    "\"startTime\":null,",
    "\"startTime\":123,",
    "\"startTime\":\"24:00:00\",",
    "\"startTime\":\"09:60:00\",",
    "\"startTime\":\"09:00:61\",",
    "\"startTime\":\"09:00:00.\",",
    "\"startTime\":\"09:00:00.1234567890123\",",
    "\"startTime\":\"09:00Z\",",
    "\"startTime\":\"09:00\",\"startTime\":\"10:00\",",
    "\"endTime\":{},",
    "\"endTime\":\"17:00:00+07:00\",",
    "\"unexpected\":true,"
})
{
    var invalidHours = ReadOnlyAvailability.CalculatePreview(online, WorkingHours(fields), settings, now);
    Check(invalidHours.Result.State == QueryState.Failed && invalidHours.Result.Error == "PROVIDER_RESPONSE_INVALID" &&
        invalidHours.Result.Slots.Count == 0 && !invalidHours.IsVerified, "Invalid workingHours fails closed");
}
string BusyItem(string from, string to) =>
    Calendar("ta@example.invalid", free).Replace("\"scheduleItems\":[]",
        "\"scheduleItems\":[{\"start\":{\"dateTime\":\"" + from + "\",\"timeZone\":\"SE Asia Standard Time\"}," +
        "\"end\":{\"dateTime\":\"" + to + "\",\"timeZone\":\"SE Asia Standard Time\"},\"status\":\"busy\"}]");
var leading = ReadOnlyAvailability.CalculatePreview(online,
    Response(BusyItem("2026-12-02T08:45:00", "2026-12-02T09:15:00")), settings, now);
Check(leading.Result.State == QueryState.Available && leading.Result.Slots.Count == 30 &&
    leading.Result.Slots[0].StartUtc == start.AddMinutes(15), "Leading overlapping busy item excludes its overlap");
var trailing = ReadOnlyAvailability.CalculatePreview(online,
    Response(BusyItem("2026-12-02T16:45:00", "2026-12-02T17:15:00")), settings, now);
Check(trailing.Result.State == QueryState.Available && trailing.Result.Slots.Count == 30 &&
    trailing.Result.Slots.Last().EndUtc == end.AddMinutes(-15), "Trailing overlapping busy item excludes its overlap");
var spanning = ReadOnlyAvailability.CalculatePreview(online,
    Response(BusyItem("2026-12-02T08:45:00", "2026-12-02T17:15:00")), settings, now);
Check(spanning.Result.State == QueryState.NoSlots && spanning.Result.Slots.Count == 0,
    "A busy item spanning the window excludes every slot");
var adjacent = ReadOnlyAvailability.CalculatePreview(online,
    Response(BusyItem("2026-12-02T08:45:00", "2026-12-02T09:00:00")), settings, now);
Check(adjacent.Result.State == QueryState.Failed && adjacent.Result.Error == "PROVIDER_RESPONSE_INVALID",
    "An item only adjacent to the query window has no half-open overlap");
var mixed = Calendar("ta@example.invalid", free).Replace("\"scheduleItems\":[]",
    "\"scheduleItems\":[{\"start\":{\"dateTime\":\"2026-12-02T08:45:00\",\"timeZone\":\"SE Asia Standard Time\"}," +
    "\"end\":{\"dateTime\":\"2026-12-02T09:15:00\",\"timeZone\":\"SE Asia Standard Time\"},\"status\":\"busy\"}," +
    "{\"start\":{\"dateTime\":\"2026-12-02T09:15:00\",\"timeZone\":\"SE Asia Standard Time\"}," +
    "\"end\":{\"dateTime\":\"2026-12-02T09:30:00\",\"timeZone\":\"SE Asia Standard Time\"},\"status\":\"free\"}]");
var mixedPreview = ReadOnlyAvailability.CalculatePreview(online, Response(mixed), settings, now);
Check(mixedPreview.Result.State == QueryState.Available && mixedPreview.Result.Slots[0].StartUtc == start.AddMinutes(15),
    "Intervals touching at a boundary do not overlap");
foreach (var response in new[]
{
    withContext.Replace("\"https://graph.example.invalid/v1.0/$metadata#Collection(scheduleInformation)\"", "null"),
    withContext.Replace("\"https://graph.example.invalid/v1.0/$metadata#Collection(scheduleInformation)\"", "42"),
    withContext.Replace("https://graph.example.invalid/v1.0/$metadata#Collection(scheduleInformation)", "not a uri"),
    withContext.Replace("https://graph.example.invalid/v1.0/$metadata#Collection(scheduleInformation)", "http://example.invalid/"),
    withContext.Replace("\"@odata.context\":", "\"@odata.context\":\"https://example.invalid/\",\"@odata.context\":"),
    withContext.Replace("\"@odata.context\":", "\"@odata.other\":\"https://example.invalid/\",\"@odata.context\":")
})
{
    var result = ReadOnlyAvailability.CalculatePreview(online, response, settings, now);
    Check(result.Result.State == QueryState.Failed && result.Result.Error == "PROVIDER_RESPONSE_INVALID" &&
        result.Result.Slots.Count == 0 && !result.IsVerified, "Invalid OData metadata fails closed");
}
foreach (var response in new[]
{
    Response(Calendar("ta@example.invalid", free)),
    Response(Calendar("ta@example.invalid", free), Calendar("ta@example.invalid", free)),
    Response(Calendar("ta@example.invalid", free), Calendar("other@example.invalid", free)),
    Response(Calendar("ta@example.invalid", free), Calendar("room@example.invalid", new string('0', 31))),
    Response(Calendar("ta@example.invalid", free), Calendar("room@example.invalid", new string('5', 32))),
    Response(busyItem.Replace("\"busy\"", "\"unexpected\""), Calendar("room@example.invalid", free)),
    "{\"value\":[],\"value\":[]}",
    Response(Calendar("ta@example.invalid", free).Replace(
        "\"scheduleId\":\"ta@example.invalid\"",
        "\"scheduleId\":\"ta@example.invalid\",\"scheduleId\":\"ta@example.invalid\""),
        Calendar("room@example.invalid", free)),
    "{broken",
    new string('[', 40) + new string(']', 40),
    new string(' ', 1048577)
})
{
    var result = ReadOnlyAvailability.CalculatePreview(onsite, response, settings, now);
    Check(result.Result.State == QueryState.Failed && result.Result.Error == "PROVIDER_RESPONSE_INVALID" &&
        result.Result.Slots.Count == 0, "Incomplete or malformed evidence fails closed");
    Check(!result.IsVerified, "Malformed input never proves origin");
}
Check(ReadOnlyAvailability.CalculatePreview(online, Response(Calendar("ta@example.invalid", free)), settings,
    start.AddDays(1)).Result.State == QueryState.Failed, "Stale request rejected");
var future = new AvailabilityQuery(InterviewMode.Online, start.AddDays(60), end.AddDays(60),
    30, true, "ta@example.invalid", null, null);
var futureResult = ReadOnlyAvailability.CalculatePreview(future,
    Response(Calendar("ta@example.invalid", free)), settings, now);
Check(futureResult.Result.State == QueryState.Failed && futureResult.Result.Error == "INVALID_REQUEST" &&
    futureResult.Result.Slots.Count == 0 && !futureResult.IsVerified, "Request beyond horizon rejected");
Check(ReadOnlyAvailability.VerifiedResult().State == QueryState.Failed &&
    ReadOnlyAvailability.VerifiedResult().Error == "PROVIDER_UNAVAILABLE" &&
    ReadOnlyAvailability.VerifiedResult().Slots.Count == 0, "No verified provider handoff");
Check(!typeof(ReadOnlyAvailability).Assembly.GetReferencedAssemblies()
    .Any(name => name.Name!.StartsWith("Microsoft.Xrm", StringComparison.Ordinal)),
    "Standalone library has no Dataverse SDK dependency");
Check(!typeof(ReadOnlyAvailability).Assembly.GetTypes().Any(type =>
    type.GetInterfaces().Any(iface => iface.FullName == "Microsoft.Xrm.Sdk.IPlugin")),
    "Standalone library contains no Dataverse plugin");
Console.WriteLine($"Read-only availability synthetic assertions passed: {count}");
