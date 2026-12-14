using System.Reflection;
using System.ServiceModel;
using Microsoft.Crm.Sdk.Messages;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Query;
using os_sr_cact;
using os_sr_cact.BookingRuntime;

internal static partial class Program
{
    private static void ObservedV2Tests()
    {
        foreach (var action in new[] { "RecordPass", "RecordFail" })
        {
            var f = new ObservedFixture();
            var read = f.Read();
            Check((string)read.OutputParameters["ResultCode"] == "Observed", "V2 read succeeds");
            var submit = f.Submit(action, (string)read.OutputParameters["ScheduleVersion"]);
            f.Invoke(submit);
            Check((string)submit.OutputParameters["ResultCode"] == "Applied", "V2 result applied");
            Check(f.Service.Get("os_sr_cand", Candidate).GetAttributeValue<OptionSetValue>("os_sr_cand_stat").Value ==
                (action == "RecordPass" ? ActionRequest.Passed : ActionRequest.Failed), "V2 candidate status");
            Check(f.Service.Count("os_sr_csh") == 1, "V2 result writes one history");
            f.Invoke(submit);
            Check((string)submit.OutputParameters["ResultCode"] == "DuplicateReplay", "V2 exact replay");
            Check(f.Service.Count("os_sr_csh") == 1, "V2 replay creates no history");
            var old = f.Service.Get("os_sr_intv", f.Schedule);
            old["os_sr_intv_stat"] = new OptionSetValue(ActionRequest.ScheduleSuperseded);
            f.Service.Update(old);
            f.Service.Create(f.ScheduleRow(Guid.NewGuid()));
            f.Invoke(submit);
            Check((string)submit.OutputParameters["ResultCode"] == "DuplicateReplay",
                "V2 replay survives replacement of the active schedule");
            submit.InputParameters["ResultNotes"] = "changed";
            f.Reject(submit, "CORRELATION_CONFLICT");
            f.Access.Schedule = 0;
            var receiptsBefore = f.Access.ReceiptReads;
            f.Reject(submit, "SCHEDULE_READ_ACCESS_REQUIRED");
            Check(f.Access.ReceiptReads == receiptsBefore, "denied replay never reads receipt");
        }
        {
            var f = new ObservedFixture();
            var read = f.Read();
            var version = (string)read.OutputParameters["ScheduleVersion"];
            var submit = f.Submit("RecordPass", version);
            submit.InputParameters["ScheduleId"] = Guid.NewGuid();
            f.Reject(submit, "STALE_OBSERVED_SCHEDULE");
            submit.InputParameters["ScheduleId"] = f.Schedule;
            submit.InputParameters["ScheduleVersion"] = version + "1";
            f.Reject(submit, "STALE_OBSERVED_SCHEDULE");
            submit.InputParameters["ScheduleVersion"] = version;
            submit.InputParameters["ActionType"] = "CancelRound1";
            f.Reject(submit, "UNSUPPORTED_SCHEDULE_CONTRACT");
            f.Access.Candidate = 0;
            var schedulesBefore = f.Access.ScheduleReads;
            f.Reject(f.ReadContext(), "CANDIDATE_READ_ACCESS_REQUIRED");
            Check(f.Access.ScheduleReads == schedulesBefore, "denied candidate never discovers schedules");
            f.Access.Candidate = AccessRights.ReadAccess;
            f.Access.Schedule = 0;
            f.Reject(f.ReadContext(), "SCHEDULE_READ_ACCESS_REQUIRED");
            f.Access.Schedule = AccessRights.ReadAccess;
            f.Service.Create(f.ScheduleRow(Guid.NewGuid()));
            f.Reject(f.ReadContext(), "ACTIVE_SCHEDULE_REQUIRED");
        }
        {
            var f = new ObservedFixture();
            var read = f.Read();
            var submit = f.Submit("RecordPass", (string)read.OutputParameters["ScheduleVersion"]);
            f.Service.FailOnReceiptAction = "RecordPass";
            try { f.Invoke(submit); throw new Exception("expected receipt failure"); }
            catch (InvalidPluginExecutionException e) when (e.Message.Contains("CC_CREATE_RECEIPT")) { }
            Check(f.Service.Get("os_sr_cand", Candidate).GetAttributeValue<OptionSetValue>("os_sr_cand_stat").Value ==
                ActionRequest.Scheduled && f.Service.Count("os_sr_oprc") == 0 &&
                f.Service.Get("os_sr_intv", f.Schedule).GetAttributeValue<OptionSetValue>("os_sr_intv_res").Value ==
                ActionRequest.ResultPending, "V2 receipt failure rolls back mutations");
        }
        {
            var f = new ObservedFixture();
            var read = f.Read();
            var submit = f.Submit("RecordPass", (string)read.OutputParameters["ScheduleVersion"]);
            var original = f.Service.Get("os_sr_intv", f.Schedule);
            original["os_sr_intv_stat"] = new OptionSetValue(ActionRequest.ScheduleSuperseded);
            f.Service.Update(original);
            f.Service.Create(f.ScheduleRow(Guid.NewGuid()));
            f.Reject(submit, "STALE_OBSERVED_SCHEDULE");
            Check(f.Service.Count("os_sr_csh") == 0 && f.Service.Count("os_sr_oprc") == 0 &&
                f.Service.Get("os_sr_cand", Candidate).GetAttributeValue<OptionSetValue>("os_sr_cand_stat").Value ==
                ActionRequest.Scheduled, "replacement before fresh submit makes no mutation");
        }
        {
            var f = new ObservedFixture();
            var read = f.Read();
            var submit = f.Submit("RecordPass", (string)read.OutputParameters["ScheduleVersion"]);
            var other = Guid.NewGuid();
            f.Service.Create(new Entity("os_sr_cand", other)
                { ["os_sr_cand_stat"] = new OptionSetValue(ActionRequest.Scheduled) });
            submit.InputParameters["CandidateId"] = other;
            f.Reject(submit, "ACTIVE_SCHEDULE_REQUIRED");
            Check(f.Service.Count("os_sr_csh") == 0 && f.Service.Count("os_sr_oprc") == 0 &&
                f.Service.Get("os_sr_cand", other).GetAttributeValue<OptionSetValue>("os_sr_cand_stat").Value ==
                ActionRequest.Scheduled, "wrong candidate binding makes no mutation");
        }
        {
            var f = new ObservedFixture();
            var read = f.Read();
            var submit = f.Submit("RecordPass", (string)read.OutputParameters["ScheduleVersion"]);
            f.Access.ScheduleMoreRecords = true;
            f.Reject(submit, "ACTIVE_SCHEDULE_REQUIRED");
            Check(f.Service.Count("os_sr_oprc") == 0, "V2 more-records ambiguity creates no receipt");
        }
        {
            var f = new ObservedFixture();
            var read = f.Read();
            var submit = f.Submit("RecordPass", (string)read.OutputParameters["ScheduleVersion"]);
            var external = f.Service.Get("os_sr_intv", f.Schedule);
            external["os_sr_intv_nts"] = "changed";
            f.Service.Update(external);
            f.Reject(submit, "STALE_OBSERVED_SCHEDULE");
            Check(f.Service.Count("os_sr_oprc") == 0, "stale version creates no receipt");
        }
        {
            var f = new ObservedFixture();
            var read = f.Read();
            var submit = f.Submit("RecordPass", (string)read.OutputParameters["ScheduleVersion"]);
            f.Service.BeforeConditionalUpdate = target =>
            {
                if (target.LogicalName != "os_sr_intv") return;
                f.Service.BeforeConditionalUpdate = null;
                f.Service.IndependentUpdate("os_sr_intv", f.Schedule);
            };
            try { f.Invoke(submit); throw new Exception("expected CAS failure"); }
            catch (InvalidPluginExecutionException) { }
            Check(f.Service.Get("os_sr_cand", Candidate).GetAttributeValue<OptionSetValue>("os_sr_cand_stat").Value ==
                ActionRequest.Scheduled && f.Service.Count("os_sr_oprc") == 0,
                "V2 schedule CAS conflict rolls back");
        }
        {
            var f = new ObservedFixture();
            var read = f.Read();
            var submit = f.Submit("RecordFail", (string)read.OutputParameters["ScheduleVersion"]);
            f.Invoke(submit);
            var receipt = f.Service.GetByValue("os_sr_oprc", "os_sr_oprc_corid",
                ((Guid)submit.InputParameters["CorrelationId"]).ToString("D"));
            var fields = submit.InputParameters.Where(p => p.Key != "ScheduleId" && p.Key != "ScheduleVersion")
                .ToDictionary(p => p.Key, p => (object?)p.Value, StringComparer.Ordinal);
            receipt["os_sr_oprc_hash"] = new ActionRequest(Actor, fields, DateTime.UtcNow).Fingerprint;
            f.Service.Update(receipt);
            f.Reject(submit, "CORRELATION_CONFLICT");
        }
        {
            var f = new ObservedFixture();
            var context = f.ReadContext();
            ((ObservedContext)(object)context).Depth = 2;
            f.Reject(context, "UNSUPPORTED_EXECUTION_CONTEXT");
            context = f.ReadContext();
            ((ObservedContext)(object)context).User = Guid.NewGuid();
            f.Reject(context, "UNSUPPORTED_EXECUTION_CONTEXT");
            context = ObservedContext.Create("os_sr_cact", Guid.NewGuid());
            f.Reject(context, "UNSUPPORTED_EXECUTION_CONTEXT");
        }
        ObservedRescheduleTests();
    }

    private static void ObservedRescheduleTests()
    {
        foreach (var action in new[] { "CancelRound1", "RequestReschedule" })
        {
            var f = new ObservedFixture(seedSchedule: false);
            var ctx = f.CreateManualScheduleThroughHost();
            ctx.InputParameters.Clear();
            ctx.OutputParameters.Clear();
            ctx.InputParameters["ActionType"] = action;
            ctx.InputParameters["CandidateId"] = Candidate;
            ctx.InputParameters["CorrelationId"] = Guid.NewGuid();
            ctx.InputParameters["ExpectedStatus"] = ActionRequest.Scheduled;
            ctx.InputParameters["Reason"] = "Synthetic change";
            if (action == "RequestReschedule")
            {
                ctx.InputParameters["InterviewerId"] = Ta;
                ctx.InputParameters["LocationId"] = Room;
                ctx.InputParameters["StartAt"] = f.Now.Date.AddDays(4).AddHours(3);
                ctx.InputParameters["EndAt"] = f.Now.Date.AddDays(4).AddHours(4);
            }
            f.InvokeManual(ctx);
            Check(f.ReleasedCount() == 3 && f.Reservations().All(row =>
                row.GetAttributeValue<string>("os_sr_bkrs_relrsn") == action), "atomic release " + action);
            f.InvokeManual(ctx);
            Check((string)ctx.OutputParameters["ResultCode"] == "DuplicateReplay" &&
                f.ReleasedCount() == 3 && f.Service.Count("os_sr_oprc") == 2, "release replay " + action);
        }
        {
            var f = new ObservedFixture(seedSchedule: false);
            try
            {
                f.CreateManualScheduleThroughHost(competingBooking: true);
                throw new Exception("overlapping manual transaction succeeded");
            }
            catch (InvalidPluginExecutionException error) when (error.Message == "RESERVATION_CONFLICT")
            {
                Check(f.Service.Count("os_sr_intv") == 1 && f.Reservations().Count == 3 &&
                    f.Service.Count("os_sr_csh") == 0 && f.Service.Count("os_sr_oprc") == 0 &&
                    f.Service.Get("os_sr_cand", Candidate).GetAttributeValue<OptionSetValue>("os_sr_cand_stat").Value
                        == ActionRequest.Waiting, "competing booking rolls back all manual writes");
            }
        }
        {
            var f = new ObservedFixture(seedSchedule: false);
            var manual = f.CreateManualScheduleThroughHost();
            var schedule = f.Schedule;
            var receipt = f.OriginalReceipt();
            var operationId = (Guid)manual.InputParameters["CorrelationId"];
            var claims = f.Reservations();
            Check((string)manual.OutputParameters["ResultCode"] == "Applied" &&
                receipt.GetAttributeValue<string>("os_sr_oprc_cact") == ActionRequest.ManualScheduleAction &&
                receipt.GetAttributeValue<string>("os_sr_oprc_corid") == operationId.ToString("D") &&
                claims.Count == 3 && claims.All(row =>
                    row.GetAttributeValue<string>("os_sr_bkrs_opid") == operationId.ToString("D") &&
                    row.GetAttributeValue<EntityReference>("os_sr_bkrs_sch")?.Id == schedule &&
                    row.GetAttributeValue<string>("os_sr_bkrs_hash") ==
                        receipt.GetAttributeValue<string>("os_sr_oprc_hash")),
                "SDK manual scheduling creates compatible receipt and schedule-bound claims");
            f.InvokeManual(manual);
            Check((string)manual.OutputParameters["ResultCode"] == "DuplicateReplay" &&
                f.Reservations().Count == 3 && f.Service.Count("os_sr_csh") == 1,
                "manual schedule exact replay verifies original claims");

            var submit = f.Reschedule();
            f.Invoke(submit);
            Check((string)submit.OutputParameters["ResultCode"] == "Applied" &&
                (Guid)submit.OutputParameters["ScheduleId"] == schedule &&
                f.ReleasedCount() == 3 && f.Service.Count("os_sr_oprc") == 2 &&
                f.Service.Count("os_sr_csh") == 2,
                "V2 reschedule releases host-created manual claims atomically");
            f.Invoke(submit);
            Check((string)submit.OutputParameters["ResultCode"] == "DuplicateReplay" &&
                (Guid)submit.OutputParameters["ScheduleId"] == schedule &&
                f.Reservations().Count == 3 && f.ReleasedCount() == 3 &&
                f.Service.Count("os_sr_oprc") == 2 && f.Service.Count("os_sr_csh") == 2,
                "V2 exact replay verifies host-created released claims without new writes");
        }
        {
            var f = new ObservedFixture();
            var submit = f.Reschedule();
            try
            {
                f.Service.Transaction(() => new ObservedRound1V2().Execute(
                    new ObservedProvider(submit, f.Access)));
                throw new Exception("expected default boundary rejection");
            }
            catch (InvalidPluginExecutionException e)
            {
                Check(e.Message == "RESCHEDULE_BOUNDARY_UNAVAILABLE",
                    "public host refuses reschedule without boundary");
            }
            f.Boundary = new DataverseManualReservationBoundary(new ReservationStoreSettings(),
                new ReadyReservationPolicy());
            f.Reject(submit, "RESERVATION_STORE_DISABLED");
            Check(f.Service.Count("os_sr_oprc") == 0 && f.Service.Count("os_sr_intv") == 1,
                "unready shared boundary rolls back reschedule");
            f.Boundary = null;
            f.EnableReschedule = true;
            f.Invoke(submit);
            var proposed = f.Access.RetrieveMultiple(new QueryExpression("os_sr_intv")
                { ColumnSet = new ColumnSet(true) }).Entities.Single(row =>
                    row.GetAttributeValue<OptionSetValue>("os_sr_intv_stat")?.Value ==
                        ActionRequest.ScheduleProposed).Id;
            Check((Guid)submit.OutputParameters["ScheduleId"] == f.Schedule && proposed != f.Schedule &&
                !submit.OutputParameters.Contains("ProposedScheduleId") &&
                (string)submit.OutputParameters["ResultCode"] == "Applied" &&
                f.Service.Get("os_sr_intv", proposed).GetAttributeValue<OptionSetValue>("os_sr_intv_stat").Value ==
                    ActionRequest.ScheduleProposed &&
                f.Service.Get("os_sr_intv", f.Schedule).GetAttributeValue<OptionSetValue>("os_sr_intv_stat").Value ==
                    ActionRequest.ScheduleSuperseded &&
                f.Service.Get("os_sr_cand", Candidate).GetAttributeValue<OptionSetValue>("os_sr_cand_stat").Value ==
                    ActionRequest.NeedCall && f.Service.Count("os_sr_csh") == 1,
                "reschedule supersedes observed schedule and returns replacement");
            f.Now = ((DateTime)submit.InputParameters["StartAt"]).AddMinutes(1);
            var ta = f.Service.Get("os_sr_ta", Ta);
            ta["statecode"] = new OptionSetValue(1);
            f.Service.Update(ta);
            f.Invoke(submit);
            Check((string)submit.OutputParameters["ResultCode"] == "DuplicateReplay" &&
                (Guid)submit.OutputParameters["ScheduleId"] == f.Schedule &&
                f.Service.Count("os_sr_intv") == 2 && f.Service.Count("os_sr_csh") == 1 &&
                f.ReleasedCount() == 3,
                "reschedule replay returns same replacement after time and reference state change");
            submit.InputParameters["Reason"] = "different";
            f.Reject(submit, "CORRELATION_CONFLICT");
            submit.InputParameters["Reason"] = "Synthetic reason";
            submit.InputParameters["ScheduleVersion"] += "changed";
            f.Reject(submit, "CORRELATION_CONFLICT");
            submit.InputParameters["ScheduleVersion"] = (string)f.ReadSavedVersion!;
            submit.InputParameters["ScheduleId"] = Guid.NewGuid();
            f.Reject(submit, "CORRELATION_CONFLICT");
            submit.InputParameters["ScheduleId"] = f.Schedule;
            var proxy = (ObservedContext)(object)submit;
            proxy.User = proxy.Initiator = Guid.NewGuid();
            f.Reject(submit, "CORRELATION_CONFLICT");
            proxy.User = proxy.Initiator = Actor;
            f.Access.Schedule = 0;
            var reads = f.Access.ReceiptReads;
            f.Reject(submit, "SCHEDULE_READ_ACCESS_REQUIRED");
            Check(f.Access.ReceiptReads == reads, "reschedule denied before receipt lookup");
        }
        {
            var f = new ObservedFixture { EnableReschedule = true };
            var submit = f.Reschedule();
            submit.InputParameters["Reason"] = " ";
            f.Reject(submit, "REQUIRED_TEXT");
            submit.InputParameters.Remove("Reason");
            f.Reject(submit, "REASON_REQUIRED");
            submit.InputParameters["Reason"] = "Synthetic reason";
            submit.InputParameters["ResultNotes"] = "not applicable";
            f.Reject(submit, "OBSERVED_INPUT_REJECTED");
            submit.InputParameters.Remove("ResultNotes");
            f.Now = ((DateTime)submit.InputParameters["StartAt"]).AddMinutes(1);
            f.Reject(submit, "INVALID_SCHEDULE_TIME");
            Check(f.Service.Count("os_sr_oprc") == 1, "expired fresh reschedule does not mutate");
        }
        {
            var f = new ObservedFixture { EnableReschedule = true };
            var submit = f.Reschedule();
            f.Access.DeniedReference = "os_sr_loc";
            f.Reject(submit, "REFERENCE_NOT_AVAILABLE:LocationId");
            Check(f.Service.Count("os_sr_oprc") == 1 && f.Service.Count("os_sr_intv") == 1,
                "inaccessible reference rolls back reschedule");
        }
        {
            var f = new ObservedFixture { EnableReschedule = true };
            var submit = f.Reschedule();
            var proposed = f.ScheduleRow(Guid.NewGuid());
            proposed["os_sr_intv_stat"] = new OptionSetValue(ActionRequest.ScheduleProposed);
            f.Service.Create(proposed);
            f.Reject(submit, "STALE_OBSERVED_SCHEDULE");
            Check(f.Service.Count("os_sr_oprc") == 1 && f.Service.Count("os_sr_csh") == 0,
                "existing proposed schedule fails closed");
        }
        {
            var f = new ObservedFixture { EnableReschedule = true };
            var submit = f.Reschedule();
            var current = f.Service.Get("os_sr_intv", f.Schedule);
            current["os_sr_intv_nts"] = "changed";
            f.Service.Update(current);
            f.Reject(submit, "STALE_OBSERVED_SCHEDULE");
            Check(f.Service.Count("os_sr_oprc") == 1 && f.ReleasedCount() == 0, "reschedule rejects stale version");
        }
        {
            var f = new ObservedFixture { EnableReschedule = true };
            var submit = f.Reschedule();
            f.Access.Candidate = 0;
            var receipts = f.Access.ReceiptReads;
            f.Reject(submit, "CANDIDATE_READ_ACCESS_REQUIRED");
            Check(f.Access.ReceiptReads == receipts, "reschedule candidate denial precedes receipt lookup");
        }
        {
            var f = new ObservedFixture { EnableReschedule = true };
            var submit = f.Reschedule();
            f.Service.Create(f.ScheduleRow(Guid.NewGuid()));
            f.Reject(submit, "STALE_OBSERVED_SCHEDULE");
            Check(f.Service.Count("os_sr_oprc") == 1, "ambiguous active schedules fail closed");
        }
        {
            var f = new ObservedFixture { EnableReschedule = true };
            var submit = f.Reschedule();
            var schedule = f.Service.Get("os_sr_intv", f.Schedule);
            schedule["os_sr_intv_res"] = new OptionSetValue(ActionRequest.ResultPass);
            f.Service.Update(schedule);
            submit.InputParameters["ScheduleVersion"] = f.Service.Get("os_sr_intv", f.Schedule).RowVersion;
            f.Reject(submit, "SCHEDULE_RESULT_ALREADY_RECORDED");
            Check(f.Service.Count("os_sr_oprc") == 1, "terminal result blocks reschedule");
        }
        {
            var f = new ObservedFixture { EnableReschedule = true };
            var submit = f.Reschedule();
            var ta = f.Service.Get("os_sr_ta", Ta);
            ta["statecode"] = new OptionSetValue(1);
            f.Service.Update(ta);
            f.Reject(submit, "REFERENCE_NOT_AVAILABLE:InterviewerId");
            Check(f.Service.Count("os_sr_intv") == 1 && f.Service.Count("os_sr_oprc") == 1 &&
                f.Service.Get("os_sr_intv", f.Schedule).GetAttributeValue<OptionSetValue>("os_sr_intv_stat").Value ==
                    ActionRequest.ScheduleActive, "inactive reference rolls back supersession");
        }
        {
            var f = new ObservedFixture { EnableReschedule = true };
            var submit = f.Reschedule();
            f.Service.FailOnReceiptAction = "RequestReschedule";
            try { f.Invoke(submit); throw new Exception("expected receipt failure"); }
            catch (InvalidPluginExecutionException e) when (e.Message.Contains("CC_CREATE_RECEIPT")) { }
            Check(f.Service.Count("os_sr_intv") == 1 && f.Service.Count("os_sr_csh") == 0 &&
                f.Service.Count("os_sr_oprc") == 1 &&
                f.Service.Get("os_sr_intv", f.Schedule).GetAttributeValue<OptionSetValue>("os_sr_intv_stat").Value ==
                    ActionRequest.ScheduleActive, "reschedule receipt failure rolls back all mutations");
        }
        {
            var f = new ObservedFixture { EnableReschedule = true };
            var submit = f.Reschedule();
            f.Service.BeforeConditionalUpdate = target =>
            {
                if (target.LogicalName != "os_sr_intv") return;
                f.Service.BeforeConditionalUpdate = null;
                f.Service.IndependentUpdate("os_sr_intv", f.Schedule);
            };
            try { f.Invoke(submit); throw new Exception("expected CAS failure"); }
            catch (InvalidPluginExecutionException) { }
            Check(f.Service.Count("os_sr_intv") == 1 && f.Service.Count("os_sr_oprc") == 1,
                "reschedule schedule CAS fails closed");
        }
        {
            var f = new ObservedFixture { EnableReschedule = true };
            var submit = f.Reschedule();
            foreach (var row in f.Reservations()) f.Service.Delete(row.LogicalName, row.Id);
            f.Reject(submit, "RESERVATION_NOT_FOUND");
            f.CheckRolledBack("missing claims cannot establish backfill");
        }
        {
            var f = new ObservedFixture { EnableReschedule = true };
            var submit = f.Reschedule();
            var row = f.Reservations().First();
            f.Service.Delete(row.LogicalName, row.Id);
            f.Reject(submit, "RESERVATION_INTEGRITY_FAILURE");
            f.CheckRolledBack("partial claims roll back the reschedule");
        }
        {
            var f = new ObservedFixture { EnableReschedule = true };
            var submit = f.Reschedule();
            var receipt = f.OriginalReceipt();
            receipt["os_sr_oprc_hash"] = new string('a', 64);
            f.Service.Update(receipt);
            f.Reject(submit, "RESERVATION_RELEASE_PROOF_MISSING");
            f.CheckRolledBack("tampered acquisition receipt rolls back");
        }
        foreach (var field in new[] { "os_sr_intv_evt", "os_sr_intv_bkst" })
        {
            var f = new ObservedFixture { EnableReschedule = true };
            var schedule = f.Service.Get("os_sr_intv", f.Schedule);
            schedule[field] = field == "os_sr_intv_evt" ? (object)"synthetic-event" : new OptionSetValue(24);
            f.Service.Update(schedule);
            var submit = f.Reschedule();
            f.Reject(submit, "RESERVATION_RELEASE_NOT_PROVEN");
            f.CheckRolledBack("external booking evidence prevents manual release");
        }
        foreach (var tamperedHash in new[] { new string('b', 64), "" })
        {
            var f = new ObservedFixture { EnableReschedule = true };
            var submit = f.Reschedule();
            f.Service.AfterCreate = row =>
            {
                if (row.LogicalName != "os_sr_oprc" ||
                    row.GetAttributeValue<string>("os_sr_oprc_cact") != "RequestReschedule") return;
                f.Service.AfterCreate = null;
                row["os_sr_oprc_hash"] = tamperedHash;
                f.Service.Update(row);
            };
            f.Reject(submit, "RESERVATION_RELEASE_PROOF_MISSING");
            f.CheckRolledBack("reschedule receipt must bind exact observed request and actor");
        }
        {
            var f = new ObservedFixture { EnableReschedule = true };
            var submit = f.Reschedule();
            f.Service.BeforeConditionalUpdate = target =>
            {
                if (target.LogicalName != "os_sr_bklk") return;
                f.Service.BeforeConditionalUpdate = null;
                f.Service.IndependentUpdate("os_sr_bklk", target.Id);
            };
            f.Reject(submit, "DATAVERSE_OPERATION_REJECTED");
            f.CheckRolledBack("competing lock writer rolls back business and release writes");
        }
        {
            var f = new ObservedFixture { EnableReschedule = true };
            var submit = f.Reschedule();
            var competitor = f.SeedCompetitor();
            try { f.AcquireCompetitor(competitor); throw new Exception("expected competing conflict"); }
            catch (ReservationStoreException e) when (e.Code == "RESERVATION_CONFLICT") { }
            f.Invoke(submit);
            f.AcquireCompetitor(competitor);
            Check(f.ReleasedCount() == 3 && f.Reservations().Count == 6,
                "competing schedule acquires only after transactional release");
            f.Invoke(submit);
            Check((string)submit.OutputParameters["ResultCode"] == "DuplicateReplay" &&
                f.ReleasedCount() == 3 && f.Reservations().Count == 6,
                "exact replay verifies released claims without touching competitor");
            var released = f.Reservations().First(row => row.Contains("os_sr_bkrs_relat"));
            released["os_sr_bkrs_relby"] = new EntityReference("systemuser", Guid.NewGuid());
            f.Service.Update(released);
            f.Reject(submit, "RESERVATION_RELEASE_CONFLICT");
            Check(f.ReleasedCount() == 3 && f.Reservations().Count == 6,
                "replay rejects tampered release actor without touching competitor");
        }
    }

    private sealed class ReadyReservationPolicy : IManualReservationServerPolicy
    {
        public void RequireReady(IPluginExecutionContext context) { }
    }

    private sealed class ObservedFixture
    {
        private readonly Fixture inner = new();
        private readonly Guid organization = Guid.NewGuid();
        internal Guid Schedule = Guid.NewGuid();
        internal readonly ObservedAccess Access;
        private bool enableReschedule;
        internal bool EnableReschedule
        {
            get => enableReschedule;
            set
            {
                if (value && !enableReschedule) SeedReservations();
                enableReschedule = value;
            }
        }
        internal IManualReservationBoundary? Boundary;
        internal DateTime Now = DateTime.UtcNow;
        internal string? ReadSavedVersion;
        internal FakeOrganizationService Service => inner.Service;
        internal ObservedFixture(bool seedSchedule = true)
        {
            inner.SetCandidateStatus(seedSchedule ? ActionRequest.Scheduled : ActionRequest.Waiting);
            var ta = Service.Get("os_sr_ta", Ta);
            ta["statecode"] = new OptionSetValue(0);
            Service.Update(ta);
            var room = Service.Get("os_sr_loc", Room);
            room["statecode"] = new OptionSetValue(0);
            Service.Update(room);
            if (seedSchedule) Service.Create(ScheduleRow(Schedule));
            Access = new ObservedAccess(Service);
        }
        internal Entity ScheduleRow(Guid id) => new Entity("os_sr_intv", id)
        {
            ["os_sr_intv_cand"] = new EntityReference("os_sr_cand", Candidate),
            ["os_sr_intv_rnd"] = new OptionSetValue(ActionRequest.Round1),
            ["os_sr_intv_stat"] = new OptionSetValue(ActionRequest.ScheduleActive),
            ["os_sr_intv_res"] = new OptionSetValue(ActionRequest.ResultPending),
            ["os_sr_intv_ta"] = new EntityReference("os_sr_ta", Ta),
            ["os_sr_intv_loc"] = new EntityReference("os_sr_loc", Room),
            ["os_sr_intv_strt"] = new DateTime(2030, 1, 1, 1, 0, 0, DateTimeKind.Utc),
            ["os_sr_intv_end"] = new DateTime(2030, 1, 1, 1, 30, 0, DateTimeKind.Utc),
            ["ownerid"] = new EntityReference("systemuser", Actor)
        };
        private static ReservationStoreSettings ReservationSettings() => new()
        {
            Enabled = true, SchemaApproved = true, LockSchemaApproved = true, AuthorizedWriterId = Actor,
            OnlineModeValue = 11, OfflineModeValue = 12, Round1OptionValue = ActionRequest.Round1,
            ProposedScheduleStatusValue = ActionRequest.ScheduleProposed, ActiveScheduleStatusValue = ActionRequest.ScheduleActive,
            CancelledScheduleStatusValue = ActionRequest.ScheduleCancelled, WithdrawnScheduleStatusValue = ActionRequest.ScheduleSuperseded,
            RequestedStateValue = 21, ProviderAttemptStartedStateValue = 22, ExternalCreatedStateValue = 23,
            ConfirmedStateValue = 24, FailedStateValue = 25, IndeterminateStateValue = 26,
            ReconciliationRequiredStateValue = 27, MaximumIntervalMinutes = 120
        };
        private void SeedReservations()
        {
            SeedLocks();
            var start = new DateTime(2030, 1, 1, 1, 0, 0, DateTimeKind.Utc);
            var correlation = Guid.NewGuid();
            var request = new ActionRequest(Actor, new Dictionary<string, object?>
            {
                ["ActionType"] = ActionRequest.ManualScheduleAction, ["CorrelationId"] = correlation,
                ["CandidateId"] = Candidate, ["ExpectedStatus"] = ActionRequest.Waiting,
                ["InterviewerId"] = Ta, ["LocationId"] = Room, ["StartAt"] = start,
                ["EndAt"] = start.AddMinutes(30)
            }, start.AddDays(-1));
            Service.Create(new Entity("os_sr_oprc")
            {
                ["os_sr_oprc_corid"] = correlation.ToString("D"),
                ["os_sr_oprc_cand"] = new EntityReference("os_sr_cand", Candidate),
                ["os_sr_oprc_cact"] = request.Action, ["os_sr_oprc_hash"] = request.Fingerprint,
                ["os_sr_oprc_ver"] = "1", ["os_sr_oprc_prevstat"] = ActionRequest.Waiting,
                ["os_sr_oprc_newstat"] = ActionRequest.Scheduled,
                ["os_sr_oprc_histref"] = Guid.NewGuid().ToString("D")
            });
            var context = ObservedContext.Create("os_sr_obsact2", organization);
            Service.Transaction(() => new DataverseReservationStore(Access, context, ReservationSettings()).Acquire(
                new ReservationRequest
                {
                    OperationId = correlation, ScheduleId = Schedule, CandidateId = Candidate, ActorId = Actor,
                    OperationKind = ReservationOperationKind.ManualSchedule, Mode = ReservationMode.Offline,
                    Round = 1, ExpectedScheduleStatusValue = ActionRequest.ScheduleActive,
                    TeachingAssistantId = Ta, RoomId = Room, StartUtc = start, EndUtc = start.AddMinutes(30),
                    RequestFingerprint = request.Fingerprint
                }));
        }
        private void SeedLocks()
        {
            foreach (var key in new[] { $"CAND-{Candidate:D}-R01", $"TA-{Ta:D}", $"ROOM-{Room:D}" })
                Service.Create(new Entity("os_sr_bklk") { ["os_sr_bklk_key"] = key });
        }
        internal IPluginExecutionContext CreateManualScheduleThroughHost(bool competingBooking = false)
        {
            SeedLocks();
            var candidate = Service.Get("os_sr_cand", Candidate);
            candidate["ownerid"] = new EntityReference("systemuser", Actor);
            Service.Update(candidate);
            var definition = new Entity("environmentvariabledefinition", Guid.NewGuid())
            {
                ["schemaname"] = "os_sr_ncrcfg", ["statecode"] = new OptionSetValue(0)
            };
            Service.Create(definition);
            Service.Create(new Entity("environmentvariablevalue")
            {
                ["environmentvariabledefinitionid"] = definition.ToEntityReference(),
                ["statecode"] = new OptionSetValue(0),
                ["value"] = $"v2|enabled=true|organizationId={organization:D}|firstActor={Actor:D}|secondActor={Guid.NewGuid():D}"
            });
            Access.Candidate = AccessRights.ReadAccess | AccessRights.WriteAccess;
            Boundary = new DataverseManualReservationBoundary(ReservationSettings(),
                new SharedSchedulingBoundary(organization, BookingWriter, pathsEnrolled: true,
                    backfillComplete: true, keysActive: true, isolationVerified: true, providerDisabled: true));
            var context = ObservedContext.Create("os_sr_cact", organization);
            context.InputParameters["ActionType"] = ActionRequest.ManualScheduleAction;
            context.InputParameters["CorrelationId"] = Guid.NewGuid();
            context.InputParameters["CandidateId"] = Candidate;
            context.InputParameters["ExpectedStatus"] = ActionRequest.Waiting;
            context.InputParameters["InterviewerId"] = Ta;
            context.InputParameters["LocationId"] = Room;
            context.InputParameters["StartAt"] = Now.Date.AddDays(2).AddHours(3).AddMinutes(7);
            context.InputParameters["EndAt"] = Now.Date.AddDays(2).AddHours(3).AddMinutes(30);
            if (competingBooking)
            {
                var competing = SeedCompetitor();
                competing.OperationKind = ReservationOperationKind.Booking;
                competing.ExpectedScheduleStatusValue = ActionRequest.ScheduleProposed;
                competing.StartUtc = Now.Date.AddDays(2).AddHours(3);
                competing.EndUtc = competing.StartUtc.AddMinutes(15);
                competing.ScopeId = Guid.NewGuid();
                var row = Service.Get("os_sr_intv", competing.ScheduleId);
                row["os_sr_intv_stat"] = new OptionSetValue(competing.ExpectedScheduleStatusValue);
                row["os_sr_intv_strt"] = competing.StartUtc;
                row["os_sr_intv_end"] = competing.EndUtc;
                row["os_sr_intv_idem"] = competing.OperationId.ToString("D");
                row["os_sr_intv_bkhsh"] = competing.RequestFingerprint;
                row["os_sr_intv_scop"] = competing.ScopeId.Value.ToString("D");
                row["os_sr_intv_mod"] = new OptionSetValue(ReservationSettings().OfflineModeValue);
                row["os_sr_intv_bkst"] = new OptionSetValue(ReservationSettings().RequestedStateValue);
                Service.Update(row);
                var command = ObservedContext.Create(BookingSdkDispatcher.MessageName, organization);
                ((ObservedContext)(object)command).User = BookingWriter;
                var settings = ReservationSettings();
                settings.AuthorizedWriterId = BookingWriter;
                Service.Transaction(() => new DataverseReservationStore(Access, command, settings).Acquire(competing));
            }
            InvokeManual(context);
            Schedule = Service.FindSchedule(Candidate, ActionRequest.ScheduleActive)!.Id;
            return context;
        }
        internal void InvokeManual(IPluginExecutionContext context) => Service.Transaction(() =>
            new ApplyCandidateAction(Boundary!).Execute(new ObservedProvider(context, Access)));
        internal int ReleasedCount() => Service.RetrieveMultiple(new QueryExpression("os_sr_bkrs")
            { ColumnSet = new ColumnSet(true) }).Entities.Count(row => row.Contains("os_sr_bkrs_relat"));
        internal List<Entity> Reservations() => Service.RetrieveMultiple(new QueryExpression("os_sr_bkrs")
            { ColumnSet = new ColumnSet(true) }).Entities.ToList();
        internal Entity OriginalReceipt() => Service.RetrieveMultiple(new QueryExpression("os_sr_oprc")
            { ColumnSet = new ColumnSet(true) }).Entities.Single();
        internal void CheckRolledBack(string message) =>
            Check(Service.Count("os_sr_intv") == 1 && Service.Count("os_sr_oprc") == 1 &&
                Service.Count("os_sr_csh") == 0 && ReleasedCount() == 0 &&
                Service.Get("os_sr_cand", Candidate).GetAttributeValue<OptionSetValue>("os_sr_cand_stat").Value ==
                    ActionRequest.Scheduled &&
                Service.Get("os_sr_intv", Schedule).GetAttributeValue<OptionSetValue>("os_sr_intv_stat").Value ==
                    ActionRequest.ScheduleActive, message);
        internal ReservationRequest SeedCompetitor()
        {
            var candidate = Guid.NewGuid();
            var row = ScheduleRow(Guid.NewGuid());
            row["os_sr_intv_cand"] = new EntityReference("os_sr_cand", candidate);
            Service.Create(row);
            Service.Create(new Entity("os_sr_bklk") { ["os_sr_bklk_key"] = $"CAND-{candidate:D}-R01" });
            return new ReservationRequest
            {
                OperationId = Guid.NewGuid(), ScheduleId = row.Id, CandidateId = candidate, ActorId = Actor,
                OperationKind = ReservationOperationKind.ManualSchedule, Mode = ReservationMode.Offline,
                Round = 1, ExpectedScheduleStatusValue = ActionRequest.ScheduleActive,
                TeachingAssistantId = Ta, RoomId = Room,
                StartUtc = row.GetAttributeValue<DateTime>("os_sr_intv_strt"),
                EndUtc = row.GetAttributeValue<DateTime>("os_sr_intv_end"),
                RequestFingerprint = new string('c', 64)
            };
        }
        internal void AcquireCompetitor(ReservationRequest request) =>
            Service.Transaction(() => new DataverseReservationStore(Access,
                ObservedContext.Create("os_sr_obsact2", organization), ReservationSettings()).Acquire(request));
        internal IPluginExecutionContext ReadContext()
        {
            var context = ObservedContext.Create("os_sr_obsread2", organization);
            context.InputParameters["CandidateId"] = Candidate;
            return context;
        }
        internal IPluginExecutionContext Read()
        {
            var context = ReadContext();
            Invoke(context);
            return context;
        }
        internal IPluginExecutionContext Submit(string action, string version)
        {
            var context = ObservedContext.Create("os_sr_obsact2", organization);
            context.InputParameters["CandidateId"] = Candidate;
            context.InputParameters["ScheduleId"] = Schedule;
            context.InputParameters["ScheduleVersion"] = version;
            context.InputParameters["CorrelationId"] = Guid.NewGuid();
            context.InputParameters["ExpectedStatus"] = ActionRequest.Scheduled;
            context.InputParameters["ActionType"] = action;
            return context;
        }
        internal IPluginExecutionContext Reschedule()
        {
            ReadSavedVersion = (string)Read().OutputParameters["ScheduleVersion"];
            var context = Submit("RequestReschedule", ReadSavedVersion);
            context.InputParameters["Reason"] = "Synthetic reason";
            context.InputParameters["InterviewerId"] = Ta;
            context.InputParameters["LocationId"] = Room;
            context.InputParameters["StartAt"] = Now.Date.AddDays(2).AddHours(10);
            context.InputParameters["EndAt"] = Now.Date.AddDays(2).AddHours(11);
            context.InputParameters["Notes"] = "Synthetic notes";
            return context;
        }
        internal void Invoke(IPluginExecutionContext context) => Service.Transaction(() =>
            new ObservedRound1V2(Boundary ?? (EnableReschedule
                ? new DataverseManualReservationBoundary(ReservationSettings(), new ReadyReservationPolicy()) : null), () => Now)
                .Execute(new ObservedProvider(context, Access)));
        internal void Reject(IPluginExecutionContext context, string code)
        {
            try { Invoke(context); throw new Exception("Expected " + code); }
            catch (InvalidPluginExecutionException e) { Check(e.Message == code, "V2 rejected " + code); }
        }
    }

    private class ObservedContext : DispatchProxy
    {
        private string message = "";
        private Guid organization;
        internal Guid User = Actor;
        internal Guid Initiator = Actor;
        internal int Depth = 1;
        private readonly ParameterCollection input = new();
        private readonly ParameterCollection output = new();
        internal static IPluginExecutionContext Create(string message, Guid organization)
        {
            var context = DispatchProxy.Create<IPluginExecutionContext, ObservedContext>();
            var proxy = (ObservedContext)(object)context;
            proxy.message = message;
            proxy.organization = organization;
            return context;
        }
        protected override object? Invoke(MethodInfo? method, object?[]? args) => method?.Name switch
        {
            "get_MessageName" => message, "get_OrganizationId" => organization,
            "get_UserId" => User, "get_InitiatingUserId" => Initiator,
            "get_IsInTransaction" => true, "get_Stage" => 30, "get_Mode" => 0,
            "get_Depth" => Depth, "get_InputParameters" => input, "get_OutputParameters" => output,
            _ => method?.ReturnType.IsValueType == true ? Activator.CreateInstance(method.ReturnType) : null
        };
    }

    private sealed class ObservedProvider : IServiceProvider, IOrganizationServiceFactory, ITracingService
    {
        private readonly IPluginExecutionContext context;
        private readonly ObservedAccess service;
        internal ObservedProvider(IPluginExecutionContext context, ObservedAccess service)
        { this.context = context; this.service = service; }
        public object? GetService(Type type) => type == typeof(IPluginExecutionContext) ? context :
            type == typeof(IOrganizationServiceFactory) || type == typeof(ITracingService) ? this : null;
        public IOrganizationService CreateOrganizationService(Guid? userId)
        {
            if (userId != null && userId != context.InitiatingUserId) throw new Exception("unexpected SDK identity");
            return service;
        }
        public void Trace(string format, params object[] args) { }
    }

    private sealed class ObservedAccess : IOrganizationService
    {
        private readonly FakeOrganizationService inner;
        internal AccessRights Candidate = AccessRights.ReadAccess;
        internal AccessRights Schedule = AccessRights.ReadAccess;
        internal int ScheduleReads;
        internal int ReceiptReads;
        internal bool ScheduleMoreRecords;
        internal string? DeniedReference;
        internal ObservedAccess(FakeOrganizationService inner) { this.inner = inner; }
        public Guid Create(Entity entity) => inner.Create(entity);
        public void Update(Entity entity) => inner.Update(entity);
        public void Delete(string entityName, Guid id) => inner.Delete(entityName, id);
        public void Associate(string entityName, Guid id, Relationship relationship, EntityReferenceCollection entities) =>
            inner.Associate(entityName, id, relationship, entities);
        public void Disassociate(string entityName, Guid id, Relationship relationship, EntityReferenceCollection entities) =>
            inner.Disassociate(entityName, id, relationship, entities);
        public Entity Retrieve(string entityName, Guid id, ColumnSet columns)
        {
            if (entityName == DeniedReference)
                throw new FaultException<OrganizationServiceFault>(new OrganizationServiceFault());
            return inner.Retrieve(entityName, id, columns);
        }
        public OrganizationResponse Execute(OrganizationRequest request)
        {
            if (request is RetrievePrincipalAccessRequest access)
            {
                if (access.Principal.Id == Guid.Empty || access.Principal.LogicalName != "systemuser")
                    throw new Exception("unexpected access principal");
                var response = new RetrievePrincipalAccessResponse();
                response.Results["AccessRights"] = access.Target.LogicalName == "os_sr_cand" ? Candidate : Schedule;
                return response;
            }
            return inner.Execute(request);
        }
        public EntityCollection RetrieveMultiple(QueryBase query)
        {
            var expression = (QueryExpression)query;
            if (expression.EntityName == "os_sr_oprc") ReceiptReads++;
            if (expression.EntityName == "os_sr_intv") ScheduleReads++;
            if (expression.EntityName != "os_sr_intv") return inner.RetrieveMultiple(query);
            var all = inner.RetrieveMultiple(new QueryExpression("os_sr_intv") { ColumnSet = new ColumnSet(true) });
            var matches = all.Entities.Where(e => Match(e, expression.Criteria)).Take(expression.TopCount ?? int.MaxValue);
            return new EntityCollection(matches.ToArray()) { MoreRecords = ScheduleMoreRecords };
        }
        private static bool Match(Entity row, FilterExpression filter)
        {
            bool Condition(ConditionExpression c)
            {
                var value = row.Contains(c.AttributeName) ? row[c.AttributeName] : null;
                if (value is EntityReference reference) value = reference.Id;
                if (value is OptionSetValue option) value = option.Value;
                return c.Operator == ConditionOperator.Null ? value == null :
                    c.Operator == ConditionOperator.Equal && Equals(value, c.Values[0]);
            }
            var checks = filter.Conditions.Select(Condition).Concat(filter.Filters.Select(f => Match(row, f)));
            return filter.FilterOperator == LogicalOperator.And ? checks.All(x => x) : checks.Any(x => x);
        }
    }
}
