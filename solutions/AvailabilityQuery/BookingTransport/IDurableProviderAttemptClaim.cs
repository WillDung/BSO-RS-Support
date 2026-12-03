using System;

namespace os_sr_avqg.BookingTransport
{
    public interface IDurableProviderAttemptClaim
    {
        bool TryBeginProviderAttempt(Guid operationId);
    }
}
