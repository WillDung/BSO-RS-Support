using System;
using System.Linq;
using Microsoft.Xrm.Sdk;
using os_sr_cact;

internal static partial class Program
{
    private static Host BusinessHost(string action, Guid actor)
    {
        var host = action == "CreateCandidate" ? CreateCandidateHost() : new Host(ActionRequest.NeedCall);
        host.CandidateWriteAccess = false;
        host.CandidateOwnerId = actor;
        host.MainValues["UserId"] = actor;
        host.MainValues["InitiatingUserId"] = actor;
        if (action == "CreateCandidate") return host;
        if (action == "UpdateCandidate")
        {
            host.Input["ActionType"] = action;
            host.Input["ProfileFieldMask"] = "CandidateName";
            host.Input["CandidateName"] = "Synthetic updated candidate";
            host.Input.Remove("CallOutcome");
            host.Input.Remove("ContactedAt");
        }
        else if (action == "ProceedToScheduling")
        {
            host.Input["ActionType"] = action;
            host.Input["ExpectedStatus"] = ActionRequest.Answered;
            host.Input.Remove("CallOutcome");
            host.Input.Remove("ContactedAt");
            host.Status = ActionRequest.Answered;
        }
        else if (action == ActionRequest.ManualScheduleAction)
        {
            host.Status = ActionRequest.Waiting;
            SetScheduleAction(host, action, ActionRequest.Waiting);
        }
        else if (action == "RecordPass" || action == "RecordFail")
        {
            host.Status = ActionRequest.Scheduled;
            host.Input.Clear();
            host.Input["ActionType"] = action;
            host.Input["CorrelationId"] = Guid.NewGuid();
            host.Input["CandidateId"] = Candidate;
            host.Input["ExpectedStatus"] = ActionRequest.Scheduled;
            host.Input["ResultNotes"] = "Synthetic result";
            host.Round1Schedule = ScheduleEntity(ActionRequest.ScheduleActive);
        }
        else if (action == "RequestReschedule" || action == "CancelRound1")
        {
            host.Status = ActionRequest.Scheduled;
            SetScheduleAction(host, action, ActionRequest.Scheduled);
            host.Round1Schedule = ScheduleEntity(ActionRequest.ScheduleActive);
        }
        return host;
    }

    private static void TestBusinessAuthorization()
    {
        var actions = new[] { "CreateCandidate", "UpdateCandidate", "RecordCall", "ProceedToScheduling",
            ActionRequest.ManualScheduleAction, "RecordPass", "RecordFail", "RequestReschedule", "CancelRound1" };
        foreach (var actor in new[] { Actor, SecondBusinessActor })
        {
            foreach (var action in actions)
            {
                var host = BusinessHost(action, actor);
                new ApplyCandidateAction().Execute(host);
                Check(host.Receipt != null && (string)host.Output["ResultCode"] == "Applied" &&
                    host.CallerProtectedWriteAttempts == 0,
                    "Authorized actor completes " + action + " without caller native writes");
                if (action != "CreateCandidate" && action != "UpdateCandidate")
                    Check(host.Histories == 1, action + " retains transition history");
                new ApplyCandidateAction().Execute(host);
                Check((string)host.Output["ResultCode"] == "DuplicateReplay",
                    action + " retains idempotent receipt replay");
            }
        }

        foreach (var action in actions)
        {
            var host = BusinessHost(action, Guid.NewGuid());
            host.CandidateWriteAccess = true;
            Reject(() => new ApplyCandidateAction().Execute(host), action == "CreateCandidate"
                ? "CANDIDATE_CORE_OPERATION_REJECTED:CREATE_CANDIDATE:AUTHORIZATION:NORMAL_BUSINESS_ACTOR_REJECTED"
                : "NORMAL_BUSINESS_ACTOR_REJECTED");
            Check(host.CreatedCandidates == 0 && host.Updates == 0 && host.Calls == 0 &&
                host.ScheduleCreates == 0 && host.ScheduleUpdates == 0 && host.Receipt == null,
                "Unlisted actor cannot execute " + action);
        }

        var crossRecord = BusinessHost("RecordCall", Actor);
        crossRecord.CandidateOwnerId = SecondBusinessActor;
        Reject(() => new ApplyCandidateAction().Execute(crossRecord), "NORMAL_BUSINESS_RECORD_ACCESS_REQUIRED");
        Check(crossRecord.Updates == 0 && crossRecord.Calls == 0 && crossRecord.Receipt == null,
            "Read-only access to another actor's Candidate does not authorize mutation");

        var sharedRecord = BusinessHost("RecordCall", Actor);
        sharedRecord.CandidateOwnerId = SecondBusinessActor;
        sharedRecord.CandidateWriteAccess = true;
        new ApplyCandidateAction().Execute(sharedRecord);
        Check(sharedRecord.Calls == 1 && sharedRecord.Receipt != null,
            "Existing explicit record-level Write remains eligible");

        var elevated = BusinessHost("RecordCall", SecondBusinessActor);
        elevated.CandidateOwnerId = Actor;
        elevated.CandidateWriteAccess = true;
        new ApplyCandidateAction().Execute(elevated);
        Check(elevated.Calls == 1 && elevated.Receipt != null && elevated.CreatedHistory != null &&
            elevated.CreatedHistory.GetAttributeValue<EntityReference>("os_sr_csh_actr").Id == SecondBusinessActor &&
            elevated.CallerProtectedWriteAttempts == 0,
            "Elevated actor uses the same bounded API with its own audited identity");

        var disabledElevated = BusinessHost("RecordCall", SecondBusinessActor);
        disabledElevated.CandidateWriteAccess = true;
        disabledElevated.NormalCreatePolicyEnabled = false;
        Reject(() => new ApplyCandidateAction().Execute(disabledElevated), "NORMAL_CREATE_DISABLED");
        Check(disabledElevated.Calls == 0 && disabledElevated.Receipt == null,
            "Elevated record access does not bypass the disabled business policy");

        var impersonation = BusinessHost("RecordCall", SecondBusinessActor);
        impersonation.CandidateWriteAccess = true;
        impersonation.MainValues["UserId"] = Actor;
        Reject(() => new ApplyCandidateAction().Execute(impersonation), "UNSUPPORTED_EXECUTION_CONTEXT");
        Check(impersonation.Calls == 0 && impersonation.Receipt == null,
            "Elevated record access does not permit caller impersonation");

        var revokedRead = BusinessHost("UpdateCandidate", Actor);
        revokedRead.CallerReadDeniedTables.Add("os_sr_cand");
        Reject(() => new ApplyCandidateAction().Execute(revokedRead), "NORMAL_BUSINESS_RECORD_ACCESS_REQUIRED");
        Check(revokedRead.Updates == 0 && revokedRead.Receipt == null,
            "Ownership does not override denied record Read");

        var malformedScope = BusinessHost("CreateCandidate", Actor);
        malformedScope.Input["SyntheticScopeId"] = Guid.NewGuid().ToString("D");
        Reject(() => new ApplyCandidateAction().Execute(malformedScope),
            "CANDIDATE_CORE_OPERATION_REJECTED:CREATE_CANDIDATE:INPUT_VALIDATION:SYNTHETIC_SCOPE_INVALID");
        Check(malformedScope.CreatedCandidates == 0 && malformedScope.Receipt == null,
            "Malformed synthetic scope cannot be routed to NORMAL authorization");

        var stale = BusinessHost("RecordCall", Actor);
        stale.TamperAuthorizationVersion = true;
        Reject(() => new ApplyCandidateAction().Execute(stale), "NORMAL_BUSINESS_AUTHORIZATION_STALE");
        Check(stale.Calls == 0 && stale.Updates == 0 && stale.Receipt == null,
            "Candidate changes between authorization and storage fail before mutation");

        var direct = BusinessHost("CreateCandidate", Actor);
        var factory = (IOrganizationServiceFactory)direct.GetService(typeof(IOrganizationServiceFactory));
        try
        {
            factory.CreateOrganizationService(Actor).Create(new Entity("os_sr_cand"));
            throw new Exception("Direct protected Create unexpectedly succeeded");
        }
        catch (Exception error)
        {
            Check(error.Message == "Simulated least-privilege caller has no protected Create privilege" &&
                direct.CreatedCandidates == 0 && direct.CallerProtectedWriteAttempts == 1,
                "Modeled caller-native Candidate Create remains denied");
        }
    }
}
