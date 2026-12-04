using System;
using BsoRs.BookingRuntime;
using Microsoft.Xrm.Sdk;

namespace os_sr_cact.BookingRuntime
{
    // Supplied only by a trusted server host. No production implementation is registered.
    internal interface IStage2BookingPolicy
    {
        void RequireWorkerActor(IPluginExecutionContext context, Guid actorId, Guid operationId, Guid candidateId);
        void RequireCurrentProvenance(IPluginExecutionContext context, WorkItem item);
    }

    // Construct per synchronous SDK transaction; never retain this object across provider I/O.
    internal sealed class Stage2BookingTransaction
    {
        private readonly IOrganizationService service;
        private readonly IPluginExecutionContext context;
        private readonly BookingPersistenceStore persistence;
        private readonly WorkItemDataverseStore work;
        private readonly ReservationStoreSettings reservationSettings;
        private readonly IStage2BookingPolicy policy;

        internal Stage2BookingTransaction(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore persistence, WorkItemDataverseStore work,
            ReservationStoreSettings reservationSettings, IStage2BookingPolicy policy)
        {
            this.service = service ?? throw new ArgumentNullException(nameof(service));
            this.context = context ?? throw new ArgumentNullException(nameof(context));
            this.persistence = persistence ?? throw new ArgumentNullException(nameof(persistence));
            this.work = work ?? throw new ArgumentNullException(nameof(work));
            this.reservationSettings = reservationSettings ?? throw new ArgumentNullException(nameof(reservationSettings));
            this.policy = policy ?? throw new ArgumentNullException(nameof(policy));
            if (!work.IsBoundTo(service, context) || !persistence.IsBoundTo(service, context))
                throw new OperationError("BOOKING_TRANSACTION_BINDING_INVALID");
        }

        internal bool TryClaim(WorkItem item, BookingProviderAttemptClaim claim)
        {
            if (item == null || claim == null || claim.OperationId != item.OperationId ||
                claim.CandidateId != item.CandidateId || claim.ActorId != item.ActorId ||
                claim.ScopeId != item.ScopeId || claim.IntentRowVersion != item.IntentVersion ||
                claim.RequestFingerprint != item.Fingerprint ||
                claim.RequestReceiptCorrelationId != item.ReceiptCorrelationId)
                return false;
            return work.ExecuteFenced(item, new[] { WorkState.Claimed }, WorkState.Claimed,
                WorkItemMutation.ProviderClaim, current =>
                {
                    Verify(current);
                    if (!persistence.TryBeginProviderAttempt(claim))
                        throw new OperationError("PROVIDER_ATTEMPT_NOT_CLAIMED");
                }, false);
        }

        internal bool TryCheckpoint(WorkItem item, BookingProviderOutcome outcome)
        {
            // An authenticated, expiring, transactionally consumed proof handle
            // and its issuer are not implemented. A DTO or policy callback is not
            // independent provider readback evidence.
            throw new OperationError("BOOKING_EVENT_PROOF_UNAVAILABLE");
        }

        internal bool TryCommit(WorkItem item, Guid outcomeId, BookingProviderOutcome outcome,
            EvidenceDisposition disposition)
        {
            throw new OperationError("BOOKING_OUTCOME_PROOF_UNAVAILABLE");
        }

        private void Verify(WorkItem item)
        {
            if (!context.IsInTransaction || context.Stage != 30 || context.Mode != 0 ||
                context.InitiatingUserId == Guid.Empty || context.InitiatingUserId == item.ActorId)
                throw new OperationError("BOOKING_WORKER_IDENTITY_INVALID");
            policy.RequireWorkerActor(context, item.ActorId, item.OperationId, item.CandidateId);
            policy.RequireCurrentProvenance(context, item);
            var binding = PersistedBookingBinding.Load(service, context, reservationSettings,
                item.OperationId, item.CandidateId, null, policy.RequireWorkerActor);
            if (binding.Reservation.ActorId != item.ActorId || binding.Reservation.ScopeId != item.ScopeId ||
                binding.Reservation.RequestFingerprint != item.Fingerprint ||
                item.ReceiptCorrelationId != item.OperationId)
                throw new OperationError("BOOKING_WORK_BINDING_CONFLICT");
            new DataverseReservationStore(service, context, reservationSettings, policy.RequireWorkerActor)
                .Verify(binding.Reservation);
        }

    }
}
