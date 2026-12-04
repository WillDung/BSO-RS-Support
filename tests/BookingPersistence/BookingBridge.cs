using System.Globalization;
using System.Text.Json;
using os_sr_cact;
using os_sr_avqg;
using os_sr_avqg.BookingTransport;

internal static partial class Program
{
    private static int RunBookingBridge()
    {
        var host = new OfflineBookingHost();
        string? line;
        while ((line = Console.ReadLine()) != null)
        {
            try
            {
                using var request = JsonDocument.Parse(line);
                var response = host.Dispatch(request.RootElement);
                Console.WriteLine(JsonSerializer.Serialize(new { Result = response }));
            }
            catch (Exception error)
            {
                var code = error is CandidateBookingContractException ||
                    error is OperationError ? error.Message : "OFFLINE_BRIDGE_ERROR";
                Console.WriteLine(JsonSerializer.Serialize(new { Error = code }));
            }
            Console.Out.Flush();
        }
        return 0;
    }

    private sealed class OfflineBookingHost
    {
        private readonly Fixture fixture = new(integrationWriter: BookingWriter);
        private readonly AuthenticatedBookingCaller caller = new(Actor);
        private readonly PersistedBookingCommands commands;
        private readonly SyntheticBookingInvoker invoker;
        private readonly CandidateBookingContractService contract;

        public OfflineBookingHost()
        {
            fixture.Resolver.ScopeId = BookingScope;
            commands = new PersistedBookingCommands(fixture);
            var lifecycle = new CandidateCoreCalendarBookingLifecycle(commands);
            var settings = new AvailabilitySettings(
                new[] { "example.invalid" },
                new[] { 30, 60 },
                new Dictionary<DayOfWeek, DailyBusinessHours>
                {
                    [DayOfWeek.Monday] = new(TimeSpan.FromHours(9), TimeSpan.FromHours(17)),
                    [DayOfWeek.Tuesday] = new(TimeSpan.FromHours(9), TimeSpan.FromHours(17)),
                    [DayOfWeek.Wednesday] = new(TimeSpan.FromHours(9), TimeSpan.FromHours(17)),
                    [DayOfWeek.Thursday] = new(TimeSpan.FromHours(9), TimeSpan.FromHours(17)),
                    [DayOfWeek.Friday] = new(TimeSpan.FromHours(9), TimeSpan.FromHours(17))
                },
                15, 30, 10, BookingWriter, 25);
            var graphConfiguration = new GraphCalendarBookingConfiguration(
                "organizer@example.invalid",
                Guid.Parse("20000000-0000-0000-0000-000000000001"));
            invoker = new SyntheticBookingInvoker(fixture.Service, graphConfiguration);
            var transport = new ServerGraphCalendarTransport(
                graphConfiguration,
                new BookingGraphConnectorBinding("os_sr_syntheticGraph", true, 30),
                invoker);
            var provider = new GraphCalendarBookingAdapter(transport, graphConfiguration);
            var coordinatorFactory = new PersistedBookingCoordinatorFactory(
                provider, lifecycle, settings);
            contract = new CandidateBookingContractService(commands, commands,
                coordinatorFactory, fixture.NewCapabilityGrantStore(),
                ActionRequest.Waiting, true, () => BookingNow);
        }

        public object Dispatch(JsonElement request)
        {
            var method = request.GetProperty("Method").GetString() ??
                throw new InvalidOperationException("BRIDGE_METHOD_REQUIRED");
            var payload = request.GetProperty("Payload");
            switch (method)
            {
                case "getCapability":
                    return contract.GetCapability(caller,
                        Guid.Parse(payload.GetProperty("CandidateId").GetString()!));
                case "submit":
                    return contract.Submit(caller, new CandidateBookingSubmitV1(
                        Guid.Parse(payload.GetProperty("OperationId").GetString()!),
                        Guid.Parse(payload.GetProperty("CandidateId").GetString()!),
                        payload.GetProperty("ExpectedCandidateRowVersion").GetString()!,
                        payload.GetProperty("CapabilityToken").GetString()!,
                        payload.GetProperty("Mode").GetString()!,
                        ParseUtc(payload.GetProperty("SelectedStartUtc").GetString()!),
                        ParseUtc(payload.GetProperty("SelectedEndUtc").GetString()!)));
                case "getStatus":
                    return contract.GetStatus(caller,
                        Guid.Parse(payload.GetProperty("CandidateId").GetString()!),
                        Guid.Parse(payload.GetProperty("OperationId").GetString()!));
                case "readback":
                    return Readback();
                case "diagnostics":
                    return Diagnostics();
                default:
                    throw new CandidateBookingContractException("BOOKING_METHOD_NOT_SUPPORTED");
            }
        }

        private object Readback()
        {
            var candidate = fixture.CandidateState();
            var schedule = fixture.Service.FindSchedule(Candidate, ActionRequest.ScheduleActive);
            return new
            {
                CandidateStatus = candidate.Status == ActionRequest.Scheduled ? "scheduled" : "waiting",
                ScheduleRows = schedule == null ? Array.Empty<object>() : new object[]
                {
                    new
                    {
                        Active = true,
                        StartUtc = FormatUtc(schedule.GetAttributeValue<DateTime>("os_sr_intv_strt")),
                        EndUtc = FormatUtc(schedule.GetAttributeValue<DateTime>("os_sr_intv_end"))
                    }
                }
            };
        }

        private object Diagnostics() => new
        {
            ProviderCalls = invoker.ProviderCalls,
            CreateCount = invoker.CreateCount,
            ConditionalPatchCount = invoker.ConditionalPatchCount,
            CandidateStatus = fixture.CandidateState().Status,
            HistoryCount = fixture.Service.Count("os_sr_csh"),
            ReceiptCount = fixture.Service.Count("os_sr_oprc"),
            ScheduleCount = fixture.Service.Count("os_sr_intv")
        };

        private static DateTime ParseUtc(string value)
        {
            var parsed = DateTime.Parse(value, CultureInfo.InvariantCulture,
                DateTimeStyles.RoundtripKind);
            if (parsed.Kind != DateTimeKind.Utc)
                throw new CandidateBookingContractException("BOOKING_TIME_NOT_UTC");
            return parsed;
        }

        private static string FormatUtc(DateTime value) =>
            value.ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'",
                CultureInfo.InvariantCulture);
    }
}
