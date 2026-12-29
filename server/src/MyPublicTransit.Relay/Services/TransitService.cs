using System.Collections.Concurrent;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Options;
using MyPublicTransit.Relay.Models;
using MyPublicTransit.Relay.Parsing;
using MyPublicTransit.Relay.Sources;

namespace MyPublicTransit.Relay.Services;

/// <summary>
/// 앱이 부르는 기능을 모아 둔 곳.
/// 공공 API 원본 응답을 CacheSeconds(기본 30초) 동안 캐시해 하루 호출 한도를 아끼고,
/// 남은 시간 계산은 요청마다 다시 해서 캐시된 응답이어도 시간이 맞게 줄어듭니다.
/// </summary>
public sealed class TransitService(
    IMemoryCache cache,
    IOptions<TransitOptions> options,
    ISubwaySource liveSubway,
    ISubwaySource mockSubway,
    IBusSource liveBus,
    IBusSource mockBus,
    TimeProvider clock,
    DailyQuota? subwayQuota = null,
    SnapshotStore? snapshots = null)
{
    private static readonly ConcurrentDictionary<string, SemaphoreSlim> Locks = new();

    private TransitOptions Opt => options.Value;
    private ISubwaySource Subway => Opt.MockSubway ? mockSubway : liveSubway;
    private IBusSource Bus => Opt.MockBus ? mockBus : liveBus;
    public string SubwayMode => Opt.MockSubway ? "mock" : "live";
    public string BusMode => Opt.MockBus ? "mock" : "live";

    public async Task<SubwayArrivalsResponse> GetSubwayArrivalsAsync(string station, CancellationToken ct)
    {
        station = StationNames.Normalize(station);
        var (json, fetchedAt) = await CachedAsync($"subway:arr:{station}", () => CountSubway("subway-arrivals", station, () => Subway.GetArrivalsJsonAsync(station, ct)));
        return new(station, SubwayMode, fetchedAt, SeoulSubwayParser.ParseArrivals(json, clock.GetUtcNow()));
    }

    public async Task<TrainPositionsResponse> GetTrainPositionsAsync(string line, CancellationToken ct)
    {
        var (json, fetchedAt) = await CachedAsync($"subway:pos:{line}", () => CountSubway("subway-positions", line, () => Subway.GetPositionsJsonAsync(line, ct)));
        return new(line, SubwayMode, fetchedAt, SeoulSubwayParser.ParsePositions(json));
    }

    public async Task<BusArrivalsResponse> GetBusArrivalsAsync(string region, string stationId, IReadOnlyCollection<string> routes, CancellationToken ct)
    {
        string? stationName;
        IReadOnlyList<BusRouteArrival> list;
        DateTimeOffset fetchedAt;
        switch (region)
        {
            case "seoul":
            {
                (var json, fetchedAt) = await CachedAsync($"bus:seoul:{stationId}", () => Bus.GetSeoulStationJsonAsync(stationId, ct));
                (stationName, list) = BusParser.ParseSeoul(json);
                break;
            }
            case "gyeonggi":
            {
                (var json, fetchedAt) = await CachedAsync($"bus:gg:{stationId}", () => Bus.GetGyeonggiStationJsonAsync(stationId, ct));
                stationName = null;
                list = BusParser.ParseGyeonggi(json);
                break;
            }
            default:
                throw new ArgumentException("region은 seoul 또는 gyeonggi만 됩니다.");
        }

        if (routes.Count > 0)
            list = list.Where(r => routes.Contains(r.RouteName, StringComparer.OrdinalIgnoreCase)).ToList();

        return new(region, stationId, stationName, BusMode, fetchedAt, list);
    }

    /// <summary>
    /// 서울 정류장 주변 검색. 개인정보를 줄이려고 좌표를 소수점 셋째 자리(약 100m)로 잘라서 보내고 캐시합니다.
    /// </summary>
    public async Task<NearbyStopsResponse> GetNearbyStopsAsync(double lat, double lng, int radius, CancellationToken ct)
    {
        lat = Math.Round(lat, 3);
        lng = Math.Round(lng, 3);
        radius = Math.Clamp(radius, 100, 1000);
        var (json, _) = await CachedAsync(FormattableString.Invariant($"bus:near:{lat}:{lng}:{radius}"),
            () => Bus.GetSeoulNearbyJsonAsync(lat, lng, radius, ct));
        return new(BusMode, BusParser.ParseSeoulNearby(json));
    }

    /// <summary>
    /// 실제 지하철 API를 부를 때만 하루 횟수를 세고, 기록 기능이 켜져 있으면 원본 응답을 보관합니다.
    /// 예시 응답(mock)은 세지도 보관하지도 않습니다. 캐시에서 나간 응답은 여기를 지나지 않습니다.
    /// </summary>
    private async Task<string> CountSubway(string kind, string key, Func<Task<string>> fetch)
    {
        if (Opt.MockSubway) return await fetch();
        subwayQuota?.Take();
        var json = await fetch();
        snapshots?.SaveRaw(kind, key, json);
        return json;
    }

    /// <summary>같은 키를 동시에 여러 번 물어도 공공 API는 한 번만 부릅니다.</summary>
    private async Task<(string Json, DateTimeOffset FetchedAt)> CachedAsync(string key, Func<Task<string>> fetch)
    {
        if (cache.TryGetValue(key, out (string, DateTimeOffset) hit)) return hit;

        var gate = Locks.GetOrAdd(key, _ => new SemaphoreSlim(1, 1));
        await gate.WaitAsync();
        try
        {
            if (cache.TryGetValue(key, out hit)) return hit;
            var json = await fetch();
            var entry = (json, clock.GetUtcNow().ToOffset(TimeSpan.FromHours(9)));   // 한국 시각으로 표시
            cache.Set(key, entry, TimeSpan.FromSeconds(Math.Max(1, Opt.CacheSeconds)));
            return entry;
        }
        finally
        {
            gate.Release();
        }
    }
}
