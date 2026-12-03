using System.Text.Json;

namespace System.Web.Script.Serialization;

public sealed class JavaScriptSerializer
{
    public int MaxJsonLength { get; set; } = 2_097_152;
    public int RecursionLimit { get; set; } = 100;

    public object? DeserializeObject(string input)
    {
        if (input.Length > MaxJsonLength)
            throw new ArgumentException("Invalid JSON.");

        try
        {
            using var document = JsonDocument.Parse(input,
                new JsonDocumentOptions { MaxDepth = RecursionLimit });
            _ = document.RootElement;
            return null;
        }
        catch (JsonException error)
        {
            throw new ArgumentException("Invalid JSON.", error);
        }
    }
}
