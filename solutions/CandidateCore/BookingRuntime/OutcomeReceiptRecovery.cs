#nullable enable
using System;
using System.Linq;
using os_sr_cact;

namespace BsoRs.BookingRuntime
{
    // Legacy host must bind the exact current attempted request, not just its correlation.
    public interface IOutcomeReceiptRecoveryHost
    {
        bool TryBind(Guid correlation, out ActionRequest? request, out IOperationStore? store);
    }

    // Legacy hosts without this trusted per-attempt proof remain source-compatible but fail closed.
    public interface IOutcomeReceiptRecoveryAttemptProofHost : IOutcomeReceiptRecoveryHost
    {
        // Independently prove the receipt was committed for this exact current attempt.
        bool ProvesReceiptForCurrentAttempt(Guid correlation, ActionRequest request, Receipt receipt);
    }

    // Trusted transaction-scoped host only; never bind this interface to client identity.
    public interface IOutcomeReceiptRecoveryDurableHost : IOutcomeReceiptRecoveryHost
    {
        // Authenticate and authorize the current organization/scope namespace before lookup.
        bool TryOpen(out IOutcomeReceiptRecoverySession? session);
    }

    public interface IOutcomeReceiptRecoverySession
    {
        Guid OrganizationId { get; }
        Guid ActorId { get; }
        Guid? ScopeId { get; }
        IOperationStore Store { get; }
        // Host-owned, validated for this invocation and frozen through transaction completion.
        ActionRequest? GetValidatedRequest();
        // Verified server-issued key for this exact submission, issued before submission.
        Guid GetAttemptKey();
        // Verify a trusted immutable key/request binding committed independently before
        // this transaction; do not create or change the binding here.
        bool VerifyPreboundAttempt(Guid attemptKey, ActionRequest request);
        // Verify the independently committed prebinding still matches this outcome binding.
        bool VerifyOutcomePrebinding(OutcomeRequestBinding binding);
        bool AuthorizeCapture(ActionRequest request);
        bool AuthorizeRecovery(OutcomeRequestBinding binding);
        // Insert-if-absent, immutable, and enlisted in the same transaction as Store.
        bool TryCapture(Guid handle, OutcomeRequestBinding binding);
        // Authenticated, tamper-protected storage in this same transaction and organization.
        OutcomeRequestBinding? FindBinding(Guid handle);
    }

    // Rehydration is for trusted storage implementations only, never client input.
    public sealed class OutcomeRequestBinding
    {
        public OutcomeRequestBinding(Guid handle, Guid organizationId, Guid actorId, Guid? scopeId,
            string action, Guid correlation, string fingerprint, string legacyFingerprint,
            Guid? requestCandidateId, Guid resultCandidateId)
        {
            Handle = handle; OrganizationId = organizationId; ActorId = actorId; ScopeId = scopeId;
            Action = action; Correlation = correlation; Fingerprint = fingerprint;
            LegacyFingerprint = legacyFingerprint; RequestCandidateId = requestCandidateId;
            ResultCandidateId = resultCandidateId;
        }
        public Guid Handle { get; }
        public Guid OrganizationId { get; }
        public Guid ActorId { get; }
        public Guid? ScopeId { get; }
        public string Action { get; }
        public Guid Correlation { get; }
        public string Fingerprint { get; }
        public string LegacyFingerprint { get; }
        public Guid? RequestCandidateId { get; }
        public Guid ResultCandidateId { get; }
    }

    public enum ReceiptRecoveryStatus { Unresolved, Recovered }

    public sealed class ReceiptRecoveryResult
    {
        internal ReceiptRecoveryResult(ReceiptRecoveryStatus status, Guid? candidateId)
        { Status = status; CandidateId = candidateId; }
        public ReceiptRecoveryStatus Status { get; }
        public Guid? CandidateId { get; }
    }

    public sealed class OutcomeCaptureResult
    {
        internal OutcomeCaptureResult(Guid handle, ActionResult result) { Handle = handle; Result = result; }
        public Guid Handle { get; }
        public ActionResult Result { get; }
    }

    public sealed class OutcomeReceiptRecovery
    {
        private readonly IOutcomeReceiptRecoveryHost? host;
        public OutcomeReceiptRecovery(IOutcomeReceiptRecoveryHost? host = null) { this.host = host; }

        // The host owns and freezes the validated request and releases the result only after commit.
        public OutcomeCaptureResult CaptureAndExecute()
        {
            if (!TryOpen(out var session)) throw new OperationError("RECOVERY_UNAVAILABLE");
            session.Store.RequireTransaction();
            var request = session.GetValidatedRequest();
            if (request == null) throw new OperationError("RECOVERY_UNAVAILABLE");
            var handle = session.GetAttemptKey();
            if (handle == Guid.Empty || !RequestMatches(request, session) || !session.AuthorizeCapture(request) ||
                !session.VerifyPreboundAttempt(handle, request))
                throw new OperationError("RECOVERY_UNAVAILABLE");
            var result = CandidateOperation.Execute(request, session.Store);
            if (result.Replay)
            {
                var previous = session.FindBinding(handle);
                if (!Valid(previous, handle, session) || !SameRequest(previous!, request, result) ||
                    !session.AuthorizeRecovery(previous!) || !session.VerifyOutcomePrebinding(previous!))
                    return new OutcomeCaptureResult(Guid.Empty, result);
                return new OutcomeCaptureResult(handle, result);
            }
            if (result.CandidateId == Guid.Empty || !RequestMatches(request, session) ||
                (request.CandidateId.HasValue && request.CandidateId.Value != result.CandidateId))
                throw new OperationError("RECOVERY_UNAVAILABLE");
            var binding = new OutcomeRequestBinding(handle, session.OrganizationId, request.Actor, ScopeOf(request),
                request.Action, request.Correlation, request.Fingerprint, request.LegacyFingerprint,
                request.CandidateId, result.CandidateId);
            if (handle == Guid.Empty || !session.TryCapture(handle, binding))
                throw new OperationError("RECOVERY_UNAVAILABLE");
            return new OutcomeCaptureResult(handle, result);
        }

        // Compatibility path: a trusted legacy host must supply the exact current attempt.
        public ReceiptRecoveryResult Read(Guid correlation)
        {
            if (correlation == Guid.Empty || !(host is IOutcomeReceiptRecoveryAttemptProofHost proof) ||
                !host.TryBind(correlation, out var request, out var store) ||
                request == null || store == null || request.Correlation != correlation ||
                !CandidateOperation.MutationMatrix.ContainsKey(request.Action))
                return Unresolved();
            store.RequireTransaction();
            var receipt = store.FindReceipt(correlation);
            if (receipt == null || receipt.Result == null || receipt.Result.CandidateId == Guid.Empty ||
                receipt.Version != "1" || receipt.Action != request.Action ||
                (receipt.Fingerprint != request.Fingerprint &&
                 (request.Action != "UpdateCandidate" || receipt.Fingerprint != request.LegacyFingerprint)) ||
                (request.CandidateId.HasValue && request.CandidateId.Value != receipt.Result.CandidateId))
                return Unresolved();
            if (!proof.ProvesReceiptForCurrentAttempt(correlation, request, receipt)) return Unresolved();
            var candidate = store.GetCandidate(receipt.Result.CandidateId);
            if (candidate == null || candidate.Id != receipt.Result.CandidateId) return Unresolved();
            return new ReceiptRecoveryResult(ReceiptRecoveryStatus.Recovered, candidate.Id);
        }

        public ReceiptRecoveryResult ReadHandle(Guid handle)
        {
            if (handle == Guid.Empty || !TryOpen(out var session)) return Unresolved();
            session.Store.RequireTransaction();
            var binding = session.FindBinding(handle);
            if (!Valid(binding, handle, session) || !session.AuthorizeRecovery(binding!) ||
                !session.VerifyOutcomePrebinding(binding!)) return Unresolved();
            return ReadBound(session, binding!);
        }

        private static ReceiptRecoveryResult ReadBound(IOutcomeReceiptRecoverySession session, OutcomeRequestBinding binding)
        {
            var receipt = session.Store.FindReceipt(binding!.Correlation);
            if (receipt == null || receipt.Result == null || receipt.Result.CandidateId != binding.ResultCandidateId ||
                receipt.Version != "1" || receipt.Action != binding.Action ||
                (receipt.Fingerprint != binding.Fingerprint &&
                 (binding.Action != "UpdateCandidate" || receipt.Fingerprint != binding.LegacyFingerprint)))
                return Unresolved();
            var candidate = session.Store.GetCandidate(binding.ResultCandidateId);
            if (candidate == null || candidate.Id != binding.ResultCandidateId) return Unresolved();
            return new ReceiptRecoveryResult(ReceiptRecoveryStatus.Recovered, candidate.Id);
        }

        // The delegate must return only after transaction completion/rollback and disposal.
        public static ReceiptRecoveryResult ReadExternal(Func<ReceiptRecoveryResult> completedTransaction)
        {
            try { return completedTransaction() ?? Unresolved(); }
            catch (Exception) { return Unresolved(); }
        }

        private bool TryOpen(out IOutcomeReceiptRecoverySession session)
        {
            session = null!;
            if (!(host is IOutcomeReceiptRecoveryDurableHost durable) ||
                !durable.TryOpen(out var opened) || opened == null || opened.Store == null ||
                opened.OrganizationId == Guid.Empty || opened.ActorId == Guid.Empty || opened.ScopeId == Guid.Empty)
                return false;
            session = opened;
            return true;
        }

        private static bool Valid(OutcomeRequestBinding? b, Guid handle, IOutcomeReceiptRecoverySession s) =>
            b != null && b.Handle == handle && b.OrganizationId == s.OrganizationId && b.ActorId == s.ActorId && b.ScopeId == s.ScopeId &&
            b.Correlation != Guid.Empty && b.ResultCandidateId != Guid.Empty &&
            CandidateOperation.MutationMatrix.ContainsKey(b.Action ?? "") && Hash(b.Fingerprint) && Hash(b.LegacyFingerprint) &&
            (b.Action == "CreateCandidate" ? !b.RequestCandidateId.HasValue :
                b.RequestCandidateId.HasValue && b.RequestCandidateId.Value == b.ResultCandidateId) &&
            (b.Action == "UpdateCandidate" || b.Fingerprint == b.LegacyFingerprint);

        private static bool Hash(string? value) => value != null && value.Length == 64 &&
            value.All(c => (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f'));

        private static Guid? ScopeOf(ActionRequest request) =>
            request.Values.TryGetValue("SyntheticScopeId", out var value) && value is Guid id && id != Guid.Empty
                ? id : (Guid?)null;

        private static bool RequestMatches(ActionRequest request, IOutcomeReceiptRecoverySession s)
        {
            return request.Actor == s.ActorId && ScopeOf(request) == s.ScopeId &&
                CandidateOperation.MutationMatrix.ContainsKey(request.Action) &&
                Hash(request.Fingerprint) && Hash(request.LegacyFingerprint);
        }
        private static bool SameRequest(OutcomeRequestBinding binding, ActionRequest request, ActionResult result) =>
            binding.ActorId == request.Actor && binding.Action == request.Action &&
            binding.Correlation == request.Correlation && binding.RequestCandidateId == request.CandidateId &&
            binding.ResultCandidateId == result.CandidateId && binding.Fingerprint == request.Fingerprint &&
            binding.LegacyFingerprint == request.LegacyFingerprint;
        private static ReceiptRecoveryResult Unresolved() => new ReceiptRecoveryResult(ReceiptRecoveryStatus.Unresolved, null);
    }
}
