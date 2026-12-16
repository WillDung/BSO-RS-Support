#if FLOW_BOOKING_SOURCE
using System;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Messages;
using Microsoft.Xrm.Sdk.Query;
using os_sr_cact.BookingRuntime;

namespace os_sr_cact
{
    // Supplied by the approved server-side caller and provider binding only.
    // Never deserialize evidence from the request or trust a caller's event ID.
    internal interface IFlowBookingAuthority : IBookingContextResolver, IManualReservationServerPolicy
    {
        FlowEvidence Verify(IOrganizationService caller, Guid actor, BookingIntentRequest selection,
            BookingContext references, string? eventHint);
    }

    internal sealed class FlowEvidence
    {
        internal Guid OrganizerActor { get; set; }
        internal string Organizer { get; set; } = "";
        internal bool LinkedVietnamCareer { get; set; }
        internal bool OnlineLocationVerified { get; set; }
        internal DateTime CheckedUtc { get; set; }
        internal bool TaFree { get; set; }
        internal bool RoomFree { get; set; }
        internal CalendarMatch? Match { get; set; }
        internal BookingReferenceVersions? Versions { get; set; }
    }

    // Constructed only from independent, complete calendar readback.
    internal sealed class CalendarMatch
    {
        internal string Id = "", Organizer = "", Candidate = "", Ta = "";
        internal string? Resource { get; set; }
        internal Guid Transaction { get; set; }
        internal DateTime StartUtc { get; set; }
        internal DateTime EndUtc { get; set; }
        internal int Matches { get; set; }
        internal int AttendeeCount { get; set; }
        internal bool Cancelled { get; set; }
        internal bool Teams { get; set; }
        internal bool RoomAccepted { get; set; }

        internal bool Binds(BookingIntentRequest input, BookingContext refs, string organizer)
        {
            bool Same(string? a, string? b) => !string.IsNullOrWhiteSpace(a) &&
                string.Equals(a, b, StringComparison.OrdinalIgnoreCase);
            return Matches == 1 && !Cancelled && Transaction == input.OperationId &&
                StartUtc.Kind == DateTimeKind.Utc && EndUtc.Kind == DateTimeKind.Utc &&
                StartUtc == input.StartUtc && EndUtc == input.EndUtc && Same(Organizer, organizer) &&
                Same(Candidate, refs.CandidateEmail) && Same(Ta, refs.TaEmail) &&
                (input.Mode == BookingMode.Online ? Teams && Resource == null && AttendeeCount == 2 :
                    !Teams && Same(Resource, refs.RoomEmail) && AttendeeCount == 3);
        }
    }

    public sealed class FlowBookingPlugin : IPlugin
    {
        public void Execute(IServiceProvider provider)
        {
            if (provider == null) throw new InvalidPluginExecutionException("FLOW_BOOKING_DISABLED");
            try
            {
                var ctx = (IPluginExecutionContext)provider.GetService(typeof(IPluginExecutionContext));
                var factory = (IOrganizationServiceFactory)provider.GetService(typeof(IOrganizationServiceFactory));
                var actor = ctx.InitiatingUserId;
                if (ctx.MessageName != "os_sr_flowbook" || actor == Guid.Empty || actor != ctx.UserId ||
                    ctx.Stage != 30 || ctx.Depth != 1 || ctx.Mode != 0 || !ctx.IsInTransaction)
                    throw new OperationError("UNSUPPORTED_EXECUTION_CONTEXT");
                var caller = factory.CreateOrganizationService(actor);
                var input = ctx.InputParameters;
                var candidate = (Guid)input["CandidateId"];
                var control = factory.CreateOrganizationService(null);
                var version = NormalBusinessAuthorization.Require(control, ctx.OrganizationId, actor,
                    ctx.MessageName, candidate, out _);
                var room = input.TryGetValue("Room", out var r) ? (string?)r : null;
                var selection = new BookingIntentRequest {
                    OperationId = (Guid)input["OperationId"], CandidateId = candidate,
                    ExpectedCandidateStatus = ActionRequest.Waiting, ExpectedCandidateRowVersion = version!,
                    Mode = (string)input["Mode"] switch {
                        "online" => BookingMode.Online, "onsite" => BookingMode.Offline,
                        _ => throw new OperationError("BOOKING_MODE_INVALID") },
                    StartUtc = (DateTime)input["StartUtc"], EndUtc = (DateTime)input["EndUtc"]
                };
                // As in ApplyCandidateAction, the authorized Core transaction owns persistence.
                // Caller-visible references and Graph proof remain bound to the initiating BSO.
                var core = new DataverseStore(control, ctx, (ITracingService)provider.GetService(typeof(ITracingService)),
                    ctx.MessageName, _ => { }, new UnavailableRound1AvailabilityProvider());
                var roomId = string.IsNullOrEmpty(room) ? (Guid?)null : Guid.ParseExact(room, "D");
                var ta = (Guid)input["TaId"];
                var command = (string)input["Command"];
                var runtime = FlowRuntime.Bind(control, caller,
                    ctx, selection, ta, roomId, command);
                runtime.Execute(control, ctx, core, selection, command, ta, roomId,
                    input.TryGetValue("EventId", out var hint) ? (string?)hint : null, ctx.OutputParameters);
            }
            catch (Exception) { throw new InvalidPluginExecutionException("FLOW_BOOKING_REJECTED"); }
        }
    }

    internal sealed class FlowBooking
    {
        private readonly IFlowBookingAuthority authority;
        private readonly BookingPersistenceSettings settings;
        private readonly ReservationStoreSettings reservations;
        internal FlowBooking(IFlowBookingAuthority authority, BookingPersistenceSettings settings,
            ReservationStoreSettings reservations) =>
            (this.authority, this.settings, this.reservations) = (authority, settings, reservations);

        internal void Execute(IOrganizationService persistence, IPluginExecutionContext ctx, IOperationStore core,
            BookingIntentRequest input, string command, Guid ta, Guid? room, string? eventHint, ParameterCollection output)
        {
            var actor = ctx.InitiatingUserId;
            if (actor == Guid.Empty || actor != ctx.UserId || !ctx.IsInTransaction ||
                settings.AllowLegacyUnfencedOutcomes || settings.AuthorizedIntegrationWriterId != actor ||
                reservations.AuthorizedWriterId != actor || settings.OnlineModeValue != reservations.OnlineModeValue ||
                settings.OfflineModeValue != reservations.OfflineModeValue ||
                input.OperationId == Guid.Empty || input.CandidateId == Guid.Empty ||
                input.StartUtc.Kind != DateTimeKind.Utc || input.EndUtc.Kind != DateTimeKind.Utc ||
                input.StartUtc.Ticks % TimeSpan.TicksPerMinute != 0 || input.EndUtc.Ticks % TimeSpan.TicksPerMinute != 0 ||
                input.StartUtc >= input.EndUtc || input.StartUtc.Date != input.EndUtc.Date ||
                input.StartUtc.Hour < 2 || input.EndUtc > input.StartUtc.Date.AddHours(10) ||
                (command != "Claim" && command != "Observe" && command != "Complete" && command != "Uncertain"))
                throw new OperationError("FLOW_BOOKING_INVALID");
            authority.RequireReady(ctx);
            var store = new BookingPersistenceStore(persistence, ctx, core, settings, authority);
            var locks = new DataverseReservationStore(persistence, ctx, reservations);
            var row = store.FlowIntent(input.OperationId);
            var refs = authority.Resolve(persistence, input.CandidateId, input.Mode);
            if (refs == null || refs.CandidateId != input.CandidateId || refs.TaId != ta || refs.RoomId != room ||
                (input.Mode == BookingMode.Offline) != room.HasValue || !refs.TaActive || !refs.CareerActive ||
                (room.HasValue && !refs.RoomActive) || !Uri.TryCreate(refs.CvUrl, UriKind.Absolute, out var cv) ||
                cv.Scheme != Uri.UriSchemeHttps || !string.IsNullOrEmpty(cv.UserInfo))
                throw new OperationError("BOOKING_REFERENCE_CHANGED");
            var evidence = authority.Verify(persistence, actor, input, refs, eventHint);
            if (evidence == null || evidence.OrganizerActor != actor || !evidence.LinkedVietnamCareer ||
                string.IsNullOrWhiteSpace(evidence.Organizer) || (input.Mode == BookingMode.Online && !evidence.OnlineLocationVerified))
                throw new OperationError("BOOKING_AUTHORIZATION_REQUIRED");
            var now = DateTime.UtcNow;
            if (evidence.CheckedUtc.Kind != DateTimeKind.Utc || evidence.CheckedUtc > now ||
                evidence.CheckedUtc < now.AddMinutes(-5))
                throw new OperationError("BOOKING_EVIDENCE_EXPIRED");
            output["OperationId"] = input.OperationId;
            output["State"] = "ReconciliationRequired";
            var fresh = row == null;
            if (fresh)
            {
                if (command != "Claim" || input.StartUtc <= now ||
                    !evidence.TaFree || (room.HasValue && !evidence.RoomFree) || evidence.Match != null)
                    throw new OperationError("BOOKING_NOT_AVAILABLE");
                var created = store.BeginOrRead(input);
                if (created.Replay) return;
                row = store.FlowIntent(input.OperationId) ?? throw new OperationError("BOOKING_INTENT_NOT_FOUND");
                Patch(persistence, row, "os_sr_intv_orgeml", evidence.Organizer);
                row = store.FlowIntent(input.OperationId)!;
            }
            else
            {
                input.ExpectedCandidateRowVersion = row!.GetAttributeValue<string>("os_sr_intv_cvrv");
                if (!store.BeginOrRead(input).Replay) throw new OperationError("BOOKING_INTENT_NOT_FOUND");
            }
            if (row.GetAttributeValue<string>("os_sr_intv_orgeml") != evidence.Organizer ||
                row.GetAttributeValue<EntityReference>("os_sr_intv_ta")?.Id != ta ||
                row.GetAttributeValue<EntityReference>("os_sr_intv_loc")?.Id != room ||
                row.GetAttributeValue<string>("os_sr_intv_careid") != refs.CareerId.ToString("D") ||
                row.GetAttributeValue<string>("os_sr_intv_scop") != refs.ScopeId?.ToString("D"))
                throw new OperationError("BOOKING_REFERENCE_CHANGED");
            var hash = row.GetAttributeValue<string>("os_sr_intv_bkhsh");
            var claim = new ReservationRequest {
                OperationId = input.OperationId, ScheduleId = row.Id, ActorId = actor, CandidateId = input.CandidateId,
                ScopeId = refs.ScopeId, OperationKind = ReservationOperationKind.Booking, Round = 1,
                Mode = room.HasValue ? ReservationMode.Offline : ReservationMode.Online,
                TeachingAssistantId = ta, RoomId = room, StartUtc = input.StartUtc, EndUtc = input.EndUtc,
                ExpectedScheduleStatusValue = ActionRequest.ScheduleProposed, RequestFingerprint = hash
            };
            if (fresh)
            {
                if (locks.Acquire(claim).Replay || !store.TryBeginProviderAttempt(new BookingProviderAttemptClaim {
                    OperationId = input.OperationId, RequestReceiptCorrelationId = input.OperationId, ActorId = actor,
                    CandidateId = input.CandidateId, ScopeId = refs.ScopeId, Mode = input.Mode,
                    IntentRowVersion = row.RowVersion, CandidateRowVersion = input.ExpectedCandidateRowVersion,
                    RequestFingerprint = hash, CareerId = refs.CareerId, TaReferenceId = ta, RoomReferenceId = room,
                    SelectedStartUtc = input.StartUtc, SelectedEndUtc = input.EndUtc }))
                    throw new OperationError("BOOKING_CLAIM_CONFLICT");
                output["State"] = "DispatchOnce";
                output["Organizer"] = evidence.Organizer;
                output["CandidateAddress"] = refs.CandidateEmail;
                output["TaAddress"] = refs.TaEmail;
                if (room.HasValue) output["RoomAddress"] = refs.RoomEmail;
                return;
            }

            locks.Verify(claim);
            var state = row.GetAttributeValue<OptionSetValue>("os_sr_intv_bkst").Value;
            var existing = row.GetAttributeValue<string>("os_sr_intv_evt");
            BookingProviderOutcome Outcome(string id) => new BookingProviderOutcome {
                OperationId = input.OperationId, IntentId = row.Id, IntentRowVersion = row.RowVersion,
                ActorId = actor, CandidateId = input.CandidateId, ScopeId = refs.ScopeId,
                RequestFingerprint = hash, RequestReceiptCorrelationId = input.OperationId,
                CandidateRowVersion = input.ExpectedCandidateRowVersion, Mode = input.Mode,
                EventId = id, ReferenceVersions = evidence.Versions
            };
            if (state == settings.StateValues[BookingPersistenceState.Confirmed])
            {
                if (row.GetAttributeValue<OptionSetValue>("os_sr_intv_stat")?.Value != ActionRequest.ScheduleActive ||
                    string.IsNullOrEmpty(existing) || (!string.IsNullOrEmpty(eventHint) && existing != eventHint))
                    throw new OperationError("BOOKING_REPLAY_CONFLICT");
                if (!store.HasFlowCompletion(row.Id, input.CandidateId))
                    throw new OperationError("BOOKING_REPLAY_CONFLICT");
                output["State"] = "Confirmed";
                return;
            }
            if (command == "Claim") return;
            if (command == "Uncertain")
            {
                if (state == settings.StateValues[BookingPersistenceState.ProviderAttemptStarted])
                    Patch(persistence, row, "os_sr_intv_err", "RECONCILIATION_REQUIRED");
                return;
            }
            var match = evidence.Match;
            if (match == null || !match.Binds(input, refs, evidence.Organizer)) return;
            var eventId = match.Id;
            if (string.IsNullOrWhiteSpace(eventId) || evidence.Versions == null || (!string.IsNullOrEmpty(eventHint) && eventHint != eventId))
                return;
            var outcome = Outcome(eventId!);
            if (command == "Observe")
            {
                store.RecordBoundExternalEvent(outcome);
                output["State"] = room.HasValue && !match.RoomAccepted ? "RoomPending" : "Verified";
                return;
            }
            if (existing != eventId || (room.HasValue && !match.RoomAccepted)) return;
            if (store.TryCommitConfirmedOutcome(row.Id, outcome).CandidateTransitionCommitted)
                output["State"] = "Confirmed";
        }

        private static void Patch(IOrganizationService service, Entity row, string column, string value) =>
            service.Execute(new UpdateRequest {
                Target = new Entity("os_sr_intv", row.Id) { RowVersion = row.RowVersion, [column] = value },
                ConcurrencyBehavior = ConcurrencyBehavior.IfRowVersionMatches
            });
    }
}
#endif
