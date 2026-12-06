using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Net.Mail;
using System.Web.Script.Serialization;

namespace os_sr_avqg
{
    public sealed class GraphCalendarRequest
    {
        public GraphCalendarRequest(string method, string path, string? body,
            IDictionary<string, string>? headers = null)
        {
            if (string.IsNullOrWhiteSpace(method) || string.IsNullOrWhiteSpace(path) ||
                !path.StartsWith("/v1.0/", StringComparison.Ordinal) ||
                path.IndexOf("://", StringComparison.Ordinal) >= 0 ||
                path.IndexOfAny(new[] { '\r', '\n' }) >= 0)
                throw new AvailabilityFailure("INVALID_REQUEST");
            Method = method;
            Path = path;
            Body = body;
            Headers = new Dictionary<string, string>(headers ??
                new Dictionary<string, string>(), StringComparer.OrdinalIgnoreCase);
        }

        public string Method { get; }
        public string Path { get; }
        public string? Body { get; }
        public IReadOnlyDictionary<string, string> Headers { get; }
    }

    public sealed class GraphCalendarResponse
    {
        public GraphCalendarResponse(int statusCode, string? body)
        {
            StatusCode = statusCode;
            Body = body;
        }

        public int StatusCode { get; }
        public string? Body { get; }
    }

    public interface IGraphCalendarTransport
    {
        GraphCalendarResponse Send(GraphCalendarRequest request);
    }

    public interface IGraphCalendarConditionalUpdateTransport : IGraphCalendarTransport
    {
        GraphCalendarResponse SendConditionalPatch(GraphCalendarRequest request, string entityTag);
    }

    public sealed class GraphCalendarBookingConfiguration
    {
        public GraphCalendarBookingConfiguration(string organizerMailbox, Guid propertySetId)
        {
            OrganizerMailbox = NormalizeMailbox(organizerMailbox);
            if (propertySetId == Guid.Empty)
                throw new AvailabilityFailure("CONFIGURATION_INVALID");
            CorrelationPropertyId = "String {" + propertySetId.ToString("D").ToUpperInvariant() +
                "} Name os_sr_bookingCorrelationId";
        }

        public string OrganizerMailbox { get; }
        public string CorrelationPropertyId { get; }

        private static string NormalizeMailbox(string value)
        {
            if (string.IsNullOrWhiteSpace(value)) throw new AvailabilityFailure("CONFIGURATION_INVALID");
            try
            {
                var address = new MailAddress(value.Trim()).Address;
                if (!string.Equals(address, value.Trim(), StringComparison.OrdinalIgnoreCase))
                    throw new AvailabilityFailure("CONFIGURATION_INVALID");
                return address.ToLowerInvariant();
            }
            catch (FormatException)
            {
                throw new AvailabilityFailure("CONFIGURATION_INVALID");
            }
        }
    }

    public sealed class GraphCalendarAttendee
    {
        internal GraphCalendarAttendee(string email, string type, string response)
        {
            Email = email;
            Type = type;
            Response = response;
        }

        public string Email { get; }
        public string Type { get; }
        public string Response { get; }
    }

    public sealed class GraphCalendarEvent
    {
        internal GraphCalendarEvent(string id, string transactionId, string correlationId,
            DateTime startUtc, DateTime endUtc, IReadOnlyList<GraphCalendarAttendee> attendees, bool isOnlineMeeting,
            string? onlineMeetingProvider, string? joinUrl, string? entityTag)
        {
            Id = id;
            TransactionId = transactionId;
            CorrelationId = correlationId;
            StartUtc = startUtc;
            EndUtc = endUtc;
            Attendees = attendees;
            IsOnlineMeeting = isOnlineMeeting;
            OnlineMeetingProvider = onlineMeetingProvider;
            JoinUrl = joinUrl;
            EntityTag = entityTag;
        }

        public string Id { get; }
        public string TransactionId { get; }
        public string CorrelationId { get; }
        public DateTime StartUtc { get; }
        public DateTime EndUtc { get; }
        public IReadOnlyList<GraphCalendarAttendee> Attendees { get; }
        public bool IsOnlineMeeting { get; }
        public string? OnlineMeetingProvider { get; }
        public string? JoinUrl { get; }
        public string? EntityTag { get; }
    }

    internal sealed class GraphCalendarProviderFailure : Exception
    {
        public GraphCalendarProviderFailure(string code, bool outcomeUnknown = false)
            : base(code)
        {
            Code = code;
            OutcomeUnknown = outcomeUnknown;
        }

        public string Code { get; }
        public bool OutcomeUnknown { get; }
    }

    public sealed class GraphCalendarBookingAdapter
    {
        private const int MaximumResponseLength = 1048576;
        private const int BookingIntervalMinutes = AvailabilitySettings.IntervalMinutes;
        private const string ImmutableIdPreference = "IdType=\"ImmutableId\"";
        private static readonly string[] EventTimestampFormats =
        {
            "yyyy-MM-dd'T'HH:mm:ss",
            "yyyy-MM-dd'T'HH:mm:ss.FFFFFFF",
            "yyyy-MM-dd'T'HH:mm:ss'Z'",
            "yyyy-MM-dd'T'HH:mm:ss.FFFFFFF'Z'"
        };
        private readonly IGraphCalendarTransport transport;
        private readonly GraphCalendarBookingConfiguration configuration;
        private readonly JavaScriptSerializer serializer = new JavaScriptSerializer
        {
            MaxJsonLength = MaximumResponseLength,
            RecursionLimit = 32
        };

        public GraphCalendarBookingAdapter(IGraphCalendarTransport transport,
            GraphCalendarBookingConfiguration configuration)
        {
            this.transport = transport ?? throw new ArgumentNullException(nameof(transport));
            this.configuration = configuration ?? throw new ArgumentNullException(nameof(configuration));
        }

        internal AvailabilityResult RecheckAvailability(AvailabilityQuery query,
            AvailabilitySettings settings, Func<DateTime> utcNow)
        {
            GraphScheduleRequest request;
            try
            {
                request = GraphScheduleAdapter.CreateRequest(query, settings, utcNow(),
                    BookingIntervalMinutes);
            }
            catch (AvailabilityFailure failure)
            {
                return AvailabilityResult.Failed(failure.Category);
            }

            var body = Serialize(new Dictionary<string, object>
            {
                ["schedules"] = request.Schedules.ToArray(),
                ["startTime"] = new Dictionary<string, object>
                {
                    ["dateTime"] = request.Start,
                    ["timeZone"] = request.TimeZone
                },
                ["endTime"] = new Dictionary<string, object>
                {
                    ["dateTime"] = request.End,
                    ["timeZone"] = request.TimeZone
                },
                ["availabilityViewInterval"] = request.AvailabilityViewInterval
            });
            var response = Send("POST", OrganizerPath("/calendar/getSchedule"), body,
                new Dictionary<string, string>
                {
                    ["Content-Type"] = "application/json",
                    ["Prefer"] = "outlook.timezone=\"" + AvailabilitySettings.TimeZoneId +
                        "\", " + ImmutableIdPreference
                }, 200, false);
            return GraphScheduleAdapter.Evaluate(query, response.Body, settings, utcNow(),
                BookingIntervalMinutes);
        }

        internal GraphCalendarEvent? FindByCorrelation(Guid operationId)
        {
            var filter = "singleValueExtendedProperties/Any(ep: ep/id eq '" +
                configuration.CorrelationPropertyId + "' and ep/value eq '" +
                operationId.ToString("D") + "')";
            var expand = "singleValueExtendedProperties($filter=id eq '" +
                configuration.CorrelationPropertyId + "')";
            var path = OrganizerPath("/events") +
                "?$filter=" + Uri.EscapeDataString(filter) +
                "&$top=2&$select=id,transactionId,start,end,attendees,isOnlineMeeting,onlineMeetingProvider,onlineMeeting,isCancelled" +
                "&$expand=" + Uri.EscapeDataString(expand);
            var response = Send("GET", path, null, ReadHeaders(), 200, false);
            var document = ReadObject(ParseJson(response.Body));
            var values = ReadArray(Required(document, "value"));
            if (values.Count == 0) return null;
            if (values.Count != 1 || document.ContainsKey("@odata.nextLink"))
                throw new GraphCalendarProviderFailure("CORRELATION_AMBIGUOUS");
            return ReadEvent(values[0]);
        }

        internal GraphCalendarEvent GetEvent(string eventId)
        {
            var path = EventPath(eventId) + "?" + EventQuery();
            var response = Send("GET", path, null, ReadHeaders(), 200, false);
            return ReadEvent(ParseJson(response.Body));
        }

        internal string CreateEvent(CalendarBookingIntent intent)
        {
            var attendees = InternalAttendees(intent).Select(AttendeePayload).ToArray();
            var body = new Dictionary<string, object>
            {
                ["subject"] = "Round 1 interview",
                ["start"] = DateTimePayload(intent.SelectedStartUtc),
                ["end"] = DateTimePayload(intent.SelectedEndUtc),
                ["attendees"] = attendees,
                ["transactionId"] = intent.OperationId.ToString("D"),
                ["singleValueExtendedProperties"] = new[]
                {
                    new Dictionary<string, object>
                    {
                        ["id"] = configuration.CorrelationPropertyId,
                        ["value"] = intent.OperationId.ToString("D")
                    }
                }
            };
            if (intent.Mode == InterviewMode.Online)
            {
                body["isOnlineMeeting"] = true;
                body["onlineMeetingProvider"] = "teamsForBusiness";
            }

            var response = Send("POST", OrganizerPath("/calendar/events"), Serialize(body),
                WriteHeaders(), 201, true);
            try
            {
                var eventObject = ReadObject(ParseJson(response.Body));
                var id = RequiredString(eventObject, "id");
                if (eventObject.TryGetValue("transactionId", out var transactionId) &&
                    !string.Equals(ReadString(transactionId), intent.OperationId.ToString("D"),
                        StringComparison.OrdinalIgnoreCase))
                    throw InvalidResponse(true);
                return id;
            }
            catch (GraphCalendarProviderFailure failure)
            {
                throw new GraphCalendarProviderFailure(failure.Code, true);
            }
        }

        internal void AddCandidateAttendee(GraphCalendarEvent existingEvent,
            CalendarBookingIntent intent)
        {
            var entityTag = existingEvent.EntityTag!;
            if (!IsSafeEntityTag(entityTag) ||
                !(transport is IGraphCalendarConditionalUpdateTransport conditionalTransport))
                throw new GraphCalendarProviderFailure("ATTENDEE_UPDATE_CONCURRENCY_UNVERIFIED");

            var attendees = existingEvent.Attendees.Select(attendee => new Dictionary<string, object>
            {
                ["emailAddress"] = new Dictionary<string, object> { ["address"] = attendee.Email },
                ["type"] = attendee.Type
            }).ToList();
            attendees.Add(new Dictionary<string, object>
            {
                ["emailAddress"] = new Dictionary<string, object>
                {
                    ["address"] = intent.CandidateEmail
                },
                ["type"] = "required"
            });
            var headers = WriteHeaders();
            headers["If-Match"] = entityTag;
            SendConditionalPatch(conditionalTransport,
                new GraphCalendarRequest("PATCH", EventPath(existingEvent.Id),
                    Serialize(new Dictionary<string, object> { ["attendees"] = attendees }), headers),
                entityTag);
        }

        internal bool HasAcceptedRoom(GraphCalendarEvent calendarEvent, string roomEmail)
        {
            var matches = calendarEvent.Attendees.Where(attendee =>
                string.Equals(attendee.Email, NormalizeMailbox(roomEmail), StringComparison.Ordinal))
                .ToArray();
            if (matches.Length != 1 || matches[0].Type != "resource") return false;
            if (matches[0].Response == "declined")
                throw new GraphCalendarProviderFailure("ROOM_DECLINED");
            if (matches[0].Response != "accepted")
                throw new GraphCalendarProviderFailure("ROOM_RESPONSE_PENDING", true);
            return true;
        }

        internal string? VerifiedTeamsJoinUrl(GraphCalendarEvent calendarEvent)
        {
            if (!calendarEvent.IsOnlineMeeting ||
                !string.Equals(calendarEvent.OnlineMeetingProvider, "teamsForBusiness",
                    StringComparison.Ordinal) ||
                !IsTeamsJoinUrl(calendarEvent.JoinUrl))
                return null;
            return calendarEvent.JoinUrl;
        }

        internal bool HasCandidateAttendee(GraphCalendarEvent calendarEvent, string candidateEmail)
        {
            var matches = calendarEvent.Attendees.Where(attendee =>
                string.Equals(attendee.Email, NormalizeMailbox(candidateEmail), StringComparison.Ordinal))
                .ToArray();
            if (matches.Length > 1 || matches.Any(attendee => attendee.Type != "required"))
                throw InvalidResponse(true);
            return matches.Length == 1;
        }

        internal bool HasRequiredTa(GraphCalendarEvent calendarEvent, string taEmail)
        {
            var matches = calendarEvent.Attendees.Where(attendee =>
                string.Equals(attendee.Email, NormalizeMailbox(taEmail), StringComparison.Ordinal))
                .ToArray();
            return matches.Length == 1 && matches[0].Type == "required";
        }

        internal bool HasExpectedAttendees(GraphCalendarEvent calendarEvent,
            CalendarBookingIntent intent, bool candidateExpected)
        {
            var expected = new Dictionary<string, string>(StringComparer.Ordinal);
            var taEmail = NormalizeMailbox(intent.Query.TaEmail!);
            expected.Add(taEmail, "required");
            if (intent.Mode == InterviewMode.Onsite)
                expected.Add(NormalizeMailbox(intent.Query.RoomEmail!), "resource");
            if (candidateExpected)
            {
                var candidateEmail = NormalizeMailbox(intent.CandidateEmail);
                if (expected.ContainsKey(candidateEmail)) return false;
                expected.Add(candidateEmail, "required");
            }

            if (calendarEvent.Attendees.Count != expected.Count) return false;
            var seen = new HashSet<string>(StringComparer.Ordinal);
            foreach (var attendee in calendarEvent.Attendees)
            {
                if (!expected.TryGetValue(attendee.Email, out var type) ||
                    !string.Equals(type, attendee.Type, StringComparison.Ordinal) ||
                    !seen.Add(attendee.Email))
                    return false;
            }
            return seen.Count == expected.Count;
        }

        internal string CorrelationId => configuration.CorrelationPropertyId;

        private GraphCalendarEvent ReadEvent(object value)
        {
            var fields = ReadObject(value);
            if (fields.TryGetValue("isCancelled", out var rawCancelled) &&
                ReadBoolean(rawCancelled))
                throw new GraphCalendarProviderFailure("CORRELATED_EVENT_CANCELLED", true);
            var id = RequiredString(fields, "id");
            var transactionId = RequiredString(fields, "transactionId");
            var startUtc = ReadEventDateTime(Required(fields, "start"));
            var endUtc = ReadEventDateTime(Required(fields, "end"));
            if (endUtc <= startUtc) throw InvalidResponse(true);
            var attendees = fields.TryGetValue("attendees", out var rawAttendees)
                ? ReadArray(rawAttendees).Select(ReadAttendee).ToArray()
                : throw InvalidResponse(true);
            var online = fields.TryGetValue("isOnlineMeeting", out var rawOnline) &&
                ReadBoolean(rawOnline);
            var provider = OptionalString(fields, "onlineMeetingProvider");
            var entityTag = OptionalString(fields, "@odata.etag");
            string? joinUrl = null;
            if (fields.TryGetValue("onlineMeeting", out var rawMeeting) && rawMeeting != null)
            {
                var meeting = ReadObject(rawMeeting);
                joinUrl = OptionalString(meeting, "joinUrl");
            }

            var extensionValues = fields.TryGetValue("singleValueExtendedProperties", out var rawExtensions)
                ? ReadArray(rawExtensions).Select(ReadObject).Where(extension =>
                    string.Equals(OptionalString(extension, "id"), configuration.CorrelationPropertyId,
                        StringComparison.Ordinal)).ToArray()
                : Array.Empty<Dictionary<string, object>>();
            if (extensionValues.Length != 1)
                throw InvalidResponse(true);
            var correlation = RequiredString(extensionValues[0], "value");
            if (!Guid.TryParseExact(correlation, "D", out var parsedCorrelation) ||
                !string.Equals(parsedCorrelation.ToString("D"), transactionId,
                    StringComparison.OrdinalIgnoreCase))
                throw InvalidResponse(true);
            return new GraphCalendarEvent(id, transactionId, correlation, startUtc, endUtc,
                Array.AsReadOnly(attendees), online, provider, joinUrl, entityTag);
        }

        private static GraphCalendarResponse SendConditionalPatch(
            IGraphCalendarConditionalUpdateTransport conditionalTransport,
            GraphCalendarRequest request, string entityTag)
        {
            GraphCalendarResponse response;
            try
            {
                response = conditionalTransport.SendConditionalPatch(request, entityTag);
            }
            catch (TimeoutException)
            {
                throw new GraphCalendarProviderFailure("PROVIDER_TIMEOUT", true);
            }
            catch (Exception)
            {
                throw new GraphCalendarProviderFailure("PROVIDER_UNAVAILABLE", true);
            }

            if (response.StatusCode == 412)
                throw new GraphCalendarProviderFailure("ATTENDEE_UPDATE_CONFLICT");
            if (response.StatusCode != 200)
                throw new GraphCalendarProviderFailure(ProviderError(response.StatusCode),
                    response.StatusCode >= 500 || response.StatusCode == 408 ||
                        response.StatusCode == 429);
            if (response.Body == null || response.Body.Length > MaximumResponseLength)
                throw InvalidResponse(true);
            return response;
        }

        private static DateTime ReadEventDateTime(object value)
        {
            var fields = ReadObject(value);
            var dateTime = RequiredString(fields, "dateTime");
            var timeZone = RequiredString(fields, "timeZone");
            if (!string.Equals(timeZone, AvailabilitySettings.TimeZoneId, StringComparison.Ordinal) &&
                !string.Equals(timeZone, "UTC", StringComparison.Ordinal))
                throw new GraphCalendarProviderFailure("PROVIDER_TIMEZONE_UNSUPPORTED", true);
            if (!DateTime.TryParseExact(dateTime, EventTimestampFormats,
                    CultureInfo.InvariantCulture, DateTimeStyles.None, out var parsed))
                throw InvalidResponse(true);
            if (string.Equals(timeZone, "UTC", StringComparison.Ordinal))
                return DateTime.SpecifyKind(parsed, DateTimeKind.Utc);

            var timestamp = DateTime.SpecifyKind(parsed, DateTimeKind.Unspecified);
            TimeZoneInfo zone;
            try
            {
                zone = TimeZoneInfo.FindSystemTimeZoneById(AvailabilitySettings.TimeZoneId);
            }
            catch (TimeZoneNotFoundException)
            {
                throw new GraphCalendarProviderFailure("PROVIDER_TIMEZONE_UNSUPPORTED", true);
            }
            catch (InvalidTimeZoneException)
            {
                throw new GraphCalendarProviderFailure("PROVIDER_TIMEZONE_UNSUPPORTED", true);
            }
            if (zone.IsInvalidTime(timestamp) || zone.IsAmbiguousTime(timestamp))
                throw new GraphCalendarProviderFailure("PROVIDER_TIMEZONE_UNSUPPORTED", true);
            return TimeZoneInfo.ConvertTimeToUtc(timestamp, zone);
        }

        private static bool IsSafeEntityTag(string? value)
        {
            if (value == null || value.Length == 0 || value.Length > 1024)
                return false;
            var quoted = value[0] == '"' && value[value.Length - 1] == '"';
            var weakQuoted = value.StartsWith("W/\"", StringComparison.Ordinal) &&
                value[value.Length - 1] == '"';
            return (quoted || weakQuoted) &&
                value.All(character => character >= 0x20 && character != 0x7f);
        }

        private static GraphCalendarAttendee ReadAttendee(object value)
        {
            var fields = ReadObject(value);
            var emailAddress = ReadObject(Required(fields, "emailAddress"));
            var email = NormalizeMailbox(RequiredString(emailAddress, "address"));
            var type = RequiredString(fields, "type");
            string response = "notResponded";
            if (fields.TryGetValue("status", out var rawStatus) && rawStatus != null)
            {
                var status = ReadObject(rawStatus);
                response = OptionalString(status, "response") ?? "notResponded";
            }
            return new GraphCalendarAttendee(email, type, response);
        }

        private GraphCalendarResponse Send(string method, string path, string? body,
            IDictionary<string, string> headers, int expectedStatus, bool sideEffect)
        {
            GraphCalendarResponse response;
            try
            {
                response = transport.Send(new GraphCalendarRequest(method, path, body, headers));
            }
            catch (TimeoutException)
            {
                throw new GraphCalendarProviderFailure("PROVIDER_TIMEOUT", sideEffect);
            }
            catch (Exception)
            {
                throw new GraphCalendarProviderFailure("PROVIDER_UNAVAILABLE", sideEffect);
            }
            if (response.StatusCode != expectedStatus)
                throw new GraphCalendarProviderFailure(ProviderError(response.StatusCode),
                    sideEffect && (response.StatusCode >= 500 || response.StatusCode == 408 ||
                        response.StatusCode == 429));
            if (response.Body == null || response.Body.Length > MaximumResponseLength)
                throw InvalidResponse(sideEffect);
            return response;
        }

        private string OrganizerPath(string suffix) =>
            "/v1.0/users/" + Uri.EscapeDataString(configuration.OrganizerMailbox) + suffix;

        private string EventPath(string eventId)
        {
            if (string.IsNullOrWhiteSpace(eventId)) throw InvalidResponse(true);
            return OrganizerPath("/events/" + Uri.EscapeDataString(eventId));
        }

        private string EventQuery() =>
            "$select=id,transactionId,start,end,attendees,isOnlineMeeting,onlineMeetingProvider,onlineMeeting,isCancelled" +
            "&$expand=" + Uri.EscapeDataString("singleValueExtendedProperties($filter=id eq '" +
                configuration.CorrelationPropertyId + "')");

        private Dictionary<string, string> ReadHeaders() => new Dictionary<string, string>
        {
            ["Prefer"] = "outlook.timezone=\"" + AvailabilitySettings.TimeZoneId +
                "\", " + ImmutableIdPreference
        };

        private Dictionary<string, string> WriteHeaders()
        {
            var headers = ReadHeaders();
            headers["Content-Type"] = "application/json";
            return headers;
        }

        private static object AttendeePayload(GraphCalendarAttendee attendee) =>
            new Dictionary<string, object>
            {
                ["emailAddress"] = new Dictionary<string, object> { ["address"] = attendee.Email },
                ["type"] = attendee.Type
            };

        private static object DateTimePayload(DateTime value)
        {
            if (value.Kind != DateTimeKind.Utc) throw new AvailabilityFailure("INVALID_REQUEST");
            var zone = TimeZoneInfo.FindSystemTimeZoneById(AvailabilitySettings.TimeZoneId);
            return new Dictionary<string, object>
            {
                ["dateTime"] = TimeZoneInfo.ConvertTimeFromUtc(value, zone)
                    .ToString("yyyy-MM-dd'T'HH:mm:ss", CultureInfo.InvariantCulture),
                ["timeZone"] = AvailabilitySettings.TimeZoneId
            };
        }

        private static IEnumerable<GraphCalendarAttendee> InternalAttendees(CalendarBookingIntent intent)
        {
            yield return new GraphCalendarAttendee(NormalizeMailbox(intent.Query.TaEmail!), "required",
                "notResponded");
            if (intent.Mode == InterviewMode.Onsite)
                yield return new GraphCalendarAttendee(NormalizeMailbox(intent.Query.RoomEmail!), "resource",
                    "notResponded");
        }

        private string Serialize(object value) => serializer.Serialize(value);

        private object ParseJson(string? json)
        {
            if (string.IsNullOrWhiteSpace(json) || json!.Length > MaximumResponseLength)
                throw InvalidResponse();
            try
            {
                return serializer.DeserializeObject(json) ?? throw InvalidResponse();
            }
            catch (GraphCalendarProviderFailure)
            {
                throw;
            }
            catch (Exception)
            {
                throw InvalidResponse();
            }
        }

        private static Dictionary<string, object> ReadObject(object? value)
        {
            if (!(value is Dictionary<string, object> fields))
                throw InvalidResponse();
            return fields;
        }

        private static IReadOnlyList<object> ReadArray(object? value)
        {
            if (!(value is IList items))
                throw InvalidResponse();
            return Array.AsReadOnly(items.Cast<object>().ToArray());
        }

        private static object Required(Dictionary<string, object> fields, string name)
        {
            if (!fields.TryGetValue(name, out var value) || value == null)
                throw InvalidResponse();
            return value;
        }

        private static string RequiredString(Dictionary<string, object> fields, string name) =>
            ReadString(Required(fields, name));

        private static string? OptionalString(Dictionary<string, object> fields, string name)
        {
            if (!fields.TryGetValue(name, out var value) || value == null) return null;
            return ReadString(value);
        }

        private static string ReadString(object value)
        {
            if (!(value is string text) || text.Length == 0)
                throw InvalidResponse();
            return text;
        }

        private static bool ReadBoolean(object value)
        {
            if (!(value is bool result)) throw InvalidResponse();
            return result;
        }

        private static bool IsTeamsJoinUrl(string? value)
        {
            if (!Uri.TryCreate(value, UriKind.Absolute, out var uri) ||
                uri.Scheme != Uri.UriSchemeHttps || uri.UserInfo.Length != 0 ||
                uri.Host != "teams.microsoft.com" || string.IsNullOrWhiteSpace(uri.AbsolutePath))
                return false;
            return true;
        }

        private static string NormalizeMailbox(string value)
        {
            if (string.IsNullOrWhiteSpace(value)) throw InvalidResponse();
            try
            {
                var address = new MailAddress(value.Trim()).Address;
                if (!string.Equals(address, value.Trim(), StringComparison.OrdinalIgnoreCase))
                    throw InvalidResponse();
                return address.ToLowerInvariant();
            }
            catch (FormatException)
            {
                throw InvalidResponse();
            }
        }

        private static string ProviderError(int statusCode)
        {
            if (statusCode == 401) return "PROVIDER_AUTH";
            if (statusCode == 403) return "PROVIDER_PERMISSION";
            if (statusCode == 404) return "MAILBOX_NOT_FOUND";
            if (statusCode == 429) return "PROVIDER_THROTTLED";
            return statusCode >= 500 || statusCode == 408
                ? "PROVIDER_UNAVAILABLE" : "PROVIDER_RESPONSE_INVALID";
        }

        private static GraphCalendarProviderFailure InvalidResponse(bool outcomeUnknown = false) =>
            new GraphCalendarProviderFailure("PROVIDER_RESPONSE_INVALID", outcomeUnknown);
    }
}
