using BsoRs.BookingRuntime;
using Microsoft.Xrm.Sdk;
using os_sr_avqg.BookingRuntime;
using os_sr_cact;
using os_sr_cact.BookingRuntime;

internal static partial class Program
{
    private sealed class HostServices(IPluginExecutionContext ctx, IOrganizationService service)
        : IServiceProvider, ITracingService
    {
        public object? GetService(Type type) => type == typeof(IPluginExecutionContext) ? ctx :
            type == typeof(IOrganizationServiceFactory) ? new ServiceFactory(service) :
            type == typeof(ITracingService) ? this : null;
        public void Trace(string format, params object[] args) { }
    }

    internal static void HostTests()
    {
        var before = assertions;
        void Denied(Action action, string code)
        {
            try { action(); throw new Exception("unexpected acceptance"); }
            catch (InvalidPluginExecutionException e) { Check(e.Message == code, code); }
        }
        Denied(() => new CandidateBookingApiPlugin().Execute(null!), "BOOKING_API_DISABLED");
        Denied(() => new CandidateBookingCommandPlugin().Execute(null!), "BOOKING_COMMAND_DISABLED");
        foreach (var mode in new[] { "Online", "Onsite" })
        {
            var h = new CombinedHost();
            var service = h.Service;
            var db = h.Fixture.Service;
            BookingAssignment Assignment(bool online = true, Guid? worker = null, int ttl = 60) =>
                new(Organization, Actor, BookingWriter, worker ?? TrustedWorker, Role, Candidate, BookingScope,
                    DateTime.UtcNow.AddMinutes(ttl), online);
            BookingAssignment? current = null;
            var source = new BookingAssignments((org, actor, candidate) => current);
            var api = new CandidateBookingApiPlugin(new BookingApiHost(source, h.ApiSettings));
            var settings = new BookingPersistenceSettings
            {
                Enabled = true, SchemaApproved = true, ApiIdentityBound = true,
                AuthorizedIntegrationWriterId = BookingWriter, OnlineModeValue = 1, OfflineModeValue = 2,
                StateValues = Enum.GetValues<BookingPersistenceState>().ToDictionary(x => x, StateValue)
            };
            var work = new WorkItemStoreSettings
            {
                Enabled = true, AuthorizedWriterId = BookingWriter,
                StateValues = Enum.GetValues<WorkState>().ToDictionary(x => x, x => (int)x + 100)
            };
            var boundary = new SharedSchedulingBoundary(Organization, BookingWriter, true, true, true, true, true);
            var host = new BookingCommandHost(source, ReservationSettings(), work, boundary, settings,
                h.Fixture.Resolver, new SnapshotResolverFactory(h.Fixture) { UseIntent = true }, new SnapshotKeys());
            var command = new CandidateBookingCommandPlugin(host);
            var manual = CombinedContext.Create(new ParameterCollection(), "os_sr_cact");
            ((CombinedContext)(object)manual).EffectiveUser = Actor;
            Check(host.ManualHandler(manual) is ApplyCandidateAction, "manual Core path enrolled");
            var observed = CombinedContext.Create(new ParameterCollection(), "os_sr_obsact2");
            ((CombinedContext)(object)observed).EffectiveUser = Actor;
            Check(host.ManualHandler(observed) is ObservedRound1V2, "observed reschedule path enrolled");
            var read = new ParameterCollection { ["Method"] = "getCapability", ["CandidateId"] = Candidate };
            IPluginExecutionContext? parent = null;
            ParameterCollection Invoke(ParameterCollection input)
            {
                parent = CombinedContext.Create(input);
                db.Transaction(() => api.Execute(new HostServices(parent, service)));
                return parent.OutputParameters;
            }
            bool revoke = false;
            service.Dispatch = request =>
            {
                if (request.RequestName != BookingSdkDispatcher.MessageName) return null;
                var nested = CombinedContext.Create(request.Parameters, request.RequestName, 2);
                ((CombinedContext)(object)nested).Parent = parent;
                command.Execute(new HostServices(nested, service));
                if (revoke) current = null;
                var response = new OrganizationResponse();
                foreach (var pair in nested.OutputParameters) response.Results[pair.Key] = pair.Value;
                return response;
            };
            foreach (var invalid in new BookingAssignment?[] { null, Assignment(worker: Actor), Assignment(ttl: -1) })
            {
                current = invalid;
                Denied(() => Invoke(read), "BOOKING_API_REJECTED");
            }
            current = Assignment(false);
            Check(!((string[])Invoke(read)["AllowedModes"]).Contains("Online"), "Online requires Location proof");
            current = Assignment();
            var grant = Invoke(read);
            var start = DateTime.UtcNow.Date.AddDays(10).AddHours(2);
            var submit = new ParameterCollection
            {
                ["Method"] = "submit", ["CandidateId"] = Candidate, ["OperationId"] = Guid.NewGuid(),
                ["ExpectedCandidateRowVersion"] = grant["ExpectedCandidateRowVersion"],
                ["CapabilityToken"] = grant["CapabilityToken"], ["Mode"] = mode,
                ["SelectedStartUtc"] = start, ["SelectedEndUtc"] = start.AddMinutes(30)
            };
            revoke = true;
            Denied(() => Invoke(submit), "BOOKING_API_REJECTED");
            Check(current == null && db.Count("os_sr_bkrs") == 0 && db.Count("os_sr_intv") == 0 &&
                db.Count("os_sr_bkw") == 0 && db.Count("os_sr_oprc") == 0, "revocation rolls back");
            revoke = false;
            current = Assignment();
            h.Fixture.Resolver.ScopeId = Guid.NewGuid();
            Denied(() => Invoke(submit), "BOOKING_API_REJECTED");
            h.Fixture.Resolver.ScopeId = BookingScope;
            var result = Invoke(submit);
            Check((string)result["State"] == "Pending" && !(bool)result["CandidateTransitionCommitted"] &&
                (Guid)result["OperationId"] == (Guid)submit["OperationId"], mode + " typed pending result");
            h.Fixture.Resolver.CvUrl = "https://example.invalid/changed";
            Denied(() => Invoke(submit), "BOOKING_API_REJECTED");
            h.Fixture.Resolver.CvUrl = "https://example.invalid/synthetic-cv";
            Check((string)Invoke(submit)["State"] == "Pending" && db.Count("os_sr_bkw") == 1 &&
                db.Count("os_sr_bkrs") == (mode == "Online" ? 2 : 3), mode + " exact replay");
        }
        Console.WriteLine($"PASS: {assertions - before} private host assertions");
    }
}
