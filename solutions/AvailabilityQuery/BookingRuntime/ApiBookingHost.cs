#if STAGE_B
using System;
using System.Linq;
using Microsoft.Xrm.Sdk;
using BsoRs.BookingRuntime;

namespace os_sr_avqg.BookingRuntime
{
    internal sealed class BookingApiHost
    {
        private readonly BookingAssignments assignments;
        private readonly BookingApiSettings template;
        internal BookingApiHost(BookingAssignments assignments, BookingApiSettings template) =>
            (this.assignments, this.template) = (assignments, template);

        internal void Execute(IServiceProvider provider)
        {
            var ctx = (IPluginExecutionContext)provider.GetService(typeof(IPluginExecutionContext));
            var services = (IOrganizationServiceFactory)provider.GetService(typeof(IOrganizationServiceFactory));
            var binding = assignments.Require(ctx);
            var settings = template.ForInvocation();
            if (settings.OrganizationId != binding.Organization || settings.ActorId != binding.Actor ||
                settings.RoleId != binding.Role || settings.WriterId != binding.Writer)
                throw new InvalidPluginExecutionException("BOOKING_BINDING_INVALID");
            settings.ScopeResolver = new DataverseBookingScopeLoader(binding.Organization, binding.Actor,
                binding.Candidate, binding.Scope);
            if (!binding.OnlineLocationVerified)
                settings.AllowedModes = settings.AllowedModes.Where(m => m == InterviewMode.Onsite).ToArray();

            ctx.SharedVariables[BookingAssignments.ParentScope] = binding.Scope;
            var result = new BookingApiDispatcher(new DataverseBookingApiComposition(settings),
                binding.Writer).Execute(ctx, services);
            assignments.Recheck(ctx, binding);
            var output = ctx.OutputParameters;
            output["ContractVersion"] = 1;
            output["CandidateId"] = binding.Candidate;
            if (result is CandidateBookingCapabilityV1 capability)
            {
                output["Enabled"] = capability.Enabled;
                output["ExpectedCandidateRowVersion"] = capability.ExpectedCandidateRowVersion;
                output["CapabilityToken"] = capability.CapabilityToken;
                output["ExpiresAtUtc"] = capability.ExpiresAtUtc;
                output["AllowedModes"] = capability.AllowedModes.ToArray();
                if (capability.ActiveOperation != null) Write(output, capability.ActiveOperation);
            }
            else if (result is CandidateBookingResultV1 status) Write(output, status);
            else if (result is string text && text == "Revoked") output["State"] = text;
            else throw new InvalidPluginExecutionException("BOOKING_RESPONSE_INVALID");
        }

        private static void Write(ParameterCollection output, CandidateBookingResultV1 status)
        {
            output["OperationId"] = status.OperationId;
            output["State"] = status.State;
            output["CandidateTransitionCommitted"] = status.CandidateTransitionCommitted;
            if (status.Code != null) output["Code"] = status.Code;
            if (status.EventId != null) output["EventId"] = status.EventId;
            if (status.SelectedStartUtc != null) output["SelectedStartUtc"] = status.SelectedStartUtc;
            if (status.SelectedEndUtc != null) output["SelectedEndUtc"] = status.SelectedEndUtc;
        }
    }
}
#endif
