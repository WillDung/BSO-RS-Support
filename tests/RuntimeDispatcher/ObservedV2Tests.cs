using System.Reflection;
using Microsoft.Crm.Sdk.Messages;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Query;
using os_sr_cact;

internal static partial class Program
{
    private static void ObservedV2Tests()
    {
        foreach (var action in new[] { "RecordPass", "RecordFail" })
        {
            var f = new ObservedFixture();
            var read = f.Read();
            Check((string)read.OutputParameters["ResultCode"] == "Observed", "V2 read succeeds");
            var submit = f.Submit(action, (string)read.OutputParameters["ScheduleVersion"]);
            f.Invoke(submit);
            Check((string)submit.OutputParameters["ResultCode"] == "Applied", "V2 result applied");
            Check(f.Service.Get("os_sr_cand", Candidate).GetAttributeValue<OptionSetValue>("os_sr_cand_stat").Value ==
                (action == "RecordPass" ? ActionRequest.Passed : ActionRequest.Failed), "V2 candidate status");
            Check(f.Service.Count("os_sr_csh") == 1, "V2 result writes one history");
            f.Invoke(submit);
            Check((string)submit.OutputParameters["ResultCode"] == "DuplicateReplay", "V2 exact replay");
            Check(f.Service.Count("os_sr_csh") == 1, "V2 replay creates no history");
            var old = f.Service.Get("os_sr_intv", f.Schedule);
            old["os_sr_intv_stat"] = new OptionSetValue(ActionRequest.ScheduleSuperseded);
            f.Service.Update(old);
            f.Service.Create(f.ScheduleRow(Guid.NewGuid()));
            f.Invoke(submit);
            Check((string)submit.OutputParameters["ResultCode"] == "DuplicateReplay",
                "V2 replay survives replacement of the active schedule");
            submit.InputParameters["ResultNotes"] = "changed";
            f.Reject(submit, "CORRELATION_CONFLICT");
            f.Access.Schedule = 0;
            var receiptsBefore = f.Access.ReceiptReads;
            f.Reject(submit, "SCHEDULE_READ_ACCESS_REQUIRED");
            Check(f.Access.ReceiptReads == receiptsBefore, "denied replay never reads receipt");
        }
        {
            var f = new ObservedFixture();
            var read = f.Read();
            var version = (string)read.OutputParameters["ScheduleVersion"];
            var submit = f.Submit("RecordPass", version);
            submit.InputParameters["ScheduleId"] = Guid.NewGuid();
            f.Reject(submit, "STALE_OBSERVED_SCHEDULE");
            submit.InputParameters["ScheduleId"] = f.Schedule;
            submit.InputParameters["ScheduleVersion"] = version + "1";
            f.Reject(submit, "STALE_OBSERVED_SCHEDULE");
            submit.InputParameters["ScheduleVersion"] = version;
            submit.InputParameters["ActionType"] = "RequestReschedule";
            f.Reject(submit, "UNSUPPORTED_SCHEDULE_CONTRACT");
            f.Access.Candidate = 0;
            var schedulesBefore = f.Access.ScheduleReads;
            f.Reject(f.ReadContext(), "CANDIDATE_READ_ACCESS_REQUIRED");
            Check(f.Access.ScheduleReads == schedulesBefore, "denied candidate never discovers schedules");
            f.Access.Candidate = AccessRights.ReadAccess;
            f.Access.Schedule = 0;
            f.Reject(f.ReadContext(), "SCHEDULE_READ_ACCESS_REQUIRED");
            f.Access.Schedule = AccessRights.ReadAccess;
            f.Service.Create(f.ScheduleRow(Guid.NewGuid()));
            f.Reject(f.ReadContext(), "ACTIVE_SCHEDULE_REQUIRED");
        }
        {
            var f = new ObservedFixture();
            var read = f.Read();
            var submit = f.Submit("RecordPass", (string)read.OutputParameters["ScheduleVersion"]);
            f.Service.FailOnReceiptAction = "RecordPass";
            try { f.Invoke(submit); throw new Exception("expected receipt failure"); }
            catch (InvalidPluginExecutionException e) when (e.Message.Contains("CC_CREATE_RECEIPT")) { }
            Check(f.Service.Get("os_sr_cand", Candidate).GetAttributeValue<OptionSetValue>("os_sr_cand_stat").Value ==
                ActionRequest.Scheduled && f.Service.Count("os_sr_oprc") == 0 &&
                f.Service.Get("os_sr_intv", f.Schedule).GetAttributeValue<OptionSetValue>("os_sr_intv_res").Value ==
                ActionRequest.ResultPending, "V2 receipt failure rolls back mutations");
        }
        {
            var f = new ObservedFixture();
            var read = f.Read();
            var submit = f.Submit("RecordPass", (string)read.OutputParameters["ScheduleVersion"]);
            var original = f.Service.Get("os_sr_intv", f.Schedule);
            original["os_sr_intv_stat"] = new OptionSetValue(ActionRequest.ScheduleSuperseded);
            f.Service.Update(original);
            f.Service.Create(f.ScheduleRow(Guid.NewGuid()));
            f.Reject(submit, "STALE_OBSERVED_SCHEDULE");
            Check(f.Service.Count("os_sr_csh") == 0 && f.Service.Count("os_sr_oprc") == 0 &&
                f.Service.Get("os_sr_cand", Candidate).GetAttributeValue<OptionSetValue>("os_sr_cand_stat").Value ==
                ActionRequest.Scheduled, "replacement before fresh submit makes no mutation");
        }
        {
            var f = new ObservedFixture();
            var read = f.Read();
            var submit = f.Submit("RecordPass", (string)read.OutputParameters["ScheduleVersion"]);
            var other = Guid.NewGuid();
            f.Service.Create(new Entity("os_sr_cand", other)
                { ["os_sr_cand_stat"] = new OptionSetValue(ActionRequest.Scheduled) });
            submit.InputParameters["CandidateId"] = other;
            f.Reject(submit, "ACTIVE_SCHEDULE_REQUIRED");
            Check(f.Service.Count("os_sr_csh") == 0 && f.Service.Count("os_sr_oprc") == 0 &&
                f.Service.Get("os_sr_cand", other).GetAttributeValue<OptionSetValue>("os_sr_cand_stat").Value ==
                ActionRequest.Scheduled, "wrong candidate binding makes no mutation");
        }
        {
            var f = new ObservedFixture();
            var read = f.Read();
            var submit = f.Submit("RecordPass", (string)read.OutputParameters["ScheduleVersion"]);
            f.Access.ScheduleMoreRecords = true;
            f.Reject(submit, "ACTIVE_SCHEDULE_REQUIRED");
            Check(f.Service.Count("os_sr_oprc") == 0, "V2 more-records ambiguity creates no receipt");
        }
        {
            var f = new ObservedFixture();
            var read = f.Read();
            var submit = f.Submit("RecordPass", (string)read.OutputParameters["ScheduleVersion"]);
            var external = f.Service.Get("os_sr_intv", f.Schedule);
            external["os_sr_intv_nts"] = "changed";
            f.Service.Update(external);
            f.Reject(submit, "STALE_OBSERVED_SCHEDULE");
            Check(f.Service.Count("os_sr_oprc") == 0, "stale version creates no receipt");
        }
        {
            var f = new ObservedFixture();
            var read = f.Read();
            var submit = f.Submit("RecordPass", (string)read.OutputParameters["ScheduleVersion"]);
            f.Service.BeforeConditionalUpdate = target =>
            {
                if (target.LogicalName != "os_sr_intv") return;
                f.Service.BeforeConditionalUpdate = null;
                f.Service.IndependentUpdate("os_sr_intv", f.Schedule);
            };
            try { f.Invoke(submit); throw new Exception("expected CAS failure"); }
            catch (InvalidPluginExecutionException) { }
            Check(f.Service.Get("os_sr_cand", Candidate).GetAttributeValue<OptionSetValue>("os_sr_cand_stat").Value ==
                ActionRequest.Scheduled && f.Service.Count("os_sr_oprc") == 0,
                "V2 schedule CAS conflict rolls back");
        }
        {
            var f = new ObservedFixture();
            var read = f.Read();
            var submit = f.Submit("RecordFail", (string)read.OutputParameters["ScheduleVersion"]);
            f.Invoke(submit);
            var receipt = f.Service.GetByValue("os_sr_oprc", "os_sr_oprc_corid",
                ((Guid)submit.InputParameters["CorrelationId"]).ToString("D"));
            var fields = submit.InputParameters.Where(p => p.Key != "ScheduleId" && p.Key != "ScheduleVersion")
                .ToDictionary(p => p.Key, p => (object?)p.Value, StringComparer.Ordinal);
            receipt["os_sr_oprc_hash"] = new ActionRequest(Actor, fields, DateTime.UtcNow).Fingerprint;
            f.Service.Update(receipt);
            f.Reject(submit, "CORRELATION_CONFLICT");
        }
        {
            var f = new ObservedFixture();
            var context = f.ReadContext();
            ((ObservedContext)(object)context).Depth = 2;
            f.Reject(context, "UNSUPPORTED_EXECUTION_CONTEXT");
            context = f.ReadContext();
            ((ObservedContext)(object)context).User = Guid.NewGuid();
            f.Reject(context, "UNSUPPORTED_EXECUTION_CONTEXT");
            context = ObservedContext.Create("os_sr_cact", Guid.NewGuid());
            f.Reject(context, "UNSUPPORTED_EXECUTION_CONTEXT");
        }
    }

    private sealed class ObservedFixture
    {
        private readonly Fixture inner = new();
        private readonly Guid organization = Guid.NewGuid();
        internal readonly Guid Schedule = Guid.NewGuid();
        internal readonly ObservedAccess Access;
        internal FakeOrganizationService Service => inner.Service;
        internal ObservedFixture()
        {
            inner.SetCandidateStatus(ActionRequest.Scheduled);
            Service.Create(ScheduleRow(Schedule));
            Access = new ObservedAccess(Service);
        }
        internal Entity ScheduleRow(Guid id) => new Entity("os_sr_intv", id)
        {
            ["os_sr_intv_cand"] = new EntityReference("os_sr_cand", Candidate),
            ["os_sr_intv_rnd"] = new OptionSetValue(ActionRequest.Round1),
            ["os_sr_intv_stat"] = new OptionSetValue(ActionRequest.ScheduleActive),
            ["os_sr_intv_res"] = new OptionSetValue(ActionRequest.ResultPending),
            ["os_sr_intv_ta"] = new EntityReference("os_sr_ta", Ta),
            ["os_sr_intv_loc"] = new EntityReference("os_sr_loc", Room),
            ["os_sr_intv_strt"] = new DateTime(2030, 1, 1, 1, 0, 0, DateTimeKind.Utc),
            ["os_sr_intv_end"] = new DateTime(2030, 1, 1, 1, 30, 0, DateTimeKind.Utc)
        };
        internal IPluginExecutionContext ReadContext()
        {
            var context = ObservedContext.Create("os_sr_obsread2", organization);
            context.InputParameters["CandidateId"] = Candidate;
            return context;
        }
        internal IPluginExecutionContext Read()
        {
            var context = ReadContext();
            Invoke(context);
            return context;
        }
        internal IPluginExecutionContext Submit(string action, string version)
        {
            var context = ObservedContext.Create("os_sr_obsact2", organization);
            context.InputParameters["CandidateId"] = Candidate;
            context.InputParameters["ScheduleId"] = Schedule;
            context.InputParameters["ScheduleVersion"] = version;
            context.InputParameters["CorrelationId"] = Guid.NewGuid();
            context.InputParameters["ExpectedStatus"] = ActionRequest.Scheduled;
            context.InputParameters["ActionType"] = action;
            return context;
        }
        internal void Invoke(IPluginExecutionContext context) => Service.Transaction(() =>
            new ObservedRound1V2().Execute(new ObservedProvider(context, Access)));
        internal void Reject(IPluginExecutionContext context, string code)
        {
            try { Invoke(context); throw new Exception("Expected " + code); }
            catch (InvalidPluginExecutionException e) { Check(e.Message == code, "V2 rejected " + code); }
        }
    }

    private class ObservedContext : DispatchProxy
    {
        private string message = "";
        private Guid organization;
        internal Guid User = Actor;
        internal int Depth = 1;
        private readonly ParameterCollection input = new();
        private readonly ParameterCollection output = new();
        internal static IPluginExecutionContext Create(string message, Guid organization)
        {
            var context = DispatchProxy.Create<IPluginExecutionContext, ObservedContext>();
            var proxy = (ObservedContext)(object)context;
            proxy.message = message;
            proxy.organization = organization;
            return context;
        }
        protected override object? Invoke(MethodInfo? method, object?[]? args) => method?.Name switch
        {
            "get_MessageName" => message, "get_OrganizationId" => organization,
            "get_UserId" => User, "get_InitiatingUserId" => Actor,
            "get_IsInTransaction" => true, "get_Stage" => 30, "get_Mode" => 0,
            "get_Depth" => Depth, "get_InputParameters" => input, "get_OutputParameters" => output,
            _ => method?.ReturnType.IsValueType == true ? Activator.CreateInstance(method.ReturnType) : null
        };
    }

    private sealed class ObservedProvider : IServiceProvider, IOrganizationServiceFactory, ITracingService
    {
        private readonly IPluginExecutionContext context;
        private readonly ObservedAccess service;
        internal ObservedProvider(IPluginExecutionContext context, ObservedAccess service)
        { this.context = context; this.service = service; }
        public object? GetService(Type type) => type == typeof(IPluginExecutionContext) ? context :
            type == typeof(IOrganizationServiceFactory) || type == typeof(ITracingService) ? this : null;
        public IOrganizationService CreateOrganizationService(Guid? userId)
        {
            if (userId != null && userId != Actor) throw new Exception("unexpected SDK identity");
            return service;
        }
        public void Trace(string format, params object[] args) { }
    }

    private sealed class ObservedAccess : IOrganizationService
    {
        private readonly FakeOrganizationService inner;
        internal AccessRights Candidate = AccessRights.ReadAccess;
        internal AccessRights Schedule = AccessRights.ReadAccess;
        internal int ScheduleReads;
        internal int ReceiptReads;
        internal bool ScheduleMoreRecords;
        internal ObservedAccess(FakeOrganizationService inner) { this.inner = inner; }
        public Guid Create(Entity entity) => inner.Create(entity);
        public void Update(Entity entity) => inner.Update(entity);
        public void Delete(string entityName, Guid id) => inner.Delete(entityName, id);
        public void Associate(string entityName, Guid id, Relationship relationship, EntityReferenceCollection entities) =>
            inner.Associate(entityName, id, relationship, entities);
        public void Disassociate(string entityName, Guid id, Relationship relationship, EntityReferenceCollection entities) =>
            inner.Disassociate(entityName, id, relationship, entities);
        public Entity Retrieve(string entityName, Guid id, ColumnSet columns) => inner.Retrieve(entityName, id, columns);
        public OrganizationResponse Execute(OrganizationRequest request)
        {
            if (request is RetrievePrincipalAccessRequest access)
            {
                if (access.Principal.Id != Actor || access.Principal.LogicalName != "systemuser")
                    throw new Exception("unexpected access principal");
                var response = new RetrievePrincipalAccessResponse();
                response.Results["AccessRights"] = access.Target.LogicalName == "os_sr_cand" ? Candidate : Schedule;
                return response;
            }
            return inner.Execute(request);
        }
        public EntityCollection RetrieveMultiple(QueryBase query)
        {
            var expression = (QueryExpression)query;
            if (expression.EntityName == "os_sr_oprc") ReceiptReads++;
            if (expression.EntityName == "os_sr_intv") ScheduleReads++;
            if (expression.EntityName != "os_sr_intv") return inner.RetrieveMultiple(query);
            var all = inner.RetrieveMultiple(new QueryExpression("os_sr_intv") { ColumnSet = new ColumnSet(true) });
            var matches = all.Entities.Where(e => Match(e, expression.Criteria)).Take(expression.TopCount ?? int.MaxValue);
            return new EntityCollection(matches.ToArray()) { MoreRecords = ScheduleMoreRecords };
        }
        private static bool Match(Entity row, FilterExpression filter)
        {
            bool Condition(ConditionExpression c)
            {
                var value = row.Contains(c.AttributeName) ? row[c.AttributeName] : null;
                if (value is EntityReference reference) value = reference.Id;
                if (value is OptionSetValue option) value = option.Value;
                return c.Operator == ConditionOperator.Null ? value == null :
                    c.Operator == ConditionOperator.Equal && Equals(value, c.Values[0]);
            }
            var checks = filter.Conditions.Select(Condition).Concat(filter.Filters.Select(f => Match(row, f)));
            return filter.FilterOperator == LogicalOperator.And ? checks.All(x => x) : checks.Any(x => x);
        }
    }
}
