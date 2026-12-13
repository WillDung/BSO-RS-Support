# ATSuggAvailabilityBridge source candidate

## Current acceptance status (2026-12-13)

**Live flow-level acceptance (VN LMV IT):** Online (TA-only) and Onsite (TA + Room) returned
`Available` with minute-exact common windows from real Graph `getSchedule` data under the
owner's native connection and the Bridge caller gate. Three runtime defects were fixed in the
existing flow and in [`definition.json`](definition.json): designer-invalid empty `SetVariable`
values (now `@string('')`), a Graph body that was literal text with unevaluated `@` markers (now
one `@concat(...)` expression), and a ~98 s / ~152 s run that exceeded the Power Apps response
limit (per-item loops replaced by `Select`/`Filter` pipelines; Online ~7 s, Onsite ~8 s, output
identical). The temporary gate opened for the test was restored to the hard-false predicate and
a post-restore run returned `RUNTIME_DISABLED`. See [Current State](../../docs/CURRENT_STATE.md)
for evidence and the remaining Console/Custom Page dependencies (not yet end-to-end accepted).

The owner reported the accepted Scheduling Custom Page formulas saved
unpublished with zero App Checker formula errors; the matching local source is
tracked in
[`Screen1.pa.yaml`](../../solutions/CandidateConsole/CustomPageSource/Src/Screen1.pa.yaml).
Focused offline availability
and source-wiring tests pass.

The earlier `BLOCKED_EXECUTION_ENVIRONMENT` classification was superseded by the live test above;
it was never a provider failure or a confirmed organizational prohibition. The runtime gate is
again hard-false; enable it only for an authorized bounded test and restore it immediately after
the test or on failure.

**Disabled v3 binding trial (2026-12-12):** the guarded conditional update
returned HTTP `204` and exact saved-container readback passed. It preserved
the current connection references and hard-false runtime gate, using the
fresh saved row and ETag as the private rollback baseline. Studio added
`ATSuggAvailabilityBridge` under "In your app"; its Formula checker showed
"No errors found", and the page was saved unpublished. No Flow was invoked
or published. Runtime caller identity, run-only authorization and real Graph
availability remain unverified and are separate activation prerequisites.

The following trial stop is historical and was superseded only for this
disabled binding test.

**2026-12-12 trial stop:** a fresh read found the v2 definition and hard-false
runtime gate unchanged, but the Dataverse reference's `runtimeSource` changed
from `invoker` to `embedded` and it now records `impersonation.source: invoker`
where that field was absent in the protected v2 receipt; the ETag also changed.
Its connection and API payloads, the Graph reference, and the approved actor
parameter remain equal to that baseline. Power Automate's run-only editor
shows Graph as "Use this connection (getSchedule)" and Dataverse as "Provided
by run-only user", so no connection setting was changed. This does not resolve
the metadata discrepancy or verify effective caller identity. A fresh
readback and ETag were retained privately as unapproved drift evidence, not a
replacement baseline. The updater now checks the selected active subscription
against PAC authentication and the protected owner and organization, and
requires exact-Flow WriteAccess before a write; a live read-only check passed.
No v3 PATCH, rollback, Studio binding test, or runtime call occurred. Preserve
the current reference and resolve the discrepancy before proceeding.

**Current execution status (2026-12-11):** the reviewed single-response
definition was applied to the existing Bridge through a conditional Dataverse
update (HTTP `204`); exact stored-definition and connection-reference readback
were verified. The existing Flow remains On, while its internal runtime gate
remains hard-false. This update does not establish that Studio accepts the
definition or confirm the cause of the earlier WADL conversion error. A
subsequent Studio Add Flow attempt against this update still failed with
`FlowWadlConversionNotSupported`; no binding was added.

The updated definition preserves the existing Graph `embedded` reference,
Dataverse `invoker` reference, approved actor bindings, request validation,
caller authorization, and runtime gate. Provider refusals stop
calendar/partition processing while preserving the sanitized result, and the
final response cannot return a stale Available result when Try/Catch execution
is unsuccessful. Focused offline validation passed 23 Node/expression tests,
the protected-container builder suite, and 12 updater tests; these results do
not prove Studio binding or service execution.

The authenticated Power Automate details view showed the Flow has not been
shared with anyone. Neither approved BSO is currently configured as a run-only
user; the saved `invoker` reference does not prove effective runtime caller
identity. The existing Custom Page was editable in Studio, but Add Flow failed
with the conversion error above. The Bridge is not bound to the page;
the canvas still reports `ATSuggAvailabilityBridge` as an unknown namespace
for `Run`. Studio displayed "All changes are saved", but a browser reload
warning was canceled to preserve the draft, so the page was not refreshed.
App Checker and Flow Checker against the updated definition remain NOT RUN.
No runtime Graph call or availability result was obtained. The local trigger-contract candidate has
conditional Technical Lead approval, but the baseline discrepancy blocks the
trial; further compatibility changes require separate review and approval.

**Local native-trigger correction (2026-12-11; not deployed):** comparison with
the protected pre-change Bridge found trigger name
`When_Power_App_calls_bridge`, input key `requestJson`, and parser expression
`@triggerBody()?['requestJson']`. The input display title was already
`requestJson`. The local candidate now uses the specified native Power Apps V2
contract: trigger `manual`, input key `text`, display title `requestJson`, and
parser expression `@triggerBody()?['text']`. The strict inner request schema,
single-response safeguards, caller authorization, connections, and hard-false
runtime gate are unchanged. The conditionally approved trial remains blocked
by the saved connection-reference discrepancy.

**Earlier saved-container status (2026-12-09):** the corrected native definition was saved to the
existing Bridge under component-specific approval. The service accepted the
conditional update with HTTP 204, and exact stored-container readback passed.
This checked-in JSON is sanitized source, not a standalone Flow export or
import package. The protected applied container preserves the existing Graph
connection, uses Graph `embedded` and Dataverse `invoker`, and binds the two
approved actor IDs in its caller-authorization configuration. These IDs do not
grant Flow run-only access; the current details view shows no run-only users.
No account, connection or permission was created.

That saved-container status predates the 2026-12-11 single-response update
described below. The saved definition still records `runtimeEnabled: false`,
and its predicate retains a hard-false clause:
`@and(outputs('Validate_request'), equals(false, true))`. The existing Flow On
state was preserved in the saved container. Service validation and saved
reference metadata do **not** prove run-only authorization, effective runtime
identity, Graph execution or both-user acceptance. Those remain unverified; no
availability runtime call was executed. See
[Current State](../../docs/CURRENT_STATE.md) for the page consent and Console
compatibility stop conditions.

## Native service compatibility

The actual service rejected excessive action nesting, multi-variable
initialization, an undeclared variable, an unbalanced expression, unsupported
secure-output settings and Parse JSON schema patterns. The corrected definition
uses individual variable initialization and native GUID/date/coverage/timestamp
validation. Its deepest action nesting stays within the service's eight-level
limit.

Parse JSON supports secure inputs, not an independent secure-outputs setting;
its outputs inherit protection. Unsupported masking was removed from variable
and control actions, while raw request, Dataverse and Graph evidence retains
supported protection. Variables carry minimized role/time/state values, not
mailboxes or event subjects. See the supported
[run-history protection rules](https://learn.microsoft.com/en-us/azure/logic-apps/set-up-security-permissions#secure-data-in-run-history).

## Input and response

The Power Apps V2 trigger is internally named `manual`. It exposes one text
input with internal key `text` and display title `requestJson`; the parser reads
`triggerBody()?['text']`. The value must parse to the same nine-key v1 JSON
request contract as
[`availability-contract.js`](../../solutions/CandidateConsole/CustomPageSource/availability-contract.js):
`contractVersion`, `requestId`, `candidateId`, `taId`, `locationId`,
`interviewMode`, `interviewDate`, `startUtc`, and `endUtc`. IDs are GUIDs;
Online requires a null Location and Onsite requires a Location. The request
window is the weekday 09:00–17:00 Vietnam-local window, represented in UTC,
with a 61-day maximum horizon.

The response schema exposes the JSON text as `resulttext` (schema title
`resultText`), which Power Fx reads as `.resulttext`. Once parsed, a qualified
successful response has this shape; these values are synthetic examples and
not observed Flow output:

The checked-in source candidate omits `additionalProperties` from the outer
Power Apps V2 trigger wrapper while retaining strict unknown-key rejection in
the inner nine-key JSON Parse JSON schema. The owner reported that the saved
Flow accepted that one-field trigger patch and its readback was verified.

**Single-response compatibility correction (saved 2026-12-11; Studio
validation pending):** the saved definition contains one root Power Apps
Response action. Request/runtime, caller, reference, and provider refusals set
a sanitized result override; the final response prefers that override over a
completed result and waits for both the Try and Catch scopes. The request
contract, caller authorization, connection bindings, Graph operation, and
hard-false runtime gate are unchanged. This is a compatibility correction, not
confirmation that multiple Response actions caused or that this change
resolved Studio's WADL conversion failure. Do not weaken request validation or
change connection references as a workaround.

```json
{
  "contractVersion": 1,
  "requestId": "16cd3b3e-73a8-4a2d-b52d-3d3a6e5f91a1",
  "correlationId": "16cd3b3e-73a8-4a2d-b52d-3d3a6e5f91a1",
  "queriedAtUtc": "2027-01-01T00:00:00Z",
  "expiresAtUtc": "2027-01-01T00:05:00Z",
  "timeZone": "SE Asia Standard Time",
  "state": "Available",
  "resources": [
    {
      "role": "TA",
      "intervals": [
        {
          "startUtc": "2027-01-12T02:00:00Z",
          "endUtc": "2027-01-12T03:07:00Z",
          "state": "Free"
        },
        {
          "startUtc": "2027-01-12T03:07:00Z",
          "endUtc": "2027-01-12T03:43:00Z",
          "state": "Busy"
        },
        {
          "startUtc": "2027-01-12T03:43:00Z",
          "endUtc": "2027-01-12T10:00:00Z",
          "state": "Free"
        }
      ],
      "events": [
        {
          "startUtc": "2027-01-12T03:07:00Z",
          "endUtc": "2027-01-12T03:43:00Z",
          "state": "Busy"
        }
      ]
    }
  ],
  "commonFreeWindows": [
    {
      "startUtc": "2027-01-12T02:00:00Z",
      "endUtc": "2027-01-12T03:07:00Z"
    },
    {
      "startUtc": "2027-01-12T03:43:00Z",
      "endUtc": "2027-01-12T10:00:00Z"
    }
  ]
}
```

For Onsite, `resources` contains TA then Room. `events` preserves every
non-free provider event, clipped only to the requested 09:00–17:00 window, at
its exact supported UTC millisecond boundary; overlaps are not merged.
`intervals` is the complete, sorted, non-overlapping partition refined at the
union of 15-minute coverage edges and exact event boundaries. Consistency is
checked over the entire coverage cell: a non-free cell needs an overlapping
event with its reported status; a Free cell contradicted by any blocker becomes
Unknown throughout that cell. Inside consistent cells, exact active event
boundaries determine state, leaving event-free partial-cell gaps Free. Busy,
Tentative, OutOfOffice and WorkingElsewhere precedence matches the reference
oracle, and individual overlapping events are retained separately. Adjacent
equal-state segments and common windows are merged. The response intentionally
carries no schedule ID, mailbox, subject, attendee, or other event details.

Provider response parsing is bounded at 256 schedule items per calendar;
larger, malformed, incomplete, duplicate, mismatched, or unsupported
sub-millisecond timestamps fail closed to a sanitized `Unknown`. Provider
errors are not returned, and no connector retry is configured. The five-minute
expiry is measured from the UTC timestamp captured immediately before the
Graph call. A final expiry check replaces stale output with non-selectable
`Unknown`/`RESULT_EXPIRED`; the page also rejects expired evidence. The TTL
remains a source default requiring Studio/runtime qualification.

## Materialize the recovered Flow container locally

[New-BsoRsSchedulingBridgeCandidate.ps1](../../scripts/New-BsoRsSchedulingBridgeCandidate.ps1)
overlays the reviewed native definition onto the recovered bridge `clientdata`,
preserving its container properties and actual Graph connection reference. It
copies the existing Dataverse reference from the recovered availability Flow,
sets Graph to the existing shared connection (`embedded`) and Dataverse to
caller-supplied OAuth (`invoker`), and binds exactly two previously verified
BSO system-user IDs. No IDs are committed. The runtime gate stays false.

```powershell
.\scripts\New-BsoRsSchedulingBridgeCandidate.ps1 `
    -RecoveredBridgeClientDataPath <protected-bridge-clientdata.json> `
    -ExistingDataverseFlowPath <protected-existing-availability-flow.json> `
    -ApprovedBsoUserIds $verifiedBsoUserIds `
    -OutputPath <new-protected-candidate.clientdata.json>
```

The script writes the actual Flow container and a hash/provenance receipt only
outside Git worktrees, refuses overwrites, and makes no tenant calls. This is
a local update input, not a Solution export or deployment authorization.
The current protected candidate was produced with both approved actor IDs
reused from retained authorization evidence, without another identity inventory.

[`update_bso_rs_scheduling_bridge_clientdata.py`](../../scripts/update_bso_rs_scheduling_bridge_clientdata.py)
is the scoped conditional update path. Its default mode is read-only; it
requires exact protected baseline, ETag, candidate/source hashes, connection
references and runtime-gate checks. `--apply` takes a private pre-write backup,
re-reads immediately before dispatch and uses `If-Match`, with no retry. A
readback must exactly match the candidate. A conditional `--rollback-dir`
mode is limited to the exact candidate and ETag from that private backup.
The 2026-12-11 conditional update returned HTTP `204`; exact stored-definition
and connection-reference readback were verified. This confirms the saved
definition only, not Studio binding or runtime acceptance.

## Required operator actions

The definition update is complete, but do not toggle the hard-false runtime
gate until the following are resolved through the authorized Flow owner:

1. The source implements caller resolution with Dataverse `ListRecords` on
   `systemusers`, using FetchXML `systemuserid eq-userid`, selecting
   `systemuserid`, `azureactivedirectoryobjectid`, `isdisabled`, and
   `accessmode` with `top=2`. It requires exactly one enabled interactive
   caller, a nonempty Entra object ID, and a match to exactly two distinct,
   nonempty GUIDs in `approvedBsoUserIds`. That definition parameter defaults
   to `[]`; no real IDs are committed. Validate in authorized Studio/runtime
   evidence that the caller-supplied OAuth identity reaches the existing
   Dataverse invoker connection and that `eq-userid` resolves that same caller.
   Never trust a trigger field or caller-supplied header.
2. The owner's existing screenshots are accepted evidence of the stated
   Flow owner, Graph connection/reference, On state, and offered run-only
   selection; do not request those generic screenshots again. They do not prove
   the Dataverse invoker binding or caller identity mapping. Verify those
   specific facts against the saved configuration. The source references the
   existing `os_sr_avchk_dataverse_cr` Dataverse reference with
   `runtimeSource: invoker`; its effective identity and caller-scoped access
   remain unverified. If self-user `ListRecords` is unavailable, return
   sanitized `Unknown`; do not grant permissions.
3. Confirm the recovered Graph reference `new_sharedwebcontents_8b646` is still
   the intended reference; separately verify its effective runtime identity
   and `getSchedule` permissions. The reference name alone proves neither.
4. Open the source in Studio and validate Power Apps V2 trigger/response
   serialization, connector operation schemas, entity-set names, expression
   support, action-level secure input/output behavior, and run-history masking.
   Controls are not marked with unsupported `secureData` flags.
5. Only after the required native authorization, caller/resource boundaries,
   effective identities and any applicable organizational or execution
   restrictions are satisfied, conduct bounded read-only validation using only
   the explicitly authorized existing TA and Room mappings. A project-only
   synthetic-calendar requirement does not apply to NORMAL advisory Free/Busy;
   use synthetic fixtures where a separate applicable rule requires them.
   Validate Online (TA only) and Onsite (TA plus Room), exact UTC boundaries,
   15-minute coverage, expiry, malformed/partial Graph evidence and sanitized
   failures. Verify both-calendar response time against Power Apps' synchronous
   Flow response limit (120 seconds), including a representative busy day;
   this sequential native processing has not been performance-qualified. A
   timeout is Unknown, never Free or grounds for blind retry. Keep runtime
   disabled until acceptance and restore temporary settings immediately after
   testing or on failure.

## Offline validation

The changed WDL source and limited expression suites passed 23 tests:

```powershell
node --test .\tests\SchedulingAvailabilityBridge.test.cjs .\tests\SchedulingAvailabilityExpressions.test.cjs
pwsh -NoLogo -NoProfile -File .\tests\SchedulingBridgeCandidate.Tests.ps1
```

The protected-container builder suite also passed.
The conditional-update validator's 11 synthetic tests passed; they do not
perform tenant writes or qualify a Flow connection.
The expression suite evaluates the checked-in request, authorization, partition
and expiry expressions on synthetic data, including exact 10:07–10:43
boundaries and contradictory coverage. It is not a Power Automate compiler or
service execution. Canonical GUID syntax, coverage and timestamp precision are
validated by native expressions, not unsupported schema patterns or the WDL
`guid()` generator.

The source contains the caller-authorization implementation, but it does not
prove that implementation works at runtime or that both callers' existing
Dataverse/Graph bindings and permissions are available. Only the approved
component definition/reference metadata was updated; there were no business
record writes, Graph calls, activation-state changes, bookings or dispatches.
The existing Console assets and Core/AVQ artifacts were not changed. Its
read-only isolation verifier has an independently observed reference rejection;
manual scheduling acceptance must not be claimed from these offline tests.
