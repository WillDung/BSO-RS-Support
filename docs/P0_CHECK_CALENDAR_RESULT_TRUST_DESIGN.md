# P0 Check Calendar: result-writer and completion-provenance design

**Status: offline design only.** No Candidate Core or Availability Query source, registration, configuration, role, Flow, or tenant resource was changed. The owner approved Option B for offline research/design on 2026-12-03, not implementation. The findings below stop at **`RUNTIME_VERIFICATION_REQUIRED`**: Microsoft documents `ParentContext` limitations that prevent this review from establishing a dependable nested-Update provenance contract from documentation alone.

## Scope, baseline, and constraints

This report addresses Issue #13 on draft PR #14. The branch is `copilot/p0-check-calendar-bind-result-writer`; the reviewed head is `e6c30adef53e181150b777dbd44d52e2ba295b5d` (`docs: record Check Calendar trust design`), following the no-file-change initial-plan commit `7164df4ebf3abdd0aa9b524f8de09bef4be997d3`. PR metadata identifies the requested base as `58d10c0d0c5109679bae8b5f9eb9e6faf6e8beba`, but this shallow checkout does not contain that commit object. The worktree was clean at this head before this follow-up.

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
| `git rev-parse HEAD` | `e6c30adef53e181150b777dbd44d52e2ba295b5d`. |
| `git diff --check HEAD~1..HEAD` | Passed. |
| `git cat-file -e 58d10c0d0c5109679bae8b5f9eb9e6faf6e8beba^{commit}` | Failed with `fatal: Not a valid object name ...`; the PR base commit is not available locally, so a base-to-head diff cannot be verified in this shallow checkout. |
| `rg -n 'RenderSecured|ResultWriterUserId|availability-environment-variables' solutions/AvailabilityQuery scripts tests` | Found the renderer and contract declarations, SDK test uses, and test harness references; no deployment caller in the searched source paths. |

GitHub Actions was checked with `actions_list` for this repository. Run `47032310319` for this head remained `in_progress`; its only job was processing, and `get_job_logs` for job `143999897347` returned HTTP 404 while it was running. This is not a completed workflow result. The earlier run `47031341857` completed successfully for the initial-plan head, but it does not validate this documentation update or the source-test attempts above.

## Proposed exact writer binding

### Existing authority and gap

The existing Availability Query plug-in configuration already carries the approved writer separately from the BSO requester. However, that configuration is attached to Availability Query plug-in registrations, not automatically shared with the Candidate Core Custom API main-operation plug-in. Candidate Core has no current server-side path that resolves the exact writer. Reading registration metadata dynamically from another plug-in's registration is not an established configuration contract and is not recommended as an implicit bridge.

The source also shows that `CompleteAvailabilityQuery` and the Update guard create their organization services for `context.UserId`; no separate service identity is used for the current nested result write. This is implementation evidence, not proof of actual registered step impersonation or runtime effective privileges.

Candidate Core's current source resolves its authorization setting through a SYSTEM organization service and validates an exact active definition/value pair; that existing pattern avoids requiring the interactive BSO to read the definition/value tables for Candidate Core's resolver. In principle, the same controlled server-side read could resolve the proposed value without adding BSO table-read grants. However, the checked-in Availability Query completion contract specifies `CallingUser`, and its source does not resolve a canonical environment setting. Introducing a SYSTEM read there would add a privileged code path that is neither implemented nor authorized; reading as the caller instead would require the relevant read privileges. Microsoft's [environment-variable guidance](https://learn.microsoft.com/en-us/power-apps/maker/data-platform/environmentvariables) states that current value is optional, a default value is used when no current value exists, and the value table's access is inherited from the definition table. The [impersonation guidance](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/impersonate-a-user) documents that service identity depends on plug-in execution/registration context. This source review establishes no live environment value, role assignment, or effective runtime privilege; those require a separately authorized read-only runtime check.

### Smallest proposed contract — requires review

Use one server-controlled, environment-scoped text setting as the canonical source for the existing approved writer ID, and make Availability Query and Candidate Core compare against that same source. A possible technical name is `os_sr_avq_rwid` (proposal only; unapproved, and confirm against the Data Model naming dictionary before any metadata proposal). This adds a proposed configuration contract, not an identity, table, role, Flow, or API input.

The value is a canonical, non-empty GUID in `D` format. Do not store it in browser configuration, request inputs, source code, fixtures, logs, or documentation. The seven current AVQ environment settings are not this value. The renderer currently accepts the writer GUID as a separate argument, and no deployment caller in the repository resolves that argument; therefore the existing deployment source of that GUID is not established by this source review. Do not infer that the environment contract has wired the writer to a canonical value.

If approved, the renderer/deployment input must obtain the writer from the single canonical setting rather than a separately maintained hand-entered GUID. Each API, guard, and Candidate Core execution must also resolve the live current value server-side and compare it with its configured or observed writer before allowing the operation or consuming evidence. A deployment-time assertion, shared documentation value, or successful render is insufficient to detect later drift. The live comparison is a proposed runtime behavior and is not implemented.

The resolver must query current `environmentvariablevalue` rows directly, require exactly one active definition and exactly one active value, and validate canonical GUID formatting. It must not substitute `environmentvariabledefinition.defaultvalue`: although the platform supports that fallback when no current value exists, a default is not an acceptable authorization source for this contract. The existing Candidate Core resolver demonstrates exact-count/state/value validation but does not prove that the proposed new definition is deployed or readable at runtime.

Required fail-closed rules:

1. Require exactly one active definition and exactly one active current value; reject a missing, inactive, duplicate, empty, malformed, or non-canonical setting, and any lookup failure. Do not use a default value as an authorization fallback.
2. Reject if the resolved writer is empty or equals the configured requester. Do not disclose either ID in traces.
3. Before consuming `Available` or `NoSlots`, require `modifiedby` to be a `systemuser` whose ID exactly equals the resolved writer. Retain the existing requester owner/creator, on-behalf, freshness, reference, status, correlation, and row-version checks.
4. On every API and guard execution, require the writer serialized in the registration configuration to equal the canonical current value; on every Candidate Core evidence read, compare the row's `modifiedby` to that same current value. Any mismatch, unavailable setting, or read fault disables completion and evidence consumption. Do not treat agreement between only two stale registrations as proof of canonical alignment.
5. Rotate the existing writer only through an explicitly approved configuration change. Keep the provider/Flow OFF and booking disabled during the transition; update the canonical value and render/reconcile the API plus all four guard configurations from it, then verify exact registration readback before re-enabling any separately authorized test. Any partial rollout or comparison mismatch fails closed. Reject evidence written by the previous identity; do not grandfather, retry, or rewrite old results. Require a fresh query after all configurations agree. A rollback must restore the prior canonical value and all matching registration configurations before use.

The setting name, metadata, renderer wiring, and live drift comparisons are proposals, not approved or existing implementation. If the owner/Technical Lead does not approve one canonical source, do not implement a second uncoordinated writer value.

## Completion provenance and platform evidence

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
| Column-level security plus a distinct API execution identity | A supported security boundary can deny direct Update on protected result columns to the ordinary writer while granting the API's nested update rights to a different, restricted identity, if the columns are eligible for field security. Table-level Write separation is the fallback if they are not. | Requires a distinct execution identity and security-profile/privilege changes. This conflicts with the current owner boundary of no new principal or role/security change, so it is not authorized by this task. Verify each column's `CanBeSecuredForUpdate` metadata and effective permissions before adopting it. System administrators are not constrained by column security. |

### Candidate mechanism for runtime investigation, not an accepted design

One possible **test hypothesis** for the existing architecture is a composite guard for result updates: the API handler validates the exact writer, Pending row, ID/correlation, references, freshness, raw provider response and derived result; it then marks only its server execution context. The Update guard would allow `Available`/`NoSlots` only when it can corroborate the exact completion operation, exact query/correlation/row version, expected identities, and the server-set context value. All direct native result updates, missing or malformed context, and all replay/stale attempts must reject. The guard must not trust the marker or any one context property alone.

This is not a documented security guarantee or an accepted design. It still depends on `ParentContext` and `SharedVariables` behavior in the actual Custom API → nested Update path. Microsoft specifically warns against relying on `ParentContext` values for business logic; the SDK fake and current bridge cannot establish dependable, non-forgeable combined evidence. If actual runtime behavior does not prove that a direct native Update cannot satisfy the predicate—or if that proof depends on undocumented behavior—stop and return for architecture review. Do not use this hypothesis as a reason to implement or register a guard.

### Privilege-boundary options under the existing identity constraints

Within the current one-BSO/existing-writer boundary, no documented privilege assignment has been found that lets this same user invoke the completion API's write but prevents that user's native `Update` of the same result fields. Custom API execute privilege controls invocation of that message; it does not remove table `Write` or condition it on the caller path. If the configured writer retains the table/column permission needed for the current nested Update, that permission also applies to a direct Update. Removing the writer's permission blocks both paths unless the nested write uses a different execution identity.

Column-level security is a supported way to restrict eligible columns by user/profile, but its decision is still about the effective identity and permission, not whether an Update came from a Custom API. Having the completion operation update under `SYSTEM` or another service identity while denying the approved writer direct field access would change the existing execution/writer contract; it would need explicit design, narrow privilege review, and verification of each column's eligibility and effective rights. A new service principal or role is not approved. Administrators remain able to change configuration/registrations and are outside this application-level threat boundary.

Therefore table/field privileges, Custom API execute privilege, and the same configured writer do not currently supply a supported boundary that distinguishes the two operations. The distinct service-identity plus column/table-separation alternative described above is outside current approval, and no same-identity privilege-only solution is established.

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
| Missing/malformed/mismatched writer configuration | Fail closed before evidence is used; no fallback or logged identity. |
| Malicious environment administrator, plug-in/registration tampering, or a malicious configured writer invoking the API with fabricated provider JSON | Outside the protection proven by these controls. Requires organizational admin controls and verification of the Flow/connector trust boundary; do not claim protection against Dataverse administrators or cryptographic Graph authenticity. |

No behavior change is proposed for `IsOperational` (must stay `false`), availability/booking enablement (must stay disabled), Manual Scheduling, Candidate/Schedule state, Flow definition, identity assignments, or historical release pins.

## Proposed implementation boundary and acceptance plan

**No application-source implementation is approved yet.** Only after a Technical Lead/owner review of this report and an explicit decision on the provenance gate could an offline implementation be considered. If approved, the minimal change would be limited to:

- an approved canonical writer configuration contract and the existing Availability Query renderer/registration contract, including an authoritative input source and per-execution drift checks;
- Candidate Core's server-side configuration resolver and exact `modifiedby` comparison, while preserving all current requester and evidence checks;
- the Availability Query Update guard/completion handler only if needed to enforce the reviewed provenance predicate; no Flow, Console, interval algorithm, Graph adapter, Candidate Core business workflow, or historical manifest edits;
- focused synthetic tests for missing/duplicate/malformed/mismatched writer config; requester and wrong writer; native direct Update by the configured writer; forged marker/SharedVariables-only/Depth-only attempts; on-behalf records; stale row version, correlation mismatch, replay, stale/malformed response, reference drift; and a legitimate nested completion through the actual API handler.

The positive/negative nested-context tests must ultimately be repeated against an explicitly authorized Dataverse runtime. A mock, test bridge, or source assertion is not runtime provenance proof.

Separate future runtime-verification gates, each requiring its own authorization and exact-target checks. This matrix is a proposal only; no runtime experiment is authorized now.

| Synthetic case | Required result if a reviewed mechanism is later authorized |
|---|---|
| Exactly one active canonical setting, matching API/guard config, and a valid response through the actual completion API | The nested completion succeeds atomically; the resulting writer, row version, correlation, references, freshness, and state are verified independently. |
| Missing, duplicate, inactive, malformed setting; default-only value; read failure; or any API/guard/Core configuration mismatch | Fail closed before completion or evidence consumption. Do not fall back or emit an identity in traces. |
| Configuration rotation while API and guards are only partially updated | Fail closed. Old-writer evidence is rejected; only after full reconciliation may a new query produce evidence accepted under the new value. |
| Direct/native terminal Update by the exact configured writer, including a request with plausible result fields | Reject. If the actual platform accepts it, the proposed same-identity provenance mechanism fails and the design stops. |
| Direct Update by the BSO requester, wrong writer, or an on-behalf context | Reject. |
| Caller-supplied `tag`, marker, shared variable, depth pattern, role, or result fields intended to impersonate completion provenance | Reject; none is sufficient proof by itself. |
| Replay, already-terminal row, stale row version/ETag, wrong correlation, stale timestamps, or changed TA/Location reference | Reject while preserving the existing Pending-only, correlation, freshness, reference, and optimistic-concurrency checks. |
| Missing, malformed, stale, or fabricated-but-well-formed raw provider JSON | Reject malformed/stale data; do not claim shape validation authenticates Graph. A well-formed forged response is outside what parser validation alone can prevent and requires a separately verified trusted connector/transport boundary. |

1. Read-only reconcile the current configuration, API and Update-guard registrations, Flow OFF state, disabled Console/booking controls, and unchanged roles. Do not authenticate to PAC or Dataverse under this current offline authorization.
2. If the design is accepted, obtain explicit authorization for the exact DEV target, package/configuration delta, recovery plan, identity, test window, and narrowly scoped synthetic AVQ writes. Preserve the existing single BSO and ResultWriter; do not create Candidate/Schedule rows.
3. With the Flow still OFF and no live Graph request, invoke the actual completion API using only a synthetic `ProviderResponse`, and run each adversarial case in the matrix through the real Dataverse pipeline. Verify direct native Update rejection independently from legitimate nested completion; do not treat a mock, a `ParentContext` snapshot, or the successful API path alone as proof. Do not log raw response or identity values.
4. If this path passes, separately authorize any real provider/Flow smoke and verify the actual Graph connector identity and transport. Keep Calendar disabled and Manual Scheduling intact until all existing external acceptance gates pass.
5. If platform context behavior is ambiguous, differs from documentation, or cannot meet the predicate, stop without weakening the guard. If same-identity native Update cannot be reliably rejected under a documented and verified mechanism, report that no supported solution is established and return to the owner/Technical Lead for a decision on a material privilege boundary or other architecture. Do not infer acceptance or proceed to source implementation.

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

**Research refinement complete; implementation is not ready. `RUNTIME_VERIFICATION_REQUIRED — STOP BEFORE SOURCE IMPLEMENTATION`.** The current repository does not show a canonical server-side writer setting or a deployment caller that binds the renderer's separate GUID input to one. The proposed setting name, metadata, renderer wiring, live drift comparisons, and rotation procedure remain unapproved. The existing Candidate Core resolver pattern can support a server-side exact-value check without taking the identity from a browser, but its runtime permissions and configuration state have not been verified.

No supported same-identity mechanism has been established to reject a native terminal Update from the configured writer while allowing that same writer's nested completion write. Custom API execute privilege, current table/field privileges, and documented context properties do not provide that distinction; the composite `ParentContext`/`SharedVariables` hypothesis is not accepted as a security guarantee. A distinct write identity/privilege boundary would change the existing identity contract and is outside this authorization. Well-formed raw provider JSON is also not cryptographic Graph provenance.

Before any source implementation, the owner/Technical Lead must decide whether to approve the exact canonical configuration contract and its live comparisons, and how to satisfy the terminal-write boundary while preserving the approved single BSO and existing writer—or explicitly approve a material identity/privilege architecture change. Until then, preserve `IsOperational=false`, disabled booking/availability, and Manual Scheduling. No deployment, registration, authentication, Graph request, role change, source implementation, commit to main, or tenant operation was performed.
