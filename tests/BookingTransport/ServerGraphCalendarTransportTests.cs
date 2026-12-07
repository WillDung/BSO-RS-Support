using System;
using System.Collections.Generic;
using os_sr_avqg;
using os_sr_avqg.BookingTransport;

internal static partial class Program
{
    private static void TestBookingTransport()
    {
        var configuration = new GraphCalendarBookingConfiguration(
            "organizer@example.invalid", Guid.Parse("77777777-8888-9999-aaaa-bbbbbbbbbbbb"));
        var request = new GraphCalendarRequest("POST",
            "/v1.0/users/organizer%40example.invalid/calendar/events", "{}",
            WriteHeaders());
        var invoker = new FakeHttpWithEntraIdActionInvoker();
        var transport = new ServerGraphCalendarTransport(configuration,
            new BookingGraphConnectorBinding("os_sr_bookingGraph", true), invoker);
        var response = transport.Send(request);
        Equal(201, response.StatusCode, "The Graph transport returns the intercepted connector status.");
        Equal(1, invoker.InvocationCount, "The booking transport invokes the connector exactly once.");
        Equal("/providers/Microsoft.PowerApps/apis/shared_webcontents", invoker.LastRequest!.ApiId,
            "The connector action maps to the existing HTTP with Entra ID API.");
        Equal("InvokeHttp", invoker.LastRequest.OperationId,
            "The connector action maps to InvokeHttp.");
        Equal("os_sr_bookingGraph", invoker.LastRequest.ConnectionReferenceLogicalName,
            "The booking connector uses its separate connection reference.");
        Equal("https://graph.microsoft.com", invoker.LastRequest.RequestUri.GetLeftPart(UriPartial.Authority),
            "The connector target is fixed to the Graph host.");
        Equal(request.Path, invoker.LastRequest.RelativeUrl,
            "The connector receives a relative v1.0 path, not an arbitrary URL.");
        Equal(false, invoker.LastRequest.FollowRedirects,
            "The connector invocation explicitly disables redirects.");
        Equal(0, invoker.LastRequest.RetryCount,
            "The connector invocation does not retry provider writes.");
        Equal(120, invoker.LastRequest.TimeoutSeconds,
            "The connector invocation has a bounded timeout.");
        Equal(true, invoker.LastRequest.Headers.ContainsKey("Prefer"),
            "Only Graph request headers are mapped; credentials are not supplied by the caller.");

        var operationId = Guid.Parse("22222222-3333-4444-5555-666666666666");
        var filter = "singleValueExtendedProperties/Any(ep: ep/id eq '" +
            configuration.CorrelationPropertyId + "' and ep/value eq '" +
            operationId.ToString("D") + "')";
        var expand = "singleValueExtendedProperties($filter=id eq '" +
            configuration.CorrelationPropertyId + "')";
        var fields = "id,transactionId,start,end,attendees,isOnlineMeeting,onlineMeetingProvider,onlineMeeting";
        var lookupPath = "/v1.0/users/organizer%40example.invalid/events?$filter=" +
            Uri.EscapeDataString(filter) + "&$top=2&$select=" + fields +
            "&$expand=" + Uri.EscapeDataString(expand);
        transport.Send(new GraphCalendarRequest("GET", lookupPath, null, ReadHeaders()));
        var readPath = "/v1.0/users/organizer%40example.invalid/events/event-synthetic-1?$select=" +
            fields + "&$expand=" + Uri.EscapeDataString(expand);
        transport.Send(new GraphCalendarRequest("GET", readPath, null, ReadHeaders()));
        ThrowsTransport(() => transport.Send(new GraphCalendarRequest("PATCH",
            "/v1.0/users/organizer%40example.invalid/events/event-synthetic-1", "{}",
            WriteHeaders())), "GRAPH_METHOD_OR_PATH_NOT_ALLOWED",
            "The connector rejects attendee updates without a verified conditional transport.");
        Equal(3, invoker.InvocationCount,
            "Only correlation lookup, event readback, and create use the connector transport.");
        Equal(true, typeof(IGraphCalendarConditionalUpdateTransport)
            .IsAssignableFrom(typeof(ServerGraphCalendarTransport)),
            "The connector exposes conditional updates, but still gates them on an explicit header guarantee.");

        var entityTag = "W/\"event-synthetic-1\"";
        var conditionalRequest = new GraphCalendarRequest("PATCH",
            "/v1.0/users/organizer%40example.invalid/events/event-synthetic-1", "{}",
            new Dictionary<string, string>(WriteHeaders(), StringComparer.OrdinalIgnoreCase)
            {
                ["If-Match"] = entityTag
            });
        transport.SendConditionalPatch(conditionalRequest, entityTag);
        Equal(4, invoker.InvocationCount, "A conditional update is invoked exactly once.");
        Equal(entityTag, invoker.LastRequest!.Headers["If-Match"],
            "The exact validated entity tag is mapped to the connector request.");

        ThrowsTransport(() => transport.SendConditionalPatch(conditionalRequest, "\"changed\""),
            "GRAPH_CONDITIONAL_REQUEST_INVALID",
            "The connector rejects an entity tag that differs from the request header.");
        var unsafeEntityTag = new GraphCalendarRequest("PATCH",
            "/v1.0/users/organizer%40example.invalid/events/event-synthetic-1", "{}",
            new Dictionary<string, string>(WriteHeaders(), StringComparer.OrdinalIgnoreCase)
            {
                ["If-Match"] = "bad\r\nheader"
            });
        ThrowsTransport(() => transport.SendConditionalPatch(unsafeEntityTag, "bad\r\nheader"),
            "GRAPH_CONDITIONAL_REQUEST_INVALID",
            "The connector rejects an unsafe conditional entity tag before invocation.");
        var newlineEntityTag = entityTag + "\n";
        var trailingNewline = new GraphCalendarRequest("PATCH",
            "/v1.0/users/organizer%40example.invalid/events/event-synthetic-1", "{}",
            new Dictionary<string, string>(WriteHeaders(), StringComparer.OrdinalIgnoreCase)
            {
                ["If-Match"] = newlineEntityTag
            });
        ThrowsTransport(() => transport.SendConditionalPatch(trailingNewline, newlineEntityTag),
            "GRAPH_CONDITIONAL_REQUEST_INVALID",
            "The connector rejects a trailing newline in a conditional entity tag.");
        Equal(4, invoker.InvocationCount,
            "Invalid conditional requests do not reach the connector.");

        var noConditionalHeaderGuarantee = new FakeHttpWithEntraIdActionInvoker
        {
            PreservesConditionalHeaders = false
        };
        var conditionalTransport = new ServerGraphCalendarTransport(configuration,
            new BookingGraphConnectorBinding("os_sr_bookingGraph", true),
            noConditionalHeaderGuarantee);
        ThrowsTransport(() => conditionalTransport.SendConditionalPatch(conditionalRequest, entityTag),
            "CONNECTOR_CONDITIONAL_HEADER_POLICY_UNAVAILABLE",
            "Conditional updates fail closed without an explicit connector header guarantee.");
        Equal(0, noConditionalHeaderGuarantee.InvocationCount,
            "A connector without the conditional-header guarantee is not invoked.");

        var paginatedLookup = new GraphCalendarRequest("GET",
            lookupPath + "&$skiptoken=untrusted", null, ReadHeaders());
        ThrowsTransport(() => transport.Send(paginatedLookup), "GRAPH_METHOD_OR_PATH_NOT_ALLOWED",
            "Correlation lookup cannot inject pagination or arbitrary query options.");

        var disabledInvoker = new FakeHttpWithEntraIdActionInvoker();
        var disabled = new ServerGraphCalendarTransport(configuration,
            new BookingGraphConnectorBinding("os_sr_bookingGraph", false), disabledInvoker);
        ThrowsTransport(() => disabled.Send(request), "BOOKING_CONNECTOR_UNBOUND",
            "Disabled booking connector binding fails closed.");
        Equal(0, disabledInvoker.InvocationCount, "A disabled binding performs no invocation.");

        var invalidBinding = new ServerGraphCalendarTransport(configuration,
            new BookingGraphConnectorBinding("bad name", true), new FakeHttpWithEntraIdActionInvoker());
        ThrowsTransport(() => invalidBinding.Send(request), "BOOKING_CONNECTOR_UNBOUND",
            "Malformed connection references fail closed.");

        var mismatchedHostInvoker = new FakeHttpWithEntraIdActionInvoker
        {
            ConfiguredHost = "attacker.example.invalid"
        };
        var mismatchedHost = new ServerGraphCalendarTransport(configuration,
            new BookingGraphConnectorBinding("os_sr_bookingGraph", true), mismatchedHostInvoker);
        ThrowsTransport(() => mismatchedHost.Send(request), "CONNECTOR_TRANSPORT_POLICY_UNAVAILABLE",
            "A connector with a non-Graph configured host is rejected.");
        Equal(0, mismatchedHostInvoker.InvocationCount,
            "A mismatched configured host is rejected before invocation.");

        var noRedirectInvoker = new FakeHttpWithEntraIdActionInvoker
        {
            SupportsNoRedirects = false
        };
        var noRedirectGuarantee = new ServerGraphCalendarTransport(configuration,
            new BookingGraphConnectorBinding("os_sr_bookingGraph", true), noRedirectInvoker);
        ThrowsTransport(() => noRedirectGuarantee.Send(request),
            "CONNECTOR_TRANSPORT_POLICY_UNAVAILABLE",
            "A connector unable to guarantee no redirects is not bound.");

        var noTimeoutInvoker = new FakeHttpWithEntraIdActionInvoker
        {
            SupportsBoundedTimeout = false
        };
        var noTimeoutGuarantee = new ServerGraphCalendarTransport(configuration,
            new BookingGraphConnectorBinding("os_sr_bookingGraph", true), noTimeoutInvoker);
        ThrowsTransport(() => noTimeoutGuarantee.Send(request),
            "CONNECTOR_TRANSPORT_POLICY_UNAVAILABLE",
            "A connector unable to guarantee the bounded timeout is not bound.");

        var noSizeLimitInvoker = new FakeHttpWithEntraIdActionInvoker
        {
            SupportsResponseSizeLimit = false
        };
        var noSizeLimit = new ServerGraphCalendarTransport(configuration,
            new BookingGraphConnectorBinding("os_sr_bookingGraph", true), noSizeLimitInvoker);
        ThrowsTransport(() => noSizeLimit.Send(request),
            "CONNECTOR_TRANSPORT_POLICY_UNAVAILABLE",
            "A connector unable to bound response size is not bound.");

        var otherOrganizer = new GraphCalendarRequest("POST",
            "/v1.0/users/other%40example.invalid/calendar/events", "{}",
            WriteHeaders());
        ThrowsTransport(() => transport.Send(otherOrganizer), "GRAPH_ORGANIZER_MISMATCH",
            "Requests for a different organizer are rejected.");

        var arbitraryPath = new GraphCalendarRequest("GET", "/v1.0/me/events", null,
            ReadHeaders());
        ThrowsTransport(() => transport.Send(arbitraryPath), "GRAPH_ORGANIZER_MISMATCH",
            "Arbitrary Graph paths are rejected.");
        var unsupportedPath = new GraphCalendarRequest("GET",
            "/v1.0/users/organizer%40example.invalid/drive/root", null, ReadHeaders());
        ThrowsTransport(() => transport.Send(unsupportedPath), "GRAPH_METHOD_OR_PATH_NOT_ALLOWED",
            "Unsupported Graph resources are rejected.");
        var unsupportedMethod = new GraphCalendarRequest("DELETE",
            "/v1.0/users/organizer%40example.invalid/calendar/events", null, ReadHeaders());
        ThrowsTransport(() => transport.Send(unsupportedMethod), "GRAPH_METHOD_OR_PATH_NOT_ALLOWED",
            "Unsupported Graph methods are rejected.");

        var injectedHeaders = new GraphCalendarRequest("POST",
            "/v1.0/users/organizer%40example.invalid/calendar/events", "{}",
            new Dictionary<string, string>(WriteHeaders(), StringComparer.OrdinalIgnoreCase)
            {
                ["Authorization"] = "******"
            });
        ThrowsTransport(() => transport.Send(injectedHeaders), "GRAPH_HEADER_NOT_ALLOWED",
            "Caller-supplied authorization headers are rejected.");

        var redirectInvoker = new FakeHttpWithEntraIdActionInvoker
        {
            ResponseFactory = action => new GraphConnectorActionResponse(302, "{}",
                new Uri("https://example.invalid/redirected"), 1)
        };
        var redirectTransport = new ServerGraphCalendarTransport(configuration,
            new BookingGraphConnectorBinding("os_sr_bookingGraph", true), redirectInvoker);
        ThrowsTransport(() => redirectTransport.Send(request), "CONNECTOR_REDIRECT_OR_HOST_MISMATCH",
            "Redirected or final-host-mismatched responses are rejected.");

        var mismatchedPathInvoker = new FakeHttpWithEntraIdActionInvoker
        {
            ResponseFactory = action => new GraphConnectorActionResponse(201, "{}",
                new Uri("https://graph.microsoft.com/v1.0/users/other/events"), 0)
        };
        var mismatchedPath = new ServerGraphCalendarTransport(configuration,
            new BookingGraphConnectorBinding("os_sr_bookingGraph", true), mismatchedPathInvoker);
        ThrowsTransport(() => mismatchedPath.Send(request),
            "CONNECTOR_REDIRECT_OR_HOST_MISMATCH",
            "A changed final path is rejected even when the response host is Graph.");

        var oversizedInvoker = new FakeHttpWithEntraIdActionInvoker
        {
            ResponseFactory = action => new GraphConnectorActionResponse(201,
                new string('x', ServerGraphCalendarTransport.MaximumResponseBytes + 1),
                action.RequestUri, 0)
        };
        var oversized = new ServerGraphCalendarTransport(configuration,
            new BookingGraphConnectorBinding("os_sr_bookingGraph", true), oversizedInvoker)
            .Send(request);
        Equal(null, oversized.Body, "Oversized provider responses are discarded.");

        foreach (var statusCode in new[] { 403, 429 })
        {
            var statusInvoker = new FakeHttpWithEntraIdActionInvoker
            {
                ResponseFactory = action => new GraphConnectorActionResponse(statusCode, "{}",
                    action.RequestUri, 0)
            };
            var statusResponse = new ServerGraphCalendarTransport(configuration,
                new BookingGraphConnectorBinding("os_sr_bookingGraph", true), statusInvoker)
                .Send(request);
            Equal(statusCode, statusResponse.StatusCode,
                "Provider authorization and throttling statuses are preserved.");
            Equal(1, statusInvoker.InvocationCount,
                "Provider 403/429 responses are never automatically retried.");
        }

        var timeoutInvoker = new FakeHttpWithEntraIdActionInvoker
        {
            ThrowOnInvoke = true
        };
        var timeoutTransport = new ServerGraphCalendarTransport(configuration,
            new BookingGraphConnectorBinding("os_sr_bookingGraph", true), timeoutInvoker);
        var timedOut = false;
        try { timeoutTransport.Send(request); }
        catch (TimeoutException) { timedOut = true; }
        Equal(true, timedOut, "Connector timeouts are surfaced to the booking adapter.");
        Equal(1, timeoutInvoker.InvocationCount, "A timeout is not retried.");
    }

    private static Dictionary<string, string> ReadHeaders() => new Dictionary<string, string>
    {
        ["Prefer"] = "outlook.timezone=\"" + AvailabilitySettings.TimeZoneId +
            "\", IdType=\"ImmutableId\""
    };

    private static Dictionary<string, string> WriteHeaders()
    {
        var headers = ReadHeaders();
        headers["Content-Type"] = "application/json";
        return headers;
    }

    private static void ThrowsTransport(Action action, string message, string assertion)
    {
        var actual = "";
        try { action(); }
        catch (InvalidOperationException exception) { actual = exception.Message; }
        Equal(message, actual, assertion);
    }

    private sealed class FakeHttpWithEntraIdActionInvoker : IHttpWithEntraIdActionInvoker
    {
        public string ConfiguredHost { get; set; } = ServerGraphCalendarTransport.GraphHost;
        public bool SupportsNoRedirects { get; set; } = true;
        public bool SupportsBoundedTimeout { get; set; } = true;
        public bool SupportsResponseSizeLimit { get; set; } = true;
        public bool PreservesConditionalHeaders { get; set; } = true;
        public bool ThrowOnInvoke { get; set; }
        public int InvocationCount { get; private set; }
        public GraphConnectorActionRequest? LastRequest { get; private set; }
        public Func<GraphConnectorActionRequest, GraphConnectorActionResponse>? ResponseFactory { get; set; }

        public GraphConnectorActionResponse Invoke(GraphConnectorActionRequest actionRequest)
        {
            InvocationCount++;
            LastRequest = actionRequest;
            if (ThrowOnInvoke) throw new TimeoutException();
            return ResponseFactory?.Invoke(actionRequest) ??
                new GraphConnectorActionResponse(201, "{}", actionRequest.RequestUri, 0);
        }
    }
}
