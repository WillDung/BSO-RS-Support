using System.IO.Compression;
using System.Reflection;
using System.Runtime.Serialization;
using System.Security.Cryptography;
using System.Text.Json;
using Microsoft.Xrm.Sdk;
using Microsoft.Xrm.Sdk.Messages;
using Microsoft.Xrm.Sdk.Metadata;

// Offline validation only. No organization service or dispatch path.
using var doc = JsonDocument.Parse(File.ReadAllBytes(args[0]));
var schema = doc.RootElement;
bool flow = args.Length == 4 && args[3] == "--flow";
var requests = new List<OrganizationRequest>();
string Name(JsonElement item) => item.GetProperty("logicalName").GetString();
Label Caption(string text) => new(text, 1033);
var tables = schema.GetProperty("tables").EnumerateArray().ToArray();
var links = schema.GetProperty("relationships").EnumerateArray().ToDictionary(x => x.GetProperty("lookup").GetString());
if (flow)
{
    var additions = schema.GetProperty("additions").EnumerateArray().ToArray();
    if (tables.Sum(t => t.GetProperty("columns").GetArrayLength()) != 37 ||
        tables.Sum(t => t.GetProperty("keys").GetArrayLength()) != 3 ||
        !additions.Select(Name).SequenceEqual(new[] {"os_sr_bkev","os_sr_lgcar","os_sr_cand"}))
        throw new Exception("Unexpected Booking delta");
    tables = tables.Concat(additions).ToArray();
    links.Add("os_sr_cand_lgcar", schema.GetProperty("careerRelationship"));
}
var seen = new HashSet<string>();
int fields = 0, keys = 0;
foreach (var table in tables)
{
    var name = Name(table);
    foreach (var column in table.GetProperty("columns").EnumerateArray())
    {
        fields++;
        var field = Name(column);
        if (!seen.Add(field) || !field.StartsWith(name + "_")) throw new Exception(field);
        var type = column.GetProperty("type").GetString();
        AttributeMetadata attribute = type switch
        {
            "Choice" => new PicklistAttributeMetadata { OptionSet = new OptionSetMetadata
                { IsGlobal = false, OptionSetType = OptionSetType.Picklist } },
            "Memo" when flow => new MemoAttributeMetadata { MaxLength = column.GetProperty("maxLength").GetInt32(),
                IsAuditEnabled = new BooleanManagedProperty(false) },
            "Url" when flow => new StringAttributeMetadata { Format = StringFormat.Url,
                MaxLength = column.GetProperty("maxLength").GetInt32() },
            "Email" when flow => new StringAttributeMetadata { Format = StringFormat.Email,
                MaxLength = column.GetProperty("maxLength").GetInt32() },
            "String" => new StringAttributeMetadata { MaxLength = column.GetProperty("maxLength").GetInt32() },
            "DateTime" => new DateTimeAttributeMetadata
                { DateTimeBehavior = DateTimeBehavior.UserLocal, Format = Microsoft.Xrm.Sdk.Metadata.DateTimeFormat.DateAndTime },
            "WholeNumber" => new IntegerAttributeMetadata(),
            "BigInt" => new BigIntAttributeMetadata(),
            "Boolean" => new BooleanAttributeMetadata
                { OptionSet = new BooleanOptionSetMetadata(new OptionMetadata(Caption("Yes"), 1),
                    new OptionMetadata(Caption("No"), 0)) },
            _ when links.ContainsKey(field) => new LookupAttributeMetadata(),
            _ => throw new Exception(field)
        };
        attribute.SchemaName = field;
        attribute.DisplayName = Caption(field);
        attribute.RequiredLevel = new AttributeRequiredLevelManagedProperty(column.GetProperty("required").GetBoolean()
            ? AttributeRequiredLevel.ApplicationRequired : AttributeRequiredLevel.None);
        if (attribute is PicklistAttributeMetadata pick)
            foreach (var option in column.GetProperty("proposedLocalOptions").EnumerateObject())
                pick.OptionSet.Options.Add(new OptionMetadata(Caption(option.Name), option.Value.GetInt32()));
        if (attribute is LookupAttributeMetadata lookup)
        {
            var link = links[field];
            var target = link.GetProperty("to").GetString();
            if (type != $"Lookup({target})" || link.GetProperty("from").GetString() != name)
                throw new Exception(field);
            requests.Add(new CreateOneToManyRequest { Lookup = lookup, OneToManyRelationship =
                new OneToManyRelationshipMetadata { SchemaName = link.GetProperty("schemaName").GetString(),
                    ReferencingEntity = name, ReferencedEntity = target,
                    CascadeConfiguration = new CascadeConfiguration { Delete = CascadeType.Restrict,
                        Assign = CascadeType.NoCascade, Share = CascadeType.NoCascade, Unshare = CascadeType.NoCascade,
                        Reparent = CascadeType.NoCascade, Merge = CascadeType.NoCascade } } });
        }
        else if (field == name + "_nm" || (flow && field == "os_sr_lgcar_ttl"))
        {
            requests.Add(new CreateEntityRequest { PrimaryAttribute = (StringAttributeMetadata)attribute,
                HasActivities = false, HasNotes = false, Entity = new EntityMetadata { SchemaName = name,
                    DisplayName = Caption(table.GetProperty("displayName").GetString()),
                    DisplayCollectionName = Caption(table.GetProperty("displayName").GetString() + "s"),
                    OwnershipType = OwnershipTypes.OrganizationOwned,
                    IsAuditEnabled = new BooleanManagedProperty(true) } });
        }
        else requests.Add(new CreateAttributeRequest { EntityName = name, Attribute = attribute });
    }
    foreach (var key in table.GetProperty("keys").EnumerateArray())
    {
        keys++;
        requests.Add(new CreateEntityKeyRequest { EntityName = name, EntityKey = new EntityKeyMetadata
            { SchemaName = Name(key), DisplayName = Caption(Name(key)),
                KeyAttributes = key.GetProperty("columns").EnumerateArray().Select(x => x.GetString()).ToArray() } });
    }
}
if ((fields, keys, links.Count, requests.OfType<CreateEntityRequest>().Count()) !=
        (flow ? (44, 4, 7, 4) : (68, 6, 10, 5)) ||
    schema.GetProperty("deployable").GetBoolean() || schema.GetProperty("activation").GetBoolean())
    throw new Exception("Unexpected schema scope");
if (flow)
{
    foreach (var fence in schema.GetProperty("referenceFences").EnumerateArray())
    {
        string table = fence.GetProperty("table").GetString();
        string column = fence.GetProperty("column").GetString();
        if (column != table + "_bkfenc" || !seen.Add(column)) throw new Exception("Fence mismatch");
        requests.Add(new CreateAttributeRequest { EntityName = table, Attribute = new StringAttributeMetadata {
            SchemaName = column, DisplayName = Caption(column), MaxLength = 36,
            RequiredLevel = new AttributeRequiredLevelManagedProperty(AttributeRequiredLevel.None) } });
    }
    if (seen.Count != 48) throw new Exception("Missing fence");
    // Bind only to retrieved target metadata after approval. Never fabricate metadata or plug-in IDs.
    var api = schema.GetProperty("action");
    string name = api.GetProperty("uniqueName").GetString();
    var action = new Entity("customapi") {
        ["uniquename"]=name, ["name"]=name, ["displayname"]=name,
        ["bindingtype"]=new OptionSetValue(0), ["allowedcustomprocessingsteptype"]=new OptionSetValue(0),
        ["isfunction"]=false, ["isprivate"]=false
    };
    requests.Add(new CreateRequest { Target = action });
    var optional = api.GetProperty("optional").EnumerateArray().Select(x=>x.GetString()).ToArray();
    foreach (var input in new[]{true,false})
        foreach(var field in api.GetProperty(input?"inputs":"outputs").EnumerateObject())
        {
            var child = new Entity(input?"customapirequestparameter":"customapiresponseproperty") {
                ["uniquename"]=field.Name, ["name"]=name+"."+field.Name, ["displayname"]=field.Name,
                ["type"]=new OptionSetValue(field.Value.GetString() switch {
                    "DateTime"=>1, "String"=>10, "Guid"=>12, _=>throw new Exception(field.Name) })
            };
            if(input) child["isoptional"]=optional.Contains(field.Name);
            requests.Add(new CreateRequest { Target=child });
        }
}
var index = 0;
foreach (var request in requests)
{
    request["SolutionUniqueName"] = schema.GetProperty("solution").GetString();
    using var buffer = new MemoryStream();
    var serializer = new DataContractSerializer(request.GetType());
    serializer.WriteObject(buffer, request);
    if (flow)
    {
        buffer.Position = 0;
        var check = (OrganizationRequest)serializer.ReadObject(buffer);
        if (check.RequestName != request.RequestName) throw new Exception("SDK round trip");
        File.WriteAllBytes(Path.Combine(args[1],$"{++index:D2}-{request.GetType().Name}.xml"),buffer.ToArray());
    }
}
Console.WriteLine($"PASS: {requests.Count} offline SDK metadata requests serialized. No server validation.");
foreach (var registration in schema.GetProperty("registrations").EnumerateArray())
{
    if (flow && (registration.GetProperty("message").GetString() != "os_sr_flowbook" ||
        schema.GetProperty("registrations").GetArrayLength() != 1)) throw new Exception("Unexpected action");
    var api = registration.GetProperty("message").GetString() == "os_sr_bkapi";
    var name = api ? "os_sr_avqg" : "os_sr_cact";
    var version = flow ? "1.0.24" : api ? "1.0.5" : "1.0.21";
    var file = Path.Combine(args[1], $"{name}_pkg.{version}.nupkg");
    using var zip = ZipFile.OpenRead(file);
    var entry = zip.Entries.Single(x => x.FullName.EndsWith(".dll"));
    if (entry.FullName != $"lib/net462/{name}.dll") throw new Exception("Layout");
    using var stream = entry.Open();
    using var bytes = new MemoryStream();
    stream.CopyTo(bytes);
    var image = bytes.ToArray();
    if (!image.SequenceEqual(File.ReadAllBytes(Path.Combine(args[1], name + ".dll")))) throw new Exception("DLL mismatch");
    var assembly = Assembly.Load(image);
    var product = assembly.GetCustomAttribute<AssemblyInformationalVersionAttribute>().InformationalVersion;
    if (assembly.GetName().Version.ToString() != version + ".0" || product != version + "+" + args[2])
        throw new Exception("Unexpected version " + product);
    var plugin = assembly.GetType(registration.GetProperty("handler").GetString(), true);
    var types = assembly.GetExportedTypes().Where(t => typeof(IPlugin).IsAssignableFrom(t)).Select(t => t.Name).Order().ToArray();
    string[] expected = flow ?
        ["ApplyCandidateAction","FlowBookingPlugin","ProtectCandidateCore","SyntheticIsolationGuard","SyntheticIsolationReadGuard"] :
        api ? ["CandidateBookingApiPlugin","CompleteAvailabilityQuery","ProtectAvailabilityQuery"] :
        ["ApplyCandidateAction","CandidateBookingCommandPlugin","ProtectCandidateCore","SyntheticIsolationGuard","SyntheticIsolationReadGuard"];
    if (!types.SequenceEqual(expected)) throw new Exception(string.Join(",", types));
    try { ((IPlugin)Activator.CreateInstance(plugin)).Execute(null); throw new Exception("Unexpected activation"); }
    catch (InvalidPluginExecutionException error) when (error.Message == (flow ? "FLOW_BOOKING_DISABLED" : api ? "BOOKING_API_DISABLED" : "BOOKING_COMMAND_DISABLED")) { }
    Console.WriteLine($"PASS: {name} {product} exact DLL, {types.Length} plugin types, disabled public booking entry");
}
