using System;
using System.Globalization;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using BsoRs.BookingRuntime;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Query;

namespace os_sr_cact.BookingRuntime
{
    // The host must establish that every competing scheduling path either uses
    // this boundary or is disabled. No implementation is supplied by default.
    internal interface IBookingReservationBoundaryPolicy
    {
        void RequireSharedBoundary(IPluginExecutionContext context);
        void RequireProviderDispatchDisabled(IPluginExecutionContext context);
    }

    // Both synchronous hosts must use the same deployed lock/claim tables.
    // Host attestations are server settings, never fields on the command.
    internal sealed class SharedSchedulingBoundary : IBookingReservationBoundaryPolicy, IManualReservationServerPolicy
    {
        private readonly Guid organization, writer;
        private readonly bool ready, providerDisabled;

        internal SharedSchedulingBoundary(Guid organization, Guid writer,
            bool pathsEnrolled = false, bool backfillComplete = false,
            bool keysActive = false, bool isolationVerified = false, bool providerDisabled = false)
        {
            this.organization = organization;
            this.writer = writer;
            ready = organization != Guid.Empty && writer != Guid.Empty && pathsEnrolled &&
                backfillComplete && keysActive && isolationVerified;
            this.providerDisabled = providerDisabled;
        }

        private void RequireTransaction(IPluginExecutionContext context)
        {
            if (!ready || context == null || context.OrganizationId != organization ||
                !context.IsInTransaction || context.Stage != 30 || context.Mode != 0 ||
                context.Depth < 1 || context.InitiatingUserId == Guid.Empty)
                throw new OperationError("SHARED_SCHEDULING_BOUNDARY_UNAVAILABLE");
        }

        public void RequireReady(IPluginExecutionContext context)
        {
            RequireTransaction(context);
            if (context.Depth != 1 || context.UserId != context.InitiatingUserId ||
                context.UserId == writer ||
                (context.MessageName != "os_sr_cact" && context.MessageName != "os_sr_obsact2"))
                throw new OperationError("MANUAL_RESERVATION_TRANSACTION_REQUIRED");
        }

        public void RequireSharedBoundary(IPluginExecutionContext context)
        {
            RequireTransaction(context);
            if (context.MessageName != BookingSdkDispatcher.MessageName ||
                context.UserId != writer || context.InitiatingUserId == writer)
                throw new OperationError("SHARED_SCHEDULING_BOUNDARY_UNAVAILABLE");
        }

        public void RequireProviderDispatchDisabled(IPluginExecutionContext context)
        {
            RequireSharedBoundary(context);
            if (!providerDisabled) throw new OperationError("SHARED_SCHEDULING_BOUNDARY_UNAVAILABLE");
        }
    }

    internal interface IBookingWorkReferencePolicy
    {
        string Create(IOrganizationService service, IPluginExecutionContext context,
            Guid operationId, Guid candidateId, Guid queryId, string originalIntentVersion);
        bool Verify(IOrganizationService service, IPluginExecutionContext context, WorkItem item);
    }

    // Establishes that the initiating user of a provider-side mutation is a trusted worker
    // (or the persisted actor) for exactly this operation and candidate. Implementations
    // must use server-owned configuration and throw on any doubt; no default is supplied.
    internal interface IBookingWorkerIdentityPolicy
    {
        void Authorize(IPluginExecutionContext context, Guid actorId, Guid operationId, Guid candidateId);
        void RequireWork(IPluginExecutionContext context, WorkItem item);
    }

    // Only the server host can supply this binding. The operation and Candidate are
    // checked against persisted intent, receipt, work and claims by VerifyForMutation.
    internal sealed class BookingWorkerBinding : IBookingWorkerIdentityPolicy
    {
        private readonly Guid organization, writer, worker, actor, scope;

        internal BookingWorkerBinding(Guid organization, Guid writer, Guid worker, Guid actor, Guid scope)
        {
            if (organization == Guid.Empty || scope == Guid.Empty || writer == Guid.Empty ||
                worker == Guid.Empty || actor == Guid.Empty || writer == worker ||
                writer == actor || worker == actor)
                throw new OperationError("BOOKING_WORKER_BINDING_INVALID");
            (this.organization, this.writer, this.worker, this.actor, this.scope) =
                (organization, writer, worker, actor, scope);
        }

        public void Authorize(IPluginExecutionContext context, Guid actorId, Guid operationId, Guid candidateId)
        {
            if (context == null || context.OrganizationId != organization || context.UserId != writer ||
                context.InitiatingUserId != worker || context.MessageName != BookingSdkDispatcher.MessageName ||
                !context.IsInTransaction || context.Mode != 0 || context.Stage != 30 || context.Depth < 1 ||
                actorId != actor || operationId == Guid.Empty || candidateId == Guid.Empty)
                throw new OperationError("BOOKING_WORKER_DENIED");
        }

        public void RequireWork(IPluginExecutionContext context, WorkItem item)
        {
            Authorize(context, item.ActorId, item.OperationId, item.CandidateId);
            if (item.ScopeId != scope) throw new OperationError("BOOKING_WORKER_DENIED");
        }
    }

    // Everything required to prove provider-mutation provenance. Absent => fail closed.
    internal sealed class BookingMutationProvenance
    {
        internal BookingMutationProvenance(IBookingWorkerIdentityPolicy worker,
            IBookingWorkReferencePolicy references, IWorkItemServerPolicy workPolicy,
            WorkItemStoreSettings workSettings)
        {
            Worker = worker ?? throw new ArgumentNullException(nameof(worker));
            References = references ?? throw new ArgumentNullException(nameof(references));
            WorkPolicy = workPolicy ?? throw new ArgumentNullException(nameof(workPolicy));
            WorkSettings = workSettings ?? throw new ArgumentNullException(nameof(workSettings));
        }

        internal IBookingWorkerIdentityPolicy Worker { get; }
        internal IBookingWorkReferencePolicy References { get; }
        internal IWorkItemServerPolicy WorkPolicy { get; }
        internal WorkItemStoreSettings WorkSettings { get; }
    }

    internal sealed class DataverseBookingReservationComposition : IBookingReservationComposition
    {
        private readonly ReservationStoreSettings settings;
        private readonly IBookingReservationBoundaryPolicy boundary;
        private readonly BookingMutationProvenance? provenance;

        internal DataverseBookingReservationComposition(ReservationStoreSettings settings,
            IBookingReservationBoundaryPolicy boundary, BookingMutationProvenance? provenance = null)
        {
            this.settings = settings ?? throw new ArgumentNullException(nameof(settings));
            this.boundary = boundary ?? throw new ArgumentNullException(nameof(boundary));
            this.provenance = provenance;
        }

        public void Acquire(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore store, BookingIntentRequest request, BookingPersistenceResult intent)
        {
            boundary.RequireSharedBoundary(context);
            var binding = PersistedBookingBinding.Load(service, context, settings,
                request.OperationId, request.CandidateId, intent.ScheduleId);
            if (intent.Replay || intent.OperationId != request.OperationId ||
                intent.CandidateId != request.CandidateId)
                throw new OperationError("BOOKING_BINDING_INVALID");
            if (new DataverseReservationStore(service, context, settings).Acquire(binding.Reservation).Replay)
                throw new OperationError("RESERVATION_UNEXPECTED_REPLAY");
        }

        public void VerifyExisting(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore store, BookingIntentRequest request, BookingPersistenceResult intent)
        {
            boundary.RequireSharedBoundary(context);
            var binding = PersistedBookingBinding.Load(service, context, settings,
                request.OperationId, request.CandidateId, intent.ScheduleId);
            if (!intent.Replay || intent.OperationId != request.OperationId ||
                intent.CandidateId != request.CandidateId)
                throw new OperationError("BOOKING_BINDING_INVALID");
            new DataverseReservationStore(service, context, settings).Verify(binding.Reservation);
        }

        public void VerifyForMutation(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore store, Guid operationId, Guid candidateId)
        {
            // Never synthesize an initiating actor: without server-owned worker identity,
            // reference-provenance and work-item policies the mutation stays unavailable.
            if (provenance == null) throw new OperationError("BOOKING_PROVIDER_PROVENANCE_UNAVAILABLE");
            boundary.RequireSharedBoundary(context);
            Action<IPluginExecutionContext, Guid, Guid, Guid> worker = provenance.Worker.Authorize;
            var binding = PersistedBookingBinding.Load(service, context, settings,
                operationId, candidateId, null, worker);
            var item = new WorkItemDataverseStore(service, context, provenance.WorkPolicy,
                provenance.WorkSettings).Read(operationId);
            BookingWorkBinding.Require(service, context, binding, item, provenance.References);
            // The configured worker-only path must also reject the persisted actor
            // initiating directly (the generic binding check permits that actor).
            provenance.Worker.RequireWork(context, item);
            new DataverseReservationStore(service, context, settings, worker).Verify(binding.Reservation);
        }
    }

    internal static class BookingWorkBinding
    {
        internal static void Require(IOrganizationService service, IPluginExecutionContext context,
            PersistedBookingBinding binding, WorkItem? item, IBookingWorkReferencePolicy? referencePolicy)
        {
            if (item == null || item.OperationId != binding.Reservation.OperationId ||
                item.CandidateId != binding.Reservation.CandidateId ||
                item.ActorId != binding.Reservation.ActorId || item.ScopeId != binding.Reservation.ScopeId ||
                item.Fingerprint != binding.Reservation.RequestFingerprint ||
                item.ReceiptCorrelationId != binding.Reservation.OperationId ||
                (referencePolicy == null ? item.ReferenceFingerprint != binding.ReferenceFingerprint :
                    !referencePolicy.Verify(service, context, item)) ||
                (item.State == WorkState.Requested && item.IntentVersion != binding.IntentVersion))
                throw new OperationError("BOOKING_WORK_BINDING_CONFLICT");
        }
    }

    internal sealed class DataverseBookingWorkItemComposition : IBookingWorkItemComposition
    {
        private readonly ReservationStoreSettings reservationSettings;
        private readonly WorkItemStoreSettings settings;
        private readonly IWorkItemServerPolicy policy;
        private readonly IBookingReservationBoundaryPolicy boundary;
        private readonly IBookingWorkReferencePolicy? referencePolicy;

        internal DataverseBookingWorkItemComposition(ReservationStoreSettings reservationSettings,
            WorkItemStoreSettings settings, IWorkItemServerPolicy policy,
            IBookingReservationBoundaryPolicy boundary, IBookingWorkReferencePolicy? referencePolicy = null)
        {
            this.reservationSettings = reservationSettings ?? throw new ArgumentNullException(nameof(reservationSettings));
            this.settings = settings ?? throw new ArgumentNullException(nameof(settings));
            this.policy = policy ?? throw new ArgumentNullException(nameof(policy));
            this.boundary = boundary ?? throw new ArgumentNullException(nameof(boundary));
            this.referencePolicy = referencePolicy;
        }

        public void Enqueue(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore store, BookingIntentRequest request, BookingPersistenceResult intent)
        {
            boundary.RequireSharedBoundary(context);
            boundary.RequireProviderDispatchDisabled(context);
            var binding = PersistedBookingBinding.Load(service, context, reservationSettings,
                request.OperationId, request.CandidateId, intent.ScheduleId);
            if (intent.Replay || intent.OperationId != request.OperationId ||
                intent.CandidateId != request.CandidateId)
                throw new OperationError("BOOKING_BINDING_INVALID");
            var queryId = Guid.NewGuid();
            var reference = referencePolicy == null ? binding.ReferenceFingerprint :
                referencePolicy.Create(service, context, request.OperationId, request.CandidateId, queryId,
                    binding.IntentVersion);
            var item = new WorkItem(binding.Reservation.OperationId, binding.Reservation.CandidateId,
                binding.Reservation.ActorId, binding.Reservation.RequestFingerprint, binding.Reservation.ScopeId,
                binding.IntentVersion, binding.Reservation.OperationId, queryId,
                reference, "", WorkState.Requested, 0, Guid.Empty,
                DateTime.SpecifyKind(DateTime.MinValue, DateTimeKind.Utc));
            new WorkItemDataverseStore(service, context, policy, settings).EnqueueRequested(item);
        }

        public void VerifyExisting(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore store, BookingIntentRequest request, BookingPersistenceResult intent)
        {
            boundary.RequireSharedBoundary(context);
            boundary.RequireProviderDispatchDisabled(context);
            var binding = PersistedBookingBinding.Load(service, context, reservationSettings,
                request.OperationId, request.CandidateId, intent.ScheduleId);
            if (!intent.Replay || intent.OperationId != request.OperationId ||
                intent.CandidateId != request.CandidateId)
                throw new OperationError("BOOKING_BINDING_INVALID");
            var item = new WorkItemDataverseStore(service, context, policy, settings).Read(request.OperationId);
            BookingWorkBinding.Require(service, context, binding, item, referencePolicy);
        }
    }

    internal sealed class PersistedBookingBinding
    {
        internal ReservationRequest Reservation { get; private set; } = null!;
        internal string IntentVersion { get; private set; } = "";
        internal string ReferenceFingerprint { get; private set; } = "";
        internal Guid CareerId { get; private set; }

        internal static PersistedBookingBinding Load(IOrganizationService service,
            IPluginExecutionContext context, ReservationStoreSettings settings,
            Guid operationId, Guid candidateId, Guid? scheduleId,
            Action<IPluginExecutionContext, Guid, Guid, Guid>? workerAuthorization = null)
        {
            if (service == null || context == null || settings == null ||
                operationId == Guid.Empty || candidateId == Guid.Empty ||
                !context.IsInTransaction || context.Stage != 30 || context.Mode != 0 ||
                context.Depth < 1 || context.UserId != settings.AuthorizedWriterId ||
                context.UserId == Guid.Empty || context.InitiatingUserId == Guid.Empty)
                throw new OperationError("BOOKING_BINDING_INVALID");
            var query = new QueryExpression("os_sr_intv")
            {
                ColumnSet = new ColumnSet("os_sr_intv_cand", "os_sr_intv_rnd", "os_sr_intv_ta",
                    "os_sr_intv_loc", "os_sr_intv_strt", "os_sr_intv_end", "os_sr_intv_stat",
                    "os_sr_intv_mod", "os_sr_intv_idem", "os_sr_intv_bkhsh", "os_sr_intv_scop",
                    "os_sr_intv_careid", "ownerid", "versionnumber"),
                TopCount = 2
            };
            query.Criteria.AddCondition("os_sr_intv_idem", ConditionOperator.Equal, operationId.ToString("D"));
            var rows = service.RetrieveMultiple(query);
            if (rows.MoreRecords || rows.Entities.Count != 1) throw new OperationError("BOOKING_BINDING_INVALID");
            var row = rows.Entities[0];
            var candidate = Reference(row, "os_sr_intv_cand", "os_sr_cand", true);
            var actor = Reference(row, "ownerid", "systemuser", true);
            var ta = Reference(row, "os_sr_intv_ta", "os_sr_ta", true);
            var room = Reference(row, "os_sr_intv_loc", "os_sr_loc", false);
            var scope = OptionalGuid(row.GetAttributeValue<string>("os_sr_intv_scop"));
            var career = RequiredGuid(row.GetAttributeValue<string>("os_sr_intv_careid"));
            var hash = row.GetAttributeValue<string>("os_sr_intv_bkhsh");
            var start = row.GetAttributeValue<DateTime?>("os_sr_intv_strt");
            var end = row.GetAttributeValue<DateTime?>("os_sr_intv_end");
            var mode = row.GetAttributeValue<OptionSetValue>("os_sr_intv_mod")?.Value;
            var round = row.GetAttributeValue<OptionSetValue>("os_sr_intv_rnd")?.Value;
            var status = row.GetAttributeValue<OptionSetValue>("os_sr_intv_stat")?.Value;
            if (row.Id == Guid.Empty || (scheduleId.HasValue && row.Id != scheduleId.Value) ||
                candidate != candidateId || !scope.HasValue ||
                string.IsNullOrWhiteSpace(row.RowVersion) ||
                row.GetAttributeValue<string>("os_sr_intv_idem") != operationId.ToString("D") ||
                hash == null || hash.Length != 64 || !hash.All(Uri.IsHexDigit) ||
                !start.HasValue || start.Value.Kind != DateTimeKind.Utc ||
                !end.HasValue || end.Value.Kind != DateTimeKind.Utc || end <= start ||
                !round.HasValue || !status.HasValue ||
                settings.OnlineModeValue == settings.OfflineModeValue ||
                (mode != settings.OnlineModeValue && mode != settings.OfflineModeValue))
                throw new OperationError("BOOKING_BINDING_INVALID");
            if (actor != context.InitiatingUserId)
            {
                if (workerAuthorization == null)
                    throw new OperationError("BOOKING_BINDING_INVALID");
                workerAuthorization(context, actor!.Value, operationId, candidateId);
            }
            var receiptQuery = new QueryExpression("os_sr_oprc")
            {
                ColumnSet = new ColumnSet("os_sr_oprc_cand", "os_sr_oprc_cact", "os_sr_oprc_hash"),
                TopCount = 2
            };
            receiptQuery.Criteria.AddCondition("os_sr_oprc_corid", ConditionOperator.Equal, operationId.ToString("D"));
            var receipts = service.RetrieveMultiple(receiptQuery);
            if (receipts.MoreRecords || receipts.Entities.Count != 1 ||
                Reference(receipts.Entities[0], "os_sr_oprc_cand", "os_sr_cand", true) != candidateId ||
                receipts.Entities[0].GetAttributeValue<string>("os_sr_oprc_cact") != "RequestRound1Booking" ||
                receipts.Entities[0].GetAttributeValue<string>("os_sr_oprc_hash") != hash)
                throw new OperationError("BOOKING_BINDING_INVALID");
            var online = mode == settings.OnlineModeValue;
            var reservation = new ReservationRequest
            {
                OperationId = operationId, ScheduleId = row.Id, CandidateId = candidateId,
                ActorId = actor!.Value, ScopeId = scope, OperationKind = ReservationOperationKind.Booking,
                Mode = online ? ReservationMode.Online : ReservationMode.Offline,
                Round = 1, ExpectedScheduleStatusValue = status.Value,
                TeachingAssistantId = ta!.Value, RoomId = room, StartUtc = start.Value,
                EndUtc = end.Value, RequestFingerprint = hash
            };
            var canonical = string.Join("|", "booking-reference-v1", candidateId.ToString("D"),
                actor.Value.ToString("D"), scope?.ToString("D") ?? "", career.ToString("D"),
                ta.Value.ToString("D"), room?.ToString("D") ?? "", online ? "online" : "offline",
                start.Value.Ticks.ToString(CultureInfo.InvariantCulture),
                end.Value.Ticks.ToString(CultureInfo.InvariantCulture));
            using var sha = SHA256.Create();
            var referenceHash = BitConverter.ToString(sha.ComputeHash(Encoding.UTF8.GetBytes(canonical)))
                .Replace("-", "").ToLowerInvariant();
            return new PersistedBookingBinding
            {
                Reservation = reservation, IntentVersion = row.RowVersion, ReferenceFingerprint = referenceHash, CareerId = career
            };
        }

        private static Guid? Reference(Entity row, string name, string logicalName, bool required)
        {
            var value = row.GetAttributeValue<EntityReference>(name);
            if (value == null && !required) return null;
            if (value == null || value.LogicalName != logicalName || value.Id == Guid.Empty)
                throw new OperationError("BOOKING_BINDING_INVALID");
            return value.Id;
        }

        private static Guid RequiredGuid(string value)
        {
            if (!Guid.TryParseExact(value, "D", out var result) || result == Guid.Empty)
                throw new OperationError("BOOKING_BINDING_INVALID");
            return result;
        }

        private static Guid? OptionalGuid(string value) =>
            value == null ? (Guid?)null : RequiredGuid(value);
    }
}
