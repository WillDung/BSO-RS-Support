# P0 D — Combined booking SDK offline Windows runner

## Status (2026-12-03)

**Implemented:** the runner now checks out a clean isolated worktree at the exact
combined-source commit (`HEAD`), records that SHA, and executes both `--booking`
and the full SDK harness. It no longer substitutes the PR36-only source tree.
The SHA-pinned read-only workflow, SDK 8.0.428, locked `win7-x86` restore contract,
and runner tests are retained.

**Combined-source Windows booking SDK and full harness: NOT EXECUTED.** This
implementation session has Linux, not a compatible Windows runtime. Compilation
is not a test PASS. Prior PR44 approval-gated Windows runs exercised the
PR36-only runner and are historical evidence only; they do not prove this
combined source. Do not bypass maintainer approval for any new run.

The combined-source workflow run
[47223155123](https://github.com/WillDung/BSO-RS-Support/actions/runs/47223155123)
is `action_required`; the Actions API reports zero jobs, zero artifacts, and no
failed-job logs. The runner and both Windows harnesses were not started.

**Historical PR36-only Windows result:** run
[47113291654, attempt 2](https://github.com/WillDung/BSO-RS-Support/actions/runs/47113291654/attempts/2)
at `277bdb7a2a653a5073e427a41dfae421fc44c733` executed on Windows with SDK
`8.0.428`. Runner contract checks passed, but locked restore exited 1 with
NU1004: the inferred `win7-x86` graph was absent. Neither harness executed.
Raw preparation evidence was uploaded as
[artifact 15724376768](https://github.com/WillDung/BSO-RS-Support/actions/runs/47113291654/artifacts/15724376768).
That artifact contains restore failure evidence, not booking results and not
combined-source execution.

**RID correction:** both locks now include NuGet-generated empty `win7-x86`
sections; every existing package version, content hash and dependency entry is
unchanged. Restore and build both receive `-p:RuntimeIdentifiers=win7-x86`.
This plural property requests the restore graph without setting singular
`RuntimeIdentifier` or `PlatformTarget`. SDK8's existing Windows Framework EXE
inference remains responsible for native asset resolution and AnyCPU fallback;
no CPU target, output path, project source or assertion was changed. In
particular, explicit `--runtime win7-x86` is not used because that would force
different CPU/output-path semantics.

**Historical approval blocker:** corrected workflow run
[47113133596](https://github.com/WillDung/BSO-RS-Support/actions/runs/47113133596)
at runner commit `f2f40726764c9522b003e4e824ed38753851c597` is `action_required`.
GitHub explicitly reports “awaiting approval” from a maintainer in PR #44.
The jobs/logs API returned zero jobs for that run. It is superseded by the
Windows restore failure above. A fresh revision may require new maintainer
approval; do not bypass the gate. The local Windows invocation remains below.

Before implementation the Actions API listed only the dynamic Copilot workflow.
The first D push created run
[47112864710](https://github.com/WillDung/BSO-RS-Support/actions/runs/47112864710),
which failed workflow validation with zero jobs: `runner.temp` is not available
in job-level `env`. This was corrected to use `RUNNER_TEMP` during execution and
the runner context only in step inputs, with a regression assertion.
No Windows job or harness executed in that run. The earlier PR36 run
[47105955648](https://github.com/WillDung/BSO-RS-Support/actions/runs/47105955648)
ran on Linux and skipped Windows processing. Its successful job conclusion is
not booking execution evidence. The corrected PR synchronize event reached the
approval gate, not a Windows runner; no manual dispatch was made.
Maintainer approval and Windows capacity remain external dependencies.

## Bounded preflight and provenance

- **Requested outcome:** run the combined `net48` executable with `--booking`
  and then no arguments (full harness), retaining raw output and each exit code.
- **Working-tree base before this integration:** `d6bcd059f55ce00f40f768e1b698cdfcf9143ff6`,
  whose parent/main basis is `58d10c0d0c5109679bae8b5f9eb9e6faf6e8beba`.
- **PR36 dependency reference:** `02d14878582b0cc04e3703a5e5573a5681848fc0`
  (exact PR36 head). It remains historical source provenance, not the execution
  worktree. The runner now uses the committed combined-source `HEAD`.
- **Lifecycle design read:** PR12 commit
  [`d3d6af69f5e36fb326487966b42adbaae8118d13`](https://github.com/WillDung/BSO-RS-Support/blob/d3d6af69f5e36fb326487966b42adbaae8118d13/docs/P0_BOOK_CALENDAR_LIFECYCLE_PLAN.md).
  It is a design reference, not a production binding or runtime approval.
- **Execution overlay:** generated SDK `global.json` plus the two checked-in
  NuGet lock files copied to their projects inside the temporary worktree.
  No production or harness source is overlaid. `result.json` records the exact
  combined source SHA, runner script SHA-256, locks and executable SHA-256.
- **Owned files:** [workflow](../.github/workflows/booking-sdk-offline.yml),
  [script](../scripts/Test-BsoRsBookingSdkOffline.ps1),
  [runner checks](../tests/AvailabilityQuerySdk/BookingSdkOfflineRunner.Tests.ps1),
  [locks](../tests/AvailabilityQuerySdk/offline-locks/), and this document.
  Combined Availability Query, Candidate Core, and Console source/test changes
  are built from the same commit; historical pins are not rewritten.

**Dependencies/risks:** Windows with .NET Framework 4.8 or later, PowerShell 7,
Git, exact .NET SDK `8.0.428`, and NuGet.org package restore. `windows-2022`
pins the hosted image family, not an immutable image revision; actual image,
PowerShell and Framework versions are recorded. Native execution avoids the
Linux SDK11 `NETSDK1243` launch path; it does not retarget or weaken tests.
Package locks preserve baseline versions and content hashes, including CRM SDK
`9.0.2.60`, Framework references `1.0.3`, and Power Apps MSBuild plug-in `1.52.1`.

## Execution and evidence contract

The workflow uses `contents: read`, no secrets, no persisted checkout
credentials, no privileged PR trigger, a 20-minute timeout, and no failure
suppression. It checks out the PR head rather than a synthetic merge commit,
runs the runner checks, then invokes the script. It triggers on booking source,
SDK, persistence, Console contract, runner, or workstream D changes, and can be
manually dispatched. The script requires a clean committed checkout and creates
the isolated test worktree at that exact `HEAD`; it does not fetch or substitute
the PR36-only source. No deployment or tenant operation is included.

For a compatible local Windows checkout, the equivalent invocation is:

```powershell
# Replace with the absolute path of this D checkout; evidence must be outside it.
$repo = 'C:\src\BSO-RS-Support'
pwsh -NoProfile -File "$repo\tests\AvailabilityQuerySdk\BookingSdkOfflineRunner.Tests.ps1"
if ($LASTEXITCODE -ne 0) { throw 'Runner checks failed.' }
pwsh -NoProfile -File "$repo\scripts\Test-BsoRsBookingSdkOffline.ps1" `
    -EvidenceDirectory 'C:\temp\bso-booking-sdk-evidence'
$LASTEXITCODE
```

Install exact SDK `8.0.428` first using the standard .NET installer if absent.
The evidence directory must be new or empty. The script selects the SDK with
roll-forward disabled, restores with `--locked-mode` from NuGet.org into a
temporary package folder, builds Release with `--no-restore`, verifies unchanged
tracked combined source, and executes the Framework EXE directly:

1. `AvailabilityQuerySdk.Tests.exe --booking`
2. `AvailabilityQuerySdk.Tests.exe`

Both invocations run even if the first returns nonzero. There is no retry,
test filtering beyond the existing `--booking` switch, warning suppression,
failure swallowing, transport implementation, or real calendar access.
The pinned harness uses synthetic fixtures and injected in-memory transports;
“offline” means no tenant/provider calls, not an air-gapped restore.

Evidence includes `booking.log`, `full-harness.log`, corresponding `.command.txt`
and `.exitcode.txt` files, restore/build/toolchain/integrity logs and exit codes,
locks, executable hash, and `result.json`. Summaries require both a native zero
exit code and exactly one positive harness assertion count. Missing, zero or
duplicate summaries fail. Booking and full counts are independent; the full
count includes booking assertions and must not be added to the booking count.
Unsupported platform or failed preparation leaves harness results
`NOT EXECUTED` and returns nonzero. The temporary worktree is removed after
execution. Actions uploads evidence even on failure, with seven-day retention.
Read its actual artifact before claiming harness execution; preparation-only
artifacts are not test results.

## Actual local validation

### Combined-source validation (2026-12-03)

| Check | Result |
|---|---|
| AvailabilityQuery + SDK `net48` project | Build PASS; 0 warnings, 0 errors; executable **NOT EXECUTED** without Windows/.NET Framework |
| Candidate Console booking API/context Node tests | PASS, 11/11 |
| Console availability + Flow behavior Node tests | PASS, 39/39 |
| BookingPersistence synthetic SDK harness | PASS, 33 assertions |
| Combined-source runner contract checks | PASS, 43 assertions |
| Windows combined-source `--booking` and full SDK harness | **NOT EXECUTED**; no assertion count or executable exit code |
| Integrated Candidate Core persistence + Graph + Console server E2E | **NOT IMPLEMENTED / NOT EXECUTED**; required server/API/persistence bindings remain open |
| Existing `CheckCalendar.Integration.test.cjs` regression | PASS, 13/13 via the portable .NET 8 offline guard bridge; both current Console cache tokens were regenerated from source hashes |

The Node and persistence checks are independent suites; they are not described
as an end-to-end booking pass. The portable calendar bridge compiles the
existing Availability Query source and executes the real guard against
synthetic in-memory SDK fixtures; it does not attest that Graph supports the
concurrency precondition or that the production connector implements it.

### Historical PR36/PR44 runner results

| Check | Result |
|---|---|
| Earlier PR36-only focused PowerShell runner suite | PASS, 38 assertions on Linux; 36 applicable on Windows (two Linux-only rejection checks) |
| Exact PR36 locked restore under SDK `8.0.428` | Exit 0 with matched `RuntimeIdentifiers=win7-x86` |
| RID locks regenerated with SDK `8.0.428` | Byte-identical to checked-in locks; all pre-existing dependency entries unchanged |
| Exact PR36 Release build with `--no-restore` | Exit 0; 0 warnings, 0 errors; **not execution** |
| PR36 tracked source integrity after restore/build | `git diff --exit-code HEAD --`: exit 0 |
| Workflow YAML and PowerShell parsing | PASS |
| Dependency advisory check | No vulnerabilities reported for pinned Actions and locked packages |
| Earlier PR44 CodeQL Actions analysis | 0 alerts; not a scan of the current combined changes |
| Windows run 47113291654, attempt 2 (before RID correction) | Restore exit 1 / NU1004; preparation artifact retained; harnesses not executed |
| Fresh corrected PR44-only run 47117170867 | `action_required`; maintainer approval pending, zero jobs/artifacts |
| Windows `--booking` | **NOT EXECUTED**; count and exit code unavailable |
| Windows full SDK harness | **NOT EXECUTED**; count and exit code unavailable |

The runner suite uses explicitly synthetic child-process summaries to exercise
PASS/FAIL classification, stderr retention, nonzero exits, missing/duplicate/
zero counts, independent results, and output-directory/platform safeguards.
Its assertions are **not** PR36 booking assertions.

### Separate baseline regressions (not booking results)

PR36's immutable `docs/CURRENT_STATE.md` at the execution SHA records **42/43**
combined Node checks, with an existing Phase 2.2D JavaScript source-hash mismatch;
the booking-context file passed 3/3 there. It separately records
`AvailabilityQuery.Tests.ps1` failing an installed-handoff status assertion and
`AvailabilityFlowPreservation.Tests.ps1` blocked by missing pinned history in
the shallow clone. These are prior PR36 reports, not rerun or repaired in D.
This runner does not invoke them, count them as booking failures/successes,
fetch substitute history, alter historical pins, or mask their failures.

## Unimplemented seams and unchanged gates

The Graph transport and Candidate Core lifecycle remain unbound. The coordinator
now has a versioned claim DTO and terminal-replay path, but no server adapter
validates the DTO against the persisted intent; Candidate Core still exposes
only its GUID-only claim method. `ServerGraphCalendarTransport` now implements
the conditional transport interface and maps the exact `If-Match` value to the
intercepted connector request. This path requires the invoker to attest
conditional-header preservation and is tested only with a synthetic invoker;
no real connector binding or guarantee is present. No approved server API
composition connects capability/submit/status to the persistence store and
coordinator. Verified organizer/connection identity, authorized server
configuration, durable Dataverse intent/outcome mapping, approved API/schema
binding, and live acceptance are not provided by D.

B1/B2 remain unresolved owner decisions, not inferred approval. BSO privilege
acceptance is deferred with no account investigation or bypass. `IsOperational`
remains false; Manual Scheduling is unchanged; production booking, calendar
mutations, invitations and email controls remain disabled. No tenant/PAC/
Dataverse operation, Graph/Outlook/Teams call, registration, role change,
merge or deployment was performed. Synthetic offline results cannot satisfy
the [production rules](../MASTER_PRODUCTION_RULES.md),
[security model](SECURITY_MODEL.md), or live acceptance gates.
