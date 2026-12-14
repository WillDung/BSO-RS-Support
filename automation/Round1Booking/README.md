# Round 1 Booking candidate

Generate the disabled Power Apps V2 definition from the [Bridge reader](../SchedulingAvailabilityBridge/definition.json) with `node automation/Round1Booking/build.cjs`. The [metadata proposal](metadata.cjs) targets the existing solution. It has no live IDs or connection bindings. The [Bridge evidence](../SchedulingAvailabilityBridge/README.md) describes Graph as a selected connection and Dataverse as run-only in the UI. The discrepancy with metadata remains unresolved. Never inherit that Graph connection for writes.

## Offline verification

Run from a clean commit with a populated local NuGet cache and the pinned SDK available.

```powershell
dotnet run --project tests/FlowBooking/FlowBooking.Tests.csproj --no-restore
node --test tests/FlowBooking/flow.test.cjs
node --test --test-name-pattern="staged schema" tests/RuntimeRelease/metadata.test.cjs
pwsh -File scripts/Build-FlowBooking.ps1 -OutputDirectory (Join-Path $env:LOCALAPPDATA "BSO-RS-Support/Flow-$(git rev-parse --short HEAD)")
```

The build writes source JSON, [OnSelect](../../solutions/CandidateConsole/CustomPageSource/BookingConfirm.OnSelect.fx), [DisplayMode](../../solutions/CandidateConsole/CustomPageSource/BookingConfirm.DisplayMode.fx), Core DLL and package, hashes and validation logs outside Git. It exercises the disabled public plugin and serializes proposed schema requests offline. No solution export or tenant validation is implied. AVQ stays unchanged for this path.

## Release gates in order

1. Obtain approval for a targeted read-only check of invoker connections and effective identity, DLP, licensing, delegated Graph calendar write and calendarView transaction readback, Teams, scoped record rights, CV and active Vietnam LEGO Career linkage, four reference fences and optional Online Location. Verify Custom API discovery and connector parameter shapes. Keep private os_sr_cact intact.
2. Resolve the trusted server binding before staging. The public [plugin](../../solutions/CandidateCore/FlowBooking.cs) denies execution. Its injected authority must independently resolve the selected references, actor and scope, verify current Free/Busy and fetch authoritative event evidence under an approved identity. Client assertions and Flow event hints cannot establish proof. No trusted delegated server connection is currently bound. Require verified caller-dependent settings for both approved actors.
3. After separate approval, snapshot package, solution layers, registrations, page, connections and metadata. Stage disabled Core and global synchronous stage 30 os_sr_flowbook only after verifying caller transaction and access. Review two reservation/lock tables, 13 optional Interview columns, three active keys, six lookup relationships and four conditional reference fence strings. Verify choice values and UTC round trips. Relax Location only with server enforcement on every manual and Onsite write. Reconcile existing schedules, backfill locks and enroll all writers through the same boundary including ManualHandler before dispatch. Require external cancellation proof for reschedule and cancel. Keep unsupported mutations unavailable.
4. With separate acceptance authorization, bind both connectors as Invoker and add the Flow and two btnConfirm properties in the supported designer. Validate App Checker, both users, wrong identity, stale and unknown availability, competing manual and automatic requests in both orders, receipt failure and lost responses. Use approved synthetic calendars only after explicit invite approval. Verify one event, correct organizer, required Candidate and TA, Teams without room or accepted Onsite resource, one status transition and one History row. Request activation separately.

## Recovery and rollback

Book persists the claim before one POST. Reconcile only reads the original transaction and asks Core to verify it. Missing, ambiguous, cancelled, incomplete or unaccepted evidence cannot complete. Keep the claim for investigation. The page retains the attempt within the session. After session loss recover the operation and interval from the durable intent under approved access. Never issue a replacement POST on uncertainty.

Stop new submissions and dispatch first. Preserve pending rows, locks, receipts and external event evidence. Reconcile in-flight work before restoring prior writers. Restore the captured V2.1b page and previous registrations and packages under approval, verifying protected Core 1.0.16 and AVQ 1.0.3 pins against the actual pre-release snapshot. Leave additive data intact. Smoke-test advisory Free/Busy and manual behavior. A rollback does not withdraw invitations.
