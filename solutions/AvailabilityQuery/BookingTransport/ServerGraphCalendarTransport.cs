using System;
using System.Collections.Generic;
using System.Text;
using System.Text.RegularExpressions;

namespace os_sr_avqg.BookingTransport
{
    public sealed class GraphConnectorActionRequest
    {
        internal GraphConnectorActionRequest(string connectionReferenceLogicalName,
            GraphCalendarRequest request, int timeoutSeconds)
        {
            ApiId = "/providers/Microsoft.PowerApps/apis/shared_webcontents";
            OperationId = "InvokeHttp";
            ConnectionReferenceLogicalName = connectionReferenceLogicalName;
            Method = request.Method;
            RelativeUrl = request.Path;
            Body = request.Body;
            var headers = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            foreach (var header in request.Headers) headers.Add(header.Key, header.Value);
            Headers = headers;
            TimeoutSeconds = timeoutSeconds;
            FollowRedirects = false;
            RetryCount = 0;
            MaximumResponseBytes = ServerGraphCalendarTransport.MaximumResponseBytes;
        }

        public string ApiId { get; }
        public string OperationId { get; }
        public string ConnectionReferenceLogicalName { get; }
        public string Host => ServerGraphCalendarTransport.GraphHost;
        public string Method { get; }
        public string RelativeUrl { get; }
        public Uri RequestUri => new Uri("https://" + Host + RelativeUrl, UriKind.Absolute);
        public string? Body { get; }
        public IReadOnlyDictionary<string, string> Headers { get; }
        public int TimeoutSeconds { get; }
        public bool FollowRedirects { get; }
        public int RetryCount { get; }
        public int MaximumResponseBytes { get; }
    }

    public sealed class GraphConnectorActionResponse
    {
        public GraphConnectorActionResponse(int statusCode, string? body,
            Uri? effectiveUri, int redirectCount)
        {
            StatusCode = statusCode;
            Body = body;
            EffectiveUri = effectiveUri;
            RedirectCount = redirectCount;
        }

        public int StatusCode { get; }
        public string? Body { get; }
        public Uri? EffectiveUri { get; }
        public int RedirectCount { get; }
    }

    public interface IHttpWithEntraIdActionInvoker
    {
        string ConfiguredHost { get; }
        bool SupportsNoRedirects { get; }
        bool SupportsBoundedTimeout { get; }
        bool SupportsResponseSizeLimit { get; }
        bool PreservesConditionalHeaders { get; }
        GraphConnectorActionResponse Invoke(GraphConnectorActionRequest request);
    }

    public sealed class BookingGraphConnectorBinding
    {
        public BookingGraphConnectorBinding(string? connectionReferenceLogicalName,
            bool enabled, int timeoutSeconds = 120)
        {
            ConnectionReferenceLogicalName = connectionReferenceLogicalName ?? "";
            Enabled = enabled;
            TimeoutSeconds = timeoutSeconds;
        }

        public string ConnectionReferenceLogicalName { get; }
        public bool Enabled { get; }
        public int TimeoutSeconds { get; }
    }

    public sealed class ServerGraphCalendarTransport : IGraphCalendarConditionalUpdateTransport
    {
        public const int MaximumResponseBytes = 1048576;
        public const string GraphHost = "graph.microsoft.com";
        private const string EventFields =
            "id,transactionId,start,end,attendees,isOnlineMeeting,onlineMeetingProvider,onlineMeeting";
        private const string EventFieldsWithCancellation = EventFields + ",isCancelled";
        private const string ImmutableIdPreference = "IdType=\"ImmutableId\"";
        private static readonly Regex LogicalName = new Regex(
            "^[A-Za-z][A-Za-z0-9_]{0,99}$", RegexOptions.CultureInvariant);
        private static readonly Regex SafeEntityTag = new Regex(
            "\\A(?:W/)?\\\"[!#-~]{1,240}\\\"\\z", RegexOptions.CultureInvariant);
        private readonly GraphCalendarBookingConfiguration bookingConfiguration;
        private readonly BookingGraphConnectorBinding binding;
        private readonly IHttpWithEntraIdActionInvoker invoker;

        public ServerGraphCalendarTransport(GraphCalendarBookingConfiguration bookingConfiguration,
            BookingGraphConnectorBinding binding, IHttpWithEntraIdActionInvoker invoker)
        {
            this.bookingConfiguration = bookingConfiguration ??
                throw new ArgumentNullException(nameof(bookingConfiguration));
            this.binding = binding ?? throw new ArgumentNullException(nameof(binding));
            this.invoker = invoker ?? throw new ArgumentNullException(nameof(invoker));
        }

        public GraphCalendarResponse Send(GraphCalendarRequest request)
        {
            return SendRequest(request, conditionalPatch: false);
        }

        public GraphCalendarResponse SendConditionalPatch(GraphCalendarRequest request, string entityTag)
        {
            if (request == null || request.Method != "PATCH" ||
                !SafeEntityTag.IsMatch(entityTag ?? "") ||
                !request.Headers.TryGetValue("If-Match", out var requestTag) ||
                !string.Equals(requestTag, entityTag, StringComparison.Ordinal))
                throw new InvalidOperationException("GRAPH_CONDITIONAL_REQUEST_INVALID");
            return SendRequest(request, conditionalPatch: true);
        }

        private GraphCalendarResponse SendRequest(GraphCalendarRequest request, bool conditionalPatch)
        {
            if (request == null) throw new ArgumentNullException(nameof(request));
            RequireBinding();
            ValidateRequest(request, conditionalPatch);
            if (!invoker.SupportsNoRedirects || !invoker.SupportsBoundedTimeout ||
                !invoker.SupportsResponseSizeLimit ||
                !string.Equals(invoker.ConfiguredHost, GraphHost, StringComparison.OrdinalIgnoreCase))
                throw new InvalidOperationException("CONNECTOR_TRANSPORT_POLICY_UNAVAILABLE");
            if (conditionalPatch && !invoker.PreservesConditionalHeaders)
                throw new InvalidOperationException("CONNECTOR_CONDITIONAL_HEADER_POLICY_UNAVAILABLE");

            var actionRequest = new GraphConnectorActionRequest(
                binding.ConnectionReferenceLogicalName, request, binding.TimeoutSeconds);
            var response = invoker.Invoke(actionRequest) ??
                throw new InvalidOperationException("CONNECTOR_RESPONSE_INVALID");
            if (response.RedirectCount != 0 ||
                !MatchesRequestedUri(actionRequest.RequestUri, response.EffectiveUri))
                throw new InvalidOperationException("CONNECTOR_REDIRECT_OR_HOST_MISMATCH");
            if (response.StatusCode < 100 || response.StatusCode > 599)
                throw new InvalidOperationException("CONNECTOR_RESPONSE_INVALID");
            if (response.Body != null &&
                Encoding.UTF8.GetByteCount(response.Body) > MaximumResponseBytes)
                return new GraphCalendarResponse(response.StatusCode, null);
            return new GraphCalendarResponse(response.StatusCode, response.Body);
        }

        private void RequireBinding()
        {
            if (!binding.Enabled ||
                !LogicalName.IsMatch(binding.ConnectionReferenceLogicalName) ||
                binding.TimeoutSeconds < 1 || binding.TimeoutSeconds > 120)
                throw new InvalidOperationException("BOOKING_CONNECTOR_UNBOUND");
        }

        private void ValidateRequest(GraphCalendarRequest request, bool conditionalPatch)
        {
            if (request.Path.Length == 0 || request.Path[0] != '/' ||
                request.Path.StartsWith("//", StringComparison.Ordinal) ||
                request.Path.IndexOf("://", StringComparison.Ordinal) >= 0 ||
                request.Path.IndexOfAny(new[] { '\\', '#', '\r', '\n', '\0' }) >= 0)
                throw new InvalidOperationException("GRAPH_PATH_NOT_ALLOWED");

            var prefix = "/v1.0/users/" +
                Uri.EscapeDataString(bookingConfiguration.OrganizerMailbox);
            if (!request.Path.StartsWith(prefix, StringComparison.Ordinal))
                throw new InvalidOperationException("GRAPH_ORGANIZER_MISMATCH");

            var suffix = request.Path.Substring(prefix.Length);
            var allowed = false;
            if (request.Method == "POST" &&
                (suffix == "/calendar/getSchedule" || suffix == "/calendar/events"))
                allowed = true;
            else if (request.Method == "GET" && suffix.StartsWith("/events?", StringComparison.Ordinal))
                allowed = IsCorrelationLookup(suffix.Substring("/events?".Length));
            else if (request.Method == "GET" && suffix.StartsWith("/events/", StringComparison.Ordinal))
                allowed = IsEventRead(suffix.Substring("/events/".Length));
            else if (conditionalPatch && request.Method == "PATCH" &&
                suffix.StartsWith("/events/", StringComparison.Ordinal))
                allowed = IsEventUpdate(suffix.Substring("/events/".Length));

            if (!allowed) throw new InvalidOperationException("GRAPH_METHOD_OR_PATH_NOT_ALLOWED");
            ValidateHeaders(request, conditionalPatch);
            if ((request.Method == "POST" || request.Method == "PATCH") &&
                (request.Body == null || Encoding.UTF8.GetByteCount(request.Body) > MaximumResponseBytes))
                throw new InvalidOperationException("GRAPH_REQUEST_SIZE_INVALID");
        }

        private bool IsCorrelationLookup(string query)
        {
            var values = ParseQuery(query);
            if (values == null || values.Count != 4 ||
                !values.TryGetValue("$filter", out var filter) ||
                !values.TryGetValue("$top", out var top) || top != "2" ||
                !values.TryGetValue("$select", out var select) ||
                    (select != EventFields && select != EventFieldsWithCancellation) ||
                !values.TryGetValue("$expand", out var expand))
                return false;

            var filterPrefix = "singleValueExtendedProperties/Any(ep: ep/id eq '" +
                bookingConfiguration.CorrelationPropertyId + "' and ep/value eq '";
            const string filterSuffix = "')";
            if (!filter.StartsWith(filterPrefix, StringComparison.Ordinal) ||
                !filter.EndsWith(filterSuffix, StringComparison.Ordinal))
                return false;
            var operationId = filter.Substring(filterPrefix.Length,
                filter.Length - filterPrefix.Length - filterSuffix.Length);
            if (!Guid.TryParseExact(operationId, "D", out _)) return false;
            return expand == "singleValueExtendedProperties($filter=id eq '" +
                bookingConfiguration.CorrelationPropertyId + "')";
        }

        private bool IsEventRead(string remainder)
        {
            var question = remainder.IndexOf('?');
            if (question <= 0 || remainder.IndexOf('?', question + 1) >= 0 ||
                !ValidEventSegment(remainder.Substring(0, question)))
                return false;
            var values = ParseQuery(remainder.Substring(question + 1));
            return values != null && values.Count == 2 &&
                values.TryGetValue("$select", out var select) &&
                    (select == EventFields || select == EventFieldsWithCancellation) &&
                values.TryGetValue("$expand", out var expand) &&
                expand == "singleValueExtendedProperties($filter=id eq '" +
                    bookingConfiguration.CorrelationPropertyId + "')";
        }

        private static bool IsEventUpdate(string remainder) =>
            remainder.IndexOf('?') < 0 && ValidEventSegment(remainder);

        private static bool ValidEventSegment(string segment)
        {
            if (segment.Length == 0 || segment.IndexOfAny(new[] { '/', '\\', '#', '\r', '\n', '\0' }) >= 0)
                return false;
            try
            {
                var decoded = Uri.UnescapeDataString(segment);
                return decoded.Length > 0 && decoded != "." && decoded != ".." &&
                    !decoded.Contains("\\") && !decoded.Contains("\r") &&
                    !decoded.Contains("\n") && !decoded.Contains("\0") &&
                    string.Equals(Uri.EscapeDataString(decoded), segment, StringComparison.OrdinalIgnoreCase);
            }
            catch (UriFormatException) { return false; }
        }

        private static Dictionary<string, string>? ParseQuery(string query)
        {
            var values = new Dictionary<string, string>(StringComparer.Ordinal);
            foreach (var component in query.Split('&'))
            {
                var separator = component.IndexOf('=');
                if (separator <= 0) return null;
                string key;
                string value;
                try
                {
                    key = Uri.UnescapeDataString(component.Substring(0, separator));
                    value = Uri.UnescapeDataString(component.Substring(separator + 1));
                }
                catch (UriFormatException) { return null; }
                if (values.ContainsKey(key)) return null;
                values.Add(key, value);
            }
            return values;
        }

        private void ValidateHeaders(GraphCalendarRequest request, bool conditionalPatch)
        {
            var allowedNames = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
            {
                "Content-Type", "Prefer"
            };
            if (conditionalPatch && request.Method == "PATCH") allowedNames.Add("If-Match");
            foreach (var header in request.Headers)
            {
                if (!allowedNames.Contains(header.Key) ||
                    header.Key.IndexOfAny(new[] { '\r', '\n', '\0' }) >= 0 ||
                    header.Value.IndexOfAny(new[] { '\r', '\n', '\0' }) >= 0)
                    throw new InvalidOperationException("GRAPH_HEADER_NOT_ALLOWED");
            }

            var expectedPrefer = "outlook.timezone=\"" + AvailabilitySettings.TimeZoneId +
                "\", " + ImmutableIdPreference;
            if (!request.Headers.TryGetValue("Prefer", out var prefer) ||
                prefer != expectedPrefer)
                throw new InvalidOperationException("GRAPH_HEADER_NOT_ALLOWED");
            var hasContentType = request.Headers.TryGetValue("Content-Type", out var contentType);
            if ((request.Method == "POST" || request.Method == "PATCH") != hasContentType ||
                hasContentType && contentType != "application/json")
                throw new InvalidOperationException("GRAPH_HEADER_NOT_ALLOWED");
            if (conditionalPatch &&
                (!request.Headers.TryGetValue("If-Match", out var entityTag) ||
                 !SafeEntityTag.IsMatch(entityTag)))
                throw new InvalidOperationException("GRAPH_HEADER_NOT_ALLOWED");
        }

        private static bool MatchesRequestedUri(Uri expected, Uri? actual) =>
            actual != null && actual.IsAbsoluteUri &&
            actual.Scheme == Uri.UriSchemeHttps &&
            string.Equals(actual.Host, GraphHost, StringComparison.OrdinalIgnoreCase) &&
            actual.Port == 443 &&
            string.Equals(actual.AbsolutePath, expected.AbsolutePath, StringComparison.Ordinal) &&
            string.Equals(actual.Query, expected.Query, StringComparison.Ordinal);
    }
}
