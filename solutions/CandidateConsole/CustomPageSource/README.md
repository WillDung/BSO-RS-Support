# Scheduling Custom Page native source candidate

Status: **authored offline; runtime disabled; not a Solution export or approved
deployment**. Derived from the recovered `Screen1` control families and existing
`ATSuggAvailabilityBridge.Run(requestJson).resulttext` invocation. The recovered
binary, Canvas metadata, mailbox defaults and connection configuration remain
protected outside Git.

## Files and runtime boundary

- [Src/App.pa.yaml](Src/App.pa.yaml): immutable context/lookup/manual gates, all
  false. Do not turn them on merely because a local package can be constructed.
- [Src/Screen1.pa.yaml](Src/Screen1.pa.yaml): actual native controls and Power Fx
  behavior properties: Candidate `Param("entityName")`/`Param("recordId")`,
  TA/Room/date, debounced automatic lookup, Online/Onsite, contiguous quarter-hour
  selection, exact-minute input within a selected Common Free Window, separate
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

## Exact Studio configuration actions (not performed)

Do not edit/save the published Production page or Flow under this source-only
authorization. Use an already authorized authoring copy; if none exists, stop
before saving. No new environment, account, connection or permission is approved.

1. Retain the protected recovered `.msapp` and complete bridge definition as
   rollback inputs. The local SourceCode pack was made by overlaying these
   sanitized `Src` files onto a **copy** of recovered metadata. That metadata is
   deliberately not reconstructed in Git. PAC pack validates container/source
   construction, not Power Fx type checking.
2. Open the authoring copy of the recovered Custom Page in Power Apps Studio.
   Apply these controls/properties in the existing `Screen1`; preserve the
   installed control versions. SourceCode-loaded `.msapp` must be opened for edit
   and validated in Studio before it is considered usable.
3. Add existing native current-environment Dataverse table sources:

   | Formula identifier | Existing logical table | Required columns |
   | --- | --- | --- |
   | `Candidates` | `os_sr_cand` | `os_sr_candid`, `os_sr_cand_stat` |
   | `TalentAcquisitions` | `os_sr_ta` | `os_sr_taid`, `os_sr_ta_nm`, `statecode` |
   | `MeetingLocations` | `os_sr_loc` | `os_sr_locid`, `os_sr_loc_nm`, `statecode` |
   | `InterviewSchedules` (manual candidate only) | `os_sr_intv` | Candidate, TA, Location lookups, round, status, Start, End, Notes |

   The recovered page has **empty DatabaseReferences**. These identifiers are
   source binding names, not claims that aliases are already registered. Use the
   Studio-resolved table/column display identifiers if Studio substitutes them.
   Resolve Choice comparisons to their actual typed values without changing
   semantics: Active `0`, Candidate Waiting `100010002`, Scheduled `100010003`,
   Round 1 `100000000`, active Schedule `100000001`. Do not create/rename tables.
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

The recovered Solution's existing `os_sr_cact` metadata has **IsPrivate=true**
and **WorkflowSdkStepEnabled=false**. Private APIs are omitted from `$metadata`.
Power Fx's supported direct action surface is the **Environment** language
object, which depends on discoverable action metadata. Consequently it is not
honest to claim that `Environment.os_sr_cact(...)` currently binds in this app.
Changing API visibility is a metadata change, not a UI setting; it is **not**
performed or authorized here.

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

Minimum remaining decision if in-page Confirm is mandatory: authorize a supported
way to expose the *existing* action to the Environment object (subject to ALM and
compatibility review), or retain the existing Console manual confirmation. No
metadata change, connector creation, permission expansion or package rebuild is
implied by these source files.

## Deployment and rollback boundary

This is not a deployable managed Solution. After Studio and runtime qualification,
capture fresh exact page/Flow/WebResource backups and concurrency evidence, export
the reviewed components through supported Solution ALM, and request component-
specific deployment authorization. Preserve published Scheduling UI 2.4 and its
disabled handoff until then. Roll back only to verified captured component bytes
and saved connection bindings; do not use Publish All or overwrite unrelated
Solution members. No Core/AVQ artifact changes are required by this candidate.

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
