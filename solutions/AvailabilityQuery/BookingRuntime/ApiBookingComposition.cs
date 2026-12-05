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
    // No resolver is provided until that binding has been approved.
    internal interface IBookingApiScopeResolver
    {
        Guid Resolve(IOrganizationService callerService, IPluginExecutionContext context,
            Entity candidate);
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
                settings.AllowedDurations.Any(d => d <= 0 || d % AvailabilitySettings.IntervalMinutes != 0) ||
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
