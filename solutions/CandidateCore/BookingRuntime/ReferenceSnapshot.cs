#if BOOKING_RUNTIME_SOURCE
#nullable disable
using System;
using BsoRs.BookingRuntime;
using Microsoft.Xrm.Sdk;

namespace os_sr_cact.BookingRuntime
{
    // The host resolver must use authorized server reads in this transaction;
    // request DTOs and fixed synthetic identities are not reference evidence.
    internal interface IBookingReferenceResolverFactory
    {
        IReferenceContextResolver Create(IOrganizationService service, IPluginExecutionContext context);
    }
    internal sealed class DataverseBookingWorkReferencePolicy : IBookingWorkReferencePolicy
    {
        private readonly IBookingReferenceResolverFactory factory;
        private readonly IReferenceKeySource keys;

        internal DataverseBookingWorkReferencePolicy(IBookingReferenceResolverFactory factory,
            IReferenceKeySource keys)
        {
            this.factory = factory ?? throw new ArgumentNullException(nameof(factory));
            this.keys = keys ?? throw new ArgumentNullException(nameof(keys));
        }

        public string Create(IOrganizationService service, IPluginExecutionContext context,
            Guid operationId, Guid candidateId, Guid queryId, string originalIntentVersion)
        {
            return Provenance(service, context).CreateBound(
                new ReferenceLookup(operationId, candidateId, queryId), originalIntentVersion);
        }

        public bool Verify(IOrganizationService service, IPluginExecutionContext context, WorkItem item)
        {
            return Resolve(service, context, item) != null;
        }

        internal ReferenceContext Resolve(IOrganizationService service, IPluginExecutionContext context, WorkItem item)
        {
            if (item == null) return null;
            try
            {
                return Provenance(service, context).ResolveBound(
                    new ReferenceLookup(item.OperationId, item.CandidateId, item.QueryCorrelationId),
                    item.ReferenceFingerprint, item.IntentVersion);
            }
            catch (Exception) { return null; }
        }

        private ReferenceProvenance Provenance(IOrganizationService service, IPluginExecutionContext context)
        {
            if (service == null || context == null || !context.IsInTransaction ||
                context.Stage != 30 || context.Mode != 0 || context.Depth < 1 ||
                context.UserId == Guid.Empty || context.InitiatingUserId == Guid.Empty)
                throw new InvalidOperationException("REFERENCE_PROVENANCE_UNAVAILABLE");
            return new ReferenceProvenance(factory.Create(service, context), keys);
        }
    }
}
#endif
