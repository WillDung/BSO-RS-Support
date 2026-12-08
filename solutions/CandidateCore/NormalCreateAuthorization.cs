using System;
using Microsoft.Crm.Sdk.Messages;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Query;

namespace os_sr_cact
{
    internal static class NormalBusinessAuthorization
    {
        private const string ConfigurationName = "os_sr_ncrcfg";

        public static string? Require(IOrganizationService service, Guid organizationId, Guid actorId,
            string action, Guid? candidateId)
        {
            var policy = ReadPolicy(service);
            if (policy.OrganizationId != organizationId || organizationId == Guid.Empty)
                throw new OperationError("NORMAL_CREATE_ORGANIZATION_REJECTED");
            if (!policy.Enabled)
                throw new OperationError("NORMAL_CREATE_DISABLED");
            if (actorId == Guid.Empty || actorId != policy.FirstActor && actorId != policy.SecondActor)
                throw new OperationError("NORMAL_BUSINESS_ACTOR_REJECTED");
            if (!CandidateOperation.MutationMatrix.ContainsKey(action) &&
                action != Round1Availability.CapabilitiesAction &&
                action != Round1Availability.QueryAction)
                throw new OperationError("NORMAL_BUSINESS_ACTION_REJECTED");
            if (action == "CreateCandidate") return null;
            if (!candidateId.HasValue || candidateId.Value == Guid.Empty)
                throw new OperationError("NORMAL_BUSINESS_CANDIDATE_REJECTED");

            var target = new EntityReference("os_sr_cand", candidateId.Value);
            var access = (RetrievePrincipalAccessResponse)service.Execute(new RetrievePrincipalAccessRequest
            {
                Principal = new EntityReference("systemuser", actorId),
                Target = target
            });
            if ((access.AccessRights & AccessRights.ReadAccess) == 0)
                throw new OperationError("NORMAL_BUSINESS_RECORD_ACCESS_REQUIRED");
            if (action == Round1Availability.QueryAction) return null;
            var candidate = service.Retrieve("os_sr_cand", candidateId.Value, new ColumnSet("ownerid", "versionnumber"));
            var owner = candidate.GetAttributeValue<EntityReference>("ownerid");
            if (candidate.LogicalName != "os_sr_cand" || candidate.Id != candidateId.Value || owner == null ||
                (!(owner.LogicalName == "systemuser" && owner.Id == actorId) &&
                 (access.AccessRights & AccessRights.WriteAccess) == 0))
                throw new OperationError("NORMAL_BUSINESS_RECORD_ACCESS_REQUIRED");
            if (string.IsNullOrEmpty(candidate.RowVersion))
                throw new OperationError("ROW_VERSION_UNAVAILABLE");
            return candidate.RowVersion;
        }

        private static (bool Enabled, Guid OrganizationId, Guid FirstActor, Guid SecondActor) ReadPolicy(
            IOrganizationService service)
        {
            var definitions = new QueryExpression("environmentvariabledefinition")
            {
                ColumnSet = new ColumnSet("statecode"),
                TopCount = 2
            };
            definitions.Criteria.AddCondition("schemaname", ConditionOperator.Equal, ConfigurationName);
            var definitionResult = service.RetrieveMultiple(definitions);
            if (definitionResult.MoreRecords || definitionResult.Entities.Count != 1 ||
                definitionResult.Entities[0].GetAttributeValue<OptionSetValue>("statecode")?.Value != 0)
                throw new OperationError("NORMAL_CREATE_CONFIGURATION_REJECTED");

            var values = new QueryExpression("environmentvariablevalue")
            {
                ColumnSet = new ColumnSet("value", "statecode"),
                TopCount = 2
            };
            values.Criteria.AddCondition("environmentvariabledefinitionid", ConditionOperator.Equal,
                definitionResult.Entities[0].Id);
            var valueResult = service.RetrieveMultiple(values);
            if (valueResult.MoreRecords || valueResult.Entities.Count != 1 ||
                valueResult.Entities[0].GetAttributeValue<OptionSetValue>("statecode")?.Value != 0)
                throw new OperationError("NORMAL_CREATE_CONFIGURATION_REJECTED");

            var raw = valueResult.Entities[0].GetAttributeValue<string>("value");
            var fields = raw?.Split('|');
            if (fields == null || fields.Length != 5 || fields[0] != "v2" ||
                !fields[1].StartsWith("enabled=", StringComparison.Ordinal) ||
                !fields[2].StartsWith("organizationId=", StringComparison.Ordinal) ||
                !fields[3].StartsWith("firstActor=", StringComparison.Ordinal) ||
                !fields[4].StartsWith("secondActor=", StringComparison.Ordinal))
                throw new OperationError("NORMAL_CREATE_CONFIGURATION_REJECTED");
            var enabled = fields[1].Substring("enabled=".Length);
            if (enabled != "true" && enabled != "false")
                throw new OperationError("NORMAL_CREATE_CONFIGURATION_REJECTED");
            var organization = ParseGuid(fields[2].Substring("organizationId=".Length));
            var firstActor = ParseGuid(fields[3].Substring("firstActor=".Length));
            var secondActor = ParseGuid(fields[4].Substring("secondActor=".Length));
            if (firstActor == secondActor)
                throw new OperationError("NORMAL_CREATE_CONFIGURATION_REJECTED");
            return (enabled == "true", organization, firstActor, secondActor);
        }

        private static Guid ParseGuid(string value)
        {
            if (!Guid.TryParseExact(value, "D", out var id) || id == Guid.Empty ||
                !string.Equals(value, id.ToString("D"), StringComparison.OrdinalIgnoreCase))
                throw new OperationError("NORMAL_CREATE_CONFIGURATION_REJECTED");
            return id;
        }
    }
}
