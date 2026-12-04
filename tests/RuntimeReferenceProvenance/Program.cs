using BsoRs.BookingRuntime;

var checks = 0;
void Check(bool condition)
{
    checks++;
    if (!condition) throw new Exception("Synthetic provenance assertion failed: " + checks);
}

var resolver = new Resolver();
var keys = new Keys();
var provenance = new ReferenceProvenance(resolver, keys);
var lookup = new ReferenceLookup(resolver.Value.OperationId, resolver.Value.CandidateId, resolver.Value.QueryId);
var digest = provenance.Create(lookup);
Check(digest.Length == 64 && digest.All(c => "0123456789abcdef".Contains(c)));
Check(digest == "c3131b38aca18c25f0f65f8e93d3521c8609a2224d196e726da4bbcffe55a10b");
Check(keys.Last.All(b => b == 0));
Check(provenance.Verify(lookup, digest));
Check(keys.Last.All(b => b == 0));
Check(!provenance.Verify(lookup, new string('0', 64)));
Check(!provenance.Verify(lookup, digest.ToUpperInvariant()));
Check(!provenance.Verify(lookup, digest.Substring(1)));
Check(!provenance.Verify(new ReferenceLookup(Guid.NewGuid(), lookup.CandidateId, lookup.QueryId), digest));
Check(!provenance.Verify(new ReferenceLookup(lookup.OperationId, lookup.CandidateId, Guid.NewGuid()), digest));
Check(!provenance.Verify(new ReferenceLookup(lookup.OperationId, Guid.NewGuid(), lookup.QueryId), digest));
Check(!provenance.Verify(new ReferenceLookup(Guid.Empty, lookup.CandidateId, lookup.QueryId), digest));

var verified = provenance.ResolveVerified(lookup, digest);
Check(verified != null && !ReferenceEquals(verified, resolver.Value));
resolver.Value.CvVersion = "changed";
Check(verified.CvVersion == "v1");
Check(!provenance.Verify(lookup, digest));
resolver.Value.CvVersion = "v1";
Check(provenance.Verify(lookup, digest));

Action<ReferenceContext>[] changes =
{
    c => c.ActorId = Guid.NewGuid(), c => c.ScopeId = Guid.NewGuid(),
    c => c.CandidateVersion = "v2", c => c.IntentVersion = "v2", c => c.QueryVersion = "v2",
    c => c.StartUtc = c.StartUtc.AddMinutes(1), c => c.EndUtc = c.EndUtc.AddMinutes(1),
    c => c.OrganizerMailbox = "other@example.invalid", c => c.OrganizerMailboxVersion = "v2",
    c => c.CandidateMailbox = "other@example.invalid", c => c.CandidateMailboxVersion = "v2",
    c => c.TaId = Guid.NewGuid(), c => c.TaVersion = "v2", c => c.TaMailbox = "other@example.invalid",
    c => c.TaMailboxVersion = "v2", c => c.RoomId = Guid.NewGuid(), c => c.RoomVersion = "v2",
    c => c.RoomMailbox = "other@example.invalid", c => c.RoomMailboxVersion = "v2",
    c => c.CareerId = Guid.NewGuid(), c => c.CareerVersion = "v2",
    c => c.CvUrl = "https://example.invalid/other", c => c.CvVersion = "v2",
    c => c.OperationId = Guid.NewGuid(), c => c.CandidateId = Guid.NewGuid(), c => c.QueryId = Guid.NewGuid()
};
foreach (var change in changes)
{
    resolver.Value = Fixtures.Context();
    change(resolver.Value);
    Check(!provenance.Verify(lookup, digest));
}
resolver.Value = Fixtures.Context();
resolver.Value.TaMailbox = "  TA@EXAMPLE.INVALID  ";
resolver.Value.Mode = "ONSITE";
Check(provenance.Verify(lookup, digest));
resolver.Value = Fixtures.Context();
resolver.Value.CvUrl = "https://example.invalid/cv/é";
var composed = provenance.Create(lookup);
resolver.Value.CvUrl = "https://example.invalid/cv/e\u0301";
Check(provenance.Verify(lookup, composed));
resolver.Value = Fixtures.Context();
resolver.Value.Mode = "online";
Check(!provenance.Verify(lookup, digest));
resolver.Value.RoomId = null;
resolver.Value.RoomVersion = null;
resolver.Value.RoomMailbox = null;
resolver.Value.RoomMailboxVersion = null;
var online = provenance.Create(lookup);
Check(provenance.Verify(lookup, online) && online != digest);
resolver.Value = Fixtures.Context();
resolver.Value.StartUtc = DateTime.SpecifyKind(resolver.Value.StartUtc, DateTimeKind.Unspecified);
Check(!provenance.Verify(lookup, digest));
resolver.Value = Fixtures.Context();
resolver.Value.CvUrl = "http://example.invalid/cv";
Check(!provenance.Verify(lookup, digest));
resolver.Value = Fixtures.Context();
resolver.Value.TaMailbox = "ta@example.invalid\ninjected";
Check(!provenance.Verify(lookup, digest));
resolver.Value = Fixtures.Context();
resolver.Value.ScopeId = Guid.Empty;
Check(!provenance.Verify(lookup, digest));
resolver.Value = Fixtures.Context();
resolver.Value.EndUtc = resolver.Value.StartUtc;
Check(!provenance.Verify(lookup, digest));
resolver.Value = Fixtures.Context();
resolver.Value.QueryVersion = " v1";
Check(!provenance.Verify(lookup, digest));
resolver.Value = Fixtures.Context();

try { provenance.CreateBound(lookup, "v1"); Check(false); }
catch (InvalidOperationException ex) { Check(ex.Message == "REFERENCE_PROVENANCE_UNAVAILABLE"); }
var legacyCompute = typeof(ReferenceProvenance).GetMethod("Compute",
    System.Reflection.BindingFlags.NonPublic | System.Reflection.BindingFlags.Instance)!;
var legacyBytes = (byte[])legacyCompute.Invoke(provenance,
    new object[] { lookup, resolver.Value, "bso-reference-provenance-v2" })!;
var legacyBound = Convert.ToHexString(legacyBytes).ToLowerInvariant();
resolver.Value.CvVersion = "candidate-url-v1";
var bound = provenance.CreateBound(lookup, "v1");
Check(provenance.ResolveBound(lookup, legacyBound, "v1") == null);
resolver.Value.CvUrl = "https://example.invalid/cv/é";
var exactUrlBound = provenance.CreateBound(lookup, "v1");
resolver.Value.CvUrl = "https://example.invalid/cv/e\u0301";
Check(provenance.ResolveBound(lookup, exactUrlBound, "v1") == null);
resolver.Value.CvUrl = "https://example.invalid/cv";
Check(bound != digest && bound.Length == 64);
Check(provenance.ResolveBound(lookup, bound, "v1")?.IntentVersion == "v1");
Check(provenance.ResolveBound(lookup, digest, "v1") == null);
Check(provenance.ResolveVerified(lookup, bound) == null);
Check(provenance.ResolveBound(lookup, bound, "v2") == null);
Check(provenance.ResolveBound(lookup, bound, " v1") == null);
Check(provenance.ResolveBound(lookup, bound.ToUpperInvariant(), "v1") == null);
try { provenance.CreateBound(lookup, "v2"); Check(false); }
catch (InvalidOperationException ex) { Check(ex.Message == "REFERENCE_PROVENANCE_UNAVAILABLE"); }
resolver.Value.IntentVersion = "v2";
var current = provenance.ResolveBound(lookup, bound, "v1");
Check(current != null && current.IntentVersion == "v2");
Check(!provenance.Verify(lookup, digest));
resolver.Value.IntentVersion = " v2";
Check(provenance.ResolveBound(lookup, bound, "v1") == null);
resolver.Value = Fixtures.Context();
foreach (var change in changes)
{
    resolver.Value = Fixtures.Context();
    resolver.Value.CvVersion = "candidate-url-v1";
    change(resolver.Value);
    if (resolver.Value.IntentVersion == "v2") continue;
    Check(provenance.ResolveBound(lookup, bound, "v1") == null);
}
resolver.Value = Fixtures.Context();
keys.Length = 31;
Check(!provenance.Verify(lookup, digest) && keys.Last.All(b => b == 0));
Check(provenance.ResolveBound(lookup, bound, "v1") == null);
keys.Length = 32;
keys.Seed = 99;
Check(!provenance.Verify(lookup, digest));
keys.Seed = 1;
resolver.Throw = true;
Check(!provenance.Verify(lookup, digest));
try { provenance.Create(lookup); Check(false); }
catch (InvalidOperationException ex) { Check(ex.Message == "REFERENCE_PROVENANCE_UNAVAILABLE" && ex.InnerException == null); }
Console.WriteLine($"Reference provenance: {checks} synthetic assertions passed.");

sealed class Resolver : IReferenceContextResolver
{
    public ReferenceContext Value = Fixtures.Context();
    public bool Throw;
    public ReferenceContext Resolve(ReferenceLookup lookup) => Throw ? throw new Exception("private") : Value;
}

sealed class Keys : IReferenceKeySource
{
    public int Length = 32;
    public byte Seed = 1;
    public byte[] Last;
    public byte[] GetKey() => Last = Enumerable.Repeat(Seed, Length).ToArray();
}

static class Fixtures
{
    public static ReferenceContext Context() => new()
    {
        OperationId = Guid.Parse("10000000-0000-0000-0000-000000000001"),
        CandidateId = Guid.Parse("10000000-0000-0000-0000-000000000002"),
        QueryId = Guid.Parse("10000000-0000-0000-0000-000000000003"),
        ActorId = Guid.Parse("10000000-0000-0000-0000-000000000004"),
        ScopeId = Guid.Parse("10000000-0000-0000-0000-000000000005"),
        CandidateVersion = "v1", IntentVersion = "v1", QueryVersion = "v1",
        Mode = "onsite", StartUtc = new DateTime(2030, 1, 1, 9, 0, 0, DateTimeKind.Utc),
        EndUtc = new DateTime(2030, 1, 1, 9, 30, 0, DateTimeKind.Utc),
        OrganizerMailbox = "organizer@example.invalid", OrganizerMailboxVersion = "v1",
        CandidateMailbox = "candidate@example.invalid", CandidateMailboxVersion = "v1",
        TaId = Guid.Parse("10000000-0000-0000-0000-000000000006"), TaVersion = "v1",
        TaMailbox = "ta@example.invalid", TaMailboxVersion = "v1",
        RoomId = Guid.Parse("10000000-0000-0000-0000-000000000007"), RoomVersion = "v1",
        RoomMailbox = "room@example.invalid", RoomMailboxVersion = "v1",
        CareerId = Guid.Parse("10000000-0000-0000-0000-000000000008"), CareerVersion = "v1",
        CvUrl = "https://example.invalid/cv", CvVersion = "v1"
    };
}
