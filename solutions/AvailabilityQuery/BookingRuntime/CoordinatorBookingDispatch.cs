#nullable disable
using System;
using System.Collections.Generic;
using System.Web.Script.Serialization;
using BsoRs.BookingRuntime;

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

    // Both interfaces are host-owned. A lease, process lock, or empty event lookup
    // is not a quiescence proof. No provider I/O may occur inside an SDK transaction.
    public interface ICoordinatorVerificationSource : ICoordinatorRuntimeSource
    {
        string ReadCheckpointEventId(WorkItem item);
        bool IsProviderReadAllowed();
    }

    public interface IDispatchQuiescence
    {
        bool IsQuiescent(WorkItem item);
    }

    public sealed class CoordinatorOutcomeVerifier : IServerOutcomeVerifier
    {
        private readonly IGraphCalendarTransport transport;
        private readonly GraphCalendarBookingConfiguration configuration;
        private readonly ICoordinatorVerificationSource source;
        private readonly ReferenceProvenance provenance;
        private readonly IDispatchQuiescence quiescence;

        public CoordinatorOutcomeVerifier(IGraphCalendarTransport transport,
            GraphCalendarBookingConfiguration configuration, ICoordinatorVerificationSource source,
            ReferenceProvenance provenance, IDispatchQuiescence quiescence)
        {
            this.configuration = configuration ?? throw new ArgumentNullException(nameof(configuration));
            this.transport = transport ?? throw new ArgumentNullException(nameof(transport));
            this.source = source ?? throw new ArgumentNullException(nameof(source));
            this.provenance = provenance ?? throw new ArgumentNullException(nameof(provenance));
            this.quiescence = quiescence ?? throw new ArgumentNullException(nameof(quiescence));
        }

        public bool IsDispatchQuiescent(WorkItem item) =>
            item != null && quiescence.IsQuiescent(item);

        public OutcomeEvidence ReadVerified(WorkItem item)
        {
            if (item == null || !Worker.Valid(item, item.OperationId) || item.Fence <= 0 ||
                item.LeaseId == Guid.Empty ||
                (item.State != WorkState.ExternalCreated && item.State != WorkState.Indeterminate) ||
                !quiescence.IsQuiescent(item) || !source.IsProviderReadAllowed())
                return null;
            var intent = source.ReadClaimedIntent(item);
            var context = provenance.ResolveBound(
                new ReferenceLookup(item.OperationId, item.CandidateId, item.QueryCorrelationId),
                item.ReferenceFingerprint, item.IntentVersion);
            if (!CoordinatorBookingDispatch.Matches(item, intent) ||
                !MatchesReference(item, intent, context, configuration) || !source.IsCurrent(item, intent))
                return null;
            var eventId = source.ReadCheckpointEventId(item);
            if (string.IsNullOrWhiteSpace(eventId)) return null;
            var provider = new GraphCalendarBookingAdapter(new StrictEventReadTransport(transport), configuration);
            GraphCalendarEvent calendarEvent;
            try { calendarEvent = provider.GetEvent(eventId); }
            catch (Exception) { return null; }
            if (!string.Equals(calendarEvent.Id, eventId, StringComparison.Ordinal) ||
                !CalendarBookingCoordinator.VerifyEvent(calendarEvent, intent) ||
                !provider.HasRequiredTa(calendarEvent, intent.Query.TaEmail) ||
                !provider.HasCandidateAttendee(calendarEvent, intent.CandidateEmail) ||
                !provider.HasExpectedAttendees(calendarEvent, intent, true) ||
                (intent.Mode == InterviewMode.Online
                    ? provider.VerifiedTeamsJoinUrl(calendarEvent) == null
                    : !provider.HasAcceptedRoom(calendarEvent, intent.Query.RoomEmail)) ||
                !quiescence.IsQuiescent(item) || !source.IsCurrent(item, intent) ||
                !MatchesReference(item, intent, provenance.ResolveBound(
                    new ReferenceLookup(item.OperationId, item.CandidateId, item.QueryCorrelationId),
                    item.ReferenceFingerprint, item.IntentVersion), configuration))
                return null;
            return new OutcomeEvidence(item.OperationId, item.CandidateId, item.ActorId,
                item.Fingerprint, item.ScopeId, item.IntentVersion, item.ReceiptCorrelationId,
                item.QueryCorrelationId, item.ReferenceFingerprint, item.LeaseId, item.Fence,
                EvidenceDisposition.Confirmed, eventId);
        }

        internal static bool MatchesReference(WorkItem item, CalendarBookingIntent intent,
            ReferenceContext c, GraphCalendarBookingConfiguration configuration) =>
            c != null && c.OperationId == item.OperationId && c.CandidateId == item.CandidateId &&
            c.QueryId == item.QueryCorrelationId && c.ActorId == item.ActorId &&
            c.ScopeId == item.ScopeId && c.CandidateVersion == intent.CandidateRowVersion &&
            !string.IsNullOrWhiteSpace(c.IntentVersion) && intent.CandidateWaitingForScheduling &&
            intent.Query.Mode == intent.Mode && intent.Query.TaActive &&
            (intent.Mode != InterviewMode.Onsite || intent.Query.LocationActive == true) &&
            string.Equals(c.Mode, intent.Mode.ToString(), StringComparison.OrdinalIgnoreCase) &&
            c.StartUtc == intent.SelectedStartUtc && c.EndUtc == intent.SelectedEndUtc &&
            SameMailbox(c.OrganizerMailbox, configuration.OrganizerMailbox) &&
            SameMailbox(c.CandidateMailbox, intent.CandidateEmail) &&
            c.TaId == intent.TaReferenceId && SameMailbox(c.TaMailbox, intent.Query.TaEmail) &&
            c.RoomId == intent.RoomReferenceId &&
            (intent.Mode == InterviewMode.Online ||
                SameMailbox(c.RoomMailbox, intent.Query.RoomEmail)) &&
            c.CareerId == intent.LinkedCareerId &&
            string.Equals(c.CvUrl, intent.CvUrl, StringComparison.Ordinal);

        private static bool SameMailbox(string first, string second) =>
            !string.IsNullOrWhiteSpace(first) && !string.IsNullOrWhiteSpace(second) &&
            string.Equals(first.Trim(), second.Trim(), StringComparison.OrdinalIgnoreCase);

        private sealed class StrictEventReadTransport : IGraphCalendarTransport
        {
            private readonly IGraphCalendarTransport inner;
            internal StrictEventReadTransport(IGraphCalendarTransport inner) { this.inner = inner; }
            public GraphCalendarResponse Send(GraphCalendarRequest request)
            {
                var response = inner.Send(request);
                if (response == null || response.StatusCode != 200) return response;
                try
                {
                    var fields = new JavaScriptSerializer().DeserializeObject(response.Body)
                        as IDictionary<string, object>;
                    if (fields == null || !fields.TryGetValue("isCancelled", out var cancelled) ||
                        !(cancelled is bool) || (bool)cancelled)
                        throw new InvalidOperationException();
                }
                catch (Exception)
                {
                    throw new GraphCalendarProviderFailure("EVENT_CANCELLATION_UNVERIFIED", true);
                }
                return response;
            }
        }
    }

    // The public bridge is disabled until trusted worker identity, keyed reference
    // provenance, independent evidence and external quiescence are integrated.
    public sealed class CoordinatorBookingDispatch : IBookingDispatch
    {
        public CoordinatorBookingDispatch(GraphCalendarBookingAdapter provider,
            AvailabilitySettings settings, ICoordinatorRuntimeSource source, Func<DateTime> clock)
        {
            if (provider == null) throw new ArgumentNullException(nameof(provider));
            if (settings == null) throw new ArgumentNullException(nameof(settings));
            if (source == null) throw new ArgumentNullException(nameof(source));
            if (clock == null) throw new ArgumentNullException(nameof(clock));
        }

        public void Dispatch(WorkItem reserved)
        {
            throw new InvalidOperationException("COORDINATOR_BRIDGE_DISABLED");
        }

        // The prepared path is disabled as well: a lease is not a provider-attempt claim.
        internal void DispatchPrepared(WorkItem reserved)
        {
            throw new InvalidOperationException("COORDINATOR_BRIDGE_DISABLED");
        }

        internal static bool Matches(WorkItem item, CalendarBookingIntent intent) =>
            intent != null && intent.HasValidAttemptBinding &&
            intent.OperationId == item.OperationId && intent.CandidateId == item.CandidateId &&
            intent.ActorId == item.ActorId && intent.ScopeId == item.ScopeId &&
            intent.IntentRowVersion == item.IntentVersion &&
            intent.RequestReceiptCorrelationId == item.ReceiptCorrelationId &&
            string.Equals(intent.RequestFingerprint, item.Fingerprint, StringComparison.Ordinal);

    }
}
