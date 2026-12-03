# P0 Check Calendar — Combined Offline Validation

**Outcome: PARTIAL / NOT GREEN.** This report records a combined offline validation of the exact reviewed main baseline with PRs #6, #8, #16, #18, and #20. Several local suites pass, but multiple assertions fail and the SDK harnesses and historical integrity checks cannot run in this environment. No live readiness or security-acceptance claim is made.

**Validation date:** 2026-12-03.

**Owner scope:** Report-only evidence on a separate branch. No merge, live tenant/PAC/Dataverse/Graph/Outlook access, Flow activation, role or identity change, deployment, application/test fix, or release artifact generation was performed. The repository branch was clean before this report was added. The exact combined overlay below was disposable and outside the repository; it included the upstream PR overlays’ `docs/CURRENT_STATE.md` changes, but none are delivered by this task.

**Safety disposition:** `IsOperational=false`; availability and booking remain disabled; Manual Scheduling remains intact. PR #14 remains **BLOCKED** independently of these outcomes. This run does not establish operational readiness or approve any deployment or release.

## Preflight and evidence boundary

- **Requested outcome:** Validate the five immutable PR heads together on the exact reviewed baseline and deliver one evidence report only.
- **Factual baseline:** `58d10c0d0c5109679bae8b5f9eb9e6faf6e8beba`. The project’s [current state](CURRENT_STATE.md), [production rules](../MASTER_PRODUCTION_RULES.md), [workflow](../WORKFLOW.md), and [test guidance](../tests/README.md) remain authoritative. No target environment was contacted.
- **Bounded changes:** Add only this report. All PR overlays, outputs, and temporary staging were outside the repository. No test assertions, historical pins, hashes, cache tokens, API versions, or application code were changed.
- **Dependencies and risks:** Exact historical Flow objects are missing from the shallow checkout; .NET Framework 4.8 reference assemblies and Mono are unavailable; existing integration, manifest, and contract-version assertions fail. The BSO caller’s read dependency on writer configuration needs least-privilege review.
- **Validation plan completed:** Verify immutable SHAs and patch provenance; apply the exact aggregate diffs in a disposable workspace; run available baseline and combined suites without restoring/installing dependencies; inspect security, integrity, cache, API-version, and source-overlap evidence; report every failure and external gate.
- **Classification:** “Executed” means a test command actually ran. “Source-inspected” is not a test pass. “Blocked” means the requested check could not execute. No live behavior is inferred from fixtures.

## Immutable baseline and patch provenance

The five PR heads were checked by exact SHA, not moving branch names. Each GitHub exact-commit comparison identifies the reviewed baseline as its merge base. The PR head objects were not present in the shallow local clone; the aggregate diffs were reconstructed from exact base/head file contents and verified against Git blob SHAs. No branch fetch, merge, or cherry-pick was used.

| PR | Pinned head | Aggregate diff SHA-256 |
|---|---|---|
| #6 — portable imports | `7251e11a76f9f138d7b37a2f2849a5f19338737c` | `6e284528927368e32a7279c702de35746d2733ab8db989cadcf656e04ed82359` |
| #8 — synthetic isolation fixtures/assertions | `82b74d027b1659df7dd20801f7fd922019db86ee` | `d329cb7caafd25aed19bc6bd191a4584c1c4b78d6591ac60125917124c72a5a2` |
| #16 — 15-minute Graph and integration fixtures | `d27f1297f3607382605bf113bbd9cc3cfaa6882c` | `7bdcc325bfe16e589734c99b9d7cbc29b68f171683104603e370de7f8147ed72` |
| #18 — B1 exact writer | `3527929c5d52edde00ca3873e9e11bde28ca85bb` | `f85a48b381f8a5cc008bd551e32d8ee1e98a7fd22c3eb54859c6646c66c8ca7b` |
| #20 — Candidate List Scope | `f8397ea9e5cbb9d6cfb59dcb6a7d49da2df56bd7` | `c92db291997eae400ccc72818c1ba3035b865b7f1fe8fafb990f66151addf01b` |

The diffs were applied in the order **#6, #8, #16, #18, #20** to a detached worktree at the exact baseline. Each passed `git apply --check` before application; no hunk conflicts or manual reconciliation occurred. GitHub’s patch URL returned a per-commit series, not an aggregate PR diff; that series was not used as the overlay. The five aggregate diffs were used instead.

**Combined overlay inventory:** 38 paths, 1,209 insertions and 249 deletions relative to the baseline. This inventory describes the disposable validation overlay only, not delivered changes:

- Documentation (4): `docs/CURRENT_STATE.md`, `docs/DATA_MODEL.md`, `docs/P0_CHECK_CALENDAR_B1_RESULT_WRITER_REPORT.md`, `docs/PRODUCT_DECISIONS.md`.
- AvailabilityQuery and configuration (11): `solutions/AvailabilityQuery/AvailabilityConfigurationRenderer.cs`, `AvailabilityQueryPlugin.cs`, `CanonicalResultWriterConfiguration.cs`, `CompleteAvailabilityQuery.cs`, `GraphScheduleAdapter.cs`, `README.md`, `availability-environment-variables.json`, `availability-flow.contract.json`, `availability-plugin-registration.contract.json`, `availability-result-api.contract.json`, `os_sr_avchk.clientdata.json`; and `solutions/environmentvariabledefinitions/os_sr_avq_rwid/environmentvariabledefinition.xml`.
- Candidate Console/Core/package (5): `solutions/CandidateConsole/WebResources/os_/bso/candidate-console.js`, `solutions/CandidateCore/AsyncRound1AvailabilityProvider.cs`, `AvailabilityResultWriterConfiguration.cs`, `DataversePlugin.cs`, and `solutions/CandidateCorePackage/CandidateCore.Package.csproj`.
- Tests and fixtures (17): `tests/AvailabilityFlowLogic.test.cjs`, `AvailabilityQuery.Tests.ps1`, `AvailabilityQuerySdk/CalendarBridge.cs`, `AvailabilityQuerySdk/GraphScheduleAdapterTests.cs`, `AvailabilityQuerySdk/GuardSdkTests.cs`, `AvailabilityQuerySdk/Program.cs`, `AvailabilityQuerySdk/RequestSecurityTests.cs`, `AvailabilityQuerySdk/ResultWriteTests.cs`, `CandidateConsoleAvailability.test.cjs`, `CandidateConsoleIsolation.test.cjs`, `CandidateConsoleServerFixture.cjs`, `CandidateCoreSdk/Program.cs`, `CandidateCoreSdk/Round1Availability.Tests.cs`, `CheckCalendar.Integration.test.cjs`, `README.md`, `helpers/AvailabilityGuardBridge.cjs`, and `helpers/CheckCalendarFixtures.cjs`.

The final-tree overlap matrix was checked explicitly:

| Overlap | Files | Result |
|---|---|---|
| #6 / #8 | `tests/CandidateConsoleIsolation.test.cjs` | Both exact diffs apply cleanly; portable-import change and fixture/assertion additions coexist. |
| #6 / #16 | `tests/CandidateConsoleAvailability.test.cjs` | Both exact diffs apply cleanly; no manual edit. |
| #16 / #18 | `tests/AvailabilityQuery.Tests.ps1` | Both exact diffs apply cleanly; a later version assertion still fails (see below). |
| SDK bridge/helpers | `AvailabilityQuerySdk/CalendarBridge.cs` and `tests/helpers/*` | Separate files; no hunk conflict. Bridge remains synthetic and is not transport-authenticity evidence. |

## Toolchain and execution log

Commands were run from the disposable baseline/combined worktrees. No package restore, dependency installation, Git history fetch, or test weakening was performed.

| Tool | Observed version / result |
|---|---|
| Node.js | `v22.23.5` |
| PowerShell | `7.6.10` |
| .NET SDK | Worktree `global.json` selects `10.0.404`; both SDK projects target .NET Framework 4.8. |
| Mono | Not installed. |
| Time-zone alias | `SE Asia Standard Time` resolves under the available runtime. |

Representative commands:

```text
git apply --check <verified-aggregate-diff>
git apply <verified-aggregate-diff>
node --test tests/CandidateConsolePolicy.test.cjs
node --test tests/CandidateConsoleIsolation.test.cjs
node --test tests/CandidateConsoleAvailability.test.cjs
node --test tests/CandidateConsoleScheduling.test.cjs
node --test tests/AvailabilityFlowHarness.test.cjs
node --test tests/AvailabilityFlowLogic.test.cjs
node --test tests/AvailabilityFlowIntegrity.test.cjs
node --test tests/CheckCalendar.Integration.test.cjs
node --test tests/playwright/request-classification.test.cjs
node tests/CandidateConsoleReferences.Tests.js
pwsh -NoLogo -NoProfile -File tests/Phase5BSecurity.Tests.ps1
pwsh -NoLogo -NoProfile -File tests/AvailabilityQuery.Tests.ps1
pwsh -NoLogo -NoProfile -File tests/AvailabilityFlowPreservation.Tests.ps1
pwsh -NoLogo -NoProfile -File tests/CandidateConsole.Tests.ps1
pwsh -NoLogo -NoProfile -File tests/BsoRsCanonicalSourceFingerprint.Tests.ps1
dotnet run --project tests/CandidateCoreSdk/CandidateCoreSdk.Tests.csproj --no-restore
dotnet run --project tests/AvailabilityQuerySdk/AvailabilityQuerySdk.Tests.csproj --no-restore
```

The two `dotnet run` commands stop at MSB3644: “The reference assemblies for .NETFramework,Version=v4.8 were not found.” Mono is absent, so no SDK assertions ran. No SDK result is represented as passed from compilation or source inspection.

## Baseline versus combined suite results

“Baseline” below is the exact reviewed main tree; “combined” is the disposable overlay of all five pinned PR heads. Counts are test cases, not assertion totals, except where explicitly labeled PowerShell checks.

| Suite | Baseline | Combined | Assessment |
|---|---:|---:|---|
| Candidate Console policy | 36/36 pass | 36/36 pass | Pass on both. |
| Candidate Console isolation | Cannot load Windows-style helper import | 30/31 pass | #6 makes the import portable. One combined failure is an intentionally stale characterization of the old defect, not a new product regression. |
| Candidate Console availability | Cannot load Windows-style helper import | 30/30 pass | Portable import allows the suite to execute; all combined cases pass. |
| Candidate Console scheduling | 39/40 pass | 39/40 pass | Same preserved HTML-manifest pin mismatch on both. |
| Flow harness | 9/9 pass | 9/9 pass | Synthetic harness only. |
| Flow logic | 8/8 pass | 9/9 pass | Combined PR #16 logic cases pass, including the added raw-response handoff checks. |
| Flow integrity | Fails | Fails | Required pinned historical Git object is unavailable; no fallback or substitute used. |
| CheckCalendar integration | 3/13 pass | 3/13 pass | One cache-token mismatch and nine Pending-state failures on both; Graph path is not reached. |
| Request classification | 14/14 pass | 14/14 pass | Pass on both. |
| Candidate Console references | 1/1 pass | 1/1 pass | Pass on both. |
| `Phase5BSecurity.Tests.ps1` | 12 checks pass | 12 checks pass | Offline regression checks only. |
| Canonical source fingerprint | 14 checks pass | 14 checks pass after staging the exact overlay in the disposable worktree | No source changes or staging occurred in the repository branch. |
| `AvailabilityQuery.Tests.ps1` | Fails stale handoff-state assertion | Fails API-version assertion | Exact messages/details below. |
| `AvailabilityFlowPreservation.Tests.ps1` | Fails | Fails | Required historical pre-hardening and hardened Git objects are absent. |
| `CandidateConsole.Tests.ps1` | Fails | Fails | `Cannot bind argument to parameter 'Path' because it is null.` |
| CandidateCoreSdk and AvailabilityQuerySdk | Blocked | Blocked | Both fail before test execution at MSB3644 (.NET Framework 4.8 reference assemblies missing). |

## Failures and classifications

### PR #8 list-scope failures and PR #20 combined result

The exact #6+#8 overlay reproduces the three scoped-list regressions: **28/31** `CandidateConsoleIsolation` cases pass. These are attributed to the #8 behavior under test; they are not silently categorized as baseline passes. The exact #20 overlay makes all three targeted scope assertions pass:

1. **List retrieval:** Expected the server-side list query to include the active Candidate scope and exclude out-of-scope fixture rows. Actual: an unfiltered query (`filter: null`) admitted six fixture rows that were readable by the fixture’s independent server-authorization model. The combined #20 list assertion passes.
2. **Failure paths:** Expected the Candidate scope predicate to remain on initial and direct rereads after 400, 429, and timeout errors. Actual in #6+#8: the rereads used `filter: null`. The combined scoped-failure assertions pass.
3. **Continuation paging:** Expected the scope predicate on both initial and continuation-page requests. Actual in #6+#8: the filter was absent. The combined assertions pass.

The combined suite’s remaining 31st case is an `OBSERVED DEFECT` characterization that expects the old null-filter behavior. It now receives the scoped filter and fails its old expectation. This is intentionally reported as a stale characterization; no test was edited. Its old expected behavior is not treated as an acceptable security property.

The pagination fixture deliberately repeats a Candidate ID on two pages and expects `[id, id]`. It verifies filter and continuation preservation in the fixture, **not** production duplicate-ID de-duplication or real Dataverse paging behavior. Client-side filtering is not server authorization: the fixture models the two separately, and does not prove a live server role boundary.

Search and status predicates are composed into the list query and, in synthetic mode, the Candidate-scope predicate is also applied. This is source/fixture evidence, not proof of server-side authorization in a deployed environment. The NORMAL Create test leaves the detail panel hidden; the separate direct-record selection/open-details path can show it. This observed UI distinction is not evidence that NORMAL creation was rejected or that availability was enabled.

**Attribution:** The three failures are reproduced in the #6+#8 overlay and the corresponding assertions pass with #20 combined. The remaining characterization failure belongs to the old #8 test expectation after #20 changes its observed behavior. Baseline Console suites could not load the helper import, so the #6+#8 comparison is the reproducible pre-#20 test baseline, not a claim that the original main test passed.

### CheckCalendar integration and cache tokens

The integration suite is **3/13** on both baseline and combined trees. One failure is the existing local policy cache-token mismatch:

- Expected HTML reference: `candidate-console-policy.js?v=7969ce5c27f4` (token derived from the overlay source).
- Actual HTML reference: `candidate-console-policy.js?v=fbefadd65caa` (preserved HTML pin).
- Local policy source SHA-256: `7969ce5c27f4210780b31705c35e5e03717512ede02493daa3c8c7f8571084c4`.

The other **nine** cases expect the UI state to match `/pending/i`. Actual: `Availability query could not be started or read. Contact support if this continues.` The assertions fail inside the shared integration exercise before the local Graph/action callback is reached; they provide no Graph or Outlook execution evidence. This includes the simulated Online and Offline paths, 45-minute slot case, malformed/mismatched coverage case, throttled/invalid/time-zone error cases, and two same-ID reference-change characterizations.

**Attribution:** Both the cache mismatch and Pending-state discrepancies occur on baseline and combined trees, so they are not introduced by the five combined PR heads. The cache mismatch was also recorded in the PR #22 report; no owner is assigned here to the remaining baseline Pending-state discrepancy.

The independent #22 cache report’s mismatches remain unresolved and were not normalized:

| Resource | Current overlay source SHA-256 | Preserved HTML / manifest token or pin |
|---|---|---|
| Policy JS | `7969ce5c27f4210780b31705c35e5e03717512ede02493daa3c8c7f8571084c4` | HTML `fbefadd65caa` |
| Main JS | `b28d7392e29ac11cb9e639cec4aeefd4275f4dd953c654e6606af7fc0be9c7f1` | HTML `22c45807a15b` |
| CSS | `c6a22d22af4213cc1a50ec9deb0546603feb4c4eb5be9a501d70b25c98c7c0aa` | HTML `5a70ee6e3a21` |
| HTML | `0c6e464911e4475160ca7b3a913f3a59d669c398a120f6efe8a3b194d3b6f5b3` | Phase 2.2D local manifest pins `a3f9ca6692ffe6d76602b42b9211cceb09b91bb585ba264e04b57c833fb40e14` |
| Environment config template | `bb4ed7a4e0bc173b2388f30f8f595b16ac7a4764a4450d1b73ffe5a3f7a3f9ab` | Target-generated token `21ddcd925916`; the checked-in template is `UNCONFIGURED`, so these are not expected to be equal. |

The remaining HTML cache references are fixed historical pins. The scheduling test’s exact failure is expected `a3f9ca6692ffe6d76602b42b9211cceb09b91bb585ba264e04b57c833fb40e14` but actual source HTML SHA-256 `0c6e464911e4475160ca7b3a913f3a59d669c398a120f6efe8a3b194d3b6f5b3`. Historical pins were preserved. `candidate-console-availability.js` is not loaded by the current Console HTML; this validation does not infer that it is deployed.

**Attribution:** The HTML-manifest failure is unchanged from baseline and is not assigned to one of the five tested PRs. No pin was regenerated.

The cache mismatch and the API contract mismatch below are separate findings. Neither was fixed in this report.

### API contract and remaining PowerShell failures

In the baseline, `AvailabilityQuery.Tests.ps1` fails at: “Installed handoff is distinguished from incomplete genuine identity/provider runtime acceptance.” In the combined overlay it advances to: “Reviewed result API is a discoverable global action with server-side authorization.” The combined contract declares API version **1.0.3**, while the test still expects **1.0.2**. This is an independent contract/test mismatch; no contract or assertion was changed.

**Attribution:** The baseline handoff assertion is pre-existing. The combined version mismatch is present with the #18 contract overlay; it does not establish whether the contract or test is the approved source of truth.

`AvailabilityFlowPreservation.Tests.ps1` cannot verify preservation because its required pre-hardening commit/tree `7a64022e1891607b9d4c789d0f03e1c99640df88` and hardened commit `b658d7502ef9664efa498e4d1a4b54c7242aa934` are absent. `AvailabilityFlowIntegrity.test.cjs` likewise exits with Git status 128 for unavailable pinned history. No fetching, replacement history, skipped guard, or regenerated fingerprint was used.

The missing-history result is a validation-environment blocker on both baseline and combined trees, not a passing preservation result and not attributed to a tested PR.

The combined source fingerprint test required staging the exact overlay within the disposable worktree so its existing Git-based check could see the source tree. It then passed all 14 checks. Nothing was staged in the repository worktree.

### B1 writer-configuration security review

**Executed status:** B1 SDK assertions were source-inspected but **not executed**, because the SDK harnesses stop at MSB3644. No live privilege, configuration, or writer identity was inspected.

The exact #18 source and SDK assertions define these checks:

- Candidate Core resolves one active `os_sr_avq_rwid` definition and one active current value; missing/duplicate/inactive definition or value, default-only configuration (no current value), malformed/noncanonical/empty GUID, requester-as-writer, and read failure reject closed. It compares terminal-row writer identity with the current configured writer; drift rejects old evidence, while a fresh row from a newly rotated writer can be accepted.
- The AvailabilityQuery table guard rejects missing/duplicate/inactive/malformed writer configuration, writer drift from the registration setting, and configuration-read failure. The writer is not allowed to create requester rows or alter caller-owned inputs. Its result-writer write requires a conditional update.
- **Calling-user dependency:** `AvailabilityQueryPlugin` creates its service using `context.UserId`, then calls `CanonicalResultWriterConfiguration.RequireMatch(service, config.ResultWriterUserId)` before both Create and Update validation. A BSO Create therefore has a calling-user read dependency on the environment-variable definition and current value. The SDK fixture models the read and denial, but does not establish a real BSO role’s privileges. This remains a least-privilege/acceptance check; no role grant or live read was made.
- The Candidate Core provider receives a separate configuration-service delegate (`CreateOrganizationService(null)` in the PR #18 overlay), distinct from the caller service used for business-row reads. This is not a reason to grant the BSO Candidate Core or AVQ write privileges.

The synthetic `CalendarBridge` uses in-memory services and JSON-shaped test inputs. Its Graph JSON validation is not Graph transport authenticity. The bridge does not prove trusted Flow provenance, an unforgeable `ProviderResponse`, real Dataverse identity separation, or the B2 security boundary. Do not infer a B2 provenance/security claim from it.

### Graph intervals, response handoff, and writes

**Source and fixture evidence:** baseline Graph source requests 30-minute intervals (16 intervals across 09:00–17:00); #16 changes the configured interval to 15 minutes (32 intervals). The shared interval model supports quarter-hour durations, including a 45-minute slot spanning three intervals. The combined Node Flow logic/harness passes its synthetic checks for the 15-minute request, raw Graph response handoff, reference drift, and sanitized failures.

**Not executed:** the C# `AvailabilityQuerySdk` assertions for 32 Graph intervals, 45-minute slot calculation, writer checks, and one conditional write did not run. `ResultWriteTests` and `GraphScheduleAdapterTests` are source-reviewed only. Their in-memory conditional-write assertions are not Dataverse writes. No live Graph/Outlook call or Flow activation occurred.

The exact #16 flow fixture passes the raw provider-response value to the guarded API, and result-writing code/tests require one conditional write. The integration suite failure prevents those end-to-end fixture cases from reaching the Graph callback. No provider result or schedule write occurred. JSON shape validation alone cannot authenticate the origin of the response.

## GitHub Actions and independent external gates

The recent Actions runs checked for the five PRs reported success: #6 `47013871939`, #8 `47033301971`, #16 `47032283739`, #18 `47034165209`, and #20 `47035061911`. No failed workflow run appeared in the returned relevant runs, so there was no failed-job log to inspect. In-progress runs for unrelated/current work were not treated as outcomes. Separate PR CI successes do not replace this combined offline run or resolve its failures.

The owner-designated disposition of PR #14 remains **BLOCKED**, independently of test status. GitHub state was observed as open/draft and unmerged at the time checked; this report did not alter it.

## Recommendation and remaining gates

**Recommendation: do not call the combined validation green and do not infer availability readiness.** Keep provider operational state false, availability/booking disabled, and Manual Scheduling intact. Keep PR #14 blocked.

Bounded follow-up work, not performed here:

1. Resolve the Pending-state integration mismatch and the separate Console cache-token/source mismatches under an explicitly approved scope. Preserve historical manifests; do not rewrite pins merely to make tests pass.
2. Decide and align the result API version assertion and contract (1.0.2 versus 1.0.3) in a separately reviewed change.
3. Supply the exact historical Flow integrity objects through an approved offline evidence path, or record the preservation check as blocked. Do not substitute or fetch unverified history.
4. Provide an already-approved compatible .NET Framework 4.8 reference pack/Mono offline to execute the SDK assertions; do not install/fetch dependencies under this validation authorization.
5. Review the BSO calling-user environment-variable read dependency against the least-privilege role model. Verify only through a separately authorized non-elevated test; do not silently add privileges.
6. Update the stale PR #8 `OBSERVED DEFECT` characterization only in a separately scoped test change. No assertions were changed here.
7. After those blockers are resolved, repeat the exact combined overlay and run the relevant server authorization, Flow preservation, provider, and writer checks. Any future live Graph, Dataverse, Flow, deployment, or readiness verification requires separate explicit authorization and must preserve the identity, privacy, audit, and ALM gates.

No evidence in this report establishes target configuration, live Flow identity, Graph transport authenticity, Dataverse authorization, B1 runtime acceptance, B2 provenance, or production readiness.
