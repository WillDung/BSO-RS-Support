// Binding candidate only: the recovered private API is absent from $metadata.
// Do not attach this property or enable the gate until Environment exposes the exact action.
If(
    !SchedulingBindings.manualActionEnabled || varSaving || varReconcileRequired,
    Notify("Manual operation is not qualified. Use the existing Console.", NotificationType.Warning),
    If(
        !varContextReady || ddInterviewMode.Selected.Value <> "onsite" ||
        IsBlank(ddTA.Selected.os_sr_taid) || IsBlank(ddRoom.Selected.os_sr_locid) ||
        IsBlank(varSelectedStart) || IsBlank(varSelectedEnd) ||
        varSelectedStart <= Now() || varSelectedEnd <= varSelectedStart ||
        IsBlank(varResult) || Text(varResult.requestId) <> Text(varRequestId) ||
        Now() >= varExpiresAt ||
        CountIf(colWindows, StartAt <= varSelectedStart && EndAt >= varSelectedEnd) <> 1,
        Notify("Select a fresh, future, verified interval and an active TA and Location.", NotificationType.Warning),
        Set(varSaving, true);
        Set(varDispatched, false);
        Set(varSaveCorrelation, GUID());
        Set(varSaveResult, Blank());
        Set(varCandidate, Blank());
        Set(varPersistedCandidate, Blank());
        Clear(colPersistedSchedules);
        With(
            {
                candidate: varCandidateId,
                ta: ddTA.Selected.os_sr_taid,
                room: ddRoom.Selected.os_sr_locid,
                start: varSelectedStart,
                finish: varSelectedEnd,
                notes: txtNotes.Text,
                correlation: varSaveCorrelation
            },
            IfError(
                Refresh(Candidates);
                Set(varCandidate, LookUp(Candidates, os_sr_candid = candidate));
                If(
                    IsBlank(varCandidate) ||
                    Value(varCandidate.os_sr_cand_stat) <> 100010002 ||
                    IsBlank(LookUp(TalentAcquisitions, os_sr_taid = ta && statecode = 0)) ||
                    IsBlank(LookUp(MeetingLocations, os_sr_locid = room && statecode = 0)) ||
                    Now() >= varExpiresAt,
                    Notify("Not submitted. Scheduling context changed.", NotificationType.Error),
                Set(varDispatched, true);
                Set(varSaveResult, Environment.os_sr_cact({
                    ActionType: "RecordManualRound1Schedule",
                    CandidateId: candidate,
                    ExpectedStatus: 100010002,
                    CorrelationId: correlation,
                    InterviewerId: ta,
                    LocationId: room,
                    StartAt: start,
                    EndAt: finish,
                    Notes: notes
                }));
                If(
                    !(Text(varSaveResult.ResultCode) in ["Applied", "DuplicateReplay"]) ||
                    Value(varSaveResult.CurrentStatus) <> 100010003 ||
                    IsBlank(varSaveResult.StatusHistoryId),
                    Set(varReconcileRequired, true);
                    Notify("Outcome uncertain. Reconcile the manual result before retrying.", NotificationType.Error),
                Refresh(Candidates);
                Refresh(InterviewSchedules);
                Set(varPersistedCandidate, LookUp(Candidates, os_sr_candid = candidate));
                ClearCollect(colPersistedSchedules, Filter(InterviewSchedules,
                    os_sr_intv_cand.os_sr_candid = candidate &&
                    os_sr_intv_rnd = 100000000 && os_sr_intv_stat = 100000001));
                If(
                    Value(varPersistedCandidate.os_sr_cand_stat) <> 100010003 ||
                    CountRows(colPersistedSchedules) <> 1 ||
                    First(colPersistedSchedules).os_sr_intv_ta.os_sr_taid <> ta ||
                    First(colPersistedSchedules).os_sr_intv_loc.os_sr_locid <> room ||
                    First(colPersistedSchedules).os_sr_intv_strt <> start ||
                    First(colPersistedSchedules).os_sr_intv_end <> finish ||
                    Coalesce(First(colPersistedSchedules).os_sr_intv_nts, "") <> notes,
                    Set(varReconcileRequired, true);
                    Notify("Persistence not confirmed. Reconcile Schedule, History and Receipt; do not retry.", NotificationType.Error),
                Set(varContextReady, false);
                Set(varResult, Blank());
                Clear(colWindows); Clear(colSlots); Clear(colSelectedSlots);
                Notify("ATSugg manual schedule recorded. No Outlook event or invitation was created.", NotificationType.Success)
                )
                )
                ),
                If(
                    varDispatched,
                    Set(varReconcileRequired, true);
                    Notify("Outcome uncertain. Reconcile Schedule, History and Receipt using correlation " & Text(correlation) & ". Do not retry.", NotificationType.Error),
                    Notify("Not submitted. Scheduling context could not be verified.", NotificationType.Error)
                )
            )
        );
        Set(varSaving, false)
    )
)
