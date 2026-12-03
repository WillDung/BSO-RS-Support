# Check Calendar Graph and trusted-result handoff review

**Review type:** offline source and synthetic-test review; no runtime acceptance
**Baseline:** `81a25b927ea4e786ddca073fe77417b568391a77`
**Review date:** 2026-12-03
**Scope:** Check Calendar (`getSchedule`) and the evidence path into Candidate Core and the Console. This is a review, not an implementation, product decision, deployment record, or authorization to activate the Flow.

## Executive finding

The local Graph adapter has a fail-closed evaluator and the result API derives slots from the raw response before one conditional write. Those are source-level defenses only. The latest dated environment record says `os_sr_avchk` is Draft/Draft and OFF, its effective connection identities are unverified, no provider call has occurred, and no slots are displayed. Candidate Core keeps its schedule-mutation provider unconditionally non-operational; Manual Scheduling remains the available path.

Two unresolved blockers prevent treating this as a trusted or launchable Check Calendar path:

1. The approved 15-minute product interval conflicts with the 30-minute Graph adapter/Flow grid. Do not select or deploy either rule until the owner resolves it.
2. `TrustedResultHandoffVerified` proves only that `modifiedby` differs from the requester. The Candidate Core provider has no configured expected-writer identity. Although the availability result API checks the exact configured writer, the table Update guard also accepts terminal-shaped native Updates from that writer without proving they came through the Custom API or contained a provider response. The repository does not establish effective deployed guard registration and table privileges that close this gap.

No booking or schedule mutation is authorized or evidenced by this review.

## Current factual state and scope boundary

The latest dated [Current State entry](CURRENT_STATE.md#phase-22d-owner-authorized-live-follow-up-2026-12-02-1414-1416-utc) reports:

- The existing `os_sr_avchk` is Draft/Draft and OFF with no active workflow. Its local exported definition contains the Graph `InvokeHttp` / `getSchedule` path.
- Dataverse and HTTP connection-reference records are Active, but their effective runtime identities were not verified. No activation or provider call was made.
- The availability Console configuration is not deployed; no verified slots are displayed. Confirm Booking and Online schedule writes remain disabled; Manual Scheduling is preserved.
- No Candidate/Schedule writes, Flow activation, availability requests, Graph calls, calendar mutations, or invitations occurred.

This supersedes the contradictory `Active` and “connection-reference binding is verified” wording in the checked-in [Flow contract](../solutions/AvailabilityQuery/availability-flow.contract.json#L1-L4). That contract also says local Flow/API source is not live-accepted at [line 55](../solutions/AvailabilityQuery/availability-flow.contract.json#L55). Treat the current dated state as the status record; neither source contract nor exported definition proves current runtime state.

The [role delta](../solutions/AvailabilityQuery/availability-role-delta.json#L1-L3) is explicitly proposed and not provisioned. It proposes no BSO table Write privilege and an unassigned integration role with Write; this is not evidence of effective permissions. The [registration contract](../solutions/AvailabilityQuery/availability-plugin-registration.contract.json#L2-L9) describes the guard and says the API transport and concurrency metadata require verification. These documents do not prove current plug-in step registration, effective role privileges, or which identity will populate `modifiedby`.

This review makes no tenant/PAC connection, Dataverse read or write, Flow activation, real Graph/Outlook request, calendar mutation, invitation, or booking. It uses no real identifiers or calendar data.

## Severity-ranked findings

### P0 — No runtime acceptance; preserve the fail-closed state

**Evidence.** The current environment status and stop gates are recorded in [Current State](CURRENT_STATE.md#phase-22d-owner-authorized-live-follow-up-2026-12-02-1414-1416-utc). Candidate Core's `IsOperational` is hard-coded `false` ([provider](../solutions/CandidateCore/AsyncRound1AvailabilityProvider.cs#L120-L129)); `ValidateSave` rejects when that provider is not operational ([Round1Availability](../solutions/CandidateCore/Round1Availability.cs#L285-L299)). The scheduling UI distinguishes Manual Scheduling and does not claim that it checked or booked a calendar ([Console](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console.js#L1860-L1875)).

**Assessment.** Local code and offline fixtures cannot authorize availability display, establish Graph identity, certify secure run history, or prove booking. Do not activate `os_sr_avchk`, expose results, enable Confirm Booking, or change Manual Scheduling on the basis of this review.

**Stop gate.** Continue to keep Check Calendar and automatic schedule writes disabled until the documented restricted-caller/isolation and effective Graph/Dataverse identity gates are separately satisfied and authorized. No booking is in scope.

### P1 — Approved 15-minute policy conflicts with the 30-minute Graph grid

**Evidence.** The approved [Combined Calendar decision](PRODUCT_DECISIONS.md#combined-calendar-participants-approved-2026-11-11) requires free availability on 15-minute boundaries ([line 10](PRODUCT_DECISIONS.md#L10)); the approved scheduling configuration fixes the interval at 15 minutes ([D6, line 73](PRODUCT_DECISIONS.md#L73)). Shared settings likewise define `IntervalMinutes = 15`, require configured durations to be multiples of 15, and validate request boundaries on that interval ([AvailabilityRules.cs](../solutions/AvailabilityQuery/AvailabilityRules.cs#L50-L54), [#L73-L88](../solutions/AvailabilityQuery/AvailabilityRules.cs#L73-L88), [#L234-L255](../solutions/AvailabilityQuery/AvailabilityRules.cs#L234-L255)).

The current Graph adapter instead requests 30-minute intervals, requires durations to be multiples of 30, and only considers starts on that 30-minute grid ([GraphScheduleAdapter.cs](../solutions/AvailabilityQuery/GraphScheduleAdapter.cs#L23-L28), [#L45-L67](../solutions/AvailabilityQuery/GraphScheduleAdapter.cs#L45-L67), [#L69-L96](../solutions/AvailabilityQuery/GraphScheduleAdapter.cs#L69-L96)). The Flow body also sends `availabilityViewInterval: 30` ([local Flow source](../solutions/AvailabilityQuery/os_sr_avchk.clientdata.json#L817-L833)); the Graph adapter tests assert 30-minute coverage and reject a 45-minute duration ([tests](../tests/AvailabilityQuerySdk/GraphScheduleAdapterTests.cs#L16-L25), [#L37-L50](../tests/AvailabilityQuerySdk/GraphScheduleAdapterTests.cs#L86-L90)).

**Impact.** The Console and shared query rules can admit 15-minute boundaries/durations which the Graph adapter rejects or cannot represent. This is a policy/implementation conflict, not an approved change to the product decision.

**Remediation proposal.** Owner and technical lead must resolve the interval and duration semantics in the product decision first; then align the Flow, adapter, Console, contracts, and synthetic acceptance tests to that decision. Do not infer the intended rule from current code, and do not activate or test live until the conflict is closed.

### P1 — “Different from requester” does not bind trusted evidence to the configured result writer

**Evidence.** `TrustedResultHandoffVerified` accepts a terminal Available/NoSlots row when owner and creator are the requester, `modifiedby` is any different system user, there is no on-behalf modifier, timestamps are ordered/fresh, and a positive version exists ([AsyncRound1AvailabilityProvider.cs](../solutions/CandidateCore/AsyncRound1AvailabilityProvider.cs#L331-L351)). Its signature receives only the row, requester, and current time; it has no expected writer identity.

Separately, `CompleteAvailabilityQuery` reads `ResultWriterUserId` from configuration and requires both caller and initiating user to match it ([CompleteAvailabilityQuery.cs](../solutions/AvailabilityQuery/CompleteAvailabilityQuery.cs#L26-L42)); the table guard also checks the configured writer for Update ([AvailabilityQueryPlugin.cs](../solutions/AvailabilityQuery/AvailabilityQueryPlugin.cs#L125-L143)). The configured value is parsed in plug-in configuration ([AvailabilityQueryPlugin.cs](../solutions/AvailabilityQuery/AvailabilityQueryPlugin.cs#L347-L388)). These are useful source defenses, but no source path passes that configured identity into the Candidate Core handoff predicate, and the repository does not verify the effective runtime identity or deployed privileges.

**Impact.** `modifiedby != requester` alone does not establish `modifiedby == ResultWriterUserId`. A different writer can satisfy the Candidate Core predicate if a terminal row reaches it. Conversely, the exact-writer check in the completion API only establishes source behavior for calls through that handler; it does not prove which actor created a live row or who has effective table Write access.

**Remediation proposal.** Bind Candidate Core's trust check to an approved server-side expected writer identity and require exact equality, not merely inequality. Then independently verify that only the approved completion path can produce a trusted terminal row and that effective table permissions/registered guards enforce this in the target environment. Do not put the expected identity in client data or infer it from a Flow owner connection.

### P1 — A native terminal Update by the configured writer is not distinguished from API completion

**Evidence.** The completion API requires raw `ProviderResponse` for Available and NoSlots and evaluates it before its conditional write ([CompleteAvailabilityQuery.cs](../solutions/AvailabilityQuery/CompleteAvailabilityQuery.cs#L42-L63), [#L123-L184](../solutions/AvailabilityQuery/CompleteAvailabilityQuery.cs#L123-L184)). The separate table Update guard checks the exact writer, allowed result fields, correlation, row version, Pending state, result shape, reference validity, and freshness ([AvailabilityQueryPlugin.cs](../solutions/AvailabilityQuery/AvailabilityQueryPlugin.cs#L125-L143), [#L145-L208](../solutions/AvailabilityQuery/AvailabilityQueryPlugin.cs#L145-L208)). It does not inspect a Custom API parent/context or require provider-response evidence. A valid Available update is judged from canonical slots and current references ([AvailabilityQueryPlugin.cs](../solutions/AvailabilityQuery/AvailabilityQueryPlugin.cs#L189-L205)).

**Assessment.** If the exact configured writer can perform a native table Update and the guard is registered as specified, the table guard's source checks do not distinguish a valid-shaped direct terminal update from the nested Update made by `os_sr_avq_complete`; the API-only raw-response check is not part of that guard. This is a source-level gap conditional on effective Write permission and registration, not a claim that a live forged row exists. A requester or wrong writer is rejected by source caller checks when those checks are registered and configured correctly; on-behalf execution is not accepted by the exact caller/initiator equality requirement. Live enforcement remains unverified.

**Remediation proposal.** Make terminal updates acceptable only through a verifiable completion path, while retaining the configured-writer and initiating-user checks. Prove that ordinary/native Update, wrong writer, on-behalf, replay, and API completion cases have the intended outcomes under effective least-privilege permissions. Do not rely on `modifiedby` alone as provider proof.

### P1 — Contract promises returned working-hours validation that the adapter does not perform

**Evidence.** `ReadSchedules` requires a `workingHours` object and requires its `timeZone.name` to equal the configured timezone ([GraphScheduleAdapter.cs](../solutions/AvailabilityQuery/GraphScheduleAdapter.cs#L138-L158)). It permits `daysOfWeek`, `startTime`, and `endTime` as fields but marks only `timeZone` required. It does not inspect those three values. The Flow contract says the provider requires SE Asia working hours ([availability-flow.contract.json](../solutions/AvailabilityQuery/availability-flow.contract.json#L197-L205)). The tests provide weekday/09:00–17:00 fixtures but cover timezone mismatch, not missing or mismatched working-hours fields ([GraphScheduleAdapterTests.cs](../tests/AvailabilityQuerySdk/GraphScheduleAdapterTests.cs#L184-L197), [#L91-L100](../tests/AvailabilityQuerySdk/GraphScheduleAdapterTests.cs#L91-L100)).

**Impact.** A response omitting the returned weekday/open/close fields, or reporting different working hours while giving an otherwise free view, is not rejected by this adapter. This is a mismatch between the stated contract and implemented validation; it does not by itself establish an incorrect slot when Graph's availability view and schedule items are valid.

**Remediation proposal.** Clarify whether returned working hours are an acceptance requirement. If required, make all required fields mandatory, validate the weekday and exact expected window, and add synthetic missing/mismatch cases before claiming the contract is implemented.

### P2 — Flow run-history privacy and connector identities are not runtime-verified

**Evidence.** The local Flow source has action-level `secureData` settings around sensitive connector and evaluation actions, including the Graph request and terminal write ([os_sr_avchk.clientdata.json](../solutions/AvailabilityQuery/os_sr_avchk.clientdata.json#L817-L843), [#L2143-L2168)). The Flow contract explicitly says full run-history suppression remains runtime-verification-required and no Flow execution has occurred ([availability-flow.contract.json](../solutions/AvailabilityQuery/availability-flow.contract.json#L86-L95), [#L133-L148](../solutions/AvailabilityQuery/availability-flow.contract.json#L133-L148)). The latest Current State says the effective connection identities are unknown. Secure action settings in source are not proof that all sensitive values are masked at runtime.

**Remediation proposal.** Before activation, obtain separately authorized, sanitized synthetic evidence for effective Graph and Dataverse identities and run-history masking on supported action types. Stop if mailbox identifiers, response data, diagnostics, or derived sensitive values are visible. Never use real mailbox or candidate data for this acceptance.

### P2 — Retry, concurrency and replay have bounded source controls but not runtime proof

**Evidence.** The trigger uses concurrency `runs: 1` ([os_sr_avchk.clientdata.json](../solutions/AvailabilityQuery/os_sr_avchk.clientdata.json#L78-L105)); the Graph action and terminal write use retry policy `none` ([#L817-L833](../solutions/AvailabilityQuery/os_sr_avchk.clientdata.json#L817-L833), [#L2143-L2158](../solutions/AvailabilityQuery/os_sr_avchk.clientdata.json#L2143-L2158)). The completion API requires QueryId/CorrelationId equality, a canonical positive row version, Pending state and `IfRowVersionMatches`, then returns Applied only after the write ([CompleteAvailabilityQuery.cs](../solutions/AvailabilityQuery/CompleteAvailabilityQuery.cs#L42-L72), [#L75-L120](../solutions/AvailabilityQuery/CompleteAvailabilityQuery.cs#L75-L120)). The contract states no automatic 429 retry and leaves a bounded Retry-After proposal pending owner/technical-lead decision ([availability-flow.contract.json](../solutions/AvailabilityQuery/availability-flow.contract.json#L142-L149)).

**Assessment.** These controls address duplicate terminal writes and stale/replayed API requests in source and synthetic tests; concurrency one is not an exactly-once or distributed-lock guarantee. No runtime connector retry behavior or Dataverse row-version transport has been accepted here. Do not add retries or blind repeats; the 429 proposal remains an open decision.

## Request, response, privacy, and handoff trace

### Request construction and policy

- The adapter validates active TA and, for Onsite, active room references and approved domains through `AvailabilityRules`; Online must not carry a room. It converts the UTC query to configured local time and requires one weekday with exact 09:00–17:00 boundaries ([AvailabilityRules.cs](../solutions/AvailabilityQuery/AvailabilityRules.cs#L234-L273), [GraphScheduleAdapter.cs](../solutions/AvailabilityQuery/GraphScheduleAdapter.cs#L45-L67)).
- Online sends only normalized TA email; Onsite sends normalized TA and room. It excludes BSO from the mandatory calendar intersection, consistent with the approved participant policy ([GraphScheduleAdapter.cs](../solutions/AvailabilityQuery/GraphScheduleAdapter.cs#L61-L66), [availability-flow.contract.json](../solutions/AvailabilityQuery/availability-flow.contract.json#L32-L46)).
- The Flow posts to `/v1.0/me/calendar/getSchedule` through its existing HTTP-with-Entra connection reference and sends the SE Asia local date, 09:00–17:00 and 30-minute interval ([os_sr_avchk.clientdata.json](../solutions/AvailabilityQuery/os_sr_avchk.clientdata.json#L817-L833)). `/me` is connection-identity-relative; the active connection-reference record does not establish which effective mailbox identity is used.
- The local adapter's 30-minute-only duration constraint conflicts with approved 15-minute inputs as described above. The mismatch is not repaired or adjudicated by this review.

### Response interpretation

- The root must have exactly the expected `value`; calendar count and `scheduleId` identities must exactly match requested calendars. Missing, extra, duplicate, or mismatched schedules fail closed. Object fields are allow-listed and duplicate/unknown fields are rejected ([GraphScheduleAdapter.cs](../solutions/AvailabilityQuery/GraphScheduleAdapter.cs#L104-L165), [#L213-L248](../solutions/AvailabilityQuery/GraphScheduleAdapter.cs#L213-L248)).
- Each calendar must contain a 16-character availability view with only codes `0`–`4`; every interval must be code `0`, and no overlapping schedule item may have a status other than exact `free` ([GraphScheduleAdapter.cs](../solutions/AvailabilityQuery/GraphScheduleAdapter.cs#L138-L165), [#L168-L210](../solutions/AvailabilityQuery/GraphScheduleAdapter.cs#L168-L210)). Tentative, Busy, OOF, `workingElsewhere`, Unknown, or malformed/unknown status never establishes Free. It evaluates all required calendars across the full duration, and only eligible slots within the request survive.
- Schedule item times must parse as UTC or the configured timezone, be ordered, and stay inside the requested window. Unsupported, invalid, or ambiguous local times fail closed ([GraphScheduleAdapter.cs](../solutions/AvailabilityQuery/GraphScheduleAdapter.cs#L168-L204)).
- Oversized, empty, malformed, missing, incomplete, duplicate, mismatched, or unsupported response data yields a safe failure with no slots. The API bounds `ProviderResponse` at 1 MiB and never places that input on the persisted request target ([CompleteAvailabilityQuery.cs](../solutions/AvailabilityQuery/CompleteAvailabilityQuery.cs#L42-L55), [#L75-L120](../solutions/AvailabilityQuery/CompleteAvailabilityQuery.cs#L75-L120)). It writes only the derived state, canonical slot JSON, safe reason/error, and query/expiry timestamps after reevaluating the response against current references ([#L123-L184](../solutions/AvailabilityQuery/CompleteAvailabilityQuery.cs#L123-L184)).

### Drift, stale data, concurrency, and retries

- The Flow re-reads references before terminal completion and overrides drift/unreadable references with Failed/empty slots (`REFERENCE_CHANGED`); this is not a distributed lock or booking guarantee ([availability-flow.contract.json](../solutions/AvailabilityQuery/availability-flow.contract.json#L66-L88)). The API also rereads the request and current TA/room, verifies original requester/owner/creator, correlation, Pending status, row version and freshness before evaluating the response ([CompleteAvailabilityQuery.cs](../solutions/AvailabilityQuery/CompleteAvailabilityQuery.cs#L123-L176)).
- `CompleteAvailabilityQuery` uses one `UpdateRequest` with `IfRowVersionMatches`; a mismatch is surfaced as a safe concurrency failure, and `Applied` is emitted only after successful write ([CompleteAvailabilityQuery.cs](../solutions/AvailabilityQuery/CompleteAvailabilityQuery.cs#L56-L72)). A terminal replay fails the Pending-state check; wrong correlation, stale version and stale query are rejected in source.
- Graph and terminal connector actions have no automatic retry; ambiguous provider timeout is not blindly repeated. The open bounded Retry-After proposal is not implemented. Trigger concurrency one limits simultaneous flow runs but does not establish a booking lock or exactly-once provider access.

### Privacy and UI display

- The adapter shape-checks optional schedule-item subject/location fields and booleans but uses only interval times/status; it does not persist schedule-item details. The API persists only derived slot fields, and a synthetic handoff test asserts `ProviderResponse` is absent from the request row ([GraphScheduleAdapter.cs](../solutions/AvailabilityQuery/GraphScheduleAdapter.cs#L168-L186), [GraphScheduleAdapterTests.cs](../tests/AvailabilityQuerySdk/GraphScheduleAdapterTests.cs#L122-L179)).
- Flow action-level secure inputs/outputs are present in local source, but actual run-history masking is unverified. Flow run history can contain addresses, provider data and derived values unless supported protections are proven in the target runtime; no real data is in scope.
- The availability UI checks approved DEV/synthetic isolation before reading references or query rows, rechecks before result reads, validates slot shape/order/window/duration/grid/expiry and renders only local-time slots or safe mapped messages ([candidate-console-availability.js](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console-availability.js#L69-L105), [#L125-L151](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console-availability.js#L247-L303), [#L211-L245](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console-availability.js#L211-L245)). This client gate is not proof of server-side isolation or deployed UI.

## Candidate Core and Console evidence path

1. Candidate Core constructs its availability provider using the caller-scoped organization service and actor ([DataversePlugin.cs](../solutions/CandidateCore/DataversePlugin.cs#L35-L40)). `GetRound1Availability` is a read operation; operation validation binds the request to actor, TA, mode, room, interval and correlation ([DataversePlugin.cs](../solutions/CandidateCore/DataversePlugin.cs#L130-L170), [Operation.cs](../solutions/CandidateCore/Operation.cs#L258-L273)).
2. `StartOrRead` can read an existing terminal availability row, but checks request binding, deadline, timestamps, short evidence age, and `TrustedResultHandoffVerified` before parsing slots ([AsyncRound1AvailabilityProvider.cs](../solutions/CandidateCore/AsyncRound1AvailabilityProvider.cs#L130-L176), [#L203-L240](../solutions/CandidateCore/AsyncRound1AvailabilityProvider.cs#L203-L240)). The trusted predicate's writer inequality is the unresolved identity gap above.
3. The Console validates server-returned availability evidence and displays verified Free intervals; it does not create calendar events or invitations ([candidate-console.js](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console.js#L1928-L2070)). The local provider remains non-operational, and saving an automatic schedule requires fresh server-side provider validation; `ValidateSave` rejects when unavailable ([AsyncRound1AvailabilityProvider.cs](../solutions/CandidateCore/AsyncRound1AvailabilityProvider.cs#L127-L129), [Round1Availability.cs](../solutions/CandidateCore/Round1Availability.cs#L285-L299)).
4. The canonical manual workflow is unchanged. Check Calendar evidence is not an authorization to write `os_sr_intv`, advance Candidate state, create an event, invite participants, or claim a booking ([MASTER_PRODUCTION_RULES.md](../MASTER_PRODUCTION_RULES.md#L23-L29), [Current State](CURRENT_STATE.md#L12-L15)).

## Existing coverage and gaps

The existing SDK adapter tests cover Online TA-only and Onsite TA+Room request bodies, local timezone/window, 30-minute grid and duration behavior, busy/`workingElsewhere` exclusion, full-calendar intersection, missing/partial/mismatched identity, unknown status, timezone mismatch, weekend/window rejection, stale request, and the synthetic raw-response handoff/no persistence assertion ([GraphScheduleAdapterTests.cs](../tests/AvailabilityQuerySdk/GraphScheduleAdapterTests.cs#L8-L120), [#L122-L179](../tests/AvailabilityQuerySdk/GraphScheduleAdapterTests.cs#L122-L179)).

The Flow logic and integrity tests cover Graph request shape, exact `ExpectedRowVersion`/correlation handoff, final reference drift, safe provider failure and no retry; their fixtures are synthetic ([AvailabilityFlowLogic.test.cjs](../tests/AvailabilityFlowLogic.test.cjs#L125-L206), [AvailabilityFlowIntegrity.test.cjs](../tests/AvailabilityFlowIntegrity.test.cjs#L152-L235)). SDK result-write and guard tests cover required provider proof on the API, stale/wildcard row versions, wrong API caller, correlation/replay, terminal-state rejection and a synchronized conditional-write race ([ResultWriteTests.cs](../tests/AvailabilityQuerySdk/ResultWriteTests.cs#L23-L103), [RequestSecurityTests.cs](../tests/AvailabilityQuerySdk/RequestSecurityTests.cs#L72-L98)).

Remaining gaps:

- No adapter test asserts rejection when `workingHours.daysOfWeek`, `startTime`, or `endTime` is absent or mismatched.
- No Candidate Core test proves that `modifiedby` equals a configured ResultWriterUserId; the current predicate accepts any distinct user.
- No live permission/step-registration test establishes that a wrong writer, direct native Update, on-behalf update, or terminal forgery is blocked by effective Dataverse privileges and registered guards. Existing fixtures are not a substitute for that evidence.
- Offline Graph/Flow and SDK fakes do not establish `/me` identity, connector permissions, Power Automate evaluation, secure run history, Dataverse row-version transport, atomicity, or booking safety.
- The current source's 30-minute interval tests do not resolve the approved 15-minute product decision.

## Minimal remediation and synthetic acceptance matrix

No implementation changes are made here. Proposed next steps, in order:

1. Obtain an owner/technical-lead decision on the 15/30-minute conflict; update the decision record and align all affected source/contracts/tests only after approval.
2. Bind Candidate Core's trusted handoff to the exact approved writer and ensure a terminal table update is accepted only through the verified completion path. Validate actual table permissions and plug-in registration instead of inferring them from source.
3. Align adapter validation with the declared working-hours response contract, if that contract remains required.
4. After the above and documented activation/identity/privacy approvals, execute only the authorized synthetic acceptance plan. Keep Manual Scheduling and no-booking boundaries intact.

| Synthetic case | Expected result before any live exposure |
|---|---|
| Online request | Only authorized TA; exact SE Asia 09:00–17:00 weekday; interval/duration matches the approved decision |
| Onsite request | Exactly authorized TA + room; no BSO calendar in required intersection |
| Any non-Free status, unknown code/status, malformed date/time, missing/duplicate/extra/mismatched schedule, partial coverage | Failed, zero slots, safe error; no partial availability |
| Missing or incorrect returned working-hours weekday/open/close values | Fail closed if retained as a contract requirement; otherwise revise contract through review |
| Reference state, ID, or normalized mailbox changes after Graph response | Failed with empty slots and `REFERENCE_CHANGED`; no automatic replacement query |
| Expired request/result, stale ETag, wrong QueryId/correlation, terminal replay, concurrent completion | Reject or expire; at most one conditional terminal write |
| Correct configured writer invokes the completion API with matching raw synthetic response | Applied only after provider evaluation and `IfRowVersionMatches` |
| Requester, wrong writer, on-behalf caller, and direct native terminal Update | Reject; verify both guard behavior and effective permissions in an authorized synthetic environment |
| Provider response exceeds 1 MiB or is malformed | Safe failure; no raw payload persisted, logged, or exposed |
| 401/403/404/429/timeout or ambiguous response | Sanitized failure; no blind retry; follow the separately approved retry decision |
| Flow run-history inspection | No mailbox, provider, schedule-item, raw response, or derived sensitive value visible |
| Candidate Core handoff | Only exact configured writer accepted; stale, wrong-writer, requester-authored, or on-behalf rows rejected |
| Schedule/event boundary | No event, invitation, Candidate write, or automatic schedule mutation; Manual Scheduling unchanged |

Any unexpected identity, timezone representation, visible sensitive value, privilege, write, or mismatch is a stop condition. Do not weaken the gate or retry to continue.

## Validation record

**Baseline SHA:** `81a25b927ea4e786ddca073fe77417b568391a77` (branch `copilot/check-calendar-graph-review`).
**Preflight:** only this Markdown document is in scope. No application, test, contract, Flow, environment, role, or tenant changes are authorized by this review.

**Focused offline validation:**

- `node --test tests/AvailabilityFlowLogic.test.cjs tests/AvailabilityFlowHarness.test.cjs` — passed, 17/17 tests; includes synthetic Graph request shapes, reference drift, sanitized provider errors, and no retry.
- `dotnet run --project tests/AvailabilityQuerySdk/AvailabilityQuerySdk.Tests.csproj` — did not run assertions. Build stopped at NU5128 (net462 package/lib framework warning treated as an error).
- `dotnet run --project tests/AvailabilityQuerySdk/AvailabilityQuerySdk.Tests.csproj -p:GeneratePackageOnBuild=false` — did not run assertions; .NET SDK 11.0.100 reports NETSDK1243 because this net48 test project can only run on Windows. No source, test, or warning settings were changed.
- `node --test tests/CandidateConsoleAvailability.test.cjs` — did not run assertions; Node on this Linux runner could not resolve the test's Windows-style `.\helpers\AvailabilityConsoleHarness.cjs` require, although the helper exists at `tests/helpers/AvailabilityConsoleHarness.cjs`. No test workaround or path edit was made.
- `AvailabilityFlowIntegrity.test.cjs` was not run because it compares against pinned Git history; no fetch, fallback, or history/test weakening was attempted.
- `git diff --check` reported no whitespace errors for the tracked worktree; the new untracked document was separately checked during final scope validation.

Recent GitHub Actions inspection found no completed failure to diagnose; the current branch run was still in progress at review time. None of these source/offline checks establish live Graph, Flow, connector identity, Dataverse permission, run-history privacy, concurrency transport, or booking acceptance.
