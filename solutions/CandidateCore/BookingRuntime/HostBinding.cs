#if STAGE_B
using System;
using Microsoft.Xrm.Sdk;

namespace BsoRs.BookingRuntime
{
    // The authoritative host reads the current assignment on each call. Revocation
    // removes it. Reassignment requires a fresh scope (existing grants bind scope).
    internal sealed class BookingAssignment
    {
        internal readonly Guid Organization, Actor, Writer, Worker, Role, Candidate, Scope;
        internal readonly DateTime ExpiresUtc;
        internal readonly bool OnlineLocationVerified;

        internal BookingAssignment(Guid organization, Guid actor, Guid writer, Guid worker, Guid role,
            Guid candidate, Guid scope, DateTime expiresUtc, bool onlineLocationVerified = false)
        {
            Organization = organization;
            Actor = actor;
            Writer = writer;
            Worker = worker;
            Role = role;
            Candidate = candidate;
            Scope = scope;
            ExpiresUtc = expiresUtc;
            OnlineLocationVerified = onlineLocationVerified;
        }
    }

    internal sealed class BookingAssignments
    {
        internal const string ParentScope = "os_sr_booking_authorized_scope";
        private readonly Func<Guid, Guid, Guid, BookingAssignment?> read;

        internal BookingAssignments(Func<Guid, Guid, Guid, BookingAssignment?> read) =>
            this.read = read ?? throw new ArgumentNullException(nameof(read));

        internal BookingAssignment Require(IPluginExecutionContext context)
        {
            if (context == null || context.Stage != 30 || context.Mode != 0 || !context.IsInTransaction ||
                context.OrganizationId == Guid.Empty || context.UserId == Guid.Empty ||
                context.InitiatingUserId == Guid.Empty ||
                !context.InputParameters.TryGetValue("CandidateId", out var raw) ||
                !(raw is Guid candidate) || candidate == Guid.Empty)
                throw Denied();

            BookingAssignment? a;
            try { a = read(context.OrganizationId, context.InitiatingUserId, candidate); }
            catch (Exception) { throw Denied(); }
            if (a == null || a.Organization != context.OrganizationId || a.Actor != context.InitiatingUserId ||
                a.Candidate != candidate || a.Writer != context.UserId || a.Worker == Guid.Empty ||
                a.Actor == a.Writer || a.Writer == a.Worker || a.Worker == a.Actor ||
                a.Role == Guid.Empty || a.Scope == Guid.Empty || a.ExpiresUtc.Kind != DateTimeKind.Utc ||
                a.ExpiresUtc <= DateTime.UtcNow) throw Denied();
            return a;
        }

        internal void Recheck(IPluginExecutionContext context, BookingAssignment previous)
        {
            var current = Require(context);
            if (current.Scope != previous.Scope || current.Worker != previous.Worker ||
                current.Candidate != previous.Candidate || current.Role != previous.Role ||
                current.OnlineLocationVerified != previous.OnlineLocationVerified) throw Denied();
        }

        private static InvalidPluginExecutionException Denied() =>
            new InvalidPluginExecutionException("BOOKING_ASSIGNMENT_DENIED");
    }
}
#endif
