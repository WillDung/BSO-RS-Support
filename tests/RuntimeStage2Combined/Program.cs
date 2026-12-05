using System.Globalization;
using System.Reflection;
using System.Text.Json;
using BsoRs.BookingRuntime;
using Microsoft.Xrm.Sdk;
using os_sr_avqg.BookingRuntime;
using os_sr_cact;

internal static class Stage2Main
{
    private static void Main(string[] args)
    {
        if (args.Length == 1 && args[0] == "--console-bridge")
            Program.Stage2ConsoleBridge();
        else
            Program.Stage2Tests();
    }
}

internal static partial class Program
{
    internal static void Stage2Tests()
    {
        CombinedBoundaryTests();
        PersistedFencing("Online", 2);
        PersistedFencing("Onsite", 3);
        Console.WriteLine($"PASS: {assertions} combined and persisted Stage2 fence assertions; provider completion not established");
    }

    private static void PersistedFencing(string mode, int claims)
    {
        var host = new CombinedHost();
        var input = SubmitInput(host.Capability(), mode);
        var operation = (Guid)input["OperationId"];
        host.Submit(input);
        var now = DateTime.UtcNow;
        var settings = new WorkItemStoreSettings
        {
            Enabled = true,
            AuthorizedWriterId = BookingWriter,
            StateValues = Enum.GetValues<WorkState>().ToDictionary(state => state, state => (int)state + 100)
        };
        var store = new WorkItemDataverseStore(host.Service, CombinedContext.Create(new ParameterCollection()),
            host.Policy, settings, () => now);
        WorkItem? requested = null;
        host.Fixture.Service.Transaction(() => requested = store.Read(operation));
        Check(requested != null && requested.State == WorkState.Requested && requested.Fence == 0,
            mode + " source work store reads persisted submitted work");
        var lease = Guid.NewGuid();
        var leased = false;
        host.Fixture.Service.Transaction(() =>
            leased = store.TryLease(requested!, lease, now, now.AddMinutes(1)));
        Check(leased, mode + " actual SDK work store leases requested work");
        WorkItem? current = null;
        host.Fixture.Service.Transaction(() => current = store.Read(operation));
        Check(current != null && current.State == WorkState.Leased && current.LeaseId == lease &&
            current.Fence == 1, mode + " lease records a persisted fencing token");
        var staleLease = true;
        host.Fixture.Service.Transaction(() =>
            staleLease = store.TryLease(requested!, Guid.NewGuid(), now, now.AddMinutes(1)));
        Check(!staleLease, mode + " stale work snapshot cannot acquire a second lease");
        var reserved = false;
        host.Fixture.Service.Transaction(() => reserved = store.TryReserve(current!, now));
        Check(reserved, mode + " current lease can claim work");
        WorkItem? claimed = null;
        host.Fixture.Service.Transaction(() => claimed = store.Read(operation));
        Check(claimed != null && claimed.State == WorkState.Claimed &&
            claimed.Fence == current!.Fence && claimed.LeaseId == lease,
            mode + " claim preserves lease and fence");
        var staleReserve = true;
        host.Fixture.Service.Transaction(() => staleReserve = store.TryReserve(current!, now));
        Check(!staleReserve && host.Fixture.Service.Count("os_sr_bkrs") == claims &&
            host.Fixture.CandidateState().Status == ActionRequest.Waiting &&
            host.Fixture.Service.Count("os_sr_csh") == 0,
            mode + " stale claim cannot mutate Candidate or release reservations");
        now = now.AddMinutes(2);
        var expiredMutation = true;
        host.Fixture.Service.Transaction(() => expiredMutation = store.TryMarkUncertain(claimed!, now));
        WorkItem? afterExpiry = null;
        host.Fixture.Service.Transaction(() => afterExpiry = store.Read(operation));
        Check(!expiredMutation && afterExpiry?.State == WorkState.Claimed &&
            afterExpiry.Fence == 1 && afterExpiry.LeaseId == lease &&
            host.Fixture.Service.Count("os_sr_bkrs") == claims,
            mode + " expired lease cannot mutate work or release reservations");
    }

    internal static void Stage2ConsoleBridge()
    {
        var host = new CombinedHost();
        var api = (BookingApiDispatcher)typeof(CombinedHost)
            .GetField("api", BindingFlags.NonPublic | BindingFlags.Instance)!.GetValue(host)!;
        var factory = (IOrganizationServiceFactory)typeof(CombinedHost)
            .GetField("factory", BindingFlags.NonPublic | BindingFlags.Instance)!.GetValue(host)!;
        string? line;
        while ((line = Console.ReadLine()) != null)
        {
            try
            {
                using var request = JsonDocument.Parse(line);
                var method = request.RootElement.GetProperty("Method").GetString();
                var payload = request.RootElement.GetProperty("Payload");
                object result;
                if (method == "diagnostics")
                {
                    result = new
                    {
                        CandidateStatus = host.Fixture.CandidateState().Status,
                        WorkCount = host.Fixture.Service.Count("os_sr_bkw"),
                        IntentCount = host.Fixture.Service.Count("os_sr_intv"),
                        ReceiptCount = host.Fixture.Service.Count("os_sr_oprc"),
                        ReservationCount = host.Fixture.Service.Count("os_sr_bkrs"),
                        HistoryCount = host.Fixture.Service.Count("os_sr_csh")
                    };
                }
                else
                {
                    var input = new ParameterCollection
                    {
                        ["Method"] = method,
                        ["CandidateId"] = Guid.Parse(payload.GetProperty("CandidateId").GetString()!)
                    };
                    if (method == "submit" || method == "getStatus")
                        input["OperationId"] = Guid.Parse(payload.GetProperty("OperationId").GetString()!);
                    if (method == "submit")
                    {
                        foreach (var key in new[] { "ExpectedCandidateRowVersion", "CapabilityToken", "Mode" })
                            input[key] = payload.GetProperty(key).GetString()!;
                        foreach (var key in new[] { "SelectedStartUtc", "SelectedEndUtc" })
                            input[key] = DateTime.Parse(payload.GetProperty(key).GetString()!,
                                CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind);
                    }
                    object? response = null;
                    host.Fixture.Service.Transaction(() =>
                        response = api.Execute(CombinedContext.Create(input), factory));
                    result = response!;
                }
                Console.WriteLine(JsonSerializer.Serialize(new { Result = result }));
            }
            catch (Exception error)
            {
                Console.WriteLine(JsonSerializer.Serialize(new { Error = error.Message }));
            }
            Console.Out.Flush();
        }
    }
}
