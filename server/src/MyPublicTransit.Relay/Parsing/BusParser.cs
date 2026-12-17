using System.Text.Json;
using System.Text.RegularExpressions;
using MyPublicTransit.Relay.Models;

namespace MyPublicTransit.Relay.Parsing;

/// <summary>
/// 서울 버스(ws.bus.go.kr stationinfo/getStationByUid)와
/// 경기 버스(busarrivalservice v2 getBusArrivalListv2) 응답을 같은 모양으로 정리합니다.
/// 항목 이름은 공개 명세와 사용 예 기준이며, 인증키를 받은 뒤 실제 응답으로 확인해야 합니다.
/// </summary>
public static partial class BusParser
{
    // "3분12초후[2번째 전]", "5분후[3번째 전]", "곧 도착", "운행종료", "출발대기"
    [GeneratedRegex(@"(?:(?<m>\d+)분)?\s*(?:(?<s>\d+)초)?\s*후?\s*\[(?<n>\d+)번째\s*전\]")]
    private static partial Regex SeoulMessage();

    public static (string? StationName, IReadOnlyList<BusRouteArrival> Routes) ParseSeoul(string json)
    {
        using var doc = JsonDocument.Parse(json);
        var root = doc.RootElement;
        var header = root.Obj("msgHeader");
        var code = header?.Str("headerCd");
        if (code is "4") return (null, []);                 // 결과 없음
        if (code is not null and not "0")
            throw new UpstreamException("seoul-bus", $"{code} {header?.Str("headerMsg")}".Trim());

        string? stationName = null;
        var routes = new List<BusRouteArrival>();
        foreach (var r in root.Obj("msgBody")?.Obj("itemList").Items() ?? [])
        {
            stationName ??= r.Str("stNm");
            var buses = new List<BusArrivalItem>();
            for (var i = 1; i <= 2; i++)
            {
                var msg = r.Str($"arrmsg{i}") ?? "";
                if (msg.Length == 0) continue;
                var (seconds, stops) = ParseSeoulMessage(msg);
                buses.Add(new BusArrivalItem(
                    Message: msg,
                    SecondsToArrival: seconds,
                    StopsAway: stops,
                    PlateNo: NullIfEmpty(r.Str($"plainNo{i}")),
                    IsLowFloor: r.Str($"busType{i}") == "1",
                    Congestion: SeoulCongestion(r, i),
                    RemainingSeats: null,
                    IsLastBus: r.Str($"isLast{i}") == "1"));
            }
            routes.Add(new BusRouteArrival(r.Str("rtNm") ?? "", r.Str("busRouteId"), r.Str("adirection"), buses));
        }
        return (stationName, routes);
    }

    public static IReadOnlyList<BusRouteArrival> ParseGyeonggi(string json)
    {
        using var doc = JsonDocument.Parse(json);
        var resp = doc.RootElement.Obj("response") ?? doc.RootElement;
        var header = resp.Obj("msgHeader");
        var code = header?.Str("resultCode");
        if (code is "4") return [];                          // 결과 없음
        if (code is not null and not "0")
            throw new UpstreamException("gyeonggi-bus", $"{code} {header?.Str("resultMessage")}".Trim());

        var routes = new List<BusRouteArrival>();
        foreach (var r in resp.Obj("msgBody")?.Obj("busArrivalList").Items() ?? [])
        {
            var buses = new List<BusArrivalItem>();
            for (var i = 1; i <= 2; i++)
            {
                var minutes = r.Int($"predictTime{i}");
                var secs = r.Int($"predictTimeSec{i}");
                if (minutes is null && secs is null) continue;
                var stops = r.Int($"locationNo{i}");
                var seconds = secs ?? minutes * 60;
                var seats = r.Int($"remainSeatCnt{i}");
                buses.Add(new BusArrivalItem(
                    Message: stops is { } st ? $"{minutes ?? seconds / 60}분 후 [{st}번째 전]" : $"{minutes ?? seconds / 60}분 후",
                    SecondsToArrival: seconds,
                    StopsAway: stops,
                    PlateNo: NullIfEmpty(r.Str($"plateNo{i}")),
                    IsLowFloor: r.Str($"lowPlate{i}") == "1",
                    Congestion: r.Str($"crowded{i}") switch
                    {
                        "1" => "여유", "2" => "보통", "3" => "혼잡", "4" => "매우혼잡", _ => "정보없음",
                    },
                    RemainingSeats: seats is >= 0 ? seats : null,
                    IsLastBus: false));
            }
            routes.Add(new BusRouteArrival(r.Str("routeName") ?? "", r.Str("routeId"), r.Str("routeDestName"), buses));
        }
        return routes;
    }

    /// <summary>서울 getStationByPos 응답 → 가까운 정류장 목록 (가까운 순)</summary>
    public static IReadOnlyList<NearbyStop> ParseSeoulNearby(string json)
    {
        using var doc = JsonDocument.Parse(json);
        var root = doc.RootElement;
        var header = root.Obj("msgHeader");
        var code = header?.Str("headerCd");
        if (code is "4") return [];
        if (code is not null and not "0")
            throw new UpstreamException("seoul-bus", $"{code} {header?.Str("headerMsg")}".Trim());

        var list = new List<NearbyStop>();
        foreach (var r in root.Obj("msgBody")?.Obj("itemList").Items() ?? [])
        {
            var ars = r.Str("arsId");
            if (string.IsNullOrWhiteSpace(ars) || ars == "0") continue;   // 고유번호 없는 정류장(가상 정류장 등)은 뺍니다
            list.Add(new NearbyStop(
                ars,
                r.Str("stationNm") ?? "",
                int.TryParse(r.Str("dist"), out var d) ? d : null,
                double.TryParse(r.Str("gpsY"), System.Globalization.CultureInfo.InvariantCulture, out var lat) ? lat : null,
                double.TryParse(r.Str("gpsX"), System.Globalization.CultureInfo.InvariantCulture, out var lng) ? lng : null));
        }
        return list.OrderBy(x => x.DistanceMeters ?? int.MaxValue).ToList();
    }

    public static (int? Seconds, int? Stops) ParseSeoulMessage(string msg)
    {
        if (msg.Contains("곧 도착")) return (0, 0);
        var m = SeoulMessage().Match(msg);
        if (!m.Success) return (null, null);                 // 운행종료, 출발대기 등
        var min = m.Groups["m"].Success ? int.Parse(m.Groups["m"].Value) : 0;
        var sec = m.Groups["s"].Success ? int.Parse(m.Groups["s"].Value) : 0;
        return (min * 60 + sec, int.Parse(m.Groups["n"].Value));
    }

    // 혼잡도: congestion{i}가 있으면 그것을, 없으면 재차구분(rerdie_Div{i}=4)일 때 reride_Num{i}를 씁니다. (확인 필요)
    private static string SeoulCongestion(JsonElement r, int i)
    {
        var value = r.Str($"congestion{i}");
        if (string.IsNullOrEmpty(value) && r.Str($"rerdie_Div{i}") == "4") value = r.Str($"reride_Num{i}");
        return value switch
        {
            "3" => "여유", "4" => "보통", "5" => "혼잡", "6" => "매우혼잡", _ => "정보없음",
        };
    }

    private static string? NullIfEmpty(string? s) => string.IsNullOrWhiteSpace(s) ? null : s;
}
