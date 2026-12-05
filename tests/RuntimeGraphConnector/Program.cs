using System;
using System.Collections.Generic;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;
using os_sr_avqg;
using os_sr_avqg.BookingTransport;

internal static class Program
{
    private static int assertions;
    private static readonly Guid PropertySetId =
        Guid.Parse("77777777-8888-9999-aaaa-bbbbbbbbbbbb");
    private static readonly Guid OperationId =
        Guid.Parse("11111111-2222-3333-4444-555555555555");
    private static readonly Guid CandidateId =
        Guid.Parse("22222222-3333-4444-5555-666666666666");
    private static readonly DateTime LocalStart = new DateTime(2030, 1, 7, 9, 0, 0);
    private static readonly DateTime StartUtc = TimeZoneInfo.ConvertTimeToUtc(
        LocalStart, TimeZoneInfo.FindSystemTimeZoneById(AvailabilitySettings.TimeZoneId));
    private static readonly DateTime EndUtc = StartUtc.AddHours(1);

    private static int Main()
    {
        TestDisabledAndIdentityBinding();
        TestRequestAllowlist();
        TestInternalFirstCreateAndImmutableReads();
        TestFifteenMinuteStrictFreeRecheck();
        TestCorrelationAndCancellation();
        TestConditionalPatchAndRoomTeams();
        TestRedirectTimeoutAndResponseBounds();
        Console.WriteLine("PASS: " + assertions + " RuntimeGraphConnector assertions");
        return 0;
    }

    private static void TestDisabledAndIdentityBinding()
    {
        using (var composition = new GraphCalendarBookingComposition(
            BookingConfiguration(), GraphHttpActionInvokerConfiguration.Disabled))
        {
            Throws(() => composition.Transport.Send(new GraphCalendarRequest("GET",
                EventReadPath(), null, ReadHeaders())), "BOOKING_CONNECTOR_UNBOUND",
                "The default-disabled runtime does not make a provider request.");
        }

        using (var disabled = new GraphHttpWithEntraIdActionInvoker(
            GraphHttpActionInvokerConfiguration.Disabled))
        {
            Equal(false, disabled.SupportsNoRedirects,
                "The unbound runtime advertises no live transport guarantees.");
        }

        Throws(() => new GraphHttpWithEntraIdActionInvoker(RuntimeConfiguration(),
            new RecordingAuthorization("differentIdentity"), new CapturingHandler()),
            "GRAPH_RUNTIME_IDENTITY_UNBOUND",
            "An identity configuration mismatch is rejected before transport construction.");

        using (var handler = new CapturingHandler())
        using (var invoker = new GraphHttpWithEntraIdActionInvoker(RuntimeConfiguration(false),
            new RecordingAuthorization("serverGraphConnection"), handler))
        {
            Equal(true, invoker.SupportsNoRedirects,
                "The server HTTP transport disables automatic redirects.");
            Equal(false, invoker.PreservesConditionalHeaders,
                "Conditional PATCH stays unavailable until separately verified.");
        }

    }

    private static void TestRequestAllowlist()
    {
        using (var harness = new Harness())
        {
            Throws(() => harness.Transport.Send(new GraphCalendarRequest("POST",
                "/v1.0/users/other%40example.invalid/calendar/events", "{}",
                WriteHeaders())), "GRAPH_ORGANIZER_MISMATCH",
                "A request cannot choose a different organizer.");

            var extraHeader = new Dictionary<string, string>(ReadHeaders(),
                StringComparer.OrdinalIgnoreCase) { ["X-Unsupported"] = "value" };
            Throws(() => harness.Transport.Send(new GraphCalendarRequest("GET",
                EventReadPath(), null, extraHeader)), "GRAPH_HEADER_NOT_ALLOWED",
                "Unsupported request headers are rejected.");

            Throws(() => harness.Transport.Send(new GraphCalendarRequest("POST",
                "/v1.0/users/organizer%40example.invalid/calendar/events", "{}",
                WriteHeaders())), "GRAPH_REQUEST_BODY_NOT_ALLOWED",
                "The HTTP invoker rejects bodies outside the exact event-create schema.");
            Equal(0, harness.Handler.InvocationCount,
                "Invalid organizer, header and body inputs never reach the HTTP handler.");
        }
    }

    private static void TestInternalFirstCreateAndImmutableReads()
    {
        using (var harness = new Harness())
        {
            harness.Handler.Respond = (_, _) => Task.FromResult(JsonResponse(
                HttpStatusCode.Created, "{\"id\":\"event-1\",\"transactionId\":\"" +
                OperationId.ToString("D") + "\"}"));
            var intent = Intent(InterviewMode.Onsite);
            Equal("event-1", harness.Adapter.CreateEvent(intent),
                "Create response parsing returns the provider event ID.");
            Equal(1, harness.Handler.InvocationCount,
                "A successful create dispatches once without a mutation retry.");

            var request = harness.Handler.Requests[0];
            Equal("POST", request.Method, "Create uses POST.");
            Equal("https://graph.microsoft.com/v1.0/users/organizer%40example.invalid/calendar/events",
                request.Uri, "The effective create URL is the exact configured organizer path.");
            Equal(true, request.Headers["Prefer"].Contains("IdType=\"ImmutableId\"",
                StringComparison.Ordinal), "Create requests immutable event IDs.");
            using (var body = JsonDocument.Parse(request.Body!))
            {
                var attendees = body.RootElement.GetProperty("attendees");
                Equal(2, attendees.GetArrayLength(),
                    "Onsite create contains exactly the internal TA and room attendees.");
                Equal("ta@example.invalid",
                    attendees[0].GetProperty("emailAddress").GetProperty("address").GetString(),
                    "The TA is the first attendee.");
                Equal("required", attendees[0].GetProperty("type").GetString(),
                    "The TA is a required attendee.");
                Equal("room@example.invalid",
                    attendees[1].GetProperty("emailAddress").GetProperty("address").GetString(),
                    "The room is the second attendee.");
                Equal("resource", attendees[1].GetProperty("type").GetString(),
                    "The room is a resource attendee.");
                Equal(false, request.Body!.Contains("candidate@example.invalid",
                    StringComparison.Ordinal), "The candidate is not invited at event creation.");
            }

            harness.Handler.Respond = (_, _) => Task.FromResult(JsonResponse(
                HttpStatusCode.OK, EventJson(OperationId, false, false)));
            var read = harness.Adapter.GetEvent("event-1");
            Equal(OperationId.ToString("D"), read.CorrelationId,
                "Readback verifies the immutable correlation property.");
            Equal(StartUtc, read.StartUtc, "Readback preserves the exact UTC start.");
            Equal(EndUtc, read.EndUtc, "Readback preserves the exact UTC end.");
            Equal(true, harness.Adapter.HasExpectedAttendees(read, Intent(InterviewMode.Onsite), false),
                "Readback verifies exactly the internal TA and resource attendees.");
            Equal(true, harness.Adapter.HasRequiredTa(read, "ta@example.invalid"),
                "Readback verifies the required TA.");
            Equal(true, harness.Adapter.HasAcceptedRoom(read, "room@example.invalid"),
                "Readback verifies room acceptance before candidate invitation.");
            Equal(true, harness.Handler.Requests[1].Uri.Contains("$select=",
                StringComparison.Ordinal), "Readback uses an explicit event field allowlist.");
            Equal(true, harness.Handler.Requests[1].Uri.Contains("isCancelled",
                StringComparison.Ordinal), "Readback requests cancellation state.");
            Equal(true, harness.Handler.Requests[1].Headers["Prefer"].Contains(
                "IdType=\"ImmutableId\"", StringComparison.Ordinal),
                "Readback preserves immutable-ID semantics.");
        }
    }

    private static void TestFifteenMinuteStrictFreeRecheck()
    {
        using (var harness = new Harness())
        {
            var query = new AvailabilityQuery(InterviewMode.Online, StartUtc,
                TimeZoneInfo.ConvertTimeToUtc(new DateTime(2030, 1, 7, 17, 0, 0),
                    TimeZoneInfo.FindSystemTimeZoneById(AvailabilitySettings.TimeZoneId)),
                60, true, "ta@example.invalid", null, null);
            var settings = Settings();
            var now = new DateTime(2030, 1, 1, 0, 0, 0, DateTimeKind.Utc);
            harness.Handler.Respond = (_, _) => Task.FromResult(JsonResponse(HttpStatusCode.OK,
                ScheduleJson("00000000000000000000000000000000")));
            var available = harness.Adapter.RecheckAvailability(query, settings, () => now);
            Equal(QueryState.Available, available.State,
                "Only a full strict-Free 15-minute response establishes availability.");
            using (var body = JsonDocument.Parse(harness.Handler.Requests[0].Body!))
            {
                Equal(15, body.RootElement.GetProperty("availabilityViewInterval").GetInt32(),
                    "Availability is requested at the strict 15-minute interval.");
            }

            harness.Handler.Respond = (_, _) => Task.FromResult(JsonResponse(HttpStatusCode.OK,
                ScheduleJson("44444444444444444444444444444444")));
            var unknown = harness.Adapter.RecheckAvailability(query, settings, () => now);
            Equal(QueryState.NoSlots, unknown.State,
                "Unknown provider intervals never become free slots.");
        }
    }

    private static void TestCorrelationAndCancellation()
    {
        using (var harness = new Harness())
        {
            var eventJson = EventJson(OperationId, false, false);
            harness.Handler.Respond = (_, _) => Task.FromResult(JsonResponse(HttpStatusCode.OK,
                "{\"value\":[" + eventJson + "," + eventJson + "]}"));
            var ambiguous = ThrowsProvider(() => harness.Adapter.FindByCorrelation(OperationId));
            Equal("CORRELATION_AMBIGUOUS", ambiguous.Code,
                "Duplicate correlation matches require reconciliation.");

            harness.Handler.Respond = (_, _) => Task.FromResult(JsonResponse(HttpStatusCode.OK,
                EventJson(OperationId, true, false)));
            var cancelled = ThrowsProvider(() => harness.Adapter.GetEvent("event-1"));
            Equal("CORRELATED_EVENT_CANCELLED", cancelled.Code,
                "A cancelled correlated event cannot be treated as a booking.");
            Equal(true, cancelled.OutcomeUnknown,
                "Cancelled event state stops creation and requires reconciliation.");

            harness.Handler.Respond = (_, _) => Task.FromResult(JsonResponse(HttpStatusCode.OK,
                "{\"value\":[" + EventJson(OperationId, true, false) + "]}"));
            var cancelledLookup = ThrowsProvider(() => harness.Adapter.FindByCorrelation(OperationId));
            Equal("CORRELATED_EVENT_CANCELLED", cancelledLookup.Code,
                "A cancelled correlation lookup cannot be treated as a booking.");
            Equal(true, cancelledLookup.OutcomeUnknown,
                "A cancelled correlation lookup requires reconciliation.");
            var lookupUri = harness.Handler.Requests[harness.Handler.Requests.Count - 1].Uri;
            Equal(true, lookupUri.Contains("isCancelled", StringComparison.Ordinal),
                "Correlation lookup requests cancellation state.");

            var legacyLookup = new Uri(lookupUri).PathAndQuery.Replace(
                ",isCancelled", "", StringComparison.Ordinal);
            harness.Transport.Send(new GraphCalendarRequest("GET", legacyLookup, null, ReadHeaders()));
            Equal(true, harness.Handler.Requests[harness.Handler.Requests.Count - 1].Uri
                .Contains("$select=", StringComparison.Ordinal),
                "The original correlation selection remains allowed.");

            var legacyRead = EventReadPath().Replace(",isCancelled", "", StringComparison.Ordinal);
            harness.Transport.Send(new GraphCalendarRequest("GET", legacyRead, null, ReadHeaders()));
            Equal(true, harness.Handler.Requests[harness.Handler.Requests.Count - 1].Uri
                .Contains("$select=", StringComparison.Ordinal),
                "The original event read selection remains allowed.");

            harness.Handler.Respond = (_, _) => Task.FromResult(JsonResponse(HttpStatusCode.OK,
                "not-json"));
            Equal("PROVIDER_RESPONSE_INVALID",
                ThrowsProvider(() => harness.Adapter.GetEvent("event-1")).Code,
                "Malformed provider responses fail closed.");
        }
    }

    private static void TestConditionalPatchAndRoomTeams()
    {
        using (var harness = new Harness())
        {
            harness.Handler.Respond = (_, _) => Task.FromResult(JsonResponse(
                HttpStatusCode.PreconditionFailed, ""));
            var eventAttendees = new[]
            {
                new GraphCalendarAttendee("ta@example.invalid", "required", "accepted"),
                new GraphCalendarAttendee("room@example.invalid", "resource", "accepted")
            };
            var calendarEvent = new GraphCalendarEvent("event-1", OperationId.ToString("D"),
                OperationId.ToString("D"), StartUtc, EndUtc, eventAttendees, false, null, null,
                "W/\"event-synthetic\"");
            var conflict = ThrowsProvider(() =>
                harness.Adapter.AddCandidateAttendee(calendarEvent, Intent(InterviewMode.Onsite)));
            Equal("ATTENDEE_UPDATE_CONFLICT", conflict.Code,
                "HTTP 412 becomes a conditional update conflict.");
            Equal(1, harness.Handler.InvocationCount,
                "A conflicting attendee PATCH is not retried.");
            Equal("W/\"event-synthetic\"", harness.Handler.Requests[0].Headers["If-Match"],
                "The original ETag is forwarded byte-for-byte as If-Match.");
            Equal(true, harness.Handler.Requests[0].Headers["Prefer"].Contains(
                "IdType=\"ImmutableId\"", StringComparison.Ordinal),
                "Conditional updates preserve immutable-ID semantics.");
            using (var patch = JsonDocument.Parse(harness.Handler.Requests[0].Body!))
            {
                var attendees = patch.RootElement.GetProperty("attendees");
                Equal(3, attendees.GetArrayLength(),
                    "The conditional update appends the candidate after internal attendees.");
                Equal("candidate@example.invalid",
                    attendees[2].GetProperty("emailAddress").GetProperty("address").GetString(),
                    "The candidate is appended only after internal event acceptance.");
            }
        }

        using (var harness = new Harness())
        {
            var pendingRoom = new GraphCalendarEvent("event-1", OperationId.ToString("D"),
                OperationId.ToString("D"), StartUtc, EndUtc,
                new[]
                {
                    new GraphCalendarAttendee("room@example.invalid", "resource", "tentative")
                }, false, null, null, "\"etag\"");
            var pending = ThrowsProvider(() =>
                harness.Adapter.HasAcceptedRoom(pendingRoom, "room@example.invalid"));
            Equal("ROOM_RESPONSE_PENDING", pending.Code,
                "A pending room response is not accepted.");
            Equal(true, pending.OutcomeUnknown,
                "A pending room response remains non-confirmed.");

            var missingTeams = new GraphCalendarEvent("event-1", OperationId.ToString("D"),
                OperationId.ToString("D"), StartUtc, EndUtc,
                Array.Empty<GraphCalendarAttendee>(), true, "teamsForBusiness", null, "\"etag\"");
            Equal(null, harness.Adapter.VerifiedTeamsJoinUrl(missingTeams),
                "Missing Teams details do not satisfy Online booking verification.");
        }
    }

    private static void TestRedirectTimeoutAndResponseBounds()
    {
        using (var harness = new Harness())
        {
            harness.Handler.Respond = (_, _) => Task.FromResult(new HttpResponseMessage(
                HttpStatusCode.Redirect) { Headers = { Location = new Uri("https://evil.invalid/") } });
            Throws(() => harness.Transport.Send(new GraphCalendarRequest("GET",
                EventReadPath(), null, ReadHeaders())),
                "CONNECTOR_REDIRECT_OR_HOST_MISMATCH",
                "A redirect response is rejected and is never followed.");
            Equal(1, harness.Handler.InvocationCount,
                "The redirect target is not called.");
        }

        using (var harness = new Harness())
        {
            var redirectedRequest = new HttpRequestMessage(HttpMethod.Get,
                new Uri("https://evil.invalid/v1.0/events"));
            harness.Handler.Respond = (_, _) =>
            {
                var response = JsonResponse(HttpStatusCode.OK, "{}");
                response.RequestMessage = redirectedRequest;
                return Task.FromResult(response);
            };
            Throws(() => harness.Transport.Send(new GraphCalendarRequest("GET",
                EventReadPath(), null, ReadHeaders())),
                "CONNECTOR_REDIRECT_OR_HOST_MISMATCH",
                "A connector response with a different effective URL is rejected.");
            redirectedRequest.Dispose();
        }

        using (var harness = new Harness(timeoutSeconds: 1))
        {
            harness.Handler.Respond = async (_, cancellationToken) =>
            {
                await Task.Delay(Timeout.Infinite, cancellationToken).ConfigureAwait(false);
                return JsonResponse(HttpStatusCode.OK, "{}");
            };
            var timeout = ThrowsProvider(() => harness.Adapter.CreateEvent(Intent(InterviewMode.Online)));
            Equal("PROVIDER_TIMEOUT", timeout.Code,
                "The bounded server HTTP call surfaces a timeout.");
            Equal(true, timeout.OutcomeUnknown,
                "A create timeout remains an unknown mutation outcome.");
            Equal(1, harness.Handler.InvocationCount,
                "A timed-out non-idempotent create is not retried.");
        }

        using (var harness = new Harness(timeoutSeconds: 1))
        {
            harness.Handler.Respond = async (_, cancellationToken) =>
            {
                await Task.Delay(Timeout.Infinite, cancellationToken).ConfigureAwait(false);
                return JsonResponse(HttpStatusCode.OK, "");
            };
            var eventAttendees = new[]
            {
                new GraphCalendarAttendee("ta@example.invalid", "required", "accepted")
            };
            var calendarEvent = new GraphCalendarEvent("event-1", OperationId.ToString("D"),
                OperationId.ToString("D"), StartUtc, EndUtc, eventAttendees, true,
                "teamsForBusiness", "https://teams.microsoft.com/l/meetup-join/synthetic",
                "W/\"event-synthetic\"");
            var timeout = ThrowsProvider(() => harness.Adapter.AddCandidateAttendee(
                calendarEvent, Intent(InterviewMode.Online)));
            Equal("PROVIDER_TIMEOUT", timeout.Code,
                "An attendee PATCH timeout is surfaced as uncertain.");
            Equal(true, timeout.OutcomeUnknown,
                "An attendee PATCH timeout requires reconciliation.");
            Equal(1, harness.Handler.InvocationCount,
                "A timed-out attendee PATCH is not retried.");
        }

        using (var harness = new Harness())
        {
            harness.Handler.Respond = (_, _) => Task.FromResult(JsonResponse(HttpStatusCode.OK,
                new string('x', ServerGraphCalendarTransport.MaximumResponseBytes + 1)));
            Throws(() => harness.Transport.Send(new GraphCalendarRequest("GET",
                EventReadPath(), null, ReadHeaders())), "GRAPH_RESPONSE_TOO_LARGE",
                "The HTTP invoker stops streaming when the response exceeds its byte limit.");
        }
    }

    private static CalendarBookingIntent Intent(InterviewMode mode)
    {
        var query = new AvailabilityQuery(mode, StartUtc,
            TimeZoneInfo.ConvertTimeToUtc(new DateTime(2030, 1, 7, 17, 0, 0),
                TimeZoneInfo.FindSystemTimeZoneById(AvailabilitySettings.TimeZoneId)),
            60, true, "ta@example.invalid", mode == InterviewMode.Onsite,
            mode == InterviewMode.Onsite ? "room@example.invalid" : null);
        return new CalendarBookingIntent(OperationId, CandidateId, "candidate-row-v1", true,
            "candidate@example.invalid", Guid.Parse("33333333-4444-5555-6666-777777777777"),
            "https://careers.example.invalid/synthetic-role", Guid.Parse("44444444-5555-6666-7777-888888888888"),
            mode == InterviewMode.Onsite
                ? Guid.Parse("55555555-6666-7777-8888-999999999999") : null,
            mode, StartUtc, EndUtc, query);
    }

    private static AvailabilitySettings Settings()
    {
        var hours = new Dictionary<DayOfWeek, DailyBusinessHours>
        {
            [DayOfWeek.Monday] = new DailyBusinessHours(TimeSpan.FromHours(9), TimeSpan.FromHours(17))
        };
        return new AvailabilitySettings(new[] { "example.invalid" }, new[] { 60 }, hours,
            0, 30, 30, Guid.Parse("66666666-7777-8888-9999-aaaaaaaaaaaa"), 20);
    }

    private static string ScheduleJson(string view) =>
        "{\"value\":[{\"scheduleId\":\"ta@example.invalid\",\"availabilityView\":\"" + view +
        "\",\"scheduleItems\":[],\"workingHours\":{\"daysOfWeek\":[\"monday\"]," +
        "\"startTime\":\"09:00:00.0000000\",\"endTime\":\"17:00:00.0000000\"," +
        "\"timeZone\":{\"name\":\"SE Asia Standard Time\"}}}]}";

    private static string EventJson(Guid operationId, bool cancelled, bool online)
    {
        var localStart = TimeZoneInfo.ConvertTimeFromUtc(StartUtc,
            TimeZoneInfo.FindSystemTimeZoneById(AvailabilitySettings.TimeZoneId));
        var localEnd = TimeZoneInfo.ConvertTimeFromUtc(EndUtc,
            TimeZoneInfo.FindSystemTimeZoneById(AvailabilitySettings.TimeZoneId));
        var fields = new Dictionary<string, object?>
        {
            ["id"] = "event-1",
            ["transactionId"] = operationId.ToString("D"),
            ["start"] = new { dateTime = localStart.ToString("yyyy-MM-dd'T'HH:mm:ss"), timeZone = AvailabilitySettings.TimeZoneId },
            ["end"] = new { dateTime = localEnd.ToString("yyyy-MM-dd'T'HH:mm:ss"), timeZone = AvailabilitySettings.TimeZoneId },
            ["attendees"] = new[]
            {
                new { emailAddress = new { address = "ta@example.invalid" }, type = "required", status = new { response = "accepted" } },
                new { emailAddress = new { address = "room@example.invalid" }, type = "resource", status = new { response = "accepted" } }
            },
            ["isOnlineMeeting"] = online,
            ["onlineMeetingProvider"] = online ? "teamsForBusiness" : null,
            ["onlineMeeting"] = online ? new { joinUrl = "https://teams.microsoft.com/l/meetup-join/synthetic" } : null,
            ["isCancelled"] = cancelled,
            ["@odata.etag"] = "W/\"event-synthetic\"",
            ["singleValueExtendedProperties"] = new[]
            {
                new { id = "String {" + PropertySetId.ToString("D").ToUpperInvariant() +
                    "} Name os_sr_bookingCorrelationId", value = operationId.ToString("D") }
            }
        };
        return JsonSerializer.Serialize(fields);
    }

    private static string EventReadPath()
    {
        var expand = Uri.EscapeDataString("singleValueExtendedProperties($filter=id eq '" +
            BookingConfiguration().CorrelationPropertyId + "')");
        return "/v1.0/users/organizer%40example.invalid/events/event-1?$select=" +
            "id,transactionId,start,end,attendees,isOnlineMeeting,onlineMeetingProvider,onlineMeeting,isCancelled" +
            "&$expand=" + expand;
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

    private static GraphCalendarBookingConfiguration BookingConfiguration() =>
        new GraphCalendarBookingConfiguration("organizer@example.invalid", PropertySetId);

    private static GraphHttpActionInvokerConfiguration RuntimeConfiguration(
        bool conditionalHeadersPreserved = true) =>
        new GraphHttpActionInvokerConfiguration(true, "os_sr_bookingGraph",
            "organizer@example.invalid", "serverGraphConnection", 1,
            conditionalHeadersPreserved, PropertySetId);

    private static HttpResponseMessage JsonResponse(HttpStatusCode status, string body) =>
        new HttpResponseMessage(status)
        {
            Content = new StringContent(body, Encoding.UTF8, "application/json")
        };

    private static GraphCalendarProviderFailure ThrowsProvider(Action action)
    {
        try { action(); }
        catch (GraphCalendarProviderFailure failure)
        {
            assertions++;
            return failure;
        }
        throw new InvalidOperationException("Expected a provider failure.");
    }

    private static void Throws(Action action, string expectedMessage, string description)
    {
        try { action(); }
        catch (InvalidOperationException exception)
        {
            Equal(expectedMessage, exception.Message, description);
            return;
        }
        throw new InvalidOperationException(description);
    }

    private static void Equal<T>(T expected, T actual, string description)
    {
        assertions++;
        if (!EqualityComparer<T>.Default.Equals(expected, actual))
            throw new InvalidOperationException(description + ": expected " + expected +
                ", got " + actual + ".");
    }

    private sealed class Harness : IDisposable
    {
        public Harness(int timeoutSeconds = 1)
        {
            Handler = new CapturingHandler();
            var configuration = RuntimeConfiguration();
            if (timeoutSeconds != configuration.TimeoutSeconds)
                configuration = new GraphHttpActionInvokerConfiguration(true,
                    configuration.ConnectionReferenceLogicalName, configuration.OrganizerMailbox,
                    configuration.IdentityConfigurationReference, timeoutSeconds,
                    configuration.ConditionalHeadersPreserved, PropertySetId);
            Invoker = new GraphHttpWithEntraIdActionInvoker(configuration,
                new RecordingAuthorization(configuration.IdentityConfigurationReference), Handler);
            Transport = new ServerGraphCalendarTransport(BookingConfiguration(),
                new BookingGraphConnectorBinding(configuration.ConnectionReferenceLogicalName,
                    true, configuration.TimeoutSeconds), Invoker);
            Adapter = new GraphCalendarBookingAdapter(Transport, BookingConfiguration());
        }

        public CapturingHandler Handler { get; }
        public GraphHttpWithEntraIdActionInvoker Invoker { get; }
        public ServerGraphCalendarTransport Transport { get; }
        public GraphCalendarBookingAdapter Adapter { get; }

        public void Dispose() => Invoker.Dispose();
    }

    private sealed class RecordingAuthorization : IGraphServerAuthorization
    {
        public RecordingAuthorization(string identityConfigurationReference) =>
            IdentityConfigurationReference = identityConfigurationReference;

        public string IdentityConfigurationReference { get; }

        public void ApplyAuthorization(HttpWebRequest request)
        {
            request.Headers[HttpRequestHeader.Authorization] = "Bearer " +
                Guid.Empty.ToString("N");
        }
    }

    private sealed class CapturingHandler : IGraphHttpRequestExecutor, IDisposable
    {
        public Func<HttpRequestMessage, CancellationToken, Task<HttpResponseMessage>> Respond
            { get; set; } = (_, _) => Task.FromResult(JsonResponse(HttpStatusCode.OK, "{}"));
        public List<CapturedRequest> Requests { get; } = new List<CapturedRequest>();
        public int InvocationCount => Requests.Count;
        public void Dispose() { }

        public GraphConnectorActionResponse Send(HttpWebRequest request, byte[] requestBody,
            int maximumResponseBytes)
        {
            using var message = new HttpRequestMessage(new HttpMethod(request.Method),
                request.RequestUri);
            foreach (var header in request.Headers.AllKeys)
            {
                if (header != null)
                    message.Headers.TryAddWithoutValidation(header, request.Headers[header]);
            }
            if (requestBody.Length > 0)
            {
                message.Content = new ByteArrayContent(requestBody);
                if (!string.IsNullOrEmpty(request.ContentType))
                    message.Content.Headers.TryAddWithoutValidation("Content-Type",
                        request.ContentType);
            }

            var captured = new CapturedRequest
            {
                Method = message.Method.Method,
                Uri = message.RequestUri!.AbsoluteUri,
                Body = message.Content == null ? null :
                    message.Content.ReadAsStringAsync().GetAwaiter().GetResult(),
                Headers = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase)
            };
            foreach (var header in message.Headers)
                captured.Headers[header.Key] = string.Join(",", header.Value);
            if (message.Content != null)
                foreach (var header in message.Content.Headers)
                    captured.Headers[header.Key] = string.Join(",", header.Value);
            Requests.Add(captured);

            using var timeout = new CancellationTokenSource(
                TimeSpan.FromSeconds(request.Timeout / 1000.0));
            HttpResponseMessage response;
            try
            {
                response = Respond(message, timeout.Token).GetAwaiter().GetResult();
            }
            catch (OperationCanceledException exception)
            {
                throw new WebException("Synthetic request timed out.", exception,
                    WebExceptionStatus.Timeout, null);
            }

            using (response)
            {
                if (response.RequestMessage == null) response.RequestMessage = message;
                var body = response.Content == null ? null :
                    response.Content.ReadAsStringAsync().GetAwaiter().GetResult();
                return new GraphConnectorActionResponse((int)response.StatusCode, body,
                    response.RequestMessage.RequestUri,
                    (int)response.StatusCode >= 300 && (int)response.StatusCode < 400 ? 1 : 0);
            }
        }
    }

    private sealed class CapturedRequest
    {
        public string Method { get; set; } = "";
        public string Uri { get; set; } = "";
        public string? Body { get; set; }
        public Dictionary<string, string> Headers { get; set; } =
            new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
    }
}
