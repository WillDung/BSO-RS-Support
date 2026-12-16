# Round 1 Booking candidate

Generate the disabled Power Apps V2 definition from the [Bridge reader](../SchedulingAvailabilityBridge/definition.json) with `node automation/Round1Booking/build.cjs`. The [metadata proposal](metadata.cjs) targets the existing solution. It has no live IDs or connection bindings. The [Bridge evidence](../SchedulingAvailabilityBridge/README.md) describes Graph as a selected connection and Dataverse as run-only in the UI. The targeted readback found embedded Graph and embedded Dataverse with invoker impersonation. Neither establishes per-user Graph writes. Never inherit that Graph connection for writes.

## Offline verification

Run from a clean commit with a populated local NuGet cache and the pinned SDK available.

```powershell
dotnet run --project tests/FlowBooking/FlowBooking.Tests.csproj --no-restore
node --test tests/FlowBooking/flow.test.cjs
node --test --test-name-pattern="staged schema" tests/RuntimeRelease/metadata.test.cjs
pwsh -File scripts/Build-FlowBooking.ps1 -OutputDirectory (Join-Path $env:LOCALAPPDATA "BSO-RS-Support/Flow-$(git rev-parse --short HEAD)")
```

The build writes source JSON, [OnSelect](../../solutions/CandidateConsole/CustomPageSource/BookingConfirm.OnSelect.fx), [DisplayMode](../../solutions/CandidateConsole/CustomPageSource/BookingConfirm.DisplayMode.fx), Core DLL and package, hashes and validation logs outside Git. It exercises the disabled public plugin and serializes proposed schema requests offline. No solution export or tenant validation is implied. AVQ stays unchanged for this path.

## Disabled release candidate 1.0.24

The accepted BSO 1 pilot proved organizer-only transport. Do not rerun it. The generated Flow uses Invoker Graph and Dataverse for the business actions. Only protected evidence creation uses a separate Dataverse connection. The [connector operations](https://learn.microsoft.com/en-us/connectors/commondataserviceforapps/) and [API parameter types](https://learn.microsoft.com/en-us/power-apps/developer/data-platform/reference/entities/customapirequestparameter) require target validation.

1. Owner/IT must identify a dedicated active writer outside both BSO accounts and the Availability writer. Its connection must be limited to the controlled Flow with create access to evidence only and no business writes. Restrict editing, connection reuse and impersonation. Deny BSO access to the evidence table and configuration writes. Confirm connector support for returning the created ID under that privilege boundary. If the BSO can author evidence through the writer, do not stage. No binding or rights are granted here.
2. The [Core host](../../solutions/CandidateCore/FlowRuntime.cs) checks creator and modifier, rejects delegation, binds authenticated actor, organization, command, operation, references and UTC interval, and conditionally clears each protected payload in the consuming transaction. The five-minute limit applies to both the read and the row. Keep evidence payload auditing off and agree restricted cleanup for expired orphan rows before staging. Observe and Complete use separate IDs from the same fresh exact read. Verify trigger headers, numeric reference versions, unique unpaged calendarView match, Teams join evidence and room response on target.
3. Verify the authoritative Career feed, stable external key, active VN rows, protected Candidate lookup and CV. No feed or data import is included. The conditional addition uses the [Career schema](../../docs/DATAVERSE_SCHEMA_SPECIFICATION.md) with title, external ID, country, URL and its own key. Reuse a matching table and relationship. Position is insufficient. Protect linkage and source columns while permitting the required fence changes.
4. After separate staging approval, snapshot the current package, registrations, schema, dependencies and page. Compare target metadata against the 37 booking fields, three keys, six relationships, four fences and two evidence columns. Require optimistic concurrency and all lock keys active. Reject drift or collisions. [New-FlowBookingDelta](../../scripts/New-FlowBookingDelta.ps1) binds hashed SDK templates offline with the reviewed manifest hash, actual organization, retrieved plug-in type, current Location metadata and verified Career decisions. It never sends requests. The host must check the package hash and organization independently. Use only absent components. Apply the disabled setting definition and current value as a pair. An absent definition keeps legacy manual behavior. A partial pair blocks competing writes.
5. Keep the Flow stopped, both generated dispatch gates false and the page disabled. Stage the package and bind the global synchronous stage 30 action to its actual type. Do not change private os_sr_cact. Defer optional Location until manual and onsite guard coverage is verified. Reconcile schedules and seed locks before shared enrollment. The current disabled setting is `v1|<org>|disabled`. Later `v2|<org>|enrolled|<writer>` keeps recovery and common locking without new claims. The booking mode requires separate approval. Never change the advisory Bridge.

Separate acceptance requires a new synthetic operation and exact approved interval, organizer and test recipients. Check one invitation per approved recipient, transaction and event readback, one transition and history row, duplicate prevention and exact cleanup. Test Onsite only with an approved resource and explicit acceptance. Run BSO 2 non-owner acceptance separately. No invitations or activation are authorized by this build.

## Recovery and rollback

Book persists the claim before one POST. Reconcile only reads the original transaction and asks Core to verify it. Missing, ambiguous, cancelled, incomplete or unaccepted evidence cannot complete. Keep the claim for investigation. The page retains the attempt within the session. After session loss recover the operation and interval from the durable intent under approved access. Never issue a replacement POST on uncertainty.

Stop new submissions and dispatch first. Preserve pending rows, locks, receipts and external event evidence. Reconcile in-flight work before restoring prior writers. Restore the captured V2.1b page and previous registrations and packages under approval, verifying protected Core 1.0.16 and AVQ 1.0.3 pins against the actual pre-release snapshot. Leave additive data intact. Smoke-test advisory Free/Busy and manual behavior. A rollback does not withdraw invitations.
