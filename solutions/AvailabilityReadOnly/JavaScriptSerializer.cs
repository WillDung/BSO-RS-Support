using System.Text.Json;

namespace System.Web.Script.Serialization;

// Compatibility for the existing .NET Framework parsers; this is not a connector.
internal sealed class JavaScriptSerializer
{
    public int MaxJsonLength { get; set; } = int.MaxValue;
    public int RecursionLimit { get; set; } = 100;

    public object? DeserializeObject(string json)
    {
        if (json.Length > MaxJsonLength) throw new ArgumentException("JSON_LIMIT_EXCEEDED");
        try
        {
            using var document = JsonDocument.Parse(json, new JsonDocumentOptions { MaxDepth = RecursionLimit });
            return Convert(document.RootElement);
        }
        catch (JsonException error)
        {
            throw new ArgumentException("INVALID_JSON", error);
        }
    }

    private static object? Convert(JsonElement element) => element.ValueKind switch
    {
        JsonValueKind.Object => element.EnumerateObject().ToDictionary(
            property => property.Name, property => Convert(property.Value), StringComparer.Ordinal),
        JsonValueKind.Array => element.EnumerateArray().Select(Convert).ToArray(),
        JsonValueKind.String => element.GetString(),
        JsonValueKind.Number => element.GetDouble(),
        JsonValueKind.True => true,
        JsonValueKind.False => false,
        _ => null
    };
}
