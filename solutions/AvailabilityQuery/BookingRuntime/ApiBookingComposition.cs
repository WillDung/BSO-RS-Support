using System;
using System.Collections.Generic;
using System.Linq;
using Microsoft.Xrm.Sdk;
using Microsoft.Crm.Sdk.Messages;
using Microsoft.Xrm.Sdk.Query;

namespace os_sr_avqg.BookingRuntime
{
    // Supplied by a future, independently reviewed host; none of these gates imply deployment.
    internal sealed class BookingApiSettings
    {
#if STAGE_B
        internal BookingApiSettings ForInvocation() => (BookingApiSettings)MemberwiseClone();
#endif
        internal bool Enabled { get; set; }
        internal bool SchemaApproved { get; set; }
        internal bool IdentityBound { get; set; }
        internal bool UniqueGrantKeyConfigured { get; set; }
        internal Guid OrganizationId { get; set; }
        internal Guid ActorId { get; set; }
        internal Guid WriterId { get; set; }
        internal Guid RoleId { get; set; }
        internal IBookingApiScopeResolver? ScopeResolver { get; set; }
        internal int WaitingStatus { get; set; }
        internal int ScheduledStatus { get; set; }
        internal int OnlineModeValue { get; set; }
        internal int OnsiteModeValue { get; set; }
        internal int ActiveScheduleStatus { get; set; }
        internal IReadOnlyList<InterviewMode> AllowedModes { get; set; } = Array.Empty<InterviewMode>();
        internal IReadOnlyList<int> AllowedDurations { get; set; } = Array.Empty<int>();
        internal IReadOnlyDictionary<string, int> StateValues { get; set; } =
            new Dictionary<string, int>();
    }

    // Must resolve and validate scope from server-owned Candidate/isolation evidence.
    internal interface IBookingApiScopeResolver
    {
        Guid Resolve(IOrganizationService callerService, IPluginExecutionContext context,
            Entity candidate);
    }

    // The host supplies trusted isolation evidence independently of the API request.
    // Reload on every authorization because a booking can change the Candidate version.
    internal sealed class BookingScopeEvidence
    {
        internal Guid OrganizationId { get; }
        internal Guid ActorId { get; }
        internal Guid CandidateId { get; }
        internal string CandidateVersion { get; }
        internal Guid ScopeId { get; }

        internal BookingScopeEvidence(Guid organizationId, Guid actorId, Guid candidateId,
            string candidateVersion, Guid scopeId) =>
            (OrganizationId, ActorId, CandidateId, CandidateVersion, ScopeId) =
            (organizationId, actorId, candidateId, candidateVersion, scopeId);
    }

    internal sealed class ServerBookingApiScopeResolver : IBookingApiScopeResolver
    {
        private readonly Func<Guid, BookingScopeEvidence?> load;

        internal ServerBookingApiScopeResolver(Func<Guid, BookingScopeEvidence?> load) =>
            this.load = load ?? throw new ArgumentNullException(nameof(load));

        public Guid Resolve(IOrganizationService callerService, IPluginExecutionContext context,
            Entity candidate)
        {
            if (callerService == null || context == null || context.OrganizationId == Guid.Empty ||
                context.InitiatingUserId == Guid.Empty || candidate == null ||
                candidate.LogicalName != "os_sr_cand" || candidate.Id == Guid.Empty ||
                string.IsNullOrWhiteSpace(candidate.RowVersion))
                return Guid.Empty;

            BookingScopeEvidence? evidence;
            try { evidence = load(candidate.Id); }
            catch (Exception) { return Guid.Empty; }

            return evidence != null && evidence.OrganizationId == context.OrganizationId &&
                evidence.ActorId == context.InitiatingUserId && evidence.CandidateId == candidate.Id &&
                evidence.CandidateVersion == candidate.RowVersion ? evidence.ScopeId : Guid.Empty;
        }
    }

    // Construct per server-approved binding. Never populate from InputParameters.
    // The host owns the scope assignment, Dataverse owns the current row version.
    internal sealed class DataverseBookingScopeLoader : IBookingApiScopeResolver
    {
        private readonly Guid organization, actor, candidateId, scope;

        internal DataverseBookingScopeLoader(Guid organization, Guid actor, Guid candidateId, Guid scope) =>
            (this.organization, this.actor, this.candidateId, this.scope) =
            (organization, actor, candidateId, scope);

        public Guid Resolve(IOrganizationService callerService, IPluginExecutionContext context, Entity candidate)
        {
            if (scope == Guid.Empty || context == null || candidate == null ||
                context.OrganizationId != organization || context.InitiatingUserId != actor ||
                candidate.Id != candidateId) return Guid.Empty;

            return new ServerBookingApiScopeResolver(id =>
            {
                var current = callerService.Retrieve("os_sr_cand", id, new ColumnSet("versionnumber"));
                if (current == null || current.LogicalName != "os_sr_cand" || current.Id != candidateId)
                    return null;
                return new BookingScopeEvidence(organization, actor, current.Id, current.RowVersion, scope);
            }).Resolve(callerService, context, candidate);
        }
    }

    internal sealed class DataverseBookingApiComposition : IBookingApiComposition
    {
        private readonly BookingApiSettings settings;

        internal DataverseBookingApiComposition(BookingApiSettings settings) =>
            this.settings = settings ?? throw new ArgumentNullException(nameof(settings));

        public BookingApiDependencies Create(IOrganizationService callerService,
            IOrganizationService writerService, IPluginExecutionContext context)
        {
            if (callerService == null || writerService == null || context == null ||
                !settings.Enabled || !settings.SchemaApproved || !settings.IdentityBound ||
                !settings.UniqueGrantKeyConfigured || settings.OrganizationId == Guid.Empty ||
                settings.ActorId == Guid.Empty || settings.WriterId == Guid.Empty ||
                settings.ActorId == settings.WriterId || settings.RoleId == Guid.Empty ||
                settings.ScopeResolver == null || context.OrganizationId != settings.OrganizationId ||
                context.InitiatingUserId != settings.ActorId || context.UserId != settings.WriterId ||
                context.MessageName != BookingApiDispatcher.MessageName || context.Stage != 30 ||
                context.Mode != 0 || !context.IsInTransaction || context.Depth != 1 ||
                settings.WaitingStatus == settings.ScheduledStatus ||
                settings.OnlineModeValue == settings.OnsiteModeValue ||
                settings.AllowedModes == null || settings.AllowedModes.Count == 0 ||
                settings.AllowedModes.Any(m => m != InterviewMode.Online && m != InterviewMode.Onsite) ||
                settings.AllowedDurations == null || settings.AllowedDurations.Count == 0 ||
                settings.AllowedDurations.Any(d => d <= 0 || d > 480) ||
                !ValidStates(settings.StateValues))
                throw new CandidateBookingContractException("BOOKING_API_DISABLED");

            var authorization = new DataverseBookingApiAuthorization(callerService, context, settings);
            return new BookingApiDependencies
            {
                Authorization = authorization,
                StatusReader = new DataverseBookingApiStatusReader(writerService, callerService, settings),
                Grants = new DataverseBookingCapabilityGrantStore(writerService, context,
                    new BookingCapabilityGrantStoreSettings
                    {
                        Enabled = true,
                        SchemaApproved = true,
                        ApiIdentityBound = true,
                        UniqueCandidateKeyConfigured = true,
                        AuthorizedWriterId = settings.WriterId
                    }),
                Intents = new DataverseBookingApiIntentWriter(writerService, context, settings),
                WaitingStatus = settings.WaitingStatus
            };
        }

        private static bool ValidStates(IReadOnlyDictionary<string, int> states)
        {
            var names = new[] { "Requested", "ProviderAttemptStarted", "ExternalCreated",
                "Confirmed", "Failed", "Indeterminate", "ReconciliationRequired" };
            return states != null && states.Count == names.Length &&
                names.All(states.ContainsKey) && states.Values.Distinct().Count() == names.Length;
        }
    }

    internal sealed class DataverseBookingApiAuthorization : ICandidateBookingAuthorizationStore
    {
        private readonly IOrganizationService callerService;
        private readonly IPluginExecutionContext context;
        private readonly BookingApiSettings settings;

        internal DataverseBookingApiAuthorization(IOrganizationService callerService,
            IPluginExecutionContext context, BookingApiSettings settings) =>
            (this.callerService, this.context, this.settings) = (callerService, context, settings);

        public CandidateBookingAuthorization Resolve(AuthenticatedBookingCaller caller, Guid candidateId)
        {
            if (caller == null || caller.ActorId != context.InitiatingUserId ||
                caller.ActorId != settings.ActorId || candidateId == Guid.Empty)
                throw new CandidateBookingContractException("BOOKING_AUTHORIZATION_REQUIRED");
            var direct = new QueryExpression("role") { ColumnSet = new ColumnSet("roleid"), TopCount = 1 };
            direct.Criteria.AddCondition("roleid", ConditionOperator.Equal, settings.RoleId);
            direct.AddLink("systemuserroles", "roleid", "roleid").LinkCriteria
                .AddCondition("systemuserid", ConditionOperator.Equal, caller.ActorId);
            if (callerService.RetrieveMultiple(direct).Entities.Count == 0)
            {
                var inherited = new QueryExpression("role") { ColumnSet = new ColumnSet("roleid"), TopCount = 1 };
                inherited.Criteria.AddCondition("roleid", ConditionOperator.Equal, settings.RoleId);
                inherited.AddLink("teamroles", "roleid", "roleid")
                    .AddLink("teammembership", "teamid", "teamid").LinkCriteria
                    .AddCondition("systemuserid", ConditionOperator.Equal, caller.ActorId);
                if (callerService.RetrieveMultiple(inherited).Entities.Count == 0)
                    throw new CandidateBookingContractException("BOOKING_AUTHORIZATION_REQUIRED");
            }
            // A caller-scoped Retrieve is required even though later reads/writes use the writer.
            var candidate = callerService.Retrieve("os_sr_cand", candidateId,
                new ColumnSet("os_sr_cand_stat", "versionnumber"));
            var status = candidate?.GetAttributeValue<OptionSetValue>("os_sr_cand_stat");
            if (candidate == null || candidate.Id != candidateId || status == null ||
                string.IsNullOrWhiteSpace(candidate.RowVersion))
                throw new CandidateBookingContractException("BOOKING_AUTHORIZATION_REQUIRED");
            var access = callerService.Execute(new RetrievePrincipalAccessRequest
            {
                Principal = new EntityReference("systemuser", caller.ActorId),
                Target = new EntityReference("os_sr_cand", candidateId)
            }) as RetrievePrincipalAccessResponse;
            if (access == null || (access.AccessRights & AccessRights.WriteAccess) == 0)
                throw new CandidateBookingContractException("BOOKING_AUTHORIZATION_REQUIRED");
            var scope = settings.ScopeResolver!.Resolve(callerService, context, candidate);
            if (scope == Guid.Empty)
                throw new CandidateBookingContractException("BOOKING_AUTHORIZATION_REQUIRED");
            return new CandidateBookingAuthorization(caller.ActorId, candidateId, scope,
                status.Value, candidate.RowVersion, settings.AllowedModes, settings.AllowedDurations);
        }
    }

    internal sealed class DataverseBookingApiIntentWriter :
        IBookingTransactionalIntentWriter, IBookingTransactionalIntentVerifier
    {
        private readonly IOrganizationService service;
        private readonly IPluginExecutionContext context;
        private readonly BookingApiSettings settings;

        internal DataverseBookingApiIntentWriter(IOrganizationService service,
            IPluginExecutionContext context, BookingApiSettings settings) =>
            (this.service, this.context, this.settings) = (service, context, settings);

        public void CreateOrRead(AuthenticatedBookingCaller caller, CalendarBookingCommand command) =>
            Dispatch(caller, command, false);

        public void VerifyExisting(AuthenticatedBookingCaller caller, CalendarBookingCommand command) =>
            Dispatch(caller, command, true);

        private void Dispatch(AuthenticatedBookingCaller caller, CalendarBookingCommand command, bool verify)
        {
            if (caller == null || caller.ActorId != context.InitiatingUserId ||
                context.UserId != settings.WriterId || !context.IsInTransaction ||
                context.Stage != 30 || context.Mode != 0 || command == null)
                throw new CandidateBookingContractException("BOOKING_API_CONTEXT_INVALID");
            var request = new OrganizationRequest("os_sr_bkcmd");
            request["Command"] = verify ? "Verify" : "Begin";
            request["OperationId"] = command.OperationId;
            request["CandidateId"] = command.CandidateId;
            request["CandidateRowVersion"] = command.ExpectedCandidateRowVersion;
            request["ExpectedStatus"] = settings.WaitingStatus;
            request["Mode"] = command.Mode == InterviewMode.Online ? "Online" :
                command.Mode == InterviewMode.Onsite ? "Offline" :
                throw new CandidateBookingContractException("BOOKING_MODE_INVALID");
            request["StartUtc"] = command.SelectedStartUtc;
            request["EndUtc"] = command.SelectedEndUtc;
            var response = service.Execute(request);
            if (response == null || !response.Results.TryGetValue("Replay", out var replay) ||
                !(replay is bool wasReplay) || wasReplay != verify ||
                !response.Results.TryGetValue("ScheduleId", out var schedule) ||
                !(schedule is Guid scheduleId) || scheduleId == Guid.Empty)
                throw new CandidateBookingContractException("BOOKING_COMMAND_RESULT_INVALID");
        }
    }
}
