# P0 Check Calendar B1 — Canonical Result Writer

**Status:** B1 source and synthetic-test changes are local and offline only. This does not establish a deployed setting, effective AVQ configuration-read permission, runtime acceptance, Graph authenticity, or full security. B2 trusted-completion research remains a mandatory blocker.

## Authorized scope and preflight

Owner approval on 2026-12-03 split Option B into B1 exact writer implementation and B2 trusted completion research. This report is separate from [Current State](CURRENT_STATE.md) to avoid overlapping its concurrent update.

The requested outcome was a local source change binding accepted Check Calendar results to one canonical, server-controlled writer setting, with no tenant or deployment operation. At inspection, the provider was fail-closed (`IsOperational=false`); availability and booking were disabled, and Manual Scheduling was the existing separate path. The relevant code is Candidate Core's availability provider and its controlled environment-configuration reader, plus AVQ's renderer, API, table guard, registration/configuration contracts, and SDK fixtures.

The source-name collision search found no existing `os_sr_avq_rwid` or `rwid` use. The name is recorded conditionally in the abbreviated dictionary and configuration contract; it does not assert that a Dataverse definition or value exists. The starting branch was `copilot/check-calendar-b1-implement-canonical-exact-result`, at `5cd25ef982d38416eea4bbe97cbe4cf1ce970038`; the stated main baseline is `58d10c0d0c5109679bae8b5f9eb9e6faf6e8beba`.

## Implemented source and test scope

- Added the local `os_sr_avq_rwid` environment-variable definition without a default/current value.
- Candidate Core uses its existing controlled SYSTEM configuration-read pattern with fixed, bounded projections. It rejects missing, duplicate or inactive definitions/values, missing current values (including default-only configuration), malformed/noncanonical/empty values, requester-equal writers, and read faults without fallback. `StartOrRead` and `Query` both require `modifiedby` to equal the currently configured non-requester system user while retaining the existing origin, on-behalf, freshness, correlation, status, and version checks.
- AVQ's renderer now reads the writer only from the canonical environment setting; the separately supplied writer-GUID argument is removed. API and table-guard executions compare their rendered writer with the current setting through the existing Calling User service and reject read denial or drift. No SYSTEM read, privilege grant, execution-identity change, or registration/deployment operation was introduced.
- Synthetic tests cover exact/wrong/requester writer identity, configuration absence/duplication/inactive/malformed/default-only cases, read faults, drift and rotation, and the disabled-provider boundary. The local contracts document the eight settings and the single writer input.

`IsOperational` remains false. No booking path was enabled, and Manual Scheduling was not changed. The source change binds a configured identity; it does not prove that the configured identity is trustworthy or that a native Update was performed through the completion API.

## Dependencies, risks, and open blockers

- **Unresolved runtime dependency:** the AVQ Calling User's permission to read the environment-variable definition and current value has not been verified. This path deliberately uses no SYSTEM service or privilege expansion. A read denial rejects the request.
- **Unresolved deployment wiring:** no authoritative deployment caller, setting value, or rendered registration configuration has been verified. No default, tenant GUID, environment value, or deployment claim is included.
- **Mandatory B2 blocker:** trusted completion provenance and native Update authorization remain unresolved and unchanged by this B1 work. Graph response authenticity is not established.
- **Rotation/partial rollout:** a configured-writer/current-value mismatch rejects. After rotation, results written by the old writer reject; only results freshly written by the newly configured writer can pass. Do not reuse old queries or evidence. Any future rollout/rollback must keep availability disabled, render all registration configuration from the one canonical value, verify that it matches the active current value, and reject partial/mismatched state. Rollback of this offline change is a source revert; any deployed rollback would require separate authorization and must not restore a mismatched writer/configuration pair.
- **Platform limits:** no PAC, tenant authentication, Dataverse read/write, provisioning, registration, deployment, role change, real Graph call, or Flow/Console modification was performed.

## Validation and baseline results

The SDK test projects compiled after the production assemblies were built:

```text
dotnet build tests/CandidateCoreSdk/CandidateCoreSdk.Tests.csproj --no-restore -p:BuildProjectReferences=false
  Build succeeded; 0 warnings, 0 errors.

dotnet build tests/AvailabilityQuerySdk/AvailabilityQuerySdk.Tests.csproj --no-restore -p:BuildProjectReferences=false
  Build succeeded; 0 warnings, 0 errors.
```

The synthetic SDK executables were not run on this Linux host: `dotnet run` attempts for both harnesses report `NETSDK1243` because they target .NET Framework and there is no supported Windows runner/runtime here. No claim is made that their assertions passed.

Other checks:

- The production assembly targets compiled, but the project's package step failed with `NU5017` (Candidate Core package has no dependencies/content) and `NU5128` (AVQ net462 package/reference mismatch). These same package errors were present in the pre-edit baseline.
- `pwsh -NoProfile -File tests/AvailabilityQuery.Tests.ps1` still stops at its pre-existing first assertion distinguishing the installed handoff from incomplete runtime acceptance; that assertion was already failing in the baseline.
- PowerShell parser validation passed. The edited JSON contracts and environment-variable XML parsed successfully. `git diff --check` passed.
- GitHub Actions run `47034165209` remains in progress on the initial branch commit; the job log endpoint returned HTTP 404, so no CI failure or result was established.

## Final status

This is an incomplete B1 offline source subset because effective AVQ caller read permission and deployment input wiring remain unknown. Keep availability and booking disabled. B2 and the listed runtime/deployment dependencies must be resolved separately before any live-readiness claim.
