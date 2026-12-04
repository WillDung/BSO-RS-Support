using System;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Query;

namespace os_sr_cact.BookingRuntime
{
    // Both operations must enlist in the supplied SDK transaction. Implementations must
    // throw on conflict; catching a reservation failure would commit an unsafe intent.
    internal interface IBookingReservationComposition
    {
        void Acquire(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore store, BookingIntentRequest request,
            BookingPersistenceResult intent);
        void VerifyExisting(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore store, BookingIntentRequest request,
            BookingPersistenceResult intent);
        void VerifyForMutation(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore store, Guid operationId, Guid candidateId);
    }

    internal interface IBookingDispatchAuthorization
    {
        void RequireCandidateAccess(IOrganizationService callerService,
            IPluginExecutionContext context, Guid candidateId);
        void RequireTrustedProviderOutcome(IPluginExecutionContext context);
    }

    internal interface IBookingWorkItemComposition
    {
        void Enqueue(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore store, BookingIntentRequest request,
            BookingPersistenceResult intent);
        void VerifyExisting(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore store, BookingIntentRequest request,
            BookingPersistenceResult intent);
    }

    internal sealed class BookingCommandDispatcher
    {
        private readonly IOrganizationService service;
        private readonly IOrganizationService callerService;
        private readonly IPluginExecutionContext context;
        private readonly BookingPersistenceStore store;
        private readonly IBookingDispatchAuthorization authorization;
        private readonly IBookingReservationComposition reservation;
        private readonly IBookingWorkItemComposition workItems;
        private readonly Guid writer;

        internal BookingCommandDispatcher(IOrganizationService service,
            IOrganizationService callerService, IPluginExecutionContext context,
            BookingPersistenceStore store, IBookingDispatchAuthorization authorization,
            IBookingReservationComposition reservation, IBookingWorkItemComposition workItems,
            Guid authorizedWriter)
        {
            this.service = service ?? throw new ArgumentNullException(nameof(service));
            this.callerService = callerService ?? throw new ArgumentNullException(nameof(callerService));
            this.context = context ?? throw new ArgumentNullException(nameof(context));
            this.store = store ?? throw new ArgumentNullException(nameof(store));
            this.authorization = authorization ?? throw new ArgumentNullException(nameof(authorization));
            this.reservation = reservation ?? throw new OperationError("BOOKING_RESERVATION_UNAVAILABLE");
            this.workItems = workItems ?? throw new OperationError("BOOKING_WORK_ITEM_UNAVAILABLE");
            writer = authorizedWriter;
        }

        internal BookingPersistenceResult BeginOrRead(BookingIntentRequest request)
        {
            RequireContext(request?.CandidateId ?? Guid.Empty);
            var result = store.BeginOrRead(request!);
            if (result.Replay)
            {
                reservation.VerifyExisting(service, context, store, request!, result);
                workItems.VerifyExisting(service, context, store, request!, result);
            }
            else
            {
                reservation.Acquire(service, context, store, request!, result);
                workItems.Enqueue(service, context, store, request!, result);
            }
            return result;
        }

        internal BookingPersistenceResult VerifyExisting(BookingIntentRequest request)
        {
            RequireContext(request?.CandidateId ?? Guid.Empty);
            if (request == null || request.OperationId == Guid.Empty)
                throw new OperationError("BOOKING_COMMAND_INVALID");
            var query = new QueryExpression("os_sr_intv")
            {
                ColumnSet = new ColumnSet(false),
                TopCount = 2
            };
            query.Criteria.AddCondition("os_sr_intv_idem", ConditionOperator.Equal,
                request.OperationId.ToString("D"));
            var matches = service.RetrieveMultiple(query);
            if (matches.MoreRecords || matches.Entities.Count != 1)
                throw new OperationError("BOOKING_REPLAY_NOT_FOUND");
            var result = BeginOrRead(request);
            if (!result.Replay)
                throw new OperationError("BOOKING_REPLAY_NOT_FOUND");
            return result;
        }

        internal bool TryBeginProviderAttempt(BookingProviderAttemptClaim claim)
        {
            RequireContext(claim?.CandidateId ?? Guid.Empty);
            authorization.RequireTrustedProviderOutcome(context);
            reservation.VerifyForMutation(service, context, store, claim!.OperationId, claim.CandidateId);
            return store.TryBeginProviderAttempt(claim!);
        }

        internal void RecordExternalEvent(BookingProviderOutcome binding)
        {
            RequireContext(binding?.CandidateId ?? Guid.Empty);
            authorization.RequireTrustedProviderOutcome(context);
            reservation.VerifyForMutation(service, context, store, binding!.OperationId, binding.CandidateId);
            store.RecordBoundExternalEvent(binding!);
        }

        internal void RecordNonConfirmed(BookingNonConfirmedOutcome outcome)
        {
            RequireContext(outcome?.CandidateId ?? Guid.Empty);
            authorization.RequireTrustedProviderOutcome(context);
            reservation.VerifyForMutation(service, context, store, outcome!.OperationId, outcome.CandidateId);
            store.RecordNonConfirmedOutcome(outcome!);
        }

        internal BookingPersistenceResult Confirm(Guid correlationId, BookingProviderOutcome outcome)
        {
            RequireContext(outcome?.CandidateId ?? Guid.Empty);
            authorization.RequireTrustedProviderOutcome(context);
            reservation.VerifyForMutation(service, context, store, outcome!.OperationId, outcome.CandidateId);
            return store.TryCommitConfirmedOutcome(correlationId, outcome!);
        }

        private void RequireContext(Guid candidateId)
        {
            if (candidateId == Guid.Empty || writer == Guid.Empty ||
                context.UserId != writer || context.InitiatingUserId == Guid.Empty ||
                context.Stage != 30 || context.Mode != 0 || !context.IsInTransaction)
                throw new OperationError("UNSUPPORTED_EXECUTION_CONTEXT");
            authorization.RequireCandidateAccess(callerService, context, candidateId);
        }
    }
}
