# ALM and Deployment

## Phase 2.2C polish corrective release (published)

The [polish release manifest](CANDIDATE_CONSOLE_PHASE_2_2C_POLISH_RELEASE_MANIFEST.json) descends from the verified Phase 2.2C publication. On 2026-11-30, three conditional PATCHes and one exact-three-ID scoped `PublishXml` each returned HTTP 204, with no retries. Independent current, published and served readbacks verified the pins and cache references. See [Current State](CURRENT_STATE.md#phase-22c-ui-polish-and-phase-22d-readiness) for hashes, backup limitations and pending owner browser acceptance.

The existing deployer supports exact matching approved drafts and conditional PATCHes of ancestor-matching resources. Do not rerun this completed release: any subsequent write requires a separately validated plan, valid authorization, fresh coordination, backup and concurrency checks. Never use Publish All or automatic rollback.

## Minute-precise Scheduling UI recovery

The existing publisher now has an explicit restore route for the minute-precise UI backup. It is not part of forward-publication approval and has not been live-tested. Before any restore, obtain a separate owner decision in the current Git history under a `Minute-precise Scheduling UI rollback (OWNER AUTHORIZED, YYYY-MM-DD)` heading. The decision must identify VN LMV IT Production, the exact HTML/CSS/JavaScript resource names, and authorize restore. The publisher checks that commit is present in the current history and that the required scope is present in its `PRODUCT_DECISIONS.md` additions.

An approved owner decision and a blocked release status are compatible: owner approval does not make an unqualified release ready. Preserve the approval while preflight, coordination, backup, target, or concurrency gates remain unverified.

The restore route verifies the read-only backup manifest and bytes against the release pin, requires the currently published/current/served resources to match the exact minute-precise candidate with no drafts, obtains fresh row ETags, conditionally restores only the three pinned WebResources, and issues one exact-ID WebResource-only `PublishXml`. It journals before dispatch, verifies current/published/served readback, and stops without retry on any uncertain outcome. A failed or ambiguous restore requires read-only reconciliation; never invoke restore again blindly.

An authorized future restore uses `Deploy-BsoRsCandidateConsole.ps1` with `-RestoreFromRecoveryBackup -Apply -RefreshExisting`, the PUBLISHED minute-precise release manifest, its exact external `backup-manifest.json`, a new evidence path, the three exact resource names, and the separate rollback-approval commit hash. Supply the verified target arguments already required by the script. Do not use this route unless a separate rollback decision exists and the manifest, backup, target, resource state, hashes and fresh ETags all pass.

## Minute-precise Scheduling UI Production publication

**Published and readback-verified on 2026-12-08.** The release manifest records the bounded owner-confirmed window, fresh preflight and backup hashes, exact three-resource scope, Apply journal hash, HTTP outcomes, published versions, and current/published/served hashes. The guarded forward Apply performed three conditional WebResource PATCHes (HTTP 204 each) and one exact-three-resource `PublishXml` (HTTP 204), with zero retries and no Site Map or Publish All operation. No further forward publication is authorized by this receipt; any future change needs its own release evidence and applicable approval. LIVE rollback remains untested and requires separate owner approval and fresh ETags.

## Scheduling UI 2.4 and Graph availability candidate

The [2.4 release manifest](CANDIDATE_CONSOLE_SCHEDULING_2_4_RELEASE_MANIFEST.json)
is `BLOCKED_PREDEPLOY_GATES_NOT_VERIFIED`. It descends from the published 2.3
release, pins exactly the Candidate Console HTML/CSS/JavaScript, and keeps external
booking disabled. Its candidate runtime prerequisites are Core `os_sr_cact` 1.0.19.0
and Availability Query `os_sr_avqg` 1.0.4.0. The guarded publisher checks both
package-backed assembly versions, exact WebResource identities and hashes, the 2.3
published baseline, current ETags, rollback backup, and scoped PublishXml. A matching
assembly version is a compatibility gate, not evidence of server package bytes.
The existing publisher also supports an explicit `-Scheduling24UiOnlyCompatibility`
profile for installed Core 1.0.16 / AVQ 1.0.3. It disables availability requests and
provider operation while retaining manual scheduling; it does not qualify Graph or
enable external booking.

The owner-approved provider is Microsoft Graph `getSchedule`; that decision is not
Flow update or activation approval. The existing Stage B assessment
([method report](P0_SLICE_2A_STAGE_B_FLOW_UPDATE_METHOD.md)) remains blocked for the
complete state-preserving update. The later
[Workflow concurrency proof](P0_SLICE_2A_WORKFLOW_CONCURRENCY_PROOF.md) establishes
that the Workflow table's optimistic concurrency is enabled and supports the exact-ETag
concurrency sub-outcome when freshly verified. It does not prove that the proposed
`clientdata` update preserves this Flow's definition, OFF state, installation identity,
owner, bindings, privacy settings, or Solution membership. Do not treat the
illustrative `If-Match` request as an executable Flow update or restore procedure.
Both remain blocked pending the bounded preservation/readback evidence and separate
action-specific approval. No Flow mutation or runtime request is authorized by this
candidate.

The latest read-only Production qualification is recorded in
[Current State](CURRENT_STATE.md#final-scheduling-production-release-qualification-2026-12-08-read-only).
Production remains at Core 1.0.16.0 and AVQ 1.0.3.0. On 2026-12-08 the publisher's
manual-only compatibility preflight passed read-only against those assembly versions.
It captured all three 2.3 baseline resources, their ETags, hashes, served readback,
and zero drafts. The snapshot SHA-256 is
`bd0483471736695512d859536554fca88aa9757b6452aa9f88805b356672ec00`; the external
rollback manifest SHA-256 is
`729ec25eae9be914d8fe1cd3f13dcd62a1d94183d8ef191407766dfbc6a5231c`. Evidence is
preserved under `session-state/files/scheduling24-ui-rollback-20261208/`. No UI
publication was attempted; the manifest is still blocked pending a new owner approval
and exclusive window. Do not interpret local package hash pins as installed-byte
verification or as completed target-bound backend manifests.

The Flow was observed as `Draft/Draft` and OFF. Its read-only action inventory showed
a Graph `getSchedule` action with 30-minute coverage and a terminal `ProviderResponse`
expression containing `Find_meeting_times`; the action-list output did not conclusively
map that reference to the Graph action. Production Graph-to-schema-v2 handoff is
therefore unverified. The local candidate now uses the existing Graph connection
reference, 15-minute coverage, and passes the raw response to
`os_sr_avq_complete.ProviderResponse`, where the server-side adapter validates exact
`scheduleItems` timestamps. This does not establish deployed state or runtime
acceptance. The existing connection reference being Active does not establish
effective runtime identity or credential usability. The Flow update method still
lacks proof that a supported conditional write preserves the complete definition and
protected metadata. No Flow mutation, activation, Graph request, or provider runtime
acceptance occurred.

Once separately approved, the visible UI-only route may proceed independently of
Graph activation and backend package deployment:

1. Obtain new owner approval and an exclusive publishing window for exactly the
   Console HTML, CSS, and JavaScript WebResources. The 2026-12-08 snapshot and backup
   are evidence, not publication authorization. Run the existing publisher with
   `-Scheduling24UiOnlyCompatibility`; refresh and validate ETags immediately before
   Apply, then use the guarded exact-three-resource publication and scoped readback.
   Do not update Core, AVQ, Flow, configuration, sitemap, or booking.
2. For Core 1.0.19, use the retained manifest-pinned Core 1.0.16 package as the
   candidate rollback, while retaining the limitation that server package bytes are
   unavailable. For AVQ 1.0.4, first bind one retained AVQ 1.0.3 package to the
   installed release through authoritative deployment evidence; local copies have
   different hashes. Then prepare target-bound manifests and run only the existing
   updater's `Plan` and read-only `Preflight` until all topology, membership, security,
   and rollback gates pass. Do not rebuild the unchanged candidate artifacts.
3. Keep `os_sr_avchk` OFF. Preserve and compare its full definition, owner, Solution
   membership, connection bindings, privacy settings, and ETag. Reconcile Production
   action bindings against the local candidate's Graph-to-`ProviderResponse` route and
   15-minute coverage. Update only reviewed `clientdata` through a supported method
   proven to enforce the exact ETag. If the preservation/concurrency method remains
   unproven, stop; do not use a wildcard precondition or whole-Solution import.
4. Separately authorize the Flow update and later activation of only `os_sr_avchk` for
   a controlled synthetic, read-only availability test. Verify effective Graph
   identity, credential usability, exact `scheduleItems`, and schema-v2 result
   handoff. No event, invitation, Candidate write, or booking is in scope. On an
   ambiguous outcome, stop for separately authorized read-only reconciliation.

The existing UI preflight command is read-only. Replace placeholders only with freshly
verified target values and external evidence paths:

```powershell
$resources = @('os_/bso/candidate-console.html', 'os_/bso/candidate-console.css', 'os_/bso/candidate-console.js')
$manifest = (Get-Item -LiteralPath .\docs\CANDIDATE_CONSOLE_SCHEDULING_2_4_RELEASE_MANIFEST.json).FullName
& .\scripts\Deploy-BsoRsCandidateConsole.ps1 `
  -DevelopmentSourceAhead -RefreshExisting -Scheduling24UiOnlyCompatibility `
  -CandidateConsoleScheduling24ReleaseManifestPath $manifest `
  -RefreshResourceNames $resources `
  -BaselineSnapshotPath '<external-snapshot.json>' `
  -RecoveryBackupOutputDirectoryPath '<external-backup-directory>' `
  -EnvironmentName 'VN LMV IT' `
  -OrganizationUrl '<freshly-owner-confirmed-organization-url>' `
  -ExpectedEnvironmentId '<freshly-verified-environment-id>' `
  -ExpectedOrganizationId '<freshly-verified-organization-id>' `
  -EvidencePath '<external-preflight-evidence.json>'
```

For the UI-only compatibility profile, the publisher may be invoked after the UI
gates alone pass: confirm installed Core 1.0.16 / AVQ 1.0.3 compatibility, obtain
current owner approval and an exclusive publication window, capture fresh resource
hashes/ETags and rollback bytes, and set the profile-specific release manifest to
`READY_FOR_DEPLOYMENT`. Graph identity, Flow activation, and backend deployment are
not prerequisites for this UI-only path because availability and external booking
remain disabled. The normal Scheduling 2.4 profile still requires its backend and
provider gates.

```powershell
& .\scripts\Deploy-BsoRsCandidateConsole.ps1 `
  -Apply -RefreshExisting -DevelopmentSourceAhead -Scheduling24UiOnlyCompatibility `
  -CandidateConsoleScheduling24ReleaseManifestPath $manifest `
  -RefreshResourceNames $resources `
  -ExclusivePublishingWindowConfirmed `
  -RecoveryBackupManifestPath '<external-backup-directory>\backup-manifest.json' `
  -EnvironmentName 'VN LMV IT' `
  -OrganizationUrl '<freshly-owner-confirmed-organization-url>' `
  -ExpectedEnvironmentId '<freshly-verified-environment-id>' `
  -ExpectedOrganizationId '<freshly-verified-organization-id>' `
  -EvidencePath '<external-apply-journal.json>'
```

It must publish only the three pinned WebResources and stop without retry on
uncertainty. A future restore, never automatic, requires an independent rollback
decision/commit, exact external backup, fresh target verification and conditional
ETags:

```powershell
& .\scripts\Deploy-BsoRsCandidateConsole.ps1 `
  -Apply -RestoreFromRecoveryBackup -RefreshExisting `
  -CandidateConsoleScheduling24ReleaseManifestPath $manifest `
  -RefreshResourceNames $resources `
  -RecoveryBackupManifestPath '<external-backup-directory>\backup-manifest.json' `
  -RollbackApprovalCommit '<separate-owner-rollback-decision-commit>' `
  -EnvironmentName 'VN LMV IT' `
  -OrganizationUrl '<freshly-owner-confirmed-organization-url>' `
  -ExpectedEnvironmentId '<freshly-verified-environment-id>' `
  -ExpectedOrganizationId '<freshly-verified-organization-id>' `
  -EvidencePath '<external-rollback-journal.json>'
```

### Existing Graph connection operator check

Before any separately approved live read-only provider test, use the existing
Power Automate connection only:

1. In Power Automate, select `VN LMV IT — PRODUCTION`, open Solutions >
   `os_sr_bso_rs_support` > Connection references, and inspect
   `new_sharedwebcontents_8b646`.
2. Confirm its connector is HTTP with Microsoft Entra ID, its status is Connected,
   and its underlying account is the already-authorized Microsoft 365 identity.
   Verify the identity privately; do not record its UPN or credentials in Git.
3. If the existing connection requires authentication, use Reconnect for that
   existing connection and authenticate as the already-authorized account. Do not
   create or remap a connection, grant consent or permissions, or switch identities.
   Stop if the identity or usable authentication cannot be confirmed.
4. Leave `os_sr_avchk` OFF. Reconnection is not a Flow update or provider test.
   Runtime validation still needs its separate action-specific approval, supported
   state-preserving Flow update method, approved synthetic mailboxes, and controlled
   read-only test plan.

## Phase 2.2C manifest-driven deployer preparation

**Status: PUBLISHED AND INDEPENDENTLY VERIFIED; OWNER BROWSER ACCEPTANCE PENDING.** The separate [Phase 2.2C release manifest](CANDIDATE_CONSOLE_PHASE_2_2C_RELEASE_MANIFEST.json) pins the HTML/JavaScript/CSS, exact three stable WebResource IDs, source hashes and cache tokens to the independently verified Phase 2.2B published ancestor. The [Candidate Console deployer](../scripts/Deploy-BsoRsCandidateConsole.ps1) accepts the allowlisted Phase 2.2B, 2.2C and polish manifests; it validates source, ancestor, UI contract, release scope and exact resource identities, and retains conditional ETag writes, the no-PATCH publish-only continuation, and exact-ID `PublishXml`. Phase 2.2A and 2.2B release history is unchanged.

An earlier apply stopped before any LIVE write with `CANDIDATE_CONSOLE_PHASE_2_2B_WINDOW_EVIDENCE_INVALID`: manifest ISO timestamps became `DateTime` objects and were cast to locale-formatted strings before offset validation. The local fix preserves JSON strings and rejects missing or duplicate coordination fields; invariant offset-aware comparisons and the 15-minute freshness gate remain unchanged.

The owner provided fresh coordination observed at `2026-11-30T20:26:10.6227362+07:00`; immediate PAC identity, exact resource/solution scope, baseline, source, ETags and rollback checks passed. Three conditional PATCHes and one exact-three-ID scoped `PublishXml` each returned HTTP 204, with zero retries. Independent current, published and served readbacks at `2026-11-30T13:30:54.3330360Z` matched the 2.2C source hashes and cache references. The deployment journal SHA-256 is `bfe1139eb399e1e3820bec8c7cc4db390250b6ee752ed907795e6fd3537ed344`; independent readback evidence SHA-256 is `9ce547147f60eba56e7415d46134290cfcdf4dad6780960e44b090d5571db73f`. See [Current State](CURRENT_STATE.md#phase-22c-automatic-slot-discovery-ui-published-acceptance-pending) for resource versions and hashes. No business writes, provider calls, invitations or unrelated changes were dispatched.

The earlier read-only execution exposed local baseline, recovery-property and exact-resource ordering defects. The helper and focused offline tests were corrected before the successful release.

For any later release, obtain a fresh owner/admin attestation covering interactive makers, automated deployment jobs, solution imports, and other publishers immediately before any write. The attestation must be under 15 minutes old when checked. Read-only preflight and backup capture do not require that attestation; repeat the read-only helper with a new external snapshot and backup path without asserting an exclusive window. Repeat all live and concurrency checks immediately before any write.

The immediate pre-deployment reconciliation matched all three Phase 2.2B current/published/served hashes and versions with no selected-resource drafts and no writes. The pinned backup was independently verified; its manifest SHA-256 is `ddecdbd01d8fa66d23e78fc7203e8430f159d3b72dc29d02ef91fa0084911a1f`. It does not prove a LIVE restore.

Offline validation passed: `CandidateConsoleReleaseManifest.Tests.ps1` **56 scenarios**, `CandidateConsole.Tests.ps1` **107 checks**, scheduling Node **37/37**, and JavaScript syntax checks. `BsoRsReleaseSource.Tests.ps1` still fails its existing `P0 adds only the exported Reference Admin role root` assertion; this Phase 2.2C change does not touch Solution, security-role or P0 files. The focused test suite uses synthetic snapshots only.

### Historical owner-controlled LIVE continuation

The following steps describe the completed Phase 2.2C release. Do not rerun them against the published release without a separately validated plan and fresh gates.

1. Reconfirm the intended VN LMV IT target and active connection identity; independently verify the app `srapp`, Solution `os_sr_bso_rs_support`, and the three pinned WebResource IDs. Supply the verified environment/org IDs to the helper through the required parameters; do not copy them into tracked documentation.
2. Before any write, run the helper in read-only source-ahead mode with a new external snapshot, backup directory and evidence path. This read-only command does not claim an exclusive publishing window. Run in PowerShell 7.4 or later and replace only the bracketed paths/identity values below with verified values:

   ```powershell
   $resources = @('os_/bso/candidate-console.html', 'os_/bso/candidate-console.css', 'os_/bso/candidate-console.js')
   $manifest = (Get-Item -LiteralPath .\docs\CANDIDATE_CONSOLE_PHASE_2_2C_RELEASE_MANIFEST.json).FullName
   & .\scripts\Deploy-BsoRsCandidateConsole.ps1 `
     -DevelopmentSourceAhead -RefreshExisting `
     -CandidateConsolePhase22CReleaseManifestPath $manifest `
     -RefreshResourceNames $resources `
     -BaselineSnapshotPath '<new-external-snapshot.json>' `
     -RecoveryBackupOutputDirectoryPath '<new-external-backup-directory>' `
     -EnvironmentName 'VN LMV IT' `
     -OrganizationUrl '<owner-confirmed-organization-url>' `
     -ExpectedEnvironmentId '<freshly-verified-environment-id>' `
     -ExpectedOrganizationId '<freshly-verified-organization-id>' `
     -EvidencePath '<new-external-preflight-evidence.json>'
   ```

3. Verify the fresh snapshot shows exactly the three stable IDs, expected names/types and solution membership; no unexpected drafts; current, published and served hashes equal the Phase 2.2B pins; and versions, ETags, content bytes and layer identities reconcile. Verify the generated external recovery package's three original-ID byte mappings and manifest SHA-256. Stop on any drift, missing evidence, unexpected draft or mismatch; never replace an unexpected draft.
4. Obtain a fresh owner/admin attestation that exclusive coordination is active across interactive makers, automated deployment jobs, solution imports and other publishers. Record the actual receipt time and source. The attestation must be under 15 minutes old when checked; do not reuse the historical Phase 2.2B receipt.
5. Only after all gates pass, record the fresh preflight and backup-manifest hash, complete the attestation/window fields, and set the Phase 2.2C manifest to `READY_FOR_DEPLOYMENT`. Keep the Phase 2.2A/2.2B manifests untouched. The release helper rechecks these gates immediately before dispatch.
6. If the exact Phase 2.2C drafts already exist, run the publish-only continuation. It must report zero PATCHes and performs one exact-three-ID scoped `PublishXml`. Do not repeat PATCH.

   ```powershell
   & .\scripts\Deploy-BsoRsCandidateConsole.ps1 `
     -Apply -RefreshExisting -ResumePhase22BPublishOnly `
     -CandidateConsolePhase22CReleaseManifestPath $manifest `
     -RefreshResourceNames $resources `
     -ExclusivePublishingWindowConfirmed `
     -RecoveryBackupManifestPath '<external-backup-directory>\backup-manifest.json' `
     -EnvironmentName 'VN LMV IT' `
     -OrganizationUrl '<owner-confirmed-organization-url>' `
     -ExpectedEnvironmentId '<freshly-verified-environment-id>' `
     -ExpectedOrganizationId '<freshly-verified-organization-id>' `
     -EvidencePath '<new-external-publish-only-journal.json>'
   ```

7. If no Phase 2.2C drafts exist and fresh state exactly matches the Phase 2.2B ancestor, use the normal Apply path. It conditionally PATCHes only the three allowlisted WebResources and publishes only their exact IDs. Never use Publish All.

   ```powershell
   & .\scripts\Deploy-BsoRsCandidateConsole.ps1 `
     -Apply -RefreshExisting -DevelopmentSourceAhead `
     -CandidateConsolePhase22CReleaseManifestPath $manifest `
     -RefreshResourceNames $resources `
     -ExclusivePublishingWindowConfirmed `
     -RecoveryBackupManifestPath '<external-backup-directory>\backup-manifest.json' `
     -EnvironmentName 'VN LMV IT' `
     -OrganizationUrl '<owner-confirmed-organization-url>' `
     -ExpectedEnvironmentId '<freshly-verified-environment-id>' `
     -ExpectedOrganizationId '<freshly-verified-organization-id>' `
     -EvidencePath '<new-external-deployment-journal.json>'
   ```

8. Independently read back current, published and served bytes and verify all three match the Phase 2.2C manifest, component states and cache references. Confirm no unrelated resource changed. Stop on ambiguous outcomes; no automatic retry or rollback is allowed. The owner then performs fresh-browser acceptance in the existing `srapp` Candidate Console. Availability and Confirm Booking remain disabled.

## Phase 2.2B segmented UI release (2026-11-30)

**Status: PUBLISHED AND INDEPENDENTLY VERIFIED; owner browser acceptance remains pending.** Following the three previously acknowledged conditional PATCHes (HTTP 204 each), the owner provided fresh publisher-coordination attestation at `2026-11-30T14:46:55.618+07:00`. Immediate pre-publish validation at `15:01:28.499419+07:00` confirmed it was within the 15-minute limit and the approved calendar interval was active. One exact-three-ID scoped `PublishXml` returned HTTP 204. The publish-only continuation issued `PATCH=0`, one PublishXml dispatch, and zero retries; journal SHA-256 is `9ac571218cb1542b24783cb0837d340772e26110ce0d9c0f00a7ee9991dc31a2`.

Independent read-only verification at `2026-11-30T08:06:41.8348001Z` reconciled the six-resource inventory and confirmed that current, published, and served content match the Phase 2.2B source pins for all three approved resources:

| WebResource | WebResource ID | Version | SHA-256 (current = published = served) |
|---|---|---:|---|
| `candidate-console.html` | `d83e5079-ced1-f111-a05a-7c1e52376817` | `15894657` | `1a35008a974c42e68ac80afedcb53f33dfc3fbf33a641ebea94a384921af1432` |
| `candidate-console.css` | `dbf3efa7-ced1-f111-a05a-002248a1ba20` | `15894647` | `b222deb57a2eab7d461b8baf2901091fc278a5921de54f198f2e5e0cc009abb3` |
| `candidate-console.js` | `564803aa-ced1-f111-a05c-70a8a581cbfa` | `15894652` | `998badeab4e53c0e12bae99a221cf277d9022dc56325190bca33a51303e56709` |

The read-only post-publish audit is `phase-2.2b-postpublish-identity-audit-20261130T150607816.json`, SHA-256 `128d24fee6ae10c22345a126b0a2425943fcce344b63754f6c4da5f23ebbb80c`; it recorded `PATCH=0`, `POST=0`, `Writes=0`, no errors, published state for each release resource, and no unexpected drafts. HTML cache references match the release: JS `998badeab4e5`, CSS `b222deb57a2e`. The six-resource inventory check is not interactive browser acceptance: the owner should still verify the refreshed Candidate Console and existing actions in `srapp`. Availability, Confirm Booking, Online schedule writes, provider calls, and invitations remain disabled.

The external backup is integrity-checked; its live restore remains untested and requires separate authorization and fresh ETags. The immutable Phase 2.2A manifest was preserved. See the [Current State record](CURRENT_STATE.md#phase-22b-segmented-ui-release-2026-11-30) and [Phase 2.2B release manifest](CANDIDATE_CONSOLE_PHASE_2_2B_RELEASE_MANIFEST.json).

## Phase 2.2A controlled Candidate Console UI release (2026-11-25)

**Deployment succeeded; owner browser acceptance remains pending.** During the owner-confirmed exclusive window, exactly the three existing Candidate Console HTML, CSS, and JavaScript WebResources were conditionally updated and published. Each PATCH and the one WebResource-only `PublishXml` returned HTTP 204; independent PAC and authenticated readbacks verified current, published, and served bytes against the [Phase 2.2A manifest](CANDIDATE_CONSOLE_PHASE_2_2A_RELEASE_MANIFEST.json). No Publish All, Site Map, Flow, Custom Page, schema, role, or business-record change occurred. Availability, booking confirmation, and Online schedule writes remain disabled.

An external three-resource backup and deployment journal retain the original bytes, IDs, hashes, versions, and operation results. The rollback payload and scoped three-ID publish body were dry-run checked, not applied; an actual LIVE rollback remains untested and requires separate approval plus fresh ETags. See the [release receipt and owner acceptance checklist](CURRENT_STATE.md#phase-22a-controlled-ui-release-2026-11-25).

## NORMAL-only owner-facing Candidate Console (2026-11-18)

The [NORMAL-only release manifest](CANDIDATE_CONSOLE_NORMAL_ONLY_RELEASE_MANIFEST.json) records the owner request to remove the Candidate data-mode selector and DEV direct-write fallback, initialize the Console in NORMAL mode, and preserve the existing server authorization boundary.

**Deployment completed:** the guarded source-ahead procedure updated only `os_/bso/candidate-console.html` and `os_/bso/candidate-console.js`. Two conditional WebResource PATCHes and one scoped WebResource-only `PublishXml` returned HTTP 204; no sitemap or Publish All operation occurred. Current and published readbacks match: HTML version `15439673`, SHA-256 `92d73e7071f9952477c87ed5eeb4efe17f1b1ee22f627947f405a6adc84fd27d`; JavaScript version `15439668`, SHA-256 `e75debd7bf87847dc0d96df3e9a16290a9c7915fd1480d18242ac70759114bae`. Environment configuration and policy were unchanged. The external journal retains the exact pre-publication HTML/JavaScript bytes and records zero automatic retries.

The release did not change Candidate Core, Custom APIs, the Outlook Flow, Availability resource, roles, security assignments or Manual Scheduling implementation. It made no Candidate/Schedule test writes and did not run Playwright or lifecycle UAT. Focused NORMAL-only Console validation passed 3 tests and the scheduling/Manual Save regression suite passed 22 tests. The broader Console isolation/static suites remain red on baseline failures; see [Current State](CURRENT_STATE.md). Owner functional testing remains pending. Real Room/TA Free/Busy, common slots and automatic Save remain BLOCKED by unverified trusted Flow-result provenance.

## NORMAL Create Candidate 1.0.9 disabled technical deployment

On 2026-11-16 the owner authorized the independently safe disabled technical delta into the existing VN LMV IT environment/solution. The [versioned manifest](CANDIDATE_CORE_NORMAL_CREATE_1.0.9_RELEASE_MANIFEST.json) records exact pins and activation gaps. The integrated artifact is an exact-component deployment bundle, **not a managed/importable Solution ZIP**: it combines the existing 1.0.9 NuGet package, platform-generated metadata/solution-aware requests, exact-org disabled value, Console payloads, baseline rollback bytes and the [guarded deployer](../scripts/Deploy-BsoRsNormalCreateRelease.ps1). No unrelated solution components are imported.

Live readback verifies package-backed assembly/handler 1.0.9.0, nine outputs (two additive), all 22 original inputs, unchanged `prvReados_sr_cand`, exact membership of definition/value/outputs, and disabled exact-org `os_sr_ncrcfg`. Current/published/served HTML and JS match source; DEV/SingleUserDev environment/policy and role fingerprint are unchanged. The existing deployment identity has effective Candidate Create; no role/team changes occurred. The initial erroneous unpublished JS and rejected conditional recovery were stopped and reconciled with fresh journals before any publication; see [Current State](CURRENT_STATE.md). Completed implementation suites were not repeated; the final tool passed 15 focused checks. No Candidate action or lifecycle UAT was executed.

Safe rollback is complete as a **feature rollback**: retain disabled configuration, protected 1.0.9 backend and additive outputs; restore/publish baseline Console through fresh ETags. `RecoverPackage` supplies protected same-version assembly recovery and `VerifyRollback` exact readback. No unprotected 1.0.8 downgrade or shared API/role restriction is included, preserving SingleUserDev. Rollback is prepared, not rehearsed. Real-data activation remains blocked by audit/approved retention, exact applicable DLP, privacy/minimization and operational acceptance evidence; technical change authorization and target binding are no longer blockers.

## Candidate Console proof diagnostics and cache refresh (2026-11-12)

The owner-reported empty selectors were caused by a genuine fail-closed SingleUserDev proof rejection, not by an empty `ScopedData` response: the verifier returned HTTP 400 `SYNTHETIC_OWNER_REJECTED`, and initialization correctly stopped before reference reads. Source validation identifies a scoped-row ownership mismatch but not the exact row/table. Do not bypass the proof or change row ownership without an authorized reconciliation path.

Updated [candidate-console-policy.js](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console-policy.js) to expose only a safe uppercase server error code, and [candidate-console.js](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console.js) to show that code while keeping the UI blocked and to delay the workflow-ready label until all required initialization reads succeed. Updated the HTML script cache tokens in [candidate-console.html](../solutions/CandidateConsole/WebResources/os_/bso/candidate-console.html). Position, Source, TA, and Location binding still requires a genuine successful proof and approved scoped responses; no options were populated from mock data.

**Deployment completed 2026-11-12:** verified PAC identity and target, then conditionally updated exactly the HTML, policy, and Console JavaScript WebResources. All three updates returned HTTP 204; one WebResource-only `PublishXml` covering those three resources returned HTTP 204. No sitemap, app module, Candidate Core, Calendar, role, or business record was changed. Published-layer readback reconciled. Direct effective `/WebResources/` GETs returned HTTP 200 and matched the local hashes: HTML `fdd9fc9ee3fec019b21806e9beb9bc1c5ee21777b47bcfcd8eeac4d827228bcb`, policy `8f9308f512fde32c4059963b3559ca788b766b5895cb46989c0f48a7e983c684`, and Console JavaScript `672292a5acb0011dec256df536f42087c8e5eff1a42a226318fedbfdf5a9bcae`. HTML cache tokens match the two script hashes; the verified live environment-resource token remains `21ddcd925916`. The UCI-hosted page was not reopened after publication, and owner functional testing remains pending.

No Candidate or related reads/writes, Playwright, or lifecycle operations were performed. The exact remaining blocker is reconciliation of the scoped-row ownership mismatch that currently prevents the server proof and all reference reads. The deployment helper's source-ahead allowlist now pins these exact reviewed HTML/policy/JavaScript hashes; the historical release manifest was not modified.

## Candidate Console reference dropdown remediation (2026-11-12)

The Console source pins SingleUserDev lookup options to the exact IDs returned by the 1.0.7 scoped-read contract, uses the actual server-returned names, and preselects the profile-bound Position, Candidate Source, TA, and Location references. Ordinary mode continues to query active Dataverse rows through the existing reference filters. Loading, empty, and unavailable states are explicit. The original live cause of the owner-reported empty selectors was not independently diagnosed.

**Deployment completed 2026-11-12:** after confirming the authorized VN LMV IT target and reconciling exact component IDs, versions, published/current ETags and hashes, the JavaScript and HTML were conditionally updated (HTTP 204 each). One scoped `PublishXml` for exactly those two WebResources returned HTTP 204; no Publish All was used. Post-publication definition readback and effective served bytes matched the local payloads. JavaScript version `14527325` SHA-256: `f6f982a6782d271c0ac6e1d1219e67df827ca9308890838b378a7b118b0ad29c`. HTML version `14527330` SHA-256: `490112e3bb5805ea6fd1c174ae4c0df62735b22ae161aa83a66aa31c7fb5f972`. Served HTML cache tokens match the JavaScript hash prefix `f6f982a6782d` and the live environment-resource hash prefix `21ddcd925916`.

No Candidate data, backend, roles, Calendar, or other components were changed. Playwright and lifecycle UAT were not run; owner manual functional testing remains pending.

## SingleUserDev 1.0.7 deployed; Console status refresh pending (2026-11-12)

The minimal Candidate Core 1.0.7 package and its `ScopedData` Custom API response property are deployed. Live package-bound assembly readback is 1.0.7.0; package and DLL SHA-256 values are recorded in [Current State](CURRENT_STATE.md). The existing SingleUserDev profile was updated additively, preserving the BSO root bindings and approved DEV scope. Four reviewed Console WebResources were conditionally updated and published with one WebResource-only `PublishXml`; effective hashes matched the reviewed payloads. The 1.0.5 rollback package and DLL were preserved and hash-verified. Calendar/Flow, roles, Entra objects, and global/table guards were not changed.

Fresh authenticated-browser acceptance passed for SingleUserDev proof v4 and the fixed scoped-read API: each of the four approved references returned one row and the scoped Candidate list returned zero. One `CreateCandidate` request returned HTTP 400. Read-only reconciliation by its correlation and scope found no Receipt, Candidate, Call Log, Status History, or Interview Schedule.

The request's synthetic name/email did not equal the exact profile-derived identity required by the deployed SingleUserDev validation. The selected Position, Source, and TA matched the active approved bindings. Source order classifies this as `INPUT_VALIDATION:SYNTHETIC_PROFILE_REJECTED` before any operation-store mutation; the original response body/error code was not retained and no matching Plug-in Trace Log row was available, so the diagnostic is source-derived rather than a captured response. No code, package, metadata, or tenant configuration change was made. Do not retry without fresh explicit authorization and the exact profile-derived synthetic name/email. Call Answered, Scheduling, History, persistence, and Outlook actions were not run. Calendar remains disabled.

**Corrected lifecycle preflight (2026-11-12; no Candidate writes):** the current owner direction authorizes one corrected DEV lifecycle. Read-only profile inspection and a fresh `SingleUserDevVerified` v4 response matched the owner-bound profile; the exact server-derived identity is `[SYNTHETIC-E2E] Playwright e425d4a1-961f-4e12-b46b-7503b05c4df2` / `pw-e425d4a1-961f-4e12-b46b-7503b05c4df2@example.invalid`. All four approved references are active and match the profile. The scoped Console list is empty, Create is enabled after proof, and Calendar remains disabled. No business request was dispatched because the available one-shot lifecycle runner only supports its historical BSO-only v2 path, and no current SingleUserDev v4 claim was configured. Existing local authorization files are not reusable for this scope; no claim was fabricated or consumed. Candidate lifecycle, Call, Scheduling, History, receipts, and persistence remain not run.

The live Console still displays a blocked workflow badge after successful proof and scoped reads. The root cause is that labels are rendered before proof and are not refreshed after proof succeeds. A local Console script correction, matching HTML cache-token update, and regression assertion are present in the workspace; they are not yet published. Publish only the affected Console script and HTML after a fresh component conflict check and within a controlled scoped publication interval. Do not claim a publisher freeze or deployment until evidenced. The label correction itself does not require a Candidate write; the separate lifecycle attempt and its reconciled validation rejection are recorded above.

The deployment manifest and prior preparation section were not refreshed during the read-only acceptance. Treat their pending profile/Console fields and 1.0.6 status as stale historical preparation, not current live state. Any further WebResource update must use fresh exact component versions/ETags, conditional writes, exact two-resource publication scope, and effective readback. Stop on drift or ambiguous outcomes. Do not deploy to another environment or run further Candidate lifecycle writes without both fresh explicit owner authorization and a compatible, current single-use runner authorization for the verified SingleUserDev v4 scope.

## Historical SingleUserDev 1.0.6 preparation (superseded; not deployed)

The owner-requested SingleUserDev scope is a functional DEV boundary for the existing operator, not non-admin security isolation and not authorization for real Candidate data. The 1.0.6 preparation plan below was superseded by the minimal 1.0.7 implementation and must not be used as the current deployment manifest.

## Historical BSO-restricted Synthetic DEV proposal (not the SingleUserDev 1.0.6 plan)

The following section records an earlier non-admin BSO-isolation proposal. Its 1.0.1 package version, 32-step base set, five-resource Calendar-aware patch, caller privilege requirements, and unresolved supported-message count are historical and must not be used as the current SingleUserDev 1.0.6 deployment manifest.

The [Candidate Core boundary](../solutions/CandidateCore/README.md#synthetic-dev-boundary-offline-implementation-not-deployed) is now implemented locally, not deployed. It replaces the prior source-level unconditional-false policy with a real read-only verifier, but does **not** make the existing served Console safe or grant runtime authorization. The earlier preparation/evidence below remains historical.

Generate a new external manifest with [New-BsoRsSyntheticIsolationManifest.ps1](../scripts/New-BsoRsSyntheticIsolationManifest.ps1), using the newly compiled package and a fresh [five-resource DEV preparation](../scripts/New-BsoRsCandidateConsoleDevChangeSet.ps1). The manifest pins the server/API sources, package and embedded assembly, generated environment binding and all five WebResources. Four checked-in WebResources change: HTML cache tokens, policy, main Console and Availability's proof-aware Calendar gate. The generated bound environment resource remains required; the checked-in disabled template must not be deployed. CSS is unchanged and excluded.

Separate approval boundaries are: existing package update plus two optional API metadata additions; new guard registrations and the administrator-controlled single server profile; any missing organization/security controls; revised five-resource bytes and scoped publication; and any later fresh lifecycle authorization. The old five-resource hash authorization covers neither this server delta nor revised bytes. Do not mutate organization settings, grant privileges, generate a lifecycle authorization or reset an expired journal as part of preparation.

The profile in that earlier proposal required exact protected DEV organization/environment/caller/reference bindings, the original marker, and explicit expiry. It was not installed; the current external profile candidate is recorded in the SingleUserDev section above and also remains uninstalled. The minimized revision had **32 base guards**: three per table across nine tables (Create/Update/Delete at stage 20), two global association guards at stage 20, and three global read guards (RetrieveMultiple stages 20/40, Retrieve stage 40). Every additionally supported write-message guard was retained, but its live count was unknown at that earlier checkpoint. The current 1.0.6 live inventory above supersedes that count. All are synchronous, unfiltered, caller-context and package-version-bound. The 27 superseded per-table read steps must not be registered; global read steps supply their identical scoping/projection/result validation. Finding any earlier installed guard delta requires exact reconciliation and separate mutation approval, not automatic deletion. Historical inactive guards are not repurposed.

Caller eligibility now requires all direct/team effective privilege IDs to resolve to the fixed read-only allowlist, SDK-proven BSO-owner/reference Read and no Receipt Read. Unknown/control-write/bypass/audit/business-write privileges reject. Existing role names are insufficient; historical team-derived administrator access is ineligible. BSO ownership is unchanged: a zero-Read/native-only alternative cannot satisfy owner-read compatibility, while retained Read cannot secure out-of-pipeline TDS/search/change-tracking reads by itself. Thus the retained channel-disabled prerequisites remain mandatory and unverified; no setting, role or ownership exception is adopted by this pass. Unsupported/global registration support or unavailable controls block the verifier.

Deployment order is package/API metadata, complete new guard coverage, approved server profile, read-only verifier reconciliation, then revised Console conditional updates/scoped PublishXml and effective read-only Chromium acceptance. The owner must close all existing `srapp` tabs during server/guard/profile installation and refresh; incomplete registrations must not coexist with an actively used stale Console. Establish the previously required real change window for update/publish/readback; hash comparisons and If-Match are not publication exclusivity. Preserve recoverable before-state, stop for drift/ambiguous writes and never retry or automatically roll back.

At that earlier checkpoint, the hash-pinned manifest marked deployment blocked and the final registration total unknown. The current 1.0.6 manifest and live count are recorded above. The earlier local package/API/profile/source hashes and exact 32-step baseline are historical evidence, not an import-ready Solution or current tenant evidence. No WebResource bytes changed in that earlier pass. Read-only acceptance requires exact target/account, metadata/handler/coverage/profile/control readback, verifier success with zero business writes, effective resource hashes, policy loaded before business reads, fail-closed negative conditions and disabled Calendar. Do not click Create, acquire a lifecycle claim or infer real-data authorization. Existing lifecycle interceptors/expired approvals are not expanded.

**Status:** Proposed wider delivery approach. Phase 1B created the Publisher and initially empty unmanaged Solution in VN LMV IT Production for internal IT development. On 19 October 2026, separately approved Phase 1D-C created only `os_sr_ta`; independent metadata reads verified schema and Solution inclusion. See [Current State](CURRENT_STATE.md). No pipelines, environment variables, connection references, or other project tables were created.

## Bounded DEV Console refresh preparation (2026-11-10)

[The offline preparer](../scripts/New-BsoRsCandidateConsoleDevChangeSet.ps1) creates an external, restricted five-resource change set using the existing [environment generator](../scripts/New-BsoRsCandidateConsoleEnvironmentConfig.ps1), unchanged policy/main/Availability source, and a reviewed published/current rollback snapshot. It emits exact baseline/expected hashes, stable resource IDs, a five-ID `publish-request.json`, and the ordered deployment procedure in `manifest.json`. It has no tenant request or browser capability and refuses an existing output path, ambiguous IDs or divergent published/current bytes. The supplied snapshot is historical evidence, not proof of the current target or absence of drift.

```powershell
.\scripts\New-BsoRsCandidateConsoleDevChangeSet.ps1 `
  -OrganizationUrl <approved-origin> -EnvironmentId <approved-environment-guid> `
  -OrganizationId <approved-organization-guid> `
  -BaselineSnapshotPath <protected-rollback-snapshot.json> `
  -OutputDirectory <new-external-directory>
```

The generated DEV configuration is bound, synthetic-only, Candidate Core enabled, direct-write fallback disabled, diagnostics OFF, and Calendar disabled by the existing false-by-default contract. It does **not** establish synthetic isolation. At this earlier preparation checkpoint, `hasSyntheticIsolation()` had no server-proof input and returned false unconditionally; no configuration/reference ID could safely make it true. The later offline server delta above supersedes that source limitation, not the unverified tenant state or its frozen preparation evidence. Tests' simulated isolated policies are not deployment components. Do not remove the guard, use a positive browser flag, or infer isolation from exact references, empty reads or an elevated account.

After revised content approval and resolution of that prerequisite, execute the manifest's gated sequence: exact identity/membership/permissions; confirmed edit/import/publish window; fresh published/current hashes and exact ETags; protected rollback capture/readback; one conditional PATCH per changed approved resource; current/published readback after each acknowledgment; reconfirm window and versions; one WebResource-only PublishXml; independent published/current/effective hashes; unchanged CSS; read-only Console verification. Use current ETags, not stale snapshot tags or `If-Match: *`. Stop on 412, failed/uncertain acknowledgments, intervening edits, expired/broken window or readback mismatch. Never replay a mutation or automatically roll back.

The supported [conditional PATCH contract](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/webapi/perform-conditional-operations-using-web-api#apply-optimistic-concurrency-on-update) does not make the separate [PublishXml action](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/webapi/reference/publishxml) conditional: that action exposes only `ParameterXml`, not a revision/hash/lease. A confirmed organizational change window remains required across update/publication/readback, including relevant makers and automated publishers. No platform lock or approved freeze has been established. See the [layer-specific limitation](P0_SLICE_2A_WEBRESOURCE_CONCURRENCY_PROOF.md#5-separate-publication-exclusivity-outcome); fixture ETag tests prove runner behavior, not unpublished-layer concurrency semantics.

For later read-only verification, set the existing `BSO_UAT_APPROVAL_FILE` and `BSO_UAT_RESOURCE_MANIFEST_FILE` to absolute protected paths, then run `node .\tests\playwright\authentication-only.cjs`. The manifest must bind the same organization/origin and exactly five names/hashes. The runner checks served hashes against generated DEV bytes rather than the unconfigured repository template, exact configuration binding, complete document load, policy global versus isolation-method presence, unresolved page errors, Calendar disabled, and the fail-closed Create state. Passing the disabled Create safety check reports isolation **BLOCKED**, not lifecycle readiness. This task did not run Chromium or deploy. Do not invoke the historical [deployment helper](../scripts/Deploy-BsoRsCandidateConsole.ps1) with invented flags: its frozen five-resource inventory excludes Availability and cannot represent this revised change set unchanged.

## Managed-artifact source decision (2026-11-02)

**Final outcome (2026-11-03):** `FINAL_PRODUCTION_RELEASE_CANDIDATE_BUILT`. The Managed `os_sr_bso_rs_support` **1.0.0.1** artifact has SHA-256 `cf70174044be21962c30771861aefb8fa7033014add0d0869523f418eaf55bd3`. It is the immutable Production release candidate.

- It was built after a version-only Solution update, using the same release-neutral procedure and verified DEV restoration (retries=0).
- Its only difference from the post-demo artifact below is the `solution.xml` `<Version>`.

The post-demo `1.0.0.0` artifact below is superseded by the final version and retained.

**Post-demo outcome (2026-11-03):** `POST_DEMO_MANAGED_RELEASE_CANDIDATE_BUILT`. The new Managed `os_sr_bso_rs_support` 1.0.0.0 artifact has SHA-256 `d04e4da864e3fd4b49f1687304b7c0a041761c6f2b5568a2386d728f1983e4d9`.

- It was built with the same release-neutral procedure: WebResource-only `PublishXml` for two resources, a single Managed export, and DEV restoration verified (retries=0).
- It has the identical 21-root set and an identical Candidate Core package.
- It carries the hardened Candidate Console, and Candidate Management is first in the sitemap.

The artifact described next is `SUPERSEDED_BY_POST_DEMO_HARDENING` and retained as historical evidence.

**Demo-era outcome (2026-11-03):** `RELEASEABLE_MANAGED_ARTIFACT_BUILT`. The new Managed `os_sr_bso_rs_support` 1.0.0.0 artifact (SHA-256 `33c491f84d8082817e0be888889fd6239a6bdb5bc76c01bdcb5040cdc11f9970`) has exactly 21 release roots and release-neutral Candidate Console content. The temporary change used PATCH=2 and one `PublishXml` limited to the two changed WebResource IDs, with retries=0. VN LMV IT was then restored to its exact DEV bytes and verified (`VN_LMV_IT_RELEASE_SOURCE_RESTORED`). The LMV BI DEV import is blocked until the deployment identity's import privilege is restored. The 72-root artifact below remains permanently rejected.

**Previous outcome (2026-11-02):** The five Candidate Console resources passed published/current/effective hash equivalence and source qualification. The temporary release-neutral config/HTML update was restored to captured DEV bytes after one Managed export. That ZIP is not releasable: it contains the pre-cleanup 72-root inventory and the `os_sr_devcs` non-root membership. The owner-directed membership-only cleanup is now verified: the live Solution has exactly 21 expected roots and 47 memberships, and no duplicate, missing, or misclassified root. The 51 excluded-root and 15 `os_sr_devcs` memberships were removed; underlying component records remain. Both prior temporary `PublishXml` requests included `srapp`, exceeding the approved WebResource-only scope; its pre-call publication state was not captured. A new release-neutral update, exact changed-WebResource-only publish, managed export, and mandatory restoration remain pending. Do not claim `RELEASEABLE_MANAGED_ARTIFACT_BUILT` or resume LMV BI DEV.

The owner approved using the existing VN LMV IT `os_sr_bso_rs_support` Solution solely as the managed-artifact source for the bounded LMV BI DEV rehearsal. The owner subsequently expanded the publish-only reconciliation to the complete pinned Candidate Console resource set. That first correction must remain content-neutral and publish only canonical set members whose current bytes match accepted pins. Following source qualification, allowed writes remain limited to the temporary release-neutral environment-configuration and matching HTML resources, scoped `PublishXml`, one managed export, and exact restoration of captured pre-change bytes. No package, handler, guard, sitemap, schema, role, or business-data change is authorized in VN LMV IT. LMV BI DEV remains the final managed-Test target.

**Historical pre-export verification status (superseded by the current outcome above):** Fresh PAC/Dataverse identity and exact Solution/app reads matched VN LMV IT. The canonical five-resource set was reconciled across source/manifests. One scoped PublishXml returned HTTP 204; resource PATCH=0, resource POST=0, sitemap PATCH=0, PublishXml=1, retries=0. Later independent normal and `RetrieveUnpublishedMultiple` reads showed all five published/current hashes matched the approved expected hashes; both paths reported `componentstate=0`. The earlier guard classified resources as `Unpublished` merely because the current/unpublished retrieval returned rows, which did not establish stale published bytes. The historical journal does not retain literal ParameterXml. Versioned runtime-resource GETs previously returned 404 before the later successful effective-resource verification. The same-environment bootstrap-cleanup blocker remains only for the abandoned LMV BI DEV bootstrap route.

## Test target qualification and stop (2026-11-01)

The owner-authorized `LMV BI DEV` target was resolved to VN LMV BI (DEV), an enabled European Sandbox distinct from VN LMV IT Production. Fresh explicit-target PAC `org who` and Dataverse `WhoAmI` agreed on the target. Effective `prvImportCustomization` was verified at Global depth. The owner explicitly approved the current verified connected deployment identity for BSO-RS-Support-only import/export using existing privileges and approved use of the existing recovery procedure for the bounded rehearsal. No extra role or privilege is authorized. The target URL, environment/organization IDs, checkpoint identifier, and connected identity are omitted from this repository.

Read-only baseline did not find the BSO-RS-Support Solution, `srapp`, project `os_sr_` custom tables, Candidate Core Custom API, or Candidate Core package. The existing labeled manual pre-deployment recovery checkpoint was read back and reused; platform readback reports expiry on 8 November 2026. A target-specific TEST configuration was generated and validated outside the repository. No new environment write, Solution import, package update, role change, business-data write, or runtime acceptance occurred in this continuation.

The initial release attempt stopped at `RELEASE_INPUT_INTEGRITY_FAILURE`. Offline forensic review on 1 November 2026 found that the aggregate check had recursively included all 285 filesystem files under `solutions/`, including 114 ignored `bin`/`obj` build outputs. The canonical Git-index inventory contains 171 files; its tracked content is unchanged since the commit carrying the frozen pin, and the root Solution manifest/component fingerprints still match. The corrected fingerprint now uses the Git-index file set, rejects unignored untracked files, excludes ignored build outputs, and hashes raw file bytes. Focused tests and the release-source round-trip passed; the manifest pins the new count/fingerprint and the helper. `RELEASE_INPUT_INTEGRITY_RESTORED` closes only this technical blocker. Owner authorization remains separately recorded as `TEST_TARGET_APPROVAL_EVIDENCE_SATISFIED`, including bounded deployment-identity and recovery-procedure authorization. PAC supports live managed export, but current source cannot be packed directly as managed. The approved bootstrap route cannot safely restore the clean baseline: deleting an unmanaged solution leaves its customizations in the Default Solution and same-environment managed import is unsupported while the origin unmanaged solution remains. No BSO-only cleanup path is established, so no bootstrap import was attempted. Current stop: `TEST_MANAGED_ARTIFACT_BOOTSTRAP_CLEANUP_BLOCKED:<EXACT_REASON>`.

Phase 1D-D Apply was explicitly approved on 20 October 2026 for Position, Candidate Source, and Location. The first `os_sr_pos` creation POST returned HTTP 401. Read-only reconciliation found no Position metadata and verified that only TA remains in the project inventory. The sequence stopped; no further Apply calls, retries, role changes, audit changes, or data writes occurred. Do not attempt recovery until the cause of the 401 is resolved and an operator-approved retry plan is recorded.

## Phase 1B Resource Record

| Resource | Verified properties |
|---|---|
| Environment | VN LMV IT; Production type; explicitly selected for internal IT development. Environment URL and environment/organization IDs are intentionally not stored in this repository. |
| Publisher | BSO-RS-Support Publisher; unique name `os_bso_rs_support`; customization prefix `os`; option value prefix `10001`; ID `ee73e9f3-87cb-f111-a05a-000d3a64b349`. |
| Solution | BSO-RS-Support; unique name `os_sr_bso_rs_support`; version `1.0.0.0`; Unmanaged; ID `63f48907-88cb-f111-a05a-000d3a64b349`; linked to the Publisher above. |
| Verification | Read-only MCP read-back confirmed Publisher and Solution fields; `pac solution list` independently confirmed Solution name/version/unmanaged state; Solution Component query returned no rows. No tables, apps, or flows were created. |

These resource records do not authorize additional schema, application, flow, security, or deployment work. Follow-on phases require their own approval and production change controls.

## Candidate-Only Metadata Update

The later bounded Candidate-only run created and GET-reconciled the Candidate Status Choice, Candidate table, two Active alternate keys, and three approved lookup relationships in this Solution. The table audit flag is enabled; organization-level auditing remains disabled, so no Candidate records may be created. See the [Candidate-only provisioning report](PHASE_3A_CANDIDATE_TABLE_PROVISIONING_REPORT.md).

A supported PAC export/unpack was performed after provisioning. Because PAC exports the entire Solution, the result also included the existing `srapp` and reference-table components, beyond the Candidate-only source scope. The unpacked Candidate entity contained Card, Main, and Quick form files plus SavedQueries; their individual definitions were not retained for detailed review, and no independent form/view edits were made in this task. The generated export was not retained in the workspace; the `solutions/` source folder therefore still has no full Solution snapshot. No commit or push occurred. A full-solution source pull requires a separately bounded repository-scope decision.

Phase 2C-R3 owner decision on 21 October 2026 officially adopted the existing BSO-RS-Support AppModule (`srapp`, ID `3709bb7c-28cd-f111-a05c-70a8a581cbfa`) in `os_sr_bso_rs_support`. The name `srapp` is the approved component-specific exception; prior expected name `os_srapp` is superseded. Phase 2C closed by adoption, not a successful Create; no AppModule was created, renamed, or recreated. Solution membership is verified by its type-80 root. The AppModule Publisher lookup remains unknown. R2 live state remains Active/Unpublished, with no app components and placeholder-only Published Site Map. Phase 2D composition planning is documented but Phase 2D is not authorized.

## Phase 1D-B Reference Table Readiness

Read-only schema checks on 19 October 2026 found `os_sr_ta`, `os_sr_pos`, `os_sr_csrc`, and `os_sr_loc` absent, and no components currently in the project Solution. The Maker Portal runbook [Phase 1D-B Reference Table Runbook](PHASE_1D_B_REFERENCE_TABLE_RUNBOOK.md) specifies creation inside the existing Unmanaged Solution and the independent metadata read-back. This is a plan only; no tables or audit flags have been created/enabled. Environment audit activation remains blocked pending IT/Compliance policy approval; current retention is not an approved value.

## Audit Readiness Gate

Read-only audit configuration assessment on 19 October 2026 found environment auditing off, a configured 30-day retention setting, and user-access auditing off. The 30-day value is not an approved retention policy. Do not enable environment/table/column auditing or user-access auditing until IT/Compliance approvals, capacity review, existing-table audit-flag inventory, audit-reader roles, retention/historic-log treatment, and change control are documented. See [Dataverse Audit Policy Proposal](DATAVERSE_AUDIT_POLICY.md) and [Audit Impact Assessment](AUDIT_IMPACT_ASSESSMENT.md). No audit or environment setting was changed.

## Environments and solutions

Use dedicated Dev, Test, and Production environments where approved. Confirm region, access, capacity, DLP, ownership, backup, and data policies before use. Develop in a solution-aware environment. Export and unpack solution source through supported Power Platform tooling for version control; do not commit generated packages or credentials. Promote managed Solutions downstream, with controlled versioning and release approvals.

## Configuration and connections

Use environment variables for environment-specific nonsecret configuration and supported secret handling for secrets. Use connection references rather than embedded personal connection IDs. Keep connector identity and authorization explicit: the intended BSO email/calendar identity must be verified; a fixed Flow owner must not silently impersonate the BSO. Validate references and permissions at each environment boundary.

## Candidate Console environment configuration (DEV deployment; browser freshness verified)

**Current implementation:** the checked-in Candidate Console source loads a separate fail-closed environment configuration and pure policy resource before its main script. The checked-in configuration remains `UNCONFIGURED`, disables Candidate Core, keeps synthetic-only mode, disables fallback, and sets diagnostics Off. The policy compares the configured HTTPS organization origin and organization ID with the runtime model-driven app context; fallback availability is limited to DEV. DEV and TEST configurations must remain synthetic-only. Non-synthetic PROD mode is representable only as an explicit external configuration and is not approved or present.

On 29 October 2026, the generated DEV configuration and policy web resources were created in the existing Solution, the matching HTML was refreshed, and the exact `srapp` scoped publication was reconciled. A later one-resource refresh updated only `os_/bso/candidate-console.js`: one PATCH, one scoped `PublishXml` for `srapp` plus that resource, zero sitemap patches, zero retries, and published-resource GET reconciliation. The local JS SHA-256 is `768b61cd2b60695b2312376cdb33f482350c5e235a544c0742641470cde66669`.

**Browser status:** an initial same-tab refresh fetched the prior JS SHA-256 `82a252c25d5c33b557ff41a8b339f3879c6dff3d7d54f53bf8cba43c7f138ea4` despite the current local hash token. A fresh tab then opened the exact `srapp`, navigated through its sitemap to Candidate Management, and fetched the current local JS hash successfully. Configuration and policy resolved to DEV, synthetic-only, Candidate Core enabled, and fallback unavailable. The UI showed `CANDIDATE CORE PATH` and `DEV — SYNTHETIC DATA ONLY`; fallback was hidden and unchecked; the create action was enabled; no notice/error appeared. Fresh browser `WhoAmI` matched the existing authenticated app session. Position, Candidate Source, TA, and Location selectors each loaded one reference option. No Candidate business action was invoked during this verification.

The least-privilege app session could not read Environment Variable Definition metadata (`0x80040220`, `prvReadEnvironmentVariableDefinition`). No privilege was granted, and Environment Variable Value access was not independently verified. The implementation therefore uses a guarded configuration web resource rather than requiring the Candidate Console user to read Environment Variables. `New-BsoRsCandidateConsoleEnvironmentConfig.ps1` requires explicit target URL and IDs and writes generated configuration plus matching hash-busted HTML outside the repository. Do not commit generated files or deployment evidence.

`Deploy-BsoRsCandidateConsole.ps1 -CreateNewResources` is limited to the exact configuration and policy resources, checks the external config against the fixed DEV target, preserves the existing sitemap, and scopes publication to selected resources and `srapp`. A later refresh that changes configuration must include the exact config and generated HTML resources so the HTML cache token matches the generated configuration hash. Preflight and GET reconciliation are mandatory; retries remain zero.

## Canonical source reconciliation and release gate (2026-10-29)

**Updated managed-release root model (2026-11-02):** `Solution.xml` remains the 20 authored-root canonical source. The live/managed release composition is 21 roots because the retained `os_sr_cact_pkg` generates one unsigned PluginAssembly root. Exclude only the signed rollback-only assembly and 50 inactive guard-step roots (51 total), plus the separate `os_sr_devcs` non-root API membership group. The package membership and generated package-backed assembly are retained. The live identity set matches the inventory; see [SOLUTION_COMPONENT_INVENTORY.json](SOLUTION_COMPONENT_INVENTORY.json).

**Current implementation:** the retained 72-root unmanaged DEV export has been reconciled into the existing [`solutions/`](../solutions/) source boundary. The export-to-source mapping is in [SOLUTION_COMPONENT_INVENTORY.json](SOLUTION_COMPONENT_INVENTORY.json). `Solution.xml` retains 20 authored canonical roots. The managed-release composition is those roots plus exactly one unsigned PluginAssembly generated from the retained `os_sr_cact_pkg`, for 21 expected roots. Exclude one signed rollback-only assembly and 50 inactive `ProtectCandidateCore` step roots (51 total), plus the separate non-root `os_sr_devcs` Custom API membership. Preserve the package and generated assembly. The signed assembly is rollback-only and its binary is not retained because it contains machine-specific build-path data. The Candidate Console web-resource payload remains authoritative under `solutions/CandidateConsole/WebResources`; PAC source staging pairs it with the exported metadata without a second tracked payload copy.

The portable source packer [`Build-BsoRsPortableSolution.ps1`](../scripts/Build-BsoRsPortableSolution.ps1) validates the 20-authored-root canonical source and release-root model (one generated package assembly; 51 excluded roots), fail-closed unconfigured Console source, resource cache hashes, and accepted unsigned package hashes, then performs an unmanaged PAC pack/unpack round-trip outside the repository. Local round-trip result: `UNMANAGED_SOURCE_ROUNDTRIP_PASS`; the archive is source-validation evidence only, not a managed promotion artifact. The 72-root inventory records the exact root partition and rationale. [release-profiles.json](../solutions/release-profiles.json) defines target-independent DEV/TEST/PROD policy with null target identifiers; the profile generator enforces Candidate Core on, synthetic-only mode, fallback off, and diagnostics Off when `-ReleaseProfile` is used.

**Prior path stop, superseded for artifact construction:** Path A still requires a prior `Both` unpack not present in the canonical source. The earlier Path B restriction on VN LMV IT is superseded by the 2 November bounded source decision above. Path C (unmanaged bootstrap in LMV BI DEV) remains blocked because deleting the unmanaged Solution container leaves customizations in Default Solution and same-environment managed import is unsupported. The old stop `TEST_MANAGED_ARTIFACT_BOOTSTRAP_CLEANUP_BLOCKED` therefore applies only to Path C. The newly approved source export has not yet been executed; no managed artifact, source restoration, final Test import, or runtime acceptance is claimed. Production-only governance/migration/integration gates remain unsatisfied and are not Test blockers absent a verified target policy prohibition. `REAL_DATA_STILL_PROHIBITED`.

The canonical existing-package dispatcher is [Update-BsoRsCandidatePluginPackage.ps1](../scripts/Update-BsoRsCandidatePluginPackage.ps1), separate from Solution import and the historical package-create runner. `Plan` validates the frozen local unsigned package without network access. `Apply` requires external approved target/release evidence, verifies PAC and Dataverse identity agreement and the existing package/handler/API/guard/legacy topology, reserves a durable single-use journal, and invokes one structured `pac plugin push` against the matched existing `os_sr_cact_pkg` with zero retries. An ambiguous result can only enter GET-only `Reconcile`; there is no create-package, handler-remap, guard, legacy-assembly, signing, trace, Profiler, or `PublishAllXml` path. The offline implementation and focused tests are `PACKAGE_RELEASE_UPDATER_OFFLINE_READY_IMPLEMENTED`; this is not evidence that the dispatcher was run or any package was updated.

The accepted package and deployment constraints are pinned in [RELEASE_ARTIFACTS.json](RELEASE_ARTIFACTS.json); the updater contract and rollback-only signed artifact are described in [RELEASE_UPDATER_CONTRACT.json](RELEASE_UPDATER_CONTRACT.json) and [ROLLBACK_MANIFEST.json](ROLLBACK_MANIFEST.json). These are contract/evidence records, not authorization to dispatch. No environment was contacted, package was pushed, imported, or changed for this offline implementation; no commit or push occurred.

### Historical export comparison before source reconciliation

The following inventory was recorded immediately after the retained DEV export and before the structural metadata was added to the existing repository source tree. Its “not tracked” observations are superseded by the current reconciliation above; the captured component counts and exported DEV-origin limitations remain historical evidence.

| Exported component area | Unmanaged export evidence | Authored-source reconciliation |
|---|---|---|
| `srapp` app module and sitemap | One app module and one app site map | **Documented only** in the repository; exported component source is not tracked. |
| Tables and relationships | 9 custom table definitions plus supporting `SystemUser` metadata; 110 entity files total | **Documented only** in design documents; no complete authored entity/form/view/relationship source tree is tracked. |
| Choices | 2 option sets | **Documented only**; exported metadata has no tracked source counterpart. |
| Candidate Core API | Custom API metadata and request/response metadata (39 files in the exported API area) | **Partial:** Candidate Core implementation source is tracked; deployed API/parameter metadata is present in the export but not as a complete authored source set. |
| Security role | One BSO role | **Documented only**; role export is not represented by tracked role source. |
| Plug-in registrations | 50 SDK step files | **Documented only**; no complete authored step-registration source is tracked. |
| Plug-in artifacts | Package record and embedded `.nupkg`; separate signed database assembly | **Verified package match:** embedded package SHA-256 matches the validated local Candidate Core package. The signed database assembly is the separate rollback artifact; it was not changed. |
| Candidate Console | 5 web resources | **Partial:** JS, CSS, and policy match authored source; the environment script is target-generated DEV content and the HTML differs by the external configuration cache token. |
| Remaining solution metadata | Relationships and solution customizations | **Exported; not reconciled** to a complete tracked source tree. |

A PAC managed export exists in session storage as a DEV-origin review candidate (SHA-256 `48ff2d69452a4602a2ab0f725c5854a2d81e44eca77bd8067a47ad1b40d55611`); its identity/version, Managed flag, 72 root components, and embedded package were validated. The managed archive matches the reviewed DEV resources and includes target-specific DEV configuration. It is not approved for Test or Production and was not imported. `pac solution pack --packagetype Managed` was not successful because the unpacked source is Unmanaged; do not describe the server export as a managed package built from fully reconciled repository source.

**Historical dependencies/open decisions at export time:** no approved TEST target or target-specific configuration was established (`TEST_TARGET_APPROVAL_REQUIRED`). Full source reconciliation was then open and is superseded by the current reconciliation above. Managed-release review, audit/privacy/DLP approval, backup/recovery, business acceptance, and change-control gates remain open. Production configuration, import, and runtime validation remain unauthorized.

## Promotion gates

1. Build and validate in Dev with synthetic data.
2. Review solution contents, dependencies, roles, APIs, flows, environment-variable definitions, and connection references.
3. Import managed to Test; execute integration, authorization, regression, failure-recovery, UAT, and migration rehearsal as relevant.
4. Obtain documented business, security, and release approval.
5. Back up/confirm recovery posture; deploy managed solution to Production through the approved pipeline/change process.
6. Run approved smoke checks and monitor. Roll back or disable affected operations under the approved plan if acceptance fails.

## Backup, recovery, rollback

Define Dataverse backup/restore capability, recovery objectives, data impact, solution rollback/version strategy, external calendar/email side effects, and ownership before production. A solution rollback does not undo sent email or external calendar events; those require reconciliation/compensating operations. Production changes require approval and a rollback plan. Do not claim ATSugg retirement until migration acceptance and retirement criteria are met.
