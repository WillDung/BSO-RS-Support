#if STAGE_B
using System;
using BsoRs.BookingRuntime;
using Microsoft.Xrm.Sdk;
using Microsoft.Crm.Sdk.Messages;

namespace os_sr_cact.BookingRuntime
{
    // No provider command is admitted by the staged host.
    internal sealed class BookingCommandHost
    {
        private readonly BookingAssignments assignments;
        private readonly ReservationStoreSettings reservations;
        private readonly WorkItemStoreSettings work;
        private readonly SharedSchedulingBoundary boundary;
        private readonly BookingPersistenceSettings persistence;
        private readonly IBookingContextResolver directory;
        private readonly DataverseBookingWorkReferencePolicy references;

        internal BookingCommandHost(BookingAssignments assignments, ReservationStoreSettings reservations,
            WorkItemStoreSettings work, SharedSchedulingBoundary boundary, BookingPersistenceSettings persistence,
            IBookingContextResolver directory, IBookingReferenceResolverFactory factory, IReferenceKeySource keys)
        {
            this.assignments = assignments;
            this.reservations = reservations;
            this.work = work;
            this.boundary = boundary;
            this.persistence = persistence;
            this.directory = directory;
            references = new DataverseBookingWorkReferencePolicy(factory, keys);
        }

        // A per-invocation manual host keeps the existing authenticated actor.
        // It shares the same schema, locks and deployment prerequisites as Begin.
        internal IPlugin ManualHandler(IPluginExecutionContext context)
        {
            boundary.RequireReady(context);
            var manual = new DataverseManualReservationBoundary(reservations.ForManualCaller(context.UserId), boundary);
#if !CANDIDATE_V1_COMPAT
            if (context.MessageName == "os_sr_obsact2")
                return new ObservedRound1V2(manual, () => DateTime.UtcNow);
#endif
            if (context.MessageName != "os_sr_cact") throw new OperationError("UNSUPPORTED_EXECUTION_CONTEXT");
            return new ApplyCandidateAction(manual);
        }

        internal void Execute(IServiceProvider provider)
        {
            var ctx = (IPluginExecutionContext)provider.GetService(typeof(IPluginExecutionContext));
            var factory = (IOrganizationServiceFactory)provider.GetService(typeof(IOrganizationServiceFactory));
            var trace = (ITracingService)provider.GetService(typeof(ITracingService));
            var binding = assignments.Require(ctx);
            var parent = ctx.ParentContext;
            var input = ctx.InputParameters;
            if (ctx.Depth != 2 || parent == null || parent.Depth != 1 || parent.MessageName != "os_sr_bkapi" ||
                parent.Stage != 30 || parent.Mode != 0 || !parent.IsInTransaction ||
                parent.OrganizationId != binding.Organization || parent.UserId != binding.Writer ||
                parent.InitiatingUserId != binding.Actor ||
                !Equals(parent.SharedVariables[BookingAssignments.ParentScope], binding.Scope) ||
                !Equals(parent.InputParameters["Method"], "submit") ||
                !Equals(parent.InputParameters["CandidateId"], binding.Candidate) ||
                !Equals(parent.InputParameters["OperationId"], input["OperationId"]) ||
                !Equals(parent.InputParameters["ExpectedCandidateRowVersion"], input["CandidateRowVersion"]) ||
                !Equals(parent.InputParameters["SelectedStartUtc"], input["StartUtc"]) ||
                !Equals(parent.InputParameters["SelectedEndUtc"], input["EndUtc"]) ||
                !(Equals(input["Command"], "Begin") || Equals(input["Command"], "Verify")) ||
                !Equals(input["ExpectedStatus"], ActionRequest.Waiting) ||
                !(Equals(input["Mode"], "Offline") && Equals(parent.InputParameters["Mode"], "Onsite") ||
                  binding.OnlineLocationVerified && Equals(input["Mode"], "Online") &&
                  Equals(parent.InputParameters["Mode"], "Online")) ||
                persistence.AllowLegacyUnfencedOutcomes || persistence.AuthorizedIntegrationWriterId != binding.Writer ||
                reservations.AuthorizedWriterId != binding.Writer || work.AuthorizedWriterId != binding.Writer ||
                persistence.OnlineModeValue != reservations.OnlineModeValue ||
                persistence.OfflineModeValue != reservations.OfflineModeValue)
                throw new OperationError("BOOKING_COMMAND_INVALID");

            boundary.RequireProviderDispatchDisabled(ctx);
            var writer = factory.CreateOrganizationService(binding.Writer);
            var caller = factory.CreateOrganizationService(binding.Actor);
            var policy = new InvocationPolicy(binding, boundary, directory);
            var core = new DataverseStore(writer, ctx, trace, "RequestRound1Booking", _ => { },
                new UnavailableRound1AvailabilityProvider());
            var store = new BookingPersistenceStore(writer, ctx, core, persistence, policy);
            var worker = new BookingWorkerBinding(binding.Organization, binding.Writer, binding.Worker,
                binding.Actor, binding.Scope);
            var provenance = new BookingMutationProvenance(worker, references, policy, work);
            var commands = new BookingCommandDispatcher(writer, caller, ctx, store, policy,
                new DataverseBookingReservationComposition(reservations, boundary, provenance),
                new DataverseBookingWorkItemComposition(reservations, work, policy, boundary, references), binding.Writer);
            new BookingSdkDispatcher(commands).Execute(ctx);

            // Reject drift before returning from the same synchronous transaction.
            var operation = (Guid)input["OperationId"];
            var persisted = PersistedBookingBinding.Load(writer, ctx, reservations, operation, binding.Candidate, null);
            var item = new WorkItemDataverseStore(writer, ctx, policy, work).Read(operation);
            BookingWorkBinding.Require(writer, ctx, persisted, item, references);
            var snapshot = references.Resolve(writer, ctx, item);
            var claim = persisted.Reservation;
            if (snapshot == null || snapshot.ScopeId != binding.Scope || snapshot.ActorId != binding.Actor ||
                snapshot.CareerId != persisted.CareerId || snapshot.TaId != claim.TeachingAssistantId || snapshot.RoomId != claim.RoomId ||
                snapshot.StartUtc != claim.StartUtc || snapshot.EndUtc != claim.EndUtc ||
                snapshot.CandidateVersion != (string)input["CandidateRowVersion"] ||
                snapshot.Mode != (claim.Mode == ReservationMode.Online ? "online" : "onsite"))
                throw new OperationError("BOOKING_REFERENCE_BINDING_UNAVAILABLE");
            policy.VerifyDirectory(writer, snapshot, claim);
            assignments.Recheck(ctx, binding);
        }

        private sealed class InvocationPolicy : IBookingDispatchAuthorization, IWorkItemServerPolicy,
            IBookingContextResolver
        {
            private readonly BookingAssignment binding;
            private readonly SharedSchedulingBoundary boundary;
            private readonly IBookingContextResolver directory;
            internal InvocationPolicy(BookingAssignment binding, SharedSchedulingBoundary boundary,
                IBookingContextResolver directory) =>
                (this.binding, this.boundary, this.directory) = (binding, boundary, directory);

            public void RequireReady(IPluginExecutionContext context) =>
                boundary.RequireProviderDispatchDisabled(context);

            public BookingContext Resolve(IOrganizationService service, Guid candidate, BookingMode mode)
            {
                var result = directory.Resolve(service, candidate, mode);
                if (candidate != binding.Candidate || result == null || result.ScopeId != binding.Scope ||
                    (mode == BookingMode.Online && !binding.OnlineLocationVerified))
                    throw new OperationError("BOOKING_REFERENCE_BINDING_UNAVAILABLE");
                return result;
            }

            internal void VerifyDirectory(IOrganizationService writer, ReferenceContext snapshot,
                ReservationRequest claim)
            {
                var current = Resolve(writer, binding.Candidate, claim.Mode == ReservationMode.Online
                    ? BookingMode.Online : BookingMode.Offline);
                if (!current.CareerActive || !current.TaActive || current.CareerId != snapshot.CareerId ||
                    current.CandidateId != snapshot.CandidateId || current.TaId != snapshot.TaId ||
                    current.RoomId != snapshot.RoomId || current.CvUrl != snapshot.CvUrl ||
                    !string.Equals(current.CandidateEmail, snapshot.CandidateMailbox, StringComparison.OrdinalIgnoreCase) ||
                    !string.Equals(current.TaEmail, snapshot.TaMailbox, StringComparison.OrdinalIgnoreCase) ||
                    (current.RoomId.HasValue && (!current.RoomActive ||
                        !string.Equals(current.RoomEmail, snapshot.RoomMailbox, StringComparison.OrdinalIgnoreCase))))
                    throw new OperationError("BOOKING_REFERENCE_BINDING_UNAVAILABLE");
            }

            public void RequireCandidateAccess(IOrganizationService caller, IPluginExecutionContext context,
                Guid candidate)
            {
                RequireReady(context);
                if (candidate != binding.Candidate || context.InitiatingUserId != binding.Actor)
                    throw new OperationError("BOOKING_AUTHORIZATION_REQUIRED");
                var row = caller.Retrieve("os_sr_cand", candidate, new Microsoft.Xrm.Sdk.Query.ColumnSet("versionnumber"));
                var access = (RetrievePrincipalAccessResponse)caller.Execute(new RetrievePrincipalAccessRequest
                {
                    Principal = new EntityReference("systemuser", binding.Actor),
                    Target = new EntityReference("os_sr_cand", candidate)
                });
                if (row.Id != candidate || string.IsNullOrWhiteSpace(row.RowVersion) ||
                    (access.AccessRights & AccessRights.WriteAccess) == 0)
                    throw new OperationError("BOOKING_AUTHORIZATION_REQUIRED");
            }

            public void RequireAuthorized(IPluginExecutionContext context, WorkItemMutation mutation, WorkItem item)
            {
                RequireReady(context);
                if ((mutation != WorkItemMutation.Enqueue && mutation != WorkItemMutation.Read) ||
                    item.ActorId != binding.Actor || item.ScopeId != binding.Scope ||
                    item.CandidateId != binding.Candidate || !Equals(context.InputParameters["OperationId"], item.OperationId))
                    throw new OperationError("BOOKING_WORK_BINDING_CONFLICT");
            }

            public void RequireAtomicIntentAndReceipt(IPluginExecutionContext context, WorkItem item)
            {
                RequireAuthorized(context, WorkItemMutation.Enqueue, item);
                if (item.ReceiptCorrelationId != item.OperationId || item.State != WorkState.Requested)
                    throw new OperationError("BOOKING_WORK_BINDING_CONFLICT");
            }

            public void RequireDispatchQuiescence(IPluginExecutionContext context, WorkItem item) =>
                throw new OperationError("BOOKING_PROVIDER_DISABLED");
            public void RequireTrustedProviderOutcome(IPluginExecutionContext context) =>
                throw new OperationError("BOOKING_PROVIDER_DISABLED");
        }
    }
}
#endif
