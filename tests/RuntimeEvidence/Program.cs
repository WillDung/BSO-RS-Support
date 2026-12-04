using System.Reflection;
using BsoRs.BookingRuntime;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Messages;
using Microsoft.Xrm.Sdk.Metadata;
using Microsoft.Xrm.Sdk.Query;

var now = new DateTime(2030, 1, 1, 0, 0, 0, DateTimeKind.Utc);
var issuer = Guid.NewGuid();
var consumer = Guid.NewGuid();
var serviceUser = Guid.NewGuid();
var authority = new Authority();
var database = new SyntheticService();
var settings = new EvidenceProofSettings { Enabled = true, ServiceUserId = serviceUser,
    IssuerUserId = issuer, ConsumerUserId = consumer, SigningKey = Enumerable.Range(1, 32).Select(x => (byte)x).ToArray() };
IPluginExecutionContext Context(Guid user) => ContextProxy.Make(serviceUser, user);
EvidenceProofStore Store(Guid user) => new(database, Context(user), settings, authority, () => now);
var work = new WorkItem(Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(), new string('a', 64),
    Guid.NewGuid(), "initial-version", Guid.NewGuid(), Guid.NewGuid(), new string('b', 64),
    "work-version", WorkState.Claimed, 1, Guid.NewGuid(), now.AddMinutes(3));
var claim = Guid.NewGuid();
var outcome = Guid.NewGuid();
EvidenceBinding Binding(WorkItem w = null, Guid? worker = null, Guid? claimId = null,
    string claimVersion = "claim-version", string eventDigest = null,
    EvidenceDisposition disposition = EvidenceDisposition.Confirmed, Guid? correlation = null) =>
    new(w ?? work, worker ?? consumer, claimId ?? claim, claimVersion,
        eventDigest ?? EvidenceBinding.DigestEventId("synthetic-event"), disposition, correlation ?? outcome);
var checks = 0;
void Check(bool result, string name) { checks++; if (!result) throw new Exception(name); }
void Reject(Action action, string name)
{
    checks++;
    try { action(); }
    catch (Exception ex) when (ex is InvalidOperationException || ex is System.ServiceModel.FaultException) { return; }
    throw new Exception(name);
}
Guid SeedSignedRow(EvidenceBinding b = null, EvidencePurpose p = EvidencePurpose.Commit)
{
    b ??= Binding();
    var signer = Store(issuer);
    var type = typeof(EvidenceProofStore);
    var digest = (string)type.GetMethod("BindingDigest", BindingFlags.Static | BindingFlags.NonPublic)
        .Invoke(null, new object[] { b });
    var id = Guid.NewGuid();
    var expiry = now.AddMinutes(1);
    var mac = (string)type.GetMethod("Mac", BindingFlags.Instance | BindingFlags.NonPublic)
        .Invoke(signer, new object[] { id, p, digest, now, expiry, false });
    var row = new Entity("os_sr_bke", id);
    row["os_sr_bke_purp"] = (int)p;
    row["os_sr_bke_bnd"] = digest;
    row["os_sr_bke_iat"] = now;
    row["os_sr_bke_exp"] = expiry;
    row["os_sr_bke_used"] = false;
    row["os_sr_bke_mac"] = mac;
    database.Create(row);
    return id;
}
void Consume(Guid id, EvidenceBinding b = null, EvidencePurpose p = EvidencePurpose.Commit) =>
    Store(consumer).VerifyAndConsume(b ?? Binding(), id, p);

Reject(() => Store(issuer).Issue(Binding(), EvidencePurpose.Commit, now.AddMinutes(1)), "issuance blocked without authenticated handoff");
Check(database.Rows.Count == 0 && authority.Reads == 0 && authority.Quiescence == 0, "callbacks cannot authorize issuance");
var proof = SeedSignedRow();
Check(database.Rows[proof].Attributes.Values.OfType<string>().All(s => !s.Contains("synthetic-event")), "no raw event");
Consume(proof);
Reject(() => Consume(proof), "replay");
database.Rows[proof]["os_sr_bke_used"] = false;
Reject(() => Consume(proof), "used-bit tamper");
var changed = SeedSignedRow();
Reject(() => Consume(changed, Binding(claimVersion: "changed")), "claim version");
Reject(() => Consume(changed, Binding(claimId: Guid.NewGuid())), "claim id");
Reject(() => Consume(changed, Binding(eventDigest: new string('c', 64))), "event");
Reject(() => Consume(changed, Binding(disposition: EvidenceDisposition.Failed)), "disposition");
Reject(() => Consume(changed, Binding(correlation: Guid.NewGuid())), "outcome correlation");
Reject(() => Consume(changed, Binding(worker: Guid.NewGuid())), "worker");
Reject(() => Consume(changed, Binding(correlation: Guid.Empty), EvidencePurpose.Checkpoint), "purpose");
var otherWork = new WorkItem(work.OperationId, work.CandidateId, work.ActorId, work.Fingerprint,
    work.ScopeId, work.IntentVersion, work.ReceiptCorrelationId, work.QueryCorrelationId,
    work.ReferenceFingerprint, work.Version, work.State, work.Fence + 1, work.LeaseId, work.LeaseUntilUtc);
Reject(() => Consume(changed, Binding(w: otherWork)), "fence");
Consume(changed);
var checkpoint = SeedSignedRow(Binding(correlation: Guid.Empty), EvidencePurpose.Checkpoint);
Consume(checkpoint, Binding(correlation: Guid.Empty), EvidencePurpose.Checkpoint);
Reject(() => Consume(SeedSignedRow(Binding(correlation: Guid.Empty)), Binding(correlation: Guid.Empty)), "commit correlation required");
Reject(() => Consume(SeedSignedRow(Binding(correlation: work.OperationId)), Binding(correlation: work.OperationId)), "commit correlation distinct");
Reject(() => Consume(SeedSignedRow(Binding(), EvidencePurpose.Checkpoint), Binding(), EvidencePurpose.Checkpoint), "checkpoint correlation empty");
Reject(() => Store(consumer).Issue(Binding(), EvidencePurpose.Commit, now.AddMinutes(1)), "issuer identity");
Reject(() => Store(issuer).VerifyAndConsume(Binding(), Guid.NewGuid(), EvidencePurpose.Commit), "consumer identity");
var expires = SeedSignedRow();
now = now.AddMinutes(1);
Reject(() => Consume(expires), "expiry equality");
now = now.AddMinutes(-1);
var tamper = SeedSignedRow();
database.Rows[tamper]["os_sr_bke_bnd"] = new string('d', 64);
Reject(() => Consume(tamper), "tampered row");
var mac = SeedSignedRow();
database.Rows[mac]["os_sr_bke_mac"] = new string('e', 64);
Reject(() => Consume(mac), "tampered MAC");
var race = SeedSignedRow();
database.FailNextCas = true;
Reject(() => Consume(race), "CAS conflict");
Consume(race);
var keyProof = SeedSignedRow();
settings.SigningKey[0] ^= 1;
Reject(() => Consume(keyProof), "wrong key");
settings.SigningKey[0] ^= 1;
Consume(keyProof);
settings.Enabled = false;
Reject(() => Consume(keyProof), "disabled");
settings.Enabled = true;
database.Concurrency = false;
Reject(() => Consume(keyProof), "metadata concurrency");
database.Concurrency = true;
var original = database.Rows.Count;
Reject(() => Store(issuer).Issue(Binding(), EvidencePurpose.Commit, DateTime.SpecifyKind(now.AddMinutes(1), DateTimeKind.Unspecified)), "UTC expiry");
Check(database.Rows.Count == original, "invalid issuance writes nothing");
Console.WriteLine($"RuntimeEvidence: {checks} assertions passed (preseeded synthetic MAC rows; issuance disabled)");

public sealed class Authority : IEvidenceIssuanceAuthority
{
    public bool Readback = true, Quiet = true;
    public int Reads, Quiescence;
    public void RequireIndependentProviderReadback(IPluginExecutionContext c, EvidenceBinding b, EvidencePurpose p)
    { Reads++; if (!Readback) throw new InvalidOperationException("readback"); }
    public void RequireDispatchQuiescence(IPluginExecutionContext c, EvidenceBinding b, EvidencePurpose p)
    { Quiescence++; if (!Quiet) throw new InvalidOperationException("quiescence"); }
}

public class ContextProxy : DispatchProxy
{
    private Guid user, initiating;
    public static IPluginExecutionContext Make(Guid user, Guid initiating)
    {
        var result = Create<IPluginExecutionContext, ContextProxy>();
        var proxy = (ContextProxy)(object)result;
        proxy.user = user; proxy.initiating = initiating;
        return result;
    }
    protected override object Invoke(MethodInfo method, object[] args) => method.Name switch
    {
        "get_UserId" => user, "get_InitiatingUserId" => initiating,
        "get_IsInTransaction" => true, "get_Stage" => 30, "get_Mode" => 0, "get_Depth" => 1,
        _ => throw new NotSupportedException(method.Name)
    };
}

public sealed class SyntheticService : IOrganizationService
{
    public readonly Dictionary<Guid, Entity> Rows = new();
    public bool Concurrency = true, FailNextCas;
    public Guid Create(Entity entity)
    {
        if (Rows.ContainsKey(entity.Id)) throw new InvalidOperationException("duplicate");
        entity.RowVersion = "1";
        Rows.Add(entity.Id, entity);
        return entity.Id;
    }
    public Entity Retrieve(string entityName, Guid id, ColumnSet columnSet)
    {
        if (!Rows.TryGetValue(id, out var source)) throw new InvalidOperationException("missing");
        var copy = new Entity(entityName, id) { RowVersion = source.RowVersion };
        foreach (var pair in source.Attributes) copy[pair.Key] = pair.Value;
        return copy;
    }
    public OrganizationResponse Execute(OrganizationRequest request)
    {
        if (request is RetrieveEntityRequest)
        {
            var response = new RetrieveEntityResponse();
            var metadata = new EntityMetadata { LogicalName = "os_sr_bke" };
            typeof(EntityMetadata).GetProperty("IsOptimisticConcurrencyEnabled").SetValue(metadata, Concurrency);
            response.Results["EntityMetadata"] = metadata;
            return response;
        }
        if (request is UpdateRequest update)
        {
            var original = Rows[update.Target.Id];
            if (update.ConcurrencyBehavior != ConcurrencyBehavior.IfRowVersionMatches ||
                update.Target.RowVersion != original.RowVersion || FailNextCas)
            {
                FailNextCas = false;
                throw new InvalidOperationException("cas");
            }
            original["os_sr_bke_used"] = update.Target["os_sr_bke_used"];
            original["os_sr_bke_mac"] = update.Target["os_sr_bke_mac"];
            original.RowVersion = "2";
            return new UpdateResponse();
        }
        throw new NotSupportedException();
    }
    public void Update(Entity entity) => throw new NotSupportedException();
    public void Delete(string entityName, Guid id) => throw new NotSupportedException();
    public EntityCollection RetrieveMultiple(QueryBase query) => throw new NotSupportedException();
    public void Associate(string entityName, Guid id, Relationship relationship, EntityReferenceCollection relatedEntities) => throw new NotSupportedException();
    public void Disassociate(string entityName, Guid id, Relationship relationship, EntityReferenceCollection relatedEntities) => throw new NotSupportedException();
}
