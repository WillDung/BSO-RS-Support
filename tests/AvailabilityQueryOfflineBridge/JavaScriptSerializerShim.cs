using System.Text.Json;

namespace System.Web.Script.Serialization;

public sealed class JavaScriptSerializer
{
    public int MaxJsonLength { get; set; } = int.MaxValue;
    public int RecursionLimit { get; set; } = 100;

    public object? DeserializeObject(string json)
    {
        if (json.Length > MaxJsonLength) throw new ArgumentException("JSON_LIMIT_EXCEEDED");
        using var document = JsonDocument.Parse(json, new JsonDocumentOptions
        {
            MaxDepth = RecursionLimit
        });
        return Convert(document.RootElement);
    }

    public string Serialize(object? value)
    {
        var json = JsonSerializer.Serialize(value);
        if (json.Length > MaxJsonLength) throw new ArgumentException("JSON_LIMIT_EXCEEDED");
        return json;
    }

    private static object? Convert(JsonElement element)
    {
        switch (element.ValueKind)
        {
            case JsonValueKind.Object:
                return element.EnumerateObject().ToDictionary(
                    property => property.Name,
                    property => Convert(property.Value),
                    StringComparer.Ordinal);
            case JsonValueKind.Array:
                return element.EnumerateArray().Select(Convert).ToArray();
            case JsonValueKind.String:
                return element.GetString();
            case JsonValueKind.Number:
                if (element.TryGetInt32(out var integer)) return integer;
                if (element.TryGetInt64(out var longInteger)) return longInteger;
                return element.GetDouble();
            case JsonValueKind.True:
                return true;
            case JsonValueKind.False:
                return false;
            default:
                return null;
        }
    }
}
