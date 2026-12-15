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
        else if (field == name + "_nm")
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
        (flow ? (37, 3, 6, 2) : (68, 6, 10, 5)) ||
    schema.GetProperty("deployable").GetBoolean() || schema.GetProperty("activation").GetBoolean())
    throw new Exception("Unexpected schema scope");
foreach (var request in requests)
{
    request["SolutionUniqueName"] = schema.GetProperty("solution").GetString();
    using var buffer = new MemoryStream();
    new DataContractSerializer(request.GetType()).WriteObject(buffer, request);
}
Console.WriteLine($"PASS: {requests.Count} offline SDK metadata requests serialized. No server validation.");
foreach (var registration in schema.GetProperty("registrations").EnumerateArray())
{
    if (flow && (registration.GetProperty("message").GetString() != "os_sr_flowbook" ||
        schema.GetProperty("registrations").GetArrayLength() != 1)) throw new Exception("Unexpected action");
    var api = registration.GetProperty("message").GetString() == "os_sr_bkapi";
    var name = api ? "os_sr_avqg" : "os_sr_cact";
    var version = flow ? "1.0.23" : api ? "1.0.5" : "1.0.21";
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
