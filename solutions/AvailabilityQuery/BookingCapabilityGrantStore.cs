using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Security.Cryptography;
using System.ServiceModel;
using System.Text;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Messages;
using Microsoft.Xrm.Sdk.Query;

namespace os_sr_avqg
{
    public interface IBookingCapabilityGrantStore
    {
        string Issue(AuthenticatedBookingCaller caller, CandidateBookingAuthorization authorization,
            DateTime expiresAtUtc, DateTime nowUtc);

        bool TryConsume(string token, AuthenticatedBookingCaller caller,
            CandidateBookingAuthorization authorization, InterviewMode mode, int durationMinutes,
            Guid operationId, DateTime nowUtc);

        void Revoke(string token, AuthenticatedBookingCaller caller,
            CandidateBookingAuthorization authorization);
    }

    public sealed class BookingCapabilityGrantStoreSettings
    {
        public bool Enabled { get; set; }
        public bool SchemaApproved { get; set; }
        public bool UniqueCandidateKeyConfigured { get; set; }
        public bool ApiIdentityBound { get; set; }
        public Guid AuthorizedWriterId { get; set; }
        public int MaximumOutstandingPerCandidate { get; set; } = 1;
    }

    public sealed class DataverseBookingCapabilityGrantStore : IBookingCapabilityGrantStore
    {
        private const string Table = "os_sr_bkgr";
        private const string TokenHashColumn = "os_sr_bkgr_hash";
        private const string CandidateColumn = "os_sr_bkgr_cand";
        private const string ActorColumn = "os_sr_bkgr_actor";
        private const string ScopeColumn = "os_sr_bkgr_scop";
        private const string CandidateVersionColumn = "os_sr_bkgr_cvrv";
        private const string ModesColumn = "os_sr_bkgr_mods";
        private const string DurationsColumn = "os_sr_bkgr_durs";
        private const string ExpiresColumn = "os_sr_bkgr_expat";
        private const string RevokedColumn = "os_sr_bkgr_revok";
        private const string OperationColumn = "os_sr_bkgr_opid";

        private readonly IOrganizationService service;
        private readonly IPluginExecutionContext context;
        private readonly BookingCapabilityGrantStoreSettings settings;

        public DataverseBookingCapabilityGrantStore(IOrganizationService service,
            IPluginExecutionContext context, BookingCapabilityGrantStoreSettings settings)
        {
            this.service = service ?? throw new ArgumentNullException(nameof(service));
            this.context = context ?? throw new ArgumentNullException(nameof(context));
            this.settings = settings ?? throw new ArgumentNullException(nameof(settings));
        }

        public string Issue(AuthenticatedBookingCaller caller,
            CandidateBookingAuthorization authorization, DateTime expiresAtUtc, DateTime nowUtc)
        {
            RequireReady(caller);
            ValidateAuthorization(caller, authorization);
            if (nowUtc.Kind != DateTimeKind.Utc || expiresAtUtc.Kind != DateTimeKind.Utc ||
                expiresAtUtc <= nowUtc || expiresAtUtc > nowUtc.AddSeconds(120))
                throw new CandidateBookingContractException("BOOKING_CAPABILITY_EXPIRY_INVALID");

            var existingGrantQuery = new QueryExpression(Table)
            {
                ColumnSet = new ColumnSet("versionnumber"),
                TopCount = 2
            };
            existingGrantQuery.Criteria.AddCondition(CandidateColumn, ConditionOperator.Equal,
                authorization.CandidateId);
            var existingGrants = service.RetrieveMultiple(existingGrantQuery).Entities;
            if (existingGrants.Count > 1)
                throw new CandidateBookingContractException("BOOKING_CAPABILITY_STORE_INCONSISTENT");

            var token = NewToken();
            var values = new Entity(Table)
            {
                ["os_sr_bkgr_nm"] = Guid.NewGuid().ToString("D"),
                [TokenHashColumn] = HashToken(token),
                [ActorColumn] = new EntityReference("systemuser", caller.ActorId),
                [CandidateColumn] = new EntityReference("os_sr_cand", authorization.CandidateId),
                [ScopeColumn] = authorization.ScopeId!.Value.ToString("D"),
                [CandidateVersionColumn] = authorization.CandidateRowVersion,
                [ModesColumn] = EncodeModes(authorization.AllowedModes),
                [DurationsColumn] = EncodeDurations(authorization.AllowedDurationsMinutes),
                [ExpiresColumn] = expiresAtUtc,
                [RevokedColumn] = false,
                [OperationColumn] = ""
            };
            if (existingGrants.Count == 0)
            {
                try
                {
                    service.Create(values);
                }
                catch (FaultException<OrganizationServiceFault> error)
                    when (error.Detail.ErrorCode == unchecked((int)0x80040237))
                {
                    throw new CandidateBookingContractException("BOOKING_CAPABILITY_ISSUE_CONFLICT");
                }
            }
            else
            {
                var existing = existingGrants[0];
                var update = new Entity(Table, existing.Id) { RowVersion = existing.RowVersion };
                foreach (var attribute in values.Attributes)
                    update[attribute.Key] = attribute.Value;
                try
                {
                    service.Execute(new UpdateRequest
                    {
                        Target = update,
                        ConcurrencyBehavior = ConcurrencyBehavior.IfRowVersionMatches
                    });
                }
                catch (FaultException<OrganizationServiceFault> error)
                    when (error.Detail.ErrorCode == unchecked((int)0x80060882))
                {
                    throw new CandidateBookingContractException("BOOKING_CAPABILITY_ISSUE_CONFLICT");
                }
            }
            return token;
        }

        public bool TryConsume(string token, AuthenticatedBookingCaller caller,
            CandidateBookingAuthorization authorization, InterviewMode mode, int durationMinutes,
            Guid operationId, DateTime nowUtc)
        {
            RequireReady(caller);
            ValidateAuthorization(caller, authorization);
            if (operationId == Guid.Empty || nowUtc.Kind != DateTimeKind.Utc ||
                (mode != InterviewMode.Online && mode != InterviewMode.Onsite) ||
                durationMinutes <= 0)
                return false;

            var tokenHash = HashToken(token);
            var query = new QueryExpression(Table)
            {
                ColumnSet = new ColumnSet(TokenHashColumn, ActorColumn, CandidateColumn, ScopeColumn,
                    CandidateVersionColumn, ModesColumn, DurationsColumn, ExpiresColumn,
                    RevokedColumn, OperationColumn, "versionnumber"),
                TopCount = 2
            };
            query.Criteria.AddCondition(TokenHashColumn, ConditionOperator.Equal, tokenHash);
            var rows = service.RetrieveMultiple(query).Entities;
            if (rows.Count != 1) return false;
            var grant = rows[0];
            var consumedBy = grant.GetAttributeValue<string>(OperationColumn);
            if (grant.GetAttributeValue<EntityReference>(ActorColumn)?.Id != caller.ActorId ||
                grant.GetAttributeValue<EntityReference>(CandidateColumn)?.Id != authorization.CandidateId ||
                !string.Equals(grant.GetAttributeValue<string>(ScopeColumn),
                    authorization.ScopeId!.Value.ToString("D"), StringComparison.OrdinalIgnoreCase) ||
                !string.Equals(grant.GetAttributeValue<string>(CandidateVersionColumn),
                    authorization.CandidateRowVersion, StringComparison.Ordinal) ||
                !ContainsMode(grant.GetAttributeValue<string>(ModesColumn), mode) ||
                !ContainsDuration(grant.GetAttributeValue<string>(DurationsColumn), durationMinutes) ||
                grant.GetAttributeValue<bool?>(RevokedColumn) != false ||
                !grant.GetAttributeValue<DateTime?>(ExpiresColumn).HasValue ||
                grant.GetAttributeValue<DateTime>(ExpiresColumn).ToUniversalTime() <= nowUtc)
                return false;
            if (!string.IsNullOrEmpty(consumedBy))
                return string.Equals(consumedBy, operationId.ToString("D"),
                    StringComparison.OrdinalIgnoreCase);

            var update = new Entity(Table, grant.Id) { RowVersion = grant.RowVersion };
            update[OperationColumn] = operationId.ToString("D");
            try
            {
                service.Execute(new UpdateRequest
                {
                    Target = update,
                    ConcurrencyBehavior = ConcurrencyBehavior.IfRowVersionMatches
                });
                return true;
            }
            catch (FaultException<OrganizationServiceFault> error)
                when (error.Detail.ErrorCode == unchecked((int)0x80060882))
            {
                return false;
            }
        }

        public void Revoke(string token, AuthenticatedBookingCaller caller,
            CandidateBookingAuthorization authorization)
        {
            RequireReady(caller);
            ValidateAuthorization(caller, authorization);
            var query = new QueryExpression(Table)
            {
                ColumnSet = new ColumnSet(ActorColumn, CandidateColumn, ScopeColumn, RevokedColumn,
                    OperationColumn, "versionnumber"),
                TopCount = 2
            };
            query.Criteria.AddCondition(TokenHashColumn, ConditionOperator.Equal, HashToken(token));
            var rows = service.RetrieveMultiple(query).Entities;
            if (rows.Count != 1 ||
                rows[0].GetAttributeValue<EntityReference>(ActorColumn)?.Id != caller.ActorId ||
                rows[0].GetAttributeValue<EntityReference>(CandidateColumn)?.Id != authorization.CandidateId ||
                !string.Equals(rows[0].GetAttributeValue<string>(ScopeColumn),
                    authorization.ScopeId!.Value.ToString("D"), StringComparison.OrdinalIgnoreCase) ||
                !string.IsNullOrEmpty(rows[0].GetAttributeValue<string>(OperationColumn)) ||
                rows[0].GetAttributeValue<bool?>(RevokedColumn) != false)
                return;
            var update = new Entity(Table, rows[0].Id) { RowVersion = rows[0].RowVersion };
            update[RevokedColumn] = true;
            try
            {
                service.Execute(new UpdateRequest
                {
                    Target = update,
                    ConcurrencyBehavior = ConcurrencyBehavior.IfRowVersionMatches
                });
            }
            catch (FaultException<OrganizationServiceFault> error)
                when (error.Detail.ErrorCode == unchecked((int)0x80060882))
            {
                return;
            }
        }

        private void RequireReady(AuthenticatedBookingCaller caller)
        {
            if (!settings.Enabled || !settings.SchemaApproved || !settings.ApiIdentityBound ||
                !settings.UniqueCandidateKeyConfigured ||
                settings.AuthorizedWriterId == Guid.Empty ||
                context.UserId != settings.AuthorizedWriterId ||
                context.InitiatingUserId == Guid.Empty ||
                caller == null || caller.ActorId != context.InitiatingUserId ||
                !context.IsInTransaction || context.Stage != 30 || context.Mode != 0 ||
                settings.MaximumOutstandingPerCandidate != 1)
                throw new CandidateBookingContractException("BOOKING_CAPABILITY_STORE_DISABLED");
        }

        private static void ValidateAuthorization(AuthenticatedBookingCaller caller,
            CandidateBookingAuthorization authorization)
        {
            if (authorization == null || authorization.ActorId != caller.ActorId ||
                authorization.CandidateId == Guid.Empty || !authorization.ScopeId.HasValue ||
                authorization.ScopeId.Value == Guid.Empty ||
                string.IsNullOrWhiteSpace(authorization.CandidateRowVersion) ||
                authorization.AllowedModes.Count == 0 ||
                authorization.AllowedDurationsMinutes.Count == 0)
                throw new CandidateBookingContractException("BOOKING_AUTHORIZATION_REQUIRED");
        }

        private static string NewToken()
        {
            var bytes = new byte[32];
            using (var generator = RandomNumberGenerator.Create()) generator.GetBytes(bytes);
            return Convert.ToBase64String(bytes).TrimEnd('=').Replace('+', '-').Replace('/', '_');
        }

        private static string HashToken(string token)
        {
            if (string.IsNullOrEmpty(token) || token.Length != 43 ||
                token.Any(character => !char.IsLetterOrDigit(character) && character != '-' &&
                    character != '_'))
                throw new CandidateBookingContractException("BOOKING_CAPABILITY_INVALID");
            using (var sha = SHA256.Create())
                return BitConverter.ToString(sha.ComputeHash(Encoding.UTF8.GetBytes(token)))
                    .Replace("-", "");
        }

        private static string EncodeModes(IEnumerable<InterviewMode> modes) =>
            string.Join(",", modes.Distinct().OrderBy(mode => mode)
                .Select(mode => ((int)mode).ToString(CultureInfo.InvariantCulture)));

        private static string EncodeDurations(IEnumerable<int> durations) =>
            string.Join(",", durations.Distinct().OrderBy(value => value)
                .Select(value => value.ToString(CultureInfo.InvariantCulture)));

        private static bool ContainsMode(string values, InterviewMode mode) =>
            ParseIntegers(values).Contains((int)mode);

        private static bool ContainsDuration(string values, int durationMinutes) =>
            ParseIntegers(values).Contains(durationMinutes);

        private static int[] ParseIntegers(string values)
        {
            if (string.IsNullOrWhiteSpace(values)) return Array.Empty<int>();
            var parsed = new List<int>();
            foreach (var value in values.Split(','))
            {
                if (!int.TryParse(value, NumberStyles.None, CultureInfo.InvariantCulture,
                    out var number))
                    return Array.Empty<int>();
                parsed.Add(number);
            }
            return parsed.Distinct().ToArray();
        }
    }
}
