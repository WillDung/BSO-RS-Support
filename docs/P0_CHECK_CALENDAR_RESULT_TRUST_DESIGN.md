# P0 Check Calendar: result-writer and completion-provenance design

**Status: offline B2 design only; B2 is BLOCKED.** The owner split Option B on 2026-12-03: B1 exact Result Writer binding is separately assigned to Issue #17; PR #14 is limited to B2 Trusted Completion research/design. Do not duplicate B1 files or implementation here. The owner conditionally approved `os_sr_avq_rwid` as a B1 naming-contract direction only. B1 exact-writer binding does **not** establish completion provenance, prevent a native Update by that same configured writer, or authenticate raw Graph response content, and therefore cannot satisfy B2's acceptance gate. No Candidate Core or Availability Query source, registration, configuration, role, Flow, or tenant resource was changed. This report finds no supported B2 solution within the current constraints; `RUNTIME_VERIFICATION_REQUIRED` remains a stop condition, not implementation approval.

## Scope, baseline, and constraints

This report addresses Issue #13 on draft PR #14 and its B2 Trusted Completion scope. The branch is `copilot/p0-check-calendar-bind-result-writer`; the reviewed head before this follow-up is `f1e07581e769c6aa5d51272e55704c20ea941d6f`. The visible shallow history contains `f1e0758` and `e6c30ad`; the earlier initial-plan commit and PR base are not available in this checkout's visible history. The PR context identifies the requested base as `58d10c0d0c5109679bae8b5f9eb9e6faf6e8beba`; this report does not claim a local base-to-head comparison. The worktree was clean at this head before this follow-up.

The approved direction retains the existing single official BSO and distinct, owner-confirmed `ResultWriterUserId`. It does not authorize another principal, table, role, or Flow. No actual identity GUID, UPN, tenant ID, or connection value is included here.

Current factual state from [Current State](CURRENT_STATE.md):

- `os_sr_avchk` is Draft and OFF; no provider call, availability result, Candidate/Schedule write, or live handoff has been accepted.
- The Candidate Console and booking/automatic schedule writes remain disabled; Manual Scheduling is preserved.
- Local Candidate Core keeps `AsyncRound1AvailabilityProvider.IsOperational` false. Result evidence is separately checked before consumption.
- The current source changes recorded in `CURRENT_STATE.md` are not proof of deployed behavior or platform pipeline semantics.

Relevant source facts:

- The existing Availability Query renderer accepts the writer ID as a distinct deployment input and emits `ResultWriterUserId=...` into the secured plug-in configuration. Its parser requires a valid writer, and `CompleteAvailabilityQuery` requires both `UserId` and `InitiatingUserId` to equal that configured value. It validates `ProviderResponse` and performs an SDK `UpdateRequest` with `ConcurrencyBehavior.IfRowVersionMatches`. See [renderer](../solutions/AvailabilityQuery/AvailabilityConfigurationRenderer.cs), [security parser](../solutions/AvailabilityQuery/AvailabilityRequestSecurity.cs), and [completion handler](../solutions/AvailabilityQuery/CompleteAvailabilityQuery.cs).
- The Availability Query Update guard checks the configured writer, the allowed result-field set, request ownership/scope, correlation, freshness, Pending-to-terminal state, and row version. It does not currently distinguish a nested completion-API update from a native Update by the same configured writer. See [guard](../solutions/AvailabilityQuery/AvailabilityQueryPlugin.cs).
- Candidate Core's `ApplyCandidateAction` has no writer-configuration input or resolver. It constructs `AsyncRound1AvailabilityProvider` with the initiating user as requester. `TrustedResultHandoffVerified` currently requires a non-requester `modifiedby`, but does not bind it to the exact approved writer. See [Candidate Core handler](../solutions/CandidateCore/DataversePlugin.cs) and [availability provider](../solutions/CandidateCore/AsyncRound1AvailabilityProvider.cs).
- Existing Candidate Core environment-variable patterns include `os_sr_ncrcfg` and `os_sr_siso`; neither is an approved source for the result-writer identity. Do not repurpose either.
- [NormalCreateAuthorization](../solutions/CandidateCore/NormalCreateAuthorization.cs) shows a relevant resolver pattern: it queries at most two rows and requires exactly one active environment-variable definition and one active current-value row, then validates the value format. The normal-create call site supplies `factory.CreateOrganizationService(null)`. This is source evidence of an existing server-side configuration-read pattern, not a readback of live environment data or runtime privilege verification.
- The renderer accepts seven environment values and a separate `Guid resultWriterUserId`; its output serializes that argument as `ResultWriterUserId`. The checked-in [deployment contract](../solutions/AvailabilityQuery/availability-environment-variables.json) likewise describes the writer as a separate input. Repository search found no checked-in deployment caller for `RenderSecured` that establishes where this GUID is authoritatively resolved. The seven-value environment-variable list does not include the writer.
- Candidate Core's normal-create authorization read receives `factory.CreateOrganizationService(null)`. Its [runtime-boundary documentation](../solutions/CandidateCore/README.md#runtime-boundaries) identifies this as its SYSTEM service for controlled configuration and operation-store access; the synchronous API context itself remains the initiating caller. By contrast, the Availability Query completion contract specifies `CallingUser`, and its current completion and guard source creates services for `context.UserId`. These are source/contracts, not current live registration readback.
- The SDK bridge in [CalendarBridge.cs](../tests/AvailabilityQuerySdk/CalendarBridge.cs) explicitly invokes the Update guard from a test callback. That verifies local logic, not actual Dataverse `ParentContext` or `SharedVariables` behavior.

### Baseline and follow-up checks

The initial offline investigation recorded these source-test attempts on the initial-plan baseline (`7164df4`). They are retained as historical observations and were not rerun for this documentation-only follow-up:

| Command | Observed result |
|---|---|
| `dotnet run --project tests/AvailabilityQuerySdk/AvailabilityQuerySdk.Tests.csproj -- --security` | Build stopped with `NU5128` treated as an error: the `net462` dependency group has no matching `lib/ref` assembly. Retrying with `-p:GeneratePackageOnBuild=false -p:NoPackageAnalysis=true` produced the same error. |
| `dotnet run --project tests/CandidateCoreSdk/CandidateCoreSdk.Tests.csproj -- --round1-availability` | Build stopped with `NU5017`: `CandidateCore.Package.csproj` cannot create a package with no dependencies or content. |
| `pwsh -NoLogo -NoProfile -File tests/AvailabilityQuery.Tests.ps1` | Failed its first assertion: “Installed handoff is distinguished from incomplete genuine identity/provider runtime acceptance.” |

Commands run against the reviewed follow-up head:

| Command | Observed result |
|---|---|
| `git status --short` | Empty; worktree was clean before this follow-up. |
| `git rev-parse HEAD` | `f1e07581e769c6aa5d51272e55704c20ea941d6f`. |
| `git diff --check HEAD^..HEAD` | Passed. |
| `git cat-file -e 58d10c0d0c5109679bae8b5f9eb9e6faf6e8beba^{commit}` | Failed with `fatal: Not a valid object name ...`; the PR base commit is not available locally, so a base-to-head diff cannot be verified in this shallow checkout. |
| `rg -n 'RenderSecured|ResultWriterUserId|availability-environment-variables' solutions/AvailabilityQuery scripts tests` | Found the renderer and contract declarations, SDK test uses, and test harness references; no deployment caller in the searched source paths. |

GitHub Actions was checked with `actions_list` for this repository. Run `47032310319` on the prior report head subsequently completed successfully; it does not validate the current report update or the historical source-test attempts above. The current-head run `47034182985` was still `in_progress` at this follow-up; its job `144006148064` had no available logs (HTTP 404 while running), so no completed result is claimed.

Documentation-only B2 follow-up checks:

| Check | Observed result |
|---|---|
| `git diff --check` | Passed. |
| `git diff --name-only` | Only `docs/P0_CHECK_CALENDAR_RESULT_TRUST_DESIGN.md` changed. |
| Inline Python relative-Markdown-link audit | Passed; all relative targets resolve. |
| `rg -n 'P0_CHECK_CALENDAR_RESULT_TRUST_DESIGN' tests` | No test references found; no source tests were run for this documentation-only change. |
| Secret scanning of `docs/P0_CHECK_CALENDAR_RESULT_TRUST_DESIGN.md` | No secrets detected. |

## B1 exact-writer binding is delegated; it is not B2 acceptance

Issue #17 owns the B1 offline exact-Result-Writer implementation, including its conditional naming-contract approval for `os_sr_avq_rwid`. PR #14 does not add or duplicate B1 source, test, schema, registration, or configuration work. Do not infer from this delegation that B1 has been implemented, deployed, or runtime-verified.

The existing AVQ plug-in configuration carries `ResultWriterUserId` separately from the requester, while Candidate Core has no exact-writer resolver today. The prior source review found no checked-in deployment caller binding the renderer's separate writer GUID to a canonical value. Candidate Core has an existing server-side environment-setting read pattern; AVQ completion is specified as `CallingUser`, and introducing a separate privileged configuration read there would require its own review. The proposed `os_sr_avq_rwid` contract and exact-writer comparison are B1's scope.

Even if B1's exact comparison and fail-closed configuration checks are completed, they answer only “which identity wrote this evidence?” They do not prove that a terminal write came from `CompleteAvailabilityQuery`, nor prevent the exact configured writer from using native table `Update` or submitting fabricated-but-well-formed provider JSON to the completion API. B1 is therefore necessary for exact attribution but insufficient for B2 trust.

## B2 trusted completion: supported boundary and blocker

The central threat is a native Dataverse `Update` by the exact configured writer that writes plausible terminal fields without having run the guarded completion API or validated provider response. Exact writer identity, role membership, API execute privilege, and a valid row version do not by themselves distinguish that native operation from the API's nested Update.

| Mechanism | What it can establish | Limitation for this requirement |
|---|---|---|
| Custom API execute privilege | The caller may invoke the named API, subject to the configured privilege. | It does not remove that caller's table `Write` privilege or block a separate native `Update`. |
| `UserId` / `InitiatingUserId` | The effective plug-in execution identity and the initiating identity can be checked; the existing completion handler correctly checks both against the configured writer. | A direct Update by the same writer has the same identities. Do not use a role or identity match as call-path proof. |
| Table `Write` privilege / field security | Access to records or protected columns can be limited by user, role, ownership, and privilege depth. | The same identity's permission is not conditional on whether an Update came from the completion API. Removing or changing roles is outside the approved scope and does not provide the requested same-writer distinction without a separate execution identity. |
| Synchronous Update guard and transaction | A registered synchronous table plug-in can reject an Update in the pipeline; an exception at a transactional stage can roll back work in that transaction. | The exact nested API-to-Update transaction/context behavior still requires runtime verification. Transaction membership is not proof of a particular caller path. No new or altered registration is authorized by this report. |
| `ConcurrencyBehavior.IfRowVersionMatches` | Prevents a stale write from silently overwriting a newer version; terminal-state and correlation checks prevent replay/overwrite when enforced. | Concurrency protects state freshness, not the origin or truth of the proposed result. |
| `ParentContext` | Can expose context about an operation associated with the current plug-in execution and is a possible correlation signal for a direct nested service call. | Microsoft warns against relying on parent-context values for business logic because operation ordering is not guaranteed and may change. It is not, on documentation alone, a durable authorization proof. |
| `SharedVariables` | Supports passing values between plug-in pipeline steps. | A value alone is not proof of trusted provenance; it must not be treated as an authorization token. The relevant cross-operation propagation in this exact Custom API → nested Update path is not established by the current local harness. |
| `Depth` | Provides pipeline execution depth information used by the platform. | It is not a stable business-purpose discriminator and cannot establish that the completion API ran. |
| Caller-supplied marker or submitted result fields | None as provenance. | A client can forge them. Do not add a marker/API parameter as an authorization mechanism. |
| Column-level security or table Write restriction | Can restrict result-field/table writes by effective identity and privilege. | It does not distinguish an API-nested Update from a native Update performed by the same identity. Denying the configured writer the required write access also blocks the current caller-context completion write. A separate restricted write identity/path would be required and is not authorized. System administrators remain outside these application controls. |

### No accepted same-identity provenance mechanism

No composite `ParentContext`/`SharedVariables`/`Depth` predicate is proposed as an authorization mechanism. Microsoft explicitly cautions against depending on `ParentContext` values for business logic; caller-supplied tags and markers are forgeable; shared variables and depth alone do not prove completion provenance. A mock or a runtime observation of these values cannot turn undocumented or non-guaranteed behavior into a supported security boundary. Do not implement such a predicate in PR #14.

### Privilege-boundary options under the existing identity constraints

Within the current one-BSO/existing-writer boundary, no documented privilege assignment has been found that lets this same user invoke the completion API's write but prevents that user's native `Update` of the same result fields. Custom API execute privilege controls invocation of that message; it does not remove table `Write` or condition it on the caller path. The current AVQ contract uses `CallingUser` and explicitly prohibits a system service or impersonation for result writes. If the configured writer retains the table/column permission needed for the nested Update, that permission also applies to a direct Update. Removing the writer's permission blocks both paths under this contract.

Column-level security is a supported way to restrict eligible columns by user/profile, but its decision remains about the effective identity and permission, not whether an Update came from a Custom API. A viable privilege-separated approach would require changing the current contract so a restricted server execution identity can write terminal fields while the configured writer cannot directly update them (or applying equivalent table-level separation if fields are ineligible). That is a new privileged write path and conflicts with the explicit B2 constraints: preserve the existing writer and do not introduce new identities, roles, elevated execution/write paths, or security changes. It is an alternative requiring explicit owner/security approval, not a proposal for implementation here.

Therefore table/field privileges, Custom API execute privilege, and the same configured writer do not currently supply a supported boundary that distinguishes the two operations. No supported same-identity native-Update provenance solution is established within the existing constraints. Environment administrators or plug-in/registration administrators can alter the controls and remain outside the threat model.

### Exact owner decision required

PR #14 B2 remains **BLOCKED** unless the owner/Technical Lead chooses one of the following:

1. **Keep the stated requirement and current identity/security constraints:** confirm that B2 stays blocked until a Microsoft-documented supported mechanism is identified that rejects native terminal Update by the configured writer without relying on undocumented pipeline context and without adding an identity, role, or privileged write path. No such mechanism is established in this report.
2. **Change the requirement/threat model:** explicitly decide that the configured Result Writer is fully trusted to perform native terminal updates and supply `ProviderResponse`. This accepts the very behavior B2 is meant to prevent; it is not completion-provenance acceptance and does not satisfy the existing terminal-write protection requirement.
3. **Authorize a material security-boundary change:** explicitly relax the no-new-identity/role/elevated-write-path constraint and commission a separate design for a restricted server-side completion writer plus denial of direct terminal-field/table writes to the configured caller. Confirm owner, security, column-eligibility and privilege reviews before any implementation.

If none is approved, the exact disposition is **B2 BLOCKED; no implementation or runtime experiment in PR #14**. The report does not select an alternative on the owner's behalf.

### Raw provider response and trust boundary

`CompleteAvailabilityQuery` requires `ProviderResponse` for `Available` and `NoSlots` and derives terminal state/slots by evaluating that response. This rejects caller-supplied slot fields as a substitute for provider evaluation. Shape, calendar identity, interval coverage, and time-zone validation do **not** cryptographically prove that the bytes came from Microsoft Graph. A caller that can act as the configured writer and invoke the API may still submit fabricated but well-formed response content unless the trusted connector/transport boundary is independently established. Keep that assumption explicit; do not call the parser a Graph signature or proof. The Flow is currently OFF and its effective runtime identity is not verified.

## Threat model and preserved behavior

| Case | Required outcome |
|---|---|
| BSO requester attempts completion or native result Update | Reject; requester remains distinct from writer. |
| Wrong or merely non-requester writer produces a terminal row | Treat as untrusted; exact configured writer comparison fails. |
| Configured writer sends a direct/native `Update` | Reject terminal `Available`/`NoSlots` unless verified server execution provenance and completion validation are demonstrated. This is the unresolved runtime gate. |
| Client submits a marker, writer ID, slots, status, stale ETag, wrong correlation, or a replay | Never use client identity/marker as proof; derive terminal result from validated raw response; preserve exact correlation, Pending-only transition, freshness and conditional row-version checks; reject duplicates/stale writes. |
| On-behalf mutation, wrong owner/creator, or changed TA/Location reference | Reject using the existing ownership/on-behalf and reference-drift checks. |
| B1 exact-writer configuration missing, malformed, or mismatched | Fail closed under B1's separately owned Issue #17 acceptance; this does not prove B2 completion provenance. |
| Malicious environment administrator, plug-in/registration tampering, or a malicious configured writer invoking the API with fabricated provider JSON | Outside the protection proven by these controls. Requires organizational admin controls and verification of the Flow/connector trust boundary; do not claim protection against Dataverse administrators or cryptographic Graph authenticity. |

No behavior change is proposed for `IsOperational` (must stay `false`), availability/booking enablement (must stay disabled), Manual Scheduling, Candidate/Schedule state, Flow definition, identity assignments, or historical release pins.

## Proposed implementation boundary and acceptance plan

**No application-source implementation or runtime experiment is authorized in PR #14.** B1 implementation and tests belong to Issue #17. B2 remains blocked pending the owner decision above and a supported mechanism. If a separate authorized design later proceeds, it must preserve the existing requester, freshness, exact correlation, Pending-only transition, reference-drift and optimistic-concurrency checks; it must not alter Flow definition, Console, interval algorithm, Graph adapter, Candidate Core business workflow, or historical manifests without separate approval. This matrix is a future test plan only, not evidence of a supported mechanism or authorization to test.

| Synthetic case | Required result if a reviewed mechanism is later authorized |
|---|---|
| B1 precondition: Issue #17 has separately established and accepted exact writer binding | Treat only as identity-attribution prerequisite; do not infer that the B2 API/native-Update provenance gate passes. |
| Legitimate completion API call with validated inputs and a raw response obtained through an independently trusted transport | The completion succeeds atomically only if a reviewed supported mechanism exists; verify the resulting actor, row version, correlation, references, freshness, and state independently. |
| Direct/native terminal Update by the exact configured writer, including a request with plausible result fields | Reject. If the actual platform accepts it, the proposed same-identity provenance mechanism fails and the design stops. |
| Direct Update by the BSO requester, wrong writer, or an on-behalf context | Reject. |
| Caller-supplied `tag`, marker, shared variable, depth pattern, role, or result fields intended to impersonate completion provenance | Reject; none is sufficient proof by itself. |
| Replay, already-terminal row, stale row version/ETag, wrong correlation, stale timestamps, or changed TA/Location reference | Reject while preserving the existing Pending-only, correlation, freshness, reference, and optimistic-concurrency checks. |
| Missing, malformed, stale, or fabricated-but-well-formed raw provider JSON | Reject malformed/stale data; do not claim shape validation authenticates Graph. A well-formed forged response is outside what parser validation alone can prevent and requires a separately verified trusted connector/transport boundary. |

1. Keep all current controls in force: Flow/availability and booking disabled, `IsOperational=false`, and Manual Scheduling unchanged. No PAC/Dataverse authentication or runtime experiment is authorized in PR #14.
2. Before any future experiment, obtain explicit owner authorization for the B2 mechanism, exact DEV target, recovery plan, test window, identity, and narrowly scoped synthetic AVQ writes. The experiment must not create Candidate/Schedule rows, use real Graph data, or enable booking.
3. If separately authorized, run the positive and adversarial cases through the real Dataverse pipeline; independently verify direct native Update rejection and legitimate completion. Do not treat mocks, a `ParentContext` snapshot, or a successful API path alone as proof. Do not log raw response or identity values.
4. If no documented supported mechanism meets the exact-write and trust requirements, stop. A runtime observation cannot validate an undocumented authorization predicate; return to the owner for the exact decision in “Exact owner decision required.” Do not infer B2 acceptance or proceed to implementation.

## Official Microsoft documentation reviewed

These references describe platform contracts; none proves runtime behavior for this repository's exact nested Custom API → Update sequence. Microsoft Learn retrieval was blocked by DNS in this session; the research was cross-checked against the MicrosoftDocs/powerapps-docs source snapshot `1c68cc9f33159b2b7d5a6cf75a58dca1b263dc38` on 2026-12-03.

| Topic | Official reference | Relevant contract and limitation |
|---|---|---|
| Custom APIs | [Create and use custom APIs](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/custom-api) | Custom API metadata defines the message and can specify an execute privilege and plug-in main operation. Execute authorization does not imply denial of native table Update. |
| Custom API privilege limitations | [Custom API FAQ: create a privilege](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/custom-api#q-can-i-create-a-new-privilege-for-my-custom-api) | Developers cannot create a new privilege specifically for a Custom API; its execute-privilege name must refer to an existing privilege. This is not a per-API native-Update boundary. |
| Pipeline and transactions | [Event framework](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/event-framework) | Describes synchronous PreOperation/PostOperation stages and transaction participation. Transaction participation alone does not identify which API caused a nested operation. |
| Execution context | [Understand the execution context](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/understand-the-data-context#parentcontext) | Describes `InputParameters`, `UserId`, `InitiatingUserId`, `Depth`, `ParentContext`, and `SharedVariables`. Specifically cautions against depending on `ParentContext` values for business logic because operation order is not guaranteed. |
| Caller-supplied API tag | [Optional parameters: add a shared variable](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/optional-parameters#add-a-shared-variable-to-the-plugin-execution-context) | Documents the Custom API `tag` as a value supplied by the client (“any value they wish”). It is not server-side provenance. |
| Plug-in execution identity | [Impersonate a user](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/impersonate-a-user) | Describes service creation under the calling, initiating, or SYSTEM user and the implications of impersonation. Candidate Core already uses SYSTEM for its fixed operation/configuration path; AVQ completion is specified as CallingUser. Adding a SYSTEM read for AVQ configuration would be a new privileged code path requiring review, not a result-writer change. A distinct write identity remains outside approval. |
| Environment-variable values and access | [Use environment variables in solutions](https://learn.microsoft.com/en-us/power-apps/maker/data-platform/environmentvariables) | Current value is optional; the platform can use a definition's default value when no current value exists. The definition is user/team-owned, and value-table access is inherited from the definition. A fail-closed authorization resolver should explicitly require exactly one active current-value row and reject default-only configuration. Candidate Core has an existing SYSTEM-context read pattern; AVQ currently uses `CallingUser` and would need a specifically reviewed read path. Live permissions and records remain unverified. |
| Privilege enforcement | [Data operations and access rights](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/security-access-rights) and [security roles and privileges](https://learn.microsoft.com/en-us/power-platform/admin/security-roles-privileges) | Describes table Write rights and access depth. These govern data access, not trusted provenance of one native Update versus a nested API Update by the same identity. |
| Column-level security | [Column-level security to control access](https://learn.microsoft.com/en-us/power-platform/admin/field-level-security#which-columns-can-be-secured) and [column security by using code](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/column-level-security) | Documents field-level access profiles and the need to verify column eligibility. System administrators are not constrained by column-level security; eligibility and effective rights for the exact result columns remain unverified. |
| Optimistic concurrency | [Optimistic concurrency](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/optimistic-concurrency) | Describes row-version conditional updates. Concurrency is retained to prevent stale writes, but does not establish provider-result authenticity or execution path. |

## Disposition

**B2 BLOCKED — research complete; no B2 implementation or runtime experiment is authorized in PR #14.** B1's separate Issue #17 assignment and conditional naming-contract approval for `os_sr_avq_rwid` do not satisfy B2. Exact writer attribution cannot distinguish a legitimate completion API write from a native Update by that same writer, and parser validation of raw `ProviderResponse` does not prove Graph origin. Custom API execute privilege, current table/field privileges, and documented context properties do not provide the required same-identity distinction. No supported provenance solution within the present one-BSO/existing-writer/no-new-identity-or-privilege-path constraints is established.

The exact owner decision is whether to (a) keep the current completion-protection requirement and constraints, accepting that B2 remains blocked pending a documented supported mechanism; (b) explicitly change the threat model to trust the configured writer with native terminal updates and raw response submission, which does not satisfy the present B2 requirement; or (c) explicitly relax the constraints and authorize a separate design for a privilege boundary that prevents direct caller writes while allowing a restricted server completion write. If none is approved, stop with B2 blocked. Preserve `IsOperational=false`, disabled booking/availability, and Manual Scheduling. No deployment, registration, authentication, Graph request, role change, source implementation, runtime experiment, commit to main, or tenant operation was performed.
