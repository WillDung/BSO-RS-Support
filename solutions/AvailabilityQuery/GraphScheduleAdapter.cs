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
            if (query.DurationMinutes < intervalMinutes ||
                query.DurationMinutes > BusinessDayMinutes ||
                query.DurationMinutes % intervalMinutes != 0 ||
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
                var slots = new List<AvailableSlot>();
                var intervalsPerDay = BusinessDayMinutes / intervalMinutes;
                var intervalCount = query.DurationMinutes / intervalMinutes;
                for (var index = 0; index <= intervalsPerDay - intervalCount; index++)
                {
                    var start = query.StartUtc.AddMinutes(index * intervalMinutes);
                    var end = start.AddMinutes(query.DurationMinutes);
                    if (schedules.All(schedule => Enumerable.Range(index, intervalCount)
                        .All(interval => IsStrictlyFree(schedule, interval,
                            query.StartUtc.AddMinutes(interval * intervalMinutes),
                            query.StartUtc.AddMinutes((interval + 1) * intervalMinutes)))))
                    {
                        var slot = new AvailableSlot(start, end);
                        if (AvailabilityRules.IsEligibleSlot(slot, query, settings, nowUtc))
                            slots.Add(slot);
                    }
                }
                if (slots.Count == 0) return AvailabilityResult.NoSlots("NO_COMMON_SLOT");
                SlotResultJson.Serialize(slots, settings.MaximumSlotCount, settings.MaximumPayloadLength);
                return AvailabilityResult.Available(System.Array.AsReadOnly(slots.ToArray()));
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
                results.Add(new ScheduleCalendar(view, System.Array.AsReadOnly(items)));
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

        private static bool IsStrictlyFree(ScheduleCalendar schedule, int index, DateTime start, DateTime end)
        {
            if (schedule.AvailabilityView[index] != '0') return false;
            return !schedule.Items.Any(item =>
                item.Start < end && item.End > start && item.Status != "free");
        }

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
            public ScheduleCalendar(string availabilityView, IReadOnlyList<ScheduleItem> items)
            { AvailabilityView = availabilityView; Items = items; }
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
