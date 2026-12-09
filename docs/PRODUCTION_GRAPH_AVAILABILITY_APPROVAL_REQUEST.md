# Production Graph Availability — bounded release approval request

**Prepared:** 2026-12-09

**Source baseline:** `f35d3a99cbfcde7b07e3fa8f9aac325b95145d25`
**Status:** Approval request prepared; **not execution-ready**. Scheduling UI 2.4 remains frozen.

## What this approval covers

The approved provider choice remains Microsoft Graph `getSchedule`; this request does
not ask to repeat that decision. It asks for one bounded Production release sequence
for the existing Candidate Core / Availability Query / `os_sr_avchk` components and
one controlled, read-only calendar test. It excludes any UI publication or change,
booking/event creation, invitations, Candidate or Interview Schedule writes, security
or role changes, new permissions, new infrastructure, new connections, and
`PublishAll`.

The target is VN LMV IT — Production. The exact organization URL must be confirmed
before the required read-only Production calls. The current PAC profile resolves to
that named organization, but its URL was not available from the local profile query.
The user was unavailable to confirm the URL, so **no Production resource query,
connection query, Flow query, or mutation was made for this continuation**. Do not
substitute the old 2026-12-07 membership/security snapshot for a fresh baseline.

## Verified offline release inputs

The package files below were re-hashed locally without rebuilding. These are candidate
artifacts, not target-bound manifests or deployment authorization.

| Component | Candidate package / assembly | Package SHA-256 | Embedded DLL SHA-256 |
|---|---|---|---|
| Candidate Core | `os_sr_cact_pkg` 1.0.19 / `os_sr_cact` 1.0.19.0 | `d381c3c8367800e4d28300f0ca9e5e82687be2caa2cad25f0a55816c089aeb29` | `4ae4cb04e48a2f76afe54bf15888806bb7185ea431d12e15da5b1004d3ff2526` |
| Availability Query | `os_sr_avqg_pkg` 1.0.4 / `os_sr_avqg` 1.0.4.0 | `f761fa8f70c1e790c1d1408c26cc38b092182063d0450411d449fa965e6325b9` | `33166dc091e587d971314fa38f6543c9f5283b061e9d570f3479ff4564448ca5` |

Verified installed rollback bytes remain available outside the repository:

| Component | Installed rollback | Package SHA-256 | Embedded DLL SHA-256 |
|---|---|---|---|
| Candidate Core | `os_sr_cact_pkg` 1.0.16 | `5067a2292132d64190749371db89e494c46ffcb59cfbf6fa97303f228c80521e` | `626c80b0c8d730dfd4ea47e7f39646b2308ff12ed79327733f8317efe060fa6b` |
| Availability Query | `os_sr_avqg_pkg` 1.0.3 | `5b7a8b79e2331f766ffc9f6c49d0bdc29001803c04ae404e8d32c952dad6ebec` | `4916cb13e52cc98c5f9fa87dd3206852586cf32fe1c0ac45d22da95e68bdf8fa` |

The installed versions and package-byte provenance above come from the recorded
2026-12-08 read-only Production inspection. Reconfirm them in the fresh preflight.
Neither package has a complete target-bound release manifest because the full current
Solution-membership and security baseline has not been refreshed.

## Provider and trust boundary

- The existing connection reference is `new_sharedwebcontents_8b646`, connector HTTP
  with Microsoft Entra ID. Its last recorded metadata state was Connected, with
  authentication-expiration metadata dated 2026-12-01. That does not establish a
  currently usable credential or the effective Graph identity.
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
- Core 1.0.19 still reports `providerOperational=false`. Its read-side trusted-row
  check requires requester ownership/creation, a different modifying user, no
  on-behalf identities, valid chronology and row version, and fresh evidence.
  Exact `ResultWriterUserId` authorization is enforced separately by the AVQ
  `CompleteAvailabilityQuery` handler and table guards. Core's row check alone does
  not prove which configured writer performed the handoff. Do not enable the
  operational flag or weaken the row check until the exact Production handler/guard
  registrations and configuration, Flow connection binding, and one controlled
  runtime result have all been verified.
- Identify and validate already-approved synthetic TA/Room references before the live
  test; stop if none are approved. Do not invent mailbox identities.

## Conditional execution sequence

Execution is authorized only after explicit target confirmation, a bounded window,
separate approval of the scopes below, and passing current evidence gates.

1. **Target and read-only preflight.** Confirm the exact Production Dataverse URL,
   then verify the active PAC connection with `pac org who`. Recompute the complete
   `os_sr_bso_rs_support` Solution membership and security fingerprints; verify
   installed Core/AVQ versions, exact rollback package bytes, handler/guard
   registrations and current Flow state. Capture the precise existing Graph
   connection reference and its owner/status without exposing account identifiers.
   Generate version-specific manifests from these fresh observations. Run the
   existing package updater's `Plan` and read-only `Preflight`; do not dispatch
   unless every identity, topology, security, package and rollback gate passes.
2. **Package deployment.** Under the same approved target and window, use only the
   existing package updater and its exact Core 1.0.19 / AVQ 1.0.4 target-bound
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
   verifies that the existing `new_sharedwebcontents_8b646` connection is bound to
   the intended already-authorized Microsoft 365 identity and currently
   authenticated; reauthenticate that existing connection only if the UI reports
   it is required. Verify the requester's and configured result writer's effective
   identities remain distinct and that exact writer/guard configuration is intact.
   Only then, if separately approved, temporarily activate `os_sr_avchk` for one
   synthetic read-only TA/Room availability query and restore it OFF immediately
   after readback. Verify the trusted API returns `Applied`, exact `scheduleItems`
   timestamps, 32 complete 15-minute coverage intervals per requested calendar,
   correct Busy/Free details, and fail-closed behavior. This test may create and
   terminally update an `os_sr_avq` request row; that Dataverse write is explicitly
   part of the approval request. Graph event creation, invitations, Candidate writes,
   schedule writes and booking are excluded.
5. **NORMAL availability gate.** Keep `providerOperational` false and preserve
   manual scheduling until the complete runtime test passes. Core 1.0.19 by itself
   does not expose selectable provider-backed windows. After successful evidence,
   qualify any required Core operational-state source change as a separately
   versioned package and target-bound manifest; do not treat package deployment or
   a Flow activation as sufficient to enable the gate. Automatic external booking
   remains disabled.

At every stage, a failed identity check, unexpected definition drift, missing
synthetic mailbox, failed trust/configuration readback, unsupported timestamp shape,
timeout, lost response, ETag failure, or ambiguous state is a STOP. Reconcile only
with separately permitted read-only reads; never replay a write blindly.

## Approval requested

Please provide the following before Production operations:

```text
Confirmed Production Dataverse URL:
Approved operator:
Exclusive start and end (GMT+7):

[ ] Read-only Production membership/security/registration/connection preflight
[ ] One package update to Core 1.0.19, package SHA-256 d381c3c8367800e4d28300f0ca9e5e82687be2caa2cad25f0a55816c089aeb29
[ ] One package update to AVQ 1.0.4, package SHA-256 f761fa8f70c1e790c1d1408c26cc38b092182063d0450411d449fa965e6325b9
[ ] One OFF-state, exact-ETag, clientdata-only update of os_sr_avchk to the reviewed 15-minute definition
[ ] One temporary os_sr_avchk activation/deactivation for one synthetic read-only availability test
[ ] Conditional package rollback to the verified Core 1.0.16 / AVQ 1.0.3 artifacts if independently required
[ ] Conditional Flow rollback to the captured pre-image if independently required

Explicit exclusions acknowledged:
No UI 2.4 change, new permission/infrastructure/connection, role/security change,
booking/event/invitation, Candidate or Interview Schedule write, PublishAll, or
automatic retry.
```

Approval does not waive the fresh target-bound manifests, current updater Plan and
Preflight, exact ETags, verified pre-image, approved synthetic mailboxes, or stop
conditions. If any gate fails, no Apply or Flow activation is permitted.
