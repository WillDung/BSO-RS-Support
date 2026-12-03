# P0 Book Calendar lifecycle and acceptance plan

**Status:** Design plan only. It adds no implementation, schema, Flow, test, or deployment authorization. The booking lifecycle below extends the existing Slice 2B+ proposals; it is not a second architecture.

## Preparation record and bounded preflight

- **Repository baseline:** branch `copilot/prepare-booking-lifecycle`, clean worktree, HEAD `614d45414d0159a32eb55d928f7af48f4a4bf88c`.
- **Current status at baseline:** Check Calendar has not been accepted and remains fail-closed. Confirm Booking and external calendar operations are disabled. The separate Manual Scheduling path remains available. The Round 1 Booking dialog is read-only context; it does not create, cancel, or reschedule a calendar event.
- **Existing design:** [Integration Design](INTEGRATION_DESIGN.md#p0-slice-2-calendar-availability-and-booking-proposed--architecture-approved) already proposes the 2B booking intent, outcome operations, lifecycle states, event correlation, and recovery model. [Product Decisions](PRODUCT_DECISIONS.md) and [Data Model](DATA_MODEL.md#p0-slice-2-calendar-extensions-proposed--architecture-approved-offline-source-only) keep the wider booking design and its fields at proposal/conditional-approval level.
- **Current operation boundary:** Candidate Core has separate manual schedule, reschedule, and cancellation operations. These record Dataverse scheduling evidence, not an external event. The [booking-context regression](../tests/CandidateConsoleBookingContext.test.cjs) verifies preview-only behavior and disabled booking controls.
- **Bounded change:** this plan is the only requested repository change. It proposes staged work only after Check Calendar acceptance, records dependencies and owner decisions, and defines offline acceptance and release gates. No business or architecture decision is newly made here.
- **Risks:** external calendars cannot participate in a Dataverse transaction; organizer/connector identity and invitation behavior are not established for booking; a timeout may leave an event created without a confirmed response; rollback cannot assume external events are absent. Any stale or ambiguous evidence must stop progression and be reconciled, not guessed.
- **Validation record:** the focused booking-context test passed (2/2); staged `git diff --check` passed; all 5 local Markdown link targets and fragments resolved; the repository secret scanner found no secrets. These checks cover the existing preview-only source and document integrity only; they cannot establish provider connectivity, live acceptance, or tenant readiness.

## Scope and vocabulary

The objective is a future, controlled external Round 1 booking path, following separately accepted Check Calendar. It is not a request to enable booking, change Manual Scheduling, or perform a booking now.

Status labels used throughout:

- **Implemented:** present in repository source or a current local test; not thereby proven deployed or accepted.
- **Approved requirement:** explicit product/architecture rule. Approval of a rule does not authorize implementation or prove runtime behavior.
- **Proposal:** existing Slice 2B+ design, retained for later review and implementation approval.
- **Dependency:** prerequisite evidence, capability, or owner authorization needed before a later gate.
- **Owner decision:** unresolved product or operational choice; this plan does not choose an option.

## Component inventory

| Area | Current status | Boundary to preserve |
|---|---|---|
| Check Calendar | **Implemented locally, not accepted live; fail-closed.** Current state records Draft/OFF workflow, missing runtime proof, and disabled booking controls. | Do not start booking work or claim fresh availability until Check Calendar has passed its own owner-approved acceptance. |
| Round 1 Booking context | **Implemented, read-only.** Displays Candidate/schedule context; Online hides and clears the room field; Offline requires a room; Check Availability and confirm controls are disabled. | It is not a booking workflow, permission check, or external-event record. |
| Manual scheduling | **Implemented as a separate Candidate Core operation.** `RecordManualRound1Schedule` explicitly records that availability was not checked and no Outlook meeting/invitation was created. | Preserve as the explicit fallback. Never label manual scheduling as a confirmed external booking. |
| Candidate Core scheduling operations | **Implemented:** `MarkRound1Scheduled`, `RequestReschedule`, and `CancelRound1` govern Dataverse schedule evidence and Candidate workflow. Existing scheduling evidence does not imply a calendar event. | Do not repurpose these manual operations as a provider transaction or silently weaken the automatic availability gate. |
| `RequestRound1Booking` | **Proposal** in Slice 2B+: persist durable booking intent, operation GUID, and receipt while leaving Candidate unchanged. | Exact API contract, authorization, schema, and lifecycle rules require approval before implementation. |
| `RecordBookingOutcome` | **Proposal** in Slice 2B+: atomically promote schedule/Candidate, write Status History, and receipt after verified external success. | Integration-only caller; requesting BSO remains the business actor in audit history. Must not be inferred from email/Teams success. |
| `RecordCancellationOutcome` | **Proposal** in Slice 2B+: record confirmed external cancellation and corresponding Dataverse outcome. | External cancellation and existing `CancelRound1` are distinct operations. |
| Booking intent, durable receipt, external event ID/correlation, and booking lifecycle fields | **Proposed** Slice 2B+ data/model changes. No new fields are implemented by this plan. | Reuse the proposal and stable naming dictionary; do not create a duplicate journal or parallel state machine. |
| Outlook event, room response, Teams link, and invitation behavior | **Dependencies/proposals**, not proven for booking. | No real provider call or invitation is made as part of this plan. |

## Preconditions and invariants

The following are acceptance gates for a future implementation, not actions authorized now.

### Booking eligibility

1. Re-read and validate the Candidate through the approved server operation. The proposed initial booking must require the valid Candidate workflow state (`Waiting Manual Scheduling`), no conflicting active/proposed schedule, and current expected status/version. A stale selection or changed state fails closed.
2. Verify an active, caller-readable assigned TA and a valid linked LEGO Career. Require a valid HTTPS CV URL under the existing CV validation rules. The LEGO Career lookup is intentionally deferred to the booking boundary; do not treat its absence from Candidate creation as acceptance.
3. Validate interview mode, interval, timezone, duration, and policy limits against the approved booking contract. No values or time policy are invented here.
4. Require the active room/location for Offline/Onsite. Online may omit Location only under the approved D7 conditional design; the exact schema and launch behavior still need owner confirmation before implementation.
5. Require a fresh, complete, trusted Check Calendar result for the selected slot. Immediately before event creation, recheck the selected slot for the full interval: TA must be free Online; TA and room resource must be free Offline. Unknown, stale, failed, conflicting, missing, tentative, or duplicate provider evidence is not free.
6. Bind the recheck to the same Candidate, TA, room/mode, interval, query, and booking intent. Any change invalidates prior evidence and requires a fresh check.

### Identity and attendees

- **Approved participant rule:** Candidate and TA are required attendees; for Offline, the room is a required resource attendee. Online availability is TA-only; Offline availability checks TA plus room.
- **Approved optional participation:** BSO may participate but is not mandatory and does not determine the Free/Busy intersection. Do not equate the BSO business actor, Dataverse requester, result writer, Outlook connection owner, or organizer.
- **Dependency / owner decision:** confirm the effective Outlook connector and organizer identity for the booking flow, its mailbox permissions, and how the organizer is represented. Existing Check Calendar identity direction is not proof of booking authority or identity.
- **Invitation timing proposal:** the existing 2B+ proposal creates the event with internal participants first, then adds the Candidate only after room acceptance (and after an Online Teams link is available in 2C). Confirm intended invitation semantics and exact notification behavior before implementation. No separate recruitment email is implied by an event or successful Flow run.

## Proposed lifecycle and transaction boundary

Retain the existing Slice 2B+ architecture and make each external action reconcilable:

1. **Prepare (Dataverse, atomic):** `RequestRound1Booking` checks eligibility and expected state/version, then persists one booking intent, its stable booking GUID/correlation, and durable receipt. Candidate remains unchanged. A duplicate exact request replays the same intent; same key with changed action/fingerprint/version or Candidate conflicts.
2. **Recheck (provider, read-only):** obtain fresh availability immediately before create. If no longer available, mark intent failed through the approved outcome/journal contract; do not promote Candidate or silently select another slot.
3. **Create and correlate (external):** use the booking GUID for the proposed provider correlation/transaction ID and extended property. Look up by that correlation before create. Never blindly repeat a create after timeout, lost response, or other ambiguous result.
4. **Resource acceptance:** preserve the existing proposal's room-acceptance gate. A decline, missing response, or unresolved resource state prevents Candidate invitation and Candidate transition. If a meeting already exists, attempt only the explicitly approved compensation; verify cancellation, otherwise retain a reconciliation-required state.
5. **Online meeting readiness:** for Online, a Teams link must be verified before an outcome that depends on it. Teams success or a link alone does not advance Candidate. A missing/uncertain link follows bounded readback/reconciliation or compensation; no invitation or transition may assume it exists.
6. **Candidate invitation:** only after required resources and mode-specific prerequisites are verified, and only according to the owner-approved invitation semantics. Invitation delivery uncertainty is not success and is not authority to change Candidate.
7. **Confirm (Dataverse, atomic):** after external success is confirmed and the required identifiers/evidence are read back, invoke the approved state-changing outcome (proposed `RecordBookingOutcome`). In one Dataverse transaction, persist booking/schedule evidence, move Candidate to Round 1 Scheduled, append Status History with the requesting BSO as actor, and write the operation receipt. If this operation fails, Candidate remains unchanged.
8. **Reconcile:** for an ambiguous external or Dataverse outcome, query by immutable booking correlation and read the durable intent/receipt. Resolve to confirmed, failed, compensating, or operator reconciliation only from verified evidence. No blind retry or inferred state transition.

Proposed lifecycle labels from Slice 2B+ are `Requested`, `InProgress`, `ExternalCreated`, `Confirmed`, `Failed`, `Indeterminate`, `Compensating`, `ReconciliationRequired`, `CancelRequested`, `CancelConfirmed`, and `CancelIndeterminate`. Exact stored states, legal transitions, terminal states, timeouts, ownership, retention, and operator actions require a reviewed API/schema contract; this plan does not add or redefine them.

### Candidate state and manual scheduling

- Candidate remains unchanged while intent is pending, availability is stale/unavailable, external creation is failed or indeterminate, room/Teams requirements are unresolved, compensation is underway, or Dataverse confirmation has not committed.
- Only confirmed external success **and** the approved atomic booking outcome can move Candidate to Round 1 Scheduled. Email/invitation/Teams success, a Flow run status, an external event by itself, or a manual schedule row cannot substitute.
- Manual Scheduling is explicitly labeled “availability not checked”; it does not create an Outlook event or invitation and remains a separate path. The unresolved manual/external switch must not be implemented by silently changing this path or by treating it as equivalent to external booking.

## Cancellation and rescheduling

Existing Candidate Core `CancelRound1` and `RequestReschedule` mutate Dataverse schedule evidence and Candidate state; they are not external event cancellation/rescheduling. The proposed external flow must coordinate provider and Dataverse effects without conflating them.

- **External cancellation proposal:** persist a cancellation intent/correlation, cancel as the confirmed organizer, then verify event cancellation (or verified absence). Only then may proposed `RecordCancellationOutcome` atomically update schedule/Candidate/history/receipt. Until confirmation, Candidate remains unchanged. Preserve external event ID and cancellation evidence.
- **External reschedule proposal:** follow the canonical workflow's re-contact step (Round 1 Scheduled to Need Call Candidate) before replacement booking. Reconcile/cancel the prior event, preserve its event ID and mark the prior schedule Superseded only through an approved operation; then create a new booking under a new idempotency key. A failed replacement must not erase the old event or fabricate a new schedule.
- **Partial cancellation/reschedule:** if provider cancellation is uncertain, do not create a replacement and do not claim the old slot is released. Read back the external event/cancellation status, retry only under an approved idempotent rule, or require operator reconciliation.
- **Manual path:** current `CancelRound1`/`RequestReschedule` remain available only according to their existing contract and do not assert external cancellation. Confirm how the switch exposes these choices before enabling either external operation.

## Failure and recovery matrix

All rows are proposed acceptance behavior. Exact provider codes, persisted state mapping, retry budgets, alerts, and operator ownership depend on approved contracts.

| Failure / uncertainty | Required safe outcome | Retry / reconciliation boundary |
|---|---|---|
| Candidate status, Linked Career, CV URL, TA, or required room invalid/inactive | Reject before intent or event; Candidate unchanged; sanitized reason | Correct authoritative data and start a fresh operation; no bypass |
| Candidate/version, mode, interval, or references changed after query | Invalidate selected-slot result; no event | Re-read and obtain fresh availability |
| TA/room busy, unknown, stale, missing, tentative, conflicting, or query timeout at recheck | Do not create; Candidate unchanged; mark intent failed/indeterminate only through approved journal contract | Fresh Check Calendar query; never interpret unknown as free |
| Provider authentication/permission failure or missing mailbox/resource | No create; safe failure state, alert the designated operator | No automatic retry until identity/reference repair and verified read-only preflight |
| Provider throttling or transient query failure | Do not weaken fail-closed semantics | Only bounded retry honoring provider guidance for safe read operations |
| Create returns confirmed rejection | Candidate unchanged; record safe failure without raw payload | Retry only with a new approved attempt after correcting cause |
| Create times out, connection drops, or response is ambiguous | Mark/retain Indeterminate; do not resend create | Lookup using stable booking GUID/event correlation. Retry only after verified absence, under the approved policy |
| Duplicate request/replay | Exact idempotent replay returns same durable intent/result; changed fingerprint conflicts | Receipt is the authority; no second event |
| Concurrent create requests or version conflict | One intent may proceed; conflicting request fails without second event | Re-read intent/Candidate and reconcile the winning correlation |
| Room declines or no room response after event creation | Do not add Candidate or confirm Candidate transition | Approved compensating cancellation and readback; unclear cancellation requires operator reconciliation |
| Online Teams link missing or uncertain | Do not invite Candidate or confirm booking if link is required | Bounded read-only verification; otherwise compensate/reconcile, never infer from Flow success |
| Candidate invitation outcome is uncertain | Do not claim sent/delivered or transition on invitation alone | Reconcile using approved immutable event/provider evidence; no blind duplicate invitation |
| Dataverse external-ID/intent persistence fails after event creation | Candidate unchanged; external event is not assumed absent | Reconcile by booking GUID. Bounded idempotent Dataverse persistence retry only after readback; do not auto-cancel solely because persistence failed |
| `RecordBookingOutcome` fails or acknowledgement is lost | Do not report Candidate scheduled without readback | Read Candidate, schedule, intent, and receipt by correlation; exact receipt replay only after outcome is understood |
| Compensation/cancel fails or is ambiguous | Keep Candidate unchanged; preserve event/intent identifiers and mark reconciliation required | Read event and `isCancelled`/equivalent; operator intervention if unresolved |
| External cancel or reschedule partially succeeds | Do not create replacement or report cancellation until old event state is verified | Reconcile old correlation first; preserve old event identifiers and history |
| Diagnostics or logs risk personal data/credentials | Suppress payloads and secrets; emit fixed safe codes/correlation only | Privacy review and sanitized test evidence; never log CV URL, email, tokens, or raw provider response |

## Dependencies and owner decisions

### Dependencies before an implementation PR

1. Separate owner acceptance of Check Calendar using synthetic TA/room data, verified effective connector identities, trusted result handoff, and explicit fail-closed/readback results. The latest [Current State](CURRENT_STATE.md) says this gate is not met; do not infer acceptance from local tests or prior provisioning reports.
2. Approved Slice 2B API and Dataverse design: intent/receipt durability, schema fields, operation authorization, row-version/concurrency rules, correlation uniqueness, permitted state transitions, retention/audit, and error contracts.
3. Verified booking connector/organizer identity and least-privilege permissions, distinct from BSO requester/business actor and Dataverse result writer.
4. Agreed reference-data source/validation for active TA, room/resource mailbox, linked LEGO Career, and CV URL, plus provider lookup and external-event correlation/readback capability.
5. Synthetic deterministic acceptance fixtures for busy/free, room acceptance/decline, timeout-after-create, cancellation, and Teams readiness. No real candidate, mailbox, CV, event, tenant identifier, or connector URL belongs in this repository.
6. Operational ownership for alerts, reconciliation queue/runbook, retry limits, incident response, audit/privacy, retention, and external event recovery.
7. Explicit approval for each separately scoped implementation/deployment stage. No environment access, Flow activation, or provider call is implied by this plan.

### Required owner decisions (remain open unless explicitly cited)

| Decision | Existing evidence | Decision still required before enablement |
|---|---|---|
| Manual vs external scheduling switch | Slice 2B identifies the switch as a decision; Manual Scheduling is a separate implemented fallback. | Choose availability, UX labeling, eligibility, fallback behavior, and whether both paths are exposed at launch. No silent mode switch. |
| Location requiredness | D7 conditionally approves optional Location for Online in 2B and requires it for Offline; existing manual schedule operation still requires Location. | Confirm exact schema/API/UI behavior and launch rule, including how existing schedules and manual fallback remain valid. |
| Connector and organizer | Existing Check Calendar has distinct requester/result-writer/connection-owner roles; it does not establish booking organizer authority. | Name/approve the effective booking connector and organizer model, mailbox permissions, and how the organizer is distinguished from the BSO business actor. Do not silently impersonate. |
| Invitation semantics | Existing 2B+ proposal uses the calendar invitation rather than a separate recruitment email by default and delays Candidate addition until internal/resource readiness. | Approve whether Candidate/TA/room notifications are sent, when they are sent, what “confirmed” means, and whether any separate email is in scope. |
| Room acceptance | Approved participant rule requires room resource Offline; existing 2B proposal waits for room acceptance before adding Candidate. | Confirm acceptance timeout, decline/no-response handling, compensation, and whether this is required for launch. |
| Teams link | Existing 2B+ proposal makes a verified Teams link a prerequisite to Online outcome in 2C. | Confirm Teams inclusion, creation/verification timing, and rollback behavior for initial launch. |
| Initial launch scope | Product Decisions leaves Calendar/free-busy, Rooms, Teams, and email launch dispositions open. | Select enabled modes, participant/resource behavior, volume, rollout cohort, support owner, and explicitly excluded features. |
| Reschedule/cancel policy | Existing design proposes external cancel and rebook after re-contact; current Core actions are Dataverse-only. | Confirm end-user semantics, cancellation authority, re-contact requirement, timing, and operational handling of partial outcomes. |

## Proposed test and acceptance plan

All tests below are future, offline/synthetic or separately authorized owner acceptance. None is claimed to exist or pass for external booking today.

### Offline source and contract tests

- **Eligibility:** valid/invalid Candidate status; stale version; active/inactive/missing TA and room; valid/missing/malformed Linked Career and CV URL; mode/location rules.
- **Availability binding:** exact Candidate/TA/room/mode/interval/query correlation; expiry and recheck immediately before create; stale, incomplete, duplicate, unknown, tentative, failed and conflicting evidence all deny.
- **Identity/attendees:** required Candidate and TA, required Offline room resource, optional BSO; Online TA-only Free/Busy; no fixed-owner impersonation or business-actor substitution.
- **State invariants:** intent/receipt transaction leaves Candidate unchanged; only confirmed provider outcome plus approved atomic operation changes status; Teams/email alone never changes it; manual schedule remains distinguishable.
- **Idempotency/concurrency:** exact duplicate replay, duplicate request after timeout, changed payload/key conflict, concurrent intent, row-version conflict, and no duplicate provider event.
- **Ambiguous create:** timeout before/after provider creation, lost response, provider lookup unavailable, event found by correlation, verified absence, and no blind create retry.
- **Room/Teams/invitation:** accept/decline/no-response; missing/late Teams link; candidate not added before readiness; invitation timeout/duplicate prevention.
- **Dataverse failures:** intent/receipt/outcome persistence failure before and after external create; rollback of Dataverse transaction; event remains discoverable; no Candidate transition until durable confirmed outcome.
- **Cancel/reschedule/compensation:** provider confirms cancellation, event missing/already cancelled, timeout and ambiguous cancel, compensation failure, old-event preservation, replacement only after old event reconciliation and required re-contact.
- **Privacy/audit:** fixed safe diagnostics and correlation; no CV, Candidate PII, email addresses, credentials, raw provider payload, or sensitive identifiers in logs/fixtures; Status History actor and operation receipt are correct.

### Controlled synthetic acceptance gates

Only after explicit approval and all dependencies are met:

1. Verify exact source/package/resource versions, feature-off state, approved identities, synthetic Candidate/reference fixtures, and rollback artifacts using read-only checks first.
2. Complete Check Calendar acceptance independently; verify display-only availability has no Candidate/Schedule/History/Receipt mutation.
3. Test one synthetic Online booking and one synthetic Offline booking in separate approved runs. Verify fresh recheck, exact attendee/resource semantics, external correlation/event readback, durable intent/receipt, and unchanged Candidate until the atomic outcome succeeds.
4. Inject one controlled ambiguous create and one persistence failure using an approved synthetic method; prove no blind duplicate event, no false Candidate transition, and successful read-only reconciliation.
5. Exercise cancellation/reschedule only after their separate owner-approved gates. Confirm no replacement is made until old-event state and re-contact rules are satisfied.
6. Verify sanitized audit/diagnostics, operator alert/reconciliation ownership, invitation semantics, and feature-off restoration. Owner acceptance must cite exact synthetic evidence and remain distinct from implementation tests.

**Acceptance is not** a successful build, unit test, Flow run, event creation, email/Teams result, or local source review alone. It requires correlated external readback plus durable Dataverse evidence, correct Candidate/history/receipt behavior, and explicit owner acceptance for the approved scope.

## Release, rollback, and incremental PR boundaries

### Gates

- **Before code PRs:** Check Calendar accepted; owner decisions above recorded; contract/schema/security/identity review approved; synthetic test design and rollback/reconciliation owners assigned.
- **Before any deployment:** separate explicit deployment authorization, exact-target read-only preflight, verified package/resource hashes, least-privilege identity proof, feature-off state, isolated synthetic data, and documented restore artifacts. This plan authorizes none of these actions.
- **Before enabling booking:** complete offline gates and controlled synthetic acceptance; reconcile all intents/events; verify audit, privacy, monitoring, alerts, rate-limit and timeout behavior; obtain owner go/no-go for specific modes and invitation semantics.
- **Ongoing release gate:** retain Manual Scheduling as a separately labeled path; fail closed on missing policy, stale evidence, identity drift, unsupported states, or unverified provider/Dataverse outcomes.

### Rollback and recovery

- First stop new external requests by returning the feature switch to the approved disabled state; do not disable or weaken Candidate Core guards.
- Preserve durable intents, receipts, external event IDs/correlations, cancellation evidence, History, and audit records. Reconcile every in-flight/indeterminate operation before any schema/package rollback.
- Do not delete external events or Dataverse evidence as a generic rollback. Cancel only through the approved organizer and cancellation flow, then verify. Unresolved event state goes to the named operator.
- Restore the previously approved code/configuration only using a separately authorized, version-pinned rollback. Ensure the UI returns to Manual Scheduling without presenting old external events as absent.
- Keep ATSugg intact until migration acceptance and cutover approval. No data migration or cutover is part of booking release.

### Incremental PR boundaries

1. **PR 0 — prerequisites and decisions:** record Check Calendar acceptance evidence, owner decisions, exact approved booking scope, and updated API/data contract. No live calls.
2. **PR 1 — durable intent contract:** Candidate Core request/outcome/cancellation contracts, transaction/receipt/state model, authorization, schema and offline tests only. Candidate must remain unchanged on intent.
3. **PR 2 — external booking adapter:** isolated provider orchestration, correlation lookup-before-create, bounded safe reads, timeout/ambiguity handling, feature-off by default, and synthetic tests. No production enablement.
4. **PR 3 — room/Teams/invitation sequencing:** only after explicit decision on resource acceptance, Teams, and invitations; add failure/compensation coverage without changing prior accepted contracts.
5. **PR 4 — cancellation/reschedule and reconciliation:** distinct external operations and operator workflow, idempotency, privacy/audit, and partial-failure tests.
6. **PR 5 — separately authorized controlled acceptance/release:** versioned artifacts, synthetic environment gates, owner evidence, rollout and rollback. This is not authorized by this design plan.

Each PR must state its scope, prerequisites, changed contracts/components, offline evidence, unresolved decisions, and explicit non-claims. Do not bundle unrelated schema, security-role, identity, migration, Flow activation, or launch changes.

## Preparation validation record

This record covers only the creation of this design document from the baseline above. It is not Book Calendar, Check Calendar, provider, or tenant acceptance.

| Check | Exact command | Result |
|---|---|---|
| Booking-context regression | `node --test /home/runner/work/BSO-RS-Support/BSO-RS-Support/tests/CandidateConsoleBookingContext.test.cjs` | PASS: 2 tests, 0 failures. This verifies preview-only behavior, not external booking. |
| Whitespace/error check | `git -C /home/runner/work/BSO-RS-Support/BSO-RS-Support diff --cached --check` | PASS: no whitespace errors. |
| Relative Markdown links in this file | Focused local path and heading-fragment validation | PASS: all 5 local Markdown links resolved. This is a one-off document check, not an existing test suite. |
| Scope/privacy review | `git -C /home/runner/work/BSO-RS-Support/BSO-RS-Support status --short`; `git -C /home/runner/work/BSO-RS-Support/BSO-RS-Support diff --cached --stat`; repository secret scanner on `docs/P0_BOOK_CALENDAR_LIFECYCLE_PLAN.md` | PASS: one new file, 209 insertions; no secrets detected. |

**Limitations:** no live environment, Dataverse, PAC, Flow, Outlook/Graph, candidate data, mailbox, event, invitation, or connection was accessed. The focused regression covers the existing preview-only dialog, not the proposed booking lifecycle. Offline tests and document validation cannot establish Check Calendar acceptance, organizer/connector readiness, external event semantics, or owner approval.
