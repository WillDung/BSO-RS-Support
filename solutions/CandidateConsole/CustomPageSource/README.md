# Scheduling Custom Page native source

**Current status (2026-12-13):** the existing page was published in VN LMV IT under the scoped owner approval in Issue #64 comment 7667570215. Execution Agent report 7668139756 and release commit `bb53ef3` establish reported end-to-end acceptance for the owner BSO through the actual `srapp` Candidate Console: Online, Onsite, adjacent slot selection and minute-exact Common Free Windows passed. Manual Confirm remains disabled.

The second approved BSO must still test in their own authenticated Console session. Weekend, past-date and stale-result UI behavior remain untested live. Reuse the existing release evidence; no repeat of the old unpublished-page or Flow-level acceptance steps. Keep the approved native caller/resource checks and rollback baseline. If authorization or an essential release check fails, follow the scoped rollback procedure. No booking or Candidate writes are in scope.

The recovered binary, Canvas metadata, mailbox defaults and connection configuration remain protected outside Git.

## Scheduling Assistant V2.1b (compact, unified time selection, range selection) — PUBLISHED

[Src/Screen1.pa.yaml](Src/Screen1.pa.yaml) holds the published V2.1b source (Issue #64 comments 7672367150 and 7673299033;
see [CURRENT_STATE.md](../../../docs/CURRENT_STATE.md)). V2.1b adds a dynamic gallery height
(`Max(6, CountRows(Filter(colSlots, StartAt > varCurrentTime)))`) and anchor/range slot selection with an inline hint
(`varAnchorStart`, `varSlotHint`); the Console is unchanged. Changes against V2: the Available Slots gallery is 6 columns (width >= 900), 5 (>= 560), 4 (>= 420), else
3, with 28 px tiles and no scrollbar (all 32 slots reachable); header, timeline, summary and footer are compacted and
adapt below 810/760 px; the `Exact time` tab and Common Free Window cards are removed (the graphical Common Free
timeline stays). Start/End inputs always sit under the slots and are **mutually exclusive** with slot selection:
typing in either field clears selected slots and disables the gallery; when both are valid HH:mm (ICT) they are validated
directly against exactly one verified `colWindows` entry (future, `end > start`, result unexpired); clearing both fields
re-enables slots; **Clear selection** resets everything; TA/Room/Date/Mode changes and expiry clear manual inputs.
`btnSyncManual` + `tmrManual` (300 ms) maintain `varManualKey` for this behavior. Flow contract, validation, expiry and
`btnConfirm` (disabled) are unchanged. Confirm readiness is analysed in
[ROUND1_CONFIRMATION_BOOKING_READINESS.md](../../../docs/ROUND1_CONFIRMATION_BOOKING_READINESS.md).

## Scheduling Assistant V2 Full Page (published; superseded by the V2.1 draft above once approved)

[Src/Screen1.pa.yaml](Src/Screen1.pa.yaml) now holds the owner-approved Option B redesign: a responsive Full Page
(`GroupContainer` layout, ~70% workspace / ~30% Selection Summary, stacked below 1000 px) with header and Back to
Candidate Console, TA / Online-Onsite / Room (Onsite only) / Date inputs, a status bar with text plus glyph, an SVG
timeline (09:00-17:00 ICT, TA, Room for Onsite, Common Free, minute-proportional, built only from `colIntervals` and
the already-verified `colWindows`), `15-minute slots` and `Exact time` tabs, a collapsed Advanced details section and a
footer with the advisory notice, disabled Confirm and Return. The Flow request/response, response validation,
expiry, selection-invalidation, debounce and `btnLoad`/`btnAcceptResponse`/`tmrExpiry` logic are unchanged.

State: **published** in VN LMV IT on 2026-12-13 under the owner approval in Issue #64 comment 7671626205 and verified live from the
Console (Schedule Round 1 opens this page as a Full Page inside `srapp`). Console navigation
(`navigateTo(..., { target: 1 })` plus single-use return state) is deployed and pinned in
[CANDIDATE_CONSOLE_SCHEDULING_ASSISTANT_V2_LOCAL_MANIFEST.json](../../../docs/CANDIDATE_CONSOLE_SCHEDULING_ASSISTANT_V2_LOCAL_MANIFEST.json).

## Files and runtime boundary

- [Src/App.pa.yaml](Src/App.pa.yaml): released context/lookup flags are true;
  manual action remains false. The checked-in Bridge definition remains
  a fail-closed template; the live runtime gate is separately controlled
  in authorized tenant configuration.
- [Src/Screen1.pa.yaml](Src/Screen1.pa.yaml): actual native controls and Power Fx
  behavior properties: Candidate `Param("entityName")`/`Param("recordId")`,
  TA/Room/date, debounced automatic lookup, Online/Onsite, contiguous quarter-hour
  selection, exact-minute input validated against one verified Common Free Window (V2.1: unified with the slot gallery, mutually exclusive), separate
  TA/Room partition and individual event details, correlation rejection, expiry,
  explicit loading/error/empty states, notes and disabled Confirm.
- [ManualConfirm.OnSelect.fx](ManualConfirm.OnSelect.fx): **unattached binding
  candidate**, not an executable/discovered API claim. It specifies the exact
  existing audited action, future onsite inputs, correlation, readback and
  no-retry uncertainty behavior. It never uses `Patch` or a calendar booking API.
- [availability-contract.js](availability-contract.js): reference oracle only.
  Canvas does **not** execute this JavaScript. Runtime lookup uses native Flow
  actions and Power Fx, not a hosted JavaScript adapter.
- [Native bridge definition](../../../automation/SchedulingAvailabilityBridge/definition.json)
  and [Flow binding procedure](../../../automation/SchedulingAvailabilityBridge/README.md):
  native actions using existing connection references; not a deployable export.

The page's response acceptance rejects incomplete/overlapping partitions,
unverified common windows, unsupported states, wrong correlation and expired
results. It clears selection immediately on input change. Individual event
boundaries remain separate even if partition states are merged. Selection and
partition times use Vietnam time independently of the browser's timezone; the
event list additionally exposes explicitly labelled exact UTC timestamps,
without rounding fractional event boundaries for display. Selection galleries
use compact rows and focusable selection targets; changing selection mode or
expiry clears the chosen window. The recovered `ModernTextInput@1.1.2` family
uses `Default` for the notes input.

## Historical Studio configuration actions (as of 2026-12-10; superseded by current status)

Component-specific apply is authorized; the source import is complete. Resume
the existing page's Studio session and explicitly accept its existing
`getSchedule` connection consent before proceeding. No new environment, account,
connection or Graph permission is approved. A missing consent is not evidence
of a missing connector and must not be bypassed.

**Studio readback (2026-12-10):** the Data pane shows `Candidates`,
`TA Directories`, and `Locations`. App Checker marks `TA Directories` and
`Locations` unused because the tracked formulas previously referenced different
aliases. The tracked formulas now use the visible aliases, but this correction
has not yet been loaded, saved, or compiled in Studio. Resumed Studio
data-source details identify `Candidates` as table `os_sr_cand`; no binding
change was needed. The underlying logical tables for `TA Directories` and
`Locations` remain unverified.

1. Retain the protected recovered `.msapp` and complete bridge definition as
   rollback inputs. The local SourceCode pack was made by overlaying these
   sanitized `Src` files onto a **copy** of recovered metadata. That metadata is
   deliberately not reconstructed in Git. PAC pack validates container/source
   construction, not Power Fx type checking.
2. Open the existing imported Custom Page in Power Apps Studio. Its SourceCode
   container has `packed.json` `LoadConfiguration.LoadFromYaml: true`; the
   retained old `Controls` cache is not proof of replacement compilation.
   Load the imported `Src`, preserve installed control versions, and validate
   it in Studio before considering it usable.
3. Verify the existing native current-environment Dataverse table bindings:

   | Studio formula identifier | Intended logical table | Required columns | Binding status |
   | --- | --- | --- | --- |
   | `Candidates` | `os_sr_cand` | `os_sr_candid`, `os_sr_cand_stat` | Exact source table unverified; explicitly bind `os_sr_cand`. |
   | `'TA Directories'` | `os_sr_ta` | `os_sr_taid`, `os_sr_ta_nm`, `statecode` | Alias visible; verify the underlying table. |
   | `Locations` | `os_sr_loc` | `os_sr_locid`, `os_sr_loc_nm`, `statecode` | Alias visible; verify the underlying table. |
   | `InterviewSchedules` (manual candidate only) | `os_sr_intv` | Candidate, TA, Location lookups, round, status, Start, End, Notes | Outside this milestone. |

   The recovered page originally had **empty DatabaseReferences**. These
   identifiers are source binding names, not proof of the current data-source
   mapping. Resolve Choice comparisons to their actual typed values without
   changing semantics: Active `0`, Candidate Waiting `100010002`, Scheduled
   `100010003`, Round 1 `100000000`, active Schedule `100000001`. Do not
   create/rename tables.
   Native reads must execute as the signed-in user, never an owner Flow identity.
4. Bind the existing `ATSuggAvailabilityBridge` Power Apps V2 action through the
   Power Automate pane, retaining its one text argument and `resulttext` output.
   Refresh that binding after the reviewed definition changes. Configure its
   existing Dataverse connection as **provided by run-only user** and the existing
   Graph connection as the explicitly approved shared `getSchedule` connection.
   If a suitable existing Dataverse connection/reference cannot be selected,
   stop; do not create one. Complete the bridge's own configuration gates.
5. The owner's screenshots already establish Flow On, the intended owner/Graph
   account, `new_sharedwebcontents_8b646`, and the offered **Use this connection
   (getSchedule)** setting. Do not repeat that evidence request. A dropdown
   option is not a recorded save or both-user runtime identity test. Verify the
   effective saved run-only bindings and each authenticated caller during the
   subsequently authorized runtime test.
6. Resolve all Studio errors and delegation warnings; run App Checker. Keep
   `contextEnabled`, `lookupEnabled` and `manualActionEnabled` false in this
   candidate. Neither local tests nor the PAC pack are a substitute for this.
   Before later approval, test weekday/date/mode negatives, both users,
   inaccessible/inactive records, TA-only Online, onsite TA+Room, exact event
   boundaries, contradictory coverage, late response/input change and expiry.
   Do not log provider bodies or mailbox values.

## Manual confirmation: concrete platform blocker

The existing `os_sr_cact` metadata is again **IsPrivate=true**, with
**WorkflowSdkStepEnabled=false** unchanged. The approved visibility change was
actually applied and the action discovered in XML `$metadata`. However, the
existing Console's read-only `VerifySingleUserDev` then returned HTTP 400
`SYNTHETIC_API_CONTRACT_REJECTED`: the existing
[server isolation contract](../../CandidateCore/SyntheticIsolation.cs)
requires this API to remain private. Only our visibility change was
conditionally rolled back. The next read-only verification advanced to
`SYNTHETIC_REFERENCE_REJECTED`; it did not pass. No reference data or guard was
changed, and existing Console manual scheduling has not been runtime-accepted.

Private APIs are omitted from `$metadata`.
Power Fx's supported direct action surface is the **Environment** language
object, which depends on discoverable action metadata. Consequently it is not
honest to claim that `Environment.os_sr_cact(...)` currently binds in this app.
Repeating the visibility change without resolving its guard dependency is not
a supported remedy. The current no-Core-rebuild boundary leaves in-page Confirm
blocked; do not weaken that guard or introduce an owner-identity write Flow.

The source provides the complete intended direct-action formula separately so it
does not make the page depend on an undiscoverable action. Do not attach it or
set the manual gate until the exact signature is supported and qualified in
Studio. There is no client-supplied actor input, fixed-owner mutation Flow,
automatic booking, custom connector, direct protected-table write or new API.
Online confirmation remains disabled because the existing manual operation
requires a real active Location.

The **currently supported invocation path** remains the existing Console manual
editor, which calls the private API through its existing authenticated same-origin
Web API path. The native page's **Return to Console manual scheduling** calls
`Back()`; the existing Console refreshes its Candidate context. It does not
transfer a forged availability proof or silently submit a schedule. The operator
must re-enter/confirm the manual choice there. In-page Confirm is disabled.

Retain the existing Console manual confirmation path while independently
qualifying advisory lookup. Resolve the observed synthetic-reference rejection
before claiming that fallback passes acceptance. If in-page Confirm becomes
mandatory, a separately approved guard-compatible implementation is required;
the completed visibility experiment is not a request for the same approval again.

## Deployment and rollback boundary

The approved apply captured the actual pre-change Solution, page bytes, Bridge
container, API metadata and connection references outside Git. Separate page-only
candidate and rollback inputs contain exactly the existing page root component.
The page source import succeeded without Publish All, force overwrite, plugin
activation or unrelated components. A genuine post-import export differs from
the baseline only in the page document and its metadata. Bridge rollback requires
its separate raw container backup because it is outside this Solution.

Finish Studio binding/compilation and both-user read-only acceptance before
publishing or enabling the replacement. Published Scheduling UI 2.4 and the
Console handoff remain unchanged. Restore only captured component bytes and
bindings with fresh concurrency checks; never overwrite unrelated Solution
members. No Core/AVQ artifact was rebuilt.

## Verification

```powershell
node --test .\tests\CandidateConsoleCustomPageAvailability.test.cjs .\tests\SchedulingAvailabilityBridge.test.cjs .\tests\SchedulingAvailabilityExpressions.test.cjs
pwsh -NoLogo -NoProfile -File .\tests\SchedulingCustomPageSource.Tests.ps1
```

The source checks use installed Python/PyYAML. They validate YAML/property wiring
and offline oracle behavior, **not** Studio compilation or tenant execution.
For a reproducible offline candidate, supply the existing protected recovered
SourceCode directory and a **new** `.msapp` path outside Git:

```powershell
pwsh -NoLogo -NoProfile -File .\scripts\Build-SchedulingCustomPageCandidate.ps1 `
  -RecoveredSource '<protected-recovered-page-source>' `
  -OutputMsapp '<protected-existing-directory>\scheduling-candidate.msapp'
```

The script copies metadata into a uniquely named staging directory, overlays
only `Src`, packs and unpacks locally, compares all three source-file hashes, and
removes its own staging directory. It refuses to overwrite an existing output or
write staging into the repository or recovered source. Keep metadata and the
resulting candidate protected: they are not a qualified release.

Local PAC SourceCode pack and unpack both exited 0; `App`, `Screen1`, and
`_EditorState` source bytes matched their readback SHA-256 values exactly.

Platform references:
[Dataverse actions in Power Fx](https://learn.microsoft.com/en-us/power-apps/maker/canvas-apps/connections/connection-common-data-service#call-dataverse-actions-directly-in-power-fx),
[private Custom APIs](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/custom-api#when-to-make-your-custom-api-private).
