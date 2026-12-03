using System;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Query;

namespace os_sr_avqg
{
    internal static class CanonicalResultWriterConfiguration
    {
        private const string ConfigurationName = "os_sr_avq_rwid";

        public static void RequireMatch(IOrganizationService service, Guid configuredWriter)
        {
            if (service == null || configuredWriter == Guid.Empty)
                throw Rejected();
            var definitions = new QueryExpression("environmentvariabledefinition")
            {
                ColumnSet = new ColumnSet("statecode"),
                TopCount = 2
            };
            definitions.Criteria.AddCondition("schemaname", ConditionOperator.Equal, ConfigurationName);
            var definitionRows = Read(service, definitions);
            if (definitionRows.MoreRecords || definitionRows.Entities.Count != 1 ||
                definitionRows.Entities[0].Id == Guid.Empty ||
                definitionRows.Entities[0].GetAttributeValue<OptionSetValue>("statecode")?.Value != 0)
                throw Rejected();

            var values = new QueryExpression("environmentvariablevalue")
            {
                ColumnSet = new ColumnSet("statecode", "value"),
                TopCount = 2
            };
            values.Criteria.AddCondition("environmentvariabledefinitionid", ConditionOperator.Equal,
                definitionRows.Entities[0].Id);
            var valueRows = Read(service, values);
            if (valueRows.MoreRecords || valueRows.Entities.Count != 1 ||
                valueRows.Entities[0].GetAttributeValue<OptionSetValue>("statecode")?.Value != 0)
                throw Rejected();

            var raw = valueRows.Entities[0].GetAttributeValue<string>("value");
            if (raw == null || !Guid.TryParseExact(raw, "D", out var currentWriter) ||
                currentWriter == Guid.Empty ||
                !string.Equals(raw, currentWriter.ToString("D"), StringComparison.Ordinal) ||
                currentWriter != configuredWriter)
                throw Rejected();
        }

        private static EntityCollection Read(IOrganizationService service, QueryExpression query)
        {
            try { return service.RetrieveMultiple(query) ?? throw Rejected(); }
            catch (Exception) { throw Rejected(); }
        }

        private static InvalidPluginExecutionException Rejected() =>
            new InvalidPluginExecutionException("Availability query rejected: WRITER_CONFIGURATION");
    }
}
