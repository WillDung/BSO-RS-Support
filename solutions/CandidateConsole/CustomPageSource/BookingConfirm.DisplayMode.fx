// Disabled until the caller, server boundary and dispatch are accepted together.
With({bookingEnabled: false},
    If(bookingEnabled && !varSaving && !varBookingDone &&
        (varBookingPending || (varContextReady && !varLoading && !varDirty &&
            !IsBlank(varSelectedStart) && !IsBlank(varSelectedEnd) && varCurrentTime < varExpiresAt)),
        DisplayMode.Edit, DisplayMode.Disabled))
