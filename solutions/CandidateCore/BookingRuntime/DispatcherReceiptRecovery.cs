using System;
using System.Linq;
using BsoRs.BookingRuntime;
using Microsoft.Xrm.Sdk;

namespace os_sr_cact.BookingRuntime
{
    internal sealed class TrustedRecoverySnapshot
    {
        internal TrustedRecoverySnapshot(Guid organizationId, Guid actorId, Guid? scopeId, ActionRequest request)
        {
            OrganizationId = organizationId;
            ActorId = actorId;
            ScopeId = scopeId;
            Request = request ?? throw new ArgumentNullException(nameof(request));
        }
        internal Guid OrganizationId { get; }
        internal Guid ActorId { get; }
        internal Guid? ScopeId { get; }
        internal ActionRequest Request { get; }
    }

    // Proposed server-owned durable source; no implementation or schema is registered.
    // It must authenticate the opaque handle and restore the original validated
    // immutable request, not validate client data against a supplied clock.
    internal interface ITrustedRecoverySnapshotSource
    {
        TrustedRecoverySnapshot? Load(IOrganizationService service, IPluginExecutionContext context, string handle);
    }

    internal interface IRecoveryAuthorization
    {
        void RequireCurrentAccess(IOrganizationService callerService, IPluginExecutionContext context,
            TrustedRecoverySnapshot snapshot);
    }

    internal interface IRecoveryOperationStoreFactory
    {
        IOperationStore Create(IOrganizationService callerService, IPluginExecutionContext context,
            TrustedRecoverySnapshot snapshot);
    }

    // This unscoped adapter uses the caller service, never an elevated connection.
    // Synthetic isolation needs its own verified host and is not supported here.
    internal sealed class CallerRecoveryOperationStoreFactory : IRecoveryOperationStoreFactory
    {
        private readonly ITracingService trace;
        internal CallerRecoveryOperationStoreFactory(ITracingService trace) =>
            this.trace = trace ?? throw new ArgumentNullException(nameof(trace));

        public IOperationStore Create(IOrganizationService callerService, IPluginExecutionContext context,
            TrustedRecoverySnapshot snapshot)
        {
            if (snapshot.ScopeId.HasValue)
                throw new OperationError("RECOVERY_UNAVAILABLE");
            return new DataverseStore(callerService, context, trace, snapshot.Request.Action,
                _ => { }, Round1Availability.Provider);
        }
    }

    internal sealed class CandidateReceiptRecoveryDispatcher : IOutcomeReceiptRecoveryHost
    {
        private readonly IOrganizationService callerService;
        private readonly IPluginExecutionContext context;
        private readonly ITrustedRecoverySnapshotSource source;
        private readonly IRecoveryAuthorization authorization;
        private readonly IRecoveryOperationStoreFactory stores;
        private TrustedRecoverySnapshot? bound;

        internal CandidateReceiptRecoveryDispatcher(IOrganizationService callerService,
            IPluginExecutionContext context, ITrustedRecoverySnapshotSource source,
            IRecoveryAuthorization authorization, IRecoveryOperationStoreFactory stores)
        {
            this.callerService = callerService ?? throw new ArgumentNullException(nameof(callerService));
            this.context = context ?? throw new ArgumentNullException(nameof(context));
            this.source = source ?? throw new ArgumentNullException(nameof(source));
            this.authorization = authorization ?? throw new ArgumentNullException(nameof(authorization));
            this.stores = stores ?? throw new ArgumentNullException(nameof(stores));
        }

        internal ReceiptRecoveryResult Read(string handle)
        {
            if (bound != null || context.OrganizationId == Guid.Empty || context.InitiatingUserId == Guid.Empty ||
                context.UserId != context.InitiatingUserId || context.Stage != 30 ||
                context.Mode != 0 || !context.IsInTransaction || context.Depth != 1 ||
                handle == null || handle.Length < 32 || handle.Length > 256 ||
                handle.Any(c => !(c >= 'A' && c <= 'Z') && !(c >= 'a' && c <= 'z') &&
                    !(c >= '0' && c <= '9') && c != '-' && c != '_'))
                throw new OperationError("RECOVERY_UNAVAILABLE");
            var snapshot = source.Load(callerService, context, handle);
            if (snapshot?.Request == null || snapshot.OrganizationId != context.OrganizationId ||
                snapshot.ActorId != context.InitiatingUserId || snapshot.Request.Actor != snapshot.ActorId ||
                snapshot.ScopeId == Guid.Empty || snapshot.Request.Correlation == Guid.Empty)
                throw new OperationError("RECOVERY_UNAVAILABLE");
            var requestScope = snapshot.Request.Values.TryGetValue("SyntheticScopeId", out var scope)
                && scope is Guid id && id != Guid.Empty ? id : (Guid?)null;
            if (requestScope != snapshot.ScopeId)
                throw new OperationError("RECOVERY_UNAVAILABLE");
            authorization.RequireCurrentAccess(callerService, context, snapshot);
            bound = snapshot;
            try { return new OutcomeReceiptRecovery(this).Read(snapshot.Request.Correlation); }
            finally { bound = null; }
        }

        public bool TryBind(Guid correlation, out ActionRequest? request, out IOperationStore? store)
        {
            request = null;
            store = null;
            if (bound?.Request == null || bound.Request.Correlation != correlation) return false;
            request = bound.Request;
            store = stores.Create(callerService, context, bound);
            return store != null;
        }
    }

    // Must run in a fresh server transaction and let all exceptions abort it.
    internal interface IReceiptRecoveryTransaction
    {
        ReceiptRecoveryResult Read(string handle);
    }

    internal sealed class ReceiptRecoveryApi
    {
        private readonly IReceiptRecoveryTransaction transaction;
        internal ReceiptRecoveryApi(IReceiptRecoveryTransaction transaction) =>
            this.transaction = transaction ?? throw new ArgumentNullException(nameof(transaction));

        internal ReceiptRecoveryResult Read(string handle)
        {
            try { return transaction.Read(handle) ?? new ReceiptRecoveryResult(ReceiptRecoveryStatus.Unresolved, null); }
            catch (Exception) { return new ReceiptRecoveryResult(ReceiptRecoveryStatus.Unresolved, null); }
        }
    }
}
