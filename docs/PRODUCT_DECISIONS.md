# Product Decisions and Open Items

This log separates explicit product rules from choices requiring confirmation. Dated entries identify the applicable decision and acceptance evidence; a design proposal is not approval.

## Protected Booking evidence writer (owner decision, 2026-12-16)

[Issue 64 decision](https://github.com/WillDung/BSO-RS-Support/issues/64#issuecomment-7765080535) permits the explicitly configured Developer/Admin who is BSO 1 to be trusted for Booking evidence creation. Preserve Availability requester and result-writer controls, personal business and Graph calls, ordinary BSO isolation and change audit. Review any existing Availability overlap and platform restrictions before binding. No grant or deployment is implied. See [release controls](../automation/Round1Booking/README.md).

## Manual LEGO Career for GO LIVE (owner decision, 2026-12-16)

[Issue 64 decision](https://github.com/WillDung/BSO-RS-Support/issues/64#issuecomment-7762728927) defers automatic sync until after GO LIVE. Authorized administrators curate active Vietnam jobs from official LEGO Careers and retire closed entries. Preserve the displayed Job ID as text including leading zeros, title, country and official posting URL. BSO selection uses exactly one matching title or explicit manual resolution. Booking requires a saved valid Career link and CV URL. See the [disabled implementation](../automation/Round1Booking/README.md).

## Round 1 Booking via Power Automate (OWNER DIRECTION, 2026-12-14)

[Issue 64 owner direction](https://github.com/WillDung/BSO-RS-Support/issues/64#issuecomment-7702043772) selects one invoker-scoped Booking Flow with an atomic Core operation. Preserve the earlier worker branch and packages for evidence. Pause the blanket worker schema and queue rollout. Keep V2.1b and the read-only Bridge unchanged. The [disabled source candidate](../automation/Round1Booking/README.md) requires separate release and live acceptance decisions.

## NORMAL advisory Free/Busy test-data decision (OWNER APPROVED, 2026-12-12)

The owner removes the ATSSug project-specific synthetic-only data requirement
for the bounded NORMAL read-only advisory Free/Busy test. This explicitly
supersedes D4 below for that test only; D4 remains historical and applies to
synthetic DEV and booking tests within their approved scopes. Use one previously
identified authorized TA and one authorized Room, existing connections, approved
test Candidate and bounded Online/Onsite window. No business or calendar writes,
meeting content disclosure, additional permissions, or publication.

The D4 entry is a project architecture decision, not independent evidence of an
organization-wide policy. Recent execution reports describe a remaining external
synthetic-only restriction; its independent source has not been verified by the
Technical Lead. This decision does not lift an actual external restriction or
authorize bypassing execution-environment controls. If such a restriction
applies, keep the affected test blocked until valid authorization or approved
synthetic fixtures exist. Record the distinction accurately; do not treat
repeated project comments as independent proof of external policy.

## Scheduling-only Custom Page advisory availability (OWNER APPROVED, 2026-12-09)

Owner approves research and source implementation of a Scheduling-only Custom Page, preserving the existing Candidate Console and the approved Scheduling UI 2.4 interaction. Reuse ATSuggAvailabilityBridge and the existing authorized Microsoft Graph getSchedule connection. This is the preferred feasibility and implementation direction for advisory Busy/Free lookup, not approval of a live replacement or a proven runtime architecture.

- Retain Candidate Console WebResource and all unrelated operations. Preserve the approved TA -> applicable Meeting Room -> Interview Date -> automatic availability refresh -> contiguous 15-minute slots OR Common Free Windows with editable minute-precise start/end -> single confirmation interaction; retain separate unmerged TA/Room details and invalidate stale selections.
- Inspect actual existing Custom Page and bridge artifacts and supported Power Apps integration. Implement supported candidate-context navigation, authorized caller-scoped access and server-side TA/Room/date/mode validation before Graph. Do not trust caller-supplied mailbox addresses or actor identity. Prove run-only invocation, connection bindings, effective caller authorization for both BSO actors, DLP/licensing and existing Graph credential usability. No unsupported WebResource-to-Flow invocation, arbitrary browser messaging bridge or anonymous HTTP endpoint.
- Advisory response only: no independent Dataverse terminal-result writer is required for this proposed lookup path. Validate expected calendar identities, coverage, exact scheduleItems boundaries, timezone and status; return minimized Busy/Free/Unknown intervals, common-free windows, correlation and expiry. Never display unknown or stale data as Free. No raw mailbox addresses, subjects or provider error details in the UI. Do not present advisory results as trusted schema-v2 evidence or booking authorization.
- Preserve existing audited manual scheduling operation and Candidate access boundaries; verify supported invocation and compatibility before replacing the scheduling surface. Keep existing trusted result guards intact and automatic Outlook event creation/invitations/booking disabled. The previously approved independent-writer architecture remains a separate gated path for future trusted server results, not a prerequisite to this advisory lookup research.
- Use existing accounts, permissions, connections and infrastructure only. No account creation, role grants, new Graph consent, credential mutation, new connection, Production writes, publication, Flow changes/activation or live calendar tests authorized. Prepare source artifacts and offline tests; use non-production runtime only if an already authorized test location and explicit applicable test scope exist. If source artifacts or caller-scoped authorization cannot be obtained safely, report the exact blocker rather than fabricate implementation or runtime evidence.
- Freeze published UI 2.4 and qualified Core 1.0.20 V1-compatible / AVQ 1.0.4 availability-only artifacts until a separately approved replacement release is ready. Do not rebuild unchanged packages or deploy backend solely to support advisory lookup. Obtain separate exact-scope approval for any Production changes.

## Existing integration identity for Availability Result Writer (OWNER APPROVED, 2026-12-09)

Owner selects reuse of an existing integration identity and authorizes identification of a suitable identity and preparation of assignment of the existing Availability Integration Role. This is preparation and read-only qualification only; no Production modification before separate approval of the exact identity and scope.

- Preserve the strict independent result-writer boundary: writer distinct from both authorized BSO actors, exact writer validation, requester binding, freshness, guarded terminal handoff and fail-closed behavior. Distinguish Graph reader from Dataverse writer; verify actual connection bindings and effective identities, not merely display names.
- Inventory existing authorized integration identities only. Prefer an eligible least-privilege identity. Do not use an elevated administrator connector as a shortcut, create an account or connection, grant Graph permissions, or modify any credentials under this authorization. If no suitable existing identity can be verified, report the concrete blocker.
- Prepare the exact proposed assignment of the existing Availability Integration Role, whose recorded privileges are Global Read/Write on Availability Query and Global Read on Talent Acquisition and Meeting Location. Verify the actual role definition, effective privileges, target identity, existing connection suitability, and the minimum necessary assignment/rebinding scope. Keep sensitive identity evidence in protected operator storage. No actual role assignment or connection rebinding until explicitly approved.
- Prepare strict v3 configuration with the qualified resultWriterUserId and providerOperational=false; no invented identities or relaxed trust gates. Prepare separate bounded execution approval for exact identity/role/binding changes and the package/Flow/runtime sequence. Keep automatic booking disabled and manual fallback available.
- Freeze the qualified Core 1.0.20 V1-compatible and AVQ 1.0.4 availability-only packages and published Scheduling UI 2.4. No unnecessary rebuilds, new registrations or UI changes. Existing Graph connection authentication still requires actual verification by the authorized connection owner. No Production writes, Flow activation, package deployment or synthetic runtime test writes are authorized by this decision.

## Production Graph read-only qualification and NORMAL integration (OWNER APPROVED, 2026-12-09)

Owner confirms the Production Dataverse URL https://org14938ec2.crm4.dynamics.com and explicitly authorizes all necessary read-only Production qualification, verification of the existing Graph connection, preparation of target-bound manifests, and completion of NORMAL provider integration in source.

- Target VN LMV IT, expected environment ID 92e44afb-6c3a-eb1a-8154-4ed51e1e6e42, organization ID 0706072c-54ea-f011-872b-000d3ab60060; independently verify against active PAC context and Dataverse WhoAmI before target resource reads.
- Refresh complete Solution membership, security, installed package topology, exact rollback provenance, API handler/guard registrations, Flow definition/state and existing connection binding/identity evidence. Prepare target-bound manifests with real observations, never fabricated values.
- Complete the controlled NORMAL provider operational-state mechanism in source, preserving fail-closed behavior and independently verified trusted result-writer identity, runtime handoff and fresh exact-minute availability evidence. Do not simply flip IsOperational or bypass trust checks. Provide a versioned candidate if source changes require it; avoid intermediate deployments and unnecessary rebuilds. Preserve published Scheduling UI 2.4 and manual fallback.
- Existing connection verification is read-only under existing permissions; no new connection, credential mutation, reauthorization, consent, new permission, or Flow execution is authorized by this read-only decision. If interactive authentication is required, identify the precise operator action. Do not execute a test that creates or modifies a Dataverse request row under this authorization.
- No Production changes, package dispatch, Flow update/activation, UI publication, role/security changes, event/invitation, business-data mutation or automatic booking. Prepare one consolidated bounded deployment and runtime test plan for separate authorization.
- This resolves the target URL and read-only approval gates in PRODUCTION_GRAPH_AVAILABILITY_APPROVAL_REQUEST.md (commit 6f596bcbf0e9e7f792d48bc70b72d10bdb981e8f). It does not authorize the remaining write/test scopes.

## Publisher coordination simplification and live freeze confirmation (OWNER APPROVED, 2026-12-08)

Owner explicitly confirms that the exclusive publisher freeze is active and there are no conflicting deployment activities. Owner approves actual confirmation by the Owner or an authorized operator as sufficient publisher-coordination evidence, replacing the requirement for a separate independent observation. This decision supersedes the independent-evidence clause in the Scheduling UI 2.4 publication authorization b45d815ca84e2416470427874b70cacf69ebf7c0 and applies to future ATSSug publications unless superseded.

- Receipt of the actual Owner freeze confirmation was observed at 2026-12-08T21:22:49+07:00 (2026-12-08T14:22:49Z). This is an Owner attestation, not independently inspected tenant activity. Record it accurately as such, using this decision's commit as the source reference.
- The original UI-only exclusive window remains 2026-12-08T20:56:28+07:00 through 2026-12-08T22:56:28+07:00, Asia/Ho_Chi_Minh. No extension is granted. If the publisher's existing coordination freshness limit expires, obtain a fresh actual Owner or authorized operator attestation; do not manufacture timestamps or treat the window as proof of ongoing freshness.
- Continue Scheduling UI 2.4 publication with Scheduling24UiOnlyCompatibility, fresh Preflight, verified backup/rollback, exact ETags, scoped publication, and post-deployment verification. Apply at most once only if all applicable gates pass within the existing window. Preserve Core, AVQ, Flow, permissions and configuration; no automatic booking. No other Production writes are authorized.
- Reconcile the manifest and operator documentation with this decision without weakening the technical gates or mislabelling the Owner attestation as independent observation. If the implementation requires a coordination evidence type or source, use the true Owner confirmation and its actual receipt timestamp, with a verifiable reference to this commit. No repeat approval for the already approved release.

## Scheduling UI 2.4 UI-only publication (OWNER AUTHORIZED, 2026-12-08)

Owner explicitly approves publication to VN LMV IT Production using Scheduling24UiOnlyCompatibility, with a 120-minute exclusive publishing window starting immediately. Confirmation receipt observed using the local clock at 2026-12-08T20:56:28+07:00 (2026-12-08T13:56:28Z). Window starts at that timestamp and ends 2026-12-08T22:56:28+07:00 (2026-12-08T15:56:28Z), Asia/Ho_Chi_Minh.

- Baseline implementation: e080edc338335a0a3854fff55d8456537f4fa0b2. Use the existing guarded publisher's explicit Scheduling24UiOnlyCompatibility profile and exact reviewed 2.4 resources; keep installed Core 1.0.16, AVQ 1.0.3, Flow and security unchanged. Provider requests, availability and automatic booking remain disabled.
- Record actual fresh coordination observation, capture fresh Preflight, verified rollback bytes and ETags, and execute Apply exactly once only if every mandatory check passes and the window remains active. Owner receipt is not independent live coordination evidence. Do not backdate or extend the window, bypass gates, or retry an ambiguous write.
- Verify published/served readback and cache references, preserve journal, record outcome and push evidence. No package deployment, Flow update/activation, calendar call, booking, invitation, business-data mutation or unrelated customization is authorized by this UI approval. No repeat request for the same approval within its valid scope and window.

## Microsoft Graph getSchedule — official Availability Provider (OWNER APPROVED, 2026-12-08)

The owner explicitly selects Microsoft Graph getSchedule as the official Availability Provider, replacing Outlook Find meeting times (V2). This supersedes the historical Slice 2A provider decision (SLICE_2A_CUSTOM_GRAPH_PATH_ABANDONED) for availability only, and resolves the provider choice in the final Scheduling demo acceptance decision. Retain the historical records as evidence; their unrelated controls remain applicable.

- Reuse only existing authorized Microsoft 365/Graph and Dataverse connections and permissions. Verify the intended connection, effective identity, credential usability and existing permission sufficiency; if not sufficient, report the exact blocker without granting new permissions.
- Implement and integrate the approved TA -> Room where applicable -> Date -> availability -> dual time-selection UI. Use actual Graph scheduleItems timestamps and coverage validation for precise Busy/Free/Unknown, selectable contiguous 15-minute free slots and merged common-free windows with exact-minute inputs. Never represent unknown or synthetic data as free.
- Finish the trusted NORMAL-mode result handoff; do not merely flip IsOperational or TrustedResultHandoffVerified. Prepare the exact existing Flow clientdata-only conditional update, fresh ETag, preservation readback, rollback, controlled test mailbox scope and activation sequence; verify the package and API composition required for the provider. Keep external booking, invitations and automatic booking disabled.
- Owner authorizes continued implementation, integration and preparation for Production, not an actual Flow update/activation, package deployment or a new UI publication. The previous UI approval was consumed for release 2.3; prepare a separate bounded release for the approved final demo. Do not reuse old approval or publishing window.
- Coordinate with the local unpushed UI commit 4b02a6a: preserve it, reconcile this documentation commit without force-pushing, and push the integrated source. Reuse existing qualified artifacts where source is unchanged; avoid additional architecture proposals and unnecessary rebuilds.

## Scheduling demo final acceptance (OWNER APPROVED, 2026-12-08)

Owner explicitly approves the latest Scheduling demo described in the preceding selection-sequence decision (commit 2690582e8a1ebc306795afe8bdc425987e6f79f8). Freeze that UX as the implementation acceptance target: TA -> Meeting Room (where applicable) -> Interview Date -> automatically load real availability -> choose contiguous free 15-minute slots OR Common Free Windows with editable exact-minute start/end -> one Validate & Confirm action. Keep detailed unmerged TA/Room Busy/Free/Unknown evidence. Clear stale selection and refresh availability when inputs change. Remove the independent manual workflow only after the verified replacement is operational. Demo data is illustrative and must not be shipped as live availability.

Implement the approved demo on top of the published 2.3 baseline. Do not confuse the already published 2.3 UI with acceptance of the final demo implementation. Prioritize actual provider integration rather than repeated unchanged-source builds. The Graph getSchedule route versus the historical Slice 2A Outlook Find meeting times (V2) decision remains a separate explicit architecture decision: propose reuse of the existing authorized Graph connection for exact scheduleItems evidence, subject to identity and permission verification and owner confirmation. No new permissions or infrastructure. This demo approval does not authorize Production Flow update/activation, package deployment, new UI publication or automatic booking. Prepare the exact bounded deployment and controlled read-only test plan.

## Scheduling selection sequence and dual time-selection modes (OWNER CORRECTION, 2026-12-08)

Owner clarifies the required interaction sequence: select Talent Acquisition, select Meeting Room, select interview date, then select time slots. Common Free Windows is the alternative to selecting 15-minute slots: enter start and end times directly at minute precision. This supersedes earlier UX decisions excluding a 15-minute visual slot selector or treating Common Free Windows as the only selection method.

- Required order for on-site scheduling: TA -> Meeting Room -> Interview Date -> fetch real Outlook availability -> select time -> validate and confirm. For online interviews preserve existing room-not-applicable business rules; do not invent a room requirement. Changing any input invalidates the previously loaded availability and selection, and triggers a fresh query once required inputs are valid.
- One scheduling workflow with two time selection modes: selectable 15-minute Free slots (show both Busy and Free, partial/unknown not selectable; contiguous selection only), or Common Free Windows with merged continuous verified common-free ranges and editable exact-minute start/end. The latter must not round to 15-minute boundaries or require selection of grid cells.
- Preserve separately detailed actual TA/Room Busy/Free/Unknown interval boundaries; only the common-free summary is merged. Use exact provider scheduleItems and validated coverage, not coarse availabilityView alone, for availability claims. Both selection modes feed the same validated interval and confirmation action. Preserve applicable duration and business rules, revalidate exact interval before booking, and clear stale selection on reference/date changes.
- No separate manual scheduling workflow once the verified replacement works. Until real availability and booking are qualified, retain the existing operational fallback clearly distinguished from verified booking, without presenting unverified data as free.
- This UX clarification authorizes source implementation, not Production publication, Flow activation, package deployment or automatic booking activation.

## Unified verified-availability scheduling UX (OWNER FEEDBACK, 2026-12-08)

Owner states that with Common Free Windows present, a separate Manual Scheduling workflow is no longer needed. Interpret this as a single user-facing scheduling flow, retaining the previously requested minute-precise editable start/end within a verified common-free window and detailed unmerged Busy/Free evidence.

- Once live NORMAL Outlook availability and the booking path are qualified, consolidate the user-facing scheduling actions into selection of a common-free window, exact-minute time adjustment, conflict revalidation and one confirmation action.
- Do not remove or disable the currently operational manual scheduling fallback in Production while the Outlook provider or replacement booking path is unavailable. Retain historical manual schedule readback and backend compatibility; removal of the independent UI path is conditional on verified replacement functionality.
- Unknown or unavailable provider evidence must not be presented as free. Preserve separate TA/room details and existing duration rules.
- This is a product UX decision, not approval for another publication, Flow activation, backend deployment or automatic booking activation.

## Bounded Scheduling UI publishing window (OWNER CONFIRMED, 2026-12-08)

Owner explicitly confirms an exclusive publishing window beginning immediately at confirmation and lasting 120 minutes, with fresh Preflight and backup followed by exactly one guarded Scheduling UI Apply only if all mandatory checks pass. Existing owner approval commit 76b2395f8ac113f1a38c926f709cd15649f01479 remains the authorization basis.

- Confirmation receipt observed at 2026-12-08T13:42:28+07:00 (2026-12-08T06:42:28Z), using the current local clock immediately after the owner's message. Window start: 2026-12-08T13:42:28+07:00; window end: 2026-12-08T15:42:28+07:00; timezone Asia/Ho_Chi_Minh.
- Owner confirms exclusive publisher coordination for this bounded window. The receipt is not an independent observation of live coordination or resource freshness. Executing operator must record actual fresh coordination observation according to the publisher's 15-minute limit, refresh preflight/backup/ETags, and execute only within this window.
- Scope: the three minute-precise Console WebResources only; no backend, Flow, security, automatic booking, or unrelated changes. Stop without retry if outcome is ambiguous. No repeat deployment approval if existing conditions remain valid. If the window expires, do not backdate or invent coordination evidence.

## Minute-precise Scheduling UI publication (OWNER AUTHORIZED, 2026-12-08)

The owner explicitly approves publication of the new Scheduling UI on VN LMV IT Production, conditional on compatibility with the installed Core, exact resource hashes, fresh ETags and required rollback checks passing. The owner confirms an exclusive publishing window. This is authorization for the scoped Console publication, not a claim that it has occurred.

- Use the reviewed minute-precise Console release manifest and existing guarded publisher; preserve Core 1.0.16/v2, current business operations, existing configuration and security. Verify the exact live resource identities, hashes and freshness against the captured baseline and protected rollback bytes. If the rollback route is incomplete, qualify the existing supported restore path before writing; do not substitute historical manifests or invent evidence. Confirm the exclusive window remains valid at execution.
- Execute only the manifest-bound resource updates and scoped publication; no PublishAll, unrelated customization, package deployment or role changes. Preserve the journal, verify published readback and do not blindly retry ambiguous writes. Report actual results and controlled UI acceptance; missing Outlook availability must be shown honestly.
- Continue verifying and restoring the existing authorized Outlook connection using the legitimate operator and existing permissions. Do not disclose credentials or change identity boundaries. No automatic booking activation; this authorization does not authorize Flow-definition mutation, Flow activation, Core/Availability package deployment or external booking.
- Do not request the same UI publication approval again if its conditions remain satisfied. Prioritize visible delivery. Record any genuine execution blocker precisely.

## Scheduling UX: selectable merged windows and exact-minute detail (OWNER CORRECTION, 2026-12-07)

Owner rejects the proposed fixed 15-minute calendar grid. Focus delivery on the scheduling experience and real Outlook Busy/Free availability.

- Primary selection: show only merged continuous common-free windows that can accommodate the selected interview duration, selectable directly. Selecting a window populates an editable valid start/end time; do not require a fixed grid.
- Manual time entry: allow arbitrary minute-precision start/end (HH:mm), with immediate validation against known availability. Do not round to 15-minute increments.
- Detailed availability: simultaneously show both Busy and Free intervals, retaining actual minute-level provider event boundaries without coalescing detail into the primary merged windows. Expose TA and room availability and common availability as applicable. Preserve unknown/tentative/out-of-office distinctions or conservatively classify unavailable; never treat missing provider evidence as free.
- Use actual provider scheduleItems start/end timestamps and validated coverage for minute-level availability; availabilityView alone at 15-minute resolution cannot prove exact-minute availability. Confirm the existing Graph response/connection supports required evidence; otherwise report unknown precision rather than inventing it. Use Vietnam-local presentation and UTC storage; revalidate the selected exact interval before booking.
- Retain 30/45/60-minute duration options as defaults and allow a configured whole-minute custom duration from 1 through 480; exact times remain subject to business validation. Manual scheduling without checked availability must remain clearly distinguished from verified calendar booking.
- This supersedes the earlier 15-minute visual-grid requirement in Visible product delivery priority. No live publishing, role change or flow activation authorization is implied by this UX correction.

## Visible product delivery priority (OWNER FEEDBACK, 2026-12-07)

Owner reports that the first five administrator UI UAT steps (launch, create, edit, record call, proceed to scheduling) pass but are existing functionality, not the requested new product experience. Owner explicitly asks where the new UI is and why scheduling Busy/Available is not visible. Prioritize integration and delivery of these visible features rather than additional deployment-tooling work or repeated legacy-function UAT.

- P0: integrate the reviewed Candidate Console modernization (PR #60) with the current Core-compatible Console source; resolve runtime/cache/config conflicts, preserve working operations, and prepare an exact publishable WebResource update with focused regression tests and recovery.
- P0: deliver NORMAL-mode read-only Outlook availability (TA, room as applicable, merged common-free windows, minute-precision schedule-item details, explicit unavailable/unknown states), using existing authorized provider connections. Reconcile the calendar integration branch and actual installed API/flow contracts; do not use synthetic identities/scopes or fake availability to enable NORMAL. Separate read-only availability from external booking mutations.
- P1: Outlook/Teams booking, invitations, reschedule/cancel with real provider verification and appropriate authorization; no automatic booking activation merely to show availability.
- Existing Core 1.0.16 and active v2 are the current deployed baseline. Owner-reported first five UI steps are not independent persistence verification or complete two-user acceptance. Remaining UAT is separate from integrating the new UI. Preserve the paused-submission and current Production controls until the appropriate acceptance/authorization.
- No additional infrastructure, privileges, unnecessary rebuilds or redundant governance. Reuse existing code and connections; only rebuild Core if the required NORMAL availability change actually needs it. Publish/flow activation/production mutations require their applicable authorization; this priority entry is not authorization for those actions.

## Core 1.0.16 configuration-only continuation (OWNER AUTHORIZED, 2026-12-07)

The owner explicitly authorizes one guarded ETag-conditional configuration-only activation on VN LMV IT Production following reconciliation at commit `751cfccf8c4c49d7d6ea89a25150cb8de2d6c4af`. The owner accepts the installation evidence from PAC success and reconciled topology (assembly 1.0.16.0), explicitly acknowledging that exact server package bytes/hash could not be verified. The owner confirms ATSSug remains paused.

- The original package dispatch authorization is consumed. No package redispatch, rebuild, privilege change, Calendar activation or recovery dispatch is authorized.
- Use only the previously verified exact-organization v2 policy, SHA-256 `14a2ab718fe64300fc9e4415fcc678aa852b5579fe40c3d55788b92e12a55c2c`. Preserve the original Apply journal (SHA-256 `6b55f7a2eb57c24ae62b047ba3c4f2e123d7ffa6abd3ef844dc32d461501c88f`), reconciliation evidence and protected v1 recovery value (SHA-256 `537685e64a07503ac522bea82537637944bdbaaffe4f91d7ab3f22d5c2223565`). Never fabricate missing original journal evidence; preserve the original and separately record any newly captured verified evidence.
- Implement or verify a dedicated configuration-only route with action-bound approval, fresh exact-target reconciliation, unchanged relevant security/topology, current v1 value and record identity/ETag checks, durable new continuation journal, and verified protected recovery inputs before any mutation. Test the actual route offline, including zero package dispatches, interruption and ETag conflicts. Do not call Apply to activate v2.
- If all mandatory checks pass, perform one conditional configuration write and verify readback. On an ambiguous result, stop writes and reconcile read-only; do not retry. If a prerequisite fails, stop before mutation. Recovery remains separately authorized.
- After consistent package/configuration state is verified, perform controlled Admin Business UAT under the existing authorized BSO User 2 session. Keep ordinary-user acceptance separate; do not claim it from administrator testing. Preserve audit and report actual results before resuming normal submissions.

This decision records owner authorization, not execution or live acceptance. Local action-specific approval evidence must bind the actual verified inputs and this decision; do not commit identities, configuration values or protected journals.

## Core 1.0.16 submission quiescence (OWNER CONFIRMED, 2026-12-07)

The owner explicitly confirms ATSSug submissions are paused and no transactions are in progress. Proceed with the previously authorized single guarded Production Apply against the qualified release, using the prepared local v2 policy and approval evidence. This is an operational confirmation, not a new dispatch allowance. Check the existing journal before dispatch and preserve all mandatory freshness, target, security and recovery checks. If the pause no longer holds or any mandatory check fails, stop before dispatch; never repeat an ambiguous Apply. After verified package and v2 readback, perform controlled business UAT with the existing authorized administrator session (BSO User 2). Defer BSO User 1 UAT until an existing authenticated session is available; administrator UAT is not ordinary-user acceptance. No rebuild, privilege change or Calendar activation. This records the owner's confirmation, not execution or independently observed quiescence.

## Core 1.0.16 Production deployment (OWNER AUTHORIZED, 2026-12-07)

**Source:** explicit owner approval in the ATSSug conversation on 2026-12-07, authorizing Core 1.0.16 and exact-target v2 configuration deployment on VN LMV IT Production against qualified commit `ea24f88969572aadfa3274b24c52b9eb9f132092`.

- Authorized operation: `CORE_1_0_16_ASSEMBLY_AND_V2_CONFIGURATION`, exactly one guarded Apply with the qualified package SHA-256 `5067a2292132d64190749371db89e494c46ffcb59cfbf6fa97303f228c80521e` and verified recovery package SHA-256 `8615d30b01f3f6355b4b6e9af9d7bd63d33aeb6782d001a4998125c0dd85f2a5`.
- Owner confirms backup/recovery and rollback plan and agrees to pause ATSSug submissions during migration. The local operator must verify actual quiescence and required recovery inputs before dispatch. Construct the exact-org two-principal v2 policy and schema-v1 action approval locally from verified evidence, including the actual policy hash and this approval reference. Keep identities, configuration values and protected evidence outside Git.
- Preserve all mandatory target, freshness, topology, security and action-specific approval checks. If conditions fail, stop before dispatch. If dispatch outcome is ambiguous, do not repeat Apply; follow guarded read-only reconciliation. Recovery plan confirmation is not a separate authorization to execute Recover.
- After verified package and v2 readback, conduct controlled business UAT under the approved identities; report actual operation results, transaction/history integrity and any ordinary-user record-sharing limitations. No rebuild, privilege or role change, Calendar activation or destination deployment.
- This entry records authorization, not execution, live acceptance or a claim that the local approval JSON has already been created.

## Production-to-Production delivery (OWNER CORRECTION, 2026-12-06)

Both the current environment and the future destination environment are Production environments, as explicitly confirmed by the owner. The current Production environment is used by the owner as Developer/Admin to develop and validate ATSSug; later the solution will be published into another person's Production environment. This supersedes the previous DEV-first classification. Development activity does not change the environment type.

- Prioritize functional delivery in the current Production environment using existing authorized access and applicable Production change controls. Do not classify the target as DEV or use DEV-only exceptions merely to expedite release. Historical tooling labels and organization-specific development branches must be independently checked for compatibility with actual Production classification.
- Separate current-target release acceptance from future destination acceptance. Do not require the future destination's identities, sharing or connections to qualify the current target; preserve security and authorization for all actual current-target users and data.
- Reuse the Core 1.0.16 artifact and existing offline evidence where compatible. Verify actual target classification, supported runtime paths, exact package/configuration migration, recovery and relevant security evidence. No blind repinning, permissions expansion or bypass of mandatory controls.
- Prepare portable solution deployment, with destination-specific connection references, environment variables, identity and role mappings, record access and business UAT. Do not carry source-environment identity bindings into destination blindly.
- Keep Calendar activation separate. No new DEV environment or governance framework requested. No live Apply, permission or configuration mutation authorized by this documentation correction alone.

**Source:** owner decision at commit `b2057ca4bf599880b28f1fce03f77a87e46ab752`. Both the current environment and the future destination are Production; development activity does not change the environment type. Use existing authorized access and applicable Production controls, not DEV-only exceptions. Qualify the current target independently of the future destination's identities, sharing and connections, without weakening current-target security.

Reuse the Core 1.0.16 artifact and verified evidence where compatible. Prepare a portable Solution with destination-specific identity, role, access, variable and connection mapping; do not copy source bindings blindly. Keep Calendar activation separate. This decision does not authorize live Apply, permission changes or configuration mutations.

## Two-user Core authorization (OWNER DECISION, 2026-12-06)

**Source:** the owner's "FINAL AUTHORIZATION SIMPLIFICATION" directive and the earlier two-user decisions recorded at commit `43a5440f637bc95ea4c2c93015fccbc33277066d`.

- The owner approved two users for equivalent recruitment duties, subject to identity verification; identical platform roles are not required. Preserve legitimate existing System Administrator access, while retaining direct-write restrictions for ordinary BSO users. An administrator's native Dataverse capabilities remain available outside the application and are not an application authorization mechanism.
- NORMAL operations must still validate the authenticated caller, explicit business policy, record scope, transaction, audit and idempotency; neither administrator bypass nor impersonation is part of the application workflow. The corrective policy requires actor ownership or effective record Write in addition to Read, so shared-record coverage must be verified separately.
- Synthetic isolation retains its separate restrictive caller and guard contract. Core Recruitment qualification is independent of Calendar activation; the existing Calendar requester/writer boundary is not expanded.
- This decision does not authorize role or Dataverse changes, policy activation, deployment or Apply. Source-only test results do not establish live authorization or transaction behavior.
## Two equivalent business users (OWNER CLARIFICATION, 2026-12-06)

**Source:** Owner confirms one of the two users is the owner personally and the other performs equivalent business duties. ATSSug is a Lightweight Internal Application for two equivalent recruitment users.

- Both users require the same business capabilities, not necessarily identical Dataverse administrative roles. Preserve legitimate existing administrative assignments subject to organizational policy; do not treat administrator rights as proof of ordinary-user authorization or rely on bypass/impersonation to implement business operations.
- Verify both actual identities locally and their permitted Core access. The observed System Administrator inheritance for BSO 2 requires confirmation of legitimate existing scope; the reported missing Candidate Create privilege for BSO 1 requires checking the actual server-side authorization path. Do not grant privileges, elevate execution, or bypass checks to make tests pass.
- Both users are intended to use recruitment workflows including Create/Edit, Record Call, Manual Scheduling and results/history; Calendar and booking are separate acceptance scope. Existing requester/writer runtime authorization remains unchanged until separately qualified.
- Reconcile only verified candidate-specific security baseline evidence after resolving the actual access findings. Do not require identical roles or historical headcount. Preserve Core 1.0.15, verified rollback, and 106-row membership. Read-only Preflight only; no rebuild, new rights, role changes, Apply, deploy or activation.

## BSO dual-role acceptance and independent Core release (OWNER APPROVED, CONDITIONAL VERIFICATION, 2026-12-06)

**Source:** Product Owner approves the two existing BSO accounts and permits BSO User 2 to also be the technical Result Writer, conditional on verifying exact identities and appropriate effective access. Apply Lightweight Internal Application.

- Supersedes the earlier requirement that the technical Result Writer must not be a BSO application user. The Calendar requester and Result Writer must still be distinct principals. Preserve caller/initiator checks, existing connector authorization and the single configured Calendar requester; no implicit second requester.
- Confirm the two actual accounts locally with the owner, including the dual-role identity. Review effective Core access for both, including inherited rights and the writer's elevated access, against intended business scope. No additional privileges, new identities, role changes or blanket acceptance of unauthorized access.
- Core Recruitment deployment qualification is independent of Calendar activation. Keep Calendar/automatic booking disabled pending separate runtime authorization and acceptance. Do not treat a Calendar-only issue as a Core blocker if independence and relevant security invariants are verified. Do not waive shared security requirements.
- Once the approved principals and current effective security scope are verified, reconcile the candidate-specific security fingerprint and protected baseline consistently, retaining historical evidence and disclosing any unavailable historical principal snapshot. Run existing read-only Preflight. Keep identity details outside Git.
- Preserve the qualified Core 1.0.15 package, verified 1.0.13 rollback and approved 106-row Solution membership. No rebuild, new permissions, Dataverse writes, Apply, deployment, registration, publish or activation authorized.

## Two official BSO users (OWNER APPROVED, CONDITIONAL IDENTITY VERIFICATION, 2026-12-06)

**Supersession:** the dual-role decision above permits the verified second BSO to be the Result Writer; the remaining identity and security requirements below still apply.

**Source:** Product Owner explicitly approves two official BSO users for ATSSug, conditional on verifying that the two existing directly assigned BSO-role accounts are the intended authorized users. Apply Lightweight Internal Application and existing rights only.

- This supersedes the historical single-BSO application-user headcount, not the existing Calendar runtime's single configured requester binding. The second user's Calendar access remains subject to the existing authorization boundary; do not enable a second requester or change routing implicitly.
- Confirm both actual principals against owner-authorized identities using protected local evidence. The observed count of two direct assignments is not identity approval by itself. Preserve the distinct technical result-writer identity; it is not automatically an approved BSO user.
- Reconcile the current security baseline using the exact verified assignment set, canonical privilege maps, relevant security metadata and existing effective access. Verify no unauthorized principal, privilege expansion or unexpected team assignment. If the historical hash cannot be decomposed, record that limitation and review the current scope explicitly; do not claim historical equality.
- Once identity and security scope are verified, update only the candidate-specific security fingerprint and associated protected baseline consistently. Do not change historical pins, roles, team membership, privileges or Dataverse data to satisfy release tooling. Keep identity values and detailed evidence outside Git.
- Run the existing read-only Core 1.0.15 Preflight after reconciliation; preserve the qualified artifact and verified rollback. No rebuild, new permissions, registration, Apply, deployment, publish or activation is authorized by this decision.
- Any future implementation for two-user Calendar requester support must preserve caller/initiator checks and requester/result-writer separation and use existing authorized rights. This decision is not live Calendar acceptance.

## Lightweight Internal Application (OWNER REQUIREMENT, 2026-12-06)

**Source:** Product Owner directive: ATSSug serves only two users; avoid excessive barriers. Apply **Lightweight Internal Application — BUSINESS FIRST** across development, release and operations.

- Optimize for a small internal application, not enterprise-scale release governance. Prioritize working recruitment workflows, usability and acceptance by the actual users.
- Prefer simple existing architecture, permissions, connections and tooling. Do not introduce new infrastructure, certificates, privileges or release frameworks by default.
- Simplify project-added release gates: use target identity, affected package/assembly/handler/API/dependency checks and relevant security invariants. Whole-Solution version or membership drift alone should not block an assembly-only update when the relevant dependencies and security boundaries have been verified. Reconcile relevant drift; never blindly repin or disable validation.
- Reuse verified previous artifacts or existing supported recovery mechanisms. Avoid mandatory custom rollback frameworks or repeated rehearsals for every routine release unless required by risk or organizational policy.
- Keep release manifests, journals, documentation and approvals minimal; avoid repeated comprehensive security reviews where the security boundary has not changed. Retain necessary audit evidence and applicable organizational requirements. Project-specific CMS signing may be removed only when confirmed not mandatory.
- Prefer focused regression tests plus real business UAT. Offline test results are not evidence of live functionality. Prioritize Create/Edit Candidate, Record Call, Manual Scheduling, Calendar availability, authorized Outlook/Teams booking, Reschedule/Cancel, results and history.
- One Product Owner decision path for project-level approvals; this does not replace mandatory organizational approvals or authorize an unspecified live mutation.
- Minimum release path: Build/Test → verified recovery option → exact-target scoped deployment → business UAT → GO LIVE.
- Preserve data, least privilege, confidentiality, correct environment, recovery capability and existing authorized connector boundaries. Two application users does not imply two BSO requesters, changing the existing requester/result-writer separation, or expanding roles. Existing specific business and security decisions remain in force unless explicitly superseded.
- Apply these principles to Core 1.0.15 and Calendar work. Review and implement narrow tooling changes where justified; this policy entry is not evidence that gates have already been changed, nor authorization to bypass existing checks, merge code, deploy, publish or activate.

## Combined Calendar participants (APPROVED, 2026-11-11)

**Source:** the owner's latest "UPDATE CALENDAR PARTICIPANT REQUIREMENTS" directive. This supersedes any assumption that BSO, TA and room are all mandatory for availability.

- BSO is an **optional calendar participant** and is excluded from the mandatory Free/Busy intersection. Preserve existing administrative privileges and keep business designation distinct from connector identity and security-role assignments.
- TA is a **required attendee**; the meeting room is a **required resource** for Combined/Onsite Calendar. Both must be free throughout the full exact-minute interview interval. Online remains TA-only.
- Reuse existing references and the authorized Outlook connector. The owner's latest room mailbox supersedes the earlier room target; exact endpoint values and IDs remain outside Git. Only necessary reference mappings may be updated.
- Do not give TA administrator privileges, alter the synthetic-profile actor, reinstall Candidate Core, create Outlook events, or send email. Calendar UI remains disabled until live provider acceptance.
- Existing source already sets `IsOrganizerOptional = true`, supplies TA as `RequiredAttendees` and Onsite room as `ResourceAttendees`, and ignores organizer availability when validating slots. This is source behavior, not proof of deployed Flow/provider acceptance.

Actual mapping, privilege-preservation and provider results are recorded in [Current State](CURRENT_STATE.md).

## Single-BSO Check Calendar (APPROVED, 2026-11-07)

**2026-12-06 clarification:** the two-official-BSO decision above supersedes the historical application-user headcount only; the existing single Calendar requester binding and technical identity separation remain unchanged.

**Source:** the owner's "SIMPLIFY TO SINGLE-BSO CHECK CALENDAR" request.

- Exactly **one intended BSO application user**. Reuse the existing authorized BSO identity, Candidate Core workflow, Availability Query table, `os_sr_avchk` Flow, Solution components and one authorized Outlook connector identity.
- **Owner identity confirmation (2026-12-02):** the existing configured `RequesterUserId` is the permanent official BSO; the existing `ResultWriterUserId` remains the distinct environment-owner identity used for the trusted result write. The earlier test-only label for the requester is historical and does not change this business designation. Keep UPNs and environment-bound identity values out of tracked documentation and configuration examples.
- Do not add BSO users, requester routing, teams, tenant-wide permission management or a new isolation architecture to deliver Check Calendar. Offline synthetic fixtures do not establish a multi-user product requirement.
- Dataverse privileges remain the server authorization boundary. Verify the existing BSO's permitted reads and the bounded DEV query scope; a `[DEV]` label is not permission. If an existing read path cannot demonstrate the required scope, identify only its smallest correction rather than silently broadening access.
- The existing technical result-writer principal is **not a second BSO user**. Preserve the implemented requester/result-writer and caller/initiator checks. This decision does not authorize merging those principals, changing roles or substituting connector identities.
- The owner-supplied TA and room endpoints are intended integration targets, not proof of reference mapping, mailbox permission or consent. Keep target-specific values outside tracked source. Verify the exact selected reference IDs and resolved addresses for the controlled request; do not introduce a tenant-wide target-management system by default.
- On 2026-11-07 the owner approved the seven previously proposed Availability values and specified timezone for the internal DEV smoke. The subsequent "RESUME ALREADY-AUTHORIZED 7-VALUE DEV WRITE" correction confirms scoped authorization for up to seven create-only value records, subject to the exclusive-window or proven atomic-create safeguard and fresh prewrite gates. No other tenant writes or Production policy are approved; the values are not yet effective. See [Current State](CURRENT_STATE.md#approved-check-calendar-dev-values-2026-11-07).
- First runtime is **one controlled Onsite request**, with no booking or Candidate mutation, followed by verified Flow OFF and Console Availability disabled restoration. Keep existing fail-closed controls and privacy, concurrency and scoped write approvals.
- This 2026-11-07 calendar decision does not itself authorize Candidate access or Production go-live. The separate owner business Go Live decision for NORMAL Create, limited to initial owner-entered real Candidate data, is recorded in the [1.0.9 release manifest](CANDIDATE_CORE_NORMAL_CREATE_1.0.9_RELEASE_MANIFEST.json) and does not satisfy organizational controls.

Current preparation and actual missing configuration are recorded in [Current State](CURRENT_STATE.md) and the existing [runtime handoff](P0_SLICE_2A_BUSINESS_RUNTIME_CRITICAL_PATH.md#10-connected-build-and-first-runtime-handoff).

## Production readiness decisions still open (29 October 2026)

No approved decision is recorded for the following scope. Keep each unresolved item as `PRODUCT_DECISION_REQUIRED`; do not infer a launch decision from design requirements or prior DEV acceptance.

| Topic | Current disposition | Required decision |
|---|---|---|
| Outlook/email | `PRODUCT_DECISION_REQUIRED` | Decide whether email dispatch is in initial launch; if enabled, approve connector identity, sender, DLP, idempotency, privacy, and recovery controls. |
| Teams | `PRODUCT_DECISION_REQUIRED` | Decide initial-launch inclusion and meeting-link/organizer behavior. |
| Calendar/free-busy | `PRODUCT_DECISION_REQUIRED` | Decide when external availability and booking are enabled; approve identity, access, and uncertain-outcome handling. |
| Rooms | `PRODUCT_DECISION_REQUIRED` | Decide whether offline room resource availability is in the initial enabled scope. |
| SharePoint/CV | `PRODUCT_DECISION_REQUIRED` | Decide whether CV binary storage is needed; approve access, retention, scanning, and the launch model. The owner approved URL-reference-only scope for CP1.1-A.2 on 4 December 2026; this does not approve production launch or establish external content identity. |
| LEGO Careers | `PRODUCT_DECISION_REQUIRED` | Decide initial-launch inclusion; confirm proxy API contract and owner before implementation. |
| ATSugg migration | `MIGRATION_DECISION_REQUIRED` | Approve either `GREENFIELD_NO_IMPORT` or `MIGRATION_REQUIRED`. No ATSugg data was inspected. |
| Production support/recovery ownership | `OWNER_REQUIRED` | Assign deployment, rollback, support, monitoring, incident escalation, and backup/restore validation owners; decide recovery objectives. |

These are external business/organizational decisions, not local implementation defects. See [Readiness Blocker Ledger](READINESS_BLOCKER_LEDGER.md) and [Production Release Runbook](PRODUCTION_RELEASE_RUNBOOK.md).

## P0 Slice 2 calendar integration (PROPOSED / ARCHITECTURE APPROVED)

**Technical Lead continuation approval (2026-11-05):** `P0_SLICE_2A_MEMBERSHIP_VALIDATOR_FALSE_NEGATIVE_CONFIRMED`, `P0_SLICE_2A_PARTIAL_SCHEMA_ACCEPTED_FOR_CONTINUATION`, `P0_SLICE_2A_OUTLOOK_OFFLINE_REFACTOR_ACCEPTED`. Child membership can use exact metadata + owning entity root behavior 0 + exact unmanaged export evidence instead of an explicit child row. `maxc` = Maximum Candidates / `os_sr_avq_maxc` is approved, bounded by the offline 1-200 provider contract. The authorized provider-independent continuation stopped on a new integration-role exact-map mismatch; see the [execution report](P0_SLICE_2A_DEV_PROVISIONING_REPORT.md). No provider execution, runtime enablement, guard deployment or role assignment was authorized/performed.

**Latest bounded DEV direction (2026-11-05):** `SLICE_2A_OUTLOOK_CONNECTOR_DEV_PATH_FEASIBLE`, `SLICE_2A_DEV_IDENTITY_OPTION_A_APPROVED`, `SLICE_2A_SYNTHETIC_MAILBOX_PREREQUISITE_MISSING`, `SLICE_2A_CUSTOM_GRAPH_PATH_ABANDONED`. For later DEV functional testing, Option A uses the existing owner connection without representing it as the BSO's Microsoft 365 identity. This supersedes the custom-Graph provisioning path below, not the fail-closed/privacy/Candidate-independent boundaries or any Production identity gate. A concurrent [stop report](P0_SLICE_2A_DEV_PROVISIONING_REPORT.md) describes partial provider-independent schema creation and an unassigned future least-privilege role; those observations are **unverified in this offline session**. This offline task authorizes or creates no connection, connection reference, Flow or provider call.

**2026-11-05, owner and technical-lead direction:** D1–D8 are approved at architecture level with the qualifications below. The owner supplied `SLICE_2A_OUTLOOK_CONNECTOR_PREFLIGHT_ACCEPTED`, `SLICE_2A_OUTLOOK_CONNECTOR_DEV_PATH_FEASIBLE`, `SLICE_2A_DEV_IDENTITY_OPTION_A_APPROVED`, `SLICE_2A_CUSTOM_GRAPH_PATH_ABANDONED`, and `SLICE_2A_SYNTHETIC_MAILBOX_PREREQUISITE_MISSING`. The previous 2A custom Graph architecture is **`SUPERSEDED_BY_OUTLOOK_CONNECTOR_ARCHITECTURE`**. The approved display-only invariants remain `P0_SLICE_2A_DISPLAY_ONLY_AVAILABILITY_ARCHITECTURE_APPROVED`, `P0_SLICE_2A_CANDIDATE_STATE_INDEPENDENT`, `P0_SLICE_2A_NO_CANDIDATE_CORE_MUTATION`, and `P0_SLICE_2A_NO_INTERVIEW_SCHEDULE_MUTATION`. The bounded offline implementation is recorded in [Current State](CURRENT_STATE.md); subsequent DEV wiring reports record the Flow and connection references deployed with the Flow OFF, while the 2026-11-06 hardening remains local and runtime acceptance is absent. No tenant operation is authorized by this architecture decision. See the [pre-activation readiness report](P0_SLICE_2A_PRE_ACTIVATION_READINESS.md). `P0_SLICE_1_LIVE_FUNCTIONALLY_ACCEPTED` is unchanged and the Slice 1 manual workflow stays independent of Slice 2A.

Approved rules at architecture level:

- Slice 2A is display-only. Availability results must not call `os_sr_cact`, update Candidate or `os_sr_intv`, create Status History or Operation Receipt, pre-fill or invoke `MarkRound1Scheduled`, or advance Candidate state.
- From Slice 2B onward, Candidate may reach Round 1 Scheduled only after successful external booking and the approved state-changing operation (proposed `RecordBookingOutcome`). Teams (2C) and email/invitation outcomes (2D) never independently advance Candidate state unless a separately approved business rule requires it.
- The manual/external scheduling switch is a Slice 2B decision.

The Outlook/email, Teams, Calendar/free-busy, and Rooms launch dispositions above remain `PRODUCT_DECISION_REQUIRED`. Design detail: [Integration Design](INTEGRATION_DESIGN.md#p0-slice-2-calendar-availability-and-booking-proposed--architecture-approved) and [Data Model](DATA_MODEL.md#p0-slice-2-calendar-extensions-proposed--architecture-approved-offline-source-only).

| ID | Decision | Approved option | Alternatives rejected | Reason | Effect on 2A | Effect on 2B+ | Tenant/security implication | Approval status |
|---|---|---|---|---|---|---|---|---|
| D1 | DEV identity | Existing configured requester creates requests and is the owner-confirmed permanent official BSO; the distinct current DEV owner remains the Dataverse result writer and Outlook connection owner. This supersedes the earlier test-only business label; historical test evidence is unchanged. | Silently impersonate the BSO; weaken the guard because the owner is elevated | Explicit separation of requester, result writer and connector context | Organizer is optional and its calendar does not determine acceptance | Runtime connector identity and handoff remain unverified | `DEV_FUNCTIONAL_IDENTITY_ELEVATED_NOT_SECURITY_ACCEPTANCE`; no identity or role change authorized | APPROVED FOR DEV; requester designation confirmed 2026-12-02 |
| D2 | Availability provider | Office 365 Outlook `Find meeting times (V2)` | Browser provider calls; former custom connector path | Standard connector with explicit required TA/resource-room checks | String minimum `"100"`, organizer optional; only exact `free` is usable | Booking provider and permissions remain later decisions | No project Entra app, delegated scope, consent or dedicated Dataverse application user is a DEV dependency | APPROVED FOR DEV |
| D3 | Connector governance | Standard Outlook and Dataverse connection references, with a Cloud Flow in existing `os_sr_bso_rs_support` | Separate integration Solution; assuming DEV functional feasibility proves Production security | Preserves ALM and application/connector identity boundaries | Accepted owner-supplied DEV preflight; source only | Separate Production DLP, licensing and least-privilege governance | No Flow, connection, role, or configuration is created by the offline source | APPROVED FOR DEV |
| D4 | Test data | Synthetic TA mailbox(es) and synthetic Exchange room/resource mailbox(es), with controlled AutoAccept/conflict behavior | Real employee or production room calendars; create mailboxes in this task | Synthetic-only, deterministic acceptance | Both test identities required for onsite tests; no mailbox setup authorized | Same restriction for booking tests | Existing synthetic mailboxes/configuration remain unverified; no creation or reconfiguration authorized | APPROVED |
| D5 | Tentative free/busy | Only exact `free` is usable; tentative, busy, oof, workingElsewhere, unknown, missing and duplicate entries are not free | Treat tentative or unknown as free | Fail closed | TA and Onsite resource must each appear exactly once with the expected type | Same at recheck | None | APPROVED |
| D6 | Scheduling rules | Environment configuration for business hours, allowed durations, lead time, maximum horizon, result expiry, allowed email domains and bounded maximum suggestions; timezone and interval are fixed at `SE Asia Standard Time` and 15 minutes; the existing 61-day safety cap is retained | Runtime-configurable timezone/interval; unbounded suggestions | Owner-tunable policy with conservative bounds | Applies to request validation and suggestion filtering | Recheck and booking validation | Maximum Candidates technical name approved, bound 1-200; all seven definitions remain absent at the continuation stop; no values created | APPROVED WITH MODIFICATION |
| D7 | `os_sr_intv_loc` requiredness | No Slice 2A schema change. It may become optional only in 2B; server rules keep Location required for existing manual `MarkRound1Scheduled` and 2B ONSITE, but allow ONLINE without Location | Relax the field during 2A; remove Location requirement from Slice 1 manual scheduling | Preserves accepted Slice 1 behavior while supporting Online later | No change to `os_sr_intv` | Conditional schema/business-rule change in 2B only | No Interview Schedule metadata or manual-flow change authorized for 2A | APPROVED FOR 2B, NOT 2A |
| D8 | HYBRID mode | Deferred; P0 supports ONLINE and ONSITE only | Add an undefined third mode | No agreed business meaning | Excluded | Reconsider only after a defined business rule | None | APPROVED DEFERRED |

### Approved Slice 2A refinements and read-only preflight

- `os_sr_avq` is operational integration data, has no Candidate or Interview Schedule lookup, stores no raw provider response, and contains only computed slots plus safe lifecycle data. A 30-day retention policy is approved; the bounded cleanup job remains unimplemented and requires its own deployment/run authorization.
- The result writer is the DEV owner identity used by the Dataverse Flow connection, while the configured requester is the permanent official BSO as confirmed by the owner on 2026-12-02. Neither the Outlook connection nor elevated DEV access authorizes BSO impersonation or Candidate/Core writes. The existing runtime binding and trusted handoff remain to be verified.
- Existing P0 technical names and Slice 2A dictionary additions remain stable: `avq` (Availability Query), `dur` (duration), `slts` (computed slots), `qat` (queried at), `exp` (expiry), `bhrs` (business hours), `durs` (durations), `lead` (lead time), `hzn` (horizon), `dom` (allowed domain), `avqg` (availability guard), `avchk` (availability check), `cr` (connection reference), and `avqint` (Availability Integration). Technical Lead approved `maxc` (Maximum Candidates) and `os_sr_avq_maxc` for the bounded continuation; the definition remains absent at the role-map stop. Slice 2B+ tokens remain proposals unless separately approved.
- Owner-supplied preflight classification: `SLICE_2A_OUTLOOK_CONNECTOR_PREFLIGHT_ACCEPTED` and `SLICE_2A_OUTLOOK_CONNECTOR_DEV_PATH_FEASIBLE`. The remaining external blocker is `SLICE_2A_SYNTHETIC_MAILBOX_PREREQUISITE_MISSING`; existing `[DEV]` TA/Location rows use `.invalid` addresses and are not usable for live calendar checks.
- No Entra app, consent, identity, mailbox, DLP policy, connector, connection, connection reference, flow, environment variable, Dataverse schema, role, query row, or publication was created or changed by the preflight or offline source work.

## Established product rules

**24 October Phase 3C authorization:** the owner explicitly approved the minimal durable Operation Receipt extension for the existing replay/conflict contract, superseding the earlier zero-schema-write boundary only for this evidence storage. It is infrastructure, not end-user navigation; no role grants, app changes, Candidate workflow rows, or business API invocations are authorized. The [receipt plan](PHASE_3C_OPERATION_RECEIPT_PLAN.json) uses a canonical 36-character GUID String alternate key, not an unsupported GUID key column. It retains no raw contact/request payload. Existing Candidate/Call/History schema and Choice values remain unchanged except the new Candidate-to-receipt relationship. See [Phase 3C report](PHASE_3C_CANDIDATE_CORE_API_PLUGIN_REPORT.md) for observed state; authorization is not itself a deployment claim.

| Topic | Current rule | Basis/status |
|---|---|---|
| Product and legacy | BSO-RS-Support will eventually replace ATSugg; keep ATSugg intact through migration and acceptance. | Confirmed objective |
| Primary user | BSO interacts; TA is interviewer/directory contact, not automatically app user or approver. | Confirmed |
| Workflow | Canonical statuses and transitions in [Master Production Rules](../MASTER_PRODUCTION_RULES.md). | Confirmed |
| Data authority | Dataverse is only production candidate workflow/business source of truth. | Confirmed target constraint |
| Availability | TA required online; TA and room required offline; unknown is not free. | Confirmed |
| CV and job | CV URL and valid linked LEGO career required for booking; Vietnam-only careers; exactly-one title match only. | Confirmed |
| Email outcome | Preserve sender/recipients/content; idempotency; distinguish Sent, Failed, Indeterminate. | Confirmed |
| Platform | Premium/Dataverse production use approved in principle. | Confirmed; detailed tenant configuration not confirmed |
| Technical naming | Dataverse Publisher Prefix `os` plus project namespace segment `sr_`; final technical names begin `os_sr_` and use the abbreviated dictionary. | Selected and implemented for the project Publisher on 19 October 2026; component naming remains subject to schema review |
| Official model-driven app identity | Existing AppModule `srapp` is the BSO-RS-Support reference administration app. | Owner adopted it 21 October 2026; the complete 13-component initial app was separately published and accepted through Phase 2D.4F on 23 October. The app-only `srapp` name supersedes `os_srapp`; do not rename/recreate it. The approved app associations remain System Administrator/System Customizer; the Phase 2D publication authorization is consumed. See [Current State](CURRENT_STATE.md). |
| Dataverse audit retention | Follow approved organizational IT/Compliance policy; current environment setting is not policy. | Retention value remains unresolved; Candidate/Call/History table-audit requirement is separately owner-approved. Current technical setting is 30 days. |
| Phase 3A Candidate Number | Server-generated, immutable after creation, unique, and contains no personal information. | Owner explicitly approved 23 October 2026. Proposed Dataverse AutoNumber format is `CAND-{SEQNUM:8}` with String/Text MaxLength 100; runtime generation awaits a later authorized synthetic-row test. |
| Phase 3A call outcomes | Initial outcomes are Answered, No Answer, and Call Back Requested. Answered from Need Call Candidate creates Call Log + Candidate Answered transition + History atomically; the other two log only and do not change status. | Owner explicitly approved 23 October 2026. |
| Phase 3A contact requiredness | Candidate Name and Email required; Phone optional. | Owner explicitly approved 23 October 2026. |
| Phase 3A Candidate ownership | Dataverse record Owner is the responsible BSO; no duplicate Assigned BSO lookup. TA remains a separate interviewer/directory lookup, not the default Candidate owner. | Owner explicitly approved 23 October 2026. |
| Phase 3A reschedule reason/history | Reschedule from Round 1 Scheduled to Need Call Candidate requires a reason and records actor, timestamp, CorrelationId, previous/new status, and reason in Status History. | Owner explicitly approved 23 October 2026. Calendar/event cancellation evidence and execution are deferred to the later scheduling phase; reschedule must remain unavailable until that boundary is implemented. |
| Phase 3A table audit/contact field security | Enable Dataverse table auditing for Candidate, Call Log, and Candidate Status History. Do not apply column-level security to Candidate Name/Email/Phone in the initial slice. | Owner explicitly approved 23 October 2026. Candidate table audit metadata is enabled; organization-level auditing is currently disabled, so no Candidate rows may be created until IT/Compliance resolves activation, retention, access, and capacity governance. |
| Phase 3A operation correlation/idempotency | Every state-changing Candidate business operation requires a caller-generated GUID CorrelationId; duplicate execution for one logical operation must not duplicate Call Logs, Status History, or transitions. | Owner explicitly approved 23 October 2026. Proposed CorrelationId also supplies the idempotency token, with scoped unique keys and payload replay checks. |
| Phase 3A LEGO Career dependency | Defer the LEGO Career lookup from Candidate core; Candidate includes Position. Validate linked LEGO Career later at the scheduling/booking boundary, not Candidate creation. | Owner explicitly approved 23 October 2026. The Candidate-to-LEGO-Career relationship is excluded from the current core manifest. |

## Open decisions and external dependencies

| Item | Needed before | Current status |
|---|---|---|
| Dedicated Dev/Test environment(s), region, owners, and access; governance for continued development in Production | Further implementation | VN LMV IT is Production and was explicitly selected for Phase 1B internal IT development; existence/access of separate Dev/Test environments is unverified |
| Phase 2D composition, publication, and browser acceptance | Closed for reference-app milestone | Phase 2D.4F classified `PUBLISHED_UI_ACCEPTED_WITH_DEFERRED_FORM_RECORD_TEST` and `PHASE_2D_COMPLETE`; no more navigation or publication is authorized by that completed work. Existing app Publisher lookup and unrelated type-10091 identity remain unknown; no inference is made from the containing Solution Publisher. |
| Candidate Core least-privilege API privilege/effective-access model | Before API/plugin implementation and provisioning readiness | Security-owner approval and validation remain open; preserve initiating BSO identity, avoid fixed service/Flow-owner impersonation, and do not grant roles in this design phase. See [Security Model](SECURITY_MODEL.md) and [Phase 3A.2 readiness report](PHASE_3A2_CANDIDATE_CORE_DECISION_APPLICATION.md). |
| Organization-level audit enablement, retention, authorized readers, legal hold/DSR, and capacity | Before relying on Candidate Core audit | Last documented environment assessment found auditing disabled; the accepted table-audit requirement does not itself enable organization auditing. IT/Compliance governance remains required. See [Dataverse Audit Policy](DATAVERSE_AUDIT_POLICY.md). |
| Candidate-only metadata reconciliation | Closed for the bounded Candidate-only slice | Candidate Status Choice allocation/binding, AutoNumber metadata, Candidate table, two Active keys, three approved lookups, and Solution root inclusion behavior were GET-reconciled. This authorization is consumed; no Candidate data was created. Candidate Core API/plugin and related tables remain separate work. |
| Call Outcome Choice allocation | Before its separately authorized metadata write | Deferred; Dataverse-assigned values must be read back and frozen before Custom API/plugin implementation. |
| Calendar/event cancellation evidence for reschedule | Later scheduling phase | Explicitly deferred. Keep reschedule unavailable until cancellation attempt and outcome evidence are supported; this is not an open Candidate Core product decision. Proposed for P0 Slice 2B (cancel-and-replace); not approved beyond architecture. |
| Duplicate Position/Source policy; TA stable identity; room identity; interview result versioning/salary currency; visitor lifecycle; config table vs environment variables | Later schema implementation | Open; do not turn proposed defaults into business rules without approval |
| TA, Position, Candidate Source, and Location duplicate/identity policies | Phase 1D-B reference table creation | No alternate keys proposed. TA email uniqueness, position title identity, source normalization/uniqueness, and room/location stable identity remain unresolved; see [Phase 1D-B Reference Table Runbook](PHASE_1D_B_REFERENCE_TABLE_RUNBOOK.md). |
| BSO M365 connection model; whether per-user Outlook connection is permitted and can reliably expose intended From | Email implementation | Tenant policy and technical verification required |
| TA and room mailbox availability permissions; test accounts; organizer policy | Scheduling implementation | Unknown; proposed answers are D1, D2, and D4 in [P0 Slice 2](#p0-slice-2-calendar-integration-proposed--architecture-approved), pending |
| DLP treatment of Outlook, Teams, HTTP/custom connector, SharePoint, AI Builder, Power BI | Integration design | Tenant review required |
| LEGO proxy API contract, authentication, rate limits, pagination, data fields, country/location semantics | Careers sync | External dependency; no endpoint/credentials recorded |
| CV access policy, URL validation, physical storage/migration need, retention | Booking and migration | Open |
| AI Builder/OCR approval, capacity, accuracy, privacy, alternative | OCR scope | Conditional; not approved for implementation |
| Power BI need/capacity and dataset/security model | Reporting scope | Conditional |
| ATSugg schema, live record volume, data quality, identity map, retention/legal hold | Migration plan | Not available in inspected repository; no live access assumed |
| Historical status and email/calendar audit availability | Migration acceptance | Requires source inventory |
| Visitor workflow, admin responsibilities, SLA/KPI definitions, interview-result details | Detailed requirements | Validate with business owner |
| Production retention, backup/recovery, monitoring ownership and incident process | Production readiness | Organizational decision required |
| Audit policy: retention period/categories, historic-log effect, authorized readers, export/preservation, legal hold/DSR, user-access auditing, log capacity/owner, sensitive-field data minimization, approval owner/change control | Before audit activation | Required IT/Compliance approval; see [Dataverse Audit Policy Proposal](DATAVERSE_AUDIT_POLICY.md) and [Audit Impact Assessment](AUDIT_IMPACT_ASSESSMENT.md). Do not treat current 30-day setting as approval. |

## Approval boundary

The Phase 3A owner decisions are closed and applied in the [Candidate Core design](PHASE_3A_CANDIDATE_CORE_DESIGN.md). Remaining readiness work is to resolve organization-level audit governance and least-privilege Custom API execution privileges, then verify Choice allocation, AutoNumber support, and the exact environment/solution/publisher through a separately authorized guarded preflight. Every metadata/API/plugin write still requires separate explicit bounded authorization. See [Current State](CURRENT_STATE.md).
