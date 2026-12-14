using System;
using Microsoft.Xrm.Sdk;

namespace os_sr_cact.BookingRuntime
{
    internal sealed class BookingSdkDispatcher
    {
        internal const string MessageName = "os_sr_bkcmd";
        private readonly BookingCommandDispatcher commands;

        internal BookingSdkDispatcher(BookingCommandDispatcher commands) =>
            this.commands = commands ?? throw new ArgumentNullException(nameof(commands));

        internal void Execute(IPluginExecutionContext context)
        {
            if (context == null || context.MessageName != MessageName ||
                context.Stage != 30 || context.Mode != 0 || !context.IsInTransaction)
                throw new OperationError("UNSUPPORTED_EXECUTION_CONTEXT");
            var input = context.InputParameters;
            switch (Required<string>(input, "Command"))
            {
                case "Begin":
                case "Verify":
                    var request = new BookingIntentRequest
                    {
                        OperationId = Required<Guid>(input, "OperationId"),
                        CandidateId = Required<Guid>(input, "CandidateId"),
                        ExpectedCandidateRowVersion = Required<string>(input, "CandidateRowVersion"),
                        ExpectedCandidateStatus = Required<int>(input, "ExpectedStatus"),
                        Mode = Mode(input),
                        StartUtc = Required<DateTime>(input, "StartUtc"),
                        EndUtc = Required<DateTime>(input, "EndUtc")
                    };
                    var result = Required<string>(input, "Command") == "Verify"
                        ? commands.VerifyExisting(request) : commands.BeginOrRead(request);
                    context.OutputParameters["ScheduleId"] = result.ScheduleId;
                    context.OutputParameters["Replay"] = result.Replay;
                    context.OutputParameters["Committed"] = result.CandidateTransitionCommitted;
                    break;
                case "Claim":
                    context.OutputParameters["Claimed"] = commands.TryBeginProviderAttempt(
                        new BookingProviderAttemptClaim
                        {
                            OperationId = Required<Guid>(input, "OperationId"),
                            CandidateId = Required<Guid>(input, "CandidateId"),
                            ActorId = Required<Guid>(input, "ActorId"),
                            ScopeId = OptionalGuid(input, "ScopeId"),
                            CandidateRowVersion = Required<string>(input, "CandidateRowVersion"),
                            IntentRowVersion = Required<string>(input, "IntentRowVersion"),
                            RequestFingerprint = Required<string>(input, "RequestFingerprint"),
                            RequestReceiptCorrelationId = Required<Guid>(input, "RequestReceiptId"),
                            CareerId = Required<Guid>(input, "CareerId"),
                            TaReferenceId = Required<Guid>(input, "TaId"),
                            RoomReferenceId = OptionalGuid(input, "RoomId"),
                            Mode = Mode(input),
                            SelectedStartUtc = Required<DateTime>(input, "StartUtc"),
                            SelectedEndUtc = Required<DateTime>(input, "EndUtc")
                        });
                    break;
                case "Event":
                    var eventOutcome = Outcome(input);
                    eventOutcome.IntentId = Required<Guid>(input, "IntentId");
                    eventOutcome.IntentRowVersion = Required<string>(input, "IntentRowVersion");
                    commands.RecordExternalEvent(eventOutcome);
                    break;
                case "Confirm":
                    context.OutputParameters["Committed"] = commands.Confirm(
                        Required<Guid>(input, "OutcomeId"), Outcome(input)).CandidateTransitionCommitted;
                    break;
                case "NonConfirmed":
                    var stateText = Required<string>(input, "State");
                    if (!Enum.TryParse(stateText, false, out BookingPersistenceState state) ||
                        (state != BookingPersistenceState.Failed &&
                         state != BookingPersistenceState.Indeterminate &&
                         state != BookingPersistenceState.ReconciliationRequired))
                        throw new OperationError("INVALID_BOOKING_OUTCOME");
                    commands.RecordNonConfirmed(new BookingNonConfirmedOutcome
                    {
                        OutcomeCorrelationId = Required<Guid>(input, "OutcomeId"),
                        OperationId = Required<Guid>(input, "OperationId"),
                        IntentId = Required<Guid>(input, "IntentId"),
                        IntentRowVersion = Required<string>(input, "IntentRowVersion"),
                        CandidateId = Required<Guid>(input, "CandidateId"),
                        ActorId = Required<Guid>(input, "ActorId"),
                        ScopeId = OptionalGuid(input, "ScopeId"),
                        RequestFingerprint = Required<string>(input, "RequestFingerprint"),
                        RequestReceiptCorrelationId = Required<Guid>(input, "RequestReceiptId"),
                        EventId = OptionalString(input, "EventId"),
                        State = state,
                        Code = Required<string>(input, "Code")
                    });
                    break;
                default:
                    throw new OperationError("BOOKING_COMMAND_UNSUPPORTED");
            }
        }

        private static BookingProviderOutcome Outcome(ParameterCollection input) =>
            new BookingProviderOutcome
            {
                OperationId = Required<Guid>(input, "OperationId"),
                IntentId = Required<Guid>(input, "IntentId"),
                IntentRowVersion = Required<string>(input, "IntentRowVersion"),
                CandidateId = Required<Guid>(input, "CandidateId"),
                ActorId = Required<Guid>(input, "ActorId"),
                ScopeId = OptionalGuid(input, "ScopeId"),
                RequestFingerprint = Required<string>(input, "RequestFingerprint"),
                RequestReceiptCorrelationId = Required<Guid>(input, "RequestReceiptId"),
                CandidateRowVersion = Required<string>(input, "CandidateRowVersion"),
                EventId = Required<string>(input, "EventId"),
                Mode = Mode(input)
            };

        private static BookingMode Mode(ParameterCollection input)
        {
            var value = Required<string>(input, "Mode");
            return value == "Online" ? BookingMode.Online :
                value == "Offline" ? BookingMode.Offline :
                throw new OperationError("BOOKING_MODE_INVALID");
        }

        private static T Required<T>(ParameterCollection input, string name)
        {
            if (!input.TryGetValue(name, out var value) || !(value is T typed))
                throw new OperationError("BOOKING_COMMAND_INVALID");
            return typed;
        }

        private static Guid? OptionalGuid(ParameterCollection input, string name)
        {
            if (!input.TryGetValue(name, out var value) || value == null) return null;
            if (!(value is Guid id) || id == Guid.Empty)
                throw new OperationError("BOOKING_COMMAND_INVALID");
            return id;
        }

        private static string? OptionalString(ParameterCollection input, string name)
        {
            if (!input.TryGetValue(name, out var value) || value == null) return null;
            return value is string text ? text : throw new OperationError("BOOKING_COMMAND_INVALID");
        }
    }

    public sealed class CandidateBookingCommandPlugin : IPlugin
    {
#if STAGE_B
        private readonly BookingCommandHost? host;
        public CandidateBookingCommandPlugin() { }
        internal CandidateBookingCommandPlugin(BookingCommandHost host) => this.host = host;

        public void Execute(IServiceProvider serviceProvider)
        {
            if (host == null) throw new InvalidPluginExecutionException("BOOKING_COMMAND_DISABLED");
            try { host.Execute(serviceProvider); }
            catch (Exception) { throw new InvalidPluginExecutionException("BOOKING_COMMAND_REJECTED"); }
        }
#else
        public void Execute(IServiceProvider serviceProvider) =>
            throw new InvalidPluginExecutionException("BOOKING_COMMAND_DISABLED");
#endif
    }
}
