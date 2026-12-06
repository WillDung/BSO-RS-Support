using System.Reflection;
using BsoRs.BookingRuntime;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Messages;
using Microsoft.Xrm.Sdk.Metadata;
using Microsoft.Xrm.Sdk.Query;

static class WorkItemStoreTests
{
    static void Throws(Action action, Action<bool, string> check, string name)
    {
        try { action(); check(false, name); }
        catch (InvalidOperationException) { check(true, name); }
    }

    public static void Run(Action<bool, string> check)
    {
        var fake = new SdkFake();
        var context = DispatchProxy.Create<IPluginExecutionContext, PluginContextProxy>();
        var proxy = (PluginContextProxy)(object)context;
        var writer = Guid.NewGuid();
        proxy.Values["UserId"] = writer;
        proxy.Values["InitiatingUserId"] = Guid.NewGuid();
        proxy.Values["IsInTransaction"] = true;
        proxy.Values["Mode"] = 0;
        proxy.Values["Stage"] = 30;
        proxy.Values["Depth"] = 1;
        var policy = new ServerPolicy();
        var settings = new WorkItemStoreSettings
        {
            Enabled = true,
            AuthorizedWriterId = writer,
            StateValues = Enum.GetValues<WorkState>().ToDictionary(s => s, s => (int)s + 100)
        };
        var now = new DateTime(2030, 1, 1, 0, 0, 0, DateTimeKind.Utc);
        var store = new WorkItemDataverseStore(fake, context, policy, settings, () => now);
        var item = NewItem();

        fake.KeyActive = false;
        Throws(() => store.EnqueueRequested(item), check, "SDK active key metadata required");
        fake.KeyActive = true;
        fake.ConcurrencyEnabled = false;
        Throws(() => store.EnqueueRequested(item), check, "SDK optimistic concurrency metadata required");
        fake.ConcurrencyEnabled = true;
        settings.Enabled = false;
        var disabled = new WorkItemDataverseStore(fake, context, policy, settings, () => now);
        Throws(() => disabled.EnqueueRequested(item), check, "SDK disabled closed");
        settings.Enabled = true;
        proxy.Values["IsInTransaction"] = false;
        Throws(() => store.EnqueueRequested(item), check, "SDK transaction required");
        proxy.Values["IsInTransaction"] = true;
        proxy.Values["Mode"] = 1;
        Throws(() => store.EnqueueRequested(item), check, "SDK asynchronous execution rejected");
        proxy.Values["Mode"] = 0;
        proxy.Values["UserId"] = Guid.NewGuid();
        Throws(() => store.EnqueueRequested(item), check, "SDK writer identity required");
        proxy.Values["UserId"] = writer;
        policy.Atomic = false;
        Throws(() => store.EnqueueRequested(item), check, "SDK atomic intent hook required");
        policy.Atomic = true;
        policy.Allow = false;
        Throws(() => store.EnqueueRequested(item), check, "SDK authorization required");
        policy.Allow = true;

        Throws(() => fake.Transaction(() =>
        {
            store.EnqueueRequested(item);
            throw new InvalidOperationException("synthetic transaction failure");
        }), check, "SDK modeled transaction rollback propagates");
        check(store.Read(item.OperationId) == null, "SDK failed transaction leaves no work");
        fake.Transaction(() => store.EnqueueRequested(item));
        var requested = store.Read(item.OperationId);
        check(requested.State == WorkState.Requested && requested.Fence == 0 &&
            requested.CandidateId == item.CandidateId && requested.ActorId == item.ActorId,
            "SDK durable requested round trip");
        Throws(() => store.EnqueueRequested(item), check, "SDK duplicate enqueue rejected");
        check(!store.TryLease(requested, Guid.NewGuid(), now.AddSeconds(1), now.AddMinutes(1)),
            "SDK future caller clock rejected");
        check(!store.TryLease(requested, Guid.NewGuid(), now, now.AddMinutes(6)),
            "SDK lease duration bounded");
        var lease = Guid.NewGuid();
        check(store.TryLease(requested, lease, now, now.AddMinutes(1)), "SDK lease persisted");
        var leased = store.Read(item.OperationId);
        check(leased.State == WorkState.Leased && leased.Fence == 1 && leased.LeaseId == lease,
            "SDK leased binding round trip");
        check(!store.TryLease(requested, Guid.NewGuid(), now, now.AddMinutes(1)),
            "SDK stale row version rejected");
        var forged = new WorkItem(leased.OperationId, leased.CandidateId, Guid.NewGuid(), leased.Fingerprint,
            leased.ScopeId, leased.IntentVersion, leased.ReceiptCorrelationId, leased.QueryCorrelationId,
            leased.ReferenceFingerprint, leased.Version, leased.State, leased.Fence, leased.LeaseId, leased.LeaseUntilUtc);
        check(!store.TryReserve(forged, now), "SDK forged binding rejected");
        var originalNow = now;
        policy.OnAuthorize = mutation => { if (mutation == WorkItemMutation.Reserve) now = leased.LeaseUntilUtc; };
        Throws(() => fake.Transaction(() => store.TryReserve(leased, originalNow)), check,
            "SDK claim rejects lease expiry during authorization");
        policy.OnAuthorize = null;
        now = originalNow;
        check(store.Read(item.OperationId).State == WorkState.Leased &&
            store.Read(item.OperationId).Version == leased.Version, "SDK expired claim rolls back");
        check(store.TryReserve(leased, now), "SDK claim persisted");
        var claimed = store.Read(item.OperationId);
        check(claimed.State == WorkState.Claimed && claimed.Fence == 1, "SDK claimed state");
        check(!store.TryReserve(leased, now), "SDK stale reservation rejected");
        check(!store.TryCommit(claimed, null, now), "SDK outcome closed without A");
        now = now.AddMinutes(1);
        check(!store.TryMarkUncertain(claimed, now), "SDK expired lease cannot mutate");
        policy.Recover = false;
        Throws(() => store.TryLease(claimed, Guid.NewGuid(), now, now.AddMinutes(1)),
            check, "SDK recovery requires server policy");
        policy.Recover = true;
        check(store.TryLease(claimed, Guid.NewGuid(), now, now.AddMinutes(1)), "SDK expired recovery lease");
        var recovered = store.Read(item.OperationId);
        check(recovered.Fence == 2 && recovered.State == WorkState.Claimed, "SDK recovery fenced");
        check(!store.TryMarkUncertain(claimed, now), "SDK stale fence denied");
        fake.FailUpdate = true;
        Throws(() => store.TryMarkUncertain(recovered, now), check, "SDK fault escapes transaction");
        check(store.Read(item.OperationId).State == WorkState.Claimed, "SDK fault no work update");
        fake.FailUpdate = false;
        originalNow = now;
        policy.OnAuthorize = mutation => { if (mutation == WorkItemMutation.MarkUncertain) now = recovered.LeaseUntilUtc; };
        Throws(() => fake.Transaction(() => store.TryMarkUncertain(recovered, originalNow)), check,
            "SDK uncertainty rejects lease expiry during authorization");
        policy.OnAuthorize = null;
        now = originalNow;
        check(store.Read(item.OperationId).State == WorkState.Claimed &&
            store.Read(item.OperationId).Version == recovered.Version, "SDK expired uncertainty rolls back");
        check(store.TryMarkUncertain(recovered, now), "SDK indeterminate persisted");
        check(fake.LastConcurrency == ConcurrencyBehavior.IfRowVersionMatches, "SDK conditional update used");
        fake.SeedExternal(item.OperationId, settings.StateValues[WorkState.ExternalCreated]);
        var checkpointed = store.Read(item.OperationId);
        check(store.TryMarkUncertain(checkpointed, now), "SDK checkpointed uncertainty transition");
        check(fake.HasExternal(item.OperationId), "SDK checkpoint retained");

        var raceItem = NewItem();
        store.EnqueueRequested(raceItem);
        var raceSnapshot = store.Read(raceItem.OperationId);
        var results = Enumerable.Range(0, 12).Select(_ => Task.Run(() =>
        {
            try { return store.TryLease(raceSnapshot, Guid.NewGuid(), now, now.AddMinutes(1)); }
            catch (InvalidOperationException) { return false; }
        })).ToArray();
        Task.WaitAll(results);
        check(results.Count(t => t.Result) == 1 && store.Read(raceItem.OperationId).Fence == 1,
            "SDK modeled row-version race one winner");
        settings.StateValues[WorkState.Failed] = settings.StateValues[WorkState.Confirmed];
        var badMapping = new WorkItemDataverseStore(fake, context, policy, settings, () => now);
        Throws(() => badMapping.Read(item.OperationId), check, "SDK ambiguous state mapping rejected");
    }

    static WorkItem NewItem() => new WorkItem(Guid.NewGuid(), Guid.NewGuid(), Guid.NewGuid(),
        new string('a', 64), Guid.NewGuid(), "intent-v1", Guid.NewGuid(), Guid.NewGuid(),
        new string('c', 64), "", WorkState.Requested, 0, Guid.Empty,
        DateTime.SpecifyKind(DateTime.MinValue, DateTimeKind.Utc));
}

public class PluginContextProxy : DispatchProxy
{
    public Dictionary<string, object> Values = new Dictionary<string, object>();
    protected override object Invoke(MethodInfo method, object[] args)
    {
        if (method.Name.StartsWith("get_") && Values.TryGetValue(method.Name.Substring(4), out var value))
            return value;
        throw new NotSupportedException(method.Name);
    }
}

sealed class ServerPolicy : IWorkItemServerPolicy
{
    public bool Allow = true, Atomic = true, Recover = true;
    public Action<WorkItemMutation> OnAuthorize;
    public void RequireReady(IPluginExecutionContext context) { }
    public void RequireAuthorized(IPluginExecutionContext context, WorkItemMutation mutation, WorkItem item)
    {
        if (!Allow)
            throw new InvalidOperationException("unauthorized");
        OnAuthorize?.Invoke(mutation);
    }
    public void RequireAtomicIntentAndReceipt(IPluginExecutionContext context, WorkItem item)
    {
        if (!Atomic) throw new InvalidOperationException("atomicity unavailable");
    }
    public void RequireDispatchQuiescence(IPluginExecutionContext context, WorkItem item)
    {
        if (!Recover) throw new InvalidOperationException("dispatch not quiescent");
    }
}

sealed class SdkFake : IOrganizationService
{
    readonly object gate = new object();
    Dictionary<Guid, Entity> rows = new Dictionary<Guid, Entity>();
    long version;
    public bool FailUpdate;
    public bool KeyActive = true, ConcurrencyEnabled = true;
    public ConcurrencyBehavior LastConcurrency;

    static Entity Copy(Entity row)
    {
        var copy = new Entity(row.LogicalName, row.Id) { RowVersion = row.RowVersion };
        foreach (var attribute in row.Attributes) copy[attribute.Key] = attribute.Value;
        return copy;
    }

    public void SeedExternal(Guid operationId, int state)
    {
        lock (gate)
        {
            var row = rows.Values.Single(r => r.GetAttributeValue<string>("os_sr_bkw_corid") == operationId.ToString("D"));
            row["os_sr_bkw_evt"] = "synthetic-event";
            row["os_sr_bkw_stat"] = new OptionSetValue(state);
            row.RowVersion = (++version).ToString();
        }
    }

    public bool HasExternal(Guid operationId)
    {
        lock (gate)
            return rows.Values.Single(r => r.GetAttributeValue<string>("os_sr_bkw_corid") == operationId.ToString("D"))
                .GetAttributeValue<string>("os_sr_bkw_evt") == "synthetic-event";
    }

    public void Transaction(Action action)
    {
        lock (gate)
        {
            var backup = rows.ToDictionary(pair => pair.Key, pair => Copy(pair.Value));
            var oldVersion = version;
            try { action(); }
            catch { rows = backup; version = oldVersion; throw; }
        }
    }

    public Guid Create(Entity entity)
    {
        lock (gate)
        {
            if (rows.Values.Any(row => row.GetAttributeValue<string>("os_sr_bkw_corid") ==
                entity.GetAttributeValue<string>("os_sr_bkw_corid")))
                throw new InvalidOperationException("duplicate key");
            var id = Guid.NewGuid();
            var row = Copy(entity);
            row.Id = id;
            row.RowVersion = (++version).ToString();
            rows.Add(id, row);
            return id;
        }
    }

    public EntityCollection RetrieveMultiple(QueryBase query)
    {
        lock (gate)
        {
            var expression = (QueryExpression)query;
            var correlation = (string)expression.Criteria.Conditions.Single().Values.Single();
            return new EntityCollection(rows.Values.Where(row =>
                row.GetAttributeValue<string>("os_sr_bkw_corid") == correlation)
                .Select(Copy).ToList());
        }
    }

    public OrganizationResponse Execute(OrganizationRequest request)
    {
        lock (gate)
        {
            if (request is RetrieveEntityRequest)
            {
                var response = new RetrieveEntityResponse();
                var metadata = new EntityMetadata { LogicalName = "os_sr_bkw" };
                typeof(EntityMetadata).GetProperty("IsOptimisticConcurrencyEnabled").SetValue(metadata, ConcurrencyEnabled);
                response.Results["EntityMetadata"] = metadata;
                return response;
            }
            if (request is RetrieveEntityKeyRequest)
            {
                var response = new RetrieveEntityKeyResponse();
                var metadata = new EntityKeyMetadata
                {
                    LogicalName = "os_sr_bkw_ak_corid", KeyAttributes = new[] { "os_sr_bkw_corid" }
                };
                typeof(EntityKeyMetadata).GetProperty("EntityLogicalName").SetValue(metadata, "os_sr_bkw");
                typeof(EntityKeyMetadata).GetProperty("EntityKeyIndexStatus").SetValue(metadata,
                    KeyActive ? EntityKeyIndexStatus.Active : EntityKeyIndexStatus.Pending);
                response.Results["EntityKeyMetadata"] = metadata;
                return response;
            }
            var update = (UpdateRequest)request;
            LastConcurrency = update.ConcurrencyBehavior;
            if (FailUpdate) throw new InvalidOperationException("synthetic SDK fault");
            if (update.ConcurrencyBehavior != ConcurrencyBehavior.IfRowVersionMatches ||
                !rows.TryGetValue(update.Target.Id, out var existing) ||
                existing.RowVersion != update.Target.RowVersion)
                throw new InvalidOperationException("row-version conflict");
            foreach (var pair in update.Target.Attributes) existing[pair.Key] = pair.Value;
            existing.RowVersion = (++version).ToString();
            return new UpdateResponse();
        }
    }
    public Entity Retrieve(string entityName, Guid id, ColumnSet columnSet) => throw new NotSupportedException();
    public void Update(Entity entity) => throw new NotSupportedException();
    public void Delete(string entityName, Guid id) => throw new NotSupportedException();
    public void Associate(string entityName, Guid entityId, Relationship relationship, EntityReferenceCollection relatedEntities) => throw new NotSupportedException();
    public void Disassociate(string entityName, Guid entityId, Relationship relationship, EntityReferenceCollection relatedEntities) => throw new NotSupportedException();
}
