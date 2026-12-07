using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Globalization;
using System.Linq;
using System.Net.Mail;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;

namespace os_sr_avqg
{
    public enum InterviewMode
    {
        Online = 100000000,
        Onsite = 100000001
    }

    public enum QueryState
    {
        Pending = 100000000,
        Available = 100000001,
        NoSlots = 100000002,
        Failed = 100000003
    }

    public sealed class AvailabilityFailure : Exception
    {
        public AvailabilityFailure(string category) : base(category)
        {
            Category = category;
        }

        public string Category { get; }
    }

    public sealed class DailyBusinessHours
    {
        public DailyBusinessHours(TimeSpan opens, TimeSpan closes)
        {
            if (opens < TimeSpan.Zero || closes > TimeSpan.FromDays(1) || opens >= closes)
                throw new AvailabilityFailure("CONFIGURATION_INVALID");
            Opens = opens;
            Closes = closes;
        }

        public TimeSpan Opens { get; }
        public TimeSpan Closes { get; }
    }

    public sealed class AvailabilitySettings
    {
        public const int IntervalMinutes = 15;
        public const int HardMaximumHorizonDays = 61;
        public const string TimeZoneId = "SE Asia Standard Time";
        public const int DefaultMaximumSlots = 200;
        public const int DefaultMaximumPayloadLength = 32768;

        public AvailabilitySettings(
            IEnumerable<string> allowedEmailDomains,
            IEnumerable<int> allowedDurationsMinutes,
            IDictionary<DayOfWeek, DailyBusinessHours> businessHours,
            int minimumLeadTimeMinutes,
            int maximumHorizonDays,
            int resultExpiryMinutes,
            Guid resultWriterUserId,
            int maximumCandidates,
            int maximumSlotCount = DefaultMaximumSlots,
            int maximumPayloadLength = DefaultMaximumPayloadLength)
        {
            var domains = (allowedEmailDomains ?? throw new AvailabilityFailure("CONFIGURATION_INVALID"))
                .Select(NormalizeDomain)
                .ToArray();
            var durations = (allowedDurationsMinutes ?? throw new AvailabilityFailure("CONFIGURATION_INVALID"))
                .Distinct()
                .ToArray();
            if (domains.Length == 0 || domains.Any(domain => domain.Length == 0) ||
                durations.Length == 0 || durations.Any(duration => duration <= 0 || duration > 480) ||
                businessHours == null || businessHours.Count == 0 ||
                businessHours.Keys.Any(day => !Enum.IsDefined(typeof(DayOfWeek), day)) ||
                minimumLeadTimeMinutes < 0 ||
                maximumHorizonDays < 1 || maximumHorizonDays > HardMaximumHorizonDays ||
                resultExpiryMinutes < 1 || resultExpiryMinutes > 1440 ||
                resultWriterUserId == Guid.Empty ||
                maximumSlotCount < 1 || maximumSlotCount > DefaultMaximumSlots ||
                maximumCandidates < 1 || maximumCandidates > maximumSlotCount ||
                maximumPayloadLength < 256 || maximumPayloadLength > DefaultMaximumPayloadLength)
                throw new AvailabilityFailure("CONFIGURATION_INVALID");

            AllowedEmailDomains = Array.AsReadOnly(domains);
            AllowedDurationsMinutes = Array.AsReadOnly(durations);
            BusinessHours = new ReadOnlyDictionary<DayOfWeek, DailyBusinessHours>(
                new Dictionary<DayOfWeek, DailyBusinessHours>(businessHours));
            MinimumLeadTimeMinutes = minimumLeadTimeMinutes;
            MaximumHorizonDays = maximumHorizonDays;
            ResultExpiryMinutes = resultExpiryMinutes;
            ResultWriterUserId = resultWriterUserId;
            MaximumCandidates = maximumCandidates;
            MaximumSlotCount = maximumSlotCount;
            MaximumPayloadLength = maximumPayloadLength;
            try
            {
                TimeZone = TimeZoneInfo.FindSystemTimeZoneById(TimeZoneId);
            }
            catch (TimeZoneNotFoundException)
            {
                throw new AvailabilityFailure("TIME_ZONE_UNAVAILABLE");
            }
            catch (InvalidTimeZoneException)
            {
                throw new AvailabilityFailure("TIME_ZONE_UNAVAILABLE");
            }
        }

        public IReadOnlyCollection<string> AllowedEmailDomains { get; }
        public IReadOnlyCollection<int> AllowedDurationsMinutes { get; }
        public IReadOnlyDictionary<DayOfWeek, DailyBusinessHours> BusinessHours { get; }
        public int MinimumLeadTimeMinutes { get; }
        public int MaximumHorizonDays { get; }
        public int ResultExpiryMinutes { get; }
        public Guid ResultWriterUserId { get; }
        public int MaximumCandidates { get; }
        public int MaximumSlotCount { get; }
        public int MaximumPayloadLength { get; }
        public TimeZoneInfo TimeZone { get; }

        internal static string NormalizeDomain(string domain)
        {
            var value = (domain ?? "").Trim().TrimEnd('.').ToLowerInvariant();
            if (value.Length == 0 || value.Contains("@") || value.Contains("/") ||
                value.Contains(" ") || value.Contains("..") || value.StartsWith(".", StringComparison.Ordinal))
                return "";
            return value;
        }
    }

    public sealed class AvailabilityQuery
    {
        public AvailabilityQuery(
            InterviewMode mode,
            DateTime startUtc,
            DateTime endUtc,
            int durationMinutes,
            bool taActive,
            string? taEmail,
            bool? locationActive,
            string? roomEmail)
        {
            Mode = mode;
            StartUtc = startUtc;
            EndUtc = endUtc;
            DurationMinutes = durationMinutes;
            TaActive = taActive;
            TaEmail = taEmail;
            LocationActive = locationActive;
            RoomEmail = roomEmail;
        }

        public InterviewMode Mode { get; }
        public DateTime StartUtc { get; }
        public DateTime EndUtc { get; }
        public int DurationMinutes { get; }
        public bool TaActive { get; }
        public string? TaEmail { get; }
        public bool? LocationActive { get; }
        public string? RoomEmail { get; }
    }

    public sealed class AvailableSlot
    {
        public AvailableSlot(DateTime startUtc, DateTime endUtc)
        {
            StartUtc = startUtc;
            EndUtc = endUtc;
        }

        public DateTime StartUtc { get; }
        public DateTime EndUtc { get; }
    }

    public sealed class AvailabilityInterval
    {
        public AvailabilityInterval(DateTime startUtc, DateTime endUtc, string state)
        {
            StartUtc = startUtc;
            EndUtc = endUtc;
            State = state;
        }

        public DateTime StartUtc { get; }
        public DateTime EndUtc { get; }
        public string State { get; }
    }

    public sealed class CalendarAvailability
    {
        public CalendarAvailability(string role, IEnumerable<AvailabilityInterval> intervals)
        {
            Role = role;
            Intervals = Array.AsReadOnly((intervals ?? throw new AvailabilityFailure("RESULT_INVALID"))
                .ToArray());
        }

        public string Role { get; }
        public IReadOnlyList<AvailabilityInterval> Intervals { get; }
    }

    public sealed class AvailabilityResult
    {
        private AvailabilityResult(QueryState state, string? reason, string? error,
            IReadOnlyList<AvailableSlot> slots, IReadOnlyList<CalendarAvailability> calendars)
        {
            State = state;
            Reason = reason;
            Error = error;
            Slots = slots;
            Calendars = calendars;
        }

        public QueryState State { get; }
        public string? Reason { get; }
        public string? Error { get; }
        public IReadOnlyList<AvailableSlot> Slots { get; }
        public IReadOnlyList<CalendarAvailability> Calendars { get; }

        public static AvailabilityResult Available(IReadOnlyList<AvailableSlot> slots,
            IReadOnlyList<CalendarAvailability> calendars) =>
            new AvailabilityResult(QueryState.Available, null, null,
                Array.AsReadOnly(slots.ToArray()), Array.AsReadOnly(calendars.ToArray()));

        public static AvailabilityResult Available(IReadOnlyList<AvailableSlot> slots) =>
            Available(slots, Array.Empty<CalendarAvailability>());

        public static AvailabilityResult NoSlots(string reason,
            IReadOnlyList<CalendarAvailability> calendars) =>
            new AvailabilityResult(QueryState.NoSlots, reason, null, new AvailableSlot[0],
                Array.AsReadOnly(calendars.ToArray()));

        public static AvailabilityResult NoSlots(string reason) =>
            NoSlots(reason, Array.Empty<CalendarAvailability>());

        public static AvailabilityResult Failed(string category) =>
            new AvailabilityResult(QueryState.Failed, null, category, new AvailableSlot[0],
                new CalendarAvailability[0]);
    }

    public static class AvailabilityRules
    {
        public static string NormalizeProviderError(int? httpStatus, bool timedOut = false)
        {
            if (timedOut) return "PROVIDER_TIMEOUT";
            if (httpStatus == 401) return "PROVIDER_AUTH";
            if (httpStatus == 403) return "PROVIDER_PERMISSION";
            if (httpStatus == 404) return "MAILBOX_NOT_FOUND";
            if (httpStatus == 429) return "PROVIDER_THROTTLED";
            return "PROVIDER_UNAVAILABLE";
        }

        public static AvailabilityResult ProviderFailure(int? httpStatus, bool timedOut = false) =>
            AvailabilityResult.Failed(NormalizeProviderError(httpStatus, timedOut));

        public static AvailabilityResult Calculate(
            AvailabilityQuery query,
            string? providerResponse,
            AvailabilitySettings settings,
            DateTime nowUtc)
        {
            var validation = ValidateQuery(query, settings, nowUtc);
            if (validation != null) return AvailabilityResult.Failed(validation);
            return OutlookMeetingTimesAdapter.Evaluate(query, providerResponse, settings, nowUtc);
        }

        public static string? ValidateQuery(
            AvailabilityQuery query, AvailabilitySettings settings, DateTime nowUtc)
        {
            if (query == null || settings == null || nowUtc.Kind != DateTimeKind.Utc)
                return "INVALID_REQUEST";
            if (query.Mode != InterviewMode.Online && query.Mode != InterviewMode.Onsite)
                return "INVALID_REQUEST";
            var referenceFailure = ValidateReferences(query, settings);
            if (referenceFailure != null) return referenceFailure;
            if (query.StartUtc.Kind != DateTimeKind.Utc || query.EndUtc.Kind != DateTimeKind.Utc ||
                query.StartUtc <= nowUtc || query.EndUtc <= query.StartUtc ||
                query.StartUtc.Ticks % TimeSpan.TicksPerMinute != 0 ||
                query.EndUtc.Ticks % TimeSpan.TicksPerMinute != 0 ||
                query.EndUtc > AddMinutesSaturating(nowUtc, Math.Min(settings.MaximumHorizonDays,
                    AvailabilitySettings.HardMaximumHorizonDays) * 1440) ||
                !settings.AllowedDurationsMinutes.Contains(query.DurationMinutes) ||
                query.EndUtc - query.StartUtc < TimeSpan.FromMinutes(query.DurationMinutes))
                return "INVALID_REQUEST";
            return null;
        }

        internal static string? ValidateReferences(AvailabilityQuery query, AvailabilitySettings settings)
        {
            if (!query.TaActive) return "TA_INACTIVE";
            var taEmailError = ValidateEmail(query.TaEmail, settings, "TA_EMAIL");
            if (taEmailError != null) return taEmailError;
            if (query.Mode == InterviewMode.Onsite)
            {
                if (!query.LocationActive.HasValue) return "LOCATION_REQUIRED";
                if (!query.LocationActive.Value) return "LOCATION_INACTIVE";
                var roomError = ValidateEmail(query.RoomEmail, settings, "ROOM_EMAIL");
                if (roomError != null) return roomError;
                if (string.Equals(query.TaEmail!.Trim(), query.RoomEmail!.Trim(),
                        StringComparison.OrdinalIgnoreCase))
                    return "ROOM_EMAIL_INVALID";
            }
            return null;
        }

        private static string? ValidateEmail(string? email, AvailabilitySettings settings, string prefix)
        {
            if (email == null || string.IsNullOrWhiteSpace(email)) return prefix + "_MISSING";
            try
            {
                var address = new MailAddress(email.Trim());
                if (!string.Equals(address.Address, email.Trim(), StringComparison.OrdinalIgnoreCase) ||
                    address.Address.Count(character => character == '@') != 1)
                    return prefix + "_INVALID";
                var domain = AvailabilitySettings.NormalizeDomain(address.Host);
                if (!settings.AllowedEmailDomains.Contains(domain))
                    return prefix + "_DOMAIN_NOT_ALLOWED";
            }
            catch (FormatException)
            {
                return prefix + "_INVALID";
            }
            return null;
        }

        internal static DateTime AddMinutesSaturating(DateTime value, int minutes)
        {
            var ticks = (long)minutes * TimeSpan.TicksPerMinute;
            return ticks > DateTime.MaxValue.Ticks - value.Ticks
                ? DateTime.MaxValue
                : value.AddTicks(ticks);
        }

        internal static bool IsEligibleSlot(AvailableSlot slot, AvailabilityQuery query,
            AvailabilitySettings settings, DateTime nowUtc)
        {
            if (slot.StartUtc.Kind != DateTimeKind.Utc || slot.EndUtc.Kind != DateTimeKind.Utc ||
                nowUtc.Kind != DateTimeKind.Utc || slot.StartUtc < query.StartUtc ||
                slot.EndUtc > query.EndUtc || slot.EndUtc <= slot.StartUtc ||
                slot.EndUtc - slot.StartUtc != TimeSpan.FromMinutes(query.DurationMinutes) ||
                slot.StartUtc.Ticks % TimeSpan.TicksPerMinute != 0 ||
                slot.EndUtc.Ticks % TimeSpan.TicksPerMinute != 0 ||
                slot.StartUtc < AddMinutesSaturating(nowUtc, settings.MinimumLeadTimeMinutes))
                return false;
            return WithinBusinessHours(slot.StartUtc, slot.EndUtc, settings);
        }

        private static bool WithinBusinessHours(DateTime startUtc, DateTime endUtc,
            AvailabilitySettings settings)
        {
            var localStart = TimeZoneInfo.ConvertTimeFromUtc(startUtc, settings.TimeZone);
            var localEnd = TimeZoneInfo.ConvertTimeFromUtc(endUtc, settings.TimeZone);
            if (localStart.Date != localEnd.Date ||
                !settings.BusinessHours.TryGetValue(localStart.DayOfWeek, out var hours))
                return false;
            return localStart.TimeOfDay >= hours.Opens && localEnd.TimeOfDay <= hours.Closes;
        }
    }

    public static class SlotResultJson
    {
        private static readonly Regex SlotPattern = new Regex(
            "\\{\\\"startUtc\\\":\\\"(?<start>[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z)\\\",\\\"endUtc\\\":\\\"(?<end>[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z)\\\"\\}",
            RegexOptions.CultureInvariant);
        private const string TimestampFormat = "yyyy-MM-dd'T'HH:mm:ss'Z'";

        public static string Serialize(IEnumerable<AvailableSlot> slots, int maximumSlotCount,
            int maximumPayloadLength)
        {
            var list = (slots ?? throw new AvailabilityFailure("RESULT_INVALID"))
                .OrderBy(slot => slot.StartUtc)
                .ToArray();
            if (list.Length > maximumSlotCount || list.Any(slot => slot.StartUtc.Kind != DateTimeKind.Utc ||
                    slot.EndUtc.Kind != DateTimeKind.Utc ||
                    slot.StartUtc.Ticks % TimeSpan.TicksPerMinute != 0 ||
                    slot.EndUtc.Ticks % TimeSpan.TicksPerMinute != 0 ||
                    slot.EndUtc <= slot.StartUtc) ||
                list.Select(slot => slot.StartUtc).Distinct().Count() != list.Length)
                throw new AvailabilityFailure("RESULT_INVALID");

            var builder = new StringBuilder("[");
            for (var index = 0; index < list.Length; index++)
            {
                if (index > 0) builder.Append(',');
                builder.Append("{\"startUtc\":\"")
                    .Append(list[index].StartUtc.ToString(TimestampFormat, CultureInfo.InvariantCulture))
                    .Append("\",\"endUtc\":\"")
                    .Append(list[index].EndUtc.ToString(TimestampFormat, CultureInfo.InvariantCulture))
                    .Append("\"}");
            }
            builder.Append(']');
            if (builder.Length > maximumPayloadLength)
                throw new AvailabilityFailure("RESULT_TOO_LARGE");
            return builder.ToString();
        }

        public static IReadOnlyList<AvailableSlot> ValidateCanonical(string json,
            int maximumSlotCount, int maximumPayloadLength)
        {
            if (json == null || json.Length > maximumPayloadLength || json.Length < 2 ||
                json[0] != '[' || json[json.Length - 1] != ']')
                throw new AvailabilityFailure("RESULT_INVALID");
            if (json == "[]") return new AvailableSlot[0];

            var matches = SlotPattern.Matches(json);
            if (matches.Count > maximumSlotCount)
                throw new AvailabilityFailure("RESULT_TOO_LARGE");
            var items = new List<AvailableSlot>();
            foreach (Match match in matches)
            {
                if (!DateTime.TryParseExact(match.Groups["start"].Value, TimestampFormat,
                        CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal | DateTimeStyles.AdjustToUniversal,
                        out var start) ||
                    !DateTime.TryParseExact(match.Groups["end"].Value, TimestampFormat,
                        CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal | DateTimeStyles.AdjustToUniversal,
                        out var end) ||
                    end <= start)
                    throw new AvailabilityFailure("RESULT_INVALID");
                items.Add(new AvailableSlot(start, end));
            }

            if (items.Select(item => item.StartUtc).Distinct().Count() != items.Count ||
                !Enumerable.SequenceEqual(items, items.OrderBy(item => item.StartUtc)))
                throw new AvailabilityFailure("RESULT_INVALID");
            var canonical = Serialize(items, maximumSlotCount, maximumPayloadLength);
            if (!string.Equals(canonical, json, StringComparison.Ordinal))
                throw new AvailabilityFailure("RESULT_INVALID");
            return items;
        }

        public static bool IsSafeError(string? error) =>
            error != null && (new[]
            {
                "TA_INACTIVE", "TA_EMAIL_MISSING", "TA_EMAIL_INVALID", "TA_EMAIL_DOMAIN_NOT_ALLOWED",
                "LOCATION_REQUIRED", "LOCATION_INACTIVE", "ROOM_EMAIL_MISSING", "ROOM_EMAIL_INVALID",
                "ROOM_EMAIL_DOMAIN_NOT_ALLOWED", "INVALID_REQUEST", "CONFIGURATION_INVALID",
                "TIME_ZONE_UNAVAILABLE", "PROVIDER_RESPONSE_INVALID", "PROVIDER_TIMEZONE_UNSUPPORTED",
                "PROVIDER_AUTH", "PROVIDER_PERMISSION", "MAILBOX_NOT_FOUND",
                "PROVIDER_THROTTLED", "PROVIDER_TIMEOUT", "PROVIDER_UNAVAILABLE", "RESULT_TOO_LARGE",
                "RESULT_INVALID", "REFERENCE_READ_FAILED", "REFERENCE_CHANGED"
            }).Contains(error, StringComparer.Ordinal);

        public static bool IsSafeReason(string? reason) =>
            reason == "NO_COMMON_SLOT";
    }

    public static class AvailabilityEvidenceJson
    {
        private const string TimestampFormat = "yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'";
        private static readonly HashSet<string> States = new HashSet<string>(
            new[] { "Free", "Busy", "Tentative", "OutOfOffice", "WorkingElsewhere", "Unknown" },
            StringComparer.Ordinal);

        public static string Serialize(AvailabilityResult result, int maximumIntervalCount,
            int maximumPayloadLength)
        {
            if (result == null || maximumIntervalCount < 1 || maximumPayloadLength < 256)
                throw new AvailabilityFailure("RESULT_INVALID");
            var calendars = result.Calendars.ToArray();
            if (calendars.Length < 1 || calendars.Length > 2 ||
                result.Slots.Count > maximumIntervalCount ||
                calendars.Any(calendar => calendar.Intervals.Count > maximumIntervalCount))
                throw new AvailabilityFailure("RESULT_TOO_LARGE");

            var builder = new StringBuilder("{\"schemaVersion\":2,\"windows\":[");
            for (var index = 0; index < result.Slots.Count; index++)
            {
                var window = result.Slots[index];
                ValidateInterval(window.StartUtc, window.EndUtc);
                if (index > 0) builder.Append(',');
                builder.Append("{\"startUtc\":\"").Append(Stamp(window.StartUtc))
                    .Append("\",\"endUtc\":\"").Append(Stamp(window.EndUtc)).Append("\"}");
            }
            builder.Append("],\"calendars\":[");
            for (var calendarIndex = 0; calendarIndex < calendars.Length; calendarIndex++)
            {
                var calendar = calendars[calendarIndex];
                if (calendar.Role != (calendarIndex == 0 ? "TA" : "Room"))
                    throw new AvailabilityFailure("RESULT_INVALID");
                if (calendarIndex > 0) builder.Append(',');
                builder.Append("{\"role\":\"").Append(calendar.Role).Append("\",\"intervals\":[");
                for (var intervalIndex = 0; intervalIndex < calendar.Intervals.Count; intervalIndex++)
                {
                    var interval = calendar.Intervals[intervalIndex];
                    ValidateInterval(interval.StartUtc, interval.EndUtc);
                    if (!States.Contains(interval.State)) throw new AvailabilityFailure("RESULT_INVALID");
                    if (intervalIndex > 0) builder.Append(',');
                    builder.Append("{\"startUtc\":\"").Append(Stamp(interval.StartUtc))
                        .Append("\",\"endUtc\":\"").Append(Stamp(interval.EndUtc))
                        .Append("\",\"state\":\"").Append(interval.State).Append("\"}");
                }
                builder.Append("]}");
            }
            builder.Append("]}");
            if (builder.Length > maximumPayloadLength)
                throw new AvailabilityFailure("RESULT_TOO_LARGE");
            return builder.ToString();
        }

        public static AvailabilityResult ValidateCanonical(string json, AvailabilityQuery query,
            AvailabilitySettings settings)
        {
            if (string.IsNullOrEmpty(json) || json.Length > settings.MaximumPayloadLength)
                throw new AvailabilityFailure("RESULT_INVALID");
            try
            {
                var serializer = new JavaScriptSerializer
                {
                    MaxJsonLength = settings.MaximumPayloadLength,
                    RecursionLimit = 16
                };
                var root = Object(serializer.DeserializeObject(json));
                ExactKeys(root, "schemaVersion", "windows", "calendars");
                if (Number(root["schemaVersion"]) != 2) throw new AvailabilityFailure("RESULT_INVALID");
                var windows = Array(root["windows"]).Select(item =>
                {
                    var fields = Object(item);
                    ExactKeys(fields, "startUtc", "endUtc");
                    return new AvailableSlot(ReadTimestamp(fields["startUtc"]), ReadTimestamp(fields["endUtc"]));
                }).ToArray();
                var calendarValues = Array(root["calendars"]);
                var expectedRoles = query.Mode == InterviewMode.Online
                    ? new[] { "TA" } : new[] { "TA", "Room" };
                if (calendarValues.Count != expectedRoles.Length)
                    throw new AvailabilityFailure("RESULT_INVALID");
                var calendars = calendarValues.Select((value, index) =>
                {
                    var fields = Object(value);
                    ExactKeys(fields, "role", "intervals");
                    if (!string.Equals(Text(fields["role"]), expectedRoles[index], StringComparison.Ordinal))
                        throw new AvailabilityFailure("RESULT_INVALID");
                    var intervals = Array(fields["intervals"]).Select(intervalValue =>
                    {
                        var interval = Object(intervalValue);
                        ExactKeys(interval, "startUtc", "endUtc", "state");
                        return new AvailabilityInterval(ReadTimestamp(interval["startUtc"]),
                            ReadTimestamp(interval["endUtc"]), Text(interval["state"]));
                    }).ToArray();
                    return new CalendarAvailability(expectedRoles[index], intervals);
                }).ToArray();

                if (windows.Length > settings.MaximumSlotCount ||
                    calendars.Any(calendar => calendar.Intervals.Count > settings.MaximumSlotCount))
                    throw new AvailabilityFailure("RESULT_TOO_LARGE");
                var result = windows.Length == 0
                    ? AvailabilityResult.NoSlots("NO_COMMON_SLOT", calendars)
                    : AvailabilityResult.Available(windows, calendars);
                var canonical = Serialize(result, settings.MaximumSlotCount, settings.MaximumPayloadLength);
                if (!string.Equals(canonical, json, StringComparison.Ordinal))
                    throw new AvailabilityFailure("RESULT_INVALID");
                ValidateWindows(windows, calendars, query);
                return result;
            }
            catch (AvailabilityFailure) { throw; }
            catch (Exception error) when (error is ArgumentException || error is InvalidOperationException ||
                error is FormatException || error is NullReferenceException || error is InvalidCastException)
            {
                throw new AvailabilityFailure("RESULT_INVALID");
            }
        }

        private static void ValidateWindows(IReadOnlyList<AvailableSlot> windows,
            IReadOnlyList<CalendarAvailability> calendars, AvailabilityQuery query)
        {
            var expected = calendars[0].Intervals.Where(interval => interval.State == "Free")
                .Select(interval => new AvailableSlot(interval.StartUtc, interval.EndUtc)).ToList();
            foreach (var calendar in calendars.Skip(1))
            {
                var intersections = new List<AvailableSlot>();
                foreach (var left in expected)
                foreach (var right in calendar.Intervals.Where(interval => interval.State == "Free"))
                {
                    var start = left.StartUtc > right.StartUtc ? left.StartUtc : right.StartUtc;
                    var end = left.EndUtc < right.EndUtc ? left.EndUtc : right.EndUtc;
                    if (start < end) intersections.Add(new AvailableSlot(start, end));
                }
                expected = Merge(intersections);
            }
            expected = Merge(expected);
            if (windows.Count != expected.Count ||
                windows.Where((window, index) => window.StartUtc != expected[index].StartUtc ||
                    window.EndUtc != expected[index].EndUtc).Any())
                throw new AvailabilityFailure("RESULT_INVALID");
            foreach (var calendar in calendars)
            {
                AvailabilityInterval? previous = null;
                foreach (var interval in calendar.Intervals)
                {
                    if (interval.StartUtc < query.StartUtc || interval.EndUtc > query.EndUtc ||
                        previous != null && Compare(previous, interval) > 0)
                        throw new AvailabilityFailure("RESULT_INVALID");
                    previous = interval;
                }
                var coverage = calendar.Intervals.OrderBy(interval => interval.StartUtc)
                    .ThenBy(interval => interval.EndUtc).ToArray();
                var cursor = query.StartUtc;
                foreach (var interval in coverage)
                {
                    if (interval.StartUtc > cursor) throw new AvailabilityFailure("RESULT_INVALID");
                    if (interval.EndUtc > cursor) cursor = interval.EndUtc;
                }
                if (cursor < query.EndUtc) throw new AvailabilityFailure("RESULT_INVALID");
                var free = calendar.Intervals.Where(interval => interval.State == "Free").ToArray();
                if (free.Zip(free.Skip(1), (left, right) => left.EndUtc > right.StartUtc)
                        .Any(overlap => overlap) ||
                    free.Any(interval => calendar.Intervals.Any(other => other.State != "Free" &&
                        interval.StartUtc < other.EndUtc && interval.EndUtc > other.StartUtc)))
                    throw new AvailabilityFailure("RESULT_INVALID");
            }
        }

        private static int Compare(AvailabilityInterval left, AvailabilityInterval right)
        {
            var start = left.StartUtc.CompareTo(right.StartUtc);
            if (start != 0) return start;
            var end = left.EndUtc.CompareTo(right.EndUtc);
            return end != 0 ? end : StringComparer.Ordinal.Compare(left.State, right.State);
        }

        private static List<AvailableSlot> Merge(IEnumerable<AvailableSlot> source)
        {
            var merged = new List<AvailableSlot>();
            foreach (var interval in source.OrderBy(slot => slot.StartUtc).ThenBy(slot => slot.EndUtc))
            {
                var previous = merged.LastOrDefault();
                if (previous == null || interval.StartUtc > previous.EndUtc)
                    merged.Add(interval);
                else if (interval.EndUtc > previous.EndUtc)
                    merged[merged.Count - 1] = new AvailableSlot(previous.StartUtc, interval.EndUtc);
            }
            return merged;
        }

        private static void ValidateInterval(DateTime start, DateTime end)
        {
            if (start.Kind != DateTimeKind.Utc || end.Kind != DateTimeKind.Utc || end <= start)
                throw new AvailabilityFailure("RESULT_INVALID");
        }

        private static string Stamp(DateTime value) => value.ToString(TimestampFormat, CultureInfo.InvariantCulture);

        private static DateTime ReadTimestamp(object? value)
        {
            var text = Text(value);
            if (!DateTime.TryParseExact(text, TimestampFormat, CultureInfo.InvariantCulture,
                DateTimeStyles.AssumeUniversal | DateTimeStyles.AdjustToUniversal, out var parsed))
                throw new AvailabilityFailure("RESULT_INVALID");
            return DateTime.SpecifyKind(parsed, DateTimeKind.Utc);
        }

        private static Dictionary<string, object?> Object(object? value)
        {
            if (!(value is System.Collections.IDictionary dictionary))
                throw new AvailabilityFailure("RESULT_INVALID");
            var result = new Dictionary<string, object?>(StringComparer.Ordinal);
            foreach (System.Collections.DictionaryEntry entry in dictionary)
            {
                if (!(entry.Key is string key) || result.ContainsKey(key))
                    throw new AvailabilityFailure("RESULT_INVALID");
                result.Add(key, entry.Value);
            }
            return result;
        }

        private static IReadOnlyList<object?> Array(object? value)
        {
            if (!(value is System.Collections.IList list))
                throw new AvailabilityFailure("RESULT_INVALID");
            return list.Cast<object?>().ToArray();
        }

        private static void ExactKeys(Dictionary<string, object?> fields, params string[] keys)
        {
            if (fields.Count != keys.Length || keys.Any(key => !fields.ContainsKey(key)))
                throw new AvailabilityFailure("RESULT_INVALID");
        }

        private static int Number(object? value) =>
            value is int integer ? integer : throw new AvailabilityFailure("RESULT_INVALID");

        private static string Text(object? value) =>
            value as string ?? throw new AvailabilityFailure("RESULT_INVALID");
    }

    public static class AvailabilityMutationPolicy
    {
        private static readonly HashSet<string> CreateFieldSet = new HashSet<string>(new[]
        {
            "os_sr_avq_ta", "os_sr_avq_loc", "os_sr_avq_mod",
            "os_sr_avq_strt", "os_sr_avq_end", "os_sr_avq_dur", "os_sr_avq_corr", "os_sr_avqid"
        }, StringComparer.Ordinal);

        private static readonly HashSet<string> ResultFieldSet = new HashSet<string>(new[]
        {
            "os_sr_avq_stat", "os_sr_avq_rsn", "os_sr_avq_err",
            "os_sr_avq_slts", "os_sr_avq_qat", "os_sr_avq_exp", "os_sr_avq_corr"
        }, StringComparer.Ordinal);

        public static bool IsCreateCaller(Guid caller, Guid initiating, Guid integrationUser) =>
            caller != Guid.Empty && caller != integrationUser && caller == initiating;

        public static bool IsResultUpdateCaller(Guid caller, Guid initiating, Guid integrationUser) =>
            caller != Guid.Empty && caller == initiating && caller == integrationUser;

        public static bool IsCreateFieldSetAllowed(IEnumerable<string> fields) =>
            fields.All(CreateFieldSet.Contains);

        public static bool IsResultFieldSetAllowed(IEnumerable<string> fields) =>
            fields.Any() && fields.All(ResultFieldSet.Contains);

        public static bool IsTerminalTransition(QueryState current, QueryState next) =>
            current == QueryState.Pending &&
            (next == QueryState.Available || next == QueryState.NoSlots || next == QueryState.Failed);
    }
}
