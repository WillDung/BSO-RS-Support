# Current State

## Protected writer candidate (2026-12-18, disabled)

[Core 1.0.26](../automation/Round1Booking/README.md) adds an explicit trusted administrator option. The target Availability steps already name the same administrator as result writer. Embedded connection eligibility and this overlap require review. No binding, deployment or activation.

## Confirm Booking preflight (2026-12-16, disabled)

[Core 1.0.25 and manual Career source](../automation/Round1Booking/README.md) are under review. Production still runs Core 1.0.16. Both BSOs lack direct Candidate and Interview write privileges. 1.0.24 used those privileges for persistence. The revision keeps authenticated reference reads and uses the existing authorized Core transaction pattern. Dedicated writer binding, protected manual maintenance, deployment and separate acceptance are outstanding. The accepted organizer-only pilot must not be repeated.

## Booking runtime binding (2026-12-15, disabled)

[Core 1.0.23 and the Flow candidate](../automation/Round1Booking/README.md) wire default caller-scoped hosts and shared manual reservations. Production remains on packaged Core 1.0.16 and AVQ 1.0.3. Independent evidence, linked Career, settings, schema, per-invoker write capability and live transaction acceptance remain unavailable or unverified. The synthetic public-host tests do not establish production readiness.

## Round 1 Booking Flow (2026-12-14, offline only)

The [owner decision](PRODUCT_DECISIONS.md#round-1-booking-via-power-automate-owner-direction-2026-12-14) supersedes the worker rollout priority below. [Flow, Confirm and Core 1.0.22](../automation/Round1Booking/README.md) are disabled candidates. Trusted server evidence, connection identity, metadata, shared manual enrollment and live acceptance remain open. No change to published functionality.

## Booking scope, worker identity and scheduling reservations (2026-12-14, offline only)

The [booking source update](ROUND1_CONFIRMATION_BOOKING_READINESS.md#booking-api-scope-validation-2026-12-14) adds a caller-scoped Dataverse loader, worker checks, a shared scheduling policy and an offline metadata comparison tool. Synthetic tests covered conflicting manual and automatic transactions. Booking remains disabled. Production bindings, target metadata and live transaction isolation remain unverified. Second-BSO UAT remains pending.

## Scheduling Assistant V2.1b — PUBLISHED and live-verified in VN LMV IT `srapp` (2026-12-13)

Owner approval: Issue #64 comment 7673299033 (baseline `af9ae95`). The Custom Page was republished from Studio (no Console,
Bridge, connection, role or `manualActionEnabled` change). Changes over V2.1: the slot gallery, Start/End inputs and
downstream cards use one height formula based on the number of displayed future slots
(`Max(6, CountRows(Filter(colSlots, StartAt > varCurrentTime)))`, so no fixed 32-slot gap); range selection
(`varAnchorStart`): first click = anchor, a click in the same verified Common Free window selects the whole contiguous
range, a click inside the range shortens it to that slot, a click in another window starts a new selection, a click on a
lone anchor clears it; guidance is an inline hint (`varSlotHint`), not a global notification. Manual Start/End stay
mutually exclusive. Live Full Page evidence (real Bridge, Online, `[DEV]` TA, Tue 2026-12-15, all-free day): 6 columns, 32 slots,
Start/End directly under the last row, no scrollbars; 10:00 anchor → 11:15 click selected 10:00-11:15; a click on 10:45-11:00
shortened it to 10:00-11:00 (60 min) with the Summary and timeline updated; Sunday input produced no lookup.
App Checker: 0 formula errors. Not re-run live (code unchanged): Onsite, return navigation, multi-window and 760 px layout.

**Controlled `RecordManualRound1Schedule` write test — initially blocked; later EXECUTED (see the bullet below and the readiness document).** In the deployed
Console (NORMAL mode, `SCHEDULING_CUSTOM_PAGE_ENABLED=true`), **Schedule Round 1** always opens the Custom Page
(`showSchedulingPanel`), whose Confirm is unbound; the inline Console manual editor that calls `os_sr_cact` is unreachable
for synthetic Candidates (e.g. `CAND-00001064`, Waiting Manual Scheduling) without changing the released Console. Calling the
private API from the browser would bypass the supported path. See
[ROUND1_CONFIRMATION_BOOKING_READINESS.md](ROUND1_CONFIRMATION_BOOKING_READINESS.md) section 5.
- **Controlled manual write test executed 2026-12-13:** one synthetic Onsite `RecordManualRound1Schedule` through the existing Console manual editor; Schedule, Candidate transition, History and Receipt verified; original Console bytes restored. Details: [ROUND1_CONFIRMATION_BOOKING_READINESS.md](ROUND1_CONFIRMATION_BOOKING_READINESS.md).


## Scheduling Assistant V2.1 — compact UI and unified time selection (superseded by V2.1b above; was an unpublished draft)

Issue #64 comment 7672367150 (baseline `afaac9f`). The V2.1 Custom Page is **saved as an unpublished draft** in VN LMV IT;
the published V2 page, Console files, Bridge flow/gate, connections and roles are unchanged and `manualActionEnabled=false`.
Source: [Screen1.pa.yaml](../solutions/CandidateConsole/CustomPageSource/Src/Screen1.pa.yaml); behavior summary:
[Custom Page README](../solutions/CandidateConsole/CustomPageSource/README.md).

- **Draft preview results (synthetic all-free 32-slot fixture; the fixture buttons were removed before saving; no real
  Flow call, no write):** 6-column slot gallery with 28 px tiles shows all 32 slots without gallery or page scrollbars at
  1366x768 and 1920x1080 (Studio chrome included); at 760 px the layout adapts (stacked Summary, 3-5 columns) and
  scrolls vertically without clipping. Adjacent slot selection (30/45 min); typing in either manual field clears slots and
  disables the gallery; 10:15-10:50 accepted (35 min); 08:00-10:50 rejected ("Not accepted ..."); clearing both fields
  re-enables slots; expiry clears results, selection and inputs with an "Expired" status.
- **App Checker (saved draft):** Formulas 0 errors; Accessibility 1, Performance 2 (advisory).
- **Not verified:** the draft was not exercised against the live Bridge or as a Full Page from the real Console, and
  Studio screenshots were kept private (not in Git). Publication needs separate owner approval.
- **Confirm schedule remains disabled.** Read-only analysis of why, the supported Onsite/Online paths and the remaining
  dependencies: [ROUND1_CONFIRMATION_BOOKING_READINESS.md](ROUND1_CONFIRMATION_BOOKING_READINESS.md).

## Scheduling Assistant V2 Full Page — PUBLISHED and live-verified in VN LMV IT (2026-12-13)

Owner approval: Issue #64 comment 7671626205 (baseline `43565b2`). Custom Page V2 and the Console release
(`candidate-console.js` `a85ae4b1710c…`, html `6a583ca135a5…`, `target: 1`) are published together with `srapp`
([manifest](CANDIDATE_CONSOLE_SCHEDULING_ASSISTANT_V2_LOCAL_MANIFEST.json), status `PUBLISHED_LIVE_VERIFIED`). Bridge
flow/gate, connections, roles unchanged; `manualActionEnabled=false`; no booking or Candidate writes. Second-BSO UAT remains pending.

- **Live route evidence (owner BSO session, real `srapp` Console):** Candidate list filtered → Open → **Schedule Round 1**
  navigates to `pagetype=custom` inside the app shell (left navigation visible, no dialog); header shows the real Candidate via
  `Param("recordId")`. Online and Onsite lookups, TA/Room/Common Free timeline, adjacent 15-minute selection (45/60 min,
  non-contiguous rejected), Exact time auto-validation (10:15–10:50 = 35 min), Selection Summary, Confirm disabled.
- **Return:** both "Back to Candidate Console" and "Return to Console" return to the Console with the search text, status filter
  and the same Candidate detail restored; the single-use return key is consumed; no write.
- **Defect found live and fixed:** exact-time Start/End text kept stale values after the availability was invalidated (mode/date change).
  `btnInvalidate` and expiry now reset both inputs; republished and retested.
- **Limits:** `CandidateConsole.Tests.ps1` stops at a pre-existing missing `.nupkg` build artifact after passing the pin checks; the
  stale-expiry and 760 px layout were verified in the draft preview, not repeated live.

## Scheduling Assistant V2 Full Page — unpublished draft and release candidate (2026-12-13; superseded by the publication above)

Owner-approved Option B (Full Page inside `srapp`). **Nothing was published or deployed**: the Custom Page redesign is
an unpublished Studio draft; the Console navigation change is a local release candidate
([manifest](CANDIDATE_CONSOLE_SCHEDULING_ASSISTANT_V2_LOCAL_MANIFEST.json), `LOCAL_ONLY_NOT_DEPLOYED`). The working
release, the tenant Flow gate, connections and roles were not touched; `manualActionEnabled=false`; the checked-in
Flow definition is unchanged. Details: [Custom Page source README](../solutions/CandidateConsole/CustomPageSource/README.md).

- **Verified in the Studio draft preview** (draft preview with a temporary Candidate context, restored to the
  `Param("recordId")` formula before saving; real Flow calls, no writes): Online and Onsite lookups, TA/Room/Common Free
  timeline with minute-exact boundaries (e.g. 16:20 / 16:25), 15-minute adjacent selection, Exact time with
  automatic validation, Selection Summary, loading and expired states (selection and summary cleared), Advanced
  details, and the 760 px layout (summary stacked below). Zero App Checker formula errors; remaining items are the
  pre-existing "unused variable"/"mutating a collection" performance warnings and the "revise screen name" tip.
- **Defects found and fixed during preview:** `TimezoneOffset` on blank values (null-safe formatter), SVG numbers
  ending in a bare dot (fixed-precision format), and missing accessible labels/tab stops flagged by App Checker.
- **Not verified (needs owner approval to publish/deploy):** the live `navigateTo` Full Page open and `Back()` return
  inside the Console, restoring the Candidate and list filter after return (unit-tested only), and the Candidate
  context via `Param("recordId")` (the draft preview has no route parameters).
- **Console release candidate:** `target: 1` only (no popup options), `refreshCoreCandidate` dialog-close refresh removed,
  Candidate id plus list filter saved in single-use, 30-minute `sessionStorage` and restored on Console reload with
  the Candidate re-read from Dataverse; no write is triggered on return.

## VN LMV IT Free/Busy remaining acceptance — owner checks passed, second BSO pending (2026-12-13)

Continues from released baseline `bb53ef3` (Technical Lead review, Issue #64 comment
7670241798). No release component other than the Custom Page `OnVisible` status text changed.

- **Passed in the owner approved BSO's Console session (Console → Schedule Round 1 → Custom
  Page):**
  - Weekend dates (Saturday and Sunday): no lookup; the page stays at "Select ... weekday
    Interview Date" with no results.
  - Past date: no lookup; "Select a future weekday within the next 61 days."
  - Stale result: the 5-minute `expiresAtUtc` passed with 2 slots selected; results,
    intervals, windows and the selection were cleared and the status changed to "Unknown -
    availability expired. Change a selection to reload."
  - Selection invalidation: selecting slots and then changing the Interview Date cleared the
    selection, showed "Loading Outlook availability..." and loaded fresh results with nothing
    pre-selected.
  - Flow evidence: the rejected weekend/past inputs produced **no** Flow run; each valid load
    produced one successful run (5.9–17 s; the 17 s run was a cold start). In the latest run
    `Validate_request`, `Runtime_enabled_gate`, `Get_invoker_systemuser`,
    `Verified_platform_caller_gate`, Candidate/TA/Room scoping and the response all Succeeded.
    `manualActionEnabled` stayed false and Confirm stayed disabled. No booking, Candidate
    write, new permission or connection occurred.
- **Defect found and fixed:** after a successful Candidate context check the page still showed
  the initial "Unavailable - runtime bindings are disabled." until the first selection, which
  wrongly suggested the release was off. `OnVisible` now sets the "Select Talent Acquisition,
  Room for Onsite, and a weekday Interview Date." status when context is verified. Saved and
  published in Studio; the published export contains the change and a live Console retest
  showed the corrected text and a successful lookup. Source and the page-source test were
  updated.
- **Second approved BSO identity: still NOT verified (dependency, not a failure).** Read-only
  inspection (Technical Lead comment 7670546101): `srapp` is shared with the BSO role (plus
  System Administrator/System Customizer); both approved BSOs hold that same BSO role; the
  Bridge flow lists the second BSO as a run-only (CanView) user. Custom Pages inherit
  model-driven app sharing for end users, so the earlier maker-API denial is not evidence of a
  runtime failure and no canvas-app grant is planned. Runtime acceptance still needs that
  user's own signed-in Console session, which this agent cannot obtain without impersonation.
  Required action: that BSO runs one bounded Online and one Onsite lookup; if refused,
  identify the exact native failure, request approval for any grant, or restore the hard-false
  gate `@and(outputs('Validate_request'), equals(false, true))`.
- **Issue #64 stays open** until the second BSO evidence exists.

## VN LMV IT Free/Busy released and accepted end to end for one approved BSO (2026-12-13)

**Result: advisory Free/Busy works from the actual Candidate Console in VN LMV IT** (app
`srapp` → Candidate → Schedule Round 1 → Custom Page "ATSugg - Round 1 Availability" →
`ATSuggAvailabilityBridge`). Released under Issue #64 comment 7667570215 (baseline
`86f4442`); manifest:
[CANDIDATE_CONSOLE_FREEBUSY_CUSTOM_PAGE_RELEASE_MANIFEST.json](CANDIDATE_CONSOLE_FREEBUSY_CUSTOM_PAGE_RELEASE_MANIFEST.json).

- **Released:** `SCHEDULING_CUSTOM_PAGE_ENABLED=true` (Console JS/HTML, hash-pinned);
  Custom Page published with `contextEnabled=true`, `lookupEnabled=true`,
  `manualActionEnabled=false`; `srapp` published; Bridge `Runtime_enabled_gate` set to
  `@outputs('Validate_request')` in the tenant (`Validate_request`, the approved-BSO caller
  gate and Candidate/TA/Location scoping are unchanged). The checked-in
  [definition.json](../automation/SchedulingAvailabilityBridge/definition.json) intentionally
  stays the fail-closed template (hard-false gate, empty actor list); the enabled gate and the
  two approved actor ids are tenant configuration kept out of Git. The flow stays On.
- **Defects found and fixed during the live Console run:**
  1. The Schedule button registered `showSchedulingPanel` directly, so the click `Event`
     arrived as `mode` and the `mode === "new"` guard sent the user to the inline
     "Free/Busy not enabled" panel instead of the Custom Page. It now wraps the call
     (`() => showSchedulingPanel("new")`); regression test added.
  2. Custom Page `OnVisible` used `Value(varCandidate.os_sr_cand_stat)`, which fails because
     the status is a Choice (page showed "Candidate context could not be verified"). It now
     compares with `'Candidate Workflow Status'.'Waiting Manual Scheduling'`.
- **Live Console results (owner approved BSO session `c8d92a53…`):** Online (TA only) and
  Onsite (TA + Room) return Free/Tentative/Busy intervals and exact events; 15-minute slot
  selection accepts adjacent end slots and rejects a non-contiguous pick with the contiguity
  warning; Common Free Windows show minute-exact windows (e.g. 16:00–16:20, 16:25–17:00 VN);
  switching mode clears prior results and Onsite requires a Room; `Confirm ATSugg manual
  schedule` stays disabled. Page-initiated Flow runs succeeded in 9.4–13.2 s (limit 120 s).
  No booking, invitation, Candidate write or new permission occurred.
- **Second approved BSO identity: NOT verified.** The Dataverse user `7e4f0ce3…` holds the
  BSO role, but the Bridge is a Power Apps trigger (direct invocation is blocked by the
  platform, `ListCallbackUrlOperationBlocked`), so it can only be exercised from that user's
  own signed-in Console session, which is not available to this agent. The gate stays fail
  closed for that user. Required action: that BSO opens the Console and runs one lookup; if it
  is refused, set the gate back to `@and(outputs('Validate_request'), equals(false, true))`.
- **Rollback:** private backups of the prior WebResources, flag-false Custom Page solution
  export and the Bridge row exist outside Git (restore order: gate hard-false → previous page →
  previous JS/HTML via ETag PATCH → scoped PublishXml).

## VN LMV IT Free/Busy live acceptance — flow level (2026-12-13)

Earlier flow-level result (superseded by the release above; the dependencies it lists were
completed by that release, except the second BSO identity).

**Result: the existing `ATSuggAvailabilityBridge` returns correct minimized Free/Busy for
Online (TA-only) and Onsite (TA + Room) in VN LMV IT.**

- **Target identity (verified from metadata):** model-driven app `srapp` (BSO-RS-Support,
  Solution `os_sr_bso_rs_support`) in VN LMV IT. The Candidate Console opens from that app.
  Recruitment Candidate Pipeline was not used.
- **Runtime test:** the approved test Candidate, one approved TA and one approved Room, and
  one weekday window, under the owner's native connection and the Bridge's caller gate.
  Both modes returned `state: Available` with minute-exact common free windows; Tentative,
  Busy and Out-of-office intervals were not treated as Free. Onsite output was identical
  before and after the performance changes below (same intervals, events, windows, state).
  No meeting content, mailbox, booking, invitation or Candidate write was produced or stored
  in Git; raw results stay outside the repository.
- **Defects found at runtime and fixed in the existing flow and
  [definition.json](../automation/SchedulingAvailabilityBridge/definition.json):**
  1. Five `SetVariable` actions used an empty-string value that the designer rejects
     (Test/Publish blocked); they now use `@string('')`.
  2. The Graph `request/body` was literal JSON text containing unevaluated `@if(...)`, so
     Graph returned `RequestBodyRead`/BadRequest. The body is now one evaluated `@concat(...)`
     expression (schedules serialized with `string(...)`).
  3. The run took ~98 s (Online) and ~152 s (Onsite), exceeding the Power Apps synchronous
     response limit (`ActionResponseTimedOut`). Per-item loop overhead (not the expressions)
     dominated. The availability cells, partition boundaries, segment states/merge and the
     common-window computation are now single-step `Select`/`Filter` pipelines with the same
     semantics. Measured: Online ~7 s, Onsite ~8 s.
- **Equivalence evidence:** `tests/SchedulingAvailabilityExpressions.test.cjs` now runs the
  checked-in expressions against the contract oracle (`parseGraphResponse`) on seeded random
  calendars (Online and Onsite, consistent and corrupted coverage). It passed 120/120 when run
  once at that size and is committed at 20 runs for speed. Focused suites: Bridge/Expressions
  Node 25/25, updater 23/23, candidate container PowerShell, Custom Page Node 11/11.
- **Tenant changes (all guarded, owner session, ETag `If-Match`, private backup, readback):**
  the three fixes above were applied to the existing flow (conditional Dataverse update,
  HTTP 204, exact readback, hash-matched to the locally tested output). The temporary runtime
  gate opened for the test was **restored to its original hard-false predicate**; a post-restore
  run returned `RUNTIME_DISABLED` with the Graph action skipped. The flow remains On. No
  connection, permission, run-only grant or Custom Page change was made.
- **Remaining dependencies for end-to-end acceptance (not performed; need owner approval):**
  the deployed Candidate Console WebResource has no route to the Custom Page and its
  `SCHEDULING_CUSTOM_PAGE_ENABLED` source flag is `false`; `SchedulingBindings` in the page is
  all `false`; the page edits are unpublished; the Bridge gate is hard-false again. Enabling
  those requires a page publication, a Console release and runtime-binding activation. The
  non-owner approved BSO identity (run-only, own session) has not been exercised.

## Free/Busy source acceptance and runtime blocker (2026-12-13; superseded for the flow by the live acceptance above)

The owner reported that the accepted Scheduling Custom Page formulas were
saved unpublished with zero App Checker formula errors. The exact local
`Screen1.pa.yaml` source now hides started 15-minute slots and ended common
windows, rejects past selections, and clears a selected slot/window when its
start/end passes. Focused offline availability tests passed **11/11**; the
native page source/wiring test passed for **23 controls** after correcting its
stale token assertion to match the accepted `clickedSlot` formula alias.
Whitespace validation passed. These checks do not substitute for Studio
compilation or live provider acceptance.

No Bridge or Graph request, tenant/PAC operation, publication, permission
change, booking, or business-data write was performed in this continuation.
No temporary runtime setting was changed, so none required restoration here.
Live Online TA-only and Onsite TA+Room results—including Available Slots,
Common Free Windows and runtime slot selection—remain unverified. The latest
Issue #64 handoff classifies the blocker as `BLOCKED_EXECUTION_ENVIRONMENT`;
this is not evidence of a provider failure or a separately confirmed
organizational prohibition. Do not repeat the blocked live request or enable
the runtime gate from this execution context. The remaining dependency is a
permitted execution context for the already scoped read-only test, retaining
native caller/resource authorization and any applicable external restrictions.

## Bridge Run-only sharing (2026-12-12)

The approved non-owner BSO was added through the native Run-only editor and
appeared in its saved readback. The other approved BSO is the Flow owner;
the editor reported "Cannot add flow owner as a run-only user". Readback
retained the existing shared getSchedule connection and Dataverse provided
by the run-only user. This sharing result does not prove the Flow's effective
caller identity or resource authorization. No runtime gate was changed and
no Flow or Graph request was made; Online and Onsite availability remain
unverified.

## Controlled Free/Busy acceptance attempt (2026-12-12)

The existing authenticated Dataverse user matched one approved BSO, but that
does not establish the Flow's effective caller identity. The supported
run-only configuration could not be completed during this attempt: the
Power Automate window was actively in use, and the requested confirmation
for the two run-only grants was unavailable. No grant or connection was
changed. The Bridge runtime gate was verified hard-false; no runtime flags
were changed, no Flow or Graph request was made, and Online/Onsite acceptance
remains unverified. Manual confirmation remains disabled.

## Disabled Bridge v3 binding trial (2026-12-12)

The Technical Lead authorized using the fresh saved row and ETag as the
immediate pretrial baseline, without reconstructing the historical v2 row.
The guarded updater verified the protected v2 container and the two approved
Dataverse reference changes, preserved both current references and actor
bindings, and applied only the four native trigger/parser changes. The
conditional update returned HTTP `204` and exact saved-container readback
passed. The immediate pretrial row and recovery receipt remain private.

Studio's Add flow added `ATSuggAvailabilityBridge` under "In your app";
the Formula checker displayed "No errors found". The page was saved as
unpublished. The page continues to display that runtime bindings are
disabled, and the Bridge's hard-false gate remains unchanged. This establishes
disabled binding qualification only: no Flow invocation, Graph availability,
publication, or effective caller-identity test occurred. The previously noted
run-only sharing and identity requirements remain mandatory before runtime
activation.

## Bridge v3 trial stopped on connection drift (2026-12-12)

The following describes the earlier hold, superseded only for the disabled
trial above; it did not approve the metadata as a runtime identity guarantee.

A fresh read of the existing Bridge found that its definition still matches
the protected v2 candidate and its runtime gate remains hard-false. The ETag
and Dataverse connection reference changed since the v2 receipt: its
`runtimeSource` is now `embedded`, rather than the protected baseline's
`invoker`, and it now has `impersonation.source: invoker`, which was absent
from the protected baseline. Its connection and API payloads, the Graph
reference, and the approved actor parameter match the protected baseline.
These metadata values do not prove effective authorization or caller identity.

The Power Automate run-only editor shows Graph "Use this connection
(getSchedule)" and Dataverse "Provided by run-only user". No setting was
changed: those displayed selections do not reconcile the saved metadata or
prove effective caller identity. Fresh saved readback, ETag and a private
backup were retained as unapproved drift evidence, not a new baseline.

The local v3 definition has the conditionally approved four-field trigger
delta relative to the protected v2 definition. The guarded updater now uses
the selected active Azure subscription, checks PAC tenant, environment,
organization and user against the target, protected owner and Dataverse
WhoAmI, and requires exact-Flow WriteAccess before a write. A live read-only
identity and access check passed. No v3 PATCH, rollback, binding test, or
runtime call occurred. Resolve the reference discrepancy before any trial;
do not overwrite either connection based on the old backup.

## Bridge compatibility follow-up (2026-12-11; Studio binding blocked)

- The reviewed single-response definition was conditionally applied to the
  existing Bridge with HTTP `204`; exact stored-definition and connection
  reference readback were verified. It preserves the existing Graph
  `embedded` reference, Dataverse `invoker` reference, approved actor bindings,
  request validation, caller authorization, and hard-false runtime gate. The
  Flow's platform status remains On; this is not runtime activation.
- Focused offline validation passed 23 Node/expression tests, the
  container-builder suite, and 12 synthetic conditional-updater tests. These
  results do not establish Studio or provider acceptance.
- The authenticated Power Automate details view showed no run-only sharing
  ("Your flow hasn't been shared with anyone"). Neither approved BSO is
  configured as a run-only user. The saved `invoker` reference does not prove
  effective runtime caller identity.
- In the existing Studio editing session, Add Flow was attempted against the
  updated Bridge and failed with `FlowWadlConversionNotSupported`. The Bridge
  was not added. The canvas still reports `ATSuggAvailabilityBridge` as an
  unknown namespace for `Run`. Studio displayed "All changes are saved", but
  the browser warned that changes might not be saved on refresh; the warning
  was canceled to preserve the draft. The page was not refreshed or published.
  App Checker and Flow Checker against the updated definition remain NOT RUN.
  No runtime Graph request or availability result was obtained.
- The single-response update did not resolve WADL conversion. Further
  compatibility work is still required. Comparing the protected pre-change
  Bridge with the specified native contract found the original trigger name
  `When_Power_App_calls_bridge`, input key `requestJson`, and parser expression
  `@triggerBody()?['requestJson']`; the display title was already
  `requestJson`. A local-only candidate now uses trigger `manual`, input key
  `text`, title `requestJson`, and parser expression `@triggerBody()?['text']`.
  It preserves the strict inner request schema, response safeguards, caller
  authorization, connection references, and hard-false runtime gate. This
  candidate has not been deployed; subsequent conditional approval is
  blocked by the reference discrepancy described above. Keep the
  runtime gate disabled. The Flow owner must configure exactly the two
  approved run-only users and verify the existing Dataverse caller mode before
  any controlled runtime test. Any runtime activation still requires separate
  explicit approval.

## Component-specific Scheduling apply (2026-12-09; applied source, runtime blocked)

The approved `48cdc27` / `6bbbe85` page source was reconciled with the protected
candidates. PAC and Dataverse WhoAmI agreed on the approved target and owner.
Actual pre-change Solution, page, Bridge, API contracts and connection-reference
backups remain protected outside Git.

**Completed component changes:**

- The existing Scheduling Custom Page received a page-only unmanaged source
  import, exit `0`, without Publish All, force overwrite or activation flags.
  Its identity and Custom Page type were preserved. A real post-import
  Solution export differs only in the page document and page metadata; all
  three imported `Src` files match the tracked source. Source import is not
  Studio compilation or runtime acceptance.
- The [native Bridge definition](../automation/SchedulingAvailabilityBridge/definition.json)
  was corrected against actual service validation and conditionally saved,
  HTTP `204`, with exact stored-container readback. The existing Graph
  connection is preserved as `embedded`, Dataverse is recorded as `invoker`,
  both approved actor IDs are privately bound, and the original On state is
  unchanged. The runtime gate remains hard-false. Saved metadata is not proof
  of run-only grants, effective caller identity or Graph success.
- A final fresh component readback reconfirmed the accepted Bridge container,
  disabled runtime, connection modes, restored private API with its original
  handler/privilege, and existing page identity/type.
- The single-response compatibility correction was applied to the saved Flow
  on 2026-12-11 and verified by exact readback; see the current status above.
  Refusal branches set sanitized result overrides and one root response waits
  for the Try/Catch scopes. This preserves the request contract, caller
  authorization, connections, Graph operation, and hard-false runtime gate.
  It does not establish that Studio WADL conversion succeeds or identify the
  root cause of the earlier conversion error. See the
  [Bridge details](../automation/SchedulingAvailabilityBridge/README.md).
- The changed Bridge/expression suites pass **23 Node tests, 0 failures**;
  the protected Bridge candidate PowerShell suite and 11 synthetic
  conditional-updater tests also pass. No Core/AVQ rebuild, business-record
  mutation, calendar event, email or booking occurred.

**Exact stop conditions and remaining operator actions:**

1. On 2026-12-11, Studio opened the existing page read-only and reported that
   another user has editing control. No edit, refresh, re-add, save, or
   override was attempted. The earlier `getSchedule` consent prompt was
   observed, but current consent state is unverified. On 2026-12-10, the Data
   pane showed `Candidates`, `TA Directories`, and `Locations`; App Checker
   marked the latter two unused. The tracked formulas now use those visible
   aliases, but the correction has not been loaded or compiled in Studio.
   `Candidates` was identified as `os_sr_cand`; the underlying logical tables
   for `TA Directories` and `Locations` remain unverified. After the editor
   releases control, load the corrected source and refresh the existing Flow
   binding as listed in the
   [page instructions](../solutions/CandidateConsole/CustomPageSource/README.md).
   No replacement Studio compilation, save/publish, or either-user runtime
   acceptance is claimed.
2. The approved API visibility change really succeeded and exposed exactly one
   `os_sr_cact` action in XML metadata. The existing Console's read-only
   `VerifySingleUserDev` then failed with HTTP `400`,
   `SYNTHETIC_API_CONTRACT_REJECTED`. Its existing
   [isolation guard](../solutions/CandidateCore/SyntheticIsolation.cs)
   requires the API to stay private. Only this visibility change was
   conditionally rolled back, HTTP `204`; `IsPrivate=true` is restored without
   handler, contract, privilege or registration changes. Subsequent read-only
   verification returned `SYNTHETIC_REFERENCE_REJECTED`, not a pass. Diagnose
   the approved synthetic-reference fixture without unauthorized data repairs.
   In-page Confirm stays disabled under the no-Core-rebuild constraint.
3. The current Power Automate details view says the Flow has not been shared
   with anyone; neither approved BSO is configured as a run-only user. The Flow
   owner must configure exactly those two users, not owners, using the existing
   approved connections. Effective Dataverse caller identity and both
   authenticated runtime paths remain unverified. Keep lookup gates and the
   Console handoff disabled until actual Online/Onsite, exact-boundary,
   selection/expiry, authorization, and safe-failure acceptance succeeds.
   Existing Console assets/manual operation were not changed, but its
   functional acceptance cannot be claimed while the verifier rejects.

Rollback inputs include the actual original page and a page-only rollback
package, plus the separate raw Bridge container and bindings. The Bridge is
outside the custom Solution and is not covered by that Solution export alone.
Published Scheduling UI 2.4, security, audit, registrations and historical release
pins remain unchanged. Earlier entries below describe the preceding source-only
increments, not the status of this authorized component apply.

## Scheduling executable source increment (2026-12-09; not deployed)

The native page now has compact selectable gallery rows with keyboard targets
and clears Common Free Window state on mode change/expiry. The
[local Canvas builder](../scripts/Build-SchedulingCustomPageCandidate.ps1)
produced a protected `.msapp` from the recovered metadata and verified all three
source files through PAC pack/unpack. The
[bridge candidate builder](../scripts/New-BsoRsSchedulingBridgeCandidate.ps1)
also produced an actual recovered `clientdata` container with both approved BSO
IDs from retained protected authorization evidence, the existing Graph
reference set to shared `embedded` execution, and the existing Dataverse
reference set to `invoker`. No new identity inventory or tenant call was made.
The source and artifacts remain runtime-disabled. The two changed-component
PowerShell suites pass; Studio compilation, existing saved bindings and
both-user runtime execution are not claimed. In-page manual confirmation still
requires the private-action discovery decision described below; the existing
Console manual operation remains the supported path. No Core/AVQ rebuild,
permission change, UI 2.4 publication or Production mutation occurred.

## Native Scheduling components (2026-12-09; source only; runtime disabled)

The [native page source](../solutions/CandidateConsole/CustomPageSource/Src/Screen1.pa.yaml)
now replaces the recovered page's mailbox controls and legacy lookup formulas
with actual Power Apps controls and Power Fx: Candidate-context validation,
ID-only requests, TA/Room/date and mode selection, automatic debounced loading,
contiguous quarter-hour selection, Common Free Windows with exact-minute inputs,
separate TA/Room detail and individual overlapping event boundaries, correlation
and expiry rejection, input-change invalidation, notes and explicit
loading/Unknown/error states. All context and lookup bindings remain false; the
published Console handoff and UI 2.4 are unchanged.

The reference oracle was corrected to accept normal Graph fractional
`dateTimeTimeZone` timestamps and UTC values without a `Z`, reject invalid wall
times and unsupported sub-millisecond precision, preserve individual event
boundaries separately from merged display partitions, conservatively block
contradictory coverage/status evidence, and measure expiry from before Graph
dispatch rather than granting a new TTL after a slow response. No JavaScript
runtime adapter was added.

The [native bridge definition](../automation/SchedulingAvailabilityBridge/definition.json)
and [binding instructions](../automation/SchedulingAvailabilityBridge/README.md)
provide Power Apps V2 JSON-text invocation, ID-based Dataverse reads, the
existing Graph `getSchedule` operation, minimized exact events, native partition
and Common Free Window processing, and sanitized failures. This is authored WDL,
not an exported/importable Flow or a claim of Studio compilation. Runtime and
connection-qualification gates remain closed. The source does not require an
independent result writer and never writes an availability result or schedule.

**Manual invocation is a specific metadata blocker, not a missing screenshot:**
the recovered `os_sr_cact` definition has `IsPrivate=true` and
`WorkflowSdkStepEnabled=false`. The supported native Power Fx `Environment`
action surface cannot be claimed to discover this private API. The complete
[unattached manual-action binding candidate](../solutions/CandidateConsole/CustomPageSource/ManualConfirm.OnSelect.fx)
preserves the existing action, caller, correlation, readback and ambiguous-write
stop behavior, but is deliberately not attached to the disabled Confirm button.
The working supported path remains **Back to the existing Console manual
editor**, with no hidden handoff or automatic submission. No API visibility
change, new connector, registration, permission or package rebuild was made.
Online confirmation remains unavailable because the existing manual operation
requires an active Location.

The [Studio action list](../solutions/CandidateConsole/CustomPageSource/README.md)
names the exact existing table bindings, Choice values, Flow input/output
contract, disabled gates and private-action stop condition. The owner's Flow
screenshots are accepted evidence of the stated owner, Graph connection,
connection reference, On state and offered run-only selection; no repeat of that
generic evidence request is needed. Actual saved caller-scoped Dataverse
bindings, both-user runtime identity/authorization, Studio compilation and
synthetic runtime acceptance remain unverified. No Production access or changes
were performed for these deliverables.

The local source-only
[ATSuggAvailabilityBridge candidate](../automation/SchedulingAvailabilityBridge/README.md)
now implements caller resolution with Dataverse `ListRecords` on
`systemusers`, FetchXML `systemuserid eq-userid`, and an
`approvedBsoUserIds` definition parameter defaulting to `[]`. It requires
exactly two distinct nonempty configured GUIDs and exactly one enabled
interactive caller matching that allowlist before Candidate/TA/Room reads.
Every Power Apps response uses `resulttext` (schema title `resultText`). The
runtime gate remains literal `false`; the existing Dataverse reference is
named but its effective invoker binding and caller-supplied OAuth identity
mapping are unverified. No real user IDs or permissions are added. Actual WDL
expression checks caught and corrected partial-cell classification,
contradictory coverage, GUID-generator misuse and final-response expiry
handling. The synthetic response sample is contract illustration only, not
observed Flow output or runtime acceptance.

Focused validation passed **26 Node tests** (oracle, WDL source and limited
native-expression evaluation), plus native YAML/property/delimiter checks for
**23 controls**. Local PAC SourceCode pack/unpack both exited 0 with exact final
App/Screen1 source-byte SHA-256 readback. This is not Studio type checking,
connector execution, both-user acceptance or synchronous-runtime performance
qualification; no deployable Solution is claimed.

## Scheduling availability JavaScript-only checkpoint (baseline aeeb7b6; historical)

Added [the ID-based availability contract](../solutions/CandidateConsole/CustomPageSource/availability-contract.js)
and synthetic regression tests in
[`CandidateConsoleCustomPageAvailability.test.cjs`](../tests/CandidateConsoleCustomPageAvailability.test.cjs).
The module validates ID-shaped Candidate/TA/Location inputs and Online/Onsite/date
rules, requires an injected caller-authorizer before reference resolution or
Graph calls, limits onsite to TA plus Room and Online to TA, requests 15-minute
coverage, validates returned
calendar identity/timezone/coverage, preserves `scheduleItems` exact-minute
boundaries, emits minimized Busy/Free/Unknown intervals and common windows,
and binds selectable slots/custom-minute selections to a matching unexpired
correlation. Its presentation model separates TA/Room detail and never marks
manual confirmation ready while the audited-operation adapter is unbound.
Adapter errors and incomplete evidence remain explicit
non-selectable `Unknown`; no mailbox address or resolved record ID is returned.
The adapters are interfaces only and fail closed when absent. Synthetic tests
do not establish caller authorization, Dataverse resolution, Graph connection,
Power Apps behavior or audited scheduling. The new focused Node suite passed
all 6 cases; combined with the existing isolation, availability, references,
record-call and scheduling suites, all 121 tests passed.

The recovered page source has not been copied into the repository because its
legacy request shape, mailbox defaults and 30-minute availability logic are
not safe to reuse. The source change is not connected to a deployable Custom
Page, nor is the Candidate-context handoff enabled; published Scheduling UI
2.4 and manual scheduling remain unchanged.

**Exact remaining source/configuration dependencies:** qualify the existing
caller-scoped Dataverse invoker binding and verify `eq-userid` resolves the
actual run-only OAuth caller. The local Flow candidate references the existing
`os_sr_avchk_dataverse_cr` logical connection reference; its effective binding
is unverified. The approved BSO allowlist remains empty in source. The v1
Power Apps V2 request contract expected by the native candidate is:

```json
{
  "contractVersion": 1,
  "requestId": "<GUID>",
  "candidateId": "<GUID>",
  "taId": "<GUID>",
  "locationId": "<GUID or null>",
  "interviewMode": "online or onsite",
  "interviewDate": "YYYY-MM-DD",
  "startUtc": "<09:00 Vietnam time in UTC>",
  "endUtc": "<17:00 Vietnam time in UTC>"
}
```

The source checks the actual Dataverse `systemusers` row resolved by
`eq-userid`, configured-ID count/distinctness/format, enabled state, supported
interactive access mode and nonempty Entra object ID before the requested
Candidate/TA/Room reads. If the invoker cannot read its own systemuser row,
execution returns sanitized `Unknown`; no permission grant is proposed. The
Graph candidate requests one TA calendar for Online or TA plus Room for Onsite
and emits minimized, exact-event evidence and common windows without mailbox
addresses, subjects or calendar IDs. Partial-cell classification is corrected
and covered by offline native-expression cases; runtime remains disabled.
Qualify the existing Graph connection runtime identity, existing invoker
binding and both BSO authorization paths. Do not send user-supplied mailbox
addresses, infer identity from client-side `User()`, fabricate connection
bindings or add a new connection. The bridge and manual-operation adapters
remain unwired until their existing supported bindings and runtime behavior are
verified. Next safe action is scoped Studio validation against synthetic
records, including the synchronous Flow response-time limit; no repeat generic owner-screenshot
request is needed. No Production configuration, activation, registration,
package rebuild or automatic booking is part of this source candidate.

## Scheduling Custom Page handoff and recovery (historical before owner screenshots)

Owner decision `5a74e0303c712082f614ed0da67c080f7b2e52f4` approves source
implementation, not a Production replacement. Local Console source now contains
a supported Candidate-context Custom Page handoff, but
`SCHEDULING_CUSTOM_PAGE_ENABLED` is hard-disabled. It re-reads the Candidate and
Round 1 schedules as the caller, rejects stale, inaccessible, conflicting or
changed context, passes only the Candidate ID, and refreshes after the dialog.
The existing scheduling panel remains the active path. The separate
[local-only manifest](CANDIDATE_CONSOLE_CUSTOM_PAGE_HANDOFF_LOCAL_MANIFEST.json)
pins the changed resources; published UI 2.4 and its historical manifests are
unchanged. This is not a deployable page or availability implementation.

**Source recovery:** the installed PAC Canvas inventory did not list the Custom
Page, and exact-name `pac canvas download` returned no file despite exit code 0.
A subsequent read-only unmanaged Solution export recovered the existing Custom
Page binary; PAC unpacked it into source in restricted session storage. Its
binary SHA-256 matches the previously recorded
`eafb8df84c0adfeebac537119f57a3d932058948939d84161d75a514afb29d60`.
PAC also packed the unchanged recovered source locally; it warns that a
SourceCode-packed app must be validated by opening it for edit in Power Apps
Studio. This is not a deployment or runtime validation.
The export contains `os_sr_avchk`, not `ATSuggAvailabilityBridge`. A separate
read-only PAC workflow query recovered the bridge's parseable `clientdata` and
its action inventory into restricted session storage. The bridge is activated
and its definition identifies the existing `new_sharedwebcontents_8b646`
reference; this does not prove effective runtime identity or credential
usability. Raw exports, page source, and Flow data are not checked into Git.
The recovered legacy page and bridge still accept free-form mailbox inputs and
are not authorized for this handoff.

The focused Console Node regression run passed 121 tests, including synthetic
handoff and stale-context negatives. The Console PowerShell suite passed the
updated local-source pin check but stopped at the missing historical
`os_sr_cact_pkg.1.0.10.nupkg`; no package was rebuilt. These checks do not prove
Custom Page, Flow, connection or BSO runtime behavior.

**Remaining source and access gates:** the Solution export and workflow
`clientdata` do not establish the Flow's run-only users or connection selection.
The installed PAC commands inspected here do not expose those settings, and
the Power Apps Flow administration PowerShell module is not installed. An
authorized Flow owner must inspect the existing bridge's **Run only users >
Edit** panel without saving changes, and provide protected evidence of both BSO
users' effective access and whether each connection is supplied by the
run-only user or already defined in the Flow. Also identify the account behind
the existing Graph connection and its authentication status, without disclosing
credentials. Neither a reference name nor `runtimeSource=invoker` alone proves
these settings.

The page/Flow owner must also establish a supported caller-scoped Dataverse
connection and server-side authorization/reference resolution for both BSO
actors before Graph can be called safely. No implementation or tenant change
was made from the recovered legacy sources. Do not commit credentials, tenant
configuration or real mailbox defaults, and do not activate the handoff merely
because local navigation tests pass. Verify the supported manual Core action
and its Location requirement for each proposed mode. Both-BSO runtime, DLP,
licensing, exact-minute and stale-response acceptance remain untested.

Before any later release, separately approve the page, bridge and Console
deployment scope; capture and verify the actual page, Flow and WebResource
rollback bytes, bindings and concurrency tokens. Qualify against authorized
synthetic data, publish only approved components, and verify readback. On
failure, stop and use the owner-verified component-specific rollback; keep the
existing Console/manual path and trusted-result guards intact. No automatic
booking or independent result-writer dependency is introduced.

## Integration writer qualification (2026-12-09; read-only; blocked)

Owner decision `6a545a9d45133ab221cadc1059c912d62384b1c4` authorizes only
qualification and preparation. PAC matched the previously confirmed Production
target. The existing `BSO-RS Support - Availability Integration` role has exactly
Global Read/Write on `os_sr_avq` and Global Read on `os_sr_ta` and `os_sr_loc`;
it has no direct user or team assignments. No assignment was made.

The live `os_sr_avchk` definition still names `os_sr_avchk_dataverse_cr` and
`new_sharedwebcontents_8b646`. The former's existing Dataverse connection metadata
identifies an authorized BSO actor, who is enabled and inherits System
Administrator through a team; that actor is not an eligible independent writer.
The Graph connection metadata identifies the same actor, but metadata and
`Connected` do not prove current credentials or the Flow's effective runtime
identity. The two other human owners of inspected bound Dataverse references have
System Administrator directly or through a team; reference ownership alone does
not prove connection identity. A non-interactive source-control integration
application was found, but BSO authorization, a suitable existing connection and
runtime binding were not demonstrated. Other connection metadata visible to this
session lacks enough account information to establish a qualified writer.

**No writer selected:** no existing, non-admin, BSO-authorized identity with a
verified independent Dataverse connection was established. No strict v3 value
was created; provider-off and manual fallback remain required. The exact conditional
role assignment, configuration shape, operator qualification and bounded release
approval are in the [consolidated request](PRODUCTION_GRAPH_AVAILABILITY_APPROVAL_REQUEST.md#integration-identity-qualification-and-conditional-approval).
No Graph call, Production mutation, package rebuild, Flow activation, UI change or
booking occurred.

## AVQ availability-only qualification (2026-12-09; not deployed)

The opt-in Release variant excludes only the disabled booking plugin type; normal
builds and booking source remain intact. The separate
[availability-only manifest](AVQ_1.0.4_AVAILABILITY_ONLY_RELEASE_MANIFEST.json)
pins package SHA-256
`51dce316a893dddba9995474fc4838a1d192fac1a08923e2d2fa696bd1b6d950`
and embedded DLL SHA-256
`68b153aa84fe73763616ac52406eb68b75c02cbaec89a02cc3f527ab18c9e411`.
It records the base commit and modified source input hashes; the product version
alone does not identify a clean commit. The artifact and 1.0.3 rollback bytes are
retained outside Git. The original manifest and its failed type-set evidence remain
historical, unchanged.

The offline Plan returned `AVQ_PACKAGE_UPDATE_PLAN_READY_NOT_DISPATCHED`, and
the target-bound read-only Preflight returned
`PROD_AVQ_PACKAGE_PREFLIGHT_READY_NOT_DISPATCHED` after 38 Dataverse GETs. The
two plugin identities, five registrations, API handler, 106 Solution memberships,
security fingerprint, unassigned integration role, Flow OFF and rollback bytes
matched. There were no dispatches, retries, or journal writes. An initial Preflight
correctly blocked on the package timestamp: the historical SQL display was UTC+7,
whereas the Web API confirmed the same instant as `2026-12-02T02:37:56Z`. Only the
new manifest uses that observed UTC value; the timestamp gate was not relaxed.

SDK 10.0.404 built the variant with zero warnings/errors; the normal build retained
the disabled booking plugin. AVQ SDK checks passed 1,183 in both default and
availability-only modes; the package updater and composition suite passed 17.
SDK 11.0.100's initial package attempt failed on existing `NU5128`; no warning was
suppressed. No Core rebuild, Production mutation or Graph call occurred. These
results are package qualification, not deployment approval or live availability.

No eligible non-admin result writer distinct from both actors is verified. The
[owner-review decision](PRODUCTION_GRAPH_AVAILABILITY_APPROVAL_REQUEST.md#two-bso-result-handoff-decision)
explains why the shared connector cannot authenticate Graph response provenance and
what minimum trust/privilege change is needed if no eligible identity is found.
Provider remains OFF; manual scheduling and the published UI are unchanged.

## NORMAL Graph provider candidate (2026-12-09; pre-variant historical snapshot)

The approved provider remains Microsoft Graph `getSchedule`; Scheduling UI 2.4
remains frozen. A fresh read-only Production qualification matched the already
confirmed target and `os_sr_bso_rs_support` Solution (version `1.0.0.4`). No
Production writes, package dispatch, Flow update/activation, Graph request, or
business-data mutation occurred.

The current Solution membership contains **106** components with fingerprint
`0a567003617988905efa88bce6601c26818aa90c73bafffe0130026e3fa88f44`; the fresh
security fingerprint is
`9a2f749560123b0297c51f80e0890df1f591736a3e3778d39e9344d7308f240e` and matches
the approved baseline. Production remains on Candidate Core `1.0.16.0` and
Availability Query `1.0.3.0`.

The Core 1.0.20 V1-compatible package is
`os_sr_cact_pkg.1.0.20.nupkg` (package SHA-256
`232b0cb40fd991ac68ab138594a36599a60329033ba52bfd71f96c78ff5d0fca`; embedded
`os_sr_cact.dll` SHA-256
`9813cf198e378ebb94f78b479b691e6d9ee3f38ccf32cf84d98226472b87b536`). Package,
assembly and file versions are `1.0.20`, `1.0.20.0` and `1.0.20.0`; it is
unsigned and has no NuGet dependencies. The exact Core 1.0.16 rollback package is
retained outside Git and matches package SHA-256
`5067a2292132d64190749371db89e494c46ffcb59cfbf6fa97303f228c80521e`.

The standard candidate assembly includes the unregistered
`os_sr_cact.ObservedRound1V2` type. The V1-compatible package used for this
candidate contains the four registered Production types only:
`ApplyCandidateAction`, `ProtectCandidateCore`, `SyntheticIsolationGuard`, and
`SyntheticIsolationReadGuard`. The updater Plan and Preflight reconciled that exact
four-type set; no plug-in registration is required or included.

The offline updater Plan returned `PACKAGE_UPDATE_PLAN_READY_NOT_DISPATCHED` with
zero network operations, zero dispatches and no journal write. The guarded
read-only Production Preflight returned
`PROD_ASSEMBLY_PATCH_PREFLIGHT_READY_NOT_DISPATCHED`; it verified the fresh
membership/security fingerprints, package timestamp, API contract, inactive guard
steps and rollback package. It made 49 read-only Dataverse requests plus PAC
version/identity checks, with zero dispatches, retries or journal writes. The
target-bound [Core 1.0.20 release manifest](CANDIDATE_CORE_1.0.20_RELEASE_MANIFEST.json)
records this result. This qualifies the Core artifact for a separately authorized
execution; it does not authorize or perform deployment.

The following AVQ artifacts and qualification are the historical pre-variant snapshot:

| Artifact | Package / assembly version | Package SHA-256 | Embedded DLL SHA-256 |
|---|---|---|---|
| Candidate `os_sr_avqg_pkg` | `1.0.4` / `1.0.4.0` | `f761fa8f70c1e790c1d1408c26cc38b092182063d0450411d449fa965e6325b9` | `33166dc091e587d971314fa38f6543c9f5283b061e9d570f3479ff4564448ca5` |
| Production rollback `os_sr_avqg_pkg` | `1.0.3` / `1.0.3.0` | `5b7a8b79e2331f766ffc9f6c49d0bdc29001803c04ae404e8d32c952dad6ebec` | `4916cb13e52cc98c5f9fa87dd3206852586cf32fe1c0ac45d22da95e68bdf8fa` |

The candidate and retained rollback package-file hashes were verified locally;
their embedded DLL hashes match the previously qualified artifacts. The repository
now has an AVQ-specific guarded updater and the
[AVQ 1.0.4 target-bound release manifest](AVQ_1.0.4_RELEASE_MANIFEST.json). Its
offline Plan returned `AVQ_PACKAGE_UPDATE_PLAN_BLOCKED_PLUGIN_TYPE_SET_MISMATCH`
with zero network operations, dispatches, retries, or journal writes. The
read-only Production Preflight made 38 Dataverse requests and returned
`PROD_AVQ_PACKAGE_PREFLIGHT_BLOCKED`; it verified installed package topology,
registrations, API handler, Solution membership, the security fingerprint, the
unassigned Availability Integration role, and Flow-off state. The candidate contains
the additional, unregistered `os_sr_avqg.BookingRuntime.CandidateBookingApiPlugin`;
the earlier output did not expose the separate timestamp mismatch explained above.
No registration was added, and the historical standard package remains blocked.

The strict v3 policy requires `providerOperational=false` and a verified
`resultWriterUserId` distinct from both authorized actors. The currently verified
Dataverse writer identity overlaps one authorized BSO actor. The Graph reader and
Dataverse connection resolve to that same actor; the exact Availability Integration
role has no assigned user or team, and other existing connector identities are
elevated administrators rather than a verified least-privilege writer. No eligible
distinct writer was verified, so strict v3 rejects the current configuration; no
v3 configuration was created and no identity value is recorded here. The minimum
identity action is to identify an already-existing, eligible writer distinct from
both BSO actors without granting permissions or weakening validation. If none exists,
see the owner-review decision above; the existing rights have not established an
equivalent secure server-side trust boundary.

The last recorded `os_sr_avchk` state is Draft/Draft and OFF. The existing
connection reference is `new_sharedwebcontents_8b646`; its effective runtime
identity and current credential usability remain unverified. The authorized
connection owner must inspect that existing reference in Power Apps > Solutions >
`os_sr_bso_rs_support` > Connection references and reauthenticate the linked
connection in place only if required. A separate deployment authorization and
controlled runtime-test approval are still required. Manual scheduling remains
available and automatic booking remains disabled. See the [Production Graph
availability approval request](PRODUCTION_GRAPH_AVAILABILITY_APPROVAL_REQUEST.md).

## Scheduling UI 2.4 UI-only publication (2026-12-08; published and verified)

Owner approval commit `b45d815ca84e2416470427874b70cacf69ebf7c0` authorized only the
three Scheduling UI 2.4 Console WebResources using
`Scheduling24UiOnlyCompatibility`, within the window
`2026-12-08T20:56:28+07:00` through `2026-12-08T22:56:28+07:00`. Owner decision
`3d897521cccb4ca589e863759eafe01efe6996fb` confirmed the active exclusive publisher
freeze and accepted the actual owner attestation as coordination evidence. The
receipt recorded in the [release manifest](CANDIDATE_CONSOLE_SCHEDULING_2_4_RELEASE_MANIFEST.json)
was `2026-12-08T21:22:49+07:00` / `2026-12-08T14:22:49Z`.

The fresh guarded Preflight completed at `2026-12-08T14:25:32.7364251Z` with
`CANDIDATE_CONSOLE_SCHEDULING_2_4_RELEASE_PREFLIGHT_READY`. Installed Core 1.0.16.0
and AVQ 1.0.3.0 matched the UI-only profile; the exact three resource identities and
Solution memberships matched; current, published, and served bytes matched the 2.3
baseline; and all draft counts were zero. The snapshot SHA-256 is
`43559718850e6bfe5505ddc8cdf6cf32d0b685a87e9d498b72f2cce2a71df20f`.

The guarded Apply completed once with result
`CANDIDATE_CONSOLE_SCHEDULING_2_4_RELEASE_PUBLISHED`. It conditionally PATCHed the
HTML and JavaScript resources (HTTP 204 each); the CSS was already identical and
required no PATCH. One scoped PublishXml for exactly the three approved resources
returned HTTP 204. There were zero Site Map changes, PublishAll operations, automatic
retries, provider calls, Candidate/schedule writes, or invitations. The publisher
performed 14 served GETs and reconciled current, published, and authenticated direct
served hashes:

| WebResource | Published version | Current / published / served SHA-256 |
|---|---:|---|
| `os_/bso/candidate-console.html` | `16056904` | `dd9ba67876c3938329726eec077136f7db7ca5fd01fa9512caaa5edea9ce223a` |
| `os_/bso/candidate-console.css` | `16050683` | `27cc97714eaf0e254891ecda227e132443d99f4839c6a5b873680d29d380ce93` |
| `os_/bso/candidate-console.js` | `16056899` | `809468b7453930f791dfa1f12cc8a58583e76b4a4830dc58f6127890ff82ed93` |

The published HTML retains cache references `candidate-console.css?v=27cc97714eaf`
and `candidate-console.js?v=809468b74539`. The preflight snapshot, read-only rollback
bytes, Apply journal, and result are preserved under
`session-state/files/scheduling24-ui-publication-20261208T212451/`; the journal
SHA-256 is `2e25305839bacef655e8f9d19fa7eb6aef830e905f4a0084f7fd7bfd43ec23c9`.
The rollback backup manifest SHA-256 is
`a566514d1d390e7ceced00da40ec563a5751a4ddfc07aaa56245e031e59be047`. A live restore
has not been tested and would require separate rollback approval and fresh ETags.

Scheduling UI 2.4 is now the published Console baseline. This verifies publication
and resource readback, not browser acceptance or live Outlook availability. Core
1.0.16, AVQ 1.0.3, Flow, configuration, and security were not changed; availability
requests/provider operation and automatic booking remain disabled, with manual
scheduling preserved.

## Final Scheduling Production release qualification (2026-12-08; backend/provider read-only)

**Outcome: Scheduling UI 2.4 is published; backend/provider deployment is NOT READY.**
This qualification made no package dispatch, Flow update or activation, Graph request,
WebResource write, Solution import, or business-data mutation. The UI-only 2.4 release
is documented above. Core 1.0.19 and Availability Query 1.0.4 remain backend candidates.

Fresh Production readback shows package-backed Core assembly `os_sr_cact` at
`1.0.16.0` and Availability Query assembly `os_sr_avqg` at `1.0.3.0`. Each assembly's
`packageid` links to its installed `pluginpackage` record. Read-only downloads of those
records' package FILE columns recovered the exact installed rollback packages:

| Installed rollback | Package / assembly version | Package SHA-256 | Embedded DLL SHA-256 |
|---|---|---|---|
| Core `os_sr_cact_pkg` | `1.0.16` / `1.0.16.0` | `5067a2292132d64190749371db89e494c46ffcb59cfbf6fa97303f228c80521e` | `626c80b0c8d730dfd4ea47e7f39646b2308ff12ed79327733f8317efe060fa6b` |
| AVQ `os_sr_avqg_pkg` | `1.0.3` / `1.0.3.0` | `5b7a8b79e2331f766ffc9f6c49d0bdc29001803c04ae404e8d32c952dad6ebec` | `4916cb13e52cc98c5f9fa87dd3206852586cf32fe1c0ac45d22da95e68bdf8fa` |

Both hashes match the retained source-pinned artifacts (Core source commit
`7a378e1bc2a37efc653c39a7eaf23da13e1cf6fa`; AVQ source commit
`8eeb9e48b51cb4954ac90a9eb4792c5139ee089e`). The downloaded rollback package files
are preserved outside the repository in protected session files and surfaced as task
artifacts. This resolves exact package-byte provenance for the installed Core 1.0.16
and AVQ 1.0.3 packages.

The existing Core 1.0.19 Release artifact
(`solutions/CandidateCorePackage/bin/Release/os_sr_cact_pkg.1.0.19.nupkg`) was
reverified without rebuilding: package version `1.0.19`, assembly/file version
`1.0.19.0`, package SHA-256
`d381c3c8367800e4d28300f0ca9e5e82687be2caa2cad25f0a55816c089aeb29`, embedded DLL
SHA-256 `4ae4cb04e48a2f76afe54bf15888806bb7185ea431d12e15da5b1004d3ff2526`. The
existing Availability Query 1.0.4 artifact
(`solutions/AvailabilityQuery/bin/Release/os_sr_avqg_pkg.1.0.4.nupkg`) was likewise
reverified without rebuilding: package version `1.0.4`, assembly/file version
`1.0.4.0`, package SHA-256
`f761fa8f70c1e790c1d1408c26cc38b092182063d0450411d449fa965e6325b9`, embedded DLL
SHA-256 `33166dc091e587d971314fa38f6543c9f5283b061e9d570f3479ff4564448ca5`. Both
match the candidate pins in the 2.4 manifest.

The latest recorded complete Production baseline remains the 2026-12-07 guarded
preflight: 106 Solution memberships with SHA-256
`0a567003617988905efa88bce6601c26818aa90c73bafffe0130026e3fa88f44` and security
fingerprint `9a2f749560123b0297c51f80e0890df1f591736a3e3778d39e9344d7308f240e`.
The 2026-12-08 UI read-only refresh confirmed the existing three WebResources each
remain in the Solution; it did not recompute the full membership/security
fingerprints. No Core 1.0.19 or AVQ 1.0.4 target-bound release manifest is complete.
The default `RELEASE_INPUT_MANIFEST.json` is not valid for these candidate packages.

The 2026-12-08 read-only `workflow.clientdata` read confirmed `os_sr_avchk` is
`Draft/Draft` and OFF (`statecode=0`, `statuscode=1`). Its exact `clientdata` string
SHA-256 is `24baa6e92e7adbf5f013078a26ab9688353144c38efe8b9b3c6213017c1659c6`.
The action binding is verified at definition level: `Find_meeting_times` is an
`OpenApiConnection` `InvokeHttp` POST to `/v1.0/me/calendar/getSchedule`, and
`Write_terminal_result` invokes Dataverse `PerformUnboundAction` with
`actionName=os_sr_avq_complete`. Its `item/ProviderResponse` input passes
`body('Find_meeting_times')` when successful and at most 1 MiB; otherwise it passes
`{"value":[]}` or `null`. This verifies the configured action-to-API parameter
mapping, not a successful Flow run or trusted runtime handoff.

The sanitized Production-versus-local definition comparison found 23 top-level
actions in each definition and eight differing leaf paths: the Graph interval,
custom-duration constraints, and duration-validation expressions. The comparison
reported paths/counts only; it did not retain connector values or raw Production
`clientdata`. This is not a deployment-ready update delta.

The Production request still uses a 30-minute `availabilityViewInterval`; the local
Graph candidate and `GraphScheduleAdapter` require 15-minute coverage (32 intervals
per calendar) and exact `scheduleItems`. The oversized-response fallback has an empty
`value` array, which does not satisfy the adapter's required TA/Room calendar count
and returns `PROVIDER_RESPONSE_INVALID`; it fails closed rather than asserting Free.
The existing connection metadata reports Connected but has an expiration timestamp
of 2026-12-01; this does not prove current credential usability or effective runtime
identity. No Graph request, Flow update/activation, or package dispatch was made.

NORMAL availability also remains disabled in the existing Core candidate:
`AsyncRound1AvailabilityProvider.IsOperational` is hard-coded false, and
`StartOrRead`/`Query` require the separate `TrustedResultHandoffVerified` checks
before consuming Available/NoSlots evidence. Do not enable the provider by changing
only that property or the trust gate. Core 1.0.19 and AVQ 1.0.4 target-bound release
manifests remain incomplete: the full current Solution membership/security baseline
has not been refreshed, and no separate Production package/Flow authorization was
provided. The default `RELEASE_INPUT_MANIFEST.json` remains invalid for these
candidates. Manual scheduling stays available; automatic booking stays disabled.

### Historical pre-publication Scheduling 2.4 UI preflight (2026-12-08 13:24Z)

This pre-publication snapshot is superseded by the verified UI 2.4 publication at
the top of this document. Its ETags, backup, and approval status are historical and
must not be reused for another publication or rollback.

The existing publisher now supports an explicit `CORE_1_0_16_MANUAL_ONLY` profile.
With that switch, its read-only preflight returned
`CANDIDATE_CONSOLE_SCHEDULING_2_4_RELEASE_PREFLIGHT_READY`, verified package-backed
Core `1.0.16.0` and AVQ `1.0.3.0`, and reported zero Production writes. This
compatibility path keeps availability requests/provider operation and external
booking disabled while preserving manual scheduling; it does not qualify Graph
availability or authorize publication.

The read-only capture reconciled current, published and served hashes for exactly the
three approved WebResources, with zero drafts. HTML is version `16050694`, ETag
`W/"16050694"`, SHA-256
`989a6e075424c686d24d84f6776ec4251f3114664cfe27833f97c5498cb1b2cc`; CSS is version
`16050683`, ETag `W/"16050683"`, SHA-256
`27cc97714eaf0e254891ecda227e132443d99f4839c6a5b873680d29d380ce93`; JavaScript is
version `16050689`, ETag `W/"16050689"`, SHA-256
`6947e6679d52d0b35c912f7b7d3c40b29659cfaba82c3e184cf912f540390f26`. These are the
2.3 rollback baseline; the local 2.4 HTML/JavaScript intentionally have new hashes.
The snapshot SHA-256 is
`bd0483471736695512d859536554fca88aa9757b6452aa9f88805b356672ec00`. The verified
read-only backup manifest SHA-256 is
`729ec25eae9be914d8fe1cd3f13dcd62a1d94183d8ef191407766dfbc6a5231c`; both and the
three backup byte files are preserved outside Git under
`session-state/files/scheduling24-ui-rollback-20261208/`. Live rollback was not
tested. This pre-publication snapshot was superseded by the completed guarded
publication recorded above.

### Minimum safe provider continuation

1. Keep the published UI 2.4 frozen; do not repeat its publication or preflight
   absent a confirmed browser defect.
2. The exact installed Core 1.0.16 and AVQ 1.0.3 package bytes are now recovered and
   hash-verified as rollback candidates. The existing Core 1.0.19 and AVQ 1.0.4
   artifacts are also hash/version-verified without rebuilding. Refresh the full
   target Solution-membership/security baseline before completing target-bound
   package manifests; do not treat the older 2026-12-07 snapshot as current.
3. Keep `os_sr_avchk` OFF. The action-to-`os_sr_avq_complete.ProviderResponse`
   mapping is verified, but update the reviewed clientdata to 15-minute coverage
   only under separate authorization and a fresh exact Workflow ETag. Preserve the
   complete pre-image and verify state, identity, owner, membership, bindings,
   privacy settings, and definition after the one conditional update. Rollback is a
   separate conditional write using a fresh ETag and separate approval.
4. Reconnect only the existing Graph connection if its authorized operator confirms
   authentication is required. Then separately authorize one controlled, synthetic,
   read-only TA/Room test; verify identity, credential usability, 32 intervals per
   calendar, exact `scheduleItems`, guarded API success, trust-gate acceptance, and
   fail-closed cases. Core 1.0.19 currently reports provider operation disabled, so
   do not represent package deployment alone as enabling NORMAL availability.
   No events, invitations, Candidate writes, booking, Publish All, or ambiguous
   retries are in scope.

## Final Scheduling demo implementation (2026-12-08; published UI, provider unqualified)

**Status: implemented and offline-validated; UI 2.4 is published; live provider is
not qualified.** The source follows the owner-approved
[final Scheduling demo](PRODUCT_DECISIONS.md#scheduling-demo-final-acceptance-owner-approved-2026-12-08)
and was implemented on the published Console 2.3 baseline. The single scheduling
form orders TA, interview type and applicable room, date, then availability and time selection. It offers
contiguous 15-minute start slots only when the full selected duration is verified Free,
or Common Free Windows with directly editable minute-precision start/end times. The
existing TA/Room detail remains unmerged; stale evidence is cleared and availability is
automatically refreshed after TA, Room, or Date changes. Both modes use the existing
exact-interval validation before the ATSugg schedule operation.

The one active confirmation is labelled **Validate & Confirm** and records the ATSugg
schedule only. Outlook event creation remains hidden and disabled, invitations are not
sent, and the operational manual scheduling fallback is retained until live NORMAL
availability and the replacement booking path are qualified. Unknown, incomplete, or
non-Free evidence is never selectable. These are source/test results, not live calendar
evidence. The local-only Console source manifest remains `deploymentEligible: false`;
the separate published release manifest and verified resource hashes are recorded at
the top of this document. Historical release pins are unchanged.

Focused validation passed:

- `node --test --test-reporter=tap .\tests\CandidateConsoleScheduling.test.cjs .\tests\CandidateConsoleAvailability.test.cjs .\tests\AvailabilityFlowIntegrity.test.cjs` — **86 passed**.
- `pwsh -NoLogo -NoProfile -File .\tests\CandidateConsole.Tests.ps1 -HistoricalPaginationArtifactPath <existing pinned Core 1.0.10 package>` — **109 passed**. The clean worktree lacks the historical package at its default build-output path; the existing cached package was hash-checked and supplied directly. No Core rebuild was performed.
- `pwsh -NoLogo -NoProfile -File .\tests\AvailabilityFlowPreservation.Tests.ps1` — **385 passed**.
- JavaScript syntax, local-source manifest SHA-256 reconciliation, and `git diff --check` passed.

**Continuation verification (source baseline `6f0861c9cf6b61d67bb131da54f4c0f9c795c824`; no tenant operations):**
the UI-only release-plan path and source-to-schema-v2 Graph handoff were retested
without changing package artifacts or the Production Flow. `CandidateConsoleMinutePreciseRelease.Tests.ps1`
passed **37** checks; `AvailabilityQuery.Tests.ps1` passed **168** checks;
`AvailabilityFlowPreservation.Tests.ps1` passed **385** checks; the Graph Flow
integrity/logic/Calendar integration Node suite passed **29/29**, including exact-minute
`scheduleItems` boundaries; and the Console isolation/availability/scheduling Node
suite passed **110/110**. `CandidateConsole.Tests.ps1` did not complete because its
historical pinned `os_sr_cact_pkg.1.0.10.nupkg` fixture is absent from this worktree;
the test stopped at that file prerequisite. No package was rebuilt to satisfy it.
The previously captured 2026-12-08 WebResource ETags are not a fresh pre-Apply
baseline; publication still requires a new read-only capture and current approval.

No Flow, connection, package, security, business data, or Production resource was changed
by the source-validation work summarized above. The earlier Flow discovery was
superseded by the read-only `workflow.clientdata` inspection recorded at the top: it
confirmed the Graph-to-`os_sr_avq_complete.ProviderResponse` action mapping, but also
confirmed the 30-minute interval mismatch. Connection status does not establish
credential usability or effective runtime identity. Real availability remains
fail-closed.

**Approval-ready Flow sequence, not authorization or an executable command:** the
owner selected Microsoft Graph `getSchedule` in
[owner decision 85538427](PRODUCT_DECISIONS.md).
Under separate action-specific approval, read the exact Production `os_sr_avchk`
definition and OFF state, installation identity, owner, Solution membership,
connection bindings, privacy settings, recoverable original definition, and ETag.
Prepare only the existing Flow's Graph HTTP `POST /v1.0/me/calendar/getSchedule`
request and guarded `os_sr_avq_complete.ProviderResponse` handoff; do not alter
Candidate/business operations or add event booking. The existing
[Workflow concurrency proof](P0_SLICE_2A_WORKFLOW_CONCURRENCY_PROOF.md) supports an
exact-ETag conditional update only when the freshly read table capability remains
enabled; it does not prove this Flow's definition, state, bindings, membership, or
privacy settings are preserved. The [Stage B assessment](P0_SLICE_2A_STAGE_B_FLOW_UPDATE_METHOD.md)
defines the bounded `clientdata`-only update and readback gates. Do not use a wildcard
precondition, whole-Solution import, automatic retry, or activation as part of the
definition update.

After a separately approved single-Flow update, read back and compare the complete
definition and protected metadata while the Flow remains OFF. Exact-ETag conditional
update semantics are supported when freshly verified; preservation remains a separate
postflight acceptance gate. Any timeout, `412`,
unexpected normalization, or incomplete readback means stop and use only separately
permitted read-only reconciliation. Rollback requires separate authorization, the
captured original definition, a freshly verified target and ETag, a conditional
definition-only restore, and the same readback checks. A controlled live, read-only
availability test requires its own bounded approval, verified effective connection
identity and usable credentials, approved synthetic mailboxes, and a reviewed
OFF-state restoration plan. No calendar event, invitation, or Candidate/business
mutation is in scope. Until runtime handoff and real response evidence pass, do not
enable the UI request path or claim NORMAL availability.

## Production Outlook Flow discovery (2026-12-08; earlier read-only snapshot)

This earlier inspection is historical. The later read-only `workflow.clientdata`
inspection recorded in the current qualification above supersedes its finding that no
Graph action was present and confirms the definition-level Graph-to-
`os_sr_avq_complete.ProviderResponse` mapping. Production still uses 30-minute
coverage, and no runtime handoff or credential usability has been verified.

- `os_sr_avchk` was observed as `Draft/Draft`. The earlier inventory described its
  guarded `os_sr_avq_complete` terminal action, including `ProviderResponse`, but did
  not show a Microsoft Graph/Outlook action. The local
  [Flow source](../solutions/AvailabilityQuery/os_sr_avchk.clientdata.json) is not
  deployed evidence.
- The published legacy `ATSuggAvailabilityBridge` calls
  `/v1.0/me/calendar/getSchedule` with a five-minute `availabilityViewInterval` and
  parses `scheduleItems`, but returns a Power Apps text response rather than the
  schema-v2 guarded handoff. The published `getSchedule` and `getSchedule-manual`
  definitions use a 30-minute interval; they do not consume `scheduleItems`.
- A fresh connection inventory reports existing Microsoft 365 Outlook and Graph
  HTTP (`shared_webcontents`) connection records as `Connected`; multiple records
  exist. The records are non-SSO, but their status and expiry metadata do not prove
  credential usability or which identity a Flow run would use. No connection test,
  reauthorization, or Graph request was performed. The existing connection
  reference's active/connected status does not establish
  effective runtime identity or credential usability for `os_sr_avchk`. The legacy
  definitions' `invoker` source is separate and does not establish the identity for
  this Flow.
- The local source uses Graph `getSchedule` with 15-minute `availabilityView` only
  as coverage evidence, passes the raw response to the guarded API, and validates
  exact `scheduleItems` intervals before producing the schema-v2 result. Offline
  source/tests do not establish that this path is deployed or operational.

No Flow run, Graph request, connection change, or Flow activation was performed as
part of this inspection. The minute-precise Candidate Console was published separately
on 2026-12-08; no Flow, booking, or business-data change accompanied that publication.
Real NORMAL-mode availability and effective connector identity remain unverified; the
provider remains fail-closed. The Workflow-specific proof establishes that exact-ETag
conditional updates are supported for the existing Workflow row, but preservation of
this Flow's definition, state, bindings, privacy settings, and Solution membership is
not established by a read or by the concurrency proof
([Workflow concurrency proof](P0_SLICE_2A_WORKFLOW_CONCURRENCY_PROOF.md);
[Stage B assessment](P0_SLICE_2A_STAGE_B_FLOW_UPDATE_METHOD.md)). No update or
activation is authorized by that proof. The UI release outcome and its independent
publication scope are recorded below; it does not qualify or activate Outlook
availability.

## P0 live Outlook availability candidate qualification (2026-12-08; offline only; historical snapshot)

This section preserves the earlier Core 1.0.18 snapshot. Its statement that the
provider decision was open is superseded by owner decision
`85538427c187fcc49b544692be5296ade985be2b`; the current source-only qualification is
recorded in [Scheduling 2.4 and Graph provider candidate](#scheduling-24-and-graph-provider-candidate-2026-12-08-offline-only).

The local Flow source already contains an HTTP `getSchedule` action for the TA and,
for onsite queries, Room calendars. It passes the raw response to the guarded
`os_sr_avq_complete` operation, where the Dataverse implementation validates
`scheduleItems` and creates the schema-v2 result. The 15-minute `availabilityView`
is coverage evidence only; the exact interval boundaries come from Graph
`scheduleItems`. The focused Flow tests also verify failure-without-retry and the
single guarded result handoff. This code and test evidence are local only; the
the earlier Production inventory reported Draft/Draft without a Graph action; the
later same-day inventory found a Graph action, but did not prove its schema-v2
handoff.

At source revision `bb3f1b4a09215c6192ebbda0966bc86d9fca3d91`, .NET SDK `10.0.404`
rebuilt both Release packages with `-t:Rebuild --no-restore`, zero warnings and zero
errors. SDK `11.0.100` produced `NU5128` during packing; no project warning policy or
package contents were changed to suppress it:

| Candidate | Package / assembly version | Product version | Package SHA-256 | Embedded and built DLL SHA-256 |
|---|---|---|---|---|
| `os_sr_cact_pkg` | `1.0.18` / `1.0.18.0` | `1.0.18+bb3f1b4a09215c6192ebbda0966bc86d9fca3d91` | `73beafc8dadaa968576455aa98db55c592d5bb9e5b0d6127fda51b9bfed6b050` | `7d60cb8cacec97587b3610f95e374e2a268f7f73320d339fe58fde5c871a8ce9` |
| `os_sr_avqg_pkg` | `1.0.4` / `1.0.4.0` | `1.0.4+bb3f1b4a09215c6192ebbda0966bc86d9fca3d91` | `f761fa8f70c1e790c1d1408c26cc38b092182063d0450411d449fa965e6325b9` | `33166dc091e587d971314fa38f6543c9f5283b061e9d570f3479ff4564448ca5` |

Both packages have zero NuGet dependency entries. These are distinct local build
artifacts from the previously recorded candidates because their ProductVersion
contains the requested baseline revision; the earlier artifact records remain
historical and unchanged. The package files are build outputs, not checked-in or
deployed artifacts.

Focused offline validation passed: Availability Query SDK `1,183` checks; Candidate
Core SDK `1,138` adapter/guard assertions plus `469` synthetic-isolation assertions;
53 Flow/availability/Console-availability Node tests; and 385 Flow-preservation
checks. These suites use offline or synthetic fixtures; none verifies a live Graph
token, Production Flow execution, effective connector identity, or real calendar
results. The server provider still has `IsOperational=false`, and automatic booking
remains disabled.

**Historical provider decision and remaining release gates:** the owner later
resolved the provider choice in decision
`85538427c187fcc49b544692be5296ade985be2b`, selecting Microsoft Graph `getSchedule`.
That decision does not establish Production connection permission, credential
usability, effective runtime identity, or authorize Flow mutation or activation.
The definition-level action binding is now verified; the remaining operator gates
are to revalidate/re-authenticate only the existing approved connection, update the
30-minute interval to the reviewed 15-minute contract using the supported exact-ETag
method, prove preservation with complete postflight readback, and obtain separate
action-specific authorization before a controlled synthetic read-only test. Do not
grant permissions, activate the Flow, or enable booking.

## Scheduling 2.4 and Graph provider candidate (2026-12-08; source and package evidence)

**Status: Scheduling UI 2.4 is published; backend/provider deployment remains blocked.**
Owner decision
`85538427c187fcc49b544692be5296ade985be2b` selects Graph `getSchedule` as the
official availability provider. This decision approves the provider choice, not a
Production Flow update/activation, package deployment, or live calendar request. UI
publication was separately approved and verified above.

The final demo UI source is exactly the implementation merged at
`095819d63e3421a1abbaf326ab35871883bd7dc6`, based on the published 2.3 release. The
new [local manifest](CANDIDATE_CONSOLE_SCHEDULING_2_4_LOCAL_MANIFEST.json) pins three
WebResources and is explicitly not deployment eligible:

| WebResource | 2.3 published SHA-256 | 2.4 source SHA-256 |
|---|---|---|
| HTML | `989a6e075424c686d24d84f6776ec4251f3114664cfe27833f97c5498cb1b2cc` | `dd9ba67876c3938329726eec077136f7db7ca5fd01fa9512caaa5edea9ce223a` |
| CSS | `27cc97714eaf0e254891ecda227e132443d99f4839c6a5b873680d29d380ce93` | `27cc97714eaf0e254891ecda227e132443d99f4839c6a5b873680d29d380ce93` |
| JavaScript | `6947e6679d52d0b35c912f7b7d3c40b29659cfaba82c3e184cf912f540390f26` | `809468b7453930f791dfa1f12cc8a58583e76b4a4830dc58f6127890ff82ed93` |

It implements the approved TA → Room → Date → Load Availability → Select Time →
Confirm flow; contiguous selectable 15-minute Free slots or common-free windows with
exact-minute boundaries; separate, unmerged TA/Room intervals; automatic refresh on
TA/Room/Date changes; one confirmation for the availability-backed flow; and the
existing manual scheduling operation.
Because the real provider is not operational, the existing explicit manual fallback
is retained; its removal is gated on successful provider runtime acceptance. It does
not create calendar events or invitations. The separate release manifest
[CANDIDATE_CONSOLE_SCHEDULING_2_4_RELEASE_MANIFEST.json](CANDIDATE_CONSOLE_SCHEDULING_2_4_RELEASE_MANIFEST.json)
records the completed UI publication; it is not authorization for backend or Flow
changes.

Core `1.0.18` does not permit the NORMAL read-only availability query path required by
this UI. A source change was therefore made as Candidate Core `1.0.19`; it permits
only the query under the existing exact-organization/two-actor authorization and
Candidate Read checks, outside the pinned Development organization; it does not
require Candidate Write. Development requests remain blocked, and provider operation,
scheduling mutations, and booking remain fail-closed. The unsigned
.NET Framework 4.6.2 package was rebuilt after committing source `85bcfcb`:

| Package | Assembly/file version | Product version | Package SHA-256 | DLL SHA-256 |
|---|---|---|---|---|
| `os_sr_cact_pkg` 1.0.19 | `1.0.19.0` | `1.0.19+85bcfcbf1b4c83333b914f92661c3e1227e5f145` | `d381c3c8367800e4d28300f0ca9e5e82687be2caa2cad25f0a55816c089aeb29` | `4ae4cb04e48a2f76afe54bf15888806bb7185ea431d12e15da5b1004d3ff2526` |
| `os_sr_avqg_pkg` 1.0.4 | `1.0.4.0` | `1.0.4+bb3f1b4a09215c6192ebbda0966bc86d9fca3d91` | `f761fa8f70c1e790c1d1408c26cc38b092182063d0450411d449fa965e6325b9` | `33166dc091e587d971314fa38f6543c9f5283b061e9d570f3479ff4564448ca5` |

Both packages are unsigned and have no NuGet dependency entries. The Core assembly
contains `os_sr_cact.ObservedRound1V2`, `os_sr_cact.ApplyCandidateAction`,
`os_sr_cact.ProtectCandidateCore`, `os_sr_cact.SyntheticIsolationReadGuard`, and
`os_sr_cact.SyntheticIsolationGuard`. The Availability Query assembly contains
`os_sr_avqg.ProtectAvailabilityQuery`, `os_sr_avqg.CompleteAvailabilityQuery`, and
`os_sr_avqg.BookingRuntime.CandidateBookingApiPlugin`. The Core 1.0.19 Release rebuild
under SDK `10.0.404` succeeded with zero warnings and errors.

Offline checks passed: Round 1 SDK **175**; complete Candidate Core SDK **1,138**
adapter/guard assertions plus **469** synthetic-isolation assertions; Console
scheduling/availability suites **86**; Console isolation/policy **65**; synthetic
Graph-to-result API integration **15**; Flow integrity/logic **14**; Flow preservation
PowerShell **385**; the 2.3/2.4 guarded release-manifest test **34**; and Availability
Query SDK **1,183**. These checks do not establish live Graph identity, credential
usability, Flow execution, or Production state.

The local Flow source requests Graph `getSchedule` with 15-minute coverage and hands
the raw response to `os_sr_avq_complete.ProviderResponse`. The latest Production
definition read confirms that the Graph response is mapped to that API input, but
Production still requests 30-minute coverage. Effective connector identity,
credential usability, and runtime acceptance remain unverified.
`providerOperational` and external booking remain false. No Flow update, Graph
request, package dispatch, or business-data write was performed for this candidate.
No version-specific target-bound package release/rollback manifest was prepared. The
default `RELEASE_INPUT_MANIFEST.json` still pins a different package artifact, so it
must not be used to deploy either candidate.

The owner-approved `Scheduling24UiOnlyCompatibility` publication used the installed
Core `1.0.16.0` and AVQ `1.0.3.0`; its guarded Apply and published/current/served
hashes are recorded above. The separate backend-compatible candidate route targets
Core `1.0.19.0` and AVQ `1.0.4.0`, but neither package was dispatched. Do not rerun
UI publication.
The minimum provider sequence is: refresh the complete target Solution/security
baseline and prepare separate Core/AVQ target-bound manifests; obtain distinct
authorization for package deployment; update only `os_sr_avchk` while OFF using a
fresh exact-ETag conditional PATCH and verify full preservation; obtain separate
authorization for a controlled synthetic read-only test and any Flow activation;
verify effective identity, credential usability, 15-minute coverage, exact
`scheduleItems`, and the trusted result gate. Never enable booking or retry an
ambiguous operation.
See the [2.4 ALM procedure](ALM_DEPLOYMENT.md#scheduling-ui-24-and-graph-availability-candidate).

## Minute-precise Scheduling UI Production publication (2026-12-08)

**Status: PUBLISHED AND CURRENT/PUBLISHED/SERVED READBACK VERIFIED.** The owner-approved
release `2.3` was published to VN LMV IT Production during the confirmed
`2026-12-08T13:42:28+07:00`–`2026-12-08T15:42:28+07:00` window. The guarded updater
executed exactly three conditional WebResource PATCHes and one scoped WebResource-only
`PublishXml`; all four returned HTTP 204. It made no Site Map change, used no
Publish All, and performed zero automatic retries. The operation journal records
14 served GETs and reconciled current, published and served hashes for each resource.

| WebResource | Published version | Current = published = served SHA-256 |
|---|---:|---|
| HTML | `16050694` | `989a6e075424c686d24d84f6776ec4251f3114664cfe27833f97c5498cb1b2cc` |
| CSS | `16050683` | `27cc97714eaf0e254891ecda227e132443d99f4839c6a5b873680d29d380ce93` |
| JavaScript | `16050689` | `6947e6679d52d0b35c912f7b7d3c40b29659cfaba82c3e184cf912f540390f26` |

The published HTML contains the exact cache references `candidate-console.css?v=27cc97714eaf`
and `candidate-console.js?v=6947e6679d52`. The fresh read-only preflight at
`2026-12-08T06:48:43.3475913Z` had zero Production writes. Snapshot SHA-256:
`c2bd035251475b37316d235ce23e9b2877358d92384e5a7bb3bf785ddc3baae9`. The external
three-resource rollback backup manifest SHA-256 is
`e1993d2e4cc3931a3593036053bc7d6335c0482be188f78c4f69431e0f0c7b55`; all captured
bytes matched their manifest hashes. The external Apply journal
`minute-precise-ui-publish-20261208T134807.apply-journal.json` has SHA-256
`b54fec1f7e446d3ac771ccc82b2447f995aed585a94e3106b0cf47879c33f14c`.

The release is compatible with the installed Core `1.0.16.0`; it changes no backend,
Flow, security, configuration, or business data. Availability requests, online
scheduling writes, booking, and invitations remain disabled. Owner fresh-browser
acceptance remains pending. The backup is integrity-checked but LIVE rollback has not
been tested; recovery requires separate approval and fresh ETags. See the
[release manifest](CANDIDATE_CONSOLE_MINUTE_PRECISE_RELEASE_MANIFEST.json) and
[deployment procedure](ALM_DEPLOYMENT.md#minute-precise-scheduling-ui-production-publication).

## Scheduling backend and provider status (2026-12-07; separate from UI publication)

The existing Core `1.0.17` package remains available and its package SHA-256 was
verified as `c2b73924a7178ef953fe278cf17a1c015ba3c8c07e03ef3a1f2e354bdd4cee64`.
Focused SDK tests reproduced a fail-open detail-state defect in
[`Round1Availability.cs`](../solutions/CandidateCore/Round1Availability.cs): non-verified
`SuggestionsOnly` evidence could emit interval details as `Free`, while incomplete
coverage could omit interval gaps. Core now returns `Unknown` for all detailed
intervals unless coverage is `Complete` and provider status is `VerifiedFreeBusy`,
and rejects interval evidence that does not exactly and contiguously cover the
requested window.

The corrective source is commit
`ee7baa1d3a70546d8aa22b5c093159ce11743583`. Its offline Release rebuild under
.NET SDK `10.0.404` succeeded with zero warnings and errors, producing
`solutions/CandidateCorePackage/bin/Release/os_sr_cact_pkg.1.0.18.nupkg`
(package SHA-256 `7f7a7f4b6db0dd0b8b73ae0c02d668d5517cddd5870e292c291c4ac3b393db79`).
The `os_sr_cact` assembly and file versions are `1.0.18.0`; ProductVersion is
`1.0.18+ee7baa1d3a70546d8aa22b5c093159ce11743583`. The built and embedded DLL SHA-256
is `171cd1249b3e212f19ceaeff5d86c751b575a2971e998bc8023627109db7664b`; they match.
Reflection identified five plug-in types: `os_sr_cact.ApplyCandidateAction`,
`os_sr_cact.ObservedRound1V2`, `os_sr_cact.ProtectCandidateCore`,
`os_sr_cact.SyntheticIsolationGuard`, and
`os_sr_cact.SyntheticIsolationReadGuard`. The existing V1 operation handler remains
`ApplyCandidateAction`; including the separate V2 type does not register or activate
its API. The package is unsigned and has no external NuGet package dependencies. This
is an offline candidate only, not a Production deployment. The Console release
remains compatible with the actually installed Core `1.0.16.0`.

The latest read-only Flow inspection found `os_sr_avchk` in `Draft/Draft` state with
no Microsoft Graph/Outlook action. Existing connection objects do not prove a Flow
binding or effective runtime identity. The server provider still has
`IsOperational=false`, and the trusted result-handoff predicate remains mandatory.
Accordingly, real Outlook availability is not operational or verified: no live Graph
call, Flow activation, provider handoff, booking, or business-data write occurred.
Offline Graph `scheduleItems`/exact-minute tests are not live evidence. The minimum
next step is to complete and authorize the existing Flow's supported Outlook action
and trusted schema-v2 result handoff, verify its effective identities, then run a
controlled read-only availability test. Do not enable the provider or booking before
that verification.

Offline checks in this qualification: Candidate Core SDK `1,138` assertions plus
`469` synthetic-isolation assertions; Candidate Console Node suites `112` tests;
minute-precise release-gate tests `20`; Flow/Calendar integration Node tests `20`;
Availability Query SDK `1,183` checks; Flow preservation `385` checks; and Console
JavaScript syntax validation all passed. The broader Console PowerShell suite passed
`109` checks using the separately cached historical Core `1.0.10` package, whose
SHA-256 matches the pinned pagination manifest.

## Scheduling experience implementation (2026-12-07; offline source only)

The owner-approved scheduling UX now has source changes in the Candidate Console and
Availability Query path: merged common-free windows, minute-precision start/end inputs,
configured whole-minute durations, separate per-calendar Busy/Free/Unknown details, and
exact-interval revalidation immediately before the existing automatic scheduling action.
The Graph adapter uses `scheduleItems` timestamps for exact conflicts and treats the
15-minute `availabilityView` only as coverage evidence; unexplained non-free coverage
remains Unknown. Historical release pins remain unchanged; current local Console hashes
are recorded in the [local-only source manifest](CANDIDATE_CONSOLE_SYNTHETIC_LIST_LOCAL_MANIFEST.json).

**This is not live NORMAL-mode availability or booking.** The server provider and trusted
handoff remain fail-closed, the deployed Flow/connection state was not changed, no live
Graph calls or Dataverse writes were made, and the Console booking confirmation remains
disabled. The exact-minute implementation is source/test evidence only; it does not
establish that a current Production Flow can return or persist this schema.

**Offline package qualification:** from source commit
`27a13afc31de49b8a84d523e7db3a004ac83de99`, both Release rebuilds completed under
.NET SDK 10.0.404 with zero warnings or errors. Core package
`solutions/CandidateCorePackage/bin/Release/os_sr_cact_pkg.1.0.17.nupkg` has SHA-256
`c2b73924a7178ef953fe278cf17a1c015ba3c8c07e03ef3a1f2e354bdd4cee64`. Its `os_sr_cact`
assembly/file version is `1.0.17.0`, ProductVersion is
`1.0.17+27a13afc31de49b8a84d523e7db3a004ac83de99`, and its built and embedded DLL
SHA-256 is `54df9c7ee0b4f7a59dac464f7e9538ad835e9460bb16de78a5b16670811d59f2`.
Availability Query package
`solutions/AvailabilityQuery/bin/Release/os_sr_avqg_pkg.1.0.4.nupkg` has SHA-256
`c12894386e1c159875163ed3a593a4fc1b9988807c0e5765c12b26e8827e111e`. Its `os_sr_avqg`
assembly/file version is `1.0.4.0`, ProductVersion is
`1.0.4+27a13afc31de49b8a84d523e7db3a004ac83de99`, and its built and embedded DLL
SHA-256 is `8b2a116cc41a76becf13a6574241b3223188bb03379ab753f231866961282cc0`. Both
packages target .NET Framework 4.6.2 and have empty NuGet dependency groups.

The focused Node suites passed (97 tests), Candidate Console static checks passed
(109), Flow preservation checks passed (385), Availability Query SDK checks passed
(1,183), and Candidate Core SDK checks passed (1,138 plus 469 synthetic-isolation
assertions). The Flow integration test validates schema-v2 merged windows and separate
TA/Room interval evidence, including exact 09:07–09:43 Busy boundaries and a custom
50-minute duration. Its separate legacy availability-panel harness fails closed on
the v2 result shape; that script is not loaded by the current Candidate Console HTML.

**Remaining provider gate:** `AsyncRound1AvailabilityProvider.IsOperational` remains
hard-coded false, and both read and revalidation paths require the server-verified
`TrustedResultHandoffVerified` predicate. No authorized runtime binding, Graph
`scheduleItems` response, or normal-mode result handoff was verified here. Do not enable
the provider or represent these synthetic fixtures as real availability; the minimum
next step is authorized read-only verification of the existing Flow's effective
Dataverse and Microsoft 365 connection identities and schema-v2 result handoff, followed
by the existing guarded provider-activation qualification. Flow activation, WebResource
publication, booking, and Production changes remain separate authorized actions.

## Production deployment attempt (2026-12-07; incomplete)

The owner approval and submission-quiescence confirmation were present. The guarded Production Apply was invoked exactly once with the qualified Core 1.0.16 package and locally prepared v2 policy. It returned `DEPLOYMENT_OUTCOME_AMBIGUOUS_REQUIRES_RECONCILIATION` / `PACKAGE_UPDATER_INTERNAL_FAILURE` after one package dispatch, zero configuration dispatches, and zero retries. Do not rerun Apply.

The external Apply journal records a PAC-success classification and package topology predicates including `assemblyVersionUpdated=true`, `modifiedOnAdvanced=true`, and `securityBaselineUnchanged=true`; it also records `serverPackageBytesAvailable=false`, so exact installed-package bytes are not verified. The updater did not complete configuration activation. Inspection of the Apply path shows its journal lacks the `normalBusinessConfiguration` section needed by the activation function.

The first guarded `-Mode Reconcile` attempt returned `DEPLOYMENT_NOT_DISPATCHED` / `PACKAGE_DISPATCH_JOURNAL_NOT_RECONCILABLE` with zero network operations; the original journal hash remained unchanged. A subsequent guarded read-only Production Preflight performed 32 network operations and returned `DEPLOYMENT_NOT_DISPATCHED` / `PACKAGE_TARGET_IDENTITY_MISMATCH`. Its baseline validation accepted the captured v1 configuration before the package-baseline comparison failed after the assembly update. These are historical outcomes; the journal incompatibility was corrected offline in commit `7624893119f2c52198bbb92bd69b5376c2aaf43f`.

**Corrected read-only reconciliation (2026-12-07):** `-Mode Reconcile` completed as `CORE_1_0_16_INSTALLED_V1_CONFIGURATION_REMAINS_ACTIVE`. It made 48 read-only requests and one PAC identity check (49 network operations total); the PAC version check also passed. There were zero package dispatches, zero configuration dispatches, zero retries, and no source-journal write. The original Apply journal SHA-256 was `6b55f7a2eb57c24ae62b047ba3c4f2e123d7ffa6abd3ef844dc32d461501c88f` both before and after reconciliation. Separate output evidence was written with SHA-256 `7ed7371ee28c71caa002d938f2d3f27bd3ff5d87597e46899316ff01d61e55fa`.

The reconciliation established the package installation from the original PAC-success record and reconciled package topology; observed assembly version is `1.0.16.0`. Server package bytes were unavailable, so exact installed-package bytes and the artifact hash on the server are **not verified**. The protected v1 configuration remains active with value hash `537685e64a07503ac522bea82537637944bdbaaffe4f91d7ab3f22d5c2223565`; v2 activation and recovery were not dispatched. The corrected updater's focused offline suite passed 121 assertions before this read-only run.

At this reconciliation checkpoint, submissions remained paused. No controlled UAT or business-operation Custom API calls had been made; reconciliation changed no business records, roles, or configuration. Calendar remained disabled. The later owner-authorized configuration-only continuation and its result are recorded below.

## Owner-approved configuration-only continuation (2026-12-07; completed, UAT blocked)

Using the owner-approved continuation, the updater conditionally activated the previously verified v2 policy with ETag protection and verified its readback. The policy SHA-256 was `14a2ab718fe64300fc9e4415fcc678aa852b5579fe40c3d55788b92e12a55c2c`. The durable continuation journal records `activationState=VERIFIED`, zero package dispatches, and zero retries; its SHA-256 is `097dc2e8a9d2fbaaa0606b2b557346a6cfc397aa8f858404f55594414d94a672`. The configuration-only route performed one conditional configuration dispatch. It did not rerun Apply or dispatch the package.

An independent read-only Reconcile returned `CORE_1_0_16_AND_V2_CONFIGURATION_READBACK_CONFIRMED` after 49 network operations, with zero package dispatches, configuration dispatches, or retries. Its evidence SHA-256 is `53013357f91b117c3cfc4cfc18d8c311394aa7fa592644bf9720e26b2faa9eab`. It established Core assembly version `1.0.16.0` from the original PAC-success record and reconciled topology; `exactInstalledPackageBytesVerified=false`, so no claim is made that server bytes match the local artifact hash. The original Apply journal remains unchanged at SHA-256 `6b55f7a2eb57c24ae62b047ba3c4f2e123d7ffa6abd3ef844dc32d461501c88f`.

The focused updater regression suite passed 124 assertions, including durable continuation journaling, ambiguous-outcome handling, zero package redispatch, and refusal to replay an existing continuation journal. `git diff --check` passed.

**Controlled Admin UAT has not started.** The active PAC identity matches the approved BSO User 2, and the same account is selected in Az.Accounts. However, Dataverse `WhoAmI` from the selected token resolves to a different user and organization than the PAC identity and approved Production target. All four existing Az contexts for that PAC account were checked read-only; none matched, and the original local context was restored. The managed Dataverse catalog also does not expose the private `os_sr_cact` API. No business-operation API call or Candidate, Call Log, Interview Schedule, History, or Receipt write was made.

Submissions remain paused and Calendar remains disabled. The minimum next step is to restore or select an existing authorized Az.Accounts context whose Dataverse `WhoAmI` matches both the active PAC BSO User 2 and the approved Production organization, then repeat the identity-only check. Do not invoke UAT or use another identity/write path until that exact caller binding is verified. Do not rerun Apply, redispatch the package, or repeat configuration activation.

## Production-to-Production Core qualification (2026-12-07)

The [owner's correction](PRODUCT_DECISIONS.md#production-to-production-delivery-owner-correction-2026-12-06) identifies both the current and future destination environments as Production. Earlier DEV labels describe tooling or historical records, not an authorization to use DEV exceptions on the current target. Future destination identities, sharing, connections and acceptance are separate from current-target qualification.

The [package updater](../scripts/Update-BsoRsCandidatePluginPackage.ps1) supports `PROD` read-only Preflight, guarded assembly-only Apply, read-only reconciliation, and coordinated recovery. Its Production approval input binds owner approval, target, package and rollback hashes, v2 policy hash, backup/recovery confirmation, and rollback-plan confirmation to the requested action; an unrelated managed Solution archive is not required for this existing-package-only update. Solution imports retain their separate import gate. Preflight and Apply validate the exact target, topology, full 106-row membership and security baseline; Apply repeats freshness/security checks, dispatches once to the existing package record, then conditionally activates v2 with the current row ETag and verifies readback. Reconcile reports package/configuration state without writing. Recover accepts only the manifest-pinned 1.0.13 package, a target-bound prior journal with locally DPAPI-protected captured v1 configuration, a new journal, and a recovery-action approval; it rechecks topology/security and restores v1 through a conditional ETag update and readback. The protected baseline must explicitly say `PRODUCTION`, not the historical DEV classification. Offline regression tests exercise these controls; they do not prove live compatibility or authorize deployment.

**Read-only Production qualification:** the target-bound PAC/Dataverse security snapshot matched the two owner-approved BSO identities and their enabled status. BSO User 1 retains the ordinary BSO role plus its existing baseline roles, with 12 effective Core privileges at Basic depth and no plugin-bypass privilege. BSO User 2 retains the BSO role and existing Basic User/System Administrator team access; all 43 relevant effective Core privileges matched protected evidence, including the approved administrator's Global native/bypass capabilities. This is residual platform-administrator capability, not an application authorization path. The canonical BSO role still matches its source definition and has no protected direct Create/Write; Reference Admin remains unassigned. The live Solution membership is exactly 106 rows with SHA-256 `0a567003617988905efa88bce6601c26818aa90c73bafffe0130026e3fa88f44`. The fresh security fingerprint is `9a2f749560123b0297c51f80e0890df1f591736a3e3778d39e9344d7308f240e`; the candidate manifest and protected local Production baseline now use it.

The pre-deployment guarded Production Preflight returned `PROD_ASSEMBLY_PATCH_PREFLIGHT_READY_NOT_DISPATCHED` (`PROD_ASSEMBLY_PATCH_PREFLIGHT_READY`). It completed 49 read-only Dataverse requests and one PAC identity check (50 network operations), verifying the existing package/API/handler topology, 25-input/11-output API contract, all 50 legacy guard steps disabled, the 106-row membership, unchanged BSO security map, and unassigned Reference Admin role. That checkpoint had zero dispatches, retries, and journal writes. A later one-shot Apply attempt and its incomplete outcome are recorded above; Preflight is not deployment approval or runtime acceptance.

The [portable builder](../scripts/Build-BsoRsPortableSolution.ps1) takes the separately qualified Core 1.0.16 package and verifies both package and embedded assembly hashes. The 24 checked-in roots are ten entities, two roles, one Custom Page, seven WebResources, one sitemap, one app and two choices. Compared with the historical 20-root authored set, the four additions are Reference Admin, the Custom Page, and the two Recruitment Dashboard WebResources. Dashboard payloads exist locally, but the declared Custom Page has no local `CanvasApps` source; the builder stops with `CANVAS_APP_SOURCE_MISSING` and produces no artifact. The XML has no explicit package root; inclusion of the package and dependencies in an eventual round-trip remains to be demonstrated, not assumed. No export or import was performed. The source Solution version is `1.0.0.1`; it must not be presented as the observed current `1.0.0.4` or as a managed destination release.

The Console fixtures now model the paginated list GET and SingleUserDev page contract. The synthetic paginated Candidate filter also retains the existing linked-reference predicates; these client filters are not authorization. The current Console changes are [local-only](CANDIDATE_CONSOLE_SYNTHETIC_LIST_LOCAL_MANIFEST.json), not deployed, and historical release pins are unchanged. [Git attributes](../.gitattributes) require LF checkout for Console text resources so their byte-based cache tokens remain stable on Windows. Seven focused Node suites passed 149 tests with LF resources. The PowerShell Console suite passed 109 checks using a separately cached, hash-matched historical 1.0.10 package. The historical Production-readiness and release-source suites stop on their old 21-root assertions. These do not qualify live Console behavior.

The v2 policy and action-specific Apply approval were prepared as protected local inputs and used for the single attempt recorded above; their contents remain outside Git. Shared-record access and transaction behavior remain unverified. Calendar activation remains separate and disabled.

### Production package command reference (pre-dispatch; superseded)

The examples below describe the pre-dispatch command contract only. They are not authorization to run Apply. Apply has already been invoked once; do not retry it. The initial Reconcile attempt was rejected, but the corrected read-only reconciliation completed as recorded above. Any new Reconcile approval must be separate from the Apply approval and bind `sourceJournalSha256` to the exact source journal; do not reuse the stale pre-correction Reconcile approval. Keep target values, approval inputs, policy contents, and journals outside Git. The protected baseline is classified `PRODUCTION` and contains the verified 106-row membership and security fingerprint.

```powershell
$repo = (Get-Location).Path # corrective branch worktree root
$updater = Join-Path $repo 'scripts\Update-BsoRsCandidatePluginPackage.ps1'
$inputs = @{
    TargetProfile = 'PROD'
    OrganizationUrl = $env:BSO_TARGET_URL
    ExpectedEnvironmentId = $env:BSO_ENVIRONMENT_ID
    ExpectedOrganizationId = $env:BSO_ORGANIZATION_ID
    ArtifactPath = $env:BSO_CORE_1016_PACKAGE
    ExpectedPackageSha256 = '5067a2292132d64190749371db89e494c46ffcb59cfbf6fa97303f228c80521e'
    ExpectedAssemblySha256 = '626c80b0c8d730dfd4ea47e7f39646b2308ff12ed79327733f8317efe060fa6b'
    ReleaseManifestPath = Join-Path $repo 'docs\CANDIDATE_CORE_1.0.16_RELEASE_MANIFEST.json'
    RollbackArtifactPath = $env:BSO_CORE_1013_ROLLBACK
    ExpectedPackageUniqueName = 'os_sr_cact_pkg'
    ExpectedHandlerTypeName = 'os_sr_cact.ApplyCandidateAction'
    ExpectedTargetBaselinePath = $env:BSO_PROTECTED_BASELINE
    JournalPath = $env:BSO_NEW_EXTERNAL_JOURNAL
    AssemblyOnlyPatch = $true
}
& $updater -Mode Preflight @inputs
```

The single Apply attempt used the locally prepared policy and schema-v1 action approval; their exact values and hashes are intentionally not copied here. The following Apply example is historical protocol reference only and must not be run again for the current journal:

```powershell
$inputs.NormalBusinessPolicyPath = $env:BSO_CORE_1016_V2_POLICY
$inputs.ApprovalEvidencePath = $env:BSO_PRODUCTION_DEPLOY_APPROVAL
& $updater -Mode Apply @inputs
```

For an ambiguous outcome after Apply, never rerun Apply. Use the existing Apply journal and a separate read-only approval JSON whose `operation` is `CORE_PACKAGE_CONFIGURATION_READ_ONLY_RECONCILIATION`:

```powershell
$reconcileInputs = $inputs.Clone()
$reconcileInputs.JournalPath = $env:BSO_CORE_1016_SOURCE_JOURNAL
$reconcileInputs.ApprovalEvidencePath = $env:BSO_PRODUCTION_RECONCILE_APPROVAL
& $updater -Mode Reconcile @reconcileInputs
```

For separately approved recovery, the source Apply journal must contain the protected captured v1 configuration. Use a fresh recovery journal and an approval JSON whose `operation` is `CORE_1_0_13_AND_V1_CONFIGURATION_RECOVERY`:

```powershell
$recovery = $inputs.Clone()
$recovery.ArtifactPath = $env:BSO_CORE_1013_ROLLBACK
$recovery.ExpectedPackageSha256 = '8615d30b01f3f6355b4b6e9af9d7bd63d33aeb6782d001a4998125c0dd85f2a5'
$recovery.ExpectedAssemblySha256 = '6cc51afd285a3023565f03066c533121e07c20f8135956320e176fc71378cc23'
$recovery.RollbackArtifactPath = $recovery.ArtifactPath
$recovery.RecoverySourceJournalPath = $env:BSO_CORE_1016_SOURCE_JOURNAL
$recovery.ApprovalEvidencePath = $env:BSO_PRODUCTION_RECOVERY_APPROVAL
$recovery.JournalPath = $env:BSO_NEW_RECOVERY_JOURNAL
& $updater -Mode Recover @recovery
```

These are guarded commands, not authorization to run Apply, Reconcile, or Recover. The migration and rollback constraints are in the [rollback plan](ROLLBACK_PLAN.md#core-1016-coordinated-configuration-and-package-recovery). Calendar activation remains separate.

## Corrective NORMAL business authorization (source-only, 2026-12-07)

**1.0.16 qualification:** the unsigned V1-compatible package was built from clean detached source commit `7a378e1bc2a37efc653c39a7eaf23da13e1cf6fa`. Package SHA-256 is `5067a2292132d64190749371db89e494c46ffcb59cfbf6fa97303f228c80521e`; embedded DLL SHA-256 is `626c80b0c8d730dfd4ea47e7f39646b2308ff12ed79327733f8317efe060fa6b`. Assembly/file version is `1.0.16.0`, ProductVersion identifies that source commit, and reflection found exactly the four V1 plug-in types. The [candidate manifest](CANDIDATE_CORE_1.0.16_RELEASE_MANIFEST.json) now pins the fresh Production security fingerprint, verified 106-row membership, and verified 1.0.13 rollback. Guarded Production Preflight passed without dispatch. This is not Apply, v2 activation, or runtime acceptance.

The full SDK harness passed 1,138 synthetic assertions, the operation harness passed 325 synthetic assertions, and the package updater tests passed 84 assertions. Fresh Production evidence confirmed both approved BSO assignments, enabled status, role mappings, and relevant effective Core privileges. BSO User 1 has the ordinary Basic-depth Core scope and no plugin-bypass privilege; BSO User 2's owner-approved System Administrator team access includes Global data and plugin-bypass privileges. The ordinary role still has no protected direct Create/Write. This does not establish shared-record access, transaction isolation, or runtime guard compatibility; Calendar qualification remains separate.

The separate corrective branch implements an explicitly enabled two-principal, exact-organization policy for the full NORMAL Candidate Core lifecycle. Create requires a configured initiating actor; mutation of an existing Candidate additionally requires effective record Read and either system-user ownership or existing effective record Write. The existing bounded SYSTEM mutation matrix, receipt and history contracts remain in place. The former native Create/Write prerequisites are not used by this v2 policy. Synthetic authorization and Calendar activation remain separate.

The [owner's 2026-12-06 decision](PRODUCT_DECISIONS.md#two-user-core-authorization-owner-decision-2026-12-06) distinguishes ordinary BSO direct-write restrictions from an approved administrator's residual native platform capabilities. The updater checks the canonical BSO role and security fingerprint; it does not require that an administrator have no administrative capabilities. No updater security check has been removed.

The existing `os_sr_ncrcfg` v1 value does not activate this policy: replacing the package before the separately authorized v2 configuration is effective would block NORMAL operations. The 1.0.15 source also rejects v2, so switching the configuration first blocks its NORMAL operations; rollback to 1.0.13 likewise needs its compatible configuration. An authorized coordinated rollout and recovery sequence is therefore required. The v2 format, protected administration and fail-closed behavior are described in the [Candidate Core contract](../solutions/CandidateCore/README.md#normal-business-authorization-1016-corrective-source-not-deployed). The read-only Production snapshot now verifies the approved identities, configuration-independent role mappings, and ordinary-user effective restrictions. Shared-record scope/concurrency and runtime guard compatibility remain unverified. No live permissions, configuration, registrations, or data were changed.

The [coordinated migration and rollback sequence](ROLLBACK_PLAN.md#core-1016-coordinated-configuration-and-package-recovery) identifies both blocked intermediate states. The guarded conditional v2 update and exact-package recovery are implemented and offline-tested, but have not been executed or rehearsed against Production. The older v1-only release deployer is not a v2 activation or 1.0.13 recovery tool.

The frozen 1.0.15 and verified 1.0.13 rollback remain unchanged. A separate unsigned 1.0.16 build from uncommitted source has package SHA-256 `2ed47a51a6644bc9e4b6e92bfda5f46d22aecb265c2a478662a87e39c10f0139` and embedded DLL SHA-256 `e16277fd04fb03c8af037ee75a50ec8d49aa0313d39f61765d02fd99cd4680ec`. The existing updater offline Plan validated it without network operations or dispatch, but its source/ProductVersion provenance is incomplete; it is not the package selected by the candidate manifest and must not replace the qualified `5067a229…` artifact. The Plan-only local inputs are not deployment approval. The later owner-approved reconciliation of the 106-row membership and security fingerprint supersedes the earlier 96-row statement below.

## Core 1.0.15 V1-compatibility candidate (offline qualified; target Preflight blocked)

**Status: offline candidate qualified; exact-target Preflight remains blocked. No Apply, target mutation, deployment, or release approval occurred.** The candidate-specific [manifest](CANDIDATE_CORE_1.0.15_RELEASE_MANIFEST.json) records the frozen source and verified package/rollback artifacts.

The final unsigned package was rebuilt once at frozen source `ef7ce72b2d257ba7a85a103c9cfb1c98c812c828`. Package SHA-256 is `7350c261b4852c02abd3329e59cdbd614a978db3569e793994cae48a86f09e65`; embedded DLL SHA-256 is `8e48b87c76346b2bd2172319f054cccb05f2201f9ffd8bbca04f0fc3a22fde32`. Assembly and file versions are `1.0.15.0`, ProductVersion is `1.0.15+ef7ce72b2d257ba7a85a103c9cfb1c98c812c828`, and the assembly contains exactly the four V1-compatible plug-in types. The existing offline updater Plan passed with the exact rollback package SHA-256 `8615d30b01f3f6355b4b6e9af9d7bd63d33aeb6782d001a4998125c0dd85f2a5`; it performed zero network operations.

The initial read-only Preflight stopped at `PACKAGE_TARGET_IDENTITY_MISMATCH`. The exact stale predicate was the updater's comparison of live Solution version `1.0.0.4` with the candidate manifest's old `1.0.0.1` pin. The verified Solution ID and `srapp` identity/state matched the protected baseline. The retained encrypted capture also matches the baseline's package, assembly, handler, V1 API contract, and 50 disabled guard steps. The manifest's Solution version pin was updated to the independently verified `1.0.0.4`; no updater code or protected baseline was changed.

The subsequent read-only Preflight returned `PACKAGE_TOPOLOGY_PREFLIGHT_FAILED` after 29 read-only Dataverse requests and one PAC identity check (`NetworkOperations=30`). Dispatch, prior dispatch, retry, and journal counts were zero; credentials and raw fault text were not logged. The blocking topology predicate is the Solution membership fingerprint: the target has 106 membership rows, while the candidate manifest and protected baseline pin 96. The membership fingerprint also differs. The component-level delta has not been reconciled, so the membership pins were not changed. This is a separate release gate; do not Apply or relax the baseline until the delta is independently explained and approved. No source-code assumption was implicated.

## Calendar create-timeout reconciliation (source only)

After an unknown create outcome, the booking coordinator performs one
correlation lookup and verifies the returned event and its ID-bound readback
against the intent, time, required participants and meeting mode before
continuing the existing confirmation path. Missing, ambiguous, failed or
mismatched lookup remains Indeterminate without an attendee update or event
reference. This is not a provider-origin assertion or proof that a delayed
provider call has quiesced. Automatic booking and its Stage 2 gates remain
disabled; the checks use synthetic transport and are not live evidence.

The owner reported a Windows offline Release build of
`os_sr_cact_pkg.1.0.13.nupkg` (71,773 bytes, SHA-256
`062ff58014671ce25036a296cbf22436b5c123e4be77d21ba09a263eb4aba3c9`)
containing `os_sr_cact.dll` 1.0.13.0 (176,640 bytes, SHA-256
`487776c44949be5ff7579cf6dd28105e5805640378c86054b2a76a11ef7527f5`).
These bytes were not independently inspected here; the binary includes V2 as
well as V1. They differ from the historical installed 1.0.13 artifact pins
below, and must not be substituted into that immutable manifest. A separate
reviewed candidate needs a supported new artifact/assembly version and rebuilt
hashes, verified plug-in types and API/security baseline, target identity,
and protected rollback evidence. The registered package record version is
distinct from the artifact and assembly versions. No new manifest or Plan is
qualified by the reported hashes alone, and no target operation was performed.

## Core 1.0.14 offline candidate (2026-12-06)

The technical lead selected package version **1.0.14** and assembly/file
version **1.0.14.0** for offline qualification only. The
[package project](../solutions/CandidateCorePackage/CandidateCore.Package.csproj)
retains its package and assembly identities, net462 target and unsigned
policy; no API, registration or provider gate is changed. The artifact has
not been built or independently inspected here. It contains current source,
including V2, and is not a V1-only build. Offline selection is not deployment
approval or proof of target compatibility.

On Windows, at the reviewed source commit and after offline restoration of
the existing dependencies, use PowerShell 7.4 from the repository root:

```powershell
dotnet build .\solutions\CandidateCorePackage\CandidateCore.Package.csproj -c Release -t:Rebuild --no-restore
if ($LASTEXITCODE -ne 0) { throw 'Package rebuild failed' }
$package = (Resolve-Path .\solutions\CandidateCorePackage\bin\Release\os_sr_cact_pkg.1.0.14.nupkg).Path
Get-Item -LiteralPath $package | Select-Object Name, Length
Get-FileHash -LiteralPath $package -Algorithm SHA256
$zip = [IO.Compression.ZipFile]::OpenRead($package)
$dll = Join-Path ([IO.Path]::GetTempPath()) ("os_sr_cact-inspect-{0}.dll" -f [guid]::NewGuid().ToString('N'))
try {
    $zip.Entries | Select-Object FullName, Length
    $reader = [IO.StreamReader]::new($zip.GetEntry('os_sr_cact_pkg.nuspec').Open())
    try { $reader.ReadToEnd() } finally { $reader.Dispose() }
    $inputStream = $zip.GetEntry('lib/net462/os_sr_cact.dll').Open()
    $outputStream = [IO.File]::Create($dll)
    try { $inputStream.CopyTo($outputStream) } finally { $outputStream.Dispose(); $inputStream.Dispose() }
    Get-Item -LiteralPath $dll | Select-Object Length
    Get-FileHash -LiteralPath $dll -Algorithm SHA256
    [Reflection.AssemblyName]::GetAssemblyName($dll) | Format-List Name, Version, FullName
    [Diagnostics.FileVersionInfo]::GetVersionInfo($dll) | Format-List FileVersion, ProductVersion
} finally {
    $zip.Dispose()
    if (Test-Path -LiteralPath $dll) { Remove-Item -LiteralPath $dll -Force }
}
```

Record the actual package and embedded DLL hashes, lengths, nuspec identity,
assembly/file/product versions and unsigned identity. A separate reviewed
manifest must specify the solution and package identities, actual artifact and
assembly hashes/versions, handler and expected plug-in types, `customApi`
`NO_CHANGE` decision and metadata fingerprint, `patchDeployment` operation
`EXISTING_PLUGINPACKAGE_ASSEMBLY_REPLACEMENT`, zero security writes, only
`EXISTING_PLUGINPACKAGE_CONTENT` as allowed mutation, the verified security
baseline hash, and the actual protected rollback artifact and its versions and
hashes. The historical 1.0.13 manifest is not a candidate or approval. The
existing updater checks artifact details and required types; the registered
package-record version must be verified separately rather than assumed equal
to 1.0.14. A new reviewable manifest cannot be finalized until those inputs
exist.

Once those inputs are independently supplied and reviewed, the existing
offline Plan can be run with the following variables set to their real values:
`$manifestPath`, `$rollbackPath`, `$organizationUrl`, `$environmentId`,
`$organizationId`, and `$journalPath`. Set `$packageHash` and `$assemblyHash`
to the lowercase hashes obtained above. Do not populate them with placeholders
or reuse historical evidence as a current baseline:

```powershell
& .\scripts\Update-BsoRsCandidatePluginPackage.ps1 -Mode Plan -TargetProfile DEV `
  -DevelopmentSourceAheadOfFrozenRelease -AssemblyOnlyPatch `
  -ExpectedEnvironmentDisplayName 'VN LMV IT' -OrganizationUrl $organizationUrl `
  -ExpectedEnvironmentId $environmentId -ExpectedOrganizationId $organizationId `
  -ArtifactPath $package -ExpectedPackageSha256 $packageHash -ExpectedAssemblySha256 $assemblyHash `
  -ExpectedPackageUniqueName 'os_sr_cact_pkg' -ExpectedHandlerTypeName 'os_sr_cact.ApplyCandidateAction' `
  -ExpectedSolutionUniqueName 'os_sr_bso_rs_support' -ReleaseManifestPath $manifestPath `
  -RollbackArtifactPath $rollbackPath -JournalPath $journalPath
```

Plan validates local artifact and rollback bytes, versions and expected types
without network, PAC identity checks, dispatch or journal writes; it briefly
writes an extracted DLL to the local temporary directory. A successful Plan
is not target verification or permission to apply. Fresh target package,
handler, API, effective-access, security and rollback evidence and separate
authorization remain required. No Plan or target operation has been run.
For a future **separately authorized** DEV read-only preflight, use the same
arguments as the Plan above, replace `-Mode Plan` with `-Mode Preflight`,
and add `-ExpectedDevelopmentBaselinePath $baselinePath` for the newly
reviewed baseline. This connects and performs PAC identity and target
topology/security reads; it does not dispatch the package. Verify the actual
V1 `os_sr_cact` handler, execute privilege and complete request/response
metadata against the approved contract, not just counts: the historical
manual-fallback manifest records 25 inputs and 11 outputs, but is not fresh
target evidence. Also reconcile the installed package record/assembly/type
linkage and versions, effective rights and rollback bytes. No read is
authorized by the offline Plan.

## Read-only availability calculation (source only)

The separately buildable [availability calculator](../solutions/AvailabilityReadOnly/README.md)
uses the existing Graph slot rules to produce untrusted previews from supplied
responses. It makes no connector or Dataverse calls, and its verified-result
entrypoint fails closed. Optional Graph context metadata and schedule items
overlapping the query boundary are handled by the shared evaluator; neither
establishes provider origin. The existing completion API still accepts
writer-supplied response data, so authenticated connector-to-completion
provenance, effective identity and registration privileges remain unverified.
This is not an independently releasable availability service.

## Observed Reschedule V2 (source only)

The Console and SDK host contain a proposed observed-Schedule V2 transport
for manual Reschedule. The Console compares the displayed Schedule ID and
ETag to the authorized read and blocks blind resubmission after an uncertain
dispatch. The host checks caller access, binds the observation to the receipt,
and uses existing transaction and conditional-write logic. A source-only
real reservation boundary verifies schedule-linked manual proof and releases
claims transactionally; synthetic SDK tests exercise it, including manual
scheduling followed by Reschedule and exact replay. The boundary remains
unbound to the public host, and the Console disables Reschedule. This does
not change deployed V1, register an API, check calendar
availability, or create a booking. Target privilege, transaction, and
concurrency behavior remain unverified; modeled race tests do not establish
live overlapping isolation.

## P0 combined runtime integration (2026-12-04; source only)

The owner approved an offline design using exact half-open resource intervals:
manual scheduling retains valid non-grid times, while automatic booking retains
its existing grid and Free-only requirements. Resource serialization,
backfill, key activation and transaction isolation require explicit live
verification before enabling this design. Adjacent intervals do not overlap.
The existing manual path remains in force while the runtime gate is off.

**Offline composition update:** Source adapters now compose the v1 API,
capability grant, Core intent and receipt, exact-interval reservations and
work-item enqueue within a transaction-scoped SDK invocation. An offline
synthetic SDK harness exercises Online and Onsite submission, rollback and
replay through those source components. It does not execute the worker or
provider or confirm a booking, and does not establish Dataverse isolation.
The host must supply trusted scope, writer and shared-boundary policies;
the caller Write-access requirement is not established for the BSO role.

The combined source is a draft, not an installed or registered runtime.
A gated manual reservation adapter, keyed reference provenance and independent
readback verification are present as source, with synthetic checks. The
public manual path remains unchanged: there is no approved host binding.
The gated adapter rejects cancellation and releases manual Reschedule claims
only with schedule-linked proof; missing claims do not establish backfill.
Backfill, every competing scheduling path and live isolation still require
verification.

The owner approved an immutable snapshot with separate mutable concurrency
state. Source now supports a bound v2 digest using the original intent
version as historical provenance and separately resolves the current version.
The resolver and key are not bound to a production host; the existing Stage 1
composition still permits legacy unkeyed fingerprints when no policy is
supplied. Such rows cannot satisfy v2 verification and need migration or
rejection before enabling runtime.

The worker/coordinator dispatch and Stage 2 claim, checkpoint and outcome
entrypoints remain disabled. A source proof store can verify and consume
preseeded synthetic MAC-bound rows, but issuance and authenticated provider
handoff are unavailable. The bound event checkpoint now requires the intended
row identity and version and uses the validated version for its conditional
update rather than rereading and adopting a newer version. The direct terminal
persistence methods now require an intent ID and expected version, use that
version for their conditional update, and include both in the receipt
fingerprint. Direct confirmed persistence optionally uses conditional technical
field writes on Candidate, Career, Location and TA in deterministic order,
followed by reference readback; CV URL is Candidate-owned. The Candidate status
CAS then uses the version read after its own fence write. Failed, indeterminate
and reconciliation-required outcomes can use the same source fence without a
Candidate status transition; if references or Candidate have drifted, that
outcome is rejected and reconciliation remains necessary. The legacy direct
test path without reference versions remains unfenced and is not an approved
runtime path. The owner approved URL-reference-only scope for CP1.1-A.2 on
4 December 2026. Fenced outcomes require the explicit `candidate-url-v1`
contract and the exact Candidate-owned URL, alongside the expected Candidate
identity and row version. Bound provenance uses a separate keyed URL-v3 domain;
prior v1/v2 evidence is not silently converted and old bound work must fail
closed pending an approved migration. Earlier fenced terminal receipt
fingerprints likewise do not replay under the new contract; legacy unfenced
test fingerprints are unchanged. External file identity and content
verification are deferred, not satisfied: unchanged URL does not establish
unchanged bytes, and no external content is locked. Synthetic Online and
Offline tests exercise the source path and modeled waiting writers after commit
and rollback, not Dataverse isolation or an authenticated snapshot. Terminal dispatcher commands
remain disabled: the expected versions and full immutable snapshot are not yet
authenticated, and live fence metadata, write privileges, auditing and locking
semantics have not been verified. External CV content behind the URL is not
protected by a Candidate row lock. The proposed Stage 2
operations are disabled rather than claiming those races are resolved.
There is no complete worker host or atomic
Candidate/Schedule/history/receipt/work outcome transaction.
The partial Console/SDK harness does not execute Graph or confirm a booking,
and must not be reported as a full end-to-end success. Acquisition/manual
scheduling replay after its reservation has been released fails closed.
Exact manual Reschedule replay instead verifies the released claims and their
schedule-linked proof.
Provider calls must remain outside transactions; a lease or an empty provider
lookup cannot prove that a delayed external call is quiescent. Uncertain
provider outcomes require reconciliation and retain reservations. Production
booking and the availability provider remain disabled. No tenant, connector,
schema, role, Flow, or deployment changes are implied by this source.

## P0 combined booking source integration (2026-12-04; offline only)

**Status: executable synthetic integration source; no registered or live booking service.**
The owner-approved offline architecture is implemented across the existing
booking coordinator, Candidate Core persistence store, Graph transport, and
Candidate Console contract. `CandidateCoreCalendarBookingLifecycle` maps the
coordinator lifecycle and V2 provider-attempt claim to typed Candidate Core
commands. The SDK-backed store validates claim bindings against persisted
intent and current Candidate/reference context, uses row-version compare-and-
swap before provider creation, records event identifiers write-once, and
atomically commits confirmed schedule, Candidate, history, and receipt state.
The external provider stage is separate from those short transactional stages.

`CandidateBookingContractService` implements the Console v1 capability, submit,
and status contract with per-request authorization, scoped version/mode/time
checks, active-operation recheck, bounded capability expiry, and exact
operation replay. The source now uses `DataverseBookingCapabilityGrantStore`:
it stores only token hashes, requires a proposed unique Candidate key, and
consumes grants with row-version compare-and-swap. A new capability invalidates
the prior row for that Candidate; revocation and operation binding are
implemented in source. The offline integration uses a synthetic SDK service
to exercise store recreation, expiry, revocation, same-operation replay, and
competing consumption. This synthetic store does not establish Dataverse
alternate-key or transaction behavior.

The Console sends the server-issued capability token and waits for persisted
readback before displaying confirmation. A line-oriented offline host composes
the service with the SDK-backed store, coordinator, Graph request mapping,
and synthetic conditional connector; its transaction assertion rejects
provider I/O while an SDK transaction is active. The integrated harness
exercises Online and Onsite success, replay, changed fingerprints, and
capability expiry. The persistence harness also exercises claim races, stale
Candidate/reference checks, forged outcome rejection, and rollback. These
synthetic tests do not establish live connector or Dataverse behavior.

**Remaining runtime gates:** production command dispatchers and API/plug-in
registration are absent; the proposed grant schema, unique keys, permissions,
and trusted runtime identity bindings are not approved or enabled. The
Candidate/Round and shared TA/room time-slot reservation is not implemented;
check-then-create and manual-schedule races remain. The synthetic connector
verifies request mapping and conditional `If-Match` behavior only; effective
URL, timeout, redirect, and header-preservation guarantees of a real connector
remain unverified. The Console consumer and booking composition remain disabled
by default.
`IsOperational=false`, manual scheduling, the BSO verifier, and B1/B2 gates are
unchanged. No Graph/Outlook/Teams calls, tenant reads or writes, invitations,
registration, role changes, deployment, or production enablement occurred.
See [Workstream A](P0_BOOKING_WORKSTREAM_A.md),
[Workstream B](P0_BOOKING_WORKSTREAM_B.md),
[Workstream C](P0_BOOKING_WORKSTREAM_C.md), and
[Workstream D](P0_BOOKING_WORKSTREAM_D.md) for related gates.

The [source-candidate manifest](P0_BOOKING_SOURCE_CANDIDATE_MANIFEST.json)
pins the exact PR46 overlay provenance and incremental source hashes. Its local
validator is [Test-BsoRsBookingSourceCandidate.ps1](../scripts/Test-BsoRsBookingSourceCandidate.ps1).
It explicitly records that a package/export is unavailable and that the source
is not eligible for deployment; it does not replace the existing solution
builder or authorize a package, publish, or import.

**Focused local validation (2026-12-04):**

- `dotnet run --project tests/BookingPersistence/BookingPersistence.Tests.csproj`: **80 assertions passed**; compiles source-linked Candidate Core/AvailabilityQuery sources.
- `node --test tests/CandidateConsoleBookingApi.test.cjs tests/CandidateConsoleBookingContext.test.cjs`: **12/12 passed**.
- `node --test tests/CheckCalendar.Integration.test.cjs`: **13/13 passed**.
- `node --test tests/CandidateConsoleScheduling.test.cjs`: **40/40 passed**.
- `pwsh -NoProfile -File scripts/Test-BsoRsBookingSourceCandidate.ps1`: `SOURCE_CANDIDATE_VALIDATION_PASSED` (47 overlaid paths, 12 pinned incremental files, deployment ineligible).
- `git diff --check`: passed.

These harnesses use synthetic identities, records, and an intercepted provider
only.

The separate net48 SDK harness was not run:

- `dotnet run --project tests/AvailabilityQuerySdk/AvailabilityQuerySdk.Tests.csproj` exited 1 with NU5128 treated as an error (the package declares net462 without a matching `lib/ref` assembly).
- `dotnet build solutions/AvailabilityQuery/AvailabilityQuery.csproj --no-restore` exited 1 with MSB3644 because net462 reference assemblies are unavailable.

The pending Windows workflow was not approved or bypassed. The Phase 2.2D
local-only manifest and Console cache references match current local asset
bytes; historical release manifests and pins remain unchanged.

## Phase 2.2D owner-authorized live follow-up (2026-12-02; 14:14-14:16 UTC)

**Status: no deployment or live availability acceptance; fail-closed behavior remains.** This fresh read-only follow-up supersedes the earlier statement below that the official BSO session was not verified.

- The authenticated BSO-scoped `VerifySyntheticIsolation` call returned HTTP 400 `SYNTHETIC_CALLER_PRIVILEGES_REJECTED`. The API does not disclose whether the rejected condition was a missing required table-read privilege, a read depth above Basic, or an effective privilege on the denylist in [SyntheticIsolation.cs](../solutions/CandidateCore/SyntheticIsolation.cs). No Candidate lifecycle action was sent; the authorized BSO synthetic Candidate remains absent. Do not bypass this guard or change roles under the current authorization.
- The approved TA and Room references remain active and mapped to the approved calendars. No availability request or provider call was made.
- The unmanaged solution is still `1.0.0.4`. The existing `os_sr_avchk` is Draft/Draft and OFF with no active workflow. Its exported definition contains the Graph `InvokeHttp` / `getSchedule` path. The referenced Dataverse and HTTP-with-Entra connection-reference records are Active, but their effective runtime identities were not verified: Power Platform CLI flow/connection reads timed out, and the Maker details page confirmed OFF without exposing the effective connection binding. No activation was attempted.
- `os_sr_avq_complete` is Active with 10 request parameters, including optional String `ProviderResponse`, and its String result output.
- The verified post-import `1.0.0.4` export was reused to build unmanaged solution `1.0.0.5` with exactly two roots: the existing Flow and Custom API. PAC pack/unpack round-trip validation passed through the [Phase 2.2D builder](../scripts/Build-BsoRsAvailabilityPhase22D.ps1). The package remains outside the repository and was not imported.
- Live Candidate Console availability resources remain on earlier versions: availability script `14759348` (2026-11-05), environment configuration `14951666` and policy `14951671` (2026-11-17). The Phase 2.2D Console configuration is not deployed; no verified slots are displayed. Confirm Booking and Online schedule writes remain disabled; Manual Scheduling is preserved.
- No Candidate/Schedule writes, solution imports, Flow activation, availability requests, Graph calls, calendar mutations, invitations, commits, or pushes occurred.

**Remaining external gates:** the existing restricted-caller verifier must accept the authorized BSO context without weakening its controls, and the effective Graph/Dataverse connection identities must be verified before activation. Only then can real Online/Offline acceptance be run and availability exposed.

## Phase 2.2D current LIVE status (2026-12-02)

**Fresh LIVE workflow readback (read-only, 2026-12-02):** an explicit-target query returned `os_sr_avchk` with state and status `Draft`. This supersedes the earlier post-import statement that the Flow was Active; the prior import/export evidence does not establish its current runnable state. No Flow activation, provider execution, Graph request, availability request, or business-data write was performed in this check. The existing `RequesterUserId` and `ResultWriterUserId` were previously reconciled as distinct and matching the owner's final identity decision; neither was changed.

**Synthetic scope and calendar mapping (read-only, 2026-12-02):** the existing Candidate in `Waiting Manual Scheduling` belongs to the separate owner `SingleUserDev` scope, not the official BSO's synthetic scope. No official-BSO-scoped synthetic root Candidate is available for acceptance; do not reuse the other scope's Candidate, or create/reassign Candidate or Schedule records to bypass isolation. The existing authorized TA and Room references resolve to the approved test calendars. No availability request or provider call was made. An authenticated browser session for the official BSO was not verified.

**Local source implementation; not deployed:** Candidate Core now separates synthetic-scoped read-only availability requests from schedule-mutation readiness. An unscoped query is rejected; a scoped request still requires the existing synthetic profile, caller, Candidate status, active-reference, and authorized-read checks. The capability response enables only that controlled request path, while `IsOperational` remains false and schedule writes remain fail-closed. The Candidate Console accepts only fresh `Complete` / `VerifiedFreeBusy` evidence for display and does not treat it as schedule-write authorization. `CompleteAvailabilityQuery` now requires the raw Graph `ProviderResponse` for `Available` and `NoSlots` terminal results. The local `TrustedResultHandoffVerified(row, ...)` validates requester ownership/creation, a distinct direct writer, absence of on-behalf modifiers, terminal status, timestamps, and row version; its enforcement depends on the guarded AVQ completion component being deployed. None of these source changes has been deployed or verified at runtime.

**Acceptance remains blocked:** the live Flow is Draft, the official BSO synthetic scope is unavailable, and no official BSO session was verified. The deployed Candidate Core remains the previously read version; the live trusted result handoff and Graph runtime identity therefore remain unverified. No actual Online or Offline result was obtained or displayed. Confirm Booking, automatic schedule writes, and calendar event operations remain disabled; Manual Scheduling and existing Console actions are unchanged. No Candidate/Schedule writes, calendar mutations, or invitations were performed.

**Focused local validation (2026-12-02):** Candidate Core SDK passed **972** assertions, including **175** focused Round 1 checks and the synthetic-scoped read-request fixture; Availability Query SDK passed **890** checks; Candidate Console scheduling passed **40/40** tests and `CandidateConsole.Tests.ps1` passed **109** static checks; `git diff --check` passed. These offline checks do not prove deployment, Flow activation, BSO authentication, effective connection identity, Graph permissions, or live availability.

**Custom Page import side effect (read-only follow-up):** pre/post exports show the same `AppVersion` and identical `.msapp` SHA-256 (`EAFB8DF84C0ADFEEBAC537119F57A3D932058948939D84161D75A514AFB29D60`). The `workflowEntityId` and `new_sharedwebcontents_8b646` logical reference are unchanged, and the referenced `ATSuggAvailabilityBridge` workflow and connection reference are Active. The app metadata's `sharedConnectionId` and `workflowName` values changed. This is consistent with import-time connection metadata remapping, with no binary change or demonstrated functional regression; page-level runtime behavior was not exercised, so harmlessness is not proven. No corrective write was made.

The solution import used `--publish-changes`, and PAC reported “Publishing All Customizations.” Avoid another broad publish or speculative restoration of the Custom Page metadata.

The targeted Flow integrity suite passed **5/5**; the two-root solution package passed PAC pack/unpack and import, and post-import readback confirmed the Flow/API delta. Source and post-import export show unsupported secure-data flags absent from `If`, `Scope`, and `Foreach`, with secure inputs/outputs retained on the Graph HTTP action. Full run-history masking and the Flow's effective runtime identity remain unverified. Earlier Availability Query SDK (890 assertions), Candidate Core SDK (963 assertions), and Release build results are recorded below as prior offline validation, not live acceptance.

## Historical Phase 2.2C UI polish and Phase 2.2D source status (as of 2026-12-01; superseded by current status above)

**Historical Phase 2.2D Graph transport source status (as of 2026-12-01; current LIVE status is above).** Local `os_sr_avchk` source uses the existing HTTP with Microsoft Entra ID connector reference to call Graph `POST /v1.0/me/calendar/getSchedule`. The local Flow/API/plugin changes were not then deployed; the later post-import report was subsequently contradicted by the fresh Draft-state readback above. No `os_sr_avchk` runtime call or weekday Online/Offline acceptance has been performed.

**Release packaging blocker:** the checked-in portable-solution builder does not stage the `AvailabilityQuery` Flow definition or plug-in project; its root manifest does not include the `os_sr_avchk` Flow. The Release build emits the assembly DLL only, and the local Custom API metadata is a delta rather than a fresh complete export of the existing API. No deployment archive was created from these incomplete sources. The required exact-target confirmation for live operations was also not received.

Candidate Core still reports availability as non-operational because `TrustedResultHandoffVerified()` remains false. The Console therefore remains disabled for provider requests; Confirm Booking and Online schedule writes remain disabled, and Manual Scheduling is unchanged. The local-only Console source snapshot is [Phase 2.2D local manifest](CANDIDATE_CONSOLE_PHASE_2_2D_LOCAL_MANIFEST.json).

**Owner-supplied Graph transport evidence (2026-12-01):** the existing separate `getSchedule` test Flow returned HTTP 200 for a read-only Graph `getSchedule` request. Both requested calendars returned sixteen zero-coded intervals, no per-calendar errors, and the response timezone was SE Asia Standard Time; an overlapping TA schedule item was explicitly `free`. The requested date was Saturday, 2026-12-19, so this is not the required weekday acceptance. This proves transport feasibility for that separate test Flow only; it does not prove the `os_sr_avchk` runtime identity, permissions, result handoff, or coverage for a valid weekday.

The last recorded live inventory showed the production Flow and its Outlook/Dataverse connection references present/connected, but did not establish effective mailbox authorization or DLP classifications. The DLP policy detail read returned HTTP 403. The separate test Flow used an invoker-bound HTTP-with-Entra connection reference. Run-history listing showed successful test-Flow runs, but run-detail retrieval returned HTTP 403 and the portal action-detail panel did not load the request/response. At that checkpoint, live `os_sr_avchk` had no Graph connection binding and retained `FindMeetingTimes_V2`; current LIVE state has not been re-read for this implementation.

**Read-only transport recheck (2026-12-01):** Microsoft's Office 365 Outlook connector reference does not document a "Send an HTTP request" action. The existing test Flow uses the separate HTTP with Microsoft Entra ID connector's `Invoke an HTTP request` action for `POST /v1.0/me/calendar/getSchedule`. Its owner-supplied HTTP 200 demonstrates this transport works through that Flow; its invoker connection reference still leaves the effective runtime identity and scope unverified. Live `os_sr_avchk` remains Activated and retains `FindMeetingTimes_V2` as its only provider operation.

The earlier Azure CLI delegated-token attempt for `https://graph.microsoft.com/Calendars.ReadBasic` failed before issuing a token with `AADSTS65002` because the Azure CLI first-party client is not preauthorized for that request. This is a CLI-client limitation, not evidence that the existing HTTP-with-Entra connection lacks Graph permission; the owner-supplied Flow response demonstrates a successful read through the separate test Flow only. Do not repeat the CLI attempt or request new consent based on it. The actual `os_sr_avchk` connection binding, effective runtime identity, trusted result-writer handoff, and weekday Online/Offline results remain unverified.

Focused offline validation for this local implementation passed: 890 Availability Query SDK assertions, 22 Flow behavior/integrity tests, and 963 Candidate Core SDK assertions; the Release build had zero warnings/errors. JSON/XML parsing and `git diff --check` also passed. These checks do not prove a live Flow, connector binding, effective identity, mailbox permission, provider result, trusted handoff, or deployment. No Candidate/Schedule writes, calendar mutations, invitations, or real provider calls were made.

**Published and independently verified; owner browser acceptance pending.** The Candidate Console makes the native Online/Offline radios equal-width and responsive, with selected, hover, keyboard focus and disabled styling. The provider-unavailable message uses the requested Vietnamese copy; technical state and fail-closed behavior are unchanged. The historical [corrective source snapshot](CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_LOCAL_MANIFEST.json) pins three resources to the Phase 2.2C ancestor; the separate [corrective release manifest](CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_RELEASE_MANIFEST.json) records publication.

On 2026-11-30, PAC identity, exact target, source, Phase 2.2C ancestor, backup integrity and fresh ETag preflight passed. The owner coordination receipt at `2026-11-30T21:12:29.0066105+07:00` was within the 15-minute limit for each write. Three conditional PATCHes and one exact-three-ID scoped `PublishXml` each returned HTTP 204, with zero retries. Independent readback at `2026-11-30T14:17:02.5077825Z` verified current, published and served hashes, published component states and cache references:

| Resource | Version | Current = published = served SHA-256 |
|---|---:|---|
| HTML | `15896607` | `18916a06106b62b55669a90bb531ba3bec90e543f77ee02f160e2fd1554fabcc` |
| CSS | `15896597` | `5a70ee6e3a218a351a6e546e446f303f8bf95a2b4662c2e5b457bda3f192eacd` |
| JavaScript | `15896602` | `e48fcb905870c5fd84b56d49b2c21a092a56d81c85569599d97a1e44a408b6c9` |

Journal SHA-256: `b9427508f742102ed1a08f5955997bc0780f106628f94297765a3f7d62a5816c`; independent readback SHA-256: `fd42e032f6a9e089207d926995c4c2cb7772ede773e96b492bca05d957af58f5`; recovery manifest SHA-256: `d852e96d6c9fffed2f4dd96280d5c0031e932360062aa98fdeb27c6bafb410c7`. The backup is not a tested LIVE restore; rollback requires separate approval and fresh ETags. No business writes, provider calls or invitations were dispatched.

**Historical Phase 2.2D remaining-integration checklist (as of 2026-12-01; current blocker is described above):**

1. Local [selection and intersection](../solutions/CandidateCore/Round1Availability.cs), the request API and [asynchronous adapter](../solutions/CandidateCore/AsyncRound1AvailabilityProvider.cs) distinguish Online TA-only from Offline TA + Room. The Graph adapter, Flow definition and `ProviderResponse` API source are implemented locally and pass focused offline checks, but they are not deployed. `TrustedResultHandoffVerified()` remains false.
2. Verify the current LIVE `os_sr_avchk` definition and connection binding, then verify the effective runtime provider and result-writer identities. The owner-supplied HTTP 200 was from a separate test Flow and is not evidence for the production Flow's identity or permissions. Do not impersonate the BSO through a fixed connection.
3. Execute controlled weekday Online and Offline tests through the actual `os_sr_avchk` path. Confirm exact TA-only / TA+Room calendars, full 16-interval coverage, timezone, strict-Free interpretation, freshness, failure behavior, correlation, row version and reference drift. The offline fixtures and Flow harness are not runtime acceptance.
4. Only after the actual guarded result handoff is deployed and verified may Candidate Core advertise availability as operational. Preserve UI generation invalidation and server-side freshness/reference checks. Confirm Booking, calendar event writes, invitations and automatic schedule writes remain disabled.

The prior Phase 2.2C acceptance recorded 38 scheduling/source tests, one isolated synthetic Chromium test, 108 Console static checks and 17 corrective release checks. Current Phase 2.2D local checks are reported above and do not replace the historical Phase 2.2C deployed hashes.

## Phase 2.2C automatic slot discovery UI (published; acceptance pending)

**Historical status: PUBLISHED AND INDEPENDENTLY VERIFIED; superseded by the corrective polish above.** The existing Candidate Console's Schedule Round 1 form places Scheduling method first, retains a read-only Candidate context, keeps one Interview Date control, and removes the visible Verify availability button. Availability inputs are checked against the loaded authorized active references; changes clear selected slots/evidence and advance a request generation. Complete eligible Offline inputs are debounced before any availability request, and the callback rechecks input completeness, current generation, and backend capability. Busy, Unknown, failed, stale, and provider-unavailable states keep slots non-selectable. Existing Manual Scheduling and unrelated Candidate Console actions remain in place.

The verified Phase 2.2B backend remains fail-closed: its trusted-result handoff is not verified, and its contract does not support Online TA-only availability. Therefore the UI reports `ProviderUnavailable`, sends no provider request, and keeps all slots, Confirm Booking, and Online schedule writes disabled. The release does not activate the provider, add mock availability, or use `ATSuggAvailabilityBridge` as a fallback.

The [Phase 2.2C source-preparation snapshot](CANDIDATE_CONSOLE_PHASE_2_2C_LOCAL_MANIFEST.json) and [Phase 2.2C release manifest](CANDIDATE_CONSOLE_PHASE_2_2C_RELEASE_MANIFEST.json) record the historical ancestor. Phase 2.2A and 2.2B release records remain unchanged.

On 2026-11-30 the owner confirmed exclusive publisher coordination, observed at `2026-11-30T20:26:10.6227362+07:00`. Immediate target, backup, source, ETag and Phase 2.2B ancestor checks passed. Three conditional PATCHes and one exact-three-ID scoped `PublishXml` each returned HTTP 204; no retries, business writes, provider calls, invitations or unrelated changes were dispatched. Independent readback at `2026-11-30T13:30:54.3330360Z` found current, published and served hashes identical to the release pins, with component state published and cache references verified:

| Resource | Version | Current = published = served SHA-256 |
|---|---:|---|
| HTML | `15896489` | `22085837a06e14b0c57d9d79b28d95c6da4cd737c9977b48d81e326c3463f1fa` |
| CSS | `15896479` | `856c19cbaa7b4e841e37190843249f827bab30c27d37f6f7302a76c2e8581b54` |
| JavaScript | `15896484` | `efc9af3ae083924fc5289b0ada02e8133e5d23f0fbe662123932c4b68c5e2f0d` |

Deployment journal SHA-256: `bfe1139eb399e1e3820bec8c7cc4db390250b6ee752ed907795e6fd3537ed344`; independent readback evidence SHA-256: `9ce547147f60eba56e7415d46134290cfcdf4dad6780960e44b090d5571db73f`. Recovery backup bytes were verified; LIVE rollback remains untested and requires separate approval and fresh ETags.

On 2026-11-30, fresh `pac auth who` and `pac org who` checks succeeded and matched the pinned VN LMV IT organization and Environment IDs. The authenticated read-only helper verified `srapp`, the Solution, and the exact three WebResource IDs and memberships. Current/unpublished, published, and independently served hashes matched the Phase 2.2B pins for all three; versions and ETags matched, and no selected-resource drafts were observed. A fresh complete three-resource recovery package was captured outside the repository, including original bytes, ID mappings, versions, ETags, hashes, and draft state. Its manifest SHA-256 is `bacb56080fe8a2854dc91fde2e53be5e778c1fcf9838e6de2849c8e6c0c70c89`. LIVE rollback is not tested and requires separate approval and fresh ETags.

The read-only helper initially exposed three local compatibility defects: it treated the published Phase 2.2B baseline as a required draft, used an inconsistent served-hash property for recovery, and rejected the normalized resource order during backup creation. These were corrected and tested. Backend mode-aware availability, trusted result handoff, and owner browser acceptance remain separate dependencies. See [ALM Deployment](ALM_DEPLOYMENT.md#phase-22c-manifest-driven-deployer-preparation).

**Final release attempt, 2026-11-30:** The owner confirmed exclusive coordination; it was observed at `2026-11-30T20:07:17.8222159+07:00`. Fresh read-only preflight again matched Phase 2.2B current/published/served hashes with no selected-resource drafts, and both the previous and newly captured recovery packages passed independent validation. The backup manifest SHA-256 is `ddecdbd01d8fa66d23e78fc7203e8430f159d3b72dc29d02ef91fa0084911a1f`. The helper rejected the coordination window before any LIVE write with `CANDIDATE_CONSOLE_PHASE_2_2B_WINDOW_EVIDENCE_INVALID`: PowerShell converted ISO timestamps into `DateTime` values and a subsequent string cast used the local culture. No PATCH or `PublishXml` was dispatched.

The local correction reads coordination timestamps as JSON strings without changing their offset or provenance, rejects duplicate or missing coordination fields, and retains invariant `DateTimeOffset` validation and the 15-minute gate. The earlier failed attempt and subsequent read-only reconciliation preceded the successful release described above.

Offline validation: `pwsh -NoLogo -NoProfile -File .\tests\CandidateConsoleReleaseManifest.Tests.ps1` passed **56** scenarios, including timestamp serialization and freshness under `en-US` and `vi-VN`; `pwsh -NoLogo -NoProfile -File .\tests\CandidateConsole.Tests.ps1` passed **107** checks; `node --test .\tests\CandidateConsoleScheduling.test.cjs` passed **37/37**. JavaScript syntax checks passed. `BsoRsReleaseSource.Tests.ps1` still fails its existing `P0 adds only the exported Reference Admin role root` assertion; no Solution, security-role, or P0 files were changed in this Phase 2.2C work.

## Phase 2.2B segmented UI release (2026-11-30)

**Status: PHASE_2_2B_PUBLISHED_AND_INDEPENDENTLY_VERIFIED; OWNER BROWSER ACCEPTANCE PENDING.** The owner-approved UI-only release was completed with one exact-three-WebResource `PublishXml` at `2026-11-30T15:01:28.499419+07:00` (HTTP 204); the publish-only continuation issued zero PATCHes and no retries. The [Phase 2.2B release manifest](CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_MANIFEST.json) now records `PUBLISHED` and preserves the Phase 2.2A baseline and hashes. Scope remained limited to the existing Candidate Console HTML, JavaScript, and CSS. No backend, Flow, Custom Page, environment configuration, schema, security, app navigation, business-record, provider, or invitation changes were made. Source/readback verification is not interactive owner browser acceptance.

Fresh PAC `org who`, Solution, app, and FetchXML reads on 2026-11-30 confirmed the supplied target as VN LMV IT, `srapp`, Solution `os_sr_bso_rs_support` version `1.0.0.1`, and the three existing WebResource IDs/versions. Direct authenticated current, published, and served GETs at `2026-11-30T06:10:51.3707764Z` all match the Phase 2.2A baseline; current and published versions/states agree, with zero drafts:

| WebResource | WebResource ID | Published version | Phase 2.2A current / published / served SHA-256 | Drafts |
|---|---|---:|---|---:|
| `candidate-console.html` | `d83e5079-ced1-f111-a05a-7c1e52376817` | `15826421` | `674a070297198672eaad5e36d6e304fe81459f7a635cff923529fd852124d658` | 0 |
| `candidate-console.css` | `dbf3efa7-ced1-f111-a05a-002248a1ba20` | `15826411` | `9878bdb7fa25c172b80557534827a68edbd28c169f9f75ea543abef6d3ece629` | 0 |
| `candidate-console.js` | `564803aa-ced1-f111-a05c-70a8a581cbfa` | `15826416` | `10dbff924e529cfa526f2e8992c88a21c41f279231849a4e2f8a5716d2d9fb7f` | 0 |

A read-only backup outside the repository and deployment payload at `phase-2.2b-live-backup-20261130T055445Z` was rechecked against this fresh read: all three payload hashes and original WebResource ID mappings match. The backup path was create-new and the files/manifest are marked read-only (not a tamper-proof archive). Backup manifest SHA-256: `5616cdb7626706c8155a6c0d79cfe746094e9c8215ce2efd4de43b9a0f6c9b1e`. A three-resource WebResource-only `PublishXml` body and original-ID restore mapping passed a local dry run. This does not test a LIVE restore; rollback was not executed and would require separate authorization plus fresh individual ETags.

The corrected read-only LIVE preflight completed at `2026-11-30T06:39:14.4779606Z`. PAC and Dataverse identified VN LMV IT, `srapp`, Solution `os_sr_bso_rs_support`, and the exact three pinned WebResource IDs and unique IDs. Current and published bytes, version numbers, and independently served bytes all matched the Phase 2.2A hashes in the table; no differing draft content was observed. The new external snapshot `phase-2.2b-live-predeploy-20261130T063913Z.json` contains exactly three original-ID payloads, is marked `NoProductionWrites`, and has SHA-256 `739fa8f9cac53d6ed419b32b2e4b4a061b98593c213955ae7528fd20bdac7a36`. It is read-only recovery evidence, not proof that LIVE rollback has been tested.

The fresh preflight at `2026-11-30T06:45:16.2396186Z` again passed against the Phase 2.2A hashes. It captured `phase-2.2b-final-predeploy-20261130T064515Z.json`, SHA-256 `2dd16c15bc33cc7f0c27bb7f02d6221a101037181e2161a2a17d8bdf5952d8cc`; all three source pins, original IDs, unique IDs, versions, and cache references matched. The first reconciliation failure was a deployer scope bug applying Phase 2.2B pins to unchanged environment/policy resources; it was corrected and tested.

**Partial attempt at `2026-11-30T06:47:20.1218209Z`:** the guarded deployer conditionally PATCHed only the approved HTML/CSS/JS WebResources. All three returned HTTP 204 and each current/draft GET readback matched the pinned local source. The operation journal records `PATCH=3`, `POST=0`, and `PublishXml=NOT_DISPATCHED`; journal SHA-256 is `f8fd58bd2b910ed3f25031f01244341470f3b93c98c4b345b96ff3cbcf4e29b4`. No unrelated resource, business record, provider, invitation, or rollback operation was touched.

**Read-only identity audit at `2026-11-30T07:15:23.0669257Z`:** current draft and published rows have distinct internal `webresourceidunique` values for all three approved WebResources, while stable `webresourceid`, exact name, display name, type, and one Solution membership match the pinned identity. The drafts are `componentstate=1`, each exactly one version above its published row, and have version-matched ETags. Current draft hashes match Phase 2.2B; published and served hashes still match Phase 2.2A. The complete six-resource inventory, including the known excluded availability module, matches the read-only audit; no competing content modification was observed after the acknowledged PATCHes. This supports an expected draft/published layer distinction, not a stable-resource identity conflict. Evidence is external at `phase-2.2b-identity-audit-20261130T1415+07.json`, SHA-256 `c72237c777168251b00567ed3f95baa8c4400de456f5bbb6dfa7b3a7a436f128`; the audit recorded `PATCH=0`, `POST=0`, `Writes=0`.

The deployer now has a distinct publish-only continuation: it performs no PATCH, checks exact stable identities and release hashes, requires matching ETags and the immediate unpublished-version relationship, validates the three-ID `PublishXml` scope, and independently reads current/published/served state afterward. Published layer-unique-ID change is allowed only on that post-publication readback; stable primary ID/name/type checks remain mandatory. The continuation also verifies the read-only three-resource backup bytes, ID mapping, 2.2A hashes, and rollback limitations. Regression tests cover layer-ID difference, stable-ID/name/type mismatches, draft/hash/ETag/version gates, exact scope, zero PATCH, and stale coordination rejection.

**Publish-only receipt and independent readback:** the fresh owner coordination attestation was received at `2026-11-30T14:46:55.618+07:00`, and the deployer's immediate pre-publish check at `15:01:28.499419+07:00` confirmed it was within the 15-minute freshness limit and the approved calendar window. The single scoped `PublishXml` returned HTTP 204 for exactly the three approved IDs; the operation journal records `POST=1` (the PublishXml dispatch), `PATCH=0`, and zero retries. The journal is `phase-2.2b-publish-only-20261130T150033953.json`, SHA-256 `9ac571218cb1542b24783cb0837d340772e26110ce0d9c0f00a7ee9991dc31a2`.

Independent read-only verification at `2026-11-30T08:06:41.8348001Z` reconciled the exact six-resource inventory and verified all three approved WebResources as published, with matching current, published, and served SHA-256 values:

| WebResource | WebResource ID | Version | Current / published / served SHA-256 |
|---|---|---:|---|
| `candidate-console.html` | `d83e5079-ced1-f111-a05a-7c1e52376817` | `15894657` | `1a35008a974c42e68ac80afedcb53f33dfc3fbf33a641ebea94a384921af1432` |
| `candidate-console.css` | `dbf3efa7-ced1-f111-a05a-002248a1ba20` | `15894647` | `b222deb57a2eab7d461b8baf2901091fc278a5921de54f198f2e5e0cc009abb3` |
| `candidate-console.js` | `564803aa-ced1-f111-a05c-70a8a581cbfa` | `15894652` | `998badeab4e53c0e12bae99a221cf277d9022dc56325190bca33a51303e56709` |

Audit evidence is `phase-2.2b-postpublish-identity-audit-20261130T150607816.json`, SHA-256 `128d24fee6ae10c22345a126b0a2425943fcce344b63754f6c4da5f23ebbb80c`; the audit recorded `PATCH=0`, `POST=0`, `Writes=0`, no errors, and all three published states verified. The served HTML's release references are `candidate-console.js?v=998badeab4e5` and `candidate-console.css?v=b222deb57a2e`. No unexpected draft or unrelated resource drift was found.

**Remaining acceptance and recovery limits:** the owner should open the existing `srapp` Candidate Console in a browser, hard-refresh or use a clean session, verify the Online/Offline segmented control and existing Candidate Console actions, and confirm no browser/runtime regression. This is owner acceptance only; it is not a request for another deployment. The external read-only backup remains integrity-checked, but LIVE rollback has not been tested and would require separate authorization plus fresh ETags. Availability, Confirm Booking, Online schedule writes, provider calls, and invitations remain disabled.

Offline validation: `CandidateConsole.Tests.ps1` passed **102** checks, focused `CandidateConsoleScheduling.test.cjs` passed **30/30**, and PowerShell parsing plus `git diff --check` passed. The previously documented `BsoRsReleaseSource.Tests.ps1` frozen Solution root-count failure (`P0 adds only the exported Reference Admin role root`) was not rerun; no Solution source was changed.

## Phase 2.2B local segmented-control implementation and availability gate (2026-11-25)

**Status: LOCAL UI CHANGE ONLY; NOT DEPLOYED.** The current local Candidate Console replaces the Interview Type dropdown with a native, required Online/Offline radio group presented as a segmented control. Native fieldset/legend and radio semantics provide the accessible group and keyboard interaction; checked and `:focus-visible` states are styled. Switching modes retains Candidate, Date, and TA, hides and clears Room for Online, requires Room for Offline, and invalidates prior slots/evidence. Online writes remain blocked; Confirm Booking, provider execution, and availability selection remain disabled without trusted evidence. Existing Offline Manual Scheduling behavior and unrelated Console actions were not changed.

At this 2026-11-25 local-implementation checkpoint, the HTML pinned JS `998badeab4e5` and CSS `b222deb57a2e`. Local source SHA-256 values were HTML `1a35008a974c42e68ac80afedcb53f33dfc3fbf33a641ebea94a384921af1432`, JS `998badeab4e53c0e12bae99a221cf277d9022dc56325190bca33a51303e56709`, and CSS `b222deb57a2eab7d461b8baf2901091fc278a5921de54f198f2e5e0cc009abb3`. The approved [Phase 2.2A release manifest](CANDIDATE_CONSOLE_PHASE_2_2A_RELEASE_MANIFEST.json) remains unchanged and records its then-deployed baseline; the separate [Phase 2.2B release manifest](CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_MANIFEST.json) later advanced from preparation to `PUBLISHED` after the independently verified 2026-11-30 deployment above. No deployment, publication, Flow edit, provider call, business write, or invitation occurred during the 2026-11-25 local-only checkpoint.

**Historical provider blocker at this 2026-11-25 checkpoint:** `AsyncRound1AvailabilityProvider.IsOperational` was guarded by `TrustedResultHandoffVerified()`, which returned `false` in that source version. The server therefore advertised `providerOperational=false` and failed closed before creating an availability request. Core 1.0.20's later local-source control and current deployment blockers are recorded at the top of this document; this historical observation does not describe the current source.

**Backend contract gaps (proposal only; no backend changes):** `GetRound1Availability` currently requires `LocationId`; `Round1Selection` requires a non-empty Room; request creation always writes `os_sr_avq_loc` and Onsite mode; the provider adapter constructs both Room and TA evidence; and `Round1Availability.Calculate` requires both resources. These paths cannot represent Online TA-only availability even though the reviewed Flow definition describes TA as `RequiredAttendees` and an empty `ResourceAttendees` list for Online. A separately reviewed mode-aware contract must make Room conditional only for Online, preserve strict active-reference validation for Offline TA+Room, carry mode/reference snapshots through the request and result correlation, and make the result validator prove the required participants' entire 30-minute interval. Unknown or absent coverage must remain nonselectable. The legacy `ATSuggAvailabilityBridge` contract still requires both Room and TA addresses and has no mode or correlation field; it is not a safe fallback.

**Operational evidence and unresolved dependencies:** a read-only PAC listing for the target reports `os_sr_avchk` as `Published/Published` (modified 2026-11-11), and `os_sr_avchk_outlook_cr` as an Active connection reference linked to an Office 365 connection object. Neither proves a successful Flow run, the current authenticated connection identity/health, privacy-safe run history, or provider result correctness. The available DLP listing did not establish the policy effective for this environment or the Outlook/Dataverse connector classifications. Effective privileges of the intended non-admin requester and restricted result writer remain unverified; the local role delta is explicitly proposed/unprovisioned. The local Flow contract identifies separate requester and DEV-owner writer/Outlook identities, not BSO impersonation; production identity remains undecided. No Flow was invoked and no provider request was made.

Before any availability activation, separately approve and implement the mode-aware API/schema/validator changes; verify the exact effective Flow state, connection owner and authentication, DLP scope/classifications, run-history secure settings, and least-privilege requester/writer permissions; then obtain bounded approval for sanitized synthetic runtime acceptance of Online TA-only and Offline TA+Room, correlated terminal results, and complete fresh intervals. These are dependencies, not completed implementation. Booking, schedule-write, and invitation behavior remains out of scope.

The owner deployment approval and time-bounded window are recorded in the release manifest. The guarded deployer now passes local validation and the fresh read-only preflight. Fresh owner/administrator confirmation that exclusive publisher coordination remains effective is still required immediately before a new preflight and any deployment write.

## Phase 2.2A controlled UI release (2026-11-25)

**Deployment status: SUCCESS; owner-observed fresh-session UI acceptance is pending.** The owner confirmed an exclusive LIVE publishing window covering interactive makers, automated deployment jobs, solution imports, and other authorized publishers through readback. The exact VN LMV IT target, `srapp`, and `os_sr_bso_rs_support` were verified. Deployment used the [Phase 2.2A release manifest](CANDIDATE_CONSOLE_PHASE_2_2A_RELEASE_MANIFEST.json) and changed only the three existing Candidate Console WebResources.

The read-only preflight first detected a stale local expected hash for the unchanged policy resource: frozen source-input pin `0cecc…` versus LIVE current/published/served `fbef…`. The [NORMAL-mode release manifest](CANDIDATE_CONSOLE_NORMAL_MODE_RELEASE_MANIFEST.json) records `fbef…` as the owner-approved deployed policy hash. The helper's read-only baseline pin was reconciled to that evidence; the policy resource was not updated. The environment configuration remained at current/published/served `94a268…`; its cache token matched the LIVE HTML at preflight.

Fresh source/current/published/served hashes and post-deployment versions:

| WebResource | WebResource ID | Published version | Approved SHA-256 | Current / published / served |
|---|---|---:|---|---|
| `candidate-console.html` | `d83e5079-ced1-f111-a05a-7c1e52376817` | `15826421` | `674a070297198672eaad5e36d6e304fe81459f7a635cff923529fd852124d658` | Match |
| `candidate-console.css` | `dbf3efa7-ced1-f111-a05a-002248a1ba20` | `15826411` | `9878bdb7fa25c172b80557534827a68edbd28c169f9f75ea543abef6d3ece629` | Match |
| `candidate-console.js` | `564803aa-ced1-f111-a05c-70a8a581cbfa` | `15826416` | `10dbff924e529cfa526f2e8992c88a21c41f279231849a4e2f8a5716d2d9fb7f` | Match |

Each resource received one conditional PATCH (HTTP 204). One scoped WebResource-only `PublishXml` for exactly these three IDs returned HTTP 204. Independent PAC FetchXML and authenticated current/published/served reads matched the manifest hashes; all component states are `0`, versions agree, and no unintended drafts remain. `PublishAllXml=0`, Site Map patches `0`, and automatic retries `0`.

The HTML now references `candidate-console.js?v=10dbff924e52` and `candidate-console.css?v=9878bdb7fa25`. Served responses returned `Cache-Control: private`; a fresh owner browser session is still needed to verify actual browser loading. The backup snapshot and deployment journal are outside the repository and deployment payload. The snapshot contains the three original current/published byte payloads, hashes, versions, and ID mappings; its SHA-256 is `b0a345158a38351f454cbe700dad633bbd0316363b777a8f1b6f9b2c613267dd`. Its restore mapping and three-ID publish payload were dry-run verified, and the journal rollback snapshot matches it. No LIVE rollback was executed or rehearsed; any restore requires separate approval and fresh ETags.

The release manifest and focused tests keep provider availability, selectable unverified slots, Confirm Booking, and Online schedule writes disabled. Manual Scheduling implementation was preserved. No Candidate/Schedule writes, provider requests, invitations, Flow, Custom Page, schema, role, identity, Site Map, or other component changes occurred.

Validation: `node --test .\tests\CandidateConsoleScheduling.test.cjs` (**28 passed**); `node --check` for the Console, environment, and policy JavaScript (**passed**); `pwsh -NoLogo -NoProfile -File .\tests\CandidateConsole.Tests.ps1` (**92 passed**); deployment helper parse and `git diff --check` (**passed**). The previously documented isolation suite remains **15/28** with the same 13 baseline failures; `BsoRsReleaseSource.Tests.ps1` still fails its unrelated frozen Solution root-count assertion. No security assertion was weakened.

**Owner acceptance pending:** in a fresh browser session, open the existing `srapp` Candidate Management page; verify the new HTML/JS/CSS requests and hashes, field order, one Date control, Online Room hidden/cleared, Offline Room required, TA required, availability and Confirm Booking disabled, and dashboard/history rendering. Do not save a Candidate or Schedule, invoke a provider, or send an invitation. Inspect the existing Manual Scheduling path without submitting a business change. Deployment evidence is recorded in the external session backup and journal; no commit or push was made.

## Historical Phase 2.2A LIVE release reconciliation (2026-11-25; before deployment preparation)

**Status: BLOCKED for deployment; read-only LIVE reconciliation and backup capture completed.** PAC identity and a delegated Dataverse `WhoAmI` matched the supplied target as VN LMV IT. Read-only metadata confirmed `srapp` and unmanaged solution `os_sr_bso_rs_support` version `1.0.0.1`. No business rows were read. No production resource was changed or published; no provider, booking, Flow, Custom Page, invitation, or rollback operation was executed.

The local Phase 2.2A changes are expected source-ahead differences, not LIVE drift. The fresh source/current/draft/published/served comparison is:

| WebResource | LIVE published version | Local source SHA-256 | LIVE current / published / served SHA-256 | LIVE draft |
|---|---:|---|---|---|
| `candidate-console.html` | `15695115` | `c8ebcfd097a6e289bcdcd2ddb58949ff30c541eba2e338a405f8d7ec7e2da32a` | `11e87c73005cdae155ec2e43e453e3b484815714a63638d2569575965a713e65` | Absent |
| `candidate-console.js` | `15695110` | `10dbff924e529cfa526f2e8992c88a21c41f279231849a4e2f8a5716d2d9fb7f` | `94fc532e7c85a0b20e08a1edf31105cafc4205440b707df5159508bfd8fd0719` | Absent |
| `candidate-console.css` | `14754315` | `9878bdb7fa25c172b80557534827a68edbd28c169f9f75ea543abef6d3ece629` | `6681994a0d57e46ed1b3f0be291556fba37be262f822c8b483d31d00f1130fde` | Absent |

For each resource, `RetrieveUnpublishedMultiple` returned one `componentstate=0` row; current bytes, published `webresourceset(id)` bytes, and exact served WebResource URL bytes have matching hashes. No draft (`componentstate=1`) was returned. All three LIVE hashes match the previously recorded Phase 2.1 baseline, so no unexpected LIVE content drift was found. The local HTML JS token `10dbff924e52` matches the local JS hash prefix; the LIVE HTML token `94fc532e7c85` matches the LIVE JS hash prefix. Replacing only the 12-hex JS cache token with `<CACHE_TOKEN>` yields local/LIVE HTML hashes `f1a6d2320171a8e14059f4af25130e209fbe92efaf7bb96e5115096f4831fdcd` and `332227d43c0e8ee958780f520d82447d5a166c8992a783d95668148d6b3d3e24`; the remaining difference is expected Phase 2.2A markup.

A read-only recovery capture is stored outside the repository and deployment payload in the active session file store. Its manifest records each WebResource ID, display name, published version, current/published/served hashes, original bytes, capture time, and restore procedure; every saved file was reread and hash-checked against its resource. A local restore-payload dry-run verified the exact original content-to-ID mappings and a three-ID WebResource-only `PublishXml` body. This does **not** prove Dataverse will accept the conditional restore or publication: no production `PATCH` or `PublishXml` is authorized. Therefore complete rollback feasibility remains **unverified**, and the release remains blocked. Any future restore requires separate approval, fresh individual-row ETags, the captured bytes, targeted `PublishXml` for these three IDs only, and current/published/served hash readback.

Direct served-resource GETs returned `Cache-Control: private`, `Last-Modified`, no `ETag`, and no explicit `max-age`/`no-cache`/`no-store`. The LIVE JS URL has a matching version query token; the CSS reference is unversioned. Browser caching through actual `srapp` navigation was not exercised. Before a separate UI deployment, add a CSS content-hash query token (the current local CSS prefix is `9878bdb7fa25`) or validate another explicit cache-invalidation mechanism, then verify the exact deployed HTML/JS/CSS bytes in a fresh owner browser session.

Offline validation: the focused Candidate Console Node set passed **104/104**, including **28 scheduling tests**; the synthetic Round 1 Candidate Core harness passed **154 checks**; Console configuration and DEV change-set PowerShell suites passed **35** and **24** checks. `CandidateConsole.Tests.ps1` now explicitly permits the pre-existing read-only `booking-context` dialog while continuing to reject an arbitrary status editor and `call-dialog`; the broad no-`<dialog>` assertion was obsolete. The suite then correctly blocks at its NORMAL-only release-manifest pin: the manifest HTML template SHA-256 `f34010688d14f556a277775622efed4c0271a2c04e95719b17e98eebcce117c1` and JS SHA-256 `e75debd7bf87847dc0d96df3e9a16290a9c7915fd1480d18242ac70759114bae` both differ from current local Phase 2.2A hashes. The local HTML-to-JS cache token itself is correct. The existing manifest was not changed or bypassed.

`CandidateConsoleIsolation.test.cjs` remains **15/28** on current source and the same **13 test names** fail against the pre-Phase-2.2A parent `6fcaa2e`; the test fixtures are unchanged. These failures predate this UI and remain unresolved; no security or behavioral assertions were weakened. JavaScript syntax, source/cache-token equality, backup file mapping/hash readback, rollback-payload dry-run, and `git diff --check` passed.

**Decision: BLOCKED.** The deployment change set, once separately authorized and made releasable, is limited to the three existing Candidate Console WebResources; the HTML must carry cache tokens for both changed JS and CSS. No Custom Page, Flow, schema, app sitemap, or business operation is in scope. Remaining blockers are the stale NORMAL-only release pin/no Phase 2.2A release manifest, CSS cache invalidation, existing isolation-suite baseline failures, and the inability to verify end-to-end rollback without a separately authorized production write. Availability and booking remain disabled. No commit or push was made.

## Phase 2.1 Candidate-context integration checkpoint (2026-11-25)

**Status: PARTIAL; exact-target verification and fresh read-only LIVE reconciliation PASSED; Studio integration remains BLOCKED.** On 2026-11-25, PAC confirmed that `https://org14938ec2.crm4.dynamics.com` is VN LMV IT. The same target contains model-driven app `srapp` and unmanaged solution `os_sr_bso_rs_support` version `1.0.0.1`. No target-specific query was made before that exact match.

The existing read-only Console verifier returned MATCH for source/current/draft/published/served HTML, JavaScript, and CSS. The fresh unmanaged solution export's Custom Page binary matches the 2026-11-20 hash. A target-scoped PAC metadata read confirms the existing page `os_atsugground1availability_4d2f7` is Published with app version `2026-11-19T06:43:16Z`; it still has no Candidate/Schedule `Param()` binding or Dataverse data source. PAC-generated types for Candidate, Interview Schedule, TA Directory, and Location confirm the handoff's primary IDs, context fields, lookup targets, and relevant Choice fields. These metadata checks do not read business records or prove effective caller access.

No page, Flow, Console, solution, record, role, or environment configuration was changed or deployed. The existing safe Console booking-context preview remains the fallback; Console navigation to the Custom Page, availability execution for this integration, and external booking operations remain disabled.

| Phase 2.1 item | Result in this checkpoint |
|---|---|
| Target URL / environment identity | **VERIFIED** — exact URL match; environment name is VN LMV IT |
| `srapp` / expected solution | **VERIFIED** — app and unmanaged `os_sr_bso_rs_support` version `1.0.0.1` are present in the matched environment |
| Candidate Console LIVE baseline | **VERIFIED** — source/current/draft/published/served hashes match; see the reconciliation below |
| Existing Custom Page identity/version | **VERIFIED, unchanged** — Published `os_atsugground1availability_4d2f7`, app version `2026-11-19T06:43:16Z`; binary matches the 2026-11-20 baseline |
| Candidate/Schedule/TA/Location schema identifiers | **VERIFIED** — target-scoped generated types match the handoff identifiers; effective access and field requiredness were not established by this type-generation read |
| Existing Custom Page context binding | **PREPARED, not deployed** — the published page still has no Candidate/Schedule context binding or Dataverse data source |
| Candidate resolution in the Custom Page | **BLOCKED** — no published page context or authorized-record test |
| Schedule-to-Candidate resolution | **BLOCKED** — no published page context or relationship/ambiguity test |
| Assigned TA resolution | **BLOCKED** — no page read or effective caller-access test |
| Online/Offline requirements in the Custom Page | **PREPARED, not deployed** — the Console preview is not page acceptance |
| Console navigation | **UNCHANGED / preview fallback** — do not launch the unverified page |
| Availability activation | **DISABLED for the Phase 2.1 path** — no provider/Flow request was made |
| External booking operations | **DISABLED** |
| Components deployed by this checkpoint | **None** |

Focused offline validation passed: `node --test .\tests\CandidateConsoleBookingContext.test.cjs .\tests\CandidateConsoleAvailability.test.cjs` (**31 passed**). These tests cover mocked Console preview and availability-panel behavior; they do not prove Custom Page `Param()` binding, LIVE authorization, page resolution, provider behavior, or deployment.

Fresh Console reconciliation is read-only and did not trigger a redeployment. The page hash and app version establish no Custom Page binary/version drift from the 2026-11-20 baseline; they do not demonstrate that context loading works. No Candidate or Schedule business records were read or written, no provider calls or invitations were made, and no Flow, role, identity, or environment setting was changed.

**Exact blockers:** the existing page requires owner-only Studio work. Its generated data-source aliases and new control identifiers are unresolved, its actual context-loading formulas have not been completed or tested, and effective record-level access for the intended app user has not been demonstrated. The next safe step is for the Studio owner to bind and validate the existing page using the verified logical schema names, publish only after a recoverable backup/rollback path is confirmed, and test with authorized synthetic context. Only after page acceptance should a separately scoped Console launcher change be considered. See the [Phase 2.1 Studio handoff](RECRUITMENT_DASHBOARD.md#phase-21-studio-handoff-and-acceptance-gates) and the [owner implementation guide](PHASE_2_1_STUDIO_IMPLEMENTATION.md).

## Phase 2 Custom Page and availability-Flow reconciliation (2026-11-20; revalidated 2026-11-25)

**Read-only reconciliation; no Flow/app changes, availability requests, or Candidate/Schedule record reads or writes.** Candidate Console source (normalizing only its environment-specific HTML cache token), fresh solution export, current/unpublished content, published content, and authenticated served bytes match:

| WebResource | Version | SHA-256 |
|---|---:|---|
| `candidate-console.html` | `15695115` | `11e87c73005cdae155ec2e43e453e3b484815714a63638d2569575965a713e65` |
| `candidate-console.js` | `15695110` | `94fc532e7c85a0b20e08a1edf31105cafc4205440b707df5159508bfd8fd0719` |
| `candidate-console.css` | `14754315` | `6681994a0d57e46ed1b3f0be291556fba37be262f822c8b483d31d00f1130fde` |

The existing Custom Page `os_atsugground1availability_4d2f7` remains the 2026-11-19 app binary (40,208 bytes; SHA-256 `eafb8df84c0adfeebac537119f57a3d932058948939d84161d75a514afb29d60`). Its exported source has no `Param()` call; its `DatabaseReferences` is empty. The page calls `ATSuggAvailabilityBridge.Run` with one required string containing four required values (`roomEmail`, `taEmail`, `startDateTime`, `endDateTime`) and reads a string `resulttext`. The published bridge definition has no mode or correlation input and sends both Room and TA mailbox values through an HTTP `POST`. The external HTTP target's implementation was not independently verified, so this is not proof of an end-to-end Graph call or of which calendars that external service queries. The Page expects exactly two availability responses; its 96-character view is sliced six characters per nominal 30-minute slot, whose interval semantics were not verified. Thus the Page/bridge path does not establish Online TA-only or verified full-interval availability.

A separate live `os_sr_avchk` definition is listed as Published (older repository notes say OFF; reconcile effective runtime state with its owner before use). Its Pending `os_sr_avq` trigger has no Candidate or Interview Schedule context. The definition reads TA by reference and conditionally reads Location for Onsite, uses TA as the Outlook `RequiredAttendees`, conditionally uses Location as `ResourceAttendees`, calls Office 365 `FindMeetingTimes_V2`, and completes through `os_sr_avq_complete`. This provides definition-level support for Online TA-only and Offline TA+Room with Dataverse mailbox resolution; no run was invoked or runtime accepted. Its connection-bound identity, effective caller privileges, DLP applicability, and successful output contract remain unverified. It is not connected to the existing Custom Page.

The live metadata also confirms the relevant primary keys and fields: Candidate `os_sr_candid` (Candidate Number, Name, Email, Assigned TA, workflow status); Interview Schedule `os_sr_intvid` (Candidate, TA, required Location, Round, Start/End, scheduling status, result); TA Directory `os_sr_taid` (name/email); Location `os_sr_locid` (name/optional room mailbox). This is schema evidence only; intended non-admin record-level access was not tested.

For model-driven navigation, the supported Custom Page context is one record: `entityName` plus `recordId`. Pass Candidate ID for Create (`entityName: "os_sr_cand"`); pass the exact Schedule ID for Reschedule/Cancel (`entityName: "os_sr_intv"`) and have the Page load and validate its Candidate. Custom Page navigation does not carry arbitrary `data`, so operation choice must be made explicitly within the Page. The current Console button still opens the context preview rather than navigating to the Page. The [Studio handoff](RECRUITMENT_DASHBOARD.md#fresh-live-bridge-and-page-reconciliation-2026-11-20) records the exact contract, smallest owner Studio changes, and blockers.

The previous release/rollback helper and its pre-release snapshot were left untouched. A separate session-scoped verifier pinned to the fresh export supports only `Baseline` and `Verify`; both read-only stages passed for the three Console resources.

## Unified Round 1 Booking context preview (2026-11-20)

**Deployed to `srapp`:** Candidate Details now opens one read-only **Round 1 Booking** dialog in NORMAL mode. It re-reads the selected Candidate under the caller's existing access and shows the matching Round 1 record when present. The dialog offers Create for an eligible waiting Candidate or Reschedule/Cancel for a uniquely matched current schedule with a pending result. Online shows the Assigned TA requirement without a Room; Offline requires a Room. Reschedule and Cancel show a reason field. The dialog cannot check availability or submit an operation. Existing manual actions are unchanged.

Exactly two conditional WebResource updates and one scoped `PublishXml` succeeded. Current, published and authenticated served bytes match: Console HTML version `15695115`, SHA-256 `11e87c73005cdae155ec2e43e453e3b484815714a63638d2569575965a713e65`; Console JS version `15695110`, SHA-256 `94fc532e7c85a0b20e08a1edf31105cafc4205440b707df5159508bfd8fd0719`. The independent solution export differs only in those two resources and the recurring Canvas bridge identifiers in `ConnectionReferences` (workflow name hints and shared connection ID). The Custom Page payload is identical and no write targeted the page or Flow. A pre-release export is retained for a two-resource rollback using fresh ETags and scoped publication.

The focused offline suite passed 39 tests, including 31 reference runtime checks within its reference test file. No Candidate or Schedule test writes, provider calls, invitations or lifecycle UAT occurred. Owner live acceptance is pending. The [Studio and provider handoff](RECRUITMENT_DASHBOARD.md#unified-booking-studio-handoff-not-deployed) covers the remaining Candidate binding on the existing page, Online/Offline availability and external operations.

## Dashboard filter layout and Candidate Create navigation (2026-11-20)

**Deployed to `srapp`.** The Dashboard keeps each label above its control in four desktop, two tablet, or one narrow-screen column, with Refresh right-aligned on a separate row. Dashboard JavaScript, query bindings, KPIs, and error handling are unchanged. Candidate Management now opens on the list. The header's **Create Candidate** button opens the existing form; **Cancel** clears the form and returns to the list without changing its filters or page. A confirmed NORMAL Create returns to the list, clears filters, and refreshes page one. If that refresh fails after confirmation, the Console reports that the Candidate was created and asks the user to refresh the list rather than resubmit.

Pre-change deployed versions matched source (with the environment configuration reference bound for the target) and were captured for rollback. The release used three conditional PATCHes and one scoped `PublishXml`, all HTTP 204, with no retries. Current, published and served bytes match for `candidate-console.html` (version `15694821`, SHA-256 `7af2d61dc11ce00996e6a8f8da7a19cad1cecac6a7f68b683004431569d8cd5f`), `candidate-console.js` (version `15694811`, `0fd9fae5005f5b1f13d88df99209b6236453a8826a9d2a6ea7414ba038c6f060`), and `recruitment-dashboard.html` (version `15694816`, `8865a5433f990c37ea2c434c1b6be6188b3549ac30c049bf2221d5dea2ad9e4d`). Console CSS and Dashboard JS remained byte-identical.

Local Chromium measured aligned filter controls at 1200, 768 and 390 pixels. The focused offline suite passed 37 tests, including synthetic Create confirmation, rejection and list-refresh failure. The separate legacy isolation suite reproduced the same 13 failures against the pre-change Console JavaScript. No Candidate or Schedule test writes, lifecycle UAT, security changes or Custom Page/Flow publication occurred. The post-change solution export shows only the intended WebResource payload changes and the recurring Canvas connection-identifier difference noted below; no release request targeted those bindings. Owner live acceptance remains pending.

## Recruitment Dashboard repair and obsolete Console panel removal (2026-11-20)

**Deployed and served-byte verified.** Candidate Management no longer shows or loads the obsolete standalone Calendar Availability panel. Its JavaScript WebResource, backend APIs, and configuration remain installed; the current Console workflow JavaScript is unchanged. The local configuration generator no longer allows opting into the retired panel. This does not retire the separate ATSugg Round 1 Availability Custom Page or the Console's Round 1 scheduling workflow.

The published Dashboard failed before making API requests because it used the Node `global` variable in a browser. Once browser context is resolved, the old Position query separately fails with Dataverse HTTP 400 `0x80060888`: `os_sr_pos_nm` does not exist. The corrected query uses the live `os_sr_pos_ttl` column. The Dashboard retains signed-in Dataverse reads, applies all four filters, follows queue continuations without a total-row cap of 50, and displays unavailable rather than zero on read failure. Corrected live probes returned HTTP 200 for all six datasets and all four filter predicates, and returned data for all four KPIs. Browser rendering and filtering were covered by synthetic tests; the signed-in owner still needs to confirm live rendering.

Three conditional WebResource PATCHes and one three-resource `PublishXml` returned HTTP 204 with no retries. Current, published and served SHA-256 values match: Candidate Console HTML `eeab82abaeff904ef3e0c268cea41b3f0d033754f65d778d80ec2fcdd1d990dc`, Dashboard HTML `9bd15095439a78475c9922df7acc4fb586b97911af466ce2273c5fe4db99140a`, Dashboard JS `b5fa6201492de0aca7332536cf8885dc61a837a9dd78011b3a9c6f823cc0bb28`. Rollback bytes are retained in the pre-change export; restore only that trio using fresh ETags and scoped publication if separately authorized. No business writes, lifecycle UAT, security changes or sitemap publication.

The post-change export matches the baseline for the Custom Page payload, sitemap, installed backend and packaged Flow. The Custom Page's export metadata differs only in the bridge workflow-name and shared-connection identifiers, with the same workflow entity and connection reference logical name. No requests from this release changed the Custom Page, Flow or bindings. Verify the separate page on its existing entry point without publishing or altering bindings as part of this release.

## Read-only Recruitment Dashboard deployed (2026-11-19)

**Status: Recruitment Dashboard WebResources and the `srapp` navigation increment are DEPLOYED.** The signed-in Dataverse `Xrm.WebApi` read-only query path, KPI definitions, filter controls, pipeline, and pending-action queue are implemented. The live records/data-binding behavior and KPI values remain pending owner read-only functional verification; offline tests are not live data acceptance.

The deployment created `os_/bso/recruitment-dashboard.html` and `os_/bso/recruitment-dashboard.js`, updated only the existing navigation item previously pointing to `os_atsugground1availability_4d2f7`, and published exactly those two resources plus `srapp` with one scoped `PublishXml`. A fresh unmanaged solution export/unpack confirmed the resources, sitemap target, and solution membership; published resource byte readback matched local source. No Candidate or Schedule records were read or written during deployment. The legacy Custom Page component remains present, and no Flow, Candidate Console, booking, role, or identity component was changed.

The approved KPI windows and denominators are documented in [Recruitment Dashboard](RECRUITMENT_DASHBOARD.md). Run `node --test .\tests\RecruitmentDashboard.test.cjs` for its seven focused offline tests. The owner should open Recruitment Dashboard and verify all six panels and filters against existing authorized read-only views. The repository solution manifest now includes the retained Custom Page and the two Dashboard roots; other live solution roots and the Candidate Console HTML remain ahead of the repository snapshot, so this release used scoped WebResource/sitemap writes rather than packing and importing the entire local solution.

Unified Booking remains unimplemented. A fresh export shows the existing Custom Page still uses hardcoded Room/TA email defaults, has no Candidate/Schedule context or Dataverse data source, and calls the existing availability bridge without an interview-type mode. The Power Platform CLI has no Canvas upload command; owner-only Studio edits and a supported Flow update path are required before conditional Online/Offline availability can be deployed. Create/Reschedule/Cancel, Teams events, room reservations, and Reception/Security notifications remain blocked pending the booking contracts and configured dependencies listed in the [Studio handoff](RECRUITMENT_DASHBOARD.md#unified-booking-studio-handoff-not-deployed).

## Manual Save input validation correction (2026-11-18)

**Status: Console-only correction DEPLOYED and served-byte verified; valid manual input enables Save in focused offline checks. Owner persistence acceptance remains pending. Candidate Core stays 1.0.13.0; automatic Outlook availability and automatic Save remain BLOCKED.**

The supplied screenshot correctly disables Save for an unselected Meeting Room and a Start Time already past at the supplied timestamp. It establishes client-side gating, not an HTTP persistence failure. The verified UX defects were missing field/state feedback, manual selection coupled to automatic selection, and Room/Date/TA changes clearing explicit manual times without immediate input-event recalculation.

The [validation release](CANDIDATE_MANUAL_SAVE_VALIDATION_RELEASE_MANIFEST.json) independently validates Candidate/Room/TA GUIDs, a real interview date, explicit future Start and later End on the same UTC+07:00 date. Manual scheduling has **no Outlook-proof, weekday, business-hours, slot-grid or thirty-minute-duration requirement**. A visible, accessible status beside Save explains invalid fields and every existing workflow gate: Candidate/status/data-mode, reschedule context, active Schedule, pending reconciliation, server manual capability, Core/workspace/reference readiness and in-flight requests. Active caller-visible Room/TA and server authorization are still revalidated on Save; a ready button is not proof of persistence or authorization. Room/Date/TA edits invalidate automatic evidence without erasing manual times, and input events immediately recalculate state. Method switches still clear times. Automatic evidence checks, distinct action, idempotency, Notes and confirmed-persistence feedback are unchanged.

**Validation:** three new synthetic regressions failed before the correction; the focused scheduling/reference/Record Call command now passes **25 Node tests**, including **31 reference runtime checks**. Tests execute actual field event registrations, reproduce missing Room/past Start, cover disabled-state gates and prove non-grid weekend manual times and UTC-midnight conversion without provider evidence. JavaScript/deployment syntax and whitespace checks pass. No Candidate/Schedule test writes or lifecycle UAT were performed.

**Deployment receipt:** exactly two conditional HTML/JavaScript PATCHes, one exactly two-resource `PublishXml`, zero automatic retries, no sitemap/global publish. Current, published and authenticated served bytes match: target HTML `8d81e201bc9367d71555f07cc95b0ef6c32b7db78bac38bc39329e17441009aa`, JavaScript `5beb8f216ae4e17cebd902932ad078a31519119b9ccd0948c8957c58b609ae89`, cache token `5beb8f216ae4`. Fresh topology/security readback confirms unchanged Core **1.0.13.0**, **25/11 API**, exact-org enabled NORMAL Create gate, security, all **96** memberships and environment/policy bytes. Genuine baseline and final solution exports independently confirm exactly the two resource-content changes, unchanged Flow files, and unchanged 1.0.13 package/embedded DLL pins. Immediately preceding feedback-only HTML/JavaScript bytes and fresh journals are retained externally for [component rollback](ROLLBACK_PLAN.md#manual-save-input-validation-correction-rollback).

**Owner handback:** refresh the Console, select a Room and valid TA, and enter a future Start with later End. Save becomes available when the displayed field and workflow gates pass. The owner performs the actual persistence test; this release does not claim that an unobserved HTTP save failure has been resolved. No live Candidate reads/writes, Schedule writes, provider execution, Calendar/identity/security changes or automated lifecycle UAT occurred. Earlier sections below are historical release/diagnosis snapshots.

## NORMAL-only owner-facing Console (2026-11-18)

**Status: the two-resource NORMAL-only UI correction is deployed and published-byte verified. Owner functional testing remains pending. Outlook availability and automatic Save remain BLOCKED.**

The owner-facing Candidate data-mode panel, mode selector and DEV direct-write fallback control are removed. The Console initializes reference and Candidate operations in NORMAL mode, loads Active Position/Source/TA/Room references through the existing permission-bound path, and leaves server authorization and legacy SingleUserDev API compatibility unchanged. The environment configuration, policy, Candidate Core, Flow, Availability resource, roles and Manual Scheduling implementation were not changed.

**Deployment receipt:** the guarded source-ahead release updated exactly `candidate-console.html` and `candidate-console.js` with two conditional WebResource PATCHes and one exactly two-resource `PublishXml` (HTTP 204). Current and published readbacks match: HTML version `15439673`, SHA-256 `92d73e7071f9952477c87ed5eeb4efe17f1b1ee22f627947f405a6adc84fd27d`; JavaScript version `15439668`, SHA-256 `e75debd7bf87847dc0d96df3e9a16290a9c7915fd1480d18242ac70759114bae`. Environment configuration and policy hashes were unchanged. No sitemap/global publish, automatic retries, Candidate/Schedule writes or lifecycle UAT occurred. The pre-publication HTML/JavaScript bytes are retained in the external deployment journal for rollback.

Focused NORMAL-only Console checks pass **3 tests**; the Console scheduling and Manual Save regression suite passes **22 tests**. JavaScript and deployment-script syntax, release-manifest integrity and whitespace checks pass. The full isolation suite remains red (**15 passed, 13 failed; the prior baseline was 14 passed, 14 failed**), and `CandidateConsole.Tests.ps1` still stops at its pre-existing assertion expecting inline request-body serialization. These broader results are not claimed as passing. The owner will test the live application manually.

## Async Outlook Free/Busy bridge source (2026-11-18)

**Status: the async provider adapter remains local and undeployed. The polling-capable Console JavaScript was deployed only as part of the NORMAL-only UI correction; provider-dependent actions remain disabled. Trusted Flow-result provenance remains BLOCKED.**

The local [async provider](../solutions/CandidateCore/AsyncRound1AvailabilityProvider.cs) defines Pending, Ready, Failed and Expired response states, correlates requests to their row identity, and validates actor ownership, Room, TA, onsite mode, date/window, duration, result status, freshness and canonical slot data before passing results to the existing 30-minute intersection engine. Candidate Core capability remains false and this adapter is not deployed. The deployed [Console](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console.js) contains bounded same-correlation polling, Ready-only evidence validation, selection/expiry invalidation and a fresh check before automatic Save; these paths remain capability-gated and do not establish provider trust. No real availability or automatic Save is enabled.

The active Flow's administrator-owned result connection does not independently prove that result data came from Outlook, and the live Flow definition materially differs from the local source. No restricted authenticated result handoff or full-coverage provenance was verified. Therefore real Room/TA availability, common slots and automatic scheduling remain blocked. No Flow, Candidate Core package, environment configuration, policy or Availability resource was deployed or changed; only the separate NORMAL-only HTML/JavaScript correction above was published. No Candidate/Schedule test writes, lifecycle UAT, commit or push occurred.

**Local validation:** Candidate Core package build succeeded; the focused SDK selector passed **154** synthetic checks; the focused Console scheduling suite passed **22** Node tests. These validate local behavior only, not a trusted Flow handoff or live availability. `CandidateConsole.Tests.ps1` also remains red on a fixed-API source-shape assertion expecting inline `body: JSON.stringify(request)` while the unchanged transport serializes to a local `body` variable first.

## Manual Save failure diagnosis and bounded feedback correction (2026-11-18)

**Status: feedback/dispatch-tracking correction DEPLOYED and byte-verified; underlying Manual Save resolution remains BLOCKED.** This is a partial correction, not a claim that Schedule persistence now works.

**Owner functional result: manual form/references/times PASS; Save FAIL. The underlying live Save defect is NOT YET ESTABLISHED.** The previous 1.0.13 technical deployment is not functional acceptance. Targeted read-only reconciliation found no committed `RecordManualRound1Schedule` receipt and no Interview Schedule on the inspected recent Waiting Manual Scheduling Candidate. No Candidate contact fields or Notes were retrieved. No Core plug-in trace rows were returned. The original browser HTTP response, submitted Room/TA and times were unavailable; unattended Computer Use could not be enabled. Absence of a receipt does not establish whether an HTTP request was dispatched or identify the failed stage.

The verified Console defects are narrower: scheduling-specific server codes and HTTP status were discarded, and submission was marked before transport preflight. The [feedback-only release](CANDIDATE_MANUAL_SAVE_FEEDBACK_RELEASE_MANIFEST.json) preserves bounded safe server stages/codes, HTTP status and operation correlation without exposing arbitrary fault text, retains errors even if reconciliation fails, and marks dispatch immediately before the actual request. A pre-dispatch failure no longer falsely blocks the Candidate as an ambiguous mutation; any attempted mutation still requires reconciliation and never retries automatically. Candidate Core **1.0.13.0**, authorization, state machine, idempotency, exact UTC+07:00 serialization and automatic provider validation are unchanged.

Four new synthetic real-transport regressions cover safe HTTP diagnostics and exact manual payload, no dispatch after failed preflight, privacy/non-JSON errors and ambiguous network failure. The original three new regressions failed before the correction. Scheduling plus Record Call: **21 Node tests PASS**; JavaScript and deployment-script syntax PASS. These do not execute live Candidate/Schedule operations or establish that the owner's Save failure is fixed.

**Deployment receipt:** exactly two conditional HTML/JavaScript PATCHes, one two-resource `PublishXml`, zero automatic retries and no sitemap/global publishing. Current, published and authenticated served hashes match: target HTML `2ceefc64cd6ab58a1d2007909e5fee679a81cead23f86121f08ac319d2db4dc8`, JavaScript `f4194615b48cf6828e031b06178d60f0242a60c255de12ffd66625863f2f718f`, cache token `f4194615b48c`. Fresh readback confirms unchanged Core **1.0.13.0**, package/handler identity, **25/11 API**, enabled exact-org NORMAL gate, security, all **96** memberships, inactive legacy guards and configuration/policy bytes. A genuine post-deployment solution export/unpack independently matches both Console resources, the unchanged 1.0.13 package and embedded DLL pins. Immediately preceding 1.0.13 HTML/JS bytes and fresh journals are retained externally; no consumed manifest or journal was reset. The final combined Node command also passes **22 tests**, including **31 reference runtime checks**. No live Candidate/Schedule test writes, provider calls, meetings, invitations, lifecycle UAT, commit or push occurred.

**Remaining diagnostic dependency:** the owner's actual failed response or a new manually initiated attempt's displayed safe HTTP/stage/code/correlation. Do not invent a root cause, submitted IDs/times, HTTP result or successful manual persistence.

## Separate authorized manual Round 1 fallback 1.0.13 (2026-11-18)

**Status: Candidate Core 1.0.13.0 and Console DEPLOYED and technically verified; separate manual fallback AVAILABLE for owner testing. Automatic Outlook availability and automatic Save remain BLOCKED.** The owner explicitly authorized a separate manual fallback when no supported authenticated Outlook adapter could be completed using existing resources. This implements the already-approved [Phase 5A manual decision scope](../MASTER_PRODUCTION_RULES.md#scheduling), not a provider-evidence bypass or calendar booking.

The bounded fresh assessment reconfirmed the active existing `os_sr_avchk` version **14191879**, Outlook connector connections and the nine-input Calendar completion API. Newly discovered `RetrieveConnectorActions` describes itself as internal-use-only; no supported authenticated generic connector invocation was established for the current HTML WebResource/server context. Existing outbound connections and the administrator result writer are not trusted inbound transport. No Flow, identity, connection, role, guard, tenant setting or provider result was changed.

The new **`RecordManualRound1Schedule`** action requires the authenticated initiating actor, enabled exact-organization policy, effective Read/Write on the exact Candidate, Active caller-visible TA/Location and explicit future UTC times on the same **SE Asia Standard Time** date. It rejects nonempty synthetic scopes. It reuses the canonical atomic Schedule/Candidate/History/Receipt transaction, Waiting-to-Scheduled transition, optimistic concurrency and receipt-first replay. New schedules belong to the caller; Proposed promotion preserves ownership. The durable action and History reason explicitly state **availability not checked** and no Outlook meeting/invitation. Nonblank Notes preserve exact text; blank clears explicitly, omission preserves existing Notes. Existing action columns accommodate the new value without metadata changes.

The Console offers the explicit **"Manual Scheduling — availability not checked"** method alongside the still-blocked automatic option, requires Room/TA/date/start/end with UTC+07:00 labels, verifies exact persisted values/status before one success dialog, and blocks duplicate or uncertain resubmission. Automatic `MarkRound1Scheduled` still independently fetches trusted server evidence before either creation or promotion; no client flag can convert it to manual. SingleUserDev keeps its prior scoped manual action.

The new immutable [1.0.13 manifest](CANDIDATE_ROUND1_1.0.13_RELEASE_MANIFEST.json) pins the package, protected 1.0.12 rollback and exactly two Console resources. Release build: zero warnings/errors. Focused offline checks: **154 SDK**, **276 operation-engine assertions**, **17 Record Call SDK**, **18 Node tests** including **31 reference runtime checks**; JavaScript/PowerShell syntax and whitespace passed. These are synthetic local checks, not owner functional acceptance. No Candidate test writes, lifecycle UAT, provider execution, meetings/invitations, shared-role/global-guard changes, commit or push occurred.

**Exact remaining automatic-path dependency:** a supported authenticated runtime delegation/invocation adapter to the existing Outlook connection that returns complete, correlated Room/TA coverage for the selected date and can be rechecked server-side. The existing webhook/suggestion/result-writer contract does not supply it. Anyone/SAS and elevated result-writer attestation remain prohibited; neither is an outstanding approval request.

**Deployment receipt:** the existing package was pushed **once, zero retries**, preserving package/handler identity and installing assembly **1.0.13.0**. Fresh solution export/unpack matches package SHA-256 `8615d30b01f3f6355b4b6e9af9d7bd63d33aeb6782d001a4998125c0dd85f2a5` and embedded DLL `6cc51afd285a3023565f03066c533121e07c20f8135956320e176fc71378cc23`. Only HTML/JavaScript received two conditional PATCHes and **one exactly two-resource `PublishXml`**, with no global/sitemap publication. Current, published and authenticated served bytes match: target HTML `dcb0bc6f0eb2bf837469f9baf4d270ca72ea3155134b999fb5ed8ab11a3a97a2`, JavaScript `fd19ee39ee8c3fe9592f4137d6983307abb3cab5587e0c16e1fa9fd8f141f9f7`, cache token `fd19ee39ee8c`. Fresh readback confirms unchanged **25/11 API**, enabled exact-org NORMAL Create gate, security, all **96** memberships, inactive legacy guards, Flow definition and environment/policy resources.

The prior target HTML/JavaScript bytes and protected 1.0.12 package are preserved for [component rollback](ROLLBACK_PLAN.md#manual-round-1-fallback-1013-rollback). The consumed manifest retains its pre-dispatch status; this receipt records deployment. Verification used **zero live Candidate reads/writes and zero provider calls**; the live app was not opened. Owner functional acceptance remains pending. Earlier entries below are historical release snapshots: statements that every NORMAL save is disabled are superseded **only** for the separate authorized manual action.

## Round 1 engine and complete fail-closed Console developed (2026-11-18)

**Status: Candidate Core 1.0.12.0 and safe Console improvements DEPLOYED and technically verified; authenticated provider transport, real slots and NORMAL Save remain BLOCKED.** The owner explicitly directed independent development/deployment without waiting for SAS approval and prohibited HTTP Anyone/SAS. The earlier SAS proposal below is historical and is **rejected for this release**, not an outstanding approval request.

The reusable [availability engine](../solutions/CandidateCore/Round1Availability.cs) accepts actor/Candidate/Room/TA/date/business-hours context and timestamped provider coverage. It normalizes offsets using `SE Asia Standard Time`, intersects complete explicit Room and TA intervals, and emits only full free 30-minute slots on the half-hour grid. Busy, Tentative, Out of Office, Unknown and unsupported statuses exclude the whole slot. Gaps, overlaps, absent/incomplete resources, future observations, evidence older than two minutes, expired evidence or mismatched context/correlation are explicit failures. Weekends and past slots cannot be offered. The current server scheduling profile is Monday-Friday 09:00-17:00.

The existing **25-input/11-output** API gains two read-only `ActionType` values, `GetRound1SchedulingCapabilities` and `GetRound1Availability`, using existing typed parameters and `ScopedData`; **no API metadata or execute privilege changes**. Both require the enabled exact-org policy, initiating-user effective Read/Write on the exact Candidate and Waiting Manual Scheduling. The availability query also validates caller-visible Active Room/TA references. The only installed provider implementation explicitly reports `providerOperational=false` and throws `AVAILABILITY_PROVIDER_UNAVAILABLE`; no client flags, result-table rows, mutable browser configuration, administrator-owned connection or fixed synthetic guard is treated as provider evidence.

NORMAL `MarkRound1Scheduled` now has the same exact-org/record authorization plus a server-only fresh-evidence check. The check runs **after receipt lookup and before either new schedule creation or Proposed-to-Active promotion**, binds the exact actor, Candidate, Room, TA, date/window, 30-minute interval, expiry and operation correlation, and rechecks the server provider on each new save. Matching committed receipts replay without requiring provider evidence again. With the installed unavailable provider, new NORMAL schedule writes remain rejected before any schedule, Candidate, history or receipt mutation. Scoped SingleUserDev retains its existing manual path.

The [Console](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console.js) implements server-controlled capability discovery, loading/no-slots/provider-error states, strict bound response validation, late-response rejection, invalidation/recalculation when Room/Date/TA changes, expiry/past-slot invalidation, one selectable slot, derived UTC save times and Notes persistence/readback. It verifies saved references/times/Notes and Candidate status before one native **"Schedule saved successfully."** dialog. Ambiguous submissions block blind retry; no Outlook meeting/invitation is created. The deployed capability remains false until a verified server adapter exists, so only provider-dependent controls remain disabled.

**Bounded authenticated-capability assessment, not another identity/security inventory:** (A) the existing webhook-triggered Flow has no synchronous authenticated response contract; Power Apps V2 is not assumed callable from an HTML WebResource. (B) existing Outlook, Dataverse and HTTP/Entra-related connector connection types were found, but connection existence does not establish a supported delegated token path into the Flow or plug-in. (C) invoking those outbound connectors still requires an authenticated runtime entry point; no supported existing entry point returning complete Room/TA coverage was established without the elevated Calendar-result writer. **Exact technical dependency:** implement and verify an authenticated runtime invocation/server-provider adapter, using existing authorized resources, that returns complete selected Room/TA provider coverage and binds it to the authorized request. Flow-service OAuth requires its own audience token; the deployment sign-in/Dataverse token is not that runtime capability. No SAS endpoint, new identity or result-writer bypass was implemented.

The immutable [1.0.12 release manifest](CANDIDATE_ROUND1_1.0.12_RELEASE_MANIFEST.json) pins the new package, protected 1.0.11 rollback, two-resource Console delta and false provider/save gates. Build: **zero warnings/errors**; focused availability/SDK/isolation **105 checks**, Record Call SDK **17 checks**, Node **15 tests** including Record Call and **31 reference runtime checks**, JavaScript/PowerShell syntax and whitespace checks passed. These use synthetic in-memory evidence only, not live provider or owner functional acceptance. See [rollback](ROLLBACK_PLAN.md#round-1-engine-1012-rollback). No Candidate test records, lifecycle UAT, provider execution, shared-role/global-guard change, Outlook booking, commit or push is authorized/performed by this release.

**Deployment receipt:** the guarded existing-package updater dispatched **once, zero retries**, and confirmed assembly **1.0.12.0** with the existing handler identity. A fresh solution export/unpack contains package SHA-256 `340e875749148ded13b44aa3a22a8a6b117bf46f700d155c404c26931666eaa6` and embedded DLL `51125c7eba67cba936e39384496c0bfdbfd3810ef18cf8646eb615b59bc65f23`, both matching the manifest. The successful apply journal is already `RECONCILED`; an attempted separate `Reconcile` mode was correctly refused without network/dispatch because that mode does not accept a completed journal. No journal was changed/reset; independent read-only export/hash reconciliation completed instead.

Only HTML/JavaScript were conditionally PATCHed, followed by **one two-resource-only `PublishXml`**, zero retries and no sitemap/global publish. Current, published and authenticated served hashes match: target HTML `3cc3b2650bc1b0060f4fb9b053e482a604db95878ed28b04ac3d7a22bb377681`; JavaScript `27bed7fb1c04d736d34b1c99721f5bbd06d740ec410684664a149c409be1ef5c`; served JS cache token `27bed7fb1c04`. Fresh readback confirms unchanged **25/11 API**, enabled exact-org NORMAL Create gate, security fingerprint, all **96** memberships, inactive legacy guards, Flow definition and environment/policy bytes. No live Candidate reads/writes or provider calls were used for verification; the app itself was not opened.

The directly dependent pure operation harness now links the engine source and passes **253** synthetic assertions; the complete offline SDK harness passes **963** assertions, including its **456** isolation-fixture checks. Legacy SDK expectations were aligned to the current NORMAL authorization errors and provider-required scheduling denial rather than an unverified NORMAL schedule write. These are unit/adapter checks with no authentication/network, not lifecycle UAT or owner acceptance. The consumed manifest retains its pre-deployment status and focused counts; this section is the current deployment receipt.

## Historical direct Flow assessment, superseded by the no-SAS instruction (2026-11-18)

**Current request remains blocked; no additional runtime component was changed.** Fresh PAC identity matches the authorized target/operator. The existing ON `os_sr_avchk`, versionnumber **14191879**, has one `OpenApiConnectionWebhook` trigger, no HTTP request trigger and no Response action. It cannot synchronously return provider evidence to the Console in its present form. A direct server-to-Flow response could avoid elevated result-table writes, so a restricted result-writer identity is not inherently necessary for every possible replacement transport.

Microsoft documents [Entra-authenticated HTTP triggers](https://learn.microsoft.com/en-us/power-automate/oauth-authentication), requiring a Flow-service audience token, and [SAS-signed HTTP trigger URLs](https://learn.microsoft.com/en-us/power-automate/regenerate-sas-key). The deployed Candidate Core **1.0.11.0** and Calendar **1.0.2.0** assemblies have **no managed identity binding**. No approved runtime Flow-token acquisition/refresh mechanism is established for the existing Console/server path; the operator's deployment sign-in is not a reusable server credential.

**Unapproved alternative:** a minimal server-only request/response Flow could reuse the Outlook connection without a Dataverse result-writer. Its SAS URL would be a bearer secret kept only in plug-in secure configuration, never the browser/source/logs; the server would authorize exact references and recheck availability before persistence. However, the Power Automate **Anyone**/SAS trigger is a new secret-based invocation boundary, not Entra-authenticated caller identity. Explicit approval for this material architecture/security change was requested but unavailable; none was inferred and no such endpoint, secret or permission was provisioned.

**Exact next dependency:** authorize that bounded server-only SAS transport, or establish an approved existing Entra-authenticated runtime credential path under the no-new-identity constraint. Then implement/verify the exact 30-minute provider intersection, stale-selection handling and evidence-bound NORMAL save; none is claimed implemented or working by this reassessment. Existing guards, Flow, connections, roles, Candidate Core and the previously deployed disabled UI remain unchanged. This reassessment performed **zero tenant writes, provider invocations, Candidate test writes, lifecycle UAT, commits or pushes**. No build was needed because no executable source changed.

## Room and TA scheduling controls deployed; live availability blocked (2026-11-18)

**Status: the bounded scheduling UI is deployed and technically verified, not a working Outlook-backed scheduling feature.** NORMAL Schedule Round 1 now shows Meeting Room, Interview Date, Interviewer/TA and an empty, disabled 30-minute slot selector. The assigned TA defaults when present in the caller's Active options; manual TA selection remains limited to those options. Room options require an Active Location with a configured room/resource mailbox, without retrieving or displaying mailbox addresses. Notes remain available. Manual Start/End inputs are hidden and disabled in NORMAL; availability requests and Save Schedule remain disabled with an explicit prerequisite message. No slots are generated or presented as real availability.

**Fresh live trust evidence:** the exact existing `os_sr_avchk` is ON with its Outlook provider action and atomic result API handoff. Both connection references remain bound. All five Calendar registrations are enabled synchronous PreOperation with identical configuration and no impersonating user; `os_sr_avq_complete` retains nine inputs. Exact named effective-privilege queries, including team-derived grants, confirm that the configured result writer is the current operator and has Calendar Create/Write plus **both plugin-bypass privileges**. The configured requester is a different identity and its guard admits only fixed TA/room references. A bound administrator-owned connection is not proof of trustworthy provider results. Existing business hours are Monday-Friday 09:00-17:00; configured durations include 30 minutes. None of these registration/configuration observations proves actual Outlook execution.

**Remaining dependencies, not implemented or activated by this patch:**

1. Establish an accepted trusted, restricted provider-result identity/connection distinct from the requester, without elevated arbitrary result writes. The earlier bounded inventory found no eligible existing replacement; no new identity, shared-role repair, impersonation or guard relaxation is authorized here.
2. Provide an approved NORMAL requester/reference authorization path. The current exact synthetic requester and fixed references cannot be silently reused for the owner and arbitrary Active Room/TA.
3. Implement and verify the actual complete Room/TA 30-minute Free/Busy intersection. The existing Find meeting times suggestion filter is not an exhaustive daily grid. Busy, Tentative, Out of Office, Unknown, missing evidence and provider failures must remain unavailable.
4. Bind fresh trusted evidence server-side to the exact caller, Candidate, Room, TA and interval in an authorized scheduling operation, including immediate freshness/recheck and confirmed persistence. No general NORMAL scheduling authorization or client-only evidence substitute was added; the installed unscoped NORMAL `MarkRound1Scheduled` path remains rejected by synthetic routing.

The immutable [UI release manifest](CANDIDATE_SCHEDULING_UI_RELEASE_MANIFEST.json) deliberately records **provider trust BLOCKED** and both request/save gates **false**. Only `candidate-console.html` and `candidate-console.js` were changed: two conditional PATCHes, one two-resource scoped `PublishXml`, zero retries. Current, published and authenticated served SHA-256 values match: HTML `9ada3e7127645952eb7a237f2f82d14ac034fee10c7f07b8e7da38e5016b11ae`; JavaScript `111da41ba1b63b040c9274b630fe2577a4be9b66905c91b36551de66277df848`; JS cache token `111da41ba1b6`. Fresh verification confirms Candidate Core **1.0.11.0**, unchanged handler/API **25 inputs / 11 outputs**, NORMAL Create gate **true**, security fingerprint, membership, Flow definition and environment/policy resources. SingleUserDev retains its prior manual scheduling path and isolation.

**Validation:** four focused scheduling UI tests, 31 reference runtime checks, four Record Call preservation tests, JavaScript/PowerShell syntax and whitespace checks passed. These are offline synthetic checks and component readbacks, not functional or provider acceptance. Exact prior HTML/JavaScript bytes are preserved for [rollback](ROLLBACK_PLAN.md#room-and-ta-scheduling-ui-rollback). No Candidate business reads/writes, Pending queries, provider executions, meetings/invitations/emails, backend/API/Flow/security changes, automated lifecycle UAT, journal reset, commit or push occurred.

## Record Call correction 1.0.11 deployed (2026-11-18)

**Status: Candidate Core 1.0.11.0 and the two-resource Record Call correction are deployed and technically verified; owner manual functional acceptance is pending.** The owner reported pagination PASS and Call Save PASS, but missing confirmation/comments/scheduling progression. No owner Candidate or Call was inspected or mutated to reproduce those observations.

Source diagnosis found that NORMAL `RecordCall` / `ProceedToScheduling` still entered the development organization's synthetic-proof routing, while only NORMAL Create bypassed it. The correction admits only those two unscoped NORMAL operations through the existing enabled, exact-organization configuration and initiating-user effective **ReadAccess plus WriteAccess on the exact Candidate**. The API's Read execute privilege alone cannot authorize either operation. Requests carrying `SyntheticScopeId` retain the existing isolation path; NORMAL Create's effective Create privilege checks are unchanged. No shared role was changed.

The existing optional String `Notes` parameter already maps to Call Log `os_sr_call_nts` (multiline, 4000 characters); no missing parameter or wrong-field mapping was found. Both Console and handler previously trimmed comments, and the Console cleared the form without a persisted-comments readback. The patch preserves nonblank text, normalizes whitespace-only comments to null on a **new** Call, renders history with safe text content and preserved line breaks, and checks the returned Call ID, Candidate, outcome, comments and NORMAL correlation before advancing. SingleUserDev uses its existing scoped read contract, which does not expose Call correlation. Existing Calls are never updated or backfilled. The cause of any already-missing owner-entered text was not independently established from business records.

The supported state machine remains two separately transactional operations: `RecordCall` saves Call / Candidate Answered / history / receipt, then `ProceedToScheduling` saves Waiting Manual Scheduling / history / receipt. The Console reuses the second operation's correlation for explicit recovery, blocks blind Call resubmission after failure or uncertainty during the current Console session, preserves the form text on failure, and reports a saved Call separately from a failed/uncertain transition. Only after Call readback, required transition and refreshed status succeed does it show the native **"Call saved successfully."** dialog once and open Scheduling for Answered. A dialog-display failure is reported explicitly.

The immutable [1.0.11 manifest](CANDIDATE_CORE_RECORD_CALL_1.0.11_RELEASE_MANIFEST.json) pins the prepared artifact and retains its pre-deployment status because consumed evidence binds its hash; this section is the current receipt. Package SHA-256: `a65c179d3acc0cf4f548dcd204dfa820250ba95aee29c3e7c7245de04fc41cd6`; embedded DLL: `a70290ea20a791a19fd150f3d366642c9454497781f1394566facac769277cf2`. The guarded updater dispatched once with zero retries. A fresh external solution export/unpack contains package bytes matching that exact SHA-256.

Only `candidate-console.html` / `candidate-console.js` were conditionally PATCHed, followed by one scoped two-resource `PublishXml`. Current, published and authenticated served hashes match: HTML `7bd6eeac190b7c79005d454e36cb30083aada6c27065ba0308e502eae06631b7`; JavaScript `ae973d67820a6c8ab9a5ce3bb52442a6aaee635f8086d80e6c46f82799b7dfac`; served JavaScript token `ae973d67820a`. Environment configuration and policy bytes are unchanged. Final readback confirms assembly 1.0.11.0, unchanged handler/API identity and **25 inputs / 11 outputs**, unchanged security fingerprint and memberships, inactive legacy guards, and the exact-org NORMAL gate still **true**.

Validation: package rebuild **zero warnings/errors**, **17 focused SDK assertions**, **4 focused UI tests**, **5 directly affected Console/deployment static assertions**, JavaScript/PowerShell syntax, and whitespace checks passed. The broad static suite was not repeated. These are synthetic offline checks and deployment readbacks, not live business acceptance. The protected 1.0.10 package and both prior Console payloads were hash-verified for [rollback](ROLLBACK_PLAN.md#record-call-1011-rollback); earlier journals/plans were preserved. No Candidate business reads/writes, automated lifecycle UAT, Calendar/role/team/Entra/global-guard changes, journal reset, commit or push occurred.

## Candidate pagination and Answered-to-scheduling 1.0.10 deployed (2026-11-18)

**Status: Candidate Core 1.0.10.0 and the two-resource Console delta are deployed; technical readback passed, and owner manual functional acceptance remains pending.** Final authenticated readback matched the authorized VN LMV IT organization/environment, the existing handler/package identities, exactly 25 Custom API inputs / 11 outputs, unchanged `prvReados_sr_cand`, and the existing exact-organization `os_sr_ncrcfg` value with `enabled=true`. No Candidate business operation or automated lifecycle UAT was executed.

The package SHA-256 is `fa0716a401f887b28bc2c7b1fb71f5264ece4490c084fb99697a0063c9263404`; the embedded assembly SHA-256 is `569e24423aa1e3352ef227c59fd1802ca78cb9cd3d509b94384f6572e4d5832f` (1.0.10.0). The exact delta is the package, three optional `os_sr_cact` paging inputs, two scoped-read response properties, and only `candidate-console.js` / `candidate-console.html`. The existing API execute privilege and all existing parameters remain unchanged. No Calendar, role, organization configuration, or Candidate data changes are included.

The [1.0.10 release manifest](CANDIDATE_CORE_PAGINATION_1.0.10_RELEASE_MANIFEST.json) records the source hashes, package, exact five-component API metadata delta, deployment order, and compatible rollback to 1.0.9. Its bytes and pre-deployment status fields remain frozen because the original plan and consumed journals bind its SHA-256; this section is the current deployment receipt. The owner business Go Live decision remains separately recorded in the [1.0.9 release manifest](CANDIDATE_CORE_NORMAL_CREATE_1.0.9_RELEASE_MANIFEST.json); this release did not change the enabled gate.

**One-shot recovery:** the [metadata runner](../scripts/Deploy-BsoRsCandidatePaginationApiMetadata.ps1) reconciled the three prior inputs and `ScopedHasNextPage` against their original IDs, names, types, request optional flags, API bindings and Solution memberships, then pinned their fresh version numbers/ETags. `ScopedTotalCount` was absent by both name and planned ID. A new hash-bound continuation reserved a unique journal-derived claim and dispatched only that output once. All four prior versions and both earlier journals were preserved; no metadata write was replayed. Ordinary preflight/apply still reject partial baselines. Final API SHA-256 is `1a941478d04b335e6eb4aa6ea89fac813e233225f847713cd99231661db23fc1`; the exact 96-membership inventory matches the original baseline plus the five planned additions.

The [package updater](../scripts/Update-BsoRsCandidatePluginPackage.ps1) pushed the already-built artifact once, with zero retries. A narrow compatibility fix interprets the original pagination baseline's offset-less UTC timestamp correctly without rewriting it or weakening the original plan fingerprint. Post-push topology verified assembly 1.0.10.0, unchanged API/handler identity, inactive legacy guards, unchanged security fingerprint and NORMAL gate. A fresh unmanaged solution export was unpacked outside the repository; its Candidate Core package SHA-256 equals the reviewed release package exactly, and it contains the final 25/11 API contract.

Only `candidate-console.html` and `candidate-console.js` were changed using two fresh-ETag PATCHes and one two-WebResource-only `PublishXml`. Current, published and authenticated direct `/WebResources/` GET hashes all match: HTML `377d9996c2518d2c5b45b307cf44c2ed21362e1457c128a09c38fdd7ab2e95c3`, JavaScript `b6a87078ca7bb840e80060b86e6891660bb98b44ad013d75c4516cc01daf9803`. The served HTML references JavaScript cache token `b6a87078ca7b`. Environment configuration and policy hashes remain unchanged at every layer. The Console was not opened during verification, avoiding automatic Candidate reads.

Pagination (default 10, server-side search/filter/order) and Answered-to-Waiting Manual Scheduling are deployed for owner manual testing. The protected 1.0.9 rollback package and prior two-resource bytes remain available; [rollback details](ROLLBACK_PLAN.md#candidate-pagination-and-answered-to-scheduling-1010-rollback) distinguish verified artifacts from an unexecuted recovery. No Candidate business reads/writes, Calendar/role/team/Entra/global-guard changes, journal reset, commit or push occurred.

Focused validation: **84 offline package-updater/metadata assertions passed**, including prior-journal mutation rejection, required-flag/type/binding checks, exclusive claim preservation, no replay/second dispatch, unchanged component versions and legacy UTC timestamp handling. `git diff --check` passed. No broad suite or functional UAT was repeated.

**Historical partial release (2026-11-17):** the first metadata attempt stopped before any POST because of an interpolated query variable. A separately journaled attempt dispatched three request parameters and `ScopedHasNextPage`, then response readback received HTTP 400 because it selected unsupported `isoptional`. Both defects were corrected, both consumed journals retained, and the partial baseline was not bypassed. The separately authorized continuation above completed the missing fifth addition without replay.

## NORMAL Create Candidate 1.0.9 enabled (2026-11-17)

**Historical status: NORMAL Create was enabled for the exact VN LMV IT organization under Candidate Core 1.0.9.0 and the owner-authorized NORMAL Console profile.** The app owner's decision for owner-entered real Candidate data is recorded in the [1.0.9 release manifest](CANDIDATE_CORE_NORMAL_CREATE_1.0.9_RELEASE_MANIFEST.json). A fresh read during 1.0.10 release preparation again found the exact-org `os_sr_ncrcfg` value enabled. This task did not alter the value.

At the 1.0.9 activation, the `os_sr_ncrcfg` value was changed once from the exact organization-bound disabled value to enabled using a fresh row ETag, and immediate readback verified it. Candidate Core handler/package version 1.0.9.0, all nine API outputs (including `CreatedCandidateId` and `CandidateNumber`), unchanged 22 request parameters, effective Candidate Create privilege for the deployment identity, and unchanged role/security fingerprint were verified. No Candidate business operation was invoked. The latest enabled readback is recorded in the 1.0.10 section above.

The four reviewed Console WebResources (environment configuration, HTML, policy, and JavaScript) were conditionally updated and published together using four fresh-ETag updates and one scoped WebResource-only `PublishXml`. Current, published, and served hashes were verified. The external runtime configuration keeps the configured SingleUserDev synthetic proof/path intact while allowing explicit NORMAL mode; direct-write fallback, diagnostics, Calendar, and availability remain disabled. The [Console release manifest](CANDIDATE_CONSOLE_NORMAL_MODE_RELEASE_MANIFEST.json) contains no target identifiers or target configuration values.

**Control classification:** the deployed 1.0.9 runtime gate enforces exact organization binding, effective Candidate Create, input/reference validation, ownership, and operation idempotency. The code does not enforce organization-wide auditing, a particular retention duration, DLP policy selection, or a separate privacy approval. Available project evidence does not establish a specific applicable corporate rule requiring those as activation gates. The previously observed organization audit switch remains OFF, the configured 30-day retention value is not an approved policy, and exact DLP applicability is unresolved; these settings were not changed and are not represented as policy-compliant. Follow any applicable documented policy if one is identified by its authorized owner.

The [safe server-side rollback](ROLLBACK_PLAN.md#candidate-core-normal-create-109-rollback) conditionally disables and verifies the exact-org gate, immediately blocking NORMAL mutations while retaining the protected 1.0.9 handler and additive API outputs. Restoring all four pre-NORMAL 1.0.9 Console resources is a separate, optional UI change that is not automated or rehearsed. Downgrading to unprotected 1.0.8 is prohibited. Owner manual functional testing remains pending. The app is available at [Candidate Management](https://org14938ec2.crm4.dynamics.com/main.aspx?appid=3709bb7c-28cd-f111-a05c-70a8a581cbfa).

The initial 1.0.9 backend deployment and its Console recovery incident are recorded below as historical release evidence. No package rebuild/redeployment, shared role/team/Entra change, Calendar change, global guard change, Candidate test write, automated lifecycle UAT, commit, or push occurred during activation.

**Stopped and reconciled Console dispatch:** the first JS PATCH accidentally uploaded dispatch-journal bytes because the new helper shadowed the payload path. Readback detected this before publication; the published Console remained baseline. The helper was corrected with a focused regression. A fresh recovery PATCH returned HTTP 412 without mutation because the unpublished layer ETag is not the base-row conditional-update ETag. Recovery then used a fresh individual WebResource GET ETag, an exact unpublished hash and new journals; the intended JS/HTML were installed and only those resources published. Consumed journals were retained, not reset or resent. The manifest's response-component type was reconciled to actual `10038` without additional tenant writes. No erroneous draft was published.

The clean Release rebuild produced `os_sr_cact_pkg.1.0.9.nupkg` with package SHA-256 `5b08bcfde39207d5069ce9c55ee4e1794622d69e7d0f148277f7b8f04a89802b` and embedded assembly SHA-256 `ea4a3cdcc6f17aff48441827eee7923dcf63df935ba55e56a02c5a84be4729bb` (assembly/file version 1.0.9.0). Offline validation passed: **961 SDK assertions**, **253 operation-engine assertions**, **26 Console runtime tests**, and **80 Console static checks**. Response-property XML parsed and matched Guid/String types. These are local tests, not tenant authorization or functional acceptance.

Only focused release tooling tests were run (**20 checks**); the completed backend/Console suites were not repeated. The live release preflight and final readback used no Candidate API invocation or Candidate business read/write. Owner manual acceptance remains pending.

## Historical NORMAL dropdown correction (2026-11-12)

This section records the Console selector milestone before the 1.0.9 NORMAL-mode release; its statement that NORMAL business operations were blocked is superseded by the current status above.

**Status: published and visible dropdown binding verified, NORMAL selected.** Browser inspection identified one visible Console iframe serving the pre-selector HTML and JavaScript token `672292a5acb0`, with one reference each. Reloading the UCI page did not clear this stale stamped-resource response. A no-store fetch of the same stamped HTML URL still returned old content, while a cache-busting query returned the published selector HTML. The [previous release manifest](CANDIDATE_CONSOLE_NORMAL_REFERENCES_RELEASE_MANIFEST.json) remains unchanged; publication alone had not refreshed this visible instance.

The [corrective release manifest](CANDIDATE_CONSOLE_MODE_BINDING_RELEASE_MANIFEST.json) records the new HTML/JavaScript pins and previous-release rollback hashes. Two fresh-ETag updates and one two-resource-only `PublishXml` returned HTTP 204; readback reconciled the publication. A separate dispatch journal retains rollback bytes, with zero retries or journal reset. Environment, policy, backend, security, navigation and Calendar components were not changed.

The [Console](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console.js) now explicitly labels the configured mode **SingleUserDev**. Generation and per-selector request identity checks prevent obsolete success/failure responses from changing current options, and superseded NORMAL paging stops. Initialization and refresh invalidate older reference generations. Mode changes still clear prior options and require explicit selection; NORMAL is neither automatically selected nor remembered.

The cache-busted app entrypoint uses the supported `main.aspx` WebResource `data` query parameter `release-658e596dc027`. It produced a visible iframe URL containing that parameter and the new JavaScript token `658e596dc027`; initial SingleUserDev options remained **1/1/1**. After explicit NORMAL selection, actual visible option counts were **Position 2, Candidate Source 2, Assigned TA 3**, excluding placeholders. Refresh retained those counts. Each option's ID and name matched an authenticated Active-row query exactly. Only one visible Console instance was found; effective HTML/JavaScript hashes matched the new manifest.

Use the fresh app link supplied in the owner handoff rather than the old cached tab/bookmark, select **NORMAL**, compare the three dropdowns, and use **Refresh reference options** after reference changes. Select **SingleUserDev** for the accepted synthetic Candidate workflow. NORMAL Candidate reads/writes remain blocked in this synthetic DEV environment; this correction grants no real-data authorization.

Validation: **29 synthetic offline reference checks**, **80 static Console checks**, and **60 policy/isolation/profile tests** passed, including delayed old-mode success and obsolete refresh failure. Live inspection was limited to entrypoint loading, mode/reference binding and authenticated reference reads. No Candidate writes, lifecycle UAT or owner acceptance occurred.

## Historical NORMAL Candidate reference selectors (2026-11-12; pre-1.0.9)

**Historical status at this milestone: explicit NORMAL Active-reference browsing implemented and published; normal Candidate operations remained blocked until the 1.0.9 NORMAL-mode release.** The owner requested that Position, Candidate Source, and Assigned TA match the authenticated user's corresponding Active Dataverse lists. Live inspection of those views found the `statecode eq 0` filter, without additional reference-name filters. Authenticated read-only queries returned **2 Positions, 2 Candidate Sources, and 3 TAs**. These are accessible Active-record counts, not a claim of owner-tested dropdown rendering.

The [Console](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console.js) now offers explicit user-facing NORMAL selection and **Refresh reference options**. NORMAL references use authenticated native Dataverse Web API queries, all pages, and metadata-derived primary IDs/display names. No `[DEV]` name exclusion or profile-bound ID filter applies in NORMAL mode. Loading, empty, invalid-response, and API-error states are explicit; refresh retains a still-accessible selected ID, updates its display name, and clears removed/inactive selections. Mode changes clear Candidate forms/detail/list state and do not remember or automatically select NORMAL. The existing SingleUserDev verifier, genuine v4 proof checks, scoped reads, fixed reference restrictions, and backend validation remain unchanged.

At the 12 November selector milestone, the synthetic DEV configuration permitted reference-only NORMAL reads and blocked Candidate business operations. The later 1.0.9 NORMAL-mode release and exact-org activation supersede that historical restriction; see the current status at the top of this document. The DEV Candidate Core handler still requires its approved synthetic scope for SingleUserDev. Explicit NORMAL now uses the existing Candidate Core business actions without `SyntheticScopeId` or a synthetic proof, while backend checks remain authoritative.

The [version-specific selector release manifest](CANDIDATE_CONSOLE_NORMAL_REFERENCES_RELEASE_MANIFEST.json) preserves the frozen historical manifests. Only the [HTML](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console.html) and JavaScript were conditionally updated with fresh ETags: two HTTP 204 updates, zero retries. Publication initially stopped **before dispatch** because a refreshed draft legitimately has a different layer-specific unique ID from the published row. The narrowly affected pre-publication check now validates the stable WebResource ID/name/type and exact current content, without relaxing the existing publish-only helper. The acknowledged drafts and original rollback snapshot/journal were reconciled; one two-ID WebResource-only `PublishXml` then returned HTTP 204, with zero repeated content updates and zero journal reset.

Published/current and direct effective `/WebResources/` GETs match the reviewed HTML SHA-256 `66f4fa3327284335e5f070cd6f375aa3d00b138cfd506c390da56146a93614d0` and JavaScript SHA-256 `f0f0669cdbc9110414177bc08c2b57eacaf19f4030f860990707e96d285a43f8`. Environment and policy resource hashes remained unchanged. No Candidate business writes, role/team changes, Entra creation, API/assembly changes, Calendar changes, navigation changes, global guards, commit, or push occurred.

Validation passed: **80 Console static assertions**, **27 offline reference runtime assertions**, and **60 existing policy/isolation/profile tests**. All runtime tests use synthetic stubs, not tenant lifecycle operations. No automated functional UAT or owner acceptance is claimed. The shared UCI page was not reloaded after publication; the owner should reload Candidate Management, explicitly select NORMAL, compare its three dropdowns with the Active lists, and use **Refresh reference options** after reference changes. Select the configured synthetic workflow again for accepted DEV Candidate testing.

## Candidate Console proof rejection and scoped refresh (2026-11-12)

**Status: Candidate Core 1.0.8.0 deployed and technical readback verified; owner UI testing remains pending.** The previous 1.0.7.0 verifier returned HTTP 400 `SYNTHETIC_OWNER_REJECTED`, before the Console could issue `ScopedData` reads. Effective administrator visibility was verified through the existing `admins` Office Group team, which carries System Administrator; direct user membership remains the `BSO-RS Support - BSO` role. Exact-scope reads found one Candidate, one Call, one Status History row, and no Interview Schedule, with all returned rows owned by the configured user. The previous verifier's projections omitted `ownerid` for its child-row checks and also omitted Call/History actor columns, so `ValidateRow` received null values and rejected valid rows. The minimal source fix now requests those fields only for SingleUserDev; the SDK harness confirms valid rows pass while wrong owner/actor values still reject.

Candidate Core 1.0.8.0 remains built locally as `solutions/CandidateCorePackage/bin/Release/os_sr_cact_pkg.1.0.8.nupkg` (internal artifact version `1.0.8`, assembly/file version `1.0.8.0`, registered Dataverse package-record version `1.0.0`). The new [version-specific 1.0.8 release manifest](CANDIDATE_CORE_1.0.8_RELEASE_MANIFEST.json) preserves the frozen historical manifest and binds the verified package SHA-256 `632840178413e40497e450a0cf9664d7d59dee83fdd7a6f836e4046f409cf739`, DLL SHA-256 `d2ee192d55092782e582e41f2e4d618db6f8482ae19e7736e481a4e00e12557b`, and verified 1.0.7 rollback artifact. Offline artifact planning passed with zero network operations; the SDK harness passed 947 assertions and the focused guarded-updater suite passed 37 assertions. Live Custom API metadata (22 inputs, seven outputs, including optional `ProfileFieldMask`) matched the recorded hash; no API metadata write is needed or planned.

The **previous attempt** stopped with `PACKAGE_SECURITY_PREFLIGHT_FAILED` before dispatch. The live BSO role has 65 privileges versus the source's 60; the five additional Availability Query/TA/Location privileges are documented in the [DEV provisioning report](P0_SLICE_2A_DEV_PROVISIONING_REPORT.md). The Reference Admin role's 20 privileges match source, but it has one direct user assignment and zero team assignments; the ordinary updater preflight requires no assignments. That attempt made no tenant writes; its evidence and historical manifests remain preserved.

**Authorized unchanged-security deployment (2026-11-12):** Source and package inspection established that the projection-only package replacement neither contains nor writes role definitions or assignments. The five extra BSO grants match exactly: Basic Create/Read/Append on Availability Query and Global AppendTo on TA/Location; no extra protected Candidate Core business-write grants are admitted. The existing Reference Admin principal was identified read-only, with its identity retained only in external evidence. These are shared-environment baseline differences, not a waiver of runtime ownership/scope validation, platform permissions, or Production gates.

The [guarded package updater](../scripts/Update-BsoRsCandidatePluginPackage.ps1) now supports explicit DEV-only `-AssemblyOnlyPatch` with the [1.0.8 manifest](CANDIDATE_CORE_1.0.8_RELEASE_MANIFEST.json), a pinned external security/deployment baseline, no-change API contract, and verified rollback artifact. This path permits existing package content replacement only. It fingerprints exact role privileges/depths/identities, user/team assignments, and assigned principals' direct roles/team memberships before and after dispatch; any change rejects. Ordinary security preflight remains unchanged. Artifact, target, package/assembly/handler identity, installed-version, membership, inactive-guard, API, rollback, and fresh package ModifiedOn checks remain active. PAC push has no atomic If-Match contract here; this does not claim atomic concurrency protection.

The focused updater suite passed **52 assertions**. Live preflight passed, followed by **one** supported `pac plugin push`, zero retries, and `DEPLOYMENT_CONFIRMED` reconciliation. Independent readback verified assembly `1.0.8.0`, the unchanged package-record identity/version `1.0.0`, unchanged active handler/API metadata (22 inputs, seven outputs, optional `ProfileFieldMask`), unchanged Solution membership, and unchanged security fingerprint `1cb88bf132899c6feec4101bc1290acfbaaa25a0161d8c36a628c55efaa2e26c`. The verified 1.0.7 rollback remains available. No roles, assignments, teams, SingleUserDev profile, Console WebResources, Calendar, API metadata, or Candidate business data were changed. No publication, lifecycle UAT, journal reset, commit, or push occurred. Live v4 proof issuance and dropdown rendering are **not yet verified**; the owner performs manual UI testing.

**Owner-rejection trace (2026-11-12):** The authenticated Console's Xrm user ID and the environment's `systemuser` row match the configured SingleUserDev actor. The active profile is version 3 and binds the expected existing synthetic Candidate scope. Live Custom API metadata links `os_sr_cact` to the File Store Candidate Core assembly version 1.0.7.0. A fresh read-only verifier request returned HTTP 400 / `0x80040265` / `SYNTHETIC_OWNER_REJECTED`. The scoped Candidate, Call, and History rows are owned by that actor, with no scoped Interview Schedule; the four configured DEV references are active and match the profile. Existing team-derived System Administrator visibility was verified; no row ownership mismatch was found. The source cause is the verifier's missing projection attributes, not a proven bad data row. Organization Plugin Trace logging is Off, and no matching `plugintracelog` row is available; no tracing change was made.

**Exact-scope query and source diagnosis (2026-11-12):** Read-only queries under verified team-derived System Administrator visibility selected the verifier's four tables by the exact synthetic Candidate relationship and returned one Candidate, one Call, one Status History row, and zero Interview Schedule rows. Each returned owner lookup resolved to `systemuser` and matched the configured owner. The verifier then selected only Candidate lookup fields (plus Interview Schedule TA/Location) for the children, but `ValidateRow` requires `ownerid` on every child and the Call/History actor fields as well. Since these attributes were absent from the returned `Entity`, the owner and actor checks rejected the row as null. The focused source change adds only those required validation columns for SingleUserDev; existing BSO projections and all rejection checks remain unchanged. The offline Candidate Core SDK harness passed 947 assertions. No business data was modified.

Before this refresh, the UCI-loaded page was serving the older HTML (`ae91700bb1e0b85d7ac6522d3b56f0d8661e36f7cb9ad4d96c180819f5ee680b`) and JavaScript (`8eaba920dae9af925e9269b50579109cfed78e5fbdbca1de2de12f91f4d8ea13`), while direct WebResource requests returned the previously deployed bytes. The HTML, policy, and Console scripts were conditionally updated and published as three WebResources only. The deployment helper used the exact reviewed source hashes, verified the external live DEV configuration, and preserved the historical release manifest.

Deployment evidence reports three HTTP 204 resource updates and one HTTP 204 WebResource-only `PublishXml`, with published-layer readback reconciled and zero retries. Effective `/WebResources/` GETs returned HTTP 200 and matched the local bytes: HTML `fdd9fc9ee3fec019b21806e9beb9bc1c5ee21777b47bcfcd8eeac4d827228bcb`, policy `8f9308f512fde32c4059963b3559ca788b766b5895cb46989c0f48a7e983c684`, and Console JavaScript `672292a5acb0011dec256df536f42087c8e5eff1a42a226318fedbfdf5a9bcae`. The HTML cache tokens match these script hashes; its environment token remains `21ddcd925916`. The UCI app-host route was not reopened after publication, so only direct effective WebResource delivery is verified.

The Console now surfaces an allowlisted server rejection code and keeps the workflow blocked when proof fails. The “Candidate Core Path” label is deferred until proof, required references, and the Candidate list have loaded. These changes do not authorize or simulate a successful proof. Owner functional testing remains pending; no Candidate/related business reads or writes, Playwright, or lifecycle operations were performed during the refresh.

## Candidate Console reference dropdown remediation (2026-11-12)

**Status: authorized dropdown remediation deployed; effective content verified; owner functional test pending.** Ordinary reference selectors continue to query active Dataverse rows with the existing synthetic-data filters. In SingleUserDev, the Console validates each fixed `ScopedData` response against the current proof's exact Position, Source, TA, or Location ID, displays the server-returned name, and preselects that exact ID. Loading, no-active-record, and unavailable states are explicit. These changes do not broaden server-side mutation scope.

On 2026-11-12, `pac org who` and Dataverse `WhoAmI` matched the authorized VN LMV IT target. Fresh exact component identities, published/current content, versions, ETags, and Solution membership were reconciled before writing. The two content-only conditional WebResource updates returned HTTP 204; the current-layer hashes matched the reviewed local payloads, and the published layer remained unchanged before publication. One WebResource-only `PublishXml` covering exactly the JavaScript and HTML returned HTTP 204; no Publish All was used.

Post-publication published/current readback and effective `/WebResources/` responses matched the intended bytes. JavaScript version `14527325` has SHA-256 `f6f982a6782d271c0ac6e1d1219e67df827ca9308890838b378a7b118b0ad29c`; HTML version `14527330` has SHA-256 `490112e3bb5805ea6fd1c174ae4c0df62735b22ae161aa83a66aa31c7fb5f972`. The served JavaScript cache token is `f6f982a6782d`; the environment-script token remains `21ddcd925916` and matches the live environment resource. The three selector implementations and loading/empty/error handling were confirmed in served JavaScript. The original owner-reported runtime cause was not independently diagnosed, and no browser or functional test was run. Candidate writes, Playwright UAT, and lifecycle mutations were not performed; owner manual testing remains pending.

## Existing Candidate continuation contract (2026-11-12)

**Status: offline authorization contract implemented and tested; live continuation NOT RUN.** The previously reconciled synthetic Candidate is `CAND-00001067` (`4d6001a1-cc03-4d22-a665-f4a9a791ccbf`). The prior readback confirmed its marker, references, original Create correlation, and Need Call Candidate status, with zero Calls, Schedules, and History. The Create remains business-state-confirmed, not HTTP-response-confirmed; scoped v4 reads do not expose Receipts.

Added [continuation authorization support](../tests/playwright/continuation-authorization.cjs) as a distinct contract, without changing the existing zero-dispatch successor rules. Issuance validates the expired predecessor's immutable authorization/slot/journal, inactive runner, fresh v4 proof, exact synthetic Candidate readback, original Create correlation, and a separate explicit owner decision. The derived scope binds the exact actor, environment, Candidate ID and references; permits only RecordCall/Answered then ProceedToScheduling; excludes CreateCandidate; and expires within two hours. Per-action claims are exclusive and append-only; dispatch reservation revalidates the same fresh proof and unchanged pre-operation readback, and applied acknowledgment requires the matching operation correlation and scoped state/History readback. Ambiguous responses cannot be replayed. The predecessor authorization and journals remain unchanged.

No separate continuation authorization was supplied, created, or claimed, and this contract is not integrated into a live browser runner. Therefore Call Answered, Proceed to Scheduling, History acceptance, and reload persistence remain NOT RUN; there were zero new tenant writes in this work. The original Create was not retried.

The exact APAC OneCollector HTTPS POST/XHR endpoint is now included in the narrow optional-telemetry classifier, and the runner delegates abort-only suppression without setting lifecycle failure. Focused offline tests confirm unknown POSTs remain blocked, Candidate mutations remain forbidden without the one-shot arm, and operation-response matching still requires the intended action/correlation. However, the historical request lacks initiator, content type, and payload-schema evidence, and no browser rerun occurred; the request's full runtime classification remains INCOMPLETE, not a browser-verified pass.

Focused validation passed: syntax checks and 80/80 tests across [independent authorization](../tests/playwright/independent-authorization.test.cjs), [telemetry routing](../tests/playwright/platform-support-request.test.cjs), and [request classification](../tests/playwright/request-classification.test.cjs). Tests used synthetic offline fixtures only; no tenant access, owner authorization creation, or lifecycle operation occurred.

## SingleUserDev lifecycle invocation stopped after CreateCandidate (2026-11-12)

**Status: CreateCandidate committed and verified; remaining lifecycle NOT RUN.** The one-shot `singleuserdev-uat-runner-02` invocation verified the authenticated owner, organization, fresh SingleUserDev v4 proof, approved references, and an empty scoped baseline. It then reserved and forwarded exactly one `CreateCandidate` operation. The runner did not capture the operation response or HTTP status: while the attempt outcome was still unknown, it failed closed on an unclassified Microsoft telemetry `POST /OneCollector/1.0/` (`XMLHttpRequest`) and terminated with `UAT_UNKNOWN_REQUEST_BLOCKED`. The append-only journal is terminal `STOPPED_NO_RETRY_RECONCILE_ONLY`, with one reserved CreateCandidate and no retry.

A fresh v4 proof and approved `ReadScopedCandidates` read resolved the Create outcome: exactly one row matched the approved synthetic name/email and Create correlation, with the expected Position, Source, and TA references. Candidate Number is `CAND-00001067`; status is Need Call Candidate. Scoped `ReadScopedCalls`, `ReadScopedSchedules`, and `ReadScopedHistory` each returned zero rows. The v4 scoped contract does not expose operation receipts; no direct receipt read was attempted. Reload persistence was not tested.

No Call Answered, Proceed to Scheduling, manual Schedule, Status History, email, or Outlook operation was dispatched. Calendar remains disabled. Do not retry runner-02 or use the existing zero-dispatch successor path; it still refuses succession after this committed Create. The separate offline continuation contract is documented above, but the live continuation remains blocked pending a distinct explicit owner authorization and runner integration.

## Unified Playwright authentication routing (2026-11-12)

**Status: shared callback routing implemented and both read-only browser modes passed; no Candidate writes.** The passing authentication-only runner loaded the callback origin from the protected local lifecycle descriptor. The lifecycle runner instead selected the callback from the independent authorization scope, falling back to the organization origin when the callback property was absent. Runner-02 has no scope callback property. This mismatch caused the strict CRM-to-organization handoff predicate to reject the root navigation POST before WhoAmI; it was not evidence that every root POST is an OpenID callback.

Both runners now use one resolver and classifier. The callback origin is taken from the local pin; a scope-provided value is accepted only when it exactly matches that pin. The organization origin is not used as a callback-origin fallback. Root POST evidence records endpoint/source origin and path, method, resource type, navigation status, redirect chain, normalized content type, recognized authentication parameter names, and structural field types/counts only. It never retains parameter values, cookies, tokens, or raw request bodies. The captured request was an HTTPS form-encoded document-navigation `POST /` from the pinned regional CRM callback origin to the VN LMV IT organization origin; it contained exactly `code`, `id_token`, `session_state`, and `state`, no unexpected fields, and was classified `AUTH_NAVIGATION`. The request returned successfully in the read-only run. Unknown root POSTs and wrong-origin, wrong-source, malformed, or unexpected-field requests remain blocked.

The authentication-only browser check passed WhoAmI, SingleUserDev v4 proof, scoped Candidate baseline (zero), and request safety; the callback responses were HTTP 200/302. The lifecycle runner's explicit read-only mode also passed WhoAmI, v4 proof, and a zero scoped Candidate/Call/Schedule/History/Receipt baseline, with zero unknown or forbidden requests. `dispatchedOperations` was empty; the runner exits before claim and Candidate UI actions, and its route guard rejects business operations while read-only mode is enabled. Authorization and slot hashes were unchanged, and the runner-02 claim journal remains absent. No lifecycle mutation, router-wide POST allowance, authorization change, backend/package, role, or Calendar change occurred. See the [shared routing checks](../tests/playwright/authentication-routing.test.cjs) and [procedure](../tests/README.md#independent-owner-authorized-attempt-local-support).

## Earlier SingleUserDev lifecycle execution attempt (2026-11-12; superseded)

**Historical status: BLOCKED BEFORE CLAIM; zero Candidate writes.** The existing `singleuserdev-uat-runner-02` authorization was present, unclaimed, and valid through `2026-11-12T10:00:38.103Z`. The existing lifecycle runner was invoked once with its no-retry configuration. During identity verification it blocked an `UNKNOWN_REQUEST_BLOCKED` document-navigation `POST /` on the sanitized organization host. At that time, the owner identity check failed; fresh v4 proof, reference readback, scoped Candidate baseline, and authorization claim were not reached. The claim journal remained absent, and no Candidate, Call, Schedule, History, or Receipt operation was dispatched. This first run did not capture enough request structure to classify the POST; subsequent read-only evidence and the shared-routing result above resolve that discrepancy. No router, backend, package, role, Calendar, or profile changes were made during that attempt.

## SingleUserDev expired-slot reconciliation (2026-11-12)

**Status: successor authorization created; Candidate lifecycle not dispatched.** Read-only reconciliation verified the exact owner and organization through browser WhoAmI and a fresh v4 proof, all four profile-bound DEV references as unique and active, and zero scoped Candidate, Call, History, or Schedule rows. The original `singleuserdev-uat-runner-01` authorization was expired, its marker-specific slot hash matched the immutable authorization, and its attempt journal was absent (unclaimed; zero dispatches and no business correlations). The prior failed Create correlation remains excluded. The bounded owner-scoped API does not expose Receipts; no direct or elevated receipt query was used.

Implemented append-only SingleUserDev succession in [independent-authorization.cjs](../tests/playwright/independent-authorization.cjs). The new path permits only an expired predecessor with no claim journal, or a valid terminal zero-dispatch journal plus inactive runner. It requires fresh matching owner/proof/readback evidence and zero scoped rows, keeps owner/scope/marker/references fixed, extends excluded correlations, and creates a unique bounded generation. A `wx` successor link supersedes the predecessor without changing or deleting its authorization or slot; each generation has its own exclusive slot. An ambiguous dispatch, incomplete journal, nonzero row count, mismatched actor/scope/marker/reference, stale proof, competing generation, or interrupted write fails closed. BSO v2 remains unchanged. See [the authorization test procedure](../tests/README.md#one-shot-synthetic-lifecycle-preparation).

The read-only evidence passed and the protected local successor `singleuserdev-uat-runner-02` was created, expiring at `2026-11-12T10:00:38.103Z`. The predecessor authorization and marker slot remain intact; its append-only successor link now points to the new generation. The successor slot exists and is still unclaimed (no attempt journal). Focused `node --test .\tests\playwright\independent-authorization.test.cjs` passed 58/58, including expired-claim rejection, unresolved-dispatch refusal, zero-dispatch succession, correlation exclusion, identity mismatch rejection, concurrent successor issuance/claim exclusivity, and BSO v2 compatibility. No Candidate or related tenant writes, backend/package changes, role changes, or Calendar changes occurred. Per this request, CreateCandidate remains not run.

## SingleUserDev lifecycle attempt (2026-11-12)

**Status: BLOCKED BEFORE MUTATION; no Candidate lifecycle writes.** The authenticated owner browser passed WhoAmI and the current server-issued SingleUserDev v4 proof. Four profile-bound reference reads each returned exactly one matching active row (`statecode=0`), and the scoped Candidate baseline returned zero rows. Calendar remains disabled.

The existing marker-bound one-shot authorization expired at `2026-11-12T07:58:43Z`. Its attempt journal is absent, but its marker-specific authorization-slot file exists. The local creator reserves this slot exclusively (`wx`); the supported mechanism has no successor slot for the same marker. The authorization was not claimed, renewed, reset or overwritten. No Candidate operation was dispatched.

The live v4 contract returns `candidateId` equal to its child `scopeId`; it does not return the synthetic marker in that field. The local authorization separately binds the marker to the exact synthetic name/email. The lifecycle validator and fixtures were aligned to that contract while retaining the separate marker binding. Focused `node --test .\tests\playwright\independent-authorization.test.cjs` passed 49/49, including the historical BSO v2 path. No tenant or deployed-component change was made.

**Remaining blocker:** an explicit supported disposition/authorization mechanism is needed before another one-shot authorization can be issued for the occupied marker slot. Do not delete, reset, overwrite or bypass the slot. The lifecycle remains not run.

## Browser router authentication-only verification (2026-11-12)

**Authentication and bounded reads: PASS; overall request safety: FAIL; lifecycle: NOT RUN.** A headed read-only run confirmed the previously blocked organization-root request was an OpenID sign-in handoff: HTTPS `POST /`, `application/x-www-form-urlencoded`, document navigation from the locally pinned regional CRM callback origin. Only form-field names (`code`, `id_token`, `session_state`, `state`) and an empty unrecognized-field count were retained; no field values, headers other than Content-Type, cookies, tokens, or request body were recorded. The [authentication predicate](../tests/playwright/authentication-request.cjs) now admits only the pinned CRM-to-organization root handoff with the exact recognized OpenID or WS-Federation field shape and no extra fields. Other CRM POSTs and API writes remain blocked.

The corrected headed run observed callback HTTP 200/302, passed fresh WhoAmI and exact owner/organization verification, passed the server-issued SingleUserDev v4 proof, and returned a scoped Candidate baseline count of zero. It performed zero Candidate mutations and did not invoke the lifecycle. The existing one-shot authorization remained `UNCLAIMED`; its file and claim journal hashes, and the historical lifecycle journal, were unchanged. The v4 path did not open Candidate Management or read references, calls, history, schedules, or receipts.

The overall runner still exits nonzero because it blocked two same-origin non-navigation CRM XHR POSTs to `/AppWebServices/MetadataService.asmx/GetResourceStrings`. Their request bodies were not inspected, so they remain unclassified and blocked; the path suggests metadata/bootstrap but does not prove a safe non-business operation. This did not prevent the authentication, proof, or scoped Candidate read. No exception was added for this endpoint. See the sanitized [authentication-only report](../tests/playwright/results/2026-11-12T08-03-08-971Z/authentication-only-report.json). The focused [request-classification tests](../tests/playwright/request-classification.test.cjs) passed 10/10; no Candidate lifecycle or broader test suite was run.

## SingleUserDev 1.0.7 live acceptance and reconciled Create failure (2026-11-12)

The minimal Candidate Core 1.0.7 package is deployed to the approved DEV environment. The deployed package SHA-256 is `891A066C729DFDC47673F380FE38425194CB3CA37836CFD8DC472A650DE20242`, and the embedded DLL SHA-256 is `91495A6828F911AB67AEB629F3DB97ED71D410537E211497448AFD1897236023` (assembly 1.0.7.0; source commit `096d12d9a247adc3d5d85f4dd5a8e110d1654f8b`). The 1.0.5 package and DLL rollback hashes remain `6466A24CD032165AFF11B78846619E0A49F26268C554EF655FC233CA2E87C53F` and `278270A9388317CF63D1C8017FB7CE71575CEDCDF1A459CCF0E91BABAD497833`.

The existing Custom API now has the `ScopedData` String response property. The `os_sr_siso` profile is at version 3, preserving its BSO root and adding the owner-bound SingleUserDev child. The Console configuration is synthetic-only DEV, direct-write fallback disabled, diagnostics Off, and Calendar disabled. Only the four reviewed Console WebResources were updated and published; no global/table guards or legacy steps were enabled, and Calendar/Flow were not changed.

**Fresh owner-browser acceptance:** a reload through the authenticated Candidate Console issued proof v4 with exact organization/environment/actor binding, `SingleUserDevCandidateCoreApi`, scoped reads, `globalGuardsRequired=false`, and `calendarEnabled=false`. The four approved references each returned one row and the scoped Candidate read returned zero rows. Calendar controls remained disabled.

**Owner-authorized lifecycle attempt and read-only reconciliation:** the single `CreateCandidate` request (CorrelationId `fe902569-29b8-4af0-89c8-508190769e94`) returned HTTP 400. The submitted synthetic name/email did not equal the exact server-derived SingleUserDev identity bound to the original profile marker. The selected Position, Source, and TA IDs matched the active profile references. The deployed-source validation order therefore identifies the rejection as `INPUT_VALIDATION:SYNTHETIC_PROFILE_REJECTED`, before the operation store, Candidate creation, and Receipt creation. The raw HTTP error body/code was not retained by the browser request handler; no matching Plug-in Trace Log row was available, so this is a source-and-input-derived diagnostic, not a captured response message.

Read-only queries by the original correlation and SingleUserDev Candidate scope found no Operation Receipt, Candidate (including the expected profile identity), Call Log, Status History, or Interview Schedule. No committed partial workflow side effect was found. The request was not retried. No source, package, metadata, or tenant configuration change was made; this was an invalid synthetic input, not a demonstrated server defect. A fresh Create attempt requires separate explicit authorization and must use the exact profile-derived synthetic name/email. Call Answered, Scheduling, History acceptance, persistence, and Outlook actions remain not run.

**Corrected lifecycle preflight (2026-11-12; read-only):** the current owner direction authorizes one corrected DEV lifecycle, and a live profile read confirms enabled `PersistentDev` profile version 3 with the owner-bound `SingleUserDev` child. A fresh browser verification returned HTTP 200 / `SingleUserDevVerified` proof v4. The server-derived identity is `[SYNTHETIC-E2E] Playwright e425d4a1-961f-4e12-b46b-7503b05c4df2` / `pw-e425d4a1-961f-4e12-b46b-7503b05c4df2@example.invalid`; the four approved references are active and match the profile. The scoped Console Candidate list is empty, the Create gate is enabled after proof, and Calendar remains disabled. `pac org who` and the proof actor agree with the intended owner and approved DEV target.

No Candidate operation was dispatched. At that point the runner still required the historical BSO-only v2 authorization/proof path; no compatible v4 claim was configured. Create, Call Answered, Scheduling, History, receipts, and persistence UAT remained not run.

**SingleUserDev v4 runner implementation and headed preflight (2026-11-12):** the local lifecycle runner now preserves the BSO v2 path and supports exact SingleUserDev v4 proof, owner binding, profile references, fixed scoped reads, operation-scope validation, excluded-correlation checks, append-only one-shot claims, and direct protected-table read blocking. Focused offline authorization, request-classification, reference-scope, and recovery checks passed (88 tests).

One headed, zero-retry invocation was started with a new owner-authorized v4 local authorization. It failed during browser identity verification after a POST document navigation to the approved organization root was rejected as an unknown request. The browser WhoAmI and v4 proof were therefore not verified in this invocation. The sanitized report records zero Candidate operations dispatched, zero Candidate writes, and no claim journal. The authorization slot remains reserved but unclaimed; it will not be replayed or reset. The runner was then narrowed to allow only an organization-origin authentication callback with the existing strict Microsoft login/OpenID request classifier; that change is unit-tested but has not been exercised in a second live invocation. Create, Call Answered, Scheduling, History, receipt readback, and persistence acceptance remain not run. The current marker-specific authorization mechanism has no supported successor slot, so another run requires a separately approved disposition/authorization path rather than reuse of this invocation's authorization.

**Console status-label correction:** the live UI still showed the pre-proof “SYNTHETIC DATA ACCESS BLOCKED” label even though proof and scoped reads succeeded. Root cause was initialization rendering labels before server proof and not refreshing them after proof. A local correction now refreshes labels after successful initialization proof; the HTML script cache token and focused regression assertion were updated. This correction has **not** been published because the required controlled, component-scoped publication interval was not evidenced. The live Console's label therefore remains stale.

**Focused local validation:** `node --test .\\tests\\CandidateConsoleIsolation.test.cjs` passed 23 tests, and `pwsh -NoLogo -NoProfile -File .\\tests\\CandidateConsole.Tests.ps1` passed 79 checks. The source change affects only status presentation after successful proof; it does not change server authorization or data queries.

## Historical SingleUserDev owner functional scope: local 1.0.6 candidate, not deployed (2026-11-12)

The owner-designated existing administrator is the only intended interactive operator. The local Candidate Core source now contains a bounded DEV `SingleUserDev` path in package version 1.0.6.0. It is an optional child of the existing `os_sr_siso` profile: the root BSO actor/scope and approved references remain unchanged, while the child binds the owner to a distinct row scope, preserves the existing synthetic name/email marker, and requires server-side proof for Candidate reads and business operations. The BSO proof remains v2; SingleUserDev uses a distinct v3 contract. The Console configuration generator emits this mode only for synthetic-only DEV with Candidate Core enabled, direct-write fallback disabled, diagnostics Off, and Calendar disabled.

**Boundary:** this is a functional path, not isolation from the operator's administrative capabilities. The v3 proof explicitly reports `nativeWritesDenied:false`; it does not prevent administrative access outside the Candidate Console path or remove plugin-bypass capabilities. Non-admin security isolation remains separate. The profile's environment GUID is trusted configuration; the server pins the DEV organization ID. Exact live organization/profile bindings must be read back before deployment.

**Local verification:** the Candidate Core SDK harness passed 928 offline assertions, including the original BSO v2 binding under the dual-actor profile and the synthetic SingleUserDev lifecycle, exact marker preservation, rejected unscoped operations, wrong actor/organization, invalid references, missing guard coverage, history, and duplicate-replay checks. Console policy tests passed 32, configuration generation tests passed 34, Console static checks passed 79, and the Candidate Core 1.0.6 package build succeeded. These are local source checks, not tenant acceptance.

**Fresh read-only deployment preparation (2026-11-12):** the approved VN LMV IT DEV target and existing operator were verified from the browser and live Dataverse metadata. Candidate Core remains assembly 1.0.5.0; its package and DLL rollback artifacts and the current profile/Console snapshot are captured and hash-verified outside the repository. The local 1.0.6 package and embedded DLL match the owner-supplied hashes. The existing `os_sr_cact` Custom API already has the optional `SyntheticScopeId` Guid input and `IsolationContract` String output, so no Custom API metadata change is needed.

The live supported-message inventory requires **82 active guards**: 77 table/message guards for the nine protected tables, two global association guards, and three global read guards. None of the 1.0.6 guards is active. The 50 legacy stage-10 `ProtectCandidateCore` steps are all disabled and must remain disabled. The active protected-table message inventory has 131 stage-30 rows and no stage-20/40 rows; however, the three new synchronous global read guards have not had workload or performance acceptance, so no no-impact claim is made.

The current `os_sr_siso` value is still profileVersion 2 and remains BSO-bound. An external proposed profileVersion 3 value preserves its BSO root actor, marker, and four reference bindings, adding only the owner-bound `SingleUserDev` child. The external Console change set contains only the environment configuration, policy, and HTML; CSS, main JavaScript, and Availability are unchanged. The live Availability resource's published/current/effective hashes agree, and the proposed HTML preserves its existing Availability URL. Calendar remains disabled.

**Deployment status:** an exact external manifest and rollback are prepared, but deployment is **BLOCKED** because no exclusive package/guard/profile/WebResource change window, maker/publisher freeze, or owner `srapp` tab closure is evidenced. No tenant writes, Candidate reads/writes, role changes, Entra changes, package update, guard registration, profile update, WebResource update, or publication occurred. SingleUserDev proof and Candidate Console read-only acceptance remain **NOT RUN**. Re-read all target versions and ETags immediately before any later authorized write; stop on drift or an ambiguous result.

## Historical Candidate Core single-user functional UAT: authenticated, profile mismatch (2026-11-12; before local 1.0.7)

**Owner direction supersedes the earlier BSO-only UAT plan:** the owner-designated existing System Administrator is the one intended functional user. A separate non-admin user is not required for functional UAT; non-admin isolation testing remains a separate security test.

**Browser authentication:** same-origin `WhoAmI` returned HTTP 200 in the approved VN LMV IT DEV browser context. The read-only `VerifySyntheticIsolation` request returned HTTP 400 with `SYNTHETIC_ACTOR_REJECTED`; no v2 proof was issued. The enabled `os_sr_siso` profile remains bound to the prior BSO actor, not the current interactive user. Authentication is verified; profile alignment and synthetic proof are not.

**Existing operation paths:** the deployed Candidate Core handler has an ordinary unscoped API path for callers who are not the profile-bound actor. That path still uses the fixed Candidate action/transition contract and caller-read checks, but performs writes through the server service and does not impose the profile's exact Candidate ID, marker, or reference boundary. The synthetic path instead requires the profile actor, exact scope, and effective-privilege checks. The Console's DEV policy requires `syntheticDataOnly: true`, verifies the synthetic profile before Candidate access and before each API action, and attaches `SyntheticScopeId`. Removing that gate or omitting the scope would expose the unscoped server-write path without equivalent server-enforced synthetic record scope. Therefore no safe Console bypass or DEV configuration-only change is established. Keep the synthetic gate; do not fake proof or run lifecycle operations based on System Administrator status.

The relevant implementation is in [Candidate Core](../solutions/CandidateCore/DataversePlugin.cs), [synthetic isolation](../solutions/CandidateCore/SyntheticIsolation.cs), [Console policy](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console-policy.js), and [Console API calls](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console.js). Focused SDK regressions cover the unscoped API path and the separate strict synthetic path in [SyntheticIsolation tests](../tests/CandidateCoreSdk/SyntheticIsolation.Tests.cs).

**Runtime readback:** the live `os_sr_cact` Custom API resolves to `ApplyCandidateAction` in the sandbox assembly **1.0.5.0**. A legacy `1.0.0.0` assembly is also present, but the Custom API handler readback points to 1.0.5.0.

**Result:** Candidate Core 1.0.5.0 runtime: **VERIFIED**; browser authentication: **PASS**; synthetic profile alignment: **BLOCKED**; v2 proof: **BLOCKED (`SYNTHETIC_ACTOR_REJECTED`)**; safe ordinary Console path in the current DEV synthetic-only mode: **BLOCKED**; Candidate Management usability: **NOT VERIFIED**; Create/Call/Scheduling/History: **NOT RUN**. Candidate rows were not opened, read, or changed. No Candidate or configuration writes, package deployment, or role changes were made. The focused SDK harness passed 895 offline assertions; this is not live lifecycle acceptance.

**Calendar feasibility:** the existing `os_sr_avchk` workflow was present with Published status in read-only Power Platform CLI output, and the existing Office 365 Outlook connection was present. The reviewed flow contract uses `Find meeting times (V2)` with the TA as a required attendee and the room as an Onsite resource; its source supports the requested durations and 15-minute grid. This establishes an existing supported design path, not live provider acceptance or verified mailbox access. No TA/room provider calls were made; keep Calendar UI disabled and do not invoke the connector through an unsupported direct route.

## Historical Candidate Core BSO-only lifecycle runner (superseded 2026-11-12)

The local one-shot lifecycle harness described below was built for the superseded BSO-only plan. It remains historical evidence and is not a usable runner for the current single-user functional UAT. Do not require a separate non-admin account or use this harness to authorize an administrator; its BSO identity and v2 proof gates remain fail-closed.

**Local test-harness implementation:** the independent lifecycle authorization now requires a BSO-only identity scope, exact browser actor ID and UPN, and the exact synthetic profile scope/marker plus Position, Source, TA, and Location bindings. Before the exclusive one-shot claim, the runner verifies browser `WhoAmI`, requires the BSO role and rejects elevated role names, checks active reference readback, and validates a fresh `ScopedCandidateCoreApi` v2 proof against the authorized actor, organization, environment, marker, and references. The server issues that proof only after its effective-caller-privilege allow-list check; role labels are not treated as effective-permission evidence. The proof correlation and response are preserved in the first hash-linked claim snapshot; business correlations cannot reuse it. New authorization windows are limited to two hours. An expired, never-claimed authorization may only be retained as immutable predecessor evidence for a new authorization; it is not claimable or reused. See the [runner](../tests/playwright/candidate-lifecycle.spec.cjs), [authorization validator](../tests/playwright/independent-authorization.cjs), and [focused test instructions](../tests/README.md#independent-owner-authorized-attempt-local-support).

**Historical status only:** the prior runner report recorded no authenticated BSO context, fresh proof, or usable authorization and zero Candidate writes. Its focused offline tests were harness checks, not current owner UAT. This report is superseded by the single-user result above; the old authorization, role, and runner rules must not be used as current requirements.

## Calendar writer inventory: NO_EXISTING_LEAST_PRIVILEGE_WRITER (2026-11-11)

**Requester remains identity-gate PASS.** The previous scoped correction removed only the configured requester's direct Availability Integration role association. Genuine requester authentication and exact named effective-privilege checks confirmed Basic Calendar Create/Read/Append, no Calendar Write/AppendTo/Delete/Assign/Share, required Global TA/Location read and AppendTo, and no queried plugin-bypass or impersonation grants. The requester is not eligible as the result-writer: it must be able to create Pending requests, cannot write terminal results, and must remain distinct from the writer.

**No existing writer meets the hard constraints.** The configured result-writer is the operator authenticated as Flow owner and on both current Flow connector references; it inherits System Administrator through the shared Entra group-backed `admins` team and has plugin-bypass privileges. That team membership and the owner's administrative access were preserved. `pac connection list`, Power Platform connection inventory, Flow ownership and live connection-reference metadata were read. The `os_sr_avchk` Dataverse and Outlook connection references both resolve to the operator. A separate embedded Dataverse connection found in unrelated flows carries explicit impersonation metadata, so it is not eligible. No alternate non-impersonating Power Automate connection for an eligible identity was found.

**Existing Dataverse application identities were checked by privilege origin, not labels.** A bounded live query fetched 101 active application users (a lower bound) and returned 469 direct-role rows for only the exact Calendar request/result/reference, bypass and impersonation privileges; there were zero matching team-role privilege rows. Among the complete returned grant rows, 21 distinct application users have Calendar Write, and every one also has Calendar Create; several also have plugin bypass, impersonation or System Administrator. No user satisfied the writer requirements. The existing application identities are platform/service principals, not a supported current Flow result-action connection; none is safe to repurpose for this unrelated workload. PAC's existing service-principal listing returned no `os_sr`-specific entry.

**STOP: `NO_EXISTING_LEAST_PRIVILEGE_WRITER`.** No existing identity and supported connection can perform the exact terminal operation while remaining distinct from the requester, unable to create Pending queries, non-admin and non-bypass. There is no supported non-Entra substitution in the inspected resources. Using the requester, the administrator connection, an impersonating connection, or weakening the installed caller/initiator guard would violate the stated requirements. No identity/role/connection/Flow/guard change was made during this inventory.

**This inventory task:** **0 tenant writes.** Flow and guard bindings, all connection references, Outlook connection and Calendar UI remain unchanged/off respectively. Live guard acceptance, atomic concurrency, valid terminal result, TA/room Free/Busy and Combined 15-minute Calendar remain **NOT RUN**. No Candidate changes, Pending rows, meetings/emails, team or shared-role edits, identity creation, elevation, retries, commits or pushes. No offline suites were rerun. Detailed bounded evidence and the earlier requester handoff are retained outside Git.

## Historical checkpoint: Calendar 1.0.2 live identity gate fails (superseded 2026-11-11)

**New live evidence:** authenticated Web API `WhoAmI` confirms the approved organization and configured result-writer. Bounded direct-role and separate team-role reads resolve the earlier discrepancy: the writer has the direct BSO role **and inherits System Administrator through a team**, verified against the administrator role-template ID. Exact `RetrieveUserPrivilegeByPrivilegeName` calls, including team-derived privileges, confirm **Global** Calendar Create/Read/Write/Append/Delete/Assign/Share, both `prvBypassCustomPlugins` and `prvBypassCustomBusinessLogic`, and impersonation privilege. The writer is **not restricted**; no bypass or impersonation was used.

**Requester gate:** the configured requester is enabled and has the configured BSO role, but also has the Availability Integration role. Named effective-privilege calls confirm Basic Calendar Create/Append, **Global Calendar Read/Write**, and required Global TA/Location AppendTo. Calendar Delete/Assign/Share and the two queried bypass privileges return no effective grants. Global Calendar Write violates the [reviewed requester/writer privilege contract](../solutions/AvailabilityQuery/availability-role-delta.json); plugin rejection of a forbidden caller must not be confused with least-privilege role isolation. No genuine authenticated requester context is available, so no requester `WhoAmI` or requester operation was claimed. These observations are not a complete privilege inventory or proof of non-admin isolation.

**Registration readback:** all five steps share identical organization/requester/role/writer bindings. The four Calendar table guards and one API handler are enabled, synchronous stage 20, with no impersonating user and no filtering attributes. This verifies registration, not runtime acceptance.

**Execution boundary:** stopped before controlled records, API result writes or provider calls because live identity prerequisites fail. **Live guard acceptance, atomic concurrency, valid Custom API completion, TA Free/Busy, room Free/Busy and Combined 15-minute slots remain NOT RUN; Calendar UI stays disabled.** Required next dependencies are an authorized least-privilege identity/role correction for both configured actors and genuine distinct authentication contexts, including the non-admin requester. No role repair is authorized by this task. This request performed **0 tenant writes, Pending creates, Candidate mutations, Outlook meetings/invitations/emails, package reinstalls, publications, mutation retries, commits or pushes**. Previously passing offline suites were not repeated. Bounded live read evidence is retained outside Git; no tenant identifiers or personal data were added here.

## Calendar atomic result API installed; live identity acceptance blocked (2026-11-11)

**Minimal implementation and deployment:** Calendar-only package **1.0.2**, assembly **1.0.2.0**, replaces the existing Calendar package once; Candidate Core **1.0.5.0** is unchanged. Independent downloaded package bytes match SHA-256 `b69112adbd22f66ec80ed2c332154aa6f5b4a8466398e03d7ea0b0cccbe188a6`; DLL SHA-256 is `9c4f532706ec97243ecca372711048736cb5738451ece5ffd8fe98481e89fb10`. Exact installed 1.0.1 rollback bytes were captured before dispatch. The [result handler](../solutions/AvailabilityQuery/CompleteAvailabilityQuery.cs) and [API contract](../solutions/AvailabilityQuery/availability-result-api.contract.json) reuse the original-requester/effective-role/scope/correlation/server-clock/Pending/result-field checks. A caller-scoped SDK `UpdateRequest` with `ConcurrencyBehavior.IfRowVersionMatches` performs the write; validation reads never authorize an unconditional PATCH. Version conflicts throw a safe fault without retry or `Applied`.

**Supported API and guards:** global action `os_sr_avq_complete` has nine reviewed inputs and one `ResultCode` output. One configured synchronous PreOperation handler uses the same canonical security configuration as the **four enabled Calendar-only table guards** (Create, Update, Assign, Delete on `os_sr_avq`, stage 20, calling user). Update has no filtering attributes so unrelated-field and ownership edits cannot evade validation. There is no Candidate interception. Using a configurable additional API step, rather than a main-operation configuration store, preserves existing configuration rendering without introducing privileged reads or a new configuration architecture. A real mismatched-correlation API call returned **HTTP 400 / INVALID_REQUEST** before row access; it also exercised the handler's required synchronous transaction context. This is negative runtime evidence, not a valid-write or identity-isolation acceptance. Live registration readback passed, and a real existing-solution export/unpack contains the API, all nine parameters, output and five steps.

**Flow integration:** one authenticated Designer save replaced only `Write_terminal_result` with Dataverse `PerformUnboundAction`, invoking the installed API with the original query ID, exact ETag as `ExpectedRowVersion`, correlation and six terminal fields. Independent whole-definition comparison confirms every other action, branch, trigger, provider expression and connection reference is unchanged. The new action has retries disabled and secure inputs/outputs. Saved observation: **Flow ON, lastModified 2026-11-11T09:21:05Z**, checker **0 errors / 0 warnings**. Local [Flow source](../solutions/AvailabilityQuery/os_sr_avchk.clientdata.json) matches the saved terminal action. The prior internal/default-wildcard connector header is no longer the result-write mechanism. A valid connector-to-API-to-Dataverse write and real competing writes are still **NOT RUN**.

**Focused offline verification:** **157 SDK security assertions**, **112 affected WDL/integration tests**, **9 bounded-evaluator canaries**, **174 static checks** and **384 Flow preservation checks** pass. Tests cover exact/stale/wildcard versions, wrong correlation/requester, expiry/replay, revoked role and caller privilege rejection, disallowed fields, and two synchronized competing writes with exactly one success. The vertical slice invokes the real API handler and nested Update guard against an explicitly simulated atomic store. These are not live Dataverse concurrency, non-admin isolation, Outlook or privacy certification. Current-source integrity pins were reviewed for this API delta; historical Flow baselines and frozen release evidence were not rewritten.

**Concrete acceptance boundary:** only the operator/result-writer account is authenticated in the available contexts; no genuine non-admin requester session is established. The latest direct-role read returned only the BSO role and no team roles, not the previously observed administrator template. Its label does not prove restriction, especially after successful administrative component writes. The effective-privilege diagnostic then timed out connecting to Dataverse. No role change, least-privilege conclusion or further tenant write followed that discrepancy. Reconcile effective writer privileges and establish distinct genuine requester/writer authentication before controlled positive, negative and concurrent result tests, then the single approved live provider request. **Live isolation, TA Free/Busy, room Free/Busy and Combined Calendar remain NOT RUN; Calendar UI stays disabled.**

**Actual tenant operations:** **1 existing-package update; 1 Custom API, 9 request parameters and 1 response property created; 1 API-handler and 4 table-guard registrations; 1 Designer save; 1 rejected negative API call**. Existing security columns, configuration, mappings and provider logic were preserved. **0 Pending creates, Candidate writes, role changes, Outlook meetings/invitations/emails, UI publications, mutation retries, commits or pushes.** Earlier sections below are historical and are superseded only for package/API/handoff/registration state.

## Calendar Designer save succeeds; correlation published, exact ETag unresolved (2026-11-11)

**Draft conflict no longer reproduced:** reopening the exact existing Flow reached an authenticated classic Designer. Before any agent edit, independent management/Dataverse reads already showed a newer saved version at **2026-11-11T08:49:45Z** with workflow `componentstate=0` (Published). The two definitions differed only by the management description; this does not reconstruct the earlier unknown unpublished layer or establish who reconciled it. Current saved user actions/connections were preserved as the baseline. No draft was deleted/discarded, layer removed or Flow recreated.

**One supported Designer save:** the reviewed request projection now reads correlation and server creation/deadline; the Pending gate requires matching trigger/query/correlation, nonempty ETag and a future deadline; terminal update propagates `os_sr_avq_corr` to the originating query. Immediate pre-save definition, connection and last-modified comparison passed. Post-save readback confirms **Flow ON, contentVersion 1.0.0.0, lastModified 2026-11-11T08:53:53Z, workflow versionnumber 14190773, componentstate 0**. ContentVersion is not a unique release identifier; the timestamp and versionnumber identify this saved observation.

**Preservation/checker evidence:** whole-definition comparison found only the three reviewed handoff changes, Designer metadata normalization, and standard `@parameters('$authentication')` input bindings added by Designer to six Dataverse actions and the trigger. Action set/branch structure, Outlook inputs, Dataverse connection mappings, environment parameters, privacy and fail-closed settings are unchanged. Flow checker shows **Errors (0), Warnings (0)** after save. Original authenticated requester/role/scope enforcement remains the installed guard's configuration responsibility; those configurations and steps are not installed, so identity isolation is not live accepted.

**Exact remaining blocker:** the current `UpdateOnlyRecord` Designer action exposes no editable exact-version header. The captured actual connector contract declares `If-Match` required but **internal**, default `*`; the saved terminal action has no explicit `If-Match`. Reading/requiring an ETag is not transporting it to Dataverse. No unsupported code injection, request interception, alternate connector, package change or optimistic-concurrency weakening was used. Exact connector-to-guard transport and any bounded supported alternative remain unverified/unimplemented. Do not register dependent guards or submit Pending requests until this is resolved.

**Actual operations this request:** **1 acknowledged Designer save; 0 API mutation retries, guard registrations, Pending creates, role changes, Candidate writes, Outlook meetings/invitations/emails or UI publications**. Guard steps remain **0**; live security/provider acceptance **NOT RUN**; Calendar UI **disabled**. Package 1.0.1 and the previously installed security columns were not reinstalled. This supersedes the earlier unavailable-Designer and reproducible save-conflict findings, not the concurrency or authenticated-identity acceptance gates.

## Calendar security schema installed; Flow save stopped on unpublished-layer conflict (2026-11-11)

**Activation continuation, not a rebuild:** fresh target/solution/assembly checks confirmed the approved environment, existing solution and Calendar assembly **1.0.1.0**. Candidate Core remains **1.0.5.0**. Three exact security columns were created once: `os_sr_avq_corr` (String, maximum 36), `os_sr_avq_cat` and `os_sr_avq_dead` (DateTime, UserLocal/API UTC). All are ApplicationRequired. Derived live metadata readback passed. The existing solution was exported/unpacked outside Git, and `Assert-BsoRsSubcomponentMembership` passed for each column using include-subcomponents root membership, exact metadata and actual export proof. An immediate SDK metadata-cache read initially lagged; acknowledged creates were reconciled rather than retried.

**Concrete Flow integration failure:** a narrow update was prepared from the freshly saved live definition, changing only the request projection, Pending correlation/deadline gate and terminal correlation/exact `If-Match` handoff. The current empty-string correction, other actions, settings, provider policy and connections were preserved. Immediate pre-dispatch definition/last-modified/connection comparison passed; no exclusive publication control was claimed. One supported Power Automate management PATCH was rejected **HTTP 500 / `XrmApiServerError`**: a published update is not allowed because the same workflow already has an **`ActiveUnpublished`** row. No retry, unpublished-layer overwrite, forced publication, alternate write API or guard registration followed. Independent management readback confirms the saved Flow definition and connections remain unchanged and **Flow ON**.

**Remaining prerequisite:** reconcile the existing unpublished Flow layer through the supported authenticated Designer, preserve its edits and save the reviewed handoff there. The previously shared Designer page is no longer available to this session. Exact connector-to-plugin `IfRowVersionMatches`/`Target.RowVersion` transport remains unverified. Live security additionally requires a genuine authenticated non-admin authorized requester and restricted result-writer; the available operator/writer is elevated, so it cannot prove the requested non-admin isolation. No roles were changed or identities substituted.

**Actual operations this continuation:** **3 successful column creates, 1 rejected Flow save attempt, 0 mutation retries**. Read-only metadata/Flow reconciliation and a real solution export/unpack completed. Installed package was not rebuilt or replaced. Guard steps **0**, security configurations not installed, Pending requests **0**, Candidate writes **0**, Outlook meetings/invitations/emails **0**, UI **disabled**. Flow handoff **FAIL (save conflict)**; schema **PASS**; live security/provider/combined-slot/terminal-result acceptance **NOT RUN**. Earlier sections describe prior requests and are superseded here only for the schema installation and newly observed Flow conflict.

## Calendar security-v2 repaired; binary installed, guarded runtime blocked (2026-11-11)

**Implementation:** the owner-authorized repair now binds the exact organization, original authenticated requester, effective role and approved reference scope. Caller-supplied ownership/clock fields are rejected; the Create guard stamps immutable server-UTC creation/deadline fields. Caller correlation must equal the caller-selected primary request GUID. Terminal updates require the original owner/creator, matching correlation, an unexpired server deadline, Pending state and exact optimistic concurrency. Deadline equality, stale NoSlots, terminal overwrite and version mismatch fail closed. Assign/Delete guards are proposed only for Availability Query; deleting consumed correlations would otherwise permit replay. This intentionally blocks ordinary retention deletion; a controlled retention procedure remains required before that registration is operationally accepted. No Candidate guard or availability algorithm was changed.

**Focused verification:** the repaired SDK security/bridge selector passes **115 assertions**, including the exact stale writer-owned/writer-created NoSlots counterexample (**REJECTED**), invalid requester/role/scope, impersonation, missing/mismatched correlation, clock boundaries, changed ownership, duplicate terminal result, missing/malformed result and expected-version mismatch. Static contracts pass **170 checks**. UI/Flow integrity passes **34 tests**, two targeted actual-WDL security tests pass, and the changed Console-to-real-guard-to-WDL-to-real-guard synthetic integration passes **13 tests**. The integration explicitly simulates isolation, effective role and connector concurrency transport; it is not live Dataverse security, a concurrent Dataverse race or Outlook acceptance.

**Actual deployment:** one supported `pac plugin push` updated only the existing Calendar package. The versioned artifact is `os_sr_avqg_pkg.1.0.1.nupkg`; live assembly readback is **1.0.1.0**, while the existing package row's `version` metadata remains **1.0.0**. Independent download matches the new artifact SHA-256 `879ff1233cf2b9a8e1ad4ce767a399836dbb8b4c7f7ad48a80ec9a5706f036a5`. The exact prior package was downloaded before replacement and retained outside Git with SHA-256 `ec596db5b07197f6dc4bf84e135ad6c05daccbed3412635c17057327892fa719`. The accepted Candidate Core assembly remains **1.0.5.0**. No whole-solution import or Candidate Core reinstall occurred.

**Not installed:** the three security columns (`os_sr_avq_corr`, `os_sr_avq_cat`, `os_sr_avq_dead`), generated security-v2 step configurations, four exact-table guard registrations, Console correlation/cache changes and Flow correlation/ETag handoff remain source-only. Live readback confirms optimistic concurrency enabled and **0 guard steps**. The binary alone does not enforce this security contract.

**Exact deployment/acceptance gate:** the saved ON Flow is unchanged and still submits only the original six result fields, without correlation or an exact `If-Match`. Connector metadata advertises `If-Match` with default `*`; that does not prove the revised adapter delivers `IfRowVersionMatches` and `Target.RowVersion` to the guard. The registration contract requires this transport verification first. No genuine non-writer requester session is available: the previously used browser page is now absent, and the existing scoped Console proof still excludes Calendar. Do not impersonate that requester, reuse consumed authorization, weaken the guard or inject Pending rows to bridge these gaps. The operator/result-writer retains inherited System Administrator; this is not least-privilege or administrator-tamper isolation.

**Current outcome:** Flow ON, definition/connections independently unchanged, Calendar UI disabled, guard runtime/live requester isolation **NOT RUN**, TA/room Free/Busy **NOT RUN**, combined slots/terminal result **NOT RUN**. Actual tenant operations this repair: **one Calendar package update; zero schema/step/role/Flow/Console writes; zero request creates, Candidate writes, Outlook meetings or emails**. No commit/push. See [the exact changed-source inventory and security contract](../solutions/AvailabilityQuery/README.md#security-v2-repair-and-partial-deployment-2026-11-11). Earlier findings below are historical and are superseded only for source implementation and installed binary, not live security acceptance.

## Calendar security gate failed before registration or live UAT (2026-11-11)

**Bounded execution stopped on concrete security failures, not an Outlook authentication failure.** The current owner request requires approved-requester enforcement, original ownership/correlation validation and stale-request rejection before one live provider request. Inspection of the existing reviewed schema and guard found that simply registering its proposed Create/Update steps cannot establish these requirements:

- `AvailabilityMutationPolicy.IsCreateCaller` requires only a nonempty caller equal to the initiating user and different from the configured writer. It does not bind the intended requester; Dataverse table privileges are a separate necessary control, not proof of the requested identity isolation.
- The terminal guard retrieves state and six business-input columns but not original `ownerid`, `createdby` or `createdon`. Rejecting an ownership field in an Update payload does not validate the originating request's ownership.
- Queried-at/expiry checks bound the interval between submitted timestamps, not freshness against server time or request creation. A stale Pending row can therefore pass the existing terminal guard.
- The current supported Console create contract admits exactly TA, optional Location, mode, UTC window start/end and duration. Its server-assigned query ID correlates the subsequent Flow reads/writes, but the create contract does not accept a caller correlation/request identity. No new correlation field or alternate operation was invented or provisioned.

**Focused offline evidence:** only the existing compiled harness's mutation-policy and SDK-guard methods ran, passing **76 existing assertions**. A separate synthetic counterexample then exercised that harness: a January result timestamp and a writer-owned/writer-created Pending row were accepted as NoSlots; the retrieved column set omitted ownership/creation metadata. A distinct non-writer GUID also passed the identity predicate. These observations identify missing guarantees in the current guard; they are not passing security acceptance, current-source build provenance, deployed-code execution, successful Dataverse writes or provider results. No availability algorithm rebuild or broad test suite ran.

**Fresh live metadata/identity evidence:** the expected guard type exists, with **0 registered steps**. The authenticated operator is the existing approved result-writer and inherits System Administrator through team membership. Its BSO role name does not establish least privilege or an independent requester; an administrator can also alter registration/security, so the existing elevated DEV identity is not an administrative-tamper boundary. No roles were changed. The separately opened browser Dataverse WhoAmI returned **HTTP 401**, not a verified requester identity. The authenticated Power Automate Designer is not proof of an authenticated Dataverse requester session.

The application Flow remains **ON**, its failure-reason expression remains `@''`, and the recent run list is empty. The live table schema was described without reading Candidate records. **Actual tenant writes: 0; guard registrations: 0; Availability Query creates: 0; Candidate writes: 0; Outlook meetings/emails: 0.** No source guard change, deployment, Flow overwrite, security bypass, publication, role grant or Calendar UI enablement was performed. Calendar UI remains disabled.

**Exact remaining blockers:** the existing reviewed guard/request contract does not implement the requested original-owner, freshness and caller-correlation guarantees; registering it unchanged would be incomplete. A complete bounded guard/request-contract correction and verification must precede registration. A genuine authenticated authorized non-writer requester path is also absent; the existing Console scoped proof still excludes Calendar. Under the owner's instruction to stop on concrete security failures, no Pending request or provider execution was attempted. TA/room Free/Busy, combined slots and terminal Dataverse result remain **NOT RUN**.

## Empty-string Flow expression and Designer checker verified (2026-11-11)

**`Clear_failure_reason`: PASS.** Fresh persisted published Flow readback contains `{"name":"v_reason","value":"@''"}`: the expression evaluates to an empty string, not two apostrophe characters. The saved fix was already present, last modified `2026-11-11T07:10:12Z`, before this correction request. Compared with the preceding failed acceptance snapshot, the sole definition change is `Clear_failure_reason.inputs.value`; every other action, trigger and expression, and both connection references, are unchanged.

The shared authenticated Power Automate Designer was inspected through its supported UI. The expression was entered through the expression editor, but no redundant save/publication was performed after independent persisted readback established the fix already existed. That redundant local edit was discarded through the leave-page confirmation. The Designer was then freshly reopened from the saved Flow: **Flow checker Errors (0), Warnings (0), "No errors found."** Final independent management readback confirms the same expression, unchanged definition/connections and **Flow ON (`Started`)**.

**Actual tenant writes this request: 0.** No Pending Availability Query, Outlook invocation, email, meeting, Candidate mutation, deployment, role change, guard installation or Calendar UI enablement occurred. No blocker remains for this exact expression/checker verification; the separate live Calendar requester/guard acceptance prerequisites below remain unresolved. Sanitized snapshots and the verification result are retained outside Git.

## First live Calendar acceptance stopped before request creation (2026-11-11)

**Historical inspection:** the failure-reason and inaccessible-Designer findings in this section are superseded by the verified correction above; live requester prerequisites remain separate.

**Fresh supported management read: application Flow ON (`Started`), published, last modified `2026-11-11T06:48:36Z`.** This supersedes the earlier OFF-state observations below. The enabled state was observed, not changed by this acceptance attempt. No saved Designer definition was overwritten.

**Failure-reason fix is not correctly represented in the saved definition.** `Clear_failure_reason.inputs` is `{"name":"v_reason","value":"''"}`: a two-apostrophe literal, not a zero-length string. The required correction is confined to that action's value (empty string, or a supported expression evaluating to it); this read-only attempt did not save or replace the Flow. Whether a newer correction remains unsaved in another Designer session cannot be established. The previously shared browser page was unavailable, and opening the supported Flow details page redirected to Microsoft sign-in and aborted. Consequently **Flow checker: NOT VERIFIED**, not zero errors inferred from activation.

**Provider inputs inspected, not executed.** Required attendees resolve dynamically from normalized TA reference email; Onsite resource attendees resolve dynamically from normalized Location room email. Fresh active-reference reads match the exact owner-approved TA and latest room mappings. Organizer optional is `true`; minimum attendee percentage is `"100"`; duration comes from the query; maximum candidates comes from configuration (saved approved value `25`). No production expression was changed to hardcode mailboxes. The definition retains `SE Asia Standard Time` policy; the Outlook action itself takes UTC Start/End and has no timezone input. A live duration, attendee resolution, provider response and slot result cannot be claimed without a request/run.

**Stopped at the explicit requester prerequisite, before any Pending-row create.** The available authenticated operator is the configured result-writer, not a substitute for the supported requester. No authenticated requester browser context is accessible here. The existing Console path requires Calendar-enabled scoped proof; Candidate Core 1.0.5 source still issues `calendarEnabled:false`. The server profile is Enabled, but that does not authorize Calendar requests. Fresh availability guard-step count remains **0**; no guard or privacy gate was waived. An authenticated authorized non-result-writer requester path with valid Calendar authorization and the required guard/privacy acceptance is needed before the single controlled request can be submitted. No one-use authorization was replayed and no direct Pending-row injection was attempted.

**Observed run list: empty.** Therefore trigger/read/configuration/provider/parsing/intersection/terminal-write runtime checks are **NOT RUN**, not provider failures. This attempt made **0 tenant writes, 0 Availability Query creates, 0 Candidate writes, 0 bookings and 0 emails**. Calendar UI was not enabled, Flow was not toggled, and Candidate Core, roles and connections were unchanged. Sanitized exact saved-definition and readback evidence is retained outside Git.

## Supported Outlook execution attempted; validation Flow removed (2026-11-11)

**Current request result: provider acceptance remains BLOCKED before Outlook execution.** Inspection of the earlier probe confirmed that an ordinary Power Platform Bearer token was sent directly to the connector's internal runtime route. The advertised swagger route did not make that invocation supported; its HTTP 400 token-exchange error is not evidence that the authorized Outlook connection or either approved mailbox lacks Free/Busy access. No further direct connector probe was performed.

The existing active Outlook connection reference retained its exact approved binding. Supported Power Automate management reads succeeded with existing authentication. The application Flow remained Stopped. An isolated read-only validation Flow was created using the existing Outlook connection and current WDL, with Dataverse operations replaced by protected fixed snapshots and an in-memory result. Only the exact approved TA and room were admitted; BSO remained outside the mandatory intersection. Normalized definition readback preserved the protected inputs/outputs before attempted activation.

**The supported activation returned HTTP 409 `CannotStartUnpublishedSolutionFlow`: "An unpublished solution flow cannot be activated. Please authenticate the flow connections and save the flow to enable activation."** A supported management save acknowledged the draft but did not satisfy runtime publication/connection authentication; activation remained rejected with the same explicit error. This was not an ambiguous-write retry or an Outlook permission response. Published/draft readback differences were reconciled against the exact created and saved snapshots, not treated as exclusive publication control.

The temporary Flow was verified Stopped with **zero runs**, then deleted once after exact definition/binding checks; independent GET confirmed HTTP 404. The original application Flow's definition, connection references and Stopped state matched baseline; availability guard steps remained **0**. This request made **3 acknowledged temporary-Flow writes: create, save, delete**. Rejected activation/stop requests did not establish execution. There were **0 provider executions, Candidate/business-record writes, role/profile/package/WebResource changes, Outlook events or emails**. No availability algorithm was changed or rebuilt.

**Exact remaining dependency:** Power Automate's supported designer must authenticate the existing connection binding and save/publish a reviewed read-only validation Flow before its Outlook action can execute. No missing/replacement connection, absent mailbox or missing Exchange permission has been proven. The bound owner is the existing authorized operator; account identifiers and sanitized HTTP evidence are retained outside Git. TA Free/Busy, room Free/Busy and combined 15-minute live acceptance have **not run**. Keep the application Flow OFF and Calendar UI disabled; application guard registration and functional/privacy runtime acceptance remain separate mandatory gates.

## Calendar participant policy and two mailbox mappings applied (2026-11-11)

**Historical mapping result:** the unsupported connector-probe blocker below is now diagnosed, and the supported-runtime attempt and current dependency are recorded above.

**Latest owner requirement:** BSO is optional for Calendar; TA and Onsite meeting room are mandatory for the full interview duration on 15-minute boundaries. This does not change application identity, security-role assignments, Candidate Core or the synthetic-profile actor. See the [approved participant decision](PRODUCT_DECISIONS.md#combined-calendar-participants-approved-2026-11-11).

**Actual tenant writes: two acknowledged mailbox-only conditional reference updates.** Fresh identity and exact existing reference reads confirmed the approved active TA still had the non-routable synthetic mailbox and the approved active Location had no room mailbox. Exact latest-mailbox searches found no conflicting existing mappings. With fresh exact ETags, the existing TA mailbox field was patched to the owner's approved TA endpoint and the existing Location room-mailbox field to the **latest** approved room endpoint (superseding the earlier room target). Both active mappings were independently read back. No ID or mailbox was invented; reference names, states and all other fields were unchanged. Environment-specific endpoints, IDs, before/after versions and dispatch evidence remain outside Git.

**Identity/privilege separation verified, without role writes.** The owner-designated BSO business identity and TA business identity resolve to existing enabled Dataverse users. The BSO has inherited System Administrator through existing team membership; no grant was added or removed. The TA has no observed System Administrator role in the inspected direct/team associations; its pre-existing maker/reference/integration/application roles were not changed or relabeled as new grants. BSO versus TA is a business-participant designation, not a reason to provision a new interactive role. Direct-role readbacks, installed Candidate Core 1.0.5 metadata and the exact enabled synthetic-profile value/version remained unchanged after the patches. The profile-bound synthetic actor remains distinct from the newly designated business BSO; no acceptance or impersonation is inferred from that designation.

**Participant policy PASS in source and the actual existing OFF Flow definition.** Fresh Flow readback confirms `FindMeetingTimes_V2`, `IsOrganizerOptional = true`, normalized TA-only `RequiredAttendees`, Onsite room-only `ResourceAttendees` and the requested meeting-duration expression. The BSO mailbox is not in either mandatory input. No Flow redeployment is necessary merely to implement these participant flags. The [actual-WDL regression](../tests/AvailabilityFlowLogic.test.cjs) now tests all six recognized optional-BSO/organizer availability states against free/free, busy/free and free/busy TA/room states: BSO cannot veto a free required pair or override a busy required resource. Seven selected tests PASS, also covering all 36 required-state pairs, full 15/30/45/60-minute duration on quarter-hour starts and rejection of stitched/disconnected/nonaligned suggestions. These are offline tests, not live calendar acceptance.

**Live provider acceptance BLOCKED at connector invocation, not proven mailbox access failure.** The existing bound Outlook and Dataverse connections still report Connected under the retained authorized owner. The existing Outlook connector's fresh advertised swagger supplied its exact `FindMeetingTimes_V2` POST operation and environment-specific runtime route. A bounded read-only probe used only the two approved mailboxes, organizer optional, duration 60 minutes and one future weekday 09:00-17:00 local window. It received **HTTP 400**; one additional explicitly read-only diagnostic reproduced the rejection and captured the sanitized message **`Error from token exchange: Bad authorization header scheme`**. There was no ambiguous tenant-write retry, new token flow, consent change, connection replacement, booking or email. Ordinary operator OAuth authentication did not supply the connection-runtime exchange scheme; no unsupported token scheme was fabricated. No successful Exchange response was obtained, so TA access, room access, mailbox existence/Exchange active state and live combined slots remain unverified.

The remaining execution dependency is a supported invocation context for the existing authorized Outlook connection, followed by bounded provider/Flow privacy acceptance. Running the guarded application path as the designated business BSO also cannot silently merge requester and result-writer: that existing owner remains the configured Dataverse result-writer and the guard rejects writer-created queries. Preserve this boundary and the unchanged synthetic actor; no permission broadening or admin impersonation is a remedy.

**Final state:** TA mapping PASS; latest room mapping PASS; Flow OFF; existing availability guard steps **0**; Calendar UI remains disabled; TA/room/live combined acceptance **NOT RUN to completion**. This request performed **2 reference writes, 0 role/profile/package/Flow/WebResource writes, 0 Candidate writes, 0 Outlook events and 0 emails**. The previously installed seven settings were not recreated or changed. No package rebuild, publication, commit or push occurred.

## Seven Calendar DEV values installed; approved mailbox mappings unresolved (2026-11-11)

**Historical installation result; the two reference-mapping blockers below are superseded by the latest conditional updates above.**

**Configuration: 7/7 installed and effective-value verified.** The owner's latest execution directive authorizes precise component drift checks and conditional writes where supported in place of the earlier blanket configuration-window prerequisite. That earlier stop is superseded for these seven values; no exclusive publication/change control is claimed. The exact existing target/organization/operator and definition IDs were verified. All definitions were active with absent defaults and zero value records. Before each single create, the operator/organization, exact definition including opaque ETag, and current value cardinality were checked against the fresh baseline. No existing value was overwritten, no definition was recreated, and no unrelated variable was touched.

Exactly **seven acknowledged environment-variable-value CREATEs** completed, one per approved definition. Ordinary SDK POST creation does not assert definition-wide absence atomically; no such guarantee is claimed. Execution used one HTTP attempt per SDK request, durable pre-dispatch claims, unchanged-definition postchecks and independent single-value readback, stopping on conflicting/ambiguous results. No conditional update was necessary because every value was absent. All seven final Dataverse `RetrieveEnvironmentVariableValue` responses matched the approved source strings. The installed readbacks passed the existing canonical renderer/parser without a rebuild and reproduced guard SHA-256 `03d948df1c13703c138361cfc63a006423fa7bb4c8a9111176db25122737a0d6`.

The approved settings are weekday 09:00-17:00 business-hours JSON, durations `30,45,60`, minimum lead `0` minutes, horizon `7` days, expiry `10` minutes, the retained approved DEV mailbox domain, and maximum candidates `25`. The fixed `SE Asia Standard Time` and 15-minute grid are unchanged. Actual environment-specific payloads, created row IDs, ETags, readbacks and the execution ledger are retained outside Git.

**Reference investigation localized the actual blocker.** The existing approved synthetic TA reference is Active but maps to a non-routable `example.invalid` address. The existing approved synthetic Location is Active but its room-mailbox field is null. Independent exact-ID and exact-approved-mailbox reads confirm these are existing records with unsuitable/missing provider mappings, not inactive Dataverse records. No additional visible TA/Location matches the separately approved real mailbox addresses. This does not establish whether those Exchange mailboxes exist or are inactive, nor whether the connector lacks permission. Existing active Outlook/Dataverse connection references retain their bindings and both bound connections report Connected; Free/Busy permission remains **NOT RUN**, not a demonstrated credential failure.

**Flow OFF; guard steps verified count 0; live TA/room/combined acceptance NOT RUN.** Task C explicitly follows valid references and permissions; those prerequisites are not established. No reference was repurposed, no unapproved resource was substituted, no guard step was registered and no Flow update/activation or provider call was dispatched. The exact next external dependency is an accessible approved TA reference with its authorized routable calendar mailbox and an accessible approved room reference with its authorized resource mailbox, plus confirmation that they are suitable for the controlled synthetic smoke. Effective Free/Busy access must then be verified through the existing authorized connection before proceeding with the reviewed Flow/guard changes and live acceptance. Calendar UI remains disabled.

**Actual tenant writes: 7 configuration creates; Candidate writes: 0; provider calls: 0.** Candidate Core 1.0.5, profile, Candidate data, roles, organization settings and Console resources were not modified. No package rebuild, publication, lifecycle action, commit or push occurred.

## Combined Calendar configuration and connectivity check (2026-11-11)

**Historical earlier check, superseded for configuration by the completed installation above.**

**Live provider acceptance remains BLOCKED; Flow OFF and Calendar UI disabled.** This continuation did not revisit Candidate Core or browser authentication, rebuild availability algorithms, or perform tenant writes.

The exact seven owner-approved DEV values were recovered from the retained approved rendering, not reconstructed from test fixtures. The subsequent create-only authorization remains valid in scope; the historical rendering's earlier missing-write-authorization label is superseded, not a new approval request. Reusing the existing compiled renderer/parser reproduced the approved guard SHA-256 `03d948df1c13703c138361cfc63a006423fa7bb4c8a9111176db25122737a0d6`. Both existing step contracts therefore have one deterministic configuration source. All seven current Flow environment-parameter bindings match the recovered settings and have no fallback defaults. Environment-specific values and identities remain outside Git.

| Definition | Purpose/source | Fresh live state |
|---|---|---|
| `os_sr_avq_bhrs` | Approved DEV local weekday business-hours JSON | Active String definition; no default/current value |
| `os_sr_avq_durs` | Approved DEV meeting durations, distinct from the fixed 15-minute start grid | Active String definition; no default/current value |
| `os_sr_avq_lead` | Approved DEV minimum lead minutes | Active Number definition; no default/current value |
| `os_sr_avq_hzn` | Approved DEV horizon days | Active Number definition; no default/current value |
| `os_sr_avq_exp` | Approved DEV result-expiry minutes | Active Number definition; no default/current value |
| `os_sr_avq_dom` | Explicitly approved DEV exact mailbox domain, not inferred from the operator account | Active String definition; no default/current value |
| `os_sr_avq_maxc` | Approved DEV provider suggestion limit | Active Number definition; no default/current value |

These are non-secret application settings. Outlook authentication/consent is a separate connection dependency; mailbox targets are separate TA/Location reference fields. Fresh explicit-target reads confirm the existing active `os_sr_avchk_outlook_cr` and `os_sr_avchk_dataverse_cr` references retain their existing bindings. PAC connection inventory reports both bound connections **Connected**, so this check does **not** establish a missing password or require another sign-in. Connected status does not demonstrate effective access to the intended calendars.

Fresh exact approved-mailbox queries, without active-state or display-name restrictions, returned **zero visible TA matches and zero visible Location matches**. Consequently neither approved existing reference ID can be bound to an Onsite request. This is not a tenant-wide absence claim and does not authorize creating/repurposing reference records, substituting synthetic `.invalid` mailboxes, or probing other calendars. IT/environment administration must identify accessible approved reference records for the exact authorized TA mailbox and room mailbox, confirm active state and synthetic suitability, and verify the existing Outlook connection's Free/Busy access to both resources.

The existing Flow remains Draft/OFF with the previously observed modification time; the existing availability guard type still has **zero processing steps**. The seven creates remain blocked by `EXCLUSIVE_CHANGE_WINDOW_OR_PROVEN_ATOMIC_CREATE_MISSING`: a local process lock, record-specific ETag or absence read does not enforce definition-wide exclusion against other writers. The [existing runtime handoff](P0_SLICE_2A_BUSINESS_RUNTIME_CRITICAL_PATH.md#minimum-deployment-and-restoration-sequence) still requires the enforced configuration window, identical guard configuration/two-step registration, complete supported OFF Flow functional/privacy update, exact reference assurance and controlled provider smoke/restoration. No update, activation or UI enablement was attempted.

**Focused validation performed:** existing compiled approved-value rendering and all seven Flow bindings PASS; `SE Asia Standard Time` is UTC+07 in winter/summer and has no DST; eight selected [actual-WDL tests](../tests/AvailabilityFlowLogic.test.cjs) PASS for exact provider inputs, unsupported-timezone rejection, sanitized 401/403/404/429/500 and timeout handling without retries. The previously passing combined free/free, entire-duration, quarter-hour and no-stitching algorithm tests were not rebuilt or rerun. No missing non-secret application-source wiring was found. **Live TA Free/Busy: NOT RUN; live room Free/Busy: NOT RUN; live combined slots: NOT RUN. Tenant writes: 0; provider calls: 0; Candidate writes: 0.**

## Candidate Core / Combined Calendar continuation (2026-11-11)

**No deployment or tenant write in this continuation.** Candidate Core remains the installed 1.0.5; its persistent profile is not modified. The shared interactive browser is accessible but is at Microsoft account selection, not an authenticated Dataverse page (confirmed again at **02:14 UTC**). No browser WhoAmI, verifier or Candidate read/write was sent from that sign-in origin. Administrative PAC identity is used only for explicitly targeted configuration reads, never as BSO acceptance. **BSO acceptance remains blocked by `BSO_AUTHENTICATION_REQUIRED`**; no previous ADMIN acceptance attempt is repeated.

**Lifecycle preparation: PARTIAL; live dispatch blocked.** Inspection found two runner incompatibilities with the existing scoped verifier: its API interceptor treated a read-only proof request as an unarmed business operation, and its response waiter accepted the next response from the shared API URL, including proof refreshes. The [runner](../tests/playwright/candidate-lifecycle.spec.cjs) now permits only the classifier's exact correlated read-only verifier without consuming a business arm; the [response matcher](../tests/playwright/request-classification.cjs) requires the intended business action and exact correlation already reserved in the journal. Sequence, expiry, full payload, one-use claim and pre-dispatch durable evidence are unchanged. Tests reject verifier responses, other actions/correlations, missing reservations and malformed transports. The [four-operation acceptance recipe](../tests/README.md#current-controlled-lifecycle-preparation-2026-11-11) preserves original scope/marker/references, status/count assertions and reload persistence.

The inspected existing independent lifecycle authorizations expired on 2026-11-09 and bind the historical elevated identity; one already has an attempt claim. None is usable as current non-admin BSO permission, including an unclaimed but expired file. The historical runner also requires privileged Receipt reads and is **not a ready non-admin BSO runner**; do not grant BSO Receipt Read or silently change its identity/authorization contract. No authorization, marker, business correlation, claim or journal was created/reset/extended. Original journal and both inspected authorization hashes remain identical. A valid BSO-bound one-use authorization and compatible non-admin readback path remain required before any live lifecycle.

**Combined Calendar: existing runtime source verified offline; live integration BLOCKED.** The current Online path is TA-only; Onsite already requests TA plus room in one Outlook `Find meeting times (V2)` call and requires both free for each exact-duration suggestion. No missing alternative Calendar A/B backend was found or invented. Added [actual-WDL regressions](../tests/AvailabilityFlowLogic.test.cjs) and [SDK adapter regressions](../tests/AvailabilityQuerySdk/OutlookProviderTests.cs) cover all 36 known TA/room state pairs, 15/30/45/60-minute meeting durations on 15-minute starts, rejection of nonaligned/shorter suggestions, and refusal to combine free resources from different intervals or stitch shorter intervals. Existing NoSlots/Failed/privacy/UI paths remain intact. This is bounded provider-suggestion filtering, not exhaustive calendar enumeration or booking.

Fresh target-specific PAC FetchXML reads independently confirm **seven active Calendar definitions with no defaults, zero current values, existing Flow Draft/OFF, existing guard type and zero steps for that type**. No values were created and no Flow/step/UI was enabled. Existing authorized configuration atomic-create/coordination gates, guard registration, connector identity/permissions/privacy, exact synthetic TA/room mailbox assurance and bounded provider smoke remain unresolved; approved values alone do not satisfy those write/runtime gates. Keep Calendar disabled. No Outlook access or provider call was made.

**Separate BSO administrator design: DONE (design only).** The [identity/privilege matrix](SECURITY_MODEL.md#separate-operational-and-administrative-identities-design-2026-11-11) preserves the non-admin test identity, defines a separate reference-administration identity using exactly the existing 20 Global reference privileges, and distinguishes environment-scoped technical System Administrator duties from routine reference administration and tenant-wide governance. No account/role/team/environment grant or connector identity change occurred; provisioning requires a specifically authorized identity/assignment, not an implicit grant from this design.

**Validation:** 179 Candidate Core SDK assertions and 828 Availability SDK assertions passed; 171 focused Node tests passed across request classification/one-use authorization, actual WDL, Availability UI and connected Console/guard/Flow fixtures. The eight classifier/matcher tests were rerun after final correlation matching. Lifecycle spec syntax and `git diff --check` passed. All SDK business operations and provider responses in these tests are in-memory synthetic fixtures. **Candidate business writes: zero; tenant writes: zero; provider calls: zero; release rebuild/publication: zero; commit/push: zero.** These results do not complete BSO browser acceptance, live lifecycle or live Calendar integration.

## Revocable persistent DEV profile deployed in Candidate Core 1.0.5; BSO acceptance blocked (2026-11-11)

The owner explicitly authorized this incremental implementation/deployment and reversible revocation test on the existing approved environment. At **01:19-01:20 UTC**, the existing package was updated once to assembly **1.0.5.0**, then the existing `os_sr_siso` value was conditionally updated to the [versioned persistent DEV contract](../solutions/CandidateCore/README.md#revocable-persistent-dev-profile-105). All eight original organization/environment/actor/scope/reference bindings and the derived Candidate marker remain unchanged. The profile now has `profileVersion="2" lifetime="PersistentDev" enabled="true"` and **no expiry attribute or artificial far-future date**. Missing/disabled/corrupted configuration fails closed; existing actor, reference, effective privilege, readback and mutation checks remain in force. Browser proofs still expire within two minutes.

Installed package readback matches SHA-256 **`6466a24cd032165aff11b78846619e0a49f26268c554ef655fc233ca2e87c53f`**; DLL SHA-256 **`278270a9388317cf63d1c8017fb7ce71575cedcdf1a459ccf0e91babad497833`**. The protected immutable deployment manifest records exact source/package/profile hashes and existing component versions. Fresh installed 1.0.4 rollback bytes and its exact legacy profile are preserved together; that legacy profile is expired and rollback would not imply usable proof or permission to extend it.

**Actual acknowledged writes: four**: one existing package update, one existing profile value update, one conditional `enabled=false` test and one conditional `enabled=true` restoration. Each profile write used a fresh exact ETag; readback confirmed both disabled and restored values. Final profile is **enabled**. No API/profile metadata recreation, new processing steps, role/organization setting changes, WebResource updates/publication, Outlook/email, Candidate lifecycle, journal reset, commit or push occurred. No ambiguous write was retried. Two initial read-only preflight attempts stopped on an incorrect presumed profile-value privilege name/model; actual table metadata declares no independent privileges. The corrected preflight verified existing package deployment privileges and exact target/operator/component baselines before any write.

**Focused local verification: PASS**: 179 SDK assertions, 59 Console/request-classification tests, package build with zero warnings/errors, exact embedded DLL and no sandbox `System.Memory` reference. Local tests prove enabled/no-expiry behavior, wrong actor/organization/scope rejection, missing/corrupt configuration, reference/privilege checks, protection of out-of-scope records, disabled rejection of new proofs and all protected mutations before storage, restored proof, and unchanged two-minute v2 proof/Create/Calendar contract. These modeled operations are in-memory only.

Final reconciliation confirms installed bytes, enabled profile, unchanged current/published Console hashes and resource versions, unchanged package step topology and original lifecycle journal. A real unmanaged export/unpack independently confirms the deployed package/profile and unchanged resources. Authenticated browser delivery also matches all six existing Console resource hashes. **Candidate business writes: zero.**

**Live BSO verifier/Create/revocation acceptance: NOT RUN, not PASS.** The previous shared BSO page is unavailable; the available authenticated app-list browser reports the administrative deployment operator's Dataverse ID, not the original profile-bound BSO (a BSO role name does not override this mismatch). No verifier or Candidate Management was opened under that substitute identity. The owner was unavailable to establish the required BSO session. Calendar configuration remains disabled and unchanged, but post-patch BSO UI acceptance is not claimed. Remaining action: authenticate the original non-elevated BSO, confirm effective privilege isolation, run enabled/disabled/restored read-only verifier and refreshed Create-gate checks, and leave the approved profile enabled. The successful configuration flip/readback and offline rejection tests are **not** represented as a live BSO denial/proof test. No real-data or Production authorization is implied.

## Candidate Core 1.0.4 authenticated non-admin BSO read-only acceptance PASS (2026-11-10)

At **08:44-08:45 UTC**, the existing shared VS Code browser successfully authenticated as the exact original profile-bound BSO. Fresh `WhoAmI` and Xrm caller IDs agree on the approved organization/actor; only the **BSO-RS Support - BSO** role is present. Effective privilege information reports 65 grants, with Basic protected-business Read and no observed administrator/control or protected native mutation grants. The genuine verifier also passes its server-side direct/team-effective privilege eligibility checks. No administrator impersonation or role change was used.

The original active profile was read before verification: unchanged value hash/ETag, **VALID until 2026-11-10 09:00 UTC**. The authenticated Console policy sent `VerifySyntheticIsolation` with a fresh non-empty GUID and omitted `SyntheticScopeId`. Actual response: **HTTP 200**, `SyntheticIsolationVerified`, genuine **v2 ScopedCandidateCoreApi** proof bound to the exact BSO, original scope, organization/environment and four approved references; `nativeWritesDenied=true`, `readback=CallerOwnedScope`, `calendarEnabled=false`, bounded two-minute expiry.

Reloaded Candidate Management issued another fresh correlated verifier request. All three actual browser-served HTML/policy/main hashes match the immutable 1.0.4 manifest; the policy accepts the proof, **Create enables after valid proof**, and **Calendar remains disabled**. No Dataverse API errors occurred during the instrumented reload. Non-read API requests were blocked except the exact read-only verifier, and the Candidate list was additionally constrained to the original synthetic marker. Existing static blocked wording remains visible in some header/helper text despite the verified enabled gate; no UI bytes were changed during acceptance.

**Overall authenticated BSO read-only acceptance: PASS. Candidate business writes: zero.** No lifecycle, Outlook/email, package reinstall, publication, profile/privilege modification, journal reset, commit or push occurred. Original lifecycle journal remains byte-identical. Concise exact identity, request/proof, resource hashes and gate evidence are retained in protected session artifacts. This supersedes the earlier wrong-account acceptance blockers below, but does **not** authorize lifecycle execution, real Candidate data or Production go-live. Proof must refresh and the unchanged profile expires at 09:00 UTC; no extension is implied.

## Existing authenticated browser diagnosed: wrong actor, verifier correctly rejects (2026-11-10)

The owner-shared VS Code browser was successfully reused at approximately **08:12 UTC**, without another sign-in/MFA request. Fresh same-session `WhoAmI` and Xrm context agree on the administrative deployment operator, **not the original profile-bound BSO**. The account has both BSO and System Administrator roles; team-inclusive effective privilege readback confirms Global Candidate Read/Create/Write/Delete, package Write and Publish Customizations. A BSO role alongside administrator rights is not non-elevated BSO acceptance.

The actual served Console policy emitted `ActionType=VerifySyntheticIsolation` with a fresh valid non-empty GUID `CorrelationId` and no `SyntheticScopeId`, as required for server-profile-derived scope. Captured response: **HTTP 400**, Dataverse **`0x80040265`**, **`SYNTHETIC_ACTOR_REJECTED`**; no proof returned. The original active profile is unchanged and **unexpired until 09:00 UTC**. The [server context check](../solutions/CandidateCore/SyntheticIsolation.cs) rejects this actor before expiry/reference/privilege checks, so missing privileges, expired configuration and reference mismatch are not the observed cause. The request reached the handler; this is not browser session inaccessibility or a missing-correlation transport failure.

Actual UI inspection confirms **Create disabled**, policy proof false and all availability inputs/submit disabled (refresh disabled/hidden). Calendar remains unavailable; no availability action was invoked. **Smallest corrective action:** use the original profile-bound non-elevated BSO browser identity, then repeat read-only acceptance before profile expiry. Do not rebind the profile to the administrator or grant privileges. After expiry, stop for specifically authorized bounded profile recovery. Exact actor IDs and request/response evidence remain in protected session artifacts, not tracked documentation. Diagnostic tenant/configuration and Candidate business writes: **zero**; no package reinstall, publication, role/profile change, lifecycle or journal reset occurred.

## Candidate Core 1.0.4 deployed; authenticated BSO acceptance blocked (2026-11-10)

The owner explicitly authorized the new immutable 1.0.4 deployment manifest. Deployment to the existing approved environment ran **07:58:56-08:00:14 UTC**, using the existing administrative publisher identity; no exclusive publication freeze is claimed. Exact target/operator, installed 1.0.3 rollback bytes, component ETags/hashes, API metadata, effective deployment privileges and absence of conflicting deployment activity were checked. One initial read-only preflight stopped on pagination while querying all platform steps; it was narrowed to the existing package's types/steps, with failed-attempt evidence retained. No tenant write occurred in that attempt.

Acknowledged writes: **one update to the existing plug-in package, three exact If-Match WebResource updates and one PublishXml restricted to those three resource IDs**. Installed assembly is **1.0.4.0**, and downloaded package bytes match SHA-256 `0ff2eea1b2e0b1d91e6f3e9b99f8e9f9d3fac3f86bca41460805c8627456a6a3`. Current and published resource hashes match the manifest. Actual cache-pinned WebResource delivery via authenticated administrative HTTP also matches:

| Resource | SHA-256 |
|---|---|
| HTML | `d3c113c00890ceeff0df4dff929cbe7836ef9e9a614bc49eefae296c705b2d52` |
| Policy JavaScript | `9b7180986c7ab5d0901054a16f992d6994894cc470aafc09ffbda5ec44e42727` |
| Main JavaScript | `a1bf44c2f7cea3cfd70db11533d6b6889a5dec9c2dc39ac428396a6473290216` |

These are real endpoint delivery results, **not authenticated BSO browser hash acceptance**. The protected browser run could not establish the required signed-in identity and stopped before opening Candidate Management or dispatching a verifier. The integrated browser is at Microsoft sign-in; the owner is unavailable to complete BSO authentication/MFA. **Successful live scoped v2 proof, Create-gate behavior and Calendar-disabled BSO acceptance are NOT RUN, not PASS.** Administrative HTTP/impersonation is not substituted for the non-elevated BSO.

Existing API metadata and exact profile were reused without writes; profile remains unchanged and was **valid through reconciliation**, expiring **2026-11-10 09:00 UTC**. Package step topology, environment/availability/CSS resources and original lifecycle journal remain unchanged. Candidate business writes: **zero**; no lifecycle, Outlook/email, new steps, roles/settings changes, ambiguous retries, journal reset, commit or push occurred. Installed 1.0.3 rollback, historical recovery bytes, immutable manifest and per-phase execution/served/browser evidence are retained in protected session artifacts. The only remaining acceptance action is authenticating the approved non-elevated BSO and running read-only acceptance before expiry; after expiry, stop until specifically authorized profile recovery. No overall deployment PASS or Production go-live is claimed.

## Verifier wire-contract repair built as incremental 1.0.4; not deployed (2026-11-10)

The narrow [handler correction](../solutions/CandidateCore/DataversePlugin.cs) now accepts the API-required typed non-empty `CorrelationId` for `VerifySyntheticIsolation`. Previously the verifier's blanket non-default-input rejection contradicted the required Guid metadata. The [Console policy](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console-policy.js) generates a fresh UUID per verification and fails closed before dispatch if generation is unavailable/invalid. This is a read-only request identity, not a registered/deterministic lifecycle identity or receipt ID. Missing/empty/wrong-type correlations and non-default business/scope inputs remain rejected. Declared optional typed transport defaults are allowed, including empty dates; the precise optional parameter behind the previous live empty-GUID rejection was not observed. Actor, scope, expiry, references, privileges, proof and business receipt validation are unchanged.

Focused local results: **118 SDK assertions** and **59 Console/request-safety tests passed**. A shared synthetic JSON fixture is emitted by the actual browser policy and converted using the existing Guid metadata contract into the actual SDK handler fixture. Valid proof remains actor/scope-bound; verification creates no receipts or business rows. Missing/invalid proof, expiration and initialization failure leave Create closed, and Calendar remains disabled. The browser request classifier now permits only the exact correlated verifier shape; it grants no lifecycle authority. These are offline results, not live proof or BSO acceptance.

A separate **1.0.4 package / assembly 1.0.4.0** was built with zero warnings/errors; package SHA-256: `0ff2eea1b2e0b1d91e6f3e9b99f8e9f9d3fac3f86bca41460805c8627456a6a3`. Its embedded DLL exactly matches the built DLL, retains the existing handler/protection types and adds no `System.Memory` reference. Fresh live download of the installed **1.0.3** package matches its original reviewed pin and is preserved as the incremental rollback; historical 1.0.0 recovery bytes and the frozen 1.0.3 manifest remain unchanged.

Read-only reconciliation at approximately **07:44-07:47 UTC** verified backend 1.0.3, the unchanged 22-input/six-output API, original active profile and exact current/published baselines for the three intended Console resources. Profile is **VALID until 2026-11-10 09:00 UTC**, with all original bindings unchanged; neither the prior expiry proposal nor replacement profile was installed. A new protected deployment manifest pins the incremental package, target-bound HTML/policy/main payload, API/profile reuse and rollback. Manifest SHA-256: `bb80a143c4d278fb54a62e244aefdc09cced6bb0d94846d1e72316e5ceb980b6`. HTML and policy differ from the prior reviewed candidate; main JavaScript is unchanged from that candidate but still differs from the live baseline and remains part of the unfinished three-resource deployment.

**Remaining action:** specifically authorize that new immutable delta, then refresh component versions/activity/profile validity, update only the existing package and three pinned resources, publish only their IDs and perform authenticated non-elevated BSO read-only acceptance. No API/profile recreation or new steps are needed. If the profile expires before acceptance, stop and obtain specific approval for exact expiry-only bytes; standing deployment permission does not extend it. Tenant writes in this repair: **zero**; Candidate business writes: **zero**. Live v2 proof and BSO Console acceptance for the repair are **NOT RUN**. Original lifecycle journal remains byte-identical; no roles/settings, Outlook/email, commit or push changes occurred.

## Profile recovery proposal prepared; installed contract still blocks Console (2026-11-10)

A fresh read-only check at approximately 07:31 UTC confirms the installed profile is still valid until **09:00 UTC**, with unchanged exact bindings and value version/ETag. An expiry-only proposal ending **2026-11-10 12:00 UTC** was prepared in protected session artifacts, preserving all eight non-expiry bindings. Its exact UTF-8 artifact SHA-256 is `46ac740b369bea82420bf371475bbc2e95e40aa8b5a3b1d4ed4d1f7b1d92661d`. The pinned 1.0.3 assembly's parser and context validation accept it. This proposal is **not specifically authorized or installed**; standing deployment authorization was not treated as permission to alter the previously pinned value. Any later update requires fresh version checks and specific approval of the expiry/payload.

Five focused correlation characterizations, existing scoped-proof regressions and 50 Console policy/isolation tests passed again without rebuild. They still demonstrate the installed handler rejects a valid non-empty verifier correlation. No knowingly incompatible Console payload was substituted. Console publication, successful live v2 proof and authenticated BSO acceptance remain blocked by the backend wire contract described below. No package/profile/resource update, business mutation, journal change, commit or push occurred in this follow-up.

## Console-only verifier correlation repair blocked by installed contract (2026-11-10)

The targeted follow-up found **no accepted non-empty verifier `CorrelationId` in the installed 1.0.3 handler**. Its verifier branch rejects every non-default input except `ActionType`, including a valid non-empty GUID. Live API metadata still requires Guid `CorrelationId`. Five no-rebuild characterizations using the existing compiled SDK fixture confirm: missing and empty GUID are accepted by the isolated handler; non-empty GUID, GUID string and wrong type are rejected with `SYNTHETIC_VERIFIER_INPUT_REJECTED`, all without business writes. Existing scoped-proof regressions and 50 focused Console proof/policy tests pass. These are characterization results, not a successful repair: the isolated fixture does not model Dataverse's required parameter/default injection, and the previous live empty-GUID request remains rejected.

A Console-only generated non-empty correlation would deterministically fail server validation, so no Console bytes, hashes or manifest approvals were substituted and no publication was attempted. The live package bytes still match pinned 1.0.3; API proof output and exact active profile value remain present. Profile was unexpired at 07:29 UTC and still expires at 09:00 UTC. Tenant/business writes in this follow-up: **zero**. BSO browser acceptance and successful scoped v2 proof remain unestablished. Completing the requested non-empty contract requires an explicitly approved narrow backend change to accept and validate a non-empty verifier correlation without creating a receipt or weakening business-operation validation, plus the corresponding reviewed Console payload; this task did not authorize or perform that server change.

## Candidate Core 1.0.3 live deployment partially completed (2026-11-10)

**`DEPLOYMENT_PARTIAL_STOPPED`: the existing package is updated and read back as assembly 1.0.3.0 with the exact reviewed package hash; the optional `SyntheticScopeId` input, `IsolationContract` output and approved server profile are installed. The three Console WebResources are NOT updated or published.** The owner's immediate-deployment direction replaced the prior blanket acknowledgement gate with component-specific drift/activity checks; no exclusive freeze is claimed. Exact organization/operator, team-effective deployment privileges, package/API baselines, current/published resource hashes and rollback were verified before writes. An observed bulk-delete maintenance job was reconciled as non-conflicting, not mistaken for publication.

Acknowledged scoped mutations: **one package update, two API metadata creates, one profile definition create, one profile value create and three exact solution-membership additions**. The protected export verifies the API additions and profile/value inclusion. Two transport requests were explicitly rejected with HTTP 400 and reconciled before corrected requests: the profile lookup requires `EnvironmentVariableDefinitionId` casing, and non-Entity `AddSolutionComponent` requests cannot set `DoNotIncludeSubcomponents=true`. No ambiguous write was retried. The original reviewed manifest/artifacts were not rewritten. The profile value equals its approved manifest payload exactly (LF); the pinned local XML artifact has CRLF, so their byte hashes differ despite identical XML bindings. Expiry remains **2026-11-10 09:00 UTC**, unchanged.

**Blocking live contract defect:** the pinned Console's [verifier request](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console-policy.js) sends only `ActionType`, but the existing API's [CorrelationId parameter](../solutions/customapis/os_sr_cact/customapirequestparameters/CorrelationId/customapirequestparameter.xml) is required. A read-only live call was rejected by Dataverse with HTTP 400, missing `CorrelationId`, before the handler ran. A separate read-only diagnostic supplying an empty GUID reached the handler but returned `SYNTHETIC_VERIFIER_INPUT_REJECTED`; this does not establish a successful workaround. These explicit administrative impersonation attempts are not authenticated BSO browser acceptance; impersonated `WhoAmI` returned the operator identity, so BSO context is not claimed.

Final read-only reconciliation confirms 22 API inputs, six outputs, the exact approved active profile value and unchanged current/published versions and baseline hashes of all three target resources. Effective served hashes, BSO browser acceptance, scoped v2 proof success and Create-gate acceptance are **NOT established**. Calendar configuration remains unchanged; no Outlook/Calendar execution occurred. **Business writes: zero; new plugin steps: zero; role/settings/journal/claim changes: zero.** No rebuild, commit or push occurred. Protected execution evidence and fresh rollback/export snapshots remain in the session artifact directory. Next work is a narrowly corrected, newly reviewed verifier wire-contract delta, not another isolation architecture or lifecycle run. The offline completion section below is historical and does not imply live acceptance.

## Scoped Candidate Core server proof completed offline (2026-11-10)

**`VerifySyntheticIsolation` is implemented and verified offline as explicit v2 `ScopedCandidateCoreApi` proof, not organization-wide synthetic isolation.** The existing handler checks the configured active/licensed interactive BSO, pinned DEV organization, unexpired server-controlled original scope, exact active approved references, direct/team-effective privileges, current package-backed API metadata and caller readback of scoped business rows. Protected native mutation/bypass/impersonation/control grants, Receipt Read and broader-than-Basic business Read fail closed. These eligibility checks repeat before every scoped business operation. No 82-step guard or organization-wide setting change is required or installed. See the [server contract](../solutions/CandidateCore/README.md#synthetic-dev-boundary-offline-implementation-not-deployed).

The Console accepts only that explicit v2 proof, narrows queries to returned Candidate/reference IDs, verifies before every business dispatch, closes controls on denial/expiry and checks eligibility before emitting row queries. Create remains disabled without valid proof and successful initialization; Check Calendar stays disabled. This is not authorization for real data or a restriction on administrators/other actors/native read channels. Existing BSO-owned/shared records and Global-readable references can remain accessible outside the Console. No live verifier or BSO browser/lifecycle acceptance is claimed.

Focused offline checks passed: **818 SDK assertions**, including the complete Create/Answered Call/Proceed/Manual Round 1 lifecycle, four receipts/three transition histories and caller readback; **52 Console proof/policy/profile tests**, **79 static checks** and **30 configuration checks**. Invalid identities, scope, expiry, references, native/team bypass grants, API metadata and denied readback fail closed. The separate corrected package is **1.0.3**, assembly **1.0.3.0**, build zero warnings/errors; the earlier reviewed 1.0.2 bytes remain unchanged. Package SHA-256 `662388d45638526236df5c0b4137966ad4b18e6e6f5a98f6ecf2ed316711e48b`, embedded DLL SHA-256 `ed7d0c453fc936fdbdc517eb4459de8ec0293aecca693177bec6a10e22d2d11b`. Integrity validation detected stale incremental NuGet output; the draft package was regenerated and its embedded DLL verified byte-for-byte against the final assembly before pinning.

Protected exact profile XML binds the original journal marker, owner-selected existing non-elevated BSO and four uniquely resolved active approved references, expires **2026-11-10 09:00 UTC**, and has SHA-256 `586c88389f5debca598a68f0f18d8e2e68989f4ae141a66c593f3c9c40725536`. The compiled server parser accepted those exact bytes/context. This is configuration preparation, not a lifecycle authorization renewal; historical journals/claims are untouched. The protected final manifest pins the new package, optional Guid input/string proof output, one profile definition/current value, **three** revised HTML/main/policy resources, preserved target configuration/disabled availability/CSS, rollback and supported commands. Deployment HTML pins the preserved target-bound scripts rather than publishing the unconfigured template.

Remaining deployment gates are approval of this exact revised delta and confirmed exclusive edit/import/publish coordination, fresh drift/rollback checks and read-only served/proof acceptance after installation. No existing-fixture sharing is needed for a new BSO-owned lifecycle; separately authorize record-specific Read only if that fixture must be inspected. Actual lifecycle still requires a valid separate original-marker one-shot authorization; expired/consumed authorizations are not reused. Only scoped reference reads were performed; **tenant writes: zero**. No installation, publication, role/share/business mutation, journal change, commit or push occurred.

## Candidate Core 1.0.2 prerequisite finalization (2026-11-10; no tenant writes)

**Rollback binary recovered and verified; executable configuration, BSO proof and publication coordination remain blocked.** The supported download of the live package's actual `package` file column returned the exact original clock-skew deployment artifact: package 1.0.0 SHA-256 `b1b21d351a560fff5b88a52a3ab1d11d19b312047a6992caea3e3ad182136776`, embedded assembly 1.0.0.0 SHA-256 `88726f76f13b6f1502443505fcf1e1611671f8bb4a730925dc6d16e14814a527`. Bytes match the original local build and reconciled deployment journal. The earlier null `content`/404 `fileid` attempts used the wrong storage fields; they no longer block recovery. Restore was not executed and would not atomically restore API/profile/WebResources.

The existing reviewed 1.0.2 artifact, all source/API-input/Console pins, rollback snapshot and both live registered plug-in types were revalidated without rebuild or source changes. Current/published two-resource hashes and versions remain unchanged. [Microsoft's package update guidance](https://learn.microsoft.com/en-us/power-platform/developer/howto/cli-create-package) states that server package name/version are immutable and package/assembly versions do not drive package upgrade behavior. The protected installation manifest now checks exact uploaded bytes and assembly 1.0.2.0 while preserving existing server package version 1.0.0; it does not PATCH version or require the row to become 1.0.2. Zero new steps remain in scope.

The owner selected the existing non-elevated BSO. Basic Read covers new caller-owned Candidate/Call/History/Schedule readback; existing Console uses native reads, not an API read operation. Inspecting the elevated-owned existing fixture would require separately approved Read-only sharing of that Candidate and each necessary inaccessible child row, with cascade behavior verified rather than assumed. No Global Candidate Read or direct write grant is needed or proposed. Sharing cannot establish synthetic-only visibility or server proof. The live proof output/profile/input are still absent; the retained full verifier still requires stopped guard/channel prerequisites. The two-resource safety delta cannot enable UAT. Exact profile bytes/expiry remain unbound; no authorization, marker or journal was changed.

Latest five import jobs are completed and no active selected ALM async jobs or local PAC/PRT/XrmToolBox processes were observed. Both target resources were last modified by the operator. These facts do not prove control over other makers, browser sessions, pipelines or administrators. An environment change owner must confirm a UTC window, one publisher and acknowledged pause of relevant edits/imports/publications (including Publish All) until scoped served readback completes. No exclusive window or cross-update/publication lock is established. No installation, publication, role/share/business mutation, organization setting change, commit or push occurred.

## Existing BSO deployment eligibility check (2026-11-10; read-only tenant inventory)

**Decision: the existing BSO is privilege-eligible for the API-owned lifecycle, but the complete existing-fixture/Console UAT path and deployment remain blocked.** Fresh direct/team role reconciliation finds **65** effective privileges for the enabled, licensed, interactive BSO, all from its existing BSO role, with no team-derived role grants. The role is allowed by `srapp`; App Module, WebResource, form/customization/metadata Read and the API's actual execute privilege `prvReados_sr_cand` are present. This is metadata/access evidence, not a browser sign-in or successful API invocation as that user.

The BSO has Basic Read on Candidate/Call/History/Schedule, Global Read on all four uniquely resolved active approved references, no Receipt privileges, and no Create/Write/Delete/Assign/Share privileges on the nine protected tables. SYSTEM storage in the existing API means broad native business writes are not required for the four operations or BSO ownership. Its 40 privilege names outside the stopped full verifier's allowlist include normal app/user-setting, Append/AppendTo, existing Availability and SharePoint grants; they are not missing Dataverse permissions and do not justify stripping production privileges. No role/API execute-privilege correction is demonstrated for creating a new caller-owned synthetic Candidate. Documented Associate also requires Write, not Append/AppendTo alone; no native-write probe was performed.

Bound `RetrievePrincipalAccess` returns **None** for this BSO on the approved existing synthetic Candidate, which is owned by the elevated account. If inspecting that fixture is required, the minimum proposed access correction is separately authorized Read-only sharing of that one Candidate and necessary approved child evidence, not Global Candidate Read or ownership transfer. References are OrganizationOwned with Global Read; the principal-access function returned HTTP 400 on TA and is not used as a false reference-denial result. The elevated account has **5,165** effective versus 65 direct privileges via team-derived System Administrator/Basic User, including Global native Candidate Create/Write, both bypass privileges, impersonation and role/profile/code administration. It is not the restricted lifecycle actor; no team or role was changed.

A separate current API-only package **1.0.2**, assembly **1.0.2.0**, was built locally with zero warnings/errors; package SHA-256 `5427b703639727840c76a45c2387fdd1e46ac2c07b6eceb751e606bc41540aac`, embedded DLL SHA-256 `6ab46ea0f2edeb8e60e702513b7d494a9c3f1b032ce921d4ff75b93555877f7b`. The earlier source pins are unchanged. No source defect was found, so no additional regression suite was run. Fresh metadata still shows installed package 1.0.0, assembly 1.0.0.0, no `SyntheticScopeId` input, no `IsolationContract` output and no `os_sr_siso` definition. The proposed installation uses the existing package/API, optional input, approved profile and two-resource safety correction, with **zero new processing steps**; it does not activate the full verifier or make Create usable.

Protected current/published rollback bytes and exact membership for the Console resources were captured and read back. Package rollback remains **unavailable**: the package `content` read was null and the attempted file download returned HTTP 404; no prior binary is fabricated from source. Exact previous-package recovery, approved BSO/original-scope profile binding, exact delta approval and confirmed publication coordination remain installation stops. Synthetic-only read visibility and usable server proof remain UAT stops even after choosing the non-elevated identity; the API-only delta cannot attest full isolation. No Candidate/API business operation, role change, package installation, WebResource publication, lifecycle authorization/journal change, Search/TDS/change-tracking change, commit or push occurred.

## Targeted Candidate Core API/Console correction (2026-11-10; offline)

**Existing deployed synthetic protection: insufficient; API-only correction implemented offline; direct/elevated bypass remains.** Inspection of the accepted deployment-source handler and the existing read-only package/API evidence confirms caller-context/transaction checks, active caller-readable references, canonical transitions, optimistic concurrency and idempotent History/Receipt handling. The deployed normal API does not bind an approved synthetic marker/email, configured actor, exact reference IDs or existing Candidate ownership; caller Read is not an ownership or synthetic-data check. The new profile/verification source is not deployed.

The [targeted correction](../solutions/CandidateCore/README.md#synthetic-dev-boundary-offline-implementation-not-deployed) reuses the existing profile validation for API business execution independently of global guard/channel checks. It revalidates stored Candidate identity with the row version used for updates and binds existing Schedule/Receipt rows to the same scope. The full isolation verifier remains unchanged in scope and fails without its prerequisites; API success cannot enable the Console. No new API, processing steps, role framework or organization-wide setting change is proposed. This does not resolve the observed elevated account's native mutation/bypass/control privileges or alternative read access, and is not sufficient to authorize lifecycle UAT.

The [Console HTML](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console.html) now disables Create even if scripts never load. The [main script](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console.js) keeps it disabled during verification and enables it only after policy-approved, successful initialization. The minimum Console safety deployment is these two resources against the existing bound configuration; do not publish the unconfigured environment template or treat this as an activation delta. Missing deployed proof keeps Create closed.

Focused offline validation passed: **685 SDK assertions**, **46 Console isolation/policy tests**, **79 Console static checks** and **30 configuration checks**. Fixtures cover the four operations without guard registrations, identity/reference/ownership rejection, versioned-read drift, scoped receipts/schedules, duplicates and the unresolved modeled elevated native-write path. These are offline results, not tenant execution. The source-only hash-pinned deployment handoff requires separate package/parameter/profile and two-resource publication approvals, fresh drift/rollback/concurrency checks and a supported resolution of the bypass condition before UAT. No tenant calls, browser rerun, business writes, publication/deployment, lifecycle authorization/journal changes, commit or push occurred.

## Direct LMV IT Candidate Core verification (2026-11-10)

**Current owner decision: use VN LMV IT only; no Sandbox migration and no further implementation/deployment of the 82-step isolation proposal. Synthetic lifecycle remains blocked.** The existing protected authentication-only Chromium runner freshly passed exact account/organization and displayed the Candidate Management controls in `srapp`. Check Calendar was disabled. The served policy global was present, but its isolation method was absent and Create Candidate was enabled without verified isolation. The runner correctly stopped with `UAT_CREATE_ISOLATION_GATE_UNVERIFIED`; this is not a successful read-only Console acceptance or lifecycle acceptance.

All five approved HTML/JavaScript resources returned HTTP 200 with hashes different from current checked-in source; CSS matched. Evidence also records one sanitized script error and five aborted resource requests, so clean initialization is not claimed. No source defect was established that justifies regenerating code or deploying the unconfigured environment template. The smallest known Console safety correction is the existing fail-closed policy/bootstrap integration with valid target configuration, subject to exact-byte approval, current-version/rollback checks and confirmed publication coordination. That correction alone cannot establish server enforcement or authorize a lifecycle.

Separate scoped GET-only reads resolved exactly one active approved synthetic TA and Location, found the approved existing synthetic Candidate fixture, and found zero rows for the original unexecuted lifecycle marker. These observations establish fixture availability, not server isolation. The helper's direct-role-only administrator flag is not an effective-privilege result and does not supersede the previously observed team-derived elevation. The lifecycle descriptor expired on 2026-11-09 at 10:30 UTC and the latest independent authorization scope expired at 15:27:20.644 UTC that day; neither was renewed or consumed.

Protected evidence is retained in the local gitignored browser results directories `2026-11-10T03-38-50-657Z` and `2026-11-10T03-40-47-917Z-isolation-readiness`. Request safety passed, business mutations dispatched were zero, and journal/authorization/claim hashes were preserved. No package build/install/registration, setting/role change, WebResource update/publication, lifecycle, Outlook/email, marker replacement, journal reset, commit or push occurred. Existing read-only verification can run now; no lifecycle dispatch command is eligible until both actual server safeguards and a valid original-scope write authorization exist.

## Fastest Candidate Core UAT path check (2026-11-10, historical; target selection superseded above)

**Selected executable path: `BLOCKED`; preferred unblocking target: reuse the existing approved LMV BI DEV Sandbox, not the shared-DEV 82-step proposal.** Fresh PAC discovery identifies that existing Sandbox and confirms the shared VN LMV IT environment is platform type Production despite its internal DEV project use. Sandbox read-only metadata confirms managed `os_sr_bso_rs_support` **1.0.0.0**, `srapp`, the package-backed `os_sr_cact` action and a bound synthetic-only TEST Console with direct-write fallback disabled. This older installed baseline is not relabeled as the frozen 1.0.0.1 release. No import or publication was performed.

Aggregate-only Sandbox reads find zero Candidates, Calls, History, Schedules, Receipts and all four reference types. The sole existing BSO-role assignee is now disabled; it has the BSO role, 60 direct privileges and no team-derived roles. An active approved non-elevated browser identity and target-specific approval for at least one active synthetic TA and Location are missing. Position and Candidate Source are optional for the minimum Create/Answered Call/Proceed/manual Schedule contract; they need not be seeded merely to fill dropdowns. Current zero project-row counts and Sandbox classification do not independently establish a permanent synthetic-only data-ingress boundary; renewed confirmation of that bounded TEST use and recovery ownership is required before writes.

A smaller shared-DEV API-only check was rejected as an immediately executable isolation solution: it cannot revoke the intended caller's observed elevated direct-write/bypass privileges or independently restrict alternative native read channels. The existing non-elevated BSO's Basic business Read and Global reference Read do not themselves prove every accessible row is synthetic. No Search/TDS/change-tracking setting change, role change, new API, additional guard or client fail-open fallback was introduced. The unsupported organization-attribute reader in the offline DEV isolation proposal remains a known incompatibility, not a reason to expand or deploy that proposal for this UAT path.

The smallest conditional Sandbox handoff reuses the installed package/API/Console, proposes zero package/API/step/WebResource/settings/role changes, and stops for the identity, synthetic-only target-use, baseline and two-reference approvals above. The existing operator already has Global Create on TA and Location; seed authorization, not a new privilege grant, is missing. Read-only browser acceptance must then precede any separately authorized lifecycle; no old authorization, marker or journal may be repurposed for another target. Existing focused tests passed: **24 policy tests and 30 configuration checks**, with no new tests or application-code changes. The exact read-only Candidate aggregate command passed using `--xmlFile`; the inline XML form failed Windows argument parsing and was excluded from the protected handoff. No tenant write, lifecycle authorization/execution, Outlook/email, publication, commit or push occurred.

## Minimized isolation compatibility pass (2026-11-10)

**Local revision validated; minimal live design, restricted caller and deployment remain `BLOCKED`.** The [server implementation](../solutions/CandidateCore/README.md#synthetic-dev-boundary-offline-implementation-not-deployed) reduces **59 to 32 base steps**, not zero: all 27 per-table read steps are consolidated into the already-required global read guards with identical query/projection/result validation. The verifier requires all three global read steps and rejects redundant old registrations. Additional supported mutation-message steps are retained; their exact live count/support cannot be inferred from SDK fixtures, so the [revised manifest](../scripts/New-BsoRsSyntheticIsolationManifest.ps1) leaves the total unknown and explicitly blocked.

The configured actor remains bound to the original marker, exact references and BSO ownership. Guard/API routing now leaves other configured DEV callers' ordinary operations unchanged; global metadata reads do not load the profile recursively. Relevant operations remain closed if the mandatory profile is missing/invalid. The caller gate now resolves **all direct/team effective privilege IDs** to a fixed read-only allowlist and verifies BSO-owner/reference Read through SDK privilege metadata, with Receipt Read prohibited. Unknown, business-write, audit, bypass, impersonation and control/role-administration privileges reject.

The native-security-only zero-Read experiment was **withdrawn**, not adopted: zero business Read conflicts with [approved BSO ownership](DATAVERSE_SCHEMA_SPECIFICATION.md), supported by the [known Receipt owner-read failure](PHASE_5B_SECURITY_ACCEPTANCE_REPORT.md). No SYSTEM-owned Candidate exception was authorized. Keeping Read does not independently protect TDS/search/change tracking from real-row access. The retained design therefore still requires those existing channel gates; no organization/table setting was changed. Historical team-derived administrator access is ineligible, not a fresh restricted-caller proof. The actual current privilege set and channel controls were not read in this offline pass.

Focused checks passed: **646 SDK assertions (152 isolation assertions), 85 Node tests, 79 Console static checks, 30 configuration checks and 24 change-set/manifest checks**. Fixtures exercise each additional-message guard, all three required global read registrations, other callers, explicit Create ID/owner, SYSTEM initiating-user propagation and bounded modeled nested reads. They do not prove live registration availability, transaction rollback or runtime performance. A separate local review package **1.0.1**, assembly **1.0.1.2**, builds with zero warnings/errors. No WebResource bytes change in this revision; prior reviewed artifacts are preserved.

Remaining conditions: exact live supported-message/global registration support and total; an approved eligible caller/effective privilege set; channel controls; original-scope profile/expiry approval; server/API/registration and revised pending five-resource approval; confirmed edit/import/publish window and read-only acceptance. No tenant connection/write, installation, publication, lifecycle, authorization/journal change, commit or push occurred.

## Server-enforced synthetic isolation implemented offline (2026-11-10, earlier 59-step source; superseded above)

**Source: `IMPLEMENTED_OFFLINE`; DEV runtime/lifecycle: `BLOCKED_NOT_DEPLOYED`.** The [existing Candidate Core API](../solutions/CandidateCore/DataversePlugin.cs) now requires an administrator-controlled single-Candidate scope in the approved DEV organization. [New server guards](../solutions/CandidateCore/SyntheticIsolation.cs) bind exact organization/caller, original synthetic marker/`.invalid` identity, reserved Candidate ID, active exact approved references and downstream Candidate relationships. They reuse the existing mutation matrix, SYSTEM storage, caller read checks, row-version handling and atomic History/Receipt engine. The legacy direct-write DEV slice entrypoint is rejected; ordinary unscoped non-DEV API requests and optional-GUID transport defaults retain their existing behavior.

The same API has a read-only `VerifySyntheticIsolation` action and an `IsolationContract` output. It verifies server profile, live package-backed guard coverage and restricted-principal/channel prerequisites before returning a bounded proof; it writes no business row or receipt. The [Console policy](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console-policy.js) consumes that real result before business reads and re-verifies before scoped dispatch. Missing/failed/wrong/expired proof remains closed. Calendar is explicitly excluded from the proof and remains disabled even if its browser feature flag is set.

This is a **separate, not-yet-authorized server deployment delta**, not an extension of the earlier five-resource hash authorization. Required components are the reviewed existing package update, optional `SyntheticScopeId` API parameter and `IsolationContract` output, two new plugin types, 59 base guard steps plus every additionally supported write-message step, and proposed `os_sr_siso` environment-variable definition/current profile. Four checked-in WebResources change; the revised five-resource deployment also requires the separately generated bound environment resource. CSS and historical frozen release evidence remain unchanged. The [manifest generator](../scripts/New-BsoRsSyntheticIsolationManifest.ps1) records exact server/package/resource hashes, order and approval boundaries.

Runtime dependencies are **unverified, not assumed satisfied**: supported/guardable registrations, exact protected profile bindings/original marker/expiry, a caller unable to bypass plugins/impersonate/alter controls/read audit history, disabled TDS/search and disabled change tracking on all nine guarded tables. The guards intentionally deny reference writes during this narrow synthetic-only DEV scope; they are not a general administration or Production rollout. Any missing control or unguardable message blocks verification. A confirmed closed-app edit/import/publish window and recoverable rollback evidence remain mandatory; no freeze was invented.

Focused validation passed: **584 SDK assertions (90 synthetic-boundary assertions), 85 Node tests, 79 Console static checks, 30 configuration checks and 23 change-set/manifest checks**. A separate local package version **1.0.1**, assembly **1.0.1.0**, builds with zero warnings/errors; this is not a managed Solution export or tenant deployment. Fixtures are in-memory/temporary and do not establish live controls or owner acceptance.

No tenant connection, business mutation, publication, Outlook/email, runtime lifecycle, authorization creation/renewal, claim acquisition, journal reset, commit or push occurred. Existing served-runtime findings and prior protected evidence remain historical and unchanged. Next execution requires review/approval of the exact new server/API/guard/profile and revised Console delta, followed by bounded read-only target/control reconciliation before installation; see [ALM](ALM_DEPLOYMENT.md#synthetic-dev-server-delta-offline-only).

## Offline DEV Console configuration and isolation prerequisite (2026-11-10, earlier checkpoint)

**Synthetic isolation: `BLOCKED`; DEV configuration: `PREPARED`; deployment content scope: `REVISED`, not deployed.** Fresh identity-bound, exact-label read-only checks resolved one active approved synthetic TA and one active approved synthetic Location, one approved synthetic Candidate fixture, and zero Candidates under the original lifecycle marker. Missing reference data is therefore not the demonstrated blocker. The protected [scoped read evidence](../tests/playwright/results/2026-11-10T01-11-35-773Z-isolation-readiness/isolation-readiness.json) records counts/IDs, with the original journal hash preserved and zero tenant writes.

At this earlier checkpoint the [policy](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console-policy.js) had no server-verification/configuration input for `hasSyntheticIsolation()` and returned false. No supported configuration-only value could make that implementation verify isolation. Scoped references and client query predicates did not supply a server authorization boundary for Candidate, related records or reference reads. The later offline implementation above supersedes this source limitation, not the unverified tenant state. No architecture, permission or positive isolation signal was invented at the preparation checkpoint; its preserved generated payload correctly left Create blocked.

[Offline preparation](../scripts/New-BsoRsCandidateConsoleDevChangeSet.ps1) produced a protected external change set using the existing generator and captured rollback snapshot. It binds the approved DEV target, preserves synthetic-only mode, disables fallback/diagnostics/Calendar, and leaves application JavaScript untouched. The revised environment SHA-256 is `58e03dc262b790b7431f34ca5554422fc86f0d62f6e8b6160805a6b2d906335c` (identical to the prior deployed DEV configuration); matching generated HTML SHA-256 is `2ac9c0b7cf3bc9059b1d574e5e80a30cb24a1bfd7937ab539fe1a5db2bba1ffd`. Policy/main/Availability hashes remain those recorded below. CSS is not in the change set. The revised HTML/configuration content requires approval before any deployment; the template must not be uploaded merely to satisfy earlier hashes.

The change set includes a five-ID scoped PublishXml request and gated operation sequence; it grants neither isolation nor publication exclusivity. Exact conditional writes and 412/ambiguous-outcome stops complement, but cannot replace, the confirmed edit/import/publish window. No such window is established. The [bounded procedure](ALM_DEPLOYMENT.md#bounded-dev-console-refresh-preparation-2026-11-10) documents the update/publication/readback gates and the historical deployment helper's incompatible frozen inventory. The read-only runner now optionally verifies generated DEV hashes from the protected manifest and distinguishes a loaded policy global from a missing isolation method.

Validation passed: **59 Node tests**, **19 DEV change-set checks**, and **30 existing configuration checks**, all offline with isolated fixtures. Fixture tests cover stale conditional updates, zero retries after uncertain acknowledgments, scoped publication shape, source/version drift, synthetic read isolation and read-only runtime assertions; they do not prove tenant publication atomicity. Independent offline execution of the actual prepared configuration/policy verified all five file hashes and exact DEV binding, with isolation blocked and Calendar disabled. JavaScript syntax and diff checks passed.

No Chromium, lifecycle, tenant mutation, publication, authorization creation, claim acquisition, configuration write, commit or push occurred. Existing historical snapshots and journals were not rewritten.

## Scoped Console refresh blocked before upload (2026-11-10)

**Deployment: `BLOCKED`; updates 0/5; published 0/5.** The owner explicitly approved updating and publishing exactly the five Console HTML/JavaScript resources from the pinned checked-in source; CSS is excluded. Fresh explicit-target PAC and Dataverse identity reads matched the supplied target and the existing approved account. The exact unmanaged Solution and all six resource memberships were verified. All five approved source SHA-256 values match the owner pins. Current/unpublished and published resource contents match one another and the served baseline in the reconciliation below; CSS also remains identical. No unexpected newer draft was found.

The five resources' published/current contents and metadata were saved in an OS-user-restricted, gitignored rollback snapshot; current-content hash readback and snapshot completeness passed. Protected [preflight evidence](../tests/playwright/results/2026-11-10T00-51-11-799Z-console-refresh-preflight/preflight-report.json) records exact resource IDs, hashes, checks and the rollback snapshot hash. The snapshot itself contains recoverable content and must remain protected.

**First blocker: `PUBLICATION_EXCLUSIVITY_NOT_ESTABLISHED`.** No confirmed resource-specific edit/publication window or quiescence confirmation covering applicable editors and automated publishers is available. Unchanged current/published bytes establish observed drift status, not absence of a concurrent publisher or safety through the update-to-publish interval. The pre-write stop therefore remains mandatory; no upload, PublishXml, automatic retry or rollback was dispatched. Effective post-deployment browser verification was **not run**, deployment permissions were not yet verified, and no new runtime policy/Create/Calendar acceptance is claimed.

Focused source-policy and read-only capture/request regressions passed **41/41**; main, policy and Availability JavaScript syntax checks passed. The pinned environment source remains an unconfigured disabled template; this task did not generate tenant configuration or change it. Synthetic isolation and lifecycle eligibility remain blocked. No Candidate, Outlook, email, configuration, role, Flow, authorization, journal, CSS or other tenant write, lifecycle invocation, commit or push occurred.

**Next executable action:** establish and record a bounded edit/import/publish freeze covering these exact resources and all applicable makers/publishers, then refresh drift/identity/permission checks before the already approved five-resource update and resource-only publication. Do not treat this stop or a local process lock as an organizational freeze.

## Served Candidate Console reconciliation (2026-11-09)

**Classification: `STALE_DEPLOYED_WEBRESOURCE`.** A headed, authenticated, read-only inspection verified the approved app identity and organization, loaded the `srapp` Candidate Console, and found Create enabled while synthetic isolation was not verifiable. Check Calendar remained disabled. The browser request guard passed with **0 business mutations**, the lifecycle journal remained preserved, and no lifecycle or authorization claim was used. The protected evidence is [the sanitized resource report](../tests/playwright/results/2026-11-09T15-26-40-806Z/authentication-only-report.json).

The iframe was served from `/%7b639296715300000136%7d/webresources/os_/bso/candidate-console.html`; the WebResource name is `os_/bso/candidate-console.html`. The HTML contained the policy script before the main Console script, and the HTML, CSS, and four referenced JavaScript resources returned HTTP 200. None came from a service worker. The HTML creates Create Candidate enabled by default. In the served main script, `isCandidateCoreEnabled()` returned only `environmentPolicy.allowed === true` (served line 197); initialization disabled Create only when that predicate returned false (served line 2553). That path permits the control in the approved DEV configuration without checking synthetic isolation. The served policy declared the policy global but did not define `hasSyntheticIsolation`; the runtime check reported the policy/isolation unavailable. This matches the observed enabled control and is a stale-source defect, not evidence that the checked-in policy is missing or fail-open.

| Served resource | Version query | Served SHA-256 | Checked-in SHA-256 | Comparison |
|---|---|---|---|---|
| `candidate-console.html` | none | `b0d3cede68669fc4bc080100a3318d433cd116b159cee32f8d96f20bd086086e` | `148576cc0bd626ba2a8c715a77937b2847c152c1f38055bfe1f459bb49b82ba0` | differs |
| `candidate-console-environment.js` | `39135f67e4c9` | `58e03dc262b790b7431f34ca5554422fc86f0d62f6e8b6160805a6b2d906335c` | `39135f67e4c96959bc0cb983c3b986bdfed1966df34432713180fe11ac0d6c1f` | differs; query matches checked-in prefix, not response |
| `candidate-console-policy.js` | `29cbcc97c11a` | `29cbcc97c11a39e9a0d3f0177a3582e2edf96d388796612bee1d3149724d6348` | `2eed615e7af3ebfe1f210d4fc473d2964bec7572f57b96604ce51541438bd79e` | differs |
| `candidate-console.js` | `cb26a8d5a859` | `cb26a8d5a859e9a72b27e25ee8220a4ad5704d4473dd37af0ee7b69ec0d55e53` | `111070e7957f598ede312075eacb123067bedd8f6e3a035f4dc1308ac23692f1` | differs |
| `candidate-console-availability.js` | `p0-slice-2a` | `97487ef0c2a6ece4185a2b1d17a76804d9b58535cbeaee3c27b0596fd4ae7921` | `064ef180024a5a3c2a51ceca5814d695a8b87e50d91c36f93ed6b8090e5f2499` | differs |
| `candidate-console.css` | none | `6681994a0d57e46ed1b3f0be291556fba37be262f822c8b483d31d00f1130fde` | `6681994a0d57e46ed1b3f0be291556fba37be262f822c8b483d31d00f1130fde` | matches |

The policy and main-script version tokens match the corresponding served hash prefixes, confirming that the served HTML targets older deployed source rather than a missing dependency or reordered script. The environment script has a separate version-token/content mismatch; its cause is not established by this read. Two unattributed script errors were observed with messages redacted and are not used to explain the confirmed stale-policy/main behavior.

**Local correction:** none is warranted in the Candidate Console application source. Checked-in `candidate-console-policy.js` returns false for synthetic isolation, and checked-in `candidate-console.js` requires that exact positive result before enabling Candidate Core. Do not use the served Create control.

**Proposed, not authorized or deployed:** restore source/runtime parity with a WebResource-only change set for the five differing resources above; exclude the matching CSS. This also refreshes the already referenced Availability script but does not enable or invoke Check Calendar. Publish/deploy remains a separate authorization. After an approved change, verify effective and published hashes against these checked-in hashes. Candidate lifecycle remains blocked until server-controlled synthetic isolation is established and all other independent gates pass.

## Independent lifecycle invocation 03 stopped before first mutation (2026-11-09)

**Classification: `BLOCKED_BEFORE_FIRST_MUTATION`.** Following the owner's separate approval, a new immutable authorization (`owner-lifecycle-20261109-03`) was created and linked to the stopped, zero-dispatch 02 attempt. Its original synthetic marker and historical evidence hashes were verified unchanged. It was unconsumed at the lifecycle invocation and remains unclaimed; its validity window has since expired.

A fresh headed authentication-only check passed exact account/organization verification, `srapp` navigation, DEV synthetic configuration, Candidate Core controls, Calendar disabled, and request safety; business mutations: **0**.

Exactly one headed Candidate lifecycle invocation ran with one worker and zero retries. Identity and organization verification passed, and the scoped pre-dispatch baseline was **0 Candidates / 0 Calls / 0 Schedules / 0 Status History / 0 Receipts**. During Console initialization, Playwright's `toBeEnabled` assertion for `#create-button` failed at line 240: the control was disabled. The failure occurred before the exclusive claim and before any business operation was armed or forwarded. Candidate creation, Answered Call, Proceed, and manual scheduling dispatches: **0**. Final readback and reload persistence were not run.

The interceptor blocked 23 unknown requests; the first was CRM `POST /AppWebServices/MetadataService.asmx/GetResourceStrings`. It also blocked v9.0 reference collection GETs. Fifty-five optional support/telemetry requests were suppressed. These observations do not establish that a blocked request caused the disabled Create button; unknown request semantics remain unverified and blocked. Do not rerun this invocation, extend or replace the expired authorization, or loosen request rules. Protected result: [lifecycle report](../tests/playwright/results/2026-11-09T14-59-45-503Z/lifecycle-report.json). The historical chain and predecessor claim remain unchanged.

The checked-in [Console policy](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console-policy.js#L76) reports no approved synthetic isolation, and [Candidate Core enablement](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console.js#L197) requires it in synthetic mode. Initialization disables Create and returns before reference/list reads when that prerequisite is absent. The disabled control is therefore the expected fail-closed result in checked-in source, not evidence that missing references or blocked metadata caused it. The prior sanitized report does not prove which Console resource was served, so runtime correspondence remains open.

The lifecycle interceptor now permits v9.0 and v9.2 GETs only for the four exact approved reference collections, and appends their exact active `[DEV]` label filters; unsupported versions, direct-record/navigation shapes, unknown query options, and all non-GET paths remain blocked. The read-only authentication runner applies this same narrow policy and reports the live isolation/Create state. `GetResourceStrings` remains an unknown blocked POST; its need for Console initialization is unverified. These local harness changes do not add server isolation, alter the Console guard, or publish/deploy resources.

One read-only authentication-only browser check then verified the exact account/organization and Console configuration; Calendar remained disabled and zero business mutations were dispatched. At the Create gate, the served iframe had Create enabled while the expected policy isolation method was unavailable. That earlier report did not capture served-resource hashes and left the request-safety field `NOT RUN`; its runtime mismatch is resolved by the subsequent resource reconciliation above. The claim/evidence hash comparison returned `PRESERVED`. Protected result: [read-only report](../tests/playwright/results/2026-11-09T15-15-14-834Z/authentication-only-report.json). Focused offline checks passed **105/105**; syntax and diff checks passed.

Do not acquire or consume expired authorization 03, rerun the lifecycle, or publish/deploy resources without separate approval. The served Create control is not safe for use. Any future Candidate write requires approved server-controlled synthetic isolation in addition to the independent lifecycle authorization and other applicable gates.

## Independent lifecycle stopped before first mutation (2026-11-09)

The owner instructed one independent invocation. Immediately beforehand, the new authorization was unexpired and unconsumed; the original marker, zero-dispatch historical chain, approved account and exact DEV organization/environment were verified. A missing `REFERENCE_LABELS` import in the local [lifecycle test](../tests/playwright/candidate-lifecycle.spec.cjs) was corrected before the invocation; its focused reference tests and import regression passed offline.

Exactly one headed invocation ran with one worker and zero retries. Browser account/organization verification passed and the synthetic baseline read returned Candidate, Call, Schedule, History and Receipt counts of zero. The new claim was consumed. Its three hash-linked audit snapshots retain the original marker, no Candidate ID and zero dispatch reservations; the final status is `STOPPED_NO_RETRY_RECONCILE_ONLY`. Candidate creation, Answered Call, Proceed and manual scheduling dispatches were **0**. Post-run History counts and reload persistence were not read or tested.

**Classification: `BLOCKED_BEFORE_FIRST_MUTATION`; lifecycle: FAIL.** The sanitized report records `UAT_LIFECYCLE_ASSERTION_FAILED` but does not retain the underlying assertion, so its exact cause is unproven. During app initialization the interceptor blocked 13 requests classified forbidden and 19 classified unknown; the forbidden count includes GET requests and is not a count of dispatched writes. The first recorded unknown block was CRM `POST /AppWebServices/MetadataService.asmx/GetResourceStrings`. Forty-five optional support requests were suppressed. These blocks were not forwarded by the browser interceptor; the observations do not establish tenant-wide effects.

The original historical evidence, independent authorization and predecessor link hashes remained unchanged. The protected result is `tests/playwright/results/2026-11-09T14-18-41-219Z`. No lifecycle retry, compensation, Outlook/email action, Check Calendar action, configuration/security/Flow/publication change, real-data action, commit or push occurred. The consumed independent claim must not be reset or reused.

Subsequent offline-only runner hardening corrected classification of non-mutating provider GETs and the exact documented optional shell support POSTs at API v9.0; unknown `GetResourceStrings` remains blocked because its behavior is not verified locally. New failure reports retain sanitized assertion/phase/location, first-blocked-request and final-category evidence while preserving the original failure across cleanup. The historical report and consumed claim were not rewritten, and no browser or tenant request was made for this repair.

## Independent one-shot authorization implemented offline (2026-11-09)

The owner explicitly authorized local runner changes and offline tests to remove the state-machine limitation below, not another browser invocation. The [independent authorization implementation](../tests/playwright/independent-authorization.cjs) creates one immutable, flushed authorization record per explicit owner decision, with a distinct attempt ID, exact scope/identity/environment binding, decision text, timestamps and hashed predecessor evidence. A permanent exclusive successor slot prevents concurrent authorizations from forking the same consumed attempt. Interrupted/partial reservations remain blocked; they are never released automatically.

The [lifecycle loader](../tests/playwright/lifecycle-support.cjs) now accepts the separate independent-authorization input, rejects mixed legacy recovery flags and has no default marker-regeneration path. Exclusive claim creation consumes one invocation before Chromium could start. The new journal appends flushed, hash-linked snapshots, retaining the original Candidate marker and any dispatched logical operation identities. Prior dispatches, acknowledgments, ambiguous outcomes, changed evidence, active predecessors, repeated claims, scope/target drift and nonzero retry/repeat configurations fail closed. Explicit later decisions can link to stopped zero-dispatch independent attempts; neither test success nor an expired historical descriptor grants permission.

**Offline result at that checkpoint:** 43 focused independent-authorization and historical-recovery tests passed, including child-process claim contention and loader/reservation integration. The protected local authorization `owner-lifecycle-20261109-02` was created and linked to the consumed historical continuation; its attempt claim was then unconsumed and was subsequently consumed by the invocation above. Its conservative local safety deadline is the end of 2026-11-09 Vietnam time, not an extension of the expired historical authorization. All historical journal/claim/descriptor/report bytes remain unchanged.

**Readiness at that offline checkpoint was local runner readiness only.** That implementation task launched no browser, made no tenant request or write, and did not execute the lifecycle. The later invocation and its result are recorded above. See the [historical command and consumed-claim warning](../tests/README.md#independent-owner-authorized-attempt-local-support).

## Historical independent lifecycle attempt blocker before local implementation (2026-11-09)

The owner authorized one additional, independent synthetic lifecycle attempt with the original marker and no retries. The existing [lifecycle support](../tests/playwright/lifecycle-support.cjs) accepts only the original authorization identifier; its descriptor has expired, its default reservation targets the existing journal and generates a different marker, and its prior continuation claim is already consumed. The [recovery state machine](../tests/playwright/zero-dispatch-recovery.cjs) provides no separate linked authorization and exclusive claim for this new attempt. Updating the old descriptor would also invalidate the existing recovery evidence chain.

The requested new authorization audit and claim could not be established by the current state machine. In accordance with the owner's stop condition, no new claim, browser session, lifecycle invocation or tenant request was made. Both historical continuation files retain two snapshots with the original marker, no Candidate ID and zero recorded operation attempts; the original report records no acknowledged operations and no baseline read. The prior recovery evidence chain and all six protected journal/claim hashes verified unchanged. The focused consumed-claim non-reuse regression passed offline.

**Classification: `BLOCKED_BEFORE_FIRST_MUTATION`.** A future attempt requires a separately reviewed, durable mechanism for this independent authorization that preserves and links the existing evidence, original marker and scope while enforcing a single claim. Authentication, current Console configuration, duplicate-marker absence and lifecycle readbacks were not checked in this stopped attempt; no runtime acceptance is claimed.

## Recovered one-shot run stopped on a scoped read (2026-11-09)

**Classification: `BLOCKED_BEFORE_FIRST_MUTATION`; lifecycle: FAIL.** The owner requested one recovered invocation of the previously approved four-operation synthetic scope. The pinned PAC organization check and the browser's fresh exact account/organization check passed. The protected evidence hashes, original marker, zero-dispatch history, current bounded scope and unconsumed eligibility event were verified before launching exactly one headed test with one worker and zero retries.

The test consumed the eligible-continuation claim, then stopped at `UAT_SCOPED_READ_FAILED` before recording a baseline or dispatching a business operation. This code means a scoped read returned a non-success response; the report did not retain the failing collection or HTTP status. Candidate create, Answered call, Proceed and manual scheduling dispatches were all **0**. No Candidate ID or number was generated. Candidate/Call/Schedule/History/Receipt counts were **NOT READ**, and status-transition and reload checks were **NOT RUN**.

The report records five optional telemetry requests suppressed, zero unknown blocked requests and zero unexpected business/provider requests. No Outlook, email or Check Calendar action was deliberately executed. The original journal, marker and previously bound evidence hashes remain unchanged; the newly consumed append-only continuation has two snapshots, zero attempts and `STOPPED_NO_RETRY_RECONCILE_ONLY`. The browser closed. Sanitized evidence remains in the protected local result ending `08-39-38-521Z`. There was no retry, compensation, configuration/security/Flow/publication change, real-data action, commit or push.

After the stop, bounded read-only DEV checks identified a concrete defect in the first reference query: the runner guessed `os_sr_poss` and `os_sr_pos_nm`, while Position's entity set is `os_sr_poses` and its name attribute is `os_sr_pos_ttl`. Pinned FetchXML confirmed that `os_sr_pos_nm` does not exist and that one active row matches the approved synthetic Position label. PAC model generation returned the four reference entity sets and attributes used by the corrected runner, matching the repository exports; it also emitted an `unknown argument /ENVIRONMENT` warning. The active PAC profile's organization ID and account matched the separately pinned DEV identity check. The original report still cannot establish the historical response's exact endpoint or HTTP status.

The local [lifecycle support](../tests/playwright/lifecycle-support.cjs) and [runner](../tests/playwright/candidate-lifecycle.spec.cjs) now share explicit reference mappings, retain active-label query filtering, verify returned labels exactly and block reference request shapes that cannot be safely scoped. Dataverse collation may make equality case-insensitive; neither client checks nor interception replace independent server authorization. Future failed scoped reads report only the collection and HTTP status. The [focused reference and request-classifier checks](../tests/playwright/reference-scope.test.cjs) passed **21 tests** offline; no lifecycle rerun or application publication followed. This is a local harness correction, not a lifecycle acceptance or a tenant deployment.

Separately, the local [Console source](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console.js) had the same invalid `os_sr_pos_nm` in a synthetic Candidate-reference filter. A metadata-accurate synthetic fixture reproduced that defect before the local source was corrected to `os_sr_pos_ttl`; its HTML cache token was updated to match. The focused isolation and policy suites passed **27 tests**, and the Console static suite passed **79 checks**. The real source policy still fails closed until independent server-controlled synthetic isolation exists. The changed source was not published, its deployed correspondence was not verified, and it is not established as the cause of the stopped runner.

An additional [offline recovery regression](../tests/playwright/zero-dispatch-recovery.test.cjs) models the two-snapshot, zero-dispatch stop and confirms that repeated consumption is rejected without changing the prior evidence or stopped continuation. The focused test passed. It does not create a new recovery transition, change the real claim, or authorize a further invocation.

**Disposition at that checkpoint:** the recovered invocation and its one-use claim were consumed; do not reset or delete the claim. The owner's later independent authorization and its separate state-machine blocker are recorded above.

## Earlier consumed pre-dispatch attempt made recovery-eligible offline (2026-11-09)

**State machine understood; safe transition implemented; 14 focused recovery tests PASS.** The consumed continuation reserved a browser/test attempt, not a Candidate write. Every historical snapshot has the original business record, zero attempts, no Candidate ID and no server acknowledgment; the original journal has no reserved business correlation IDs to regenerate. The prior failure report has no dispatched operations or baseline/readback counts. No lifecycle/profile process was active. A consumed attempt remains non-repeatable through the earlier recovery modes.

The [recovery implementation](../tests/playwright/zero-dispatch-recovery.cjs) now supports a single `ATTEMPT_CONSUMED_PRE_DISPATCH -> RECOVERY_ELIGIBLE` event. It validates every consumed snapshot against the stopped original record, hashes the original journal/claim/release/continuation plus failure report and unchanged authorization descriptor, checks the prior evidence chain and rejects dispatches, ambiguous states, acknowledgments, changed markers, partial logs, evidence drift or active owners. Exclusive-create plus file flush makes the event durable and prevents competing/repeated transitions; an interrupted/incomplete event fails closed. No existing journal or claim is deleted or rewritten.

The protected `recovery-eligible.json` event was appended to the local evidence set after those checks. All four prior journal/claim/release/continuation hashes remained unchanged. The new execution claim was **not consumed at that checkpoint**; it was subsequently consumed by the run above. Runner mode `BSO_UAT_RESUME_ZERO_DISPATCH=owner-authorized-eligible-continuation` revalidates the evidence/scope and exclusively creates a separate append-only, flushed eligible-continuation journal. Its initial claim is persisted before any browser launch; its mere existence prevents reuse, including after a crash. It carries the original marker/history/scope and any later dispatch correlations, without overwriting prior evidence.

Offline tests cover zero-dispatch eligibility; historical acknowledged and ambiguous dispatch rejection even when omitted from a later snapshot; changed marker/acknowledgment/status, partial logs and altered scope; active-owner refusal; evidence drift; original-byte preservation and append-only dispatch correlation retention; repeat rejection; and real concurrent eligibility/consumption attempts with exactly one winner. No browser, tenant request, lifecycle execution, Outlook operation, configuration/publication/security change, commit or push occurred.

At that checkpoint, lifecycle eligibility was READY for one explicit invocation, subject to the existing fresh target/account, scope expiry, synthetic references, zero baseline and request-safety gates. The eligibility event binds the exact current descriptor; changing it invalidates consumption rather than silently broadening scope. The subsequent invocation and current stop are recorded above.

## Telemetry categories corrected offline; consumed continuation preserved (2026-11-09)

**Classification correction: PASS in focused offline tests; no lifecycle or browser invocation.** Both previously blocked POSTs were deduplicated to the same destination, `eu-mobile.events.data.microsoft.com/OneCollector/1.0/`. Their historical report lacks resource type, navigation flag, initiator and phase; those values cannot be reconstructed. It records exact identity verification and no baseline readback, not a proven request initiator. The historical evidence was not edited.

Microsoft's [Defender endpoint documentation](https://learn.microsoft.com/en-us/defender-endpoint/microsoft-defender-core-service-overview) lists that exact EU OneCollector destination. The Microsoft [1DS Post Channel documentation](https://github.com/microsoft/ApplicationInsights-JS/blob/main/channels/1ds-post-js/README.md) describes telemetry POSTs over XHR/fetch; its [HTTP manager source](https://github.com/microsoft/ApplicationInsights-JS/blob/main/channels/1ds-post-js/src/HttpManager.ts) also implements beacon transport. These sources establish collector purpose and supported transports, not the missing historical resource types.

The [shared classifier](../tests/playwright/request-classification.cjs) now separates `AUTH_NAVIGATION`, `APPROVED_BUSINESS_OPERATION`, `OPTIONAL_TELEMETRY_SUPPRESSED`, `FORBIDDEN_BUSINESS_OR_PROVIDER_OPERATION` and `UNKNOWN_REQUEST_BLOCKED`; existing optional CRM support and ordinary reads have separate categories. Both runners use it. Only pinned HTTPS collector paths with POST, non-navigation and XHR/fetch/ping transport qualify as optional telemetry. Such requests are aborted and do not increment business-failure counters. Unknown types/destinations remain blocked and fail separately. The one-shot business classification still requires the existing sequence/arm/payload/expiry checks before a journal dispatch reservation, plus exact API path/method/transport. No extra operation authorization was introduced.

Eight focused interceptor tests passed, including synthetic variants of the recorded destination, unknown/missing transports, authentication callbacks, the four already-validated business operation cases, unarmed/extra/direct Candidate writes, provider/email/configuration writes, spoofed destinations and optional support/read separation. The two exact historical transport shapes were **not** claimed as reproduced. JavaScript syntax and diff whitespace checks passed; no browser, full UAT suite, tenant operation or lifecycle execution occurred.

The original marker, journal, recovery claim, release evidence and consumed append-only continuation remain intact. Original and continuation attempts are both zero, with no Candidate ID. **Safe future continuation mechanism: NOT ESTABLISHED for this consumed state.** Existing recovery exclusively creates the continuation file and refuses reuse when it exists; this task did not reset, release, overwrite or bypass it. A future audited continuation would need a separately implemented/authorized transition, not deletion of the consumed claim. No Outlook operation, role/Flow/publication change, commit or push occurred.

## One-use zero-dispatch continuation executed and stopped (2026-11-09)

**Lifecycle: FAIL before first mutation. Telemetry accounting: FAIL at runtime despite focused tests passing.** The owner authorized narrowly classified optional telemetry and a durable stale-claim release only after zero dispatches were established. Ten focused classifier/recovery tests passed. Exact known telemetry shapes are aborted and recorded as `SUPPRESSED_OPTIONAL`, never forwarded; unknown shapes still fail closed.

The original journal/claim hashes matched their prior values. Both earlier protected lifecycle failure reports had no dispatched operations or baseline/readback counts; the journal had zero attempts, no Candidate ID, no reserved correlation IDs, the unchanged original synthetic marker and the recorded first login-recovery history. No lifecycle/profile process was active. The [recovery mechanism](../tests/playwright/zero-dispatch-recovery.cjs) exclusively created a release record with source/evidence hashes and process-check result. The original journal and claim were not deleted or rewritten. One exclusive append-only continuation journal consumed that release; it durably records subsequent snapshots and refuses a second consumption. The local approval expiry was refreshed for this owner's renewed same-day execution request, without changing scope or marker.

Exactly one `test:lifecycle` invocation consumed the continuation, with headed Chromium, one worker and zero retries. Fresh exact organization/account verification passed. Three `eu-mobile.events.data.microsoft.com/OneCollector/1.0/` POST/XHR requests were suppressed as optional. Two other POSTs to that same endpoint failed the stricter shape predicate and were blocked, producing `UAT_UNEXPECTED_BUSINESS_OR_PROVIDER_REQUEST`. Their resource types were not retained by that run, so they are not presumed to match the supported XHR shape; future blocked-request diagnostics now include resource type/navigation status. The report's two unexpected-mutation counters describe **blocked requests, not dispatched business writes**.

No business mutation was reserved or forwarded: Candidate creates 0, Answered calls 0, Proceed 0, manual schedules 0. No Candidate ID/number was generated. Baseline/evidence counts remain NOT READ; reload persistence NOT RUN. Original journal/claim hashes are unchanged; continuation records two snapshots, zero attempts, no Candidate ID and `STOPPED_NO_RETRY_RECONCILE_ONLY`. Protected evidence is retained locally in the result ending `08-22-00-593Z`. No second invocation, replacement marker, additional claim release, Outlook call, tenant configuration/security/publication change, real-data action, commit or push followed. The consumed continuation is not automatically reusable; no functional lifecycle acceptance is claimed.

## Final CRM XHR classified and narrowly suppressed (2026-11-09)

The authentication-only diagnostic identified `POST /AppWebServices/MetricsReportingService.asmx/Report`, resource type `xhr`, navigation `false`, during Console initialization without any UI business submit. This is classified **OPTIONAL SUPPORT for the verified Console load**, not a proven read-only API: exact identity/app/Console checks already passed with the request aborted. Its server-side effects were not probed, and it remains blocked rather than forwarded.

The [shared metrics predicate](../tests/playwright/platform-support-request.cjs) recognizes only that exact HTTPS organization-origin path, POST/XHR/non-navigation shape without query parameters. Both authentication-only and lifecycle guards suppress it; no hostname-wide write exception was added. The [focused regression](../tests/playwright/platform-support-request.test.cjs) passed, covering the positive shape and protected business/configuration/email paths, provider/other origins, path/query changes, HTTP, method/resource/navigation negatives.

Final authentication-only verification passed actual callback HTTP 200/302, fresh exact identity/organization, exact app entry and synthetic Console configuration, with one metrics request suppressed and **zero unexplained blocked CRM XHRs**. Two non-CRM Microsoft telemetry/support POSTs remained blocked (one `ping`, one `xhr`); the conservative runner still exited nonzero with `requestSafety: FAIL`. Those services were not required to succeed and were not enabled. No business/provider mutation was dispatched, lifecycle was not invoked, and journal/claim hashes were preserved. No payload/header/cookie/token inspection was added for classification. Protected local evidence is retained; browser sessions closed. The CRM-specific blocker is resolved; lifecycle execution remains stopped under the existing non-repeatable recovery claim and unresolved conservative support-request accounting, not an authentication or Console-load failure. No journal reset, tenant change, Outlook operation, commit or push occurred.

## Authentication-only CRM handoff verified; separate request-safety stop (2026-11-09)

**Authentication and exact identity/organization: PASS. Read-only Candidate Console: PASS. Lifecycle: NOT RUN.** The authentication-only session established that the harness admitted the regional CRM root callback (HTTP 200) but then blocked a POST to the exact organization host. The [shared predicate](../tests/playwright/authentication-request.cjs) now also recognizes the pinned regional-to-organization root document-navigation form handoff, including the constrained WS-Federation response shape. API, non-navigation and arbitrary CRM writes remain excluded; provider and optional platform-support restrictions were not removed.

The corrected headed session observed two admitted callback responses, HTTP 200 and 302, then returned to the exact approved app and passed fresh WhoAmI/account/organization and Console configuration checks. A following cached-profile verification passed the same checks without another callback; it does not independently verify a new callback. Twelve synthetic predicate checks passed. Both sessions stopped the overall runner on a separate unapproved organization-host POST of resource type `xhr`, navigation `false` (`UAT_UNEXPECTED_REQUEST_BLOCKED`). That request remains blocked and unclassified, not silently allowlisted. Authentication success is distinct from this unresolved request-safety failure.

The [authentication-only runner](../tests/playwright/authentication-only.cjs) never invoked the lifecycle. Business/provider mutation dispatches were zero. Original journal and recovery-claim SHA-256 values were unchanged, with zero lifecycle attempts and no Candidate ID. Sessions closed; the protected profile was retained. No screenshots, traces, authentication payloads or headers were exported. Sanitized reports remain in local gitignored results storage. No tenant configuration, security, Flow, publication, real-data, commit or push operation occurred. Functional elevated-account evidence is not clean-BSO security acceptance. **Next operation:** read-only classification of the blocked non-navigation request before any lifecycle recovery; do not reset the journal/claim or replay a business operation.

## Microsoft login recovery: harness callback block established (2026-11-09)

**Login blocker ROOT CAUSE established; authentication BLOCKED; lifecycle NOT RUN.** The owner authorized diagnosis and one recovery of the original lifecycle only after zero dispatches were proven. The original journal contained no attempts and no Candidate ID. The recovery kept its original marker/name/email and stopped status, appended a dated recovery record and exclusively created a separate recovery claim; it did not regenerate/reset the journal or replay any operation. The same protected profile was used; no profile extensions were found. No organizational policy or FIDO incompatibility was established.

Static inspection found that the strict write filter excluded `login.microsoft.com`. Adding that exact HTTPS host did not complete authentication: the one headed recovery invocation recorded aborted POSTs to the Microsoft telemetry collector and the exact regional CRM root authentication callback. Its five blocked requests are not five executed business mutations. Fresh exact organization/account verification never completed; no baseline/evidence read or Candidate Core dispatch was recorded. The result remains `BLOCKED_BEFORE_FIRST_MUTATION`, with zero journal attempts, no generated Candidate Number and counts NOT READ.

The [authentication predicate](../tests/playwright/authentication-request.cjs) was then corrected narrowly to recognize the exact locally pinned CRM callback only for root document-navigation form POSTs from Microsoft sign-in with the expected response-field shape. `login.microsoft.com` is admitted; arbitrary CRM writes, Outlook/Graph and optional platform-support operations remain blocked. Nine synthetic predicate checks passed without network/browser access, covering the bridge/callback positive cases and provider, spoof-host, insecure-origin, app-origin and non-authentication request rejection. The callback correction is **not runtime verified**: the single recovery invocation had already ended, and no further lifecycle invocation or recovery-claim reset was performed. No authentication payload/header values were retained. No screenshot/trace or business/provider mutation was deliberately dispatched.

**Next recovery action:** validate the narrow callback in an authentication-only session using the same profile, without invoking the lifecycle or clearing its journal/claim. Any later lifecycle resumption must explicitly preserve this now-recorded recovery history and re-establish zero-dispatch safety; the current recovery mode deliberately refuses a second claim. The prior functional read-only result and Production/real-data restrictions are unchanged.

## Approved one-shot lifecycle invocation blocked before first mutation (2026-11-09)

**Classification: `BLOCKED_BEFORE_FIRST_MUTATION`. Owner authorization: APPROVED.** The owner explicitly approved the exact four-operation synthetic lifecycle and evidence readback, not additional business mutations. Pre-execution inspection found no existing authorization journal and no running browser using the protected profile. The existing test and four-action configuration were inspected without rewriting them. The separate local descriptor recorded this approval for immediate execution with a bounded local expiry.

Exactly one `npm --prefix .\tests\playwright run test:lifecycle` invocation ran with headed Chromium, one worker and zero retries. It failed with sanitized code `UAT_LIFECYCLE_ASSERTION_FAILED`; the runner additionally recorded an error. Five requests were counted and aborted by the strict request guard before fresh identity verification completed. The retained report does not identify their endpoints or establish whether they were shell telemetry, authentication support or business/provider attempts; do not describe them as five executed mutations or assert a proven root cause. The report contains no successful exact-target/account check, no baseline/count readback and no acknowledged operations.

The preserved durable journal has **zero dispatch reservations/attempts**, `candidateId = null`, and status `STOPPED_NO_RETRY_RECONCILE_ONLY`. There was no Candidate Core dispatch, generated Candidate Number, call, transition or schedule from this run. No retry, second invocation, journal reset, additional business action, tenant configuration/security/Flow/publication operation, commit or push followed. Candidate/Call/Schedule/History/Receipt counts are **NOT READ**, not independently verified zero; reload persistence was NOT RUN. The five blocked requests remain a diagnostic limitation requiring read-only investigation before any separately authorized resumption. No screenshot/trace or raw browser context was retained; sanitized reports remain in protected local/gitignored storage. The existing functional read-only acceptance is unchanged; no lifecycle or clean-BSO security acceptance is claimed.

## One-shot Playwright lifecycle prepared; mutation approval missing (2026-11-09)

**Preparation: READY. Owner mutation approval: MISSING. Lifecycle: NOT RUN.** The owner requested preparation only until an exact bounded approval is supplied for one synthetic CreateCandidate, one Answered RecordCall, one ProceedToScheduling and one future manual MarkRound1Scheduled, with generated evidence readback and no other business/provider operations. The existing elevated account/profile remains functional-testing-only, not clean-BSO security acceptance. No project-level delegation or prior read-only result was treated as mutation consent.

The [single lifecycle test](../tests/playwright/candidate-lifecycle.spec.cjs), [support](../tests/playwright/lifecycle-support.cjs) and [isolated configuration](../tests/playwright/playwright.lifecycle.config.cjs) reuse installed headed Chromium and the protected authentication profile. An independent local approval descriptor is currently false, not a mutation grant. When separately authorized, the test reserves an exclusive-create, non-resetting one-shot journal; scopes the Candidate list to one generated marker; resolves only the four exact previously accepted active `[DEV]` reference labels; captures scoped Candidate/Call/Schedule/History/Receipt zero baselines; and permits exactly four sequential, payload-checked API requests triggered by UI actions. It checks Applied responses, exact persisted counts/status/actors/references/correlations/effect IDs, three canonical transitions, four unique receipts and unchanged readback after reload. Other writes/provider calls are blocked; there is no retry, repeat create, deletion or cleanup path. Runtime read permissions, filter transport and lifecycle acceptance remain unverified, not inferred from source.

Validation was limited to JavaScript syntax, whitespace and lifecycle-only Playwright discovery plus the missing-approval gate. `npm --prefix .\tests\playwright run test:lifecycle` reported **one skipped lifecycle test** before browser launch or tenant access. Candidate/Call/Schedule/History/Receipt counts are **NOT READ**, not zero; reload persistence is **NOT RUN**. Unexpected business/provider mutations dispatched by this preparation: **0**. No authentication/read-only acceptance rerun, additional test case, SDK suite, Candidate creation, configuration write, Flow activation, role grant, publication, real-data operation, commit or push occurred. No lifecycle defect was observed because the lifecycle was not executed. See the [bounded execution and consent requirements](../tests/README.md#one-shot-synthetic-lifecycle-preparation). Existing read-only acceptance below is unchanged.

## Headed Playwright BSO UAT execution (2026-11-09)

**Final result: `ELEVATED_FUNCTIONAL_READ_ONLY_BROWSER_UAT_PASS`; BSO-only security acceptance NOT ESTABLISHED.** The owner identified the approved sign-in account but explicitly selected that new synthetic-lifecycle mutation approval was not established. An isolated [real-browser suite](../tests/playwright/candidate-core.spec.cjs) was implemented with headed Chromium, one worker, zero retries, protected local authentication/evidence directories and no business-mutation implementation. No reusable Playwright dependency/browser cache was found; `@playwright/test` and Chromium were installed using supported npm/Playwright commands in the isolated test package.

The first launch failed before opening a browser because the ACL helper assumed a domain-style SID; the helper was corrected to support the actual Windows SID format. The subsequent headed run opened successfully, and the owner completed interactive Microsoft sign-in/MFA. Fresh browser WhoAmI, exact organization and expected enabled interactive account checks passed. The effective role list included both the BSO role and a standard elevated System Administrator/Customizer role, so the initial gate stopped before Candidate navigation. The owner then explicitly confirmed **the same account for elevated functional read-only UAT only**. The local descriptor and report retain that scope; default BSO-only mode still rejects elevated roles. No alternate identity or role change was used.

The final `npm --prefix .\tests\playwright test` run passed in real headed Chromium: exact identity/organization, Candidate Management and safe DEV configuration, visibly synthetic Candidate list, approved synthetic detail/status, `[DEV]` reference selectors, exactly one Answered Call, one active manual Round 1 Schedule and three canonical History transitions, exact evidence persistence after reload, and Calendar controls disabled. Harness corrections separated observed optional shell requests from business mutations and waited explicitly for deferred configuration initialization. Six optional shell POSTs across `msdyn_ReportToMonitoringHub`, `GetRecentItems` and `GetCopilotSettingsForEnvironment` remained suppressed; zero other business/provider requests were blocked. This does not certify suppressed shell features, server-side data isolation or absence of all platform background effects.

Phase 4 remains **NOT AUTHORIZED**: no new synthetic Candidate, lifecycle operation, Outlook/email action, tenant configuration change, activation, role grant, publication, commit or push was deliberately dispatched. Sanitized reports and one synthetic detail-panel screenshot remain local/gitignored with owner-only Windows ACLs; the displayed owner is masked and unrelated Candidate/account UI is excluded. No trace/video was captured. Superseded unmasked crops and the initial raw failure context were removed; the browser was closed. See the [test instructions](../tests/README.md#headed-candidate-core-browser-uat). No application defect was established by this bounded run. Full owner lifecycle and BSO-only security acceptance remain separate; Production and real-data restrictions are unchanged.

## Same-day existing Candidate Core owner UAT (2026-11-09)

**Classification: `OWNER_UAT_READY_EXISTING_CANDIDATE_CORE`.** The owner confirmed the exact retained VN LMV IT target and completed Microsoft sign-in in the integrated browser. A fresh explicit-target PAC identity check matched VN LMV IT, and an exact `srapp` metadata read returned Active. The app-ID entrypoint was then opened directly: Candidate Management loaded with `mode = DEV`, `candidateCoreEnabled = true`, `syntheticDataOnly = true`, `devDirectWriteFallbackEnabled = false`, effective Availability disabled, and no visible Console alerts. No actual application-opening blocker was observed after sign-in; the legacy-client compatibility banner did not prevent entry.

Read-only inspection of the existing synthetic Slice 1 owner Candidate showed Round 1 Scheduled, its persisted Answered call, the active Round 1 schedule with synthetic TA/Location, and all three transitions from Need Call Candidate through Round 1 Scheduled. This is fresh entrypoint/configuration and persisted-evidence verification, not a newly executed owner lifecycle or clean-BSO authorization acceptance. Earlier functional acceptance remains recorded in this document; owner UAT completion today remains pending. The app remains usable for the accepted manual workflow without Check Calendar.

**Owner test path:** open the existing `srapp` app-ID link supplied in the execution handoff, then Candidate Management. Create a fresh `[SYNTHETIC-E2E]` Candidate with an email ending `.invalid`; use only approved `[DEV]` references. Record Call / Answered with a current, nonfuture contact time; proceed to manual scheduling; record a valid future Round 1 schedule using synthetic TA/Location. Reopen after a full reload and verify the Call History, Scheduling and three Status History transitions. TA Directory and Locations remain the existing administration entrypoints; do not edit real references. Do not enable Check Calendar or expect an Outlook booking from the manual schedule evidence.

**Execution boundary:** the owner explicitly confirmed that no exclusive settings change window exists and instructed no tenant changes or repeated investigation of that gate. No seven-value creates, business mutations, deployment, registration, publication, role grants, Flow activation, Outlook smoke, commit or push were deliberately dispatched. Ordinary browser/platform background effects were not audited; zero overall tenant-side effects are not claimed. Check Calendar remains independently blocked by `EXCLUSIVE_CHANGE_WINDOW_OR_PROVEN_ATOMIC_CREATE_MISSING`, with its other existing deployment/integration gates unchanged. This narrowed read-only UAT continuation did not build a release candidate or modify frozen 1.0.0.1 evidence. A current release build, real-data authorization, target-specific security/audit/privacy acceptance, operational recovery ownership, relevant integration/DLP decisions and the migration decision remain required before official Production go-live; see the [Production Release Runbook](PRODUCTION_RELEASE_RUNBOOK.md). `REAL_DATA_STILL_PROHIBITED`.

## Approved Check Calendar DEV values (2026-11-07)

The owner approved all seven proposed Availability values and the specified timezone for the internal DEV smoke only. The subsequent "RESUME ALREADY-AUTHORIZED 7-VALUE DEV WRITE" correction explicitly confirms authorization to create up to seven value records for the exact retained target and definitions; this supersedes the previous missing-write-authorization classification. No update, upsert, overwrite, deletion or other tenant write is authorized. This is not Production policy. Historical exact-target PAC and independent Dataverse caller checks matched the retained operator, and the existing Solution was confirmed unmanaged. The seven active, published, unmanaged definitions had no defaults or value records. The canonical renderer and parser passed 28 checks and produced identical Create and Update guard configuration in restricted session storage outside Git. The values remain **approved and create-authorized, but not applied**.

Exact mailbox-filtered TA and Location reads, without an active-state or name-prefix restriction, each returned zero records visible to that technical caller; this is not proof of tenant-wide absence or the BSO's access. The existing Outlook connection reference was active and retained its historical binding. Connection metadata reported Connected, with creator and account matching the verified technical caller; that metadata does not prove current ownership, consent or effective TA/room free-busy access.

Tenant writes and post-write readbacks: **0 / 0**. Review of the actual task transcript, attachment and execution journal found no completed verification of an exclusive settings change window. No responsible environment change coordinator or active freeze confirmation was identified in the retained evidence. Microsoft documents POST creation and record-specific ETag conditions, not a proven atomic assertion that no other value row exists for a definition. The current stop is **`BLOCKED: EXCLUSIVE_CHANGE_WINDOW_OR_PROVEN_ATOMIC_CREATE_MISSING`**, not missing CREATE authorization. The environment's authorized change owner must identify the responsible coordinator and provide a time-bounded, enforced freeze covering these seven definitions and their values, all other makers/operators, automated configuration writers and deployment jobs. Only after that safeguard passes may fresh exact-target/caller, definition-version and absent-value checks precede serial one-shot creates and independent record/effective-value readbacks. No tenant access or write was performed during this correction. Do not overwrite an unexpected value or retry an ambiguous write. The existing guard, Flow, Console and controlled-smoke gates remain unchanged; `REAL_DATA_STILL_PROHIBITED`.

## Single-BSO Check Calendar handoff (2026-11-07)

**Approved product decision:** exactly one intended BSO application user, the existing Candidate Core/Availability components and one authorized Outlook connector identity. See [Product Decisions](PRODUCT_DECISIONS.md#single-bso-check-calendar-approved-2026-11-07). The technical Dataverse result writer is not another BSO; existing requester/writer checks, privileges and fail-closed Console policy are unchanged.

- **Plan simplified:** removed new BSO/test accounts, multi-BSO routing, team isolation and new isolation infrastructure as automatic Check Calendar prerequisites. Existing BSO privileges and bounded read responses must still demonstrate permitted scope; no role broadening or real Candidate access is authorized. Only the smallest demonstrated query/access correction belongs in this delivery.
- **Workspace:** the continuation started with a clean worktree at `dae0619`; the recovered implementation/tests were already tracked. That revision was not committed by this task. Current changes align existing product/security/implementation and runtime documentation; no application code or frozen release changes were made.
- **Existing-resource handoff:** the [single deployment/restoration checklist](P0_SLICE_2A_BUSINESS_RUNTIME_CRITICAL_PATH.md#minimum-deployment-and-restoration-sequence) covers seven effective settings, identical guard configuration/two steps, the complete existing OFF Flow functional/privacy update, six-resource-aware Console correction, one controlled Onsite request and independently verified Flow OFF/Console disabled restoration. The frozen five-resource Console deployer cannot deploy the sixth Availability script; no bypass is proposed.
- **Intended target assurance:** prior local mailbox-substitution tests demonstrate that source does not pin the intended smoke targets, not that another BSO has unauthorized Dataverse access. The bounded existing-control option is exact authorized reference ID/address verification plus an explicitly approved two-reference no-edit window. That option is proposed, not established or an implemented lock; keep the run stopped if it cannot establish pre-provider assurance.
- **Actual unresolved evidence/approval:** exact active reference mappings and the existing BSO's access; Outlook connection ownership and TA/room free-busy access/consent; concurrency safeguards for the already-authorized seven settings creates, and guard step order; guard binary/rollback provenance; full OFF Flow readback preservation; current/unpublished WebResource update and scoped-publication safeguards; and specific update, temporary activation/privacy inspection and restoration authorization. A fresh relevant identity check is required before future tenant writes; no broad inventory or offline-suite restart is prescribed.
- **Execution:** no tenant write, registration, publication, activation, Outlook call, real Candidate operation, commit or push. Historical offline results below are retained rather than rerun. `P0_SLICE_2A_FAST_TRACK_PREPARATION_BLOCKED` and `REAL_DATA_STILL_PROHIBITED` remain.

## Check Calendar connected source build (2026-11-06)

**Backend, existing Flow source and display-only Console have a connected offline path, but the real Console policy blocks synthetic data access while approved read scope remains unestablished.** The newer single-BSO decision above supersedes a new isolation architecture as an automatic prerequisite; it does not bypass that policy. DEV deployment and Outlook runtime remain NOT EXECUTED. `P0_SLICE_2A_FAST_TRACK_PREPARATION_BLOCKED` and `REAL_DATA_STILL_PROHIBITED` remain in force.

- **Backend:** request ownership/Pending, typed reference validation, all-update immutability coverage and guarded terminal results compile in the existing Availability Query package. The real Create/Update guard is exercised by the full-path tests; Candidate Core is unchanged.
- **Flow:** the existing definition validates configuration, request/reference/provider shapes and UTC timestamps, filters canonical slots and handles empty, drift and provider-failure outcomes. Offline corrections reject malformed mailbox/control characters and prevent terminal-write attempts after the initial query read fails or times out. Original 26-location hardening and all 33 protected actions remain; six additional sensitive actions are protected (**39 plus trigger**). Configuration-processing actions including `Parse_domains`, `Compose_config`, `Validate_config_lists` and `Validate_business_hours` have no `secureData` setting; whether their operational settings require run-history suppression needs a privacy decision. All seven connector retry-none settings are at `inputs.retryPolicy` in source; effective platform behavior remains unverified, and the earlier bounded Retry-After proposal still requires owner/Technical Lead disposition. This functional delta is not covered merely by the older privacy-only deployment specification.
- **Intended-target assurance gap:** The guard validates reference access, activity and email domains, but neither it nor the Flow pins the owner's intended smoke reference IDs and resolved addresses before Outlook. Offline examples using the real compiled guard and Flow evaluator accepted both an altered same-domain `.invalid` address on the same ID and a different ID/address, passing each to a local Outlook callback; no tenant or Outlook call occurred. The later reference-drift check cannot undo a provider call. The current single-BSO handoff above replaces an automatic new-control requirement with bounded existing-control verification; it does not claim that assurance has passed.
- **Console:** source supports query-only payloads, Pending polling, canonical slots/NoSlots/safe errors and duplicate-submission prevention. The real policy now blocks synthetic-mode Candidate and Availability access before row requests when server-side isolation is unavailable; this intentionally also disables synthetic Candidate Core actions in the UI. The checked-in/default Availability configuration remains disabled. No scheduling or Candidate mutation is introduced.
- **Synthetic-only UI read boundary:** The [main Console](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console.js) and [Availability module](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console-availability.js) prepare filtered Candidate, reference and related-record queries and stop on query failures, but fail closed before synthetic row requests because an approved server-controlled scope has not been established. A `[DEV]` label and browser-supplied predicates do not authorize rows. The [negative response tests](../tests/CandidateConsoleIsolation.test.cjs) simulate independent server authorization; Dataverse wildcard/case, navigation-filter and formatted-lookup behavior remain unverified, and non-synthetic reference reads retain their existing broad behavior. Do not treat these filters as effective privileges or open the synthetic UI for a live smoke until the server boundary is established.
- **Historical local path:** before the fail-closed policy, actual Console -> real compiled Create guard -> actual Flow action tree with local Outlook fixtures -> real Update guard -> in-memory result -> Console slots passed. The prior run recorded **89 Node tests** (including nine connected-path tests), **745 SDK assertions**, **169 source checks**, **367 preservation checks** and **30 configuration checks**. The actual guard Release package built with **zero warnings/errors**. Current connected-path tests must explicitly simulate the unresolved isolation prerequisite; the bounded evaluator is not proof of Microsoft runtime semantics, tenant transport, actual suppression or concurrency.
- **Focused current verification:** **167 Node tests**, **384 Flow preservation checks**, **169 Availability source checks**, **79 Console static checks** and **30 Console configuration checks** passed offline; a subsequent focused run passed all **15 isolation tests**, including two additional response-boundary characterizations. The tests that demonstrate substituted mailbox targets reaching a local provider callback are evidence of the blocker, not security acceptance. No tenant write or Outlook call was performed.
- **Fresh read-only DEV baseline (2026-11-06):** the exact approved Production-type internal DEV target, retained operator pin, independent Dataverse caller and existing unmanaged Solution matched. All six current/unpublished and published Console definitions matched each other; the feature remained disabled. The environment-script cache token still mismatched its configured bytes, and the deployed availability module differed from the completed local source. These point-in-time reads do not establish an exclusion window or unpublished-edit concurrency semantics.
- **Fresh deployment delta:** the same Flow remained OFF and structurally matched the historical pre-hardening definition (**96 actions, 13 protected**), while local source has **103 actions, 39 protected**; the older 26-location privacy-only scope does not include the functional delta. Both existing connection references retained their historical bindings and were reported Connected; the underlying connection owner and mailbox access were not freshly verified. A second captured Solution membership for the Flow and each reference has an unresolved Solution identity, so project Solution membership alone does not establish complete preservation.
- **Captured-baseline Console delta:** A hash-only comparison of final local source with the protected historical snapshot found changed HTML, policy, main script and Availability script; CSS matched. All six captured current and published layers matched each other at that time. The checked-in unconfigured environment template differs from the captured target-bound script and must not be copied over it; a future approved configuration must be rendered privately. This comparison is not fresh tenant evidence or proof of concurrency or publication safety.
- **Fresh configuration/security:** all seven Availability settings still lacked defaults and value records; the guard had zero registered steps. The scoped registration capture found no active synchronous PreOperation collision, but included four synchronous stage-30, rank-0 rows; it does not establish complete pipeline ordering. Guard package, assembly and type identities matched the historical checkpoint, but neither package nor assembly content was returned, and local guard source has changed since that checkpoint, so deployed binary equivalence is unverified. Project Solution membership and the three project role privilege maps matched their historical baselines. The capture-labelled BSO role map has no Availability Query Write privilege; the numbered privilege responses do not independently identify their role, and other roles, teams, shares and record access were not completely established. One BSO-role user distinct from the writer was present, but that user's authorization, active state and connection were not established. Exact Flow and WebResource snapshots and a hash-verified historical guard-package recovery candidate were retained in restricted session storage outside Git; that candidate is not proven identical to the live binary.
- **Targeted synthetic reference check (2026-11-06):** After rechecking the exact target and caller, separate read-only queries for active `[DEV]` TA and Location rows matching the owner-supplied mailbox endpoints each returned zero matches visible to the verified operator. This does not establish tenant-wide absence, inspect inactive or differently named rows, or establish the requester's permissions. Identify suitably scoped existing references or separately authorize synthetic fixtures before a request.
- **Exact execution gates:** revalidate the approved target/caller immediately before any write; establish concurrency safeguards for the already-authorized seven create-only DEV values, and separately authorize guard registration and approve its execution order; establish separate requester/result-writer identity and the underlying Outlook binding; verify mailbox access/consent and controlled windows; resolve Stage A drift, Flow preservation and unpublished-WebResource concurrency/publication control; and obtain the applicable other one-shot write and bounded activation/run/privacy inspection/OFF-restoration approvals. The source build performed no tenant operation; the fresh inventory was read-only, and no live slots are claimed.

The [source README](../solutions/AvailabilityQuery/README.md#minimal-gated-dev-delta) identifies the minimal existing-resource delta. The [runtime handoff](P0_SLICE_2A_BUSINESS_RUNTIME_CRITICAL_PATH.md#10-connected-build-and-first-runtime-handoff) now prioritizes one controlled request after those gates. Frozen release inputs/artifacts and the known release-source/fingerprint failures were neither changed nor rerun as build prerequisites. No commit or push occurred.

## P0 Slice 2A standard-Agent continuation (2026-11-06)

**Offline preparation only; `P0_SLICE_2A_FAST_TRACK_PREPARATION_BLOCKED` and `REAL_DATA_STILL_PROHIBITED` remain in force.** The 11 recovered reports below remain present and tracked; their earlier observations are historical, not freshly read tenant state. The Standard Agent workstreams performed no tenant or browser operations.

- **Console:** Microsoft documents generic exact-ETag updates and one-WebResource publication scope, but not whether an unpublished-only edit invalidates an ordinary GET ETag or how to make edit and publication atomic. A sanitized, unsubmitted [vendor clarification request](P0_SLICE_2A_WEBRESOURCE_CONCURRENCY_PROOF.md#9-public-contract-recheck-and-vendor-support-request-2026-11-06) captures the precise race; no freeze has been established.
- **OFF Flow:** the [non-executing preservation specification](P0_SLICE_2A_WORKFLOW_CONCURRENCY_PROOF.md#6-non-executing-deployment-specification) and synthetic canaries check the entire definition, exactly 26 privacy changes, all 33 protected actions, and identity, OFF state, membership and binding drift. Service-side preservation and runtime privacy remain unverified; deployment is blocked.
- **Synthetic Outlook:** the [runtime plan](P0_SLICE_2A_BUSINESS_RUNTIME_CRITICAL_PATH.md#9-workstream-c-synthetic-fixture-handoff-2026-11-06) now cross-references executable offline fixtures, the three-request serial smoke, stop gates and the private IT prerequisite packet. No Outlook acceptance or actual suppression has been tested. Safe fault injection and the Retry-After disposition remain open.
- **Offline validation:** the Flow preservation suite passed **290 checks**, the Availability Query SDK harness **719 assertions**, the existing Flow static suite **168 checks**, and the mocked Console suite **12 tests**. These do not prove tenant behavior. The frozen release and the previously recorded release-source and 191-versus-171 fingerprint failures remain unchanged and were not bypassed.

## P0 Slice 2A Fusion recovery (2026-11-06)

**Recovery verified; preparation remains `P0_SLICE_2A_FAST_TRACK_PREPARATION_BLOCKED`.** Initial `git status --short`, `git diff --stat` and `git diff --check` all returned no output at `00ebe02`. The capability reports and integrated status were already tracked in that revision, not lost unfinished changes. Retained prior-session artifact registrations resolve to exactly **11 distinct files**, all present and tracked:

- [Provisioning report](P0_SLICE_2A_DEV_PROVISIONING_REPORT.md), [pre-activation plan](P0_SLICE_2A_PRE_ACTIVATION_READINESS.md), [Stage A live report](P0_SLICE_2A_STAGE_A_LIVE_PREFLIGHT_REPORT.md), and [drift disposition](P0_SLICE_2A_STAGE_A_DRIFT_DISPOSITION.md).
- [Fast-track readiness](P0_SLICE_2A_FAST_TRACK_EXECUTION_READINESS.md), [Console correction plan](P0_SLICE_2A_STAGE_A1_CONSOLE_CORRECTION_PLAN.md), [Flow method assessment](P0_SLICE_2A_STAGE_B_FLOW_UPDATE_METHOD.md), and [QA review](P0_SLICE_2A_FAST_TRACK_QA_REVIEW.md).
- [WebResource proof](P0_SLICE_2A_WEBRESOURCE_CONCURRENCY_PROOF.md), [Workflow proof](P0_SLICE_2A_WORKFLOW_CONCURRENCY_PROOF.md), and [business runtime plan](P0_SLICE_2A_BUSINESS_RUNTIME_CRITICAL_PATH.md).

The prior session's temporary `capability-docs-check.py` was recovered as source/history, not as a remaining file. It was created outside the repository, amended to exclude synthetic `.invalid` addresses from its email-pattern warning, successfully self-tested and run, then explicitly deleted in that session. It defines documentation checks, not tools or input schemas. Its recorded final validation checked 217 links with zero errors and one known baseline fragment warning; this is historical validation, not a new run.

## GetResourceStrings browser routing (2026-11-12)

**Authentication-only routing: PASS; lifecycle: NOT RUN.** The Playwright classifier now admits only HTTPS `POST` XHR/non-navigation requests to the exact pinned organization path `/AppWebServices/MetadataService.asmx/GetResourceStrings`, without a query string, using `application/json; charset=utf-8` and a JSON object with exactly one bounded `resourceIds` string array. Malformed, oversized, extra-field, mutation-shaped, wrong-origin/path and other request variants remain blocked. Redirects from this endpoint to another origin are aborted. No generic `MetadataService` rule was added; the existing OpenID and business-operation classifications are unchanged.

Three independent owner-approved read-only browser runs each observed one matching request. All used the same sanitized shape (89 strings in `resourceIds`) and received HTTP 200 with `application/json; charset=utf-8`; each response was a JSON object of string values, with response keys and localized values omitted from diagnostics. None redirected. The historical two blocked events were not retained as individually identifiable request bodies, so these captures verify the current contract but do not claim byte-for-byte reconciliation of those earlier instances; any variant outside the allowlist remains blocked. All runs passed WhoAmI/organization identity, SingleUserDev proof v4 and the scoped Candidate baseline (zero rows); request safety passed with no unexpected blocked requests. The existing one-shot authorization remained unclaimed, journals were preserved, lifecycle invocation was false and Candidate/business mutations were zero. The elevated read-only path did not open Candidate Management, and these checks do not claim a Console lifecycle or broader platform-side-effect acceptance.

Focused `node --test .\tests\playwright\request-classification.test.cjs` passed 12 tests, including wrong origin/path, malformed and mutation-shaped bodies, redirects, unchanged OpenID handling, and continued blocking of unauthorized business operations. JavaScript syntax checks passed. No tenant configuration, deployment, role, Calendar, commit or push operation occurred. See the [auth-only runner guidance](../tests/README.md#authentication-only-verification).

The supplied HTTP 400 identifies `tools.211.custom.input_schema.properties`, but does not identify a tool name or offending key. Repository MCP registrations contain no inline input schemas, and no repository-owned definition explaining that entry was located. Exact Fusion attribution remains **unproven**; no Copilot internal file was changed, no custom tool was created, and the failing Fusion invocation was not retried. Standard Agent tools completed this recovery sequentially. The review acknowledgement is not engineering acceptance.

The Microsoft conditional-operation, solution-aware Flow authoring, unpublished-retrieval, PublishXml/schema, Outlook V2 and secure-data contracts were rechecked publicly. The prior identity-gated tenant observations below remain **point-in-time evidence, not refreshed tenant state**. No tenant or browser operation was needed or performed. The business plan now distinguishes a three-request happy-path/room-exclusion smoke from full runtime acceptance; fault and privacy gaps remain explicit. Offline revalidation passed 168 Availability Query static checks and eight mocked Console tests. The recovered checker ran in memory with positive/negative canaries: 228 links checked, zero errors and the same one pre-existing fragment warning. No checker file was restored. No source, frozen release, tenant configuration or release gate changed. `REAL_DATA_STILL_PROHIBITED`.

## P0 Slice 2A capability proof (2026-11-06)

**Identity gate resolved for the prior capability-pass reads:** independently retained PAC execution evidence was traced to the accepted DEV Option A owner authorization, then matched against the exact target, organization and caller in that pass. The earlier missing-pin limitation is superseded for those bounded reads; no private identifiers or credentials were added to the repository. Recovery did not reuse that gate to access the tenant.

| Capability | Prior capability-pass evidence and remaining boundary | Decision |
|---|---|---|
| Console current-layer conditional update | `webresource.IsOptimisticConcurrencyEnabled=true`; ordinary and `RetrieveUnpublishedMultiple()` GETs returned the exact HTML with equal opaque ETags and the unchanged historical hash. No distinct pending draft was observed, so protection against a racing unpublished-only edit remains unproven. | `WEBRESOURCE_CONDITIONAL_UPDATE_UNPROVEN` for the required draft-layer guarantee; ordinary-record exact-ETag support is established. |
| Publication exclusivity | Microsoft documents exact one-WebResource `PublishXml` scope, not an atomic edit-plus-publish lock. A designated-operator organizational freeze can provide operational control, but no actual freeze or other-publisher confirmations were obtained. | `PUBLICATION_EXCLUSIVITY_NOT_ESTABLISHED`; do not invent a platform lock or treat a proposed freeze as active. |
| Workflow/clientdata concurrency | `workflow.IsOptimisticConcurrencyEnabled=true`; exact existing `os_sr_avchk` returned an opaque ETag during that pass. Applicable Microsoft conditional-update and solution-aware authoring contracts establish exact-ETag support without a trial write. | Concurrency sub-capability **SUPPORTED**; no wildcard precondition or mutation test used. |
| Flow state/metadata preservation | That pass observed the exact Flow OFF (`0/1`), with approved owner and one exact Solution membership. Complete clientdata normalization/privacy-setting retention, connection preservation and cross-time installation identity are not established by those reads. | Overall `WORKFLOW_CLIENTDATA_CONDITIONAL_UPDATE_UNPROVEN`; the complete OFF/privacy-preserving update is not technically verified. |
| Synthetic runtime | A source-grounded matrix specifies exact outputs, mailbox/operator prerequisites, duplicate/Pending/ambiguous-write risks and safe fault-test limitations. All runtime scenarios remain unexecuted. | Not runtime-ready; synthetic mailbox, effective configuration, guard precedence, privacy and execution approvals remain external prerequisites. |

See the [WebResource proof and publication controls](P0_SLICE_2A_WEBRESOURCE_CONCURRENCY_PROOF.md), [Workflow proof and non-executing specification](P0_SLICE_2A_WORKFLOW_CONCURRENCY_PROOF.md), and [business runtime acceptance matrix](P0_SLICE_2A_BUSINESS_RUNTIME_CRITICAL_PATH.md). The shortest remaining technical evidence requests concern WebResource unpublished-version preconditions and the proposed Flow delta's service-side normalization/preservation; organizational freeze confirmations and the IT synthetic-mailbox/known-window packet are separate handoffs.

**Prior capability-pass operation ledger (not repeated during recovery):** eight explicit Dataverse GETs succeeded across the two capability workstreams, with zero application retries, redirects or mutation requests, plus two explicit-target PAC identity invocations and existing managed token acquisition whose internal traffic was not measured. No browser startup, Flow update/activation, publication, role/guard/configuration change, Candidate operation or Outlook call occurred. The business workstream passed 168 offline static checks and eight mocked Console tests; no source or tests changed. The previously documented release-source and frozen 191-versus-171 failures remain separate, unresolved release gates and were not rerun or bypassed.

Neither Stage A1 nor Stage B is declared technically ready. Official Stage A remains `P0_SLICE_2A_STAGE_A_LIVE_PREFLIGHT_DRIFT_DETECTED`; `BROWSER_NON_GET_EFFECT_UNDETERMINED` and the last observed disabled availability gate are not superseded by these non-browser reads. No write-capable deployment path, new generic preparation report, release change, commit or push was created.

## P0 Slice 2A fast-track offline preparation (2026-11-06)

**Classification:** `P0_SLICE_2A_FAST_TRACK_PREPARATION_BLOCKED`. The independent workstreams prepared the Console correction plan, assessed the conditional Flow-update method, and reviewed governance without changing tenant resources. The Console correction is not execution-ready: current/unpublished WebResource concurrency semantics and publication exclusion remain unproven. At this earlier checkpoint the conditional Flow method was unproven; the later capability proof above establishes its exact-ETag sub-capability, while the complete OFF/privacy-preserving update remains unproven. Each later operation needs its own approved scope.

The Console configuration and HTML were reproduced offline: the only proposed HTML change is the environment-script token from `39135f67e4c9` to `58e03dc262b7`. The official Stage A result below remains drift detected; preparation does not approve a correction or exception. Browser non-GET effects remain `BROWSER_NON_GET_EFFECT_UNDETERMINED`. The current caller matched across a fresh explicit-target PAC check and Dataverse `WhoAmI`, but could not be independently tied to the previously approved caller pin, so no project-resource reads were made in this assessment.

The targeted offline Console and Availability checks passed. The existing release-source and Production-readiness gates still fail, including the frozen 191-versus-171 source discrepancy; no release fingerprint or security privilege was changed. The Flow OFF state, roles, guards, configuration, and row counts below remain historical, not freshly verified by this preparation. See the [consolidated readiness report](P0_SLICE_2A_FAST_TRACK_EXECUTION_READINESS.md), [Console correction plan](P0_SLICE_2A_STAGE_A1_CONSOLE_CORRECTION_PLAN.md), [Flow update method assessment](P0_SLICE_2A_STAGE_B_FLOW_UPDATE_METHOD.md), and [independent QA review](P0_SLICE_2A_FAST_TRACK_QA_REVIEW.md).

## P0 Slice 2A Stage A live reconciliation (2026-11-06)

**Classification:** `P0_SLICE_2A_STAGE_A_LIVE_PREFLIGHT_DRIFT_DETECTED`; stop `STAGE_A_CONSOLE_ENVIRONMENT_CACHE_TOKEN_MISMATCH`. Final Console readback reconfirmed the exact DEV organization and found all six current/unpublished and authenticated normal-app served hashes equal to the current and historical published hashes. The earlier incomplete Console-layer evidence gap is resolved for those six resources.

The published and served HTML nevertheless uses the unconfigured source template's environment cache token rather than the bound configuration hash required by the generator. The mismatch was already present in the accepted checkpoint. The observed browser received the current configuration bytes, had `availabilityEnabled` absent and all eight availability controls disabled, so stale configuration was **not observed in that session**. The mismatch requires separate correction or exception approval; it is not accepted as nonblocking.

No Candidate business action was deliberately invoked, and no publication or tenant-resource write was intentionally dispatched. Normal app startup performed permitted Candidate-list reads and issued non-GET platform requests whose server-side effects were not established; zero overall tenant-side telemetry effects are not claimed. A browser snapshot was automatically offloaded to a temporary file and deleted unread. Stage B remains stopped. See the [Stage A live preflight report](P0_SLICE_2A_STAGE_A_LIVE_PREFLIGHT_REPORT.md) for the full hashes, response URLs, methods and limitations.

The preceding full read-only snapshot found the Flow OFF and structurally equal to the historical pre-hardening definition, 66 expected Solution members, unchanged roles and disabled guards, seven value-less definitions, unchanged aggregate business counts and zero Availability Query rows. Those time-sensitive checks were not repeated in the Console-only continuations. The earlier tenant-authentication-block claim was incorrect and remains superseded.

**Offline drift disposition recommendation (2026-11-06):** the official Stage A status remains `P0_SLICE_2A_STAGE_A_LIVE_PREFLIGHT_DRIFT_DETECTED`. Recommend `CONSOLE_TOKEN_CORRECTION_RECOMMENDED` / `P0_SLICE_2A_STAGE_A_CORRECTION_REQUIRED`: the historical HTML PATCH added the Availability panel and script reference without regenerating its environment token. The minimal proposed correction is target-generated HTML with only that token changed; no correction or exception is approved. Browser startup's non-GET effects remain `BROWSER_NON_GET_EFFECT_UNDETERMINED`; three endpoint names were captured, but request semantics and persistence were not established. This uncertainty does not independently block a Flow-only update, but Stage B remains blocked pending separate drift disposition and a demonstrated supported conditional single-Flow update method. No new tenant reads or intentional writes were made for this review. See the [Stage A drift disposition](P0_SLICE_2A_STAGE_A_DRIFT_DISPOSITION.md).

## P0 Slice 2A offline Flow hardening (2026-11-06)

**Local source classification:** `P0_SLICE_2A_OFFLINE_FLOW_HARDENING_COMPLETE`. This covers local source and offline regression checks only. The deployed VN LMV IT Flow remains unchanged and OFF; local changes have not been synchronized or redeployed.

Action-level secure inputs/outputs were added to each local Flow path that handles reference snapshots, Outlook response data, attendee observations, or availability slots. Recursive static tests guard nested actions. Microsoft guidance documents secure action settings, but whether every action type retains them through solution import and run history is `RUNTIME_VERIFICATION_REQUIRED`; no claim of effective run-history suppression is made.

The Number `Float` parameter conversion, `sort()`/`union()` ordering and array `string()` serialization remain unchanged pending bounded synthetic runtime verification. Availability has not been run, and the synthetic mailbox prerequisite remains missing. See the [offline hardening and first-runtime matrix](P0_SLICE_2A_DEV_PROVISIONING_REPORT.md#offline-flow-hardening-and-pre-activation-verification-2026-11-06).

The separate [pre-activation readiness report and controlled execution plan](P0_SLICE_2A_PRE_ACTIVATION_READINESS.md) remains `P0_SLICE_2A_PRE_ACTIVATION_PLAN_BLOCKED`. Its original assessment lacked a live Flow read; the later Stage A report now records that read and the remaining coverage gaps. Configuration values and synthetic mailbox evidence are absent, and guard execution order is unspecified. This planning status does not change the reported DEV or local source classifications.

## P0 Slice 2A runtime wiring deployed, feature off (2026-11-05)

**Status:** `P0_SLICE_2A_RUNTIME_WIRING_DEPLOYED_FEATURE_OFF`. This covers DEV wiring only. Nothing has been executed, and there is no runtime, security or Production acceptance. Identity remains `DEV_FUNCTIONAL_IDENTITY_ELEVATED_NOT_SECURITY_ACCEPTANCE`.

In VN LMV IT, seven one-shot writes were made, with 0 retries:
- The `os_sr_avqg_pkg` guard package (`os_sr_avqg.ProtectAvailabilityQuery`) was deployed with **zero steps**.
- Two connection references were created and bound to the approved existing `Connected` DEV-owner connections: `os_sr_avchk_outlook_cr` and `os_sr_avchk_dataverse_cr`.
- The Flow `os_sr_avchk` was created **OFF**, with 0 runs.
- The Console availability panel HTML and `candidate-console-availability.js` were deployed, and **only those two** WebResources were published.

Results:
- Effective state is `availabilityEnabled = false`, because the environment resource is unchanged.
- Solution membership went from 60 to 66.
- The BSO role (65), the Availability Integration role (4, unassigned) and the Reference Admin role are unchanged.
- Candidate Core is unchanged, and all 50 legacy guards remain disabled.
- The seven definitions still have no values.
- There are zero `os_sr_avq` rows, and business counts are unchanged.

The Flow is untested. Guard steps, definition values and Flow activation all still need a separate authorization.

**Remaining blocker:** `SLICE_2A_SYNTHETIC_MAILBOX_PREREQUISITE_MISSING`.

See the [DEV provisioning report](P0_SLICE_2A_DEV_PROVISIONING_REPORT.md).

## P0 Slice 2A infrastructure provisioned in DEV (2026-11-05)

**Status:** `P0_SLICE_2A_INFRASTRUCTURE_PROVISIONED`. This covers provider-independent DEV infrastructure only. Runtime, provider, guard deployment and Production remain unaccepted.

After the integration-role stop recorded below, the Technical Lead separately authorized removing the four SharePoint defaults and completing the run. The first removal payload (`PrivilegeId`) was rejected with HTTP 400 before execution, and GET proved no change; it was not retried. A separately authorized corrected payload (`Privilege` reference) then removed exactly those four defaults. The run created seven value-less definitions:

- `os_sr_avq_bhrs`
- `os_sr_avq_durs`
- `os_sr_avq_lead`
- `os_sr_avq_hzn`
- `os_sr_avq_exp`
- `os_sr_avq_dom`
- `os_sr_avq_maxc`

It then ran a single `os_sr_avq` entity PublishXml.

Fresh GET and unmanaged export reconciliation found:

- complete schema with both relationships, with 15 children exported via the Include-Subcomponents root;
- **60** Solution memberships: 52 retained, plus the role root and seven definition roots;
- BSO **65** entries: canonical 60 plus the exact five-entry delta;
- the integration role has **exactly four** Global entries and is unassigned;
- Reference Admin, Core, the 50 disabled guards and Console hashes are unchanged;
- availability is disabled;
- zero query rows;
- unchanged business counts.

Writes:

- overall continuation: 16 acknowledged writes, 1 rejected request and 0 retries;
- this completion: 12 acknowledged writes.

No provider, Flow, connection, guard deployment, Console publication, Candidate operation, commit or push occurred. See the [execution report](P0_SLICE_2A_DEV_PROVISIONING_REPORT.md).

## Superseded checkpoint: P0 Slice 2A continuation integration-role stop (2026-11-05)

**Status at that point (superseded above):** `P0_SLICE_2A_CONTINUATION_STOP:EXACT_FOUR_INTEGRATION_PRIVILEGES`. Technical Lead accepted the prior partial schema and confirmed its membership stop was a false negative. The new [shared validator](../scripts/BsoRsSolutionMembership.psm1) accepts explicit child membership or exact metadata + owning entity root behavior 0 + exact unmanaged export evidence, without weakening shell/exclusion roots. Offline regression passed 19 membership checks and 122 Slice 2A static checks. `maxc` / Maximum Candidates is approved, with the offline 1-200 bound.

Fresh independent preflight verified exact VN LMV IT/unmanaged Solution, all accepted 52 memberships/original 51, the exact partial schema, canonical BSO 60, absent integration role/seven variables, unchanged Core/reference/guards/Console and zero query rows. Fresh export validated 13 inherited children. The continuation created only the missing optional Location lookup/relationship; complete metadata and new export validated all 15 schema children. BSO then received exactly Availability Query Create/Read/Append User plus previously absent TA/Location AppendTo Organization, yielding an exact **65-entry** map.

The unassigned integration role was created, followed by one acknowledged exact-four `ReplacePrivilegesRole`. GET still returned **eight** entries: the requested four plus Global `prvCreateSharePointData`, `prvReadSharePointData`, `prvReadSharePointDocument`, `prvWriteSharePointData`. These defaults are not accepted minimum requirements. Execution stopped without removing them, retrying or continuing. The role has zero user/team assignments and must remain unassigned. **All seven definitions and publication remain unexecuted.**

Continuation writes **4**, retries **0**, publication **0**. Final Solution count **53** retains all original/partial memberships plus the role root automatically included on creation. Final actual export validates schema inclusion and matches all three complete role maps. Core/reference/50-disabled-guard/Console topology is preserved; availability remains disabled; query rows zero; business counts **47/64/163/45/183**, with zero rows modified in the bounded window. No provider, guard deployment, business operation, commit or push occurred. See the [complete execution report](P0_SLICE_2A_DEV_PROVISIONING_REPORT.md). Frozen release artifacts/manifests remain unchanged; infrastructure completion/runtime acceptance is not claimed.

## Historical concurrent report: P0 Slice 2A bounded DEV provisioning stop (2026-11-05)

**Evidence qualification:** This report and its related documentation appeared concurrently after the offline refactor began. The reported partial schema and reconciliation stop below have **not** been independently verified in this offline session. Preserve the report and require separate verification and explicit authorization before any continuation or repair.

**Reported status:** `P0_SLICE_2A_RECONCILIATION_FAILED:MEMBERSHIP:10`. The report describes owner authorization for provider-independent infrastructure in exact VN LMV IT / unmanaged `os_sr_bso_rs_support`, superseding the earlier no-provisioning boundary only for that bounded operation. It reports that fresh preflight matched accepted Slice 1 topology, canonical roles, unassigned Reference Admin, Candidate Core and 50 disabled guards, with no partial Slice 2A components at entry.

The report states that three requests were acknowledged: table/nonlookup-field creation, required TA lookup/`os_sr_ta_avq` creation, and a type-10 relationship `AddSolutionComponent`. The next GET did not satisfy the exact explicit-membership-row assertion, so execution stopped with **zero retries and no repair or continuation**. Its final readback reports 52 memberships (original 51 plus the `os_sr_avq` entity root including subcomponents) and the unmanaged export including the TA relationship. This describes an explicit-row assertion problem, not proven absence of export membership. Location lookup/relationship, BSO delta, integration role, and all six variable definitions are reported **not created/applied**. Publication calls are reported **zero**.

The report states that read-only final reconciliation matched complete unchanged BSO/Reference Admin maps, unassigned Reference Admin, package/API/input/output/guard topology, all 50 disabled guards and all five published Console hashes. It reports Candidate/Call/History/Interview/Receipt counts of **47/64/163/45/183**, zero rows modified in the bounded window, zero Availability Query rows, and an effectively disabled availability feature with no deployed panel. Any partial state requires separate verification and explicit reviewed continuation/migration authorization; do not rerun an absent-only provisioner or silently repair.

Owner dispositions are `SLICE_2A_OUTLOOK_CONNECTOR_DEV_PATH_FEASIBLE`, `SLICE_2A_DEV_IDENTITY_OPTION_A_APPROVED`, `SLICE_2A_SYNTHETIC_MAILBOX_PREREQUISITE_MISSING`, and `SLICE_2A_CUSTOM_GRAPH_PATH_ABANDONED`. The report states that no provider components, runtime acceptance, commit or push occurred, Slice 1 was unchanged, and frozen release artifacts/manifests remained unchanged. See the [bounded provisioning stop report](P0_SLICE_2A_DEV_PROVISIONING_REPORT.md) for its schema, write ledger, membership evidence and unexecuted scope.

## P0 Slice 2A Outlook offline source (2026-11-05)

**Owner-supplied approved state:** `SLICE_2A_OUTLOOK_CONNECTOR_PREFLIGHT_ACCEPTED`, `SLICE_2A_OUTLOOK_CONNECTOR_DEV_PATH_FEASIBLE`, `SLICE_2A_DEV_IDENTITY_OPTION_A_APPROVED`, `SLICE_2A_CUSTOM_GRAPH_PATH_ABANDONED`, and `SLICE_2A_SYNTHETIC_MAILBOX_PREREQUISITE_MISSING`. These classifications are accepted as supplied; no tenant preflight or Outlook action was executed during the offline refactor.

At this 2026-11-05 checkpoint, the proposed provider was Office 365 Outlook `Find meeting times (V2)`: required TA, Onsite-only resource room, requested duration and UTC window, bounded configured candidate count, string `"100"` minimum attendee percentage, optional organizer, and `Work` activity domain. The [then-current Flow contract](../solutions/AvailabilityQuery/availability-flow.contract.json) and [Outlook adapter](../solutions/AvailabilityQuery/OutlookMeetingTimesAdapter.cs) documented that historical path. The old custom Graph connector, app/consent dependency and availability-block path were not active at that checkpoint. The later owner decision `85538427c187fcc49b544692be5296ade985be2b` superseded the provider choice with Microsoft Graph `getSchedule`; see the current source-only qualification above. Neither historical nor current local source establishes Production deployment or runtime acceptance.

At this 2026-11-05 DEV checkpoint, the configured requester was described as a separate BSO test identity. The owner's 2026-12-02 confirmation supersedes that business label and designates the same configured requester as the permanent official BSO; the distinct DEV owner remains the Dataverse result writer and Outlook connection owner. The guard keeps creator/writer and calling/initiating identity checks. **`DEV_FUNCTIONAL_IDENTITY_ELEVATED_NOT_SECURITY_ACCEPTANCE`**; runtime connection identity and handoff remain unverified. Reference IDs, active state and normalized addresses remain in Flow memory only; drift before any terminal write gives `REFERENCE_CHANGED` and `[]`. No Candidate/Core path, Interview Schedule, provider payload field or availability schema change was introduced. The Console remains display-only.

Canonical environment values -> renderer -> identical guard configuration remains in force. At this offline checkpoint, the new bounded `os_sr_avq_maxc` definition was proposed pending technical-name approval; its later approval and unexecuted provisioning are recorded in the continuation entry above. The existing six settings, 15-minute interval, `SE Asia Standard Time`, conservative 61-day safety cap, and strict Dataverse UTC stop gate remain. A different valid first-live provider timezone requires **STOP, no retry and no broadened conversion**; capture only sanitized shape/timezone evidence for a bounded correction.

**Offline result:** `P0_SLICE_2A_OUTLOOK_OFFLINE_REFACTOR_COMPLETE`. Validation passed: 515 Availability Query SDK assertions, 122 Slice 2A static checks, 78 Candidate Console static checks, 21 Console configuration checks, 20 Console behavior tests, and syntax checks for seven JavaScript files. These checks use synthetic data and do not establish tenant, connector, Flow or security acceptance.

In this offline session, no tenant write, Outlook execution, connection/Flow creation, schema provisioning, role change, publication, Candidate operation, commit, or push was performed. The confirmed external blocker is `SLICE_2A_SYNTHETIC_MAILBOX_PREREQUISITE_MISSING`; the concurrent report additionally describes `P0_SLICE_2A_RECONCILIATION_FAILED:MEMBERSHIP:10`, unverified here. This offline work does not establish live or security acceptance, change Slice 1, or alter the frozen release.

## Historical P0 Slice 2A preprovisioning hardening (2026-11-05) — `SUPERSEDED_BY_OUTLOOK_CONNECTOR_ARCHITECTURE`

Historical preprovisioning checkpoint; its no-provisioning/absence statements predate the separate, unverified concurrent partial-operation report above.

**Status:** `P0_SLICE_2A_OFFLINE_IMPLEMENTATION_ACCEPTED`; `P0_SLICE_2A_PREPROVISIONING_HARDENING_COMPLETE`; `P0_SLICE_2A_PROVISIONING_NOT_AUTHORIZED`. The two owner-requested hardening items are implemented in offline source/tests only. All external prerequisites below remain unresolved; nothing is provisioned, deployed or runtime accepted. `P0_SLICE_1_LIVE_FUNCTIONALLY_ACCEPTED` and the independent manual workflow remain unchanged.

- **Reference drift:** [ReferenceDriftPolicy](../solutions/AvailabilityQuery/ReferenceDriftPolicy.cs) and the [Flow contract](../solutions/AvailabilityQuery/availability-flow.contract.json) require in-memory ID/state/normalized-address capture before Graph and re-read immediately before every terminal write. Changed or unreadable required TA/Location yields Failed / `REFERENCE_CHANGED` / `[]` slots; display-name-only changes are ignored. The safe guard/Console categories are wired. No mailbox snapshot or raw Graph payload is persisted; no Candidate/Core mutation path is introduced.
- **Canonical binding:** approved environment-specific values -> [AvailabilityConfigurationRenderer.Render](../solutions/AvailabilityQuery/AvailabilityConfigurationRenderer.cs) -> identical unsecure configuration on both guard steps. No hand-maintained duplicate values. Required/duplicate/unknown-setting validation is fail closed, including the real parser's formerly ignored unknown keys. The renderer verifies parsed identity, scalar values, lists and business hours equal source semantics. No actual environment values, identity GUID, credentials or rendered environment output are committed.
- **DateTime runtime stop gate:** strict UTC validation is unchanged. If the first synthetic availability create sends explicit UTC (`...Z`) but fails only because bound `DateTime.Kind` is not UTC: **STOP; no retry; no automatic normalization; localize the actual Dataverse transport representation first.** See [Integration Design](INTEGRATION_DESIGN.md#offline-source-status-and-preflight-gates).

**Validation:** Availability Query SDK 264 assertions (+185), static checks 61 (+14), Candidate Console static 78 and configuration 21; JavaScript syntax and diff whitespace checks passed. Coverage includes TA email/inactive drift, Onsite room email/Location inactive drift, unreadable/changed IDs, all terminal outcomes, unrelated display-name changes, pure operational-only completion, deterministic rendering, exact real-parser round trips, duplicate/unknown/credential-setting rejection, and strict UTC rejection. Tests use synthetic identities/addresses and make no live requests. No tenant operation, Graph call, provisioning, commit or push occurred during this hardening task.

## Historical P0 Slice 2A offline source implementation (2026-11-05) — `SUPERSEDED_BY_OUTLOOK_CONNECTOR_ARCHITECTURE`

**Status:** `P0_SLICE_2A_OFFLINE_IMPLEMENTATION_COMPLETE`; `P0_SLICE_2A_PREFLIGHT_COMPLETE`; `P0_SLICE_2A_IMPLEMENTATION_BLOCKED_PREREQUISITES`; `AVAILABILITY_QUERY_RETENTION_30_DAYS_APPROVED`; `SLICE_2A_DATAVERSE_INTEGRATION_APPLICATION_USER_APPROVED`; `P0_SLICE_2A_TECHNICAL_NAMES_APPROVED`. D1–D8 and the Slice 2A architecture baseline are approved with the technical-lead modifications in [Product Decisions](PRODUCT_DECISIONS.md#p0-slice-2-calendar-integration-proposed--architecture-approved).

**Scope is offline source only.** Added a proposed Availability Query schema contract, isolated `os_sr_avqg_pkg` guard/calculator project, source contracts for one-operation Graph connector, Flow, environment variables, role delta and retention, Console display-only panel, and offline tests. None of those components is included in the live or frozen managed 1.0.0.1 artifact. They are not provisioned, deployed, or runtime accepted. The previously authorized read-only preflight was the only tenant access; no tenant write, connector, Flow, connection, environment variable, Entra app, consent, mailbox, schema, role, query row, or publication occurred during this offline source work. No commit or push was performed.

The panel is disabled unless an environment-specific flag explicitly enables it; it never calls Candidate Core, reads a Candidate, reads/writes `os_sr_intv`, creates Status History or Operation Receipt, or invokes `MarkRound1Scheduled`. Existing Slice 1 manual scheduling remains unchanged and independent. `P0_SLICE_1_LIVE_FUNCTIONALLY_ACCEPTED` is unchanged.

The preflight remains blocked on external Entra/app and consent-policy verification, a suitable licensed scheduling mailbox and CA/MFA compatibility, synthetic TA/room test mailboxes with controlled room booking, and premium-flow licensing. The preflight classified the shared classic DLP group for Dataverse and the Graph custom connector as compatible, but Dataverse action/endpoint filtering remains unverified. Existing `[DEV]` TA/Location rows contain `.invalid` mailbox addresses and are not usable. The approved Dataverse application-user identity remains unselected/unprovisioned. No tenant-specific identity/configuration values are stored in the repository.

The 30-day retention policy is approved; the cleanup job is only a bounded offline design and must receive separate deployment/run authorization. D1–D8 status, role boundaries and remaining prerequisites are in [Product Decisions](PRODUCT_DECISIONS.md#p0-slice-2-calendar-integration-proposed--architecture-approved); technical source status is in [Integration Design](INTEGRATION_DESIGN.md#p0-slice-2-calendar-availability-and-booking-proposed--architecture-approved) and [Data Model](DATA_MODEL.md#p0-slice-2-calendar-extensions-proposed--architecture-approved-offline-source-only).

**Offline validation:** `dotnet run --project .\tests\AvailabilityQuerySdk\AvailabilityQuerySdk.Tests.csproj` passed 79 assertions; `pwsh -NoLogo -NoProfile -File .\tests\AvailabilityQuery.Tests.ps1` passed 47 checks; Candidate Console static and configuration suites passed 78 and 21 checks respectively; `node --check` passed for the new availability panel script. No live availability query or runtime acceptance was performed.

## Historical initial P0 Slice 2 calendar proposal state (2026-11-05) — `SUPERSEDED_BY_OUTLOOK_CONNECTOR_ARCHITECTURE`

The following is the historical state before D1–D8 approval and the read-only preflight. It is superseded by the current top entry above.

**Status at that time:** `P0_SLICE_2_PROPOSAL_DOCUMENTED`, `P0_SLICE_2_DECISIONS_PENDING_D1_D8`, `P0_SLICE_2A_PREFLIGHT_DRAFT_READY_NOT_AUTHORIZED`. Owner-approved at architecture level: `P0_SLICE_2A_DISPLAY_ONLY_AVAILABILITY_ARCHITECTURE_APPROVED`, `P0_SLICE_2A_CANDIDATE_STATE_INDEPENDENT`, `P0_SLICE_2A_NO_CANDIDATE_CORE_MUTATION`, `P0_SLICE_2A_NO_INTERVIEW_SCHEDULE_MUTATION`, `P0_SLICE_2A_PROPOSAL_DOCUMENTATION_AUTHORIZED`.

All Slice 2 material is **PROPOSED / ARCHITECTURE APPROVED**. It is not implemented, deployed, or runtime accepted. Scheduling remains Dataverse/manual only; no Outlook, Teams, calendar, Graph, flow, custom connector, connection reference, environment variable, or app registration exists for this project. `P0_SLICE_1_LIVE_FUNCTIONALLY_ACCEPTED` is unchanged, and the Slice 1 manual workflow is not connected to Slice 2A. No manual/external scheduling switch was added; that decision belongs to Slice 2B.

Documented in [Integration Design](INTEGRATION_DESIGN.md#p0-slice-2-calendar-availability-and-booking-proposed--architecture-approved) (trusted boundary, capability basis, modes, availability algorithm, 2A write boundary, 2A acceptance contract, per-phase Candidate-state effects, 2B+ summary and failure matrix), [Data Model](DATA_MODEL.md#p0-slice-2-calendar-extensions-proposed--architecture-approved-offline-source-only) (proposed `os_sr_avq` and `os_sr_intv` additions, not provisioned), and [Product Decisions](PRODUCT_DECISIONS.md#p0-slice-2-calendar-integration-proposed--architecture-approved) (D1–D8, all `PENDING OWNER/TECHNICAL LEAD`).

**Execution boundary:** documentation only. No tenant connection, schema change, flow, connector, connection reference, environment variable, web-resource change, publication, live availability query, commit, or push occurred. The Slice 2A preflight is a draft and is not authorized for execution.

## Normal srapp Candidate Console entrypoint accepted without tenant writes (2026-11-05)

**Status:** `NORMAL_SRAPP_CONSOLE_CACHE_ACCEPTED`, `CANDIDATE_CONSOLE_NORMAL_ENTRYPOINT_ACCEPTED`, `P0_SLICE_1_LIVE_FUNCTIONALLY_ACCEPTED`. This closes the normal-entrypoint gate in the preceding RecordCall/workflow acceptance checkpoint below; it does not reopen Candidate Core or establish clean-BSO or Production acceptance. `CLEAN_BSO_ACCEPTANCE_DEFERRED`, `P0_SOURCE_AHEAD_OF_FROZEN_RELEASE_ARTIFACT`, `BUSINESS_MVP_READY_FOR_PRODUCTION_FALSE`, `REAL_DATA_STILL_PROHIBITED`.

**Read-only diagnosis and classification:** `SRAPP_STALE_RESOURCE_NOT_REPRODUCED_NORMAL_ENTRYPOINT_CURRENT`. Fresh PAC identity and browser global context agreed on owner-approved VN LMV IT and exact `srapp`. Normal Candidate Management navigation already served the accepted resources on the first observation. The earlier stale response was not reproduced, and its historical root cause remains unproven; no browser-only, stale-publication, or platform-cache defect is asserted.

The published and current/unpublished Site Map both reference `subarea_bso_candidate_management` with `Url="$webresource:os_/bso/candidate-console.html"` and no authored version/query token. AppModule `appgraph`, `appmodulexmlmanaged`, and `configxml` were empty on the published read; navigation resolves through its associated `srapp` Site Map. The app's own `webResourceId` resolves to the platform default app icon, not the Candidate Console.

The browser wrapper used `pagetype=webresource&webresourceName=os_%2Fbso%2Fcandidate-console.html`. The platform's `getWebResourceUrl('os_/bso/candidate-console.html')` returned the exact iframe path:

```text
/%7b639294395670000177%7d/webresources/os_/bso/candidate-console.html
```

Its script request was:

```text
/%7b639294395670000177%7d/webresources/os_/bso/candidate-console.js?v=cb26a8d5a859
```

The HTML contains the relative `candidate-console.js?v=cb26a8d5a859` reference; the browser resolves it under the platform-generated versioned directory. The directory token decodes as .NET UTC ticks `2026-11-05T01:39:27.0000177Z`, consistent with the resource records' `ModifiedOn=2026-11-05T01:39:27Z`. This establishes the observed URL construction, not the cause of the earlier stale response.

**Exact SHA-256 reconciliation:**

| Layer | HTML | JavaScript |
| --- | --- | --- |
| Authored source / accepted source | `b922522c7c818ae28b30814bd6adafadb260759f437b5f3a149e117d92d95fba` | `cb26a8d5a859e9a72b27e25ee8220a4ad5704d4473dd37af0ee7b69ec0d55e53` |
| Current (`RetrieveUnpublishedMultiple`) | Same accepted HTML hash | Same accepted JS hash |
| Published definition | Same accepted HTML hash | Same accepted JS hash |
| Normal-wrapper effective response body | Same accepted HTML hash | Same accepted JS hash |
| Direct unversioned effective response body | Same accepted HTML hash | Same accepted JS hash |

Both definition paths returned `componentstate=0`. Browser response-body lengths were 16,483 / 119,245 bytes, HTTP 200. Normal-wrapper responses reported `fromServiceWorker=true`; read-only inspection of the platform `WebResources` CacheStorage found these exact versioned HTML/JS URLs with the same accepted hashes. Response headers included `Cache-Control: public`, with expiry in November 2027. The presence of caching is not evidence that these bytes are stale. Direct unversioned comparison used GET fetches only; neither acceptance iframe was manually redirected.

**No-write resolution and fresh-path acceptance:** Normal app reopen/navigation and full reload sufficed. A genuinely new browser tab was opened using only `main.aspx?appid=<exact srapp app id>`; the owner completed its sign-in manually. Candidate Management loaded through normal app navigation/default navigation. A subsequent normal-wrapper reload captured and hashed the actual HTML and JS responses above. A navigation-away/back observation reused an iframe and did not yield a complete response pair within the observation timeout; acceptance uses the successful reload response capture, not a substituted fetch. No cache disabling, cache clearing, service-worker unregister, token replacement, publication, or tenant correction was needed.

Candidate Management rendered correctly. Existing synthetic `CAND-00001066` was searched and opened using **Open**, without editing or invoking a business action. Its details showed **Round 1 Scheduled**. Scheduling showed one Round 1 **ACTIVE / SCHEDULED** row, `[DEV]` interviewer/location, Pending result, and **6 November 2026 10:00-11:00** in the browser's displayed local time. No Candidate, TA, or Location mutation occurred.

**Final GET-only topology reconciliation:** Package baseline remains `2026-11-05T05:54:24Z`, version `1.0.0`; 21 API inputs / five outputs / one `ProfileFieldMask`; all 50 legacy guards disabled, zero active. The complete 51-member Solution identity/behavior set matched current authored roots plus the package-backed generated assembly, API/input/output/package memberships, and existing app child. Its sorted `type|objectid|rootcomponentbehavior` fingerprint was `1e95db71bcc4e6145afd0325cd4717d7c9b4e97109ca29f2978455bf676db733`. All 13 app component identities matched authored source. App role associations matched after resolving exported built-in role-template IDs to live role instances; no app/Solution membership drift was found. BSO's 60 privilege/depth entries and Reference Admin's 20 matched canonical role XML exactly. Reference Admin remained unassigned to users and teams. No role/security change occurred.

**Git and execution boundary:** The supplied checkpoint correctly identifies `d4c68be` as containing the RecordCall product correction, but its statement that updated regression tests/docs remain uncommitted was superseded before this investigation: actual starting HEAD was `d435166`, whose existing commit contains those updates, and the worktree was clean. Neither commit nor the tests were changed. This investigation changes documentation only; tenant writes, publication, Candidate business calls, package/release rebuilds, automatic retries, commits and pushes were all zero. Frozen release artifacts, pins/manifests and Solution version `1.0.0.1` remain unchanged.

## RecordCall clock-skew tolerance deployed; Slice 1 workflow and reference administration accepted in DEV (2026-11-05)

**Status:** `RECORD_CALL_CLOCK_SKEW_TOLERANCE_IMPLEMENTED`, `RECORD_CALL_RUNTIME_ACCEPTED`, `P0_SLICE1_CANDIDATE_CORE_REGRESSION_ACCEPTED` (RecordCall → ProceedToScheduling → MarkRound1Scheduled), `TA_ADMINISTRATION_PERSISTENCE_ACCEPTED`, `LOCATION_ADMINISTRATION_PERSISTENCE_ACCEPTED`, `REFERENCE_POLICY_RUNTIME_ACCEPTED`. `P0_SLICE_1_LIVE_FUNCTIONALLY_ACCEPTED` is **not** claimed: normal `srapp` wrapper loading of current Console resources remains a separate open gate.

**Product correction (owner-approved Design B):** The RecordCall future-time rule in [Operation.cs](../solutions/CandidateCore/Operation.cs) now uses the named `MaxRecordCallFutureClockSkew = 5 seconds`. `ContactedAt` with `Kind != Utc` is rejected as `INVALID_CONTACT_TIME`; values up to `utcNow + 5 s` inclusive are accepted; later values are rejected. The submitted value is never clamped or replaced. It is persisted and fingerprinted exactly, and neither `utcNow` nor the tolerance enters the fingerprint. Local/Unspecified Kinds are not normalized. No past-time limit was added. API metadata, Console payload, CallOutcome, ExpectedStatus, Notes, ProfileFieldMask, transitions, mutation matrix, Receipt semantics, fingerprint version and schema are unchanged. The `Operation.cs` change is in HEAD `d4c68be`, which was committed outside this session together with the previous zero-tolerance tests. The updated domain and SDK tests below remain uncommitted working-tree changes.

**Offline validation:**
- The domain harness passed 253 assertions. Accepted: past, now, +1 tick, +82 ms, +160 ms, +4.999 s and exactly +5 s. Rejected: +5 s +1 tick, +6 s, Local and Unspecified. The same fingerprint is produced at different `utcNow` values; the same CorrelationId with the same ContactedAt replays with no writes; a different ContactedAt returns `CORRELATION_CONFLICT`.
- The SDK harness passed 500 assertions. Local and Unspecified are rejected without a service call. Within-tolerance and exact +5 s values persist unchanged; +30 s is rejected before any service call. A saturated 21-input RecordCall ignores platform-default profile/schedule inputs; its replay returns DuplicateReplay with no writes, and a different ContactedAt returns a conflict.
- Phase 3C Receipt 27, Phase 3C deployment 31, Phase 3D runtime 34, R4/R4B/R4L/R4M package 12/29/14/13, Phase 5A runtime/API/security 19/9/27, Phase 5B 12, package updater 36, ReleaseSource 33 and canonical-source fingerprint 14 all passed.
- PowerShell parsing and `git diff --check` passed.
- JSON parsing passed for all 101 tracked and untracked `*.json` files using both `ConvertFrom-Json -AsHashtable` and Python's `json`; there were 0 errors.
  - The first run used plain `ConvertFrom-Json` and reported one error in the unmodified third-party lockfile `.agents/skills/archify/package-lock.json`. That parser does not accept the valid empty-string key that npm uses for the root package. The lockfile itself is valid JSON, and this change did not touch it.
- `BsoRsProductionReadiness.Tests.ps1` still fails only on the frozen canonical-source/root-component fingerprints. This is a known release-baseline issue and was not repaired.

**Package and DEV deployment:** The package was built out-of-tree from clean packaged sources at HEAD `d4c68be6b2f2792595a3976b1a168041b34b4d58`:
- `Operation.cs` `e40ab51f…`, `DataversePlugin.cs` `ca6a7593…`.
- `os_sr_cact_pkg` 1.0.0, package SHA-256 `b1b21d35…6776`, embedded DLL SHA-256 `88726f76…a527`.
- Assembly `os_sr_cact, Version=1.0.0.0, PublicKeyToken=null`, unsigned.

The pre-update ModifiedOn matched baseline `03:23:56Z`. One existing-package update in VN LMV IT reported PAC success with one dispatch and zero retries. There were no Console, publication, API metadata, role, guard or membership writes. GET-only reconciliation confirmed:
- package/assembly/handler/API linkage, 21 inputs / five outputs and one ProfileFieldMask;
- 51 Solution memberships and all 50 legacy guards disabled;
- canonical roles unchanged and Reference Admin unassigned.

The new operation-linked baseline is ModifiedOn `2026-11-05T05:54:24Z`. The wrapper's final baseline write stopped on its existing-provenance guard, without dispatch; the baseline was then written manually with chained provenance. Server package bytes remain unreadable, and byte equality is not claimed.

**Runtime acceptance (owner identity, synthetic Candidate CAND-00001066, normal Console path):** The unversioned Console frame served the accepted `candidate-console.js` `cb26a8d5…`. Each request was intercepted, structure-checked, forwarded exactly once, and followed by a GET-only snapshot.
- **RecordCall:** the request contained exactly six keys, with Console-generated `ContactedAt=2026-11-05T05:57:36.058Z` (not altered). It returned HTTP 200 `Applied`, Need Call → Candidate Answered, with +1 Call Log (`ContactedAt` persisted), +1 Status History and +1 Receipt. Profile, Assigned TA and owner were unchanged, and no Schedule was created.
- **ProceedToScheduling:** returned HTTP 200 `Applied`, Answered → Waiting Manual Scheduling, with +1 Status History and +1 Receipt.
- **MarkRound1Scheduled:** used `[DEV]` TA and Location with a future one-hour slot. It returned HTTP 200 `Applied`, moving to Round 1 Scheduled with one Interview Schedule (Scheduled, the exact TA/Location/start/end), +1 Status History and +1 Receipt.

A full page reload and readback showed Round 1 Scheduled, with the schedule row ACTIVE / SCHEDULED. The final totals were seven Receipts, one Call, three Status History rows and one Schedule.

**Reference administration and policy (synthetic only):** The `srapp` model-driven forms were used to create:
- `[DEV] Admin Acceptance TA 20261105` with an `.invalid` email;
- `[DEV] Admin Acceptance Location 20261105` with an `.invalid` room email and details;
- one non-`[DEV]` `[SYNTHETIC-E2E] Policy Exclusion TA 20261105`.

GET readback confirmed every field persisted. In synthetic mode, the Console listed both new `[DEV]` references in the Create, Edit and Scheduling selectors, and excluded the non-`[DEV]` TA from every selector. The exclusion TA was then deactivated through the form; readback shows it Inactive. The existing `[DEV]` TA and Location were not modified. Reference Admin remains unassigned, and these writes used the owner development identity.

**Open gates:** Normal `srapp` wrapper loading of current Console resources (the stale versioned-path cache) must be accepted before `P0_SLICE_1_LIVE_FUNCTIONALLY_ACCEPTED`. Clean-BSO acceptance remains deferred. Frozen `cf701740…`/`dbf60872…`, release manifests, ProductionReadiness pins and Solution version `1.0.0.1` are unchanged. No managed rebuild, Production deployment or publication occurred. `P0_SOURCE_AHEAD_OF_FROZEN_RELEASE_ARTIFACT`, `BUSINESS_MVP_READY_FOR_PRODUCTION_FALSE`, `REAL_DATA_STILL_PROHIBITED`.

## Guid.Empty clear package deployed; profile clear/restore accepted; RecordCall stage unresolved (2026-11-05)

**Status:** `GUID_CLEAR_PACKAGE_UPDATE_ACCEPTED`, `POST_GUID_CLEAR_PACKAGE_BASELINE_ESTABLISHED`, `OPTIONAL_PROFILE_MASKED_OMISSION_RUNTIME_ACCEPTED`, `ASSIGNED_TA_CLEAR_RUNTIME_ACCEPTED`, `ASSIGNED_TA_SET_AFTER_CLEAR_RUNTIME_ACCEPTED`, `CANDIDATE_PROFILE_MAINTENANCE_RUNTIME_ACCEPTED`. Workflow regression stopped at `RECORD_CALL_RUNTIME_FAILED_ACCEPTANCE_STOPPED`. `P0_SLICE1_CANDIDATE_CORE_REGRESSION_ACCEPTED`, TA/Location administration acceptance, and `P0_SLICE_1_LIVE_FUNCTIONALLY_ACCEPTED` are not claimed.

**Package operation:** At the owner's direction, the package was deployed from the working tree (HEAD `ecb8ea8` plus the uncommitted Candidate Core correction recorded below, with source-file hashes pinned by the session wrapper). The wrapper updated the existing `os_sr_cact_pkg` once with package SHA-256 `650c7d0f…` and DLL SHA-256 `cfb4aee8…`, with zero retries, PAC success, and no create, recreation, API metadata, role, guard, Solution-membership, or publication write. The pre-update ModifiedOn exactly matched the controlled-overwrite baseline `2026-11-05T01:36:52Z`. Post-update GET-only reconciliation confirmed the same package ID/version, package-backed assembly, handler, API binding, 21 inputs/five outputs, one ProfileFieldMask, and 51 Solution memberships. It also confirmed all 50 legacy guards disabled, canonical role definitions unchanged, and Reference Admin unassigned. A new operation-linked DEV baseline records ModifiedOn `2026-11-05T03:23:56Z`. Server package bytes remain unreadable; byte equality is not claimed. Historical pre-corrective provenance remains `PACKAGE_PROVENANCE_DRIFT_UNRESOLVED_FOR_PRE_CORRECTIVE_STATE`.

**Profile clear and restore:** The owner identity was reconfirmed, and the unversioned Console frame served the accepted JavaScript `cb26a8d5…`. The existing synthetic Candidate's Assigned TA clear request was intercepted before forwarding. It contained exactly five properties, with `ProfileFieldMask=AssignedTaId` and no `AssignedTaId`. It was forwarded once and returned HTTP 200 `Applied`. GET-only readback showed Assigned TA empty, profile, owner, Candidate Number and Need Call Candidate status unchanged, one new UpdateCandidate Receipt, and no Call Log, Status History, or Interview Schedule. One intercepted restore then set the permitted `[DEV]` TA through the masked lookup, was forwarded once, and returned HTTP 200 `Applied`. Readback confirmed the original TA restored, other profile fields unchanged, status unchanged, one more UpdateCandidate Receipt (four total, three UpdateCandidate), and still no workflow rows.

**RecordCall failure and stop:** The earlier owner Console `RecordCall` (`CallOutcome=Answered`, `ExpectedStatus=Need Call Candidate`) returned HTTP 400 / `0x80040265` without a Receipt or business side effects. A bounded diagnostic was then authorized after read-only preflight reconfirmed VN LMV IT, the exact organization and `srapp`, the package baseline ModifiedOn `2026-11-05T03:23:56Z`, package/assembly/handler/API linkage, 21 inputs/five outputs/one optional `ProfileFieldMask`, 51 Solution memberships, all 50 legacy guards disabled, canonical unchanged BSO role, unassigned Reference Admin, and the synthetic Candidate at Need Call Candidate with Assigned TA present. Trace logging was Off at entry.

**Diagnostic response and request:** No safe server stage was retained from the earlier browser response; the existing page had only the generic failure notice. The new normal-Console request was intercepted and validated before forwarding. It contained exactly `ActionType`, `CallOutcome`, `CandidateId`, `ContactedAt`, `CorrelationId`, and `ExpectedStatus`; `ActionType=RecordCall`, `CallOutcome=Answered`, and `ExpectedStatus=Need Call Candidate`. Notes were empty and omitted; no profile parameters were present. It was forwarded once, returned HTTP 400 / `0x80040265`, and had an error message, but its text did not match the safe allowlist and was not retained. Do not infer an internal category or stage from this response code.

**Temporary trace and clock observation:** Plugin Trace Log was set Off → Exception → Off with exactly one PAC write in each direction; immediate Exception readback succeeded, and positive post-restore readback confirmed Off. One bounded query for `os_sr_cact.ApplyCandidateAction` trace records in the diagnostic window returned zero records. No Profiler or registration changes were made. The Console-supplied UTC `ContactedAt` was `2026-11-05T03:49:17.567Z`; the RecordCall response's HTTP Date was `2026-11-05T03:49:17.000Z`, a nominal signed delta of +567 ms. Because the Date header has one-second precision, this sub-second difference does not establish clock skew or causation; no timestamp behavior was changed.

**Post-call reconciliation and classification:** `RECORD_CALL_RUNTIME_FAILURE_STAGE_UNRESOLVED`. The diagnostic dispatched exactly once, with zero automatic retries. GET-only readback confirms Candidate profile, owner, status, Assigned TA and ModifiedOn unchanged; four Receipts remain, with zero Call Logs, Status History rows, and Interview Schedules. Package/security topology remains exact, and Plugin Trace Log is Off. No package, Console, publication, API metadata, role, guard, or Solution-membership write occurred. Do not modify RecordCall business logic until an exact server-side rejection stage/category is obtained. No workflow continuation, TA/Location write, or further diagnostic call was made.

**Delayed trace reconciliation (GET-only):** `RECORD_CALL_RUNTIME_FAILURE_LOCALIZED`. A later bounded requery (diagnostic start −60 s through diagnostic end +10 min, matched by CreatedOn or execution start without exact TypeName equality) found one Plugin Trace Log row in that window. It was tied to the diagnostic: assembly-qualified TypeName `os_sr_cact.ApplyCandidateAction, os_sr_cact, Version=1.0.0.0, …`, message `os_sr_cact`, Depth 1, Mode 0 (synchronous), execution start `2026-11-05T03:49:17.407Z`, duration 78 ms, and CreatedOn `03:49:26Z`. The initial query missed it because it required exact TypeName `os_sr_cact.ApplyCandidateAction`. The sanitized trace contains no `CC_STAGE`/`CC_SERVICE_FAULT` marker, meaning the failure occurred before the first Dataverse service stage. It contains exactly one allowlisted Candidate Core rejection: `os_sr_cact rejected code=INVALID_CONTACT_TIME`. The only source of this code is the RecordCall input check in [Operation.cs](../solutions/CandidateCore/Operation.cs): `time.Kind != Utc || time > utcNow`, where `utcNow` comes from `DateTime.UtcNow` in [DataversePlugin.cs](../solutions/CandidateCore/DataversePlugin.cs). Observation, without a code-change decision: the request ContactedAt (`03:49:17.567Z`) was 160 ms after the server execution start, and the 78 ms execution ended at about `03:49:17.485Z`, before ContactedAt. Trace timestamps are consistent with the future-time branch, but the `Kind` branch is not independently excluded. Minimum offline inspection: `ContactedAt` conversion in the input adapter, then `Operation.cs`. No source change, retry, trace-setting write, package/UI/publication/security write, or business dispatch occurred in this continuation. A fresh GET-only reconciliation confirmed the Candidate unchanged: four Receipts and zero Calls, Status History rows, or Schedules. Plugin Trace Log remains Off.

**Open gates:** RecordCall → Proceed to Scheduling → Mark Round 1 Scheduled runtime regression, bounded TA and Location administration persistence, and normal `srapp` wrapper loading of current Console resources (the stale versioned-path cache remains open) are all still required. Clean-BSO acceptance remains deferred. Frozen `cf701740…`, `dbf60872…`, release manifests, ProductionReadiness pins and Solution version `1.0.0.1` are unchanged. `BUSINESS_MVP_READY_FOR_PRODUCTION_FALSE`, `REAL_DATA_STILL_PROHIBITED`.

## Masked lookup Guid.Empty clear correction validated offline (2026-11-05)

**Status:** `MASKED_OMISSION_GUID_CLEAR_RUNTIME_FAILED` (live failure retained), `GUID_TRANSPORT_DEFAULT_CLEAR_ROOT_CAUSE_REPRODUCED_OFFLINE`, `MASKED_GUID_EMPTY_CLEAR_SEMANTICS_IMPLEMENTED`, `PROFILE_LOOKUP_CLEAR_TRANSPORT_NORMALIZATION_VALIDATED`, `P0_PROFILE_CLEAR_FINAL_PACKAGE_CORRECTION_READY`. This section is offline source and local-artifact evidence only; deployment and runtime acceptance are not claimed here.

**Root cause proven offline:** A new SDK regression submits the exact 21-input Custom API shape with `ActionType=UpdateCandidate`, `ProfileFieldMask=AssignedTaId`, `AssignedTaId=Guid.Empty`, and platform defaults for every other optional input. Against the unmodified source it threw `INVALID_GUID_PARAMETER:AssignedTaId` from the shared request parser, the rule that rejected masked `Guid.Empty`. This is consistent with Dataverse materializing an omitted optional Guid input as `Guid.Empty` and with the live HTTP 400 / `0x80040265`; the live internal error category itself is not proven.

**Correction:** For UpdateCandidate's Position, Candidate Source, and Assigned TA lookups, `ProfileFieldMask` is the authoritative mutation intent. Unmasked absent/null/`Guid.Empty` values are preserved without validation or mutation. Masked absent, null, or `Guid.Empty` clears the lookup; a masked non-empty Guid is set only after the existing caller-context active-reference validation; malformed non-Guid values still reject with `INVALID_GUID_PARAMETER:<parameter>`. Required Name/Email, optional Phone/CV text, CreateCandidate, required-GUID, fingerprint version `1`, receipt, Console, and 21-input/five-output API metadata behavior is unchanged. Console writes for this correction: zero.

**Offline evidence:** The live-shaped regression now produces one Candidate update containing only `os_sr_cand_ta = null`, one UpdateCandidate Receipt, unchanged status/owner, and no Call Log, Status History, or Interview Schedule. Each lookup's masked omitted/null/`Guid.Empty` clears produce one shared fingerprint; unmasked `Guid.Empty` preserves and fingerprints differently; masked valid references are validated and set; inactive references and malformed values remain rejected. Historical Phone/CV and maskless receipt replays remain `DuplicateReplay` without a second update. The domain harness passes 236 assertions and the SDK harness 468.

**New local package (not deployed by this record):** Built from scratch outside the repository from HEAD `ecb8ea8` plus the uncommitted Candidate Core source correction; package `os_sr_cact_pkg` `1.0.0` SHA-256 `650c7d0f0c6c650b5c952e9bb9b96a499ec3c3e106a14a4d6eef158cc885dbe9`, embedded unsigned `lib/net462/os_sr_cact.dll` (`os_sr_cact` `1.0.0.0`) SHA-256 `cfb4aee88e5091f8f3fac78e89e2b4ca3577b93faf84b66b2cb5e57298ffbe50`. A reflection probe of that packaged DLL confirmed masked `Guid.Empty`/null/omitted Assigned TA clear equivalence and malformed-value rejection. The superseded artifact `219b90c2…` is not reused. Frozen managed `cf701740…`, frozen repository package `dbf60872…`, release manifests, ProductionReadiness pins and Solution version `1.0.0.1` are unchanged.

## Controlled DEV corrective overwrite deployed; masked-omission clear failed (2026-11-05)

**Status:** `CONTROLLED_CORRECTIVE_PACKAGE_OVERWRITE_ACCEPTED`, `PROFILE_CLEAR_PACKAGE_CORRECTION_DEPLOYED`, `POST_CORRECTIVE_PACKAGE_BASELINE_ESTABLISHED`, `POST_CORRECTIVE_PACKAGE_PROVENANCE_KNOWN`. Owner acceptance stopped at `MASKED_OMISSION_CLEAR_RUNTIME_FAILED_ACCEPTANCE_STOPPED`; `P0_SLICE_1_LIVE_FUNCTIONALLY_ACCEPTED` is not claimed.

**Owner decision and provenance:** The historical package ModifiedOn `2026-11-04T09:05:10Z` could not be tied deterministically to a retained authorized post-update timestamp. It remains `PACKAGE_PROVENANCE_DRIFT_UNRESOLVED_FOR_PRE_CORRECTIVE_STATE`; this is not a historical provenance reconciliation. The owner explicitly authorized one controlled corrective overwrite of the existing DEV package despite that historical uncertainty. The generic updater's ModifiedOn gate was not weakened, and the historical baseline was not rewritten. A separate DEV baseline was established only after successful dispatch and exact topology readback, referencing this operation's journal, approved hashes, PAC success, one dispatch, zero retries, and new exact package ModifiedOn `2026-11-05T01:36:52Z`. Dataverse package bytes remain unreadable; server-byte equality is not claimed.

**Package operation:** The approved local `os_sr_cact_pkg.1.0.0.nupkg` was rehashed immediately before dispatch: package SHA-256 `219b90c20f08b43abb9fb540c76b5cece151a4f1cd0f46c132734cb25e2ba884`, embedded `lib/net462/os_sr_cact.dll` SHA-256 `1d90f61142fb978b2479c727e44fe15e5283227fb3dfc726a5ca7af98c3b298c`. Package identity remains `os_sr_cact_pkg` version `1.0.0`, with unsigned assembly `os_sr_cact` version `1.0.0.0`. PAC reported success for one update of the existing package, with no retry or recreation. Pre/post GET-only checkpoints and the final post-failure readback reconcile the same package-backed assembly, handler and API binding, exactly 21 inputs/five outputs with one ProfileFieldMask, 51 expected Solution memberships, all 50 legacy guard registrations disabled, and no active alternate/rollback handler. The canonical BSO and Reference Admin role definitions are unchanged, and Reference Admin remains unassigned. No API metadata, role, guard, Solution-membership, or Solution-version write occurred.

**Console operation and cache caveat:** Only the authored HTML and JavaScript were updated, followed by one two-WebResource-only PublishXml; retries were zero. Authored, published and current hashes match HTML `b922522c7c818ae28b30814bd6adafadb260759f437b5f3a149e117d92d95fba` and JavaScript `cb26a8d5a859e9a72b27e25ee8220a4ad5704d4473dd37af0ee7b69ec0d55e53`. CSS, policy, environment configuration and Solution membership were unchanged; no app, sitemap, form/view, Publish All, or other resource write occurred. A session-only orchestrator preserved these exact authored bytes rather than applying the standard deployer's environment cache-token substitution. The normal app wrapper continued loading old versioned-path resources despite reload/cache bypass. Navigating only its named Console frame to the unversioned WebResource path returned HTTP 200 and exact HTML/JS response-body hashes, proving `PROFILE_CLEAR_CONSOLE_CORRECTION_EFFECTIVE` for that observed frame and the corrected JavaScript used in the clear attempt. Correction of the normal wrapper's versioned resource path is **not** proven; no additional publication followed.

**One bounded clear attempt:** Browser WhoAmI was reconfirmed as `OWNER_DEV_FUNCTIONAL_IDENTITY` immediately before saving the existing suitable synthetic Candidate. The request was intercepted before forwarding and validated to contain exactly `ActionType`, `CandidateId`, `ExpectedStatus`, `CorrelationId`, and `ProfileFieldMask`, with `ActionType=UpdateCandidate` and `ProfileFieldMask=AssignedTaId`. `AssignedTaId` and all unchanged profile properties were absent. This valid shape was forwarded exactly once and returned HTTP 400 / `0x80040265`. The retained evidence establishes request shape and failure, not a root cause or proof of the server's normalized parameter collection.

**Stop and reconciliation:** No retry, restore, workflow action, reference-administration write, further package update, or publication followed the failed clear. GET-only readback confirms Assigned TA remains set; all profile values, owner, Candidate Number, Need Call Candidate status and Candidate ModifiedOn are unchanged. Receipt count remains two (one UpdateCandidate), with zero Call Logs, Status History rows and Interview Schedules. Package/security topology remains exact at the new baseline. Clear/set-after-clear runtime acceptance, full profile-maintenance acceptance, workflow regression and bounded TA/Location administration persistence remain unaccepted. Clean-BSO acceptance remains deferred.

**Evidence and release boundary:** Sanitized request/effective-resource evidence, package/Console journals, pre/post/final topology checkpoints, Candidate readbacks and the operation-linked DEV baseline are retained in the external session evidence directory `controlled-corrective-20261105`; no tenant IDs, personal identities or credentials are included here. The exact approved corrective artifact was not rebuilt or replaced. Frozen managed artifact `cf701740…`, frozen repository package `dbf60872…`, release manifests, ProductionReadiness pins and Solution version `1.0.0.1` remain unchanged. No release qualification or Production deployment is claimed. `P0_SOURCE_AHEAD_OF_FROZEN_RELEASE_ARTIFACT`, `P0_SLICE_1_DEPLOYED_OWNER_ACCEPTANCE_BLOCKED`, `CLEAN_BSO_ACCEPTANCE_DEFERRED`, `BUSINESS_MVP_READY_FOR_PRODUCTION_FALSE`, and `REAL_DATA_STILL_PROHIBITED` remain in force. No Git staging, commit or push occurred.

**Focused offline validation after the stop:** 39 operation-evidence assertions verify the new baseline against the exact authorized journal/hashes/post-update checkpoint, preserve historical uncertainty and the cache caveat, and confirm the failed clear's unchanged Candidate/business-row evidence. Package-updater tests passed 36 assertions, package-deployment preflight tests 29, Phase 3C contract/deployment tests 31, and ReleaseSource checks 33. Four session PowerShell scripts parsed successfully; affected contract/evidence JSON parsing and `git diff --check` passed. These checks do not convert the failed runtime gate into acceptance or qualify a release.

## Historical ProfileFieldMask deployment and offline clear correction checkpoint (2026-11-04; superseded above)

**Status:** `P0_PROFILE_EDIT_CORRECTION_DEPLOYED` (the earlier ProfileFieldMask deployment), `P0_PROFILE_EDIT_CORRECTION_OFFLINE_VALIDATED_NOT_DEPLOYED` (follow-on optional-GUID and mask-plus-omission correction), `OWNER_PROFILE_DIAGNOSTIC_EDIT_SUCCEEDED`, `EXPLICIT_NULL_RUNTIME_CLEAR_UNRESOLVED`, `P0_SLICE_1_DEPLOYED_OWNER_ACCEPTANCE_BLOCKED`, `CLEAN_BSO_ACCEPTANCE_DEFERRED`.

**Implementation and deployment:** The earlier deployed Candidate Core UpdateCandidate change uses `ProfileFieldMask` to validate, fingerprint, and update selected fields. Its deployment status is distinct from the follow-on optional-GUID and mask-plus-omission correction, which remains local and undeployed; no tenant write or deployment is part of this offline work. Local source represents field selection, parameter presence, and normalized value separately: masked optional omission/null/blank clears, and unmasked values are preserved. The Console sends the mask for changed-to-empty optional fields while omitting those properties. Required masked Name/Email still reject omission or blank input. Fingerprint version remains `1`; legacy maskless receipts are not rewritten. The API remains 21 request inputs and five outputs. Dataverse does not expose deployed package bytes, so byte equality is not claimed.

**Initial owner edit:** The active PAC connection and browser session matched the approved VN LMV IT owner-development path. The existing synthetic Candidate was read before editing: status was Need Call Candidate, profile values were the originals, and Call History, Status History, and Interview Schedule were empty. The first normal Edit Candidate save changed Phone and CV URL while leaving the other profile values untouched. The Console returned HTTP 400 and reported that UpdateCandidate failed or its outcome was uncertain; after its refresh, the detail still showed the original Phone and CV URL. Its request body was not retained, so the cause remains unconfirmed.

**One bounded diagnostic after the initial failure:** Fresh read-only checks reconfirmed the live 21-input/five-output API, existing package identity/version/handler topology, the expected 51 Solution memberships (the prior 50 plus the approved ProfileFieldMask component), the same effective Console resources, all 50 legacy guard steps disabled, exact BSO and Reference Admin privilege-map matches to local XML, no protected Core direct Create/Write for BSO, and zero Reference Admin assignments. No deployment, publication, role, guard, API, or Solution-membership change occurred.

The owner used the normal Console on that same synthetic Candidate, changing only Phone and HTTPS CV URL. The intercepted body had exactly seven parameters: `ActionType`, `CandidateId`, `ExpectedStatus`, `CorrelationId`, `CandidatePhone`, `CandidateCvUrl`, and `ProfileFieldMask`; the mask was `CandidatePhone,CandidateCvUrl`. Values were validated against the planned synthetic edit, while actual IDs and values were not retained in the evidence. Name, Email, Position, Candidate Source, and Assigned TA were omitted. The Playwright route/response monitor raised on an unavailable `URL` global after capturing the valid shape, so its explicit-forward counter and HTTP status were not recorded. Subsequent Dataverse readback and the Console success notice confirm one UpdateCandidate receipt and persisted Phone/CV URL. Candidate owner and Need Call Candidate status were unchanged, and Call History, Status History, and Interview Schedule remain empty. No second request, direct table write, package update, or UI publish occurred.

This narrow success demonstrates the current Console omission/mask path for a Phone/CV-only edit; it does not explain the earlier HTTP 400, test `Guid.Empty` transport on the live API, or complete P0 acceptance. The expanded offline SDK harness passes 426 assertions, including the saturated 21-input shape with unmasked Name/Email null-empty variants and default lookup GUIDs. Workflow regression and owner TA/Location create/edit acceptance remain pending; clean-BSO acceptance remains deferred.

**Latest owner clear attempt:** A subsequent normal Console attempt to clear the existing synthetic Candidate's Assigned TA did not persist. Browser automation encountered HTTP 400 during the sequence and failed after reload before returning the request summary; the exact mask and outgoing parameter inventory are unavailable. The failure does not establish a Candidate Core defect. No retry, restore, workflow action, direct table write, package update, or UI publication followed that live attempt. The local mask-plus-omission correction described above is offline-only and does not change deployed behavior; live acceptance remains `EXPLICIT_NULL_RUNTIME_CLEAR_UNRESOLVED`.

**Security, release, and validation:** The live BSO role's 60 privilege entries and Reference Admin's 20 entries match their canonical XML maps exactly; protected Core direct Create/Write remains absent, and Reference Admin remains unassigned. All 50 existing ProtectCandidateCore steps remain disabled, with no active legacy handler or signed rollback activation. This does not reconfirm clean-BSO acceptance. The frozen `cf701740…` release remains `PRE_P0_STABLE_BASELINE`; no artifact rebuild or Production deployment occurred. Current offline validation of the mask-plus-omission correction passed 209 domain assertions, 426 SDK assertions, two Console profile tests, 78 Console static checks, 21 Console configuration checks, 31 Phase 3C contract/deployment assertions, 27 Phase 5A security-boundary assertions, and 12 Phase 5B security assertions. JSON parsing and `git diff --check` also passed. Previously recorded offline checks for the deployed correction include 9 API-input, 19 runtime-runner, 12 Reference Administration, 329 app-composition, 36 package-updater, 14 canonical-source fingerprint, and 33 ReleaseSource assertions. `BsoRsProductionReadiness.Tests.ps1 -SkipFrozenCanonicalFingerprint` previously failed at the pinned environment-policy/package/release-tooling assertion, so development validation is not release acceptance. `P0_SOURCE_AHEAD_OF_FROZEN_RELEASE_ARTIFACT`, `BUSINESS_MVP_READY_FOR_PRODUCTION_FALSE`, and `REAL_DATA_STILL_PROHIBITED` remain in force.

## Prior optional-GUID correction checkpoint; superseded by ProfileFieldMask update (2026-11-04)

**Status:** `P0_PROFILE_EDIT_CORRECTION_DEPLOYED`, `P0_SLICE_1_DEPLOYED_OWNER_ACCEPTANCE_BLOCKED`. The corrected package was submitted once to the existing VN LMV IT package, with no agent retry. PAC acknowledged the update. The submitted package SHA-256 was `d0fc1d53e2c80fa781771c3be8bb996d4db288e1d6952fea33a24c7ff1616ec7`; its embedded unsigned assembly matched the locally tested assembly. Dataverse did not expose deployed package bytes, so server-byte equality is not claimed.

Fresh read-only checks before and after the update matched the existing package and handler identities, Solution version `1.0.0.1`, 20-input/five-output API, 50 Solution memberships, and published/current Console resources. All 50 previously observed legacy ProtectCandidateCore registrations remained disabled; their names matched the earlier inventory and their creation times preceded the update. The signed rollback assembly had no active handler binding. The 60-privilege BSO definition was unchanged, and the approved 20-privilege Reference Admin role remained unassigned. No API metadata, UI, role, guard, publication, or Solution membership write accompanied this correction.

The owner submitted one normal Console profile edit on the existing synthetic Candidate, changing Phone and CV URL while omitting the unchanged Position, Candidate Source, Assigned TA, Name, and Email inputs. The API returned HTTP 400, `0x80040265`, `REQUIRED_TEXT`. Read-only reconciliation found the original profile, owner, Candidate Number, and Need Call Candidate status unchanged, with no receipt, call, or status-history row for that request and no schedule. No edit retry or subsequent live write occurred.

An offline SDK-adapter simulation accepted omitted Name/Email and reproduced `REQUIRED_TEXT` when given a null Name or empty Email alongside the GUID defaults. The live server-side SDK parameter representation was not observed, so this is a diagnostic hypothesis, not a confirmed root cause. The `Guid.Empty` correction is deployed but **optional-GUID omission is not runtime accepted**, and explicit-null clearing was not tested. Profile persistence, the Call/Scheduling regression, normal-app reload/cache acceptance, and owner TA/Location create/edit acceptance remain blocked. Clean-BSO runtime acceptance remains deferred, the frozen release remains `PRE_P0_STABLE_BASELINE`, and real data remains prohibited.

After the failed edit, offline validation passed 394 SDK, 186 domain, 31 API-contract, 27 Phase 5A security-boundary, 12 Phase 5B security, 75 Console, 21 Console-configuration, 10 Console-policy, 12 Reference Administration, 329 app-composition, and 33 ReleaseSource assertions. The other focused guard, API-input, runtime-runner, and fingerprint suites also passed. Development-only ProductionReadiness passed 58 checks with the frozen fingerprint exclusions; strict readiness still stopped at the expected frozen source/root fingerprint gate. PowerShell and tracked JSON parsing passed, and the current 174-file Solution source fingerprint was stable; this does not change the frozen release pin.

## Earlier P0 Slice 1 deployment and offline correction (2026-11-04)

**Status:** `P0_SLICE_1_DEPLOYED_OWNER_ACCEPTANCE_BLOCKED`. This is not `P0_SLICE_1_LIVE_FUNCTIONALLY_ACCEPTED`.

- Fresh VN LMV IT reconciliation verified the existing active `srapp`, unmanaged Solution version `1.0.0.1`, existing unsigned package-backed Candidate Core handler, and unchanged BSO role definition. All 60 canonical BSO privileges matched; protected Core direct Create/Write remained absent.
- The existing `os_sr_cact_pkg` received exactly one P0 package update. Package/API/handler identities stayed unchanged; no deployed-byte hash is claimed. No guard cutover followed.
- Exactly `CandidateCvUrl` and `AssignedTaId` were created as optional API inputs. Readback verified the complete 20-input/five-output contract without duplicate parameters or a second API.
- Nine bounded UI updates changed three Console resources (HTML, JavaScript, policy), four existing TA/Location main and quick-view forms, and two existing Active views. CSS and DEV environment bytes stayed unchanged. One scoped `PublishXml` named only those three WebResources and the TA/Location entities. There was no app/sitemap publication; sitemap composition remained unchanged with Candidate Management first.
- The separate Reference Admin role was defined with exactly 20 Global privileges across TA, Position, Candidate Source, and Location, and no assignments. Four platform-added SharePoint defaults were detected and removed with one bounded operation each; no BSO role privilege changed. See [Security Model](SECURITY_MODEL.md).
- One unmanaged source export captured the actual new role and two API inputs into canonical source. P0 now has **21 authored roots plus one package-generated assembly root**; the frozen release remains its historical 20-plus-one model. Frozen release manifests, package pins, inventory evidence, and managed artifact were not rewritten or rebuilt.

**Owner functional evidence at that checkpoint:** `OWNER_DEV_FUNCTIONAL_IDENTITY` created one synthetic Candidate through Candidate Core with Name, Email, Phone, Position, Candidate Source, Assigned TA, and HTTPS CV URL. The subsequent profile edit returned HTTP 400, `0x80040265`, `INVALID_GUID_PARAMETER:PositionId`, although the request omitted the unchanged Position lookup. Read-only reconciliation found exactly one Candidate with the original profile and Need Call Candidate status; no edit persistence was claimed. The optional-GUID fault was subsequently reproduced and corrected in offline source as recorded below; no corrective deployment or automatic retry had occurred at that checkpoint.

The create/edit sequence was exercised through a fresh cache-busted Console iframe: the normal app retained historical version-stamped HTML even after reload. Published/current definitions matched the deployment payload, but normal-app cache refresh acceptance is unresolved; no app publication was used as a workaround.

Further live writes are paused. Edit persistence, the subsequent Call/Scheduling lifecycle, reload/history/schedule evidence, and owner TA/Location create/edit acceptance remain pending. Metadata deployment is not proof of those runtime behaviors. Clean-BSO acceptance remains intentionally deferred, not reconfirmed.

**Historical owner-selected offline correction:** `P0_PROFILE_EDIT_CORRECTION_OFFLINE_VALIDATED_NOT_DEPLOYED` was the status before the corrective deployment above. The SDK test first reproduced the exact `INVALID_GUID_PARAMETER:PositionId` failure with optional lookup GUID defaults. [CandidateActionInputAdapter](../solutions/CandidateCore/DataversePlugin.cs) maps `Guid.Empty` to omission only for UpdateCandidate's Position, Candidate Source, and Assigned TA. Offline tests model explicit null as a clear; required identifiers, malformed values, caller-visible reference checks, strict domain validation, workflow/concurrency rules, and fingerprints remained unchanged. No Console or API metadata change was made.

Corrective offline validation passed 394 SDK assertions and 186 domain assertions, including the rejected Console payload shape, unchanged lookup preservation, all three explicit-null clears, malformed/required GUID rejection, stale status, empty-update rejection, normalized fingerprint equivalence, and replay without a second write. The required PowerShell suites and development-only readiness checks passed again; strict readiness still failed at the expected immutable source fingerprint. Source/contract deployment checks passed separately after updating the truthful local-source status. No tenant read, live write, publication, corrective package deployment, or managed release rebuild occurred during that offline-only continuation. The owner subsequently authorized the single corrective package update described above.

**Final bounded reconciliation and offline checks:** Fresh GET-only evidence reconfirmed the 20-input/five-output contract, all 50 disabled legacy guards, the unchanged 60-privilege BSO definition, and the exact unassigned Reference Admin definition. Solution membership increased only from 47 to 50: the new role and two API inputs. All nine published UI payloads matched the approved plan. The five Console published/current hashes and cache-busted effective-resource hashes matched the expected target payload; this does not close the normal-app cache caveat above.

Deployment-stage offline suites (before the later corrective source change) passed: Phase5ASecurityBoundary 27, Phase5BSecurity 12, Phase3DR4LGuardCutover 14, Phase5ACandidateCoreApiInputs 9, Phase5ACandidateCoreRuntime 19, CandidateConsole 75, CandidateConsoleConfiguration 21, ReleaseSource 33, CanonicalSourceFingerprint 14, Candidate Core SDK 365, and Candidate Core domain 186. Development-only ProductionReadiness passed 58 checks with the explicit frozen canonical/Console fingerprint exclusion; strict default readiness still stopped at the frozen canonical fingerprint. The unchanged frozen builder rejected the new P0 root set before packing, as expected; no P0 round-trip or release artifact is claimed. Validation used an isolated Git index for the three new source files, leaving actual staging unchanged. Parsing passed for 52 PowerShell files, 101 tracked JSON files, and 161 canonical XML files; `git diff --check` passed. Actual exported role/API XML matched source, and the six exported form/view payloads contained the approved fields without importing unrelated export envelopes.

Confirmed: `PROTECTCANDIDATECORE_LEGACY_TOPOLOGY_RECONCILED`, `CURRENT_DATAVERSE_ROLE_SECURITY_MODEL_CONFIRMED`, `REFERENCE_ADMIN_ROLE_DEFINED_UNASSIGNED`, `BSO_SECURITY_DEFINITION_UNCHANGED`.

Retained: `CLEAN_BSO_ACCEPTANCE_DEFERRED`, `P0_SOURCE_AHEAD_OF_FROZEN_RELEASE_ARTIFACT`, `BUSINESS_MVP_READY_FOR_PRODUCTION_FALSE`, `REAL_DATA_STILL_PROHIBITED`. The frozen `cf701740…` artifact remains `PRE_P0_STABLE_BASELINE`. Historical VN LMV IT Publish All ambiguity remains evidence, not resolved by this scoped publication. No Production deployment, managed artifact rebuild, synthetic-data cleanup, commit, or push occurred.

## P0 Slice 1 security-tool reconciliation (2026-11-04)

The owner confirms `CURRENT_DATAVERSE_ROLE_SECURITY_MODEL` as authoritative and the active ProtectCandidateCore coverage in the older API contract as `HISTORICAL_PROTECTCANDIDATECORE_REGISTRATION_MODEL`. Fresh read-only reconciliation found 50 disabled synchronous PreValidation caller-context legacy steps, no active ProtectCandidateCore step, and no registrations for the 12 historical Interview Schedule hooks. This matches the accepted inactive/superseded guard model; do not enable or recreate guards.

The cutover tool now defaults to read-only role-model reconciliation, with legacy mutation modes behind explicit recovery-only opt-in. Offline validation and the fresh deployment safety preflight passed before the bounded P0 writes above. Live BSO role-definition reconciliation confirmed the unchanged definition; no fresh clean-BSO acceptance is claimed.

The owner authorizes `OWNER_DEV_FUNCTIONAL_IDENTITY` for bounded P0 package/API/UI/forms/views and unassigned Reference Admin deployment and synthetic functional validation. Clean BSO acceptance is deferred. The approved Reference Admin scope is now organization-level Create/Read/Write/Append/Append To on TA, Position, Candidate Source, and Location, with no Delete/Core/security/admin privileges. Earlier TA/Location-only and clean-BSO-prerequisite statements below describe superseded approval scope, not current gates.

The immutable 1.0.0.1 artifact is `PRE_P0_STABLE_BASELINE`; it remains retained and is not rebuilt. `P0_SOURCE_AHEAD_OF_FROZEN_RELEASE_ARTIFACT`, `BUSINESS_MVP_READY_FOR_PRODUCTION_FALSE`, `REAL_DATA_STILL_PROHIBITED`. Live P0 acceptance is not yet claimed.

## Historical P0 Slice 1 offline-only checkpoint

The following checkpoint predates and is superseded by the deployment record above. Its pending-role, 18-input, no-write, clean-BSO-prerequisite, and earlier two-table role-scope statements are historical, not current deployment gates.

**Status:** `P0_SLICE_1_OFFLINE_SOURCE_IMPLEMENTED; ROLE_METADATA_AND_LIVE_ACCEPTANCE_PENDING`. This describes local source only; it is not a deployment or runtime acceptance.

The current worktree adds optional `CandidateCvUrl` and `AssignedTaId` inputs to the Candidate Core source contract, maps them to the existing Candidate columns, and adds Candidate Console create/detail/edit support. Reference choices are filtered and revalidated according to the configured `syntheticDataOnly` policy. Existing TA and Location main/quick forms and Active views now expose their already-provisioned email/details fields. No schema change is included.

The latest previously verified live API metadata still had 18 request parameters and did not include `CandidateCvUrl` or `AssignedTaId` (see the historical read-only diagnosis in this file). The local contract and repair runner are not evidence that the live API has been updated. A clean BSO browser identity is unavailable, so live API parameter repair, package update, publication, role assignment, and runtime acceptance are paused. No environment writes, candidate/reference record writes, publication, or release-artifact rebuild occurred.

The owner-approved Reference Admin scope is one new role root with organization-level Read/Create/Write on TA and Location only; no Delete or Candidate/Core privileges, and the role remains unassigned. Its environment-generated role identifier and app association have not been obtained or authored. The existing BSO security boundary is unchanged.

CV URL validation in source requires an absolute HTTPS URL without embedded credentials and respects the existing 2,000-character field limit. A host allowlist and detailed CV access policy remain open decisions; this source change does not authorize real candidate data. `REAL_DATA_STILL_PROHIBITED`.

The frozen 1.0.0.1 artifact below remains immutable historical evidence and does not contain these later P0 source changes. The earlier `APPLICATION_FUNCTIONALLY_READY_FOR_PRODUCTION` classification applies to that accepted release baseline, not to the P0 changes pending live acceptance.

The offline `BsoRsProductionReadiness.Tests.ps1` currently fails its frozen canonical-source/root-component fingerprint assertion because this work intentionally changes tracked solution source without rebuilding the release candidate. Do not update the frozen release pins or claim readiness for these changes; a new release qualification requires its own authorization after live acceptance.

## Final Production release candidate 1.0.0.1 (2026-11-03)

**Current status:**

- `FINAL_PRODUCTION_RELEASE_CANDIDATE_BUILT`
- `FINAL_RELEASE_VERSION_1_0_0_1`
- `VN_LMV_IT_FINAL_RELEASE_SOURCE_RESTORED`
- `APPLICATION_FUNCTIONALLY_READY_FOR_PRODUCTION`
- `REAL_DATA_STILL_PROHIBITED`

`PRODUCTION_GO_LIVE_APPROVED` is **not** claimed.

**Why:** The post-demo artifact was functionally accepted, but it had the same Solution version (`1.0.0.0`) as the superseded demo artifact and the version already installed in LMV BI DEV. The owner decided to finalize the release as `1.0.0.1` with no functional change.

**Source change (version-only):**

- `<Version>` in [Solution.xml](../solutions/Other/Solution.xml) changed to `1.0.0.1`.
- The Solution-version pins were updated in [RELEASE_INPUT_MANIFEST.json](RELEASE_INPUT_MANIFEST.json), [RELEASE_ARTIFACTS.json](RELEASE_ARTIFACTS.json), [SOLUTION_IMPORT_CONTRACT.json](SOLUTION_IMPORT_CONTRACT.json), the offline Test-rehearsal and import gates, the reference-table provisioning preflight, and [BsoRsProductionReadiness.Tests.ps1](../tests/BsoRsProductionReadiness.Tests.ps1).
- The derived root-manifest, canonical-source, gate-script, and tool fingerprints were recomputed.
- The `os_sr_cact` assembly version and the WebResource `IntroducedVersion` values intentionally remain `1.0.0.0`.
- The Console, sitemap, package, schema, API, role, and Solution membership are unchanged.

**VN LMV IT steps:**

1. A fresh read-only guard matched the final post-demo guard exactly.
2. The Solution version was updated with one conditional update (`1.0.0.0` → `1.0.0.1`, HTTP 204, readback verified). No publish was needed for this.
3. The DEV Console baseline (all five resources) was captured and matched the accepted post-demo bytes.
4. The release-neutral environment configuration and HTML were applied with one `PublishXml` limited to those two WebResource IDs.
5. One Managed export was made.
6. The exact DEV bytes were restored with the same scoped publication.
7. Restoration was verified:
   - Published, current, effective, and captured baseline hashes match for all five resources.
   - Sitemap, package, API topology, BSO role, and the 47-component Solution membership are unchanged.
   - The Solution version remains `1.0.0.1`.
- No `srapp` or sitemap publication, no `PublishAllXml`, no `pac solution publish`, and retries=0.

**Final artifact:**

- SHA-256 `cf70174044be21962c30771861aefb8fa7033014add0d0869523f418eaf55bd3`.
- Managed `1.0.0.1`, stored externally as a frozen, read-only artifact.
- Exactly 21 release roots, identical to the accepted set.
- Candidate Management is first in the sitemap.
- Hardened Console HTML and JavaScript, with release-neutral (`UNCONFIGURED`) configuration.
- The Candidate Core package is byte-identical (`dbf60872…`).
- **Excluded:** no rollback assembly, ProtectCandidateCore steps, `os_sr_devcs`, target identifiers, personal identities, or secrets.

**Content-delta proof:** Compared with the post-demo artifact, the only difference is the `solution.xml` `<Version>` line. All other 33 archive files are byte-identical, including `customizations.xml`, the package, and all Console resources. There is no `FINAL_RELEASE_CONTENT_DRIFT`, so the accepted post-demo regression remains authoritative and no new lifecycle run was required.

**Artifact lineage (all retained):**

| SHA-256 | Version | Classification |
|---|---|---|
| `33c491f8…` | 1.0.0.0 | Demo-era artifact, `SUPERSEDED_BY_POST_DEMO_HARDENING` |
| `d04e4da8…` | 1.0.0.0 | Post-demo functional artifact, superseded by the final 1.0.0.1 version |
| `cf701740…` | 1.0.0.1 | Immutable Production release candidate |

**Remaining blockers (external only):**

- Production target approval
- Production deployment authorization
- Production BSO access
- real-data authorization
- privacy
- audit
- DLP
- backup and recovery ownership
- support, monitoring, and escalation ownership
- ATSugg migration decision
- launch integrations decision

No technical gates remain open.

## Post-demo UX hardening and release candidate (2026-11-03)

**Current status:**

- `POST_DEMO_REGRESSION_ACCEPTED`
- `APPLICATION_FUNCTIONALLY_READY_FOR_PRODUCTION`
- `POST_DEMO_MANAGED_RELEASE_CANDIDATE_BUILT`
- `REAL_DATA_STILL_PROHIBITED`

`PRODUCTION_GO_LIVE_APPROVED` is **not** claimed. The external Production and business gates below remain open.

The end-of-week VN LMV IT product demo completed successfully using synthetic data only. The owner then approved one bounded hardening pass. That pass covered exactly UX items A–D. Candidate Core runtime, persistence, idempotency, concurrency, and BSO least-privilege security were not reopened.

**UX items A–D (implemented, VN LMV IT verified):**

| Item | Finding | Change |
|---|---|---|
| A | `srapp` opened on TA Directory because Candidate Management was the fifth sitemap entry. | Candidate Management is now the first entry in the canonical [AppModuleSiteMap.xml](../solutions/AppModuleSiteMaps/srapp/AppModuleSiteMap.xml) and is the default workspace. TA Directory, Positions, Candidate Sources, and Locations are unchanged and remain accessible. |
| B | Environment labels combined mode with data-authorization wording, so a Production configuration could imply that real data was approved. | The environment badge shows only the configured mode (`DEV`, `TEST`, or `PROD`). The data badge shows `SYNTHETIC DATA ONLY` or the neutral `PRODUCTION CONFIGURATION`. Real-data authorization remains a governance gate outside runtime configuration. |
| C | The obsolete diagnostic `PROTECTCANDIDATECORE INACTIVE — NOT PRODUCTION` was user-facing. | The badge was removed from the Candidate Console. ProtectCandidateCore remains inactive and superseded; its registrations were not changed. |
| D | Record Call was offered on rows that were already past Need Call Candidate. | The Console offers Record Call (row button, call panel, and submit) only at `Need Call Candidate`, matching the server transition rule. Server validation and `Operation.cs` are unchanged; UI gating is a convenience only. |

**Regression tests added:**

- [CandidateConsole.Tests.ps1](../tests/CandidateConsole.Tests.ps1) covers labels, removal of the obsolete text, gating wiring, and sitemap order.
- [CandidateConsolePolicy.test.cjs](../tests/CandidateConsolePolicy.test.cjs) evaluates the real Console gating for these statuses:
  - Need Call Candidate: available
  - Candidate Answered: unavailable
  - Waiting Manual Scheduling: unavailable
  - Round 1 Scheduled: unavailable
  - Offer Extended: unavailable
  - Candidate Failed: unavailable

**VN LMV IT application:**

- A fresh read-only guard passed before any write. It covered:
  - target and organization
  - `srapp` and `os_sr_bso_rs_support`
  - Candidate Core topology
  - inactive guard steps
  - BSO role, user, and team
- **Candidate Console:**
  - Two resources were refreshed: HTML and JavaScript.
  - One `PublishXml` was limited to those two WebResource IDs.
  - Published, current, effective, and expected hashes matched for all five resources.
- **Sitemap:**
  - One conditional update of the `srapp` sitemap.
  - One `PublishXml` limited to that sitemap and the `srapp` app module.
  - Readback reconciled.
- No `PublishAllXml`, no `pac solution publish`, and retries=0.

**Synthetic regression (clean BSO identity):**

- Flow: CAND-00001065 was created, then moved through Answered, Waiting Manual Scheduling, and Round 1 Scheduled.
- Action times were 4.9 s, 1.6 s, 3.6 s, and 2.5 s.
- After a full reload:
  - The app landed on Candidate Management.
  - Status, Call History, three Status History rows, and the Round 1 schedule persisted.
  - Record Call was present only at Need Call Candidate and absent afterwards.
- A read-only security guard re-check was unchanged:
  - same BSO role privileges
  - no protected direct Create/Write/Delete
  - Candidate Core execute privilege retained
  - no extra roles
  - reference pages readable

**Release artifact:**

- The new release-neutral Managed `1.0.0.0` artifact has SHA-256 `d04e4da864e3fd4b49f1687304b7c0a041761c6f2b5568a2386d728f1983e4d9`.
- It was exported once and is stored externally as a frozen artifact.
- **Contents:**
  - Exactly 21 release roots (20 authored + 1 package-backed assembly). The root set is identical to the accepted model.
  - Candidate Management is the first sitemap entry.
  - It contains the hardened Candidate Console.
  - The Candidate Core package is byte-identical.
- **Excluded:** no rollback assembly, ProtectCandidateCore steps, `os_sr_devcs`, target identifiers, or personal identities.
- **DEV restoration:** VN LMV IT was restored to its exact DEV Console bytes and verified, with WebResource-only publication.
- **Superseded artifact:** The demo-era artifact `33c491f8…` is `SUPERSEDED_BY_POST_DEMO_HARDENING`. It is retained, unaltered, as valid evidence of the successful demo-era release. Hashes are recorded in [RELEASE_INPUT_MANIFEST.json](RELEASE_INPUT_MANIFEST.json).

**Performance:**

- The ~39 s first action observed before the demo did not recur: `COLD_START_NOT_REPRODUCED`.
- Observed first-action latency is consistent with platform warm-up, not a Candidate Core defect. No infrastructure or architecture change was made.

**Synthetic data disposition (plan only; nothing deleted):**

- The `[SYNTHETIC-E2E]` / `[SYNTHETIC-DEMO]` Candidates in VN LMV IT and their dependent records remain in place, including CAND-00001065:
  - Call Logs
  - Status History
  - Interview Schedules
  - Operation Receipts
- The `[DEV]` reference records remain because the DEV Console lists only `[DEV]`-prefixed references.
- **Proposed cleanup order**, which requires separate authorization:
  1. Operation Receipts
  2. Interview Schedules
  3. Call Logs
  4. Status History
  5. Candidates
  6. `[DEV]` reference records, only if VN LMV IT is retired as a demo environment.

  Each step needs a pre-count and a post-count, and must use a synthetic-marker filter only.

**External Production gates:**

- These gates are open, have no recorded approval, and are tracked in [READINESS_BLOCKER_LEDGER.md](READINESS_BLOCKER_LEDGER.md):
  - Production environment and target approval
  - Production BSO user and access readiness
  - real candidate-data authorization
  - privacy approval
  - audit requirements
  - DLP requirements
  - backup and recovery ownership
  - support, monitoring, and escalation ownership
  - the ATSugg migration decision (none, reference-only, or full)
  - the integrations required at launch (Outlook, Teams, SharePoint, or other)

**Minimum Production launch scope (proposal):**

- **In scope:**
  - Candidate Management
  - Candidate Core workflow
  - call tracking
  - manual scheduling
  - Pass/Fail
  - Reschedule/Cancel
  - history and audit-visible application records
  - the reference administration BSOs need
- **Out of scope unless explicitly approved:**
  - migration automation
  - optional integrations
  - additional analytics
  - nonessential UX enhancements

**Historical evidence:** `VN_LMV_IT_PUBLICATION_STATE_AMBIGUITY_RECORDED` still applies. The entries below are retained unchanged.

## VN LMV IT demo readiness (2026-11-03)

**Current status:**

- `DEMO_FEATURE_SCOPE_FROZEN`
- `DEMO_SYNTHETIC_DATA_READY`
- `DEMO_BSO_IDENTITY_READY`
- `DEMO_END_TO_END_DRY_RUN_ACCEPTED`
- `BSO_RS_SUPPORT_DEMO_READY`
- `REAL_DATA_STILL_PROHIBITED`

The technical acceptance below is unchanged. This entry only prepares VN LMV IT for the end-of-week product demo.

**Scope freeze:**

- No feature, schema, Custom API, package, Solution membership, role-definition, role-assignment, team, or Candidate Console change was made.
- No `PublishXml`, `PublishAllXml`, or `pac solution publish` was run.
- `VN_LMV_IT_PUBLICATION_STATE_AMBIGUITY_RECORDED` still applies.

**Read-only baseline (before the demo data was created):**

- Exact VN LMV IT target, `srapp`, `os_sr_bso_rs_support`, and `os_sr_cact` confirmed.
- The five Candidate Console resources were still published/current, returned HTTP 200, and matched the accepted DEV baseline hashes.

**Demo identity:**

- The demo used the same clean BSO user accepted in the final smoke, signed in manually in the browser.
- Browser WhoAmI matched that user before and after a full reload.
- A read-only recheck afterwards confirmed:
  - the account is enabled;
  - its only direct role is `BSO-RS Support - BSO`;
  - its only team is the default business-unit team, with no team roles;
  - it has no administrator or customizer access.
- The Console showed the Candidate Core path, and the fallback toggle was unavailable.
- Do not use the deployment or admin identity for the demo, because that identity inherits System Administrator through a team.

**Synthetic demo data:**

- **Reference data:** reuses the existing `[DEV]` TA, Position, Candidate Source, and Location records. New `[SYNTHETIC-DEMO]` reference records were not created, because Console lookups only list `[DEV]`-prefixed records.
- **Candidates:** named `[SYNTHETIC-E2E] [SYNTHETIC-DEMO] <scenario>` with `.invalid` emails. All were created through the Console UI under the BSO identity.

| Scenario | Candidate | Demo state |
| --- | --- | --- |
| A Fresh Need Call | CAND-00001058 | Need Call Candidate |
| B Ready To Schedule | CAND-00001059 | Waiting Manual Scheduling |
| C Round 1 Scheduled (primary dry run) | CAND-00001057 | Round 1 Scheduled; schedule ACTIVE |
| D Pass | CAND-00001060 | Offer Extended; Round 1 result Pass |
| E Fail | CAND-00001061 | Candidate Failed; Round 1 result Fail |
| F Reschedule | CAND-00001062 | Need Call Candidate; schedule Superseded plus a Proposed replacement |
| G Cancel | CAND-00001063 | Need Call Candidate; schedule Cancelled |

The final-smoke Candidate CAND-00001056 and CAND-00001054 (both Round 1 Scheduled) are extra in-app fallbacks. CAND-00001054 has no Position or Candidate Source.

**Dry run results:**

- **Primary path on C:** open Candidate Management → create → search/select → inspect details → Record Call = Answered → Proceed to Scheduling → Mark Round 1 Scheduled → full reload. The Candidate Number, Round 1 Scheduled status, one call, three status-history rows, and the ACTIVE schedule all persisted.
- **Secondary features:** Pass, Fail, Reschedule, and Cancel each produced the expected status, status history, and schedule state.
- **Final reload:** the Candidate list loaded every demo and fallback record with the expected status. Detail panels showed call, status, and schedule history.

**Demo friction (cosmetic; no backend change made):**

- The app opens on TA Directory. Click **Candidate Management** in the sitemap first.
- The first Record Call of the session took about 39 seconds (cold start). Later actions took 3–7 seconds. Do one warm-up action before presenting.
- The DEV / `PROTECTCANDIDATECORE INACTIVE — NOT PRODUCTION` badges are visible to the audience.
- The row-level **Record Call** button also shows for Round 1 Scheduled Candidates.

**Real data:** still prohibited, pending the business, privacy, and Production gates listed below.

## VN LMV IT final synthetic smoke and technical acceptance (2026-11-03)

**Current status:**

- `VN_LMV_IT_FINAL_SYNTHETIC_SMOKE_ACCEPTED`
- `CANDIDATE_CORE_RUNTIME_RECONFIRMED`
- `CANDIDATE_CORE_IDEMPOTENCY_RECONFIRMED`
- `CANDIDATE_CORE_CONCURRENCY_RECONFIRMED`
- `BSO_LEAST_PRIVILEGE_SECURITY_RECONFIRMED`
- `CANDIDATE_CONSOLE_RUNTIME_RECONFIRMED`
- `TECHNICAL_GO_LIVE_ACCEPTANCE_GRANTED`
- `APPLICATION_TECHNICALLY_READY_FOR_GO_LIVE`
- `REAL_DATA_STILL_PROHIBITED_PENDING_BUSINESS_GATES`

**Business decision:** The owner removed the LMV BI DEV rehearsal from the critical path. Its last recorded state is below and was not continued. The bounded VN LMV IT final synthetic smoke became the technical acceptance gate. The earlier VN LMV IT Phase 5A/5B evidence remains historical supporting evidence; see [Phase 5B Security Acceptance Report](PHASE_5B_SECURITY_ACCEPTANCE_REPORT.md).

**Publication ambiguity:** `VN_LMV_IT_PUBLICATION_STATE_AMBIGUITY_RECORDED` still applies.

- Whether the accidental `pac solution publish` completed remains unknown.
- No attempt was made to undo or resolve it.
- Immediately before the smoke, the five Candidate Console resources still matched the accepted DEV baseline (all HTTP 200).
- No proof exists about unrelated unpublished customizations.

**Scope and boundaries:**

- Only Candidate Core business operations were authorized.
- No Solution, package, Custom API, schema, role-definition, role-assignment, team, Candidate Console, audit, DLP, or environment-configuration change was made.
- No `PublishXml`, `PublishAllXml`, or `pac solution publish` was run.
- Retries=0.

**Target and identity gates:**

- Read-only checks confirmed the exact VN LMV IT organization, environment, and URL; `srapp`; `os_sr_bso_rs_support`; active `os_sr_cact`; and `os_sr_cact_pkg`.
- The BSO identity previously accepted in Phase 5B was used:
  - enabled;
  - only direct role `BSO-RS Support - BSO` (60 privileges, with no Create/Write/Delete on any `os_sr_*` table);
  - only the default business-unit team, with no team roles;
  - no System Administrator or System Customizer;
  - Candidate Core execution and reference-table reads present.

  Result: `FINAL_SMOKE_BSO_IDENTITY_VERIFIED`.
- Browser `WhoAmI` matched that identity on the exact `srapp`. The Console loaded the Candidate Core path in DEV synthetic-only mode, and the fallback was unavailable. Result: `FINAL_SMOKE_BROWSER_IDENTITY_VERIFIED`.
- The deployment identity was not used for any Candidate operation.

**Lifecycle smoke:** Under the same BSO browser identity, through the Console UI, these four operations each returned `Applied`:

1. CreateCandidate;
2. RecordCall = Answered;
3. ProceedToScheduling;
4. MarkRound1Scheduled.

The data used existing `[DEV]` synthetic reference records and one `[SYNTHETIC-E2E]` Candidate with a `.invalid` email address. Server readback confirmed:

- a server-generated Candidate Number;
- owner = the initiating BSO;
- final status Round 1 Scheduled;
- exactly 1 Call Log, 3 Status History rows, 1 active Interview Schedule with the expected TA and Location, and 4 Operation Receipts matching the 4 CorrelationIds and transitions.

After a full browser reload, the same state, history, schedule, and Candidate Number were shown. Result: `FINAL_SMOKE_LIFECYCLE_PERSISTENCE_ACCEPTED`.

**Idempotency and concurrency:**

- Replaying RecordCall with the same CorrelationId and payload returned `DuplicateReplay`, with the original Call Log and history IDs.
- The same CorrelationId with a conflicting payload was rejected with `CORRELATION_CONFLICT`.
- A stale `ExpectedStatus` request was rejected with `STALE_EXPECTED_STATUS`.
- Readback afterwards: counts were still 1/3/1, Receipts still 4, no Receipt for the stale request, Candidate unchanged.

Results: `FINAL_SMOKE_IDEMPOTENCY_ACCEPTED` and `FINAL_SMOKE_CONCURRENCY_ACCEPTED`.

**Direct-write negatives:** Each was attempted once under the same identity, and each was denied with HTTP 403 by Dataverse privilege enforcement:

- Candidate Create (`prvCreateos_sr_cand`);
- Candidate Update (`prvWriteos_sr_cand`);
- Call Log Create (`prvCreateos_sr_call`);
- Status History Create (`prvCreateos_sr_csh`);
- Interview Schedule Create (`prvCreateos_sr_intv`).

No rows were created. A final reconciliation found the role, team, and privilege state unchanged. Result: `FINAL_SMOKE_BSO_SECURITY_ACCEPTED`.

**Retention:** No rollback was needed or performed. The synthetic Candidate and its records are kept as Test evidence. Identifiers are held in session evidence and omitted here.

**Remaining gates (external/business/Production only):**

- explicit Production target approval;
- real-data authorization;
- privacy, audit, and DLP approval where required;
- Production BSO user and access confirmation;
- backup and recovery ownership;
- support and escalation ownership;
- the ATSugg data-migration decision, if migration is required.

No further technical rehearsal phase is required by this decision.

## LMV BI DEV managed Test import and configuration (2026-11-03; removed from the critical path)

**Status at removal from the critical path:** `TEST_OPERATOR_IMPORT_RECONCILED`, `TEST_MANAGED_DEPLOYMENT_TOPOLOGY_VERIFIED`, `TEST_CONFIGURATION_RUNTIME_VERIFIED`, `TEST_CANDIDATE_CORE_PACKAGE_RECONCILED`, `TEST_DEPLOYMENT_OPERATOR_PRIVILEGED_IDENTITY`, and `TEST_BSO_ROLE_ASSIGNMENT_VERIFIED`. The rehearsal stopped at `TEST_BSO_BROWSER_IDENTITY_REQUIRED`: the shared browser session still resolved `WhoAmI` to the deployment identity after manual sign-in was requested. No Candidate lifecycle, idempotency, direct-write negative, or recovery rehearsal step has run. `TEST_REHEARSAL_ACCEPTED` is not claimed. `REAL_DATA_STILL_PROHIBITED`.

**Managed import:** The deployment identity's effective `prvImportCustomization` was restored externally through team-derived System Administrator membership. The identity has no direct roles, and this work did not change its access. At the owner's direct request, the frozen artifact (SHA-256 `33c491f84d8082817e0be888889fd6239a6bdb5bc76c01bdcb5040cdc11f9970`) was verified and imported once into the exact LMV BI DEV Sandbox:

- explicit-target PAC import;
- no `PublishAllXml`;
- retries=0.

The import job reached 100% and the async operation Succeeded. Readback shows `os_sr_bso_rs_support` `1.0.0.0`, Managed.

**Post-import reconciliation (read-only):**

- **Solution membership:** 21 roots (10 Entity, 2 Choice, 1 Role, 5 WebResource, 1 sitemap, 1 AppModule, and 1 package-generated unsigned assembly) and 47 total memberships.
- **Candidate Core:**
  - exactly one `os_sr_cact_pkg` v1.0.0;
  - one unsigned `os_sr_cact` assembly linked to that package;
  - active `os_sr_cact` with 18 request parameters and 5 response properties;
  - `os_sr_cact.ApplyCandidateAction` as the handler.
- **Steps:** the only project step is the platform-generated Custom API implementation step. The package-contained `ProtectCandidateCore` type exists, but it has no step registrations.
- **Absent:** the signed rollback assembly and `os_sr_devcs`.
- **Schema and security metadata:**
  - nine `os_sr_*` tables, each with a main form and seven views;
  - five expected alternate keys;
  - 76 project relationships;
  - `srapp`, its sitemap, and `BSO-RS Support - BSO`.

**TEST configuration:**

- **Input:** the frozen target-bound TEST pair was revalidated before the write. The configuration specifies:
  - TEST mode, with Candidate Core enabled;
  - synthetic data only, with the DEV fallback disabled and diagnostics Off;
  - the exact LMV BI DEV binding.

  The HTML differs from release-neutral only in the configuration cache token, and the policy and JavaScript pins match.
- **Write:** after browser `WhoAmI` and target checks, two WebResource PATCHes and one `PublishXml` were sent. The `PublishXml` was scoped to exactly those two WebResource IDs: no `srapp`, no sitemap, `PublishAllXml`=0, retries=0.
- **Readback:**
  - The configuration and HTML resources show published == current == effective == expected TEST hashes, all HTTP 200.
  - JavaScript, CSS, and policy are unchanged.
  - The effective runtime object resolves to the required TEST settings.

**Package and identity:**

- The live package came only from the frozen artifact, whose package SHA-256 matches the pin. Package writes=0.
- The deployment identity is excluded from BSO least-privilege acceptance.
- Of 59 enabled interactive Read-Write users, 58 hold System Administrator or other roles. Most hold System Administrator through team membership.
- One licensed, non-integration user has no direct or team-derived roles; its only team is the default business-unit team. That user does not hold `BSO-RS Support - BSO`.
- At that point, the exact next write was one assignment of that role to that user, with no other role, team, or security change.

**BSO role assignment (owner-approved):**

- **Pre-dispatch guard:** passed immediately before the write. It confirmed:
  - the exact Sandbox target;
  - the user is enabled and licensed and is not an application user;
  - no direct roles, and only the default business-unit team, which has no roles;
  - exactly one managed `BSO-RS Support - BSO` role, a member of the Solution, in a matching business unit and not yet assigned.
- **Write:** one `systemuserroles_association` assignment, which returned HTTP 204, with retries=0. No other role, team, role-definition, or deployment-identity change was made.
- **Readback:** the user is still enabled, the only direct role is `BSO-RS Support - BSO`, and the team set is unchanged with no team roles: `TEST_BSO_ROLE_ASSIGNMENT_VERIFIED`.
- **Effective-privilege preflight:**
  - 60 effective privileges.
  - Candidate, Call Log, Status History, and Interview Schedule: only Basic Read, Append, and AppendTo. There is no Create or Write privilege.
  - TA, Position, Candidate Source, and Location: Global Read.
  - App access: `prvReadAppModule` is present, and `srapp` is associated with the BSO role.
  - `os_sr_cact` is private and requires `prvReados_sr_cand`, which is present.
  - No customization, import, role, user, plugin, or WebResource-write privilege.
- **Browser identity:** not verified. Candidate Core acceptance must not run under the deployment identity, so runtime testing waits for a browser session whose `WhoAmI` is the clean BSO user.

**Recovery:** The Test recovery checkpoint remains present and expires 8 November 2026. It must be rechecked before the first synthetic Candidate write.

## VN LMV IT publication-state ambiguity (2026-11-03)

During a PAC help check, `pac solution publish` was accidentally invoked against VN LMV IT and displayed `Publishing All Customizations...`. The client was terminated after about 30 seconds, and server-side completion is unknown: `VN_LMV_IT_PUBLISHALL_COMPLETION_UNKNOWN`.

Read-only reconciliation found:

- all five Candidate Console resources still satisfy published == current == effective == captured DEV baseline, with HTTP 200;
- `srapp` and its sitemap remain Published;
- the sitemap modification time matches the prior snapshot.

Together these give `VN_LMV_IT_KNOWN_CANDIDATE_CONSOLE_BASELINE_INTACT`. There is no proof either way about unrelated unpublished customizations. No corrective, compensating, or undo write was attempted. The frozen artifact predates the incident and remains accepted.

Classification: `VN_LMV_IT_PUBLICATION_STATE_AMBIGUITY_RECORDED`. VN LMV IT is quarantined from writes for this Test continuation. The owner should review this before any future VN LMV IT source-authoring operation. It does not block the LMV BI DEV rehearsal.

## Release-neutral 21-root managed artifact (2026-11-03)

**Status at that checkpoint:** `RELEASEABLE_MANAGED_ARTIFACT_BUILT` and `VN_LMV_IT_RELEASE_SOURCE_RESTORED`. LMV BI DEV managed Test import then followed `OPERATOR_ASSISTED_TEST_IMPORT` (`TEST_IMPORT_EXECUTION_DELEGATED_TO_AUTHORIZED_OPERATOR`), with pre-import baseline `OPERATOR_ASSISTED_IMPORT_BASELINE_READY`; see the newer section above for the import result. `REAL_DATA_STILL_PROHIBITED`.

**Source preflight (read-only):** PAC and Dataverse `WhoAmI` agreed on the exact VN LMV IT target, `os_sr_bso_rs_support`, and `srapp`. The cleaned Solution still had 47 memberships and 21 roots (20 authored + 1 unsigned package-backed generated assembly) with release-root identity SHA-256 `ffde0fe088d87120aa29caf11de156537f19abf9627695d95306eea040c530e4`. The signed rollback assembly, 50 `ProtectCandidateCore` steps, and `os_sr_devcs` were absent from the Solution, but their records remain in the environment and all 50 steps remain inactive. The source had one `os_sr_cact_pkg`, package-linked unsigned assembly, and package-backed `os_sr_cact.ApplyCandidateAction` handler: `CANONICAL_21_ROOT_RELEASE_MEMBERSHIP_RECONFIRMED`, `PACKAGE_GENERATED_ASSEMBLY_RELEASE_ROOT_VERIFIED`.

**Candidate Console cycle:** All five resources satisfied published == current (`RetrieveUnpublishedMultiple`) == effective-served (`getWebResourceUrl`, HTTP 200) == accepted DEV pin: `CANDIDATE_CONSOLE_DEV_BASELINE_RECONFIRMED`. The generated release-neutral configuration/HTML pair (`UNCONFIGURED`, no bindings, Candidate Core and fallback disabled, diagnostics Off) was validated offline. It was then applied with resource PATCH=2 and one `PublishXml` whose journaled `ParameterXml` contained only the two changed WebResource IDs: no `srapp`, sitemap, or `PublishAllXml`; retries=0. All four layers matched the release-neutral pins. After one Managed export, the exact captured DEV bytes were restored by the same scoped path. All five resources matched the captured baseline on every layer. `srapp`, sitemap, package, assemblies, APIs, guard steps, and Solution-membership fingerprints were unchanged.

**Artifact acceptance:** The new Managed `1.0.0.0` artifact (publisher prefix `os`, SHA-256 `33c491f84d8082817e0be888889fd6239a6bdb5bc76c01bdcb5040cdc11f9970`) has exactly the 21 release roots, matching the live identity set. It contains:

- the expected tables, forms, views, 5 alternate keys, relationships, Choices, and BSO role;
- `srapp` and its sitemap;
- `os_sr_cact` (18 request parameters and 5 response properties);
- `os_sr_cact_pkg` at its pinned package and DLL hashes;
- release-neutral Console content.

It contains no rollback assembly, guard steps, `os_sr_devcs`, target URL/IDs, secrets, or personal identities. Two platform app dependencies (default app icon and `AppChannel` setting) are standard Power Apps platform dependencies. The artifact is frozen outside the repository. The earlier 72-root artifact remains permanently rejected.

**LMV BI DEV requalification:** Read-only checks showed:

- the exact Sandbox target and `WhoAmI` agreement;
- the recovery checkpoint is valid until 8 November 2026;
- a clean baseline with no `os` publisher, project Solution, tables, APIs, package, `srapp`, resources, or BSO role.

The deployment identity's effective privileges are now 61 Basic-depth privileges and no longer include `prvImportCustomization`, which was effective at Global depth on 1 November 2026. Role assignment or self-elevation is outside the authorized scope, so no import, configuration, or rehearsal write occurred. The 3 November stop was `TEST_SOLUTION_IMPORT_PERMISSION_NOT_VERIFIED`.

**Revised deployment model (2026-11-03):** The owner chose `OPERATOR_ASSISTED_TEST_IMPORT` and will not grant import privilege to the Copilot/deployment identity. No privilege, role, or team change was made or requested. An authorized LMV BI DEV environment owner or release operator imports only the frozen artifact (SHA-256 `33c491f84d8082817e0be888889fd6239a6bdb5bc76c01bdcb5040cdc11f9970`) under these constraints:

- exact target only, no Production;
- no PublishAllXml;
- no unrelated Solution and no security-role change;
- no Candidate data;
- no package push before reconciliation;
- no retry after an ambiguous outcome.

The operator handoff is kept outside the repository.

A fresh read-only pre-import baseline returned `OPERATOR_ASSISTED_IMPORT_BASELINE_READY`. It confirmed:

- explicit-target PAC identity and Sandbox type;
- the recovery checkpoint is present and expires 8 November 2026;
- zero `os` publishers, `os_sr` Solutions, tables, Custom APIs, PluginPackages, WebResources, `srapp`, BSO role, or signed rollback assembly;
- positive-control queries returned rows.

Copilot then reconciles the import read-only. If the Copilot identity also lacks Candidate Console WebResource write or BSO role-assignment capability, those exact steps become bounded operator micro-handoffs rather than privilege grants.

## Live managed-artifact reconciliation (2026-11-02)

**Status at that checkpoint:** `CANDIDATE_CONSOLE_PUBLISHED_CURRENT_EFFECTIVE_EQUIVALENCE_VERIFIED`, `MANAGED_ARTIFACT_SOURCE_QUALIFIED`, and `VN_LMV_IT_RELEASE_SOURCE_RESTORED` were reached for the Candidate Console resource path. The earlier Managed export remains rejected as `MANAGED_ARTIFACT_RELEASE_INVENTORY_MISMATCH`; `RELEASEABLE_MANAGED_ARTIFACT_BUILT` is not claimed and LMV BI DEV was not resumed. The owner-directed solution-membership cleanup has now been verified; the next release-neutral update, exact WebResource-only publish, managed export, and mandatory restore remain pending.

**Verified root and membership state:** Before cleanup, the exact 72-root identity set matched the inventory (SHA-256 `b33267f353d8025a92d0c3b2dcd2d7c35f98f104d0ef50e3a8909d9b8e2fcde0`): 20 authored roots + one generated package-backed root + 51 excluded roots, with no duplicate, missing, or misclassified roots. After cleanup, 21 live root identities exactly match the expected release set (SHA-256 `ffde0fe088d87120aa29caf11de156537f19abf9627695d95306eea040c530e4`). The 51 excluded root memberships and all 15 `os_sr_devcs` memberships were removed; all underlying components remain. The live Solution now has 47 component memberships: 21 roots and 26 non-roots (retained `os_sr_cact` API group 24, package membership 1, `srapp` child 1). All 50 guard-step records remain inactive; rollback assembly, package-backed assembly, `os_sr_devcs` API/children, and both package handlers remain in the environment. See [SOLUTION_COMPONENT_INVENTORY.json](SOLUTION_COMPONENT_INVENTORY.json).

**Membership-only result:** The `RemoveSolutionComponent` action removed only the authorized 51 excluded root memberships and 15 `os_sr_devcs` memberships. The first rollback-assembly request was rejected with HTTP 400 because it supplied the membership-row ID; readback confirmed no change, and the corrected request using the component object ID succeeded. Subsequent 50 guard-root and 15 API-group membership removals succeeded and were read back individually. The `os_sr_devcs` API and its 14 child records remain in the environment. The previous temporary Console update and exact resource restoration are complete, but both related `PublishXml` requests included `srapp`; its prior published state was not captured, so whether those calls published pending app changes remains unknown. No further publish may include `srapp` or `PublishAllXml`. `REAL_DATA_STILL_PROHIBITED`.

## Historical managed-artifact source path record (2026-11-02, before membership reconciliation)

**Historical snapshot note:** The execution and membership paragraphs below preserve the earlier state before final effective-resource verification and live root reconciliation. Their `latest` labels and 20+52 partition are superseded by the current status at the top of this file.

**Approved requirement:** The owner has authorized using the existing VN LMV IT `os_sr_bso_rs_support` Solution only as the managed-artifact source. The publish-only correction may include only the complete canonical five-resource Candidate Console set, and only resources whose current content matches its accepted pin. Candidate Console refresh `PublishXml` includes only the intended WebResource IDs; it excludes `srapp` and the sitemap, with `PublishAllXml = 0`. After source qualification, the separately approved temporary release-neutral config/HTML update, one managed export, and exact restoration may proceed. LMV BI DEV remains the final managed Test target. No other source-environment change is authorized.

**Execution status (2026-11-02, latest):** In the owner-authenticated exact `srapp` browser session (Dataverse `WhoAmI` and PAC `org who` agreed on VN LMV IT), all five canonical Candidate Console resources satisfied published == current (`RetrieveUnpublishedMultiple`) == effective-served (platform `getWebResourceUrl` cache-token URL, HTTP 200, raw-byte SHA-256) == accepted pin: `CANDIDATE_CONSOLE_PUBLISHED_CURRENT_EFFECTIVE_EQUIVALENCE_VERIFIED`, `CANDIDATE_CONSOLE_PUBLICATION_LAYER_RECONCILED`. Offline release-source checks, live Solution/`srapp` topology, the Candidate Core package pin, 50 inactive `ProtectCandidateCore` steps, and the package-bound Custom API handler passed: `MANAGED_ARTIFACT_SOURCE_QUALIFIED`. Two pre-dispatch StrictMode defects in the Candidate Console refresh tool (published baseline `$select` omitted `componentstate`/`modifiedon`; a misnamed `$publishedMatchesCurrent` initializer) stopped runs before any write and are corrected in uncommitted source with static assertions. The exact DEV environment-config/HTML bytes were captured externally. The generated release-neutral pair (`UNCONFIGURED`, no target bindings, Candidate Core/fallback disabled, diagnostics Off) was applied once (resource PATCH=2, one `PublishXml`, retries=0) and verified on all four layers before one Managed `ExportSolution` (HTTP 200). The exact DEV bytes were then restored once by the same path and verified published == current == effective == captured baseline with JS/CSS/policy, package, guard, and handler unchanged: `VN_LMV_IT_RELEASE_SOURCE_RESTORED`. **Publication-scope deviation:** both journaled `ParameterXml` bodies (release-neutral and restore) contained the two changed WebResource IDs **plus the `srapp` AppModule** (`<appmodules>`), because the refresh tool in HEAD always appends the target app. That exceeds the approved "exact changed WebResource IDs" scope. The captured DEV baseline did not record `srapp` published/unpublished state, so whether these two calls published pending `srapp` changes is not proven. Restoration is proven only for the five Candidate Console resources, package, guard steps, and handler, not for `srapp` publication state. Status: `CANDIDATE_CONSOLE_PUBLISHXML_SCOPE_EXCEEDED_SRAPP_INCLUDED`. **Artifact disposition:** the exported ZIP is Managed `1.0.0.0` with publisher prefix `os`, exact `srapp`, release-neutral Console content, the pinned package, and no target URL/IDs/identities, but it contains all 72 source roots: temporary DEV Custom API `os_sr_devcs`, the signed rollback-only assembly binary, and 50 `ProtectCandidateCore` steps without any exported inactive-state marker. These contradict the canonical 20-root release disposition in [SOLUTION_COMPONENT_INVENTORY.json](SOLUTION_COMPONENT_INVENTORY.json), so the artifact is **not releasable** and `RELEASEABLE_MANAGED_ARTIFACT_BUILT` is not claimed. Status: `MANAGED_ARTIFACT_RELEASE_INVENTORY_MISMATCH`. LMV BI DEV rehearsal was not resumed. **Open decision:** an approved method for producing a managed artifact limited to the canonical release roots without editing exported Solution XML. `REAL_DATA_STILL_PROHIBITED`.

**Live membership reconciliation and cleanup (2026-11-02):** The pre-cleanup 72-root set was 20 authored canonical roots + one generated package-backed assembly root + 51 excluded roots (one signed rollback-only assembly and 50 inactive `ProtectCandidateCore` steps), with no duplicate, missing, or misclassified identities. The earlier `20 + 52` partition was incorrect: the unsigned package-generated assembly is retained, and `os_sr_devcs` is a separate non-root Custom API membership group (1 API, 12 request parameters, 2 response properties). The owner-directed membership-only cleanup removed the 51 excluded root memberships and all 15 `os_sr_devcs` memberships. Readback verified 21 expected roots and 47 total Solution memberships (21 roots, 26 non-roots), with no component deletion; the package, package-backed assembly, 50 inactive step records, `os_sr_devcs` API/children, and handler records remain in the environment. The `os_sr_cact` Custom API and `os_sr_cact_pkg` PluginPackage memberships remain. See `liveMembershipReconciliation` in [SOLUTION_COMPONENT_INVENTORY.json](SOLUTION_COMPONENT_INVENTORY.json).

**Prior execution status:** The prior scoped `PublishXml` returned HTTP 204; resource PATCH=0, resource POST=0, sitemap PATCH=0, retries=0. Fresh independent normal WebResource and `RetrieveUnpublishedMultiple` reads now show all five published/current hashes equal their approved expected pins. Both reads report `componentstate=0`. The earlier `Unpublished` classification was a guard defect: it treated the existence of a row returned by the current/unpublished retrieval path as proof that the published layer was stale. The journal retains the five resource IDs and HTTP result but not the literal dispatched `ParameterXml`; the committed builder uses each WebResource `webresourceid`, and the builder/journal identities are consistent, but the exact historical body cannot be independently recovered. Versioned runtime-resource GETs returned 404 for all five; effective-served hashes therefore remain NOT VERIFIED. Status: `CANDIDATE_CONSOLE_PUBLISHED_CURRENT_DEFINITIONS_RECONCILED_EFFECTIVE_UNVERIFIED`; do not repeat PublishXml. No content was changed, and no export, release-neutral update, restoration, or LMV BI DEV operation occurred. Managed-artifact source qualification remains blocked on effective-served evidence; no managed artifact exists. `REAL_DATA_STILL_PROHIBITED`.

## Test target qualification and rehearsal stop (2026-11-01)

**Status:** `RELEASE_INPUT_INTEGRITY_RESTORED`; the bounded LMV BI DEV rehearsal is owner-authorized as `TEST_TARGET_APPROVAL_EVIDENCE_SATISFIED`. Current verified connected deployment identity use is approved for the scoped rehearsal as `TEST_DEPLOYMENT_IDENTITY_USE_APPROVED_FOR_BOUNDED_REHEARSAL`; use only its existing privileges. Use of the existing checkpoint/recovery procedure is approved as `TEST_RECOVERY_PROCEDURE_APPROVED_FOR_BOUNDED_REHEARSAL`, subject to the component-scope-first recovery limits in [ROLLBACK_PLAN.md](ROLLBACK_PLAN.md). Fresh exact-target PAC `org who` and Dataverse `WhoAmI` previously agreed on **VN LMV BI (DEV)**, an enabled European Sandbox distinct from VN LMV IT Production. The existing pre-deployment checkpoint was read back and reused; its platform-reported expiry is 8 November 2026. Target URL/IDs, user identity, and checkpoint identifier are intentionally omitted.

The fresh read-only baseline found no `os_sr_bso_rs_support` Solution, `srapp`, project `os_sr_` custom tables, `os_sr_cact` Custom API, or `os_sr_cact_pkg` PluginPackage. Effective `prvImportCustomization` was verified at Global depth for the connected deployment identity; this establishes technical capability, not separate approval of that identity or the release. A TEST Candidate Console configuration was generated outside the repository and validated for this target, Candidate Core enabled, synthetic-only mode, DEV fallback disabled, and diagnostics Off. No role, Solution, package, configuration, or business-data write was made; no import or runtime acceptance was attempted.

The rehearsal was stopped before the same-environment bootstrap import as `TEST_MANAGED_ARTIFACT_BOOTSTRAP_CLEANUP_BLOCKED`: the supported local `pac solution pack --packagetype Managed` path requires content previously unpacked as `Both`, while canonical source is unmanaged-only and the direct managed-pack attempt is documented as unsuccessful. PAC can export a live unmanaged solution as managed, but that requires a source environment. The owner-authorized LMV BI DEV bootstrap import/export route is technically supported; however, Microsoft documents that deleting an unmanaged solution removes only its container and leaves its customizations in the Default Solution, and that the managed solution cannot be imported into the same environment containing its originating unmanaged solution. No supported and verified BSO-RS-Support-only cleanup path restores the clean baseline without risking unrelated resources. At that checkpoint, VN LMV IT was out of scope; the 2 November owner decision above supersedes that boundary only for the narrowly scoped artifact-source operation. Therefore no bootstrap import, managed export, cleanup, final managed import, package dispatch, role change, Candidate Core call, or Production operation had occurred at the 1 November checkpoint. The exact stop for the abandoned bootstrap route is `TEST_MANAGED_ARTIFACT_BOOTSTRAP_CLEANUP_BLOCKED:unmanaged solution deletion leaves customizations in the Default Solution, while same-environment managed import is unsupported; no approved BSO-only component teardown restores the pre-rehearsal baseline`.

The owner has approved the bounded deployment identity and recovery procedure; no further approval request is needed for those scopes. Production audit/privacy/DLP, migration, integration launch scope, Production support ownership, and real-data authorization remain Production gates and are not marked satisfied. A freshly verified LMV BI DEV policy prohibition has not been established. `REAL_DATA_STILL_PROHIBITED` remains in force. Local gates now separate Test rehearsal approvals from Production-only governance/migration gates; no import or runtime acceptance was executed.

Offline investigation on 1 November 2026 located the exact source of the mismatch: the old check recursively hashed 285 filesystem files, including 114 ignored `bin`/`obj` build outputs, although only 171 Git-index files are canonical source. The retained per-file snapshots contain only `solutions/README.md`, so they are not a complete historical inventory; however, Git history confirms that the tracked `solutions/` tree has no changes since the commit carrying the frozen pin, and its worktree is clean. The root `Solution.xml` hash and root-component fingerprint also remain unchanged. The fingerprint now uses only Git-index paths under `solutions/`, rejects unignored untracked source, excludes ignored outputs, normalizes path separators, and hashes raw file bytes. The sorted 171-file inventory hashes to `b648815421f1444b00cddb940b644c3042bef102b549d5af3431595955f88710`; independent fresh processes agree. Focused fingerprint, production-readiness, release-source, package, Candidate Console, and security-boundary checks passed. The manifest now pins this deterministic source set and the helper tool. The sanitized session-local owner descriptor remains distinct from target, deployment-identity, release, governance, and recovery evidence. The earlier tenant-wide CLI discovery was not used for reconciliation. No additional environment write, import, deployment, or Candidate Core runtime operation occurred during this continuation.

## Production readiness offline remediation (2026-10-29)

**Status:** `PRODUCTION_READINESS_BLOCKED_EXTERNAL_GATES_ONLY`. The bounded existing-package updater is implemented and offline-validated as `PACKAGE_RELEASE_UPDATER_OFFLINE_READY_IMPLEMENTED`; it has not been used to update a package in this task. The legacy [Deploy-BsoRsCandidatePluginPackage.ps1](../scripts/Deploy-BsoRsCandidatePluginPackage.ps1) remains a historical package-create path and must not be used as the release updater. The managed promotion artifact, approved Test rehearsal, Production target and release approvals, governance decisions, migration/integration choices, and operational owners remain external gates.

Offline source/readiness evidence is recorded in [READINESS_BLOCKER_LEDGER.md](READINESS_BLOCKER_LEDGER.md) and [RELEASE_INPUT_MANIFEST.json](RELEASE_INPUT_MANIFEST.json). The retained export has 72 root components, while canonical source has 20: 20 retained roots plus 50 inactive `ProtectCandidateCore` step roots and 2 assembly roots excluded from the canonical Solution root manifest. Custom API, entity, web-resource, and package files are included source details/artifacts, not extra root entries. Required production-path capabilities map to canonical source, generated target configuration, rollback-only, or explicit external dependency; no unexplained source omission was found.

The unmanaged PAC source round-trip is locally verified. A managed artifact cannot be built as a supported offline promotion from this unmanaged snapshot; classification: `MANAGED_RELEASE_ARTIFACT_REQUIRES_APPROVED_TEST_REHEARSAL`. The DEV-origin managed review archive is `DEV_ORIGIN_REVIEW_ARTIFACT_NOT_RELEASEABLE`. Portable configuration policy, evidence-only import/rehearsal gates, and the rollback decision tree are verified offline; none connects, imports, deploys, or performs runtime tests. Current owner authorization status: `TEST_TARGET_APPROVAL_EVIDENCE_SATISFIED`; current Test rehearsal gate: `TEST_RELEASE_READINESS_EVIDENCE_REQUIRED`.

The package updater's focused offline suite validates the pinned package, argument safety, sanitized restart snapshot comparisons, one-shot journal reservation, and PAC outcome classification. Broader offline readiness checks continue to use synthetic/local inputs only and do not constitute Test/Production deployment or runtime acceptance. No environment connection, package dispatch, import/deployment, Candidate runtime call, role/audit change, commit, or push occurred in this task.

External gates are itemized once each in the blocker ledger: approved Test and Production targets/artifacts; Test and Production BSO identity/security acceptance; governance audit, privacy, and DLP approvals; migration decision; integration launch decisions; prior backup/release artifacts; and named support/recovery ownership. No target identifiers, user identities, secrets, or local evidence paths are added to release manifests. No environment connection, import/deployment, Candidate runtime call, role/audit change, commit, or push occurred in this offline task.

### Historical source-preparation status

The following source-preparation work remains evidence: 72 export roots inventoried; 20-root unmanaged source package packed and round-tripped locally; the accepted unsigned package is hash-pinned; the Candidate Console payload has one authoritative local source; and portable profiles contain no target URLs/IDs. These facts do not authorize a managed release or close any external approval gate.

## Phase 5B security acceptance completed in DEV (2026-10-29)

**Status:** `PHASE_5B_BSO_SECURITY_ACCEPTED_IN_DEV`. The previously proven Receipt ownership defect was corrected by removing the explicit initiating-user `ownerid` from Receipt creation; the SYSTEM-backed Receipt remains append-only, actor binding remains in the request fingerprint, and Candidate ownership/business actor attribution remains with the initiating BSO.

The existing unsigned `os_sr_cact_pkg` v1.0.0 was updated once in VN LMV IT using the validated local artifact. PAC reported success. Immediate readback retained the same package identity, package-backed File Store assembly and `ApplyCandidateAction` handler, and unchanged Custom API metadata. All 50 `ProtectCandidateCore` steps remained inactive; PluginTraceLog remained Off; no active Profiler wrapper was found; the separate signed rollback assembly was untouched. The package record's `ModifiedOn` did not advance in readback, and Dataverse did not expose server-side package bytes; the successful PAC response and topology reconciliation are the available deployment evidence. No retry occurred. Local artifact SHA-256: `.nupkg` `dbf6087203508c8a0016fede8bea2c77a3734a9e294b407197faa08235203b91`; embedded and built DLL `05e983e86290bb70ba82b73177c21dc3a1d87fd14f0d4aeea39af062ed0a721a`.

In the same approved BSO browser session and exact `srapp`, with Candidate Core active and DEV direct-write fallback off, one fresh synthetic Candidate completed: Create Candidate → Record Call = Answered → Waiting Manual Scheduling → Schedule Round 1. The Candidate reached **Round 1 Scheduled** and remained owned by the initiating BSO. Call Log, Status History, and Interview Schedule were visible; read-only reconciliation found four receipts for the four operations; reference selectors loaded. This was manual schedule evidence only, not a calendar availability check or booking.

Each direct-write negative was attempted once, outside Candidate Core, and denied by standard Dataverse privilege enforcement:

| Direct operation | Result |
|---|---|
| Candidate Create | Denied (`prvCreateos_sr_cand`) |
| Candidate Update | Denied (`prvWriteos_sr_cand`) |
| Call Log Create | Denied (`prvCreateos_sr_call`) |
| Status History Create | Denied (`prvCreateos_sr_csh`) |
| Interview Schedule Create | Denied (`prvCreateos_sr_intv`) |

No retry, privilege grant, role/team change, guard reactivation, trace/profiler change, signing, or Production operation occurred. The five denials plus successful Candidate Core lifecycle establish `CANDIDATE_CORE_RECEIPT_OWNERSHIP_BOUNDARY_VERIFIED`, `CANDIDATE_CORE_SYSTEM_STORAGE_BOUNDARY_VERIFIED`, `CANDIDATE_CORE_EXECUTION_ALLOWED`, `DIRECT_PROTECTED_WRITES_DENIED_BY_DATAVERSE_ROLE`, `REFERENCE_READ_ACCESS_VERIFIED`, `ACTIVE_HANDLER_UNSIGNED_PACKAGE_BACKED`, `PROTECTCANDIDATECORE_SUPERSEDED_AND_INACTIVE`, and `REAL_DATA_STILL_PROHIBITED`. Next gate: `PRODUCTION_READINESS_REVIEW_REQUIRED`; no Production deployment is authorized or started.

## Candidate Console DEV deployment and Solution source pull (2026-10-29)

**Status:** the exact DEV web resources were deployed, reconciled server-side, and finally browser-verified after navigating through the exact `srapp` sitemap in a fresh browser tab. The generated DEV configuration and policy resources were created in the existing Solution; the matching generated HTML and, in a later scoped refresh, only `os_/bso/candidate-console.js` were updated. The JS refresh used one PATCH and one scoped `PublishXml` for `srapp` plus that exact resource; the deployment journal records one resource, zero sitemap patches, zero retries, and published-resource GET reconciliation. No package, schema, role, guard, or navigation changes were part of the JS refresh.

The first same-tab refresh fetched the prior JS SHA-256 `82a252c25d5c33b557ff41a8b339f3879c6dff3d7d54f53bf8cba43c7f138ea4`, despite the URL cache token matching the current local source hash `768b61cd2b60695b2312376cdb33f482350c5e235a544c0742641470cde66669`. A fresh tab opened the exact app and navigated through its sitemap to Candidate Management; the browser then fetched HTTP 200 with the current full JS hash. The configuration and policy resolved to DEV / synthetic-only / Candidate Core enabled / fallback unavailable. The UI showed `CANDIDATE CORE PATH` and `DEV — SYNTHETIC DATA ONLY`; the fallback control was hidden and unchecked, the create action was enabled, and no notice/error was displayed. Fresh `WhoAmI` returned HTTP 200 and matched the existing authenticated browser session. Position, Candidate Source, TA, and Location selectors loaded; each showed its placeholder and one reference option. No Candidate business operation was invoked during this Console refresh verification.

A supported PAC unmanaged export and unpack completed to session storage outside the repository. It contains the app module and sitemap, 39 Custom API files, 110 entity metadata files, 50 SDK step registrations, 10 web-resource files, one role, the Candidate Core package, and the separate signed database assembly. The exported Candidate Console JS, CSS, and policy match authored source. Its DEV configuration is generated target-specific content, and its HTML carries the corresponding external configuration cache token; neither should be copied into tracked source.

The managed export was created through PAC from the verified DEV Solution after the local `pac solution pack --packagetype Managed` attempt correctly refused an unmanaged source package. The resulting local managed archive is a **DEV-origin review candidate only**, not a source-reconciled promotion artifact: its SHA-256 is `48ff2d69452a4602a2ab0f725c5854a2d81e44eca77bd8067a47ad1b40d55611`, and its embedded Candidate Core package matches the locally validated `.nupkg`. The archive identifies the expected Solution/version, is marked Managed, and contains 72 root components. It includes the DEV-generated configuration. The repository has only 11 tracked Solution files and does not contain the exported entity, app, role, Custom API, or registration metadata as a complete authored Solution tree; full source reconciliation is therefore incomplete. Both archives remain outside the repository; no commit, push, import, or Production operation occurred.

The 5B Phase acceptance remains as recorded above; the separate Console browser freshness issue does not establish a Candidate Core business failure. At this earlier checkpoint, owner approval for the Test target had not yet been recorded; that status is superseded by the current owner-authorization evidence at the top of this document. Test rehearsal, a source-reconciled managed release, and production-readiness gates remain outstanding. See [ALM Deployment](ALM_DEPLOYMENT.md), [Test Rehearsal Plan](TEST_REHEARSAL_PLAN.md), and [Rollback Plan](ROLLBACK_PLAN.md). Real data and Production deployment remain prohibited.

Local validation before package update passed: Candidate Core engine **177**; SDK/storage/SYSTEM-boundary **346**; Receipt/idempotency **27**; Phase 5A runtime/API-input/security **19/9/10**; Phase 5B security **12**; package integrity **12**; and PowerShell parsing **19 scripts**. The unsigned package rebuilt successfully. Final documentation-scope diff, privacy, and relative-link checks are recorded in the task completion summary.

## Historical checkpoint: Receipt owner defect proven; local correction validated (2026-10-29)

**Status at this checkpoint:** `PHASE_5B_RECEIPT_OWNERSHIP_FIX_LOCAL_VALIDATED_NOT_DEPLOYED`. Static inspection confirmed `CreateReceipt` explicitly assigned `ownerid` to the initiating BSO user while persisting through the SYSTEM service. The observed `RECEIPT_CREATE:0x80040299` (`TargetPrincipalLacksReadPrivilege`) is consistent with that target-owner selection. The local correction removes the Receipt owner assignment and no longer derives actor identity from Receipt ownership. Actor binding remains in the unchanged request fingerprint; Candidate ownership and Call Log/History/scheduling actor attribution remain unchanged.

Local validation passed: Candidate Core engine **177**, SDK/storage and SYSTEM-boundary **346**, Receipt/idempotency **27**, Phase 5A runtime/API-input/security **19/9/10**, Phase 5B security **12**, package integrity **12**, and PowerShell parsing **19 scripts**. The unsigned package rebuilt successfully. At this checkpoint, no package update or post-fix Candidate Core call had occurred; no live result was then claimed. The later deployment and BSO acceptance are recorded in the current section above. No Receipt privilege, role, schema, trace, profiler, signing, or production changes. `REAL_DATA_STILL_PROHIBITED`.

## Historical checkpoint: browser parser refreshed; CreateCandidate localized to Receipt create (2026-10-29)

**Status at that checkpoint:** `PHASE_5B_CANDIDATE_CORE_FAILURE:RECEIPT_CREATE`; sanitized Dataverse code `0x80040299`. Phase 5B was not yet accepted. The existing scoped Candidate Console refresh workflow updated only `os_/bso/candidate-console.js`, then only `os_/bso/candidate-console.html` after a browser reload proved its served cache token was stale. Each exact resource received one PATCH and one scoped `PublishXml` for `srapp` plus that resource; sitemap patches, package deployment, schema/security changes, and retries were zero. Published GET readback reconciled both resources. The JS SHA-256 was `82a252c25d5c33b557ff41a8b339f3879c6dff3d7d54f53bf8cba43c7f138ea4`; its HTML cache token was `82a252c25d5c`.

After a cache-bypassing reload, the exact `srapp` browser loaded that JS token and matching full hash; Candidate Core was active, DEV fallback was off, and fresh WhoAmI confirmed VN LMV IT. Exactly one fresh synthetic CreateCandidate was submitted. The HTTP 400 response had only the expected `error.code` and `error.message` shape; a safe allowlist match in `error.message` returned `RECEIPT_CREATE:0x80040299`, and the updated UI displayed that category/code without raw fault text. Read-only reconciliation found **0 Candidates / 0 Call Logs / 0 Status Histories / 0 Interview Schedules / 0 related Operation Receipts** for this synthetic attempt. The Receipt schema/key and Candidate Core contract reconciliation passed; source inspection found no deterministic defect established by this stage/code. Do not retry or make a speculative repair. No lifecycle continuation or five direct-write negatives followed. Real data and Production remain prohibited.

## Historical checkpoint: safe-stage correction deployed; runtime stage not surfaced (2026-10-29)

**Status at that checkpoint:** `PHASE_5B_CANDIDATE_CORE_FAILURE:SAFE_STAGE_UNAVAILABLE`; Phase 5B was not yet accepted. The local Candidate Core source classified CreateCandidate validation, caller-reference, Receipt read, Candidate create/readback, Receipt create, and response failures as `CANDIDATE_CORE_OPERATION_REJECTED:CREATE_CANDIDATE:<STAGE>:<SANITIZED_CODE>`. The console parser and SDK regression were updated locally; the Candidate Console web resource had not yet been deployed.

After local validation, the existing unsigned `os_sr_cact_pkg` v1.0.0 was updated exactly once with PAC CLI `pac plugin push` (retries 0). The package identity/version remained unchanged; its `ModifiedOn` advanced. GET-only reconciliation confirmed the same package-backed File Store assembly and handler type, the same active `os_sr_cact` Custom API relationship and contract metadata, all 50 `ProtectCandidateCore` registrations Disabled, PluginTraceLog Off, no active Candidate Core Profiler wrapper, and the separate signed Database rollback assembly unchanged. Dataverse did not expose package bytes. Local submitted artifact hashes: `.nupkg` SHA-256 `64b3212e38d72296f07b57f7f4c12e3ae4b3b2cbed72bf4510b47eef5aeaeebd`; embedded and built DLL SHA-256 `eaa124d4a9a1cdb2cb3372ee8bae4c5ac244e0ef4f7bb46aa236d11e2c3acb79`.

The existing exact `srapp` browser page remained on Candidate Management. Fresh browser `WhoAmI` returned HTTP 200 for VN LMV IT; the previously verified approved BSO identity's same browser session was retained. Candidate Core was active and DEV direct-write fallback remained unchecked. Exactly one new synthetic CreateCandidate was submitted after this package update; it returned HTTP 400 / `0x80040265`. The visible UI/console reported only `CANDIDATE_CORE_CreateCandidate_FAILED:0x80040265`; **no safe internal stage was surfaced**. The list refreshed and showed no synthetic Candidate. No lifecycle continuation, receipt check, direct-write negative test, additional package update, or further Candidate Core call followed. Stop here; do not infer a storage stage from the platform code. `REAL_DATA_STILL_PROHIBITED`; no Production deployment, role changes, commit, or push.

## Historical checkpoint: earlier package deployment and Candidate Core failure (2026-10-29)

**Status at that checkpoint:** `PHASE_5B_SECURITY_ACCEPTANCE_PENDING`; acceptance was not yet passed. After fresh read-only reconciliation in VN LMV IT, the existing unsigned `os_sr_cact_pkg` v1.0.0 was updated once. The active Custom API was linked to the same package-backed `os_sr_cact.ApplyCandidateAction` File Store assembly; the separate signed Database assembly was not changed. The package record retained its identity/version and its `ModifiedOn` advanced from 28 to 29 October 2026. Custom API metadata remained unchanged. All 50 `ProtectCandidateCore` steps remained Disabled, PluginTraceLog remained Off, and no active Plugin Profiler wrapper was found. The only active search match containing “Profiler” was an unrelated Microsoft semantic profiler.

The local artifact was `os_sr_cact_pkg.1.0.0.nupkg` (SHA-256 `758adef7e3a3704e4e500c6cf19d493f0840e0c853a6055dcfa43854cbb85c44`); the embedded `os_sr_cact.dll` and current Release DLL both have SHA-256 `74c1c0642159a38d5c703ad16fd5485a9a50adab0238b34207418f87c84a1ed4`. An initial PAC invocation referenced a nonexistent package ID and returned before any package update; the exact existing package was then reread and one valid update succeeded. No retry followed the successful update.

In exact `srapp`, browser WhoAmI returned HTTP 200 for the BSO-role test identity in VN LMV IT. Candidate Management loaded, displayed the Candidate Core path as active, and showed the DEV direct-write fallback unchecked. Position and Candidate Source selectors loaded. One fresh synthetic CreateCandidate attempt returned HTTP 400 / `0x80040265`. The browser console surfaced only `CANDIDATE_CORE_CreateCandidate_FAILED`; it did not expose an allowlisted internal stage. The console refreshed its list and showed no synthetic Candidate. The attempt was not retried. The Answered call, scheduling lifecycle, receipt verification, TA/Location selector verification, and five direct-write negatives were not run. Do not classify this as `PHASE_5B_BSO_SECURITY_ACCEPTED_IN_DEV`. `REAL_DATA_STILL_PROHIBITED`; no Production deployment, role or team changes, commit, or push.

## Historical checkpoint: Candidate Core service identity correction predeployment audit (2026-10-29)

**Status at that checkpoint:** `PHASE_5B_SECURITY_ACCEPTANCE_PENDING`; acceptance was not yet passed. The previously observed app bootstrap issue had been superseded: the approved identity could open exact `srapp` and reach Candidate Management. Live role readback showed the existing BSO role contains 60 privileges, including the selected App Opener baseline and Candidate Core execute privilege. Candidate, Call Log, Status History, Interview Schedule, and Operation Receipt Create/Write/Delete remained absent.

One synthetic Candidate Core CreateCandidate request returned HTTP 400 / `0x80040265`. GET-only reconciliation found **0 Candidates / 0 Call Logs / 0 Status Histories / 0 Interview Schedules / 0 CreateCandidate Receipts** for the attempt. No retry or direct-write negative test was performed.

Static source audit found:

| Operation | Protected table | Access | Service identity in audited source |
|---|---|---|---|
| CreateCandidate receipt lookup | Operation Receipt | Read | SYSTEM |
| CreateCandidate Candidate Create | Candidate | Write | SYSTEM |
| CreateCandidate Candidate readback in handler | None | None | None |
| CreateCandidate receipt persistence | Operation Receipt | Write | SYSTEM |
| Candidate state read for other operations/replay | Candidate | Read | Initiating user |
| Scheduling/result/reschedule schedule lookup/readback | Interview Schedule | Read | Initiating user |
| Candidate, Call, History, Schedule, and Receipt mutations | Protected tables | Write | SYSTEM |
| Position/Source/TA/Location reference validation | Reference tables | Read | Initiating user |

`CANDIDATE_CORE_CALLER_CONTEXT_STORAGE_DEFECT_PROVEN`. Local source now routes protected Candidate and Interview Schedule reads through SYSTEM. SYSTEM checks the initiating user's effective `ReadAccess` using `RetrievePrincipalAccess` before Candidate data or full schedule data is retrieved; schedule discovery queries return IDs only before the access check. Reference validation remains caller-context. Candidate ownership and actor attribution remain the initiating user; Receipt storage remains SYSTEM-only. The canonical `ActionType -> mutation` matrix is unchanged. CreateCandidate diagnostics are restricted to allowlisted stages and sanitized codes/categories; raw error text, IDs, names, email, payload, and tokens are not exposed.

At the time of this predeployment audit, the prior assembly inspection had led to an incorrect signed-assembly blocker classification. Subsequent live relationship reconciliation established that the active handler was already backed by the existing unsigned File Store package; the package was later updated as recorded above. The first CreateCandidate diagnostic then failed with HTTP 400 / `0x80040265`. This audit predates the Receipt ownership fix and successful BSO lifecycle/negative tests recorded at the top of this document.

## Historical checkpoint: Phase 5B App Opener read baseline corrected; app metadata gateway blocked (2026-10-29)

**Status at that checkpoint:** `PHASE_5B_SECURITY_ACCEPTANCE_PENDING`. The authenticated browser WhoAmI matched the approved test identity in VN LMV IT. Live comparison found 81 privileges on the predefined App Opener role, 25 on BSO before correction, and 72 App Opener privileges absent from BSO (35 read-only and 37 non-read/mutating entries). Only three read privileges demonstrated as blockers by browser errors were added to `BSO-RS Support - BSO`: `prvReadEntity`, `prvReadAttribute`, and `prvReadRelationship`, each at the App Opener role's live Global depth. Retries: zero per one-shot privilege addition.

Role/effective-access readback confirmed all three privileges at matching App Opener depth; the BSO role still has no Candidate, Call Log, Status History, or Interview Schedule Create/Write privileges. The test identity's only direct role remains BSO, its only team remains the default owner team, and no effective publish/customization-write, role-management, or protected business-write conflict was found. The BSO role was already on `srapp`; no app access association changed. The other App Opener delta was not copied.

After correcting `prvReadEntity` and `prvReadAttribute`, the next browser-reported blocker was `prvReadRelationship`; that denial cleared on reload. Subsequent reloads returned HTTP 502 during model-driven metadata retrieval; the latest browser log at 09:22:54 identified `GetClientMetadata`. In the same approved browser session, a read-only `WhoAmI` GET returned 200 JSON. A direct GET of the exact app module and its role associations returned 403 JSON with `prvReadAppModule`; this separate denial is not proven to cause the bootstrap 502. The broad app-module query returned 200 but did not expose `srapp` to this identity. Browser tooling did not expose the failing request's host, path, headers, request IDs, or exact response content type; the visible failure was a generic IIS-style 502 page. InPrivate, alternate-browser/network, and admin-control comparisons remain unavailable, so the 502 source is not classified. No additional privileges were granted. `srapp` did not finish loading; Candidate Core path/fallback state, Candidate lifecycle, reference selectors, direct-write negatives, and acceptance-scope reconciliation remain pending. This is not a Phase 5B pass. No Candidate/business data was written. `REAL_DATA_STILL_PROHIBITED`; no Production work, user/team role changes, package deployment, commit, or push.

## Historical checkpoint: Phase 5B clean identity assigned; browser acceptance pending (2026-10-29)

**Status at that checkpoint:** `PHASE_5B_BROWSER_ACCEPTANCE_PENDING_MANUAL_IDENTITY_AUTH`; not yet a security pass. Fresh VN LMV IT read-only inventory resolved the newly owner-approved test identity as enabled, licensed, interactive, and in the BSO role's Business Unit. Before assignment it had no direct roles and only its default owner team, with no effective conflicting customization, publish, role-management, or protected Candidate/Call/History/Schedule write privileges.

Under the explicit owner authorization, `BSO-RS Support - BSO` was assigned directly in one PAC invocation, with zero retries; immediate Dataverse readback confirmed the direct assignment. Post-assignment effective privileges contained no conflicting privilege names. The role was already associated with `srapp`, so no app association write was needed. No additional roles or team memberships were changed.

The integrated browser was at Microsoft sign-in when inspected, and the owner was unavailable to complete manual authentication. Browser WhoAmI therefore has not been verified for this identity. No Candidate Core lifecycle, reference-selector, direct-write negative, or post-test reconciliation was performed under this account. Do not treat this assignment or metadata inventory as Phase 5B security acceptance. Exact identity is omitted from repository documentation. `REAL_DATA_STILL_PROHIBITED`; no Production work, role removal, team change, commit, or push.

## Historical checkpoint: Phase 5B role assigned; least-privilege acceptance blocked (2026-10-28)

**Status at that checkpoint:** `PHASE_5B_ROLE_ASSIGNED_SECURITY_ACCEPTANCE_BLOCKED_BY_ELEVATED_ACCESS`; not yet a security pass. Under explicit owner approval, exactly the approved Phase 5B account received the existing `BSO-RS Support - BSO` role directly using one PAC assignment invocation, zero retries, and immediate server readback. Only that existing role was also added to `srapp` access; System Administrator/System Customizer app associations were preserved, with no publication or app-content change.

Fresh pre-assignment inventory showed no direct roles and pre-existing System Administrator plus Basic User through an Entra-backed Office group team (type 3); these team-derived roles remain unchanged after assignment. The new direct BSO role is verified. Effective administrator/customization/publish/role-management and Candidate Create/Write rights remain, so **all direct-write negative tests were skipped** as required by the elevated-access branch. No existing membership was removed.

The same approved browser identity, Candidate Core active and fallback off, completed Create -> Answered -> Waiting Manual Scheduling -> Round 1 Scheduled for synthetic `CAND-00001049`. Durable readback is **1 Candidate / 1 Call / 3 Histories / 1 Schedule / 4 Receipts**; all four reference selectors loaded. This proves combined-role functional access, not BSO-only security. Exact target identity is retained in local evidence rather than repository documentation. See the [Phase 5B report](PHASE_5B_SECURITY_ACCEPTANCE_REPORT.md).

`REAL_DATA_STILL_PROHIBITED`. Phase 5A remains accepted; its unassigned-role and approval-required statements below describe its historical closure, now superseded by this scoped assignment. Production-readiness approval is not reached; no Production work, guard reactivation, role/team removal, commit, or push occurred.

## Phase 5A Candidate Core SYSTEM boundary (2026-10-28)

**Status:** `PHASE_5A_CANDIDATE_CORE_PRODUCTION_PATH_WORKING_IN_DEV`. Authenticated browser acceptance in exact `srapp` passed Create, No Answer, Answered, Waiting Manual Scheduling, Schedule, Pass, Fail, Reschedule/re-contact/reconfirmation, Cancel, and full-reload persistence through `os_sr_cact`, with fallback unchecked. Accepted synthetic Candidates `CAND-00001040`, `CAND-00001041`, `CAND-00001043`, and `CAND-00001044` reconcile to **4 Candidates / 6 Calls / 19 Histories / 5 Schedules / 24 Receipts**. A disabled reschedule-save gate was corrected and only that branch rerun with a fresh Candidate; stopped fixture `CAND-00001042` remains intact and excluded from accepted counts. The post-browser 27-dispatch runtime matrix passed identical replay, conflicting replay, and stale-status checks without automatic retries. See the [Phase 5A acceptance report](PHASE_5A_CANDIDATE_CORE_ACCEPTANCE_REPORT.md).

`CANDIDATE_MANAGEMENT_USING_CUSTOM_API`; `SCHEDULING_EVIDENCE_CONTRACT_RESOLVED`; `BSO_EXECUTE_PRIVILEGE_RESOLVED`; `PROTECTCANDIDATECORE_SUPERSEDED`; `DIRECT_WRITE_SECURITY_TARGET=DATAVERSE_ROLE`; `BSO_PRODUCTION_ROLE_READY_UNASSIGNED`; `REAL_DATA_STILL_PROHIBITED`. This is DEV functional acceptance under a privileged identity, not effective BSO-user or Production security acceptance.

The local `ApplyCandidateAction` source preserves caller-context Candidate, schedule, and reference reads and uses `CreateOrganizationService(null)` only inside the validated `os_sr_cact` handler for receipt and fixed business writes. The typed store accepts no caller-supplied table names. Its immutable `CandidateOperation.MutationMatrix` lists only the action-specific Candidate, Call Log, Status History, Interview Schedule, and Receipt mutations. Offline engine and SDK tests pass for CreateCandidate, calls, queue transition, scheduling, Pass/Fail, reschedule/cancel, idempotency, concurrency, and invalid evidence. TA and Location lookups are caller-read and must be active.

The user-directed Phase 5A scheduling evidence contract uses the existing `os_sr_intv` Round 1 records as durable workflow evidence. Schedule requires Waiting Manual Scheduling, active caller-readable TA and Location references, and a valid future same-day UTC interval; schedule persistence is read back before Candidate, History, and Receipt writes. Pass/Fail requires exactly one active Round 1 schedule without a terminal result. Reschedule/Cancel require that same evidence plus a reason, preserve the old schedule and its reason/timestamp, and return Candidate to Need Call Candidate. These manual workflow records do not assert that a Microsoft 365 calendar event was created or that an external calendar availability check occurred; separate calendar integrations retain their existing fail-closed rules.

Readback in VN LMV IT now shows `os_sr_cact` remains solution-aware in `os_sr_bso_rs_support` and names `prvReados_sr_cand` as its execution privilege. The unassigned `BSO-RS Support - BSO` role currently has zero user/team assignments and no protected custom-table Create/Write grants for Candidate Core business tables in the applied readback scope. This session did not establish provenance for when those metadata/role corrections were applied; they are treated as observed live state, not newly authored source decisions.

`ProtectCandidateCore` source remains for historical compatibility and is superseded as the intended production security mechanism. Its 50 registrations were documented inactive in the Phase 4E baseline; they were not re-read, changed, or reactivated. Direct-write denial is intended to come from Dataverse role privileges, not guard interception. The role remains unassigned.

The user-designated Phase 5A environment is VN LMV IT; this is the implementation/runtime/browser acceptance target, and Production is not the target environment for this task. The existing unsigned Candidate Core package was updated once in place (`os_sr_cact_pkg`, unchanged identity/version), and direct synthetic Candidate Core runtime acceptance passed for CreateCandidate, RecordCall outcomes, ProceedToScheduling, MarkRound1Scheduled, RecordPass, RecordFail, RequestReschedule, and CancelRound1, including idempotent replay handling and deterministic conflicting replay rejection. No role assignment, real data, Production acceptance, commit, or push occurred. `REAL DATA PROHIBITED`.

**Next boundary:** `PHASE_5B_BSO_ROLE_ASSIGNMENT_APPROVAL_REQUIRED`. The role was re-read with zero user/team assignments; no assignment or Phase 5B test occurred. The owner must designate and approve a test identity separately. Effective BSO app access, direct-write privilege denial, platform-default review, and non-admin usability remain Phase 5B gates. The explicit DEV fallback is retained, inactive by default.

## Phase 4E Round 1 Reschedule and Cancellation DEV Slice (2026-10-28)

**Result:** `PHASE_4E_RESCHEDULE_CANCEL_DEV_WORKING`; `ROUND1_RESCHEDULE_TO_NEED_CALL_WORKING`; `ROUND1_CANCELLATION_TO_NEED_CALL_WORKING`; `SCHEDULING_HISTORY_PRESERVED`; `BSO_INTERVIEW_SCHEDULE_PRIVILEGES_CORRECTED_UNASSIGNED`; `VN_LMV_IT_PROTECT_CANDIDATE_CORE_DEV_KILL_SWITCH_ACTIVE`; `REAL_DATA_PROHIBITED`; `CANDIDATE_CORE_PRODUCTION_BACKEND_REMAINS_PENDING`.

The existing `os_sr_intv` table was extended in VN LMV IT; no second scheduling table was created. Its optional schedule lifecycle Choice supports Proposed, Scheduled, Cancelled, and Superseded. Existing rows with no lifecycle value are displayed and treated as Scheduled for backward compatibility. A reschedule preserves the old row as Superseded, stores the required reason and changed timestamp, creates a Proposed replacement, then returns the Candidate to `Need Call Candidate`. The Proposed row is not current/active while the Candidate is being re-contacted. On a later successful Schedule Round 1 action, the BSO explicitly reselects the TA and Location and re-enters the date/time; the Proposed row is read back and promoted to Scheduled rather than duplicated. Cancellation preserves the row as Cancelled, stores its reason/time, and returns the Candidate to `Need Call Candidate`. Resulted Pass/Fail schedules, terminal Candidates, ambiguous schedule states, and multiple active/proposed rows fail closed. All Round 1 rows remain visible newest first.

Authenticated-browser acceptance used fresh synthetic Candidates `CAND-00001023` and `CAND-00001024`. Candidate 1023 was rescheduled, returned to `Need Call Candidate`, re-contacted, and completed a new Round 1 schedule; after reload, its Superseded and Scheduled rows, reasons/timestamps, Candidate state, and Status History were visible. Candidate 1024 was cancelled; after reload, its Cancelled row, reason/timestamp, `Need Call Candidate` status, and Status History were visible. Acceptance-scope live readback for these two Candidates is Candidate / Call Log / Status History / Interview Schedule / Receipt = **2 / 3 / 11 / 3 / 0**. Final states: 1023 `Round 1 Scheduled` with one Superseded and one Scheduled row; 1024 `Need Call Candidate` with one Cancelled row.

The `BSO-RS Support - BSO` role was re-read after adding only Interview Schedule Write at User (Basic). Its Interview Schedule Create, Read, Write, Append, and Append To privileges are now Basic; Delete, Assign, and Share remain None. The role remains unassigned with zero user/team assignments. Effective access using an assigned BSO identity has not been tested; other role privileges and memberships were not changed.

Browser writes remain nontransactional DEV technical debt. If a schedule state persists but a later Candidate/History write fails, the UI warns and refreshes; it does not automatically retry, compensate, delete historical schedules, or fabricate Status History. The scoped Candidate Console refresh changed the HTML and JavaScript resources, left CSS unchanged, and used one `PublishXml` scoped to `srapp` and its exact resources; no Site Map patch or `PublishAllXml` occurred.

`ALM_SOURCE_SNAPSHOT_DEFERRED_DEV_ORIGIN_GUARD` remains deferred: the prior unmanaged export captured the pre-existing tenant-specific DEV origin guard, and the guard was not weakened or exported again. This is not a Phase 4E blocker. All 50 `ProtectCandidateCore` registrations remain inactive under the DEV kill switch; Candidate Core production backend remains pending; real data remains prohibited. No package deployment, commit, or push occurred.

**Next phase boundary:** `PHASE_5_PRODUCTION_HARDENING_AND_SECURITY_ACCEPTANCE` is next, but is not started by this result.

## Phase 4D Round 1 Interview Results DEV Slice (2026-10-28)

**Result:** `PHASE_4D_INTERVIEW_RESULT_DEV_WORKING`; `ROUND1_PASS_TO_OFFER_EXTENDED_WORKING`; `ROUND1_FAIL_TO_CANDIDATE_FAILED_WORKING`; `INTERVIEW_RESULT_PERSISTENCE_VERIFIED`; `BSO_SECURITY_ROLE_REMAINS_UNASSIGNED`; `VN_LMV_IT_PROTECT_CANDIDATE_CORE_DEV_KILL_SWITCH_ACTIVE`; `REAL_DATA_PROHIBITED`; `CANDIDATE_CORE_PRODUCTION_BACKEND_REMAINS_PENDING`. The existing `os_sr_intv` result fields and exact `srapp` Candidate Console resources are present in VN LMV IT. The authenticated-browser acceptance completed both result branches and verified persisted details and history after a full page reload.

The UI permits only Pass or Fail when the Candidate is `Round 1 Scheduled` and has a pending Round 1 schedule. It persists and reads back the result before attempting the Candidate transition, then creates Status History. The timestamp readback compares at second precision for the User Local Date/Time field and reports only failed check names. Browser writes remain nontransactional DEV technical debt: no automatic retry, compensation, deletion of a persisted result, or fabricated History occurs after partial failure.

The initial synthetic attempts, `CAND-00001019` and `CAND-00001020`, exposed a result-readback warning after their result rows persisted. Both remain `Round 1 Scheduled` (Pass and Fail result respectively); neither received terminal Status History. These partial fixtures were retained without retry or compensation and are not counted as successful branches. Replacement acceptance succeeded: `CAND-00001021` persisted Pass and advanced to `Offer Extended`; `CAND-00001022` persisted Fail and advanced to `Candidate Failed`. For both replacements, a full browser reload showed the Candidate status, schedule, result, timestamp, result notes, and terminal Status History.

Live aggregate readback for all four Phase 4D synthetic Candidates: Candidate / Call Log / Status History / Interview Schedule / Receipt = **4 / 4 / 14 / 4 / 0**. The two successful replacement branches alone account for **2 / 2 / 8 / 2 / 0**. Final states: 1019 Round 1 Scheduled / Pass partial; 1020 Round 1 Scheduled / Fail partial; 1021 Offer Extended / Pass; 1022 Candidate Failed / Fail.

`BSO-RS Support - BSO` remains unassigned and unchanged. Its Interview Schedule privileges are Create, Read, Append, and Append To at User (Basic); Write, Delete, Assign, and Share remain None. The browser acceptance does not establish effective BSO-role access; recording a result requires Write on the existing schedule row. No user/team membership or role privilege was changed.

The app refresh updated the exact changed web resources and performed one `PublishXml` scoped to `srapp` and its three web resources; no Site Map PATCH, `PublishAllXml`, package deployment, or automatic retry occurred. All 50 `ProtectCandidateCore` registrations remain inactive under the DEV kill switch. `ALM_SOURCE_SNAPSHOT_DEFERRED_DEV_ORIGIN_GUARD` remains deferred and is not a Phase 4D blocker.

**At Phase 4D closure:** the Interview Schedule Write privilege gap remained open and effective BSO access was not verified. Phase 4E below records the later minimum Write grant; the role remains unassigned and effective BSO access remains unverified.

## Phase 4C Round 1 Scheduling DEV Slice (2026-10-27)

**Result:** `PHASE_4C_ROUND1_SCHEDULING_DEV_WORKING`; `SCHEDULING_STORAGE_PROVISIONED`; `ROUND1_SCHEDULE_PERSISTENCE_VERIFIED`; `ROUND1_SCHEDULED_STATUS_VISIBLE`; `BSO_SECURITY_ROLE_UPDATED_UNASSIGNED`; `VN_LMV_IT_PROTECT_CANDIDATE_CORE_DEV_KILL_SWITCH_ACTIVE`; `CANDIDATE_CORE_PRODUCTION_BACKEND_REMAINS_PENDING`; `REAL_DATA_PROHIBITED`.

At Phase 4C, the approved DEV-only `os_sr_intv` Interview Schedule table in `os_sr_bso_rs_support` was UserOwned and table-audited, with required Candidate, TA, and Location lookups; Round 1 local Choice value `100000000`; User Local Start and End Date/Time; optional Notes; and no scheduling-status, result, offer, reschedule, or calendar fields. The environment-level audit setting remains unchanged and is not represented as enabled.

The published Candidate Management resource in exact `srapp` now persists the schedule and confirms it by readback before advancing the Candidate to `Round 1 Scheduled` and creating Status History. On any uncertain/partial direct-write outcome it does not automatically retry, compensate, or fabricate History; it reports a safe warning and refreshes server state. This remains DEV-only nontransactional technical debt. The UI requires an explicit End Time rather than assuming a duration and states that no calendar availability check or booking occurs.

Browser acceptance used one fresh synthetic Candidate with the existing `[DEV]` Position and Candidate Source. It recorded No Answer and Answered, moved through `Candidate Answered` and `Waiting Manual Scheduling`, then saved a future Round 1 schedule with the `[DEV]` TA and Location. After a full page reload, the schedule details, Candidate status, and histories remained visible. Search and status filtering worked; the Schedule action was hidden for a Candidate at `Candidate Answered` and after this Candidate reached `Round 1 Scheduled`; no arbitrary status editor was exposed. Acceptance-scope readback: Candidate / Call Log / Status History / Interview Schedule / Operation Receipt = **1 / 2 / 3 / 1 / 0**. Final Candidate status: **Round 1 Scheduled**.

The `BSO-RS Support - BSO` role now has only Create, Read, Append, and Append To on Interview Schedule at User (Basic) depth; Write, Delete, Assign, and Share remain None. The role remains unassigned. Its platform-default privileges remain `REVIEW BEFORE PRODUCTION`. No user/team role assignment was changed.

The Candidate Console refresh used two web-resource PATCHes, no Site Map PATCH, one scoped `PublishXml` for `srapp` and its three exact web resources, zero `PublishAllXml`, and zero automatic retries. No package was deployed. All 50 `ProtectCandidateCore` registrations remain inactive under the authorized DEV kill switch; Candidate Core production backend remains pending. Phase 4D had not started at this Phase 4C closure point; it was subsequently completed as documented above.

**ALM/privacy follow-up:** the unmanaged solution export was not retained in the repository. Its unpacked web resource contained the existing environment-specific origin used by the DEV-only target guard. Do not persist another source snapshot or replace that guard until an approved non-tenant-specific target-validation approach is available. No import, deployment, commit, or push occurred.

**At Phase 4C closure:** `PHASE_4D_INTERVIEW_RESULT_PASS_FAIL_DEV_SLICE` was the proposed next phase; subsequent completion is recorded in the newer sections above. Keep real data prohibited and do not treat this direct-write scheduling slice as production-ready.

## Phase 4B Reference and Security Validation (2026-10-27)

**Result:** `PHASE_4B_REFERENCE_AND_SECURITY_COMPLETE`; `SCHEDULING_STORAGE_NOT_PROVISIONED`; `BSO_SECURITY_ROLE_VALIDATED_UNASSIGNED`. In VN LMV IT, four synthetic `[DEV]` lookup rows are present for Position, Candidate Source, Location, and TA Directory. The published Candidate Management form loads the Position and Candidate Source choices; browser acceptance created one fresh synthetic Candidate using both and showed the saved references in the list and details. The Candidate was answered, then moved to `Waiting Manual Scheduling`; the one Call Log and both Status History transitions were visible. Search by Candidate Number and status filtering were verified.

`Schedule Round 1` is available only for a synthetic Candidate at `Waiting Manual Scheduling`. The form displays Candidate, TA, Interview Date, Start Time, Location, and Notes; the TA and Location selectors load the `[DEV]` rows. The save button is disabled with `SCHEDULING_STORAGE_NOT_PROVISIONED`. Live metadata inspection returned not found for the proposed `os_sr_irnd`, `os_sr_ires`, and `os_sr_vreg` tables and found no interview/scheduling persistence table, so no schedule was written and the Candidate remains `Waiting Manual Scheduling`. No schema was created and no scheduling completion is claimed. This acceptance created one Candidate, one Call Log, and two Status History rows; unrelated synthetic Candidates were not modified.

The existing `BSO-RS Support - BSO` role was re-read and its 17 intended business privileges still match the approved least-privilege baseline. The role remains unassigned. Five organization-level plug-in/SDK metadata Read defaults and four previously identified SharePoint-related defaults remain unchanged; all are classified `REVIEW BEFORE PRODUCTION`. No role, guard, package, or solution-schema changes were made in this task. **REAL DATA PROHIBITED.** `ProtectCandidateCore` remains disabled in VN LMV IT; Candidate Core production backend remains pending.

**Next:** provision scheduling storage only under a separately bounded schema task, then revalidate the BSO role privileges for the approved scheduling table. Do not assign the role or advance a Candidate to `Round 1 Scheduled` without durable scheduling evidence.

## Phase 4A Candidate Management DEV UI and BSO Role Baseline (2026-10-27)

**Result:** `PHASE_4A_CANDIDATE_UI_DEV_USABLE`; `CANDIDATE_SEARCH_AND_DETAIL_WORKING`; `RECORD_CALL_UX_WORKING`; `WAITING_MANUAL_SCHEDULING_TRANSITION_WORKING`; `BSO_SECURITY_ROLE_BASELINE_CREATED`. In the existing `srapp`, Candidate Management now supports candidate search and status filtering, detail and history panes, visible call entry, and the guarded `Candidate Answered -> Waiting Manual Scheduling` transition. Browser acceptance used one fresh synthetic Candidate: two Call Logs and two Status History rows were visible, and the final Candidate status was `Waiting Manual Scheduling`. Acceptance scope: Candidate / Call Log / Status History / Operation Receipt = **1 / 2 / 2 / 0**. No Receipt write occurred; arbitrary status editing is not exposed.

The Position and Candidate Source tables were readable but contained no rows during acceptance, so the optional lookup controls had no choices and selection of those references was not verified. Do not treat this as proof of lookup-selection acceptance.

The unassigned `BSO-RS Support - BSO` role was created in the current root Business Unit and added to the unmanaged `os_sr_bso_rs_support` solution; a read-only component check confirmed one Role component. The 17 requested business privileges were verified after reload: Candidate Create/Read/Write/Append/Append To, Call Log Create/Read/Append/Append To, and Candidate Status History Create/Read/Append/Append To at User (Basic) depth; TA Directory, Position, Candidate Source, and Location Read at Organization depth. No Operation Receipt privilege or Candidate/Call Log/Status History Delete privilege was set. No Customize, Publish, solution-administration, or environment-administration privilege was enabled in the role editor. The role editor also shows five platform metadata Read defaults; an earlier readback found four SharePoint-related platform defaults that were not exposed in the editor. Those defaults were not changed and must be reviewed before any assignment. **The role was not assigned to a user.** The role has not yet been exported into an unpacked repository solution snapshot.

The DEV direct-write fallback and `VN_LMV_IT_PROTECT_CANDIDATE_CORE_DEV_KILL_SWITCH_ACTIVE` remain in force. **REAL DATA PROHIBITED. MUST RESTORE GUARDS BEFORE SECURITY/PRODUCTION ACCEPTANCE.** Candidate Core production backend remains pending. At Phase 4A close, Phase 4B had not started; its later reference/security validation is recorded above. Role assignment still requires separate explicit approval.

## First Visible Vertical Slice — DEV Direct-Write Fallback (2026-10-27)

**Result:** `FIRST_VISIBLE_VERTICAL_SLICE_COMPLETE_DEV_DIRECT_WRITE_FALLBACK`. In the existing `srapp` Candidate Management page in VN LMV IT, one synthetic Candidate was created and displayed with its server-generated Candidate Number and `Need Call Candidate` status. The UI recorded No Answer without changing status, then Answered; the Candidate changed to `Candidate Answered` and visible Status History recorded `Need Call Candidate -> Candidate Answered`. Final GET-only reconciliation: Candidate / Call Log / Status History / Operation Receipt = **1 / 2 / 1 / 0**. Browser classifications: `CANDIDATE_MANAGEMENT_UI_WORKING`, `CREATE_CANDIDATE_WORKING`, `RECORD_CALL_WORKING`, `STATUS_HISTORY_VISIBLE`.

The approved DEV kill switch is active: all 50 live registrations whose handler type is `os_sr_cact.ProtectCandidateCore` are inactive (46 changed from active; four already-inactive steps were left unchanged). Both `os_sr_cact.ApplyCandidateAction` steps remain active. Total SDK message processing step count remained 38,478; active count changed from 38,474 to 38,428, exactly the 46 targeted state changes. No other registrations were changed. `VN_LMV_IT_PROTECT_CANDIDATE_CORE_DEV_KILL_SWITCH_ACTIVE`. **REAL DATA PROHIBITED. MUST RESTORE GUARDS BEFORE SECURITY/PRODUCTION ACCEPTANCE.** The detailed 50-step restoration baseline, original states, messages, entity filters, stages, modes, handler/assembly classification, and protected-property fingerprints is retained in the private session-state file `vn-lmv-it-protectcandidatecore-baseline-20261027.json` (no GUIDs or raw configuration).

The visible UI is labeled `VN LMV IT — DEV DIRECT WRITE` and `PROTECTCANDIDATECORE DISABLED — NOT PRODUCTION`; creation is gated to `[SYNTHETIC-E2E]` names and `.invalid` email addresses. The list filter’s Dataverse `startswith` query did not match the bracketed synthetic prefix; it was corrected to query `.invalid` addresses and enforce the synthetic-name gate client-side. Direct writes use the model-driven app Web API and are only an isolated DEV fallback. No Candidate Core Custom API, `os_sr_devcs`, package deployment, or `PublishAllXml` was used. **Candidate Core production backend remains pending; this milestone is not production-ready.**

## Fast Track MVP Runtime Stop (2026-10-26)

**`CREATECANDIDATE_RUNTIME_FAILURE` — exact safe rejection: `DIRECT_WRITE_GUARD_REJECTED:UNSUPPORTED_PROTECTED_WRITE:CC_CREATE_CANDIDATE:0x80040265`.** The owner-authorized MVP change removed marker and runtime registration-metadata lookup as required authorization predicates. Child write mapping is source-known; bounded `os_sr_cact` ancestor predicates and the exact ActionType/write allowlist remain. The ActionType/write allowlist was not broadened. The existing unsigned `os_sr_cact_pkg` 1.0.0 was updated once; identity, package-backed handler, 50 package-backed guards, API/schema, trace-Off, and no-Profiler gates reconciled immediately afterward.

The fresh pre-dispatch inventory resolved 50/50 guard registrations: six canonical pairs, 42 unsupported pairs, and two relationship guards; zero unresolved and zero contradictory mappings. This is a topology/inventory result, not the MVP runtime classifier. The normalized inventory SHA-256 is `070a6be1d49d3d0d831df757d470024a37283312749e8b19a1a5615b7ecc7480`.

Exactly one synthetic CreateCandidate was dispatched after the package update. It failed at `CC_CREATE_CANDIDATE` with the exact safe category above; Custom API invocations: 1; automatic retries: 0. One subsequent GET-only reconciliation confirmed Candidate / Call Log / Status History / Receipt counts remained **0 / 0 / 0 / 0**. No RecordCall matrix, second package update, direct-write canary, flow, UI change, or publication was performed. Local DLL SHA-256: `62D8B4426A3060B3CD473A440AE9DF70FF6543C74064A6B0C610815882F41425`; dispatched unsigned package SHA-256: `277F02E13A2E223698EB1899AA5703231447062D45D7A93C0476148577B10F4B`. Dataverse package bytes were not independently readable, so the hash identifies the local artifact, not a byte-for-byte server read-back.

The requested DEV-flow fallback was not implemented: direct Candidate/Call/History writes would still encounter `ProtectCandidateCore` without a trusted `os_sr_cact` ancestor, while that same API path was just rejected. No guard bypass, flow-owner impersonation, or second backend was introduced. Follow-up read-only tooling listed 34 cloud flows; no names or descriptions matched Candidate, Record Call, Status History, DEV/TEMP, BSO-RS, or `os_sr`, which does not exclude a relevant flow under another name. A later authenticated maker-session check confirmed `srapp` is accessible but has only Administration and reference-data pages; no Candidate, Call Log, or Status History page exists. Its embedded Flows view exposed list/filter controls but no authoring control, and the displayed My flows were document-automation flows. The separate Power Automate maker URL still redirected to Microsoft sign-in. A page without an operational backend would not meet acceptance, so no page was uploaded or published. The visible UI criterion is unmet; Phase 3D MVP runtime acceptance and the UI/security iteration are not complete. See the [runtime report](PHASE_3D_CANDIDATE_CORE_RUNTIME_ACCEPTANCE_REPORT.md) and [Candidate UI implementation note](CANDIDATE_UI_IMPLEMENTATION_NOTE.md).

Local validation after the changes: engine 141 assertions; SDK guard 303 assertions; all 12 PowerShell suites passed; all 11 scripts parsed; unsigned package rebuilt and passed 12 package assertions; `git diff --check` passed. No signing key was accessed.

## Historical Phase 3D-R4O Server-Registration Classifier Runtime Result (2026-10-26)

**`CREATECANDIDATE_RUNTIME_FAILURE` — exact safe rejection: `DIRECT_WRITE_GUARD_REJECTED:UNSUPPORTED_GUARD_REGISTRATION:CC_CREATE_CANDIDATE:0x80040265`.** The previous `OTHER_PROTECTED_WRITE` result showed runtime-shape inference was inadequate. Source reconciliation already proved Candidate Create and Receipt Create were in the exact ActionType/write allowlist; that allowlist was not broadened. The R4O classifier derived from server-owned `OwningExtension` step metadata. That approach is superseded for the MVP by the later bounded-ancestor/source-known classifier described above. The ActionType/write allowlist and verified ancestor/action trust remain separate.

The existing package was updated once, and one synthetic CreateCandidate was rejected. Post-call counts were not read in that R4O run; the later Fast Track run's 0/0/0/0 count readback is recorded above. The R4O inventory and local artifact evidence remain in the [Phase 3D report](PHASE_3D_CANDIDATE_CORE_RUNTIME_ACCEPTANCE_REPORT.md).

## Prior R4O Write-Context Runtime Attempt (2026-10-26)

**`CANDIDATE_CORE_WRITE_CONTEXT_FAILURE_UNRESOLVED`.** Static source reconciliation proved CreateCandidate's sequence is receipt read -> Candidate Create -> Receipt Create. Both required pairs were already allowed; no unique static cause of the earlier unsupported-context rejection was proven. The exhaustive eight-action matrix narrowed an unrelated overbroad receipt cell group for the four current fail-closed actions; no allowlist was broadened and server-owned ancestor/OwningExtension trust is unchanged.

One existing diagnostic package update returned HTTP 204 and exact topology reconciled. One minimal synthetic CreateCandidate returned HTTP 400 / `0x80040265` with `DIRECT_WRITE_GUARD_REJECTED:UNSUPPORTED_CORE_WRITE_CONTEXT:CREATE_CANDIDATE:OTHER_PROTECTED_WRITE:CC_CREATE_CANDIDATE:0x80040265`. The broad write code still does not prove a deterministic exact pair. The R4O stop rule was applied: no second repair, update, call or matrix. The attachment's conflicting diagnostic update ceiling was handled conservatively as one update.

Pre/post/final Candidate / Call Log / History / Receipt counts remained 0/0/0/0; retries 0. Final read-only checks verified unchanged API/package-backed handler/types and 50 guards, trace setting Off, and no active Candidate Core Profiler wrappers. Live direct-write canary was not executed; SDK negative coverage remains. Local engine 141, SDK 326, all 12 PowerShell suites/1,140 assertions, unsigned Rebuild/package validation, parsing and privacy/link/diff checks passed.

The [runtime report](PHASE_3D_CANDIDATE_CORE_RUNTIME_ACCEPTANCE_REPORT.md) contains the exact source-derived ActionType/write matrix, receipt replay/failure semantics, diagnostic result and artifact hashes. Phase 3D-R4O remains incomplete; no new readiness phase or UI/security phase transition was created. No trace/Profiler/schema/Choice/API/security/app/audit/publication/registration/legacy/signing-key changes, commit or push occurred.

## Verified Server-Owned Ancestor Acceptance Attempt (2026-10-26)

**`CANDIDATE_CORE_TRUST_MODEL_FAILURE:UNSUPPORTED_CORE_WRITE_CONTEXT`.** Following explicit owner architecture approval, the guard now uses verified server-owned API ancestor/OwningExtension registration rather than a required SharedVariables marker. Calling-user read-only step -> handler type -> assembly -> existing package validation is fail-closed, with a bounded one-minute positive cache. The marker is retained only as non-authoritative evidence. Legacy handler rollback also requires matching guard rollback; Receipts remain append-only.

Fresh exact schema/API/package/50-guard gates, Active Receipt key, trace Off, no active Candidate Core Profiler wrappers, PAC/WhoAmI agreement and 0/0/0/0 passed. Exactly one existing-package update returned HTTP 204 and topology reconciled. One minimal CreateCandidate returned HTTP 400 / `0x80040265` / `DIRECT_WRITE_GUARD_REJECTED:UNSUPPORTED_CORE_WRITE_CONTEXT:CC_CREATE_CANDIDATE:0x80040265`. Pre/post/final counts were 0/0/0/0. Automatic retries: 0. The exact nested cause is not established; no second speculative repair/deployment/call or matrix ran.

Final read-only reconciliation confirmed package-backed handler/types, all 50 guards, unchanged API, trace setting Off and no active Candidate Core Profiler wrappers. No safe existing live direct-write negative runner was found; live direct-write rejection was not tested in this failed acceptance run. Local engine 109 and SDK 202 assertions, all PowerShell suites, unsigned Rebuild/package validation, script parsing and privacy/link/diff checks passed. See the [runtime report](PHASE_3D_CANDIDATE_CORE_RUNTIME_ACCEPTANCE_REPORT.md) for hashes, exact boundaries and reporting-only corrections.

Phase 3D is not complete or runtime accepted. No trace-setting/Profiler/metadata/security/app/audit/publication/legacy/signing-key changes, commit or push were performed by the assistant.

## Earlier Phase 3D-R4M Fast-Track Predicate Localization (2026-10-26)

**`CANDIDATE_CORE_GUARD_FAILURE_LOCALIZED` - `MARKER_MISSING`.** The owner-authorized diagnostic-only build preserves every trust predicate, private marker requirement, direct-write rejection and bounded ancestor traversal. One existing unsigned `os_sr_cact_pkg` v1.0.0 content update returned HTTP 204; package/API/type identities and all 50 package-backed guard protected properties reconciled exactly.

One minimal synthetic CreateCandidate returned HTTP 400 / `0x80040265` with `DIRECT_WRITE_GUARD_REJECTED:CANDIDATE_CREATE:TRUSTED_PARENT:MARKER_MISSING:CC_CREATE_CANDIDATE:0x80040265`. The ancestor passed all predicates before marker presence; marker type/fingerprint checks were not reached. Pre/post counts were 0/0/0/0. Source confirms the marker is written before the protected service call, but the cause of its absence in the platform ParentContext is not proven. No speculative propagation fix or marker bypass was made.

Totals for this fast-track authorization: package updates 1; CreateCandidate dispatches 1; automatic retries 0; second correction cycle and matrix not reached. Final read-only reconciliation: storage/API/package topology exact, all 50 guard fingerprints exact, trace setting Off (0), no active Candidate Core Profiler wrappers, and 0/0/0/0. No trace-setting/Profiler/metadata/security/app/audit/publication/legacy/signing-key changes, commit or push.

Local validation passed: engine 109, SDK 178, 12 PowerShell suites/1,134 assertions, unsigned Rebuild/package validation and script parsing; privacy/diff checks passed. Phase 3D remains blocked, not runtime accepted or complete. See the [runtime acceptance report](PHASE_3D_CANDIDATE_CORE_RUNTIME_ACCEPTANCE_REPORT.md) for the ordered predicate map, artifact hashes, evidence limits and exact test scope.

## Earlier Phase 3D-R4M Temporary Exception Trace Capture (2026-10-26)

**`R4M_TRACE_EVIDENCE_INSUFFICIENT`.** The owner explicitly approved one bounded synthetic CreateCandidate with organization Plugin Trace Log temporarily changed from Off (0) to Exception (1), then restored to Off (0). Fresh PAC/WhoAmI agreement, existing package-backed ApplyCandidateAction topology, all 50 package-backed ProtectCandidateCore guards, no active Candidate Core Profiler wrapper, and 0/0/0/0 Candidate / Call Log / Status History / Receipt counts passed. The initial trace setting was exactly 0.

One enable write was followed by readback 1. Exactly one minimal synthetic CreateCandidate was dispatched with no optional inputs; HTTP 400 / `0x80040265` resulted. Automatic retries were 0. Immediate post-call counts remained 0/0/0/0. One mandatory restore write ran in `finally`; readback positively confirmed 0. No further runtime call occurred.

The immediate query returned no traces. One GET-only follow-up after restoration found two relevant records in the bounded diagnostic window (including assembly-qualified type-name matching):

| TypeName | MessageName | Depth | Mode | Sanitized trace markers |
|---|---|---|---|---|
| `os_sr_cact.ProtectCandidateCore` | `Create` | 2 | 0 (synchronous) | `CC_GUARD_TRUSTED_PARENT_NOT_FOUND:ANCESTOR_HOPS:1` |
| `os_sr_cact.ApplyCandidateAction` | `os_sr_cact` | 1 | 0 (synchronous) | `CC_STAGE:CC_READ_RECEIPT`; `CC_STAGE:CC_CREATE_CANDIDATE`; `CC_SERVICE_FAULT:CC_CREATE_CANDIDATE:0x80040265` |

The trace proves package-backed guard execution emitted the expected R4M bounded-search marker and found no accepted trusted parent in one searched ancestor. It does not expose marker presence/location, ancestor MessageName/Stage/transaction/actor properties, or fingerprint equality. It cannot distinguish a missing marker, ancestor-shape mismatch, or fingerprint mismatch; none is claimed proven. No local source correction, rebuild, repair tests, or deployment was warranted. No Profiler operation, package update, handler/guard PATCH, schema/API/security/app/audit/publication change, legacy assembly change, signing-key access, commit, or push occurred. Final organization trace setting: **0 - Off**. See the [runtime acceptance report](PHASE_3D_CANDIDATE_CORE_RUNTIME_ACCEPTANCE_REPORT.md).

## Phase 3D-R4M-P Historical Profiler Installation Attempt (2026-10-26)

This installation-attempt disposition is historical: later live checks verified the installed Profiler type and owner-configured wrappers. Cleanup subsequently verified no active Candidate Core wrapper and the original Candidate Create guard protected-property fingerprint and package-backed handler exact. Profiler was not uninstalled. The current trace-only diagnostic above did not use Profiler.

The owner explicitly approved installing Microsoft Plug-in Profiler in VN LMV IT for the existing R4M diagnosis. Installation approval is no longer missing. PAC target checks matched the confirmed environment. The installed Microsoft PRT 9.1.0.235 was launched; this session has no desktop UI control for its Install Profiler command.

An alternative PAC installation was attempted once using the untouched `PluginProfiler.Solution.zip` extracted from the official PRT `PluginProfiler.Solution.cab`. Its manifest identified managed Solution `PluginProfiler` version 2.0.0.0, publisher `mbs`. `pac solution import` was run against the explicit confirmed target without publication, overwrite, dependency-bypass, or plug-in activation flags. Dataverse rejected assembly import: `PluginProfiler.Plugins cannot be installed this way. Please use a microsoft signed solution file to install a microsoft signed assembly`. No signing bypass or import retry was attempted. Fresh post-failure reads returned no `PluginProfiler` Solution and no assembly name containing `profiler`; installation is not verified and the profiler is not available for capture.

Disposition: `PLUGIN_PROFILER_INSTALLATION_FAILED_MICROSOFT_SIGNED_SOLUTION_REQUIRED`. The next supported action is Install Profiler through the Microsoft PRT UI under the existing installation approval, followed by live reconciliation. Diagnostic runtime calls: 0; invocation retries: 0. No profiling was started, no Candidate Core package/handler/guard was changed, no source repair was made, and no commit or push occurred. Business counts were not freshly queried in this installation attempt. No root cause or context capture is claimed.

## Phase 3D-R4M Execution-Context Capture Installation Gate (2026-10-26)

**`PLUGIN_PROFILER_NOT_INSTALLED_REQUIRES_ENVIRONMENT_APPROVAL`.** Under the owner's separate R4M diagnostic authorization, a fresh read-only PAC identity check matched the confirmed VN LMV IT target. Environment-targeted FetchXML queries returned no Solution whose unique name or display name contained `profiler` and no PluginAssembly whose name contained `profiler`. Microsoft Plug-in Profiler was not found installed; the installation gate stopped this continuation.

No Profiler installation/import, profiling start/stop, registration modification, diagnostic CreateCandidate invocation, package update, source correction, rebuild, commit, or push occurred. Diagnostic runtime calls: 0; invocation retries: 0. No context was captured, so marker location and the exact live failed predicate remain unproven. No registration restoration was needed. The diagnostic invocation authorization remains unused and gated on Profiler availability; installation requires separate environment approval. No new backend phase was created.

The previous runtime classification and package disposition below remain unchanged. Business/evidence counts were last verified as 0/0/0/0 after the prior rejected acceptance call; they were not re-counted during this installation-gate-only check. Organization auditing remains an external release prerequisite, not the reason for this diagnostic stop. The subsequent owner approval and installation attempt above supersede this section's missing-approval disposition.

## Phase 3D-R4M Package Update Accepted; Caller-Marker Runtime Failure (2026-10-26)

**Runtime classification: `PACKAGE_GUARD_PARENT_CONTEXT_FAILURE`. Package disposition: `PACKAGE_UPDATE_ACCEPTED_CONTENT_NOT_BYTE_RECONCILABLE`.** The earlier R4M stop was a `STALE_AUDIT_GOVERNANCE_GATE`: disabled organization auditing does not block the explicitly authorized bounded synthetic Candidate Core acceptance. Auditing remains disabled and unchanged as an external governance/release prerequisite before real candidate rollout. No real candidate data, CV, phone, production email, or real-person reference data is permitted.

R4M's unsigned local correction and artifact validation were already complete. Fresh live reconciliation before deployment matched VN LMV IT and the confirmed organization, the existing package, package-backed handler/types, all 50 package-backed guard registrations, the unchanged API contract, Candidate Core schema, Active Operation Receipt key, and zero Candidate / Call Log / Status History / Receipt rows. The audit setting read as disabled; this was not a runtime gate.

The existing `os_sr_cact_pkg` was updated once by a package-content PATCH; the service returned HTTP 204. No package was created. GET reconciliation retained the same package identity, unique name and version, package-backed assembly/types, handler, and guard topology. Under the supported Dataverse package model, PluginPackage stores the uploaded package and related PluginAssembly rows are managed by Dataverse; standard GET need not expose deployed bytes, and PluginAssembly `modifiedon` need not advance after each package update. The previously observed assembly timestamp (`2026-10-25T08:37:19Z`) older than package `modifiedon` (`2026-10-26T08:45:32Z`) is informational, not a failed reconciliation predicate. Exact deployed-byte equivalence remains unavailable. Package disposition: `PACKAGE_UPDATE_ACCEPTED_CONTENT_NOT_BYTE_RECONCILABLE`; no uncertain write outcome occurred.

Fresh guarded preflight matched PAC and WhoAmI to VN LMV IT, confirmed package-backed `ApplyCandidateAction` and `ProtectCandidateCore`, all 50 package-backed guards, unchanged API contract, exact Candidate Core and child-table schema, Active Operation Receipt key, and zero Candidate / Call Log / Status History / Receipt rows. Organization auditing was read as disabled and was not a runtime blocker.

The distinct R4M runtime authorization was consumed by exactly one synthetic CreateCandidate request containing ActionType, a fresh CorrelationId, `[SYNTHETIC-E2E] Candidate Core Acceptance`, and a reserved `.invalid` email, with no optional parameters. It returned HTTP 400 / `0x80040265` / `DIRECT_WRITE_GUARD_REJECTED:CANDIDATE_CREATE:CALLER_MARKER:CC_CREATE_CANDIDATE:0x80040265`, exactly the historical R4L diagnostic and without R4M-specific parent-context evidence. This is behavioral evidence from the package-backed API path, but the identical R4L failure makes it inconclusive as to whether the R4M code is active. Automatic retries: 0. The runtime matrix was not invoked. Fresh GET-only post-rejection reconciliation again confirmed the package-backed handler, all 50 guards, and 0/0/0/0 business/evidence rows. No Candidate row was created.

This behavior does not distinguish active R4M code whose bounded-parent fix remains insufficient from a package activation/cache issue. Preserve the runtime journal and consumed lock. Do not repeat the package update, retry, or invoke another API. The next diagnostic is Plug-in Profiler/context capture to inspect the sanitized ParentContext chain and trusted marker propagation; do not make speculative source or package changes. No handler/guard/API/schema/Choice/security/app/audit-setting/publication/legacy-assembly change, signing-key access, commit, or push occurred.

Local artifact evidence submitted: DLL SHA-256 `1d32def744252c4bc4f829455f0cb89bdbb656b79cfce69f840d0de3f4236f8e`; package SHA-256 `16d3adf6146edbcb22669c93a6bc33ef7cd8b062948108ee9a5cbee98ab3d5de`; five-entry inventory SHA-256 `b2b341b52d1f19ed63efbb48fde82f0df18dd07db51f29312fa566608f1ee562`. These identify the validated local submission; deployed bytes are not readable through standard GET. Previously recorded local validation passed: unsigned package build; Candidate Core harness (109 assertions); SDK guard harness (140 assertions); 12 PowerShell suites (1,134 assertions); all 11 scripts parsed; link, privacy, and diff checks. No code or package was rebuilt in this continuation. The legacy signed harness and signing key were not used.

## Phase 3D-R4L Historical Guard Cutover and CreateCandidate Failure (superseded by R4M, 2026-10-26)

**`CREATECANDIDATE_RUNTIME_FAILURE` — all 50 Candidate Core direct-write guard EventHandlers were migrated to the existing package-backed guard and GET-reconciled. The single authorized CreateCandidate dispatch was rejected by the package guard with `CALLER_MARKER`; no runtime-matrix action followed.**

The R4L PAC/WhoAmI guards matched the owner-confirmed VN LMV IT target. The pinned rollback map covered 50 guard steps. One initial EventHandler PATCH returned HTTP 204; its immediate check was marked failed because the journal cast a null configuration hash to an empty string. Handler identity, protected-property fingerprint, and Solution membership matched. A fresh GET-only reconcile confirmed all protected properties, configuration fingerprints, memberships, and the one-package/49-legacy topology. The local journal was preserved; its null-to-empty comparison was corrected without changing the rollback map.

The first continuation reconciled 14 additional handler PATCHes, then stopped at journal persistence with one reserved-but-undispatched step and 34 untouched steps. A fresh journal-aware GET-only reconciliation matched every dispatched step to the live handler. The reserved step had no HTTP status or readback and was not sent. A second continuation preflight initially stopped on a local script variable collision before dispatch; after correction, journal-aware reconciliation passed again. The final continuation sent the remaining 35 EventHandler PATCHes exactly once each and reconciled all 50 as package-backed. Across the cutover: 50 EventHandler PATCHes, 0 rollback PATCHes, and 0 automatic retries. The final continuation reported 574 GETs and 35 PATCHes; the earlier continuation reported 14 PATCHes. No package, API, schema, Choice, security, app, publication, audit-setting, or legacy-assembly writes occurred.

Fresh runtime preflight required all 50 package-backed guard steps and found 0 Candidates / 0 Call Logs / 0 Status History / 0 Receipts. The one R4L runtime authorization then dispatched CreateCandidate once using the synthetic `[SYNTHETIC-E2E] Candidate Core Acceptance` name, a reserved `.invalid` address, a fresh CorrelationId, and omitted CandidateId and ExpectedStatus. The API returned HTTP 400 / `0x80040265` / `DIRECT_WRITE_GUARD_REJECTED:CANDIDATE_CREATE:CALLER_MARKER:CC_CREATE_CANDIDATE:0x80040265`. The runtime journal records one rejected dispatch, zero retries, and no persisted CandidateId. A fresh GET-only post-failure preflight again found 0/0/0/0 and all 50 package-backed guard steps. The remaining runtime matrix was not invoked.

No rollback was performed: the same CreateCandidate operation had already been rejected under the legacy guard during R4K, so this result does not prove that the guard-step cutover introduced a regression. The specific marker rejection is now localized, but the live evidence does not establish whether the operation handler failed to set the marker or Dataverse did not propagate it to the guard context. The R4L one-shot runtime authorization is consumed. Do not retry CreateCandidate or the runtime matrix; any marker remediation or further live invocation requires a new bounded authorization. Full evidence is recorded in the [Phase 3D runtime acceptance report](PHASE_3D_CANDIDATE_CORE_RUNTIME_ACCEPTANCE_REPORT.md).

## Phase 3D-R4K Guard-Diagnosed CreateCandidate Stop (historical; superseded by R4M, 2026-10-26)

**`CREATECANDIDATE_RUNTIME_FAILURE` — the latest unsigned diagnostic package was rebuilt and updated in place once; its one authorized CreateCandidate dispatch was rejected by the retained legacy direct-write guard. No retry or runtime-matrix operation followed.**

The guarded PAC and Dataverse identity checks matched the owner-confirmed VN LMV IT target. Fresh pre-update and immediate post-update preflights reconciled the single existing `os_sr_cact_pkg` v1.0.0, package-backed `ApplyCandidateAction` and `ProtectCandidateCore` types, unchanged 13-parameter Custom API contract, active handler mapping, and 0 Candidates / 0 Call Logs / 0 Status History / 0 Receipts. The package update used PAC CLI once; package identity/version and handler topology remained unchanged. A fresh post-failure count-only reconciliation again returned 0/0/0/0.

The synthetic CreateCandidate request omitted CandidateId and ExpectedStatus and used the guarded runner's reserved `.invalid` address and fresh CorrelationId. Its single dispatch returned HTTP 400 / `0x80040265` with the safe diagnostic `DIRECT_WRITE_GUARD_REJECTED:LEGACY_GENERIC_GUARD:CC_CREATE_CANDIDATE:0x80040265`. This locates the rejection at Candidate creation under the retained legacy guard, but the deployed generic guard response does not reveal which guard predicate failed. The stage diagnosis was not sufficient evidence for a deterministic package-only repair. No second package update, CreateCandidate call, or later runtime-matrix operation was made during R4K. Package updates: 1; CreateCandidate calls: 1; automatic retries: 0.

The unsigned local artifact is `os_sr_cact_pkg` v1.0.0. DLL SHA-256: `fd5f46e9d2e9388c7f5fefb90dc327ef9d1d40d241b5897c7e2913a92f2113b0`; package SHA-256: `f0403d61e3cfa92595e469e1332716a609c8d597c9d047bfc8bcb9a9379941b8`; five-entry inventory SHA-256 (sorted `path|uncompressed length|compressed length` lines joined by LF): `9df64f69b291f880e4d379899729f46196c6626a1f71658f6cad3f3d0be0fe92`. These are local artifact hashes, not an independently read-back hash of deployed package bytes. The deployment script's frozen artifact pins now match this built package. Local validation: build succeeded with 0 warnings/errors; Candidate Core engine harness 109 assertions; SDK harness 117 assertions; all 10 PowerShell suites passed (1,108 assertions); 20 scripts parsed; package-content, privacy, relative-link, and `git diff --check` validations passed.

No schema, Choice, API, privilege/security, app, audit setting, publication, handler registration, or legacy assembly was changed. Full evidence is in the [Phase 3D report](PHASE_3D_CANDIDATE_CORE_RUNTIME_ACCEPTANCE_REPORT.md).

## Phase 3D-R4J Operation-First Input Projection and Runtime Stop (2026-10-25)

**`CREATECANDIDATE_RUNTIME_FAILURE_UNRESOLVED` — the operation-first SDK adapter correction passed local validation, and the existing unsigned `os_sr_cact_pkg` was updated exactly once. Its single CreateCandidate invocation returned HTTP 400 / `0x80040265` / `DATAVERSE_OPERATION_REJECTED`. That sanitized diagnostic does not prove a deterministic local defect; no second invocation or later runtime-matrix operation occurred.**

`ApplyCandidateAction` previously copied the complete SDK `InputParameters` collection into `ActionRequest`, whose operation allowlist could reject non-applicable defaults. The adapter now identifies the action first and projects only applicable Custom API parameters. The 13-parameter SDK-boundary test proves saturated CreateCandidate defaults/wrappers are ignored and its persisted fingerprint equals the minimal applicable-input request. CreateCandidate's applicable inputs remain strictly validated; existing-record ExpectedStatus rules and workflow behavior remain unchanged. R4I raw SDK inputs were not captured, so this resolves a reachable local `UNEXPECTED_INPUT` path but does not prove the precise cause of the earlier live error. R4J's new generic service-fault diagnostic does not justify another local correction.

PAC identity and guarded Dataverse WhoAmI matched the owner-confirmed VN LMV IT target. Fresh reconciliation retained the same existing package identity/version and package-backed handler/guard types; the exact 13-parameter API contract and Candidate Core schema reconciled, and the Operation Receipt alternate key was Active. The package's metadata modification time advanced after the one PAC CLI update. No handler patch, schema, Choice, API, security, app, publication, legacy assembly, or signing-key change occurred.

Submitted local unsigned artifact hashes: DLL `7b819af8ad625c4543a355b5f3106ae63e1298f9e9226e7e45d7f800c70e1b48`; package `f0694ea17ec0ddf1c08bd6aa34dbc35a16cae060c92ca334b6d20286fad65b06`; five-entry inventory fingerprint `92e1661c906e77947280d76e39be7e17265facb80d6e3fae2ec21fc5931a53d8`. Embedded DLL hash matches; deployed package bytes were not independently hashed.

The single synthetic request used only ActionType, fresh CorrelationId, synthetic CandidateName, and a reserved `.invalid` CandidateEmail. Its payload SHA-256 is `c6e7bb97710dc76e142dc76698020ae186d55cb00b7af50622eeac09e88f5c91`. The response was `DATAVERSE_OPERATION_REJECTED`, without a stage/parameter diagnostic. Fresh post-failure count-only reads found 0 Candidates / 0 Call Logs / 0 Status History / 0 Receipts. CreateCandidate calls: 1; package updates: 1; automatic retries: 0. The rest of the runtime matrix was not run. Further runtime work requires a new owner authorization. Full evidence is in the [Phase 3D report](PHASE_3D_CANDIDATE_CORE_RUNTIME_ACCEPTANCE_REPORT.md).

## Phase 3D-R4I Optional Guid Normalization and SDK Adapter Acceptance (2026-10-25)

**`CREATECANDIDATE_RUNTIME_FAILURE` — one in-place update of the existing unsigned `os_sr_cact_pkg` completed; the single authorized CreateCandidate call returned HTTP 400 / `0x80040265` / `UNEXPECTED_INPUT`. No retry or later runtime-matrix operation occurred.**

The optional `PositionId` and `CandidateSourceId` Guid inputs now normalize absent/null/empty values to omission for creation; malformed runtime types receive parameter-specific rejection, valid Guids remain lookup references, and UpdateCandidate's explicit-null clearing/status behavior is preserved. The SDK adapter harness now builds against the unsigned package source, without accessing the protected legacy signing key.

The local unsigned package is `os_sr_cact_pkg` v1.0.0 with the approved five-entry inventory. DLL SHA-256: `ba2a12a6e99242fabff375ed7272f334477769bdaf4cc33cc665c223db242043`; package SHA-256: `f70b76dafc5f27477b782950edabcf761391d470cdaacbb9cbc2256c5a0fbfa1`; inventory fingerprint: `3a2667983f044e9b1e611d493adf991c17808af925fb406bc758e6364440fc4e`. PAC CLI updated the existing package once (exit code 0, automatic retries 0). Fresh GETs retained the same package identity/version, package-backed assembly and handler/guard types, and unchanged API contract. The package modified time advanced; assembly metadata modified time was unchanged. Package content is not exposed by GET, so a deployed binary hash is unavailable.

Pre- and post-update gates verified VN LMV IT identity, exact Candidate Core schema, Active Operation Receipt key, package-backed handler, all 13 Custom API request parameters, and 0 Candidates / 0 Call Logs / 0 Status History / 0 Receipts. A fresh post-failure read again found 0/0/0/0. The CreateCandidate HTTP payload omitted CandidateId, ExpectedStatus, PositionId, and CandidateSourceId; the request fingerprint is `6dbff488be11058737c499f3b8a3766130d469c7d7fa0d7a79de30ab18ccbdfa`. Raw plug-in InputParameters were not captured, so the `UNEXPECTED_INPUT` source is unproven. No Candidate Number or business/evidence row was created. The remaining runtime matrix is stopped pending new authorization. No handler cutover, schema, security, app, audit-setting, publication, or legacy-assembly write occurred.

Validation: unsigned package rebuild succeeded with 0 warnings/errors; engine harness 109 assertions; SDK adapter harness 86 assertions; 10 PowerShell suites 1,106 assertions; 20 PowerShell scripts parsed; package checks, changed-document links, privacy scan, and `git diff --check` passed. Full evidence is in the [Phase 3D report](PHASE_3D_CANDIDATE_CORE_RUNTIME_ACCEPTANCE_REPORT.md).

## Phase 3D-R4H INVALID_LOOKUP Diagnosis (2026-10-25)

**`INVALID_LOOKUP_UNRESOLVED` — read-only diagnosis complete; no package update, fixture, or runtime retry.** Fresh guarded identity matched VN LMV IT. The package-aware runtime preflight confirmed `os_sr_cact.ApplyCandidateAction` remains package-backed and Candidate, Call Log, Candidate Status History, and Operation Receipt counts are 0/0/0/0. Fresh live request-parameter records show `PositionId` and `CandidateSourceId` are optional Guid parameters with no `LogicalEntityName`; current Candidate schema marks their lookups optional. Assigned TA is not a CreateCandidate input. The private API is not exposed as an Action/ActionImport in `$metadata`, and no matching `INVALID_LOOKUP` trace was found.

The known local `INVALID_LOOKUP` throw branch rejects a present profile lookup value when it is not a non-empty .NET Guid. R4G's recorded request builder omitted all lookup parameters, but raw plug-in `InputParameters` were not captured, so the matching branch cannot be established as the live failure source. No local code correction, package update, synthetic lookup fixture, or R4H business API invocation was made. The remaining runtime matrix stays stopped. Full contract and handover evidence are in the [Phase 3D report](PHASE_3D_CANDIDATE_CORE_RUNTIME_ACCEPTANCE_REPORT.md).

## Phase 3D-R4G Active Package Update and CreateCandidate Acceptance (2026-10-25)

**`CREATECANDIDATE_RUNTIME_FAILURE` — one in-place package update and one rejected CreateCandidate invocation; stop without retry.** PAC identity and guarded WhoAmI matched VN LMV IT and the expected user. Fresh GET reconciliation confirmed the existing unsigned `os_sr_cact_pkg` v1.0.0, package-backed assembly/types, unchanged API contract, Candidate Core schema, Active receipt key, and package-backed handler. The package was updated exactly once with PAC CLI `pac plugin push`; the ambiguous PRT Update form was closed without saving. Package identity and handler topology reconciled after the update, and no handler PATCH or legacy assembly update occurred.

Local unsigned artifact hashes (not proof of deployed bytes): DLL `c1ff0d21d72b2d10f92bf12d02fd381df2b5c16eb3e7b549fb2bcd4ce783f5c9`; package `4729700e36fa384ae7909c14a2bfee2cf1da8592503292511597121668eebd79`; five-entry inventory fingerprint `f0a38e99466fe5d8ea66a2709495970f04da53a09c747f02a19e6b635168fc97`. Dataverse GET did not expose package content, so deployed binary hashes are unknown.

The pre-update and post-update/post-failure count-only gates each found 0 Candidates, 0 Call Logs, 0 Candidate Status History rows, and 0 Operation Receipts. The one synthetic CreateCandidate request omitted CandidateId and ExpectedStatus and was rejected with HTTP 400 / `0x80040265` / `INVALID_LOOKUP`; its request fingerprint is recorded in the [Phase 3D report](PHASE_3D_CANDIDATE_CORE_RUNTIME_ACCEPTANCE_REPORT.md). The cause remains unknown. The journal records one dispatch and zero retries. No Candidate Core matrix action after CreateCandidate was run. The R4F `LIVE_RUNTIME_BASELINE_DRIFT` label is superseded: the package-backed handler was the correct live baseline, not a package defect. No further runtime call is authorized by the consumed R4G run.

## Phase 3D-R4F CreateCandidate ExpectedStatus Ignore Contract (2026-10-25)

**Local correction and unsigned package validation complete; prior drift label superseded by R4G owner correction.**

The R4E error occurred even though the Web API request omitted ExpectedStatus. The plug-in's raw InputParameters were not captured, so the cause of the non-null value observed by the R4E implementation remains unresolved. R4F applies the approved creation semantics: ExpectedStatus has no meaning for a record that does not yet exist. `ActionRequest` now handles ExpectedStatus only after recognizing CreateCandidate; it ignores absent, null, default, valid, unsupported, and wrapped values for creation and excludes the field from normalized Values and request fingerprints. The server still sets the initial status to `Need Call Candidate`. UpdateCandidate and other existing-record concurrency validation are preserved. CandidateId behavior is unchanged.

Offline verification: Candidate Core operation harness passed 97 assertions; all 10 PowerShell suites passed (1,103 assertions); all 20 PowerShell scripts parsed; unsigned Release rebuild succeeded with 0 warnings and 0 errors; package identity/content checks passed. The unchanged package entry inventory contains five entries. R4F DLL SHA-256 is `c1ff0d21d72b2d10f92bf12d02fd381df2b5c16eb3e7b549fb2bcd4ce783f5c9`; local package SHA-256 is `4729700e36fa384ae7909c14a2bfee2cf1da8592503292511597121668eebd79`; the embedded DLL hash matches. The SDK adapter source adds an actual `OptionSetValue` test, but its build remains blocked by the pre-existing protected `CandidateSigningKey` requirement; no key was accessed or changed.

The active PAC organization was freshly verified as VN LMV IT. The guarded read-only preflight made 121 GETs and confirmed package-backed routing to `os_sr_cact.ApplyCandidateAction` (`d81c6048-4fd0-f111-a05a-002248a1ba20`) with package (`43765041-4fd0-f111-a05a-002248a1ba20`), assembly (`d71c6048-4fd0-f111-a05a-002248a1ba20`), package types, and retained legacy inventory present. The owner’s R4G correction establishes package-backed routing as the correct baseline; the old legacy-handler assumption was stale, not a genuine drift. The preflight stopped under that incorrect gate before fresh zero-row reads. No package update, handler PATCH/rollback, API invocation, or retry occurred in R4F. See the [Phase 3D report](PHASE_3D_CANDIDATE_CORE_RUNTIME_ACCEPTANCE_REPORT.md).

## Prior Phase 3D-R4E ExpectedStatus Contract Correction (2026-10-25)

**`CREATECANDIDATE_RUNTIME_FAILURE` — package update and handler cutover reconciled; one synthetic CreateCandidate call was rejected; stop without retry.** Fresh guarded GET reconciliation confirmed the approved `os_sr_cact` request contract: `ExpectedStatus` is Integer (type 7), optional, and has no logical entity name; `CandidateId` is GUID (type 12), optional; `ActionType` is String (type 10), required; and `CorrelationId` is GUID (type 12), required. The complete 13-parameter inventory is in the [Phase 3D report](PHASE_3D_CANDIDATE_CORE_RUNTIME_ACCEPTANCE_REPORT.md). CandidateName and CandidateEmail remain operation-level required inputs despite their optional Custom API parameter metadata.

The local source root cause was generic `ExpectedStatus` validation: a present null value for an optional integer was rejected as `INVALID_EXPECTED_STATUS`. The live CreateCandidate request omitted the parameter, but its raw plug-in `InputParameters` representation was not captured, so whether the server supplied a present-null key is not independently verified. The R4E correction handles CreateCandidate separately: absent/null ExpectedStatus is omitted from the normalized request and its fingerprint; any explicit non-null value is deterministically rejected; existing transition validation remains unchanged. CandidateId absent/null remains valid for creation, and a valid supplied CandidateId remains rejected as unsupported. The server sets the initial status to Need Call Candidate.

The source correction accepts absent/null ExpectedStatus only for CreateCandidate, canonicalizes null as absent, rejects explicit non-null creation values, and preserves existing transition validation. CandidateId absent/null remains valid; malformed and valid supplied IDs remain rejected. Initial status remains server-controlled `Need Call Candidate`.

The existing `os_sr_cact_pkg` v1.0.0 was updated once through PRT; fresh GETs reconciled the same package ID/name/unique name/version, its PackageId-linked File Store assembly, and both expected types. The R4E binary SHA-256 is `ac4071d5d31d592d177df5472a9305c5c3279da6a3d37d4b524bc09b17de002a`; package SHA-256 is `3f4ee708e4d6239d5541882dd41f2787dbaa1ac9b2f349d8be5cb81a0b6ea824`. The package content itself remains unreadable through GET, so no live content hash comparison is claimed. The single `os_sr_cact` handler PATCH changed only `PluginTypeId` from legacy type `b3ec49b1-be4c-4fb6-af10-3bac7a30e407` to package type `d81c6048-4fd0-f111-a05a-002248a1ba20`; immediate and full reconciliation passed. Legacy assembly remains available.

Post-cutover runtime preflight confirmed package-backed routing and zero Candidate, Call Log, Status History, and Receipt rows. The one approved synthetic CreateCandidate request omitted both CandidateId and ExpectedStatus, but returned HTTP 400 / `0x80040265` / `EXPECTED_STATUS_NOT_APPLICABLE`. The request fingerprint is `dfd657e5e21b27d0937c009980f005c01fb0e8705e5fc5056ce7a48edf0bec4e`; no payload values or candidate identifiers are retained in the journal. This response is consistent with the new deterministic rejection for a non-null ExpectedStatus reaching the plug-in, despite the caller omitting that parameter; the raw plug-in InputParameters were not captured, so the source of that value is unresolved. No second invocation or subsequent runtime-matrix action was performed. The runner journal records one rejected dispatch and zero retries; its classification field is null, so the task result is classified from the single CreateCandidate dispatch and returned error. Post-failure row counts were not queried; only the pre-invocation zero counts are verified.

Offline validation: 10 PowerShell suites (1,101 assertions), Candidate Core operation harness (89 assertions), package identity/content tests (12 assertions), and unsigned Release build (0 warnings, 0 errors). The package retains the same five entry paths and the newly built DLL. The CandidateCoreSdk harness build remains blocked by the project’s existing protected-signing-key guard; no signing key was accessed or changed. Tenant actions in R4E: one existing-package PRT update; one Custom API PluginTypeId PATCH; one CreateCandidate API invocation; retries 0; no schema, Choice, API-contract, privilege, security, app, publication, or legacy-assembly writes. Do not retry or repair this runtime failure under the current authorization.

## Prior Phase 3D-R4D Existing Package Cutover and Runtime Acceptance (2026-10-25)

**`PLUGIN_PACKAGE_CUTOVER_ROLLED_BACK` — the approved package handler cutover reconciled, but the first CreateCandidate runtime invocation was rejected; the API handler was then restored and GET-reconciled to the exact retained legacy type.** The runtime failure is classified `CREATECANDIDATE_RUNTIME_FAILURE`: HTTP 400, Dataverse `0x80040265`, `INVALID_EXPECTED_STATUS`. The request omitted optional `ExpectedStatus` as specified by the contract. No automatic retry or second invocation occurred. A subsequent count-only read confirmed Candidate, Call Log, Status History, and Operation Receipt counts all remained zero.

Fresh R4D reconciliation established the existing `os_sr_cact_pkg` package, its PackageId-linked File Store `os_sr_cact` assembly, and exactly the approved package-backed handler and guard types. The package `content` value remains unreadable, so its byte fingerprint is not verified; package processing was established by PRT evidence and live assembly/type linkage. The package was not uploaded, updated, or deleted.

| R4D component | Freshly reconciled identity |
|---|---|
| PluginPackage `os_sr_cact_pkg` | `43765041-4fd0-f111-a05a-002248a1ba20` |
| Package-backed File Store assembly `os_sr_cact` | `d71c6048-4fd0-f111-a05a-002248a1ba20` |
| Package `ApplyCandidateAction` | `d81c6048-4fd0-f111-a05a-002248a1ba20` |
| Package `ProtectCandidateCore` | `d91c6048-4fd0-f111-a05a-002248a1ba20` |
| Retained legacy signed assembly | `ebabddad-3635-471b-9e97-88dbb0396df0` |
| Legacy `ApplyCandidateAction` | `b3ec49b1-be4c-4fb6-af10-3bac7a30e407` |
| Legacy `ProtectCandidateCore` | `7a31c1da-5a8e-4488-b91e-cb5ae01cb77e` |
| Candidate Core Custom API `os_sr_cact` | `0745a0bf-4c77-4e64-8125-12bfbf439229` |

The live-derived cutover map was `os_sr_cact` API (`0745a0bf-4c77-4e64-8125-12bfbf439229`) → legacy `os_sr_cact.ApplyCandidateAction` (`b3ec49b1-be4c-4fb6-af10-3bac7a30e407`) → package-backed `os_sr_cact.ApplyCandidateAction` (`d81c6048-4fd0-f111-a05a-002248a1ba20`). The single API `PluginTypeId` PATCH returned HTTP 204 and immediately reconciled; after the runtime rejection, the single authorized rollback PATCH also returned HTTP 204 and fully reconciled the API back to the legacy handler. Current handler: legacy `b3ec49b1-be4c-4fb6-af10-3bac7a30e407`. The package guard maps by exact typename to `d91c6048-4fd0-f111-a05a-002248a1ba20`. The API contract, parameters/responses, execution privilege, and Solution membership remained unchanged; the package and both assemblies remain in the approved Solution. Candidate Core storage and the active Operation Receipt alternate key reconciled exactly.

The existing-package cutover runner performed one handler PATCH, zero package POSTs, and zero retries. The runtime runner performed one CreateCandidate dispatch, which the service rejected before creating any business/evidence rows; the remaining acceptance matrix was not run. A fresh post-failure preflight confirmed all four row counts were zero. The rollback runner performed one PATCH to the retained legacy handler and reconciled the package, package-backed assembly/types, legacy assembly, API contract, and restored handler. The legacy signed assembly and package-backed assembly remain available; no rollback of package artifacts was attempted.

R4D activity totals: handler cutover PATCH 1; rollback PATCH 1; business API dispatches 1 (rejected); confirmed business/evidence rows 0; package POST/update 0; schema/Choice/security/app/audit/publication writes 0; automatic retries 0; commit/push 0. The only live test was the rejected CreateCandidate invocation; runtime acceptance is not achieved. The `INVALID_EXPECTED_STATUS` contract/runtime discrepancy remains an open issue and was not repaired under this authorization. Offline validation and repository checks for the final documentation changes are recorded in the [Phase 3D report](PHASE_3D_CANDIDATE_CORE_RUNTIME_ACCEPTANCE_REPORT.md).

## Phase 3D-R4C PAC NuGet Push Continuation (2026-10-25)

**`PAC_AUTH_CONTEXT_UNAVAILABLE` — stopped before fresh environment reconciliation or package push.** The active local PAC profile is labeled `O-SR-port` and names VN LMV IT at the authorized organization URL. Its reported token expiry is 24 October 2026, before this continuation on 25 October. No interactive login, PRT launch, profile selection, or environment switch was attempted. The required fresh `pac org who` validation was therefore not performed.

The frozen local package and contained DLL still match the approved hashes: package SHA-256 `41a18a66aabf0c75356209e6814d93f60aa6d4dc2eebd3a965d9291b3bb8b59b` and DLL SHA-256 `ba332f58c55c8c13b8eb44df619b8236022f78261b7a02099890b3281a88aaf1`. This is a local artifact check only. The prior R4B report records one existing package and generated assembly/types, while the R4C request states no package-backed assembly/types were produced. Because the PAC auth gate failed, no fresh GET reconciliation resolved that discrepancy; do not recreate the package or push until authenticated reconciliation establishes whether processing already occurred.

R4C dispatch counts: raw PluginPackage POST 0; `pac plugin push` 0; Custom API handler PATCH 0; rollback PATCH 0; business API invocations 0; business-data writes 0; legacy assembly writes 0; schema writes 0; app writes 0; automatic retries 0. Package-backed assembly/type counts were not queried. The PAC auth-who tool did not expose a reliable request count, so its underlying GET count is unknown; no deployment or runtime runner GET was dispatched. No commit or push was made. Resume only after an approved, non-interactive PAC auth context is available and the target identity can be freshly verified.

Offline validation after this stop: all 10 existing PowerShell suites passed (1,094 assertions), the Candidate Core engine harness passed 79 assertions, and the existing SDK adapter/guard harness passed 56 assertions. The package artifact test passed its 12 local assertions, the R4B deployment-contract suite passed 23, all 20 PowerShell files parsed, the added-line privacy scan passed, and `git diff --check` passed. The modified-document relative-link check passed (58 links). No dedicated PAC NuGet push command-plan test exists in the current test tree; the R4B deployment suite covers the prior direct Web API path, not `pac plugin push`. See the [Phase 3D report](PHASE_3D_CANDIDATE_CORE_RUNTIME_ACCEPTANCE_REPORT.md).

## Phase 3D-R4B Unsigned Plug-in Package Migration (2026-10-25)

**`PLUGIN_PACKAGE_PROCESSING_FAILED` — stop before Custom API handler cutover and runtime acceptance.** The owner-authorized direct Web API path dispatched exactly one `pluginpackage` POST. Immediate GET reconciliation found one `os_sr_cact_pkg` record with the expected name, unique name, and version, and confirmed membership in `os_sr_bso_rs_support`. Both the collection GET and a later strong-consistency direct GET returned no nonempty `content`, so the frozen package SHA-256 could not be verified. Live metadata marks `content` as valid for read; the absence of a returned value is therefore an unresolved content-reconciliation gap, not proof that the package bytes were absent or wrong.

Read-only post-stop inspection found exactly one package-generated `os_sr_cact` assembly, version `1.0.0.0`, SourceType `File Store`, and the exact `os_sr_cact.ApplyCandidateAction` and `os_sr_cact.ProtectCandidateCore` types. These facts do not replace the required package-content fingerprint check. The API-handler PATCH was not dispatched; runtime Apply and all Candidate Core business APIs were not invoked. The package component remains in the approved Solution. Do not retry its POST, delete it, or proceed to handler cutover until the content-readback boundary is resolved and a fresh gate permits continuation.

The fresh R4B preflight returned `PLUGIN_PACKAGE_PREFLIGHT_READY`. Its initial total of 626 GETs omitted the strict reconciler's separately reported 77 storage-gate GETs; corrected accounting is 703 GETs (63 package-runner + 508 strict legacy + 77 strict storage gate + 46 separate storage + 9 zero-row gate). It confirmed the package absent and all four business/evidence table counts 0, with 0 POST/PATCH/retries. Apply used the same pre-dispatch gates and made 705 GETs in aggregate (65 package-runner + 508 strict legacy + 77 strict storage gate + 46 separate storage + 9 zero-row gate) before/after its one package POST.

After the stop, the package-only inspection made 11 GETs. A generic legacy reconciler then returned `PRE_DEPLOYMENT_GATE_BLOCKED` after 255 direct GETs and 77 storage-gate GETs because its global registration check requires exactly one assembly and the new package had generated a second assembly. This was a reconciler-inventory limitation, not evidence that the API handler had changed. The expanded targeted inspection made 66 GETs and confirmed the legacy assembly hash, all 50 retained guard steps, the exact Custom API contract, and that the API handler still points to the legacy type. A subsequent 67-GET inspection repeated those checks and added a direct package GET; both collection and direct package GETs returned no content to hash. Post-stop reads total 476 GETs; all made 0 writes. The final preflight, Apply, and post-stop sequence totals 1,884 GETs.

The current package artifact remains `os_sr_cact_pkg` v1.0.0, SHA-256 `41a18a66aabf0c75356209e6814d93f60aa6d4dc2eebd3a965d9291b3bb8b59b`; the contained DLL SHA-256 is `ba332f58c55c8c13b8eb44df619b8236022f78261b7a02099890b3281a88aaf1`. No Candidate, Call Log, Status History, or Receipt business row was created. No schema, Choice, security, app, organization-audit setting, publication, legacy assembly/type/step, or Custom API definition was changed. Automatic retries, API-handler patches, runtime API calls, commit, and push are all 0. The existing legacy handler mapping was exact before Apply; no handler PATCH occurred, and the post-write targeted GET confirmed that the API still points to the legacy handler.

Local validation: all 10 PowerShell suites passed 1,094 assertions; the Candidate Core operation-engine harness passed 79 assertions; the existing offline SDK adapter/guard executable passed 56 assertions (run, not rebuilt, because the signing key ACL remains unapproved). All 20 PowerShell files under `scripts/` and `tests/` parsed with zero errors; the added-line privacy scan passed; 76 relative Markdown links resolved; and `git diff --check` passed. See the [Phase 3D report](PHASE_3D_CANDIDATE_CORE_RUNTIME_ACCEPTANCE_REPORT.md) and [test guide](../tests/README.md) for the detailed disposition and boundaries.

Next work is read-only investigation of a supported package-content reconciliation method. Preserve the one created package. No second package POST, delete, handler PATCH, runtime call, or other tenant write is authorized by this stop result.

## Historical Phase 3D-R4 PRT Authentication Stop (2026-10-25; superseded by R4B)

**`PLUGIN_PACKAGE_CREATE_BLOCKED_AUTH` — stop before package registration, API-handler cutover, and runtime acceptance.** The local unsigned package project is complete and builds cleanly. The retained signed local assembly still matched the previously reconciled deployed hash and was not changed. At that time, the package was absent; PRT authentication failed before organization selection, so no package upload/create, Solution membership, Custom API handler patch, or runtime call was dispatched. This historical authentication stop was superseded by the owner-authorized R4B direct Web API path above.

## Historical Phase 3D-R3 Candidate Core Signing Provenance (2026-10-25; superseded by R4)

**`SIGNING_KEY_ACL_NOT_APPROVED` — stop before signing/build, live pre-deployment reads, deployment, and runtime acceptance.** The existing key's ACL grants inherited `FullControl` to the current authorized user, SYSTEM, local Administrators, and an additional disabled local account. The latter's trust cannot be established; it is classified `UNRESOLVED_PRINCIPAL`. The key owner resolves to the current authorized user. No ACL, identity, membership, or ownership changes were made; key bytes were not read, copied, exported, or hashed. The sanitized artifact reference is `session-state/files/phase3c-plugin-signing.snk`; reference-string SHA-256 is `b1d05fbb1b87ad61`, not a key-content hash. The inspected local assembly remains `os_sr_cact`, version `1.0.0.0`, token `d73b02688ba7f9aa`, SHA-256 `089deb40816e7fd6d80d117ba3894b5d5dadbcf65ac8111e25bb0520ff6feb85`, matching the previously reconciled deployed binary; this does not authorize private-key use. The committed optional/null/empty-Guid `CandidateId` fix is unchanged. Eight PowerShell suites passed 1,058 assertions and Candidate Core tests passed 79 assertions; parser and pre-documentation diff checks passed. No fresh live reads, build, tenant write, API invocation, retry, commit, or push occurred. The future `MIGRATE_INDIVIDUAL_ASSEMBLY_TO_PLUGIN_PACKAGE` option is recorded only as a proposal. See the [Phase 3D report](PHASE_3D_CANDIDATE_CORE_RUNTIME_ACCEPTANCE_REPORT.md).

## Historical Phase 3D-R2 Candidate Core Hotfix Readiness (2026-10-25; superseded by R3)

**`SIGNING_KEY_UNAVAILABLE` — hotfix not built or deployed.** The local CreateCandidate fix now accepts omitted, null, or empty-Guid optional CandidateId values, rejects a non-empty CandidateId under the existing Create semantics, and deterministically rejects wrong types. Tests cover missing required values, unknown input, no mutation on invalid input, audit-inactive create, and existing operation safety. All eight PowerShell suites passed **1,058 assertions** and Candidate Core tests passed **79 assertions**; parser and `git diff --check` passed. The retained signing artifact exists but its inherited ACL grants FullControl to an additional unverified principal, so it was not used or modified. Expected signing identity remains `os_sr_cact`, version `1.0.0.0`, public-key token `d73b02688ba7f9aa`; corrected DLL hash is unavailable. No build, fresh live metadata reads, assembly update, API invocation, business write, retry, commit, or push occurred in this continuation. Previous live runtime error remains HTTP 400 / `0x80040265` / `UNEXPECTED_INPUT`; the old key-presence check is a strong plausible cause but was not proven from captured request parameters. No further deployment/runtime action until the approved protected signing mechanism is safely available. See the [Phase 3D report](PHASE_3D_CANDIDATE_CORE_RUNTIME_ACCEPTANCE_REPORT.md).

## Phase 3D-R Candidate Core Runtime Continuation (Historical; 2026-10-24)

**`PHASE_3D_RUNTIME_STOPPED` — runtime acceptance incomplete.** Fresh GET-only reconciliation confirmed exact Candidate Core storage, Active receipt key, Solution/Publisher, API contract/privilege, and registrations. The audit-gate-decoupled assembly was already deployed with SHA-256 `089deb40816e7fd6d80d117ba3894b5d5dadbcf65ac8111e25bb0520ff6feb85`; organization auditing remains disabled and externally pending, not a runtime gate. The fresh pre-Apply count gate found zero Candidate, Call Log, History, or Receipt rows. One authorized `CreateCandidate` Custom API dispatch returned HTTP 400, Dataverse code `0x80040265`, `UNEXPECTED_INPUT`. No further dispatch or retry was made. A post-rejection count-only preflight again found all four tables empty. No business row was created; the new authorization-specific one-shot lock was consumed and the historical lock preserved. Offline inspection identified a plausible local defect: an optional null `CandidateId` input was rejected on CreateCandidate solely because the input key was present. Local code now accepts null but still rejects a non-null CandidateId, with focused regression assertions; this correction has not been built into a signed assembly or deployed, and the live rejection cause remains unconfirmed. The bounded eight-dispatch runner and offline tests were updated, but no live acceptance beyond the rejected first request is claimed. `RecordPass`, `RecordFail`, and `RequestReschedule` remain not applicable at the reached state and fail closed in offline contract tests; the scheduler dependency guard remains intact. No schema, Choice, app, role, audit setting, publication, commit, or push change occurred. Another assembly update/runtime attempt requires fresh bounded owner authorization. The Candidate Core SDK adapter test was blocked because a protected `CandidateSigningKey` was not configured in this session. See the [Phase 3D report](PHASE_3D_CANDIDATE_CORE_RUNTIME_ACCEPTANCE_REPORT.md).

## Phase 3C API / Plug-in Metadata Closeout (Historical assembly baseline; 2026-10-24)

**18:59 +07 duplicate-resume follow-up:** the supplied attachment starts from historical `PRE_DEPLOYMENT_GATE_BLOCKED`, not the current deployed state. Fresh GET-only reconciliation confirmed `CANDIDATE_CORE_API_DEPLOYED_AUDIT_ACTIVATION_PENDING`, exact existing storage/Active receipt key, unchanged deployed assembly, all 72 registrations and Solution membership; **335 instrumented GET, 0 tenant writes, 0 retries**. No provisioning/deployment was repeated. All nine existing suites first passed 1,145 assertions. Added offline fixed fingerprint golden vectors and identical/conflicting receipt-uniqueness race simulations bring the operation harness to 68 and total to **1,157 assertions**, all passing. Fresh signed build passed; exact deployed-byte reproducibility was not established, and neither rebuilt binary was deployed. The pinned original artifact remains verified; details are recorded in report Section 18. Only tests and existing documentation changed; live transaction/race acceptance remains unverified. The last four-table zero-row count is the preceding closeout evidence, not a new count from this metadata-only reconciliation. See the [existing Phase 3C report](PHASE_3C_CANDIDATE_CORE_API_PLUGIN_REPORT.md).

**`CANDIDATE_CORE_API_DEPLOYED_AUDIT_ACTIVATION_PENDING`**. The owner explicitly approved the minimal durable receipt extension at 17:29, superseding the previous zero-schema-write boundary only for that evidence. Receipt `os_sr_oprc` is provisioned, user-owned/audit-enabled, with exact Candidate lookup and **Active** canonical String(36) CorrelationId alternate key. Existing Candidate/Call/History schema and both Choices remain exact; only the authorized new Candidate-to-receipt relationship was added.

Signed assembly `os_sr_cact` version `1.0.0.0`, two plugin types, 50 synchronous write guards, private unbound Action `os_sr_cact`, 13 request parameters and five response properties were each created once and GET-reconciled. The then-current reconciliation confirmed the handler, calling-user/no-impersonation steps, `ExecutePrivilegeName=prvWriteos_sr_cand`, exact inventories/no duplicates, and approved Solution inclusion. Phase 3D-R subsequently verified the approved audit-gate-decoupled assembly hash and the same registration/API baseline; see the latest section above.

Receipt metadata required one bounded primary-name-property PUT and one lookup-audit PUT after creation applied defaults; neither table nor relationship was recreated. Key creation was dispatched once, initially Pending, then GET-reconciled Active without retry. Total controlled writes: **77** (five receipt-schema operations plus 72 registration creates). Instrumented Web API: **1,425 GET, 75 POST, 2 PUT**. Separate supported PAC Solution export/unpack completed in private session storage; PAC internal reads are uninstrumented and excluded from that GET count. All dispatch journals and individual payload hashes are retained. No existing Candidate/Call/History column/key/table write, Choice change, business write, API invocation, app/security/access change, PublishXml/PublishAllXml, retry, commit, or push.

Final Phase 3C count-only reads confirmed **0 rows in Candidate, Call Log, History, and Receipt**. The Phase 3C assembly hash was `f11d6db0db3a190806ef48daa46a3f3b6befbf7070f236bac5a44b6e40598f0f`; the current Phase 3D-R assembly hash is stated above. The current core manifest remains unchanged at `63f56173f61265f539d23d6ceffb5631e23f438e4e254755c1e24c7d17eb1915`; receipt/API extensions are separately recorded in their approved contracts.

**Historical Phase 3C scope caveats:** this was metadata deployment acceptance, not live workflow or effective non-admin access acceptance. Organization auditing remained disabled; the audit runtime gate was later removed as recorded above. No roles/grants were changed. Future scheduler/result/reschedule evidence paths remain disabled. See the complete [Phase 3C report](PHASE_3C_CANDIDATE_CORE_API_PLUGIN_REPORT.md), [API contract](PHASE_3C_API_CONTRACT.json), [receipt contract](PHASE_3C_OPERATION_RECEIPT_PLAN.json), and [plugin source/build instructions](../solutions/CandidateCore/README.md).

The following Phase 3C preflight paragraphs are historical; the dependency was subsequently owner-approved and resolved as recorded above.

## Phase 3C Candidate Core Operations Preflight (2026-10-24)

**17:20 +07 attachment follow-up:** `PRE_DEPLOYMENT_GATE_BLOCKED` under the owner's requested classification list. The current manifest was recomputed unchanged; `main`, HEAD, and the local `origin/main` reference were at `3e26043c1e1b5f60a698ec1adab6e1d810726bee` (17:19:55 +07), with a clean starting worktree. All five existing offline suites passed **986 assertions** (46 Candidate Core, 50 Phase 3B.2, 550 reference provisioning, 11 readiness, 329 app composition). The new instructions retain zero schema writes and do not approve operation-receipt storage; the current contract dependency below remains. This follow-up made **0 Dataverse GET, 0 tenant writes, 0 retries**, and did not refresh the earlier live preflight. No assembly/API was built or deployed. See the requested [Phase 3C report](PHASE_3C_CANDIDATE_CORE_API_PLUGIN_REPORT.md) for all 32 reporting sections, unexecuted validation/deployment gates, request counts, and handover.

**Status: `BLOCKED_PHASE3C_OPERATION_RECEIPT_DESIGN_REVIEW`.** Phase 3C implementation/deployment was conditionally owner-authorized. Fresh GET-only reconciliation passed against current manifest SHA-256 `63f56173f61265f539d23d6ceffb5631e23f438e4e254755c1e24c7d17eb1915`: Candidate, Call Log, History, Choices, relationships, keys, Solution/Publisher, and both repaired attribute identities match the approved storage and retained successful Phase 3B.2 journal. History count is 0. Candidate optimistic concurrency is enabled. PAC target, actual Az.Accounts credential, WhoAmI, and process-scoped expected-user checks passed. Requests: **74 Dataverse GET** (31 Candidate runner + 43 child/contract reads), **0 writes**, **0 retries**. Two earlier local harness initialization attempts failed before PAC/authentication/network; neither dispatched a request.

`os_sr_cact` is verified absent by exact unique-name query. A limited `BsoRs*` / `BSO*` assembly-name discovery returned no matches; this does not prove every possible Candidate plug-in assembly/type/step is absent. Local .NET SDKs 8.0.206 and 10.0.402 are installed; no plug-in build was attempted.

The current contract requires durable same-CorrelationId/same-payload replay and changed-payload rejection for `UpdateCandidate`, with no Call Log/History side effect. Existing schema has only Candidate **creation** correlation plus Call/History keys, not an update-operation receipt. Mutable current Candidate values cannot establish earlier accepted intent/result after later updates. This is a proven Phase 3C contract dependency requiring owner schema review under the authorization; no table/column/API/plugin was added to work around it. The owner was unavailable to answer the review form, so the safe disposition is a **proposal only**, documented in [the existing Candidate Core design](PHASE_3A_CANDIDATE_CORE_DESIGN.md#27-phase-3c-preflight-and-operation-evidence-dependency).

Generated Candidate privileges, including `prvCreateos_sr_cand`, `prvReados_sr_cand`, and `prvWriteos_sr_cand`, were verified in table metadata. The final API execution privilege, initiating-user effective access, and direct-write guards are **not yet approved or behaviorally validated**. No role/access changes occurred. Organization audit activation remains externally pending: it does not block API/plugin metadata deployment, but no business rows or live operation tests are authorized. Phase 3C remains incomplete; the storage success recorded below is unaffected.

## Phase 3B.2 Candidate Child-Table Provisioning (2026-10-24)

**16:55 +07 duplicate-resume disposition:** stopped at the local manifest/evidence gate, before authentication or tenant requests. The supplied SHA-256 `59180b226555ef44b4c41da73b902e8faa001fa87cb4dc10e1eaf661541bf72b` differs from the actual current manifest `63f56173f61265f539d23d6ceffb5631e23f438e4e254755c1e24c7d17eb1915`. The retained successful execution journal already records both replacements reconciled to `os_sr_candstat`. No replacement was repeated. This request made 0 Dataverse GET, 0 Previous Status DELETE/CREATE, 0 New Status DELETE/CREATE, 0 other writes, and 0 retries. The following classification is the **last verified live result**, not a new live verification. See the [resume disposition](PHASE_3B2_CANDIDATE_CHILD_TABLES_REPORT.md#346-duplicate-resume-disposition-1655-07).

Current outcome: **`CANDIDATE_CORE_STORAGE_PROVISIONED_AUDIT_ACTIVATION_PENDING`**. Under the owner's bounded destructive repair authorization, Previous Status (`os_sr_csh_prevstat`) and New Status (`os_sr_csh_newstat`) were each deleted once and recreated once with the same approved schema/logical names. Both now bind exactly to `os_sr_candstat`. Each DELETE/POST returned HTTP 204 and passed immediate GET reconciliation; Previous Status reconciled before New Status was touched. Fresh zero-row and Attribute dependency-for-delete gates passed. The final Candidate Core reconciliation passed: Candidate and Call Log unchanged/exact, History exact, approved relationships/keys/ownership/audit metadata exact, both global Choices unchanged, History row count 0. No in-place PUT or automatic retry occurred. See [Section 34 of the Phase 3B.2 report](PHASE_3B2_CANDIDATE_CHILD_TABLES_REPORT.md#34-owner-authorized-two-column-replacement).

The replacement used unchanged current manifest SHA-256 `63f56173f61265f539d23d6ceffb5631e23f438e4e254755c1e24c7d17eb1915`. Its earlier in-place-repair ledger remains historical; the latest outcome is recorded in the report, not by changing the approved schema design. Target, PAC identity, actual Az.Accounts request credential (`Get-AzAccessToken`), WhoAmI/expected-user guard, Solution, and Publisher passed fresh verification. Counts: preliminary read-only preflight 60 GET; guarded replacement 122 GET (60 child-runner + 62 Candidate-runner), 2 DELETE, 2 column POST, 0 PUT, 0 other writes, 0 retries. At this Phase 3B.2 milestone, organization auditing remained disabled and no Candidate business data was authorized. The later owner-approved R4M decision permits bounded synthetic Candidate Core acceptance only; real candidate data remains gated on external IT/Compliance activation. No app, security, Choice-definition, table, business-data, API/plugin, or publication writes occurred. The replacement authorization is consumed; any further write requires new explicit authorization. No commit or push occurred.

## Phase 3B.1 Candidate Fast-Track Request Disposition (2026-10-24)

Outcome: **`CANDIDATE_ALREADY_EXISTS`**, based on the last verified 23 October Candidate-only GET reconciliation. The current task's required manifest SHA-256 (`8e035cc64451817efb8342fec245df2aa5e943eb3bd81fe3d5393ee9185d2e08`) differs from the current local manifest (`7cfe13bb7450946c17e3659e02a4b78aecfd93f50c272561b1e88c6084d566d1`), and the prior Candidate-only write authorization is consumed. No authentication or live request was made for this disposition; the 23 October state was not refreshed on 24 October. See the [Phase 3B.1 disposition report](PHASE_3B1_CANDIDATE_TABLE_FAST_TRACK_REPORT.md).

Local offline validation passed: Phase 3A (43 assertions), reference provisioning (550), readiness (11), and app composition (329); parser validation passed for the provisioning runner and four test scripts. The runner's default plan-only mode reported zero Dataverse requests and writes. No tenant operation, commit, or push occurred. The external organization-audit prerequisite remains unresolved; no Candidate records may be created.

## Phase 3A Candidate-Only Metadata Provisioning (2026-10-23)

Outcome: **`CANDIDATE_TABLE_KEYS_LOOKUPS_AND_SOLUTION_MEMBERSHIP_RECONCILED`**. The separately authorized Candidate-table-only run is complete; its authorization is consumed. The exact implementation/readback evidence is in the [Candidate-only provisioning report](PHASE_3A_CANDIDATE_TABLE_PROVISIONING_REPORT.md).

- The guarded process verified the approved target and active PAC/Dataverse identity, exact Solution and Publisher, and live schema before writing. The Candidate Status global Choice and `os_sr_cand` table were reconciled; the Candidate Status attribute’s expanded `GlobalOptionSet` name and metadata ID matched `os_sr_candstat`.
- The Candidate table is `UserOwned`, has table auditing enabled, Candidate Number AutoNumber `CAND-{SEQNUM:8}` with String MaxLength 100, the approved Candidate fields and status default, and the three lookups to Position, Candidate Source, and TA Directory. The two alternate keys are Active. The Candidate root is in the approved Solution with `rootcomponentbehavior=0` (Include Subcomponents), which covers its key/relationship children.
- The frozen Candidate Status values are Need Call Candidate `100010000`, Candidate Answered `100010001`, Waiting Manual Scheduling `100010002`, Round 1 Scheduled `100010003`, Offer Extended `100010004`, and Candidate Failed `100010005`.
- The authorized total was seven metadata POSTs: one Candidate Status Choice, one Candidate table, two alternate keys, and three lookup relationships. Automatic retries: zero. Final GET-only reconciliation: 31 GET, 0 POST. No Candidate rows, Call Log/Status History table, Call Outcome Choice, Custom API, plug-in, app/navigation, publication, role/access, or organization-setting changes were made.
- At this Phase 3A provisioning milestone, organization auditing was disabled while Candidate table audit metadata was enabled, and no Candidate data had been created. The earlier blanket data prohibition is superseded only for bounded synthetic Candidate Core acceptance by the owner-approved R4M decision; real candidate data remains prohibited until external IT/Compliance governance resolves audit activation, retention, audit access, and capacity. Candidate Number runtime generation remains untested because no row was created at this milestone.
- An earlier final validator stopped after all five continuation writes because it incorrectly required direct SolutionComponent rows for child keys/relationships. Microsoft defines root component behavior `0` as Include Subcomponents; subsequent read-only reconciliation verified that root behavior and the exact children. No metadata POST was retried.
- PAC export/unpack succeeded, but the export contained the entire Solution, including `srapp` and existing reference-table source. That full export was removed to avoid retaining out-of-scope source changes; the Candidate metadata has not been pulled into a retained solution source folder. No commit or push occurred.
- **Next at that milestone:** resolve audit governance before real Candidate data and approve/test least-privilege Custom API execution before API/plugin implementation. Keep this Candidate schema intact; any Call Log/History/Call Outcome work requires separate authorization. The later R4M synthetic-runtime authorization does not alter those production and security requirements.

## Phase 3A.3 — Candidate-Only Provisioning Gate (2026-10-23; historical pre-fast-track assessment)

Historical outcome before the subsequent fast-track authorization: **`BLOCKED_READINESS_UNKNOWN`**. That guarded attempt stopped before Dataverse metadata or organization-settings GET. Its conclusion was superseded by the later fresh guarded preflight and Candidate-only execution above; the original report remains accurate for that earlier attempt.

- The fresh PAC organization matched the approved target, but the existing Azure CLI identity did not match the PAC user, the expected-user process pin was absent, and no independent Dataverse WhoAmI was run. The guarded preflight stopped before any Dataverse metadata or organization-settings GET. Candidate table existence, Publisher option-value prefix, live Choice state, and current organization audit configuration are therefore unknown.
- The manifest was not changed. Its two Choices contain explicit locally unique proposed numeric values; live Publisher allocation/collision checks remain unverified. Candidate Number uses `CAND-{SEQNUM:8}` but has no proposed `MaxLength`, so a complete AutoNumber metadata definition is not ready.
- Candidate, Call Log, and Status History audit flags remain true in the local proposal. Historical environment-audit-off evidence is not a fresh Phase 3A.3 read; schema readiness and operational audit activation remain separate.
- The Candidate-only projection is local and non-dispatchable. No Candidate table, Choice, key, API/plugin, app/navigation, role, or business data was written. No environment switch or interactive login occurred.
- Four offline regression suites passed (40, 550, 11, and 329 assertions); PowerShell parser validation passed for 8 files. Details and exact counts are in the [Phase 3A.3 report](PHASE_3A3_CANDIDATE_TABLE_PROVISIONING_GATE.md).
- **Next:** restore the approved identity agreement, establish the process-scoped expected-user pin after verification, and rerun the read-only target preflight. Complete the Candidate AutoNumber `MaxLength` proposal before preparing an executable schema payload.

## Phase 3A.2 — Candidate Core Decision Application & Readiness (2026-10-23; historical before Candidate-only provisioning)

Outcome: **`BLOCKED_EXTERNAL_AUDIT_AND_API_PRIVILEGE_PREREQUISITES`**. The owner explicitly approved all eight Phase 3A.1 decision areas. The full decision record, updated proposal, and remaining gates are in the [Phase 3A.2 report](PHASE_3A2_CANDIDATE_CORE_DECISION_APPLICATION.md).

- Approved: server-generated immutable unique nonpersonal Candidate Number; outcomes Answered / No Answer / Call Back Requested; Name and Email required, Phone optional; Dataverse Owner is responsible BSO with no duplicate Assigned BSO; reschedule requires reason and captures actor/time/CorrelationId/previous/new status/reason; auditing enabled for Candidate, Call Log, and Status History with no column-level security on Candidate Name/Email/Phone in this initial slice; caller-generated GUID CorrelationId for state-changing operations and idempotency; LEGO Career lookup deferred to the later scheduling/booking boundary.
- Updated [Phase 3A design](PHASE_3A_CANDIDATE_CORE_DESIGN.md), [synthetic manifest](PHASE_3A_CANDIDATE_CORE_METADATA_PLAN.json), workflow, schema, security, product-decision, and test documentation. Candidate, Call Log, Candidate Status History, Choices, Custom API, and plug-in remain unprovisioned/unimplemented.
- Remaining external blockers: the last documented environment assessment found organization-level auditing disabled and IT/Compliance audit governance unresolved; least-privilege Custom API Execute privilege/effective-access design is unapproved and untested. Choice allocations and AutoNumber support also require guarded fresh preflight before any future writes.
- The first Phase 3A.1 attempt remains historically accurate; the later owner message supersedes its "not recorded" current disposition. See [Phase 3A.1 report](PHASE_3A1_CANDIDATE_CORE_DECISION_CLOSURE.md).
- This Phase 3A.2 work made zero tenant connections/requests/writes, zero app or access changes, and zero retries. Phase 2D remains unchanged.
- **Next:** resolve audit governance and operation privilege design, then obtain separate bounded provisioning authorization and perform the guarded environment/metadata preflight.

## Phase 3A — Candidate Core Design Readiness (2026-10-23)

Historical 23 October status: **`BLOCKED_PRODUCT_DECISION`**, superseded by the Phase 3A.2 decision application above. Phase 3A remains design/readiness only; no Candidate, Call Log, Candidate Status History, Choice, Custom API, or plug-in was provisioned or deployed.

- The canonical six-state workflow and project naming family are defined in the [Phase 3A Candidate Core Design report](PHASE_3A_CANDIDATE_CORE_DESIGN.md). A synthetic-only proposal snapshot is in [the metadata plan](PHASE_3A_CANDIDATE_CORE_METADATA_PLAN.json); it is not a Web API payload, export, or authorization.
- At that original assessment, the report left product choices open; the owner later closed the eight listed decision areas. The current disposition and remaining external gates are recorded above and in the Phase 3A.2 report.
- The published `srapp` reference app from Phase 2D remains unchanged. Phase 3A did not connect to a tenant, read metadata, create data, or make any other tenant request.
- Local-only proposal checks passed **28** assertions for naming, Choice values, transitions, relationships, keys, operation-contract requirements, scope, and zero-tenant-operation claims. Existing regression suites passed **550** provisioning/recovery, **11** readiness, and **329** app-composition assertions. These are local tests only; Phase 3A does not claim runtime Custom API, plug-in, authorization, or Dataverse concurrency tests.
- Historical test results here precede the owner-approved proposal revision and do not validate the current manifest; see the Phase 3A.2 report for fresh results. Provisioning still requires separate explicit authorization.

## Phase 2D.4F - Published UI Acceptance Closed (2026-10-23)

Outcome: **`PUBLISHED_UI_ACCEPTED_WITH_DEFERRED_FORM_RECORD_TEST`**; reference-app build milestone **`PHASE_2D_COMPLETE`**. This is the read-only closeout after Phase 2D.4E.

- Parsed the actual retained post-publication Site Map source from the supported unmanaged Solution export. XML is well formed; there is exactly **one Area** (`Settings`), exactly **one Group** (`Administration`), and exactly four SubAreas: TA Directory -> `os_sr_ta`, Positions -> `os_sr_pos`, Candidate Sources -> `os_sr_csrc`, Locations -> `os_sr_loc`. IDs are unique. The formatted/BOM-bearing unpacked package XML byte hash is `102d55ea626f77613a122e23196aee6590e2156584839a13798379d73c7025d2`; it is not byte-equal to the separately retained API XML representation. The semantic tree matches the API reconciliation and its `923b9572fafe98a089621ac7f23db829ddd5ed9407653949b6421b7bb1c47e8f` fingerprint.
- Microsoft Learn's current [model-driven app navigation documentation](https://learn.microsoft.com/en-us/power-apps/maker/model-driven-apps/app-navigation) says an area switch control appears for apps with more than one area. This app has one. The absence of a separate visible `Settings` area control is therefore **`EXPECTED_SINGLE_AREA_RUNTIME_BEHAVIOR`**, not a sitemap defect; no second Area or navigation restructure is appropriate.
- The browser's Administration + four-page navigation matches the published sitemap semantic group/subareas. Each exact active public view loaded successfully. All four showed **Rows: 0**, a view-level observation only, not proof of an empty underlying table. Placeholder and unexpected business modules were absent.
- The four exact approved Information Main form components remain published and mapped to their intended tables. With no approved safe row available, record-opening tests are **`NOT_EXECUTED_NO_SAFE_ROW`**; classification **`FORM_COMPONENT_VERIFIED_UI_RECORD_TEST_DEFERRED`**. This deferred test does not block Phase 2D closure.
- Browser console observations remain **`CONSOLE_ERRORS_UNATTRIBUTED_NONBLOCKING`**: sanitized Power Apps client `Result is not PredictAPI` and maker/background 401/404/telemetry events were noted; the four grids loaded. No reliable causal attribution or app-blocking effect was established; console was not error-free.
- Phase 2D.4E retained ValidateApp is still clean (0 issues/errors/warnings), exact published state/composition and roles remain its verified baseline. Phase 2D.4F sent **0 Dataverse GET**, **0 ValidateApp**, **0 PublishXml**, **0 PublishAllXml**, **0 component mutations**, **0 Site Map PATCH**, **0 role/user/team/access changes**, **0 schema/data/other writes**, and **0 retries**. It relied on the retained published export/API evidence and existing authenticated browser observations.
- **Next development phase:** a bounded design/provisioning slice for Candidate, Call Log, and Candidate Status History. Preserve the canonical workflow; do not include scheduling or email integrations in the initial Candidate slice. This 4F phase provisions nothing.

## Phase 2D.4E - Designated-User Browser Follow-Up (2026-10-23)

Primary publication classification: **`PUBLISHED_AND_VERIFIED`**. This maps the previously verified publication evidence to the owner's supplied Phase 2D.4E classification vocabulary; no second publication occurred.

- The owner shared an authenticated browser after the initial browser limitation. Account-manager evidence in both the maker portal and launched app matched the designated Phase 2D.4D account. No sign-in, account switch, impersonation, or permission change was performed by the assistant.
- The runbook-derived direct `main.aspx?appname=srapp` URL launched BSO-RS-Support with the exact adopted app identity. Administration, TA Directory / Active TA Directories, Positions / Active Positions, Candidate Sources / Active Candidate Sources, and Locations / Active Locations were verified in the browser. Each loaded active view displayed **Rows: 0**; this is a view-level observation, not proof that all table records are absent.
- **At the time of the 4E follow-up**, a Settings area label was not present in rendered navigation. Phase 2D.4F later parsed the published one-Area Site Map and confirmed Microsoft-documented `EXPECTED_SINGLE_AREA_RUNTIME_BEHAVIOR`; it is not a Site Map defect.
- Placeholder Area1 / Group1 / Subarea1 was absent and no unexpected business module appeared. Standard Home/Recent/Pinned and platform commands are not treated as future business modules. Information-form record testing: **`NOT_EXECUTED_NO_SAFE_ROW`** for all four tables; no record was created or opened.
- The browser emitted platform console errors including `Result is not PredictAPI`, while the four views visibly loaded; their impact/root cause remains unproven. Do not claim an error-free console or infer a view-load failure solely from these messages.
- Follow-up explicit Dataverse API dispatches: **0**; additional tenant writes/access changes/retries: **0**. Original publication counts remain **77 GET**, **2 ValidateApp** included, **1 PublishXml**, all other authorized write categories **0**. Browser-managed background requests/telemetry are outside that explicit API counter and were not exhaustively counted.
- **Next task:** read-only owner review of the Settings label discrepancy and conditional form acceptance when approved safe existing rows are available. No full UI-smoke pass, broader Phase 2D completion, repair, new data, permission change, or further publication is implied.

## Phase 2D.4E - Initial App Publication Verified; Browser Smoke Pending (2026-10-23)

Source: explicit owner acceptance of the complete initial-publication audience/exposure, designated existing test user, Phase 2D.4D read-only access verification, and separate Phase 2D.4E single-app PublishXml authorization. Outcome: **`VERIFIED_INITIAL_APP_PUBLICATION_SMOKE_PENDING`**.

- Fresh guarded checks passed for VN LMV IT, PAC/Az/WhoAmI and expected-user agreement, unmanaged Solution `os_sr_bso_rs_support`, Publisher `os_bso_rs_support` / `os`, exact Active/Unpublished `srapp`, zero current published collection matches, exact 13-component reference composition, approved roots/assets/navigation, unchanged System Administrator/System Customizer associations, and clean ValidateApp.
- The designated existing human test account was freshly resolved exactly once, enabled, Dataverse `islicensed=true`, Read-Write, and identical to the verified caller. Its existing team-derived System Administrator app-role-family match and Global Read on all four reference tables passed. No roles, memberships, sharing, or access were changed. The licensing flag is not independent SKU/Conditional Access certification.
- Exactly **one** app-specific PublishXml returned **HTTP 204**. ParameterXml contained only the exact existing AppModule; normalized SHA-256 matched `1aa656f1282dc288aef1b9e72308de6c10c82cc721ffc1845db01c06f31218e9`. This was **INITIAL_CURRENT_APP_PUBLICATION** of the complete current 13-component app, not navigation-only publication.
- GET-only reconciliation verified the exact Active/Published app (`componentstate=0`), one exact published collection match, PublishedOn `2026-10-23T12:49:34Z`, published Settings / Administration navigation for TA Directory, Positions, Candidate Sources, and Locations, unchanged 13-component inventory/four roots/approved forms/views, unchanged roles, and clean ValidateApp with zero issues/errors/warnings. Published RetrieveAppComponents also returned 13 component records.
- Explicit script-dispatched counts: **77 Dataverse GET**, including **2 ValidateApp**, **1 PublishXml**, **0 PublishAllXml**, **0 AddAppComponents**, **0 RemoveAppComponents**, **0 Site Map PATCH**, **0 role/user/team/access changes**, **0 schema/data/other writes**, **0 SDK Execute**, **0 retries**. PAC discovery/export traffic is outside the explicit GET count.
- Actual post-publication unmanaged Solution source was exported and unpacked through PAC into session-only storage. No raw tenant-bound source was added to tracked files, no import occurred, and no commit/push occurred.
- **Browser smoke remains NOT VERIFIED.** The integrated browser attempt redirected to Microsoft sign-in and aborted before the designated account's browser identity or app launch could be established. No interactive login/account switch or business-row inspection occurred. API publication/access evidence is not UI acceptance.
- Baseline/final regressions and completion verification are recorded in the [automation runbook](./MODEL_DRIVEN_APP_AUTOMATION_RUNBOOK.md). Broader Phase 2D and candidate workflow capabilities are not declared complete.
- **Next task:** the owner/designated tester performs the read-only published-app navigation/view smoke checks in an authenticated designated-user browser session, opening Information forms only for approved safe existing/synthetic records. No data creation or access repair is authorized. The single PublishXml authorization is consumed; do not rerun or retry publication.

## Phase 2D.3P - Reference Navigation Verified; App Unpublished (2026-10-23)

Source: the owner's explicit single-PATCH authorization and the guarded final-navigation execution/reconciliation. Outcome: **`VERIFIED_REFERENCE_NAVIGATION_UNPUBLISHED`**.

- The approved VN LMV IT target was restored only in the short-lived process. The unique PAC environment match, active GUID Environment ID from `pac org who`, existing Az identity, Dataverse WhoAmI, and expected-user process pin passed. The unmanaged Solution `os_sr_bso_rs_support`, Publisher `os_bso_rs_support` / `os`, and exact Active/Unpublished `srapp` passed fresh checks.
- Exactly **one** ETag-protected PATCH updated only `sitemapxml` on the existing Site Map, returning **HTTP 204**. No retry occurred. GET-only reconciliation verified the unpublished draft has Settings / Administration with exactly TA Directory (`os_sr_ta`), Positions (`os_sr_pos`), Candidate Sources (`os_sr_csrc`), and Locations (`os_sr_loc`). The published Site Map XML remained unchanged; this is not publication or end-user acceptance.
- Before and after inventory was exactly **13**: one Site Map, four entity roots, four approved Information Main forms, four approved active public views, and zero other components. Each approved root resolved exactly once. System Administrator/System Customizer associations remained unchanged. Three Web API ValidateApp reads (initial, fresh pre-PATCH, final) passed with success and zero issues/errors/warnings.
- Phase counts: **109 script-dispatched Dataverse GET** (including the three ValidateApp reads), **1 Site Map PATCH**, **0 AddAppComponents**, **0 RemoveAppComponents**, **0 other writes**, **0 PublishXml**, **0 app publish**, **0 role changes**, and **0 retries**. PAC discovery/export traffic is outside the script's GET counter. No SDK Execute was used in this phase.
- Baseline and final local validation passed: **329** app-composition assertions, **550** provisioning assertions, **11** readiness assertions, **7** PowerShell files parsed with zero errors, and `git diff --check`. The app suite covers transform, duplicate IDs, unrelated-XML preservation, If-Match/ETag, 412/no-retry, and final-navigation reconciliation.
- Branch `main`, HEAD and `origin/main` remained `e0251ca8d72fda4c2e901c4ca09b12bb6de725da`. The four pre-existing modified files were preserved. This phase adds only factual documentation updates; no commit, push, login, or environment switch occurred.
- **Next task:** read-only owner review of the unpublished reference navigation and a bounded publication/acceptance preflight. Publication requires separate explicit authorization. The historical Phase 2D.3N attribution remains unknown; broader Phase 2D and candidate business capabilities are not declared complete. See the [automation runbook](./MODEL_DRIVEN_APP_AUTOMATION_RUNBOOK.md).

## Phase 2D.3O Resumed — Live Validation Clean; Historical Cause Unproven (2026-10-23)

The authorized GET-only continuation restored target settings solely in short-lived processes from the approved reference-table runbook. The unique PAC environment-list match, active `pac org who` Environment ID, existing Az identity, Dataverse WhoAmI, and post-agreement expected-user process pin all matched VN LMV IT. No login, environment switch, or external write occurred.

- Fresh reads verified unmanaged Solution `os_sr_bso_rs_support`, Publisher `os_bso_rs_support` with prefix `os`, exact Active/Unpublished `srapp`, System Administrator/System Customizer role associations, and exactly **13 direct components**: one Site Map, four roots, four approved Main forms, four approved public views, and zero others. Each root resolved exactly once to `os_sr_ta`, `os_sr_pos`, `os_sr_csrc`, or `os_sr_loc`.
- The one dispatched Web API ValidateApp GET returned **HTTP 200**, content type `application/json; odata.metadata=minimal`, a body with top-level `@odata.context` and `AppValidationResponse`, `ValidationSuccess=true`, and an empty `ValidationIssueList`: **0 issues, 0 errors, 0 warnings**. Body SHA-256: `1c4c383f4b2f6efdf3e8d47f86d62e5186688846d193dc4c55d9b64501ea1a24`. The current local parser agreed on every recorded predicate; no parser exception or failing predicate occurred.
- The single zero-retry SDK ValidateApp Execute succeeded as `Microsoft.Crm.Sdk.Messages.ValidateAppResponse`, independently reporting success and zero issues/errors/warnings. It was not repeated.
- Fresh evidence required two local fixes: raw capture incorrectly passed `Invoke-RestMethod`-only status/header-variable parameters to `Invoke-WebRequest`; and the diagnostic/final-navigation snapshot branch left its normalized components empty despite retaining the correct direct inventory. Raw capture now reads status/headers from the WebRequest response; both relevant snapshot modes use the existing guarded component normalizer. No architecture or navigation design changed.
- The initial raw-capture parameter-binding failure occurred **before HTTP dispatch**. Its original counter overstated GETs by one. Aggregate script-dispatched counts across the bounded continuation are **99 Dataverse GET** (31 initial, 32 in the completed Web API read run, 36 in final inventory/readiness reconciliation), **1 Web API ValidateApp**, **1 SDK ValidateApp Execute**, **0 AddAppComponents**, **0 RemoveAppComponents**, **0 Site Map PATCH**, **0 other writes**, **0 PublishXml**, **0 app publish**, **0 role changes**, and **0 retries of dispatched requests**. PAC checks and SDK initialization/discovery traffic are not included in the script's GET counter.
- **Primary classification: `BLOCKED_DIAGNOSTIC_UNKNOWN`**, limited to attribution of the historical Phase 2D.3N stop. Live validation is clean, but the prior response remains unavailable. A projection of the retained clean validation fields replayed through the historical issue parser did **not** reproduce the previously suspected empty-list/null-issue defect. Do not attribute that earlier stop to a parser bug or transient transport failure without additional evidence.
- **Secondary readiness: `READY_FOR_SITEMAP_PATCH_RETRY`**. The full read-only final-navigation preflight passed after normalization. The same Site Map identity, direct association, unchanged placeholder XML, fresh ETag, app state, forms/views, and roles were verified. The semantic transform produced Settings / Administration navigation for the four approved tables locally only. Site Map source SHA-256 remained `2bfcfde1f87b6be50867ab0faa5c4be2e736c86538369ab61cbd1d28c909319a`; proposed XML SHA-256 is `923b9572fafe98a089621ac7f23db829ddd5ed9407653949b6421b7bb1c47e8f`. Readiness is point-in-time evidence, not write authorization or permission to reuse the ETag later.
- Baseline branch `main`, HEAD and `origin/main` were `e0251ca8d72fda4c2e901c4ca09b12bb6de725da`; the worktree was initially clean. No commit or push occurred. Final regression results are recorded in the [automation runbook](./MODEL_DRIVEN_APP_AUTOMATION_RUNBOOK.md).
- **Next task:** review the retained clean evidence and remaining historical-cause uncertainty. Any future Site Map PATCH requires separate bounded authorization, a new fresh preflight/ETag, and no publication.

## Phase 2D.3O Update — Diagnostic Code Ready; Live Run Blocked by Local Guards (2026-10-23)

The local GET-only ValidateApp diagnostic path and synthetic regression coverage are implemented. The live diagnostic was **not run**: the current PowerShell process has no configured `BSO_RS_ENVIRONMENT_NAME`, `BSO_RS_ORG_URL`, `BSO_RS_EXPECTED_ENVIRONMENT_ID`, or `BSO_RS_EXPECTED_ORG_ID`. No PAC/Az identity or Dataverse request was attempted, and no environment switch or interactive login occurred.

- The diagnostic path retains sanitized transport, raw-body hash, response-shape, parser-stage, issue, predicate-comparison, and exception evidence. Its independent SDK ValidateApp cross-check uses the existing guarded ServiceClient and sets retries to zero. The mode is GET-only; no write or publish operation is authorized.
- Synthetic offline validation passed **324** app-composition assertions, **550** reference-table provisioning assertions, **11** readiness assertions, PowerShell parser validation (**0 errors**), and `git diff --check`.
- A local regression test exposed an empty-array flattening defect in the former issue-list parsing path: an empty `ValidationIssueList` could be represented as a null issue. The current parser preserves empty arrays and filters null placeholders. This is a confirmed local defect, but it is **not confirmed as the cause** of the Phase 2D.3N stop because that attempt's raw response and exact failing predicate were not retained.
- This attempt's counts are **0 Dataverse GET**, **0 ValidateApp Web API calls**, **0 SDK ValidateApp Execute**, **0 AddAppComponents**, **0 RemoveAppComponents**, **0 Site Map PATCH**, **0 other writes**, **0 PublishXml**, **0 app publish**, **0 role changes**, and **0 retries**. Phase 2D.3O classification is **`BLOCKED_DIAGNOSTIC_UNKNOWN`** because the guarded preflight could not start; there is no live validation result, and no success, failure, or state drift is inferred.
- Branch `main`, HEAD and `origin/main` remain `618d7825fdb1487182f76449d6cd11e4c34e6dc8`; no commit or push occurred.
- **Next step:** configure the four approved target guard values in the intended PowerShell process without switching environments, then rerun the fresh guarded read-only diagnostic. The script may establish the expected-user process pin only after PAC, Az, and Dataverse identity checks match. Do not use alternate CLI/MCP paths to bypass these guards.

## Phase 2D.3N Update — Guarded Preflight Stopped (2026-10-23)

The dedicated navigation-only runner and its synthetic regression coverage are implemented, but the owner-authorized Phase 2D.3N Site Map update was **not performed**. The fresh PAC checks matched the approved VN LMV IT environment by name, URL, and the active `pac org who` identities. The guarded runner then stopped with **`FAILED_VALIDATION`** at **Read current app dependency validation** after 32 Dataverse GET requests.

- The sanitized runner output did not retain the underlying ValidateApp response, HTTP status, or error code. The failure cause is therefore **unknown / not verified**; do not infer that ValidateApp returned warnings or that any specific live-state gate failed.
- No Site Map PATCH was dispatched. Counts were **32 Dataverse GET**, **0 Site Map PATCH**, **0 POST**, **0 other writes**, **0 publish operations**, **0 role changes**, and **0 retries**. The attempted operation made no app/navigation change; post-attempt live state was not re-read after the runner stopped.
- No interactive login or environment switch occurred. Branch `main`, HEAD and `origin/main` remained `885abd496c066444464e5898ac89bf2abd97c0eb`; no commit or push occurred.
- Local validation passed: **294** app-composition assertions, **550** provisioning assertions, **11** readiness assertions, PowerShell parser validation (**0 errors**), and `git diff --check`.
- **Next task:** diagnose the stopped GET-only app dependency-validation stage with sanitized HTTP/error and validation evidence. Do not retry the PATCH mode or change Site Map navigation until the failure is understood and a fresh preflight passes every gate. See the [model-driven app automation runbook](./MODEL_DRIVEN_APP_AUTOMATION_RUNBOOK.md).

## Phase 2D.3M Update — Remaining Table Roots Verified (2026-10-23)

The owner-authorized Phase 2D.3M operation added only Position, Candidate Source, and Location as table roots to the existing `srapp` through one SDK `AddAppComponentsRequest`. The verified outcome is **`ALL_FOUR_TABLE_ROOTS_VERIFIED`**: the existing TA root and all three newly requested roots resolve through `appmodulecomponent.objectid` → `entities.entityid` to their exact project logical names.

- The fresh guarded preflight verified the unique PAC environment-list match for VN LMV IT by name, approved organization URL, and organization ID; active `pac org who`; existing Az user; Dataverse WhoAmI; process-scoped expected-user pin; unmanaged Solution `os_sr_bso_rs_support`; Publisher `os_bso_rs_support` with prefix `os`; exact existing `srapp`; Active/Unpublished state; direct Site Map association; expected roles; and the required starting composition. No interactive login or environment switch occurred.
- One initial local runner invocation stopped at the PAC target guard before any Dataverse request because the wrapper had supplied the PAC list's non-GUID `EnvironmentIdentifier` field as the expected Environment ID. The list's exact target name, URL, and organization ID were rechecked; the active Environment ID was then sourced from `pac org who`. The corrected fresh preflight passed. This initial stop made **0 Dataverse GET and 0 writes**.
- The approved starting inventory was 1 Site Map, 1 TA entity root, 4 forms, and 4 views (10 total). Fresh `EntityDefinitions.MetadataId` values for `os_sr_pos`, `os_sr_csrc`, and `os_sr_loc` were independently matched to `/entities.entityid`; each object type code was valid, and none of the IDs matched system `entity`.
- Exactly one SDK request was constructed for `srapp`: `Microsoft.Crm.Sdk.Messages.AddAppComponentsRequest` with three `EntityReference` components using logical names `os_sr_pos`, `os_sr_csrc`, and `os_sr_loc` paired with their corresponding verified MetadataIds. Normalized request fingerprint: `964c2629edc1f17fcb95a5d240e096cdad7610d4821855249b7614a8d64c7d16`. SDK Execute succeeded; the SDK response did not expose an HTTP status.
- GET-only reconciliation found 1 Site Map, 4 entity roots, 4 forms, 4 views, and 0 other direct components (13 total). All four roots resolve exactly once to `os_sr_ta`, `os_sr_pos`, `os_sr_csrc`, and `os_sr_loc`, with matching entity IDs and direct app associations.
- The Site Map and placeholder XML, forms, views, roles (System Administrator and System Customizer), and Active/Unpublished `srapp` state remained unchanged. `ValidateApp` succeeded with zero blocking errors and zero warnings.
- The guarded runner recorded **171 Dataverse GET**, **0 raw AddAppComponents POST**, **1 SDK AddAppComponents Execute**, **0 RemoveAppComponents POST**, **0 Site Map PATCH**, **0 other writes**, **0 PublishXml**, **0 app publish**, **0 role changes**, and **0 retries**. The initial stopped invocation is separate and made no Dataverse request. No navigation change or publication occurred.
- Regression validation passed **264** app-composition assertions, **550** provisioning assertions, **11** readiness assertions, PowerShell parser validation (**0 errors**), and `git diff --check`. Branch `main`, HEAD and `origin/main` remained `dec0a784ce5a738e7c379f446287bf1ff6bc9e02`. No commit or push occurred.
- **Recommended next task:** obtain separate bounded authorization for a fresh-guarded Site Map navigation update using the approved navigation design. Keep `srapp` unpublished; do not change roles or add components unless separately authorized.

## Phase 2D.3L Update — Correct LogicalName SDK Canary Verified (2026-10-23)

The owner-authorized Phase 2D.3L sequence removed the single confirmed system `entity` root, reconciled the exact protected nine-component interim state, and executed one SDK TA-table Add using the actual logical name and freshly resolved metadata identity. GET-only reconciliation verified the resulting root resolves through `appmodulecomponent.objectid` → `entities.entityid` to `os_sr_ta`. Outcome: **`CORRECT_LOGICALNAME_CANARY_VERIFIED`**.

- The fresh target preflight matched the approved VN LMV IT name and organization URL against one PAC environment-list entry and `pac org who`; the guarded runner also verified PAC, existing Az, Dataverse WhoAmI, and the expected-user process pin. No environment switch or interactive login occurred.
- Before removal, the direct inventory was one Site Map, one type-1 root resolving to system logical name `entity`, four approved Main forms, and four approved public views (10 total). The single `RemoveAppComponents` POST returned HTTP 204. A fresh GET-only reconciliation confirmed exactly one Site Map, zero entity roots, four forms, and four views (9 total); protected state remained unchanged.
- The SDK canary independently resolved TA and system `entity` through `EntityDefinitions` and `/entities`. TA `MetadataId` matched the TA `entities.entityid`, its object type code was valid, and its metadata ID differed from system `entity`. The one-component `AddAppComponentsRequest` contained `EntityReference("os_sr_ta", TA MetadataId)`; the SDK component count was one. Its normalized request fingerprint was `b58ee28352aa3e562b299c3f7b1683dce7df51782e2e2ebfb823649b41efabdb`.
- SDK Execute succeeded. Post-write GET-only inventory is one Site Map, one entity root, four forms, and four views (10 total). The root's logical name is exactly `os_sr_ta`; its object ID resolved and the direct app association matched. No additional entity root was created.
- `ValidateApp` succeeded with zero blocking errors and six warnings, down from the prior nine-warning baseline. The sanitized execution summary retained the total warning count, not each warning's `RequiredComponents`; therefore the exact TA warning entries resolved cannot be identified from the retained report.
- The Site Map identity, direct association, placeholder XML/navigation, all four approved forms, all four approved views, System Administrator and System Customizer roles, and Active/Unpublished `srapp` state were unchanged. No navigation PATCH, publish, or role operation occurred.
- The guarded runner recorded **229 Dataverse GET**, **1 RemoveAppComponents POST** (HTTP 204), **0 raw AddAppComponents POST**, **1 SDK AddAppComponents Execute**, **0 Site Map PATCH**, **0 other writes**, **0 PublishXml**, **0 app publish**, **0 role changes**, and **0 retries**. The separate read-only PAC environment listing and `pac org who` checks are outside the Dataverse GET count. The remove payload's fingerprint was validated by the runner but was not retained in the sanitized output; do not substitute a historical fingerprint.
- Regression validation passed **232** app-composition assertions, **550** provisioning assertions, **11** readiness assertions, PowerShell parser validation (**0 errors**), and `git diff --check`. Branch `main`, HEAD and `origin/main` remained `1574b6e4381e8f895a17c5f27967d20015a8c063`. No commit or push occurred.
- **Recommended next task:** prepare a separately authorized, fresh-guarded composition step for the remaining approved table roots (`os_sr_pos`, `os_sr_csrc`, and `os_sr_loc`), using each table's actual logical name and freshly verified `EntityMetadata.MetadataId`. Keep the verified TA root and all protected components intact. Do not add those roots, patch navigation, publish, change roles, or retry without a new bounded authorization.

## Historical — Phase 2D.3K Update — SDK TA Entity Canary Produced Wrong System Root (2026-10-23)

The owner-authorized Phase 2D.3K sequence completed its single removal and single SDK Add attempt, but did **not** create the intended TA entity root. Stop here; no automatic repair or retry is permitted.

- Fresh guarded checks passed for the approved VN LMV IT target, PAC/Az/Dataverse identities, expected-user process guard, unmanaged Solution and Publisher, existing `srapp`, Site Map association, roles, and the one known wrong type-1 root. After removal, GET-only reconciliation verified the exact interim inventory: one Site Map, zero entity roots, four approved Main forms, four approved public views, and no other direct component.
- The one `RemoveAppComponents` POST returned HTTP 204. It used one system `entity` component and fingerprint `73b431f524303ff55c73fbeab864f6c71fc46debba5aa46bba5d4ed70ff54aae`. The protected Site Map, forms, views, role associations, and app state remained unchanged.
- A single SDK `AddAppComponentsRequest` Execute then succeeded with one `EntityReference("entity", <fresh TA entityid>)`, request fingerprint `d750831dd865644dec74fa190aa794d68a6999bade9bb8388e4dee0b41d13065`. GET-only reconciliation found one type-1 root resolving through `appmodulecomponent.objectid` → `entities.entityid` to system logical name `entity`, not `os_sr_ta`. The exact outcome is **`SDK_WRONG_SYSTEM_ROOT_CREATED`**. The SDK response did not expose an HTTP status; no SDK error was returned.
- Final direct inventory is ten components: one Site Map, one wrong system `entity` root, four approved Main forms, and four approved public views. The intended TA root is not verified. The Site Map remains the placeholder; no navigation patch occurred. `srapp` remains Active/Unpublished and roles remain System Administrator and System Customizer.
- Final `ValidateApp` succeeded with zero blocking errors and nine warnings: eight unresolved required project-table references (two each for TA Directory, Position, Candidate Source, and Location) and warning `-2147155691`, “Entity doesn’t reference a form or view. App users will see all forms and views.”
- The final authorized runner recorded **225 GET**, **1 RemoveAppComponents POST** (HTTP 204), **0 raw AddAppComponents POST**, **1 SDK AddAppComponents Execute** (successful response, wrong root), **0 Site Map PATCH**, **0 other writes**, **0 PublishXml**, **0 app publish**, **0 role changes**, and **0 retries**. Its protected-state reconciliation passed. Earlier client-diagnostics were separate GET-only invocations and are not included in this final-runner counter.
- The initial SDK client construction failure was traced to missing PAC client dependency assemblies. The local user NuGet cache was populated with matching dependency assets, and the guarded loader now resolves exact Microsoft.Extensions package versions and fails closed when required assets are absent. No project dependency manifest was changed.
- Regression validation passed **227** app-composition assertions, **550** provisioning/recovery assertions, **11** readiness assertions, PowerShell parser validation (**0 errors**), and `git diff --check`.
- Git baseline: branch `main`; HEAD and `origin/main` are `7db28a4b2f8d3964bc2fb709e977cfff0612f23e`. Uncommitted changes are [Configure-BsoRsModelDrivenApp.ps1](../scripts/Configure-BsoRsModelDrivenApp.ps1), [ModelDrivenAppComposition.Tests.ps1](../tests/ModelDrivenAppComposition.Tests.ps1), this status file, and [MODEL_DRIVEN_APP_AUTOMATION_RUNBOOK.md](./MODEL_DRIVEN_APP_AUTOMATION_RUNBOOK.md). No commit or push occurred.
- **Recommended next task:** GET-only investigation of why the successful SDK `AddAppComponentsRequest` with the verified TA `entityid` produced a system `entity` root. Do not repeat RemoveAppComponents or SDK Add, do not patch the Site Map, and do not publish. Any repair requires a new explicit bounded authorization and fresh preflight.

## Phase 2D.3J Update — AddAppComponents Contract Forensics (GET-Only)

The fresh guarded forensic continuation completed without writes. The approved environment and identity gates passed, and the existing `srapp` remains Active/Unpublished with the same Site Map, roles, and direct inventory observed in Phase 2D.3I: one Site Map, one type-1 root resolving to system logical name `entity`, four approved Information Main forms, and four approved public views. `ValidateApp` returned zero blocking errors and nine warnings: eight unresolved table dependencies plus the existing non-blocking entity/form-or-view warning.

- Fresh live `$metadata` reports `AddAppComponents(AppId: Edm.Guid, Components: Collection(mscrm.crmbaseentity))`. The live `Microsoft.Dynamics.CRM.entity` type uses key `entityid: Edm.Guid` and entity set `entities`. This confirms the type and key expected by the Web API contract; it does not explain why earlier calls yielded a system `entity` root.
- The current code's reconstructed request has one typed `Microsoft.Dynamics.CRM.entity` component; the TA table `entityid` remains the identity value through the component, wrapper, and serialized JSON stages. The current reconstructed semantic fingerprint is `ff53ed8ce44ed720e5b10b9a9dac7281f850e2838273f83275344dee6146ed5b`; its serialized-body SHA-256 is `3e7af353699dbeb11af1c02cf28a7665d4843cb19c726ed5092284be566a3618`. These are current-path reconstruction values, not fingerprints of the unretained Phase 2D.3I request.
- The inspected entity, form, and view payloads use the same ordered-dictionary construction and string identity representation, with no custom converter or extra identity property. The TA canary serializes at depth 10; the existing general AddAppComponents path serializes at depth 30. Locally cached PAC CLI SDK assemblies were used to construct an `AddAppComponentsRequest` with an `EntityReferenceCollection` containing one `EntityReference("entity", <TA entityid>)`; no client connection or organization request execution occurred. PAC CLI bundle version was 2.13.1; loaded assembly versions were Dataverse.Client 1.2.0.0, Crm.Sdk.Proxy 9.0.0.0, and Xrm.Sdk 9.0.0.0.
- Microsoft documents the Web API action's `Components` as a collection of `crmbaseentity` and the SDK property as `EntityReferenceCollection`, but the reviewed pages do not provide a table-root Web API payload example. The classification `RAW_WEBAPI_ENTITY_REFERENCE_UNTRUSTED` is a risk hypothesis, not a proven root cause. Recommendation: **`SDK_PIVOT_RECOMMENDED`**, subject to a separate explicit canary authorization; no SDK request was executed.
- The historical Phase 2D.3I request body and fingerprints were not retained, so its exact serialized payload remains **NOT VERIFIABLE**. Do not claim that the current reconstruction proves what was sent in that attempt.
- Phase 2D.3J counts: **76 GET** across the fresh guarded preflight and forensic metadata run; **0 AddAppComponents POST**, **0 RemoveAppComponents POST**, **0 Site Map PATCH**, **0 other POST**, **0 SDK Execute**, **0 PublishXml**, **0 app publish**, **0 role changes**, and **0 retries**. No environment switch, package installation, commit, or push occurred.
- Git status: branch `main`; HEAD and `origin/main` both remain `c44d022e7a243dc1b885251bdf7981f97aa84d86`. The uncommitted, in-scope changes are [Configure-BsoRsModelDrivenApp.ps1](../scripts/Configure-BsoRsModelDrivenApp.ps1), [ModelDrivenAppComposition.Tests.ps1](../tests/ModelDrivenAppComposition.Tests.ps1), this status file, and [MODEL_DRIVEN_APP_AUTOMATION_RUNBOOK.md](./MODEL_DRIVEN_APP_AUTOMATION_RUNBOOK.md).
- Offline regression validation passed **204** app-composition assertions, **550** provisioning/recovery assertions, **11** readiness assertions, PowerShell parser validation, and `git diff --check`.
- Recommended next task: review the local forensic changes and request separate authorization for one narrowly scoped SDK `AddAppComponentsRequest` TA canary, with fresh guards and GET-only reconciliation. Do not remove/add anything, patch navigation, publish, or retry under this read-only result.

## Phase 2D.3I Update — TA Entity Canary Recreated the Wrong Root

The owner-authorized canary dispatched exactly one `AddAppComponents` POST after its guarded preflight. The runner stopped with exit code 1 and did not preserve a reliable HTTP status, response/correlation IDs, or canary fingerprints. No write was retried. Two subsequent GET-only diagnostics each completed with 38 GETs and no writes.

- The live direct inventory is ten components: one existing Site Map, one type-1 entity root, four approved Information Main forms, and four approved public views. The one entity root resolves by `appmodulecomponent.objectid` → `entities.entityid` to system logical name `entity`, not `os_sr_ta`. The approved table metadata identities resolve consistently, but no approved project-table root is present.
- `srapp` remains Active/Unpublished. The existing placeholder Site Map remains directly associated and unchanged; all four forms/views remain directly associated; roles remain System Administrator and System Customizer.
- GET-only `ValidateApp` succeeds with zero blocking errors and nine warnings: eight unresolved table dependencies and the existing non-blocking entity/form-or-view warning.
- **Outcome: `WRONG_SYSTEM_ENTITY_ROOT_RECREATED`.** Combined Web API counts: **150 GET**, **1 AddAppComponents POST**, **0 RemoveAppComponents POST**, **0 Site Map PATCH**, **0 other POST**, **0 PublishXml**, **0 app publish**, **0 role changes**, **0 retries**. The AddAppComponents HTTP result and dispatched payload hashes were not captured; do not retry or infer them.
- Recommended next task: a separately authorized, GET-only investigation of the AddAppComponents identity contract and available request evidence. Do not remove/add components, patch navigation, or publish until a separate repair authorization and fresh guarded preflight.
- Offline regression validation before the live attempt passed **194** app-composition assertions, **550** provisioning/recovery assertions, and **11** readiness assertions; PowerShell 7 parser validation and `git diff --check` passed.

## Phase 2D.3H Update — Wrong System Entity Roots Removed

The owner authorized exactly one `RemoveAppComponents` operation against the system logical table `entity`, followed by GET-only reconciliation. The fresh preflight passed the approved VN LMV IT, PAC/Az/WhoAmI, expected-user process pin, Solution/Publisher, `srapp`, Site Map, role, component, and protected form/view gates. The exact request contained one typed `Microsoft.Dynamics.CRM.entity` reference, omitted all protected/project component IDs, and had SHA-256 `73b431f524303ff55c73fbeab864f6c71fc46debba5aa46bba5d4ed70ff54aae`.

- The single RemoveAppComponents POST returned HTTP 204. No retry was made. The initial in-process post-write snapshot stopped during local reconciliation because the diagnostic path required an exact four-entity inventory. Three additional GET-only diagnostic attempts then exposed an empty-array parameter-binding assumption after the four entity roots were removed; that local reconciliation defect was fixed and covered by synthetic tests. No additional write occurred.
- A subsequent fresh guarded GET-only diagnostic completed and verified exactly nine direct components: one existing Site Map, zero entity roots, four approved Information Main forms, four approved public active views, and zero other components. All four project-table roots remain absent. The four forms/views remained directly present and active; the Site Map remains the same app-aware placeholder and directly associated. `srapp` remains Active/Unpublished and the roles remain System Administrator and System Customizer.
- Post-removal `ValidateApp` succeeded with zero blocking errors and nine expected warnings: eight unresolved required table references from the existing forms/views, plus `App does not reference at least one entity`. No repair/add/navigation action was performed.
- **Final outcome: `WRONG_ROOTS_FULLY_REMOVED`.** The observed one logical removal removed all four duplicate wrong system-entity rows. This does not establish the underlying cause of the original wrong roots. Do not add project table roots or patch the Site Map without a separately authorized task and a fresh guarded preflight.
- Counts for Phase 2D.3H, including the failed local read-only reconciliation attempts: **166 GET**, **1 RemoveAppComponents POST** (HTTP 204), **0 AddAppComponents POST**, **0 Site Map PATCH**, **0 other POST**, **0 DELETE**, **0 PublishXml**, **0 app publish**, **0 role changes**, **0 retries**. HEAD stayed at `821f0e6766926121cb7079a401dac278f7fd7ea2`; no commit or push occurred.
- Final regression checks passed: **158** app-composition assertions, **550** provisioning/recovery assertions, **11** readiness assertions, PowerShell parser validation, and `git diff --check`.
- This Phase 2D.3H recommendation is superseded by the Phase 2D.3I result above. Do not add the four project-table roots or patch navigation until the wrong system root is understood and a separate repair is authorized.

## Phase 2D.3G Update — Confirmed Wrong Entity Roots; Repair Ambiguous

Two fresh, guarded GET-only diagnostics confirmed the current entity-root mismatch and completed the identity comparisons omitted from Phase 2D.3F. Both runs matched the approved target guards and PAC/Az/Dataverse WhoAmI identities; the expected-user pin was set only in process scope after identity agreement. The unmanaged Solution `os_sr_bso_rs_support`, Publisher `os_bso_rs_support` / prefix `os`, existing `srapp` identity, and Active/Unpublished state matched. Component IDs and operator/environment identifiers are intentionally suppressed.

- The direct app inventory is 13 components: one existing Site Map, four type-1 entity components, four Information Main forms, and four public active views. The forms and views are the intended assets for `os_sr_ta`, `os_sr_pos`, `os_sr_csrc`, and `os_sr_loc`; all are directly present and active. The current Site Map remains directly associated, app-aware, and has an ETag. Roles remain System Administrator and System Customizer.
- The four type-1 AppModule component records have distinct component record IDs but the same object ID. Each `objectid` was resolved through `entities.entityid` and returned the system logical name `entity`; none equals an approved project-table identity.
- Each approved table was independently resolved through both `EntityDefinitions` and `entities`. For every table, the logical names and populated object type codes agree, `MetadataId` equals `entities.entityid`, and the reconstructed original payload's entity ID matches both identity surfaces. Thus the approved payload source is verified, but why the live app contains the system `entity` roots is **not established**. Do not compare AppModule component record IDs with metadata IDs.
- `ValidateApp` succeeded with zero blocking errors and nine warnings: eight unresolved-required-component warnings for the four form/view pairs, plus warning `-2147155691`, “Entity doesn’t reference a form or view. App users will see all forms and views.” This does not satisfy the entity identity gate. `RetrieveAppComponents` returned HTTP 404 and is unavailable for this current unpublished app; it is not evidence that the app has no components.
- The original 12-component payload fingerprint remains `ac66583cc589e1da351cf95025e3a902d8aa54484e9e68f1ba10ee6569269a50`. A candidate removal envelope contains one unique typed entity reference because all four wrong rows share one object ID; the action contract does not establish whether that removes all four rows. A candidate add envelope contains exactly four typed entity references for the approved tables. Both are diagnostic-only plans; no repair action was executed. The reason for the wrong roots and duplicate-reference removal behavior remain open.
- A local projection from the freshly retrieved placeholder Site Map XML proposes Settings > Administration with TA Directory, Positions, Candidate Sources, and Locations pointing to their approved logical names. It was not patched. Do not repeat AddAppComponents, call RemoveAppComponents, patch the Site Map, or publish `srapp` without a separately authorized and technically unambiguous repair plan.
- Each diagnostic issued 41 GET requests, including one ValidateApp and one RetrieveAppComponents 404. Across both Phase 2D.3G runs: **82 GET**, **0 AddAppComponents POST**, **0 RemoveAppComponents**, **0 Site Map PATCH**, **0 other POST**, **0 PublishXml**, **0 app publish**, **0 role changes**, and **0 retries**. No write may have occurred. Offline regression validation passed **140** app-composition assertions, **550** provisioning/recovery assertions, **11** readiness assertions, and `git diff --check`.
- **Outcome: `WRONG_ROOTS_CONFIRMED_REPAIR_AMBIGUOUS`.** The next task is to establish, from supported Microsoft documentation or another non-mutating evidence source, both the source of the unexpected system roots and RemoveAppComponents behavior for duplicate component references. Any repair requires a separate explicit authorization and fresh guarded preflight.

**Environment evidence:** Sprint 02F.3 performed a fresh authenticated preflight and final GET-only reconciliation on 22 October 2026. The verified project-table inventory is `os_sr_ta`, `os_sr_pos`, `os_sr_csrc`, and `os_sr_loc` in `os_sr_bso_rs_support`; all four tables have exact approved metadata and `PUBLISHED_NO_PENDING_DELTA`. Phase 2D.3A freshly verified the owner-approved `srapp`; Phase 2D.3B sent one AddAppComponents request and stopped before the Site Map update. Phase 2D.3C's comparison of AppModule component object IDs to `EntityDefinitions.MetadataId` used unlike identifiers and is not a valid composition test. The Phase 2D.3D HTTP 400 was traced to using unsupported entity-by-ID retrieval. Phase 2D.3E changed resolution to collection RetrieveMultiple. The latest Phase 2D.3F GET-only diagnostic verified target and operator identity guards and found the expected 13 component types, but each type-1 component resolved to logical name `entity` rather than an approved table name; `RetrieveAppComponents` returned HTTP 404. `ValidateApp` had zero blocking errors but nine warnings. This fails the exact composition gate; no Site Map PATCH occurred.

The Environment evidence paragraph above reflects the Phase 2D.3F checkpoint; its app-composition findings are superseded by the Phase 2D.3G update above.

## Sprint 02D Update — 22 October 2026

The owner authorized a conditional Position-only publication and a bounded Candidate Source create, stopping before Location. No Dataverse write was performed because Position publication state could not be established safely.

- A fresh authenticated preflight verified the approved VN LMV IT environment guards; PAC, existing Az user, and Dataverse WhoAmI agreed. The unmanaged Solution `os_sr_bso_rs_support` version `1.0.0.0`, Publisher `os_bso_rs_support` with prefix `os`, and the required effective metadata/publication privileges were verified.
- GET-only inventory verified `os_sr_ta` and `os_sr_pos` as the only project tables. Position metadata and Solution root membership matched the approved schema. Candidate Source and Location were absent; no unmapped project Entity/Attribute Solution components were found.
- The available `solutioncomponents` Web API response returned one Position root component but omitted `componentstate`. A GET selecting that property returned HTTP 400. The resulting publication state is **UNKNOWN**, not published or unpublished. No `PublishXml` was sent.
- Candidate Source PlanOnly matched the approved schema: `os_sr_csrc`, Candidate Source / Candidate Sources, OrganizationOwned, primary `os_sr_csrc_nm` / Source Name, String/Text length 100, ApplicationRequired, and zero additional columns. Its SHA-256 is `867803e7533bfb053c70b951edc47cb4475b5f0183852dcb850b88b317c08f16`. The separate Position PlanOnly fingerprint remains `0f7372eeb66c0214ae08ed0dc74f82c981cc4cd73baa9156f16d6e1bd1f48e80`.
- The provisioner now has separate, fail-closed Candidate Source create-only and table-scoped publication modes. Synthetic tests verify exact payload fingerprinting, target restrictions, one-POST/no-retry guards, publication scope, and UNKNOWN publication-state handling. These are local tool changes only; they do not establish a deployed change.
- Final offline validation passed: 528 provisioning/recovery assertions, 32 app-composition assertions, and 11 readiness assertions. Candidate Source and Position PlanOnly fingerprints matched their approved values; `git diff --check` passed.
- This task made 67 Dataverse GET requests across the five read-only preflight attempts, including three failed publication-property selection probes. It made zero POST, PublishXml, PATCH, DELETE, or retry operations. No Location, app, role, record, or integration changes were made.
- The next task is to establish Position's publication state using a supported read-only Dataverse metadata mechanism that can distinguish published from unpublished customizations. Do not publish or create Candidate Source until that state is proven; do not recreate Position. Any subsequent operation requires a fresh preflight and applicable explicit authorization.

## Sprint 02D.1 Update — 22 October 2026

Position publication state was verified using the supported `RetrieveEntity` Web API function, which is a GET function. The provisioner retrieved `os_sr_pos` with `RetrieveAsIfPublished=false` and `true`, then compared normalized schema properties; it no longer uses `solutioncomponents.componentstate` for publication detection.

- Fresh PAC environment details matched the previously designated VN LMV IT target. The existing Az user context matched the PAC user, and the Dataverse preflight verified the environment, organization identity, Solution, Publisher, project tables, Position schema, Solution membership, and audit baseline. Sensitive identifiers and account values are intentionally omitted.
- Both metadata retrievals returned Position. The published and as-if-published snapshots matched for logical/schema names, display labels, ownership, primary ID/name, primary-name type/format/length/required level, custom attributes, keys, and relationships. Result: **PUBLISHED_NO_PENDING_DELTA**.
- The fresh project table inventory was exactly `os_sr_ta` and `os_sr_pos`; Candidate Source and Location remain absent. No Solution, Publisher, or table metadata changed.
- The local provisioner now offers `-VerifyPublicationOnly -TableName os_sr_pos`, which performs only GET preflight and the two `RetrieveEntity` reads. Failure, malformed metadata, inconsistent entity names, or absence from both retrievals results in `UNKNOWN`. Candidate Source creation remains separately authorized and guarded.
- The live verification issued **19 GETs** total (preflight plus the two metadata retrievals), with `MaximumRetryCount=0`, and zero POST, PublishXml, PATCH, DELETE, or retry operations.
- Offline regression validation passed: **529** provisioning/recovery assertions, **32** app-composition assertions, **11** readiness assertions, and `git diff --check`.
- Position’s publication gate is cleared. Candidate Source may be considered in a separate, freshly preflighted, explicitly authorized bounded task. Do not create Location, publish `srapp`, or infer authorization for other components from this result.

## Sprint 02E Update — 22 October 2026

The controlled Candidate Source creation POST returned HTTP 204. Its immediate GET reconciliation reported absent, so the create-only operation correctly returned `UNCERTAIN` and did not retry. A separate GET-only verification subsequently found Candidate Source with exact approved metadata and Solution membership. Published and as-if-published metadata matched, yielding **PUBLISHED_NO_PENDING_DELTA**. No `PublishXml` was sent.

- The validated PlanOnly payload was `os_sr_csrc`, Candidate Source / Candidate Sources, OrganizationOwned, primary `os_sr_csrc_nm` / Source Name (String/Text, length 100, ApplicationRequired), with zero additional custom attributes, alternate keys, custom relationships, or business records. SHA-256 matched `867803e7533bfb053c70b951edc47cb4475b5f0183852dcb850b88b317c08f16`.
- Fresh post-write verification checked the expected VN LMV IT target, identity consistency, project inventory, Solution, Publisher, table metadata, and Solution membership. Inventory was exactly `os_sr_ta`, `os_sr_pos`, and `os_sr_csrc`; no unexpected project tables or unmapped project Entity/Attribute components were reported. Position’s schema was also validated unchanged.
- Important preflight gap: `BSO_RS_EXPECTED_USER_ID` was not configured in the process when the create ran, and the Candidate Source bounded path did not yet enforce that user pin. PAC, Az user, and Dataverse identity consistency checks succeeded, but this task’s process-scoped expected-user requirement was not met. The local create path has now been hardened to require this guard for future bounded Candidate Source writes. This does not alter the already-created table.
- The first create result did not include its cumulative GET counter, so the exact GET count for its two preflights and immediate reconciliation was not retained; do not infer or reconstruct it. The subsequent independent GET-only verification used **29 GETs**, and the GET-only publication comparison used **24 GETs**. Those 53 GETs are confirmed; total Sprint 02E GET count is **UNKNOWN** because the first invocation omitted its counter. The provisioner now includes request counts in bounded-create results for future operations.
- Confirmed write counts: exactly **1 POST EntityDefinitions** for `os_sr_csrc`, zero PublishXml, PATCH, DELETE, attribute POST, or retry. The immediate reconciliation was absent; later independent read-back verified exact state. No repair or additional write was performed.
- Offline validation passed after hardening: **530** provisioning/recovery assertions, **32** app-composition assertions, **11** readiness assertions, and `git diff --check`. No Location, app, role, Flow, Candidate business-table, or business-record operation occurred.

## Sprint 02F Update — 22 October 2026

The Location definition in [ReferenceTableDefinitions.psd1](../scripts/ReferenceTableDefinitions.psd1) matches the authoritative [Dataverse Schema Specification](DATAVERSE_SCHEMA_SPECIFICATION.md): `os_sr_loc` / Location / Locations, OrganizationOwned, required primary `os_sr_loc_nm` / Location Name (String/Text, 150), optional `os_sr_loc_rmeml` / Room/Resource Email (String/Email, 254), and optional `os_sr_loc_det` / Location Details (Memo/Text, 1000).

- The local provisioner now has a Location-only three-step create path. It requires process-scoped expected-user identity agreement, a fresh environment/Solution/Publisher/inventory/component/privilege preflight, matching table/column payload fingerprints, one POST per step, and GET-only reconciliation before advancing.
- Strong consistency is applied to post-write metadata read-back after table and both attribute creation steps, and final metadata/publication verification. Write retries remain disabled. No `PublishXml`, PATCH, DELETE, or business-data operation is included in the bounded Location path.
- PlanOnly SHA-256 fingerprints: table `d0d41539714feaa1f090335d74f7d2078cbf3670f35279226064e116801d090e`; Room/Resource Email `f070e1f1204498aabf738d05e4345d6b89a7800259a1a1ffb354c467401cd0a4`; Location Details `84e085de78acf88713c4d008607185245cd105dcd2f8c6568515132d7bf709ae`.
- Initially, the required process-scoped guards were unavailable, so that attempt made no live request and did not establish Location state. Sprint 02F.2 subsequently restored the approved guards from the runbook in process scope, matched PAC/Az/WhoAmI and the expected-user guard, and returned `READY_FOR_LOCATION_EXECUTION` after 30 GETs and zero writes. The exact target URL and identifiers, and the user identity, are intentionally omitted.
- Before execution, PlanOnly matched all three fingerprints; the provisioning/recovery, app-composition, and readiness suites passed **550**, **32**, and **11** assertions, respectively.
- The same three synthetic suites passed again after reconciliation with the same assertion counts; offline PlanOnly fingerprints and `git diff --check` also passed. These checks validate the local path and documentation, not business-process acceptance.
- Under the separate Sprint 02F.3 owner authorization, a fresh GET-only preflight passed again. The exact solution/Publisher linkage, inventory (`os_sr_ta`, `os_sr_pos`, `os_sr_csrc`), Position and Candidate Source schemas/publication states, Location absence and component mapping, process-pinned identity, and Global `prvCreateEntity`, `prvCreateAttribute`, and `prvCreateCustomization` privileges were verified before writing.
- The bounded path created only `os_sr_loc`, `os_sr_loc_rmeml`, and `os_sr_loc_det`. Each step reconciled successfully with Strong-consistency GETs before proceeding. Final metadata verified Location / Locations, `OrganizationOwned`, primary ID `os_sr_locid`, primary name `os_sr_loc_nm`, the exact three approved custom columns, zero alternate keys, zero custom relationships, Solution membership, and `PUBLISHED_NO_PENDING_DELTA`. Environment audit settings and existing table metadata were unchanged; no business records were created.
- Request counts for the complete Sprint 02F.3 sequence: **126 GET** (30 standalone preflight plus 96 in the bounded create/final reconciliation), **3 POST** (one EntityDefinitions and two Attributes), **0 PublishXml**, **0 PATCH**, **0 DELETE**, and **0 retries**. No other Dataverse write was made.

## Phase 2D.1 Update — 22 October 2026

The owner authorized a fresh preflight and bounded composition of the existing `srapp` with the approved reference-table experience. Fresh guarded read-only checks matched the designated environment and PAC, existing Az, and Dataverse WhoAmI identities; the process-scoped expected-user guard matched. The unmanaged Solution `os_sr_bso_rs_support` and Publisher `os_bso_rs_support` with prefix `os` were verified. No environment switch or interactive login occurred.

- The existing `srapp` AppModule remains Active and Unpublished. The `RetrieveUnpublished` representation returned `componentstate=1`; the published-row GET returned 404. The existing Site Map is Published and contains only placeholder Area/Group/SubArea content; no separate unpublished layer was observed. The Solution export contains one `AppModuleSiteMap.SiteMapUniqueName=srapp` binding, while the direct `appmodulecomponents` inventory is empty.
- The four reference tables `os_sr_ta`, `os_sr_pos`, `os_sr_csrc`, and `os_sr_loc` were verified in the Solution. For each, the selected approved Main form is **Information** and the selected public active view is respectively **Active TA Directories**, **Active Positions**, **Active Candidate Sources**, and **Active Locations**. All 12 table/form/view app components were absent from `srapp`. Existing managed app-role associations resolved read-only to System Administrator and System Customizer.
- Live `ValidateApp` returned two warnings (`No component is referenced`; `App does not reference at least one entity`) and one error: **`App does not contain Site Map`**. The planned four-table Site Map delta is Settings > Administration > TA Directory, Positions, Candidate Sources, and Locations. The package-level Site Map binding did not satisfy live validation. The bounded AddAppComponents list did not include the existing Site Map, and no alternative association route was authorized.
- Result: **BLOCKED_BEFORE_WRITE**. No Site Map PATCH, AddAppComponents operation, POST, PublishXml, publish, role change, retry, or business-data read occurred. Across the Phase 2D.1 live preflights and diagnostics, the recorded count is **83 Dataverse GET requests**; all write and retry counts are zero. Resolve the Site Map component-scope decision and then perform a new preflight before any execution. See the [Model-driven App Automation Runbook](MODEL_DRIVEN_APP_AUTOMATION_RUNBOOK.md) and [Model-driven App Manifest](MODEL_DRIVEN_APP_MANIFEST.md).

## Phase 2D.2 Update — 22 October 2026

The owner explicitly authorized associating only the existing Site Map with the existing `srapp` AppModule through one bounded `AddAppComponents` operation. A fresh guarded preflight matched the designated environment and PAC/Az/WhoAmI identities; the process-scoped expected-user guard was pinned only after the identities matched. The unmanaged Solution and Publisher linkage were verified. The live Solution had exactly one intended Site Map root, matching the existing app-aware `srapp` Site Map and package-level unique-name binding. The Site Map ID/XML were read and preserved; the record was not created.

- Pre-write `ValidateApp` reproduced the exact blocker **`App does not contain Site Map`**, plus warnings “No component is referenced” and “App does not reference at least one entity.” No other blocking error was present. The direct `appmodulecomponents` inventory was empty, and the app was Active/Unpublished.
- The request contained the existing AppModule ID and exactly one typed `Microsoft.Dynamics.CRM.sitemap` component using the verified `sitemapid`; no tables, forms, views, roles, or other components were included.
- Exactly one `AddAppComponents` POST returned **HTTP 204**. GET-only reconciliation found exactly one direct Site Map app component and no other direct AppModule component. The AppModule identity/state, Site Map identity/XML/publication state, and existing app-role associations remained unchanged.
- Post-write `ValidateApp` no longer returned “App does not contain Site Map.” The warning “App does not reference at least one entity” remains; no entity/form/view components were in this task’s scope. Outcome: **VERIFIED_SITEMAP_ASSOCIATED**. At Phase 2D.2 close, reference-table composition remained a separate Phase 2D.3 task requiring authorization; that authorization was subsequently provided and the latest preflight result is recorded below.
- Recorded Dataverse Web API counts for Phase 2D.2: **75 GET** (25 in the dry-run preflight and 50 in the apply preflight plus post-write reconciliation), **1 AddAppComponents POST** (HTTP 204), **0 other POST**, **0 Site Map PATCH**, **0 PublishXml**, **0 publish operations**, **0 role changes**, and **0 retries**. PAC identity checks and read-only Solution exports are separate CLI operations and are not included in the script’s Web API GET counter.
- Regression validation passed after the implementation update: **52** app-composition assertions, **550** provisioning/recovery assertions, **11** readiness assertions, and `git diff --check`.

## Phase 2D.3 Initial Preflight — 22 October 2026 (Superseded)

The owner authorized the bounded reference-UI composition scope. The local guarded mode now requires the exact four approved table/Main-form/public-view records, the existing Site Map as the only starting direct app component, the expected two app roles, a successful 12-component reconciliation and intermediate `ValidateApp` before the single ETag-protected Site Map PATCH, and final GET-only validation. The operation order is AddAppComponents POST first, Site Map PATCH second; publishing, role changes, retries, and unrelated writes remain blocked. Synthetic regression tests exercise the exact payload and 13-component final inventory.

- The first Phase 2D.3A attempt stopped before a Dataverse request because the process-scoped target and expected-user guards were unavailable. Later, two fresh guarded runs matched PAC, existing Az, and Dataverse WhoAmI identities and reached the `appmodules` collection lookup, which returned HTTP 200 with zero matching published rows. Neither run established the draft app's collection cardinality; the app was not classified absent or duplicated. No interactive login or environment switch occurred.
- These initial attempts made **8 Dataverse GET** total and **0 writes or retries**. Their result was superseded by the fresh guarded dry run in Phase 2D.3A below.

## Phase 2D.3A Update — 22 October 2026

The approved VN LMV IT organization URL and environment/organization guards were restored from the authoritative runbook into a short-lived process only. PAC identity, the existing Az user context, and Dataverse WhoAmI matched; only then was the verified Dataverse user GUID pinned to `BSO_RS_EXPECTED_USER_ID` for that process. No interactive login, environment switch, or persistent guard configuration was used.

- The unmanaged Solution `os_sr_bso_rs_support` and linked Publisher `os_bso_rs_support` with prefix `os` were freshly verified. The exact existing `srapp` was read through its unpublished AppModule representation as BSO-RS-Support, Active / Unpublished. The published `appmodules` collection query returned zero matches; this was not treated as absence. Exactly one type-80 AppModule root exists in the target Solution, so no duplicate project AppModule exists in that Solution.
- The existing app-aware `srapp` Site Map was uniquely resolved, remains Published, and remains directly associated with `srapp`; one Solution type-62 root and one `AppModuleSiteMap.SiteMapUniqueName=srapp` export binding were verified. Its existing ETag was available. The starting direct app component set was exactly this Site Map.
- Fresh component resolution found exactly four approved tables, four active Information Main forms, and four public active views. The four table roots were present in the target Solution; the exact form and view IDs were confirmed in the read-only Solution export. The exact AddAppComponents payload contains 12 distinct components (4 entity, 4 systemform, 4 savedquery), no Site Map, and no unrelated component. Normalized payload SHA-256: `ac66583cc589e1da351cf95025e3a902d8aa54484e9e68f1ba10ee6569269a50`.
- The live Site Map transformation preserves the existing placeholder Area/Group/SubArea identities and proposes only the approved Settings > Administration entries: TA Directory (`os_sr_ta`), Positions (`os_sr_pos`), Candidate Sources (`os_sr_csrc`), and Locations (`os_sr_loc`). No Candidate Operations or future-feature navigation is included.
- `ValidateApp` succeeded with one non-blocking warning, `App does not reference at least one entity`; the Site Map blocker and all blocking errors are absent. The existing app-role associations remain System Administrator and System Customizer.
- **Outcome: READY_FOR_REFERENCE_UI_EXECUTION.** The successful GET-only dry run used **27 Dataverse Web API GET** and **0 writes**. Across all guarded dry-run attempts and focused read-only diagnostics in this Phase 2D.3A continuation, the recorded total is **138 GET**; the five PAC Solution exports are separate read-only CLI operations and are excluded from the Web API counter. Cumulative counts: **0 AddAppComponents POST**, **0 Site Map PATCH**, **0 other POST**, **0 PublishXml**, **0 app publish**, **0 role changes**, and **0 retries**.
- Regression validation passed: **89** app-composition assertions, **550** provisioning/recovery assertions, **11** readiness assertions, and `git diff --check`. No Dataverse write or publication was performed. The next task is the separately invoked, already-authorized bounded Phase 2D.3 Apply; it must stop on any changed preflight condition and must not publish `srapp`.

## Phase 2D.3B Update — 23 October 2026 (Partial State)

The owner-authorized Apply performed one bounded AddAppComponents operation after a fresh guarded preflight and exact payload fingerprint check. Its GET-only read-back confirmed all 12 approved components plus the existing Site Map. The operation then stopped at a pre-PATCH integrity gate. No Site Map PATCH, retry, or publication was performed.

- The final preflight re-matched the VN LMV IT guards and PAC/Az/WhoAmI identities, process-pinned the verified expected user, confirmed the unmanaged Solution/Publisher/prefix, existing `srapp` Active/Unpublished, the existing Site Map, expected role associations, and the Site-Map-only starting direct component set. Freshly resolved payload SHA-256 matched the approved value `ac66583cc589e1da351cf95025e3a902d8aa54484e9e68f1ba10ee6569269a50`.
- Exactly one AddAppComponents POST was dispatched. The guarded workflow proceeded to read-back, so it returned a 2xx response; the exact HTTP status was not retained in the sanitized execution summary. No retry occurred.
- GET-only reconciliation found exactly 13 direct components: one Site Map, four entities, four Main forms, and four views. The existing roles remained System Administrator and System Customizer. `srapp` remains Active/Unpublished. The existing Site Map remains Published with its placeholder navigation; it was not patched.
- The intermediate and subsequent GET-only `ValidateApp` reads reported `ValidationSuccess=true`, zero blocking errors, and nine warnings. Eight warning entries had empty Message and CRM error code `0`; one warning read: “Entity doesn’t reference a form or view. App users will see all forms and views.” The former `App does not reference at least one entity` warning and the Site Map blocker were not present.
- The composition controller stopped before PATCH at a pre-PATCH integrity gate. The sanitized wrapper did not retain which exact local predicate triggered that stop; do not infer a concurrent Site Map change or a role change from the exception alone. A subsequent independent GET confirmed current component, app, Site Map, and role state. No automatic repair or second write was attempted.
- **Outcome: PARTIAL_STATE.** Counts for this task, including GET-only reconciliation after the stop: **110 GET**, **1 AddAppComponents POST** (2xx; exact status not retained), **0 Site Map PATCH**, **0 other POST**, **0 PublishXml**, **0 app publish**, **0 role changes**, and **0 retries**. No additional write was made.
- Post-execution regression validation passed: **91** app-composition assertions, **550** provisioning/recovery assertions, **11** readiness assertions, and `git diff --check`. The local guard now checks the exact approved SHA-256 before the POST and uses the freshly reread Site Map ETag if the PATCH gate is reached.

## Phase 2D.3C Update — GET-Only Composition Diagnosis

The guarded diagnostic used fresh VN LMV IT target guards and matching PAC/Az/WhoAmI identities, with the verified user pin scoped to the diagnostic process. It made no Dataverse changes. The current Solution and Publisher match the approved unmanaged `os_sr_bso_rs_support` / `os_bso_rs_support` / `os` target. The adopted `srapp` remains Active/Unpublished, the existing Site Map remains directly associated and Published, its ETag is available, and the expected System Administrator and System Customizer roles remain associated.

- The live direct inventory has 13 records with nominal counts of four type-1 entities, four type-60 forms, four type-26 views, and one type-62 Site Map. Exact object identity reconciliation fails: all eight selected Information forms and public active views match their approved component IDs, but none of the four type-1 records matches an expected reference-table metadata ID. The four entity component IDs therefore remain unresolved; do not treat the count/type inventory as the exact approved 12-component set.
- The app-component records return an empty `rootappmodulecomponentid` and null `rootcomponentbehavior` for the forms and views (and no populated root ID for the other direct records). The forms/views themselves resolve to their intended parent tables by their form/view metadata. This establishes that parent metadata exists, but not that the app-component hierarchy links those assets beneath the intended entity components.
- `ValidateApp` succeeds, with zero blocking errors and nine warnings. Eight asset warnings have null messages and CRM code `0`; each has one required type-1 entity component with the expected schema name (`os_sr_ta`, `os_sr_pos`, `os_sr_csrc`, or `os_sr_loc`) for its form or view. The ninth warning has CRM code `-2147155691` and says “Entity doesn’t reference a form or view. App users will see all forms and views.” There is no Site Map blocker.
- Reproduction of the local exact-composition check fails at `Assert-ReferenceUiComponentState -RequireComposed` with `Unexpected direct AppModule component exists.` This is the first failing predicate in the current reconciliation order. The Phase 2D.3B wrapper did not retain its inner exception, so the reproduced failure is the strongest available explanation, not proof of the exact historical exception. The current `Get-ReferenceUiValidationState` warning predicate only counts the exact text `App does not reference at least one entity`; its count is zero here and it does not recognize the actual entity/form/view warning. Do not relax the exact component gate or use that warning count as evidence of successful linkage.
- The Site Map transformer produces the approved Settings > Administration navigation for TA Directory, Positions, Candidate Sources, and Locations. Semantic-preservation and duplicate-navigation-ID checks pass; the current published XML still contains only the placeholder node, so a change is required. The fresh ETag is available, but the Site Map remains unpatched because exact app composition failed.
- The most recent successful guarded diagnostic reported **30 GET**, **0 POST**, **0 PATCH**, and **0 writes**. Other diagnostic attempts also used only GET; their failed local report formatting did not retain counters, so a cumulative Phase 2D.3C GET total is **UNKNOWN**. AddAppComponents, Site Map PATCH, other POST, PublishXml, app publish, role changes, and retries all remain **0** for this diagnostic.
- **Outcome: LIVE_STATE_INCONSISTENCY.** Do not repeat AddAppComponents or patch/publish `srapp`. Resolve the four unexpected type-1 component identities and the form/view root linkage using a separately authorized, freshly guarded plan before another composition attempt.

## Phase 2D.3F Update — GET-Only Entity Identity Diagnostic

After fixing the local diagnostic-mode process-pin allow-list, one fresh guarded diagnostic completed. It restored target guards from the authoritative runbook in the short-lived process, verified PAC/Az/Dataverse WhoAmI agreement, and set the expected-user pin only after identity agreement. The exact VN LMV IT target, unmanaged Solution `os_sr_bso_rs_support`, Publisher `os_bso_rs_support` / prefix `os`, and existing `srapp` identity/state were confirmed. No interactive login or environment switch occurred.

- The direct app inventory reported 13 components: one Site Map, four type-1 entities, four forms, four views, and no other component types. `srapp` remains Active / Unpublished. The existing app-aware Site Map was resolved as `srapp`; an ETag was available. The observed role associations remain System Administrator and System Customizer.
- Each type-1 component had a present, syntactically valid object ID, matched the queried `entities.entityid`, returned HTTP 200 with exactly one row, and matched its component-to-app association. However, all four rows returned the logical name `entity`, not the expected `os_sr_ta`, `os_sr_pos`, `os_sr_csrc`, and `os_sr_loc`. The approved-payload entity IDs were absent from the diagnostic projection, so payload-ID equality comparisons were unavailable. The structural identity-contract check passed, but the approved-name check failed with `ENTITY_LOGICALNAME_UNEXPECTED`; aggregate result: `ENTITY_MAPPING_WRONG_LOGICALNAME`. Exact intended table identity remains unverified and the composition gate fails.
- The four `Information` Main forms and four expected public active views were independently found by name and were active. This does not repair or prove the entity mapping. A GET-only `RetrieveAppComponents` attempt returned HTTP 404; this does not establish that the app has no components and was not used to override the direct-inventory evidence.
- `ValidateApp` returned success with zero blocking errors and nine warnings: eight `UNRESOLVED_REQUIRED_COMPONENT` warnings for the forms and views, plus a non-blocking functional warning with code `-2147155691`. A successful validator result does not satisfy the failed logical-name identity gate.
- The deterministic local Site Map semantic projection used the freshly retrieved XML: the existing placeholder Area/Group/SubArea would become Settings > Administration with the four approved reference-table entries. The projection was not patched. Since the exact entity mapping gate failed, the result is not readiness to update navigation; no Site Map XML, ETag, or roles were changed.
- **Outcome: FAILED_VALIDATION / NOT READY FOR SITE MAP PATCH.** Counts: **32 GET** (including the 404 `RetrieveAppComponents` request), **0 AddAppComponents POST**, **0 RemoveAppComponents**, **0 Site Map PATCH**, **0 other POST**, **0 PublishXml**, **0 app publish**, **0 role changes**, **0 retries**. `WritesMayHaveOccurred=false`.
- Focused offline validation passed **118** app-composition assertions, **550** provisioning/recovery assertions, **11** readiness assertions, and `git diff --check`. The diagnostic-mode process pin is limited to the guarded read-only diagnostic path. No commit or push occurred.

## Facts

- Sprint 02B.1 added a Position-only `-CreateOnlyRecovery` path with a fixed SHA-256 payload guard, explicit expected-user and authorization-reference gates, one-POST/no-retry controls, and GET-only reconciliation. Its initial synthetic suites passed 446 provisioning/recovery, 32 app-composition, and 11 readiness assertions. The mode was subsequently used once under separate owner authorization in Sprint 02C; the response status was not retained, and its immediate reconciliation reported Position absent. At that time no further Position create/recovery POST was authorized; Sprint 02D later separately authorized a conditional publication, which was not executed because publication state remained UNKNOWN.
- The repository initially contained only `BSO-RS-Support-Phase0-Blueprint.md` plus Git metadata. The blueprint is a draft for design review, not a record of deployed resources.
- Phase 0 created the documentation and governance foundation. Phase 1B created only the project Publisher and an empty unmanaged Solution in the explicitly selected VN LMV IT Production environment for internal IT development.
- Verified Publisher: **BSO-RS-Support Publisher**, unique name `os_bso_rs_support`, customization prefix `os`, option value prefix `10001`, ID `ee73e9f3-87cb-f111-a05a-000d3a64b349`.
- Verified Solution: **BSO-RS-Support**, unique name `os_sr_bso_rs_support`, version `1.0.0.0`, unmanaged, ID `63f48907-88cb-f111-a05a-000d3a64b349`, linked to the project Publisher.
- VN LMV IT is a Production environment explicitly selected for this internal IT development scope. Its URL and environment/organization IDs were verified during execution but are not recorded in this repository.
- Phase 1D-C owner approval authorized exactly `os_sr_ta`, including plural display name **TA Directories**. Dataverse Web API created the table and its two approved name/email columns using `MSCRM.SolutionUniqueName: os_sr_bso_rs_support`, then published only that table. No additional project tables, business records, custom relationships, alternate keys, roles, apps, flows, or Azure resources were created by this deployment.
- Independent metadata GETs verified **TA Directory / TA Directories**, `OrganizationOwned`, primary GUID `os_sr_taid` (`Uniqueidentifier`, primary ID), primary name `os_sr_ta_nm` (**TA Name**, String/Text, 200, `ApplicationRequired`, `IsPrimaryName=true`), and `os_sr_ta_eml` (**TA Email**, String/Email, 254, `ApplicationRequired`). Standard `statecode/statuscode` exist; no custom `is_active` or unintended custom columns/alternate keys exist. See [Data Model](DATA_MODEL.md).
- Solution membership is verified through the table root component with `rootcomponentbehavior=0` (**Include Subcomponents**). Separate attribute-component rows are not present or required for this whole-table inclusion. The initial single Apply invocation exited with a false-negative membership-verifier error after both creates and table-scoped publication; only read-only reconciliation followed. The local verifier was corrected and independent read-back passed. No creation retry, deletion, recreation, or association repair was performed.
- Phase 1C covers the wider 15-table design. The approved TA, Position, Candidate Source, and Location reference-table slices are verified as implemented; remaining schema choices and components stay proposed. Phase 1D-B's earlier absence/empty-Solution checks are historical pre-creation evidence. At the earlier Phase 1D-D check, inventory contained only `os_sr_ta`; that is no longer the current inventory.
- Phase 1D-D Apply and all three plural labels were explicitly approved by the project owner on 20 October 2026. The single `os_sr_pos` Apply invocation reached the first `POST EntityDefinitions` attempt and received HTTP `401 Unauthorized`; the script stopped with exit code 1 and reported `WritesMayHaveOccurred=true`. No Apply was attempted for `os_sr_csrc` or `os_sr_loc`. The subsequent read-only reconciliation at that time found no `os_sr_pos` metadata and confirmed the project inventory was exactly `os_sr_ta`; that historical absence was later superseded by the Sprint 02C.1 verified Position state above. **Root cause is UNKNOWN.** The failed request's body/code, WWW-Authenticate challenge, request/correlation IDs, timestamp, and token expiry were not captured. Transcript ordering shows the typed confirmation and failure occurred within seconds, with successful GETs before the POST. Do not retry or recreate Position.
- Read-only effective privilege calls for the authenticated user returned Global depth for `prvCreateEntity`, `prvCreateAttribute`, `prvCreateCustomization`, and `prvPublishCustomization`; a missing named metadata-create privilege is not supported by evidence. A later in-memory token inspection confirmed correct tenant, Dataverse audience, delegated scope, and validity at that later time, but it is not evidence about the failed token. Environment auditing remains disabled, retention remains 30 days, user-access auditing remains disabled, and the security-role snapshot hash matches pre-Apply. No business records or security-role changes were made. Location's requiredness/name source remains [Room/Resource Email](DATAVERSE_SCHEMA_SPECIFICATION.md): metadata `None`, with conditional booking validation reserved for the future operation.
- The provisioner now validates token tenant/audience/scope/expiry, refreshes with supported Az.Accounts when less than five minutes remain before any request (including after confirmation), and captures sanitized HTTP status/error/challenge/request/correlation/path/timing diagnostics without tokens/full headers. This is preventive hardening; it does not establish the historical 401 cause.
- Sprint 02C.1 fresh live reconciliation made 33 GET requests and zero writes. It verified project tables `os_sr_ta` and `os_sr_pos`; Position matches the approved display labels, organization ownership, primary GUID/name, String/Text primary-name column, length 200, and ApplicationRequired level. No unexpected custom Position attributes, alternate keys, custom relationships, or unmapped Entity/Attribute Solution components were found; existing table metadata remained unchanged. Solution `os_sr_bso_rs_support` and Publisher `os_bso_rs_support` (`os`) remain verified. This establishes the current state, not which historical request created it. A separate GET-only app dry run made 12 GETs and observed `srapp` Active/Unpublished (`componentstate=1`) and the Site Map with no unpublished layer reported. No application write occurred in this sprint.
- Sprint 02C.1 locally hardened exception-path diagnostics in the provisioner. Future failures retain only validated HTTP status, allowlisted error code, fixed safe summary, validated request/correlation GUIDs, allowlisted authentication-challenge properties, exception/transport category, relative API path, dispatch/write-may-have-occurred Booleans, and reconciliation outcome. Missing status is serialized as `UNKNOWN`; terminal classification distinguishes 401, 403, validation 4xx, 429, 5xx, timeout, transport failure, and unknown HTTP failure. Raw bodies, full headers, tokens, identities, and full URLs are not serialized. The synthetic provisioning/recovery suite passes 518 assertions; the separate app-composition and readiness suites pass 32 and 11 assertions. These changes cannot recover diagnostics from the earlier operation.
- Phase 2A read-only inspection on 21 October 2026 reconfirmed VN LMV IT identity, the `os` Publisher, and unmanaged Solution `os_sr_bso_rs_support`. Subsequent Phase 2C-R1 PAC inventory lists five apps, including BSO-RS-Support with unique name `srapp`, Saved - Not Published. No `os_srapp` unique name exists, but the existing display name conflicts with the authorized create. The project custom-table inventory is only `os_sr_ta`; Position, Candidate Source, and Location remain absent. The project Solution contains the TA Entity root with Include Subcomponents. A read-only export verified TA's Information Main, Card, and Quick forms and seven saved queries; the default public view is Active TA Directories. No app-specific component changes occurred in Phase 2C. No business rows were read and temporary exports were removed.
- Phase 2C-R1 read-only reconciliation, 21 October 2026: PAC lists an existing **BSO-RS-Support** app with actual unique name `srapp`, status **Saved - Not Published**, and App ID matching the type-80 Solution-component root. The type-80 row exists in both the project and Default Solutions. No `os_srapp` AppModule exists, but the existing display name is a confirmed conflict with creating a second app under this approved scope. Live `solutioncomponent.componenttype` option metadata has 180 choices and omits 80/10091. Supported required/dependent component functions recognize both: type 80 has three required components and one dependent (type 10091); type 10091 requires type 80 and a type-10094 component, with no dependents. The type-80 dependencies resolve to the existing default icon, System Administrator, and System Customizer roles. Type 10091 correlates to an `AppModuleSiteMaps` export entry and live `sitemapnameunique=srapp`, but its object ID does not match the sitemap ID and public documentation does not define type 10091. Classify type 80 as **identified, confirmed app conflict**; type 10091 as **unidentified exact component, dependency-linked to that app**. No writes, publishing, role/audit changes, or business-row reads occurred. Stop; owner/admin must reconcile the existing app before any new creation direction.
- Phase 2C-R2 read-only verification, 21 October 2026: PAC and `RetrieveUnpublished` identify AppModule `3709bb7c-28cd-f111-a05c-70a8a581cbfa`, display name **BSO-RS-Support**, unique name `srapp`, `statecode=0`/`statuscode=1` (Active), `componentstate=1` (Unpublished), unmanaged. `publishedon` was absent; the standard published-row retrieval returned 404 and the published collection query returned no matching row. The unpublished representation did not return the AppModule Publisher lookup; the project Solution's Publisher is verified separately and must not be assumed to be the AppModule Publisher. Created and modified timestamps are both `2026-10-21T08:22:10Z`; both actor lookups resolve to the active PAC user, with no delegate recorded. The app is a root type-80 component in `os_sr_bso_rs_support` and Default Solution. The project Solution has three root objects: type 80 AppModule, type 62 Site Map, and type 1 TA table; type 10091 is an additional child of the type-80 component. The type-62 object ID matches the live `srapp` Site Map ID; type 10091's object ID does not. Type 10091 has a Published dependency on this AppModule and an Unpublished dependency on a separate type-10094 object found in Default and managed `msdyn_AppFrameworkInfraExtensions`; its exact identity remains unknown and it is not the Site Map record itself. The draft's `appmodulecomponent` query returned zero rows; `appgraph` and `configxml` are empty, and `RetrieveAppComponents` could not retrieve the unpublished draft. The Site Map is app-aware, Published, and contains only an empty Area/Group/SubArea placeholder, with no Entity, URL, or page target. No app-linked form, view, or page association was found. The app-role intersection has two active managed roles: System Administrator and System Customizer. Classify adoption as **B: suitable only after approved changes**, not ready now. Owner approval is required to accept actual name `srapp` instead of expected `os_srapp`, verify the AppModule Publisher, define least-privilege app roles, configure app components/navigation, resolve type 10091, and authorize adoption. No Dataverse writes, publishing, role/audit changes, or business-row reads occurred.
- Read-only audit assessment on 19 October 2026: environment auditing is disabled, configured retention is 30 days (technical setting only; not approved policy), and user-access auditing is disabled. No audit settings were changed. Audit capacity, historical audit logs, current table/column audit flags, and other-application dependencies remain unknown; see [Audit Impact Assessment](AUDIT_IMPACT_ASSESSMENT.md).
- Power Apps Premium and Dataverse usage in production are approved in principle, according to the supplied product context; detailed capabilities, identities, capacity, and permissions remain unverified.
- Historical reference files cited by the blueprint and any ATSugg technical documentation were absent at inspection. Live ATSugg schema/data access is not established.

## Blockers and decisions
- Phase 2C-R3 owner decision, 21 October 2026: officially adopt existing AppModule **BSO-RS-Support**, actual unique name `srapp`, ID `3709bb7c-28cd-f111-a05c-70a8a581cbfa`, in Solution `os_sr_bso_rs_support` in VN LMV IT. This is an app-only naming exception; `srapp` supersedes the prior `os_srapp` proposal. No additional AppModule, rename, or recreation is needed or authorized. Phase 2C is closed by adoption, not by a successful Create. Solution membership is verified by the type-80 root; the AppModule's own Publisher lookup remains **UNKNOWN** and is not inferred from the Solution Publisher. At that historical checkpoint, the Phase 2D plan was not authorized; later Phase 2D.3 authorization and the blocked preflight are recorded above. Phase 2C-R2 is the adoption-time composition baseline. The subsequent Phase 2D-P GET-only verification below reconfirmed the AppModule and Site Map states, empty direct component list, role associations, type 80/62 roots, and type 10091 identity UNKNOWN. Exact TA Main form and Active public view IDs are documented in the [App Manifest](MODEL_DRIVEN_APP_MANIFEST.md). No Phase 2D operation occurred at the time of that checkpoint.
- Phase 2D-P read-only verification, 21 October 2026: a target-identity-checked DryRun made 12 GETs and zero PATCH/POST requests. It reconfirmed AppModule `srapp` Active/Unpublished, Site Map `srapp` Published with placeholder XML and no separate unpublished layer returned, TA ObjectTypeCode `11005`, Main Information form `e076f089-e35b-46f3-b123-9cf0463759e5` (type 2, Active/Published), and public Active TA Directories view `2cb98672-8176-4337-af5e-d6aabcac8f2d` (query type 0, Active/Published). The live Solution export still has one `AppModuleSiteMap.SiteMapUniqueName=srapp` entry; direct `appmodulecomponents` remains empty. Live `$metadata` verified AddAppComponents parameters `AppId: Edm.Guid` and `Components: Collection(mscrm.crmbaseentity)` plus primary-key properties for Entity, Site Map, Form, and View. AppModule Publisher remains UNKNOWN; type 10091 exact identity remains UNKNOWN. The proposed Site Map XML preserves its existing three node IDs. No app composition, publication, role/audit change, business-row read, or Dataverse write occurred. Phase 2D readiness was BLOCKED pending separate authorization and runtime behavior checks at that time; the later Phase 2D.1 result is recorded above.

Schema owner approval and remaining field/choice decisions; dedicated Dev/Test availability and production-environment governance; BSO connector identity and mailbox authorization; TA and room calendar permissions; DLP; storage/retention and privacy; LEGO API contract; ATSugg schema/data quality; capacity and production operations. Details are in [Product Decisions](PRODUCT_DECISIONS.md) and [Dataverse Schema Specification](DATAVERSE_SCHEMA_SPECIFICATION.md).

## Current next authorized action

The Phase 2D.3C `LIVE_STATE_INCONSISTENCY` conclusion is withdrawn as unsupported: `appmodulecomponent.objectid` for a type-1 component must be resolved through `entities.entityid` to `logicalname`; it must not be compared with `EntityDefinitions.MetadataId` or `appmodulecomponentid`. The Phase 2D.3D HTTP 400 occurred because the resolver used unsupported `GET /entities(<guid>)`; Phase 2D.3E uses the `entities` collection. The latest Phase 2D.3F run passed the target and PAC/Az/WhoAmI guards, then failed the exact identity gate because every queried entity row returned logical name `entity`. It made 32 GETs and zero writes; `RetrieveAppComponents` returned HTTP 404. Although `ValidateApp` had zero blocking errors, the four type-1 components do not resolve to the approved tables. Do not repeat AddAppComponents, patch the Site Map, or publish `srapp`. First determine the supported entity identity/read contract from the observed collection response without weakening the fail-closed check; any further live diagnostic requires a fresh guarded scope.

## Historical next-action statement (superseded)

Phase 1D reference-table provisioning is complete for the currently approved TA, Position, Candidate Source, and Location slices. No further table, column, relationship, key, app, role, Flow, or business-data operation is authorized by Sprint 02F.3. Phase 2C is closed by owner-approved adoption of existing AppModule `srapp`; no AppModule Create, rename, or recreation occurred. Phase 2D composition planning is documented in the runbook but execution is **not authorized**. Do not alter navigation, components, roles, or publication without applicable approval. No business-data population, audit activation, or security changes occurred; no Git commit or push was made. Resolve directory identity/duplicate and audit-policy decisions before business use. The [Phase 1D-B Reference Table Runbook](PHASE_1D_B_REFERENCE_TABLE_RUNBOOK.md) is historical planning evidence and does not authorize additional changes.

## Completion evidence

Repository documentation can be checked for required paths, relative links, frontmatter, conflicting rules, secret-like content, and truthful status. No Power Platform or business acceptance testing is applicable to Phase 0. See [Implementation Plan](IMPLEMENTATION_PLAN.md).

Phase 1D-C evidence: final preflight passed with PowerShell 7.6.7, Az.Accounts 5.5.3, authorized Az/Dataverse user and organization, PAC target, Publisher prefix, unmanaged Solution version `1.0.0.0`, and no pre-existing project tables. Post-creation metadata/schema, Solution inclusion, inventory, and audit comparison passed independently. Environment auditing remains disabled, retention remains 30 days (not approved policy), and user-access auditing remains disabled. No business-row requests were issued; this is deployment-path evidence, not a business-data census or application acceptance test.

Phase 1D-D execution evidence, 20 October 2026: final preflight passed (only TA existed; three targets absent). `os_sr_pos` received HTTP 401 on its first metadata POST. Immediate read-only reconciliation found zero Position rows and only TA metadata. Current effective Entity/Attribute create and customization privileges were verified Global; historical response/token diagnostics are unavailable, so root cause remains unknown. After local diagnostic hardening, parser/tests passed and fresh authenticated DryRuns for TA and all three targets each returned 15 GETs and 0 POSTs. TA, inventory, audit settings, and role snapshot remained unchanged. Phase 1D-D status remains blocked/partial.
