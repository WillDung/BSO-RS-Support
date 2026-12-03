# P0 Candidate Console Cache Alignment Plan

**Status:** Offline investigation and proposed local-version alignment only. This is not a release approval, build artifact, deployment instruction, or statement of current live bytes.

## Scope and evidence boundary

This investigation was performed on the isolated branch at `e0abacd5205533fb5b8d7b6356e4f989007563f5` (`Initial plan`). The requested main baseline `58d10c0d0c5109679bae8b5f9eb9e6faf6e8beba` exists in the local Git object database; the six checked-in Candidate Console resource hashes at that commit equal the working tree hashes below. PR #16 head `d27f1297f3607382605bf113bbd9cc3cfaa6882c`, PR #8 head `82b74d027b1659df7dd20801f7fd922019db86ee`, and pending PR #20/#18 heads are not local Git objects. They were not fetched or substituted. Read-only GitHub PR metadata, file content, and comments were used for exact-head context where available.

No tenant/PAC authentication, Dataverse reads or writes, live Graph/Outlook calls, Flow activation, resource edits, source/build/test changes, publication, deployment, or artifact generation occurred. No local hash is evidence of deployed bytes. The latest live status cited here is dated 2026-12-02 in [Current State](CURRENT_STATE.md); no live read was made for this report.

Evidence labels used below:

- **Checked-in source/template:** bytes in the repository at the stated baseline.
- **Target-generated configuration:** environment-bound bytes produced outside the repository from explicit target inputs.
- **Historical release evidence:** dated manifest/readback records for a prior release; not proof of present live bytes.
- **Live/deployed state:** only a dated, documented readback; unknown if not established by such evidence.
- **Proposal/open gate:** a recommended future action or an unresolved owner decision, not an implementation.

## Exact local bytes and HTML/cache references

Hashes below were recomputed from the checked-in bytes at the local branch and at the available main-baseline commit. SHA-256 prefixes are the first 12 lowercase hexadecimal characters. HTML/CSS references were read literally; no line-ending or encoding normalization was applied.

| Resource | Current SHA-256 | Current HTML/CSS reference | Relevant pin or boundary |
|---|---|---|---|
| `candidate-console-environment.js` | `bb4ed7a4e0bc173b2388f30f8f595b16ac7a4764a4450d1b73ffe5a3f7a3f9ab` (`bb4ed7a4e0bc`) | HTML uses `?v=21ddcd925916` | Checked-in file is `UNCONFIGURED`, fail-closed template. The normal-mode manifest intentionally uses `EXTERNAL_TARGET_CONFIGURATION`; its previous external configuration hash is `21ddcd925916f2bf56b005335aa05ceaec002dba4f79690688cb14a8a67f979b`, not this template's expected token. |
| `candidate-console-policy.js` | `7969ce5c27f4210780b31705c35e5e03717512ede02493daa3c8c7f8571084c4` (`7969ce5c27f4`) | HTML uses `?v=fbefadd65caa` | Historical normal-mode / 1.0.9 policy pin: `fbefadd65caa40f2e7f50aaeeb06be2b499822a0e7bc8522ebd131c14f61c0fd`. It does not match the current local source. |
| `candidate-console.js` | `e1bf085d82f8eb82d8154658af597242a0d28b8a749c1d6350fdcbbddb5167c6` (`e1bf085d82f8`) | HTML uses `?v=22c45807a15b` | 2.2D local pin: `22c45807a15bc07abf68304a971233123c16211d5d48fbbd9d1cd0deb3dd10ee`; older normal-mode / 1.0.9 pin: `d926e4ddc15ff33524b6cb33582d0bad527294b17eee6a58d8c27015ca9684e8`. Neither is the current local source hash. |
| `candidate-console-availability.js` | `a34c952f01326af6cd7efb1ed021814336b75244c386f0aad0c636ae19c7806a` (`a34c952f0132`) | **No HTML reference** | The 1.0.9 release manifest contains historical source pin `97487ef0c2a6ece4185a2b1d17a76804d9b58535cbeaee3c27b0596fd4ae7921`. The 2.2D local manifest does not include this resource. The five-resource DEV change-set generator does include/copy it. |
| `candidate-console.css` | `c6a22d22af4213cc1a50ec9deb0546603feb4c4eb5be9a501d70b25c98c7c0aa` (`c6a22d22af42`) | HTML uses `?v=5a70ee6e3a21` | 2.2D manifest pin: `5a70ee6e3a218a351a6e546e446f303f8bf95a2b4662c2e5b457bda3f192eacd`; local source differs. |
| `candidate-console.html` | `0c6e464911e4475160ca7b3a913f3a59d669c398a120f6efe8a3b194d3b6f5b3` (`0c6e464911e4`) | Contains the references above | 2.2D local manifest pin: `a3f9ca6692ffe6d76602b42b9211cceb09b91bb585ba264e04b57c833fb40e14`; local bytes differ. |

The HTML references `ClientGlobalContext.js.aspx`, environment, policy, and main JavaScript. It does not reference `candidate-console-availability.js`. The stylesheet link references CSS separately. The integration test at the main baseline loops over environment, policy, main JavaScript, and availability as though all four had HTML script references; its first assertion fails on environment before it reaches the other mismatches.

The checked-in JS, HTML, and CSS files are UTF-8 without BOM and use LF line endings in this clone (no CRLF or bare CR was found). The environment generator writes configuration and generated HTML as UTF-8 without BOM; its source hash is calculated from the exact generated bytes. Line endings, encoding, content, and generation inputs therefore affect exact hashes. No evidence supports normalizing bytes to reconcile a pin; do not normalize or rewrite files to make historical tests pass.

## Manifest and release history inventory

All manifests below use `manifestVersion: 1`; that field versions the manifest schema, not the Candidate Console release. Where a manifest has no product version or date, none is inferred. The frozen Solution input manifest is a separate artifact identity (`os_sr_bso_rs_support` 1.0.0.1, dated 2026-11-03) and is not a replacement for the resource-specific pins.

| Manifest(s) | Scope, version/date, and status |
|---|---|
| [`CANDIDATE_CONSOLE_PHASE_2_2A_RELEASE_MANIFEST.json`](CANDIDATE_CONSOLE_PHASE_2_2A_RELEASE_MANIFEST.json) | `PHASE_2_2A_UNIFIED_ROUND1_UI`; released 2026-11-25 per [ALM record](ALM_DEPLOYMENT.md#phase-22a-controlled-candidate-console-ui-release-2026-11-25). No separate product version field. |
| [`CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_MANIFEST.json`](CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_MANIFEST.json) | `PHASE_2_2B_INTERVIEW_TYPE_SEGMENTED_UI`; `PUBLISHED`, 2026-11-30. Its HTML/CSS/JS pins are the ancestor for 2.2C. |
| [`CANDIDATE_CONSOLE_PHASE_2_2C_LOCAL_MANIFEST.json`](CANDIDATE_CONSOLE_PHASE_2_2C_LOCAL_MANIFEST.json) and [`CANDIDATE_CONSOLE_PHASE_2_2C_RELEASE_MANIFEST.json`](CANDIDATE_CONSOLE_PHASE_2_2C_RELEASE_MANIFEST.json) | `AUTOMATIC_SLOT_DISCOVERY_UX` / `AUTOMATIC_SLOT_DISCOVERY_UI_ONLY`; source snapshot and published release, 2026-11-30. The release manifest retains exact Phase 2.2B ancestry and three-resource pins. |
| [`CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_LOCAL_MANIFEST.json`](CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_LOCAL_MANIFEST.json) and [`CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_RELEASE_MANIFEST.json`](CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_RELEASE_MANIFEST.json) | `UI_POLISH_LOCAL_ONLY` / `UI_POLISH_ONLY`; the release was published and independently read back on 2026-11-30. Historical HTML/CSS/JS readbacks were `18916a06106b62b55669a90bb531ba3bec90e543f77ee02f160e2fd1554fabcc`, `5a70ee6e3a218a351a6e546e446f303f8bf95a2b4662c2e5b457bda3f192eacd`, and `e48fcb905870c5fd84b56d49b2c21a092a56d81c85569599d97a1e44a408b6c9`. The recorded readback is historical; the live rollback was not tested. |
| [`CANDIDATE_CONSOLE_PHASE_2_2D_LOCAL_MANIFEST.json`](CANDIDATE_CONSOLE_PHASE_2_2D_LOCAL_MANIFEST.json) | `MODE_AWARE_AVAILABILITY_WIRING_LOCAL_ONLY`, `LOCAL_ONLY_NOT_DEPLOYED`; dated local-source context is 2026-12-01. It pins only HTML/CSS/main JS to `a3f9ca6692ffe6d76602b42b9211cceb09b91bb585ba264e04b57c833fb40e14`, `5a70ee6e3a218a351a6e546e446f303f8bf95a2b4662c2e5b457bda3f192eacd`, and `22c45807a15bc07abf68304a971233123c16211d5d48fbbd9d1cd0deb3dd10ee`; it is not an approval to update those pins. |
| [`CANDIDATE_CONSOLE_NORMAL_REFERENCES_RELEASE_MANIFEST.json`](CANDIDATE_CONSOLE_NORMAL_REFERENCES_RELEASE_MANIFEST.json) and [`CANDIDATE_CONSOLE_MODE_BINDING_RELEASE_MANIFEST.json`](CANDIDATE_CONSOLE_MODE_BINDING_RELEASE_MANIFEST.json) | Both use `NORMAL_REFERENCE_SELECTORS_ONLY`; the first has `createdOn: 2026-11-12`, and the binding follow-up also has `createdOn: 2026-11-12`. The latter records `PUBLISHED_AND_VISIBLE_NORMAL_BINDING_VERIFIED`. They pin an earlier HTML/JS pair. |
| [`CANDIDATE_CONSOLE_NORMAL_MODE_RELEASE_MANIFEST.json`](CANDIDATE_CONSOLE_NORMAL_MODE_RELEASE_MANIFEST.json) | `NORMAL_MODE_SINGLEUSERDEV_PRESERVING`, `DEPLOYED_ENABLED_READBACK_VERIFIED`; its deployment record is observed 2026-11-17 and uses Candidate Core 1.0.9.0. It pins policy `fbefadd65caa…` and main JS `d926e4ddc15f…`; config and HTML are explicitly external target-generated bytes. |
| [`CANDIDATE_CONSOLE_NORMAL_ONLY_RELEASE_MANIFEST.json`](CANDIDATE_CONSOLE_NORMAL_ONLY_RELEASE_MANIFEST.json) | `NORMAL_ONLY_OWNER_UI`, `DEPLOYED_PUBLISHED_READBACK_VERIFIED`, dated 2026-11-18 in [ALM](ALM_DEPLOYMENT.md#normal-only-owner-facing-candidate-console-2026-11-18). HTML is external-target HTML; JavaScript pin is `e75debd7bf87…`. |
| [`CANDIDATE_CORE_NORMAL_CREATE_1.0.9_RELEASE_MANIFEST.json`](CANDIDATE_CORE_NORMAL_CREATE_1.0.9_RELEASE_MANIFEST.json) | Candidate Core package 1.0.9 / assembly 1.0.9.0; manifest created 2026-11-16, with deployment evidence observed 2026-11-16/17. It records historical Console policy/main/availability hashes `fbefadd65caa…`, `d926e4ddc15f…`, and `97487ef0c2a6…`; target HTML/config hashes are held externally. |
| [`CANDIDATE_CORE_PAGINATION_1.0.10_RELEASE_MANIFEST.json`](CANDIDATE_CORE_PAGINATION_1.0.10_RELEASE_MANIFEST.json), [`CANDIDATE_CORE_RECORD_CALL_1.0.11_RELEASE_MANIFEST.json`](CANDIDATE_CORE_RECORD_CALL_1.0.11_RELEASE_MANIFEST.json), [`CANDIDATE_SCHEDULING_UI_RELEASE_MANIFEST.json`](CANDIDATE_SCHEDULING_UI_RELEASE_MANIFEST.json), [`CANDIDATE_ROUND1_1.0.12_RELEASE_MANIFEST.json`](CANDIDATE_ROUND1_1.0.12_RELEASE_MANIFEST.json), and [`CANDIDATE_ROUND1_1.0.13_RELEASE_MANIFEST.json`](CANDIDATE_ROUND1_1.0.13_RELEASE_MANIFEST.json) | Historical Candidate Core/Console bundles: pagination 1.0.10 (`CANDIDATE_LIST_PAGINATION_AND_ANSWERED_TO_SCHEDULING`), Record Call 1.0.11 (`RECORD_CALL_CORRECTION_1.0.11`), provider-blocked scheduling UI (`ROOM_TA_SCHEDULING_UI_PROVIDER_BLOCKED`), Round 1 1.0.12 (`ROUND1_ENGINE_AND_UI_PROVIDER_BLOCKED_1.0.12`), and manual fallback 1.0.13 (`ROUND1_AUTHORIZED_MANUAL_FALLBACK_1.0.13`). The associated deployment receipts are dated 2026-11-18 in [Current State](CURRENT_STATE.md); some manifest `release.status` fields describe preparation rather than the later receipt. Their HTML often uses `EXTERNAL_TARGET_HTML` and a separate template hash. |
| [`CANDIDATE_MANUAL_SAVE_FEEDBACK_RELEASE_MANIFEST.json`](CANDIDATE_MANUAL_SAVE_FEEDBACK_RELEASE_MANIFEST.json) and [`CANDIDATE_MANUAL_SAVE_VALIDATION_RELEASE_MANIFEST.json`](CANDIDATE_MANUAL_SAVE_VALIDATION_RELEASE_MANIFEST.json) | Separate 1.0.13 Console-only corrections, dated 2026-11-18 in [Current State](CURRENT_STATE.md#manual-save-input-validation-correction-2026-11-18); feedback and input-validation scopes. Their HTML is target-bound; JS pins are `f4194615b48cf6828e031b06178d60f0242a60c255de12ffd66625863f2f718f` and `5beb8f216ae4e17cebd902932ad078a31519119b9ccd0948c8957c58b609ae89`. |
| [`RELEASE_INPUT_MANIFEST.json`](RELEASE_INPUT_MANIFEST.json) | Frozen whole-Solution source identity, schema version 1, Solution 1.0.0.1, status `FROZEN_OFFLINE_SOURCE_INPUTS_NOT_A_RELEASE_APPROVAL`. It records the 2026-11-03 managed artifact identity and older Console inputs; it is not permission to rebuild or replace Console pins. |

No manifest authorizes replacing another manifest's content or hash. Preserve every existing release manifest, ancestor, historical pin, external-target marker, and rollback record byte-for-byte.

## Discrepancies and independent blockers

### PR #16 — cache alignment follow-up

The owner-reviewed PR #16 head is `d27f1297f3607382605bf113bbd9cc3cfaa6882c`, based on the stated main commit. Its exact-head report records:

- Policy local `7969ce5c27f4…` versus HTML and historical manifest `fbefadd65caa…`.
- Main local `e1bf085d82f8…` versus HTML/2.2D pin `22c45807a15b…` and older normal-mode manifest pin `d926e4ddc15f…`.
- Integration/cache suite 12/13, leaving the policy mismatch; no HTML/manifest rewrite was made.
- The updated cache test checks policy and main as source scripts and separately recognizes the environment token as target-bound configuration. It no longer requires `candidate-console-availability.js` to have an HTML cache reference.

The availability omission is structurally justified for an **HTML cache-token** check: the current HTML does not load that script, the checked-in configuration generator states that the standalone availability panel is retired, and the 2.2D manifest excludes it. The omission does not establish that the source file is irrelevant or integrity-checked in every packaging path: the DEV change-set still stages it, and the 1.0.9 manifest has a prior pin. Proposed coverage is to keep HTML reference validation limited to scripts actually referenced by HTML, and independently validate the availability source bytes only when an approved artifact manifest includes it. If the file is intentionally retired from a future artifact, test that boundary explicitly rather than adding an unjustified HTML reference or silently dropping source-integrity coverage.

The same PR #16 follow-up reports two **independent** blockers: `AvailabilityQuery.Tests.ps1` asserts result API version `1.0.2` while the current local result API contract is `1.0.3`; and Flow integrity tests require 128 historical Git commits/trees not available in the local object database. Neither is a cache-token fix. No fetch, version assertion edit, pin substitution, test skip, or replacement of historical pins is proposed.

### PR #8 — Phase 2.2D source/fixture evidence

PR #8 head `82b74d027b1659df7dd20801f7fd922019db86ee` changes only test fixtures, not the Console resources. Its latest report preserves three initial Candidate-list-scope failures (28/31 Isolation) as source regressions and reports Scheduling 39/40, with the remaining Phase 2.2D HTML pin `a3f9ca6692ff…` versus local HTML `0c6e464911e4…`. This confirms the mismatch is not a reason to edit that manifest. CSS and main-JS source also differ from the 2.2D pins as the byte table shows. The pending approved Candidate List correction is separate from this report.

### Live-state limit

The 2026-11-30 2.2C polish record documents historical current/published/served hashes and cache-reference verification for HTML/CSS/JS. The 2026-12-02 [Current State](CURRENT_STATE.md#phase-22d-owner-authorized-live-follow-up-2026-12-02-1414-1416-utc) reports older live availability/environment/policy resource versions and states that 2.2D configuration is not deployed; it does not supply a fresh complete byte readback for all six resources. Therefore present live bytes for this report are **unknown**. Do not infer them from local hashes, old manifests, resource version numbers, or the local-only 2.2D snapshot.

## Packaging, generation, cache, and rollback procedure

- [`New-BsoRsCandidateConsoleEnvironmentConfig.ps1`](../scripts/New-BsoRsCandidateConsoleEnvironmentConfig.ps1) validates explicit configuration inputs and writes both generated config and matching HTML outside the repository. Target-bound configurations require explicit HTTPS origin and IDs; generated content stays external. The generated environment script's SHA-256 supplies the HTML query-string prefix. The checked-in `UNCONFIGURED` template is not a substitute for target-bound configuration.
- [`New-BsoRsCandidateConsoleDevChangeSet.ps1`](../scripts/New-BsoRsCandidateConsoleDevChangeSet.ps1) validates a five-resource baseline and mapping, then stages HTML, generated config, policy, main JS, and availability JS into an external directory. The resulting set is marked not deployment-ready. Its source list is broader than the active HTML script references; this explains why source-set membership alone cannot establish that an HTML cache token should exist.
- [`Deploy-BsoRsCandidateConsole.ps1`](../scripts/Deploy-BsoRsCandidateConsole.ps1) accepts allowlisted historical Phase 2.2B/2.2C/polish release manifests, verifies source/ancestor/scope and exact resource identities, and uses conditional resource writes and exact-ID scoped publication. This does not authorize applying a stale manifest or pin to the current source.
- The [rollback plan](ROLLBACK_PLAN.md) and [ALM rules](ALM_DEPLOYMENT.md) require exact prior bytes, fresh component baselines/ETags, scoped publication, and readback. They prohibit Publish All and automatic retry/rollback; a documented backup is not a tested live restore. Any new release requires fresh, separately authorized gates.

No general JavaScript compilation step is identified for these web resources; cache tokens are raw SHA-256 prefixes, not bundle/build identifiers. Current local bytes use UTF-8 without BOM/LF, and the PowerShell generator explicitly writes UTF-8 without BOM. Exact output can still change with source bytes, generated configuration values, HTML template bytes, and newline representation. A future alignment must hash the exact final artifact bytes on the chosen toolchain and record the tool/runtime; it must not convert line endings or encoding to satisfy a historical pin.

## Proposed minimal alignment sequence (not authorized implementation)

1. **Wait for source dependencies and decisions.** Review the approved Candidate List correction from issue #19 / PR #20 before selecting Console source. Coordinate separately with issue #17 / PR #18 and its remaining B2 trusted-completion research. PR #16's 15-minute source changes and the unrelated three #8 scope regressions must remain separately reviewable. Do not merge or copy another PR's files in this task.
2. **Freeze the local source boundary after those changes are accepted.** Record the exact source commit and resource set. Decide whether availability JS is still in the artifact; if yes, include its approved source hash in that new artifact's integrity checks even if it is not HTML-loaded. Identify which resources are executable HTML references, which are external target-generated config, and which are not part of the selected artifact.
3. **Generate only an offline local candidate outside the repository.** Use the existing configuration-generation path with explicitly chosen safe configuration inputs and output directory outside the repo (for an unbound template, the existing generator's `UNCONFIGURED` mode). Recompute full SHA-256 values from raw final bytes; derive 12-character cache tokens only for actual HTML/CSS references. Do not use tenant identifiers or configuration values from memory, and do not run the target-bound DEV change-set generator without an authorized external baseline and target inputs.
4. **Review a new additive manifest only after authorization.** If the owner approves a new candidate/release identity, create a separate manifest with its own scope, parent/ancestor, explicit status, toolchain/source identity, exact resource set, full hashes, cache references, and a separately approved release version/date. Preserve historical manifests and pins exactly; never make a hash update solely to satisfy a test. No version is selected by this plan.
5. **Accept integrity before any release activity.** Validate exact references for every script/stylesheet actually loaded, independently cover any non-HTML packaged JS, validate generated configuration against its explicit classification, and preserve the tests' negative security assertions. Resolve and rerun the independent API-version and historical Flow-integrity blockers without weakening their checks. Run the exact offline scheduling, integration, and release-manifest suites on the approved source tree; mocks/fixtures are not runtime acceptance.
6. **Keep release/rollback as a separate authorization gate.** Before any future write, require fresh target identity, exact resource scope, current/published/served evidence, protected prior bytes, component ETags, owner coordination, and an authorized release procedure. A rollback candidate is the exact previously verified artifact selected by the owner; establish that it is available and matches a fresh baseline first. Restore only scoped components with fresh ETags and verify readback. Do not treat this report or historical 2.2C readback as present rollback readiness.

### Acceptance and stop matrix

| Gate | Acceptance evidence | Stop condition |
|---|---|---|
| Source dependency | Approved source changes and exact commit recorded; Candidate List and trusted completion dependencies reviewed | PR #19/#20 or required B2 review unresolved |
| Artifact boundary | Owner-selected resource set distinguishes HTML-loaded files, generated configuration, and packaged but unreferenced JS | Availability JS inclusion or effective use remains undecided |
| Byte integrity | Full hashes recomputed from exact final bytes; 12-character tokens equal exact referenced asset hashes; prior pins unchanged | Any mismatch, normalization, stale pin, or source/test version ambiguity |
| Offline tests | Focused suites pass on the selected source with exact command, toolchain, and case counts; failures are classified, not skipped | API 1.0.2/1.0.3 assertion or historical Flow history failure remains unresolved |
| Release identity | Separately approved additive manifest, scope, version/date, and parent; no edits to historical manifests | No explicit owner approval or target configuration absent |
| Rollback readiness | Exact prior artifact and bytes verified against fresh baseline; fresh ETags and scoped recovery plan approved | Prior artifact unavailable, live baseline not read, or recovery untested |
| Runtime/deployment | Separate explicit authorization and full target-specific gates; no claim from offline mocks | Any tenant, Flow, Graph, booking, or production gate not approved |

## Offline validation performed for this report

These are local baseline checks, not PR #16/#8 CI results, live availability acceptance, or a release go/no-go:

| Command/evidence | Result |
|---|---|
| `sha256sum` over six local resources; `git show 58d10c0…:<path>` hashes | All six local hashes equal the available main-baseline object; exact full hashes are in the first table. |
| Raw byte encoding/line-ending inspection | All six checked-in files are UTF-8 without BOM and LF-only in this clone. |
| `node --test tests/CheckCalendar.Integration.test.cjs` | **3/13 pass, 10 fail.** The first failure is environment-template hash versus target-config token (`bb4ed7…` vs `21ddcd…`). Nine additional integration cases stop at fixture/source-contract mismatch (`Pending` expected; fail-closed “could not be started or read” actual). This is the main-baseline test file, not PR #16's exact-head version. |
| `node --test tests/CandidateConsoleScheduling.test.cjs` | **39/40 pass.** The failure is the existing 2.2D local manifest HTML pin `a3f9ca…` versus local HTML `0c6e…`; no pin was changed. |
| `node --check` for local main, policy, and availability JS | Passed. |
| `node --test tests/AvailabilityFlowHarness.test.cjs tests/AvailabilityFlowLogic.test.cjs` | **17/17 pass** using offline fixtures; not real Flow/runtime acceptance. |
| `TEMP=/tmp pwsh -NoLogo -NoProfile -File tests/CandidateConsoleReleaseManifest.Tests.ps1` | Fails on existing pinned-source mismatch: `CANDIDATE_CONSOLE_PHASE_2_2C_SOURCE_HASH_MISMATCH:os_/bso/candidate-console.css`. An initial invocation without `TEMP` also stopped because this host does not define `$env:TEMP`; the retry used `/tmp`. |
| `pwsh -NoLogo -NoProfile -File tests/AvailabilityQuery.Tests.ps1` | Fails at its existing “Installed handoff is distinguished…” status assertion. PR #16's exact-head report separately identifies the independent API version assertion of 1.0.2 versus the local 1.0.3 contract. |
| `node --test tests/AvailabilityFlowIntegrity.test.cjs` and `pwsh -NoLogo -NoProfile -File tests/AvailabilityFlowPreservation.Tests.ps1` | Both stop because pinned historical commit/tree evidence is unavailable locally (128 commit checks in the JS suite). No fetch or fallback was attempted. |
| GitHub Actions run list and relevant job logs | No failed run appeared among the 17 listed runs. The current PR #21/#19/#17 tasks were in progress; the completed related runs #13/#11 were Copilot-agent sessions, not repository test workflows. Their retrieved logs contain no test-suite result, so no CI pass/fail is claimed. |

`Manual Scheduling` remains preserved. `IsOperational` remains false. Availability execution, Confirm Booking, and Online schedule writes remain disabled. No release, deployment, live-state, or runtime acceptance claim is made.

## Owner decisions required

1. Confirm the final approved source commit and resource set after PR #19/#20 and relevant #17/#18/#16 review.
2. Decide whether `candidate-console-availability.js` remains in a future packaged artifact; if included, authorize a distinct integrity check that does not falsely require an HTML cache reference.
3. If an additive manifest/release is desired, approve its exact scope, identity, version/date, and candidate-to-release boundary. This report assigns none.
4. Separately resolve the API contract test version discrepancy and obtain the historical Flow test evidence through an authorized means; neither issue is permission to change a pin.
5. Provide separate release and rollback authorization only after the acceptance matrix passes. No deployment authorization is implied here.
