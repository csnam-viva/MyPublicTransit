using System.Globalization;
using System.Text.Json;
using MyPublicTransit.Relay.Models;

namespace MyPublicTransit.Relay.Parsing;

/// <summary>
/// 정류장·노선 찾기 응답 정리. 서울(ws.bus.go.kr)은 msgHeader.headerCd, 경기(apis.data.go.kr)는 response.msgHeader.resultCode로
/// 결과를 알립니다. 항목 이름은 공개 명세 기준이며 키를 받은 뒤 실제 응답으로 확인해야 합니다.
/// </summary>
public static class StopParser
{
    /// <summary>서울 노선 정보 (getBusRouteList 한 줄)</summary>
    public sealed record SeoulRoute(string Id, string Name, string? Type, string? Start, string? End);

    /// <summary>노선 위 정류장 (순서대로)</summary>
    public sealed record RouteStop(BusStop Stop, int Seq, bool IsTurn);

    // ── 서울 ──

    /// <summary>getStationByPos: arsId, stationNm, gpsX(경도), gpsY(위도), dist</summary>
    public static List<BusStop> SeoulByPos(string json) =>
        SeoulItems(json).Select(r => Stop("seoul", r.Str("arsId"), r.Str("stationNm"), r.Str("arsId"),
            r.Str("gpsY"), r.Str("gpsX"), r.Int("dist"))).OfType<BusStop>().ToList();

    /// <summary>getStationByName: arsId, stNm, tmX(경도), tmY(위도)</summary>
    public static List<BusStop> SeoulByName(string json) =>
        SeoulItems(json).Select(r => Stop("seoul", r.Str("arsId"), r.Str("stNm"), r.Str("arsId"),
            r.Str("tmY"), r.Str("tmX"), null)).OfType<BusStop>().ToList();

    /// <summary>getBusRouteList: busRouteId, busRouteNm, routeType, stStationNm, edStationNm</summary>
    public static List<SeoulRoute> SeoulRoutes(string json) =>
        SeoulItems(json)
            .Select(r => new SeoulRoute(r.Str("busRouteId") ?? "", r.Str("busRouteNm") ?? "",
                SeoulRouteType(r.Str("routeType")), r.Str("stStationNm"), r.Str("edStationNm")))
            .Where(r => r.Id.Length > 0 && r.Name.Length > 0)
            .ToList();

    /// <summary>getStaionByRoute: arsId, stationNm, gpsX, gpsY, seq, direction(방면)</summary>
    public static List<RouteStop> SeoulRouteStops(string json)
    {
        var list = new List<RouteStop>();
        foreach (var r in SeoulItems(json))
        {
            var stop = Stop("seoul", r.Str("arsId"), r.Str("stationNm"), r.Str("arsId"), r.Str("gpsY"), r.Str("gpsX"), null);
            if (stop is null) continue;
            list.Add(new RouteStop(stop with { Direction = r.Str("direction") }, r.Int("seq") ?? list.Count + 1, r.Str("transYn") == "Y"));
        }
        return list.OrderBy(x => x.Seq).ToList();
    }

    private static IEnumerable<JsonElement> SeoulItems(string json)
    {
        using var doc = JsonDocument.Parse(json);
        var root = doc.RootElement;
        var header = root.Obj("msgHeader");
        var code = header?.Str("headerCd");
        if (code is "4") return [];                 // 결과 없음
        if (code is not null and not "0")
            throw new UpstreamException("seoul-bus", $"{code} {header?.Str("headerMsg")}".Trim());
        // JsonDocument를 닫기 전에 복사해 둡니다.
        return root.Obj("msgBody")?.Obj("itemList").Items().Select(e => e.Clone()).ToList() ?? [];
    }

    // 서울 노선 유형 코드 (공개 명세 기준, 확인 필요)
    private static string? SeoulRouteType(string? code) => code switch
    {
        "1" => "공항", "2" => "마을", "3" => "간선", "4" => "지선", "5" => "순환", "6" => "광역",
        "7" => "인천", "8" => "경기", "9" => "폐지", "0" => "공용", _ => null,
    };

    // ── 경기 ──

    /// <summary>getBusStationAroundListv2 / getBusStationListv2: stationId, stationName, mobileNo, x(경도), y(위도), distance, regionName</summary>
    public static List<BusStop> GyeonggiStops(string json, string listName, bool skipSeoul)
    {
        var list = new List<BusStop>();
        foreach (var r in GgItems(json, listName))
        {
            // 서울 정류장은 서울 API로 찾으므로 겹치지 않게 뺍니다 (경기 API의 정류소 ID로는 서울 도착 조회를 못 함).
            if (skipSeoul && (r.Str("regionName") ?? "").StartsWith("서울", StringComparison.Ordinal)) continue;
            var s = Stop("gyeonggi", r.Str("stationId"), r.Str("stationName"), NullIfBlank(r.Str("mobileNo")),
                r.Str("y"), r.Str("x"), r.Int("distance"));
            if (s is not null) list.Add(s);
        }
        return list;
    }

    /// <summary>getBusRouteListv2: routeId, routeName, routeTypeName, startStationName, endStationName</summary>
    public static List<SeoulRoute> GyeonggiRoutes(string json) =>
        GgItems(json, "busRouteList")
            .Select(r => new SeoulRoute(r.Str("routeId") ?? "", r.Str("routeName") ?? "", r.Str("routeTypeName"),
                r.Str("startStationName"), r.Str("endStationName")))
            .Where(r => r.Id.Length > 0 && r.Name.Length > 0)
            .ToList();

    /// <summary>getBusRouteStationListv2: stationId, stationName, mobileNo, x, y, stationSeq, turnYn</summary>
    public static List<RouteStop> GyeonggiRouteStops(string json)
    {
        var list = new List<RouteStop>();
        foreach (var r in GgItems(json, "busRouteStationList"))
        {
            var s = Stop("gyeonggi", r.Str("stationId"), r.Str("stationName"), NullIfBlank(r.Str("mobileNo")), r.Str("y"), r.Str("x"), null);
            if (s is null) continue;
            list.Add(new RouteStop(AsSeoulIfSeoulStop(s), r.Int("stationSeq") ?? list.Count + 1, r.Str("turnYn") == "Y"));
        }
        list = list.OrderBy(x => x.Seq).ToList();
        // 경기 응답에는 방면이 없어서, 회차 정류장 전까지는 "회차 정류장 방면", 그 뒤는 "종점(첫 정류장) 방면"으로 붙입니다.
        var turn = list.FindIndex(x => x.IsTurn);
        if (turn < 0 || list.Count == 0) return list;
        var toTurn = list[turn].Stop.Name;
        var toStart = list[0].Stop.Name;
        return list.Select((x, i) => x with { Stop = x.Stop with { Direction = i < turn ? toTurn : toStart } }).ToList();
    }

    /// <summary>
    /// 경기 노선이 서울 정류장에 설 때: 서울 정류소 ID(1로 시작하는 9자리)와 표지판 번호(22-009)가 오면
    /// 서울 정류장(arsId 22009)으로 바꿔 서울 도착 정보로 조회하게 합니다. (실제 응답으로 확인 필요)
    /// </summary>
    private static BusStop AsSeoulIfSeoulStop(BusStop s)
    {
        var digits = new string((s.Number ?? "").Where(char.IsAsciiDigit).ToArray());
        return s.Id.StartsWith('1') && s.Id.Length == 9 && digits.Length == 5
            ? s with { Region = "seoul", Id = digits, Number = digits }
            : s;
    }

    private static IEnumerable<JsonElement> GgItems(string json, string listName)
    {
        using var doc = JsonDocument.Parse(json);
        var resp = doc.RootElement.Obj("response") ?? doc.RootElement;
        var header = resp.Obj("msgHeader");
        var code = header?.Str("resultCode");
        if (code is "4") return [];
        if (code is not null and not "0")
            throw new UpstreamException("gyeonggi-bus", $"{code} {header?.Str("resultMessage")}".Trim());
        return resp.Obj("msgBody")?.Obj(listName).Items().Select(e => e.Clone()).ToList() ?? [];
    }

    // ── 공통 ──

    private static BusStop? Stop(string region, string? id, string? name, string? number, string? lat, string? lng, int? dist)
    {
        if (string.IsNullOrWhiteSpace(id) || id == "0" || string.IsNullOrWhiteSpace(name)) return null;  // 번호 없는 가상 정류장 등
        return new BusStop(region, id.Trim(), name.Trim(), NullIfBlank(number), Num(lat), Num(lng), dist, null);
    }

    private static double? Num(string? s) =>
        double.TryParse(s, NumberStyles.Float, CultureInfo.InvariantCulture, out var v) && v != 0 ? v : null;

    private static string? NullIfBlank(string? s) => string.IsNullOrWhiteSpace(s) ? null : s.Trim();

    /// <summary>두 위경도 사이 거리(m)</summary>
    public static int DistanceMeters(double lat1, double lng1, double lat2, double lng2)
    {
        const double r = 6371000;
        double Rad(double d) => d * Math.PI / 180;
        var dLat = Rad(lat2 - lat1);
        var dLng = Rad(lng2 - lng1);
        var a = Math.Sin(dLat / 2) * Math.Sin(dLat / 2) +
                Math.Cos(Rad(lat1)) * Math.Cos(Rad(lat2)) * Math.Sin(dLng / 2) * Math.Sin(dLng / 2);
        return (int)Math.Round(2 * r * Math.Asin(Math.Sqrt(a)));
    }
}
