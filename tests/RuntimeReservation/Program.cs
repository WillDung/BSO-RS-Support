using System.Globalization;
using System.Reflection;
using System.Security.Cryptography;
using System.ServiceModel;
using System.Text;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Messages;
using Microsoft.Xrm.Sdk.Query;
using os_sr_cact.BookingRuntime;

internal static class Program
{
    private static readonly Guid Writer = Guid.Parse("10000000-0000-0000-0000-000000000001");
    private static readonly Guid Actor = Guid.Parse("10000000-0000-0000-0000-000000000002");
    private static readonly Guid Scope = Guid.Parse("10000000-0000-0000-0000-000000000003");
    private static readonly Guid CandidateA = Guid.Parse("20000000-0000-0000-0000-000000000001");
    private static readonly Guid CandidateB = Guid.Parse("20000000-0000-0000-0000-000000000002");
    private static readonly Guid TaA = Guid.Parse("30000000-0000-0000-0000-000000000001");
    private static readonly Guid TaB = Guid.Parse("30000000-0000-0000-0000-000000000002");
    private static readonly Guid RoomA = Guid.Parse("40000000-0000-0000-0000-000000000001");
    private static readonly Guid RoomB = Guid.Parse("40000000-0000-0000-0000-000000000002");
    private static readonly DateTime Start = new(2027, 1, 4, 9, 0, 0, DateTimeKind.Utc);
    private static int assertions;

    private static int Main()
    {
        Run("candidate/round exclusion, exact replay, and deterministic order",
            CandidateRoundAndReplay);
        Run("overlapping TA and room slots exclude different Candidates",
            SharedResourceConflicts);
        Run("separate contexts interleaved before commit rely on lock CAS",
            InterleavedTransactions);
        Run("off-grid exact overlap and adjacency", ExactIntervals);
        Run("missing locks and transaction fail closed", MissingLocks);
        Run("replay verification never creates missing claims", VerifyOnly);
        Run("verification and release serialize using CAS", ReleaseInterleaving);
        Run("release rejects resource drift after lock selection", ReleaseResourceDrift);
        Run("acquire checks the schedule after locking", AcquireResourceDrift);
        Run("partial acquisition rolls back with its ambient transaction",
            PartialAcquisitionRollback);
        Run("Online reserves TA without a Room",
            OnlineWithoutRoom);
        Run("manual and automatic overlap races in both commit orders", MixedRaces);
        Run("manual schedules share Candidate/Round and resource reservations",
            ManualSchedulingUsesSameBoundary);
        Run("interval, timezone, actor, and scope validation fail closed",
            InvalidBindings);
        Run("safe release is idempotent and permits a later reservation",
            SafeReleaseAndRetry);
        Run("confirmed cancellation releases only with persisted provider confirmation",
            ConfirmedCancellationRelease);
        Run("uncertain outcomes retain reservations",
            UncertainReleaseRetains);

        Console.WriteLine($"PASS: {assertions} runtime-reservation assertions");
        return 0;
    }

    private static void CandidateRoundAndReplay()
    {
        var db = new FakeDataverse();
        var request = BookingRequest(Guid.NewGuid(), CandidateA, TaA, RoomA, Start, Start.AddMinutes(60));
        db.SeedSchedule(Schedule(request));
        using var tx = db.Begin();
        var store = Store(tx.Service, Context());

        var acquired = store.Acquire(request);
        var replay = store.Acquire(request);
        var verified = store.Verify(request);
        Equal(false, acquired.Replay);
        Equal(true, replay.Replay);
        Equal(true, verified.Replay);
        Equal(3, acquired.ReservationCount);
        Equal(3, tx.CreatedRows.Count);
        var keys = tx.CreatedRows.Select(row => row.GetAttributeValue<string>("os_sr_bkrs_key")).ToArray();
        Sequence(keys.OrderBy(key => key, StringComparer.Ordinal), keys);
        Sequence(tx.LockOrder.Take(3).OrderBy(key => key, StringComparer.Ordinal), tx.LockOrder.Take(3));
        tx.Commit();

        var competing = BookingRequest(Guid.NewGuid(), CandidateA, TaB, RoomB, Start.AddHours(2),
            Start.AddHours(3));
        db.SeedSchedule(Schedule(competing));
        using var conflictTx = db.Begin();
        ThrowsCode(() => Store(conflictTx.Service, Context()).Acquire(competing),
            "RESERVATION_CONFLICT");
        conflictTx.Rollback();
        Equal(3, db.ReservationCount);
    }

    private static void SharedResourceConflicts()
    {
        var taDb = new FakeDataverse();
        var firstTa = BookingRequest(Guid.NewGuid(), CandidateA, TaA, RoomA, Start, Start.AddMinutes(30));
        var secondTa = BookingRequest(Guid.NewGuid(), CandidateB, TaA, RoomB, Start.AddMinutes(15),
            Start.AddMinutes(45));
        taDb.SeedSchedule(Schedule(firstTa));
        taDb.SeedSchedule(Schedule(secondTa));
        using (var tx = taDb.Begin())
        {
            Store(tx.Service, Context()).Acquire(firstTa);
            tx.Commit();
        }
        using (var tx = taDb.Begin())
        {
            ThrowsCode(() => Store(tx.Service, Context()).Acquire(secondTa),
                "RESERVATION_CONFLICT");
            tx.Rollback();
        }
        Equal(3, taDb.ReservationCount);

        var roomDb = new FakeDataverse();
        var firstRoom = BookingRequest(Guid.NewGuid(), CandidateA, TaA, RoomA, Start, Start.AddMinutes(30));
        var secondRoom = BookingRequest(Guid.NewGuid(), CandidateB, TaB, RoomA, Start, Start.AddMinutes(30));
        roomDb.SeedSchedule(Schedule(firstRoom));
        roomDb.SeedSchedule(Schedule(secondRoom));
        using (var tx = roomDb.Begin())
        {
            Store(tx.Service, Context()).Acquire(firstRoom);
            tx.Commit();
        }
        using (var tx = roomDb.Begin())
        {
            ThrowsCode(() => Store(tx.Service, Context()).Acquire(secondRoom),
                "RESERVATION_CONFLICT");
            tx.Rollback();
        }
        Equal(3, roomDb.ReservationCount);
    }

    private static void InterleavedTransactions()
    {
        var db = new FakeDataverse();
        var first = BookingRequest(Guid.NewGuid(), CandidateA, TaA, RoomA, Start, Start.AddMinutes(30));
        var second = BookingRequest(Guid.NewGuid(), CandidateB, TaA, RoomB, Start, Start.AddMinutes(30));
        db.SeedSchedule(Schedule(first));
        db.SeedSchedule(Schedule(second));
        using var firstTx = db.Begin();
        using var secondTx = db.Begin();

        Store(firstTx.Service, Context()).Acquire(first);
        Store(secondTx.Service, Context()).Acquire(second);
        firstTx.Commit();
        Throws<FakeDataverse.FakeConcurrencyException>(secondTx.Commit);
        secondTx.Rollback();
        Equal(3, db.ReservationCount);
        Equal(1, db.CountOperations());

        var third = BookingRequest(Guid.NewGuid(), CandidateB, TaA, RoomA,
            Start.AddHours(2), Start.AddHours(2).AddMinutes(30));
        var fourth = BookingRequest(Guid.NewGuid(), Guid.NewGuid(), TaA, RoomB,
            Start.AddHours(2), Start.AddHours(2).AddMinutes(30));
        db.SeedSchedule(Schedule(third));
        db.SeedSchedule(Schedule(fourth));
        using var staleTx = db.Begin();
        using var winnerTx = db.Begin();
        Store(winnerTx.Service, Context()).Acquire(third);
        winnerTx.Commit();
        Store(staleTx.Service, Context()).Acquire(fourth);
        Throws<FakeDataverse.FakeConcurrencyException>(staleTx.Commit);
        staleTx.Rollback();
        Equal(6, db.ReservationCount);
        Equal(2, db.CountOperations());
    }

    private static void PartialAcquisitionRollback()
    {
        var db = new FakeDataverse();
        var request = BookingRequest(Guid.NewGuid(), CandidateA, TaA, RoomA, Start, Start.AddMinutes(60));
        db.SeedSchedule(Schedule(request));
        using var tx = db.Begin(failCreateAt: 2);
        Throws<FakeDataverse.FakeCreateException>(() => Store(tx.Service, Context()).Acquire(request));
        tx.Rollback();
        Equal(0, db.ReservationCount);
    }

    private static void ReleaseInterleaving()
    {
        var db = new FakeDataverse();
        var request = BookingRequest(Guid.NewGuid(), CandidateA, TaA, RoomA, Start, Start.AddMinutes(30));
        db.SeedSchedule(Schedule(request));
        using (var tx = db.Begin()) { Store(tx.Service, Context()).Acquire(request); tx.Commit(); }
        db.UpdateSchedule(request.ScheduleId, row =>
        {
            row["os_sr_intv_stat"] = new OptionSetValue(Values.Withdrawn);
            row["os_sr_intv_bkst"] = new OptionSetValue(Values.Failed);
        });
        var correlation = Guid.NewGuid();
        db.SeedReceipt(Receipt(correlation, "RecordBookingOutcome", request.CandidateId));
        var release = new ReservationReleaseRequest
        {
            OperationId = request.OperationId, ScheduleId = request.ScheduleId,
            CandidateId = request.CandidateId, ActorId = Actor, ScopeId = Scope,
            Proof = ReservationReleaseProof.ProvenNoExternalEvent, ProofCorrelationId = correlation
        };
        using var verifier = db.Begin();
        using var releaser = db.Begin();
        Store(verifier.Service, Context()).Verify(request);
        Store(releaser.Service, Context()).Release(release);
        verifier.Commit();
        Throws<FakeDataverse.FakeConcurrencyException>(releaser.Commit);
        releaser.Rollback();
        var next = BookingRequest(Guid.NewGuid(), CandidateB, TaA, RoomB, Start, Start.AddMinutes(30));
        db.SeedSchedule(Schedule(next));
        using var conflict = db.Begin();
        ThrowsCode(() => Store(conflict.Service, Context()).Acquire(next), "RESERVATION_CONFLICT");
        conflict.Rollback();
    }

    private static void ReleaseResourceDrift()
    {
        var db = new FakeDataverse();
        var request = BookingRequest(Guid.NewGuid(), CandidateA, TaA, RoomA, Start, Start.AddMinutes(30));
        db.SeedSchedule(Schedule(request));
        using (var tx = db.Begin()) { Store(tx.Service, Context()).Acquire(request); tx.Commit(); }
        db.UpdateSchedule(request.ScheduleId, row =>
        {
            row["os_sr_intv_stat"] = new OptionSetValue(Values.Withdrawn);
            row["os_sr_intv_bkst"] = new OptionSetValue(Values.Failed);
        });
        var correlation = Guid.NewGuid();
        db.SeedReceipt(Receipt(correlation, "RecordBookingOutcome", request.CandidateId));
        var release = new ReservationReleaseRequest
        {
            OperationId = request.OperationId, ScheduleId = request.ScheduleId,
            CandidateId = request.CandidateId, ActorId = Actor, ScopeId = Scope,
            Proof = ReservationReleaseProof.ProvenNoExternalEvent, ProofCorrelationId = correlation
        };
        using var txDrift = db.Begin();
        txDrift.ChangeScheduleAfterFirstLock(request.ScheduleId, row =>
            row["os_sr_intv_loc"] = new EntityReference("os_sr_loc", RoomB));
        ThrowsCode(() => Store(txDrift.Service, Context()).Release(release),
            "RESERVATION_SCHEDULE_BINDING_INVALID");
        txDrift.Rollback();
        Equal(3, db.ReservationCount);
    }

    private static void AcquireResourceDrift()
    {
        var db = new FakeDataverse();
        var request = BookingRequest(Guid.NewGuid(), CandidateA, TaA, RoomA, Start, Start.AddMinutes(30));
        db.SeedSchedule(Schedule(request));
        using var tx = db.Begin();
        tx.ChangeScheduleAfterFirstLock(request.ScheduleId, row =>
            row["os_sr_intv_loc"] = new EntityReference("os_sr_loc", RoomB));
        ThrowsCode(() => Store(tx.Service, Context()).Acquire(request),
            "RESERVATION_SCHEDULE_BINDING_INVALID");
        tx.Rollback();
        Equal(0, db.ReservationCount);
    }

    private static void ExactIntervals()
    {
        var db = new FakeDataverse();
        var first = BookingRequest(Guid.NewGuid(), CandidateA, TaA, RoomA,
            Start.AddMinutes(5), Start.AddMinutes(20));
        first.OperationKind = ReservationOperationKind.ManualSchedule;
        first.ExpectedScheduleStatusValue = Values.Active;
        var adjacent = BookingRequest(Guid.NewGuid(), CandidateB, TaA, RoomA,
            Start.AddMinutes(20), Start.AddMinutes(25));
        adjacent.OperationKind = ReservationOperationKind.ManualSchedule;
        adjacent.ExpectedScheduleStatusValue = Values.Active;
        var overlap = BookingRequest(Guid.NewGuid(), Guid.NewGuid(), TaA, RoomB,
            Start.AddMinutes(19), Start.AddMinutes(21));
        overlap.OperationKind = ReservationOperationKind.ManualSchedule;
        overlap.ExpectedScheduleStatusValue = Values.Active;
        foreach (var request in new[] { first, adjacent, overlap })
            db.SeedSchedule(Schedule(request));
        using (var tx = db.Begin()) { Store(tx.Service, Context()).Acquire(first); tx.Commit(); }
        using (var tx = db.Begin()) { Store(tx.Service, Context()).Acquire(adjacent); tx.Commit(); }
        using (var tx = db.Begin())
        {
            ThrowsCode(() => Store(tx.Service, Context()).Acquire(overlap), "RESERVATION_CONFLICT");
            tx.Rollback();
        }
        Equal(6, db.ReservationCount);
        var longManual = BookingRequest(Guid.NewGuid(), Guid.NewGuid(), TaB, RoomB,
            Start.AddMinutes(5), Start.AddHours(3).AddMinutes(5));
        longManual.OperationKind = ReservationOperationKind.ManualSchedule;
        longManual.ExpectedScheduleStatusValue = Values.Active;
        db.SeedSchedule(Schedule(longManual));
        using var longTx = db.Begin();
        Equal(3, Store(longTx.Service, Context()).Acquire(longManual).ReservationCount);
        longTx.Commit();
    }

    private static void MissingLocks()
    {
        var db = new FakeDataverse();
        var request = BookingRequest(Guid.NewGuid(), CandidateA, TaA, RoomA, Start, Start.AddMinutes(30));
        db.SeedSchedule(Schedule(request));
        db.RemoveLock("TA-" + TaA.ToString("D"));
        using (var tx = db.Begin())
        {
            ThrowsCode(() => Store(tx.Service, Context()).Acquire(request), "RESERVATION_LOCK_UNAVAILABLE");
            tx.Rollback();
        }

        Equal(0, db.ReservationCount);
        var noVersionDb = new FakeDataverse();
        noVersionDb.SeedSchedule(Schedule(request));
        noVersionDb.ClearLockVersion("TA-" + TaA.ToString("D"));
        using (var tx = noVersionDb.Begin())
        {
            ThrowsCode(() => Store(tx.Service, Context()).Acquire(request), "RESERVATION_LOCK_UNAVAILABLE");
            tx.Rollback();
        }
        using (var tx = db.Begin())
        {
            var context = Context();
            ((PluginContextProxy)(object)context).Configure(Writer, Actor, false);
            ThrowsCode(() => Store(tx.Service, context).Acquire(request), "RESERVATION_TRANSACTION_REQUIRED");
            tx.Rollback();
        }
    }

    private static void VerifyOnly()
    {
        var db = new FakeDataverse();
        var request = BookingRequest(Guid.NewGuid(), CandidateA, TaA, RoomA, Start, Start.AddMinutes(30));
        db.SeedSchedule(Schedule(request));
        using var tx = db.Begin();
        ThrowsCode(() => Store(tx.Service, Context()).Verify(request), "RESERVATION_NOT_FOUND");
        Equal(0, tx.CreatedRows.Count);
        tx.Rollback();
        Equal(0, db.ReservationCount);
    }

    private static void OnlineWithoutRoom()
    {
        var db = new FakeDataverse();
        var request = BookingRequest(Guid.NewGuid(), CandidateA, TaA, null, Start, Start.AddMinutes(30));
        request.Mode = ReservationMode.Online;
        var schedule = Schedule(request);
        schedule.Attributes.Remove("os_sr_intv_loc");
        db.SeedSchedule(schedule);
        using var tx = db.Begin();
        var result = Store(tx.Service, Context()).Acquire(request);
        Equal(2, result.ReservationCount);
        Equal(false, tx.CreatedRows.Any(row => row.GetAttributeValue<string>("os_sr_bkrs_kind") == "Room"));
        tx.Commit();
    }

    private static ReservationRequest SeedManual(FakeDataverse db, Guid candidate, Guid ta, Guid room, Guid? scope = null)
    {
        var request = BookingRequest(Guid.NewGuid(), candidate, ta, room, Start.AddMinutes(5), Start.AddMinutes(35));
        request.OperationKind = ReservationOperationKind.ManualSchedule;
        request.ScopeId = scope;
        request.ExpectedScheduleStatusValue = Values.Active;
        var schedule = Schedule(request);
        schedule.Attributes.Remove("os_sr_intv_mod");
        schedule.Attributes.Remove("os_sr_intv_idem");
        schedule.Attributes.Remove("os_sr_intv_bkhsh");
        schedule.Attributes.Remove("os_sr_intv_bkst");
        schedule.Attributes.Remove("os_sr_intv_scop");
        db.SeedSchedule(schedule);
        return request;
    }

    private static void MixedRaces()
    {
        foreach (var manualWins in new[] { true, false })
        foreach (var conflict in new[] { "candidate", "TA", "room" })
        {
            var db = new FakeDataverse();
            var manual = SeedManual(db, CandidateA, TaA, RoomA);
            var start = Start.AddMinutes(conflict == "candidate" ? 60 : 30);
            var booking = BookingRequest(Guid.NewGuid(), conflict == "candidate" ? CandidateA : CandidateB,
                conflict == "TA" ? TaA : TaB, conflict == "room" ? RoomA : RoomB, start, start.AddMinutes(30));
            db.SeedSchedule(Schedule(booking));
            var winner = manualWins ? manual : booking;
            var loser = manualWins ? booking : manual;
            using var first = db.Begin();
            using var second = db.Begin();
            Store(first.Service, Context()).Acquire(winner);
            Store(second.Service, Context()).Acquire(loser);
            first.Commit();
            Throws<FakeDataverse.FakeConcurrencyException>(second.Commit);
            second.Rollback();
            Equal(1, db.CountOperations());
            Equal(3, db.ReservationCount);
            using var replay = db.Begin();
            Equal(true, Store(replay.Service, Context()).Verify(winner).Replay);
            replay.Commit();
            using var retry = db.Begin();
            ThrowsCode(() => Store(retry.Service, Context()).Acquire(loser), "RESERVATION_CONFLICT");
            retry.Rollback();
        }
    }

    private static void ManualSchedulingUsesSameBoundary()
    {
        var db = new FakeDataverse();
        var request = SeedManual(db, CandidateA, TaA, RoomA, Scope);
        using (var tx = db.Begin())
        {
            Equal(3, Store(tx.Service, Context()).Acquire(request).ReservationCount);
            tx.Commit();
        }

        var booking = BookingRequest(Guid.NewGuid(), CandidateA, TaB, RoomB,
            Start.AddHours(1), Start.AddHours(1).AddMinutes(30));
        db.SeedSchedule(Schedule(booking));
        using (var tx = db.Begin())
        {
            ThrowsCode(() => Store(tx.Service, Context()).Acquire(booking),
                "RESERVATION_CONFLICT");
            tx.Rollback();
        }

        db.UpdateSchedule(request.ScheduleId, row =>
            row["os_sr_intv_stat"] = new OptionSetValue(Values.Cancelled));
        var proofCorrelation = Guid.NewGuid();
        db.SeedReceipt(Receipt(proofCorrelation, "CancelRound1", request.CandidateId));
        var release = new ReservationReleaseRequest
        {
            OperationId = request.OperationId,
            ScheduleId = request.ScheduleId,
            CandidateId = request.CandidateId,
            ActorId = Actor,
            ScopeId = Scope,
            Proof = ReservationReleaseProof.ConfirmedCancellation,
            ProofCorrelationId = proofCorrelation
        };
        using var releaseTx = db.Begin();
        Equal(3, Store(releaseTx.Service, Context()).Release(release).ReservationCount);
        releaseTx.Commit();
    }

    private static void InvalidBindings()
    {
        var unalignedDb = new FakeDataverse();
        var unaligned = BookingRequest(Guid.NewGuid(), CandidateA, TaA, RoomA,
            Start.AddMinutes(5), Start.AddMinutes(35));
        unalignedDb.SeedSchedule(Schedule(unaligned));
        using (var tx = unalignedDb.Begin())
        {
            ThrowsCode(() => Store(tx.Service, Context()).Acquire(unaligned),
                "RESERVATION_REQUEST_INVALID");
            tx.Rollback();
        }

        var localDb = new FakeDataverse();
        var local = BookingRequest(Guid.NewGuid(), CandidateA, TaA, RoomA, Start, Start.AddMinutes(30));
        local.StartUtc = DateTime.SpecifyKind(Start, DateTimeKind.Unspecified);
        localDb.SeedSchedule(Schedule(local));
        using (var tx = localDb.Begin())
        {
            ThrowsCode(() => Store(tx.Service, Context()).Acquire(local),
                "RESERVATION_REQUEST_INVALID");
            tx.Rollback();
        }

        var actorDb = new FakeDataverse();
        var wrongActor = BookingRequest(Guid.NewGuid(), CandidateA, TaA, RoomA, Start, Start.AddMinutes(30));
        actorDb.SeedSchedule(Schedule(wrongActor));
        using (var tx = actorDb.Begin())
        {
            var context = Context();
            ((PluginContextProxy)(object)context).Configure(Writer, CandidateB, true);
            ThrowsCode(() => Store(tx.Service, context).Acquire(wrongActor),
                "RESERVATION_TRANSACTION_REQUIRED");
            tx.Rollback();
        }

        var scopeDb = new FakeDataverse();
        var wrongScope = BookingRequest(Guid.NewGuid(), CandidateA, TaA, RoomA, Start, Start.AddMinutes(30));
        wrongScope.ScopeId = Guid.NewGuid();
        var persistedScope = Schedule(wrongScope);
        persistedScope["os_sr_intv_scop"] = Scope.ToString("D");
        scopeDb.SeedSchedule(persistedScope);
        using (var tx = scopeDb.Begin())
        {
            ThrowsCode(() => Store(tx.Service, Context()).Acquire(wrongScope),
                "RESERVATION_SCHEDULE_BINDING_INVALID");
            tx.Rollback();
        }

        var resourceDb = new FakeDataverse();
        var wrongResource = BookingRequest(Guid.NewGuid(), CandidateA, TaA, RoomA,
            Start, Start.AddMinutes(30));
        var resourceSchedule = Schedule(wrongResource);
        resourceSchedule["os_sr_intv_ta"] = new EntityReference("systemuser", TaA);
        resourceDb.SeedSchedule(resourceSchedule);
        using (var tx = resourceDb.Begin())
        {
            ThrowsCode(() => Store(tx.Service, Context()).Acquire(wrongResource),
                "RESERVATION_SCHEDULE_BINDING_INVALID");
            tx.Rollback();
        }
    }

    private static void SafeReleaseAndRetry()
    {
        var db = new FakeDataverse();
        var request = BookingRequest(Guid.NewGuid(), CandidateA, TaA, RoomA, Start, Start.AddMinutes(30));
        db.SeedSchedule(Schedule(request));
        using (var tx = db.Begin())
        {
            Store(tx.Service, Context()).Acquire(request);
            tx.Commit();
        }
        var proofCorrelation = Guid.NewGuid();
        db.UpdateSchedule(request.ScheduleId, schedule =>
        {
            schedule["os_sr_intv_stat"] = new OptionSetValue(Values.Withdrawn);
            schedule["os_sr_intv_bkst"] = new OptionSetValue(Values.Failed);
        });
        db.SeedReceipt(Receipt(proofCorrelation, "RecordBookingOutcome", request.CandidateId));

        var release = new ReservationReleaseRequest
        {
            OperationId = request.OperationId,
            ScheduleId = request.ScheduleId,
            CandidateId = request.CandidateId,
            ActorId = Actor,
            ScopeId = Scope,
            Proof = ReservationReleaseProof.ProvenNoExternalEvent,
            ProofCorrelationId = proofCorrelation
        };
        using (var tx = db.Begin())
        {
            var result = Store(tx.Service, Context()).Release(release);
            Equal(3, result.ReservationCount);
            tx.Commit();
        }
        using (var tx = db.Begin())
        {
            Equal(true, Store(tx.Service, Context()).Release(release).Replay);
            tx.Commit();
        }
        Equal(3, db.ReservationCount);

        var next = BookingRequest(Guid.NewGuid(), CandidateA, TaA, RoomA, Start, Start.AddMinutes(30));
        db.SeedSchedule(Schedule(next));
        using var retryTx = db.Begin();
        Store(retryTx.Service, Context()).Acquire(next);
        retryTx.Commit();
        Equal(6, db.ReservationCount);
    }

    private static void UncertainReleaseRetains()
    {
        var db = new FakeDataverse();
        var request = BookingRequest(Guid.NewGuid(), CandidateA, TaA, RoomA, Start, Start.AddMinutes(30));
        db.SeedSchedule(Schedule(request));
        using (var tx = db.Begin())
        {
            Store(tx.Service, Context()).Acquire(request);
            tx.Commit();
        }
        db.UpdateSchedule(request.ScheduleId, schedule =>
            schedule["os_sr_intv_bkst"] = new OptionSetValue(Values.Indeterminate));
        var release = new ReservationReleaseRequest
        {
            OperationId = request.OperationId,
            ScheduleId = request.ScheduleId,
            CandidateId = request.CandidateId,
            ActorId = Actor,
            ScopeId = Scope,
            Proof = ReservationReleaseProof.ProvenNoExternalEvent,
            ProofCorrelationId = Guid.NewGuid()
        };
        using var uncertainTx = db.Begin();
        ThrowsCode(() => Store(uncertainTx.Service, Context()).Release(release),
            "RESERVATION_RELEASE_NOT_PROVEN");
        uncertainTx.Rollback();
        Equal(3, db.ReservationCount);
        var manual = SeedManual(db, CandidateB, TaB, RoomA);
        using var competing = db.Begin();
        ThrowsCode(() => Store(competing.Service, Context()).Acquire(manual), "RESERVATION_CONFLICT");
        competing.Rollback();
        Equal(1, db.CountOperations());
    }

    private static void ConfirmedCancellationRelease()
    {
        var db = new FakeDataverse();
        var request = BookingRequest(Guid.NewGuid(), CandidateA, TaA, RoomA, Start, Start.AddMinutes(30));
        db.SeedSchedule(Schedule(request));
        using (var tx = db.Begin())
        {
            Store(tx.Service, Context()).Acquire(request);
            tx.Commit();
        }
        db.UpdateSchedule(request.ScheduleId, schedule =>
        {
            schedule["os_sr_intv_stat"] = new OptionSetValue(Values.Cancelled);
            schedule["os_sr_intv_bkst"] = new OptionSetValue(Values.Confirmed);
            schedule["os_sr_intv_evt"] = "synthetic-event";
            schedule["os_sr_intv_xcxat"] = Start.AddHours(1);
        });
        var proofCorrelation = Guid.NewGuid();
        db.SeedReceipt(Receipt(proofCorrelation, "ConfirmBookingCancellation", request.CandidateId));
        var release = new ReservationReleaseRequest
        {
            OperationId = request.OperationId,
            ScheduleId = request.ScheduleId,
            CandidateId = request.CandidateId,
            ActorId = Actor,
            ScopeId = Scope,
            Proof = ReservationReleaseProof.ConfirmedCancellation,
            ProofCorrelationId = proofCorrelation
        };
        using (var tx = db.Begin())
        {
            Equal(3, Store(tx.Service, Context()).Release(release).ReservationCount);
            tx.Commit();
        }
        Equal(3, db.ReservationCount);

        var unsafeDb = new FakeDataverse();
        var unsafeRequest = BookingRequest(Guid.NewGuid(), CandidateA, TaA, RoomA,
            Start, Start.AddMinutes(30));
        unsafeDb.SeedSchedule(Schedule(unsafeRequest));
        using (var tx = unsafeDb.Begin())
        {
            Store(tx.Service, Context()).Acquire(unsafeRequest);
            tx.Commit();
        }
        unsafeDb.UpdateSchedule(unsafeRequest.ScheduleId, schedule =>
        {
            schedule["os_sr_intv_stat"] = new OptionSetValue(Values.Cancelled);
            schedule["os_sr_intv_bkst"] = new OptionSetValue(Values.Confirmed);
            schedule["os_sr_intv_evt"] = "synthetic-event";
        });
        var unsafeProofCorrelation = Guid.NewGuid();
        unsafeDb.SeedReceipt(Receipt(
            unsafeProofCorrelation, "ConfirmBookingCancellation", unsafeRequest.CandidateId));
        var unsafeRelease = new ReservationReleaseRequest
        {
            OperationId = unsafeRequest.OperationId,
            ScheduleId = unsafeRequest.ScheduleId,
            CandidateId = unsafeRequest.CandidateId,
            ActorId = Actor,
            ScopeId = Scope,
            Proof = ReservationReleaseProof.ConfirmedCancellation,
            ProofCorrelationId = unsafeProofCorrelation
        };
        using var unsafeTx = unsafeDb.Begin();
        ThrowsCode(() => Store(unsafeTx.Service, Context()).Release(unsafeRelease),
            "RESERVATION_CANCELLATION_NOT_CONFIRMED");
        unsafeTx.Rollback();
        Equal(3, unsafeDb.ReservationCount);
    }

    private static ReservationRequest BookingRequest(
        Guid operationId, Guid candidateId, Guid taId, Guid? roomId, DateTime start, DateTime end) =>
        new()
        {
            OperationId = operationId,
            ScheduleId = Guid.NewGuid(),
            CandidateId = candidateId,
            ActorId = Actor,
            ScopeId = Scope,
            OperationKind = ReservationOperationKind.Booking,
            Mode = ReservationMode.Offline,
            Round = 1,
            ExpectedScheduleStatusValue = Values.Proposed,
            TeachingAssistantId = taId,
            RoomId = roomId,
            StartUtc = start,
            EndUtc = end,
            RequestFingerprint = Fingerprint(operationId, candidateId, taId, roomId, start, end)
        };

    private static Entity Schedule(ReservationRequest request)
    {
        var row = new Entity("os_sr_intv", request.ScheduleId)
        {
            ["os_sr_intv_cand"] = new EntityReference("os_sr_cand", request.CandidateId),
            ["os_sr_intv_rnd"] = new OptionSetValue(Values.Round1),
            ["os_sr_intv_ta"] = new EntityReference("os_sr_ta", request.TeachingAssistantId),
            ["os_sr_intv_strt"] = request.StartUtc,
            ["os_sr_intv_end"] = request.EndUtc,
            ["os_sr_intv_stat"] = new OptionSetValue(request.ExpectedScheduleStatusValue),
            ["os_sr_intv_mod"] = new OptionSetValue(request.Mode == ReservationMode.Online
                ? Values.Online : Values.Offline),
            ["os_sr_intv_idem"] = request.OperationId.ToString("D"),
            ["os_sr_intv_bkhsh"] = request.RequestFingerprint,
            ["os_sr_intv_bkst"] = new OptionSetValue(Values.Requested),
            ["os_sr_intv_scop"] = request.ScopeId?.ToString("D"),
            ["ownerid"] = new EntityReference("systemuser", request.ActorId),
            ["versionnumber"] = 1L
        };
        if (request.RoomId.HasValue)
            row["os_sr_intv_loc"] = new EntityReference("os_sr_loc", request.RoomId.Value);
        row.RowVersion = "1";
        return row;
    }

    private static Entity Receipt(Guid correlationId, string action, Guid candidateId) =>
        new("os_sr_oprc", correlationId)
        {
            ["os_sr_oprc_corid"] = correlationId.ToString("D"),
            ["os_sr_oprc_cact"] = action,
            ["os_sr_oprc_cand"] = new EntityReference("os_sr_cand", candidateId),
            ["versionnumber"] = 1L,
            RowVersion = "1"
        };

    private static DataverseReservationStore Store(
        IOrganizationService service, IPluginExecutionContext context) =>
        new(service, context, new ReservationStoreSettings
        {
            Enabled = true,
            SchemaApproved = true,
            LockSchemaApproved = true,
            AuthorizedWriterId = Writer,
            OnlineModeValue = Values.Online,
            OfflineModeValue = Values.Offline,
            Round1OptionValue = Values.Round1,
            ProposedScheduleStatusValue = Values.Proposed,
            ActiveScheduleStatusValue = Values.Active,
            RequestedStateValue = Values.Requested,
            ProviderAttemptStartedStateValue = Values.ProviderAttemptStarted,
            ExternalCreatedStateValue = Values.ExternalCreated,
            ConfirmedStateValue = Values.Confirmed,
            FailedStateValue = Values.Failed,
            IndeterminateStateValue = Values.Indeterminate,
            ReconciliationRequiredStateValue = Values.ReconciliationRequired,
            CancelledScheduleStatusValue = Values.Cancelled,
            WithdrawnScheduleStatusValue = Values.Withdrawn,
            MaximumIntervalMinutes = 120
        });

    private static IPluginExecutionContext Context()
    {
        var context = DispatchProxy.Create<IPluginExecutionContext, PluginContextProxy>();
        ((PluginContextProxy)(object)context).Configure(Writer, Actor, true);
        return context;
    }

    private static string Fingerprint(
        Guid operationId, Guid candidateId, Guid taId, Guid? roomId, DateTime start, DateTime end)
    {
        var value = string.Join("|", operationId.ToString("D"), candidateId.ToString("D"),
            taId.ToString("D"), roomId?.ToString("D") ?? "", start.ToString("O"), end.ToString("O"));
        return Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(value)));
    }

    private static void Run(string name, Action test)
    {
        test();
        Console.WriteLine($"PASS: {name}");
    }

    private static void Equal<T>(T expected, T actual)
    {
        assertions++;
        if (!EqualityComparer<T>.Default.Equals(expected, actual))
            throw new InvalidOperationException($"Expected {expected}; received {actual}.");
    }

    private static void Sequence<T>(IEnumerable<T> expected, IEnumerable<T> actual)
    {
        assertions++;
        if (!expected.SequenceEqual(actual))
            throw new InvalidOperationException("Sequences differed.");
    }

    private static void ThrowsCode(Action action, string code)
    {
        assertions++;
        try
        {
            action();
        }
        catch (ReservationStoreException error) when (error.Code == code)
        {
            return;
        }
        throw new InvalidOperationException($"Expected reservation error {code}.");
    }

    private static void Throws<T>(Action action) where T : Exception
    {
        assertions++;
        try
        {
            action();
        }
        catch (T)
        {
            return;
        }
        throw new InvalidOperationException($"Expected {typeof(T).Name}.");
    }

    private static class Values
    {
        public const int Online = 100000000;
        public const int Offline = 100000001;
        public const int Round1 = 100000002;
        public const int Proposed = 100000003;
        public const int Active = 100000004;
        public const int Cancelled = 100000005;
        public const int Withdrawn = 100000006;
        public const int Requested = 100000007;
        public const int ProviderAttemptStarted = 100000008;
        public const int ExternalCreated = 100000009;
        public const int Confirmed = 100000010;
        public const int Failed = 100000011;
        public const int Indeterminate = 100000012;
        public const int ReconciliationRequired = 100000013;
    }

    public class PluginContextProxy : DispatchProxy
    {
        private Guid userId;
        private Guid initiatingUserId;
        private bool inTransaction;

        public void Configure(Guid user, Guid initiatingUser, bool transaction)
        {
            userId = user;
            initiatingUserId = initiatingUser;
            inTransaction = transaction;
        }

        protected override object? Invoke(MethodInfo? targetMethod, object?[]? args)
        {
            return targetMethod?.Name switch
            {
                "get_UserId" => userId,
                "get_InitiatingUserId" => initiatingUserId,
                "get_IsInTransaction" => inTransaction,
                _ => targetMethod?.ReturnType == typeof(void)
                    ? null
                    : targetMethod?.ReturnType.IsValueType == true
                        ? Activator.CreateInstance(targetMethod.ReturnType)
                        : null
            };
        }
    }

    private sealed class FakeDataverse
    {
        private readonly Dictionary<Guid, Entity> schedules = new();
        private readonly Dictionary<Guid, Entity> receipts = new();
        private Dictionary<Guid, Entity> reservations = new();
        private Dictionary<Guid, Entity> locks = new();

        public int ReservationCount => reservations.Count;

        public void SeedSchedule(Entity schedule)
        {
            schedules.Add(schedule.Id, Copy(schedule));
            SeedLock($"CAND-{schedule.GetAttributeValue<EntityReference>("os_sr_intv_cand").Id:D}-R01");
            SeedLock($"TA-{schedule.GetAttributeValue<EntityReference>("os_sr_intv_ta").Id:D}");
            var room = schedule.GetAttributeValue<EntityReference>("os_sr_intv_loc");
            if (room != null) SeedLock($"ROOM-{room.Id:D}");
        }

        private void SeedLock(string key)
        {
            if (locks.Values.Any(row => row.GetAttributeValue<string>("os_sr_bklk_key") == key)) return;
            var row = new Entity("os_sr_bklk", Guid.NewGuid()) { RowVersion = "1" };
            row["os_sr_bklk_key"] = key;
            locks.Add(row.Id, row);
        }

        public void RemoveLock(string key)
        {
            var id = locks.Values.Single(row => row.GetAttributeValue<string>("os_sr_bklk_key") == key).Id;
            locks.Remove(id);
        }

        public void ClearLockVersion(string key)
        {
            locks.Values.Single(row => row.GetAttributeValue<string>("os_sr_bklk_key") == key).RowVersion = null;
        }

        public void SeedReceipt(Entity receipt) =>
            receipts.Add(receipt.Id, Copy(receipt));

        public FakeTransaction Begin(int? failCreateAt = null) =>
            new(this, Snapshot(), failCreateAt);

        public void UpdateSchedule(Guid id, Action<Entity> update)
        {
            var row = Copy(schedules[id]);
            update(row);
            row.RowVersion = (long.Parse(row.RowVersion!, CultureInfo.InvariantCulture) + 1)
                .ToString(CultureInfo.InvariantCulture);
            schedules[id] = row;
        }

        public int CountOperations() => reservations.Values
            .Select(row => row.GetAttributeValue<string>("os_sr_bkrs_opid"))
            .Distinct(StringComparer.Ordinal).Count();

        private SnapshotState Snapshot() => new(
            schedules.Values.Select(Copy).ToDictionary(row => row.Id),
            reservations.Values.Select(Copy).ToDictionary(row => row.Id),
            receipts.Values.Select(Copy).ToDictionary(row => row.Id),
            locks.Values.Select(Copy).ToDictionary(row => row.Id));

        private void Commit(FakeTransaction transaction)
        {
            var candidate = reservations.Values.Select(Copy).ToDictionary(row => row.Id);
            var newLocks = locks.Values.Select(Copy).ToDictionary(row => row.Id);
            foreach (var update in transaction.UpdatedRows)
            {
                var target = update.Value.Row.LogicalName == "os_sr_bklk" ? newLocks : candidate;
                if (!target.TryGetValue(update.Key, out var current) ||
                    current.RowVersion != update.Value.ExpectedRowVersion)
                    throw new FakeConcurrencyException();
                target[update.Key] = Copy(update.Value.Row);
            }

            var keys = candidate.Values.Select(row =>
                row.GetAttributeValue<string>("os_sr_bkrs_key")).ToHashSet(StringComparer.Ordinal);
            foreach (var created in transaction.CreatedRows)
            {
                var key = created.GetAttributeValue<string>("os_sr_bkrs_key");
                if (!keys.Add(key))
                    throw new FakeUniqueKeyException();
                candidate.Add(created.Id, Copy(created));
            }
            reservations = candidate;
            locks = newLocks;
        }

        private bool HasCommittedKey(string key) => reservations.Values.Any(row =>
            row.GetAttributeValue<string>("os_sr_bkrs_key") == key);

        private static Entity Copy(Entity source)
        {
            var copy = new Entity(source.LogicalName, source.Id) { RowVersion = source.RowVersion };
            foreach (var attribute in source.Attributes)
                copy[attribute.Key] = attribute.Value;
            return copy;
        }

        internal sealed record SnapshotState(
            Dictionary<Guid, Entity> Schedules,
            Dictionary<Guid, Entity> Reservations,
            Dictionary<Guid, Entity> Receipts,
            Dictionary<Guid, Entity> Locks);

        public sealed class FakeTransaction : IOrganizationService, IDisposable
        {
            private readonly FakeDataverse owner;
            private readonly Dictionary<Guid, Entity> state;
            private readonly HashSet<Guid> createdIds = new();
            private readonly Dictionary<Guid, (Entity Row, string ExpectedRowVersion)> updates = new();
            private readonly int? failCreateAt;
            private int createCount;
            private bool finished;
            private Action? afterFirstLock;

            internal FakeTransaction(FakeDataverse owner, SnapshotState snapshot, int? failCreateAt)
            {
                this.owner = owner;
                state = snapshot.Schedules.Values.Concat(snapshot.Reservations.Values)
                    .Concat(snapshot.Receipts.Values).Concat(snapshot.Locks.Values)
                    .Select(Copy).ToDictionary(row => row.Id);
                this.failCreateAt = failCreateAt;
            }

            public IOrganizationService Service => this;
            public IReadOnlyCollection<Entity> CreatedRows => createdIds
                .Select(id => Copy(state[id])).ToArray();
            internal IReadOnlyDictionary<Guid, (Entity Row, string ExpectedRowVersion)> UpdatedRows => updates;
            public List<string> LockOrder { get; } = new();
            public void ChangeScheduleAfterFirstLock(Guid id, Action<Entity> change) =>
                afterFirstLock = () => change(state[id]);

            public void Commit()
            {
                EnsureActive();
                owner.Commit(this);
                finished = true;
            }

            public void Rollback() => finished = true;

            public Guid Create(Entity entity)
            {
                EnsureActive();
                createCount++;
                if (failCreateAt == createCount) throw new FakeCreateException();
                var row = Copy(entity);
                if (row.Id == Guid.Empty) row.Id = Guid.NewGuid();
                if (state.Values.Any(existing =>
                    existing.LogicalName == row.LogicalName &&
                    existing.GetAttributeValue<string>("os_sr_bkrs_key") ==
                        row.GetAttributeValue<string>("os_sr_bkrs_key")) ||
                    owner.HasCommittedKey(row.GetAttributeValue<string>("os_sr_bkrs_key") ?? ""))
                    throw DuplicateKeyFault();
                row.RowVersion = "1";
                state.Add(row.Id, row);
                createdIds.Add(row.Id);
                return row.Id;
            }

            public void Update(Entity entity) => Execute(new UpdateRequest { Target = entity });

            public void Delete(string entityName, Guid id)
            {
                EnsureActive();
                state.Remove(id);
            }

            public Entity Retrieve(string entityName, Guid id, ColumnSet columnSet)
            {
                EnsureActive();
                if (!state.TryGetValue(id, out var row) || row.LogicalName != entityName)
                    throw new InvalidOperationException("ROW_NOT_FOUND");
                return Project(row, columnSet);
            }

            public EntityCollection RetrieveMultiple(QueryBase query)
            {
                EnsureActive();
                var expression = (QueryExpression)query;
                var found = state.Values.Where(row => row.LogicalName == expression.EntityName)
                    .Where(row => expression.Criteria.Conditions.All(condition =>
                        MatchesCondition(row, condition)))
                    .Take(expression.TopCount ?? int.MaxValue)
                    .Select(row => Project(row, expression.ColumnSet)).ToArray();
                return new EntityCollection(found);
            }

            public OrganizationResponse Execute(OrganizationRequest request)
            {
                EnsureActive();
                if (request is not UpdateRequest update) throw new NotSupportedException();
                var target = update.Target;
                if (!state.TryGetValue(target.Id, out var current))
                    throw new InvalidOperationException("ROW_NOT_FOUND");
                if (current.LogicalName == "os_sr_bklk")
                {
                    if (update.ConcurrencyBehavior != ConcurrencyBehavior.IfRowVersionMatches ||
                        string.IsNullOrEmpty(target.RowVersion))
                        throw new InvalidOperationException("LOCK_CAS_REQUIRED");
                    LockOrder.Add(current.GetAttributeValue<string>("os_sr_bklk_key"));
                    var callback = afterFirstLock;
                    afterFirstLock = null;
                    callback?.Invoke();
                }
                if (update.ConcurrencyBehavior == ConcurrencyBehavior.IfRowVersionMatches &&
                    target.RowVersion != current.RowVersion)
                    throw new FakeConcurrencyException();
                var revised = Copy(current);
                foreach (var item in target.Attributes)
                    revised[item.Key] = item.Value;
                revised.RowVersion = (long.Parse(current.RowVersion!, CultureInfo.InvariantCulture) + 1)
                    .ToString(CultureInfo.InvariantCulture);
                state[target.Id] = revised;
                var expected = updates.TryGetValue(target.Id, out var previous)
                    ? previous.ExpectedRowVersion : current.RowVersion!;
                updates[target.Id] = (Copy(revised), expected);
                return new UpdateResponse();
            }

            public void Associate(
                string entityName, Guid entityId, Relationship relationship,
                EntityReferenceCollection relatedEntities) => throw new NotSupportedException();

            public void Disassociate(
                string entityName, Guid entityId, Relationship relationship,
                EntityReferenceCollection relatedEntities) => throw new NotSupportedException();

            public void Dispose()
            {
                if (!finished) Rollback();
            }

            private void EnsureActive()
            {
                if (finished) throw new InvalidOperationException("TRANSACTION_CLOSED");
            }

            private static bool MatchesCondition(Entity row, ConditionExpression condition)
            {
                var actual = row.Attributes.TryGetValue(condition.AttributeName, out var value)
                    ? value switch
                    {
                        EntityReference reference => reference.Id,
                        OptionSetValue option => option.Value,
                        _ => value
                    }
                    : null;
                return condition.Operator switch
                {
                    ConditionOperator.Null => actual == null,
                    ConditionOperator.Equal => Equals(actual, condition.Values[0]),
                    ConditionOperator.LessThan => actual is DateTime left && left < (DateTime)condition.Values[0],
                    ConditionOperator.GreaterThan => actual is DateTime right && right > (DateTime)condition.Values[0],
                    _ => throw new NotSupportedException()
                };
            }

            private static Entity Project(Entity source, ColumnSet columns)
            {
                var copy = new Entity(source.LogicalName, source.Id) { RowVersion = source.RowVersion };
                foreach (var column in columns.Columns)
                    if (source.Attributes.TryGetValue(column, out var value))
                        copy[column] = value;
                return copy;
            }

            private static FaultException<OrganizationServiceFault> DuplicateKeyFault() =>
                new(new OrganizationServiceFault
                {
                    ErrorCode = unchecked((int)0x80040237),
                    Message = "A record with the specified key already exists."
                }, new FaultReason("duplicate key"));
        }

        public sealed class FakeUniqueKeyException : Exception { }
        public sealed class FakeConcurrencyException : Exception { }
        public sealed class FakeCreateException : Exception { }
    }
}
