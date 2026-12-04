# PR46 Booking Source Review

**Review target:** PR #46 head `bf0cff9dadf268cdbdd2ab8b02ed4086b2e8c3f8`, based on `main` `58d10c0d0c5109679bae8b5f9eb9e6faf6e8beba`.

**Status:** source review and exact source overlay only. No PR or branch was merged. The 47 changed paths were compared with the PR base, and the overlaid files were verified byte-for-byte against the exact PR46 head. The existing draft PR48 remains based on `main`; this is the documented source-overlay fallback, not a stacked merge.

## Findings

These are source integration gaps and risks, not claims of a deployed production defect. PR46 explicitly leaves booking disabled, its endpoint unregistered, and the connector unbound.

| ID / severity | Finding | Evidence in exact PR46 |
|---|---|---|
| R1 / P0 gate | The production Candidate Core plugin does not dispatch booking commands. It only exposes an internal store factory; the test-side bridge supplies the `PersistedBookingCommands` implementation. | `solutions/CandidateCore/DataversePlugin.cs:1200–1203`; `tests/BookingPersistence/BookingBridge.cs:34–60`; `solutions/AvailabilityQuery/README.md:5–9`. |
| R2 / P0 | A query-then-create check does not serialize different operation GUIDs for the same Candidate/Round or overlapping TA/room slots across Candidates. The row-version claim only serializes a single intent. | `solutions/CandidateCore/DataversePlugin.cs:1391–1414,1432–1505`. |
| R3 / P0 | Provider event checkpointing accepts only operation ID and event ID, with no explicit request/actor/scope/receipt binding. Non-confirmed and confirmed receipt replay branches run before their normal persisted-intent binding checks; they compare receipt action/fingerprint/Candidate but do not validate the full current intent binding there. | `solutions/CandidateCore/DataversePlugin.cs:1513–1535,1556–1568,1604–1630`; the normal binding predicate is at `1788–1810`. |
| R4 / P0 | Capability grants are stored in an instance-local `ConcurrentDictionary` and are not consumed by Submit. A separate service instance cannot resolve a valid grant, and concurrent operation GUIDs can attempt to reuse the same grant. | `solutions/AvailabilityQuery/CandidateBookingContractService.cs:203–218,245–263,271–335,375–380`. |
| R5 / P0 | Durable recovery/dispatch is incomplete. Submit invokes the coordinator directly; several claim/event-checkpoint branches return `ReconciliationRequired` without persisting that state, and an existing active status is returned rather than dispatched for recovery. | `solutions/AvailabilityQuery/CandidateBookingContractService.cs:271–335`; `solutions/AvailabilityQuery/CalendarBookingCoordinator.cs:295–336,372–378,500–548`. |
| R6 / P0 gate | Conditional request validation is thorough at the transport seam, but the invoker interface merely requires timeout, redirect, size, and `If-Match` guarantees. PR46 has no production invoker or verified live connector semantics; tests use synthetic invokers. | `solutions/AvailabilityQuery/BookingTransport/ServerGraphCalendarTransport.cs:55–83,127–149`; `tests/BookingTransport/ServerGraphCalendarTransportTests.cs`; `docs/P0_BOOKING_WORKSTREAM_B.md`. |
| R7 / P0 | Reference identity drift is not fully represented by persisted evidence. The request fingerprint contains reference IDs but not normalized mailbox/Candidate email or CV binding; the claim re-resolves IDs but has no persisted reference version/hash to compare. | `solutions/CandidateCore/DataversePlugin.cs:1458–1501,1824–1867`; `docs/DATA_MODEL.md:96–115` (proposed booking fields). |
| R8 / verification note | The Console contract checks status/version/mode/duration/time, while the coordinator performs a fresh availability recheck and requires the exact selected interval to remain among returned slots. This is not a missing availability check in the composed coordinator; the production composition remains absent. | `solutions/AvailabilityQuery/CandidateBookingContractService.cs:310–336`; `solutions/AvailabilityQuery/CalendarBookingCoordinator.cs:262–277`. |

## Source versus fixture boundary

- `BookingPersistenceStore` contains SDK-backed operations, but the production plug-in does not route a server API to them. Its `RequireTransaction` checks the SDK-provided context; no production code fabricates `IsInTransaction`.
- `tests/BookingPersistence/BookingBridge.cs` and `tests/BookingPersistence/IntegratedCalendarBooking.cs` construct a synthetic `Fixture`, `PersistedBookingCommands`, and `SyntheticBookingInvoker`. They are offline evidence only, not a production command dispatcher or live Dataverse transaction.
- `tests/BookingTransport/ServerGraphCalendarTransportTests.cs` validates mapping and required transport guarantees against an intercepted fake. It does not show that the real connector preserves `If-Match`, prevents redirects, enforces the declared bounds, or uses the intended organizer.
- The Console reads `window.parent.BsoRsCandidateBookingContract` but the PR does not install a production bridge. See `solutions/CandidateConsole/WebResources/os_/bso/candidate-console.js:1935–1945`.
- PR46 reports 73 persistence assertions, 9 Console bridge checks, 13 CheckCalendar checks and 40 scheduling checks in its documentation. These are not treated as independently rerun evidence here. The combined Windows run `47250572191` is `action_required` with zero jobs; no job log or test execution exists for that run.

## Changed-path inventory

All 47 cumulative PR46 paths were accounted for and reviewed at the changed-section/scope level. Test and bridge code was classified as offline harness material, not runtime evidence.

**Workflow, documentation, and runner**

`.github/workflows/booking-sdk-offline.yml`; `docs/CANDIDATE_CONSOLE_PHASE_2_2D_LOCAL_MANIFEST.json`; `docs/CURRENT_STATE.md`; `docs/INTEGRATION_DESIGN.md`; `docs/P0_BOOKING_WORKSTREAM_A.md`; `docs/P0_BOOKING_WORKSTREAM_B.md`; `docs/P0_BOOKING_WORKSTREAM_C.md`; `docs/P0_BOOKING_WORKSTREAM_D.md`; `scripts/Test-BsoRsBookingSdkOffline.ps1`.

**Runtime source and contracts**

`solutions/AvailabilityQuery/BookingTransport/IDurableProviderAttemptClaim.cs`; `solutions/AvailabilityQuery/BookingTransport/ServerGraphCalendarTransport.cs`; `solutions/AvailabilityQuery/CalendarBookingCoordinator.cs`; `solutions/AvailabilityQuery/CandidateBookingContractService.cs`; `solutions/AvailabilityQuery/CandidateCoreCalendarBookingLifecycle.cs`; `solutions/AvailabilityQuery/GraphCalendarBookingAdapter.cs`; `solutions/AvailabilityQuery/GraphScheduleAdapter.cs`; `solutions/AvailabilityQuery/README.md`; `solutions/AvailabilityQuery/availability-flow.contract.json`; `solutions/AvailabilityQuery/os_sr_avchk.clientdata.json`; `solutions/CandidateConsole/WebResources/os_/bso/candidate-console.html`; `solutions/CandidateConsole/WebResources/os_/bso/candidate-console.js`; `solutions/CandidateCore/DataversePlugin.cs`.

**Tests, bridges, and dependency locks**

`tests/AvailabilityFlowLogic.test.cjs`; `tests/AvailabilityQuery.Tests.ps1`; `tests/AvailabilityQueryOfflineBridge/AvailabilityQueryOfflineBridge.csproj`; `tests/AvailabilityQueryOfflineBridge/JavaScriptSerializerShim.cs`; `tests/AvailabilityQueryOfflineBridge/Program.cs`; `tests/AvailabilityQuerySdk/AvailabilityQuerySdk.Tests.csproj`; `tests/AvailabilityQuerySdk/BookingSdkOfflineRunner.Tests.ps1`; `tests/AvailabilityQuerySdk/CalendarBookingIntegrationTests.cs`; `tests/AvailabilityQuerySdk/CalendarBridge.cs`; `tests/AvailabilityQuerySdk/GraphScheduleAdapterTests.cs`; `tests/AvailabilityQuerySdk/Program.cs`; `tests/AvailabilityQuerySdk/offline-locks/AvailabilityQuery.packages.lock.json`; `tests/AvailabilityQuerySdk/offline-locks/AvailabilityQuerySdk.Tests.packages.lock.json`; `tests/BookingPersistence/BookingBridge.cs`; `tests/BookingPersistence/BookingPersistence.Tests.csproj`; `tests/BookingPersistence/IntegratedCalendarBooking.cs`; `tests/BookingPersistence/Program.cs`; `tests/BookingTransport/ServerGraphCalendarTransportTests.cs`; `tests/CandidateConsoleAvailability.test.cjs`; `tests/CandidateConsoleBookingApi.test.cjs`; `tests/CandidateConsoleBookingContext.test.cjs`; `tests/CheckCalendar.Integration.test.cjs`; `tests/README.md`; `tests/helpers/AvailabilityGuardBridge.cjs`; `tests/helpers/CheckCalendarFixtures.cjs`.

## Independent execution status

The PR46 source itself was not executed as part of this review. The pending Windows workflow was not approved or bypassed. All historical release manifests remain unchanged by the source overlay; no package, export, registration, deployment, provider call, or tenant operation is claimed.
