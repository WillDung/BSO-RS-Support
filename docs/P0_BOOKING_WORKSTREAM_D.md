# P0 D — PR36 booking SDK offline Windows runner

## Status (2026-12-03)

**Implemented:** a Windows-only execution/evidence script, SHA-pinned read-only
Actions workflow, NuGet dependency locks, and focused runner tests.
**Windows booking SDK and full harness: NOT EXECUTED.** This implementation session
has Linux, not a compatible Windows runtime. Compilation is not a test PASS.
No booking assertion count or Windows harness exit code has been obtained.

**Fresh approval gate after RID correction:** run
[47117170867](https://github.com/WillDung/BSO-RS-Support/actions/runs/47117170867)
at `e3c551a9d22daae76e08b159eae56c6499bc7c44` is `action_required`.
GitHub explicitly says “awaiting approval” from a maintainer in PR #44.
The jobs/logs API returned zero jobs, and the run has no artifacts.
The corrected revision's `--booking` and full harness therefore remain
**NOT EXECUTED**, with no assertion counts or exit codes. Approval of the
current PR workflow run is needed before Windows execution can continue.

**Latest observed Windows result:** run
[47113291654, attempt 2](https://github.com/WillDung/BSO-RS-Support/actions/runs/47113291654/attempts/2)
at `277bdb7a2a653a5073e427a41dfae421fc44c733` executed on Windows with SDK
`8.0.428`. Runner contract checks passed, but locked restore exited 1 with
NU1004: the inferred `win7-x86` graph was absent. Neither harness executed.
Raw preparation evidence was uploaded as
[artifact 15724376768](https://github.com/WillDung/BSO-RS-Support/actions/runs/47113291654/artifacts/15724376768).
That artifact contains restore failure evidence, not booking results.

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

- **Requested outcome:** run the existing PR36 `net48` executable with `--booking`
  and then no arguments (full harness), retaining raw output and each exit code.
- **Actual implementation checkout:** `ffb96170fbcc89b9fde38ec02348635000ae8585`,
  whose parent/main basis is `58d10c0d0c5109679bae8b5f9eb9e6faf6e8beba`.
- **Actual detached execution/build baseline:**
  `02d14878582b0cc04e3703a5e5573a5681848fc0` (exact PR36 head), fetched by SHA
  into a temporary worktree. No PR36 patch is duplicated in this change.
- **Lifecycle design read:** PR12 commit
  [`d3d6af69f5e36fb326487966b42adbaae8118d13`](https://github.com/WillDung/BSO-RS-Support/blob/d3d6af69f5e36fb326487966b42adbaae8118d13/docs/P0_BOOK_CALENDAR_LIFECYCLE_PLAN.md).
  It is a design reference, not a production binding or runtime approval.
- **Execution overlay:** generated SDK `global.json` plus the two checked-in
  NuGet lock files copied to their projects inside the temporary worktree.
  No production or harness source is overlaid. The incremental D runner is
  separate from PR36; `result.json` records its actual checkout SHA and script
  SHA-256. The evidence includes the exact locks and executable SHA-256.
- **Owned files:** [workflow](../.github/workflows/booking-sdk-offline.yml),
  [script](../scripts/Test-BsoRsBookingSdkOffline.ps1),
  [runner checks](../tests/AvailabilityQuerySdk/BookingSdkOfflineRunner.Tests.ps1),
  [locks](../tests/AvailabilityQuerySdk/offline-locks/), and this document.
  Shared status/integration/test documentation, historical pins, production
  sources, and workstreams A/B/C are unchanged.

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
fetches the immutable PR36 object, runs the runner checks, then invokes the script.
It can run on a matching pull request or by manual dispatch once GitHub
recognizes the workflow. No deployment or tenant operation is included.

For a compatible local Windows checkout, the equivalent invocation is:

```powershell
# Replace with the absolute path of this D checkout; evidence must be outside it.
$repo = 'C:\src\BSO-RS-Support'
git -C $repo fetch --no-tags --depth=1 origin 02d14878582b0cc04e3703a5e5573a5681848fc0
if ($LASTEXITCODE -ne 0) { throw 'Baseline fetch failed.' }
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
tracked baseline source, and executes the Framework EXE directly:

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

| Check | Result |
|---|---|
| Focused PowerShell runner suite | PASS, 38 assertions on Linux; 36 applicable on Windows (two Linux-only rejection checks) |
| Exact PR36 locked restore under SDK `8.0.428` | Exit 0 with matched `RuntimeIdentifiers=win7-x86` |
| RID locks regenerated with SDK `8.0.428` | Byte-identical to checked-in locks; all pre-existing dependency entries unchanged |
| Exact PR36 Release build with `--no-restore` | Exit 0; 0 warnings, 0 errors; **not execution** |
| PR36 tracked source integrity after restore/build | `git diff --exit-code HEAD --`: exit 0 |
| Workflow YAML and PowerShell parsing | PASS |
| Dependency advisory check | No vulnerabilities reported for pinned Actions and locked packages |
| CodeQL Actions analysis | 0 alerts |
| Windows run 47113291654, attempt 2 (before RID correction) | Restore exit 1 / NU1004; preparation artifact retained; harnesses not executed |
| Fresh corrected run 47117170867 | `action_required`; maintainer approval pending, zero jobs/artifacts |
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

The PR36 `IGraphCalendarTransport` and `ICalendarBookingLifecycle` remain
unbound. Verified organizer/connection identity, authorized server configuration,
durable Dataverse intent/outcome persistence, approved API/schema binding,
permissions, room/Teams behavior, and live acceptance are not provided by D.
No common interface addition is required for this runner; later integration
must separately review any additions rather than break shared contracts.

B1/B2 remain unresolved owner decisions, not inferred approval. BSO privilege
acceptance is deferred with no account investigation or bypass. `IsOperational`
remains false; Manual Scheduling is unchanged; production booking, calendar
mutations, invitations and email controls remain disabled. No tenant/PAC/
Dataverse operation, Graph/Outlook/Teams call, registration, role change,
merge or deployment was performed. Synthetic offline results cannot satisfy
the [production rules](../MASTER_PRODUCTION_RULES.md),
[security model](SECURITY_MODEL.md), or live acceptance gates.
