using System;
using System.Globalization;
using System.Linq;
using System.ServiceModel;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Messages;
using Microsoft.Xrm.Sdk.Query;

namespace os_sr_avqg
{
    public sealed class CompleteAvailabilityQuery : IPlugin
    {
        public const string MessageName = "os_sr_avq_complete";
        private readonly string? configuration;
        private readonly Func<DateTime> utcNow;

        public CompleteAvailabilityQuery(string? unsecureConfiguration, string? secureConfiguration)
            : this(unsecureConfiguration, () => DateTime.UtcNow) { }

        internal CompleteAvailabilityQuery(string? configuration, Func<DateTime> utcNow)
        {
            this.configuration = configuration;
            this.utcNow = utcNow;
        }

        public void Execute(IServiceProvider serviceProvider)
        {
            var context = (IPluginExecutionContext)serviceProvider.GetService(typeof(IPluginExecutionContext));
            var trace = (ITracingService)serviceProvider.GetService(typeof(ITracingService));
            if (context.MessageName != MessageName || context.Stage != 20 || context.Mode != 0 ||
                !context.IsInTransaction || context.Depth != 1)
                throw Reject("UNSUPPORTED_OPERATION");
            var settings = PluginConfiguration.Parse(configuration);
            var security = AvailabilityRequestSecurity.Parse(configuration, settings.ResultWriterUserId);
            if (context.OrganizationId != security.OrganizationId ||
                !AvailabilityMutationPolicy.IsResultUpdateCaller(context.UserId, context.InitiatingUserId,
                    settings.ResultWriterUserId))
                throw Reject("UPDATE_CALLER");
            var target = CreateTarget(context.InputParameters);
            var factory = (IOrganizationServiceFactory)serviceProvider.GetService(typeof(IOrganizationServiceFactory));
            var service = factory.CreateOrganizationService(context.UserId);
            CanonicalResultWriterConfiguration.RequireMatch(service, settings.ResultWriterUserId);
            var status = target.GetAttributeValue<OptionSetValue>("os_sr_avq_stat")?.Value
                ?? throw Reject("INVALID_REQUEST");
            var hasProviderResponse = context.InputParameters.TryGetValue("ProviderResponse",
                out var rawProviderResponse) && rawProviderResponse != null;
            if (!hasProviderResponse &&
                (status == (int)QueryState.Available || status == (int)QueryState.NoSlots))
                throw Reject("PROVIDER_RESPONSE_REQUIRED");
            if (hasProviderResponse)
            {
                if (!(rawProviderResponse is string providerResponse) ||
                    providerResponse.Length == 0 || providerResponse.Length > 1048576)
                    throw Reject("INVALID_REQUEST");
                ApplyGraphResult(service, settings, security, target, providerResponse, utcNow());
            }
            ProtectAvailabilityQuery.ValidateResult(service, settings, security, trace, utcNow(), target);
            try
            {
                service.Execute(new UpdateRequest
                {
                    Target = target,
                    ConcurrencyBehavior = ConcurrencyBehavior.IfRowVersionMatches
                });
            }
            catch (FaultException<OrganizationServiceFault> fault)
            {
                trace.Trace("AVQ_RESULT_WRITE_REJECTED code={0}", fault.Detail.ErrorCode);
                throw Reject(fault.Detail.ErrorCode == -2147088254
                    ? "CONCURRENCY_MISMATCH" : "RESULT_WRITE_FAILED");
            }
            context.OutputParameters["ResultCode"] = "Applied";
            trace.Trace("AVQ_RESULT_WRITE_APPLIED");
        }

        internal static Entity CreateTarget(ParameterCollection inputs)
        {
            var names = new[]
            {
                "QueryId", "ExpectedRowVersion", "CorrelationId", "TerminalStatus",
                "SlotsJson", "ReasonCode", "ErrorCode", "QueriedAt", "ExpiresAt", "ProviderResponse"
            };
            if (inputs.Keys.Any(key => !names.Contains(key, StringComparer.Ordinal)) ||
                !inputs.TryGetValue("QueryId", out var rawId) || !(rawId is Guid id) || id == Guid.Empty ||
                !inputs.TryGetValue("CorrelationId", out var rawCorrelation) ||
                !(rawCorrelation is Guid correlation) || correlation != id ||
                !inputs.TryGetValue("TerminalStatus", out var rawStatus) || !(rawStatus is int status))
                throw Reject("INVALID_REQUEST");
            string Text(string name)
            {
                if (!inputs.TryGetValue(name, out var value) || !(value is string text))
                    throw Reject("INVALID_REQUEST");
                return text;
            }
            string? Optional(string name)
            {
                if (!inputs.TryGetValue(name, out var value) || value == null || Equals(value, "")) return null;
                if (!(value is string text)) throw Reject("INVALID_REQUEST");
                return text;
            }
            DateTime Time(string name)
            {
                var text = Text(name);
                if (!DateTime.TryParseExact(text,
                        new[] { "yyyy-MM-dd'T'HH:mm:ss'Z'", "yyyy-MM-dd'T'HH:mm:ss.FFFFFFF'Z'" },
                        CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal | DateTimeStyles.AdjustToUniversal,
                        out var time))
                    throw Reject("INVALID_REQUEST");
                return time;
            }
            return new Entity("os_sr_avq", id)
            {
                RowVersion = ParseRowVersion(Text("ExpectedRowVersion")),
                ["os_sr_avq_corr"] = correlation.ToString("D"),
                ["os_sr_avq_stat"] = new OptionSetValue(status),
                ["os_sr_avq_slts"] = Text("SlotsJson"),
                ["os_sr_avq_rsn"] = Optional("ReasonCode"),
                ["os_sr_avq_err"] = Optional("ErrorCode"),
                ["os_sr_avq_qat"] = Time("QueriedAt"),
                ["os_sr_avq_exp"] = Time("ExpiresAt")
            };
        }

        private static void ApplyGraphResult(IOrganizationService service, AvailabilitySettings settings,
            AvailabilityRequestSecurity security, Entity target, string providerResponse, DateTime nowUtc)
        {
            var request = service.Retrieve("os_sr_avq", target.Id, new ColumnSet(
                "ownerid", "createdby", "createdonbehalfby", "versionnumber", "os_sr_avq_cat",
                "os_sr_avq_corr", "os_sr_avq_ta", "os_sr_avq_loc", "os_sr_avq_mod",
                "os_sr_avq_strt", "os_sr_avq_end", "os_sr_avq_dur", "os_sr_avq_stat",
                "os_sr_avq_dead"));
            security.ValidateOrigin(request);
            security.ValidateRole(service);
            if (!string.Equals(request.RowVersion, target.RowVersion, StringComparison.Ordinal) ||
                request.GetAttributeValue<OptionSetValue>("os_sr_avq_stat")?.Value != (int)QueryState.Pending ||
                AvailabilityRequestSecurity.Correlation(request) != target.Id)
                throw Reject("CONCURRENCY_MISMATCH");

            var queriedAt = target.GetAttributeValue<DateTime>("os_sr_avq_qat");
            var expiresAt = target.GetAttributeValue<DateTime>("os_sr_avq_exp");
            AvailabilityRequestSecurity.ValidateFreshness(
                ReadUtc(request, "os_sr_avq_cat"), ReadUtc(request, "os_sr_avq_dead"),
                nowUtc, queriedAt, expiresAt, settings.ResultExpiryMinutes);

            var taReference = request.GetAttributeValue<EntityReference>("os_sr_avq_ta");
            if (taReference == null || taReference.LogicalName != "os_sr_ta" || taReference.Id == Guid.Empty)
                throw Reject("INVALID_REFERENCE");
            var ta = service.Retrieve("os_sr_ta", taReference.Id,
                new ColumnSet("statecode", "os_sr_ta_eml"));
            var modeValue = request.GetAttributeValue<OptionSetValue>("os_sr_avq_mod")?.Value;
            if (!modeValue.HasValue || (modeValue.Value != (int)InterviewMode.Online &&
                modeValue.Value != (int)InterviewMode.Onsite))
                throw Reject("INVALID_REQUEST");

            Entity? location = null;
            var locationReference = request.GetAttributeValue<EntityReference>("os_sr_avq_loc");
            if (locationReference != null)
            {
                if (locationReference.LogicalName != "os_sr_loc" || locationReference.Id == Guid.Empty)
                    throw Reject("INVALID_REFERENCE");
                location = service.Retrieve("os_sr_loc", locationReference.Id,
                    new ColumnSet("statecode", "os_sr_loc_rmeml"));
            }
            if (modeValue.Value == (int)InterviewMode.Online && location != null)
                throw Reject("INVALID_REQUEST");

            var availabilityQuery = new AvailabilityQuery(
                (InterviewMode)modeValue.Value,
                ReadUtc(request, "os_sr_avq_strt"),
                ReadUtc(request, "os_sr_avq_end"),
                request.GetAttributeValue<int>("os_sr_avq_dur"),
                ta.GetAttributeValue<OptionSetValue>("statecode")?.Value == 0,
                ta.GetAttributeValue<string>("os_sr_ta_eml"),
                location == null ? (bool?)null :
                    location.GetAttributeValue<OptionSetValue>("statecode")?.Value == 0,
                location?.GetAttributeValue<string>("os_sr_loc_rmeml"));
            var result = GraphScheduleAdapter.Evaluate(availabilityQuery, providerResponse, settings, queriedAt);
            var slots = result.State == QueryState.Available
                ? SlotResultJson.Serialize(result.Slots, settings.MaximumSlotCount, settings.MaximumPayloadLength)
                : "[]";
            target["os_sr_avq_stat"] = new OptionSetValue((int)result.State);
            target["os_sr_avq_slts"] = slots;
            target["os_sr_avq_rsn"] = result.Reason;
            target["os_sr_avq_err"] = result.Error;
        }

        private static DateTime ReadUtc(Entity row, string name)
        {
            if (!row.Attributes.TryGetValue(name, out var value) ||
                !(value is DateTime time) || time.Kind != DateTimeKind.Utc)
                throw Reject("INVALID_REQUEST");
            return time;
        }

        internal static string ParseRowVersion(string value)
        {
            var text = value.Length >= 4 && value.StartsWith("W/\"", StringComparison.Ordinal) &&
                       value.EndsWith("\"", StringComparison.Ordinal)
                ? value.Substring(3, value.Length - 4) : value;
            if (!long.TryParse(text, NumberStyles.None, CultureInfo.InvariantCulture, out var version) ||
                version <= 0 || version.ToString(CultureInfo.InvariantCulture) != text)
                throw Reject("CONCURRENCY_REQUIRED");
            return text;
        }

        private static InvalidPluginExecutionException Reject(string code) =>
            new InvalidPluginExecutionException("Availability query rejected: " + code);
    }
}
