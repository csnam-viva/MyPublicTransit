using System.Text.Json;

namespace MyPublicTransit.Relay.Parsing;

/// <summary>공공 API는 같은 항목을 문자열로도 숫자로도 보내므로 둘 다 받아 줍니다.</summary>
internal static class JsonExt
{
    public static string? Str(this JsonElement e, string name)
    {
        if (e.ValueKind != JsonValueKind.Object || !e.TryGetProperty(name, out var v)) return null;
        return v.ValueKind switch
        {
            JsonValueKind.String => v.GetString(),
            JsonValueKind.Number => v.GetRawText(),
            JsonValueKind.True => "1",
            JsonValueKind.False => "0",
            _ => null,
        };
    }

    public static int? Int(this JsonElement e, string name) =>
        int.TryParse(e.Str(name), out var n) ? n : null;

    public static JsonElement? Obj(this JsonElement e, string name) =>
        e.ValueKind == JsonValueKind.Object && e.TryGetProperty(name, out var v) && v.ValueKind != JsonValueKind.Null ? v : null;

    /// <summary>목록이 1건이면 배열 대신 객체 하나로 오는 API가 있어 둘 다 배열처럼 다룹니다.</summary>
    public static IEnumerable<JsonElement> Items(this JsonElement? e)
    {
        if (e is not { } v) yield break;
        if (v.ValueKind == JsonValueKind.Array)
        {
            foreach (var item in v.EnumerateArray()) yield return item;
        }
        else if (v.ValueKind == JsonValueKind.Object)
        {
            yield return v;
        }
    }
}
