namespace MyPublicTransit.Relay.Sources;

/// <summary>
/// 인증키 없이 서버와 앱을 확인할 수 있도록 MockData 폴더의 예시 응답을 돌려줍니다.
/// 실제 API와 같은 모양이라 같은 정리 코드를 거칩니다. 시각은 지금 시각으로 바꿔 넣습니다.
/// </summary>
public sealed class MockSubwaySource : ISubwaySource
{
    public Task<string> GetArrivalsJsonAsync(string station, CancellationToken ct) =>
        Task.FromResult(MockFiles.Read("subway-arrivals.json").Replace("{{STATION}}", station));

    public Task<string> GetPositionsJsonAsync(string line, CancellationToken ct) =>
        Task.FromResult(MockFiles.Read("subway-positions.json"));
}

public sealed class MockBusSource : IBusSource
{
    public Task<string> GetSeoulStationJsonAsync(string arsId, CancellationToken ct) =>
        Task.FromResult(MockFiles.Read("bus-seoul.json").Replace("{{STATION_ID}}", arsId));

    public Task<string> GetGyeonggiStationJsonAsync(string stationId, CancellationToken ct) =>
        Task.FromResult(MockFiles.Read("bus-gyeonggi.json").Replace("{{STATION_ID}}", stationId));

    public Task<string> GetSeoulNearbyJsonAsync(double lat, double lng, int radius, CancellationToken ct) =>
        Task.FromResult(MockFiles.Read("bus-nearby.json"));
}

internal static class MockFiles
{
    public static string Read(string name)
    {
        var path = Path.Combine(AppContext.BaseDirectory, "MockData", name);
        var now = DateTimeOffset.UtcNow.ToOffset(TimeSpan.FromHours(9));
        return File.ReadAllText(path)
            .Replace("{{NOW}}", now.ToString("yyyy-MM-dd HH:mm:ss"))
            .Replace("{{NOW-20}}", now.AddSeconds(-20).ToString("yyyy-MM-dd HH:mm:ss"));
    }
}
