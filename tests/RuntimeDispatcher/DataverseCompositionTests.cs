using BsoRs.BookingRuntime;
using Microsoft.Xrm.Sdk;
using os_sr_cact;
using os_sr_cact.BookingRuntime;

internal static partial class Program
{
    private static void DataverseCompositionTests()
    {
        var fixture = new Fixture(integrationWriter: BookingWriter);
        fixture.Resolver.ScopeId = BookingScope;
        var context = RuntimeContext.Create("os_sr_bkcmd", Actor, BookingWriter);
        var request = Request(Guid.NewGuid());
        var settings = ReservationSettings();
        var boundary = new BoundaryPolicy();
        var reservation = new DataverseBookingReservationComposition(settings, boundary);
        var work = new DataverseBookingWorkItemComposition(settings,
            new WorkItemStoreSettings
            {
                Enabled = true,
                AuthorizedWriterId = BookingWriter,
                StateValues = Enum.GetValues<WorkState>().ToDictionary(state => state, state => (int)state + 200)
            }, new WorkPolicy(), boundary);
        var dispatcher = new BookingCommandDispatcher(fixture.Service, fixture.Service, context,
            fixture.NewStore(), new DispatchAuthorization(), reservation, work, BookingWriter);
        try
        {
            fixture.Service.Transaction(() => dispatcher.BeginOrRead(request));
            throw new Exception("Expected unavailable reservation lock");
        }
        catch (ReservationStoreException error)
        {
            Check(error.Code == "RESERVATION_LOCK_UNAVAILABLE", "real reservation store fails closed");
        }
        Check(fixture.Service.Count("os_sr_intv") == 0 && fixture.Service.Count("os_sr_oprc") == 0 &&
            fixture.Service.Count("os_sr_bkrs") == 0 && fixture.Service.Count("os_sr_bkw") == 0,
            "real reservation lock failure rolls back intent and receipt");

        BookingPersistenceResult? intent = null;
        fixture.Service.Transaction(() => intent = fixture.Store.BeginOrRead(request));
        var binding = PersistedBookingBinding.Load(fixture.Service, context, settings,
            request.OperationId, Candidate, intent!.ScheduleId);
        Check(binding.Reservation.CandidateId == Candidate && binding.Reservation.ActorId == Actor &&
            binding.Reservation.ScopeId == BookingScope && binding.Reservation.TeachingAssistantId == Ta &&
            binding.Reservation.RoomId == Room && binding.IntentVersion.Length != 0 &&
            binding.ReferenceFingerprint.Length == 64,
            "binding is read from persisted intent and matching receipt");
        var wrongActor = RuntimeContext.Create("os_sr_bkcmd", Guid.NewGuid(), BookingWriter);
        Reject(() => PersistedBookingBinding.Load(fixture.Service, wrongActor, settings,
            request.OperationId, Candidate, intent.ScheduleId), "BOOKING_BINDING_INVALID");
        Reject(() => reservation.VerifyForMutation(fixture.Service, wrongActor, fixture.Store,
            request.OperationId, Candidate), "BOOKING_PROVIDER_PROVENANCE_UNAVAILABLE");
        boundary.ProviderDisabled = false;
        Reject(() => work.Enqueue(fixture.Service, context, fixture.Store, request, intent),
            "PROVIDER_MUST_BE_DISABLED");
        boundary.ProviderDisabled = true;
        boundary.Shared = false;
        Reject(() => reservation.Acquire(fixture.Service, context, fixture.Store, request, intent),
            "SHARED_BOUNDARY_UNAVAILABLE");
        boundary.Shared = true;
        try
        {
            work.Enqueue(fixture.Service, context, fixture.Store, request, intent);
            throw new Exception("Expected unavailable SDK metadata");
        }
        catch (NotSupportedException)
        {
            Check(fixture.Service.Count("os_sr_bkw") == 0, "missing work metadata creates no work");
        }
        var row = fixture.Service.Get("os_sr_intv", intent.ScheduleId);
        row["os_sr_intv_careid"] = Guid.NewGuid().ToString("D");
        fixture.Service.Update(row);
        var changed = PersistedBookingBinding.Load(fixture.Service, context, settings,
            request.OperationId, Candidate, intent.ScheduleId);
        Check(changed.ReferenceFingerprint != binding.ReferenceFingerprint,
            "reference identifier drift changes identifier-only binding");
        var receipt = fixture.Service.GetByValue("os_sr_oprc", "os_sr_oprc_corid", request.OperationId.ToString("D"));
        receipt["os_sr_oprc_hash"] = new string('b', 64);
        fixture.Service.Update(receipt);
        Reject(() => PersistedBookingBinding.Load(fixture.Service, context, settings,
            request.OperationId, Candidate, intent.ScheduleId), "BOOKING_BINDING_INVALID");
    }

    private static ReservationStoreSettings ReservationSettings() => new()
    {
        Enabled = true, SchemaApproved = true, LockSchemaApproved = true,
        AuthorizedWriterId = BookingWriter, OnlineModeValue = 1, OfflineModeValue = 2,
        Round1OptionValue = ActionRequest.Round1, ProposedScheduleStatusValue = ActionRequest.ScheduleProposed,
        ActiveScheduleStatusValue = ActionRequest.ScheduleActive,
        CancelledScheduleStatusValue = ActionRequest.ScheduleCancelled, WithdrawnScheduleStatusValue = 100000003,
        RequestedStateValue = 10, ProviderAttemptStartedStateValue = 11,
        ExternalCreatedStateValue = 12, ConfirmedStateValue = 13, FailedStateValue = 14,
        IndeterminateStateValue = 15, ReconciliationRequiredStateValue = 16, MaximumIntervalMinutes = 180
    };

    private sealed class BoundaryPolicy : IBookingReservationBoundaryPolicy
    {
        internal bool Shared = true;
        internal bool ProviderDisabled = true;
        public void RequireSharedBoundary(IPluginExecutionContext context)
        {
            if (!Shared) throw new OperationError("SHARED_BOUNDARY_UNAVAILABLE");
        }
        public void RequireProviderDispatchDisabled(IPluginExecutionContext context)
        {
            if (!ProviderDisabled) throw new OperationError("PROVIDER_MUST_BE_DISABLED");
        }
    }

    private sealed class WorkPolicy : IWorkItemServerPolicy
    {
        public void RequireReady(IPluginExecutionContext context) { }
        public void RequireAuthorized(IPluginExecutionContext context, WorkItemMutation mutation, WorkItem item) { }
        public void RequireAtomicIntentAndReceipt(IPluginExecutionContext context, WorkItem item) { }
        public void RequireDispatchQuiescence(IPluginExecutionContext context, WorkItem item) { }
    }
}
