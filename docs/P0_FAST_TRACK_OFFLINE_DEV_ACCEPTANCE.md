# P0 fast-track offline DEV Free/Busy acceptance preparation

**Status: offline preparation only; no release or runtime acceptance.** This runbook separates source/test evidence from a future, owner-approved, read-only DEV Graph `getSchedule` test. It does not authorize activation, a provider request, a Candidate/Schedule write, or booking.

## What is prepared and what is blocked

Run the local read-only preflight and focused tests from the repository root:

```powershell
pwsh -NoLogo -NoProfile -File .\scripts\Test-BsoRsAvailabilityOfflinePreflight.ps1
pwsh -NoLogo -NoProfile -File .\tests\BsoRsAvailabilityOfflinePreflight.Tests.ps1
node --test .\tests\AvailabilityFlowHarness.test.cjs .\tests\AvailabilityFlowLogic.test.cjs
node --check .\solutions\CandidateConsole\WebResources\os_\bso\candidate-console-availability.js
dotnet run --project .\tests\AvailabilityQuerySdk\AvailabilityQuerySdk.Tests.csproj
```

The preflight emits JSON and exits successfully when its inspection completes; `deploymentEligible` is always false. A `BLOCKED` check is an honest source or external-gate result, not a passing acceptance result. It reads local files and local Git objects only. It never writes a package, fetches source, connects to PAC/Dataverse/Graph, or activates a Flow.

Current checkout evidence requires stops before packaging or runtime:

- The checked-in `GraphScheduleAdapter` and Flow request use 30-minute intervals; PR #16's pinned overlay changes the evaluator to the approved 15-minute / 32-interval weekday grid. Do not silently call the 30-minute baseline compliant.
- The three current Candidate Console HTML/CSS/JavaScript SHA-256 values do not match the pre-existing Phase 2.2D local manifest. Their HTML cache tokens also do not match the current CSS/JavaScript bytes. Preserve the historical manifest; reconcile only in a new reviewed source snapshot.
- The exact PR #16/#26/#28/#30 commits and PR #30 DOM test are absent from this shallow checkout. The report checks local Git objects and makes no substitute-source claim.
- The latest recorded DEV read says `VerifySyntheticIsolation` rejected the official BSO caller, the authorized BSO synthetic Candidate is absent, and `os_sr_avchk` is Draft/OFF. Do not bypass the verifier, use the `SingleUserDev` Candidate, create/reassign a Candidate, or activate the Flow.
- B1/B2 result-writer/provenance checks remain mandatory before the app trusts or displays provider results. They are not a booking-wiring requirement for a separately approved, isolated read-only Graph transport feasibility check. No identity change is part of this runbook.

The additive [release-candidate inventory](P0_FAST_TRACK_RELEASE_CANDIDATE.json) records current source hashes, mismatches and unresolved fields. It is explicitly not a solution manifest, package inventory readback or deployable artifact.

### Local validation record (2026-12-03)

- `pwsh -NoLogo -NoProfile -File ./tests/BsoRsAvailabilityOfflinePreflight.Tests.ps1`: **20/20 passed**. Independent SHA-256 checks matched every listed source hash; the three Console hashes remain mismatched with their old Phase 2.2D pins. Pinned overlay inventory separately marks mock booking code and test harness assets excluded, while PR #16/#30 Console/availability source changes remain review-only candidates.
- `node --test ./tests/AvailabilityFlowHarness.test.cjs ./tests/AvailabilityFlowLogic.test.cjs`: **17/17 passed** on the checked-in 30-minute Flow source; this is not PR #16 15-minute evaluator acceptance.
- `node --check ./solutions/CandidateConsole/WebResources/os_/bso/candidate-console-availability.js`: passed.
- `git diff --check` and JSON parsing of the additive inventory: passed.
- Existing `AvailabilityQuery.Tests.ps1`: stopped at its existing Flow-contract status expectation (`DEPLOYED_FLOW_ON_ATOMIC_API_HANDOFF_UI_OFF_RUNTIME_NOT_ACCEPTED` versus `GRAPH_FLOW_DEPLOYED_RUNTIME_ACCEPTANCE_NOT_VERIFIED`).
- Existing `AvailabilityFlowPreservation.Tests.ps1` and `AvailabilityFlowIntegrity.test.cjs`: cannot run their pinned comparisons because historical Git object `b658d7502ef9664efa498e4d1a4b54c7242aa934` is absent locally; no fetch/fallback was attempted.
- Existing `CandidateConsoleAvailability.test.cjs`: POSIX execution cannot resolve its checked-in Windows-style `require` path; the separate pending PR #6 documents that path correction.
- Existing `CheckCalendar.Integration.test.cjs`: **20/30 passed, 10 failed** due existing Console cache-token/source drift and integration setup failing before its Pending assertion. No source was changed to conceal these failures.
- Existing `AvailabilityQuerySdk` command: blocked at build with `NU5128` treated as an error for the `net462` package/reference layout on this host. Mono is unavailable; exact pinned .NET 8 overlay tests were not run because their commits are absent locally.

## Pinned offline source overlay

Do not copy the dependency projects into this repository, merge/cherry-pick their branches, or alter the current main-source manifests. When an authorized local operator has all four exact commits available, the following Windows/PowerShell template uses detached temporary worktrees and the exact source pins:

```powershell
$overlay = Join-Path $env:TEMP ("bso-rs-offline-freebusy-" + [guid]::NewGuid().ToString('N'))
$previousPinnedRoot = $env:OFFLINE_BOOKING_PINNED_ROOT
$createdWorktrees = [Collections.Generic.List[string]]::new()
$pins = [ordered]@{
    pr16 = 'd27f1297f3607382605bf113bbd9cc3cfaa6882c'
    pr26 = 'ce517fefe85da4210ae2323031477c5045635615'
    pr28 = '7fe8c352eda15cfe8b076bc2647bd83533988806'
    pr30 = 'daa6917da582a9cca6c7ddf32de459574f079eb7'
}

try {
    New-Item -ItemType Directory -Path $overlay | Out-Null
    # Verify the exact objects first. If one is absent, stop. A fetch such as
    # `git fetch --no-tags origin <exact-commit>` requires separate owner approval.
    # No branch is checked out or changed.
    foreach ($pin in $pins.GetEnumerator()) {
        git cat-file -e "$($pin.Value)^{commit}"
        if ($LASTEXITCODE -ne 0) { throw "Pinned commit is unavailable: $($pin.Key)" }
    }
    foreach ($pin in $pins.GetEnumerator()) {
        $worktree = Join-Path $overlay $pin.Key
        git worktree add --detach $worktree $pin.Value
        if ($LASTEXITCODE -ne 0) { throw "Could not create detached source overlay: $($pin.Key)" }
        $createdWorktrees.Add($worktree)
    }

    dotnet run --project (Join-Path $overlay 'pr16\tests\AvailabilityQuerySdk\AvailabilityQuerySdk.Tests.csproj') --configuration Release
    if ($LASTEXITCODE -ne 0) { throw 'PR #16 evaluator/SDK test failed.' }
    dotnet run --project (Join-Path $overlay 'pr26\tests\OfflineBooking\OfflineBooking.Tests.csproj') --configuration Release
    if ($LASTEXITCODE -ne 0) { throw 'PR #26 offline booking test failed.' }
    dotnet run --project (Join-Path $overlay 'pr28\tests\OfflineBookingIntegration\OfflineBookingIntegration.Tests.csproj') --configuration Release `
        "-p:OfflineBookingProject=$overlay\pr26\solutions\OfflineBooking\OfflineBooking.csproj" `
        "-p:AvailabilitySourceDirectory=$overlay\pr16\solutions\AvailabilityQuery"
    if ($LASTEXITCODE -ne 0) { throw 'PR #28 offline integration test failed.' }
    $env:OFFLINE_BOOKING_PINNED_ROOT = $overlay
    node --test .\tests\OfflineBookingIntegration\CandidateConsoleOffline.test.cjs
    if ($LASTEXITCODE -ne 0) { throw 'PR #30 DOM integration test failed.' }
}
finally {
    foreach ($worktree in $createdWorktrees) {
        git worktree remove --force $worktree
        if ($LASTEXITCODE -ne 0) { throw "Overlay cleanup requires operator review: $worktree" }
    }
    if ($null -eq $previousPinnedRoot) {
        Remove-Item Env:OFFLINE_BOOKING_PINNED_ROOT -ErrorAction SilentlyContinue
    } else {
        $env:OFFLINE_BOOKING_PINNED_ROOT = $previousPinnedRoot
    }
    if (Test-Path -LiteralPath $overlay) {
        Remove-Item -LiteralPath $overlay -Recurse -Force
    }
}
```

These are templates, not run commands for this task. The pinned PR descriptions report PR #26 **11/11**, PR #28 **8/8**, and PR #30 DOM integration **1/1**; these are upstream-reported counts and were not reproduced in this checkout. The inventory classifies PR #26's `solutions/OfflineBooking` as mock-only, PR #28 as an integration-test overlay, and PR #30's Console JavaScript patch as an unaccepted candidate source change; mock provider, compatibility shim, stdio bridge and synthetic fixtures are test-only and excluded from release. PR #30's Node DOM test is not a real browser, tenant, provider-identity or Dataverse test. The separate current `CandidateConsoleBookingContext`/scheduling suites may be run, but retain and investigate any source-manifest hash failure; do not adjust a historical pin to make the suite green.

## Synthetic read-only acceptance matrix

All rows below require a fresh exact DEV-target confirmation, explicit owner approval, an already-authorized official-BSO synthetic request context, confirmed synthetic TA/Room mailboxes, and verified effective connection identities. No candidate data or mailbox address is to be copied into this repository. Use only a future weekday, 09:00–17:00 `SE Asia Standard Time` window and the already-approved 15-minute interval. An 8-hour day is exactly 32 intervals; a continuously free calendar yields 30 possible 45-minute starts. This is Free/Busy only (`getSchedule`); it does not create an Outlook event.

| Case | Expected source/runtime result |
|---|---|
| Online, TA free for the full selected 45 minutes | One complete interval set for TA only; eligible 15-minute start; `Available` only after trusted guarded result handoff. |
| Online, TA busy/tentative/unknown/missing/partial | No usable slot; never treat unknown or incomplete coverage as free. |
| Offline, TA and Room free across the same full 45 minutes | Common slot only when all three consecutive 15-minute intervals are free in both exact calendars. |
| Offline, TA free and Room busy/tentative/unknown, or the reverse | No common slot for the affected duration; room is not queried for Online. |
| Malformed response, wrong/duplicate calendar, incomplete 32-interval coverage, unauthorized target, or stale reference | Fail closed; zero slots; no raw provider response, mailbox data or connector diagnostic in retained evidence. |
| Transport timeout, auth/permission error, or ambiguous terminal result | Stop; no automatic retry and no replacement request until read-only reconciliation and explicit approval. |

Expected output fields and the exact Graph calendar scope must be agreed before dispatch. Store only sanitized status, interval count, safe error category, correlation, freshness and row-version outcomes in approved evidence storage. Never persist raw Graph data or credentials in logs, test fixtures or this repository.

## Owner/local-operator handoff (templates only; do not run without separate approval)

1. **Confirm exact target and current identity:** privately record the expected organization/environment IDs; run `pac auth who` and `pac org who` in the operator's approved session and compare both to the owner-confirmed values. Stop on any mismatch. Do not paste the values or output into Git.
2. **Diagnose the official BSO's effective access:** only after target confirmation, use the approved read-only verifier and inspect direct role grants plus every team-derived grant. Compare the required reads, the four privileges constrained to Basic depth, null/unmapped privilege responses and the verifier denylist including effective team grants. A `SYNTHETIC_CALLER_PRIVILEGES_REJECTED` response does not identify which predicate failed; source role-map agreement is not effective live-grant evidence. `scripts\Test-BsoRsPhase5BSecurity.ps1 -Mode Inspect` is an existing role/team inventory aid, not proof of effective privilege acceptance; it labels the result `ROLE_INVENTORY_ONLY_EFFECTIVE_PRIVILEGE_ACCEPTANCE_STILL_REQUIRED`. Preserve the rejection, capture only the safe code, and request owner/administrator diagnosis; do not grant, remove or change roles.
3. **Prove authorized synthetic scope:** require an already-existing synthetic Candidate in the official BSO's authorized scope and the approved `Waiting Manual Scheduling` context. It is currently absent. Do not substitute `SingleUserDev`, alter ownership, broaden filters, or create/reassign Candidate/Schedule records. If the approved record is unavailable, stop before a provider request.
4. **Read back identities and Flow state:** through the approved Power Platform read-only surface, independently record (privately) the request creator (official BSO), distinct Dataverse result-writer, Graph connection owner/effective identity, connection-reference bindings, Flow status and enabled state. Current Flow state is Draft/OFF; runtime connector identities are not verified. Do not use the fixed Flow-owner connection to represent the BSO.
5. **Authorize one bounded read-only run separately:** only after all prior checks pass, obtain explicit time-bounded owner authorization for the exact synthetic TA/Room references and weekday window, a temporary Flow activation if required, privacy/run-history inspection and immediate OFF restoration. Activation is manual and outside these scripts. Keep production availability and Confirm Booking disabled; do not create or alter any event, Candidate, Schedule, History, Receipt, invitation or Teams meeting.
6. **Reconcile and restore:** capture safe pre-run state; run only the approved read-only Free/Busy request; confirm status, exact 32-interval coverage, expected calendar count, query freshness/correlation, guarded conditional completion, zero business-write delta and no sensitive run-history exposure. Then set the Flow OFF, confirm OFF readback and keep Console/production confirmation disabled. Any mismatch, sensitive-data exposure, uncertain request/write, identity drift or failed OFF readback means stop; do not retry or auto-rollback. Escalate for a separately approved recovery.

## Separate gates and next actions

- **Available offline now:** source/contract tests, synthetic Graph evaluator tests in an exact pinned overlay, mock booking scenario tests, and PR #30 DOM integration test when its exact source commits are locally available.
- **Requires approved DEV access:** exact target/identity confirmation; effective BSO privilege/team diagnosis; an authorized existing BSO synthetic Candidate; connection identity and Flow state readback; actual synthetic weekday Graph Free/Busy request; privacy and result-handoff verification.
- **B1/B2 handoff gate:** confirm the canonical writer-setting binding (B1), the separately approved B2 provenance contract, raw Graph response provenance, caller/request correlation, row version and trusted evidence before any Candidate Console handoff. PR #14's provenance questions and PR #18's B1-only source proposal are reference evidence, not merged implementation or live acceptance. Do not implement B2 identity changes in this scope.
- **Booking remains separate:** no live booking until separate approval and resolved organizer, invitation, Teams, idempotency/reconciliation and production-wiring decisions. Manual Scheduling remains unchanged.

The next owner action is to resolve the existing verifier rejection and missing authorized BSO synthetic scope without changing the verifier, identity, roles or records. Until then, keep Flow Draft/OFF and treat this candidate as blocked.
