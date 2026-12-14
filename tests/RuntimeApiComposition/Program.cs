using System.Reflection;
using Microsoft.Crm.Sdk.Messages;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Query;
using os_sr_avqg;
using os_sr_avqg.BookingRuntime;

internal static class Program
{
    private static readonly Guid Actor = Guid.Parse("10000000-0000-0000-0000-000000000001");
    private static readonly Guid Writer = Guid.Parse("10000000-0000-0000-0000-000000000002");
    private static readonly Guid Org = Guid.Parse("10000000-0000-0000-0000-000000000003");
    private static readonly Guid Candidate = Guid.Parse("10000000-0000-0000-0000-000000000004");
    private static readonly Guid Scope = Guid.Parse("10000000-0000-0000-0000-000000000005");
    private static readonly Guid Role = Guid.Parse("10000000-0000-0000-0000-000000000006");
    private static int assertions;

    private static void Main()
    {
        var sdk = new Sdk();
        var context = Context.New();
        var settings = Settings();
        var composition = new DataverseBookingApiComposition(settings);
        var dependencies = composition.Create(sdk, sdk, context);
        var caller = new AuthenticatedBookingCaller(Actor);
        var resolved = dependencies.Authorization.Resolve(caller, Candidate);
        Check(resolved.ScopeId == Scope && resolved.CandidateRowVersion == "v1",
            "authorized caller and scope resolved from server binding");
        settings.ScopeResolver = new DataverseBookingScopeLoader(Org, Actor, Candidate, Scope);
        context.InputParameters["ScopeId"] = Guid.NewGuid();
        Check(dependencies.Authorization.Resolve(caller, Candidate).ScopeId == Scope && sdk.ScopeReads == 1,
            "scope comes only from the server binding and a fresh caller read");
        sdk.ScopeVersion = "v2";
        Reject(() => dependencies.Authorization.Resolve(caller, Candidate), "BOOKING_AUTHORIZATION_REQUIRED");
        sdk.ScopeVersion = null;
        Reject(() => dependencies.Authorization.Resolve(caller, Candidate), "BOOKING_AUTHORIZATION_REQUIRED");
        sdk.ScopeVersion = "v1";
        foreach (var invalid in new[]
        {
            new DataverseBookingScopeLoader(Guid.NewGuid(), Actor, Candidate, Scope),
            new DataverseBookingScopeLoader(Org, Writer, Candidate, Scope),
            new DataverseBookingScopeLoader(Org, Actor, Guid.NewGuid(), Scope),
            new DataverseBookingScopeLoader(Org, Actor, Candidate, Guid.Empty)
        })
        {
            settings.ScopeResolver = invalid;
            Reject(() => dependencies.Authorization.Resolve(caller, Candidate), "BOOKING_AUTHORIZATION_REQUIRED");
        }
        settings.ScopeResolver = new DataverseBookingScopeLoader(Org, Actor, Candidate, Scope);
        sdk.WriteAccess = false;
        Reject(() => dependencies.Authorization.Resolve(caller, Candidate), "BOOKING_AUTHORIZATION_REQUIRED");
        sdk.WriteAccess = true;
        sdk.RoleAccess = false;
        Reject(() => dependencies.Authorization.Resolve(caller, Candidate), "BOOKING_AUTHORIZATION_REQUIRED");
        sdk.RoleAccess = true;
        Reject(() => dependencies.Authorization.Resolve(caller, Guid.NewGuid()), "BOOKING_AUTHORIZATION_REQUIRED");
        BookingScopeEvidence? current = Evidence();
        settings.ScopeResolver = new ServerBookingApiScopeResolver(_ => current);
        Check(dependencies.Authorization.Resolve(caller, Candidate).ScopeId == Scope, "fresh scope");
        foreach (var invalid in new BookingScopeEvidence?[]
        {
            null, new(Guid.NewGuid(), Actor, Candidate, "v1", Scope),
            new(Org, Writer, Candidate, "v1", Scope),
            new(Org, Actor, Guid.NewGuid(), "v1", Scope),
            new(Org, Actor, Candidate, "v0", Scope),
            new(Org, Actor, Candidate, "v1", Guid.Empty)
        })
        {
            current = invalid;
            Reject(() => dependencies.Authorization.Resolve(caller, Candidate), "BOOKING_AUTHORIZATION_REQUIRED");
        }
        settings.ScopeResolver = new ServerBookingApiScopeResolver(_ => throw new Exception("private detail"));
        Reject(() => dependencies.Authorization.Resolve(caller, Candidate), "BOOKING_AUTHORIZATION_REQUIRED");
        Check(sdk.CommandCalls == 0, "scope failures do not dispatch commands");
        settings.ScopeResolver = null;
        Reject(() => composition.Create(sdk, sdk, context), "BOOKING_API_DISABLED");
        settings.ScopeResolver = new ServerBookingApiScopeResolver(id => id == Candidate ? Evidence() : null);
        settings.Enabled = false;
        Reject(() => composition.Create(sdk, sdk, context), "BOOKING_API_DISABLED");
        settings.Enabled = true;

        var start = DateTime.UtcNow.Date.AddDays(2).AddHours(10);
        var operation = Guid.NewGuid();
        var command = new CalendarBookingCommand(operation, Candidate, "v1", InterviewMode.Online,
            start, start.AddMinutes(30));
        dependencies.Intents.CreateOrRead(caller, command);
        Check(sdk.LastCommand == "Begin", "new intent dispatches Begin through SDK");
        ((IBookingTransactionalIntentVerifier)dependencies.Intents).VerifyExisting(caller, command);
        Check(sdk.LastCommand == "Verify", "replay dispatches Verify through SDK");
        sdk.WrongReplay = true;
        Reject(() => ((IBookingTransactionalIntentVerifier)dependencies.Intents)
            .VerifyExisting(caller, command), "BOOKING_COMMAND_RESULT_INVALID");
        sdk.WrongReplay = false;

        sdk.Intent = new Entity("os_sr_intv", Guid.NewGuid())
        {
            ["os_sr_intv_cand"] = new EntityReference("os_sr_cand", Candidate),
            ["ownerid"] = new EntityReference("systemuser", Actor),
            ["os_sr_intv_scop"] = Scope.ToString("D"),
            ["os_sr_intv_idem"] = operation.ToString("D"),
            ["os_sr_intv_bkst"] = new OptionSetValue(10),
            ["os_sr_intv_mod"] = new OptionSetValue(1),
            ["os_sr_intv_cvrv"] = "v1",
            ["os_sr_intv_strt"] = start,
            ["os_sr_intv_end"] = start.AddMinutes(30)
        };
        var status = dependencies.StatusReader.ReadOperation(caller, Candidate, operation, Scope);
        Check(status?.State == "Pending" && !status.CandidateTransitionCommitted,
            "status reflects persisted requested intent");
        sdk.Intent["os_sr_intv_scop"] = Guid.NewGuid().ToString("D");
        Reject(() => dependencies.StatusReader.ReadOperation(caller, Candidate, operation, Scope),
            "BOOKING_PERSISTENCE_MISMATCH");
        sdk.Intent["os_sr_intv_scop"] = Scope.ToString("D");
        Reject(() => dependencies.StatusReader.ReadOperation(caller, Candidate, Guid.NewGuid(), Scope),
            "BOOKING_PERSISTENCE_MISMATCH");
        Reject(() => dependencies.StatusReader.ReadOperation(new AuthenticatedBookingCaller(Guid.NewGuid()),
            Candidate, operation, Scope), "BOOKING_PERSISTENCE_MISMATCH");
        Reject(() => dependencies.StatusReader.ReadOperation(caller, Guid.NewGuid(), operation, Scope),
            "BOOKING_PERSISTENCE_MISMATCH");
        sdk.MoreIntents = true;
        Reject(() => dependencies.StatusReader.ReadOperation(caller, Candidate, operation, Scope),
            "BOOKING_PERSISTENCE_MISMATCH");
        sdk.MoreIntents = false;
        sdk.Intent["os_sr_intv_bkst"] = new OptionSetValue(14);
        Reject(() => dependencies.StatusReader.FindActiveOperation(caller, Candidate, Scope),
            "BOOKING_PERSISTENCE_MISMATCH");
        sdk.Intent["os_sr_intv_bkst"] = new OptionSetValue(10);
        sdk.Intent["ownerid"] = new EntityReference("systemuser", Guid.NewGuid());
        Reject(() => dependencies.StatusReader.ReadOperation(caller, Candidate, operation, Scope),
            "BOOKING_PERSISTENCE_MISMATCH");
        sdk.Intent["ownerid"] = new EntityReference("systemuser", Actor);
        var factory = new ServiceFactory(sdk);
        var dispatchContext = Context.New(new ParameterCollection
        {
            ["Method"] = "getStatus", ["CandidateId"] = Candidate, ["OperationId"] = operation
        });
        var dispatcher = new BookingApiDispatcher(composition, Writer);
        var commandsBeforeStatus = sdk.CommandCalls;
        var response = (CandidateBookingResultV1)dispatcher.Execute(dispatchContext, factory);
        Check(response.State == "Pending" && response.OperationId == operation &&
            factory.Identities.SequenceEqual(new Guid?[] { Actor, Writer }) &&
            sdk.CommandCalls == commandsBeforeStatus,
            "status dispatch uses caller and writer separately without dispatching a mutation");
        sdk.WriteAccess = false;
        Reject(() => dispatcher.Execute(dispatchContext, factory), "BOOKING_AUTHORIZATION_REQUIRED");
        sdk.WriteAccess = true;
        dispatchContext.InputParameters["OperationId"] = Guid.NewGuid();
        Reject(() => dispatcher.Execute(dispatchContext, factory), "BOOKING_PERSISTENCE_MISMATCH");
        sdk.Intent = null;
        Check(dependencies.StatusReader.ReadOperation(caller, Candidate, operation, Scope) == null,
            "missing status is unresolved, not proof of no mutation");
        dispatchContext.InputParameters["OperationId"] = operation;
        Reject(() => dispatcher.Execute(dispatchContext, factory), "BOOKING_OPERATION_NOT_FOUND");
        Check(sdk.CommandCalls == commandsBeforeStatus, "missing outcome never triggers a retry");

        var intent = new IntentDouble();
        var auth = new AuthDouble();
        var statusDouble = new StatusDouble(command);
        var grant = new GrantDouble();
        var service = new CandidateBookingContractService(auth,
            statusDouble, new CoordinatorDouble(), grant, 7, true, intent,
            () => start.AddDays(-1));
        var request = new CandidateBookingSubmitV1(operation, Candidate, "v1", "token",
            "Online", start, start.AddMinutes(30));
        var replay = service.Submit(caller, request);
        Check(replay.State == "Pending" && intent.Verified == 1 && intent.Created == 0,
            "exact replay verifies existing durable bindings without consuming a grant");
        intent.Fail = true;
        Reject(() => service.Submit(caller, request), "REPLAY_BINDING_INVALID");
        intent.Fail = false;
        auth.Waiting = true;
        statusDouble.Exists = false;
        intent.AfterCreate = () => statusDouble.Exists = true;
        var created = service.Submit(caller, request);
        Check(created.State == "Pending" && grant.Consumed == 1 && intent.Created == 1,
            "new submission returns persisted intent after grant consumption");
        statusDouble.Exists = false;
        intent.AfterCreate = () => { statusDouble.Exists = true; statusDouble.Mismatch = true; };
        Reject(() => service.Submit(caller, request), "BOOKING_PERSISTENCE_MISMATCH");
        Console.WriteLine($"PASS: {assertions} API composition assertions");
    }

    private static BookingApiSettings Settings() => new()
    {
        Enabled = true, SchemaApproved = true, IdentityBound = true, UniqueGrantKeyConfigured = true,
        OrganizationId = Org, ActorId = Actor, WriterId = Writer, RoleId = Role,
        ScopeResolver = new ServerBookingApiScopeResolver(id => id == Candidate ? Evidence() : null), WaitingStatus = 7, ScheduledStatus = 8,
        OnlineModeValue = 1, OnsiteModeValue = 2, ActiveScheduleStatus = 3,
        AllowedModes = new[] { InterviewMode.Online }, AllowedDurations = new[] { 30 },
        StateValues = new Dictionary<string, int>
        {
            ["Requested"] = 10, ["ProviderAttemptStarted"] = 11, ["ExternalCreated"] = 12,
            ["Confirmed"] = 13, ["Failed"] = 14, ["Indeterminate"] = 15,
            ["ReconciliationRequired"] = 16
        }
    };

    private static void Check(bool value, string message)
    {
        if (!value) throw new Exception(message);
        assertions++;
    }
    private static void Reject(Action action, string message)
    {
        try { action(); } catch (CandidateBookingContractException error)
        { Check(error.Message == message, message); return; }
        throw new Exception("Expected " + message);
    }

    private static BookingScopeEvidence Evidence() => new(Org, Actor, Candidate, "v1", Scope);

    private sealed class Sdk : IOrganizationService
    {
        public bool WriteAccess = true, RoleAccess = true, WrongReplay, MoreIntents;
        public string LastCommand = "";
        public int CommandCalls;
        public Entity? Intent;
        public int ScopeReads;
        public string? ScopeVersion = "v1";
        public Entity Retrieve(string table, Guid id, ColumnSet columns)
        {
            if (table == "os_sr_cand" && columns.Columns.SequenceEqual(new[] { "versionnumber" }))
            {
                ScopeReads++;
                return new Entity(table, id) { RowVersion = ScopeVersion ?? throw new Exception("private") };
            }
            return new Entity(table, id) { RowVersion = "v1", ["os_sr_cand_stat"] = new OptionSetValue(7) };
        }
        public EntityCollection RetrieveMultiple(QueryBase query)
        {
            var table = ((QueryExpression)query).EntityName;
            var rows = new EntityCollection();
            if (table == "role" && RoleAccess) rows.Entities.Add(new Entity("role", Role));
            if (table == "os_sr_intv" && Intent != null) rows.Entities.Add(Intent);
            if (table == "os_sr_intv") rows.MoreRecords = MoreIntents;
            return rows;
        }
        public OrganizationResponse Execute(OrganizationRequest request)
        {
            if (request is RetrievePrincipalAccessRequest)
            {
                var response = new RetrievePrincipalAccessResponse();
                response.Results["AccessRights"] = WriteAccess ? AccessRights.WriteAccess : AccessRights.ReadAccess;
                return response;
            }
            CommandCalls++;
            LastCommand = (string)request["Command"];
            var result = new OrganizationResponse();
            result.Results["Replay"] = LastCommand == "Verify" && !WrongReplay;
            result.Results["ScheduleId"] = Guid.NewGuid();
            return result;
        }
        public Guid Create(Entity entity) => throw new NotSupportedException();
        public void Update(Entity entity) => throw new NotSupportedException();
        public void Delete(string entityName, Guid id) => throw new NotSupportedException();
        public void Associate(string entityName, Guid entityId, Relationship relationship,
            EntityReferenceCollection relatedEntities) => throw new NotSupportedException();
        public void Disassociate(string entityName, Guid entityId, Relationship relationship,
            EntityReferenceCollection relatedEntities) => throw new NotSupportedException();
    }

    private class Context : DispatchProxy
    {
        private ParameterCollection input = new();
        public static IPluginExecutionContext New(ParameterCollection? input = null)
        {
            var value = Create<IPluginExecutionContext, Context>();
            ((Context)(object)value).input = input ?? new ParameterCollection();
            return value;
        }
        protected override object? Invoke(MethodInfo? method, object?[]? args) => method?.Name switch
        {
            "get_OrganizationId" => Org, "get_InitiatingUserId" => Actor, "get_UserId" => Writer,
            "get_MessageName" => "os_sr_bkapi", "get_Stage" => 30, "get_Mode" => 0,
            "get_Depth" => 1, "get_IsInTransaction" => true,
            "get_InputParameters" => input,
            _ => throw new NotSupportedException(method?.Name)
        };
    }

    private sealed class ServiceFactory : IOrganizationServiceFactory
    {
        private readonly IOrganizationService service;
        public readonly List<Guid?> Identities = new();
        public ServiceFactory(IOrganizationService service) => this.service = service;
        public IOrganizationService CreateOrganizationService(Guid? userId)
        {
            Identities.Add(userId);
            return service;
        }
    }

    private sealed class AuthDouble : ICandidateBookingAuthorizationStore
    {
        public bool Waiting;
        public CandidateBookingAuthorization Resolve(AuthenticatedBookingCaller caller, Guid candidateId) =>
            new(caller.ActorId, candidateId, Scope, Waiting ? 7 : 8, Waiting ? "v1" : "changed",
                new[] { InterviewMode.Online }, new[] { 30 });
    }
    private sealed class StatusDouble : IBookingOperationStatusReader
    {
        private readonly CalendarBookingCommand command;
        public bool Exists = true, Mismatch;
        public StatusDouble(CalendarBookingCommand command) => this.command = command;
        public CandidateBookingOperationStatus? FindActiveOperation(AuthenticatedBookingCaller caller,
            Guid candidateId, Guid scopeId) => null;
        public CandidateBookingOperationStatus? ReadOperation(AuthenticatedBookingCaller caller,
            Guid candidateId, Guid operationId, Guid scopeId) => !Exists ? null : new(Actor, Scope, Candidate,
                command.OperationId, Mismatch ? "incorrect" : command.ExpectedCandidateRowVersion,
                command.Mode, "Pending", false, null, command.SelectedStartUtc, command.SelectedEndUtc, null);
    }
    private sealed class IntentDouble : IBookingTransactionalIntentWriter, IBookingTransactionalIntentVerifier
    {
        public int Created, Verified;
        public bool Fail;
        public Action? AfterCreate;
        public void CreateOrRead(AuthenticatedBookingCaller caller, CalendarBookingCommand command)
        {
            Created++;
            AfterCreate?.Invoke();
        }
        public void VerifyExisting(AuthenticatedBookingCaller caller, CalendarBookingCommand command)
        {
            Verified++;
            if (Fail) throw new CandidateBookingContractException("REPLAY_BINDING_INVALID");
        }
    }
    private sealed class CoordinatorDouble : ICalendarBookingCoordinatorFactory
    {
        public CalendarBookingCoordinator Create(AuthenticatedBookingCaller caller) => throw new Exception("Provider forbidden");
    }
    private sealed class GrantDouble : IBookingCapabilityGrantStore
    {
        public int Consumed;
        public string Issue(AuthenticatedBookingCaller caller, CandidateBookingAuthorization authorization,
            DateTime expiresAtUtc, DateTime nowUtc) => throw new Exception("Grant forbidden");
        public bool TryConsume(string token, AuthenticatedBookingCaller caller,
            CandidateBookingAuthorization authorization, InterviewMode mode, int durationMinutes,
            Guid operationId, DateTime nowUtc) { Consumed++; return true; }
        public void Revoke(string token, AuthenticatedBookingCaller caller,
            CandidateBookingAuthorization authorization) => throw new Exception("Grant forbidden");
    }
}
