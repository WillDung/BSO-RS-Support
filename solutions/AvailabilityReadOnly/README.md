# Read-only availability calculation (source only)

This independently buildable .NET 8 library links the existing availability
rules and Graph getSchedule evaluator. It constructs the existing TA-only Online
or TA-and-room Onsite request and calculates a strictly-Free 15-minute-grid
intersection. It makes no network calls, reads or writes no Dataverse rows,
and does not create events, send email, or alter Candidate Core. It is not a
Dataverse plug-in package, Flow, deployment or registered API.
The evaluator accepts optional well-formed HTTPS `@odata.context` metadata
without using it as provenance. Schedule items overlapping either edge of
the requested window are evaluated using half-open intervals.
When present, `workingHours` days and times are checked against the Graph
day-of-week and OData time-of-day shapes; they do not establish free time.
The documented customized time-zone shape is not supported and fails closed.

`CalculatePreview` accepts arbitrary caller-provided JSON and **only** returns
an untrusted preview. The linked public evaluator and result types are also
pure calculation APIs: `Available` or `NoSlots` from them is not authenticated
provider evidence. `VerifiedResult()` always fails closed with
`PROVIDER_UNAVAILABLE`. Writer identity, valid JSON, a matching calendar name
and timestamps do not establish origin. No connector response is accepted as
verified, and this artifact must not be used to persist or authorize a slot.

The existing Flow contract describes HTTP with Microsoft Entra ID for Graph and
a separate result writer, but there is no verified authenticated handoff from
that connector into this library. A real authenticated source-side boundary and
its identity, freshness, request binding, access checks and runtime behavior
must be established and reviewed before any verified-result integration.
No new permissions, infrastructure, registration or activation is implied.
The existing Flow/API metadata and historical deployment evidence are unchanged.

Build and exercise synthetic tests:

```
dotnet build solutions/AvailabilityReadOnly/AvailabilityReadOnly.csproj
dotnet run --project tests/AvailabilityReadOnly/AvailabilityReadOnly.Tests.csproj
```
