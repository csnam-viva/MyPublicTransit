namespace MyPublicTransit.Relay.Parsing;

/// <summary>
/// 사용자가 적은 역 이름을 서울 실시간 지하철 API의 역 이름으로 맞춥니다.
/// API는 역 이름이 조금만 달라도 "데이터 없음"(INFO-200)을 돌려주므로,
/// 흔히 줄여 부르는 이름을 공식 이름으로 바꿉니다. 예: 가산디지털 → 가산디지털단지
/// </summary>
public static class StationNames
{
    private static readonly Dictionary<string, string> Aliases = new()
    {
        ["가산디지털"] = "가산디지털단지",
        ["가디"] = "가산디지털단지",
        ["구로디지털"] = "구로디지털단지",
        ["구디"] = "구로디지털단지",
        ["디엠씨"] = "디지털미디어시티",
        ["DMC"] = "디지털미디어시티",
        ["동대문운동장"] = "동대문역사문화공원",
        ["동역사"] = "동대문역사문화공원",
        ["서울역"] = "서울",
    };

    public static string Normalize(string? input)
    {
        var s = (input ?? "").Trim().Replace(" ", "");
        if (Aliases.TryGetValue(s, out var a)) return a;
        // "강남역" → "강남" (단, "서울역"은 위에서 처리)
        if (s.Length > 2 && s.EndsWith('역')) s = s[..^1];
        return Aliases.TryGetValue(s, out var b) ? b : s;
    }
}
