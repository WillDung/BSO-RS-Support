using System;
using System.ServiceModel;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.Remoting.Messaging;
using System.Runtime.Remoting.Proxies;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Query;
using os_sr_avqg;

internal static partial class Program
{
    private static void TestSdkGuard()
    {
        var available = ResultTarget(QueryState.Available);
        var host = new GuardHost("Update", IntegrationUser, IntegrationUser, available);
        host.Execute();
        Equal(true, host.QueryColumns.Contains("os_sr_avq_stat"), "Guard reads the query state.");
        Equal(true, host.QueryColumns.Contains("os_sr_avq_ta"), "Guard reads the query TA.");
        Equal(true, host.QueryColumns.Contains("os_sr_avq_strt"), "Guard reads the query window.");
        Equal(false, host.QueryColumns.Contains("os_sr_loc_rmeml"), "Query reads do not use Location columns.");
        Equal(2, host.Reads.Count, "Available completion reads only the query and TA.");
        Equal(true, host.Reads.All(name => name == "os_sr_avq" || name == "os_sr_ta"),
            "Available completion has no Candidate Core read path.");

        foreach (var email in new[] { "", "not-an-address", "ta@other.invalid" })
        {
            host = new GuardHost("Update", IntegrationUser, IntegrationUser, ResultTarget(QueryState.Available));
            host.TaRow["os_sr_ta_eml"] = email;
            GuardRejects(host, "INVALID_RESULT", "Available cannot use an invalid current TA address.");
        }
        host = new GuardHost("Update", IntegrationUser, IntegrationUser, ResultTarget(QueryState.Available));
        host.TaRow["statecode"] = new OptionSetValue(1);
        GuardRejects(host, "INVALID_RESULT", "Available cannot use an inactive current TA.");
        host = new GuardHost("Update", IntegrationUser, IntegrationUser, ResultTarget(QueryState.Available));
        host.QueryRow["os_sr_avq_mod"] = new OptionSetValue(-1);
        GuardRejects(host, "INVALID_RESULT", "Available rejects an unsupported persisted mode.");
        host = new GuardHost("Update", IntegrationUser, IntegrationUser, ResultTarget(QueryState.Available));
        host.TaRow["os_sr_ta_eml"] = 123;
        GuardRejects(host, "REFERENCE_READ_FAILED", "Malformed reference data cannot leak a cast exception.");
        host = new GuardHost("Update", IntegrationUser, IntegrationUser, ResultTarget(QueryState.Available));
        host.QueryRow["os_sr_avq_stat"] = "SYNTHETIC_RAW_STATE";
        GuardRejects(host, "INVALID_REQUEST", "Malformed persisted state receives a safe category.");
        host = new GuardHost("Update", IntegrationUser, IntegrationUser, ResultTarget(QueryState.Available))
        {
            ReturnWrongReferenceId = true
        };
        GuardRejects(host, "REFERENCE_READ_FAILED", "Reference resolution verifies the returned identity.");
        foreach (var field in new[] { "os_sr_avq_slts", "os_sr_avq_rsn", "os_sr_avq_err" })
        {
            var malformed = ResultTarget(QueryState.Available);
            malformed[field] = 123;
            GuardRejects(new GuardHost("Update", IntegrationUser, IntegrationUser, malformed),
                "INVALID_RESULT", "Malformed result text receives a privacy-safe category.");
        }
        var immutableOnly = new Entity("os_sr_avq", available.Id)
        {
            ["os_sr_avq_dur"] = 30
        };
        GuardRejects(new GuardHost("Update", IntegrationUser, IntegrationUser, immutableOnly),
            "UNEXPECTED_ATTRIBUTE", "Request-only Update must reach and fail the guard.");
        var ownerOnly = new Entity("os_sr_avq", available.Id)
        {
            ["ownerid"] = new EntityReference("systemuser", IntegrationUser)
        };
        GuardRejects(new GuardHost("Update", IntegrationUser, IntegrationUser, ownerOnly),
            "UNEXPECTED_ATTRIBUTE", "Ownership-only Update must reach and fail the guard.");

        host = new GuardHost("Update", IntegrationUser, IntegrationUser, ResultTarget(QueryState.Available));
        host.QueryRow["os_sr_avq_mod"] = new OptionSetValue((int)InterviewMode.Onsite);
        host.QueryRow["os_sr_avq_loc"] = host.LocationRow.ToEntityReference();
        host.Execute();
        Equal(3, host.Reads.Count, "Onsite completion reads query, TA and Location only.");
        Equal(true, host.Reads.Contains("os_sr_loc"), "Onsite completion reads the required Location.");
        host.LocationRow["statecode"] = new OptionSetValue(1);
        GuardRejects(host, "INVALID_RESULT", "Available cannot use an inactive current Onsite room.");

        foreach (var state in new[] { QueryState.NoSlots, QueryState.Failed })
        {
            host = new GuardHost("Update", IntegrationUser, IntegrationUser, ResultTarget(state));
            host.Execute();
            Equal(1, host.Reads.Count, "Terminal " + state + " reads only the Pending query.");
        }
        foreach (var state in new[] { QueryState.Available, QueryState.NoSlots, QueryState.Failed })
        {
            var omittedNulls = ResultTarget(state);
            if (state != QueryState.NoSlots) omittedNulls.Attributes.Remove("os_sr_avq_rsn");
            if (state != QueryState.Failed) omittedNulls.Attributes.Remove("os_sr_avq_err");
            host = new GuardHost("Update", IntegrationUser, IntegrationUser, omittedNulls);
            host.Execute();
            Equal(state == QueryState.Available ? 2 : 1, host.Reads.Count,
                "Terminal " + state + " still accepts omitted null result fields.");
        }
        foreach (var error in new[] { "PROVIDER_THROTTLED", "PROVIDER_TIMEOUT", "PROVIDER_UNAVAILABLE",
                     "PROVIDER_RESPONSE_INVALID", "PROVIDER_TIMEZONE_UNSUPPORTED" })
        {
            var failure = ResultTarget(QueryState.Failed);
            failure["os_sr_avq_err"] = error;
            host = new GuardHost("Update", IntegrationUser, IntegrationUser, failure);
            host.Execute();
            Equal(1, host.Reads.Count, "Safe " + error + " completion reads only the Pending query.");
        }

        var noSlotsWithError = ResultTarget(QueryState.NoSlots);
        noSlotsWithError["os_sr_avq_err"] = "PROVIDER_THROTTLED";
        GuardRejects(new GuardHost("Update", IntegrationUser, IntegrationUser, noSlotsWithError),
            "INVALID_RESULT", "NoSlots cannot carry a provider error.");
        var failedWithReason = ResultTarget(QueryState.Failed);
        failedWithReason["os_sr_avq_rsn"] = "NO_COMMON_SLOT";
        GuardRejects(new GuardHost("Update", IntegrationUser, IntegrationUser, failedWithReason),
            "INVALID_RESULT", "Failed cannot carry a NoSlots reason.");
        var failedWithSlots = ResultTarget(QueryState.Failed);
        failedWithSlots["os_sr_avq_slts"] = SlotResultJson.Serialize(
            new[] { new AvailableSlot(Start, Start.AddHours(1)) }, 200, 32768);
        GuardRejects(new GuardHost("Update", IntegrationUser, IntegrationUser, failedWithSlots),
            "INVALID_RESULT", "Failed cannot carry an available slot.");
        var failedWithRawError = ResultTarget(QueryState.Failed);
        failedWithRawError["os_sr_avq_err"] = "SYNTHETIC_PROVIDER_BODY";
        GuardRejects(new GuardHost("Update", IntegrationUser, IntegrationUser, failedWithRawError),
            "INVALID_RESULT", "A raw provider error is not an allowed category.");

        var expiryAtLimit = ResultTarget(QueryState.NoSlots);
        expiryAtLimit["os_sr_avq_exp"] = Now.AddMinutes(12).AddSeconds(1);
        host = new GuardHost("Update", IntegrationUser, IntegrationUser, expiryAtLimit);
        host.Execute();
        Equal(1, host.Reads.Count, "Configured expiry plus one second is accepted.");
        var maximumExpiry = ResultTarget(QueryState.Failed);
        maximumExpiry["os_sr_avq_qat"] = DateTime.SpecifyKind(DateTime.MaxValue.AddMinutes(-1), DateTimeKind.Utc);
        maximumExpiry["os_sr_avq_exp"] = DateTime.SpecifyKind(DateTime.MaxValue, DateTimeKind.Utc);
        host = new GuardHost("Update", IntegrationUser, IntegrationUser, maximumExpiry);
        GuardRejects(host, "REQUEST_EXPIRED", "A far-future timestamp cannot refresh an old request.");
        var expiryPastLimit = ResultTarget(QueryState.NoSlots);
        expiryPastLimit["os_sr_avq_exp"] = Now.AddMinutes(12).AddSeconds(1).AddTicks(1);
        GuardRejects(new GuardHost("Update", IntegrationUser, IntegrationUser, expiryPastLimit),
            "INVALID_EXPIRY", "Expiry beyond the configured bound is rejected.");

        GuardRejects(new GuardHost("Update", BsoUser, BsoUser, ResultTarget(QueryState.Available)),
            "UPDATE_CALLER", "The BSO requester cannot write a result.");
        GuardRejects(new GuardHost("Update", IntegrationUser, BsoUser, ResultTarget(QueryState.Available)),
            "UPDATE_CALLER", "An impersonated result write is rejected.");
        host = new GuardHost("Update", IntegrationUser, IntegrationUser, ResultTarget(QueryState.Available));
        host.QueryRow["os_sr_avq_stat"] = new OptionSetValue((int)QueryState.Available);
        GuardRejects(host, "TERMINAL_STATE", "A result cannot overwrite a terminal query.");
        var badResult = ResultTarget(QueryState.Available);
        badResult["os_sr_avq_slts"] = SlotResultJson.Serialize(new[]
        {
            new AvailableSlot(Start.AddMinutes(5), Start.AddMinutes(65))
        }, 200, 32768);
        GuardRejects(new GuardHost("Update", IntegrationUser, IntegrationUser, badResult),
            "INVALID_RESULT", "The guard independently rejects a misaligned result.");
        var alteredInput = ResultTarget(QueryState.NoSlots);
        alteredInput["os_sr_avq_ta"] = new EntityReference("os_sr_ta", BsoUser);
        GuardRejects(new GuardHost("Update", IntegrationUser, IntegrationUser, alteredInput),
            "UNEXPECTED_ATTRIBUTE", "The result writer cannot change request inputs.");

        var start = Now.Date.AddDays(1).AddHours(2);
        var createId = Guid.Parse("22222222-3333-4444-5555-666666666666");
        var create = new Entity("os_sr_avq", createId)
        {
            ["os_sr_avq_corr"] = createId.ToString("D"),
            ["os_sr_avq_ta"] = new EntityReference("os_sr_ta", BsoUser),
            ["os_sr_avq_mod"] = new OptionSetValue((int)InterviewMode.Online),
            ["os_sr_avq_strt"] = start,
            ["os_sr_avq_end"] = start.AddHours(8),
            ["os_sr_avq_dur"] = 60
        };
        host = new GuardHost("Create", BsoUser, BsoUser, create);
        host.Execute();
        Equal((int)QueryState.Pending, create.GetAttributeValue<OptionSetValue>("os_sr_avq_stat").Value,
            "The separate BSO requester can create only Pending.");
        create.Attributes.Remove("os_sr_avq_stat");
        create.Attributes.Remove("os_sr_avq_cat");
        create.Attributes.Remove("os_sr_avq_dead");
        create["ownerid"] = new EntityReference("systemuser", IntegrationUser);
        GuardRejects(new GuardHost("Create", BsoUser, BsoUser, create),
            "UNEXPECTED_ATTRIBUTE", "Requester cannot choose a different query owner.");
        create.Attributes.Remove("ownerid");
        GuardRejects(new GuardHost("Create", IntegrationUser, IntegrationUser, create),
            "CREATE_CALLER", "The result writer cannot create requester rows.");

        host = new GuardHost("Create", BsoUser, BsoUser, create);
        host.Execute();
        Equal(2, host.WriterConfigurationReads,
            "A successful Create checks the canonical writer definition and current value as Calling User.");
        foreach (var invalid in new[]
        {
            new GuardHost("Create", BsoUser, BsoUser, create) { WriterValue = BsoUser.ToString("D") },
            new GuardHost("Create", BsoUser, BsoUser, create)
                { WriterValueCount = 0, WriterDefaultValue = IntegrationUser.ToString("D") },
            new GuardHost("Create", BsoUser, BsoUser, create) { WriterDefinitionCount = 0 },
            new GuardHost("Create", BsoUser, BsoUser, create) { WriterDefinitionCount = 2 },
            new GuardHost("Create", BsoUser, BsoUser, create) { WriterValueCount = 2 },
            new GuardHost("Create", BsoUser, BsoUser, create) { DenyWriterConfigurationRead = true }
        })
        {
            GuardRejects(invalid, "WRITER_CONFIGURATION",
                "Create rejects a wrong, missing/default-only, duplicate, or unreadable canonical writer.");
            Equal(0, invalid.Reads.Count,
                "Create rejects invalid writer configuration before reading business references.");
        }

        var writerDrift = new GuardHost("Update", IntegrationUser, IntegrationUser,
            ResultTarget(QueryState.NoSlots)) { WriterValue = BsoUser.ToString("D") };
        GuardRejects(writerDrift, "WRITER_CONFIGURATION",
            "Table guard rejects registration writer drift from the current canonical setting.");
        var writerReadFault = new GuardHost("Update", IntegrationUser, IntegrationUser,
            ResultTarget(QueryState.NoSlots)) { DenyWriterConfigurationRead = true };
        GuardRejects(writerReadFault, "WRITER_CONFIGURATION",
            "Table guard fails closed when the caller cannot read canonical configuration.");
        foreach (var invalid in new[]
        {
            new GuardHost("Update", IntegrationUser, IntegrationUser, ResultTarget(QueryState.NoSlots))
                { WriterDefinitionCount = 0 },
            new GuardHost("Update", IntegrationUser, IntegrationUser, ResultTarget(QueryState.NoSlots))
                { WriterDefinitionCount = 2 },
            new GuardHost("Update", IntegrationUser, IntegrationUser, ResultTarget(QueryState.NoSlots))
                { WriterDefinitionState = 1 },
            new GuardHost("Update", IntegrationUser, IntegrationUser, ResultTarget(QueryState.NoSlots))
                { WriterValueCount = 0 },
            new GuardHost("Update", IntegrationUser, IntegrationUser, ResultTarget(QueryState.NoSlots))
                { WriterValueCount = 2 },
            new GuardHost("Update", IntegrationUser, IntegrationUser, ResultTarget(QueryState.NoSlots))
                { WriterValueState = 1 },
            new GuardHost("Update", IntegrationUser, IntegrationUser, ResultTarget(QueryState.NoSlots))
                { WriterValue = "not-a-guid" }
        })
            GuardRejects(invalid, "WRITER_CONFIGURATION",
                "Missing, duplicate, inactive and malformed writer configuration rejects.");

        foreach (var field in new[] { "os_sr_avq_strt", "os_sr_avq_end" })
        {
            foreach (var kind in new[] { DateTimeKind.Unspecified, DateTimeKind.Local })
            {
                var invalid = new Entity("os_sr_avq", createId)
                {
                    ["os_sr_avq_corr"] = createId.ToString("D"),
                    ["os_sr_avq_ta"] = new EntityReference("os_sr_ta", BsoUser),
                    ["os_sr_avq_mod"] = new OptionSetValue((int)InterviewMode.Online),
                    ["os_sr_avq_strt"] = start,
                    ["os_sr_avq_end"] = start.AddHours(8),
                    ["os_sr_avq_dur"] = 60
                };
                invalid[field] = DateTime.SpecifyKind(invalid.GetAttributeValue<DateTime>(field), kind);
                host = new GuardHost("Create", BsoUser, BsoUser, invalid);
                GuardRejects(host, "INVALID_REQUEST", field + " rejects " + kind + " transport Kind.");
                Equal(0, host.Reads.Count, "Invalid UTC Kind is rejected before a reference read.");
                Equal(false, invalid.Contains("os_sr_avq_stat"),
                    "Rejected create does not receive a Pending state in the guard target.");
            }
        }
    }

    private static Entity ResultTarget(QueryState state)
    {
        var target = new Entity("os_sr_avq", Guid.Parse("22222222-3333-4444-5555-666666666666"))
        {
            ["os_sr_avq_stat"] = new OptionSetValue((int)state),
            ["os_sr_avq_rsn"] = null,
            ["os_sr_avq_err"] = null,
            ["os_sr_avq_slts"] = state == QueryState.Available
                ? SlotResultJson.Serialize(new[] { new AvailableSlot(Start, Start.AddHours(1)) }, 200, 32768)
                : "[]",
            ["os_sr_avq_qat"] = Now,
            ["os_sr_avq_exp"] = Now.AddMinutes(10)
        };
        target["os_sr_avq_corr"] = target.Id.ToString("D");
        target.RowVersion = "1";
        if (state == QueryState.NoSlots) target["os_sr_avq_rsn"] = "NO_COMMON_SLOT";
        if (state == QueryState.Failed) target["os_sr_avq_err"] = "REFERENCE_CHANGED";
        return target;
    }

    private static void GuardRejects(GuardHost host, string category, string description)
    {
        assertions++;
        try
        {
            host.Execute();
        }
        catch (InvalidPluginExecutionException exception)
        {
            if (exception.Message == "Availability query rejected: " + category) return;
            throw new InvalidOperationException(description + " Wrong safe category: " + exception.Message);
        }
        throw new InvalidOperationException(description + " Expected rejection: " + category);
    }

    private sealed class GuardHost : IServiceProvider
    {
        private static readonly Guid WriterDefinitionId =
            Guid.Parse("77777777-8888-9999-aaaa-bbbbbbbbbbbb");
        private readonly Guid caller;
        private readonly Dictionary<string, object?> context;
        private readonly Entity ta;

        public GuardHost(string message, Guid caller, Guid initiating, Entity target)
        {
            this.caller = caller;
            var input = new ParameterCollection { ["Target"] = target };
            context = new Dictionary<string, object?>
            {
                ["PrimaryEntityName"] = "os_sr_avq",
                ["MessageName"] = message,
                ["Stage"] = 20,
                ["Mode"] = 0,
                ["UserId"] = caller,
                ["InitiatingUserId"] = initiating,
                ["OrganizationId"] = SecurityOrganization,
                ["InputParameters"] = input
            };
            input["ConcurrencyBehavior"] = ConcurrencyBehavior.IfRowVersionMatches;
            ta = new Entity("os_sr_ta", BsoUser)
            {
                ["statecode"] = new OptionSetValue(0),
                ["os_sr_ta_eml"] = "ta@example.invalid"
            };
            LocationRow = new Entity("os_sr_loc", Guid.Parse("33333333-4444-5555-6666-777777777777"))
            {
                ["statecode"] = new OptionSetValue(0),
                ["os_sr_loc_rmeml"] = "room@example.invalid"
            };
            QueryRow = new Entity("os_sr_avq", target.Id)
            {
                ["os_sr_avq_stat"] = new OptionSetValue((int)QueryState.Pending),
                ["os_sr_avq_ta"] = ta.ToEntityReference(),
                ["os_sr_avq_mod"] = new OptionSetValue((int)InterviewMode.Online),
                ["os_sr_avq_strt"] = Start,
                ["os_sr_avq_end"] = End,
                ["os_sr_avq_dur"] = 60
            };
            QueryRow.RowVersion = "1";
            QueryRow["ownerid"] = new EntityReference("systemuser", BsoUser);
            QueryRow["createdby"] = new EntityReference("systemuser", BsoUser);
            QueryRow["os_sr_avq_corr"] = target.Id.ToString("D");
            QueryRow["os_sr_avq_cat"] = Now.AddMinutes(-1);
            QueryRow["os_sr_avq_dead"] = Now.AddMinutes(11);
        }

        public Entity QueryRow { get; set; }
        public Entity TaRow => ta;
        public bool ReturnWrongReferenceId { get; set; }
        public bool AuthorizedRole { get; set; } = true;
        public DateTime ServerNow { get; set; } = Now;
        public ParameterCollection Inputs => (ParameterCollection)context["InputParameters"]!;
        public Entity LocationRow { get; }
        public List<string> Reads { get; } = new List<string>();
        public List<string> QueryColumns { get; } = new List<string>();
        public Action? BeforeConditionalWrite { get; set; }
        public int ConditionalWrites { get; private set; }
        public bool DenyWritePrivilege { get; set; }
        public bool DenyWriterConfigurationRead { get; set; }
        public int WriterConfigurationReads { get; private set; }
        public int WriterDefinitionCount { get; set; } = 1;
        public int WriterValueCount { get; set; } = 1;
        public int WriterDefinitionState { get; set; }
        public int WriterValueState { get; set; }
        public string WriterValue { get; set; } = IntegrationUser.ToString("D");
        public string? WriterDefaultValue { get; set; }
        public ParameterCollection Outputs { get; } = new ParameterCollection();

        public void ExecuteResult(ParameterCollection inputs)
        {
            context["MessageName"] = CompleteAvailabilityQuery.MessageName;
            context["InputParameters"] = inputs;
            context["IsInTransaction"] = true;
            context["Depth"] = 1;
            context["OutputParameters"] = Outputs;
            new CompleteAvailabilityQuery(SecurityConfiguration(), () => ServerNow).Execute(this);
        }

        public void Execute() => new ProtectAvailabilityQuery(
            SecurityConfiguration(), null, () => ServerNow).Execute(this);

        public object GetService(Type type)
        {
            if (type == typeof(IPluginExecutionContext))
                return Proxy<IPluginExecutionContext>(call => context[call.MethodName.Substring(4)]);
            if (type == typeof(ITracingService))
                return Proxy<ITracingService>(call => null);
            if (type == typeof(IOrganizationServiceFactory))
                return Proxy<IOrganizationServiceFactory>(call =>
                {
                    if ((Guid?)call.Args[0] != caller)
                        throw new InvalidOperationException("The guard changed service identity.");
                    return Proxy<IOrganizationService>(Retrieve);
                });
            throw new InvalidOperationException("Unexpected service requested.");
        }

        private object Retrieve(IMethodCallMessage call)
        {
            if (call.MethodName == "Execute")
            {
                var request = call.Args[0] as Microsoft.Xrm.Sdk.Messages.UpdateRequest ??
                    throw new InvalidOperationException("Only a conditional UpdateRequest is allowed.");
                if (request.ConcurrencyBehavior != ConcurrencyBehavior.IfRowVersionMatches ||
                    request.Target.LogicalName != "os_sr_avq" || request.Target.Id != QueryRow.Id)
                    throw new InvalidOperationException("Result operation changed the mutation boundary.");
                BeforeConditionalWrite?.Invoke();
                lock (QueryRow)
                {
                    if (DenyWritePrivilege)
                        throw new FaultException<OrganizationServiceFault>(
                            new OrganizationServiceFault { ErrorCode = -2147220960 }, "Synthetic privilege denied.");
                    if (request.Target.RowVersion != QueryRow.RowVersion)
                        throw new FaultException<OrganizationServiceFault>(
                            new OrganizationServiceFault { ErrorCode = -2147088254 }, "Synthetic concurrency conflict.");
                    foreach (var pair in request.Target.Attributes) QueryRow[pair.Key] = pair.Value;
                    QueryRow.RowVersion = (long.Parse(QueryRow.RowVersion) + 1).ToString();
                    ConditionalWrites++;
                    return new Microsoft.Xrm.Sdk.Messages.UpdateResponse();
                }
            }
            if (call.MethodName == "RetrieveMultiple")
            {
                var query = (QueryExpression)call.Args[0];
                if (query.EntityName == "environmentvariabledefinition" ||
                    query.EntityName == "environmentvariablevalue")
                {
                    WriterConfigurationReads++;
                    if (DenyWriterConfigurationRead)
                        throw new InvalidOperationException("SENSITIVE_SENTINEL");
                    if (query.TopCount != 2 || query.ColumnSet.AllColumns)
                        throw new InvalidOperationException("Writer configuration query was not bounded.");
                    if (query.EntityName == "environmentvariabledefinition")
                    {
                        if (!query.ColumnSet.Columns.SequenceEqual(new[] { "statecode" }) ||
                            query.Criteria.Conditions.Count != 1 ||
                            query.Criteria.Conditions[0].AttributeName != "schemaname" ||
                            !query.Criteria.Conditions[0].Values.Contains("os_sr_avq_rwid"))
                            throw new InvalidOperationException("Unexpected writer definition projection.");
                        return new EntityCollection(Enumerable.Range(0, WriterDefinitionCount).Select(index =>
                            new Entity(query.EntityName, index == 0 ? WriterDefinitionId : Guid.NewGuid())
                            {
                                ["statecode"] = new OptionSetValue(WriterDefinitionState),
                                ["defaultvalue"] = WriterDefaultValue
                            }).ToList());
                    }
                    if (!query.ColumnSet.Columns.SequenceEqual(new[] { "statecode", "value" }) ||
                        query.Criteria.Conditions.Count != 1 ||
                        query.Criteria.Conditions[0].AttributeName != "environmentvariabledefinitionid" ||
                        !query.Criteria.Conditions[0].Values.Contains(WriterDefinitionId))
                        throw new InvalidOperationException("Unexpected writer value projection.");
                    return new EntityCollection(Enumerable.Range(0, WriterValueCount).Select(_ =>
                        new Entity(query.EntityName, Guid.NewGuid())
                        {
                            ["statecode"] = new OptionSetValue(WriterValueState),
                            ["value"] = WriterValue
                        }).ToList());
                }
                if (query.EntityName != "role") throw new InvalidOperationException("Unexpected security read.");
                return new EntityCollection(AuthorizedRole
                    ? new List<Entity> { new Entity("role", SecurityRole) }
                    : new List<Entity>());
            }
            if (call.MethodName != "Retrieve")
                throw new InvalidOperationException("The guard must not write through its service.");
            var logicalName = (string)call.Args[0];
            var id = (Guid)call.Args[1];
            var columns = (ColumnSet)call.Args[2];
            var source = logicalName == "os_sr_avq" ? QueryRow :
                logicalName == "os_sr_ta" ? ta :
                logicalName == "os_sr_loc" ? LocationRow :
                throw new InvalidOperationException("Unexpected business-table read.");
            if (id != source.Id) throw new InvalidOperationException("Unexpected row id.");
            Reads.Add(logicalName);
            if (logicalName == "os_sr_avq") QueryColumns.AddRange(columns.Columns);
            var result = new Entity(logicalName,
                ReturnWrongReferenceId && logicalName == "os_sr_ta" ? Guid.Empty : id);
            result.RowVersion = source.RowVersion;
            foreach (var pair in source.Attributes)
                if (columns.AllColumns || columns.Columns.Contains(pair.Key))
                    result[pair.Key] = pair.Value;
            return result;
        }
    }

    private static T Proxy<T>(Func<IMethodCallMessage, object?> invoke) =>
        (T)new GuardProxy(typeof(T), invoke).GetTransparentProxy();

    private sealed class GuardProxy : RealProxy
    {
        private readonly Func<IMethodCallMessage, object?> invoke;

        public GuardProxy(Type type, Func<IMethodCallMessage, object?> invoke) : base(type)
        {
            this.invoke = invoke;
        }

        public override IMessage Invoke(IMessage message)
        {
            var call = (IMethodCallMessage)message;
            try
            {
                return new ReturnMessage(invoke(call), null, 0, call.LogicalCallContext, call);
            }
            catch (Exception exception)
            {
                return new ReturnMessage(exception, call);
            }
        }
    }
}
