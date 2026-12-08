# P0 Slice 2A — Stage B Flow-update method assessment

**Original assessment date:** 2026-11-06.

**Original classification:** `STAGE_B_CONDITIONAL_UPDATE_METHOD_BLOCKED`.

**Current disposition (2026-12-08):** The [Workflow capability proof](P0_SLICE_2A_WORKFLOW_CONCURRENCY_PROOF.md) established supported exact-ETag concurrency for a Workflow update when optimistic concurrency is freshly confirmed. State, identity, membership, connection-binding, definition/privacy preservation, runtime acceptance, and write authorization remain separate gates. The 2026-11-06 assessment and its operation ledger below remain historical.

**Latest read-only definition observation (2026-12-08):** Production `os_sr_avchk` is Draft/Draft and OFF. The Graph `Find_meeting_times` `InvokeHttp` action posts to `/v1.0/me/calendar/getSchedule`; `Write_terminal_result` calls `os_sr_avq_complete` and maps the Graph body to `ProviderResponse` only on success and at most 1 MiB. Its oversized fallback is `{"value":[]}` or `null`, which the local adapter rejects as invalid. The definition-level action mapping is confirmed, but no runtime handoff is. Production requests 30-minute coverage; local source requests 15-minute coverage. A sanitized recursive comparison found 23 top-level actions in each definition and eight differing leaf paths: the interval, duration constraints, and duration-validation expressions. The candidate is therefore a reviewed-delta input, not a ready-to-send replacement. Connection metadata reports Connected but has expiration metadata dated 2026-12-01; effective runtime identity and credential usability remain unverified. No provider request, Flow update, publication, activation, or other tenant write occurred.

No Flow update, publication, activation, or other tenant write is authorized. Exact-ETag conditional-update semantics are supported; they do not prove full-record or related-record preservation, runtime behavior, or privacy acceptance. Keep the Flow OFF and refresh its state and ETag immediately before any separately authorized update. The separate Stage A Console cache-token discrepancy remains governed by `P0_SLICE_2A_STAGE_A_LIVE_PREFLIGHT_DRIFT_DETECTED`; it is not in scope for this Flow-only work.

No change to the canonical workflow, email idempotency, audit, access controls, or ALM rules is proposed.

## Evidence and scope

| Evidence | Status and significance |
|---|---|
| Explicit-target PAC organization check and independent Dataverse `WhoAmI` GET | Fresh in this assessment, using existing authentication. The exact previously recorded environment and organization matched, and PAC and `WhoAmI` agreed on the current caller. No independently retained pin proving that this caller is the previously approved identity was reproduced. Live access stopped before project-resource reads. |
| [Stage A live preflight](P0_SLICE_2A_STAGE_A_LIVE_PREFLIGHT_REPORT.md) | Historical: `os_sr_avchk` was OFF (`statecode=0`, `statuscode=1`) and its canonical definition matched the pre-hardening source. Its reported Solution membership and Console drift are not freshly verified here. |
| Retained session deployment summary | Historical, independently reported that the Flow clientdata matched its source, that the Flow was OFF, and that visible run count was zero at that check. This is not a claim about its current state or lifetime runs. |
| [Local hardened definition](../solutions/AvailabilityQuery/os_sr_avchk.clientdata.json) and [privacy contract](../solutions/AvailabilityQuery/availability-flow.contract.json) | Current repository source only, not a deployed Flow or proof that the service accepts or enforces the settings. |
| Public Microsoft documentation and exposed MCP/PAC tool schemas | Reviewed without sending project metadata externally or invoking their project-resource tools. |

**Live operation inventory:** one explicit-target PAC organization-check invocation and one independent, script-dispatched `WhoAmI` GET; PAC's internal service-request count was not measured. No project Flow, Solution membership, Candidate, Outlook, or runtime Flow read was made in this assessment. There were no writes, update attempts, retries, Flow executions, publications, activations, logins, environment selections, or provisioning operations. Environment identifiers, caller identities, credentials, tokens, and connection details are intentionally omitted.

## Reproduced offline structural comparison

The retained pre-hardening source and current local definition were independently parsed with duplicate-key rejection; a duplicate-key canary was rejected. Object keys were recursively sorted and serialized compactly as UTF-8 for canonical hashing, preserving array order. The earlier Stage A report records the same historical live canonical hash as the retained source:

| Artifact | Exact-byte SHA-256 | Canonical JSON SHA-256 |
|---|---|---|
| Stage A live decoded `clientdata` — historical report only | `BA19AC8D1D306B0934F3A4B35839BA4041437441064C28D051950C3B898F7A37` | `1B60A8E30C19728F16DBC7EE5F16F7EDD4015010B2F09890D6716580E378F864` |
| Retained pre-hardening source | `F901BAAE0ABC5F2A2ECCF74BF59E76FE05189A6E13BF86A981D6D6E4DBEB8811` | `1B60A8E30C19728F16DBC7EE5F16F7EDD4015010B2F09890D6716580E378F864` |
| Current hardened source | `0E1A1DE9CFECE98440B1EC8B52DCD76648A25826A06BCF36FAFCEFBB39C701B0` | `059106A6B6168313FE19067D81566BBB5BC11B85D3A145B4BCB07FBD251ECB66` |

The historical source and sanitized deployment summary were read from `rw\os_sr_avchk.clientdata.json` and `rw\rw-final.json` relative to the retained session evidence directory, not from repository files. The historical live exact hash above was reported by Stage A and was not freshly reproduced.

The historical strict recursive comparison found exactly **26 changed `runtimeConfiguration.secureData` locations**: one trigger and 25 actions. Removing only these privacy settings yields equal canonical definitions for the pinned pre-hardening and hardened sources used in that 2026-11-06 comparison. This result is not the current Production-versus-candidate comparison; the separate 2026-12-08 comparison found eight functional definition differences, described above. Neither offline result proves preservation of the live record's identity, OFF state, membership, bindings, or service-side behavior.

Each entry below is a separate changed location. `I+O` means `properties: ["inputs","outputs"]`; array order is as in the local definition.

| Type and transition | Exact trigger or action names |
|---|---|
| Trigger, absent → outputs | `When_a_Pending_availability_query_is_added` |
| Compose, inputs → I+O | `Compose_free`, `Compose_slot`, `Compose_validation_error`, `Compose_drift`, `Compose_location_drift` |
| Compose, absent → I+O | `Compose_terminal`, `Compose_canonical_slots`, `Compose_proposed_result` |
| If, absent → I+O | `Check_response_shape`, `Check_slot_eligible`, `Check_suggestion_valid`, `Check_suggestion_timezone`, `If_validated_snapshot` |
| AppendToArrayVariable, absent → I+O | `Append_observation`, `Append_slot` |
| Foreach, absent → I+O | `For_each_suggestion` |
| SetVariable, absent → I+O | `Set_result_slots`, `Set_location_snapshot`, `Set_ta_snapshot`, `Set_location_changed` |
| Scope, absent → I+O | `Evaluate`, `Reread_references`, `Map_failure` |
| OpenApiConnection, absent → I+O | `Read_query`, `Write_terminal_result` |

The following eight actions already had I+O in that historical source comparison: `Read_ta`, `Read_location`, `Find_meeting_times`, `Reread_ta`, `Reread_location`, `Find_invalid_attendees`, `Find_ta_entries`, and `Find_room_entries`. That checkpoint's 33 protected actions are not the current candidate's count or a current preservation inventory. For any future update, derive the action and trigger privacy checks from the exact approved candidate and fresh pre-image; the current contract lists its sensitive actions. Platform acceptance and preservation of each setting remain **unproven**; local JSON validity is not sufficient.

## Historical surface assessment (2026-11-06)

The table below records the original assessment only. Its unresolved concurrency
conclusion was superseded by the [Workflow capability proof](P0_SLICE_2A_WORKFLOW_CONCURRENCY_PROOF.md);
the remaining preservation, runtime, and authorization gaps are stated above.

| Surface or evidence | What is established | What remains missing |
|---|---|---|
| [Microsoft: manage cloud flows with code](https://learn.microsoft.com/en-us/power-automate/manage-flows-with-code) and [Workflow table reference](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/reference/entities/workflow) | The guidance covers flows on the Solutions tab, represents them as `workflow` records, describes `clientdata` as a JSON-encoded string, and shows a `PATCH` of selected Flow properties. The table reference lists `ClientData` among writable attributes. | The published update example changes description, owner, and state and uses `If-Match: *`; it does not demonstrate a version-conditional `clientdata` update or preservation of this Flow's settings. Do not copy its owner/state changes. |
| [Microsoft: conditional Web API operations](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/webapi/perform-conditional-operations-using-web-api) and [optimistic concurrency](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/optimistic-concurrency) | Generic Dataverse guidance describes version-specific ETags, precondition failure, SDK `RowVersion`, and the importance of optimistic-concurrency support for the table. | Generic table examples, the historical numeric version, or receiving an ETag do not establish that the exact solution-aware Workflow/clientdata update enforces the intended version condition. Endpoint-specific applicability and behavior are not demonstrated here. |
| Exposed Dataverse MCP | `read_query` can read records but has no explicit environment argument; `update_record` has no documented ETag or conditional-header argument. Neither was invoked for project data. | These schemas do not establish an explicitly targeted, conditional single-Flow update. |
| Exposed PAC MCP | Preview Flow-list and action-list schemas accept an explicit environment and workflow filter; `env_fetch` also accepts an explicit environment. These are read surfaces, not proof of update concurrency or privacy enforcement. | No exposed, demonstrated single-Flow version-conditional update. No project-resource listing or fetch was invoked. |
| [Power Automate Management connector: Update flow](https://learn.microsoft.com/en-us/connectors/flowmanagement/#update-flow) | A management update operation is documented. | Its published operation schema exposes no documented `If-Match` input and includes additional Flow properties. It is not demonstrated to preserve the required state and metadata under a version precondition. It was not invoked. |
| Solution import | General solution ALM is a distinct mechanism. | It is not evidence of an isolated, concurrency-protected, single-Flow definition update and is outside this assessment's authorization. |

Do not conflate four different things: SDK `Entity.RowVersion` is an SDK concurrency property; Dataverse `versionnumber` is a table column; `@odata.etag` is an opaque HTTP entity tag; and `If-Match` is an actual request precondition. A historical `RowVersion` or `versionnumber` is not a reusable HTTP ETag. A fresh ETag alone does not prove that the intended Flow update honors it; here the applicable contract and Workflow capability are established in the linked proof, and both must be revalidated for any later write. In the generic Dataverse guidance, `If-Match: *` prevents an upsert from creating a missing row; it does not compare the previously read version.

### Supported conditional update procedure — preparation only

```text
GET /api/data/v9.2/workflows(<same-approved-existing-workflowid>)?$select=workflowid,workflowidunique,name,ownerid,statecode,statuscode,category,type,clientdata
PATCH /api/data/v9.2/workflows(<same-approved-existing-workflowid>)
If-Match: <exact opaque @odata.etag from that fresh record GET>
Content-Type: application/json
Body: {"clientdata":"<escaped JSON string of the reviewed complete definition>"}
```

The [Workflow capability proof](P0_SLICE_2A_WORKFLOW_CONCURRENCY_PROOF.md) supports this exact-ETag update shape when a fresh metadata read confirms `IsOptimisticConcurrencyEnabled=true`. It does not establish preservation or authorize dispatch. Before a separately approved update:

1. Reconfirm the exact Production target, approved caller, Flow identity, OFF state, Workflow concurrency capability, Solution membership, owner, connection references/bindings, privacy settings, and a recoverable full `clientdata` pre-image. Keep identifiers and raw definition private.
2. Compare the fresh decoded definition with the reviewed candidate using duplicate-key rejection. Resolve the eight known Production/candidate differences (30-to-15-minute Graph coverage and duration-validation changes) and stop on any additional unreviewed drift.
3. Use a fresh `@odata.etag` from the exact GET of the same Workflow record. Send one PATCH with only the `clientdata` property, the exact `If-Match`, no redirects and no automatic retries. Never use `If-Match: *`, a stale token, Save As, or a whole-Solution import.
4. On an acknowledged response, perform the complete independent postflight in Gate 2. A `2xx` alone is not success. Stop without retry on timeout, lost response, precondition failure, unexpected normalization, or any mismatch.
5. Treat rollback as a separate authorized conditional PATCH of the captured original `clientdata`, using a newly fetched ETag and its own readback. A prior hash is not a recoverable rollback artifact.

## Prerequisites and exact Gate 2 readback

The [Stage A drift disposition](P0_SLICE_2A_STAGE_A_DRIFT_DISPOSITION.md) and [pre-activation readiness plan](P0_SLICE_2A_PRE_ACTIVATION_READINESS.md) remain relevant to their respective scope. Before any future Flow update:

1. Re-establish the approved Production target and caller for the specific operation; stop if identity or authentication cannot be verified. No login, profile/environment selection, or credential recreation is implied.
2. Read the exact Flow and its Solution membership. Verify Flow and installation identity, category/type, owner, OFF state, connection references and effective bindings; capture privacy settings and a recoverable full `clientdata` pre-image privately. Confirm Workflow optimistic concurrency remains enabled.
3. Reject duplicate keys and compare the complete fresh definition with the reviewed candidate. Resolve the known eight Production/candidate differences; any additional drift requires reassessment rather than overwrite.
4. Require a separately authorized, one-shot clientdata-only PATCH using the fresh ETag from that exact record, with no extra properties, state changes, redirects, or automatic retries. The supported concurrency method does not replace preservation evidence or write authorization.

**Gate 2, after any separately approved future update:** independently read the exact same Flow and its membership in the approved Solution, using a verified target and caller. Check:

- The same Flow/installation identity, owner, category/type, Solution membership, connection-reference identities and bindings, and OFF state (`statecode=0`, `statuscode=1`) as the verified pre-update snapshot. Compare sensitive identifiers privately; do not log or publish them.
- Duplicate-key rejection and complete canonical comparison against the specifically approved candidate, including the trigger, filter, concurrency, action structure, expressions, retries, terminal writes, and references. Unexpected server normalization or any other difference is a STOP for review, not an assumed equivalence.
- The trigger and every action marked sensitive in the exact approved contract, plus every action whose settings change in the approved delta. Check exact accepted `secureData.properties`; settings that are rejected, silently dropped, or rewritten do not pass.
- No unexpected state, membership, reference, or definition change. Report only sanitized pass/fail and hashes; do not persist raw clientdata containing sensitive connection information.

Any timeout, lost response, `412`, unexpected readback, or ambiguous outcome means **STOP; no automatic retry**. Do not infer success or failure from an incomplete response. A separately authorized read-only investigation may establish the actual state. Rollback is a separate decision and approval: it requires an approved baseline, a newly verified target and caller, a demonstrated conditional method and fresh concurrency condition, and its own readback. Never blindly restore a stale definition or change state as an improvised rollback.

## Separate functional and privacy gates

Gate 2 establishes configuration preservation only. It does not prove execution correctness or secrecy in run history. The Flow remains OFF under the present authorization.

- **Functional gate:** under a separately authorized synthetic runtime plan, test numeric parameter binding; WDL sorting and serialization; strict timezone handling; synthetic mailbox behavior; guard configuration and order; and separation of application authorization from connector identity. Preserve fail-closed scheduling and terminal-write behavior. Failures require STOP and review.
- **Runtime privacy gate:** separately inspect appropriately authorized synthetic run history for trigger outputs and the input/output behavior of each relevant connector, Compose, variable/array, Query, If, Foreach, and Scope action. Confirm that settings were not merely retained as JSON but actually prevent sensitive values from appearing. Record sanitized results only; any exposure or unsupported setting blocks activation and requires an architecture correction.

Any runtime execution or temporary activation requires its own explicit bounded approval and OFF-state restoration plan; this document authorizes neither. No Outlook, Candidate, or production business-data operation is part of the current assessment.
