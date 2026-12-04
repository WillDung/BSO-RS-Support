#nullable disable
using System;
using System.Globalization;
using System.IO;
using System.Security.Cryptography;
using System.Text;

namespace BsoRs.BookingRuntime
{
    // Selectors identify records to resolve; they do not authorize those records.
    public sealed class ReferenceLookup
    {
        public ReferenceLookup(Guid operationId, Guid candidateId, Guid queryId)
        {
            OperationId = operationId;
            CandidateId = candidateId;
            QueryId = queryId;
        }

        public Guid OperationId { get; }
        public Guid CandidateId { get; }
        public Guid QueryId { get; }
    }

    // The host must provide a fresh server-derived snapshot, not a request DTO.
    public interface IReferenceContextResolver
    {
        ReferenceContext Resolve(ReferenceLookup lookup);
    }

    // Returns a fresh owned copy of a protected, high-entropy key. Rotation
    // invalidates existing fingerprints unless the host retains the correct key.
    public interface IReferenceKeySource
    {
        byte[] GetKey();
    }

    public sealed class ReferenceContext
    {
        public Guid OperationId { get; set; }
        public Guid CandidateId { get; set; }
        public Guid QueryId { get; set; }
        public Guid ActorId { get; set; }
        public Guid? ScopeId { get; set; }
        public string CandidateVersion { get; set; }
        public string IntentVersion { get; set; }
        public string QueryVersion { get; set; }
        public string Mode { get; set; }
        public DateTime StartUtc { get; set; }
        public DateTime EndUtc { get; set; }
        public string OrganizerMailbox { get; set; }
        public string OrganizerMailboxVersion { get; set; }
        public string CandidateMailbox { get; set; }
        public string CandidateMailboxVersion { get; set; }
        public Guid TaId { get; set; }
        public string TaVersion { get; set; }
        public string TaMailbox { get; set; }
        public string TaMailboxVersion { get; set; }
        public Guid? RoomId { get; set; }
        public string RoomVersion { get; set; }
        public string RoomMailbox { get; set; }
        public string RoomMailboxVersion { get; set; }
        public Guid CareerId { get; set; }
        public string CareerVersion { get; set; }
        public string CvUrl { get; set; }
        public string CvVersion { get; set; }

        internal ReferenceContext Snapshot() => (ReferenceContext)MemberwiseClone();
    }

    public sealed class ReferenceProvenance
    {
        private readonly IReferenceContextResolver resolver;
        private readonly IReferenceKeySource keys;

        public ReferenceProvenance(IReferenceContextResolver resolver, IReferenceKeySource keys)
        {
            this.resolver = resolver ?? throw new ArgumentNullException(nameof(resolver));
            this.keys = keys ?? throw new ArgumentNullException(nameof(keys));
        }

        public string Create(ReferenceLookup lookup)
        {
            try
            {
                var context = Resolve(lookup);
                var digest = Compute(lookup, context);
                try { return BitConverter.ToString(digest).Replace("-", "").ToLowerInvariant(); }
                finally { Array.Clear(digest, 0, digest.Length); }
            }
            catch (Exception)
            {
                throw new InvalidOperationException("REFERENCE_PROVENANCE_UNAVAILABLE");
            }
        }

        // The returned digest and original version must be persisted together
        // in the same Stage 1 transaction as the intent and request receipt.
        public string CreateBound(ReferenceLookup lookup, string originalIntentVersion)
        {
            try
            {
                var context = Resolve(lookup);
                if (context == null || !string.Equals(context.IntentVersion,
                    Version(originalIntentVersion), StringComparison.Ordinal))
                    throw new InvalidOperationException();
                var digest = Compute(lookup, context, "bso-reference-provenance-url-v3");
                try { return BitConverter.ToString(digest).Replace("-", "").ToLowerInvariant(); }
                finally { Array.Clear(digest, 0, digest.Length); }
            }
            catch (Exception)
            {
                throw new InvalidOperationException("REFERENCE_PROVENANCE_UNAVAILABLE");
            }
        }

        public bool Verify(ReferenceLookup lookup, string expected) =>
            ResolveVerified(lookup, expected) != null;

        // Compare or use this same snapshot for provider inputs. A second resolver
        // read is not proof that the values used by the provider were verified.
        public ReferenceContext ResolveVerified(ReferenceLookup lookup, string expected)
        {
            byte[] actual = null;
            byte[] supplied = null;
            try
            {
                supplied = ParseDigest(expected);
                if (supplied == null) return null;
                var context = Resolve(lookup);
                actual = Compute(lookup, context);
                var difference = 0;
                for (var i = 0; i < actual.Length; i++) difference |= actual[i] ^ supplied[i];
                return difference == 0 ? context : null;
            }
            catch (Exception) { return null; }
            finally
            {
                if (actual != null) Array.Clear(actual, 0, actual.Length);
                if (supplied != null) Array.Clear(supplied, 0, supplied.Length);
            }
        }

        // The original version is read from the persisted work item, never from
        // a caller. The returned context retains the current intent row version;
        // the transaction must still validate and CAS that version independently.
        public ReferenceContext ResolveBound(ReferenceLookup lookup, string expected, string originalIntentVersion)
        {
            byte[] actual = null;
            byte[] supplied = null;
            try
            {
                supplied = ParseDigest(expected);
                if (supplied == null) return null;
                var current = Resolve(lookup);
                if (current == null) return null;
                Version(current.IntentVersion);
                var bound = current.Snapshot();
                bound.IntentVersion = Version(originalIntentVersion);
                actual = Compute(lookup, bound, "bso-reference-provenance-url-v3");
                var difference = 0;
                for (var i = 0; i < actual.Length; i++) difference |= actual[i] ^ supplied[i];
                return difference == 0 ? current : null;
            }
            catch (Exception) { return null; }
            finally
            {
                if (actual != null) Array.Clear(actual, 0, actual.Length);
                if (supplied != null) Array.Clear(supplied, 0, supplied.Length);
            }
        }

        private ReferenceContext Resolve(ReferenceLookup lookup)
        {
            if (lookup == null || lookup.OperationId == Guid.Empty ||
                lookup.CandidateId == Guid.Empty || lookup.QueryId == Guid.Empty)
                throw new InvalidOperationException();
            return resolver.Resolve(lookup)?.Snapshot();
        }

        private byte[] Compute(ReferenceLookup lookup, ReferenceContext context,
            string domain = "bso-reference-provenance-v1")
        {
            if (context == null || context.OperationId != lookup.OperationId ||
                context.CandidateId != lookup.CandidateId || context.QueryId != lookup.QueryId ||
                context.ActorId == Guid.Empty || context.TaId == Guid.Empty ||
                context.CareerId == Guid.Empty || context.ScopeId == Guid.Empty ||
                context.StartUtc.Kind != DateTimeKind.Utc || context.EndUtc.Kind != DateTimeKind.Utc ||
                context.EndUtc <= context.StartUtc)
                throw new InvalidOperationException();

            var mode = Text(context.Mode).ToLowerInvariant();
            if (mode != "online" && mode != "onsite") throw new InvalidOperationException();
            if (mode == "online" && (context.RoomId.HasValue || context.RoomVersion != null ||
                context.RoomMailbox != null || context.RoomMailboxVersion != null))
                throw new InvalidOperationException();
            if (mode == "onsite" && (!context.RoomId.HasValue || context.RoomId == Guid.Empty))
                throw new InvalidOperationException();

            var cv = Text(context.CvUrl);
            if (domain == "bso-reference-provenance-url-v3")
            {
                if (context.CvVersion != "candidate-url-v1" ||
                    context.CvUrl != context.CvUrl.Trim()) throw new InvalidOperationException();
                cv = context.CvUrl;
            }
            if (!Uri.TryCreate(cv, UriKind.Absolute, out var uri) ||
                !string.Equals(uri.Scheme, Uri.UriSchemeHttps, StringComparison.OrdinalIgnoreCase) ||
                !string.IsNullOrEmpty(uri.UserInfo))
                throw new InvalidOperationException();

            byte[] key = null;
            byte[] payload = null;
            try
            {
                using (var stream = new MemoryStream())
                {
                    try
                    {
                        using (var writer = new BinaryWriter(stream, new UTF8Encoding(false, true), true))
                        {
                            Field(writer, domain);
                            Field(writer, Id(context.OperationId)); Field(writer, Id(context.CandidateId));
                            Field(writer, Id(context.QueryId)); Field(writer, Id(context.ActorId));
                            Field(writer, context.ScopeId.HasValue ? Id(context.ScopeId.Value) : "");
                            Field(writer, Version(context.CandidateVersion)); Field(writer, Version(context.IntentVersion));
                            Field(writer, Version(context.QueryVersion)); Field(writer, mode);
                            Field(writer, context.StartUtc.Ticks.ToString(CultureInfo.InvariantCulture));
                            Field(writer, context.EndUtc.Ticks.ToString(CultureInfo.InvariantCulture));
                            Field(writer, Mailbox(context.OrganizerMailbox)); Field(writer, Version(context.OrganizerMailboxVersion));
                            Field(writer, Mailbox(context.CandidateMailbox)); Field(writer, Version(context.CandidateMailboxVersion));
                            Field(writer, Id(context.TaId)); Field(writer, Version(context.TaVersion));
                            Field(writer, Mailbox(context.TaMailbox)); Field(writer, Version(context.TaMailboxVersion));
                            Field(writer, context.RoomId.HasValue ? Id(context.RoomId.Value) : "");
                            Field(writer, mode == "onsite" ? Version(context.RoomVersion) : "");
                            Field(writer, mode == "onsite" ? Mailbox(context.RoomMailbox) : "");
                            Field(writer, mode == "onsite" ? Version(context.RoomMailboxVersion) : "");
                            Field(writer, Id(context.CareerId)); Field(writer, Version(context.CareerVersion));
                            Field(writer, cv); Field(writer, Version(context.CvVersion));
                        }
                        payload = stream.ToArray();
                    }
                    finally { Array.Clear(stream.GetBuffer(), 0, (int)stream.Length); }
                }
                key = keys.GetKey();
                if (key == null || key.Length < 32) throw new InvalidOperationException();
                using (var hmac = new HMACSHA256(key)) return hmac.ComputeHash(payload);
            }
            finally
            {
                if (key != null) Array.Clear(key, 0, key.Length);
                if (payload != null) Array.Clear(payload, 0, payload.Length);
            }
        }

        private static string Id(Guid id) => id.ToString("D");

        private static string Text(string value)
        {
            if (string.IsNullOrWhiteSpace(value)) throw new InvalidOperationException();
            value = value.Trim().Normalize(NormalizationForm.FormC);
            if (value.Length > 4096) throw new InvalidOperationException();
            foreach (var character in value)
                if (char.IsControl(character)) throw new InvalidOperationException();
            return value;
        }

        private static string Mailbox(string value)
        {
            value = Text(value).ToLowerInvariant();
            var at = value.IndexOf('@');
            if (at <= 0 || at != value.LastIndexOf('@') || at == value.Length - 1)
                throw new InvalidOperationException();
            foreach (var character in value)
                if (char.IsWhiteSpace(character) || character == '<' || character == '>' ||
                    character == ',' || character == ';') throw new InvalidOperationException();
            return value;
        }

        private static string Version(string value)
        {
            if (!string.Equals(value, Text(value), StringComparison.Ordinal))
                throw new InvalidOperationException();
            return value;
        }

        private static void Field(BinaryWriter writer, string value)
        {
            var bytes = Encoding.UTF8.GetBytes(value);
            try { writer.Write(bytes.Length); writer.Write(bytes); }
            finally { Array.Clear(bytes, 0, bytes.Length); }
        }

        private static byte[] ParseDigest(string value)
        {
            if (value == null || value.Length != 64) return null;
            var bytes = new byte[32];
            for (var i = 0; i < bytes.Length; i++)
            {
                var high = Hex(value[2 * i]); var low = Hex(value[2 * i + 1]);
                if (high < 0 || low < 0) { Array.Clear(bytes, 0, bytes.Length); return null; }
                bytes[i] = (byte)((high << 4) | low);
            }
            return bytes;
        }

        private static int Hex(char c) => c >= '0' && c <= '9' ? c - '0' :
            c >= 'a' && c <= 'f' ? c - 'a' + 10 : -1;
    }
}
