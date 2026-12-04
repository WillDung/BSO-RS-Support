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

    // Disabled until all mutable dependencies and the proof-bound intent version are fenced.
    // Construct per synchronous SDK transaction; never retain this object across provider I/O.
    internal sealed class Stage2BookingTransaction
    {
        internal Stage2BookingTransaction(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore persistence, WorkItemDataverseStore work,
            ReservationStoreSettings reservationSettings, IStage2BookingPolicy policy)
            : this(service, context, persistence, work, reservationSettings, policy, null)
        {
        }

        internal Stage2BookingTransaction(IOrganizationService service, IPluginExecutionContext context,
            BookingPersistenceStore persistence, WorkItemDataverseStore work,
            ReservationStoreSettings reservationSettings, IStage2BookingPolicy policy,
            EvidenceProofStore? evidence)
        {
            if (service == null) throw new ArgumentNullException(nameof(service));
            if (context == null) throw new ArgumentNullException(nameof(context));
            if (persistence == null) throw new ArgumentNullException(nameof(persistence));
            if (work == null) throw new ArgumentNullException(nameof(work));
            if (reservationSettings == null) throw new ArgumentNullException(nameof(reservationSettings));
            if (policy == null) throw new ArgumentNullException(nameof(policy));
            if (!work.IsBoundTo(service, context) || !persistence.IsBoundTo(service, context) ||
                (evidence != null && !evidence.IsBoundTo(service, context)))
                throw new OperationError("BOOKING_TRANSACTION_BINDING_INVALID");
        }

        internal bool TryClaim(WorkItem item, BookingProviderAttemptClaim claim)
        {
            throw new OperationError("BOOKING_STAGE2_FENCING_UNAVAILABLE");
        }

        internal bool TryCheckpoint(WorkItem item, BookingProviderOutcome outcome)
        {
            throw new OperationError("BOOKING_EVENT_PROOF_UNAVAILABLE");
        }

        internal EvidenceBinding BindEvidence(WorkItem item, BookingProviderOutcome outcome,
            EvidenceDisposition disposition, EvidencePurpose purpose, Guid outcomeId)
        {
            throw new OperationError("BOOKING_STAGE2_FENCING_UNAVAILABLE");
        }

        internal bool TryCheckpoint(WorkItem item, BookingProviderOutcome outcome, Guid proofId)
        {
            throw new OperationError("BOOKING_STAGE2_FENCING_UNAVAILABLE");
        }

        internal bool TryCommit(WorkItem item, Guid outcomeId, BookingProviderOutcome outcome,
            EvidenceDisposition disposition)
        {
            throw new OperationError("BOOKING_OUTCOME_PROOF_UNAVAILABLE");
        }

        internal bool TryCommit(WorkItem item, Guid outcomeId, BookingProviderOutcome outcome,
            EvidenceDisposition disposition, Guid proofId)
        {
            throw new OperationError("BOOKING_STAGE2_FENCING_UNAVAILABLE");
        }

    }
}
