using System;
using System.Collections.Generic;
using System.Linq;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Messages;
using Microsoft.Xrm.Sdk.Metadata;
using Microsoft.Xrm.Sdk.Query;

namespace BsoRs.BookingRuntime
{
    public enum WorkItemMutation { Read, Enqueue, Lease, Recover, Reserve, MarkUncertain, Checkpoint }

    // Implemented by the trusted host, not by a client or a request payload.
    public interface IWorkItemServerPolicy
    {
        void RequireReady(IPluginExecutionContext context);
        void RequireAuthorized(IPluginExecutionContext context, WorkItemMutation mutation, WorkItem item);
        void RequireAtomicIntentAndReceipt(IPluginExecutionContext context, WorkItem item);
        void RequireDispatchQuiescence(IPluginExecutionContext context, WorkItem item);
    }

    public interface IWorkItemCheckpointPolicy
    {
        // Read-only host capability preflight; not a guarantee of later availability.
        void RequireCheckpointReady(IPluginExecutionContext context, WorkItem item);
        // Read-only: authenticate immutable, independently verified evidence already
        // stored outside this transaction and bind it to the complete current work/lease.
        string RequireVerifiedEvent(IPluginExecutionContext context, WorkItem item, string evidenceHandle);
    }

    public interface IWorkItemReservationPolicy
    {
        // Claim and all required resource reservations enlist in this transaction.
        void RequireAtomicReservations(IPluginExecutionContext context, WorkItem item);
    }

    public sealed class WorkItemStoreSettings
    {
        public bool Enabled { get; set; }
        public Guid AuthorizedWriterId { get; set; }
        public IDictionary<WorkState, int> StateValues { get; set; }
    }

    // Each call is a separate server transaction. Never invoke the worker inside
    // the plug-in transaction: faults must escape that transaction's entry point.
    public sealed class WorkItemDataverseStore : IWorkItemStore, IWorkItemCheckpointStore
    {
        private const string Table = "os_sr_bkw";
        private readonly IOrganizationService service;
        private readonly IPluginExecutionContext context;
        private readonly IWorkItemServerPolicy policy;
        private readonly WorkItemStoreSettings settings;
        private readonly Func<DateTime> serverClock;

        public WorkItemDataverseStore(IOrganizationService service, IPluginExecutionContext context,
            IWorkItemServerPolicy policy, WorkItemStoreSettings settings)
            : this(service, context, policy, settings, () => DateTime.UtcNow)
        {
        }

        internal WorkItemDataverseStore(IOrganizationService service, IPluginExecutionContext context,
            IWorkItemServerPolicy policy, WorkItemStoreSettings settings, Func<DateTime> serverClock)
        {
            this.service = service ?? throw new ArgumentNullException(nameof(service));
            this.context = context ?? throw new ArgumentNullException(nameof(context));
            this.policy = policy ?? throw new ArgumentNullException(nameof(policy));
            if (settings == null) throw new ArgumentNullException(nameof(settings));
            this.settings = new WorkItemStoreSettings
            {
                Enabled = settings.Enabled,
                AuthorizedWriterId = settings.AuthorizedWriterId,
                StateValues = settings.StateValues == null ? null :
                    new Dictionary<WorkState, int>(settings.StateValues)
            };
            this.serverClock = serverClock ?? throw new ArgumentNullException(nameof(serverClock));
        }

        private void RequireContext()
        {
            if (!settings.Enabled || settings.AuthorizedWriterId == Guid.Empty ||
                context.UserId != settings.AuthorizedWriterId || context.InitiatingUserId == Guid.Empty ||
                !context.IsInTransaction || context.Mode != 0 || context.Stage != 30 || context.Depth < 1 ||
                settings.StateValues == null ||
                Enum.GetValues(typeof(WorkState)).Cast<WorkState>().Any(s => !settings.StateValues.ContainsKey(s)) ||
                settings.StateValues.Count != Enum.GetValues(typeof(WorkState)).Length ||
                settings.StateValues.Values.Distinct().Count() != settings.StateValues.Count)
                throw new InvalidOperationException("WORK_STORE_NOT_READY");
            policy.RequireReady(context);
            var entityResponse = (RetrieveEntityResponse)service.Execute(new RetrieveEntityRequest
            {
                LogicalName = Table, EntityFilters = EntityFilters.Entity, RetrieveAsIfPublished = false
            });
            var metadata = entityResponse.EntityMetadata;
            if (metadata == null || metadata.LogicalName != Table || metadata.IsOptimisticConcurrencyEnabled != true)
                throw new InvalidOperationException("WORK_CONCURRENCY_UNAVAILABLE");
            var keyResponse = (RetrieveEntityKeyResponse)service.Execute(new RetrieveEntityKeyRequest
            {
                EntityLogicalName = Table, LogicalName = "os_sr_bkw_ak_corid", RetrieveAsIfPublished = false
            });
            var key = keyResponse.EntityKeyMetadata;
            if (key == null || key.EntityLogicalName != Table || key.LogicalName != "os_sr_bkw_ak_corid" ||
                key.EntityKeyIndexStatus != EntityKeyIndexStatus.Active ||
                key.KeyAttributes == null || key.KeyAttributes.Length != 1 || key.KeyAttributes[0] != "os_sr_bkw_corid")
                throw new InvalidOperationException("WORK_KEY_UNAVAILABLE");
        }

        private DateTime Now()
        {
            var value = serverClock();
            if (value.Kind != DateTimeKind.Utc) throw new InvalidOperationException("WORK_CLOCK_INVALID");
            return value;
        }

        private Entity Find(Guid operationId)
        {
            if (operationId == Guid.Empty) throw new ArgumentException("WORK_OPERATION_INVALID");
            var query = new QueryExpression(Table)
            {
                ColumnSet = new ColumnSet("os_sr_bkw_corid", "os_sr_bkw_cand", "os_sr_bkw_usr",
                    "os_sr_bkw_scop", "os_sr_bkw_rchsh", "os_sr_bkw_inrv", "os_sr_bkw_rccorid",
                    "os_sr_bkw_qcorid", "os_sr_bkw_rfhsh", "os_sr_bkw_stat", "os_sr_bkw_fenc",
                    "os_sr_bkw_lsid", "os_sr_bkw_lsexp", "os_sr_bkw_evt", "versionnumber"),
                TopCount = 2
            };
            query.Criteria.AddCondition("os_sr_bkw_corid", ConditionOperator.Equal, operationId.ToString("D"));
            var rows = service.RetrieveMultiple(query).Entities;
            if (rows.Count > 1) throw new InvalidOperationException("WORK_DUPLICATE_OPERATION");
            return rows.Count == 0 ? null : rows[0];
        }

        private static string Text(Entity row, string name)
        {
            var value = row.GetAttributeValue<string>(name);
            if (string.IsNullOrWhiteSpace(value)) throw new InvalidOperationException("WORK_ROW_INVALID");
            return value;
        }

        private static Guid Id(Entity row, string name)
        {
            Guid value;
            if (!Guid.TryParseExact(Text(row, name), "D", out value) || value == Guid.Empty)
                throw new InvalidOperationException("WORK_ROW_INVALID");
            return value;
        }

        private WorkItem Decode(Entity row)
        {
            if (row.Id == Guid.Empty || string.IsNullOrWhiteSpace(row.RowVersion))
                throw new InvalidOperationException("WORK_ROW_INVALID");
            var choice = row.GetAttributeValue<OptionSetValue>("os_sr_bkw_stat");
            if (choice == null) throw new InvalidOperationException("WORK_ROW_INVALID");
            var states = settings.StateValues.Where(pair => pair.Value == choice.Value).ToArray();
            if (states.Length != 1) throw new InvalidOperationException("WORK_ROW_INVALID");
            var candidate = row.GetAttributeValue<EntityReference>("os_sr_bkw_cand");
            var actor = row.GetAttributeValue<EntityReference>("os_sr_bkw_usr");
            if (candidate == null || candidate.LogicalName != "os_sr_cand" || candidate.Id == Guid.Empty ||
                actor == null || actor.LogicalName != "systemuser" || actor.Id == Guid.Empty ||
                !row.Contains("os_sr_bkw_fenc") || !(row["os_sr_bkw_fenc"] is long))
                throw new InvalidOperationException("WORK_ROW_INVALID");
            var fence = (long)row["os_sr_bkw_fenc"];
            Guid? scope = row.Contains("os_sr_bkw_scop") ? Id(row, "os_sr_bkw_scop") : (Guid?)null;
            var state = states[0].Key;
            var lease = state == WorkState.Requested ? Guid.Empty : Id(row, "os_sr_bkw_lsid");
            var expires = state == WorkState.Requested ? DateTime.SpecifyKind(DateTime.MinValue, DateTimeKind.Utc) :
                row.GetAttributeValue<DateTime>("os_sr_bkw_lsexp");
            if (expires.Kind == DateTimeKind.Unspecified)
                expires = DateTime.SpecifyKind(expires, DateTimeKind.Utc);
            if (fence < 0 || expires.Kind != DateTimeKind.Utc ||
                (state == WorkState.Requested && (fence != 0 || row.Contains("os_sr_bkw_lsid") ||
                 row.Contains("os_sr_bkw_lsexp"))) ||
                (state != WorkState.Requested && fence == 0))
                throw new InvalidOperationException("WORK_ROW_INVALID");
            var item = new WorkItem(Id(row, "os_sr_bkw_corid"), candidate.Id, actor.Id,
                Text(row, "os_sr_bkw_rchsh"), scope, Text(row, "os_sr_bkw_inrv"),
                Id(row, "os_sr_bkw_rccorid"), Id(row, "os_sr_bkw_qcorid"),
                Text(row, "os_sr_bkw_rfhsh"), row.RowVersion, state, fence, lease, expires,
                row.Contains("os_sr_bkw_evt") ? Text(row, "os_sr_bkw_evt") : null);
            if (item.ExternalEventId != null &&
                (item.ExternalEventId.Length > 1024 || state == WorkState.Requested || state == WorkState.Leased))
                throw new InvalidOperationException("WORK_ROW_INVALID");
            if (!ValidBinding(item)) throw new InvalidOperationException("WORK_ROW_INVALID");
            return item;
        }

        private static bool ValidBinding(WorkItem item) =>
            item != null && item.OperationId != Guid.Empty && item.CandidateId != Guid.Empty &&
            item.ActorId != Guid.Empty && (!item.ScopeId.HasValue || item.ScopeId.Value != Guid.Empty) &&
            item.ReceiptCorrelationId != Guid.Empty && item.QueryCorrelationId != Guid.Empty &&
            !string.IsNullOrWhiteSpace(item.IntentVersion) && item.IntentVersion.Length <= 128 &&
            IsDigest(item.Fingerprint) && IsDigest(item.ReferenceFingerprint);

        private static bool IsDigest(string value) =>
            value != null && value.Length == 64 && value.All(Uri.IsHexDigit);

        private static bool Same(WorkItem a, WorkItem b) =>
            a != null && b != null && a.OperationId == b.OperationId &&
            a.CandidateId == b.CandidateId && a.ActorId == b.ActorId && a.ScopeId == b.ScopeId &&
            a.Fingerprint == b.Fingerprint && a.IntentVersion == b.IntentVersion &&
            a.ReceiptCorrelationId == b.ReceiptCorrelationId && a.QueryCorrelationId == b.QueryCorrelationId &&
            a.ReferenceFingerprint == b.ReferenceFingerprint && a.Version == b.Version &&
            a.State == b.State && a.Fence == b.Fence && a.LeaseId == b.LeaseId &&
            a.LeaseUntilUtc == b.LeaseUntilUtc && a.ExternalEventId == b.ExternalEventId;

        private void Update(Entity original, WorkState state, long fence, Guid lease, DateTime expiry)
        {
            var update = new Entity(Table, original.Id) { RowVersion = original.RowVersion };
            update["os_sr_bkw_stat"] = new OptionSetValue(settings.StateValues[state]);
            update["os_sr_bkw_fenc"] = fence;
            update["os_sr_bkw_lsid"] = lease.ToString("D");
            update["os_sr_bkw_lsexp"] = expiry;
            service.Execute(new UpdateRequest { Target = update, ConcurrencyBehavior = ConcurrencyBehavior.IfRowVersionMatches });
        }

        public WorkItem Read(Guid operationId)
        {
            RequireContext();
            var row = Find(operationId);
            if (row == null) return null;
            var item = Decode(row);
            policy.RequireAuthorized(context, WorkItemMutation.Read, item);
            return item;
        }

        // The policy must verify the intent and request receipt were created or
        // validated in this same transaction. An active alternate key is required.
        public void EnqueueRequested(WorkItem item)
        {
            RequireContext();
            if (!ValidBinding(item) || item.State != WorkState.Requested || item.Fence != 0 ||
                item.LeaseId != Guid.Empty || item.ExternalEventId != null ||
                item.LeaseUntilUtc != DateTime.SpecifyKind(DateTime.MinValue, DateTimeKind.Utc))
                throw new ArgumentException("WORK_REQUEST_INVALID");
            policy.RequireAuthorized(context, WorkItemMutation.Enqueue, item);
            policy.RequireAtomicIntentAndReceipt(context, item);
            if (Find(item.OperationId) != null) throw new InvalidOperationException("WORK_ALREADY_EXISTS");
            var row = new Entity(Table);
            row["os_sr_bkw_nm"] = item.OperationId.ToString("D");
            row["os_sr_bkw_corid"] = item.OperationId.ToString("D");
            row["os_sr_bkw_cand"] = new EntityReference("os_sr_cand", item.CandidateId);
            row["os_sr_bkw_usr"] = new EntityReference("systemuser", item.ActorId);
            if (item.ScopeId.HasValue) row["os_sr_bkw_scop"] = item.ScopeId.Value.ToString("D");
            row["os_sr_bkw_rchsh"] = item.Fingerprint;
            row["os_sr_bkw_inrv"] = item.IntentVersion;
            row["os_sr_bkw_rccorid"] = item.ReceiptCorrelationId.ToString("D");
            row["os_sr_bkw_qcorid"] = item.QueryCorrelationId.ToString("D");
            row["os_sr_bkw_rfhsh"] = item.ReferenceFingerprint;
            row["os_sr_bkw_stat"] = new OptionSetValue(settings.StateValues[WorkState.Requested]);
            row["os_sr_bkw_fenc"] = 0L;
            service.Create(row);
        }

        public bool TryLease(WorkItem expected, Guid leaseId, DateTime nowUtc, DateTime untilUtc)
        {
            RequireContext();
            if (!ValidBinding(expected) || leaseId == Guid.Empty || nowUtc.Kind != DateTimeKind.Utc ||
                untilUtc.Kind != DateTimeKind.Utc) return false;
            var now = Now();
            if (nowUtc > now || untilUtc <= now || untilUtc <= nowUtc ||
                untilUtc - nowUtc > TimeSpan.FromMinutes(5) || now - nowUtc > TimeSpan.FromSeconds(5))
                return false;
            var row = Find(expected.OperationId);
            if (row == null) return false;
            var item = Decode(row);
            if (!Same(item, expected) || item.Fence == long.MaxValue) return false;
            var initial = item.State == WorkState.Requested ||
                item.State == WorkState.Leased && item.LeaseUntilUtc <= now;
            var recovery = (item.State == WorkState.Claimed || item.State == WorkState.ExternalCreated ||
                item.State == WorkState.Indeterminate) && item.LeaseUntilUtc <= now;
            if (!initial && !recovery) return false;
            policy.RequireAuthorized(context, recovery ? WorkItemMutation.Recover : WorkItemMutation.Lease, item);
            if (recovery) policy.RequireDispatchQuiescence(context, item);
            Update(row, initial ? WorkState.Leased : item.State, item.Fence + 1, leaseId, untilUtc);
            return true;
        }

        public bool TryReserve(WorkItem expected, DateTime nowUtc) =>
            Transition(expected, nowUtc, WorkState.Leased, WorkState.Claimed, WorkItemMutation.Reserve);

        public bool TryMarkUncertain(WorkItem expected, DateTime nowUtc)
        {
            if (expected == null || (expected.State != WorkState.Claimed &&
                expected.State != WorkState.ExternalCreated && expected.State != WorkState.Indeterminate))
                return false;
            return Transition(expected, nowUtc, expected.State, WorkState.Indeterminate, WorkItemMutation.MarkUncertain);
        }

        public bool IsCheckpointReady(WorkItem expected)
        {
            RequireContext();
            var checkpointPolicy = policy as IWorkItemCheckpointPolicy;
            if (checkpointPolicy == null || !ValidBinding(expected)) return false;
            var row = Find(expected.OperationId);
            if (row == null) return false;
            var item = Decode(row);
            if (!Same(item, expected)) return false;
            policy.RequireAuthorized(context, WorkItemMutation.Read, item);
            checkpointPolicy.RequireCheckpointReady(context, item);
            return true;
        }

        public bool TryCheckpoint(WorkItem expected, string evidenceHandle, string expectedEventId, DateTime nowUtc)
        {
            RequireContext();
            var checkpointPolicy = policy as IWorkItemCheckpointPolicy;
            if (checkpointPolicy == null || !ValidBinding(expected) ||
                string.IsNullOrWhiteSpace(evidenceHandle) || evidenceHandle.Length > 1024 ||
                string.IsNullOrWhiteSpace(expectedEventId) || expectedEventId.Length > 1024 ||
                nowUtc.Kind != DateTimeKind.Utc) return false;
            var now = Now();
            if (nowUtc > now) return false;
            var row = Find(expected.OperationId);
            if (row == null) return false;
            var item = Decode(row);
            if (!Same(item, expected) || (item.State != WorkState.Claimed &&
                item.State != WorkState.Indeterminate) || item.ExternalEventId != null ||
                item.LeaseId == Guid.Empty || item.Fence <= 0 || item.LeaseUntilUtc <= now) return false;
            policy.RequireAuthorized(context, WorkItemMutation.Checkpoint, item);
            var eventId = checkpointPolicy.RequireVerifiedEvent(context, item, evidenceHandle);
            if (Now() >= item.LeaseUntilUtc) throw new InvalidOperationException("WORK_LEASE_EXPIRED");
            if (!string.Equals(eventId, expectedEventId, StringComparison.Ordinal)) return false;
            var update = new Entity(Table, row.Id) { RowVersion = row.RowVersion };
            update["os_sr_bkw_stat"] = new OptionSetValue(settings.StateValues[WorkState.ExternalCreated]);
            update["os_sr_bkw_evt"] = eventId;
            service.Execute(new UpdateRequest { Target = update, ConcurrencyBehavior = ConcurrencyBehavior.IfRowVersionMatches });
            return true;
        }

        private bool Transition(WorkItem expected, DateTime callerTime, WorkState from,
            WorkState to, WorkItemMutation mutation)
        {
            RequireContext();
            if (!ValidBinding(expected) || callerTime.Kind != DateTimeKind.Utc) return false;
            var now = Now();
            if (callerTime > now) return false;
            var row = Find(expected.OperationId);
            if (row == null) return false;
            var item = Decode(row);
            if (!Same(item, expected) || item.State != from || item.LeaseId == Guid.Empty ||
                item.Fence <= 0 || item.LeaseUntilUtc <= now) return false;
            policy.RequireAuthorized(context, mutation, item);
            if (mutation == WorkItemMutation.Reserve)
            {
                var reservations = policy as IWorkItemReservationPolicy;
                if (reservations == null) throw new InvalidOperationException("WORK_RESERVATIONS_UNAVAILABLE");
                var checkpointPolicy = policy as IWorkItemCheckpointPolicy;
                if (checkpointPolicy == null) throw new InvalidOperationException("WORK_CHECKPOINT_UNAVAILABLE");
                checkpointPolicy.RequireCheckpointReady(context, item);
                if (Now() >= item.LeaseUntilUtc) throw new InvalidOperationException("WORK_LEASE_EXPIRED");
                reservations.RequireAtomicReservations(context, item);
            }
            if (Now() >= item.LeaseUntilUtc) throw new InvalidOperationException("WORK_LEASE_EXPIRED");
            Update(row, to, item.Fence, item.LeaseId, item.LeaseUntilUtc);
            return true;
        }

        public bool TryCommit(WorkItem reserved, OutcomeEvidence evidence, DateTime nowUtc)
        {
            RequireContext();
            // A must perform the fenced work update and Candidate/History/receipt
            // writes together. This source cannot safely implement that operation.
            return false;
        }
    }
}
