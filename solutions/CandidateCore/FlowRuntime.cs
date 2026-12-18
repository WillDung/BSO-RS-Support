#if FLOW_BOOKING_SOURCE
using System;
using System.Collections.Generic;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Messages;
using Microsoft.Xrm.Sdk.Metadata;
using Microsoft.Xrm.Sdk.Query;
using os_sr_cact.BookingRuntime;

namespace os_sr_cact
{
    // No plug-in instance state. Read the same deployment gate on every competing transaction.
    internal sealed class FlowRuntime : IManualReservationServerPolicy
    {
        private readonly Guid actor, org;
        private readonly bool dispatch;
        private readonly Guid writer, adminObjectId;
        private FlowRuntime(IPluginExecutionContext ctx, bool dispatch, Guid writer = default, Guid adminObjectId = default)
        {
            actor = ctx.InitiatingUserId;
            org = ctx.OrganizationId;
            this.dispatch = dispatch;
            this.writer = writer;
            this.adminObjectId = adminObjectId;
            RequireReady(ctx);
        }

        public void RequireReady(IPluginExecutionContext ctx)
        {
            if (!ctx.IsInTransaction || ctx.Stage != 30 || ctx.Depth != 1 || ctx.Mode != 0 ||
                actor == Guid.Empty || org == Guid.Empty || ctx.OrganizationId != org ||
                ctx.InitiatingUserId != actor || ctx.UserId != actor)
                throw new OperationError("FLOW_CONTEXT_REJECTED");
        }

        private static FlowRuntime? Read(IOrganizationService control, IPluginExecutionContext ctx)
        {
            var query = new QueryExpression("environmentvariabledefinition")
                { TopCount = 2, ColumnSet = new ColumnSet("statecode") };
            query.Criteria.AddCondition("schemaname", ConditionOperator.Equal, "os_sr_flowcfg");
            var defs = control.RetrieveMultiple(query);
            if (!defs.MoreRecords && defs.Entities.Count == 0) return null;
            if (defs.MoreRecords || defs.Entities.Count != 1 ||
                defs.Entities[0].GetAttributeValue<OptionSetValue>("statecode")?.Value != 0)
                throw new OperationError("FLOW_CONFIG_INVALID");
            var values = new QueryExpression("environmentvariablevalue")
                { TopCount = 2, ColumnSet = new ColumnSet("statecode", "value") };
            values.Criteria.AddCondition("environmentvariabledefinitionid", ConditionOperator.Equal, defs.Entities[0].Id);
            var rows = control.RetrieveMultiple(values);
            if (rows.MoreRecords || rows.Entities.Count != 1 ||
                rows.Entities[0].GetAttributeValue<OptionSetValue>("statecode")?.Value != 0)
                throw new OperationError("FLOW_CONFIG_INVALID");
            var value = rows.Entities[0].GetAttributeValue<string>("value");
            var prefix = "v1|" + ctx.OrganizationId.ToString("D") + "|";
            if (value == prefix + "disabled") return null;
            if (value == prefix + "enrolled") return new FlowRuntime(ctx, false);
            var parts = (value ?? "").Split('|');
            var adminObjectId = Guid.Empty;
            var dedicated = parts.Length == 4 && parts[0] == "v2";
            var admin = parts.Length == 6 && parts[0] == "v3" && parts[4] == "trusted-admin" &&
                Guid.TryParseExact(parts[5], "D", out adminObjectId) && adminObjectId != Guid.Empty;
            if ((!dedicated && !admin) || parts[1] != ctx.OrganizationId.ToString("D") ||
                (parts[2] != "booking" && parts[2] != "enrolled") ||
                !Guid.TryParseExact(parts[3], "D", out var writer) || writer == Guid.Empty)
                throw new OperationError("FLOW_CONFIG_INVALID");
            return new FlowRuntime(ctx, parts[2] == "booking", writer, adminObjectId);
        }

        internal static IManualReservationBoundary? Manual(IOrganizationService control, IPluginExecutionContext ctx)
        {
            var binding = Read(control, ctx);
            return binding == null ? null : new DataverseManualReservationBoundary(binding.Settings(), binding);
        }

        internal static FlowBooking Bind(IOrganizationService control, IOrganizationService caller,
            IPluginExecutionContext ctx, BookingIntentRequest input, Guid ta, Guid? room, string command)
        {
            var binding = Read(control, ctx) ?? throw new OperationError("FLOW_BOOKING_DISABLED");
            if (ctx.MessageName != "os_sr_flowbook" || (!binding.dispatch && command == "Claim") ||
                (command != "Claim" && command != "Complete" && command != "Observe" && command != "Uncertain") ||
                ta == Guid.Empty || room == Guid.Empty || room.HasValue != (input.Mode == BookingMode.Offline) ||
                input.OperationId == Guid.Empty || input.CandidateId == Guid.Empty ||
                input.StartUtc.Kind != DateTimeKind.Utc || input.EndUtc.Kind != DateTimeKind.Utc ||
                input.StartUtc >= input.EndUtc || input.EndUtc - input.StartUtc > TimeSpan.FromHours(8))
                throw new OperationError("FLOW_BOOKING_DISABLED");
            var settings = binding.Settings();
            var policy = NormalBusinessAuthorization.ReadPolicy(control);
            // The approved BSO 1 occupies the second Normal policy slot in this deployment.
            // Require both protected pins. A role name, actor order or the invoker alone is insufficient.
            var admin = binding.adminObjectId != Guid.Empty;
            if (binding.writer == Guid.Empty || binding.writer == policy.FirstActor ||
                (binding.writer == policy.SecondActor) != admin ||
                binding.writer == policy.AvailabilityProvider.ResultWriterUserId)
                throw new OperationError("FLOW_WRITER_REJECTED");
            var user = control.Retrieve("systemuser", binding.writer,
                new ColumnSet("isdisabled", "accessmode", "azureactivedirectoryobjectid"));
            if (user.Id != binding.writer || user.GetAttributeValue<bool?>("isdisabled") != false ||
                (admin && (user.GetAttributeValue<OptionSetValue>("accessmode")?.Value != 0 ||
                    user.GetAttributeValue<Guid>("azureactivedirectoryobjectid") != binding.adminObjectId)))
                throw new OperationError("FLOW_WRITER_REJECTED");
            var authority = new CallerProof(binding, control, caller, input, ta, room, command,
                (Guid)ctx.InputParameters["EvidenceId"]);
            return new FlowBooking(authority, new BookingPersistenceSettings {
                Enabled = true, SchemaApproved = true, ApiIdentityBound = true,
                AuthorizedIntegrationWriterId = binding.actor, OnlineModeValue = settings.OnlineModeValue,
                OfflineModeValue = settings.OfflineModeValue, StateValues = new Dictionary<BookingPersistenceState,int> {
                    [BookingPersistenceState.Requested] = settings.RequestedStateValue,
                    [BookingPersistenceState.ProviderAttemptStarted] = settings.ProviderAttemptStartedStateValue,
                    [BookingPersistenceState.ExternalCreated] = settings.ExternalCreatedStateValue,
                    [BookingPersistenceState.Confirmed] = settings.ConfirmedStateValue,
                    [BookingPersistenceState.Failed] = settings.FailedStateValue,
                    [BookingPersistenceState.Indeterminate] = settings.IndeterminateStateValue,
                    [BookingPersistenceState.ReconciliationRequired] = settings.ReconciliationRequiredStateValue
                }
            }, settings);
        }

        // Proposed local Choice integers are a versioned contract. Read back before enrollment.
        internal ReservationStoreSettings Settings() => new ReservationStoreSettings {
            Enabled = true, SchemaApproved = true, LockSchemaApproved = true, AuthorizedWriterId = actor,
            Round1OptionValue = ActionRequest.Round1, ProposedScheduleStatusValue = ActionRequest.ScheduleProposed,
            ActiveScheduleStatusValue = ActionRequest.ScheduleActive, CancelledScheduleStatusValue = ActionRequest.ScheduleCancelled,
            WithdrawnScheduleStatusValue = 100000003, OnlineModeValue = 100064000, OfflineModeValue = 100064001,
            RequestedStateValue = 100064010, ProviderAttemptStartedStateValue = 100064011,
            ExternalCreatedStateValue = 100064012, ConfirmedStateValue = 100064013, FailedStateValue = 100064014,
            IndeterminateStateValue = 100064015, ReconciliationRequiredStateValue = 100064016,
            MaximumIntervalMinutes = 480
        };

        // Do not use the persistence service to resolve user-visible references, even on
        // the post-fence re-read. An inaccessible Candidate or Career must fail closed.
        private sealed class CallerProof : IFlowBookingAuthority
        {
            private readonly FlowRuntime binding;
            private readonly IOrganizationService reader;
            private readonly Guid ta, candidate;
            private readonly Guid? room;
            private readonly Dictionary<string, object> proof;
            private readonly bool claiming;
            private BookingReferenceVersions versions = new BookingReferenceVersions();

            internal CallerProof(FlowRuntime binding, IOrganizationService control, IOrganizationService reader, BookingIntentRequest input,
                Guid ta, Guid? room, string command, Guid id)
            {
                claiming = command == "Claim";
                this.binding = binding;
                this.reader = reader;
                this.ta = ta;
                this.room = room;
                candidate = input.CandidateId;
                var row = control.Retrieve("os_sr_bkev", id, new ColumnSet("createdby","modifiedby",
                    "createdon","createdonbehalfby","modifiedonbehalfby","versionnumber","os_sr_bkev_data"));
                bool Writer(string field) => row.GetAttributeValue<EntityReference>(field) is EntityReference who &&
                    who.LogicalName == "systemuser" && who.Id == binding.writer;
                var now = DateTime.UtcNow;
                var created = row.GetAttributeValue<DateTime>("createdon");
                if (id == Guid.Empty || row.Id != id || string.IsNullOrEmpty(row.RowVersion) ||
                    !Writer("createdby") || !Writer("modifiedby") || row.Contains("createdonbehalfby") ||
                    row.Contains("modifiedonbehalfby") || created < now.AddMinutes(-5) || created > now)
                    throw new OperationError("FLOW_WRITER_REJECTED");
                var payload = row.GetAttributeValue<string>("os_sr_bkev_data");
                if (string.IsNullOrEmpty(payload) || payload.Length > 8192)
                    throw new OperationError("FLOW_PROOF_MISSING");
                var json = new System.Runtime.Serialization.Json.DataContractJsonSerializer(
                    typeof(Dictionary<string, object>), new System.Runtime.Serialization.Json.DataContractJsonSerializerSettings {
                        UseSimpleDictionaryFormat = true, MaxItemsInObjectGraph = 128 });
                using (var buffer = new System.IO.MemoryStream(System.Text.Encoding.UTF8.GetBytes(payload)))
                    proof = json.ReadObject(buffer) as Dictionary<string, object>
                        ?? throw new OperationError("FLOW_PROOF_INVALID");
                var at = Get<DateTime>("CheckedUtc");
                if (Get<string>("Command") != command || at < now.AddMinutes(-5) || at > now ||
                    at > created.AddSeconds(1) || Get<Guid>("ActorId") != binding.actor ||
                    Get<Guid>("OrganizationId") != binding.org || Get<Guid>("OperationId") != input.OperationId ||
                    Get<Guid>("CandidateId") != candidate || Get<Guid>("TaId") != ta ||
                    Get<Guid>("RoomId") != room.GetValueOrDefault() || Get<DateTime>("StartUtc") != input.StartUtc ||
                    Get<DateTime>("EndUtc") != input.EndUtc || Get<Guid>("CareerId") == Guid.Empty ||
                    Get<int>("Matches") != (claiming || command == "Uncertain" ? 0 : 1))
                    throw new OperationError("FLOW_PROOF_INVALID");
                // CAS and erase inside the same transaction. Any later rejection rolls this back.
                control.Execute(new UpdateRequest {
                    Target = new Entity("os_sr_bkev", id) { RowVersion = row.RowVersion, ["os_sr_bkev_data"] = null },
                    ConcurrencyBehavior = ConcurrencyBehavior.IfRowVersionMatches
                });
            }

            private T Get<T>(string key)
            {
                if (proof.TryGetValue(key, out var value))
                {
                    if (value is T typed) return typed;
                    if (value is string text)
                    {
                        if (typeof(T) == typeof(Guid) && Guid.TryParseExact(text, "D", out var id))
                            return (T)(object)id;
                        if (typeof(T) == typeof(DateTime) && text.EndsWith("Z", StringComparison.Ordinal) &&
                            DateTime.TryParseExact(text, new[] { "yyyy-MM-dd'T'HH:mm:ss'Z'", "yyyy-MM-dd'T'HH:mm:ss.FFFFFFF'Z'" },
                                System.Globalization.CultureInfo.InvariantCulture,
                                System.Globalization.DateTimeStyles.AssumeUniversal | System.Globalization.DateTimeStyles.AdjustToUniversal,
                                out var utc)) return (T)(object)utc;
                    }
                }
                throw new OperationError("FLOW_PROOF_MISSING");
            }

            public void RequireReady(IPluginExecutionContext ctx) => binding.RequireReady(ctx);

            public BookingContext Resolve(IOrganizationService service, Guid candidateId, BookingMode mode)
            {
                if (candidate != candidateId || (mode == BookingMode.Offline) != room.HasValue)
                    throw new OperationError("FLOW_REFERENCE_CHANGED");
                Entity Active(string table, Guid id, params string[] columns)
                {
                    var set = new ColumnSet(columns);
                    set.AddColumns("statecode", "versionnumber");
                    var row = reader.Retrieve(table, id, set);
                    if (row.Id != id || row.LogicalName != table || string.IsNullOrEmpty(row.RowVersion) ||
                        row.GetAttributeValue<OptionSetValue>("statecode")?.Value != 0)
                        throw new OperationError("FLOW_REFERENCE_CHANGED");
                    return row;
                }
                var c = Active("os_sr_cand", candidate, "os_sr_cand_eml", "os_sr_cand_cvurl", "os_sr_cand_lgcar");
                var t = Active("os_sr_ta", ta, "os_sr_ta_eml");
                var r = room.HasValue ? Active("os_sr_loc", room.Value, "os_sr_loc_rmeml") : null;
                var link = c.GetAttributeValue<EntityReference>("os_sr_cand_lgcar");
                if (link?.LogicalName != "os_sr_lgcar" || link.Id != Get<Guid>("CareerId"))
                    throw new OperationError("FLOW_CAREER_REQUIRED");
                var career = Active("os_sr_lgcar", link.Id, "os_sr_lgcar_ctry", "os_sr_lgcar_extid",
                    "os_sr_lgcar_ttl", "os_sr_lgcar_url");
                if (career.GetAttributeValue<string>("os_sr_lgcar_ctry") != "VN" ||
                    string.IsNullOrWhiteSpace(career.GetAttributeValue<string>("os_sr_lgcar_ttl")) ||
                    !System.Text.RegularExpressions.Regex.IsMatch(career.GetAttributeValue<string>("os_sr_lgcar_extid") ?? "",
                        @"\A[0-9]{1,100}\z") ||
                    !Uri.TryCreate(career.GetAttributeValue<string>("os_sr_lgcar_url"), UriKind.Absolute, out var source) ||
                    source.Scheme != Uri.UriSchemeHttps || source.Host != "www.lego.com" || !source.IsDefaultPort ||
                    source.UserInfo.Length != 0 || !System.Text.RegularExpressions.Regex.IsMatch(source.AbsolutePath,
                        @"\A/[a-z]{2}-[a-z]{2}/careers/job/[a-zA-Z0-9-]+/?\z"))
                    throw new OperationError("FLOW_CAREER_REQUIRED");
                if (claiming && (Get<string>("CandidateVersion") != c.RowVersion ||
                    Get<string>("TaVersion") != t.RowVersion || Get<string>("CareerVersion") != career.RowVersion ||
                    (r != null && Get<string>("RoomVersion") != r.RowVersion)))
                    throw new OperationError("FLOW_PROOF_STALE");
                var cv = c.GetAttributeValue<string>("os_sr_cand_cvurl");
                versions = new BookingReferenceVersions {
                    CvContract = "candidate-url-v1", CvUrl = cv, CareerId = career.Id, CareerVersion = career.RowVersion,
                    TaId = ta, TaVersion = t.RowVersion, RoomId = room, RoomVersion = r?.RowVersion
                };
                return new BookingContext {
                    CandidateId = candidate, CandidateEmail = c.GetAttributeValue<string>("os_sr_cand_eml"),
                    CvUrl = cv, ScopeId = null, CareerId = career.Id, CareerActive = true,
                    TaId = ta, TaActive = true, TaEmail = t.GetAttributeValue<string>("os_sr_ta_eml"),
                    RoomId = room, RoomActive = r != null, RoomEmail = r?.GetAttributeValue<string>("os_sr_loc_rmeml") ?? ""
                };
            }

            public FlowEvidence Verify(IOrganizationService caller, Guid actor, BookingIntentRequest selection,
                BookingContext references, string? eventHint)
            {
                var online = !room.HasValue;
                if (online)
                {
                    var request = new RetrieveAttributeRequest { EntityLogicalName = "os_sr_intv",
                        LogicalName = "os_sr_intv_loc", RetrieveAsIfPublished = false };
                    var location = ((RetrieveAttributeResponse)reader.Execute(request)).AttributeMetadata as LookupAttributeMetadata;
                    if (location?.RequiredLevel?.Value != AttributeRequiredLevel.None ||
                        location.Targets?.Length != 1 || location.Targets[0] != "os_sr_loc")
                        throw new OperationError("ONLINE_LOCATION_BLOCKED");
                }
                var organizer = Get<string>("Organizer");
                var user = reader.Retrieve("systemuser", actor, new ColumnSet("internalemailaddress","isdisabled","azureactivedirectoryobjectid"));
                var addresses = new HashSet<string>(StringComparer.OrdinalIgnoreCase) {
                    organizer, references.CandidateEmail, references.TaEmail
                };
                if (room.HasValue) addresses.Add(references.RoomEmail);
                var principal = user.GetAttributeValue<Guid>("azureactivedirectoryobjectid");
                if (principal == Guid.Empty || Get<Guid>("OrganizerObjectId") != principal ||
                    addresses.Count != (room.HasValue ? 4 : 3) ||
                    actor != binding.actor || user.Id != actor || user.GetAttributeValue<bool?>("isdisabled") != false ||
                    !string.Equals(user.GetAttributeValue<string>("internalemailaddress"), organizer, StringComparison.OrdinalIgnoreCase) ||
                    Get<string>("CandidateVersion") != selection.ExpectedCandidateRowVersion ||
                    Get<string>("TaVersion") != versions.TaVersion || Get<string>("CareerVersion") != versions.CareerVersion ||
                    (room.HasValue && Get<string>("RoomVersion") != versions.RoomVersion))
                    throw new OperationError("FLOW_PROOF_STALE");
                var count = Get<int>("Matches");
                if (count == 1 && (eventHint != Get<string>("EventId") || !Get<bool>("IsOrganizer") ||
                    online != Get<bool>("Online")))
                    throw new OperationError("FLOW_EVENT_INVALID");
                if (count != 0 && count != 1) throw new OperationError("FLOW_PROOF_AMBIGUOUS");
                return new FlowEvidence {
                    OrganizerActor = actor, Organizer = organizer, LinkedVietnamCareer = true, OnlineLocationVerified = online,
                    CheckedUtc = Get<DateTime>("CheckedUtc"), Versions = versions,
                    TaFree = Get<bool>("TaFree"), RoomFree = !online && Get<bool>("RoomFree"),
                    Match = count == 0 ? null : new CalendarMatch {
                        Id = Get<string>("EventId"), Matches = count, Transaction = Get<Guid>("Transaction"),
                        StartUtc = Get<DateTime>("EventStartUtc"), EndUtc = Get<DateTime>("EventEndUtc"),
                        Cancelled = Get<bool>("Cancelled"), Organizer = Get<string>("EventOrganizer"),
                        Candidate = Get<string>("RequiredCandidate"), Ta = Get<string>("RequiredTa"),
                        Resource = online ? null : Get<string>("Resource"), AttendeeCount = Get<int>("AttendeeCount"),
                        Teams = Get<bool>("Teams"), RoomAccepted = !online && Get<bool>("RoomAccepted")
                    }
                };
            }
        }
    }
}
#endif
