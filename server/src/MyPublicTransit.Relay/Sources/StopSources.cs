using Microsoft.Extensions.Options;

namespace MyPublicTransit.Relay.Sources;

/// <summary>
/// 정류장·노선 찾기용 공공 API 원본 JSON. 모두 공공데이터포털 인증키(Decoding 키) 하나로 부르지만,
/// 서비스마다 따로 활용신청해야 합니다.
/// - 서울 정류소정보조회(stationinfo): getStationByPos, getStationByName
/// - 서울 노선정보조회(busRouteInfo): getBusRouteList, getStaionByRoute
/// - 경기도 정류소 조회(busstationservice v2): getBusStationAroundListv2, getBusStationListv2
/// - 경기도 노선 조회(busrouteservice v2): getBusRouteListv2, getBusRouteStationListv2
/// 기능 이름과 항목 이름은 공개 명세 기준이며, 키를 받은 뒤 /debug/raw/stops/... 로 확인해야 합니다.
/// </summary>
public interface IStopSource
{
    Task<string> SeoulStopsByPosAsync(double lat, double lng, int radius, CancellationToken ct);
    Task<string> SeoulStopsByNameAsync(string name, CancellationToken ct);
    Task<string> SeoulRoutesAsync(string routeName, CancellationToken ct);
    Task<string> SeoulRouteStopsAsync(string routeId, CancellationToken ct);
    Task<string> GyeonggiStopsAroundAsync(double lat, double lng, CancellationToken ct);
    Task<string> GyeonggiStopsByKeywordAsync(string keyword, CancellationToken ct);
    Task<string> GyeonggiRoutesAsync(string routeName, CancellationToken ct);
    Task<string> GyeonggiRouteStopsAsync(string routeId, CancellationToken ct);
}

public sealed class LiveStopSource(IHttpClientFactory factory, IOptions<TransitOptions> options) : IStopSource
{
    private const string SeoulStation = "http://ws.bus.go.kr/api/rest/stationinfo";
    private const string SeoulRoute = "http://ws.bus.go.kr/api/rest/busRouteInfo";
    private const string GgStation = "https://apis.data.go.kr/6410000/busstationservice/v2";
    private const string GgRoute = "https://apis.data.go.kr/6410000/busrouteservice/v2";

    public Task<string> SeoulStopsByPosAsync(double lat, double lng, int radius, CancellationToken ct) =>
        Seoul(FormattableString.Invariant($"{SeoulStation}/getStationByPos?tmX={lng:0.000}&tmY={lat:0.000}&radius={radius}"), ct);

    public Task<string> SeoulStopsByNameAsync(string name, CancellationToken ct) =>
        Seoul($"{SeoulStation}/getStationByName?stSrch={Uri.EscapeDataString(name)}", ct);

    public Task<string> SeoulRoutesAsync(string routeName, CancellationToken ct) =>
        Seoul($"{SeoulRoute}/getBusRouteList?strSrch={Uri.EscapeDataString(routeName)}", ct);

    public Task<string> SeoulRouteStopsAsync(string routeId, CancellationToken ct) =>
        Seoul($"{SeoulRoute}/getStaionByRoute?busRouteId={Uri.EscapeDataString(routeId)}", ct);

    public Task<string> GyeonggiStopsAroundAsync(double lat, double lng, CancellationToken ct) =>
        Gg(FormattableString.Invariant($"{GgStation}/getBusStationAroundListv2?x={lng:0.000}&y={lat:0.000}"), ct);

    public Task<string> GyeonggiStopsByKeywordAsync(string keyword, CancellationToken ct) =>
        Gg($"{GgStation}/getBusStationListv2?keyword={Uri.EscapeDataString(keyword)}", ct);

    public Task<string> GyeonggiRoutesAsync(string routeName, CancellationToken ct) =>
        Gg($"{GgRoute}/getBusRouteListv2?keyword={Uri.EscapeDataString(routeName)}", ct);

    public Task<string> GyeonggiRouteStopsAsync(string routeId, CancellationToken ct) =>
        Gg($"{GgRoute}/getBusRouteStationListv2?routeId={Uri.EscapeDataString(routeId)}", ct);

    /// <summary>/debug/raw 용: XML 오류 응답도 그대로 돌려줍니다.</summary>
    public bool RejectXml { get; set; } = true;

    private Task<string> Seoul(string url, CancellationToken ct) =>
        GetAsync("seoul-bus", $"{url}&serviceKey={Key}&resultType=json", ct);

    private Task<string> Gg(string url, CancellationToken ct) =>
        GetAsync("gyeonggi-bus", $"{url}&serviceKey={Key}&format=json", ct);

    private string Key => string.IsNullOrWhiteSpace(options.Value.DataGoKrServiceKey)
        ? throw new UpstreamException("bus", "인증키가 설정되지 않았습니다.")
        : Uri.EscapeDataString(options.Value.DataGoKrServiceKey.Trim());

    private async Task<string> GetAsync(string api, string url, CancellationToken ct)
    {
        var http = factory.CreateClient(nameof(LiveBusSource));
        using var res = await http.GetAsync(url, ct);
        if (!res.IsSuccessStatusCode)
            throw new UpstreamException(api, $"HTTP {(int)res.StatusCode}");
        var body = await res.Content.ReadAsStringAsync(ct);
        if (RejectXml && body.TrimStart().StartsWith('<'))
            throw new UpstreamException(api, "JSON이 아닌 응답을 받았습니다. 이 기능의 활용신청 상태와 인증키를 확인하세요.");
        return body;
    }
}

/// <summary>키가 없을 때 쓰는 예시 응답 (강남역 근처)</summary>
public sealed class MockStopSource : IStopSource
{
    public Task<string> SeoulStopsByPosAsync(double lat, double lng, int radius, CancellationToken ct) => Read("stops-seoul-pos.json");
    public Task<string> SeoulStopsByNameAsync(string name, CancellationToken ct) => Read("stops-seoul-name.json");
    public Task<string> SeoulRoutesAsync(string routeName, CancellationToken ct) => Read("routes-seoul.json");
    public Task<string> SeoulRouteStopsAsync(string routeId, CancellationToken ct) => Read("route-stops-seoul.json");
    public Task<string> GyeonggiStopsAroundAsync(double lat, double lng, CancellationToken ct) => Read("stops-gg-around.json");
    public Task<string> GyeonggiStopsByKeywordAsync(string keyword, CancellationToken ct) => Read("stops-gg-keyword.json");
    public Task<string> GyeonggiRoutesAsync(string routeName, CancellationToken ct) => Read("routes-gg.json");
    public Task<string> GyeonggiRouteStopsAsync(string routeId, CancellationToken ct) => Read("route-stops-gg.json");

    private static Task<string> Read(string name) => Task.FromResult(MockFiles.Read(name));
}
