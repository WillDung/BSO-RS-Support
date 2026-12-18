using System.Reflection;
using Microsoft.Crm.Sdk.Messages;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Messages;
using Microsoft.Xrm.Sdk.Metadata;
using Microsoft.Xrm.Sdk.Query;
using os_sr_cact;

internal static partial class Program
{
    private static readonly Guid Org = Guid.NewGuid();
    private const string Mail = "organizer@example.invalid";
    public static void HostTests(Assembly? package = null)
    {
        var count = 0;
        void Assert(bool condition)
        {
            if (!condition) throw new Exception($"host check {count+1}");
            count++;
        }
        foreach(var scenario in new[] { "dedicated", "admin", "ordinary" })
        foreach(var onsite in new[] { true, false })
        {
            var f = new Fixture(allowLegacyOutcomes:false);
            var db = f.Service;
            var service = new HostAccess(db);
            var ctx = HostContext.Create("os_sr_flowbook", Org);
            var provider = new HostProvider(ctx,service);
            IPlugin Create(Type source) => (IPlugin)Activator.CreateInstance(
                package?.GetType(source.FullName!,true) ?? source)!;
            var plugin = Create(typeof(FlowBookingPlugin));
            var p = ctx.InputParameters;
            p["OperationId"]=Guid.NewGuid(); p["CandidateId"]=Candidate; p["TaId"]=Ta;
            p["Mode"]=onsite ? "onsite" : "online";
            if (onsite) p["Room"]=Room.ToString("D");
            var start=DateTime.UtcNow.Date.AddDays(3).AddHours(4);
            p["StartUtc"]=start; p["EndUtc"]=start.AddHours(1);
            void Config(string name,string value)
            {
                var id=db.Create(new Entity("environmentvariabledefinition") {
                    ["schemaname"]=name, ["statecode"]=new OptionSetValue(0) });
                db.Create(new Entity("environmentvariablevalue") {
                    ["environmentvariabledefinitionid"]=id, ["statecode"]=new OptionSetValue(0), ["value"]=value });
            }
            var admin = scenario=="ordinary" ? Guid.NewGuid() : Actor;
            var ordinary = scenario=="ordinary" ? Actor : Guid.NewGuid();
            var dedicated = scenario=="dedicated";
            if(!dedicated) service.writer=admin;
            var normal=$"v2|enabled=true|organizationId={Org:D}|firstActor={ordinary:D}|secondActor={admin:D}";
            Config("os_sr_ncrcfg",normal);
            foreach(var key in new[] { $"CAND-{Candidate:D}-R01", $"TA-{Ta:D}", $"ROOM-{Room:D}" })
                db.Create(new Entity("os_sr_bklk") { ["os_sr_bklk_key"]=key });
            string Run(string command)
            {
                p["Command"]=command;
                p["EvidenceId"]=service.Publish(p);
                if(service.Event) p["EventId"]="synthetic";
                ctx.OutputParameters.Clear();
                db.Transaction(()=>plugin.Execute(provider));
                return (string)ctx.OutputParameters["State"];
            }
            void Reject()
            {
                try { Run("Claim"); throw new Exception("unsafe host"); }
                catch (InvalidPluginExecutionException) { Assert(db.Count("os_sr_intv")==0); }
            }
            Reject();
            Assert(FlowRuntime.Manual(service,ctx)==null);
            Config("os_sr_flowcfg","bad");
            Reject();
            var config=db.GetByValue("environmentvariablevalue","value","bad");
            void Configure(string value)
            {
                var row=db.Get("environmentvariablevalue",config.Id);
                row["value"]=value;
                db.Update(row);
            }
            void Mode(string mode)
            {
                Configure(mode=="disabled" ? $"v1|{Org:D}|disabled" : dedicated
                    ? $"v2|{Org:D}|{mode}|{service.writer:D}"
                    : $"v3|{Org:D}|{mode}|{admin:D}|trusted-admin|{service.WriterObject:D}");
            }
            Mode("disabled"); Reject();
            Mode("enrolled"); Reject();
            Assert(FlowRuntime.Manual(service,ctx)!=null);
            Mode("booking"); Reject();
            service.ProofEnabled=true;
            service.OnlineAllowed=true;
            Mode("disabled"); Reject();
            Mode("enrolled"); Reject();
            foreach(var bad in new[]{
                $"v2|{Org:D}|booking|{admin:D}",
                $"v2|{Org:D}|booking|{ordinary:D}",
                $"v3|{Org:D}|booking|{admin:D}|trusted-admin|{Guid.NewGuid():D}",
                $"v3|{Org:D}|booking|{admin:D}|trusted-admin|{Guid.Empty:D}",
                $"v3|{Org:D}|booking|{admin:D}|trusted-admin",
                $"v3|{Org:D}|booking|{admin:D}|admin|{service.WriterObject:D}",
                $"v3|{Guid.NewGuid():D}|booking|{admin:D}|trusted-admin|{service.WriterObject:D}"
            }) { Configure(bad); Reject(); }
            var approved=service.writer;
            foreach(var impostor in new[]{ ordinary,Guid.NewGuid() })
            {
                service.writer=impostor;
                Configure($"v3|{Org:D}|booking|{impostor:D}|trusted-admin|{service.WriterObject:D}");
                Reject();
            }
            service.writer=approved;
            Mode("booking");
            service.writer=ordinary; Reject(); service.writer=approved;
            service.Disabled=true; Reject(); service.Disabled=false;
            if(!dedicated){service.NonInteractive=true; Reject(); service.NonInteractive=false;}
            var policy=db.GetByValue("environmentvariablevalue","value",normal);
            void SetNormal(string value)
            {
                var row=db.Get("environmentvariablevalue",policy.Id);
                row["value"]=value;
                db.Update(row);
            }
            SetNormal("v3"+normal.Substring(2)+$"|providerOperational=false|resultWriterUserId={approved:D}");
            Reject();
            SetNormal(normal);
            service.Delegated=true; Reject(); service.Delegated=false;
            service.Tampered=true; Reject(); service.Tampered=false;
            service.OtherRecord=true; Reject(); service.OtherRecord=false;
            service.BadSource=true; Reject(); service.BadSource=false;
            service.DenyCareer=true; Reject(); service.DenyCareer=false;
            service.OtherOwner=true; Reject(); service.OtherOwner=false;
            service.WrongOrganization=true; Reject(); service.WrongOrganization=false;
            service.WrongWriter=true; Reject(); service.WrongWriter=false;
            service.Expired=true; Reject(); service.Expired=false;
            service.ForeignCareer=true; Reject(); service.ForeignCareer=false;
            service.MissingLink=true; Reject(); service.MissingLink=false;
            service.WrongOrganizer=true; Reject(); service.WrongOrganizer=false;
            service.WrongActor=true; Reject(); service.WrongActor=false;
            service.DenyAccess=true; Reject(); service.DenyAccess=false;
            service.StaleVersion=true; Reject(); service.StaleVersion=false;
            if(!onsite) { service.OnlineAllowed=false; Reject(); service.OnlineAllowed=true; }
            var competitor=Guid.NewGuid();
            db.Create(new Entity("os_sr_cand",competitor) {
                ["os_sr_cand_stat"]=new OptionSetValue(ActionRequest.Waiting) });
            db.Create(new Entity("os_sr_bklk") { ["os_sr_bklk_key"]=$"CAND-{competitor:D}-R01" });
            void Schedule(DateTime at)
            {
                var manual=HostContext.Create("os_sr_cact",Org);
                var args=manual.InputParameters;
                args["ActionType"]=ActionRequest.ManualScheduleAction;
                args["CorrelationId"]=Guid.NewGuid();
                args["CandidateId"]=competitor; args["ExpectedStatus"]=ActionRequest.Waiting;
                args["InterviewerId"]=Ta; args["LocationId"]=Room;
                args["StartAt"]=at; args["EndAt"]=at.AddHours(1);
                db.Transaction(()=>Create(typeof(ApplyCandidateAction)).Execute(new HostProvider(manual,service)));
            }
            // Exercise the real default manual entry before enrollment, then roll
            // the synthetic transaction back to avoid manufacturing unseeded schedules.
            Mode("disabled");
            var legacy=HostContext.Create("os_sr_cact",Org);
            var legacyArgs=legacy.InputParameters;
            legacyArgs["ActionType"]=ActionRequest.ManualScheduleAction;
            legacyArgs["CorrelationId"]=Guid.NewGuid();
            legacyArgs["CandidateId"]=competitor; legacyArgs["ExpectedStatus"]=ActionRequest.Waiting;
            legacyArgs["InterviewerId"]=Ta; legacyArgs["LocationId"]=Room;
            legacyArgs["StartAt"]=start; legacyArgs["EndAt"]=start.AddHours(1);
            try
            {
                db.Transaction(()=>{
                    Create(typeof(ApplyCandidateAction)).Execute(new HostProvider(legacy,service));
                    Assert(db.Count("os_sr_intv")==1 && db.Count("os_sr_bkrs")==0);
                    throw new OperationCanceledException();
                });
            }
            catch(OperationCanceledException) { Assert(db.Count("os_sr_intv")==0); }
            Mode("booking");
            Schedule(start.AddHours(-1));
            p["StartUtc"]=start.AddMinutes(-15);
            p["EndUtc"]=start.AddMinutes(45);
            try { Run("Claim"); throw new Exception("automatic overlap"); }
            catch(InvalidPluginExecutionException)
            { Assert(db.Count("os_sr_intv")==1 && db.Count("os_sr_csh")==1 && db.Count("os_sr_oprc")==1); }
            p["StartUtc"]=start; p["EndUtc"]=start.AddHours(1);
            competitor=Guid.NewGuid();
            db.Create(new Entity("os_sr_cand",competitor) {
                ["os_sr_cand_stat"]=new OptionSetValue(ActionRequest.Waiting) });
            db.Create(new Entity("os_sr_bklk") { ["os_sr_bklk_key"]=$"CAND-{competitor:D}-R01" });
            Assert(Run("Claim")=="DispatchOnce");
            try { db.Transaction(()=>plugin.Execute(provider)); throw new Exception("evidence replay"); }
            catch(InvalidPluginExecutionException) { Assert(db.Count("os_sr_intv")==2); }
            try { Schedule(start.AddMinutes(15)); throw new Exception("manual overlap"); }
            catch(InvalidPluginExecutionException ex) when(ex.Message.Contains("RESERVATION_CONFLICT"))
            { Assert(db.Count("os_sr_intv")==2 && db.Count("os_sr_csh")==1); }
            Schedule(start.AddHours(1));
            Assert(db.Count("os_sr_intv")==3);
            Assert(Run("Claim")=="ReconciliationRequired");
            Assert(Run("Uncertain")=="ReconciliationRequired");
            Mode("enrolled");
            service.Event=true;
            service.OtherOwner=true;
            try { Run("Observe"); throw new Exception("lost actor access after claim"); }
            catch(InvalidPluginExecutionException) { Assert(db.Count("os_sr_csh")==2); }
            service.OtherOwner=false;
            service.BadTransaction=true;
            Assert(Run("Observe")=="ReconciliationRequired");
            service.BadTransaction=false;
            if(onsite)
            {
                service.PendingRoom=true;
                Assert(Run("Observe")=="RoomPending");
                Assert(Run("Complete")=="ReconciliationRequired");
                service.PendingRoom=false;
            }
            Assert(Run("Observe")=="Verified");
            service.DenyCareer=true;
            try { Run("Complete"); throw new Exception("lost Career access"); }
            catch(InvalidPluginExecutionException) { Assert(db.Count("os_sr_csh")==2); }
            service.DenyCareer=false;
            Assert(Run("Complete")=="Confirmed");
            Assert(Run("Complete")=="Confirmed");
            Assert(db.Count("os_sr_csh")==3 && db.Count("os_sr_oprc")==4);
            var store = new DataverseStore(service,ctx,provider,"RecordPass",_=>{},new UnavailableRound1AvailabilityProvider());
            var active=store.GetCurrentRound1Schedule(Candidate);
            Assert(active!=null && active.LocationId==(onsite ? Room : (Guid?)null));
            foreach(var action in new[]{"RequestReschedule","CancelRound1"})
            {
                var change=HostContext.Create("os_sr_cact",Org);
                var args=change.InputParameters;
                args["ActionType"]=action; args["CandidateId"]=Candidate; args["ExpectedStatus"]=ActionRequest.Scheduled;
                args["Reason"]="synthetic"; args["CorrelationId"]=Guid.NewGuid();
                if(action=="RequestReschedule")
                {
                    args["StartAt"]=start.AddDays(1); args["EndAt"]=start.AddDays(1).AddHours(1);
                    args["InterviewerId"]=Ta; args["LocationId"]=Room;
                }
                try
                {
                    db.Transaction(()=>Create(typeof(ApplyCandidateAction)).Execute(new HostProvider(change,service)));
                    throw new Exception("unverified external change");
                }
                catch(InvalidPluginExecutionException ex) when(ex.Message.Contains("EXTERNAL_SCHEDULE_RECONCILIATION_REQUIRED"))
                { Assert(db.Count("os_sr_csh")==3 && db.Count("os_sr_oprc")==4); }
            }
            if(!onsite)
            {
                var row=db.Get("os_sr_intv",active!.Id);
                row["os_sr_intv_evt"]="";
                db.Update(row);
                try { store.GetCurrentRound1Schedule(Candidate); throw new Exception("false online"); }
                catch(OperationError) { count++; }
            }
        }
        Console.WriteLine($"Default host passed {count} checks");
    }

    private class HostContext : DispatchProxy
    {
        private string message = "";
        private Guid organization;
        internal Guid User = Actor;
        internal Guid Initiator = Actor;
        internal int Depth = 1;
        private readonly ParameterCollection input = new();
        private readonly ParameterCollection output = new();
        internal static IPluginExecutionContext Create(string message, Guid organization)
        {
            var context = DispatchProxy.Create<IPluginExecutionContext, HostContext>();
            var proxy = (HostContext)(object)context;
            proxy.message = message;
            proxy.organization = organization;
            return context;
        }
        protected override object? Invoke(MethodInfo? method, object?[]? args) => method?.Name switch
        {
            "get_MessageName" => message, "get_OrganizationId" => organization,
            "get_UserId" => User, "get_InitiatingUserId" => Initiator,
            "get_IsInTransaction" => true, "get_Stage" => 30, "get_Mode" => 0,
            "get_Depth" => Depth, "get_InputParameters" => input, "get_OutputParameters" => output,
            _ => method?.ReturnType.IsValueType == true ? Activator.CreateInstance(method.ReturnType) : null
        };
    }

    private sealed class HostProvider : IServiceProvider, IOrganizationServiceFactory, ITracingService
    {
        private readonly IPluginExecutionContext context;
        private readonly HostAccess service;
        internal HostProvider(IPluginExecutionContext context, HostAccess service)
        { this.context = context; this.service = service; }
        public object? GetService(Type type) => type == typeof(IPluginExecutionContext) ? context :
            type == typeof(IOrganizationServiceFactory) || type == typeof(ITracingService) ? this : null;
        public IOrganizationService CreateOrganizationService(Guid? userId)
        {
            if (userId != null && userId != context.InitiatingUserId) throw new Exception("unexpected SDK identity");
            if(userId == null || context.MessageName != "os_sr_flowbook") return service;
            var caller = DispatchProxy.Create<IOrganizationService, ReadOnlyActor>();
            ((ReadOnlyActor)(object)caller).Source = service;
            return caller;
        }
        public void Trace(string format, params object[] args) { }
    }

    private class ReadOnlyActor : DispatchProxy
    {
        internal HostAccess Source = null!;
        protected override object? Invoke(MethodInfo? method, object?[]? args)
        {
            if(method?.Name == "Retrieve" && args![0] is string table &&
                table is "systemuser" or "os_sr_cand" or "os_sr_ta" or "os_sr_loc" or "os_sr_lgcar")
            {
                if(Source.DenyCareer && table=="os_sr_lgcar") throw new UnauthorizedAccessException();
                return Source.Retrieve(table,(Guid)args[1]!, (ColumnSet)args[2]!);
            }
            if(method?.Name=="Execute" && args![0] is RetrieveAttributeRequest request)
                return Source.Execute(request);
            throw new UnauthorizedAccessException("No direct BSO persistence");
        }
    }

    private sealed class HostAccess(FakeOrganizationService inner) : IOrganizationService
    {
        internal bool BadSource, DenyCareer, OtherOwner;
        internal bool ProofEnabled, WrongActor, Event, OnlineAllowed;
        internal bool WrongWriter, Expired, ForeignCareer, MissingLink, BadTransaction, PendingRoom, WrongOrganization;
        internal Guid writer = Guid.NewGuid();
        private readonly Guid principal = Guid.NewGuid(), alternate = Guid.NewGuid();
        internal Guid WriterObject => writer==Actor ? principal : alternate;
        internal bool Disabled, NonInteractive, Delegated, Tampered, OtherRecord;
        internal bool WrongOrganizer, DenyAccess, StaleVersion;
        public Guid Create(Entity entity) => inner.Create(entity);
        public void Update(Entity entity) => inner.Update(entity);
        public void Delete(string entityName, Guid id) => inner.Delete(entityName, id);
        public void Associate(string entityName, Guid id, Relationship relationship, EntityReferenceCollection entities) =>
            inner.Associate(entityName, id, relationship, entities);
        public void Disassociate(string entityName, Guid id, Relationship relationship, EntityReferenceCollection entities) =>
            inner.Disassociate(entityName, id, relationship, entities);
        public EntityCollection RetrieveMultiple(QueryBase query)
        {
            var q=(QueryExpression)query;
            var results=inner.RetrieveMultiple(query);
            if(q.EntityName=="os_sr_intv" && q.Criteria.Conditions.Any(c=>c.AttributeName=="os_sr_intv_rnd"))
            {
                var id=(Guid)q.Criteria.Conditions.Single(c=>c.AttributeName=="os_sr_intv_cand").Values[0];
                var state=q.Criteria.Filters.Count>0?ActionRequest.ScheduleActive:
                    (int)q.Criteria.Conditions.Single(c=>c.AttributeName=="os_sr_intv_stat").Values[0];
                return new EntityCollection(inner.RetrieveMultiple(new QueryExpression("os_sr_intv")).Entities
                    .Where(e=>e.GetAttributeValue<EntityReference>("os_sr_intv_cand")?.Id==id &&
                        e.GetAttributeValue<OptionSetValue>("os_sr_intv_stat")?.Value==state).ToList());
            }
            return results;
        }
        public Entity Retrieve(string table, Guid id, ColumnSet columns)
        {
            if (table=="systemuser") return new Entity(table,id) { ["azureactivedirectoryobjectid"]=id==Actor?principal:alternate,
                ["internalemailaddress"]=Mail, ["isdisabled"]=Disabled && id==writer,
                ["accessmode"]=new OptionSetValue(NonInteractive?4:0) };
            var row=inner.Retrieve(table,id,columns);
            row["statecode"]=new OptionSetValue(0);
            row["ownerid"]=new EntityReference("systemuser",OtherOwner?Guid.NewGuid():Actor);
            if(!MissingLink) row["os_sr_cand_lgcar"]=new EntityReference("os_sr_lgcar",Career);
            row["os_sr_lgcar_ctry"]=ForeignCareer?"XX":"VN";
            row["os_sr_lgcar_extid"]="0000000001";
            row["os_sr_lgcar_ttl"]="Synthetic";
            row["os_sr_lgcar_url"]=BadSource?"https://www.lego.com.invalid/en-us/careers/job/test":
                "https://www.lego.com/en-us/careers/job/synthetic-test";
            row["os_sr_cand_eml"]="candidate@example.invalid";
            row["os_sr_ta_eml"]="ta@example.invalid";
            row["os_sr_loc_rmeml"]="room@example.invalid";
            return row;
        }
        public OrganizationResponse Execute(OrganizationRequest request)
        {
            if(request is RetrievePrincipalAccessRequest access)
            {
                if(access.Principal.Id!=Actor) throw new Exception("wrong actor");
                var response=new RetrievePrincipalAccessResponse();
                response.Results["AccessRights"]=DenyAccess ? AccessRights.None : AccessRights.ReadAccess;
                return response;
            }
            if(request is RetrieveAttributeRequest)
            {
                var lookup=new LookupAttributeMetadata { Targets=["os_sr_loc"],
                    RequiredLevel=new AttributeRequiredLevelManagedProperty(OnlineAllowed ?
                        AttributeRequiredLevel.None : AttributeRequiredLevel.ApplicationRequired) };
                var response=new RetrieveAttributeResponse();
                response.Results["AttributeMetadata"]=lookup;
                return response;
            }
            return inner.Execute(request);
        }
        internal Guid Publish(ParameterCollection request)
        {
            if(!ProofEnabled) return Guid.NewGuid();
            var r=new Dictionary<string,object>();
            foreach(var key in new[]{"OperationId","CandidateId","TaId","StartUtc","EndUtc","Command"}) r[key]=request[key];
            bool onsite=request.Contains("Room");
            r["RoomId"]=onsite ? Room : Guid.Empty;
            r["ActorId"]=WrongActor?Guid.NewGuid():Actor; r["OrganizationId"]=WrongOrganization?Guid.NewGuid():Org;
            r["CareerId"]=Career;
            r["Online"]=!onsite; r["IsOrganizer"]=true;
            r["OrganizerObjectId"]=WrongOrganizer?Guid.NewGuid():principal;
            r["Organizer"]=Mail; r["CheckedUtc"]=DateTime.UtcNow.AddMinutes(Expired?-6:0);
            r["CandidateVersion"]=inner.Get("os_sr_cand",Candidate).RowVersion;
            r["CareerVersion"]=inner.Get("os_sr_lgcar",Career).RowVersion;
            r["TaVersion"]=StaleVersion?"stale":inner.Get("os_sr_ta",Ta).RowVersion;
            r["RoomVersion"]=inner.Get("os_sr_loc",Room).RowVersion;
            r["Matches"]=Event?1:0; r["TaFree"]=!Event; r["RoomFree"]=!Event;
            r["EventId"]="synthetic"; r["Transaction"]=BadTransaction?Guid.NewGuid():request["OperationId"];
            r["EventStartUtc"]=request["StartUtc"]; r["EventEndUtc"]=request["EndUtc"];
            r["Cancelled"]=false; r["EventOrganizer"]=Mail;
            r["RequiredCandidate"]="candidate@example.invalid"; r["RequiredTa"]="ta@example.invalid";
            r["Resource"]="room@example.invalid"; r["AttendeeCount"]=onsite?3:2;
            r["Teams"]=!onsite; r["RoomAccepted"]=!PendingRoom;
            if(OtherRecord) r["CandidateId"]=Guid.NewGuid();
            var author=new EntityReference("systemuser",WrongWriter?Guid.NewGuid():writer);
            var proof=new Entity("os_sr_bkev"){
                ["createdby"]=author, ["modifiedby"]=Tampered?new EntityReference("systemuser",Guid.NewGuid()):author,
                ["createdon"]=DateTime.UtcNow, ["os_sr_bkev_data"]=System.Text.Json.JsonSerializer.Serialize(r)
            };
            if(Delegated) proof["createdonbehalfby"]=new EntityReference("systemuser",Actor);
            return inner.Create(proof);
        }
    }
}
