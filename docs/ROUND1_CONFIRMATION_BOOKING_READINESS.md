# Round 1 Confirm schedule — booking readiness (read-only investigation, 2026-12-13)

Scope: Issue #64 comment 7672367150, section C. **Investigation only.** No write, invitation, flag change, API
visibility change or registration was performed; `manualActionEnabled` stays `false` and the Custom Page Confirm button
stays disabled. Rules: [MASTER_PRODUCTION_RULES.md](../MASTER_PRODUCTION_RULES.md); current status:
[CURRENT_STATE.md](CURRENT_STATE.md).

## 1. Why Confirm is disabled (current implementation)

| Evidence | Finding |
| --- | --- |
| [ManualConfirm.OnSelect.fx](../solutions/CandidateConsole/CustomPageSource/ManualConfirm.OnSelect.fx) | Unattached binding candidate. It calls `Environment.os_sr_cact({ ActionType: "RecordManualRound1Schedule", ... })`, is Onsite-only and is gated by `SchedulingBindings.manualActionEnabled`. |
| Live Web API `$metadata` (VN LMV IT, read with the CLI identity, 2026-12-13) | The only public custom action with the `os_sr_` prefix is `os_sr_avq_complete`. **`os_sr_cact` is absent** because it is a private API. Power Fx `Environment.<action>` needs discoverable metadata, so the formula cannot bind. |
| [Custom Page README](../solutions/CandidateConsole/CustomPageSource/README.md#manual-confirmation-concrete-platform-blocker) | The server isolation contract requires `os_sr_cact` to stay private. A prior approved visibility experiment was rolled back after `SYNTHETIC_API_CONTRACT_REJECTED`. Do not weaken the guard. |
| Live `$metadata` for `os_sr_intv` | No interview-mode column. Online cannot be persisted as Online in the schedule table. |
| [candidate-console.js](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console.js) `createScheduleThroughCore` | Console blocks Online: "Online scheduling is disabled until its data-model and authorized booking contracts are approved." |

## 2. Supported paths today

| Mode | Dataverse schedule record | Outlook event / invitation |
| --- | --- | --- |
| Onsite | Existing Console manual editor → same-origin `POST /api/data/v9.2/os_sr_cact` → `RecordManualRound1Schedule` (Candidate Core). Audited and idempotent. | **None.** Result text states "No Outlook event or invitation was created." |
| Online | **Not supported.** `RecordManualRound1Schedule` requires a real active `LocationId` (`INVALID_SCHEDULE_REFERENCE` for `Guid.Empty`) and the data model has no mode column. | **None.** |

`RecordManualRound1Schedule` ([Operation.cs](../solutions/CandidateCore/Operation.cs),
[DataversePlugin.cs](../solutions/CandidateCore/DataversePlugin.cs)): input `CandidateId`, `ExpectedStatus`
(Waiting Manual Scheduling `100010002`), `CorrelationId`, `InterviewerId`, `LocationId`, `StartAt`, `EndAt` (UTC, future,
same ICT date), `Notes`. In one transaction it creates the active schedule, moves the Candidate to Round 1 Scheduled
(`100010003`), writes the Status History (reason: "Manual Scheduling - availability not checked") and the Operation
Receipt. A repeat with the same correlation and fingerprint returns `DuplicateReplay`. It does **not** consult Free/Busy.

The automatic `MarkRound1Scheduled` path demands fresh server-provider validation. The provider's `IsOperational` is
always `false`, so it fails closed (see [CURRENT_STATE.md](CURRENT_STATE.md)).

## 3. Outlook calendar booking (source only, not deployed)

- [CalendarBookingCoordinator.cs](../solutions/AvailabilityQuery/CalendarBookingCoordinator.cs),
  [GraphCalendarBookingAdapter.cs](../solutions/AvailabilityQuery/GraphCalendarBookingAdapter.cs) and
  [CandidateCoreCalendarBookingLifecycle.cs](../solutions/AvailabilityQuery/CandidateCoreCalendarBookingLifecycle.cs)
  implement create-with-`transactionId`, correlation lookup after unknown outcomes, ID-bound readback and
  `Indeterminate` handling. They run only with injected synthetic transport.
- [BookingRuntime](../solutions/CandidateCore/BookingRuntime) defines `os_sr_bkcmd` / `RequestRound1Booking`, work-item,
  reservation, lock and evidence-proof tables (`os_sr_bkw`, `os_sr_bkrs`, `os_sr_bklk`, `os_sr_bke`) and a schedule
  binding that needs `os_sr_intv_mod`, `_idem`, `_bkhsh`, `_scop`, `_careid`. **None of those tables or columns exist in
  the live `$metadata`**, and the booking plug-in type is unregistered.
- A Dataverse schedule record and an Outlook event are separate outcomes. The existing manual path records only the
  former. Event creation and invitation delivery need the Graph write transport, a distinct least-privilege writer
  identity and a trusted server boundary, none of which exist.

## 4. Prepared confirmation design (proposal; not implemented)

1. **Fresh revalidation.** At click time re-run the Bridge for the exact TA, Room, date and mode. Require the same
   `requestId`, a single verified Common Free window containing the selection, and an unexpired result. This is a
   page-level advisory check; server enforcement requires the provider to become operational.
2. **Duplicate protection.** One `CorrelationId` (GUID) per attempt; never retry after dispatch. `DuplicateReplay` is an
   accepted outcome. Disable Confirm while `varSaving` or `varReconcileRequired`.
3. **Invocation.** The business operation `RecordManualRound1Schedule` only; no `Patch`, no fixed-owner Flow, no
   client-supplied actor.
4. **Persisted verification.** Refresh Candidate and schedules; require status `100010003`, exactly one active Round 1
   schedule and equal TA, Room, start, end and notes (as in the Console and the formula candidate).
5. **Reconciliation.** Any mismatch or uncertain dispatch sets `varReconcileRequired`; reconcile Schedule, Status History
   and Receipt by correlation before any retry.
6. **Messaging.** "Schedule recorded in ATSugg. No Outlook event or invitation was created."

## 5. Historical write-test blocker (resolved) and Outlook release scope (2026-12-13)

- **Historical write-test blocker (resolved by the scoped route and restoration documented below):** with the released Console, **Schedule Round 1** opens the Custom Page
  in NORMAL mode (`showSchedulingPanel` -> `openSchedulingCustomPage`), and the page's Confirm is intentionally unbound. The inline manual
  editor (`saveNormalRound1Schedule` -> `RecordManualRound1Schedule`) is not reachable. Eligible synthetic Candidates exist
  (read-only list: two in Waiting Manual Scheduling). Narrowest unblock options, each needing an owner decision: (a) a Console
  release exposing the existing manual editor only for synthetic Candidates (a Console change, not a bypass); or (b) the
  guard-compatible Custom Page binding from dependency 1. Do not call `os_sr_cact` from the browser console.
- **Outlook release scope (plan; nothing built or deployed):** (1) caller-scoped binding for `os_sr_bkcmd` /
  `RequestRound1Booking` (Online = TA only, no room; Onsite = TA + room); (2) trusted server revalidation before create;
  (3) a distinct least-privilege Graph writer identity (`Calendars.ReadWrite` scoped to the TA/room mailboxes) with the
  create-by-`transactionId` and correlation-lookup behavior already in `CalendarBookingCoordinator`; (4) schema: booking
  tables (`os_sr_bkw`, `os_sr_bkrs`, `os_sr_bklk`, `os_sr_bke`) and `os_sr_intv` columns (`_mod`, `_idem`, `_bkhsh`, `_scop`,
  `_careid`); (5) package registration of the booking plug-in types, disabled by default; (6) bounded acceptance: one
  synthetic Candidate, one TA, one slot, event created then cancelled, invitations to test mailboxes only. External booking stays
  disabled until each step is separately approved.

## 6. Remaining dependencies and the narrow authorization needed

| # | Dependency | State |
| --- | --- | --- |
| 1 | A guard-compatible, discoverable action binding for the Custom Page, **or** a supported hand-off to the existing Console confirm flow | Open decision. Making `os_sr_cact` public conflicts with the synthetic isolation guard; an in-page binding needs an approved, separately designed public wrapper. |
| 2 | Online persistence contract (mode column, allowed `LocationId` semantics) | Product decision D7 already allows ONLINE without Location in Slice 2B, with Location required for ONSITE and legacy manual. Exact schema values/export and deployment remain unapproved and unprovisioned. |
| 3 | Server-trusted availability revalidation (`IsOperational`, trusted result hand-off, distinct result-writer identity) | Not available; see strict-v3 notes in [CURRENT_STATE.md](CURRENT_STATE.md). |
| 4 | Outlook event creation and invitations: Graph write transport, organizer/writer identity, booking tables and plug-in registration | Not deployed; needs a separate security approval. |

The single controlled manual-write authorization in comments 7673299033 and 7673633973 was consumed successfully (see evidence below). Do not repeat that test or republish the temporary route. Remaining work is source-only BookingRuntime integration and preparation of exact schema, identity, transport and deployment inputs under the existing owner direction; do not activate external booking yet.


## Controlled RecordManualRound1Schedule test — EXECUTED (2026-12-13, Issue #64 comments 7673299033 / 7673633973)

One synthetic Onsite transaction was dispatched once through the existing Console manual editor and save path; `os_sr_cact` stayed private, no Core/Bridge/permission change, no retry, no Outlook event or invitation.

- **Route:** the published Console JS (backup SHA-256 prefix `A85AE4B1710C`, HTML `6A583CA135A5`, kept privately) was temporarily replaced by a one-condition variant that let **Schedule Round 1** open the existing manual editor only for one privately approved synthetic Candidate that also passed the existing synthetic-marker check. The HTML cache pin (`?v=`) required a browser cache clear to load it. The original JS bytes were restored and read back (`A85AE4B1710C`, 261,749 bytes).
- **Result (read back with the owner session):** Candidate moved Waiting Manual Scheduling -> Round 1 Scheduled; exactly one Round 1 schedule (status Active/Proposed value `100000001`, 30 minutes, ICT 14:00-14:30 on 2026-12-16, expected TA and `[DEV]` Location, note intact); one Status History (`RecordManualRound1Schedule`, "availability not checked, no Outlook meeting or invitation") and one Operation Receipt share the same correlation ID.
- **Restore check:** after the restore and a cache clear, **Schedule Round 1** for another synthetic Candidate opens the V2.1b Custom Page.
- **Note:** the operator CLI identity cannot read these owner-scoped rows (0 schedules, no History/Receipt); only the owner Console session can verify them.

## Technical Lead next implementation boundary

The manual transaction is qualified for the owner-controlled synthetic Onsite case only, not server-verified availability or Outlook booking. Preserve V2.1b, the existing private API and historical manual records. Reuse the existing `os_sr_bkcmd` composition, booking coordinator and combined-source manifest. `DispatcherDataverseComposition.VerifyForMutation` currently throws `BOOKING_PROVIDER_PROVENANCE_UNAVAILABLE`; `ApiBookingComposition` requires a server-owned scope resolver and distinct, configured actor/writer identity. The reservation composition also requires every competing scheduling path to share its boundary or be disabled; manual success does not satisfy that requirement. Implement and test these concrete source seams with injected synthetic dependencies; do not invent production identifiers or Choice values, substitute advisory browser evidence for trusted revalidation, or treat the non-importable candidate bundle as a deployed solution. Existing Windows SDK runner evidence must be distinguished from current combined-source test results. Second-BSO UAT is still pending.

## Booking provider-mutation provenance seam (source only, 2026-12-13)

`DataverseBookingReservationComposition.VerifyForMutation` no longer hard-fails unconditionally. It now requires an explicit
`BookingMutationProvenance` (worker identity policy, work reference policy, work-item server policy and settings) and
otherwise still throws `BOOKING_PROVIDER_PROVENANCE_UNAVAILABLE` (default remains fail closed). With it supplied, it requires the
shared reservation boundary, reloads the persisted intent/receipt binding (`PersistedBookingBinding.Load`) with the worker policy,
verifies the persisted work item against that binding and the server-resolved reference digest (`BookingWorkBinding.Require`, shared with
`VerifyExisting`), then re-verifies the reservation with the worker policy. A non-actor initiator is accepted only through the supplied
worker policy, for the exact persisted actor, operation and candidate. No production worker policy, scope resolver, signing key, schema,
registration or live Graph write exists; the private Candidate Core API is untouched.

- **Current offline evidence:** `dotnet run --project tests/RuntimeMutationProvenance/RuntimeMutationProvenance.Tests.csproj` -> 9 assertions
  (default fail-closed, actor path, trusted worker with exact binding, untrusted worker, wrong operation/candidate, resolver failure,
  reference drift, tampered intent version). Re-run after the change: `RuntimeCombined` 26, `RuntimeWorkerComposition` 20,
  `RuntimeApiComposition` 27 assertions passed (synthetic fakes, not Dataverse integration).
- **Not run / pre-existing:** `tests/RuntimeSnapshot` does not compile at this baseline (`TestAvailabilityGrid` uses
  `Round1AvailabilityResult.Intervals`, which no longer exists); its fixture classes moved to `SnapshotSupport.cs` so the new
  project can reuse them. Historical runs of that project are not current evidence.
- **Remaining gaps:** production worker identity policy and settings, server-owned scope resolver for `ApiBookingComposition`,
  shared reservation boundary covering competing manual scheduling, importable solution metadata with resolved Choice values, writer settings.

## Booking API scope validation (2026-12-14)

Issue #64, local changes against `0e446e7`. [ServerBookingApiScopeResolver](../solutions/AvailabilityQuery/BookingRuntime/ApiBookingComposition.cs)
loads server evidence on each authorization after the existing caller role, Candidate read and write-access checks.
It requires an exact organization, initiating actor, Candidate and row version match and a nonempty scope.
Missing, stale or failed lookups yield `BOOKING_AUTHORIZATION_REQUIRED`. An absent resolver still disables composition.
[DataverseBookingScopeLoader](../solutions/AvailabilityQuery/BookingRuntime/ApiBookingComposition.cs) requires a server-approved organization, actor, Candidate and scope binding for the invocation. It rereads the Candidate version through the caller service. Only synthetic hosts supply these settings here.

[BookingWorkerBinding and SharedSchedulingBoundary](../solutions/CandidateCore/BookingRuntime/DispatcherDataverseComposition.cs) check the authenticated worker against persisted work and gate the existing manual and booking stores on shared enrollment, backfill, key activation and transaction isolation evidence. Both stores lock Candidate/Round and resources before checking overlaps. Synthetic races exercised both commit orders and retained claims after an uncertain outcome. Existing public entry points and provider gates are unchanged.

The [offline metadata planner](../solutions/BookingRuntimeMetadata/plan.cjs) selects source dependencies from the proposal, adds the cancellation proof timestamp and leaves booking-only Interview columns optional for existing manual rows. This is a proposed delta for review. Target comparison, Choice integers, date behaviors, registrations, identity settings and shared lock/backfill verification remain open.

Focused synthetic results against the local changes follow. Run each .NET project with `dotnet run --project tests/<suite>/<suite>.Tests.csproj --no-restore` after local dependency restore.

| Suite | Passed assertions |
| --- | ---: |
| RuntimeApiComposition | 43 |
| RuntimeCombined | 27 |
| RuntimeMutationProvenance | 26 |
| RuntimeDispatcher | 201 |
| RuntimeReservation | 89 |
| RuntimeStage2Core | 11 |
| RuntimeStage2Combined | 43 including RuntimeCombined |

`node --test tests/RuntimeRelease/metadata.test.cjs` passed both tests. No worker/provider end-to-end run or live change occurred.
The earlier snapshot compilation issue was resolved separately at `0e446e7` (16 assertions reported by the owner).
