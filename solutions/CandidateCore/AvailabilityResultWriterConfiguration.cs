using System;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Query;

namespace os_sr_cact
{
    internal static class AvailabilityResultWriterConfiguration
    {
        private const string ConfigurationName = "os_sr_avq_rwid";

        public static Guid Read(IOrganizationService service, Guid requester)
        {
            if (service == null || requester == Guid.Empty)
                throw Rejected();
            try
            {
                var definitions = new QueryExpression("environmentvariabledefinition")
                {
                    ColumnSet = new ColumnSet("statecode"),
                    TopCount = 2
                };
                definitions.Criteria.AddCondition("schemaname", ConditionOperator.Equal, ConfigurationName);
                var definitionRows = service.RetrieveMultiple(definitions);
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
                var valueRows = service.RetrieveMultiple(values);
                if (valueRows.MoreRecords || valueRows.Entities.Count != 1 ||
                    valueRows.Entities[0].GetAttributeValue<OptionSetValue>("statecode")?.Value != 0)
                    throw Rejected();

                var raw = valueRows.Entities[0].GetAttributeValue<string>("value");
                if (raw == null || !Guid.TryParseExact(raw, "D", out var writer) ||
                    writer == Guid.Empty ||
                    !string.Equals(raw, writer.ToString("D"), StringComparison.Ordinal) ||
                    writer == requester)
                    throw Rejected();
                return writer;
            }
            catch (OperationError)
            {
                throw;
            }
            catch (Exception)
            {
                throw Rejected();
            }
        }

        private static OperationError Rejected() =>
            new OperationError("AVAILABILITY_RESULT_WRITER_CONFIGURATION_REJECTED");
    }
}
