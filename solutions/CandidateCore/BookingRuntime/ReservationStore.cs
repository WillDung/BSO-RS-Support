using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.ServiceModel;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Messages;
using Microsoft.Xrm.Sdk.Query;

namespace os_sr_cact.BookingRuntime;

internal enum ReservationOperationKind
{
    Booking,
    ManualSchedule
}

internal enum ReservationMode
{
    Online,
    Offline
}

internal enum ReservationReleaseProof
{
    ConfirmedCancellation,
    ProvenNoExternalEvent
}

internal sealed class ReservationStoreSettings
{
    public bool Enabled { get; set; }
    public bool SchemaApproved { get; set; }
    public bool LockSchemaApproved { get; set; }
    public Guid AuthorizedWriterId { get; set; }
    public int OnlineModeValue { get; set; }
    public int OfflineModeValue { get; set; }
    public int Round1OptionValue { get; set; }
    public int ProposedScheduleStatusValue { get; set; }
    public int ActiveScheduleStatusValue { get; set; }
    public int RequestedStateValue { get; set; }
    public int ProviderAttemptStartedStateValue { get; set; }
    public int ExternalCreatedStateValue { get; set; }
    public int ConfirmedStateValue { get; set; }
    public int FailedStateValue { get; set; }
    public int IndeterminateStateValue { get; set; }
    public int ReconciliationRequiredStateValue { get; set; }
    public int CancelledScheduleStatusValue { get; set; }
    public int WithdrawnScheduleStatusValue { get; set; }
    public int MaximumIntervalMinutes { get; set; }

#if STAGE_B
    internal ReservationStoreSettings ForManualCaller(Guid caller)
    {
        if (caller == Guid.Empty || caller == AuthorizedWriterId || AuthorizedWriterId == Guid.Empty)
            throw new ReservationStoreException("RESERVATION_TRANSACTION_REQUIRED");
        var copy = (ReservationStoreSettings)MemberwiseClone();
        copy.AuthorizedWriterId = caller;
        return copy;
    }
#endif
}

internal sealed class ReservationRequest
{
    public Guid OperationId { get; set; }
    public Guid ScheduleId { get; set; }
    public Guid CandidateId { get; set; }
    public Guid ActorId { get; set; }
    public Guid? ScopeId { get; set; }
    public ReservationOperationKind OperationKind { get; set; }
    public ReservationMode Mode { get; set; }
    public int Round { get; set; }
    public int ExpectedScheduleStatusValue { get; set; }
    public Guid TeachingAssistantId { get; set; }
    public Guid? RoomId { get; set; }
    public DateTime StartUtc { get; set; }
    public DateTime EndUtc { get; set; }
    public string RequestFingerprint { get; set; } = "";
}

internal sealed class ReservationReleaseRequest
{
    public Guid OperationId { get; set; }
    public Guid ScheduleId { get; set; }
    public Guid CandidateId { get; set; }
    public Guid ActorId { get; set; }
    public Guid? ScopeId { get; set; }
    public ReservationReleaseProof Proof { get; set; }
    public Guid ProofCorrelationId { get; set; }
}

internal sealed class ManualReleaseProof
{
    public bool Cancellation { get; set; }
    public Guid ScheduleId { get; set; }
    public Guid CandidateId { get; set; }
    public Guid ActorId { get; set; }
    public Guid CorrelationId { get; set; }
    public string Fingerprint { get; set; } = "";
    public int ResultPending { get; set; }
    public int Waiting { get; set; }
    public int Scheduled { get; set; }
    public int NeedCall { get; set; }
}

internal sealed class ReservationStoreResult
{
    public bool Replay { get; set; }
    public int ReservationCount { get; set; }
}

internal sealed class ReservationStoreException : InvalidOperationException
{
    public string Code { get; }

    public ReservationStoreException(string code) : base(code)
    {
        Code = code;
    }
}

internal sealed class DataverseReservationStore
{
    private const string ReservationTable = "os_sr_bkrs";
    private const string LockTable = "os_sr_bklk";
    private const string LockKeyColumn = "os_sr_bklk_key";
    private const string LockTokenColumn = "os_sr_bklk_tok";
    private const string ScheduleTable = "os_sr_intv";
    private const string ReceiptTable = "os_sr_oprc";
    private const string CandidateTable = "os_sr_cand";
    private const string TeachingAssistantTable = "os_sr_ta";
    private const string RoomTable = "os_sr_loc";
    private const int DataverseDuplicateRecordErrorCode = unchecked((int)0x80040237);
#if FLOW_BOOKING_SOURCE
    // Exact-minute requests use interval overlap under the same resource locks.
    private const int BucketMinutes = 1;
#else
    private const int BucketMinutes = 15;
#endif
    private const int Round1 = 1;
    private const string ActiveKeyColumn = "os_sr_bkrs_key";
    private const string OriginalKeyColumn = "os_sr_bkrs_origkey";
    private const string OperationIdColumn = "os_sr_bkrs_opid";
    private const string ScheduleIdColumn = "os_sr_bkrs_sch";
    private const string CandidateIdColumn = "os_sr_bkrs_cand";
    private const string ActorIdColumn = "os_sr_bkrs_actor";
    private const string ScopeIdColumn = "os_sr_bkrs_scop";
    private const string FingerprintColumn = "os_sr_bkrs_hash";
    private const string SourceColumn = "os_sr_bkrs_src";
    private const string KindColumn = "os_sr_bkrs_kind";
    private const string ModeColumn = "os_sr_bkrs_mod";
    private const string RoundColumn = "os_sr_bkrs_rnd";
    private const string TeachingAssistantColumn = "os_sr_bkrs_ta";
    private const string RoomColumn = "os_sr_bkrs_loc";
    private const string StartColumn = "os_sr_bkrs_strt";
    private const string EndColumn = "os_sr_bkrs_end";
    private const string ReleasedAtColumn = "os_sr_bkrs_relat";
    private const string ReleaseReasonColumn = "os_sr_bkrs_relrsn";
    private const string ReleaseCorrelationColumn = "os_sr_bkrs_relcor";
    private const string ReleaseActorColumn = "os_sr_bkrs_relby";
    private const string RequestReceiptAction = "RequestRound1Booking";
    private const string OutcomeReceiptAction = "RecordBookingOutcome";
    private const string ManualCancellationReceiptAction = "CancelRound1";
    private const string ManualRescheduleReceiptAction = "RequestReschedule";
    private const string BookingCancellationReceiptAction = "ConfirmBookingCancellation";
    private static readonly ColumnSet ReservationColumns = new(
        ActiveKeyColumn, OriginalKeyColumn, OperationIdColumn, ScheduleIdColumn,
        CandidateIdColumn, ActorIdColumn, ScopeIdColumn, FingerprintColumn,
        SourceColumn, KindColumn, ModeColumn, RoundColumn, TeachingAssistantColumn,
        RoomColumn, StartColumn, EndColumn, ReleasedAtColumn,
        ReleaseReasonColumn, ReleaseCorrelationColumn, ReleaseActorColumn, "versionnumber");
    private static readonly ColumnSet ScheduleColumns = new(
        "os_sr_intv_cand", "os_sr_intv_rnd", "os_sr_intv_ta", "os_sr_intv_loc",
        "os_sr_intv_strt", "os_sr_intv_end", "os_sr_intv_stat", "os_sr_intv_mod",
        "os_sr_intv_idem", "os_sr_intv_bkhsh", "os_sr_intv_bkst", "os_sr_intv_evt",
        "os_sr_intv_xcxat", "os_sr_intv_scop", "os_sr_intv_res", "ownerid", "versionnumber");

    private readonly IOrganizationService service;
    private readonly IPluginExecutionContext context;
    private readonly ReservationStoreSettings settings;
    private readonly Action<IPluginExecutionContext, Guid, Guid, Guid>? workerAuthorization;

    public DataverseReservationStore(
        IOrganizationService service,
        IPluginExecutionContext context,
        ReservationStoreSettings settings,
        Action<IPluginExecutionContext, Guid, Guid, Guid>? workerAuthorization = null)
    {
        this.service = service ?? throw new ArgumentNullException(nameof(service));
        this.context = context ?? throw new ArgumentNullException(nameof(context));
        this.settings = settings ?? throw new ArgumentNullException(nameof(settings));
        this.workerAuthorization = workerAuthorization;
    }

    public ReservationStoreResult Acquire(ReservationRequest request) =>
        AcquireOrVerify(request, false);

    public ReservationStoreResult Verify(ReservationRequest request) =>
        AcquireOrVerify(request, true);

    private ReservationStoreResult AcquireOrVerify(ReservationRequest request, bool requireExisting)
    {
        RequireReady();
        ValidateRequest(request);
        RequireTransaction(request.ActorId, requireExisting ? request.OperationId : Guid.Empty,
            requireExisting ? request.CandidateId : Guid.Empty);

        LockClaims(LockKeys(request.CandidateId, request.Round,
            request.TeachingAssistantId, request.RoomId));
        var schedule = service.Retrieve(ScheduleTable, request.ScheduleId, ScheduleColumns);
        var operationRows = FindByOperation(request.OperationId);
        if (requireExisting && operationRows.Count == 0)
            throw Error("RESERVATION_NOT_FOUND");
        ValidateSchedule(request, schedule, operationRows.Count == 0);
        var claims = BuildClaims(request);

        if (operationRows.Count != 0)
        {
            if (operationRows.Any(IsReleased))
            {
                if (operationRows.All(IsReleased))
                    throw Error("RESERVATION_ALREADY_RELEASED");
                throw Error("RESERVATION_PARTIAL_RELEASE");
            }
            if (operationRows.Count != claims.Count ||
                claims.Any(claim => !operationRows.Any(row => Matches(row, claim, request))))
                throw Error("RESERVATION_REPLAY_CONFLICT");
            return new ReservationStoreResult { Replay = true, ReservationCount = claims.Count };
        }

        foreach (var claim in claims.OrderBy(item => item.Key, StringComparer.Ordinal))
        {
            if (HasConflict(claim, request))
                throw Error("RESERVATION_CONFLICT");
            try
            {
                service.Create(ToEntity(claim, request));
            }
            catch (FaultException<OrganizationServiceFault> error)
                when (error.Detail?.ErrorCode == DataverseDuplicateRecordErrorCode)
            {
                throw Error("RESERVATION_CONFLICT");
            }
        }

        return new ReservationStoreResult { ReservationCount = claims.Count };
    }

    public ReservationStoreResult Release(ReservationReleaseRequest request) =>
        Release(request, null);

    internal Guid ReleasedSchedule(Guid correlation)
    {
        RequireReady();
        if (correlation == Guid.Empty) throw Error("RESERVATION_RELEASE_INVALID");
        var rows = Find(new ConditionExpression(ReleaseCorrelationColumn, ConditionOperator.Equal,
            correlation.ToString("D")), MaximumReservationRows() + 1);
        var id = rows.FirstOrDefault()?.GetAttributeValue<EntityReference>(ScheduleIdColumn)?.Id;
        if (!id.HasValue || id == Guid.Empty || rows.Count != 3 ||
            rows.Any(row => row.GetAttributeValue<EntityReference>(ScheduleIdColumn)?.Id != id))
            throw Error("RESERVATION_RELEASE_BINDING_INVALID");
        return id.Value;
    }

    internal ReservationStoreResult ReleaseManualSchedule(ManualReleaseProof request, bool replay)
    {
        RequireReady();
        if (request == null || request.ScheduleId == Guid.Empty || request.CandidateId == Guid.Empty ||
            request.ActorId == Guid.Empty || request.CorrelationId == Guid.Empty || !IsFingerprint(request.Fingerprint))
            throw Error("RESERVATION_RELEASE_INVALID");
        RequireTransaction(request.ActorId);
        var rows = Find(new ConditionExpression(ScheduleIdColumn, ConditionOperator.Equal,
            request.ScheduleId), MaximumReservationRows() + 1);
        if (rows.Count == 0) throw Error("RESERVATION_NOT_FOUND");
        if (!Guid.TryParseExact(rows[0].GetAttributeValue<string>(OperationIdColumn), "D", out var operationId) ||
            operationId == Guid.Empty || rows.Any(row =>
                row.GetAttributeValue<string>(OperationIdColumn) != operationId.ToString("D")))
            throw Error("RESERVATION_RELEASE_BINDING_INVALID");
        var result = Release(new ReservationReleaseRequest
        {
            OperationId = operationId, ScheduleId = request.ScheduleId,
            CandidateId = request.CandidateId, ActorId = request.ActorId,
            Proof = ReservationReleaseProof.ProvenNoExternalEvent,
            ProofCorrelationId = request.CorrelationId
        }, request);
        if (result.Replay != replay) throw Error("RESERVATION_RELEASE_CONFLICT");
        return result;
    }

    private ReservationStoreResult Release(ReservationReleaseRequest request, ManualReleaseProof? manual)
    {
        RequireReady();
        ValidateReleaseRequest(request);
        RequireTransaction(request.ActorId);

        var rows = FindByOperation(request.OperationId);
        if (rows.Count == 0)
            throw Error("RESERVATION_NOT_FOUND");
        var schedule = service.Retrieve(ScheduleTable, request.ScheduleId, ScheduleColumns);
        ValidateReleaseBinding(request, rows, schedule);
        var expectedKeys = BuildKeysFromSchedule(schedule, request.OperationId,
            settings.Round1OptionValue);
        var lockedKeys = LockKeys(request.CandidateId, Round1,
            schedule.GetAttributeValue<EntityReference>("os_sr_intv_ta").Id,
            ReadRoomId(schedule.GetAttributeValue<EntityReference>("os_sr_intv_loc")))
            .OrderBy(key => key, StringComparer.Ordinal).ToArray();
        LockClaims(lockedKeys);
        rows = FindByOperation(request.OperationId);
        schedule = service.Retrieve(ScheduleTable, request.ScheduleId, ScheduleColumns);
        ValidateReleaseBinding(request, rows, schedule);
        if (manual == null) ValidateReleaseProof(request, schedule);
        else
        {
            var scheduleRows = Find(new ConditionExpression(ScheduleIdColumn, ConditionOperator.Equal,
                request.ScheduleId), MaximumReservationRows() + 1);
            if (rows.Count == 0 || scheduleRows.Count != rows.Count ||
                scheduleRows.Any(row => row.GetAttributeValue<string>(OperationIdColumn) != request.OperationId.ToString("D")))
                throw Error("RESERVATION_RELEASE_BINDING_INVALID");
            ValidateManualProof(request, manual, rows, schedule);
        }
        var currentKeys = BuildKeysFromSchedule(schedule, request.OperationId,
            settings.Round1OptionValue);
        var currentLockKeys = LockKeys(request.CandidateId, Round1,
            schedule.GetAttributeValue<EntityReference>("os_sr_intv_ta").Id,
            ReadRoomId(schedule.GetAttributeValue<EntityReference>("os_sr_intv_loc")))
            .OrderBy(key => key, StringComparer.Ordinal).ToArray();
        if (!expectedKeys.SequenceEqual(currentKeys) ||
            !lockedKeys.SequenceEqual(currentLockKeys, StringComparer.Ordinal))
            throw Error("RESERVATION_SCHEDULE_BINDING_INVALID");
        if (rows.Count != expectedKeys.Count ||
            expectedKeys.Any(key => !rows.Any(row =>
                string.Equals(row.GetAttributeValue<string>(OriginalKeyColumn), key,
                    StringComparison.Ordinal))) ||
            rows.Any(row => !ReleaseRowMatchesSchedule(row, schedule, request.OperationId)))
            throw Error("RESERVATION_INTEGRITY_FAILURE");

        if (rows.All(IsReleased))
        {
            var expectedReason = manual == null ? ReleaseReason(request.Proof) :
                manual.Cancellation ? ManualCancellationReceiptAction : ManualRescheduleReceiptAction;
            if (rows.Any(row =>
                row.GetAttributeValue<string>(ReleaseReasonColumn) != expectedReason ||
                row.GetAttributeValue<string>(ReleaseCorrelationColumn) !=
                    request.ProofCorrelationId.ToString("D") ||
                !IsUtc(row.GetAttributeValue<DateTime?>(ReleasedAtColumn)) ||
                row.GetAttributeValue<string>(ActiveKeyColumn) !=
                    ReleasedKey(request.OperationId, row.GetAttributeValue<string>(OriginalKeyColumn)) ||
                row.GetAttributeValue<EntityReference>(ReleaseActorColumn)?.LogicalName != "systemuser" ||
                row.GetAttributeValue<EntityReference>(ReleaseActorColumn)?.Id != request.ActorId))
                throw Error("RESERVATION_RELEASE_CONFLICT");
            return new ReservationStoreResult { Replay = true, ReservationCount = rows.Count };
        }
        if (rows.Any(IsReleased))
            throw Error("RESERVATION_PARTIAL_RELEASE");
        if (rows.Any(row => row.GetAttributeValue<string>(ActiveKeyColumn) !=
            row.GetAttributeValue<string>(OriginalKeyColumn)))
            throw Error("RESERVATION_INTEGRITY_FAILURE");

        var now = DateTime.UtcNow;
        foreach (var row in rows.OrderBy(
            item => item.GetAttributeValue<string>(OriginalKeyColumn), StringComparer.Ordinal))
        {
            var originalKey = row.GetAttributeValue<string>(OriginalKeyColumn);
            if (string.IsNullOrWhiteSpace(row.RowVersion))
                throw Error("RESERVATION_VERSION_UNAVAILABLE");
            var update = new Entity(ReservationTable, row.Id) { RowVersion = row.RowVersion };
            update[ActiveKeyColumn] = ReleasedKey(request.OperationId, originalKey);
            update[ReleasedAtColumn] = now;
            update[ReleaseReasonColumn] = manual == null ? ReleaseReason(request.Proof) :
                manual.Cancellation ? ManualCancellationReceiptAction : ManualRescheduleReceiptAction;
            update[ReleaseCorrelationColumn] = request.ProofCorrelationId.ToString("D");
            update[ReleaseActorColumn] = new EntityReference("systemuser", request.ActorId);
            service.Execute(new UpdateRequest
            {
                Target = update,
                ConcurrencyBehavior = ConcurrencyBehavior.IfRowVersionMatches
            });
        }

        return new ReservationStoreResult { ReservationCount = rows.Count };
    }

    private void RequireReady()
    {
        var stateValues = new[]
        {
            settings.RequestedStateValue,
            settings.ProviderAttemptStartedStateValue,
            settings.ExternalCreatedStateValue,
            settings.ConfirmedStateValue,
            settings.FailedStateValue,
            settings.IndeterminateStateValue,
            settings.ReconciliationRequiredStateValue
        };
        if (!settings.Enabled || !settings.SchemaApproved || !settings.LockSchemaApproved ||
            settings.AuthorizedWriterId == Guid.Empty ||
            settings.OnlineModeValue <= 0 || settings.OfflineModeValue <= 0 ||
            settings.OnlineModeValue == settings.OfflineModeValue ||
            settings.Round1OptionValue <= 0 ||
            settings.ProposedScheduleStatusValue <= 0 ||
            settings.ActiveScheduleStatusValue <= 0 ||
            settings.CancelledScheduleStatusValue <= 0 ||
            new[]
            {
                settings.ProposedScheduleStatusValue,
                settings.ActiveScheduleStatusValue,
                settings.CancelledScheduleStatusValue,
                settings.WithdrawnScheduleStatusValue
            }.Distinct().Count() != 4 ||
            settings.WithdrawnScheduleStatusValue <= 0 ||
            stateValues.Any(value => value <= 0) ||
            stateValues.Distinct().Count() != stateValues.Length ||
            settings.MaximumIntervalMinutes < BucketMinutes ||
            settings.MaximumIntervalMinutes > 24 * 60 ||
            settings.MaximumIntervalMinutes % BucketMinutes != 0)
            throw Error("RESERVATION_STORE_DISABLED");
    }

    private void RequireTransaction(Guid actorId, Guid operationId = default, Guid candidateId = default)
    {
        if (!context.IsInTransaction ||
            context.UserId != settings.AuthorizedWriterId ||
            context.InitiatingUserId == Guid.Empty)
            throw Error("RESERVATION_TRANSACTION_REQUIRED");
        if (context.InitiatingUserId != actorId)
        {
            if (workerAuthorization == null || operationId == Guid.Empty || candidateId == Guid.Empty)
                throw Error("RESERVATION_TRANSACTION_REQUIRED");
            workerAuthorization(context, actorId, operationId, candidateId);
        }
    }

    private void ValidateRequest(ReservationRequest request)
    {
        if (request == null || request.OperationId == Guid.Empty ||
            request.ScheduleId == Guid.Empty || request.CandidateId == Guid.Empty ||
            request.ActorId == Guid.Empty || request.TeachingAssistantId == Guid.Empty ||
            request.Round != Round1 || request.ExpectedScheduleStatusValue == 0 ||
            request.StartUtc.Kind != DateTimeKind.Utc ||
            request.EndUtc.Kind != DateTimeKind.Utc ||
            request.EndUtc <= request.StartUtc ||
            request.OperationKind == ReservationOperationKind.Booking &&
                (request.StartUtc.Ticks % TimeSpan.FromMinutes(BucketMinutes).Ticks != 0 ||
                 request.EndUtc.Ticks % TimeSpan.FromMinutes(BucketMinutes).Ticks != 0) ||
            (request.EndUtc - request.StartUtc).TotalMinutes >
                (request.OperationKind == ReservationOperationKind.Booking
                    ? settings.MaximumIntervalMinutes : 24 * 60) ||
            request.ExpectedScheduleStatusValue != settings.ProposedScheduleStatusValue &&
                request.ExpectedScheduleStatusValue != settings.ActiveScheduleStatusValue ||
            !IsFingerprint(request.RequestFingerprint) ||
            request.ScopeId == Guid.Empty ||
            request.OperationKind != ReservationOperationKind.Booking &&
                request.OperationKind != ReservationOperationKind.ManualSchedule ||
            request.Mode != ReservationMode.Online && request.Mode != ReservationMode.Offline)
            throw Error("RESERVATION_REQUEST_INVALID");

        if (request.OperationKind == ReservationOperationKind.Booking)
        {
            if (request.Mode == ReservationMode.Online && request.RoomId.HasValue ||
                request.Mode == ReservationMode.Offline &&
                    (!request.RoomId.HasValue || request.RoomId == Guid.Empty))
                throw Error("RESERVATION_RESOURCE_INVALID");
        }
        else if (request.Mode != ReservationMode.Offline ||
            !request.RoomId.HasValue || request.RoomId == Guid.Empty)
        {
            throw Error("RESERVATION_RESOURCE_INVALID");
        }
    }

    private void ValidateSchedule(ReservationRequest request, Entity schedule, bool firstAcquire)
    {
        var candidate = schedule.GetAttributeValue<EntityReference>("os_sr_intv_cand");
        var round = schedule.GetAttributeValue<OptionSetValue>("os_sr_intv_rnd");
        var ta = schedule.GetAttributeValue<EntityReference>("os_sr_intv_ta");
        var room = schedule.GetAttributeValue<EntityReference>("os_sr_intv_loc");
        var owner = schedule.GetAttributeValue<EntityReference>("ownerid");
        var start = schedule.GetAttributeValue<DateTime?>("os_sr_intv_strt");
        var end = schedule.GetAttributeValue<DateTime?>("os_sr_intv_end");
        if (candidate?.LogicalName != CandidateTable || candidate.Id != request.CandidateId ||
            round?.Value != settings.Round1OptionValue ||
            ta?.LogicalName != TeachingAssistantTable || ta.Id != request.TeachingAssistantId ||
            owner?.LogicalName != "systemuser" || owner.Id != request.ActorId ||
            !start.HasValue || start.Value.Kind != DateTimeKind.Utc ||
            !end.HasValue || end.Value.Kind != DateTimeKind.Utc ||
            start.Value != request.StartUtc || end.Value != request.EndUtc)
            throw Error("RESERVATION_SCHEDULE_BINDING_INVALID");

        var roomId = ReadRoomId(room);
        if (roomId != request.RoomId)
            throw Error("RESERVATION_SCHEDULE_BINDING_INVALID");

        var persistedMode = schedule.GetAttributeValue<OptionSetValue>("os_sr_intv_mod")?.Value;
        if (request.OperationKind == ReservationOperationKind.Booking)
        {
            var expectedMode = request.Mode == ReservationMode.Online
                ? settings.OnlineModeValue
                : settings.OfflineModeValue;
            if (schedule.GetAttributeValue<string>("os_sr_intv_idem") != request.OperationId.ToString("D") ||
                schedule.GetAttributeValue<string>("os_sr_intv_bkhsh") != request.RequestFingerprint ||
                persistedMode != expectedMode ||
                ReadScope(schedule.GetAttributeValue<string>("os_sr_intv_scop")) != request.ScopeId)
                throw Error("RESERVATION_SCHEDULE_BINDING_INVALID");

            var state = schedule.GetAttributeValue<OptionSetValue>("os_sr_intv_bkst")?.Value;
            if (firstAcquire && state != settings.RequestedStateValue)
                throw Error("RESERVATION_STATE_INVALID");
        }
        else if (persistedMode.HasValue && persistedMode.Value != settings.OfflineModeValue)
        {
            throw Error("RESERVATION_SCHEDULE_BINDING_INVALID");
        }

        var status = schedule.GetAttributeValue<OptionSetValue>("os_sr_intv_stat")?.Value;
        if (firstAcquire && status != request.ExpectedScheduleStatusValue)
            throw Error("RESERVATION_SCHEDULE_STATUS_CHANGED");
    }

    private List<ReservationClaim> BuildClaims(ReservationRequest request)
    {
        var claims = new List<ReservationClaim>
        {
            new()
            {
                Key = ClaimKey(request.OperationId, "Candidate"),
                Kind = "Candidate"
            }
        };
        AddResourceClaim(claims, request.OperationId, "TA", request.TeachingAssistantId);
        if (request.RoomId.HasValue)
            AddResourceClaim(claims, request.OperationId, "Room", request.RoomId.Value);
        return claims;
    }

    private static void AddResourceClaim(
        ICollection<ReservationClaim> claims, Guid operationId, string kind, Guid resourceId)
    {
        claims.Add(new ReservationClaim
        {
            Key = ClaimKey(operationId, kind), Kind = kind, ResourceId = resourceId
        });
    }

    private Entity ToEntity(ReservationClaim claim, ReservationRequest request)
    {
        var row = new Entity(ReservationTable)
        {
            ["os_sr_bkrs_nm"] = Guid.NewGuid().ToString("D"),
            [ActiveKeyColumn] = claim.Key,
            [OriginalKeyColumn] = claim.Key,
            [OperationIdColumn] = request.OperationId.ToString("D"),
            [ScheduleIdColumn] = new EntityReference(ScheduleTable, request.ScheduleId),
            [CandidateIdColumn] = new EntityReference(CandidateTable, request.CandidateId),
            [ActorIdColumn] = new EntityReference("systemuser", request.ActorId),
            [ScopeIdColumn] = request.ScopeId?.ToString("D"),
            [FingerprintColumn] = request.RequestFingerprint,
            [SourceColumn] = request.OperationKind.ToString(),
            [KindColumn] = claim.Kind,
            [ModeColumn] = request.Mode.ToString(),
            [RoundColumn] = request.Round,
            [StartColumn] = request.StartUtc,
            [EndColumn] = request.EndUtc
        };

        if (claim.Kind == "TA")
            row[TeachingAssistantColumn] =
                new EntityReference(TeachingAssistantTable, claim.ResourceId);
        else if (claim.Kind == "Room")
            row[RoomColumn] = new EntityReference(RoomTable, claim.ResourceId);
        return row;
    }

    private bool Matches(Entity row, ReservationClaim claim, ReservationRequest request)
    {
        Guid? expectedTaId = claim.Kind == "TA" ? claim.ResourceId : null;
        Guid? expectedRoomId = claim.Kind == "Room" ? claim.ResourceId : null;
        return row.GetAttributeValue<string>(ActiveKeyColumn) == claim.Key &&
            row.GetAttributeValue<string>(OriginalKeyColumn) == claim.Key &&
            row.GetAttributeValue<string>(OperationIdColumn) == request.OperationId.ToString("D") &&
            row.GetAttributeValue<EntityReference>(ScheduleIdColumn)?.Id == request.ScheduleId &&
            row.GetAttributeValue<EntityReference>(CandidateIdColumn)?.Id == request.CandidateId &&
            row.GetAttributeValue<EntityReference>(ActorIdColumn)?.Id == request.ActorId &&
            row.GetAttributeValue<string>(ScopeIdColumn) == request.ScopeId?.ToString("D") &&
            row.GetAttributeValue<string>(FingerprintColumn) == request.RequestFingerprint &&
            row.GetAttributeValue<string>(SourceColumn) == request.OperationKind.ToString() &&
            row.GetAttributeValue<string>(KindColumn) == claim.Kind &&
            row.GetAttributeValue<string>(ModeColumn) == request.Mode.ToString() &&
            row.GetAttributeValue<int?>(RoundColumn) == request.Round &&
            row.GetAttributeValue<DateTime?>(StartColumn) == request.StartUtc &&
            row.GetAttributeValue<DateTime?>(EndColumn) == request.EndUtc &&
            row.GetAttributeValue<EntityReference>(TeachingAssistantColumn)?.Id == expectedTaId &&
            row.GetAttributeValue<EntityReference>(RoomColumn)?.Id == expectedRoomId;
    }

    private List<Entity> FindByOperation(Guid operationId) =>
        Find( new ConditionExpression(OperationIdColumn, ConditionOperator.Equal,
            operationId.ToString("D")), MaximumReservationRows() + 1);

    private bool HasConflict(ReservationClaim claim, ReservationRequest request)
    {
        var query = new QueryExpression(ReservationTable) { ColumnSet = new ColumnSet(false), TopCount = 1 };
        query.Criteria.AddCondition(ReleasedAtColumn, ConditionOperator.Null);
        query.Criteria.AddCondition(KindColumn, ConditionOperator.Equal, claim.Kind);
        if (claim.Kind == "Candidate")
        {
            query.Criteria.AddCondition(CandidateIdColumn, ConditionOperator.Equal, request.CandidateId);
            query.Criteria.AddCondition(RoundColumn, ConditionOperator.Equal, request.Round);
        }
        else
        {
            query.Criteria.AddCondition(claim.Kind == "TA" ? TeachingAssistantColumn : RoomColumn,
                ConditionOperator.Equal, claim.ResourceId);
            query.Criteria.AddCondition(StartColumn, ConditionOperator.LessThan, request.EndUtc);
            query.Criteria.AddCondition(EndColumn, ConditionOperator.GreaterThan, request.StartUtc);
        }
        var result = service.RetrieveMultiple(query);
        return result.MoreRecords || result.Entities.Count != 0;
    }

    private void LockClaims(IEnumerable<string> keys)
    {
        foreach (var key in keys.OrderBy(value => value, StringComparer.Ordinal))
        {
            var query = new QueryExpression(LockTable)
            {
                ColumnSet = new ColumnSet(LockKeyColumn, "versionnumber"),
                TopCount = 2
            };
            query.Criteria.AddCondition(LockKeyColumn, ConditionOperator.Equal, key);
            var result = service.RetrieveMultiple(query);
            if (result.MoreRecords || result.Entities.Count != 1 ||
                string.IsNullOrWhiteSpace(result.Entities[0].RowVersion))
                throw Error("RESERVATION_LOCK_UNAVAILABLE");
            var update = new Entity(LockTable, result.Entities[0].Id)
            {
                RowVersion = result.Entities[0].RowVersion
            };
            update[LockTokenColumn] = Guid.NewGuid().ToString("D");
            service.Execute(new UpdateRequest
            {
                Target = update,
                ConcurrencyBehavior = ConcurrencyBehavior.IfRowVersionMatches
            });
        }
    }

    private List<Entity> Find(ConditionExpression condition, int topCount)
    {
        var query = new QueryExpression(ReservationTable)
        {
            ColumnSet = ReservationColumns,
            TopCount = topCount
        };
        query.Criteria.AddCondition(condition);
        var result = service.RetrieveMultiple(query);
        if (result.MoreRecords || result.Entities.Count >= topCount)
            throw Error("RESERVATION_INTEGRITY_FAILURE");
        return result.Entities.ToList();
    }

    private void ValidateReleaseRequest(ReservationReleaseRequest request)
    {
        if (request == null || request.OperationId == Guid.Empty ||
            request.ScheduleId == Guid.Empty || request.CandidateId == Guid.Empty ||
            request.ActorId == Guid.Empty || request.ScopeId == Guid.Empty ||
            request.ProofCorrelationId == Guid.Empty ||
            request.Proof != ReservationReleaseProof.ConfirmedCancellation &&
                request.Proof != ReservationReleaseProof.ProvenNoExternalEvent)
            throw Error("RESERVATION_RELEASE_INVALID");
    }

    private static void ValidateReleaseBinding(
        ReservationReleaseRequest request, IReadOnlyCollection<Entity> rows, Entity schedule)
    {
        var candidate = schedule.GetAttributeValue<EntityReference>("os_sr_intv_cand");
        if (candidate?.LogicalName != CandidateTable || candidate.Id != request.CandidateId ||
            rows.Any(row =>
                row.GetAttributeValue<string>(OperationIdColumn) != request.OperationId.ToString("D") ||
                row.GetAttributeValue<EntityReference>(ScheduleIdColumn)?.LogicalName != ScheduleTable ||
                row.GetAttributeValue<EntityReference>(ScheduleIdColumn)?.Id != request.ScheduleId ||
                row.GetAttributeValue<EntityReference>(CandidateIdColumn)?.LogicalName != CandidateTable ||
                row.GetAttributeValue<EntityReference>(CandidateIdColumn)?.Id != request.CandidateId ||
                row.GetAttributeValue<string>(ScopeIdColumn) != request.ScopeId?.ToString("D") ||
                string.IsNullOrEmpty(row.GetAttributeValue<string>(OriginalKeyColumn))))
            throw Error("RESERVATION_RELEASE_BINDING_INVALID");
    }

    private static bool ReleaseRowMatchesSchedule(Entity row, Entity schedule, Guid operationId)
    {
        var kind = row.GetAttributeValue<string>(KindColumn);
        if (kind != "Candidate" && kind != "TA" && kind != "Room") return false;
        var ta = schedule.GetAttributeValue<EntityReference>("os_sr_intv_ta")?.Id;
        var room = ReadRoomId(schedule.GetAttributeValue<EntityReference>("os_sr_intv_loc"));
        return row.GetAttributeValue<string>(OriginalKeyColumn) == ClaimKey(operationId, kind) &&
            row.GetAttributeValue<int?>(RoundColumn) == Round1 &&
            row.GetAttributeValue<DateTime?>(StartColumn) == schedule.GetAttributeValue<DateTime?>("os_sr_intv_strt") &&
            row.GetAttributeValue<DateTime?>(EndColumn) == schedule.GetAttributeValue<DateTime?>("os_sr_intv_end") &&
            row.GetAttributeValue<EntityReference>(TeachingAssistantColumn)?.Id == (kind == "TA" ? ta : null) &&
            row.GetAttributeValue<EntityReference>(RoomColumn)?.Id == (kind == "Room" ? room : null);
    }

    private void ValidateReleaseProof(ReservationReleaseRequest request, Entity schedule)
    {
        var state = schedule.GetAttributeValue<OptionSetValue>("os_sr_intv_bkst")?.Value;
        var eventId = schedule.GetAttributeValue<string>("os_sr_intv_evt");
        var hasEvent = !string.IsNullOrWhiteSpace(eventId);
        var status = schedule.GetAttributeValue<OptionSetValue>("os_sr_intv_stat")?.Value;

        if (request.Proof == ReservationReleaseProof.ProvenNoExternalEvent)
        {
            var expectedReceiptAction = state == settings.RequestedStateValue
                ? RequestReceiptAction
                : state == settings.FailedStateValue ? OutcomeReceiptAction : "";
            if (hasEvent || status != settings.WithdrawnScheduleStatusValue ||
                string.IsNullOrEmpty(expectedReceiptAction))
                throw Error("RESERVATION_RELEASE_NOT_PROVEN");
            RequireReceipt(request, expectedReceiptAction);
            return;
        }

        var cancellationAction = hasEvent || state.HasValue
            ? BookingCancellationReceiptAction
            : ManualCancellationReceiptAction;
        if (status != settings.CancelledScheduleStatusValue ||
            (hasEvent && !IsUtc(schedule.GetAttributeValue<DateTime?>("os_sr_intv_xcxat"))) ||
            (!hasEvent && state.HasValue &&
                state != settings.RequestedStateValue && state != settings.FailedStateValue))
            throw Error("RESERVATION_CANCELLATION_NOT_CONFIRMED");
        RequireReceipt(request, cancellationAction);
    }

    private void ValidateManualProof(ReservationReleaseRequest release, ManualReleaseProof request,
        IReadOnlyCollection<Entity> rows, Entity schedule)
    {
        var owner = schedule.GetAttributeValue<EntityReference>("ownerid");
        var fingerprint = rows.First().GetAttributeValue<string>(FingerprintColumn);
        if (schedule.Id != request.ScheduleId || request.CandidateId != release.CandidateId ||
            owner?.LogicalName != "systemuser" || owner.Id != request.ActorId ||
            ReadRoomId(schedule.GetAttributeValue<EntityReference>("os_sr_intv_loc")) == null ||
            schedule.GetAttributeValue<OptionSetValue>("os_sr_intv_stat")?.Value !=
                (request.Cancellation ? settings.CancelledScheduleStatusValue : settings.WithdrawnScheduleStatusValue) ||
            schedule.GetAttributeValue<OptionSetValue>("os_sr_intv_res")?.Value != request.ResultPending ||
            schedule.GetAttributeValue<OptionSetValue>("os_sr_intv_bkst") != null ||
            (schedule.GetAttributeValue<OptionSetValue>("os_sr_intv_mod") is OptionSetValue mode && mode.Value != settings.OfflineModeValue) ||
            !string.IsNullOrEmpty(schedule.GetAttributeValue<string>("os_sr_intv_evt")) ||
            schedule.Contains("os_sr_intv_xcxat") ||
            !string.IsNullOrEmpty(schedule.GetAttributeValue<string>("os_sr_intv_idem")) ||
            !string.IsNullOrEmpty(schedule.GetAttributeValue<string>("os_sr_intv_bkhsh")) ||
            !string.IsNullOrEmpty(schedule.GetAttributeValue<string>("os_sr_intv_scop")) ||
            !IsFingerprint(fingerprint) ||
            rows.Any(row => row.GetAttributeValue<string>(SourceColumn) != ReservationOperationKind.ManualSchedule.ToString() ||
                row.GetAttributeValue<string>(ModeColumn) != ReservationMode.Offline.ToString() ||
                row.GetAttributeValue<string>(FingerprintColumn) != fingerprint ||
                row.GetAttributeValue<EntityReference>(ActorIdColumn)?.LogicalName != "systemuser" ||
                row.GetAttributeValue<EntityReference>(ActorIdColumn)?.Id != request.ActorId))
            throw Error("RESERVATION_RELEASE_NOT_PROVEN");
        RequireExactManualReceipt(release.OperationId, "RecordManualRound1Schedule", fingerprint,
            release.CandidateId, request.Waiting, request.Scheduled);
        RequireExactManualReceipt(request.CorrelationId,
            request.Cancellation ? ManualCancellationReceiptAction : ManualRescheduleReceiptAction, request.Fingerprint,
            release.CandidateId, request.Scheduled, request.NeedCall);
    }

    private void RequireExactManualReceipt(Guid correlation, string action, string fingerprint,
        Guid candidateId, int previous, int current)
    {
        var query = new QueryExpression(ReceiptTable)
        {
            ColumnSet = new ColumnSet("os_sr_oprc_cand", "os_sr_oprc_cact", "os_sr_oprc_hash",
                "os_sr_oprc_ver", "os_sr_oprc_prevstat", "os_sr_oprc_newstat", "os_sr_oprc_histref"),
            TopCount = 2
        };
        query.Criteria.AddCondition("os_sr_oprc_corid", ConditionOperator.Equal, correlation.ToString("D"));
        var page = service.RetrieveMultiple(query);
        var receipt = page.Entities.Count == 1 ? page.Entities[0] : null;
        var candidate = receipt?.GetAttributeValue<EntityReference>("os_sr_oprc_cand");
        if (page.MoreRecords || receipt == null || candidate?.LogicalName != CandidateTable ||
            candidate.Id != candidateId || (receipt.GetAttributeValue<string>("os_sr_oprc_cact") != action &&
                !(action == "RecordManualRound1Schedule" &&
                  receipt.GetAttributeValue<string>("os_sr_oprc_cact") == "MarkRound1Scheduled")) ||
            receipt.GetAttributeValue<string>("os_sr_oprc_hash") != fingerprint ||
            receipt.GetAttributeValue<string>("os_sr_oprc_ver") != "1" ||
            receipt.GetAttributeValue<int?>("os_sr_oprc_prevstat") != previous ||
            receipt.GetAttributeValue<int?>("os_sr_oprc_newstat") != current ||
            !Guid.TryParseExact(receipt.GetAttributeValue<string>("os_sr_oprc_histref"), "D", out var history) ||
            history == Guid.Empty)
            throw Error("RESERVATION_RELEASE_PROOF_MISSING");
    }

    private void RequireReceipt(ReservationReleaseRequest request, string expectedAction)
    {
        var query = new QueryExpression(ReceiptTable)
        {
            ColumnSet = new ColumnSet("os_sr_oprc_cand", "os_sr_oprc_cact"),
            TopCount = 2
        };
        query.Criteria.AddCondition("os_sr_oprc_corid", ConditionOperator.Equal,
            request.ProofCorrelationId.ToString("D"));
        var receipts = service.RetrieveMultiple(query).Entities;
        var candidate = receipts.Count == 1
            ? receipts[0].GetAttributeValue<EntityReference>("os_sr_oprc_cand")
            : null;
        if (receipts.Count != 1 ||
            receipts[0].GetAttributeValue<string>("os_sr_oprc_cact") != expectedAction ||
            candidate?.LogicalName != CandidateTable || candidate.Id != request.CandidateId)
            throw Error("RESERVATION_RELEASE_PROOF_MISSING");
    }

    private static bool IsUtc(DateTime? value) =>
        value.HasValue && value.Value.Kind == DateTimeKind.Utc;

    private static List<string> BuildKeysFromSchedule(
        Entity schedule, Guid operationId, int round1OptionValue)
    {
        var candidate = schedule.GetAttributeValue<EntityReference>("os_sr_intv_cand")?.Id ??
            Guid.Empty;
        var round = schedule.GetAttributeValue<OptionSetValue>("os_sr_intv_rnd")?.Value;
        var taReference = schedule.GetAttributeValue<EntityReference>("os_sr_intv_ta");
        var ta = taReference?.Id ?? Guid.Empty;
        var room = ReadRoomId(schedule.GetAttributeValue<EntityReference>("os_sr_intv_loc"));
        var start = schedule.GetAttributeValue<DateTime?>("os_sr_intv_strt");
        var end = schedule.GetAttributeValue<DateTime?>("os_sr_intv_end");
        if (candidate == Guid.Empty || round != round1OptionValue ||
            taReference?.LogicalName != TeachingAssistantTable || ta == Guid.Empty ||
            !start.HasValue || start.Value.Kind != DateTimeKind.Utc ||
            !end.HasValue || end.Value.Kind != DateTimeKind.Utc ||
            end.Value <= start.Value ||
            (end.Value - start.Value).TotalMinutes > 24 * 60)
            throw Error("RESERVATION_SCHEDULE_BINDING_INVALID");

        var keys = new List<string> { ClaimKey(operationId, "Candidate"), ClaimKey(operationId, "TA") };
        if (room.HasValue)
            keys.Add(ClaimKey(operationId, "Room"));
        return keys;
    }

    private static IEnumerable<string> LockKeys(Guid candidateId, int round, Guid ta, Guid? room)
    {
        var keys = new List<string> { CandidateRoundKey(candidateId, round), $"TA-{ta:D}" };
        if (room.HasValue) keys.Add($"ROOM-{room.Value:D}");
        return keys;
    }

    private static Guid? ReadRoomId(EntityReference? room)
    {
        if (room == null) return null;
        if (room.LogicalName != RoomTable || room.Id == Guid.Empty)
            throw Error("RESERVATION_RESOURCE_INVALID");
        return room.Id;
    }

    private static Guid? ReadScope(string? value)
    {
        if (string.IsNullOrEmpty(value)) return null;
        if (!Guid.TryParseExact(value, "D", out var scope) || scope == Guid.Empty)
            throw Error("RESERVATION_SCOPE_INVALID");
        return scope;
    }

    private int MaximumReservationRows() => 3;

    private static bool IsFingerprint(string value) =>
        !string.IsNullOrEmpty(value) && value.Length == 64 && value.All(Uri.IsHexDigit);

    private static string CandidateRoundKey(Guid candidateId, int round) =>
        $"CAND-{candidateId:D}-R{round.ToString("D2", CultureInfo.InvariantCulture)}";

    private static string ClaimKey(Guid operationId, string kind) =>
        $"OP-{operationId:D}-{kind.ToUpperInvariant()}";

    private static string ReleasedKey(Guid operationId, string originalKey) =>
        $"REL-{operationId:D}-{originalKey}";

    private static bool IsReleased(Entity row) =>
        row.Contains(ReleasedAtColumn);

    private static string ReleaseReason(ReservationReleaseProof proof) =>
        proof == ReservationReleaseProof.ConfirmedCancellation
            ? "ConfirmedCancellation"
            : "ProvenNoExternalEvent";

    private static ReservationStoreException Error(string code) => new(code);

    private sealed class ReservationClaim
    {
        public string Key { get; set; } = "";
        public string Kind { get; set; } = "";
        public Guid ResourceId { get; set; }
    }
}
