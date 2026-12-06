using os_sr_avqg;

namespace BsoRs.AvailabilityReadOnly;

/// <summary>Local calculation only; no input to this library proves provider origin.</summary>
public static class ReadOnlyAvailability
{
    public static GraphScheduleRequest CreateRequest(
        AvailabilityQuery query, AvailabilitySettings settings, DateTime nowUtc) =>
        GraphScheduleAdapter.CreateRequest(query, settings, nowUtc);

    public static UntrustedAvailabilityPreview CalculatePreview(
        AvailabilityQuery query, string? response, AvailabilitySettings settings, DateTime nowUtc) =>
        new(GraphScheduleAdapter.Evaluate(query, response, settings, nowUtc));

    public static AvailabilityResult VerifiedResult() =>
        AvailabilityResult.Failed("PROVIDER_UNAVAILABLE");
}

/// <summary>Calculation from caller-supplied data, never proof of live availability.</summary>
public sealed class UntrustedAvailabilityPreview
{
    internal UntrustedAvailabilityPreview(AvailabilityResult result) => Result = result;

    public AvailabilityResult Result { get; }
    public bool IsVerified => false;
}
