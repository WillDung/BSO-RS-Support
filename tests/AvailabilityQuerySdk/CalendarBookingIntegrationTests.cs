using System;
using System.Collections.Generic;
using System.Linq;
using os_sr_avqg;
using os_sr_avqg.BookingTransport;

internal static partial class Program
{
    private static readonly Guid BookingOperationId =
        Guid.Parse("22222222-3333-4444-5555-666666666666");
    private static readonly Guid BookingCandidateId =
        Guid.Parse("33333333-4444-5555-6666-777777777777");
    private static readonly Guid BookingCareerId =
        Guid.Parse("44444444-5555-6666-7777-888888888888");
    private static readonly Guid BookingTaId =
        Guid.Parse("55555555-6666-7777-8888-999999999999");
    private static readonly Guid BookingRoomId =
        Guid.Parse("66666666-7777-8888-9999-aaaaaaaaaaaa");
    private static readonly Guid BookingPropertySetId =
        Guid.Parse("77777777-8888-9999-aaaa-bbbbbbbbbbbb");
    private static readonly Guid BookingActorId =
        Guid.Parse("88888888-9999-aaaa-bbbb-cccccccccccc");
    private static readonly Guid BookingScopeId =
        Guid.Parse("99999999-aaaa-bbbb-cccc-dddddddddddd");

    private static void TestCalendarBooking()
    {
        TestBookingTransport();
        TestOnlineCalendarBooking();
        TestMinutePrecisionBooking();
        TestOfflineCalendarBooking();
        TestCalendarBookingFailureGates();
        TestCalendarBookingReconciliation();
        TestCalendarBookingPersistenceFailures();
        TestProviderAttemptClaimGate();
        TestTerminalBookingReplay();
    }

    private static void TestOnlineCalendarBooking()
    {
        var fixture = BookingFixture(InterviewMode.Online);
        var result = fixture.Coordinator.Book(fixture.Command);
        Equal(CalendarBookingState.Confirmed, result.State,
            "Online event booking is confirmed after readback (" + result.Code + ").");
        Equal(true, result.CandidateTransitionCommitted,
            "Candidate Core outcome is invoked only after verified Teams and attendee state.");
        Equal(1, fixture.Transport.CreateCount, "Online replay-safe booking creates one event.");
        Equal(1, fixture.Transport.PatchCount, "Online adds the candidate only after Teams verification.");
        Equal(1, fixture.Lifecycle.CommittedTransitions,
            "Only the trusted atomic outcome boundary changes Candidate state.");
        var scheduleRequest = fixture.Transport.Requests.First(request =>
            request.Path.EndsWith("/calendar/getSchedule", StringComparison.Ordinal));
        Equal(true, scheduleRequest.Body!.Contains("\"availabilityViewInterval\":15"),
            "Booking recheck requests 15-minute Graph coverage.");
        Equal(true, scheduleRequest.Body.Contains("SE Asia Standard Time"),
            "Booking recheck uses the approved timezone.");
        Equal(false, scheduleRequest.Body.Contains("organizer@example.invalid"),
            "The optional organizer is not part of the required Free/Busy intersection.");
        var create = fixture.Transport.Requests.Single(request =>
            request.Method == "POST" && request.Path.EndsWith("/calendar/events", StringComparison.Ordinal));
        Equal(true, create.Path.Contains("organizer%40example.invalid"),
            "The Graph path uses only the fixed server-configured organizer reference.");
        Equal(true, create.Body!.Contains("\"transactionId\":\"" + BookingOperationId.ToString("D") + "\""),
            "Stable operation GUID is sent as the Graph transactionId.");
        Equal(true, create.Body.Contains("singleValueExtendedProperties"),
            "Create includes a durable correlation property for reconciliation.");
        Equal(true, create.Body.Contains("\"isOnlineMeeting\":true") &&
            create.Body.Contains("\"onlineMeetingProvider\":\"teamsForBusiness\""),
            "Online creates the event with the Teams meeting contract.");
        Equal(true, create.Body.Contains("\"type\":\"required\"") &&
            create.Body.Contains("ta@example.invalid"), "The TA is an internal required attendee.");
        Equal(false, create.Body.Contains("candidate@example.invalid"),
            "Candidate is excluded from initial event creation.");
        var update = fixture.Transport.Requests.Single(request => request.Method == "PATCH");
        Equal(true, update.Body!.Contains("candidate@example.invalid"),
            "Candidate is added only by the later attendee update.");
        Equal(false, fixture.Transport.Requests.Any(request =>
            request.Path.StartsWith("https://", StringComparison.OrdinalIgnoreCase)),
            "Transport receives relative Graph paths only, never arbitrary URLs.");
        Equal(1, fixture.Transport.ConditionalPatchCount,
            "Candidate attendee update uses exactly one conditional PATCH.");
        Equal("W/\"event-synthetic-1\"", fixture.Transport.LastIfMatch,
            "Candidate attendee PATCH carries the event's exact entity tag.");
    }

    private static void TestMinutePrecisionBooking()
    {
        var fixture = BookingFixture(InterviewMode.Online,
            selectedStartUtc: Start.AddMinutes(7), selectedEndUtc: Start.AddMinutes(67));
        var result = fixture.Coordinator.Book(fixture.Command);
        Equal(CalendarBookingState.Confirmed, result.State,
            "A minute-precision interval is revalidated and booked without grid rounding.");
        var create = fixture.Transport.Requests.Single(request =>
            request.Method == "POST" && request.Path.EndsWith("/calendar/events", StringComparison.Ordinal));
        Equal(true, create.Body!.Contains("\"dateTime\":\"2026-01-05T09:07:00\""),
            "The exact selected start is sent to Graph.");
        Equal(true, create.Body.Contains("\"dateTime\":\"2026-01-05T10:07:00\""),
            "The exact selected end is sent to Graph.");
    }

    private static void TestOfflineCalendarBooking()
    {
        var fixture = BookingFixture(InterviewMode.Onsite);
        var result = fixture.Coordinator.Book(fixture.Command);
        Equal(CalendarBookingState.Confirmed, result.State,
            "Offline booking is confirmed after the resource response is accepted.");
        var create = fixture.Transport.Requests.Single(request =>
            request.Method == "POST" && request.Path.EndsWith("/calendar/events", StringComparison.Ordinal));
        Equal(true, create.Body!.Contains("\"type\":\"resource\"") &&
            create.Body.Contains("room@example.invalid"), "Offline creates the room as a resource attendee.");
        Equal(false, create.Body.Contains("\"isOnlineMeeting\":true"),
            "Offline does not request Teams.");
        Equal(true, fixture.Lifecycle.LastConfirmation?.InternalAttendeesVerified == true,
            "Offline outcome retains verified internal attendee evidence.");
    }

    private static void TestCalendarBookingFailureGates()
    {
        var stale = BookingFixture(InterviewMode.Online);
        stale.Lifecycle.IsCurrentResult = false;
        var staleResult = stale.Coordinator.Book(stale.Command);
        Equal("STALE_SELECTION", staleResult.Code, "Stale Candidate selection is rejected server-side.");
        Equal(0, stale.Transport.Requests.Count, "Stale selection sends no Graph request.");
        Equal(false, stale.Lifecycle.CandidateTransitionCommitted,
            "Stale selection leaves Candidate unchanged.");

        var busy = BookingFixture(InterviewMode.Online);
        busy.Transport.Busy = true;
        var busyResult = busy.Coordinator.Book(busy.Command);
        Equal(CalendarBookingState.Failed, busyResult.State, "A busy recheck fails closed.");
        Equal(0, busy.Transport.CreateCount, "Busy TA prevents event creation.");
        Equal(false, busy.Lifecycle.CandidateTransitionCommitted, "Busy recheck leaves Candidate unchanged.");

        var busyRoom = BookingFixture(InterviewMode.Onsite);
        busyRoom.Transport.BusySchedule = "room@example.invalid";
        var busyRoomResult = busyRoom.Coordinator.Book(busyRoom.Command);
        Equal(CalendarBookingState.Failed, busyRoomResult.State,
            "A busy Offline room prevents event creation.");
        Equal(0, busyRoom.Transport.CreateCount, "Busy Offline room prevents event creation.");
        Equal(false, busyRoom.Lifecycle.CandidateTransitionCommitted,
            "Busy Offline room leaves Candidate unchanged.");

        var changedEventTime = BookingFixture(InterviewMode.Online);
        changedEventTime.Transport.WrongEventTime = true;
        var changedTimeResult = changedEventTime.Coordinator.Book(changedEventTime.Command);
        Equal("EVENT_READBACK_MISMATCH", changedTimeResult.Code,
            "A correlated event at a different time cannot be treated as this booking.");
        Equal(0, changedEventTime.Transport.PatchCount,
            "A mismatched event time prevents the Candidate invitation.");
        Equal(false, changedEventTime.Lifecycle.CandidateTransitionCommitted,
            "A mismatched event time leaves Candidate unchanged.");

        var unexpectedAttendee = BookingFixture(InterviewMode.Online);
        unexpectedAttendee.Transport.UnexpectedAttendee = true;
        var unexpectedResult = unexpectedAttendee.Coordinator.Book(unexpectedAttendee.Command);
        Equal("EVENT_ATTENDEE_MISMATCH", unexpectedResult.Code,
            "An unexpected event recipient blocks Candidate invitation.");
        Equal(0, unexpectedAttendee.Transport.PatchCount,
            "An unexpected recipient prevents the Candidate invitation.");
        Equal(false, unexpectedAttendee.Lifecycle.CandidateTransitionCommitted,
            "An unexpected recipient leaves Candidate unchanged.");

        var noEntityTag = BookingFixture(InterviewMode.Online);
        noEntityTag.Transport.MissingEntityTag = true;
        var noEntityTagResult = noEntityTag.Coordinator.Book(noEntityTag.Command);
        Equal("ATTENDEE_UPDATE_CONCURRENCY_UNVERIFIED", noEntityTagResult.Code,
            "Attendee update fails closed when Graph readback has no entity tag.");
        Equal(0, noEntityTag.Transport.PatchCount,
            "An attendee update without a conditional token is never sent.");
        Equal(false, noEntityTag.Lifecycle.CandidateTransitionCommitted,
            "Unverified attendee concurrency leaves Candidate unchanged.");

        var unsafeEntityTag = BookingFixture(InterviewMode.Online);
        unsafeEntityTag.Transport.InvalidEntityTag = true;
        var unsafeEntityTagResult = unsafeEntityTag.Coordinator.Book(unsafeEntityTag.Command);
        Equal("ATTENDEE_UPDATE_CONCURRENCY_UNVERIFIED", unsafeEntityTagResult.Code,
            "Control characters in a provider ETag fail closed.");
        Equal(0, unsafeEntityTag.Transport.ConditionalPatchCount,
            "An unsafe ETag never reaches the conditional transport.");

        var conflictingAttendeeUpdate = BookingFixture(InterviewMode.Online);
        conflictingAttendeeUpdate.Transport.RejectConditionalPatch = true;
        var attendeeConflict = conflictingAttendeeUpdate.Coordinator.Book(
            conflictingAttendeeUpdate.Command);
        Equal("ATTENDEE_UPDATE_CONFLICT", attendeeConflict.Code,
            "A conditional attendee-update conflict requires reconciliation.");
        Equal(1, conflictingAttendeeUpdate.Transport.ConditionalPatchCount,
            "A conflicted attendee update is never retried.");
        Equal(false, conflictingAttendeeUpdate.Lifecycle.CandidateTransitionCommitted,
            "A conflicted attendee update leaves Candidate unchanged.");

        var elapsed = BookingFixture(InterviewMode.Online);
        var clockReads = 0;
        var elapsedProvider = new GraphCalendarBookingAdapter(elapsed.Transport,
            new GraphCalendarBookingConfiguration("organizer@example.invalid", BookingPropertySetId));
        var elapsedCoordinator = new CalendarBookingCoordinator(elapsedProvider,
            elapsed.Lifecycle, Settings(), () => ++clockReads < 3 ? Now : Start.AddMinutes(15),
            elapsed.Claim);
        var elapsedResult = elapsedCoordinator.Book(elapsed.Command);
        Equal(CalendarBookingState.Failed, elapsedResult.State,
            "The selected slot is revalidated against the time after the provider response.");
        Equal(0, elapsed.Transport.CreateCount,
            "A slot that expires during the provider request is not booked.");
        Equal(false, elapsed.Lifecycle.CandidateTransitionCommitted,
            "A slot that expires during the provider request leaves Candidate unchanged.");

        var wrongMode = BookingFixture(InterviewMode.Online, Query(InterviewMode.Onsite));
        var wrongModeResult = wrongMode.Coordinator.Book(wrongMode.Command);
        Equal("BOOKING_PRECONDITION_FAILED", wrongModeResult.Code,
            "An Online intent cannot accidentally recheck an Offline room.");
        Equal(0, wrongMode.Transport.Requests.Count, "Mismatched mode sends no Graph request.");

        foreach (var status in new[] { 401, 403, 429 })
        {
            var denied = BookingFixture(InterviewMode.Online);
            denied.Transport.AvailabilityStatus = status;
            var result = denied.Coordinator.Book(denied.Command);
            Equal(status == 401 ? "PROVIDER_AUTH" : status == 403
                ? "PROVIDER_PERMISSION" : "PROVIDER_THROTTLED", result.Code,
                "Provider authorization/throttle errors are sanitized: " + status);
            Equal(0, denied.Transport.CreateCount, "Provider error prevents event creation: " + status);
            Equal(false, denied.Lifecycle.CandidateTransitionCommitted,
                "Provider error leaves Candidate unchanged: " + status);
        }

        var malformed = BookingFixture(InterviewMode.Online);
        malformed.Transport.MalformedAvailability = true;
        var malformedResult = malformed.Coordinator.Book(malformed.Command);
        Equal(CalendarBookingState.Failed, malformedResult.State,
            "Malformed Graph availability does not establish a free slot.");
        Equal("PROVIDER_RESPONSE_INVALID", malformedResult.Code,
            "Malformed Graph response retains its safe failure category.");
        Equal(0, malformed.Transport.CreateCount, "Malformed provider data prevents event creation.");

        var wrongCoverage = BookingFixture(InterviewMode.Online);
        wrongCoverage.Transport.WrongIntervalCount = true;
        var wrongCoverageResult = wrongCoverage.Coordinator.Book(wrongCoverage.Command);
        Equal("PROVIDER_RESPONSE_INVALID", wrongCoverageResult.Code,
            "A 30-minute-shaped response cannot satisfy the 15-minute booking recheck.");
        Equal(0, wrongCoverage.Transport.CreateCount,
            "Incomplete 15-minute coverage prevents event creation.");

        var duplicate = BookingFixture(InterviewMode.Online);
        duplicate.Transport.EventExists = true;
        duplicate.Transport.DuplicateEvents = true;
        var duplicateResult = duplicate.Coordinator.Book(duplicate.Command);
        Equal(CalendarBookingState.ReconciliationRequired, duplicateResult.State,
            "Multiple correlation matches are not treated as a successful replay.");
        Equal(0, duplicate.Transport.CreateCount, "Ambiguous correlation never triggers another create.");
        Equal(false, duplicate.Lifecycle.CandidateTransitionCommitted,
            "Ambiguous correlation leaves Candidate unchanged.");

        var declinedRoom = BookingFixture(InterviewMode.Onsite);
        declinedRoom.Transport.RoomResponse = "declined";
        var declinedResult = declinedRoom.Coordinator.Book(declinedRoom.Command);
        Equal("ROOM_DECLINED", declinedResult.Code, "Room decline blocks the Candidate invitation.");
        Equal(0, declinedRoom.Transport.PatchCount, "Candidate is not invited when the room declines.");
        Equal(false, declinedRoom.Lifecycle.CandidateTransitionCommitted,
            "Room decline leaves Candidate unchanged.");

        var noRoomResponse = BookingFixture(InterviewMode.Onsite);
        noRoomResponse.Transport.RoomResponse = "notResponded";
        var pendingRoomResult = noRoomResponse.Coordinator.Book(noRoomResponse.Command);
        Equal(CalendarBookingState.Indeterminate, pendingRoomResult.State,
            "Missing room acceptance is indeterminate, not success.");
        Equal(0, noRoomResponse.Transport.PatchCount,
            "Candidate is not invited before room acceptance.");
        Equal(false, noRoomResponse.Lifecycle.CandidateTransitionCommitted,
            "Room with no response leaves Candidate unchanged.");

        var roomDeclinesAfterInvite = BookingFixture(InterviewMode.Onsite);
        roomDeclinesAfterInvite.Transport.DeclineRoomAfterPatch = true;
        var lateRoomDecline = roomDeclinesAfterInvite.Coordinator.Book(
            roomDeclinesAfterInvite.Command);
        Equal("ROOM_DECLINED", lateRoomDecline.Code,
            "A room decline on post-invite reconciliation cannot confirm the booking.");
        Equal(false, roomDeclinesAfterInvite.Lifecycle.CandidateTransitionCommitted,
            "A post-invite room decline leaves Candidate unchanged.");

        var missingTeams = BookingFixture(InterviewMode.Online);
        missingTeams.Transport.TeamsJoinUrl = null;
        var missingTeamsResult = missingTeams.Coordinator.Book(missingTeams.Command);
        Equal("TEAMS_LINK_MISSING", missingTeamsResult.Code,
            "Online booking requires a readback-verified Teams join URL.");
        Equal(0, missingTeams.Transport.PatchCount,
            "Candidate is not invited when the Teams link is missing.");
        Equal(false, missingTeams.Lifecycle.CandidateTransitionCommitted,
            "Missing Teams link leaves Candidate unchanged.");

        var wrongTeamsHost = BookingFixture(InterviewMode.Online);
        wrongTeamsHost.Transport.TeamsJoinUrl = "https://teams.attacker.invalid/join";
        var wrongTeamsResult = wrongTeamsHost.Coordinator.Book(wrongTeamsHost.Command);
        Equal("TEAMS_LINK_MISSING", wrongTeamsResult.Code,
            "An untrusted Teams URL is not accepted as meeting evidence.");
        Equal(0, wrongTeamsHost.Transport.PatchCount,
            "Candidate is not invited when the Teams URL host is untrusted.");

        var recipientAddedDuringUpdate = BookingFixture(InterviewMode.Online);
        recipientAddedDuringUpdate.Transport.UnexpectedAttendeeAfterPatch = true;
        var recipientUpdateResult = recipientAddedDuringUpdate.Coordinator.Book(
            recipientAddedDuringUpdate.Command);
        Equal(CalendarBookingState.Indeterminate, recipientUpdateResult.State,
            "Unexpected attendee state after update is not treated as confirmed.");
        Equal(false, recipientAddedDuringUpdate.Lifecycle.CandidateTransitionCommitted,
            "Unexpected post-update attendees leave Candidate unchanged.");
    }

    private static void TestCalendarBookingReconciliation()
    {
        var timeout = BookingFixture(InterviewMode.Online);
        timeout.Transport.CreateThenTimeout = true;
        var timeoutResult = timeout.Coordinator.Book(timeout.Command);
        Equal(CalendarBookingState.Confirmed, timeoutResult.State,
            "Create timeout is reconciled through the operation correlation.");
        Equal(1, timeout.Transport.CreateCount,
            "A create timeout never blindly retries event creation.");
        Equal(1, timeout.Transport.PostCreateLookupCount,
            "Timeout recovery performs exactly one post-create correlation lookup.");
        Equal(1, timeout.Transport.PatchCount, "Recovered booking adds the candidate once.");
        Equal(1, timeout.Lifecycle.EventReferenceWrites, "Recovered event reference is recorded once.");
        Equal(1, timeout.Lifecycle.CommittedTransitions, "Recovered booking commits once.");

        var uncertain = BookingFixture(InterviewMode.Online);
        uncertain.Transport.CreateTimeoutWithoutEvent = true;
        var uncertainResult = uncertain.Coordinator.Book(uncertain.Command);
        Equal(CalendarBookingState.Indeterminate, uncertainResult.State,
            "Unresolved create timeout remains indeterminate.");
        Equal(1, uncertain.Transport.CreateCount,
            "Unresolved create timeout does not retry POST.");
        Equal(false, uncertain.Lifecycle.CandidateTransitionCommitted,
            "Unresolved create outcome leaves Candidate unchanged.");
        AssertUnknownCreateHasNoFurtherMutations(uncertain, uncertainResult, "Missing event");

        var duplicate = BookingFixture(InterviewMode.Online);
        duplicate.Transport.CreateThenTimeout = true;
        duplicate.Transport.DuplicateEvents = true;
        AssertUnknownCreateHasNoFurtherMutations(duplicate, duplicate.Coordinator.Book(duplicate.Command),
            "Ambiguous lookup");

        var failedLookup = BookingFixture(InterviewMode.Online);
        failedLookup.Transport.CreateThenTimeout = true;
        failedLookup.Transport.FailPostCreateLookup = true;
        AssertUnknownCreateHasNoFurtherMutations(failedLookup,
            failedLookup.Coordinator.Book(failedLookup.Command), "Failed lookup");

        var wrongTime = BookingFixture(InterviewMode.Online);
        wrongTime.Transport.CreateThenTimeout = true;
        wrongTime.Transport.WrongEventTime = true;
        AssertUnknownCreateHasNoFurtherMutations(wrongTime, wrongTime.Coordinator.Book(wrongTime.Command),
            "Wrong event time");

        var wrongCorrelation = BookingFixture(InterviewMode.Online);
        wrongCorrelation.Transport.CreateThenTimeout = true;
        wrongCorrelation.Transport.WrongCorrelation = true;
        AssertUnknownCreateHasNoFurtherMutations(wrongCorrelation,
            wrongCorrelation.Coordinator.Book(wrongCorrelation.Command), "Wrong correlation");

        var wrongAttendee = BookingFixture(InterviewMode.Online);
        wrongAttendee.Transport.CreateThenTimeout = true;
        wrongAttendee.Transport.UnexpectedAttendee = true;
        AssertUnknownCreateHasNoFurtherMutations(wrongAttendee,
            wrongAttendee.Coordinator.Book(wrongAttendee.Command), "Unexpected attendee");

        var wrongReadback = BookingFixture(InterviewMode.Online);
        wrongReadback.Transport.CreateThenTimeout = true;
        wrongReadback.Transport.WrongReadbackId = true;
        AssertUnknownCreateHasNoFurtherMutations(wrongReadback,
            wrongReadback.Coordinator.Book(wrongReadback.Command), "Wrong readback identity");

        var duplicateReplay = BookingFixture(InterviewMode.Online);
        duplicateReplay.Transport.EventExists = true;
        duplicateReplay.Transport.CandidatePresent = true;
        var replayResult = duplicateReplay.Coordinator.Book(duplicateReplay.Command);
        Equal(CalendarBookingState.Confirmed, replayResult.State,
            "A duplicate operation reuses its correlated event.");
        Equal(0, duplicateReplay.Transport.CreateCount, "Duplicate replay does not create another event.");
        Equal(0, duplicateReplay.Transport.PatchCount,
            "Duplicate replay does not send a second attendee update.");
        Equal(1, duplicateReplay.Lifecycle.CommittedTransitions,
            "Replay does not duplicate the Candidate transition.");

        var inviteUnknown = BookingFixture(InterviewMode.Online);
        inviteUnknown.Transport.PatchTimeout = true;
        inviteUnknown.Transport.PatchApplies = false;
        var inviteResult = inviteUnknown.Coordinator.Book(inviteUnknown.Command);
        Equal(CalendarBookingState.Indeterminate, inviteResult.State,
            "Unacknowledged invite update is reconciled by event readback.");
        Equal(false, inviteUnknown.Lifecycle.CandidateTransitionCommitted,
            "Unconfirmed attendee state leaves Candidate unchanged.");
        Equal(1, inviteUnknown.Transport.PatchCount,
            "Ambiguous attendee update is not blindly retried.");
    }

    private static void AssertUnknownCreateHasNoFurtherMutations(BookingFixtureData fixture,
        CalendarBookingResult result, string scenario)
    {
        Equal(CalendarBookingState.Indeterminate, result.State, scenario + " remains indeterminate.");
        Equal("CREATE_OUTCOME_UNKNOWN", result.Code, scenario + " retains the unknown outcome.");
        Equal(1, fixture.Transport.CreateCount, scenario + " has exactly one create.");
        Equal(1, fixture.Transport.PostCreateLookupCount, scenario + " has one recovery lookup.");
        Equal(0, fixture.Transport.PatchCount, scenario + " sends no attendee update.");
        Equal(0, fixture.Lifecycle.EventReferenceWrites, scenario + " records no event reference.");
        Equal(0, fixture.Lifecycle.CommittedTransitions, scenario + " commits no transition.");
    }

    private static void TestCalendarBookingPersistenceFailures()
    {
        var eventReference = BookingFixture(InterviewMode.Online);
        eventReference.Lifecycle.FailEventPersistence = true;
        var referenceResult = eventReference.Coordinator.Book(eventReference.Command);
        Equal(CalendarBookingState.ReconciliationRequired, referenceResult.State,
            "Failure to persist an external event reference is reported for reconciliation.");
        Equal(false, eventReference.Lifecycle.CandidateTransitionCommitted,
            "Event-reference persistence failure leaves Candidate unchanged.");

        var outcome = BookingFixture(InterviewMode.Online);
        outcome.Lifecycle.FailOutcomePersistence = true;
        var outcomeResult = outcome.Coordinator.Book(outcome.Command);
        Equal(CalendarBookingState.ReconciliationRequired, outcomeResult.State,
            "Outcome persistence failure never reports booking success.");
        Equal(false, outcome.Lifecycle.CandidateTransitionCommitted,
            "Failed atomic outcome persistence leaves Candidate unchanged.");
    }

    private static void TestProviderAttemptClaimGate()
    {
        var unbound = BookingFixture(InterviewMode.Online);
        var unboundProvider = new GraphCalendarBookingAdapter(unbound.Transport,
            new GraphCalendarBookingConfiguration("organizer@example.invalid", BookingPropertySetId));
        var unboundCoordinator = new CalendarBookingCoordinator(unboundProvider,
            unbound.Lifecycle, Settings(), () => Now);
        var unboundResult = unboundCoordinator.Book(unbound.Command);
        Equal(CalendarBookingState.ReconciliationRequired, unboundResult.State,
            "Missing durable claim binding is fail-closed.");
        Equal("PROVIDER_ATTEMPT_CLAIM_UNBOUND", unboundResult.Code,
            "Missing claim binding is reported as an integration seam.");
        Equal(0, unbound.Transport.CreateCount,
            "Missing durable claim binding prevents Graph event creation.");

        var alreadyClaimed = BookingFixture(InterviewMode.Online);
        alreadyClaimed.Claim.ClaimResult = false;
        var alreadyClaimedResult = alreadyClaimed.Coordinator.Book(alreadyClaimed.Command);
        Equal(CalendarBookingState.ReconciliationRequired, alreadyClaimedResult.State,
            "An existing provider attempt requires reconciliation.");
        Equal("PROVIDER_ATTEMPT_ALREADY_CLAIMED", alreadyClaimedResult.Code,
            "An absent event after an existing claim is not blindly retried.");
        Equal(0, alreadyClaimed.Transport.CreateCount,
            "A previously claimed attempt never creates a second event.");
        Equal(false, alreadyClaimed.Lifecycle.CandidateTransitionCommitted,
            "A previous attempt with no event leaves Candidate unchanged.");

        var uncertainClaim = BookingFixture(InterviewMode.Online);
        uncertainClaim.Claim.ThrowOnClaim = true;
        var uncertainResult = uncertainClaim.Coordinator.Book(uncertainClaim.Command);
        Equal(CalendarBookingState.ReconciliationRequired, uncertainResult.State,
            "An uncertain claim result requires reconciliation.");
        Equal("PROVIDER_ATTEMPT_CLAIM_UNCERTAIN", uncertainResult.Code,
            "Claim exceptions are not interpreted as permission to create.");
        Equal(0, uncertainClaim.Transport.CreateCount,
            "An uncertain claim result never creates a Graph event.");

        var busy = BookingFixture(InterviewMode.Online);
        busy.Transport.Busy = true;
        busy.Coordinator.Book(busy.Command);
        Equal(0, busy.Claim.ClaimCount,
            "The exclusive claim is not acquired until the fresh availability check succeeds.");

        var staleAfterClaim = BookingFixture(InterviewMode.Online);
        staleAfterClaim.Claim.OnClaim = () => staleAfterClaim.Lifecycle.IsCurrentResult = false;
        var staleResult = staleAfterClaim.Coordinator.Book(staleAfterClaim.Command);
        Equal(CalendarBookingState.ReconciliationRequired, staleResult.State,
            "A stale selection after claim acquisition is left for reconciliation.");
        Equal(0, staleAfterClaim.Transport.CreateCount,
            "A selection that became stale during claim acquisition is not booked.");

        var successful = BookingFixture(InterviewMode.Online);
        successful.Coordinator.Book(successful.Command);
        Equal(1, successful.Claim.ClaimCount,
            "A new Graph create requires exactly one durable claim.");
        Equal(1, successful.Transport.CreateCount,
            "A successful exclusive claim permits one Graph create.");
        Equal(BookingActorId, successful.Claim.LastClaim!.ActorId,
            "The durable claim binds the initiating actor.");
        Equal((Guid?)BookingScopeId, successful.Claim.LastClaim.ScopeId,
            "The durable claim binds its authorization scope.");
        Equal("candidate-version-1", successful.Claim.LastClaim.CandidateRowVersion,
            "The durable claim binds the authoritative Candidate version.");
        Equal("intent-version-1", successful.Claim.LastClaim.IntentRowVersion,
            "The durable claim binds the booking intent version.");
        Equal(BookingOperationId, successful.Claim.LastClaim.RequestReceiptCorrelationId,
            "The durable claim binds the exact operation receipt.");
        Equal(true, successful.Claim.LastClaim.IsValid,
            "The durable claim contains a complete, structurally valid booking binding.");
        var malformedFingerprint = new DurableProviderAttemptClaim(BookingOperationId,
            BookingCandidateId, BookingActorId, BookingScopeId, "candidate-version-1",
            "intent-version-1", new string('G', 64), BookingOperationId,
            BookingCareerId, BookingTaId, null, InterviewMode.Online, Start,
            Start.AddHours(1));
        Equal(false, malformedFingerprint.IsValid,
            "A claim with a non-hex request fingerprint is invalid.");

        var invalidBinding = BookingFixture(InterviewMode.Online);
        invalidBinding.Lifecycle.Intent = invalidBinding.Lifecycle.Intent.WithActorId(Guid.Empty);
        var invalidBindingResult = invalidBinding.Coordinator.Book(invalidBinding.Command);
        Equal("PROVIDER_ATTEMPT_BINDING_INVALID", invalidBindingResult.Code,
            "An incomplete durable binding fails closed before Graph create.");
        Equal(0, invalidBinding.Transport.CreateCount,
            "An incomplete durable binding cannot create a provider event.");
        Equal(0, invalidBinding.Claim.ClaimCount,
            "An incomplete durable binding is rejected before the claim call.");
    }

    private static void TestTerminalBookingReplay()
    {
        var confirmed = BookingFixture(InterviewMode.Online);
        confirmed.Lifecycle.Intent = confirmed.Lifecycle.Intent.WithPersistedReceipt(
            CalendarBookingState.Confirmed, "event-synthetic-confirmed", "CONFIRMED");
        var replay = confirmed.Coordinator.Book(confirmed.Command);
        Equal(CalendarBookingState.Confirmed, replay.State,
            "A confirmed durable receipt is replayed as confirmed.");
        Equal(true, replay.CandidateTransitionCommitted,
            "A confirmed receipt records the already-committed Candidate transition.");
        Equal("event-synthetic-confirmed", replay.EventId,
            "Confirmed replay returns the durable event identifier.");
        Equal(0, confirmed.Transport.Requests.Count,
            "Confirmed replay performs no provider read, create, or attendee update.");
        Equal(0, confirmed.Lifecycle.CommittedTransitions,
            "Confirmed replay does not repeat the Candidate transition.");

        var changedPayload = BookingFixture(InterviewMode.Online);
        changedPayload.Lifecycle.Intent = changedPayload.Lifecycle.Intent.WithPersistedReceipt(
            CalendarBookingState.Confirmed, "event-synthetic-confirmed", "CONFIRMED");
        var conflictingCommand = new CalendarBookingCommand(BookingOperationId,
            BookingCandidateId, "different-version", InterviewMode.Online, Start,
            Start.AddHours(1));
        var conflict = changedPayload.Coordinator.Book(conflictingCommand);
        Equal("IDEMPOTENCY_CONFLICT", conflict.Code,
            "Reusing an operation ID with changed payload is rejected.");
        Equal(0, changedPayload.Transport.Requests.Count,
            "An idempotency conflict cannot contact the provider.");

        var invalidReceipt = BookingFixture(InterviewMode.Online);
        invalidReceipt.Lifecycle.Intent = invalidReceipt.Lifecycle.Intent
            .WithPersistedReceipt(CalendarBookingState.Confirmed, null);
        var invalid = invalidReceipt.Coordinator.Book(invalidReceipt.Command);
        Equal(CalendarBookingState.ReconciliationRequired, invalid.State,
            "A confirmed receipt without its event reference requires reconciliation.");
        Equal(0, invalidReceipt.Transport.Requests.Count,
            "Invalid terminal receipts never resume provider work.");

        var failed = BookingFixture(InterviewMode.Onsite);
        failed.Lifecycle.Intent = failed.Lifecycle.Intent.WithPersistedReceipt(
            CalendarBookingState.Failed, null, "ROOM_DECLINED");
        var failedReplay = failed.Coordinator.Book(failed.Command);
        Equal(CalendarBookingState.Failed, failedReplay.State,
            "A non-confirmed terminal receipt replays its persisted state.");
        Equal("ROOM_DECLINED", failedReplay.Code,
            "A non-confirmed terminal receipt replays its exact safe outcome code.");
        Equal(0, failed.Transport.Requests.Count,
            "A non-confirmed terminal replay performs no provider calls.");
    }

    private static BookingFixtureData BookingFixture(InterviewMode mode,
        AvailabilityQuery? queryOverride = null, DateTime? selectedStartUtc = null,
        DateTime? selectedEndUtc = null)
    {
        var query = queryOverride ?? (mode == InterviewMode.Online
            ? Query(mode, locationActive: null, roomEmail: null)
            : Query(mode));
        var startUtc = selectedStartUtc ?? Start;
        var endUtc = selectedEndUtc ?? Start.AddHours(1);
        var intent = new CalendarBookingIntent(BookingOperationId, BookingCandidateId,
            "candidate-version-1",
            true, "candidate@example.invalid", BookingCareerId,
            "https://careers.example.invalid/cv/synthetic", BookingTaId,
            mode == InterviewMode.Onsite ? BookingRoomId : (Guid?)null, mode,
            startUtc, endUtc, query, BookingActorId, BookingScopeId,
            "intent-version-1", new string('A', 64), "candidate-version-1",
            BookingOperationId, null, null, null);
        var command = new CalendarBookingCommand(BookingOperationId, BookingCandidateId,
            "candidate-version-1",
            mode, startUtc, endUtc);
        var transport = new FakeGraphCalendarTransport(BookingOperationId,
            BookingPropertySetId, startUtc, endUtc);
        transport.OnlineEvent = mode == InterviewMode.Online;
        transport.OfflineEvent = mode == InterviewMode.Onsite;
        var lifecycle = new FakeCalendarBookingLifecycle(intent);
        var claim = new FakeDurableProviderAttemptClaim();
        var provider = new GraphCalendarBookingAdapter(transport,
            new GraphCalendarBookingConfiguration("organizer@example.invalid", BookingPropertySetId));
        return new BookingFixtureData(command, transport, lifecycle,
            claim, new CalendarBookingCoordinator(provider, lifecycle, Settings(), () => Now, claim));
    }

    private sealed class BookingFixtureData
    {
        public BookingFixtureData(CalendarBookingCommand command, FakeGraphCalendarTransport transport,
            FakeCalendarBookingLifecycle lifecycle, FakeDurableProviderAttemptClaim claim,
            CalendarBookingCoordinator coordinator)
        {
            Command = command;
            Transport = transport;
            Lifecycle = lifecycle;
            Claim = claim;
            Coordinator = coordinator;
        }

        public CalendarBookingCommand Command { get; }
        public FakeGraphCalendarTransport Transport { get; }
        public FakeCalendarBookingLifecycle Lifecycle { get; }
        public FakeDurableProviderAttemptClaim Claim { get; }
        public CalendarBookingCoordinator Coordinator { get; }
    }

    private sealed class FakeDurableProviderAttemptClaim : IDurableProviderAttemptClaimV2
    {
        public bool ClaimResult { get; set; } = true;
        public bool ThrowOnClaim { get; set; }
        public Action? OnClaim { get; set; }
        public int ClaimCount { get; private set; }
        public DurableProviderAttemptClaim? LastClaim { get; private set; }

        public bool TryBeginProviderAttempt(DurableProviderAttemptClaim claim)
        {
            ClaimCount++;
            LastClaim = claim;
            OnClaim?.Invoke();
            if (ThrowOnClaim) throw new InvalidOperationException();
            return ClaimResult;
        }
    }

    private sealed class FakeCalendarBookingLifecycle : ICalendarBookingLifecycle
    {
        public CalendarBookingIntent Intent { get; set; }

        public FakeCalendarBookingLifecycle(CalendarBookingIntent intent) => Intent = intent;
        public bool IsCurrentResult { get; set; } = true;
        public bool FailEventPersistence { get; set; }
        public bool FailOutcomePersistence { get; set; }
        public bool CandidateTransitionCommitted { get; private set; }
        public int CommittedTransitions { get; private set; }
        public int EventReferenceWrites { get; private set; }
        public CalendarBookingConfirmation? LastConfirmation { get; private set; }

        public CalendarBookingIntent BeginOrRead(CalendarBookingCommand command) => Intent;
        public bool IsCurrent(CalendarBookingIntent bookingIntent) => IsCurrentResult;

        public void RecordExternalEvent(CalendarBookingIntent bookingIntent, string eventId)
        {
            if (FailEventPersistence) throw new InvalidOperationException();
            EventReferenceWrites++;
        }

        public void RecordNonConfirmedOutcome(CalendarBookingIntent bookingIntent, string state,
            string code, string? eventId) { }

        public bool TryCommitConfirmedOutcome(CalendarBookingIntent bookingIntent,
            CalendarBookingConfirmation confirmation)
        {
            if (FailOutcomePersistence) throw new InvalidOperationException();
            LastConfirmation = confirmation;
            if (!CandidateTransitionCommitted)
            {
                CandidateTransitionCommitted = true;
                CommittedTransitions++;
            }
            return true;
        }
    }

    private sealed class FakeGraphCalendarTransport : IGraphCalendarConditionalUpdateTransport
    {
        private const string Organizer = "organizer@example.invalid";
        private const string Ta = "ta@example.invalid";
        private const string Room = "room@example.invalid";
        private const string Candidate = "candidate@example.invalid";
        private readonly Guid operationId;
        private readonly string propertyId;
        private readonly DateTime eventStartUtc;
        private readonly DateTime eventEndUtc;

        public FakeGraphCalendarTransport(Guid operationId, Guid propertySetId,
            DateTime? eventStartUtc = null, DateTime? eventEndUtc = null)
        {
            this.operationId = operationId;
            propertyId = "String {" + propertySetId.ToString("D").ToUpperInvariant() +
                "} Name os_sr_bookingCorrelationId";
            this.eventStartUtc = eventStartUtc ?? Start;
            this.eventEndUtc = eventEndUtc ?? Start.AddHours(1);
        }

        public List<GraphCalendarRequest> Requests { get; } = new List<GraphCalendarRequest>();
        public bool Busy { get; set; }
        public string? BusySchedule { get; set; }
        public bool MalformedAvailability { get; set; }
        public bool WrongIntervalCount { get; set; }
        public int AvailabilityStatus { get; set; } = 200;
        public string RoomResponse { get; set; } = "accepted";
        public bool DeclineRoomAfterPatch { get; set; }
        public string? TeamsJoinUrl { get; set; } =
            "https://teams.microsoft.com/l/meetup-join/synthetic";
        public bool EventExists { get; set; }
        public bool OnlineEvent { get; set; }
        public bool OfflineEvent { get; set; }
        public bool WrongEventTime { get; set; }
        public bool UnexpectedAttendee { get; set; }
        public bool UnexpectedAttendeeAfterPatch { get; set; }
        public bool CandidatePresent { get; set; }
        public bool MissingEntityTag { get; set; }
        public bool InvalidEntityTag { get; set; }
        public bool RejectConditionalPatch { get; set; }
        public bool DuplicateEvents { get; set; }
        public bool CreateThenTimeout { get; set; }
        public bool CreateTimeoutWithoutEvent { get; set; }
        public bool FailPostCreateLookup { get; set; }
        public bool WrongCorrelation { get; set; }
        public bool WrongReadbackId { get; set; }
        public bool PatchTimeout { get; set; }
        public bool PatchApplies { get; set; } = true;
        public int CreateCount { get; private set; }
        public int PatchCount { get; private set; }
        public int PostCreateLookupCount { get; private set; }
        public int ConditionalPatchCount { get; private set; }
        public string? LastIfMatch { get; private set; }

        public GraphCalendarResponse SendConditionalPatch(GraphCalendarRequest request, string entityTag)
        {
            ConditionalPatchCount++;
            request.Headers.TryGetValue("If-Match", out var ifMatch);
            LastIfMatch = ifMatch;
            if (RejectConditionalPatch || request.Method != "PATCH" ||
                !string.Equals(entityTag, ifMatch, StringComparison.Ordinal))
                return new GraphCalendarResponse(412, "{}");
            return Send(request);
        }

        public GraphCalendarResponse Send(GraphCalendarRequest request)
        {
            Requests.Add(request);
            if (request.Path.EndsWith("/calendar/getSchedule", StringComparison.Ordinal))
            {
                if (AvailabilityStatus != 200)
                    return new GraphCalendarResponse(AvailabilityStatus, "{}");
                return new GraphCalendarResponse(200, MalformedAvailability
                    ? "{"
                    : ScheduleResponse(Has(request.Body!, Room), WrongIntervalCount));
            }
            if (request.Method == "GET" && Has(request.Path, "/events?"))
            {
                if (CreateCount > 0)
                {
                    PostCreateLookupCount++;
                    if (FailPostCreateLookup) return new GraphCalendarResponse(503, "{}");
                }
                var response = EventExists ? EventList() : "{\"value\":[]}";
                if (DuplicateEvents && EventExists)
                    response = "{\"value\":[" + EventJson() + "," + EventJson() + "]}";
                return new GraphCalendarResponse(200, response);
            }
            if (request.Method == "POST" &&
                request.Path.EndsWith("/calendar/events", StringComparison.Ordinal))
            {
                CreateCount++;
                if (!CreateTimeoutWithoutEvent) EventExists = true;
                OnlineEvent = request.Body!.Contains("\"isOnlineMeeting\":true");
                OfflineEvent = request.Body.Contains("\"type\":\"resource\"");
                if (CreateThenTimeout || CreateTimeoutWithoutEvent) throw new TimeoutException();
                return new GraphCalendarResponse(201,
                    "{\"id\":\"event-synthetic-1\",\"transactionId\":\"" +
                    operationId.ToString("D") + "\"}");
            }
            if (request.Method == "GET" && Has(request.Path, "/events/event-synthetic-1?"))
                return EventExists
                    ? new GraphCalendarResponse(200, WrongReadbackId
                        ? EventJson().Replace("\"id\":\"event-synthetic-1\"",
                            "\"id\":\"event-synthetic-other\"") : EventJson())
                    : new GraphCalendarResponse(404, "{}");
            if (request.Method == "PATCH" &&
                request.Path.EndsWith("/events/event-synthetic-1", StringComparison.Ordinal))
            {
                PatchCount++;
                if (PatchApplies) CandidatePresent = true;
                if (PatchTimeout) throw new TimeoutException();
                return new GraphCalendarResponse(200, EventJson());
            }
            return new GraphCalendarResponse(404, "{}");
        }

        private string ScheduleResponse(bool onsite, bool wrongIntervalCount)
        {
            var intervalCount = wrongIntervalCount ? 16 : 32;
            var taBusy = Busy || BusySchedule == Ta;
            var roomBusy = Busy || BusySchedule == Room;
            var taView = taBusy ? "2" + new string('0', intervalCount - 1) :
                new string('0', intervalCount);
            var roomView = roomBusy ? "2" + new string('0', intervalCount - 1) :
                new string('0', intervalCount);
            var taBusyItem = taBusy
                ? ",{\"start\":{\"dateTime\":\"2026-01-05T09:00:00\",\"timeZone\":\"SE Asia Standard Time\"}," +
                    "\"end\":{\"dateTime\":\"2026-01-05T10:00:00\",\"timeZone\":\"SE Asia Standard Time\"}," +
                    "\"status\":\"busy\"}"
                : "";
            var roomBusyItem = roomBusy
                ? ",{\"start\":{\"dateTime\":\"2026-01-05T09:00:00\",\"timeZone\":\"SE Asia Standard Time\"}," +
                    "\"end\":{\"dateTime\":\"2026-01-05T10:00:00\",\"timeZone\":\"SE Asia Standard Time\"}," +
                    "\"status\":\"busy\"}"
                : "";
            var calendars = new List<string> { ScheduleCalendar(Ta, taView, taBusyItem) };
            if (onsite) calendars.Add(ScheduleCalendar(Room, roomView, roomBusyItem));
            return "{\"value\":[" + string.Join(",", calendars) + "]}";
        }

        private static string ScheduleCalendar(string address, string view, string items) =>
            "{\"scheduleId\":\"" + address + "\",\"availabilityView\":\"" + view +
            "\",\"scheduleItems\":[" + items.TrimStart(',') + "],\"workingHours\":{" +
            "\"timeZone\":{\"name\":\"SE Asia Standard Time\"},\"daysOfWeek\":[\"monday\"," +
            "\"tuesday\",\"wednesday\",\"thursday\",\"friday\"],\"startTime\":\"09:00:00\"," +
            "\"endTime\":\"17:00:00\"}}";

        private string EventList() => "{\"value\":[" + EventJson() + "]}";

        private string EventJson()
        {
            var createRequest = Requests.FirstOrDefault(request => request.Method == "POST" &&
                request.Path.EndsWith("/calendar/events", StringComparison.Ordinal));
            var attendeeValues = new List<string>
            {
                Attendee(Ta, "required", "accepted")
            };
            if (OfflineEvent || createRequest?.Body?.Contains("\"type\":\"resource\"") == true)
                attendeeValues.Add(Attendee(Room, "resource",
                    DeclineRoomAfterPatch && PatchCount > 0 ? "declined" : RoomResponse));
            if (CandidatePresent) attendeeValues.Add(Attendee(Candidate, "required", "notResponded"));
            if (UnexpectedAttendee || UnexpectedAttendeeAfterPatch && PatchCount > 0)
                attendeeValues.Add(Attendee("unexpected@example.invalid", "required", "notResponded"));
            var online = OnlineEvent || createRequest?.Body?.Contains("\"isOnlineMeeting\":true") == true;
            var meeting = online && TeamsJoinUrl != null
                ? ",\"onlineMeeting\":{\"joinUrl\":\"" + TeamsJoinUrl + "\"}"
                : "";
            var zone = TimeZoneInfo.FindSystemTimeZoneById(AvailabilitySettings.TimeZoneId);
            var localStart = TimeZoneInfo.ConvertTimeFromUtc(eventStartUtc, zone);
            var localEnd = TimeZoneInfo.ConvertTimeFromUtc(eventEndUtc, zone);
            var start = (WrongEventTime ? localStart.AddMinutes(15) : localStart)
                .ToString("yyyy-MM-dd'T'HH:mm:ss", System.Globalization.CultureInfo.InvariantCulture);
            var end = localEnd.ToString("yyyy-MM-dd'T'HH:mm:ss",
                System.Globalization.CultureInfo.InvariantCulture);
            return "{\"id\":\"event-synthetic-1\",\"@odata.etag\":" +
                (MissingEntityTag ? "null" : InvalidEntityTag
                    ? "\"W/\\\"event\\r\\nsynthetic\\\"\""
                    : "\"W/\\\"event-synthetic-1\\\"\"") +
                ",\"transactionId\":\"" + operationId.ToString("D") +
                "\",\"start\":{\"dateTime\":\"" + start +
                "\",\"timeZone\":\"SE Asia Standard Time\"},\"end\":{\"dateTime\":\"" + end + "\"," +
                "\"timeZone\":\"SE Asia Standard Time\"}" +
                ",\"attendees\":[" + string.Join(",", attendeeValues) + "],\"isOnlineMeeting\":" +
                online.ToString().ToLowerInvariant() +
                (online ? ",\"onlineMeetingProvider\":\"teamsForBusiness\"" : "") + meeting +
                ",\"singleValueExtendedProperties\":[{\"id\":\"" + propertyId +
                "\",\"value\":\"" + (WrongCorrelation ? Guid.Empty : operationId).ToString("D") + "\"}]}";
        }

        private static string Attendee(string address, string type, string response) =>
            "{\"emailAddress\":{\"address\":\"" + address + "\"},\"type\":\"" + type +
            "\",\"status\":{\"response\":\"" + response + "\"}}";

        private static bool Has(string value, string fragment) =>
            value.IndexOf(fragment, StringComparison.Ordinal) >= 0;
    }
}
