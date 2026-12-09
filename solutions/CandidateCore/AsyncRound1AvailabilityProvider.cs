using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;
using System.Web.Script.Serialization;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Query;

namespace os_sr_cact
{
    internal enum AsyncAvailabilityState
    {
        Pending,
        Ready,
        Failed,
        Expired
    }

    internal sealed class AsyncAvailabilityResponse
    {
        private AsyncAvailabilityResponse(AsyncAvailabilityState state, Round1Selection selection,
            Guid queryId, string? errorCode, Round1AvailabilityResult? result)
        {
            State = state;
            Selection = selection;
            QueryId = queryId;
            ErrorCode = errorCode;
            Result = result;
        }

        public AsyncAvailabilityState State { get; }
        public Round1Selection Selection { get; }
        public Guid QueryId { get; }
        public string? ErrorCode { get; }
        public Round1AvailabilityResult? Result { get; }

        public static AsyncAvailabilityResponse Pending(Round1Selection selection) =>
            new AsyncAvailabilityResponse(AsyncAvailabilityState.Pending, selection,
                selection.Correlation, null, null);

        public static AsyncAvailabilityResponse Ready(Round1Selection selection,
            Round1AvailabilityResult result) =>
            new AsyncAvailabilityResponse(AsyncAvailabilityState.Ready, selection,
                selection.Correlation, null, result);

        public static AsyncAvailabilityResponse Failed(Round1Selection selection, string errorCode) =>
            new AsyncAvailabilityResponse(AsyncAvailabilityState.Failed, selection,
                selection.Correlation, errorCode, null);

        public static AsyncAvailabilityResponse Expired(Round1Selection selection) =>
            new AsyncAvailabilityResponse(AsyncAvailabilityState.Expired, selection,
                selection.Correlation, "AVAILABILITY_EVIDENCE_STALE", null);

        public string ToJson()
        {
            if (Result != null)
                return Result.ToJson();
            var builder = new StringBuilder("{\"schemaVersion\":2,\"state\":\"")
                .Append(State.ToString()).Append("\",\"candidateId\":\"")
                .Append(Selection.Candidate.ToString("D")).Append("\",\"actorId\":\"")
                .Append(Selection.Actor.ToString("D")).Append("\",\"roomId\":\"")
                .Append(Selection.Room.ToString("D")).Append("\",\"taId\":\"")
                .Append(Selection.Ta.ToString("D")).Append("\",\"date\":\"")
                .Append(Selection.Date.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture))
                .Append("\",\"interviewType\":\"")
                .Append(Selection.Mode == Round1InterviewMode.Online ? "Online" : "Offline")
                .Append("\",\"timeZone\":\"").Append(Round1Availability.TimeZoneId)
                .Append("\",\"requestedCalendars\":[{\"role\":\"TA\",\"referenceId\":\"")
                .Append(Selection.Ta.ToString("D")).Append("\"}");
            if (Selection.Mode == Round1InterviewMode.Offline)
                builder.Append(",{\"role\":\"Room\",\"referenceId\":\"")
                    .Append(Selection.Room.ToString("D")).Append("\"}");
            builder.Append("],\"coverageStatus\":\"Unknown\",\"providerStatus\":\"")
                .Append(State.ToString())
                .Append("\",\"correlationId\":\"").Append(QueryId.ToString("D"))
                .Append("\",\"queryId\":\"").Append(QueryId.ToString("D"))
                .Append("\",\"windows\":[],\"calendars\":[]");
            if (ErrorCode != null)
                builder.Append(",\"errorCode\":\"").Append(ErrorCode).Append('"');
            return builder.Append('}').ToString();
        }
    }

    internal sealed class AsyncRound1AvailabilityProvider : IRound1AvailabilityProvider
    {
        private const string QueryTable = "os_sr_avq";
        private const int Pending = 100000000;
        private const int Available = 100000001;
        private const int NoSlots = 100000002;
        private const int Failed = 100000003;
        private const int Online = 100000000;
        private const int Onsite = 100000001;
        private const int MeetingMinutes = 30;
        private static readonly ColumnSet QueryColumns = new ColumnSet(
            "ownerid", "createdby", "createdonbehalfby", "createdon", "modifiedby",
            "modifiedon", "modifiedonbehalfby", "versionnumber",
            "os_sr_avq_corr", "os_sr_avq_ta", "os_sr_avq_loc", "os_sr_avq_mod",
            "os_sr_avq_strt", "os_sr_avq_end", "os_sr_avq_dur", "os_sr_avq_stat",
            "os_sr_avq_err", "os_sr_avq_rsn", "os_sr_avq_slts", "os_sr_avq_qat", "os_sr_avq_exp",
            "os_sr_avq_dead");
        private readonly IOrganizationService service;
        private readonly Guid actor;
        private readonly AvailabilityProviderControl providerControl;
        private readonly bool allowSyntheticRequests;

        public AsyncRound1AvailabilityProvider(IOrganizationService service, Guid actor)
            : this(service, actor, AvailabilityProviderControl.Disabled, false) { }

        internal AsyncRound1AvailabilityProvider(IOrganizationService service, Guid actor,
            AvailabilityProviderControl providerControl, bool allowSyntheticRequests = false)
        {
            this.service = service ?? throw new ArgumentNullException(nameof(service));
            if (actor == Guid.Empty) throw new OperationError("INVALID_ACTOR");
            this.actor = actor;
            this.providerControl = providerControl ?? throw new ArgumentNullException(nameof(providerControl));
            this.allowSyntheticRequests = allowSyntheticRequests;
        }

        // Read-only AVQ evidence does not authorize schedule mutations.
        public bool IsOperational => providerControl.IsOperational;

        public AsyncAvailabilityResponse StartOrRead(Round1Selection selection, DateTime nowUtc)
        {
            if (selection == null || selection.Actor != actor || nowUtc.Kind != DateTimeKind.Utc)
                throw new OperationError("AVAILABILITY_REQUEST_INVALID");
            if (!IsOperational && !allowSyntheticRequests)
                return AsyncAvailabilityResponse.Failed(selection, "AVAILABILITY_PROVIDER_UNAVAILABLE");
            var row = Find(selection.Correlation);
            if (row == null)
            {
                var request = CreateRequest(selection);
                var createdId = service.Create(request);
                if (createdId != selection.Correlation)
                    throw new OperationError("AVAILABILITY_REQUEST_INVALID");
                return AsyncAvailabilityResponse.Pending(selection);
            }

            ValidateRequest(row, selection);
            var deadline = ReadUtc(row, "os_sr_avq_dead");
            if (nowUtc >= deadline) return AsyncAvailabilityResponse.Expired(selection);

            var status = row.GetAttributeValue<OptionSetValue>("os_sr_avq_stat")?.Value
                ?? throw new OperationError("AVAILABILITY_RESULT_INVALID");
            if (status == Pending) return AsyncAvailabilityResponse.Pending(selection);
            if (status == Failed)
            {
                var error = row.GetAttributeValue<string>("os_sr_avq_err");
                return AsyncAvailabilityResponse.Failed(selection, IsSafeError(error)
                    ? error! : "AVAILABILITY_PROVIDER_UNAVAILABLE");
            }
            if (status != Available && status != NoSlots)
                throw new OperationError("AVAILABILITY_RESULT_INVALID");

            var queriedAt = ReadUtc(row, "os_sr_avq_qat");
            var expiresAt = ReadUtc(row, "os_sr_avq_exp");
            if (queriedAt < ReadUtc(row, "createdon") || queriedAt > nowUtc ||
                expiresAt <= nowUtc || expiresAt <= queriedAt ||
                nowUtc - queriedAt > Round1Availability.MaximumEvidenceAge ||
                expiresAt - queriedAt > Round1Availability.MaximumEvidenceAge)
                return AsyncAvailabilityResponse.Expired(selection);

            if (!TrustedResultHandoffVerified(row, actor, providerControl.ResultWriterUserId, nowUtc))
                return AsyncAvailabilityResponse.Failed(selection, "AVAILABILITY_RESULT_UNTRUSTED");
            var evidence = ParseEvidence(row.GetAttributeValue<string>("os_sr_avq_slts"),
                selection, row.Id, queriedAt, expiresAt);
            var result = Round1Availability.Calculate(selection, evidence, nowUtc);
            if ((status == Available) != (result.Slots.Count > 0))
                throw new OperationError("AVAILABILITY_RESULT_INVALID");
            return AsyncAvailabilityResponse.Ready(selection,
                result);
        }

        public Round1ProviderEvidence Query(Round1Selection selection, DateTime nowUtc)
        {
            if (!IsOperational)
                throw new OperationError("AVAILABILITY_PROVIDER_UNAVAILABLE");
            var row = Find(selection.Correlation);
            if (row == null)
                throw new OperationError("AVAILABILITY_EVIDENCE_INCOMPLETE");
            ValidateRequest(row, selection);
            var deadline = ReadUtc(row, "os_sr_avq_dead");
            var queriedAt = ReadUtc(row, "os_sr_avq_qat");
            var expiresAt = ReadUtc(row, "os_sr_avq_exp");
            if (nowUtc >= deadline || queriedAt < ReadUtc(row, "createdon") ||
                queriedAt > nowUtc || expiresAt <= nowUtc || expiresAt <= queriedAt ||
                nowUtc - queriedAt > Round1Availability.MaximumEvidenceAge ||
                expiresAt - queriedAt > Round1Availability.MaximumEvidenceAge)
                throw new OperationError("AVAILABILITY_EVIDENCE_STALE");
            if (row.GetAttributeValue<OptionSetValue>("os_sr_avq_stat")?.Value != Available)
                throw new OperationError("AVAILABILITY_SLOT_UNAVAILABLE");
            if (!TrustedResultHandoffVerified(row, actor, providerControl.ResultWriterUserId, nowUtc))
                throw new OperationError("AVAILABILITY_RESULT_UNTRUSTED");
            return ParseEvidence(row.GetAttributeValue<string>("os_sr_avq_slts"),
                selection, row.Id, queriedAt, expiresAt);
        }

        private Entity? Find(Guid queryId)
        {
            var query = new QueryExpression(QueryTable)
            {
                ColumnSet = QueryColumns,
                TopCount = 2
            };
            query.Criteria.AddCondition("os_sr_avqid", ConditionOperator.Equal, queryId);
            var rows = service.RetrieveMultiple(query).Entities;
            if (rows.Count > 1) throw new OperationError("AVAILABILITY_RESULT_INVALID");
            return rows.SingleOrDefault();
        }

        private static Entity CreateRequest(Round1Selection selection)
        {
            var request = new Entity(QueryTable, selection.Correlation)
            {
                ["os_sr_avq_corr"] = selection.Correlation.ToString("D"),
                ["os_sr_avq_ta"] = new EntityReference("os_sr_ta", selection.Ta),
                ["os_sr_avq_mod"] = new OptionSetValue(
                    selection.Mode == Round1InterviewMode.Online ? Online : Onsite),
                ["os_sr_avq_strt"] = ToUtc(selection.Date.Add(selection.Opens)),
                ["os_sr_avq_end"] = ToUtc(selection.Date.Add(selection.Closes)),
                ["os_sr_avq_dur"] = MeetingMinutes
            };
            if (selection.Mode == Round1InterviewMode.Offline)
                request["os_sr_avq_loc"] = new EntityReference("os_sr_loc", selection.Room);
            return request;
        }

        private void ValidateRequest(Entity row, Round1Selection selection)
        {
            if (row.LogicalName != QueryTable || row.Id != selection.Correlation ||
                row.GetAttributeValue<string>("os_sr_avq_corr") != selection.Correlation.ToString("D") ||
                !OwnedBy(row, "ownerid", actor) || !OwnedBy(row, "createdby", actor) ||
                row.GetAttributeValue<EntityReference>("createdonbehalfby") != null ||
                row.GetAttributeValue<EntityReference>("os_sr_avq_ta")?.Id != selection.Ta ||
                (selection.Mode == Round1InterviewMode.Offline &&
                    row.GetAttributeValue<EntityReference>("os_sr_avq_loc")?.Id != selection.Room) ||
                (selection.Mode == Round1InterviewMode.Online &&
                    row.GetAttributeValue<EntityReference>("os_sr_avq_loc") != null) ||
                row.GetAttributeValue<OptionSetValue>("os_sr_avq_mod")?.Value !=
                    (selection.Mode == Round1InterviewMode.Online ? Online : Onsite) ||
                ReadUtc(row, "os_sr_avq_strt") != ToUtc(selection.Date.Add(selection.Opens)) ||
                ReadUtc(row, "os_sr_avq_end") != ToUtc(selection.Date.Add(selection.Closes)) ||
                row.GetAttributeValue<int?>("os_sr_avq_dur") != MeetingMinutes)
                throw new OperationError("AVAILABILITY_EVIDENCE_MISMATCH");
        }

        private static Round1ProviderEvidence ParseEvidence(string? json, Round1Selection selection,
            Guid evidenceId, DateTime observedAt, DateTime expiresAt)
        {
            if (string.IsNullOrEmpty(json) || json!.Length > 32768)
                throw new OperationError("AVAILABILITY_RESULT_INVALID");
            try
            {
                var serializer = new JavaScriptSerializer { MaxJsonLength = 32768, RecursionLimit = 16 };
                var root = Object(serializer.DeserializeObject(json));
                ExactKeys(root, "schemaVersion", "windows", "calendars");
                if (Integer(root["schemaVersion"]) != 2)
                    throw new OperationError("AVAILABILITY_RESULT_INVALID");
                var windows = Array(root["windows"]).Select(item =>
                {
                    var fields = Object(item);
                    ExactKeys(fields, "startUtc", "endUtc");
                    return new Round1Slot(Timestamp(fields["startUtc"]), Timestamp(fields["endUtc"]),
                        selection.Correlation);
                }).ToArray();
                var calendarValues = Array(root["calendars"]);
                var expectedRoles = selection.Mode == Round1InterviewMode.Online
                    ? new[] { "TA" } : new[] { "TA", "Room" };
                if (calendarValues.Count != expectedRoles.Length)
                    throw new OperationError("AVAILABILITY_RESULT_INVALID");
                var resources = calendarValues.Select((value, index) =>
                {
                    var calendar = Object(value);
                    ExactKeys(calendar, "role", "intervals");
                    if (Text(calendar["role"]) != expectedRoles[index])
                        throw new OperationError("AVAILABILITY_RESULT_INVALID");
                    var intervals = Array(calendar["intervals"]).Select(intervalValue =>
                    {
                        var interval = Object(intervalValue);
                        ExactKeys(interval, "startUtc", "endUtc", "state");
                        return new Round1ProviderInterval(
                            new DateTimeOffset(Timestamp(interval["startUtc"])),
                            new DateTimeOffset(Timestamp(interval["endUtc"])),
                            State(Text(interval["state"])));
                    }).ToArray();
                    var id = index == 0 ? selection.Ta : selection.Room;
                    return new Round1ResourceEvidence(id, selection.Correlation,
                        new DateTimeOffset(observedAt), new DateTimeOffset(expiresAt),
                        new DateTimeOffset(ToUtc(selection.Date.Add(selection.Opens))),
                        new DateTimeOffset(ToUtc(selection.Date.Add(selection.Closes))),
                        true, intervals);
                }).ToArray();
                if (windows.Any(window => window.EndUtc <= window.StartUtc ||
                    window.StartUtc < ToUtc(selection.Date.Add(selection.Opens)) ||
                    window.EndUtc > ToUtc(selection.Date.Add(selection.Closes))) ||
                    windows.Zip(windows.Skip(1), (left, right) => left.EndUtc >= right.StartUtc)
                        .Any(overlap => overlap))
                    throw new OperationError("AVAILABILITY_RESULT_INVALID");
                return new Round1ProviderEvidence(selection, evidenceId,
                    selection.Mode == Round1InterviewMode.Offline ? resources[1] : null,
                    resources[0], Round1CoverageStatus.Complete, Round1ProviderStatus.VerifiedFreeBusy,
                    windows.Select(window => window.StartUtc), windows);
            }
            catch (OperationError) { throw; }
            catch (Exception error) when (error is ArgumentException || error is InvalidOperationException ||
                error is FormatException || error is NullReferenceException || error is InvalidCastException)
            {
                throw new OperationError("AVAILABILITY_RESULT_INVALID");
            }
        }

        private static Dictionary<string, object?> Object(object? value)
        {
            if (!(value is System.Collections.IDictionary dictionary))
                throw new OperationError("AVAILABILITY_RESULT_INVALID");
            var result = new Dictionary<string, object?>(StringComparer.Ordinal);
            foreach (System.Collections.DictionaryEntry entry in dictionary)
            {
                if (!(entry.Key is string key) || result.ContainsKey(key))
                    throw new OperationError("AVAILABILITY_RESULT_INVALID");
                result.Add(key, entry.Value);
            }
            return result;
        }

        private static IReadOnlyList<object?> Array(object? value) =>
            value is System.Collections.IList list ? list.Cast<object?>().ToArray() :
                throw new OperationError("AVAILABILITY_RESULT_INVALID");

        private static void ExactKeys(Dictionary<string, object?> fields, params string[] keys)
        {
            if (fields.Count != keys.Length || keys.Any(key => !fields.ContainsKey(key)))
                throw new OperationError("AVAILABILITY_RESULT_INVALID");
        }

        private static int Integer(object? value) =>
            value is int integer ? integer : throw new OperationError("AVAILABILITY_RESULT_INVALID");

        private static string Text(object? value) =>
            value as string ?? throw new OperationError("AVAILABILITY_RESULT_INVALID");

        private static DateTime Timestamp(object? value)
        {
            if (!DateTime.TryParseExact(Text(value), "yyyy-MM-dd'T'HH:mm:ss.fffffff'Z'",
                CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal |
                DateTimeStyles.AdjustToUniversal, out var parsed))
                throw new OperationError("AVAILABILITY_RESULT_INVALID");
            return DateTime.SpecifyKind(parsed, DateTimeKind.Utc);
        }

        private static Round1BusyState State(string value) => value switch
        {
            "Free" => Round1BusyState.Free,
            "Busy" => Round1BusyState.Busy,
            "Tentative" => Round1BusyState.Tentative,
            "OutOfOffice" => Round1BusyState.OutOfOffice,
            "WorkingElsewhere" => Round1BusyState.WorkingElsewhere,
            "Unknown" => Round1BusyState.Unknown,
            _ => throw new OperationError("AVAILABILITY_RESULT_INVALID")
        };

        private static DateTime ReadUtc(Entity row, string name)
        {
            if (!row.Attributes.TryGetValue(name, out var value) ||
                !(value is DateTime time) || time.Kind != DateTimeKind.Utc)
                throw new OperationError("AVAILABILITY_RESULT_INVALID");
            return time;
        }

        private static bool OwnedBy(Entity row, string name, Guid actor)
        {
            var owner = row.GetAttributeValue<EntityReference>(name);
            return owner != null && owner.LogicalName == "systemuser" && owner.Id == actor;
        }

        private static bool IsSafeError(string? value) =>
            value != null && value.Length > 0 && value.Length <= 40 &&
            value.All(character => character >= 'A' && character <= 'Z' ||
                character >= '0' && character <= '9' || character == '_');

        internal static bool TrustedResultHandoffVerified(Entity row, Guid requester, Guid expectedResultWriter,
            DateTime nowUtc)
        {
            if (row.LogicalName != QueryTable || requester == Guid.Empty ||
                expectedResultWriter == Guid.Empty || nowUtc.Kind != DateTimeKind.Utc)
                return false;
            var status = row.GetAttributeValue<OptionSetValue>("os_sr_avq_stat")?.Value;
            var owner = row.GetAttributeValue<EntityReference>("ownerid");
            var creator = row.GetAttributeValue<EntityReference>("createdby");
            var writer = row.GetAttributeValue<EntityReference>("modifiedby");
            var createdAt = row.GetAttributeValue<DateTime>("createdon");
            var modifiedAt = row.GetAttributeValue<DateTime>("modifiedon");
            var queriedAt = row.GetAttributeValue<DateTime>("os_sr_avq_qat");
            return (status == Available || status == NoSlots) &&
                owner != null && owner.LogicalName == "systemuser" && owner.Id == requester &&
                creator != null && creator.LogicalName == "systemuser" && creator.Id == requester &&
                writer != null && writer.LogicalName == "systemuser" &&
                writer.Id == expectedResultWriter && writer.Id != requester &&
                row.GetAttributeValue<EntityReference>("createdonbehalfby") == null &&
                row.GetAttributeValue<EntityReference>("modifiedonbehalfby") == null &&
                createdAt.Kind == DateTimeKind.Utc && queriedAt.Kind == DateTimeKind.Utc &&
                modifiedAt.Kind == DateTimeKind.Utc && createdAt <= queriedAt &&
                queriedAt <= modifiedAt && modifiedAt <= nowUtc &&
                row.GetAttributeValue<long?>("versionnumber").GetValueOrDefault() > 0;
        }

        private static DateTime ToUtc(DateTime local) =>
            TimeZoneInfo.ConvertTimeToUtc(local, TimeZoneInfo.FindSystemTimeZoneById(Round1Availability.TimeZoneId));
    }
}
