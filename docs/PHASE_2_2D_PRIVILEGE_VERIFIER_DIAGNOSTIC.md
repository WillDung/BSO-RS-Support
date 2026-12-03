# Phase 2.2D — BSO privilege verifier rejection (offline diagnostic)

**Status:** source-based diagnosis only; the live rejection's cause is unknown.
**Baseline:** latest `main` observed at `58d10c0d0c5109679bae8b5f9eb9e6faf6e8beba` (2026-12-03). The task branch's initial commit `3865ca0ab385a7e32341bb2eae5eea777bb8fcb0` has that baseline as its parent.
**Scope:** this report changes no verifier, role, fixture, existing document, or tenant resource.

## What is known

The [2026-12-02 Current State follow-up](CURRENT_STATE.md#phase-22d-owner-authorized-live-follow-up-2026-12-02-1414-1416-utc) records an authenticated BSO-scoped `VerifySyntheticIsolation` call returning HTTP 400 `SYNTHETIC_CALLER_PRIVILEGES_REJECTED`. The response does not identify which privilege predicate failed. No Candidate lifecycle action was sent, and the authorized BSO synthetic Candidate remains absent. This report does not establish a root cause or authorize bypassing the guard, changing roles, or repeating a live call.

The verifier and canonical role XML are source snapshots, not evidence of effective live access. In particular, a role's grants do not reveal additional effective grants from the caller's teams or other assignments.

## Source predicate and error mapping

`RequireApiCallerPrivileges` in [`SyntheticIsolation.cs`](../solutions/CandidateCore/SyntheticIsolation.cs#L521-L560) builds a required-read set from `Tables`, excluding Operation Receipt, then builds an explicit denylist. It looks up these names in the `privilege` catalog and calls `RetrieveUserSetOfPrivilegesByNamesRequest` with the configured `ActorId`. The source comment notes that this effective-privilege message includes team-derived grants.

| Predicate in source | What causes `SYNTHETIC_CALLER_PRIVILEGES_REJECTED` | What the canonical BSO role says |
|---|---|---|
| Required reads are present in the returned effective grants | Any missing required read | All eight required reads below are in the role XML. |
| Four business-table reads have `PrivilegeDepth.Basic` | A returned `prvReados_sr_cand`, `prvReados_sr_call`, `prvReados_sr_csh`, or `prvReados_sr_intv` has any other depth | All four are `Basic` in the role XML. |
| Response is understood and only contains catalogued privilege IDs | `RolePrivileges` is null, or any returned `PrivilegeId` is absent from the queried catalog map | Role XML cannot determine whether the live response is null or contains an unmapped ID. |
| No returned effective privilege overlaps the denylist | Any effective privilege name in the denylist, whether from the BSO role or another source | No entry in the canonical BSO role map overlaps the source denylist. The role XML cannot establish the effective live result. |

The eight required read privileges are:

| Table | Required privilege | Canonical BSO depth |
|---|---|---|
| Candidate | `prvReados_sr_cand` | Basic |
| Call Log | `prvReados_sr_call` | Basic |
| Candidate Status History | `prvReados_sr_csh` | Basic |
| Interview Schedule | `prvReados_sr_intv` | Basic |
| Position | `prvReados_sr_pos` | Global |
| Candidate Source | `prvReados_sr_csrc` | Global |
| TA | `prvReados_sr_ta` | Global |
| Location | `prvReados_sr_loc` | Global |

All eight names are required, but the code imposes a Basic-depth condition only on the first four. It does not impose a depth condition on Position, Candidate Source, TA, or Location reads. `prvReados_sr_oprc` is explicitly denied; it is not one of the required reads.

The denylist comprises `prvBypassCustomPlugins`, `prvBypassCustomBusinessLogic`, `prvActOnBehalfOfAnotherUser`, `prvImportCustomization`, `prvPublishCustomization`, `prvReados_sr_oprc`, and the five privileges `prv{Create|Write|Delete|Assign|Share}{table}` for every protected table and each of these metadata/control tables: `Role`, `Team`, `User`, `SystemUser`, `BusinessUnit`, `EnvironmentVariableDefinition`, `EnvironmentVariableValue`, `PluginPackage`, `PluginAssembly`, `PluginType`, `SdkMessageProcessingStep`, `CustomAPI`, `CustomAPIRequestParameter`, `CustomAPIResponseProperty`, `Privilege`, `Organization`, `Workflow`, `WebResource`, `SdkMessage`, `SdkMessageProcessingStepImage`, and `Solution`. Use the exact names assembled in source: a privilege outside that set is not made a rejection cause merely because it sounds elevated. For example, the canonical role's Append/Append To entries are not in this verifier denylist.

Catalog preconditions have a different error: too many catalog rows, invalid/empty catalog entries, missing required names, or missing mandatory bypass/impersonation catalog names produce `SYNTHETIC_PRIVILEGE_METADATA_MISSING` before the effective-grant predicates. The verifier's explicit rejection branch checks a null `RolePrivileges` collection and unknown privilege IDs; this report does not infer handling for other malformed SDK object shapes.

The catalog precondition requires all eight required reads and the three named bypass/impersonation privileges, but it does not require every generated denylist name to be returned by the catalog query. The effective request is built from names actually returned by that query. Therefore, distinguish an absent catalog row for another denylist name from a verified effective absence or grant; do not claim the verifier rejected solely because such an optional denylist row was missing.

## Canonical role comparison and test evidence

The canonical [`BSO-RS Support - BSO.xml`](../solutions/Roles/BSO-RS%20Support%20-%20BSO.xml) contains 60 entries; the existing [role-map test](../tests/BsoRsCandidatePackageUpdater.Tests.ps1#L85-L101) asserts the 60-entry baseline and absence of Candidate Create/Write. Comparing that XML with the actual `Tables`, depth check, and denylist in source finds:

- all eight required read privileges are present;
- the four depth-constrained protected reads are Basic;
- Operation Receipt Read is absent from the role and is explicitly denylisted; and
- no canonical role entry is named in the verifier denylist.

That is **no identified mismatch between the checked-in role map and these verifier predicates**. It does not show that live role data matches the XML, that the verifier queried the expected catalog, or what privileges are effective for the configured caller.

The canonical role also contains `prvCreateSharePointData` and `prvWriteSharePointData`. Those names are not in this verifier's assembled denylist, so they do not explain this specific rejection under the inspected predicate. This narrow diagnosis is not a finding that those separate grants are required or otherwise approved.

The focused [synthetic-isolation SDK tests](../tests/CandidateCoreSdk/SyntheticIsolation.Tests.cs#L82-L95) cover missing metadata, extra Create/Write/read and unknown privileges, and bypass. The scoped proof tests also reject a team-supplied bypass privilege and a Global business-read depth ([test cases](../tests/CandidateCoreSdk/SyntheticIsolation.Tests.cs#L418-L449)); the harness binds the effective-privilege request to the configured actor and can model a team-derived grant ([harness](../tests/CandidateCoreSdk/SyntheticIsolation.Tests.cs#L1318-L1334)). These are in-memory cases, not a read of the target caller's live grants. The checked-in harness does not establish which effective grant caused the 2026-12-02 rejection.

## Proposed future evidence procedure — requires separate authorization

This is a proposal only. No step below was run for this report. Obtain an explicit, time-bounded authorization for a **read-only, exact-target, BSO-context privilege evidence collection** before any operator activity. Do not use PAC authentication, elevate or impersonate the BSO, change role assignments, or dispatch a lifecycle operation as part of the minimum procedure.

1. **Confirm scope before connecting.** The owner/operator records authorization for the exact target and the intended BSO session, confirms that the operator can make only the bounded read-only requests below, and defines where the evidence may be retained. If the target, actor context, or read-only capability cannot be established, stop.
2. **Capture the effective response, not an inferred role list.** In that authorized BSO context, read the `privilege` catalog for only the exact required and denied names assembled by the source, then request effective privileges for the configured verifier actor using that name set. Preserve each returned privilege's mapped name and depth, the requested names that were absent, whether the collection was null, and whether any returned ID could not be mapped from the catalog. Omit user/team identifiers, tenant/environment identifiers, tokens, unrelated grants, and business data from the report; retain raw sensitive evidence only if the owner explicitly approves a protected location.
3. **Compare mechanically to the source predicates.** Identify missing required names; non-Basic depth for the four constrained reads; null or unmapped response entries; and exact denylist overlaps. Distinguish an effective grant from its possible source: the effective response can include team-derived grants, while a role XML comparison alone cannot attribute a live grant to a role, team, or direct assignment.
4. **Reconcile only with separately authorized read-only evidence.** If the owner needs attribution, obtain separate approval for read-only inspection of relevant direct/team role maps and memberships, then compare those maps with the canonical XML. Do not infer the source of a grant from the effective response alone. Do not add, remove, or alter any assignment.
5. **Stop and report.** Return only the smallest predicate category supported by the evidence, the source/map comparison, evidence time and limitations. Do not repeat the verifier or invoke a business operation to test a suspected cause.

**Expected outcomes:** (a) all required reads present, constrained reads Basic, response non-null and completely mapped, and no denylist overlap among catalogued/requested names—this would not reproduce the source predicates for the captured response, but would not prove the historical rejection's cause; (b) one or more exact predicate failures—report only the observed category and, if separately evidenced, its grant source; or (c) incomplete, contradictory, unauthorized, or unmappable evidence—including inability to account for relevant catalog names—classify as inconclusive and stop. A role-map mismatch is a source discrepancy; an otherwise matching role map with an effective denylist overlap is an effective-live-grant observation, not proof of where it originated.

**Stop conditions:** authorization or target ambiguity; identity mismatch; a read that would require elevated access or a role change; unexpected write-capable operation; inability to map effective IDs; partial/truncated/inconsistent reads; any request to inspect business rows, repeat the verifier, change access, or run a lifecycle action. Preserve fail-closed behavior and escalate rather than improvise.

**Owner decisions still required:** approve or decline this future read-only evidence procedure and its retention location; decide whether separately authorized attribution of direct/team grants is needed; and decide separately whether any later role correction or verifier change should be proposed. No such decision or change is implied by this report.

## Offline validation and limits

The offline source comparison confirmed 60 canonical BSO role entries, all eight required reads, Basic depth for the four constrained reads, and no overlap with the source-built denylist. The report's relative file and line links resolved, and `git diff --check` passed.

The existing offline verifier harness command is `dotnet run --project tests/CandidateCoreSdk/CandidateCoreSdk.Tests.csproj` from the repository root. It was attempted but did not run in this environment: the selected .NET SDK 11.0.100 failed during package build with `NU5017` (“Cannot create a package that has no dependencies nor content”). Retrying from a temporary directory selecting installed .NET SDK 8.0.428 stopped because `mono` is not installed. No SDK assertion pass is claimed. If run in a compatible environment, the harness exercises Candidate Core against in-memory SDK fixtures; it still cannot establish live privileges, roles, team memberships, target identity, or the cause of the recorded HTTP 400. No tenant, PAC, Dataverse, Graph, provider, or business-data operation was performed.
