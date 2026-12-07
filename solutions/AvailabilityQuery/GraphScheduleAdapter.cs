using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Runtime.Serialization;
using System.Runtime.Serialization.Json;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;
using System.Xml;
using System.Xml.Linq;

namespace os_sr_avqg
{
    public sealed class GraphScheduleRequest
    {
        internal GraphScheduleRequest(IReadOnlyList<string> schedules, string start, string end,
            int availabilityViewInterval)
        {
            Schedules = schedules;
            Start = start;
            End = end;
            AvailabilityViewInterval = availabilityViewInterval;
        }

        public IReadOnlyList<string> Schedules { get; }
        public string Start { get; }
        public string End { get; }
        public string TimeZone => AvailabilitySettings.TimeZoneId;
        public int AvailabilityViewInterval { get; }
    }

    public static class GraphScheduleAdapter
    {
        private const int BusinessDayMinutes = 480;
        private const int DefaultIntervalMinutes = AvailabilitySettings.IntervalMinutes;
        private const int MaximumResponseLength = 1048576;
        private static readonly string[] TimestampFormats =
        {
            "yyyy-MM-dd'T'HH:mm:ss",
            "yyyy-MM-dd'T'HH:mm:ss.FFFFFFF",
            "yyyy-MM-dd'T'HH:mm:ss'Z'",
            "yyyy-MM-dd'T'HH:mm:ss.FFFFFFF'Z'"
        };
        private static readonly HashSet<string> ItemStatuses = new HashSet<string>(
            new[] { "free", "tentative", "busy", "oof", "workingElsewhere", "unknown" },
            StringComparer.Ordinal);
        private static readonly HashSet<string> DaysOfWeek = new HashSet<string>(
            new[] { "sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday" },
            StringComparer.OrdinalIgnoreCase);
        private static readonly Regex TimeOfDayPattern = new Regex(
            @"\A(?:[01][0-9]|2[0-3]):[0-5][0-9](?::(?:[0-5][0-9]|60)(?:\.[0-9]{1,12})?)?\z",
            RegexOptions.CultureInvariant);

        public static GraphScheduleRequest CreateRequest(AvailabilityQuery query,
            AvailabilitySettings settings, DateTime nowUtc)
        {
            return CreateRequest(query, settings, nowUtc, DefaultIntervalMinutes);
        }

        public static GraphScheduleRequest CreateRequest(AvailabilityQuery query,
            AvailabilitySettings settings, DateTime nowUtc, int intervalMinutes)
        {
            var failure = AvailabilityRules.ValidateQuery(query, settings, nowUtc);
            if (failure != null) throw new AvailabilityFailure(failure);
            if (intervalMinutes != AvailabilitySettings.IntervalMinutes &&
                intervalMinutes != DefaultIntervalMinutes)
                throw new AvailabilityFailure("INVALID_REQUEST");
            var zone = settings.TimeZone;
            var localStart = TimeZoneInfo.ConvertTimeFromUtc(query.StartUtc, zone);
            var localEnd = TimeZoneInfo.ConvertTimeFromUtc(query.EndUtc, zone);
            if (query.DurationMinutes > BusinessDayMinutes ||
                localStart.TimeOfDay != TimeSpan.FromHours(9) ||
                localEnd.TimeOfDay != TimeSpan.FromHours(17) ||
                localStart.Date != localEnd.Date ||
                localStart.DayOfWeek == DayOfWeek.Saturday ||
                localStart.DayOfWeek == DayOfWeek.Sunday)
                throw new AvailabilityFailure("INVALID_REQUEST");
            var schedules = new List<string> { query.TaEmail!.Trim().ToLowerInvariant() };
            if (query.Mode == InterviewMode.Onsite)
                schedules.Add(query.RoomEmail!.Trim().ToLowerInvariant());
            return new GraphScheduleRequest(System.Array.AsReadOnly(schedules.ToArray()),
                localStart.ToString("yyyy-MM-dd'T'HH:mm:ss", CultureInfo.InvariantCulture),
                localEnd.ToString("yyyy-MM-dd'T'HH:mm:ss", CultureInfo.InvariantCulture),
                intervalMinutes);
        }

        public static AvailabilityResult Evaluate(AvailabilityQuery query, string? providerResponse,
            AvailabilitySettings settings, DateTime nowUtc)
        {
            return Evaluate(query, providerResponse, settings, nowUtc, DefaultIntervalMinutes);
        }

        public static AvailabilityResult Evaluate(AvailabilityQuery query, string? providerResponse,
            AvailabilitySettings settings, DateTime nowUtc, int intervalMinutes)
        {
            var failure = AvailabilityRules.ValidateQuery(query, settings, nowUtc);
            if (failure != null) return AvailabilityResult.Failed(failure);
            try
            {
                var request = CreateRequest(query, settings, nowUtc, intervalMinutes);
                var schedules = ReadSchedules(providerResponse, request, query, settings);
                var taAddress = query.TaEmail!.Trim().ToLowerInvariant();
                var roomAddress = query.Mode == InterviewMode.Onsite
                    ? query.RoomEmail!.Trim().ToLowerInvariant() : null;
                var calendars = schedules.Select(schedule =>
                {
                    var role = string.Equals(schedule.ScheduleId, taAddress, StringComparison.Ordinal)
                        ? "TA"
                        : string.Equals(schedule.ScheduleId, roomAddress, StringComparison.Ordinal)
                            ? "Room" : throw InvalidResponse();
                    return BuildCalendarAvailability(schedule, role, query, intervalMinutes);
                }).OrderBy(calendar => calendar.Role == "TA" ? 0 : 1).ToArray();
                var commonWindows = IntersectFreeWindows(calendars);
                var result = commonWindows.Count == 0
                    ? AvailabilityResult.NoSlots("NO_COMMON_SLOT", calendars)
                    : AvailabilityResult.Available(commonWindows, calendars);
                AvailabilityEvidenceJson.Serialize(result, settings.MaximumSlotCount,
                    settings.MaximumPayloadLength);
                return result;
            }
            catch (AvailabilityFailure error)
            {
                return AvailabilityResult.Failed(error.Category);
            }
        }

        private static IReadOnlyList<ScheduleCalendar> ReadSchedules(string? json,
            GraphScheduleRequest request, AvailabilityQuery query, AvailabilitySettings settings)
        {
            if (string.IsNullOrWhiteSpace(json) || json!.Length > MaximumResponseLength)
                throw InvalidResponse();
            XElement root;
            try
            {
                var serializer = new JavaScriptSerializer
                {
                    MaxJsonLength = MaximumResponseLength,
                    RecursionLimit = 32
                };
                serializer.DeserializeObject(json);
                var quotas = new XmlDictionaryReaderQuotas
                {
                    MaxDepth = 32,
                    MaxStringContentLength = MaximumResponseLength,
                    MaxArrayLength = MaximumResponseLength,
                    MaxBytesPerRead = 4096,
                    MaxNameTableCharCount = MaximumResponseLength
                };
                using (var reader = JsonReaderWriterFactory.CreateJsonReader(
                    Encoding.UTF8.GetBytes(json), quotas))
                {
                    root = XElement.Load(reader);
                    if (reader.Read()) throw InvalidResponse();
                }
            }
            catch (XmlException) { throw InvalidResponse(); }
            catch (SerializationException) { throw InvalidResponse(); }
            catch (ArgumentException) { throw InvalidResponse(); }
            catch (InvalidOperationException) { throw InvalidResponse(); }

            var rootFields = ReadRoot(root);
            var values = Array(rootFields["value"]);
            var intervalCount = BusinessDayMinutes / request.AvailabilityViewInterval;
            if (values.Count != request.Schedules.Count) throw InvalidResponse();
            var expected = new HashSet<string>(request.Schedules, StringComparer.Ordinal);
            var results = new List<ScheduleCalendar>(values.Count);
            foreach (var value in values)
            {
                var fields = Object(value,
                    new[] { "scheduleId", "availabilityView", "scheduleItems", "workingHours" },
                    new[] { "scheduleId", "availabilityView", "scheduleItems", "workingHours" });
                var address = String(fields["scheduleId"]).Trim().ToLowerInvariant();
                if (!expected.Remove(address)) throw InvalidResponse();
                var view = String(fields["availabilityView"]);
                if (view.Length != intervalCount || view.Any(character => character < '0' || character > '4'))
                    throw InvalidResponse();
                var hours = Object(fields["workingHours"], new[] { "daysOfWeek", "startTime", "endTime", "timeZone" },
                    new[] { "timeZone" });
                ValidateWorkingHours(hours);
                var timeZone = Object(hours["timeZone"], new[] { "name" }, new[] { "name" });
                if (!string.Equals(String(timeZone["name"]), AvailabilitySettings.TimeZoneId,
                        StringComparison.Ordinal))
                    throw new AvailabilityFailure("PROVIDER_TIMEZONE_UNSUPPORTED");
                var items = Array(fields["scheduleItems"])
                    .Select(item => ReadScheduleItem(item, query, settings))
                    .ToArray();
                results.Add(new ScheduleCalendar(address, view, System.Array.AsReadOnly(items)));
            }
            if (expected.Count != 0) throw InvalidResponse();
            return System.Array.AsReadOnly(results.ToArray());
        }

        private static void ValidateWorkingHours(Dictionary<string, XElement> hours)
        {
            if (hours.TryGetValue("daysOfWeek", out var days))
            {
                var seen = new HashSet<string>(DaysOfWeek.Comparer);
                foreach (var day in Array(days))
                {
                    var value = String(day);
                    if (!DaysOfWeek.Contains(value) || !seen.Add(value)) throw InvalidResponse();
                }
            }
            foreach (var name in new[] { "startTime", "endTime" })
                if (hours.TryGetValue(name, out var value) && !TimeOfDayPattern.IsMatch(String(value)))
                    throw InvalidResponse();
        }

        private static ScheduleItem ReadScheduleItem(XElement value, AvailabilityQuery query,
            AvailabilitySettings settings)
        {
            var fields = Object(value,
                new[] { "start", "end", "status", "subject", "location", "isPrivate", "isMeeting",
                    "isRecurring", "isException", "isReminderSet" },
                new[] { "start", "end", "status" });
            var status = String(fields["status"]);
            if (!ItemStatuses.Contains(status)) throw InvalidResponse();
            foreach (var name in new[] { "subject", "location" })
                if (fields.TryGetValue(name, out var optional) && optional.Attribute("type") != null)
                    ReadString(optional);
            foreach (var name in new[] { "isPrivate", "isMeeting", "isRecurring", "isException", "isReminderSet" })
                if (fields.TryGetValue(name, out var optional)) ReadBoolean(optional);
            var start = ReadDateTime(fields["start"], settings.TimeZone);
            var end = ReadDateTime(fields["end"], settings.TimeZone);
            if (end <= start || start >= query.EndUtc || end <= query.StartUtc)
                throw InvalidResponse();
            return new ScheduleItem(start, end, status);
        }

        private static Dictionary<string, XElement> ReadRoot(XElement root)
        {
            var copy = new XElement(root);
            var metadata = copy.Elements(XName.Get("item", "item"))
                .Where(element => (string?)element.Attribute("item") == "@odata.context")
                .ToArray();
            if (metadata.Length > 1) throw InvalidResponse();
            if (metadata.Length == 1)
            {
                var element = metadata[0];
                if ((string?)element.Attribute("type") != "string" || element.HasElements ||
                    element.Attributes().Any(attribute =>
                        attribute.IsNamespaceDeclaration ? attribute.Value != "item" :
                        attribute.Name != "type" && attribute.Name != "item") ||
                    string.IsNullOrWhiteSpace(element.Value) ||
                    element.Value.Any(char.IsWhiteSpace) ||
                    !Uri.TryCreate(element.Value, UriKind.Absolute, out var context) ||
                    context.Scheme != Uri.UriSchemeHttps || string.IsNullOrEmpty(context.Host) ||
                    !string.IsNullOrEmpty(context.UserInfo))
                    throw InvalidResponse();
                element.Remove();
            }
            return Object(copy, new[] { "value" }, new[] { "value" });
        }

        private static DateTime ReadDateTime(XElement value, TimeZoneInfo requestedZone)
        {
            var fields = Object(value, new[] { "dateTime", "timeZone" }, new[] { "dateTime", "timeZone" });
            var timeZone = String(fields["timeZone"]);
            if (!string.Equals(timeZone, AvailabilitySettings.TimeZoneId, StringComparison.Ordinal) &&
                !string.Equals(timeZone, "UTC", StringComparison.Ordinal))
                throw new AvailabilityFailure("PROVIDER_TIMEZONE_UNSUPPORTED");
            var valueText = String(fields["dateTime"]);
            if (valueText.EndsWith("Z", StringComparison.Ordinal) && timeZone != "UTC")
                throw InvalidResponse();
            if (!DateTime.TryParseExact(valueText, TimestampFormats,
                    CultureInfo.InvariantCulture, DateTimeStyles.None, out var parsed))
                throw InvalidResponse();
            var timestamp = DateTime.SpecifyKind(parsed, DateTimeKind.Unspecified);
            if (timeZone == "UTC") return DateTime.SpecifyKind(parsed, DateTimeKind.Utc);
            if (requestedZone.IsInvalidTime(timestamp) || requestedZone.IsAmbiguousTime(timestamp))
                throw new AvailabilityFailure("PROVIDER_TIMEZONE_UNSUPPORTED");
            return TimeZoneInfo.ConvertTimeToUtc(timestamp, requestedZone);
        }

        private static CalendarAvailability BuildCalendarAvailability(ScheduleCalendar schedule,
            string role, AvailabilityQuery query, int intervalMinutes)
        {
            var start = query.StartUtc;
            var end = query.EndUtc;
            var blockers = schedule.Items.Where(item => item.Status != "free")
                .Select(item => new AvailabilityInterval(
                    item.Start < start ? start : item.Start,
                    item.End > end ? end : item.End,
                    DisplayState(item.Status)))
                .ToList();
            var unknown = new List<AvailabilityInterval>();
            for (var index = 0; index < schedule.AvailabilityView.Length; index++)
            {
                var cellStart = start.AddMinutes(index * intervalMinutes);
                var cellEnd = cellStart.AddMinutes(intervalMinutes);
                var code = schedule.AvailabilityView[index];
                if (code == '0') continue;
                var hasItem = schedule.Items.Any(item =>
                    item.Start < cellEnd && item.End > cellStart && item.Status != "free");
                if (!hasItem)
                    unknown.Add(new AvailabilityInterval(cellStart, cellEnd, "Unknown"));
            }

            var unavailable = blockers.Concat(unknown)
                .Select(interval => new AvailableSlot(interval.StartUtc, interval.EndUtc))
                .OrderBy(interval => interval.StartUtc)
                .ToArray();
            var mergedUnavailable = new List<AvailableSlot>();
            foreach (var interval in unavailable)
            {
                var previous = mergedUnavailable.LastOrDefault();
                if (previous == null || interval.StartUtc > previous.EndUtc)
                {
                    mergedUnavailable.Add(interval);
                    continue;
                }
                if (interval.EndUtc > previous.EndUtc)
                    mergedUnavailable[mergedUnavailable.Count - 1] =
                        new AvailableSlot(previous.StartUtc, interval.EndUtc);
            }

            var details = new List<AvailabilityInterval>(blockers.Count + unknown.Count + mergedUnavailable.Count + 1);
            details.AddRange(blockers);
            details.AddRange(unknown);
            var cursor = start;
            foreach (var interval in mergedUnavailable)
            {
                if (interval.StartUtc > cursor)
                    details.Add(new AvailabilityInterval(cursor, interval.StartUtc, "Free"));
                if (interval.EndUtc > cursor) cursor = interval.EndUtc;
            }
            if (cursor < end) details.Add(new AvailabilityInterval(cursor, end, "Free"));

            return new CalendarAvailability(role, details
                .OrderBy(interval => interval.StartUtc)
                .ThenBy(interval => interval.EndUtc)
                .ThenBy(interval => interval.State, StringComparer.Ordinal));
        }

        private static IReadOnlyList<AvailableSlot> IntersectFreeWindows(
            IReadOnlyList<CalendarAvailability> calendars)
        {
            if (calendars.Count == 0) throw InvalidResponse();
            var windows = calendars[0].Intervals.Where(interval => interval.State == "Free")
                .Select(interval => new AvailableSlot(interval.StartUtc, interval.EndUtc))
                .ToList();
            foreach (var calendar in calendars.Skip(1))
            {
                var next = new List<AvailableSlot>();
                foreach (var left in windows)
                foreach (var right in calendar.Intervals.Where(interval => interval.State == "Free"))
                {
                    var start = left.StartUtc > right.StartUtc ? left.StartUtc : right.StartUtc;
                    var end = left.EndUtc < right.EndUtc ? left.EndUtc : right.EndUtc;
                    if (start < end) next.Add(new AvailableSlot(start, end));
                }
                windows = MergeWindows(next);
            }
            return System.Array.AsReadOnly(MergeWindows(windows).ToArray());
        }

        private static List<AvailableSlot> MergeWindows(IEnumerable<AvailableSlot> source)
        {
            var result = new List<AvailableSlot>();
            foreach (var interval in source.OrderBy(slot => slot.StartUtc).ThenBy(slot => slot.EndUtc))
            {
                var previous = result.LastOrDefault();
                if (previous == null || interval.StartUtc > previous.EndUtc)
                {
                    result.Add(interval);
                    continue;
                }
                if (interval.EndUtc > previous.EndUtc)
                    result[result.Count - 1] = new AvailableSlot(previous.StartUtc, interval.EndUtc);
            }
            return result;
        }

        private static string DisplayState(string status) => status switch
        {
            "busy" => "Busy",
            "tentative" => "Tentative",
            "oof" => "OutOfOffice",
            "workingElsewhere" => "WorkingElsewhere",
            _ => "Unknown"
        };

        private static Dictionary<string, XElement> Object(XElement value,
            IEnumerable<string> allowed, IEnumerable<string> required)
        {
            if ((string?)value.Attribute("type") != "object" ||
                value.Attributes().Any(attribute => attribute.Name != "type"))
                throw InvalidResponse();
            var allowedNames = new HashSet<string>(allowed, StringComparer.Ordinal);
            var properties = new Dictionary<string, XElement>(StringComparer.Ordinal);
            foreach (var child in value.Elements())
            {
                var name = child.Name.LocalName;
                if (child.Name.Namespace != XNamespace.None || !allowedNames.Contains(name) ||
                    properties.ContainsKey(name))
                    throw InvalidResponse();
                properties.Add(name, child);
            }
            if (required.Any(name => !properties.ContainsKey(name))) throw InvalidResponse();
            return properties;
        }

        private static IReadOnlyList<XElement> Array(XElement value)
        {
            if ((string?)value.Attribute("type") != "array" ||
                value.Attributes().Any(attribute => attribute.Name != "type"))
                throw InvalidResponse();
            var items = value.Elements().ToArray();
            if (items.Any(item => item.Name != "item")) throw InvalidResponse();
            return items;
        }

        private static string String(XElement value)
        {
            if ((string?)value.Attribute("type") != "string" ||
                value.Attributes().Any(attribute => attribute.Name != "type") || value.HasElements)
                throw InvalidResponse();
            return value.Value;
        }

        private static void ReadString(XElement value)
        {
            if ((string?)value.Attribute("type") != "string" || value.HasElements)
                throw InvalidResponse();
        }

        private static void ReadBoolean(XElement value)
        {
            if ((string?)value.Attribute("type") != "boolean" ||
                value.Value != "true" && value.Value != "false")
                throw InvalidResponse();
        }

        private static AvailabilityFailure InvalidResponse() =>
            new AvailabilityFailure("PROVIDER_RESPONSE_INVALID");

        private sealed class ScheduleCalendar
        {
            public ScheduleCalendar(string scheduleId, string availabilityView, IReadOnlyList<ScheduleItem> items)
            { ScheduleId = scheduleId; AvailabilityView = availabilityView; Items = items; }
            public string ScheduleId { get; }
            public string AvailabilityView { get; }
            public IReadOnlyList<ScheduleItem> Items { get; }
        }

        private sealed class ScheduleItem
        {
            public ScheduleItem(DateTime start, DateTime end, string status)
            { Start = start; End = end; Status = status; }
            public DateTime Start { get; }
            public DateTime End { get; }
            public string Status { get; }
        }
    }
}
