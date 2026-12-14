// btnConfirm property candidate. Recovery uses only the frozen original input.
With({bookingEnabled: false},
    If(!bookingEnabled || varSaving || varBookingDone,
        Notify("Booking is disabled or already submitted.", NotificationType.Warning),
        If(!varBookingPending && (
            !varContextReady || varLoading || varDirty || IsBlank(varCandidateId) ||
            IsBlank(ddTA.Selected.os_sr_taid) || IsBlank(dpInterviewDate.SelectedDate) ||
            !(ddInterviewMode.Selected.Value in ["online", "onsite"]) ||
            (ddInterviewMode.Selected.Value = "onsite" && IsBlank(ddRoom.Selected.os_sr_locid)) ||
            IsBlank(varSelectedStart) || IsBlank(varSelectedEnd) ||
            varSelectedStart <= Now() || varSelectedEnd <= varSelectedStart ||
            IsBlank(varResult) || Text(varResult.requestId) <> Text(varRequestId) ||
            Text(varResult.state) <> "Available" || IsBlank(varExpiresAt) || Now() >= varExpiresAt ||
            CountIf(colWindows, StartAt <= varSelectedStart && EndAt >= varSelectedEnd) <> 1),
            Notify("Select a fresh verified interval first.", NotificationType.Warning),
            Set(varSaving, true);
            If(!varBookingPending,
                Set(varSaveCorrelation, GUID());
                Set(varBookingAttempt, {
                    target: varCandidateId,
                    payload: JSON({
                        contractVersion: 1,
                        requestId: Text(varSaveCorrelation),
                        candidateId: Text(varCandidateId),
                        taId: Text(ddTA.Selected.os_sr_taid),
                        locationId: If(ddInterviewMode.Selected.Value = "onsite", Text(ddRoom.Selected.os_sr_locid), Blank()),
                        interviewMode: ddInterviewMode.Selected.Value,
                        interviewDate: Text(dpInterviewDate.SelectedDate, "[$-en-US]yyyy-mm-dd"),
                        startUtc: Text(dpInterviewDate.SelectedDate, "[$-en-US]yyyy-mm-dd") & "T02:00:00Z",
                        endUtc: Text(dpInterviewDate.SelectedDate, "[$-en-US]yyyy-mm-dd") & "T10:00:00Z"
                    }, JSONFormat.Compact),
                    starts: Text(varSelectedStart, DateTimeFormat.UTC),
                    ends: Text(varSelectedEnd, DateTimeFormat.UTC)
                })
            );
            With({command: If(varBookingPending, "Reconcile", "Book")},
                Set(varBookingPending, true);
                Set(varBookingResult, If(IsBlank(varBookingAttempt.payload) || varBookingAttempt.target <> varCandidateId,
                    "ReconciliationRequired",
                    IfError(ATSuggRound1Booking.Run(varBookingAttempt.payload, varBookingAttempt.starts,
                        varBookingAttempt.ends, command).resulttext, "ReconciliationRequired")));
                Set(varBookingDone, varBookingResult = "Confirmed");
                Set(varBookingPending, !varBookingDone && !(command = "Book" && varBookingResult = "NotBooked"))
            );
            Set(varStatus, Switch(varBookingResult,
                "Confirmed", "Interview confirmed. Refresh the candidate.",
                "RoomPending", "Waiting for room acceptance. Confirm again to check only.",
                "NotBooked", "No booking made. Refresh availability.",
                "Booking unresolved. Confirm again to check only."));
            Set(varSaving, false)
        )
    )
)
