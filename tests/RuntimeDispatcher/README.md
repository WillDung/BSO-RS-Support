# Runtime dispatcher tests

Run `dotnet run --project tests/RuntimeDispatcher/RuntimeDispatcher.Tests.csproj`.
These tests use synthetic SDK boundaries; they do not prove Dataverse transaction
isolation, registration, schema approval, backfill, or deployment readiness.

The concrete reservation and work-item adapters require trusted host policies and
settings. No production implementation of those policies or enabled entrypoint is
provided. The shared-boundary policy must cover competing manual scheduling and
safe, schedule-linked cancellation proof. Work may be enqueued only while provider
dispatch is disabled. The stored reference fingerprint binds identifiers and
interval only: it is **not** complete mailbox, candidate-address, or CV provenance.
Provider/outcome mutations are disabled until complete trusted provenance and a
distinct worker identity policy exist; initiating-user context is never replaced.

Exact replay verifies existing reservations and work without creating either.
Replay after a legitimate reservation release currently fails closed because a
schedule-linked terminal release proof is unavailable. It is not supported by
these adapters, and must not be enabled by bypassing that verification.
