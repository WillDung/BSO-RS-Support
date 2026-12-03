# P0 Check Calendar: result-writer and completion-provenance design

**Status: offline design only.** No Candidate Core or Availability Query source, registration, configuration, role, Flow, or tenant resource was changed. The owner approved Option B for offline research/design on 2026-12-03, not implementation. The findings below stop at **`RUNTIME_VERIFICATION_REQUIRED`**: Microsoft documents `ParentContext` limitations that prevent this review from establishing a dependable nested-Update provenance contract from documentation alone.

## Scope, baseline, and constraints

This report addresses Issue #13 on draft PR #14. The branch is `copilot/p0-check-calendar-bind-result-writer`; baseline `HEAD` is `7164df4ebf3abdd0aa9b524f8de09bef4be997d3`, based directly on `58d10c0d0c5109679bae8b5f9eb9e6faf6e8beba`. The initial-plan commit has no file changes. The worktree was clean before this document.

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
- The SDK bridge in [CalendarBridge.cs](../tests/AvailabilityQuerySdk/CalendarBridge.cs) explicitly invokes the Update guard from a test callback. That verifies local logic, not actual Dataverse `ParentContext` or `SharedVariables` behavior.

### Baseline validation observed

Commands were run against the clean baseline; they did not pass:

| Command | Observed result |
|---|---|
| `dotnet run --project tests/AvailabilityQuerySdk/AvailabilityQuerySdk.Tests.csproj -- --security` | Build stopped with `NU5128` treated as an error: the `net462` dependency group has no matching `lib/ref` assembly. Retrying with `-p:GeneratePackageOnBuild=false -p:NoPackageAnalysis=true` produced the same error. |
| `dotnet run --project tests/CandidateCoreSdk/CandidateCoreSdk.Tests.csproj -- --round1-availability` | Build stopped with `NU5017`: `CandidateCore.Package.csproj` cannot create a package with no dependencies or content. |
| `pwsh -NoLogo -NoProfile -File tests/AvailabilityQuery.Tests.ps1` | Failed its first assertion: “Installed handoff is distinguished from incomplete genuine identity/provider runtime acceptance.” |
| `git diff --check 58d10c0d0c5109679bae8b5f9eb9e6faf6e8beba..HEAD` | Passed; the baseline diff is empty. |

These are baseline/tooling outcomes, not regressions from this documentation change. No workflow failure was found for this branch at the time checked; the current Copilot run was still in progress.

## Proposed exact writer binding

### Existing authority and gap

The existing Availability Query plug-in configuration already carries the approved writer separately from the BSO requester. However, that configuration is attached to Availability Query plug-in registrations, not automatically shared with the Candidate Core Custom API main-operation plug-in. Candidate Core has no current server-side path that resolves the exact writer. Reading registration metadata dynamically from another plug-in's registration is not an established configuration contract and is not recommended as an implicit bridge.

### Smallest proposed contract — requires review

Use one server-controlled, environment-scoped text setting as the canonical source for the existing approved writer ID, and make both the Availability Query renderer and Candidate Core resolve that same setting. A possible technical name is `os_sr_avq_rwid` (proposal only; confirm against the Data Model naming dictionary before authoring metadata). This adds configuration, not an identity, table, role, Flow, or API input.

The value is a canonical, non-empty GUID in `D` format. Do not store it in browser configuration, request inputs, source code, fixtures, logs, or documentation. The renderer must stop accepting a separately hand-entered writer ID and derive the configured API/guard value from this same authoritative setting. Candidate Core must read the same active value server-side; missing or failed reads must not fall back to caller input, “any non-requester,” a compiled constant, or a remembered/cached identity.

Required fail-closed rules:

1. Require exactly one active definition and exactly one active current value; reject a missing, inactive, duplicate, empty, malformed, or non-canonical setting. Do not use a default value as an authorization fallback.
2. Reject if the resolved writer is empty or equals the configured requester. Do not disclose either ID in traces.
3. Before consuming `Available` or `NoSlots`, require `modifiedby` to be a `systemuser` whose ID exactly equals the resolved writer. Retain the existing requester owner/creator, on-behalf, freshness, reference, status, correlation, and row-version checks.
4. Ensure the API/guard configuration and Candidate Core resolver use the same setting. Any mismatch or configuration-read fault disables result consumption; it must not be interpreted as a different trusted writer.
5. Rotate the existing writer only by an explicitly approved configuration update. Re-render all plug-in configuration from the same authoritative value and reconcile it before accepting results. During drift or partial rollout, fail closed. Results written by the previous ID become untrusted; do not grandfather them or retry/rewrite them. Require a fresh query after the rotation is reconciled.

The definition name and sourcing change are proposed, not approved metadata. If the owner/Technical Lead does not approve one canonical source, do not implement a second uncoordinated writer value.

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

### Supported privilege-separation alternative — outside current approval

The documented alternative is to make the Dataverse security layer distinguish the operations: deny the existing direct writer Update access to the result columns (or the table if the columns are not eligible for field-level security), and have the completion API's nested update use a distinct restricted service identity with only the required write access. The API still validates the exact approved writer as caller/initiator and the raw response; the different execution identity is only the server-side writer. This can prevent a configured caller with no protected-column permission from fabricating results via native Update without relying on call-stack markers.

This alternative requires an additional execution identity and security-profile/privilege design and might require permission or role changes. It therefore conflicts with the current owner decision and must not be implemented or tested under this authorization. If the composite-context hypothesis is not independently established, the owner/Technical Lead must either approve this privilege-separation change or choose another material architecture; there is no documentation-backed same-identity shortcut.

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

**No application-source implementation is approved yet.** After a Technical Lead/owner review of this report and the provenance gate, a minimal offline change would be limited to:

- the single approved canonical writer configuration contract and the existing Availability Query renderer/registration contract;
- Candidate Core's server-side configuration resolver and exact `modifiedby` comparison, while preserving all current requester and evidence checks;
- the Availability Query Update guard/completion handler only if needed to enforce the reviewed provenance predicate; no Flow, Console, interval algorithm, Graph adapter, Candidate Core business workflow, or historical manifest edits;
- focused synthetic tests for missing/duplicate/malformed/mismatched writer config; requester and wrong writer; native direct Update by the configured writer; forged marker/SharedVariables-only/Depth-only attempts; on-behalf records; stale row version, correlation mismatch, replay, stale/malformed response, reference drift; and a legitimate nested completion through the actual API handler.

The positive/negative nested-context tests must ultimately be repeated against an explicitly authorized Dataverse runtime. A mock, test bridge, or source assertion is not runtime provenance proof.

Separate future runtime-verification gates, each requiring its own authorization and exact-target checks:

1. Read-only reconcile the current configuration, API and Update-guard registrations, Flow OFF state, disabled Console/booking controls, and unchanged roles. Do not authenticate to PAC or Dataverse under this current offline authorization.
2. If the design is accepted, obtain explicit authorization for the exact DEV target, package/configuration delta, recovery plan, identity, test window, and narrowly scoped synthetic AVQ writes. Preserve the existing single BSO and ResultWriter; do not create Candidate/Schedule rows.
3. With the Flow still OFF and no live Graph request, invoke the actual completion API using only a synthetic `ProviderResponse`, then independently verify that a direct native Update by the configured writer is rejected, wrong/missing context rejects, replay/stale row versions reject, and the legitimate nested completion is atomic. Do not log raw response or identity values.
4. If this path passes, separately authorize any real provider/Flow smoke and verify the actual Graph connector identity and transport. Keep Calendar disabled and Manual Scheduling intact until all existing external acceptance gates pass.
5. If platform context behavior is ambiguous, differs from documentation, or cannot meet the predicate, stop. A materially different mechanism requires a new owner/Technical Lead decision; do not infer acceptance or proceed to source implementation.

## Official Microsoft documentation reviewed

These references describe platform contracts; none proves runtime behavior for this repository's exact nested Custom API → Update sequence. Microsoft Learn retrieval was blocked by DNS in this session; the research was cross-checked against the MicrosoftDocs/powerapps-docs source snapshot `1c68cc9f33159b2b7d5a6cf75a58dca1b263dc38` on 2026-12-03.

| Topic | Official reference | Relevant contract and limitation |
|---|---|---|
| Custom APIs | [Create and use custom APIs](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/custom-api) | Custom API metadata defines the message and can specify an execute privilege and plug-in main operation. Execute authorization does not imply denial of native table Update. |
| Custom API privilege limitations | [Custom API FAQ: create a privilege](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/custom-api#q-can-i-create-a-new-privilege-for-my-custom-api) | Developers cannot create a new privilege specifically for a Custom API; its execute-privilege name must refer to an existing privilege. This is not a per-API native-Update boundary. |
| Pipeline and transactions | [Event framework](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/event-framework) | Describes synchronous PreOperation/PostOperation stages and transaction participation. Transaction participation alone does not identify which API caused a nested operation. |
| Execution context | [Understand the execution context](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/understand-the-data-context#parentcontext) | Describes `InputParameters`, `UserId`, `InitiatingUserId`, `Depth`, `ParentContext`, and `SharedVariables`. Specifically cautions against depending on `ParentContext` values for business logic because operation order is not guaranteed. |
| Caller-supplied API tag | [Optional parameters: add a shared variable](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/optional-parameters#add-a-shared-variable-to-the-plugin-execution-context) | Documents the Custom API `tag` as a value supplied by the client (“any value they wish”). It is not server-side provenance. |
| Plug-in execution identity | [Impersonate a user](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/impersonate-a-user) | Describes service creation under the calling, initiating, or SYSTEM user and the implications of impersonation. The current binding proposal introduces no elevated service or new execution identity; the separate-identity alternative is explicitly outside approval. |
| Privilege enforcement | [Data operations and access rights](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/security-access-rights) and [security roles and privileges](https://learn.microsoft.com/en-us/power-platform/admin/security-roles-privileges) | Describes table Write rights and access depth. These govern data access, not trusted provenance of one native Update versus a nested API Update by the same identity. |
| Column-level security | [Column-level security to control access](https://learn.microsoft.com/en-us/power-platform/admin/field-level-security#which-columns-can-be-secured) and [column security by using code](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/column-level-security) | Documents field-level access profiles and the need to verify column eligibility. System administrators are not constrained by column-level security; eligibility and effective rights for the exact result columns remain unverified. |
| Optimistic concurrency | [Optimistic concurrency](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/optimistic-concurrency) | Describes row-version conditional updates. Concurrency is retained to prevent stale writes, but does not establish provider-result authenticity or execution path. |

## Disposition

**`RUNTIME_VERIFICATION_REQUIRED — STOP BEFORE SOURCE IMPLEMENTATION`.** The identity-binding gap has a small, server-only configuration proposal; its exact technical name and canonical sourcing need review. The more fundamental same-writer native-Update threat has no provenance guarantee established by the reviewed documentation. The proposed composite context gate is not accepted until its exact behavior is validated on the Dataverse platform and reviewed by the Technical Lead/owner. No deployment, registration, authentication, Graph request, role change, source implementation, commit to main, or tenant operation was performed.
