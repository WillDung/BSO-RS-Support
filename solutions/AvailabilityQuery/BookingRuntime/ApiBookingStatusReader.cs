using System;
using System.Linq;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Query;

namespace os_sr_avqg.BookingRuntime
{
    internal sealed class DataverseBookingApiStatusReader : IBookingOperationStatusReader
    {
        private readonly IOrganizationService service;
        private readonly IOrganizationService callerService;
        private readonly BookingApiSettings settings;
        private static readonly string[] Columns = {
            "os_sr_intv_cand", "os_sr_intv_idem", "os_sr_intv_bkst", "os_sr_intv_cvrv",
            "os_sr_intv_evt", "os_sr_intv_err", "os_sr_intv_mod", "os_sr_intv_scop",
            "os_sr_intv_strt", "os_sr_intv_end", "os_sr_intv_stat", "ownerid"
        };

        internal DataverseBookingApiStatusReader(IOrganizationService service,
            IOrganizationService callerService, BookingApiSettings settings) =>
            (this.service, this.callerService, this.settings) = (service, callerService, settings);

        public CandidateBookingOperationStatus? FindActiveOperation(
            AuthenticatedBookingCaller caller, Guid candidateId, Guid scopeId)
        {
            var query = NewQuery();
            query.Criteria.AddCondition("os_sr_intv_cand", ConditionOperator.Equal, candidateId);
            query.Criteria.AddCondition("os_sr_intv_bkst", ConditionOperator.In, new object[] {
                settings.StateValues["Requested"], settings.StateValues["ProviderAttemptStarted"],
                settings.StateValues["ExternalCreated"], settings.StateValues["Indeterminate"],
                settings.StateValues["ReconciliationRequired"]
            });
            return ReadSingle(query, caller, candidateId, scopeId, null, true);
        }

        public CandidateBookingOperationStatus? ReadOperation(
            AuthenticatedBookingCaller caller, Guid candidateId, Guid operationId, Guid scopeId)
        {
            var query = NewQuery();
            query.Criteria.AddCondition("os_sr_intv_idem", ConditionOperator.Equal,
                operationId.ToString("D"));
            if (operationId == Guid.Empty)
                throw new CandidateBookingContractException("BOOKING_PERSISTENCE_MISMATCH");
            return ReadSingle(query, caller, candidateId, scopeId, operationId, false);
        }

        private static QueryExpression NewQuery() => new QueryExpression("os_sr_intv")
        {
            ColumnSet = new ColumnSet(Columns),
            TopCount = 2
        };

        private CandidateBookingOperationStatus? ReadSingle(QueryExpression query,
            AuthenticatedBookingCaller caller, Guid candidateId, Guid scopeId,
            Guid? expectedOperation, bool activeOnly)
        {
            if (caller == null || caller.ActorId != settings.ActorId ||
                candidateId == Guid.Empty || scopeId == Guid.Empty)
                throw new CandidateBookingContractException("BOOKING_PERSISTENCE_MISMATCH");
            var result = service.RetrieveMultiple(query);
            var rows = result.Entities;
            if (result.MoreRecords)
                throw new CandidateBookingContractException("BOOKING_PERSISTENCE_MISMATCH");
            if (rows.Count == 0) return null;
            if (rows.Count != 1)
                throw new CandidateBookingContractException("BOOKING_PERSISTENCE_MISMATCH");
            var row = rows[0];
            var actor = row.GetAttributeValue<EntityReference>("ownerid");
            var candidate = row.GetAttributeValue<EntityReference>("os_sr_intv_cand");
            if (actor?.LogicalName != "systemuser" || actor.Id != caller.ActorId ||
                candidate?.LogicalName != "os_sr_cand" || candidate.Id != candidateId ||
                !Guid.TryParseExact(row.GetAttributeValue<string>("os_sr_intv_scop"), "D", out var scope) ||
                scope != scopeId ||
                !Guid.TryParseExact(row.GetAttributeValue<string>("os_sr_intv_idem"), "D", out var operation) ||
                operation == Guid.Empty || (expectedOperation.HasValue && operation != expectedOperation.Value))
                throw new CandidateBookingContractException("BOOKING_PERSISTENCE_MISMATCH");
            var stateValue = row.GetAttributeValue<OptionSetValue>("os_sr_intv_bkst")?.Value;
            var modeValue = row.GetAttributeValue<OptionSetValue>("os_sr_intv_mod")?.Value;
            var state = settings.StateValues.SingleOrDefault(pair => pair.Value == stateValue).Key;
            if (activeOnly && state != "Requested" && state != "ProviderAttemptStarted" &&
                state != "ExternalCreated" && state != "Indeterminate" && state != "ReconciliationRequired")
                throw new CandidateBookingContractException("BOOKING_PERSISTENCE_MISMATCH");
            var mode = modeValue == settings.OnlineModeValue ? InterviewMode.Online :
                modeValue == settings.OnsiteModeValue ? InterviewMode.Onsite :
                throw new CandidateBookingContractException("BOOKING_PERSISTENCE_MISMATCH");
            var version = row.GetAttributeValue<string>("os_sr_intv_cvrv");
            var start = Utc(row.GetAttributeValue<DateTime?>("os_sr_intv_strt"));
            var end = Utc(row.GetAttributeValue<DateTime?>("os_sr_intv_end"));
            var eventId = row.GetAttributeValue<string>("os_sr_intv_evt");
            if (state == null || string.IsNullOrWhiteSpace(version) || !start.HasValue ||
                !end.HasValue || end <= start)
                throw new CandidateBookingContractException("BOOKING_PERSISTENCE_MISMATCH");
            var confirmed = state == "Confirmed";
            if (confirmed)
            {
                var current = callerService.Retrieve("os_sr_cand", candidateId,
                    new ColumnSet("os_sr_cand_stat"));
                if (current?.GetAttributeValue<OptionSetValue>("os_sr_cand_stat")?.Value != settings.ScheduledStatus ||
                    row.GetAttributeValue<OptionSetValue>("os_sr_intv_stat")?.Value != settings.ActiveScheduleStatus ||
                    string.IsNullOrWhiteSpace(eventId))
                    throw new CandidateBookingContractException("BOOKING_PERSISTENCE_MISMATCH");
            }
            var code = row.GetAttributeValue<string>("os_sr_intv_err");
            if (code != null && (code.Length > 80 ||
                code.Any(c => !(c >= 'A' && c <= 'Z') && !(c >= '0' && c <= '9') && c != '_')))
                code = null;
            var publicState = state == "Requested" || state == "ProviderAttemptStarted" ||
                state == "ExternalCreated" ? "Pending" : state;
            return new CandidateBookingOperationStatus(actor.Id, scope, candidateId, operation,
                version, mode, publicState, confirmed, eventId, start, end, code);
        }

        private static DateTime? Utc(DateTime? value)
        {
            if (!value.HasValue) return null;
            return value.Value.Kind == DateTimeKind.Unspecified
                ? DateTime.SpecifyKind(value.Value, DateTimeKind.Utc)
                : value.Value.ToUniversalTime();
        }
    }
}
