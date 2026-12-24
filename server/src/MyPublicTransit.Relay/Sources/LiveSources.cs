using Microsoft.Extensions.Options;

namespace MyPublicTransit.Relay.Sources;

/// <summary>
/// 서울 열린데이터광장 실시간 지하철 API.
/// 인증키가 주소 안에 들어가므로 주소를 로그나 오류 메시지에 남기지 않습니다.
/// </summary>
public sealed class LiveSubwaySource(HttpClient http, IOptions<TransitOptions> options) : ISubwaySource
{
    public const string BaseAddress = "http://swopenapi.seoul.go.kr/api/subway/";

    public Task<string> GetArrivalsJsonAsync(string station, CancellationToken ct) =>
        GetAsync($"{Key}/json/realtimeStationArrival/0/30/{Uri.EscapeDataString(station)}", ct);

    public Task<string> GetPositionsJsonAsync(string line, CancellationToken ct) =>
        GetAsync($"{Key}/json/realtimePosition/0/300/{Uri.EscapeDataString(line)}", ct);

    private string Key => string.IsNullOrWhiteSpace(options.Value.SeoulSubwayKey)
        ? throw new UpstreamException("seoul-subway", "인증키가 설정되지 않았습니다.")
        : Uri.EscapeDataString(options.Value.SeoulSubwayKey.Trim());

    private async Task<string> GetAsync(string path, CancellationToken ct)
    {
        using var res = await http.GetAsync(path, ct);
        if (!res.IsSuccessStatusCode)
            throw new UpstreamException("seoul-subway", $"HTTP {(int)res.StatusCode}");
        return await res.Content.ReadAsStringAsync(ct);
    }
}

/// <summary>
/// 공공데이터포털 인증키로 부르는 버스 API.
/// 서울: ws.bus.go.kr stationinfo/getStationByUid (정류소 고유번호 arsId, 예: 22009)
/// 경기: apis.data.go.kr/6410000/busarrivalservice/v2/getBusArrivalListv2 (정류소 ID, 예: 200000150)
/// </summary>
public sealed class LiveBusSource(IHttpClientFactory factory, IOptions<TransitOptions> options) : IBusSource
{
    public const string SeoulUrl = "http://ws.bus.go.kr/api/rest/stationinfo/getStationByUid";
    public const string SeoulNearbyUrl = "http://ws.bus.go.kr/api/rest/stationinfo/getStationByPos";
    public const string GyeonggiUrl = "https://apis.data.go.kr/6410000/busarrivalservice/v2/getBusArrivalListv2";

    public Task<string> GetSeoulStationJsonAsync(string arsId, CancellationToken ct) =>
        GetSeoulStationRawAsync(arsId, rejectXml: true, ct);

    public Task<string> GetGyeonggiStationJsonAsync(string stationId, CancellationToken ct) =>
        GetGyeonggiStationRawAsync(stationId, rejectXml: true, ct);

    // 좌표 계(tmX=경도, tmY=위도, WGS84로 가정)는 키를 받은 뒤 실제 응답으로 확인해야 합니다.
    public Task<string> GetSeoulNearbyJsonAsync(double lat, double lng, int radius, CancellationToken ct) =>
        GetSeoulNearbyRawAsync(lat, lng, radius, rejectXml: true, ct);

    public Task<string> GetSeoulNearbyRawAsync(double lat, double lng, int radius, bool rejectXml, CancellationToken ct) =>
        GetAsync("seoul-bus", FormattableString.Invariant(
            $"{SeoulNearbyUrl}?serviceKey={Key}&tmX={lng:0.000}&tmY={lat:0.000}&radius={radius}&resultType=json"), rejectXml, ct);

    /// <summary>rejectXml이 false면 XML 오류 응답도 그대로 돌려줍니다(/debug/raw용).</summary>
    public Task<string> GetSeoulStationRawAsync(string arsId, bool rejectXml, CancellationToken ct) =>
        GetAsync("seoul-bus", $"{SeoulUrl}?serviceKey={Key}&arsId={Uri.EscapeDataString(arsId)}&resultType=json", rejectXml, ct);

    public Task<string> GetGyeonggiStationRawAsync(string stationId, bool rejectXml, CancellationToken ct) =>
        GetAsync("gyeonggi-bus", $"{GyeonggiUrl}?serviceKey={Key}&stationId={Uri.EscapeDataString(stationId)}&format=json", rejectXml, ct);

    // 포털의 "Decoding" 키를 넣으면 여기서 URL 인코딩합니다.
    private string Key => string.IsNullOrWhiteSpace(options.Value.DataGoKrServiceKey)
        ? throw new UpstreamException("bus", "인증키가 설정되지 않았습니다.")
        : Uri.EscapeDataString(options.Value.DataGoKrServiceKey.Trim());

    private async Task<string> GetAsync(string api, string url, bool rejectXml, CancellationToken ct)
    {
        var http = factory.CreateClient(nameof(LiveBusSource));
        using var res = await http.GetAsync(url, ct);
        if (!res.IsSuccessStatusCode)
            throw new UpstreamException(api, $"HTTP {(int)res.StatusCode}");
        var body = await res.Content.ReadAsStringAsync(ct);
        // data.go.kr은 키 오류 등을 JSON 요청에도 XML로 돌려주는 경우가 있습니다.
        if (rejectXml && body.TrimStart().StartsWith('<'))
            throw new UpstreamException(api, "JSON이 아닌 응답을 받았습니다. 인증키와 활용신청 상태를 확인하세요.");
        return body;
    }
}
