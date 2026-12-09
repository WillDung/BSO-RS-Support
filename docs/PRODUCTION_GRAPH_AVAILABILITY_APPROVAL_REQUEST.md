# Production Graph Availability — bounded release approval request

**Prepared:** 2026-12-09

**Source baseline:** `3ddfd28b369fc00ef544e18e0be65af0cb484620`
**Status:** Core 1.0.20 implementation and offline package are ready; Production
execution is **blocked** by the missing fresh security fingerprint, incomplete
target-bound manifests, unresolved registered plug-in type difference, and
unverified Graph connection identity/credential usability. Scheduling UI 2.4
remains frozen.

## What this approval covers

The approved provider choice remains Microsoft Graph `getSchedule`; this request does
not ask to repeat that decision. It asks for one bounded Production release sequence
for the existing Candidate Core / Availability Query / `os_sr_avchk` components and
one controlled, read-only calendar test. It excludes any UI publication or change,
booking/event creation, invitations, Candidate or Interview Schedule writes, security
or role changes, new permissions, new infrastructure, new connections, and
`PublishAll`.

The target is VN LMV IT — Production. The user supplied the exact target and
`pac org who` matched its URL, Environment ID, and Organization ID. A read-only
Dataverse query independently matched the Organization ID and the
`os_sr_bso_rs_support` Solution, version `1.0.0.4`. No Production mutation,
package dispatch, Flow update/activation, Graph call, or business-data write was
made.

The fresh Solution membership count is 106 and its fingerprint is
`0a567003617988905efa88bce6601c26818aa90c73bafffe0130026e3fa88f44`. The complete
security fingerprint was not refreshed in this continuation. The latest recorded
fingerprint is
`9a2f749560123b0297c51f80e0890df1f591736a3e3778d39e9344d7308f240e` from the
2026-12-07 guarded Production Preflight. The managed read-only query surface does
not expose the role ETags included in the existing updater's canonical fingerprint,
and this PowerShell session lacks the protected baseline input required by that
updater. Do not treat the earlier fingerprint as current or mark either package
manifest deployment-ready.

## Verified offline release inputs

The package files below were re-hashed locally without rebuilding. These are candidate
artifacts, not target-bound manifests or deployment authorization.

| Component | Candidate package / assembly | Package SHA-256 | Embedded DLL SHA-256 |
|---|---|---|---|
| Candidate Core | `os_sr_cact_pkg` 1.0.20 / `os_sr_cact` 1.0.20.0 | `ac11f34f2c4f3e1eca1490188c9d12d82795dc110766a96b9d0e03ccae4dacb5` | `f27afc36fb34f7f297258ebb6cb8bd7d41af6c6dda784b646a4a40c28a436043` |
| Availability Query | `os_sr_avqg_pkg` 1.0.4 / `os_sr_avqg` 1.0.4.0 | `f761fa8f70c1e790c1d1408c26cc38b092182063d0450411d449fa965e6325b9` | `33166dc091e587d971314fa38f6543c9f5283b061e9d570f3479ff4564448ca5` |

Core 1.0.20 was rebuilt from the committed source using the installed .NET SDK
8.0.428. The package is unsigned, has no NuGet dependencies, and embeds five
`IPlugin` types: `ApplyCandidateAction`, `ObservedRound1V2`,
`ProtectCandidateCore`, `SyntheticIsolationGuard`, and
`SyntheticIsolationReadGuard`. The current Production Core 1.0.16 assembly has
only four registered types: `ApplyCandidateAction`, `ProtectCandidateCore`,
`SyntheticIsolationGuard`, and `SyntheticIsolationReadGuard`. `ObservedRound1V2`
is not currently registered. The existing package updater Plan must reconcile this
difference before any dispatch; no API registration change is approved here.
The Release rebuild with SDK 8.0.428 completed with zero warnings and errors.
Offline validation passed: Candidate Core SDK reported 972 assertions, the
synthetic isolation fixture reported 465 assertions, and
`NormalCreateRelease.Tests.ps1` passed 20 checks. These offline results do not
prove Production deployment or Graph runtime behavior.

Verified installed rollback bytes remain available outside the repository:

| Component | Installed rollback | Package SHA-256 | Embedded DLL SHA-256 |
|---|---|---|---|
| Candidate Core | `os_sr_cact_pkg` 1.0.16 | `5067a2292132d64190749371db89e494c46ffcb59cfbf6fa97303f228c80521e` | `626c80b0c8d730dfd4ea47e7f39646b2308ff12ed79327733f8317efe060fa6b` |
| Availability Query | `os_sr_avqg_pkg` 1.0.3 | `5b7a8b79e2331f766ffc9f6c49d0bdc29001803c04ae404e8d32c952dad6ebec` | `4916cb13e52cc98c5f9fa87dd3206852586cf32fe1c0ac45d22da95e68bdf8fa` |

The installed versions and package-byte provenance above come from the recorded
2026-12-08 read-only Production inspection. Reconfirm them in the fresh preflight.
Neither package has a complete target-bound release manifest because the full
security fingerprint is not refreshed and the Core package's exact registered
plug-in type set has not passed the existing updater Plan.

## Provider and trust boundary

- The existing connection reference is `new_sharedwebcontents_8b646`, connector HTTP
  with Microsoft Entra ID. Its last recorded metadata state was Connected, with
  authentication-expiration metadata dated 2026-12-01. That does not establish a
  currently usable credential or the effective Graph identity. The connection
  owner must open Power Apps > Solutions > `os_sr_bso_rs_support` > Connection
  references > `new_sharedwebcontents_8b646`, inspect the linked existing
  connection's effective identity and current authentication status, and
  reauthenticate it in place only if required. Do not create a connection or grant
  permissions.
- The last Production definition read found `os_sr_avchk` Draft/Draft and OFF. Its
  Graph action is definition-level mapped to
  `os_sr_avq_complete.ProviderResponse`; this is not runtime handoff evidence.
- Production requested 30-minute availability coverage. The reviewed local Flow
  source requests 15 minutes and forwards the unmodified Graph response. The
  last sanitized comparison found eight changed definition leaves across the
  Graph interval and duration-validation constraints. Review those exact candidate
  fields against a fresh Production pre-image; do not treat this as an interval-only
  change or overwrite any additional drift.
- The schema-v2 adapter consumes exact Graph `scheduleItems` boundaries. The Flow
  must pass them through unchanged; it must not round them to 15-minute boundaries.
- Core 1.0.20 adds an explicit provider control to the existing NORMAL authorization
  configuration. Legacy v2 configuration remains provider-off; strict v3 requires
  an explicit `providerOperational` value and a distinct `resultWriterUserId`.
  NORMAL requests fail before AVQ creation while the provider is off. When
  operational, Core accepts terminal evidence only when the direct `modifiedby`
  identity equals the configured writer, in addition to the existing requester,
  chronology, row-version, freshness, and anti-impersonation checks. Keep the flag
  off by default; changing it is separate from package deployment and Flow
  activation and requires the explicit conditional approval below. Manual
  scheduling is preserved; automatic booking remains disabled.
- Identify and validate already-approved synthetic TA/Room references before the live
  test; stop if none are approved. Do not invent mailbox identities.

## Conditional execution sequence

Execution is authorized only for the already-confirmed target, within a bounded
window, after separate approval of the scopes below and passing current evidence
gates.

1. **Target and read-only preflight.** The user-confirmed Production URL and active
   PAC target were matched in this continuation. Refresh the complete security
   fingerprint and verify
   installed Core/AVQ versions, exact rollback package bytes, handler/guard
   registrations and current Flow state. Capture the precise existing Graph
   connection reference without exposing account identifiers. Reconcile the
   candidate's five `IPlugin` types against the four currently registered Production
   types. Generate version-specific manifests only from these observations. Run the
   existing package updater's `Plan` and read-only `Preflight`; do not dispatch
   unless every identity, topology, security, package and rollback gate passes.
2. **Package deployment.** Under the same approved target and window, use only the
   existing package updater and its exact Core 1.0.20 / AVQ 1.0.4 target-bound
   manifests. Apply each package once, in the order required by the verified updater
   plan. Reconcile package/assembly versions, handler identity, registrations,
   Solution membership, security fingerprints and rollback readiness before
   continuing. Stop without retry on any ambiguous result.
3. **Flow update while OFF.** Capture a recoverable full `clientdata` pre-image and
   a fresh opaque ETag from the exact Workflow row. Compare the entire definition
   with the approved candidate using duplicate-key rejection. If the reviewed
   differences remain the only differences, issue one conditional PATCH containing
   only `clientdata`, using that exact ETag; never use `If-Match: *`, redirects,
   automatic retries, Save As, or a whole-Solution import. Verify the complete
   definition and Flow identity, installation identity, owner, OFF state, Solution
   membership, connection bindings and privacy settings after the update. A rollback
   is a separate conditional write of the captured pre-image with a newly fetched
   ETag.
4. **Connection and one controlled runtime test.** The authorized connection owner
   opens Power Apps > Solutions > `os_sr_bso_rs_support` > Connection references >
   `new_sharedwebcontents_8b646`, then verifies the linked existing connection is
   bound to the approved Microsoft 365 identity and currently authenticated;
   reauthenticate that same connection only if required. Verify the requester's
   and configured result writer's effective identities remain distinct and that
   exact writer/guard configuration is intact.
   Only then, if separately approved, temporarily activate `os_sr_avchk` for one
   synthetic read-only TA/Room availability query and restore it OFF immediately
   after readback. Verify the trusted API returns `Applied`, exact `scheduleItems`
   timestamps, 32 complete 15-minute coverage intervals per requested calendar,
   correct Busy/Free details, and fail-closed behavior. This test may create and
   terminally update an `os_sr_avq` request row; that Dataverse write is explicitly
   part of the approval request. Graph event creation, invitations, Candidate writes,
   schedule writes and booking are excluded.
5. **NORMAL availability gate.** Keep `providerOperational` false through package
   deployment and Flow preparation. Core 1.0.20 provides the explicit v3 control
   and exact configured-writer validation, but package deployment or Flow activation
   alone does not enable the provider. Setting `os_sr_ncrcfg` to true for the
   controlled test is a conditional Production write requiring explicit scope; on
   any failure restore provider-off. Leave it enabled after a successful test only
   if Production enablement is explicitly included in the same approval. Automatic
   external booking remains disabled.

At every stage, a failed identity check, unexpected definition drift, missing
synthetic mailbox, failed trust/configuration readback, unsupported timestamp shape,
timeout, lost response, ETag failure, or ambiguous state is a STOP. Reconcile only
with separately permitted read-only reads; never replay a write blindly.

## Approval requested

After the missing target-bound manifests and updater gates pass, provide the
deployment authorization below. The target URL has already been confirmed; do not
repeat that confirmation.

```text
Approved operator:
Exclusive start and end (GMT+7):

[ ] One package update to Core 1.0.20, package SHA-256 ac11f34f2c4f3e1eca1490188c9d12d82795dc110766a96b9d0e03ccae4dacb5
[ ] One package update to AVQ 1.0.4, package SHA-256 f761fa8f70c1e790c1d1408c26cc38b092182063d0450411d449fa965e6325b9
[ ] One OFF-state, exact-ETag, clientdata-only update of os_sr_avchk to the reviewed 15-minute definition
[ ] One temporary os_sr_avchk activation/deactivation for one synthetic read-only availability test
[ ] Temporarily set os_sr_ncrcfg providerOperational=true for one approved read-only test; restore provider-off on failure
[ ] Leave providerOperational=true after a successful test (explicit Production enablement)
[ ] Conditional package rollback to the verified Core 1.0.16 / AVQ 1.0.3 artifacts if independently required
[ ] Conditional Flow rollback to the captured pre-image if independently required
[ ] Conditional provider configuration rollback to provider-off

Explicit exclusions acknowledged:
No UI 2.4 change, new permission/infrastructure/connection, role/security change,
booking/event/invitation, Candidate or Interview Schedule write, PublishAll, or
automatic retry.
```

Approval does not waive the fresh target-bound manifests, current updater Plan and
Preflight, exact ETags, verified pre-image, approved synthetic mailboxes, or stop
conditions. If any gate fails, no Apply or Flow activation is permitted.
