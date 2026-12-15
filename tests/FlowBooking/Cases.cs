using os_sr_cact;
using os_sr_cact.BookingRuntime;
using Microsoft.Xrm.Sdk;

internal static class FlowMain
{
    public static void Main(string[] args)
    {
        if (args.Length == 1)
            Program.HostTests(System.Reflection.Assembly.Load(File.ReadAllBytes(args[0])));
        else { Program.FlowTests(); Program.HostTests(); }
    }
}

internal static partial class Program
{
    private sealed class Authority(Fixture fixture) : IFlowBookingAuthority
    {
        public FlowEvidence Evidence = new() {
            OrganizerActor = Actor, Organizer = "organizer@example.invalid", LinkedVietnamCareer = true,
            OnlineLocationVerified = true, TaFree = true, RoomFree = true, CheckedUtc = DateTime.UtcNow
        };
        public void RequireReady(IPluginExecutionContext ctx)
        {
            if (ctx.UserId != Actor) throw new OperationError("ACTOR");
        }
        public BookingContext Resolve(IOrganizationService caller, Guid candidate, BookingMode mode) =>
            fixture.Resolver.Resolve(caller, candidate, mode);
        public FlowEvidence Verify(IOrganizationService caller, Guid actor, BookingIntentRequest request,
            BookingContext references, string? hint)
        {
            Evidence.Versions = new BookingReferenceVersions {
                CvContract = "candidate-url-v1", CvUrl = "https://example.invalid/synthetic-cv",
                TaId = Ta, TaVersion = fixture.Service.Get("os_sr_ta", Ta).RowVersion,
                CareerId = Career, CareerVersion = fixture.Service.Get("os_sr_lgcar", Career).RowVersion,
                RoomId = request.Mode == BookingMode.Offline ? Room : null,
                RoomVersion = request.Mode == BookingMode.Offline ? fixture.Service.Get("os_sr_loc", Room).RowVersion : null
            };
            return Evidence;
        }
    }
    public static void FlowTests()
    {
        int count = 0;
        void Check(bool ok) { if (!ok) throw new Exception("Failed check " + (count+1)); count++; }
        void Deny(Action action)
        {
            try { action(); }
            catch (OperationError) { count++; return; }
            throw new Exception("Allowed at " + (count+1));
        }
        try { new FlowBookingPlugin().Execute(null!); throw new Exception("Enabled"); }
        catch (InvalidPluginExecutionException ex) { Check(ex.Message == "FLOW_BOOKING_DISABLED"); }
        foreach (var mode in new[] { BookingMode.Online, BookingMode.Offline })
        {
            var f = new Fixture(allowLegacyOutcomes:false);
            f.Resolver.ScopeId = Guid.NewGuid();
            foreach (var key in new[] { $"CAND-{Candidate:D}-R01", $"TA-{Ta:D}", $"ROOM-{Room:D}" })
                f.Service.Create(new Entity("os_sr_bklk") { ["os_sr_bklk_key"] = key });
            var a = new Authority(f);
            var e = a.Evidence;
            var op = new FlowBooking(a, new BookingPersistenceSettings {
                Enabled=true, SchemaApproved=true, ApiIdentityBound=true, AuthorizedIntegrationWriterId=Actor,
                OnlineModeValue=1, OfflineModeValue=2, StateValues=Enum.GetValues<BookingPersistenceState>().ToDictionary(x=>x,StateValue)
            }, ReservationSettings());
            var id = Guid.NewGuid();
            var ctx = PluginContextProxy.Create(Actor,Actor,30);
            string Run(string command, string? hint=null, Guid? alternate=null)
            {
                var input = Request(alternate ?? id);
                input.Mode = mode;
                input.StartUtc = DateTime.UtcNow.Date.AddDays(2).AddHours(3).AddMinutes(7);
                input.EndUtc = input.StartUtc.AddMinutes(45);
                var output = new ParameterCollection();
                f.Service.Transaction(() => op.Execute(f.Service, ctx, new FakeCoreStore(f.Service,ctx), input,
                    command, Ta, mode==BookingMode.Online ? null : Room, hint, output));
                return (string)output["State"];
            }
            e.OrganizerActor=Guid.NewGuid(); Deny(()=>Run("Claim")); e.OrganizerActor=Actor;
            e.LinkedVietnamCareer=false; Deny(()=>Run("Claim")); e.LinkedVietnamCareer=true;
            e.CheckedUtc=DateTime.UtcNow.AddMinutes(-6); Deny(()=>Run("Claim")); e.CheckedUtc=DateTime.UtcNow;
            e.TaFree=false; Deny(()=>Run("Claim")); e.TaFree=true;
            e.RoomFree=false; if(mode==BookingMode.Offline) Deny(()=>Run("Claim"));
            e.RoomFree=true;
            Check(Run("Claim")=="DispatchOnce");
            Check(Run("Claim")=="ReconciliationRequired");
            Deny(()=>Run("Claim",null,Guid.NewGuid()));
            Check(Run("Uncertain")=="ReconciliationRequired");
            Check(Run("Observe","untrusted")=="ReconciliationRequired");
            var onsite = mode==BookingMode.Offline;
            var start = DateTime.UtcNow.Date.AddDays(2).AddHours(3).AddMinutes(7);
            e.Match = new CalendarMatch {
                Id="synthetic-event", Organizer=e.Organizer, Transaction=Guid.NewGuid(), Matches=1,
                StartUtc=start, EndUtc=start.AddMinutes(45), Candidate="synthetic.candidate@example.invalid",
                Ta="synthetic.ta@example.invalid", Resource=onsite ? "synthetic.room@example.invalid" : null,
                Teams=!onsite, AttendeeCount=onsite ? 3 : 2
            };
            Check(Run("Observe")=="ReconciliationRequired");
            e.Match.Transaction=id;
            e.Match.Cancelled=true; Check(Run("Observe")=="ReconciliationRequired"); e.Match.Cancelled=false;
            e.Match.Matches=2; Check(Run("Observe")=="ReconciliationRequired"); e.Match.Matches=1;
            e.Match.Teams=onsite; Check(Run("Observe")=="ReconciliationRequired"); e.Match.Teams=!onsite;
            e.Match.AttendeeCount++; Check(Run("Observe")=="ReconciliationRequired"); e.Match.AttendeeCount--;
            Check(Run("Observe")== (mode==BookingMode.Online ? "Verified":"RoomPending"));
            if(mode==BookingMode.Offline) Check(Run("Complete")=="ReconciliationRequired");
            e.Match.RoomAccepted=true;
            e.CheckedUtc=DateTime.UtcNow.AddMinutes(-6); Deny(()=>Run("Complete")); e.CheckedUtc=DateTime.UtcNow;
            Check(Run("Complete","other-event")=="ReconciliationRequired");
            f.Service.FailOnReceiptAction="RecordBookingOutcome";
            try { Run("Complete"); throw new Exception("Expected receipt fault"); }
            catch (InvalidOperationException) { count++; }
            f.Service.FailOnReceiptAction=null;
            Check(Run("Observe","synthetic-event")=="Verified");
            Check(f.Service.Get("os_sr_cand",Candidate).GetAttributeValue<OptionSetValue>("os_sr_cand_stat").Value==ActionRequest.Waiting);
            Check(Run("Complete")=="Confirmed");
            Check(Run("Complete")=="Confirmed");
            Check(Run("Claim")=="Confirmed");
            Check(f.Service.Count("os_sr_csh")==1 && f.Service.Count("os_sr_oprc")==2 &&
                f.Service.Count("os_sr_intv")==1);
        }
        Console.WriteLine($"Flow Booking passed {count} checks");
    }
    private static ReservationStoreSettings ReservationSettings() => new()
    {
        Enabled = true, SchemaApproved = true, LockSchemaApproved = true,
        AuthorizedWriterId = Actor, OnlineModeValue = 1, OfflineModeValue = 2,
        Round1OptionValue = ActionRequest.Round1, ProposedScheduleStatusValue = ActionRequest.ScheduleProposed,
        ActiveScheduleStatusValue = ActionRequest.ScheduleActive,
        CancelledScheduleStatusValue = ActionRequest.ScheduleCancelled, WithdrawnScheduleStatusValue = 100000003,
        RequestedStateValue = StateValue(BookingPersistenceState.Requested),
        ProviderAttemptStartedStateValue = StateValue(BookingPersistenceState.ProviderAttemptStarted),
        ExternalCreatedStateValue = StateValue(BookingPersistenceState.ExternalCreated),
        ConfirmedStateValue = StateValue(BookingPersistenceState.Confirmed),
        FailedStateValue = StateValue(BookingPersistenceState.Failed),
        IndeterminateStateValue = StateValue(BookingPersistenceState.Indeterminate),
        ReconciliationRequiredStateValue = StateValue(BookingPersistenceState.ReconciliationRequired),
        MaximumIntervalMinutes = 120
    };
}
