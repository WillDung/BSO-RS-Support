# Production Graph Availability — release gate and approval request

**Prepared:** 2026-12-09

**Qualification baseline:** `2a5af17d31b36b2bafaad7d4ab8cee1ecb61a497` plus
the availability-only source changes pinned in the variant manifest.
**Status:** Scheduling UI 2.4 remains frozen. Core 1.0.20 V1-compatible Plan and
read-only Production Preflight passed, but the Core provider remains OFF because no
eligible distinct result writer was verified. The AVQ availability-only 1.0.4
variant passed offline Plan and read-only Production Preflight. Production
deployment and runtime testing are **not authorized or ready for execution**.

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

The current Solution membership count is 106 and its fingerprint is
`0a567003617988905efa88bce6601c26818aa90c73bafffe0130026e3fa88f44`. The complete
and the fresh security fingerprint is
`9a2f749560123b0297c51f80e0890df1f591736a3e3778d39e9344d7308f240e`. The
Core 1.0.20 and AVQ 1.0.4 manifests record these target-bound baselines. AVQ's
offline Plan made zero network requests, dispatches, retries, or journal writes.
Its read-only Production Preflight made 38 Dataverse requests and verified the
installed package topology, registrations, API handler, Solution membership,
security fingerprint, unassigned Availability Integration role, and Flow-off
state. The new variant returned `PROD_AVQ_PACKAGE_PREFLIGHT_READY_NOT_DISPATCHED`;
the earlier standard candidate remains blocked by its extra plugin type. No package
dispatch or other Production write occurred.

## Verified offline release inputs

The Core artifact was preserved without rebuilding; AVQ was rebuilt for the requested
variant. These are candidate artifacts, not deployment authorization.

| Component | Candidate package / assembly | Package SHA-256 | Embedded DLL SHA-256 |
|---|---|---|---|
| Candidate Core | `os_sr_cact_pkg` 1.0.20 / `os_sr_cact` 1.0.20.0 | `232b0cb40fd991ac68ab138594a36599a60329033ba52bfd71f96c78ff5d0fca` | `9813cf198e378ebb94f78b479b691e6d9ee3f38ccf32cf84d98226472b87b536` |
| Availability Query, availability-only | `os_sr_avqg_pkg` 1.0.4 / `os_sr_avqg` 1.0.4.0 | `51dce316a893dddba9995474fc4838a1d192fac1a08923e2d2fa696bd1b6d950` | `68b153aa84fe73763616ac52406eb68b75c02cbaec89a02cc3f527ab18c9e411` |

Core 1.0.20 is the preserved V1-compatible package artifact from source commit
`7f84116df9c949e8dfcde6a31ed8b99a0b45e55d`; it is unsigned, has no NuGet
dependencies, and contains exactly the four registered Production plugin types.
The standard assembly's additional `ObservedRound1V2` type is excluded from this
package. Its Plan returned `PACKAGE_UPDATE_PLAN_READY_NOT_DISPATCHED`, and its
read-only Preflight returned
`PROD_ASSEMBLY_PATCH_PREFLIGHT_READY_NOT_DISPATCHED`. See the
[Core 1.0.20 manifest](CANDIDATE_CORE_1.0.20_RELEASE_MANIFEST.json). These results
do not authorize deployment or prove Graph runtime behavior.

The availability-only candidate contains exactly the two installed plugin types.
The standard build still contains the disabled, unregistered booking plugin and
must not be substituted. The [variant manifest](AVQ_1.0.4_AVAILABILITY_ONLY_RELEASE_MANIFEST.json)
records `AVQ_PACKAGE_UPDATE_PLAN_READY_NOT_DISPATCHED` and the read-only passing
Preflight; the [original manifest](AVQ_1.0.4_RELEASE_MANIFEST.json) preserves the
standard candidate's blocked evidence.

Verified installed rollback bytes remain available outside the repository:

| Component | Installed rollback | Package SHA-256 | Embedded DLL SHA-256 |
|---|---|---|---|
| Candidate Core | `os_sr_cact_pkg` 1.0.16 | `5067a2292132d64190749371db89e494c46ffcb59cfbf6fa97303f228c80521e` | `626c80b0c8d730dfd4ea47e7f39646b2308ff12ed79327733f8317efe060fa6b` |
| Availability Query | `os_sr_avqg_pkg` 1.0.3 | `5b7a8b79e2331f766ffc9f6c49d0bdc29001803c04ae404e8d32c952dad6ebec` | `4916cb13e52cc98c5f9fa87dd3206852586cf32fe1c0ac45d22da95e68bdf8fa` |

The installed versions and package-byte provenance above come from the recorded
read-only Production inspection. No package was dispatched. Passing Preflight
qualifies these bytes only; it is not authorization or runtime acceptance.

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
  activation and requires a separate conditional approval after trusted writer
  qualification. Manual scheduling is preserved; automatic booking remains disabled.
- The result-writer qualification found no eligible existing Dataverse writer
  distinct from both authorized BSO actors. The Graph reader and Dataverse
  connection resolve to the same BSO actor; the exact Availability Integration
  role has zero assigned users and teams. Other existing connector identities are
  elevated administrators, not verified least-privilege alternatives. No strict
  v3 configuration was created; `providerOperational` remains false. Do not
  substitute an actor or elevated administrator.
- Identify and validate already-approved synthetic TA/Room references before the live
  test; stop if none are approved. Do not invent mailbox identities.

## Two-BSO result handoff decision

**Finding, not an approved architecture:** no secure supported handoff using only
the currently verified two BSO identities and existing rights has been established.
The Flow's Dataverse connection resolves to a BSO actor, while
`os_sr_avq_complete` accepts a caller-supplied `ProviderResponse`. That actor could
invoke the operation with fabricated Graph-shaped JSON if its effective privileges
allow it; validation, timestamps, ETags, correlation and a parent execution context
do not prove Graph supplied those bytes. The Core v3 distinct-writer check and AVQ
guard must not simply be removed. The existing Integration role is unassigned;
other observed connector identities are elevated administrators, not acceptable
substitutes. Connection metadata is not proof of a usable credential or effective
runtime identity.

**Minimum decision if no already-entitled independent writer can be verified:**
authorize a least-privilege, non-admin principal distinct from both BSOs, bound to
the existing Flow's Dataverse connection, with the existing narrowly scoped
Availability Integration privileges and permission to execute the guarded API.
Reuse an existing eligible principal if one exists; otherwise a new principal and
role assignment are necessary for the current identity-based design. The owner and
security administrator must approve any connection rebinding, role assignment or
new identity separately. Verify actual effective privileges and binding, confirm
neither BSO can use its credential or directly submit terminal results as that
principal, and verify Graph connection permissions independently. Keep v3
provider-off until direct-writer, no-on-behalf, requester ownership, role/scope,
correlation, fresh server UTC deadlines, row version and terminal readback checks
pass. This is a decision request, not a claim that the principal or permissions
already exist. The controlled test also needs separate authorization for its AVQ
row writes.

**Alternative requiring a separate design and prerequisites:** a server-controlled
component could obtain its own Graph token, call `getSchedule` itself, validate
the response internally, and commit only server-produced, request-bound results;
the public API must not accept user-supplied provider bytes. This would require a
reviewed Core/AVQ trust contract, scope/authorization and replay/expiry checks,
least-privilege Graph access, and a protected token acquisition mechanism. Microsoft
documents [external web access from plug-ins](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/access-web-services)
and [managed identity setup](https://learn.microsoft.com/en-us/power-platform/admin/set-up-managed-identity),
but the documented managed-identity route requires signed plug-in setup, federation,
identity configuration and resource grants. None is established here; it cannot
be presented as an existing-rights solution. Plug-in impersonation alone also
does not attest the origin of caller-supplied JSON. No alternative is approved,
implemented or verified.

## Conditional execution sequence

The following is a proposed sequence only; this document does not authorize
execution. Any later execution must use the already-confirmed target, a bounded
window, separate approval of the requested scopes, and passing current evidence
gates.

1. **Resolve release blockers.** Preserve the qualified AVQ availability-only bytes
   and identify an already-existing eligible
   result writer distinct from both BSO actors, with verified least-privilege
   binding; do not create an account, grant permissions, or use an elevated
   administrator. If either blocker remains, stop before deployment or provider
   activation.
2. **Package deployment after fresh passing gates and separate approval.** The Core
   1.0.20 V1-compatible artifact is already qualified and must not be rebuilt.
   Apply each approved package once using the existing package updater and exact
   target-bound manifests and fresh passing Preflight. Reconcile package/assembly versions,
   handler identity, registrations, Solution membership, security fingerprints and
   rollback readiness before continuing. Stop without retry on any ambiguous result.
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
4. **Connection and one controlled runtime test after separate approval.** The authorized connection owner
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

## Required decision before a deployment authorization can be issued

No deployment or runtime execution approval is requested while the eligible writer
and Graph runtime authentication remain unresolved. The target URL has already been
confirmed; do not repeat that confirmation. The owner/operator must resolve these gates:

```text
[ ] Decide the independent-writer trust boundary or approve a separately reviewed alternative.
[ ] Qualify the actual writer, effective privileges, binding and Graph connection authentication.
[ ] Refresh package and rollback hashes and read-only Preflight before any separately approved Apply.
```

The current inventory found no qualifying existing writer. Any role/identity change
or alternative trust contract needs a separate owner/security decision and is outside
the current authorization. Do not substitute either BSO or an elevated administrator.

Only after these decisions and passing evidence exist should a separate deployment
approval specify the final candidate hashes, operator, exclusive window, package
scope, OFF-state conditional Flow update/rollback, exact test-only activation
scope, synthetic TA/Room inputs, provider-off restoration, and stop conditions.
That later authorization must exclude UI 2.4 changes, new permissions or
infrastructure, role/security changes, booking/events/invitations, Candidate or
Interview Schedule writes, PublishAll, and automatic retries. Approval cannot waive
fresh target-bound evidence, exact ETags, the verified pre-image, trusted writer
validation, or any fail-closed gate.
