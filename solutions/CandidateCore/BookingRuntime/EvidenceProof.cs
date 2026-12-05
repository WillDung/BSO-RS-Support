#nullable disable
using System;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Messages;
using Microsoft.Xrm.Sdk.Metadata;

namespace BsoRs.BookingRuntime
{
    public enum EvidencePurpose { Checkpoint = 1, Commit = 2 }

    // Reserved host integration contract. These callbacks are not an
    // authenticated handoff and cannot enable proof issuance.
    public interface IEvidenceIssuanceAuthority
    {
        void RequireIndependentProviderReadback(IPluginExecutionContext context, EvidenceBinding binding, EvidencePurpose purpose);
        void RequireDispatchQuiescence(IPluginExecutionContext context, EvidenceBinding binding, EvidencePurpose purpose);
    }

    public sealed class EvidenceBinding
    {
        public EvidenceBinding(WorkItem work, Guid workerId, Guid claimId, string claimRowVersion,
            string eventDigest, EvidenceDisposition disposition, Guid outcomeCorrelationId)
        {
            Work = work;
            WorkerId = workerId;
            ClaimId = claimId;
            ClaimRowVersion = claimRowVersion;
            EventDigest = eventDigest;
            Disposition = disposition;
            OutcomeCorrelationId = outcomeCorrelationId;
        }

        public WorkItem Work { get; }
        public Guid WorkerId { get; }
        public Guid ClaimId { get; }
        public string ClaimRowVersion { get; }
        public string EventDigest { get; }
        public EvidenceDisposition Disposition { get; }
        public Guid OutcomeCorrelationId { get; }

        public static string DigestEventId(string eventId)
        {
            if (string.IsNullOrWhiteSpace(eventId) || eventId.Length > 1024)
                throw new InvalidOperationException("EVIDENCE_EVENT_INVALID");
            using (var sha = SHA256.Create())
                return Hex(sha.ComputeHash(Encoding.UTF8.GetBytes(eventId)));
        }

        internal static string Hex(byte[] value) =>
            BitConverter.ToString(value).Replace("-", "").ToLowerInvariant();
    }

    public sealed class EvidenceProofSettings
    {
        public bool Enabled { get; set; }
        public Guid ServiceUserId { get; set; }
        public Guid IssuerUserId { get; set; }
        public Guid ConsumerUserId { get; set; }
        // Supplied by protected host configuration; never persisted or logged.
        public byte[] SigningKey { get; set; }
    }

    // One instance per real synchronous SDK transaction; never used across provider I/O.
    public sealed class EvidenceProofStore
    {
        private const string Table = "os_sr_bke";
        private readonly IOrganizationService service;
        private readonly IPluginExecutionContext context;
        private readonly Guid serviceUser, issuer, consumer;
        private readonly bool enabled;
        private readonly byte[] key;
        private readonly Func<DateTime> clock;

        public EvidenceProofStore(IOrganizationService service, IPluginExecutionContext context,
            EvidenceProofSettings settings, IEvidenceIssuanceAuthority authority)
            : this(service, context, settings, authority, () => DateTime.UtcNow) { }

        internal EvidenceProofStore(IOrganizationService service, IPluginExecutionContext context,
            EvidenceProofSettings settings, IEvidenceIssuanceAuthority authority, Func<DateTime> clock)
        {
            this.service = service ?? throw new ArgumentNullException(nameof(service));
            this.context = context ?? throw new ArgumentNullException(nameof(context));
            if (settings == null) throw new ArgumentNullException(nameof(settings));
            if (authority == null) throw new ArgumentNullException(nameof(authority));
            this.clock = clock ?? throw new ArgumentNullException(nameof(clock));
            enabled = settings.Enabled;
            serviceUser = settings.ServiceUserId;
            issuer = settings.IssuerUserId;
            consumer = settings.ConsumerUserId;
            key = settings.SigningKey == null ? null : (byte[])settings.SigningKey.Clone();
        }

        public bool IsBoundTo(IOrganizationService candidateService, IPluginExecutionContext candidateContext) =>
            ReferenceEquals(service, candidateService) && ReferenceEquals(context, candidateContext);

        public Guid Issue(EvidenceBinding binding, EvidencePurpose purpose, DateTime expiresUtc)
        {
            // Host callbacks alone cannot authenticate an independent provider
            // readback or prove that dispatch is quiescent.
            throw new InvalidOperationException("EVIDENCE_AUTHENTICATED_HANDOFF_UNAVAILABLE");
        }

        public void VerifyAndConsume(EvidenceBinding expected, Guid proofId, EvidencePurpose purpose)
        {
            RequireContext(consumer);
            var now = Now();
            Validate(expected, purpose, now);
            if (proofId == Guid.Empty || expected.WorkerId != context.InitiatingUserId)
                throw new InvalidOperationException("EVIDENCE_BINDING_INVALID");
            var row = service.Retrieve(Table, proofId, new Microsoft.Xrm.Sdk.Query.ColumnSet(
                "os_sr_bke_purp", "os_sr_bke_bnd", "os_sr_bke_iat", "os_sr_bke_exp",
                "os_sr_bke_used", "os_sr_bke_mac", "versionnumber"));
            if (row == null || row.Id != proofId || row.LogicalName != Table ||
                string.IsNullOrWhiteSpace(row.RowVersion) ||
                !row.Contains("os_sr_bke_used") || !(row["os_sr_bke_used"] is bool) ||
                (bool)row["os_sr_bke_used"] || !row.Contains("os_sr_bke_purp") ||
                !(row["os_sr_bke_purp"] is int) || (int)row["os_sr_bke_purp"] != (int)purpose ||
                !row.Contains("os_sr_bke_iat") || !(row["os_sr_bke_iat"] is DateTime) ||
                !row.Contains("os_sr_bke_exp") || !(row["os_sr_bke_exp"] is DateTime))
                throw new InvalidOperationException("EVIDENCE_REJECTED");
            var issued = Utc((DateTime)row["os_sr_bke_iat"]);
            var expiry = Utc((DateTime)row["os_sr_bke_exp"]);
            var digest = row.GetAttributeValue<string>("os_sr_bke_bnd");
            var mac = row.GetAttributeValue<string>("os_sr_bke_mac");
            if (issued > now || expiry <= now || expiry <= issued || expiry - issued > TimeSpan.FromMinutes(2) ||
                expiry > expected.Work.LeaseUntilUtc || !FixedEquals(digest, BindingDigest(expected)) ||
                !FixedEquals(mac, Mac(proofId, purpose, digest, issued, expiry, false)))
                throw new InvalidOperationException("EVIDENCE_REJECTED");
            var update = new Entity(Table, proofId) { RowVersion = row.RowVersion };
            update["os_sr_bke_used"] = true;
            update["os_sr_bke_mac"] = Mac(proofId, purpose, digest, issued, expiry, true);
            service.Execute(new UpdateRequest { Target = update, ConcurrencyBehavior = ConcurrencyBehavior.IfRowVersionMatches });
        }

        private void RequireContext(Guid principal)
        {
            if (!enabled || key == null || key.Length < 32 || serviceUser == Guid.Empty ||
                issuer == Guid.Empty || consumer == Guid.Empty || context.UserId != serviceUser ||
                context.InitiatingUserId != principal || !context.IsInTransaction ||
                context.Stage != 30 || context.Mode != 0 || context.Depth < 1)
                throw new InvalidOperationException("EVIDENCE_CONTEXT_INVALID");
            var response = (RetrieveEntityResponse)service.Execute(new RetrieveEntityRequest
            {
                LogicalName = Table, EntityFilters = EntityFilters.Entity, RetrieveAsIfPublished = false
            });
            if (response?.EntityMetadata == null || response.EntityMetadata.LogicalName != Table ||
                response.EntityMetadata.IsOptimisticConcurrencyEnabled != true)
                throw new InvalidOperationException("EVIDENCE_CONCURRENCY_UNAVAILABLE");
        }

        private DateTime Now()
        {
            var now = clock();
            if (now.Kind != DateTimeKind.Utc) throw new InvalidOperationException("EVIDENCE_CLOCK_INVALID");
            return now;
        }

        private static DateTime Utc(DateTime value)
        {
            if (value.Kind == DateTimeKind.Local) throw new InvalidOperationException("EVIDENCE_TIME_INVALID");
            return DateTime.SpecifyKind(value, DateTimeKind.Utc);
        }

        private static bool IsHexDigest(string value) =>
            value != null && value.Length == 64 && value.All(c =>
                (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F'));

        private static bool IsDigest(string value) =>
            value != null && value.Length == 64 && value.All(c => (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f'));

        private static bool Text(string value) => !string.IsNullOrWhiteSpace(value) && value.Length <= 128;

        private static void Validate(EvidenceBinding b, EvidencePurpose purpose, DateTime now)
        {
            var w = b?.Work;
            if (w == null || (purpose != EvidencePurpose.Checkpoint && purpose != EvidencePurpose.Commit) ||
                w.OperationId == Guid.Empty || w.CandidateId == Guid.Empty || w.ActorId == Guid.Empty ||
                (w.ScopeId.HasValue && w.ScopeId.Value == Guid.Empty) ||
                w.ReceiptCorrelationId == Guid.Empty || w.QueryCorrelationId == Guid.Empty ||
                !IsHexDigest(w.Fingerprint) || !IsDigest(w.ReferenceFingerprint) ||
                !Text(w.IntentVersion) || !Text(w.Version) ||
                (w.State != WorkState.Claimed && w.State != WorkState.ExternalCreated && w.State != WorkState.Indeterminate) ||
                w.Fence <= 0 || w.LeaseId == Guid.Empty || w.LeaseUntilUtc.Kind != DateTimeKind.Utc ||
                w.LeaseUntilUtc <= now || b.WorkerId == Guid.Empty || b.WorkerId == w.ActorId ||
                b.ClaimId == Guid.Empty || !Text(b.ClaimRowVersion) || !IsDigest(b.EventDigest) ||
                (purpose == EvidencePurpose.Checkpoint && b.OutcomeCorrelationId != Guid.Empty) ||
                (purpose == EvidencePurpose.Commit && (b.OutcomeCorrelationId == Guid.Empty ||
                 b.OutcomeCorrelationId == w.OperationId)) ||
                (b.Disposition != EvidenceDisposition.Confirmed && b.Disposition != EvidenceDisposition.Failed))
                throw new InvalidOperationException("EVIDENCE_BINDING_INVALID");
        }

        private static byte[] Serialize(Action<BinaryWriter> write)
        {
            using (var stream = new MemoryStream())
            using (var writer = new BinaryWriter(stream, Encoding.UTF8))
            {
                write(writer);
                writer.Flush();
                return stream.ToArray();
            }
        }

        private static string BindingDigest(EvidenceBinding b)
        {
            var w = b.Work;
            var bytes = Serialize(writer =>
            {
                writer.Write("bso-evidence-binding-v1");
                writer.Write(w.OperationId.ToByteArray()); writer.Write(w.CandidateId.ToByteArray());
                writer.Write(w.ActorId.ToByteArray()); writer.Write(w.ScopeId.HasValue);
                if (w.ScopeId.HasValue) writer.Write(w.ScopeId.Value.ToByteArray());
                writer.Write(w.Fingerprint); writer.Write(w.IntentVersion);
                writer.Write(w.ReceiptCorrelationId.ToByteArray()); writer.Write(w.QueryCorrelationId.ToByteArray());
                writer.Write(w.ReferenceFingerprint); writer.Write(w.Version); writer.Write((int)w.State);
                writer.Write(w.Fence); writer.Write(w.LeaseId.ToByteArray()); writer.Write(w.LeaseUntilUtc.Ticks);
                writer.Write(b.WorkerId.ToByteArray()); writer.Write(b.ClaimId.ToByteArray());
                writer.Write(b.ClaimRowVersion); writer.Write(b.EventDigest); writer.Write((int)b.Disposition);
                writer.Write(b.OutcomeCorrelationId.ToByteArray());
            });
            using (var sha = SHA256.Create()) return EvidenceBinding.Hex(sha.ComputeHash(bytes));
        }

        private string Mac(Guid id, EvidencePurpose purpose, string digest, DateTime issued, DateTime expires, bool used)
        {
            var bytes = Serialize(writer =>
            {
                writer.Write("bso-evidence-proof-v1"); writer.Write(id.ToByteArray()); writer.Write((int)purpose);
                writer.Write(serviceUser.ToByteArray()); writer.Write(issuer.ToByteArray()); writer.Write(consumer.ToByteArray());
                writer.Write(digest ?? ""); writer.Write(issued.Ticks); writer.Write(expires.Ticks); writer.Write(used);
            });
            using (var hmac = new HMACSHA256(key)) return EvidenceBinding.Hex(hmac.ComputeHash(bytes));
        }

        private static bool FixedEquals(string a, string b)
        {
            if (!IsDigest(a) || !IsDigest(b)) return false;
            var diff = 0;
            for (var i = 0; i < a.Length; i++) diff |= a[i] ^ b[i];
            return diff == 0;
        }
    }
}
