# Minimum necessary security and acceptance
Owner direction, 2026-12-12. Business-first implementation policy for ATSSug.
This policy supersedes redundant project-specific procedural checks, not Microsoft
authorization, organizational policy, or existing approved deployment scope.
It is not evidence of runtime acceptance or a grant of new production privileges.

## Default implementation rules
- Native authentication, Dataverse RBAC/record access, Flow run-only grants,
  existing connector permissions and platform audit are the default controls.
  Prefer these to custom duplicate checks where equivalent enforcement is proven.
- Separate source/compile/binding, read-only runtime, and business mutation.
  A gate belonging to a later stage must not block an independent earlier stage.
  Synthetic isolation is a test-mode requirement, not a global NORMAL gate.
- Stop requiring duplicate owner confirmations, exhaustive unrelated inventories,
  exact subscription count, repeated unchanged offline suites, or historical
  metadata byte equality when a narrow reviewed semantic delta suffices.
- Verify target and authorized identity once per relevant execution context;
  refresh when it changes. Run only affected regression tests and one actual
  business smoke test per changed path. Reuse existing verified evidence.
- For scoped writes retain current backup, optimistic concurrency and exact
  intended delta/readback. No broad overwrite or undocumented privilege bypass.
  Do not rebuild or republish unaffected components.
- Maintain native authorization, server-side validation of untrusted inputs,
  protected data boundaries and existing organizational audit. Keep credentials,
  raw calendar/candidate records and target-specific evidence out of public Git.
  No new accounts, permission grants, connectors or automatic booking as shortcuts.

## P0 advisory Free/Busy
- Owner decision (2026-12-12): remove any ATSSug-specific blanket synthetic-only
  test-data requirement for NORMAL advisory read-only acceptance. Existing
  authorized real TA/Room calendars may be used for a bounded Free/Busy test;
  synthetic fixtures remain optional for NORMAL and required only where an
  applicable separate test-mode or organizational rule requires them. This
  change does not revoke an external data-use restriction. The execution agent
  reported that it cannot test the supplied real calendars in its environment;
  the underlying restriction has not been independently identified. Do not
  infer a tenant-wide prohibition or Graph failure from that report. Do not
  retry a refused operation in the same context or circumvent its restrictions.
  In VN LMV IT, continue independent permitted work: identify eligible existing
  test resources without exposing private data, or prepare an authorized human
  operator's bounded read-only acceptance. If a permitted test context and
  resources are established, resume the already approved test without another
  project approval. A blocked action is not a stop on every other action.
- Provider feasibility is already demonstrated; do not repeat provider research.
- The disabled-only v3 trial, Studio binding and formula compile milestones
  are complete according to saved evidence and operator reports. Do not repeat
  them unless a concrete changed dependency or runtime defect requires it.
  For a permitted controlled acceptance, retain the current connections and
  native caller/resource authorization; temporarily enable only the required
  read-only path, leave manual confirmation disabled, and restore the disabled
  state immediately after testing or on failure. No production publication is
  implied.
- Prefer native run-only sharing for approved BSO actors, and a single existing
  shared Graph connection. Do not hard-code redundant actor counts or require
  Candidate context merely to view advisory availability if equivalent trusted
  server-side access and permitted TA/Room selection can be preserved.
- Evaluate removing the Dataverse dependency in a source-only simplification
  where a trusted server-side resource allowlist and caller authorization remain
  enforceable. Never accept arbitrary mailbox addresses from the client or
  substitute an elevated owner connection for caller-scoped Candidate reads.
  Until the replacement is validated, retain the current authorization controls.
- Return only necessary availability, no meeting content or candidate PII.
  Unknown, incomplete or stale evidence is not Free. Preserve Online TA-only
  and Onsite TA+Room rules. Manual confirmation and automatic booking remain
  separate.
- Before approved live operation verify actual run-only grants, effective
  caller/resource boundaries and end-to-end Online/Onsite for approved actors.
  Do not claim readiness based on offline tests or HTTP 204 alone.

## NORMAL business operations
- Create/Edit Candidate, Record Call, Pass/Fail, manual Schedule/Reschedule/Cancel:
  retain existing authenticated caller/record access, validated transitions,
  transaction integrity, duplicate protection and applicable audit.
- Remove duplicate preflight and synthetic-only dependency from independent
  NORMAL paths after proving equivalent native/server enforcement.
- Do not disable protected-table mutation guards or private API constraints
  globally to make an unrelated test pass. No permission or audit-policy
  changes are implied by this simplification directive.
- UI-only work needs only affected functional/UI checks, not a backend security
  audit. Work in parallel on independent business functions.

## Minimum acceptance record
Record changed component/commit, focused checks, actual outcome, and any
concrete unresolved blocker. Do not generate repeated status-only reports or
require another approval for an action already approved within its exact scope.
Unresolved authorization, data exposure, destructive write, or runtime identity
issues still block the affected live action, not all project work.
