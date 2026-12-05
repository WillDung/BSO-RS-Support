# P0 Runtime D — Graph connector source handoff

> Historical pinned handoff; see [current state](CURRENT_STATE.md) for this
> draft's integration status.

## Status and scope

**Source-only implementation; no production Graph binding or live-service
acceptance.** The server-side HTTP boundary and synthetic harness are new files
on the `main`-based work branch. Existing adapter/transport edits are an
incremental patch against the exact PR48 source tree and are recorded below;
the PR48 files are intentionally not copied into this branch.

Production remains disabled by default. No connector registration, Flow,
schema, role, coordinator, shared status document, tenant resource, or live
Graph request was changed or created. Candidate Core scheduling gates and
`IsOperational=false` remain unchanged. The source and tests use synthetic
addresses and responses only.

## Bounded preflight and provenance

- **Requested outcome:** provide the production-compatible server HTTP
  invoker/composition seam and provider handling for cancelled events, while
  preserving the source-only and fail-closed boundary.
- **Main-based work branch:** initially `copilot/willdungbso-rs-support-47` at
  `837dfa2`; this tree does not contain the booking source needed for direct
  integration.
- **Exact source overlay:** PR48 head
  `3052cabcb032c3231e811e3e1fa083ebabd394e0`, based on main
  `58d10c0d0c5109679bae8b5f9eb9e6faf6e8beba`; PR46 dependency
  `bf0cff9dadf268cdbdd2ab8b02ed4086b2e8c3f8`. The offline test harness links
  to this detached source tree; no PR48 source patch was duplicated.
- **Owned files on this branch:** the new
  [`GraphHttpWithEntraIdActionInvoker.cs`](../solutions/AvailabilityQuery/BookingTransport/GraphHttpWithEntraIdActionInvoker.cs),
  standalone
  [`RuntimeGraphConnector` harness](../tests/RuntimeGraphConnector/Program.cs),
  and this handoff. The source `AvailabilityQuery.csproj` remains unchanged.
- **Owned incremental PR48 patch:** `GraphCalendarBookingAdapter.cs` requests
  and reads `isCancelled`; a correlated cancelled event raises
  `CORRELATED_EVENT_CANCELLED` with unknown outcome. `ServerGraphCalendarTransport.cs`
  accepts the expanded event selection as well as the original selection, for
  both correlation lookup and readback. The exact logical delta is:

  ```diff
  # GraphCalendarBookingAdapter.cs
  -&$top=2&$select=id,transactionId,start,end,attendees,isOnlineMeeting,onlineMeetingProvider,onlineMeeting
  +&$top=2&$select=id,transactionId,start,end,attendees,isOnlineMeeting,onlineMeetingProvider,onlineMeeting,isCancelled
  -"$select=id,transactionId,start,end,attendees,isOnlineMeeting,onlineMeetingProvider,onlineMeeting" +
  +"$select=id,transactionId,start,end,attendees,isOnlineMeeting,onlineMeetingProvider,onlineMeeting,isCancelled" +
  +if (fields.TryGetValue("isCancelled", out var rawCancelled) &&
  +    ReadBoolean(rawCancelled))
  +    throw new GraphCalendarProviderFailure("CORRELATED_EVENT_CANCELLED", true);

  # ServerGraphCalendarTransport.cs
  +private const string EventFieldsWithCancellation = EventFields + ",isCancelled";
  -select != EventFields
  +(select != EventFields && select != EventFieldsWithCancellation)
  -select == EventFields
  +(select == EventFields || select == EventFieldsWithCancellation)
  ```

  Those hunks apply only to the named PR48 files. Coordinator or shared-source
  integration remains with the integration lead.

## Proposed source interfaces and configuration

`GraphHttpWithEntraIdActionInvoker` implements the existing
`IHttpWithEntraIdActionInvoker` contract with a concrete .NET Framework 4.6.2
compatible `HttpWebRequest` executor; it does not add a `System.Net.Http`
project reference. Its server-only `IGraphServerAuthorization` dependency is
an explicit identity boundary. The implementation consuming that interface
must bind to the approved server identity and attach the bearer authorization
header. No browser token acquisition, fixed BSO impersonation, token
implementation, or credential is included here.

`GraphCalendarBookingComposition` composes that invoker with the existing
`ServerGraphCalendarTransport` and `GraphCalendarBookingAdapter`; it does not
register or activate the composition. `GraphHttpActionInvokerConfiguration`
is disabled by default. Its proposed fields are:

| Field | Proposed value / invariant |
|---|---|
| `ConnectionReferenceLogicalName` | `os_sr_bookingGraph` (proposed; no connection resource is created) |
| `OrganizerMailbox` | required fixed organizer supplied only by an approved server configuration; no tenant value is set here |
| `IdentityConfigurationReference` | named server identity reference (the harness uses synthetic `serverGraphConnection`) |
| `TimeoutSeconds` | bounded 1–120 seconds |
| `ConditionalHeadersPreserved` | defaults false; may be true only after the external connector path proves exact `If-Match` forwarding |
| Correlation property | `String {GUID} Name os_sr_bookingCorrelationId`; harness GUID is synthetic, production property-set/schema mapping is unapproved |

These are proposed implementation interfaces, not an approved registration or
environment configuration. The `os_sr_` logical name is a candidate under the
repository naming convention and remains pending approval. No schema or
environment variable is asserted to exist.

## Runtime protections and remaining dependencies

The invoker checks the `shared_webcontents` / `InvokeHttp` identity, configured
connection reference, fixed `graph.microsoft.com` HTTPS host, fixed organizer
path, supported methods/routes and body shapes, bounded request/response
sizes, bounded request/read timeouts, disabled automatic redirects, and zero
retries. It admits only the expected `Prefer`, `If-Match`, and content-type
headers plus validated HTTP-generated headers. It returns the response's
effective URI; the transport rejects a URI mismatch or redirect. Adapter
behavior retains strict 15-minute Free checks, internal attendees first,
room acceptance or verified HTTPS Teams meeting details, candidate invitation
after verification, and readback.

The explicit authorization interface and local request validation are not
proof that a production connector preserves identity, ETags, response bodies,
or effective URLs. `ConditionalHeadersPreserved` is an external acceptance
declaration, not an empirically verified guarantee. Before any future
production binding, the owner must approve the connection/identity, organizer,
correlation-property schema mapping, and connector semantics; validate
conditional `If-Match` and immutable-ID behavior; and complete security,
privacy, ALM, and live acceptance gates. No such decision or approval is
implied by these source changes or tests.

## Validation evidence

All commands below ran against `/tmp/BSO-RS-Support-pr48`, the exact PR48
source overlay with only this workstream's adapter/transport hunks and a
symlink to the new invoker source. The connector harness calls no live service.

| Command/check | Result |
|---|---|
| `dotnet run --project tests/RuntimeGraphConnector/RuntimeGraphConnector.Tests.csproj -p:AvailabilityQuerySourceRoot=/tmp/BSO-RS-Support-pr48/solutions/AvailabilityQuery -p:AvailabilityQueryOfflineBridgeRoot=/tmp/BSO-RS-Support-pr48/tests/AvailabilityQueryOfflineBridge -p:RuntimeInvokerSource=/home/runner/work/BSO-RS-Support/BSO-RS-Support/solutions/AvailabilityQuery/BookingTransport/GraphHttpWithEntraIdActionInvoker.cs` | Exit 0; **62 synthetic assertions** |
| `dotnet msbuild /tmp/BSO-RS-Support-pr48/solutions/AvailabilityQuery/AvailabilityQuery.csproj -t:Compile -p:RestoreIgnoreFailedSources=true` | Exit 0; `net462` source compilation |
| `dotnet build /tmp/BSO-RS-Support-pr48/solutions/AvailabilityQuery/AvailabilityQuery.csproj --no-restore -p:RestoreIgnoreFailedSources=true` | Exit 1 during package generation after the `net462` DLL compiled; NU5128 treats the package's missing `net462` lib/ref match as an error. This is not a successful package build or deployment. |
| `dotnet run --project /tmp/BSO-RS-Support-pr48/tests/BookingPersistence/BookingPersistence.Tests.csproj` | Exit 0; **80 persistence assertions** |
| `node --test /tmp/BSO-RS-Support-pr48/tests/CandidateConsoleBookingApi.test.cjs /tmp/BSO-RS-Support-pr48/tests/CandidateConsoleBookingContext.test.cjs` | Exit 0; **12/12** |
| `node --test /tmp/BSO-RS-Support-pr48/tests/CheckCalendar.Integration.test.cjs` | Exit 0; **13/13** |
| `node --test /tmp/BSO-RS-Support-pr48/tests/CandidateConsoleScheduling.test.cjs` | Exit 0; **40/40** |

The synthetic harness covers disabled and identity-mismatched configuration,
wrong organizer, unsupported methods/headers/body fields, internal-first
attendees, immutable IDs, correlation ambiguity, cancelled events, exact
15-minute Free checks, ETag/412 conflicts, pending rooms, missing Teams
details, redirect/effective-URL rejection, timeout/no retry, and bounded
responses. These counts establish source behavior only; they do not prove
tenant isolation, real connector semantics, scheduling availability, or
production readiness.

GitHub Actions run
[47254851424](https://github.com/WillDung/BSO-RS-Support/actions/runs/47254851424)
was `action_required` with zero jobs. No failed-job logs were available; no
approval gate was bypassed and no retry was requested.

## Unchanged gates and handoff

The deployment and production-use prohibitions in the
[production rules](MASTER_PRODUCTION_RULES.md), [workflow](WORKFLOW.md), and
[current state](CURRENT_STATE.md) remain in force. `IsOperational=false`,
manual scheduling, identity separation, B1/B2/security gates, email controls,
audit/privacy requirements, and ATSugg retention are unchanged. No
environment, Flow, connector, Dataverse, or Graph access occurred.

The integration lead may apply the two documented PR48 file hunks and review
the new source interfaces. No edits to unowned files are requested by this
handoff. External identity binding, approved schema/configuration, verified
conditional-header behavior, Windows CI, and all production acceptance remain
dependencies or open decisions.
