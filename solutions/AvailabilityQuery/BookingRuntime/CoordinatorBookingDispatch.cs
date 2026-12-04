#nullable disable
using System;
using System.Threading;
using BsoRs.BookingRuntime;
using os_sr_avqg.BookingTransport;

namespace os_sr_avqg.BookingRuntime
{
    // Implementations are trusted server-side bridges, not request payloads. Each
    // call uses its own authenticated transaction; none may span provider I/O.
    public interface ICoordinatorRuntimeSource
    {
        // Verify the complete work, intent, receipt, query and reference binding,
        // including the distinct worker and original actor identities.
        CalendarBookingIntent ReadClaimedIntent(WorkItem claimed);
        bool IsCurrent(WorkItem claimed, CalendarBookingIntent intent);

        // Authenticate the current lease and independently verify the event before
        // a write-once checkpoint. A caller-supplied event ID alone is not evidence.
        bool TryCheckpoint(WorkItem claimed, CalendarBookingIntent intent, string eventId);
    }

    // The public bridge is disabled until trusted worker identity, keyed reference
    // provenance, independent evidence and external quiescence are integrated.
    public sealed class CoordinatorBookingDispatch : IBookingDispatch
    {
        private readonly GraphCalendarBookingAdapter provider;
        private readonly AvailabilitySettings settings;
        private readonly ICoordinatorRuntimeSource source;
        private readonly Func<DateTime> clock;

        public CoordinatorBookingDispatch(GraphCalendarBookingAdapter provider,
            AvailabilitySettings settings, ICoordinatorRuntimeSource source, Func<DateTime> clock)
        {
            this.provider = provider ?? throw new ArgumentNullException(nameof(provider));
            this.settings = settings ?? throw new ArgumentNullException(nameof(settings));
            this.source = source ?? throw new ArgumentNullException(nameof(source));
            this.clock = clock ?? throw new ArgumentNullException(nameof(clock));
        }

        public void Dispatch(WorkItem reserved)
        {
            throw new InvalidOperationException("COORDINATOR_BRIDGE_DISABLED");
        }

        // Prepared composition only; not wired to the public worker entry point.
        // Book's result is never evidence or a Candidate transition.
        internal void DispatchPrepared(WorkItem reserved)
        {
            if (!LiveClaim(reserved)) throw new InvalidOperationException("COORDINATOR_CLAIM_INVALID");
            var intent = source.ReadClaimedIntent(reserved);
            if (!Matches(reserved, intent) || !source.IsCurrent(reserved, intent))
                throw new InvalidOperationException("COORDINATOR_BINDING_INVALID");
            var bridge = new ClaimedLifecycle(reserved, intent, source, clock);
            var coordinator = new CalendarBookingCoordinator(provider, bridge, settings, clock, bridge);
            coordinator.Book(new CalendarBookingCommand(intent.OperationId, intent.CandidateId,
                intent.CandidateRowVersion, intent.Mode, intent.SelectedStartUtc, intent.SelectedEndUtc));
            throw new InvalidOperationException("COORDINATOR_OUTCOME_BRIDGE_UNAVAILABLE");
        }

        private bool LiveClaim(WorkItem item)
        {
            var now = clock();
            return now.Kind == DateTimeKind.Utc && item != null &&
                Worker.Valid(item, item.OperationId) && item.State == WorkState.Claimed &&
                item.LeaseId != Guid.Empty && item.Fence > 0 && now < item.LeaseUntilUtc;
        }

        private static bool Matches(WorkItem item, CalendarBookingIntent intent) =>
            intent != null && intent.HasValidAttemptBinding &&
            intent.OperationId == item.OperationId && intent.CandidateId == item.CandidateId &&
            intent.ActorId == item.ActorId && intent.ScopeId == item.ScopeId &&
            intent.IntentRowVersion == item.IntentVersion &&
            intent.RequestReceiptCorrelationId == item.ReceiptCorrelationId &&
            string.Equals(intent.RequestFingerprint, item.Fingerprint, StringComparison.Ordinal);

        private sealed class ClaimedLifecycle : ICalendarBookingLifecycle, IDurableProviderAttemptClaimV2
        {
            private readonly WorkItem item;
            private readonly CalendarBookingIntent intent;
            private readonly ICoordinatorRuntimeSource source;
            private readonly Func<DateTime> clock;
            private int attempted;

            internal ClaimedLifecycle(WorkItem item, CalendarBookingIntent intent,
                ICoordinatorRuntimeSource source, Func<DateTime> clock)
            {
                this.item = item;
                this.intent = intent;
                this.source = source;
                this.clock = clock;
            }

            public CalendarBookingIntent BeginOrRead(CalendarBookingCommand command) => intent;

            public bool IsCurrent(CalendarBookingIntent candidate)
            {
                var now = clock();
                return ReferenceEquals(candidate, intent) && now.Kind == DateTimeKind.Utc &&
                    now < item.LeaseUntilUtc && source.IsCurrent(item, intent);
            }

            public bool TryBeginProviderAttempt(DurableProviderAttemptClaim claim)
            {
                if (claim == null || !claim.IsValid || !SameClaim(claim, intent.CreateProviderAttemptClaim()) ||
                    Interlocked.CompareExchange(ref attempted, 1, 0) != 0)
                    return false;
                if (!IsCurrent(intent)) return false;
                Volatile.Write(ref attempted, 2);
                return true;
            }

            public void RecordExternalEvent(CalendarBookingIntent candidate, string eventId)
            {
                if (Volatile.Read(ref attempted) != 2 || !IsCurrent(candidate) ||
                    string.IsNullOrWhiteSpace(eventId) || !source.TryCheckpoint(item, intent, eventId))
                    throw new InvalidOperationException("COORDINATOR_CHECKPOINT_UNAVAILABLE");
            }

            public void RecordNonConfirmedOutcome(CalendarBookingIntent candidate, string state,
                string code, string eventId) =>
                throw new InvalidOperationException("COORDINATOR_OUTCOME_BRIDGE_UNAVAILABLE");

            public bool TryCommitConfirmedOutcome(CalendarBookingIntent candidate,
                CalendarBookingConfirmation confirmation) =>
                throw new InvalidOperationException("COORDINATOR_OUTCOME_BRIDGE_UNAVAILABLE");

            private static bool SameClaim(DurableProviderAttemptClaim a, DurableProviderAttemptClaim b) =>
                a.OperationId == b.OperationId && a.CandidateId == b.CandidateId &&
                a.ActorId == b.ActorId && a.ScopeId == b.ScopeId &&
                a.CandidateRowVersion == b.CandidateRowVersion &&
                a.IntentRowVersion == b.IntentRowVersion &&
                a.RequestFingerprint == b.RequestFingerprint &&
                a.RequestReceiptCorrelationId == b.RequestReceiptCorrelationId &&
                a.CareerId == b.CareerId && a.TaReferenceId == b.TaReferenceId &&
                a.RoomReferenceId == b.RoomReferenceId && a.Mode == b.Mode &&
                a.SelectedStartUtc == b.SelectedStartUtc && a.SelectedEndUtc == b.SelectedEndUtc;
        }
    }
}
