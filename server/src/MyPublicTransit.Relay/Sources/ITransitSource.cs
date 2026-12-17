namespace MyPublicTransit.Relay.Sources;

/// <summary>공공 API 원본 JSON을 가져오는 곳. 실제 API(Live)와 예시 응답(Mock) 두 가지가 있습니다.</summary>
public interface ISubwaySource
{
    Task<string> GetArrivalsJsonAsync(string station, CancellationToken ct);
    Task<string> GetPositionsJsonAsync(string line, CancellationToken ct);
}

public interface IBusSource
{
    Task<string> GetSeoulStationJsonAsync(string arsId, CancellationToken ct);
    Task<string> GetGyeonggiStationJsonAsync(string stationId, CancellationToken ct);
    Task<string> GetSeoulNearbyJsonAsync(double lat, double lng, int radius, CancellationToken ct);
}
