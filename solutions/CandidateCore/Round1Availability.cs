using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;

namespace os_sr_cact
{
    public enum Round1BusyState { Unknown, Free, Busy, Tentative, OutOfOffice }
    public enum Round1InterviewMode { Online, Offline }
    public enum Round1CoverageStatus { Unknown, Partial, Complete }
    public enum Round1ProviderStatus { Unknown, SuggestionsOnly, VerifiedFreeBusy }

    public sealed class Round1Selection
    {
        public Round1Selection(Guid actor, Guid candidate, Guid room, Guid ta, DateTime date,
            TimeSpan opens, TimeSpan closes, Guid correlation)
            : this(actor, candidate, room, ta, date, opens, closes, correlation, Round1InterviewMode.Offline)
        {
        }

        public Round1Selection(Guid actor, Guid candidate, Guid room, Guid ta, DateTime date,
            TimeSpan opens, TimeSpan closes, Guid correlation, Round1InterviewMode mode)
        {
            if (new[] { actor, candidate, ta, correlation }.Any(id => id == Guid.Empty) ||
                (mode != Round1InterviewMode.Online && mode != Round1InterviewMode.Offline) ||
                (mode == Round1InterviewMode.Online ? room != Guid.Empty : room == Guid.Empty) ||
                date.Kind != DateTimeKind.Unspecified || date.TimeOfDay != TimeSpan.Zero ||
                date.Year >= 9999 || opens < TimeSpan.Zero || closes > TimeSpan.FromDays(1) || opens >= closes)
                throw new OperationError("AVAILABILITY_REQUEST_INVALID");
            Actor = actor; Candidate = candidate; Room = room; Ta = ta; Date = date;
            Opens = opens; Closes = closes; Correlation = correlation; Mode = mode;
        }
        public Guid Actor { get; }
        public Guid Candidate { get; }
        public Guid Room { get; }
        public Guid Ta { get; }
        public DateTime Date { get; }
        public TimeSpan Opens { get; }
        public TimeSpan Closes { get; }
        public Guid Correlation { get; }
        public Round1InterviewMode Mode { get; }
        public bool Matches(Round1Selection other) =>
            other != null && Actor == other.Actor && Candidate == other.Candidate && Room == other.Room &&
            Ta == other.Ta && Date == other.Date && Opens == other.Opens && Closes == other.Closes &&
            Correlation == other.Correlation && Mode == other.Mode;
    }

    public sealed class Round1ProviderInterval
    {
        public Round1ProviderInterval(DateTimeOffset start, DateTimeOffset end, Round1BusyState state)
        { Start = start.ToUniversalTime(); End = end.ToUniversalTime(); State = state; }
        public DateTimeOffset Start { get; }
        public DateTimeOffset End { get; }
        public Round1BusyState State { get; }
    }

    public sealed class Round1ResourceEvidence
    {
        public Round1ResourceEvidence(Guid resource, Guid correlation, DateTimeOffset observedAt,
            DateTimeOffset expiresAt, DateTimeOffset start, DateTimeOffset end, bool complete,
            IEnumerable<Round1ProviderInterval> intervals)
        {
            Resource = resource; Correlation = correlation;
            ObservedAt = observedAt.ToUniversalTime(); ExpiresAt = expiresAt.ToUniversalTime();
            Start = start.ToUniversalTime(); End = end.ToUniversalTime(); Complete = complete;
            Intervals = Array.AsReadOnly((intervals ??
                throw new OperationError("AVAILABILITY_EVIDENCE_INCOMPLETE")).Take(2049).ToArray());
        }
        public Guid Resource { get; }
        public Guid Correlation { get; }
        public DateTimeOffset ObservedAt { get; }
        public DateTimeOffset ExpiresAt { get; }
        public DateTimeOffset Start { get; }
        public DateTimeOffset End { get; }
        public bool Complete { get; }
        public IReadOnlyList<Round1ProviderInterval> Intervals { get; }
    }

    public sealed class Round1ProviderEvidence
    {
        public Round1ProviderEvidence(Round1Selection selection, Guid evidenceId,
            Round1ResourceEvidence? room, Round1ResourceEvidence? ta,
            Round1CoverageStatus coverageStatus = Round1CoverageStatus.Unknown,
            Round1ProviderStatus providerStatus = Round1ProviderStatus.Unknown)
            : this(selection, evidenceId, room, ta, coverageStatus, providerStatus, null)
        {
        }

        internal Round1ProviderEvidence(Round1Selection selection, Guid evidenceId,
            Round1ResourceEvidence? room, Round1ResourceEvidence? ta,
            Round1CoverageStatus coverageStatus, Round1ProviderStatus providerStatus,
            IEnumerable<DateTime>? exactFreeStarts)
        {
            Selection = selection; EvidenceId = evidenceId; Room = room; Ta = ta;
            CoverageStatus = coverageStatus; ProviderStatus = providerStatus;
            ExactFreeStarts = exactFreeStarts == null ? null : Array.AsReadOnly(exactFreeStarts.ToArray());
        }
        public Round1Selection Selection { get; }
        public Guid EvidenceId { get; }
        public Round1ResourceEvidence? Room { get; }
        public Round1ResourceEvidence? Ta { get; }
        public Round1CoverageStatus CoverageStatus { get; }
        public Round1ProviderStatus ProviderStatus { get; }
        internal IReadOnlyCollection<DateTime>? ExactFreeStarts { get; }
    }

    public sealed class Round1Slot
    {
        internal Round1Slot(DateTime start, DateTime end, Guid correlation)
        { StartUtc = start; EndUtc = end; EvidenceCorrelation = correlation; }
        public DateTime StartUtc { get; }
        public DateTime EndUtc { get; }
        public Guid EvidenceCorrelation { get; }
    }

    public sealed class Round1AvailabilityInterval
    {
        internal Round1AvailabilityInterval(DateTime startUtc, DateTime endUtc, Round1BusyState state)
        { StartUtc = startUtc; EndUtc = endUtc; State = state; }
        public DateTime StartUtc { get; }
        public DateTime EndUtc { get; }
        public Round1BusyState State { get; }
    }

    public sealed class Round1AvailabilityResult
    {
        internal Round1AvailabilityResult(Round1Selection selection, Guid evidenceId, DateTime observed,
            DateTime expires, IEnumerable<Round1Slot> slots, IEnumerable<Round1AvailabilityInterval> intervals,
            Round1CoverageStatus coverageStatus, Round1ProviderStatus providerStatus)
        {
            Selection = selection; EvidenceId = evidenceId; ObservedAtUtc = observed; ExpiresAtUtc = expires;
            Slots = Array.AsReadOnly(slots.ToArray());
            Intervals = Array.AsReadOnly(intervals.ToArray());
            CoverageStatus = coverageStatus; ProviderStatus = providerStatus;
        }
        public Round1Selection Selection { get; }
        public Guid EvidenceId { get; }
        public DateTime ObservedAtUtc { get; }
        public DateTime ExpiresAtUtc { get; }
        public IReadOnlyList<Round1Slot> Slots { get; }
        public IReadOnlyList<Round1AvailabilityInterval> Intervals { get; }
        public Round1CoverageStatus CoverageStatus { get; }
        public Round1ProviderStatus ProviderStatus { get; }

        public string ToJson()
        {
            var result = new StringBuilder("{\"schemaVersion\":1,\"state\":\"Ready\",\"queryId\":\"")
                .Append(Selection.Correlation.ToString("D")).Append("\",\"candidateId\":\"")
                .Append(Selection.Candidate.ToString("D")).Append("\",\"actorId\":\"")
                .Append(Selection.Actor.ToString("D")).Append("\",\"roomId\":\"")
                .Append(Selection.Room.ToString("D")).Append("\",\"taId\":\"")
                .Append(Selection.Ta.ToString("D")).Append("\",\"date\":\"")
                .Append(Selection.Date.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture))
                .Append("\",\"interviewType\":\"")
                .Append(Selection.Mode == Round1InterviewMode.Online ? "Online" : "Offline")
                .Append("\",\"timeZone\":\"").Append(Round1Availability.TimeZoneId)
                .Append("\",\"requestedCalendars\":[{\"role\":\"TA\",\"referenceId\":\"")
                .Append(Selection.Ta.ToString("D")).Append("\"}");
            if (Selection.Mode == Round1InterviewMode.Offline)
                result.Append(",{\"role\":\"Room\",\"referenceId\":\"")
                    .Append(Selection.Room.ToString("D")).Append("\"}");
            result.Append("],\"coverageStatus\":\"").Append(CoverageStatus)
                .Append("\",\"providerStatus\":\"").Append(ProviderStatus)
                .Append("\",\"correlationId\":\"").Append(Selection.Correlation.ToString("D"))
                .Append("\",\"evidenceId\":\"").Append(EvidenceId.ToString("D"))
                .Append("\",\"observedAtUtc\":\"").Append(Stamp(ObservedAtUtc))
                .Append("\",\"expiresAtUtc\":\"").Append(Stamp(ExpiresAtUtc)).Append("\",\"slots\":[");
            foreach (var slot in Slots)
            {
                if (result[result.Length - 1] != '[') result.Append(',');
                result.Append("{\"startUtc\":\"").Append(Stamp(slot.StartUtc))
                    .Append("\",\"endUtc\":\"").Append(Stamp(slot.EndUtc))
                    .Append("\",\"evidenceCorrelationId\":\"").Append(slot.EvidenceCorrelation.ToString("D"))
                    .Append("\"}");
            }
            result.Append("],\"intervals\":[");
            foreach (var interval in Intervals)
            {
                if (result[result.Length - 1] != '[') result.Append(',');
                var state = interval.State == Round1BusyState.Free ? "Free" :
                    interval.State == Round1BusyState.Busy ||
                    interval.State == Round1BusyState.Tentative ||
                    interval.State == Round1BusyState.OutOfOffice ? "Busy" : "Unknown";
                result.Append("{\"startUtc\":\"").Append(Stamp(interval.StartUtc))
                    .Append("\",\"endUtc\":\"").Append(Stamp(interval.EndUtc))
                    .Append("\",\"state\":\"").Append(state).Append("\"}");
            }
            return result.Append("]}").ToString();
        }
        private static string Stamp(DateTime value) =>
            value.ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'", CultureInfo.InvariantCulture);
    }

    public interface IRound1AvailabilityProvider
    {
        bool IsOperational { get; }
        Round1ProviderEvidence Query(Round1Selection selection, DateTime nowUtc);
    }

    internal sealed class UnavailableRound1AvailabilityProvider : IRound1AvailabilityProvider
    {
        public bool IsOperational => false;
        public Round1ProviderEvidence Query(Round1Selection selection, DateTime nowUtc) =>
            throw new OperationError("AVAILABILITY_PROVIDER_UNAVAILABLE");
    }

    public static class Round1Availability
    {
        public const string CapabilitiesAction = "GetRound1SchedulingCapabilities";
        public const string QueryAction = "GetRound1Availability";
        public const string TimeZoneId = "SE Asia Standard Time";
        public static readonly TimeSpan MaximumEvidenceAge = TimeSpan.FromMinutes(2);
        internal static IRound1AvailabilityProvider Provider { get; } = new UnavailableRound1AvailabilityProvider();

        public static bool IsReadAction(string? action) =>
            action == CapabilitiesAction || action == QueryAction;

        internal static DateTime LocalDate(DateTime utc) => TimeZoneInfo.ConvertTimeFromUtc(utc, Zone()).Date;

        private static TimeZoneInfo Zone()
        {
            try { return TimeZoneInfo.FindSystemTimeZoneById(TimeZoneId); }
            catch (TimeZoneNotFoundException) { throw new OperationError("AVAILABILITY_TIME_ZONE_UNAVAILABLE"); }
            catch (InvalidTimeZoneException) { throw new OperationError("AVAILABILITY_TIME_ZONE_UNAVAILABLE"); }
        }

        public static Round1Selection FromRequest(ActionRequest request)
        {
            var start = (DateTime)request.Values["StartAt"]!;
            var end = (DateTime)request.Values["EndAt"]!;
            if (start.Kind != DateTimeKind.Utc || end.Kind != DateTimeKind.Utc)
                throw new OperationError("AVAILABILITY_REQUEST_INVALID");
            var date = TimeZoneInfo.ConvertTimeFromUtc(start, Zone()).Date;
            var room = (Guid)request.Values["LocationId"]!;
            var mode = room == Guid.Empty ? Round1InterviewMode.Online : Round1InterviewMode.Offline;
            var selection = new Round1Selection(request.Actor, request.CandidateId!.Value,
                room, (Guid)request.Values["InterviewerId"]!, date, TimeSpan.FromHours(9),
                TimeSpan.FromHours(17), request.Correlation, mode);
            if (request.Action == QueryAction &&
                (start != Utc(date.Add(selection.Opens)) || end != Utc(date.Add(selection.Closes))))
                throw new OperationError("AVAILABILITY_REQUEST_INVALID");
            return selection;
        }

        public static Round1AvailabilityResult Calculate(Round1Selection selection,
            Round1ProviderEvidence evidence, DateTime nowUtc)
        {
            if (nowUtc.Kind != DateTimeKind.Utc || selection == null)
                throw new OperationError("AVAILABILITY_REQUEST_INVALID");
            var today = TimeZoneInfo.ConvertTimeFromUtc(nowUtc, Zone()).Date;
            if (selection.Date < today || selection.Date > today.AddDays(61))
                throw new OperationError("AVAILABILITY_DATE_OUT_OF_RANGE");
            if (evidence == null || evidence.EvidenceId == Guid.Empty || !selection.Matches(evidence.Selection))
                throw new OperationError("AVAILABILITY_EVIDENCE_MISMATCH");
            var start = Utc(selection.Date.Add(selection.Opens));
            var end = Utc(selection.Date.Add(selection.Closes));
            if (selection.Mode == Round1InterviewMode.Online && evidence.Room != null)
                throw new OperationError("AVAILABILITY_EVIDENCE_MISMATCH");
            var room = selection.Mode == Round1InterviewMode.Offline
                ? ValidateResource(evidence.Room, selection.Room, selection.Correlation, start, end, nowUtc)
                : null;
            var ta = ValidateResource(evidence.Ta, selection.Ta, selection.Correlation, start, end, nowUtc);
            var slots = new List<Round1Slot>();
            var intervals = new List<Round1AvailabilityInterval>();
            var verified = evidence.CoverageStatus == Round1CoverageStatus.Complete &&
                evidence.ProviderStatus == Round1ProviderStatus.VerifiedFreeBusy;
            if (selection.Date.DayOfWeek != DayOfWeek.Saturday && selection.Date.DayOfWeek != DayOfWeek.Sunday)
            {
                var step = TimeSpan.FromMinutes(15).Ticks;
                var duration = TimeSpan.FromMinutes(30).Ticks;
                var first = ((selection.Opens.Ticks + step - 1) / step) * step;
                for (var ticks = first; ticks + duration <= selection.Closes.Ticks; ticks += step)
                {
                    var slotStart = Utc(selection.Date.AddTicks(ticks));
                    var slotEnd = Utc(selection.Date.AddTicks(ticks + duration));
                    var providerState = slotStart <= nowUtc ? Round1BusyState.Unknown
                        : CombinedState(room, ta, slotStart, slotEnd);
                    if (providerState == Round1BusyState.Free && evidence.ExactFreeStarts != null &&
                        !evidence.ExactFreeStarts.Contains(slotStart))
                        providerState = Round1BusyState.Unknown;
                    var state = !verified && providerState == Round1BusyState.Free
                        ? Round1BusyState.Unknown : providerState;
                    intervals.Add(new Round1AvailabilityInterval(slotStart, slotEnd, state));
                    if (state == Round1BusyState.Free)
                        slots.Add(new Round1Slot(slotStart, slotEnd, selection.Correlation));
                }
            }
            var taEvidence = evidence.Ta!;
            var observedAt = evidence.Room != null && evidence.Room.ObservedAt > taEvidence.ObservedAt
                ? evidence.Room.ObservedAt : taEvidence.ObservedAt;
            var expiresAt = evidence.Room != null && evidence.Room.ExpiresAt < taEvidence.ExpiresAt
                ? evidence.Room.ExpiresAt : taEvidence.ExpiresAt;
            return new Round1AvailabilityResult(selection, evidence.EvidenceId,
                observedAt.UtcDateTime, expiresAt.UtcDateTime, slots, intervals,
                evidence.CoverageStatus, evidence.ProviderStatus);
        }

        public static Round1Slot ValidateSave(Round1Selection selection, DateTime startUtc,
            DateTime endUtc, IRound1AvailabilityProvider provider, Func<DateTime> utcNow)
        {
            if (selection.Mode != Round1InterviewMode.Offline)
                throw new OperationError("AVAILABILITY_REQUEST_INVALID");
            var nowUtc = utcNow();
            if (startUtc.Kind != DateTimeKind.Utc || endUtc.Kind != DateTimeKind.Utc ||
                endUtc - startUtc != TimeSpan.FromMinutes(30) || startUtc <= nowUtc)
                throw new OperationError("AVAILABILITY_SLOT_INVALID");
            if (!provider.IsOperational) throw new OperationError("AVAILABILITY_PROVIDER_UNAVAILABLE");
            // Evidence is fetched server-side for this save, never supplied by a browser flag or JSON body.
            var evidence = provider.Query(selection, nowUtc);
            var result = Calculate(selection, evidence, utcNow());
            return result.Slots.SingleOrDefault(slot => slot.StartUtc == startUtc && slot.EndUtc == endUtc)
                ?? throw new OperationError("AVAILABILITY_SLOT_UNAVAILABLE");
        }

        internal static DateTime Utc(DateTime local) => TimeZoneInfo.ConvertTimeToUtc(local, Zone());

        private static Round1ProviderInterval[] ValidateResource(Round1ResourceEvidence? evidence,
            Guid resource, Guid correlation, DateTime start, DateTime end, DateTime now)
        {
            if (evidence == null || !evidence.Complete || evidence.Intervals.Count == 0 ||
                evidence.Intervals.Count > 2048)
                throw new OperationError("AVAILABILITY_EVIDENCE_INCOMPLETE");
            if (evidence.Resource != resource || evidence.Correlation != correlation ||
                evidence.Start.UtcDateTime != start || evidence.End.UtcDateTime != end)
                throw new OperationError("AVAILABILITY_EVIDENCE_MISMATCH");
            if (evidence.ObservedAt.UtcDateTime > now || evidence.ExpiresAt.UtcDateTime <= now ||
                evidence.ExpiresAt <= evidence.ObservedAt || now - evidence.ObservedAt.UtcDateTime > MaximumEvidenceAge ||
                evidence.ExpiresAt - evidence.ObservedAt > MaximumEvidenceAge)
                throw new OperationError("AVAILABILITY_EVIDENCE_STALE");
            if (evidence.Intervals.Any(interval => interval == null))
                throw new OperationError("AVAILABILITY_EVIDENCE_INCOMPLETE");
            var ordered = evidence.Intervals.OrderBy(interval => interval.Start).ToArray();
            var cursor = new DateTimeOffset(start);
            foreach (var interval in ordered)
            {
                if (interval.Start != cursor || interval.End <= interval.Start || interval.End.UtcDateTime > end)
                    throw new OperationError("AVAILABILITY_EVIDENCE_INCOMPLETE");
                cursor = interval.End;
            }
            if (cursor.UtcDateTime != end) throw new OperationError("AVAILABILITY_EVIDENCE_INCOMPLETE");
            return ordered;
        }

        private static Round1BusyState CombinedState(IEnumerable<Round1ProviderInterval>? room,
            IEnumerable<Round1ProviderInterval> ta, DateTime start, DateTime end)
        {
            var states = new List<Round1BusyState> { StateForSlot(ta, start, end) };
            if (room != null) states.Add(StateForSlot(room, start, end));
            if (states.Any(state => state == Round1BusyState.Busy ||
                state == Round1BusyState.Tentative || state == Round1BusyState.OutOfOffice))
                return Round1BusyState.Busy;
            return states.All(state => state == Round1BusyState.Free)
                ? Round1BusyState.Free : Round1BusyState.Unknown;
        }

        private static Round1BusyState StateForSlot(IEnumerable<Round1ProviderInterval> intervals,
            DateTime start, DateTime end)
        {
            var overlaps = intervals.Where(interval =>
                interval.Start.UtcDateTime < end && interval.End.UtcDateTime > start).ToArray();
            if (overlaps.Length == 0) return Round1BusyState.Unknown;
            if (overlaps.Any(interval => interval.State == Round1BusyState.Busy ||
                interval.State == Round1BusyState.Tentative ||
                interval.State == Round1BusyState.OutOfOffice))
                return Round1BusyState.Busy;
            return overlaps.All(interval => interval.State == Round1BusyState.Free)
                ? Round1BusyState.Free : Round1BusyState.Unknown;
        }
    }
}
