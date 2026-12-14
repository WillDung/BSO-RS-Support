using BsoRs.BookingRuntime;
using Microsoft.Xrm.Sdk;
using os_sr_cact.BookingRuntime;

internal static partial class Program
{
    // Test-only synthetic source; production still requires an authorized resolver.
    private sealed class SnapshotResolverFactory : IBookingReferenceResolverFactory, IReferenceContextResolver
    {
        private readonly Fixture fixture;
        internal bool Fail;
        internal bool Drift;
        internal bool UseIntent { get; set; }
        internal SnapshotResolverFactory(Fixture fixture) => this.fixture = fixture;
        public IReferenceContextResolver Create(IOrganizationService service, IPluginExecutionContext context) => this;
        public ReferenceContext Resolve(ReferenceLookup lookup)
        {
            if (Fail) throw new InvalidOperationException();
            var intent = fixture.Service.GetByValue("os_sr_intv", "os_sr_intv_idem", lookup.OperationId.ToString("D"));
            var reference = new ReferenceContext
            {
                OperationId = lookup.OperationId, CandidateId = lookup.CandidateId, QueryId = lookup.QueryId,
                ActorId = Actor, ScopeId = BookingScope, CandidateVersion = "1", IntentVersion = intent.RowVersion,
                QueryVersion = "1", Mode = "onsite",
                StartUtc = new DateTime(2030, 1, 1, 9, 0, 0, DateTimeKind.Utc),
                EndUtc = new DateTime(2030, 1, 1, 9, 30, 0, DateTimeKind.Utc),
                OrganizerMailbox = "organizer@example.invalid", OrganizerMailboxVersion = "1",
                CandidateMailbox = "candidate@example.invalid", CandidateMailboxVersion = "1",
                TaId = Ta, TaVersion = "1", TaMailbox = "ta@example.invalid", TaMailboxVersion = "1",
                RoomId = Room, RoomVersion = "1", RoomMailbox = "room@example.invalid", RoomMailboxVersion = "1",
                CareerId = Career, CareerVersion = "1",
                CvUrl = Drift ? "https://example.invalid/changed" : "https://example.invalid/cv", CvVersion = "candidate-url-v1"
            };
            if (UseIntent)
            {
                reference.StartUtc = intent.GetAttributeValue<DateTime>("os_sr_intv_strt");
                reference.EndUtc = intent.GetAttributeValue<DateTime>("os_sr_intv_end");
                reference.CandidateVersion = intent.GetAttributeValue<string>("os_sr_intv_cvrv");
                reference.CandidateMailbox = "synthetic.candidate@example.invalid";
                reference.TaMailbox = "synthetic.ta@example.invalid";
                reference.RoomMailbox = "synthetic.room@example.invalid";
                reference.CvUrl = fixture.Resolver.CvUrl;
                if (!intent.Contains("os_sr_intv_loc"))
                {
                    reference.Mode = "online";
                    reference.RoomId = null;
                    reference.RoomVersion = reference.RoomMailbox = reference.RoomMailboxVersion = null;
                }
            }
            return reference;
        }
    }

    private sealed class SnapshotKeys : IReferenceKeySource
    {
        public byte[] GetKey() => Enumerable.Repeat((byte)42, 32).ToArray();
    }
}
