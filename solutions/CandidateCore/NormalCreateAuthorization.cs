using System;
using System.Linq;
using Microsoft.Crm.Sdk.Messages;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Query;

namespace os_sr_cact
{
    internal sealed class AvailabilityProviderControl
    {
        public static AvailabilityProviderControl Disabled { get; } =
            new AvailabilityProviderControl(false, Guid.Empty);

        public AvailabilityProviderControl(bool providerOperational, Guid resultWriterUserId)
        {
            ProviderOperational = providerOperational;
            ResultWriterUserId = resultWriterUserId;
        }

        public bool ProviderOperational { get; }
        public Guid ResultWriterUserId { get; }
        public bool IsOperational => ProviderOperational && ResultWriterUserId != Guid.Empty;
    }

    internal sealed class NormalBusinessPolicy
    {
        public bool Enabled { get; }
        public Guid OrganizationId { get; }
        public Guid FirstActor { get; }
        public Guid SecondActor { get; }
        public AvailabilityProviderControl AvailabilityProvider { get; }

        public NormalBusinessPolicy(bool enabled, Guid organizationId, Guid firstActor, Guid secondActor,
            AvailabilityProviderControl availabilityProvider)
        {
            Enabled = enabled;
            OrganizationId = organizationId;
            FirstActor = firstActor;
            SecondActor = secondActor;
            AvailabilityProvider = availabilityProvider;
        }
    }

    internal static class NormalBusinessAuthorization
    {
        private const string ConfigurationName = "os_sr_ncrcfg";

        public static string? Require(IOrganizationService service, Guid organizationId, Guid actorId,
            string action, Guid? candidateId, out AvailabilityProviderControl availabilityProvider)
        {
            var policy = ReadPolicy(service);
            availabilityProvider = policy.AvailabilityProvider;
            if (policy.OrganizationId != organizationId || organizationId == Guid.Empty)
                throw new OperationError("NORMAL_CREATE_ORGANIZATION_REJECTED");
            if (!policy.Enabled)
                throw new OperationError("NORMAL_CREATE_DISABLED");
            if (actorId == Guid.Empty || actorId != policy.FirstActor && actorId != policy.SecondActor)
                throw new OperationError("NORMAL_BUSINESS_ACTOR_REJECTED");
            if (!CandidateOperation.MutationMatrix.ContainsKey(action) &&
#if FLOW_BOOKING_SOURCE
                action != "os_sr_flowbook" &&
#endif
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

        internal static NormalBusinessPolicy ParsePolicyValue(string? raw)
        {
            var fields = raw?.Split('|');
            var version = fields?.FirstOrDefault();
            if (fields == null || version != "v2" && version != "v3" ||
                fields.Length != (version == "v2" ? 5 : 7) ||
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

            var provider = AvailabilityProviderControl.Disabled;
            if (version == "v3")
            {
                if (!fields[5].StartsWith("providerOperational=", StringComparison.Ordinal) ||
                    !fields[6].StartsWith("resultWriterUserId=", StringComparison.Ordinal))
                    throw new OperationError("NORMAL_CREATE_CONFIGURATION_REJECTED");
                var providerOperational = fields[5].Substring("providerOperational=".Length);
                if (providerOperational != "true" && providerOperational != "false")
                    throw new OperationError("NORMAL_CREATE_CONFIGURATION_REJECTED");
                var resultWriter = ParseGuid(fields[6].Substring("resultWriterUserId=".Length));
                if (resultWriter == firstActor || resultWriter == secondActor ||
                    providerOperational == "true" && enabled != "true")
                    throw new OperationError("NORMAL_CREATE_CONFIGURATION_REJECTED");
                provider = new AvailabilityProviderControl(providerOperational == "true", resultWriter);
            }

            return new NormalBusinessPolicy(enabled == "true", organization, firstActor, secondActor, provider);
        }

        internal static NormalBusinessPolicy ReadPolicy(IOrganizationService service)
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
            return ParsePolicyValue(raw);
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
