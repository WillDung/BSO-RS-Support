using System;
using Microsoft.Xrm.Sdk;

namespace os_sr_avqg.BookingRuntime
{
    internal sealed class BookingApiDependencies
    {
        internal ICandidateBookingAuthorizationStore Authorization { get; set; } = null!;
        internal IBookingOperationStatusReader StatusReader { get; set; } = null!;
        internal IBookingCapabilityGrantStore Grants { get; set; } = null!;
        internal IBookingTransactionalIntentWriter Intents { get; set; } = null!;
        internal int WaitingStatus { get; set; }
    }

    internal interface IBookingApiComposition
    {
        // All writes, including grant consumption, intent, receipt and reservation,
        // must use this invocation's service and transaction.
        BookingApiDependencies Create(IOrganizationService callerService,
            IOrganizationService writerService, IPluginExecutionContext context);
    }

    internal sealed class BookingApiDispatcher
    {
        internal const string MessageName = "os_sr_bkapi";
        private readonly IBookingApiComposition composition;
        private readonly Guid writer;

        internal BookingApiDispatcher(IBookingApiComposition composition, Guid writer)
        {
            this.composition = composition ?? throw new ArgumentNullException(nameof(composition));
            this.writer = writer;
        }

        internal object Execute(IPluginExecutionContext context,
            IOrganizationServiceFactory services)
        {
            if (context == null || services == null || context.MessageName != MessageName ||
                context.Stage != 30 || context.Mode != 0 || !context.IsInTransaction ||
                context.Depth != 1 || context.InitiatingUserId == Guid.Empty ||
                writer == Guid.Empty || context.UserId != writer)
                throw new CandidateBookingContractException("BOOKING_API_CONTEXT_INVALID");
            var caller = new AuthenticatedBookingCaller(context.InitiatingUserId);
            var callerService = services.CreateOrganizationService(context.InitiatingUserId);
            var writerService = services.CreateOrganizationService(context.UserId);
            var dependencies = composition.Create(callerService, writerService, context) ??
                throw new CandidateBookingContractException("BOOKING_API_DISABLED");
            var api = new CandidateBookingContractService(dependencies.Authorization,
                dependencies.StatusReader, new NoProviderCoordinatorFactory(), dependencies.Grants,
                dependencies.WaitingStatus, true, dependencies.Intents);
            var inputs = context.InputParameters;
            var method = Required<string>(inputs, "Method");
            var candidateId = Required<Guid>(inputs, "CandidateId");
            switch (method)
            {
                case "getCapability":
                    return api.GetCapability(caller, candidateId);
                case "submit":
                    return api.Submit(caller, new CandidateBookingSubmitV1(
                        Required<Guid>(inputs, "OperationId"), candidateId,
                        Required<string>(inputs, "ExpectedCandidateRowVersion"),
                        Required<string>(inputs, "CapabilityToken"),
                        Required<string>(inputs, "Mode"),
                        Required<DateTime>(inputs, "SelectedStartUtc"),
                        Required<DateTime>(inputs, "SelectedEndUtc")));
                case "getStatus":
                    return api.GetStatus(caller, candidateId,
                        Required<Guid>(inputs, "OperationId"));
                case "revoke":
                    api.RevokeCapability(caller, candidateId,
                        Required<string>(inputs, "CapabilityToken"));
                    return "Revoked";
                default:
                    throw new CandidateBookingContractException("BOOKING_METHOD_NOT_SUPPORTED");
            }
        }

        private static T Required<T>(ParameterCollection parameters, string key)
        {
            if (!parameters.TryGetValue(key, out var value) || !(value is T typed))
                throw new CandidateBookingContractException("BOOKING_REQUEST_INVALID");
            return typed;
        }

        private sealed class NoProviderCoordinatorFactory : ICalendarBookingCoordinatorFactory
        {
            public CalendarBookingCoordinator Create(AuthenticatedBookingCaller caller) =>
                throw new CandidateBookingContractException("BOOKING_PROVIDER_IN_TRANSACTION_FORBIDDEN");
        }
    }

#if !AVAILABILITY_ONLY_PACKAGE
    // Public registration remains disabled. Only a trusted composition root can inject a host.
    public sealed class CandidateBookingApiPlugin : IPlugin
    {
#if STAGE_B
        private readonly BookingApiHost? host;
        public CandidateBookingApiPlugin() { }
        internal CandidateBookingApiPlugin(BookingApiHost host) => this.host = host;

        public void Execute(IServiceProvider serviceProvider)
        {
            if (host == null) throw new InvalidPluginExecutionException("BOOKING_API_DISABLED");
            try { host.Execute(serviceProvider); }
            catch (Exception) { throw new InvalidPluginExecutionException("BOOKING_API_REJECTED"); }
        }
#else
        public void Execute(IServiceProvider serviceProvider) =>
            throw new InvalidPluginExecutionException("BOOKING_API_DISABLED");
#endif
    }
#endif
}
