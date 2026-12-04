using System;
using os_sr_avqg.BookingTransport;

namespace os_sr_avqg
{
    public interface ICandidateCoreBookingCommands
    {
        CalendarBookingIntent RequestRound1Booking(CalendarBookingCommand command);
        bool IsCurrent(CalendarBookingIntent intent);
        bool TryBeginProviderAttempt(DurableProviderAttemptClaim claim);
        void RecordExternalEvent(CalendarBookingIntent intent, string eventId);
        void RecordNonConfirmedOutcome(CalendarBookingIntent intent, string state, string code,
            string? eventId);
        bool RecordBookingOutcome(CalendarBookingIntent intent,
            CalendarBookingConfirmation confirmation);
    }

    public sealed class CandidateCoreCalendarBookingLifecycle :
        ICalendarBookingLifecycle, IDurableProviderAttemptClaimV2
    {
        private readonly ICandidateCoreBookingCommands commands;

        public CandidateCoreCalendarBookingLifecycle(ICandidateCoreBookingCommands commands)
        {
            this.commands = commands ?? throw new ArgumentNullException(nameof(commands));
        }

        public CalendarBookingIntent BeginOrRead(CalendarBookingCommand command) =>
            commands.RequestRound1Booking(command);

        public bool IsCurrent(CalendarBookingIntent intent) => commands.IsCurrent(intent);

        public bool TryBeginProviderAttempt(DurableProviderAttemptClaim claim) =>
            commands.TryBeginProviderAttempt(claim);

        public void RecordExternalEvent(CalendarBookingIntent intent, string eventId) =>
            commands.RecordExternalEvent(intent, eventId);

        public void RecordNonConfirmedOutcome(CalendarBookingIntent intent, string state, string code,
            string? eventId) =>
            commands.RecordNonConfirmedOutcome(intent, state, code, eventId);

        public bool TryCommitConfirmedOutcome(CalendarBookingIntent intent,
            CalendarBookingConfirmation confirmation) =>
            commands.RecordBookingOutcome(intent, confirmation);
    }
}
