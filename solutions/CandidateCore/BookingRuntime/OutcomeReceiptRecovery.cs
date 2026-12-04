#nullable enable
using System;
using os_sr_cact;

namespace BsoRs.BookingRuntime
{
    // Server-only composition boundary. Implementations must authenticate the caller,
    // bind organization and scope to the same transaction/store, and authorize this
    // exact request before returning it. No client fingerprint or timestamp is proof.
    public interface IOutcomeReceiptRecoveryHost
    {
        bool TryBind(Guid correlation, out ActionRequest? request, out IOperationStore? store);
    }

    public enum ReceiptRecoveryStatus { Unresolved, Recovered }

    public sealed class ReceiptRecoveryResult
    {
        internal ReceiptRecoveryResult(ReceiptRecoveryStatus status, Guid? candidateId)
        { Status = status; CandidateId = candidateId; }
        public ReceiptRecoveryStatus Status { get; }
        public Guid? CandidateId { get; }
    }

    public sealed class OutcomeReceiptRecovery
    {
        private readonly IOutcomeReceiptRecoveryHost? host;

        public OutcomeReceiptRecovery(IOutcomeReceiptRecoveryHost? host)
        { this.host = host; }

        public ReceiptRecoveryResult Read(Guid correlation)
        {
            if (correlation == Guid.Empty || host == null ||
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

            // This read is the existing caller-access and synthetic-isolation check.
            var candidate = store.GetCandidate(receipt.Result.CandidateId);
            if (candidate == null || candidate.Id != receipt.Result.CandidateId)
                return Unresolved();
            return new ReceiptRecoveryResult(ReceiptRecoveryStatus.Recovered, candidate.Id);
        }

        private static ReceiptRecoveryResult Unresolved() =>
            new ReceiptRecoveryResult(ReceiptRecoveryStatus.Unresolved, null);
    }
}
