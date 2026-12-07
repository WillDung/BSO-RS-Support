#pragma warning disable SYSLIB0014
using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Mail;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;

namespace os_sr_avqg.BookingTransport
{
    public sealed class GraphHttpActionInvokerConfiguration
    {
        private static readonly Regex LogicalName = new Regex(
            "^[A-Za-z][A-Za-z0-9_]{0,99}$", RegexOptions.CultureInvariant);
        private static readonly Regex IdentityReference = new Regex(
            "^[A-Za-z][A-Za-z0-9_.-]{0,127}$", RegexOptions.CultureInvariant);

        public GraphHttpActionInvokerConfiguration(bool enabled = false,
            string? connectionReferenceLogicalName = null, string? organizerMailbox = null,
            string? identityConfigurationReference = null, int timeoutSeconds = 30,
            bool conditionalHeadersPreserved = false, Guid correlationPropertySetId = default)
        {
            Enabled = enabled;
            TimeoutSeconds = timeoutSeconds;
            ConditionalHeadersPreserved = conditionalHeadersPreserved;
            if (!enabled)
            {
                ConnectionReferenceLogicalName = "";
                OrganizerMailbox = "";
                IdentityConfigurationReference = "";
                CorrelationPropertyId = "";
                if (timeoutSeconds < 1 || timeoutSeconds > 120 || conditionalHeadersPreserved)
                    throw new InvalidOperationException("GRAPH_RUNTIME_CONFIGURATION_INVALID");
                return;
            }

            if (connectionReferenceLogicalName == null ||
                !LogicalName.IsMatch(connectionReferenceLogicalName) ||
                identityConfigurationReference == null ||
                !IdentityReference.IsMatch(identityConfigurationReference) ||
                timeoutSeconds < 1 || timeoutSeconds > 120 ||
                correlationPropertySetId == Guid.Empty)
                throw new InvalidOperationException("GRAPH_RUNTIME_CONFIGURATION_INVALID");

            ConnectionReferenceLogicalName = connectionReferenceLogicalName;
            IdentityConfigurationReference = identityConfigurationReference;
            OrganizerMailbox = NormalizeMailbox(organizerMailbox);
            CorrelationPropertyId = "String {" +
                correlationPropertySetId.ToString("D").ToUpperInvariant() +
                "} Name os_sr_bookingCorrelationId";
        }

        public static GraphHttpActionInvokerConfiguration Disabled =>
            new GraphHttpActionInvokerConfiguration();

        public bool Enabled { get; }
        public string ConnectionReferenceLogicalName { get; }
        public string OrganizerMailbox { get; }
        public string IdentityConfigurationReference { get; }
        public string CorrelationPropertyId { get; }
        public int TimeoutSeconds { get; }
        public bool ConditionalHeadersPreserved { get; }

        private static string NormalizeMailbox(string? value)
        {
            var mailbox = value?.Trim();
            if (string.IsNullOrEmpty(mailbox))
                throw new InvalidOperationException("GRAPH_RUNTIME_CONFIGURATION_INVALID");
            try
            {
                var address = new MailAddress(mailbox).Address ??
                    throw new InvalidOperationException("GRAPH_RUNTIME_CONFIGURATION_INVALID");
                if (!string.Equals(address, mailbox, StringComparison.OrdinalIgnoreCase))
                    throw new InvalidOperationException("GRAPH_RUNTIME_CONFIGURATION_INVALID");
                return address.ToLowerInvariant();
            }
            catch (FormatException)
            {
                throw new InvalidOperationException("GRAPH_RUNTIME_CONFIGURATION_INVALID");
            }
        }
    }

    public interface IGraphServerAuthorization
    {
        string IdentityConfigurationReference { get; }
        void ApplyAuthorization(HttpWebRequest request);
    }

    internal interface IGraphHttpRequestExecutor
    {
        GraphConnectorActionResponse Send(HttpWebRequest request, byte[] requestBody,
            int maximumResponseBytes);
    }

    internal sealed class HttpWebRequestGraphExecutor : IGraphHttpRequestExecutor
    {
        private static readonly UTF8Encoding StrictUtf8 = new UTF8Encoding(false, true);

        public GraphConnectorActionResponse Send(HttpWebRequest request, byte[] requestBody,
            int maximumResponseBytes)
        {
            if (requestBody.Length > 0)
            {
                using (var stream = request.GetRequestStream())
                    stream.Write(requestBody, 0, requestBody.Length);
            }

            HttpWebResponse response;
            try
            {
                response = (HttpWebResponse)request.GetResponse();
            }
            catch (WebException exception)
            {
                if (!(exception.Response is HttpWebResponse errorResponse))
                    throw;
                response = errorResponse;
            }

            using (response)
            {
                var body = ReadBoundedResponse(response, maximumResponseBytes);
                var status = (int)response.StatusCode;
                return new GraphConnectorActionResponse(status, body, response.ResponseUri,
                    status >= 300 && status < 400 ? 1 : 0);
            }
        }

        private static string? ReadBoundedResponse(HttpWebResponse response, int maximumBytes)
        {
            if (response.ContentLength > maximumBytes)
                throw new InvalidOperationException("GRAPH_RESPONSE_TOO_LARGE");
            using (var stream = response.GetResponseStream())
            {
                if (stream == null) return null;
                using (var output = new MemoryStream())
                {
                    var buffer = new byte[16384];
                    while (true)
                    {
                        var read = stream.Read(buffer, 0, buffer.Length);
                        if (read == 0) break;
                        if (output.Length + read > maximumBytes)
                            throw new InvalidOperationException("GRAPH_RESPONSE_TOO_LARGE");
                        output.Write(buffer, 0, read);
                    }

                    try
                    {
                        return StrictUtf8.GetString(output.ToArray());
                    }
                    catch (DecoderFallbackException)
                    {
                        throw new InvalidOperationException("GRAPH_RESPONSE_ENCODING_INVALID");
                    }
                }
            }
        }
    }

    public sealed class GraphHttpWithEntraIdActionInvoker :
        IHttpWithEntraIdActionInvoker, IDisposable
    {
        private readonly GraphHttpActionInvokerConfiguration configuration;
        private readonly IGraphServerAuthorization? authorization;
        private readonly IGraphHttpRequestExecutor? executor;
        private readonly bool syntheticExecutor;

        public GraphHttpWithEntraIdActionInvoker(
            GraphHttpActionInvokerConfiguration configuration,
            IGraphServerAuthorization? authorization = null)
            : this(configuration, authorization, configuration != null && configuration.Enabled
                ? new HttpWebRequestGraphExecutor() : null, false)
        {
        }

        internal GraphHttpWithEntraIdActionInvoker(
            GraphHttpActionInvokerConfiguration configuration,
            IGraphServerAuthorization? authorization, IGraphHttpRequestExecutor syntheticExecutor)
            : this(configuration, authorization, syntheticExecutor, true)
        {
        }

        private GraphHttpWithEntraIdActionInvoker(
            GraphHttpActionInvokerConfiguration configuration,
            IGraphServerAuthorization? authorization, IGraphHttpRequestExecutor? executor,
            bool syntheticExecutor)
        {
            this.configuration = configuration ??
                throw new ArgumentNullException(nameof(configuration));
            if (!configuration.Enabled)
            {
                if (authorization != null || executor != null)
                    throw new InvalidOperationException("GRAPH_RUNTIME_CONFIGURATION_INVALID");
                return;
            }

            if (authorization == null || executor == null ||
                !string.Equals(authorization.IdentityConfigurationReference,
                    configuration.IdentityConfigurationReference, StringComparison.Ordinal))
                throw new InvalidOperationException("GRAPH_RUNTIME_IDENTITY_UNBOUND");

            this.authorization = authorization;
            this.executor = executor;
            this.syntheticExecutor = syntheticExecutor;
        }

        public string ConfiguredHost => ServerGraphCalendarTransport.GraphHost;
        public bool SupportsNoRedirects => configuration.Enabled;
        public bool SupportsBoundedTimeout => configuration.Enabled;
        public bool SupportsResponseSizeLimit => configuration.Enabled;
        public bool PreservesConditionalHeaders => configuration.Enabled &&
            configuration.ConditionalHeadersPreserved;

        public GraphConnectorActionResponse Invoke(GraphConnectorActionRequest request)
        {
            if (!configuration.Enabled || authorization == null || executor == null)
                throw new InvalidOperationException("BOOKING_CONNECTOR_UNBOUND");
            if (request == null) throw new ArgumentNullException(nameof(request));
            ValidateActionRequest(request);

            var requestBody = Encoding.UTF8.GetBytes(request.Body ?? "");
            var httpRequest = WebRequest.CreateHttp(request.RequestUri);
            httpRequest.Method = request.Method;
            httpRequest.AllowAutoRedirect = false;
            httpRequest.Timeout = checked(request.TimeoutSeconds * 1000);
            httpRequest.ReadWriteTimeout = checked(request.TimeoutSeconds * 1000);
            httpRequest.ContentLength = requestBody.Length;
            httpRequest.KeepAlive = false;
            foreach (var header in request.Headers)
            {
                if (string.Equals(header.Key, "Content-Type", StringComparison.OrdinalIgnoreCase))
                    httpRequest.ContentType = header.Value;
                else
                    httpRequest.Headers[header.Key] = header.Value;
            }

            try
            {
                if (!string.Equals(authorization.IdentityConfigurationReference,
                    configuration.IdentityConfigurationReference, StringComparison.Ordinal))
                    throw new InvalidOperationException("GRAPH_RUNTIME_IDENTITY_UNBOUND");
                authorization.ApplyAuthorization(httpRequest);
                ValidateAuthorizedRequest(httpRequest, request);
                var response = executor.Send(httpRequest, requestBody,
                    ServerGraphCalendarTransport.MaximumResponseBytes);
                if (response.Body != null &&
                    Encoding.UTF8.GetByteCount(response.Body) >
                        ServerGraphCalendarTransport.MaximumResponseBytes)
                    throw new InvalidOperationException("GRAPH_RESPONSE_TOO_LARGE");
                return response;
            }
            catch (WebException exception) when (exception.Status == WebExceptionStatus.Timeout)
            {
                throw new TimeoutException("GRAPH_CONNECTOR_TIMEOUT");
            }
            catch (WebException exception) when (exception.Status == WebExceptionStatus.RequestCanceled)
            {
                throw new TimeoutException("GRAPH_CONNECTOR_TIMEOUT");
            }
        }

        public void Dispose()
        {
            if (syntheticExecutor && executor is IDisposable disposable)
                disposable.Dispose();
        }

        private void ValidateActionRequest(GraphConnectorActionRequest request)
        {
            var uri = request.RequestUri;
            var organizerPrefix = "/v1.0/users/" +
                Uri.EscapeDataString(configuration.OrganizerMailbox) + "/";
            if (request.ApiId != "/providers/Microsoft.PowerApps/apis/shared_webcontents" ||
                request.OperationId != "InvokeHttp" ||
                request.ConnectionReferenceLogicalName !=
                    configuration.ConnectionReferenceLogicalName ||
                request.Host != ServerGraphCalendarTransport.GraphHost ||
                uri.Scheme != Uri.UriSchemeHttps ||
                !string.Equals(uri.Host, ServerGraphCalendarTransport.GraphHost,
                    StringComparison.OrdinalIgnoreCase) ||
                uri.Port != 443 || uri.UserInfo.Length != 0 || uri.Fragment.Length != 0 ||
                !uri.AbsolutePath.StartsWith(organizerPrefix, StringComparison.Ordinal) ||
                request.FollowRedirects || request.RetryCount != 0 ||
                request.TimeoutSeconds != configuration.TimeoutSeconds ||
                request.MaximumResponseBytes != ServerGraphCalendarTransport.MaximumResponseBytes ||
                request.Headers.ContainsKey("Authorization"))
                throw new InvalidOperationException("GRAPH_REQUEST_NOT_ALLOWED");

            if (Encoding.UTF8.GetByteCount(request.Body ?? "") >
                ServerGraphCalendarTransport.MaximumResponseBytes)
                throw new InvalidOperationException("GRAPH_REQUEST_SIZE_INVALID");
            GraphCalendarRequestBodyPolicy.Validate(request, configuration.OrganizerMailbox,
                configuration.CorrelationPropertyId);
        }

        private static void ValidateAuthorizedRequest(HttpWebRequest httpRequest,
            GraphConnectorActionRequest request)
        {
            if (httpRequest.Method != request.Method ||
                !string.Equals(httpRequest.RequestUri.AbsoluteUri, request.RequestUri.AbsoluteUri,
                    StringComparison.Ordinal) ||
                httpRequest.AllowAutoRedirect ||
                !httpRequest.Headers[HttpRequestHeader.Authorization].StartsWith("Bearer ",
                    StringComparison.OrdinalIgnoreCase) ||
                !string.Equals(httpRequest.Headers["Prefer"],
                    request.Headers.TryGetValue("Prefer", out var prefer) ? prefer : null,
                    StringComparison.Ordinal))
                throw new InvalidOperationException("GRAPH_REQUEST_MUTATED_OR_AUTH_UNBOUND");

            foreach (var key in httpRequest.Headers.AllKeys)
            {
                if (string.Equals(key, "Host", StringComparison.OrdinalIgnoreCase))
                {
                    if (!string.Equals(httpRequest.Headers[key], request.RequestUri.Authority,
                            StringComparison.OrdinalIgnoreCase))
                        throw new InvalidOperationException("GRAPH_REQUEST_HEADER_INVALID");
                    continue;
                }
                if (string.Equals(key, "Content-Length", StringComparison.OrdinalIgnoreCase))
                {
                    if (!string.Equals(httpRequest.Headers[key],
                            Encoding.UTF8.GetByteCount(request.Body ?? "").ToString(
                                CultureInfo.InvariantCulture), StringComparison.Ordinal))
                        throw new InvalidOperationException("GRAPH_REQUEST_HEADER_INVALID");
                    continue;
                }
                if (string.Equals(key, "Connection", StringComparison.OrdinalIgnoreCase))
                {
                    if (!string.Equals(httpRequest.Headers[key], "close",
                            StringComparison.OrdinalIgnoreCase))
                        throw new InvalidOperationException("GRAPH_REQUEST_HEADER_INVALID");
                    continue;
                }
                if (!string.Equals(key, "Authorization", StringComparison.OrdinalIgnoreCase) &&
                    !string.Equals(key, "Prefer", StringComparison.OrdinalIgnoreCase) &&
                    !string.Equals(key, "If-Match", StringComparison.OrdinalIgnoreCase) &&
                    !string.Equals(key, "Content-Type", StringComparison.OrdinalIgnoreCase))
                    throw new InvalidOperationException("GRAPH_REQUEST_HEADER_INVALID");
            }

            var expectedEntityTag = request.Headers.TryGetValue("If-Match", out var entityTag)
                ? entityTag : null;
            if (!string.Equals(httpRequest.Headers["If-Match"], expectedEntityTag,
                    StringComparison.Ordinal) ||
                !string.Equals(httpRequest.ContentType,
                    request.Headers.TryGetValue("Content-Type", out var contentType)
                        ? contentType : null, StringComparison.Ordinal))
                throw new InvalidOperationException("GRAPH_CONDITIONAL_HEADER_INVALID");
        }
    }

    public sealed class GraphCalendarBookingComposition : IDisposable
    {
        private readonly GraphHttpWithEntraIdActionInvoker invoker;

        public GraphCalendarBookingComposition(
            GraphCalendarBookingConfiguration bookingConfiguration,
            GraphHttpActionInvokerConfiguration invokerConfiguration,
            IGraphServerAuthorization? authorization = null)
        {
            if (bookingConfiguration == null)
                throw new ArgumentNullException(nameof(bookingConfiguration));
            if (invokerConfiguration == null)
                throw new ArgumentNullException(nameof(invokerConfiguration));
            if (invokerConfiguration.Enabled &&
                (!string.Equals(invokerConfiguration.OrganizerMailbox,
                    bookingConfiguration.OrganizerMailbox, StringComparison.Ordinal) ||
                 !string.Equals(invokerConfiguration.CorrelationPropertyId,
                    bookingConfiguration.CorrelationPropertyId, StringComparison.Ordinal)))
                throw new InvalidOperationException("GRAPH_RUNTIME_CONFIGURATION_MISMATCH");

            invoker = new GraphHttpWithEntraIdActionInvoker(invokerConfiguration, authorization);
            var binding = new BookingGraphConnectorBinding(
                invokerConfiguration.ConnectionReferenceLogicalName,
                invokerConfiguration.Enabled, invokerConfiguration.TimeoutSeconds);
            Transport = new ServerGraphCalendarTransport(bookingConfiguration, binding, invoker);
            Adapter = new GraphCalendarBookingAdapter(Transport, bookingConfiguration);
        }

        public ServerGraphCalendarTransport Transport { get; }
        public GraphCalendarBookingAdapter Adapter { get; }

        public void Dispose() => invoker.Dispose();
    }

    internal static class GraphCalendarRequestBodyPolicy
    {
        internal static void Validate(GraphConnectorActionRequest request,
            string organizerMailbox, string correlationPropertyId)
        {
            if (request.Method == "GET")
            {
                if (request.Body != null)
                    throw new InvalidOperationException("GRAPH_REQUEST_BODY_NOT_ALLOWED");
                return;
            }

            Dictionary<string, object> body;
            try
            {
                var serializer = new JavaScriptSerializer
                {
                    MaxJsonLength = ServerGraphCalendarTransport.MaximumResponseBytes,
                    RecursionLimit = 16
                };
                body = serializer.DeserializeObject(request.Body ?? "") as
                    Dictionary<string, object> ??
                    throw new InvalidOperationException("GRAPH_REQUEST_BODY_INVALID");
            }
            catch (InvalidOperationException)
            {
                throw;
            }
            catch (Exception)
            {
                throw new InvalidOperationException("GRAPH_REQUEST_BODY_INVALID");
            }

            var prefix = "/v1.0/users/" + Uri.EscapeDataString(organizerMailbox);
            var path = request.RelativeUrl.Split('?')[0];
            var suffix = path.Substring(prefix.Length);
            if (request.Method == "POST" && suffix == "/calendar/getSchedule")
            {
                ValidateScheduleRequest(body);
                return;
            }
            if (request.Method == "POST" && suffix == "/calendar/events")
            {
                ValidateCreateRequest(body, correlationPropertyId);
                return;
            }
            if (request.Method == "PATCH" && suffix.StartsWith("/events/",
                    StringComparison.Ordinal))
            {
                ValidateAttendeeUpdate(body);
                return;
            }
            throw new InvalidOperationException("GRAPH_REQUEST_BODY_NOT_ALLOWED");
        }

        private static void ValidateScheduleRequest(Dictionary<string, object> body)
        {
            RequireKeys(body, "schedules", "startTime", "endTime", "availabilityViewInterval");
            var schedules = ReadArray(body["schedules"]);
            if (schedules.Count < 1 || schedules.Count > 2 ||
                schedules.Any(value => !(value is string address) || !IsMailbox(address)) ||
                !(body["availabilityViewInterval"] is int interval) || interval != 15)
                throw new InvalidOperationException("GRAPH_REQUEST_BODY_NOT_ALLOWED");

            var start = ReadDate(body["startTime"], out var startZone);
            var end = ReadDate(body["endTime"], out var endZone);
            if (end <= start || startZone != AvailabilitySettings.TimeZoneId ||
                endZone != startZone || start.TimeOfDay != TimeSpan.FromHours(9) ||
                end.TimeOfDay != TimeSpan.FromHours(17) || end.Date != start.Date ||
                start.DayOfWeek == DayOfWeek.Saturday || start.DayOfWeek == DayOfWeek.Sunday)
                throw new InvalidOperationException("GRAPH_REQUEST_BODY_NOT_ALLOWED");
        }

        private static void ValidateCreateRequest(Dictionary<string, object> body,
            string correlationPropertyId)
        {
            var allowed = new HashSet<string>(new[]
            {
                "subject", "start", "end", "attendees", "transactionId",
                "singleValueExtendedProperties", "isOnlineMeeting", "onlineMeetingProvider"
            }, StringComparer.Ordinal);
            if (body.Keys.Any(key => !allowed.Contains(key)) ||
                !body.ContainsKey("subject") || !body.ContainsKey("start") ||
                !body.ContainsKey("end") || !body.ContainsKey("attendees") ||
                !body.ContainsKey("transactionId") ||
                !body.ContainsKey("singleValueExtendedProperties") ||
                !string.Equals(body["subject"] as string, "Round 1 interview",
                    StringComparison.Ordinal) ||
                !Guid.TryParseExact(body["transactionId"] as string, "D", out var operationId))
                throw new InvalidOperationException("GRAPH_REQUEST_BODY_NOT_ALLOWED");

            var extensions = ReadArray(body["singleValueExtendedProperties"]);
            if (extensions.Count != 1 ||
                !(extensions[0] is Dictionary<string, object> extension) ||
                extension.Count != 2 ||
                !string.Equals(extension.TryGetValue("id", out var propertyId)
                    ? propertyId as string : null,
                    correlationPropertyId, StringComparison.Ordinal) ||
                !string.Equals(extension.TryGetValue("value", out var value)
                    ? value as string : null,
                    operationId.ToString("D"), StringComparison.OrdinalIgnoreCase))
                throw new InvalidOperationException("GRAPH_REQUEST_BODY_NOT_ALLOWED");

            var attendees = ReadArray(body["attendees"]);
            if (!ValidAttendees(attendees, maximumRequired: 1) ||
                body.ContainsKey("isOnlineMeeting") != body.ContainsKey("onlineMeetingProvider") ||
                body.ContainsKey("isOnlineMeeting") &&
                (!(body["isOnlineMeeting"] is bool online) || !online ||
                 !string.Equals(body["onlineMeetingProvider"] as string, "teamsForBusiness",
                     StringComparison.Ordinal) || attendees.Count != 1))
                throw new InvalidOperationException("GRAPH_REQUEST_BODY_NOT_ALLOWED");
            ValidateEventInterval(body["start"], body["end"]);
        }

        private static void ValidateAttendeeUpdate(Dictionary<string, object> body)
        {
            RequireKeys(body, "attendees");
            if (!ValidAttendees(ReadArray(body["attendees"]), maximumRequired: 2))
                throw new InvalidOperationException("GRAPH_REQUEST_BODY_NOT_ALLOWED");
        }

        private static bool ValidAttendees(IReadOnlyList<object> attendees, int maximumRequired)
        {
            var required = 0;
            var resources = 0;
            var addresses = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var item in attendees)
            {
                if (!(item is Dictionary<string, object> attendee) ||
                    attendee.Count != 2 ||
                    !(attendee.TryGetValue("emailAddress", out var emailValue) &&
                      emailValue is Dictionary<string, object> email &&
                      email.Count == 1 && email.TryGetValue("address", out var rawAddress) &&
                      rawAddress is string address && IsMailbox(address)) ||
                    !(attendee.TryGetValue("type", out var rawType) && rawType is string type) ||
                    !addresses.Add(address))
                    return false;
                if (type == "required") required++;
                else if (type == "resource") resources++;
                else return false;
            }
            return required >= 1 && required <= maximumRequired && resources <= 1 &&
                attendees.Count == required + resources;
        }

        private static void ValidateEventInterval(object startValue, object endValue)
        {
            var start = ReadDate(startValue, out var startZone);
            var end = ReadDate(endValue, out var endZone);
            var duration = end - start;
            if (startZone != AvailabilitySettings.TimeZoneId ||
                endZone != startZone || duration <= TimeSpan.Zero ||
                duration > TimeSpan.FromHours(8) ||
                start.Ticks % TimeSpan.TicksPerMinute != 0 ||
                end.Ticks % TimeSpan.TicksPerMinute != 0 ||
                start.Date != end.Date || start.DayOfWeek == DayOfWeek.Saturday ||
                start.DayOfWeek == DayOfWeek.Sunday ||
                start.TimeOfDay < TimeSpan.FromHours(9) ||
                end.TimeOfDay > TimeSpan.FromHours(17))
                throw new InvalidOperationException("GRAPH_REQUEST_BODY_NOT_ALLOWED");
        }

        private static DateTime ReadDate(object value, out string timeZone)
        {
            if (!(value is Dictionary<string, object> fields) || fields.Count != 2 ||
                !(fields.TryGetValue("dateTime", out var rawDate) && rawDate is string date) ||
                !(fields.TryGetValue("timeZone", out var rawZone) && rawZone is string zone) ||
                (zone != AvailabilitySettings.TimeZoneId && zone != "UTC") ||
                !DateTime.TryParseExact(date, new[]
                {
                    "yyyy-MM-dd'T'HH:mm:ss",
                    "yyyy-MM-dd'T'HH:mm:ss.FFFFFFF"
                }, CultureInfo.InvariantCulture, DateTimeStyles.None, out var parsed))
                throw new InvalidOperationException("GRAPH_REQUEST_BODY_NOT_ALLOWED");
            timeZone = zone;
            return parsed;
        }

        private static IReadOnlyList<object> ReadArray(object value)
        {
            if (!(value is IList list))
                throw new InvalidOperationException("GRAPH_REQUEST_BODY_INVALID");
            return list.Cast<object>().ToArray();
        }

        private static void RequireKeys(Dictionary<string, object> value, params string[] names)
        {
            if (value.Count != names.Length || names.Any(name => !value.ContainsKey(name)))
                throw new InvalidOperationException("GRAPH_REQUEST_BODY_NOT_ALLOWED");
        }

        private static bool IsMailbox(string value)
        {
            try
            {
                var address = new MailAddress(value).Address;
                return string.Equals(address, value, StringComparison.OrdinalIgnoreCase);
            }
            catch (FormatException)
            {
                return false;
            }
        }
    }
}
#pragma warning restore SYSLIB0014
