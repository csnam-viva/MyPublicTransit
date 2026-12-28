using System.Collections.Concurrent;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Options;
using MyPublicTransit.Relay.Models;
using MyPublicTransit.Relay.Parsing;
using MyPublicTransit.Relay.Sources;

namespace MyPublicTransit.Relay.Services;

/// <summary>
/// 버스 정류장 찾기: 주변(지도), 이름·번호 검색, 버스 번호로 가까운 정류장.
/// 정류장·노선 정보는 자주 바뀌지 않아 오래 캐시합니다 (주변 10분, 검색·노선 하루).
/// 서울과 경기 중 한쪽만 실패하면 나머지는 돌려주고 Warnings에 안내를 넣습니다.
/// </summary>
public sealed class StopFinderService(
    IMemoryCache cache,
    IOptions<TransitOptions> options,
    IStopSource live,
    IStopSource mock,
    IBusSource liveBus,
    IBusSource mockBus)
{
    private static readonly ConcurrentDictionary<string, SemaphoreSlim> Locks = new();
    private static readonly TimeSpan NearbyTtl = TimeSpan.FromMinutes(10);
    private static readonly TimeSpan StaticTtl = TimeSpan.FromDays(1);

    private bool Mock => options.Value.MockBus;
    private IStopSource Src => Mock ? mock : live;
    private IBusSource Bus => Mock ? mockBus : liveBus;
    private string Source => Mock ? "mock" : "live";

    /// <summary>주변 정류장. 위치는 소수점 셋째 자리(약 100m)로 줄여 부르고 캐시합니다.</summary>
    public async Task<StopsResponse> NearbyAsync(double lat, double lng, int radius, CancellationToken ct)
    {
        lat = Math.Round(lat, 3);
        lng = Math.Round(lng, 3);
        radius = Math.Clamp(radius, 100, 1000);
        var warnings = new List<string>();

        var seoul = await Try(warnings, "서울", async () => StopParser.SeoulByPos(
            await Cached(Key("pos:seoul", lat, lng, radius), NearbyTtl, () => Src.SeoulStopsByPosAsync(lat, lng, radius, ct))));
        var gg = await Try(warnings, "경기", async () => StopParser.GyeonggiStops(
            await Cached(Key("pos:gg", lat, lng, 0), NearbyTtl, () => Src.GyeonggiStopsAroundAsync(lat, lng, ct)),
            "busStationAroundList", skipSeoul: true));

        var stops = seoul.Concat(gg)
            .Select(s => WithDistance(s, lat, lng))
            .Where(s => s.DistanceMeters is null || s.DistanceMeters <= radius)
            .OrderBy(s => s.DistanceMeters ?? int.MaxValue)
            .Take(40)
            .ToList();
        return new(Source, stops, warnings);
    }

    /// <summary>정류장 이름 또는 표지판 번호(서울 5자리)로 찾기</summary>
    public async Task<StopsResponse> SearchStopsAsync(string q, CancellationToken ct)
    {
        q = q.Trim();
        var warnings = new List<string>();
        var stops = new List<BusStop>();

        if (q.Length == 5 && q.All(char.IsAsciiDigit))
        {
            // 서울 표지판 번호: 도착 정보 조회로 정류장 이름을 확인합니다 (좌표는 없음).
            var byNo = await Try(warnings, "서울", async () =>
            {
                var json = await Cached($"stops:uid:{q}", StaticTtl, () => Bus.GetSeoulStationJsonAsync(q, ct));
                var (name, _) = BusParser.ParseSeoul(json);
                return name is null ? [] : new List<BusStop> { new("seoul", q, name, q, null, null, null, null) };
            });
            stops.AddRange(byNo);
        }
        else
        {
            stops.AddRange(await Try(warnings, "서울", async () => StopParser.SeoulByName(
                await Cached($"stops:name:seoul:{q}", StaticTtl, () => Src.SeoulStopsByNameAsync(q, ct)))));
        }
        stops.AddRange(await Try(warnings, "경기", async () => StopParser.GyeonggiStops(
            await Cached($"stops:name:gg:{q}", StaticTtl, () => Src.GyeonggiStopsByKeywordAsync(q, ct)),
            "busStationList", skipSeoul: true)));

        return new(Source, stops.DistinctBy(s => (s.Region, s.Id)).Take(40).ToList(), warnings);
    }

    /// <summary>버스 번호로 노선을 찾고, 위치를 주면 방면별로 가장 가까운 정류장을 붙입니다. 지역별 최대 5개 노선.</summary>
    public async Task<RouteSearchResponse> SearchRoutesAsync(string q, double? lat, double? lng, CancellationToken ct)
    {
        q = q.Trim();
        if (lat is { } la) lat = Math.Round(la, 3);
        if (lng is { } ln) lng = Math.Round(ln, 3);
        var warnings = new List<string>();
        var result = new List<RouteMatch>();

        var seoulRoutes = await Try(warnings, "서울 노선", async () => StopParser.SeoulRoutes(
            await Cached($"routes:seoul:{q}", StaticTtl, () => Src.SeoulRoutesAsync(q, ct))));
        foreach (var r in Best(seoulRoutes, q))
        {
            var stops = await Try(warnings, $"서울 {r.Name}번 정류장", async () => StopParser.SeoulRouteStops(
                await Cached($"route-stops:seoul:{r.Id}", StaticTtl, () => Src.SeoulRouteStopsAsync(r.Id, ct))));
            result.Add(new RouteMatch("seoul", r.Id, r.Name, r.Type, r.Start, r.End, Nearest(stops, lat, lng)));
        }

        var ggRoutes = await Try(warnings, "경기 노선", async () => StopParser.GyeonggiRoutes(
            await Cached($"routes:gg:{q}", StaticTtl, () => Src.GyeonggiRoutesAsync(q, ct))));
        foreach (var r in Best(ggRoutes, q))
        {
            var stops = await Try(warnings, $"경기 {r.Name}번 정류장", async () => StopParser.GyeonggiRouteStops(
                await Cached($"route-stops:gg:{r.Id}", StaticTtl, () => Src.GyeonggiRouteStopsAsync(r.Id, ct))));
            result.Add(new RouteMatch("gyeonggi", r.Id, r.Name, r.Type, r.Start, r.End, Nearest(stops, lat, lng)));
        }
        return new(Source, result, warnings);
    }

    /// <summary>노선지도용: 노선의 정류장 전체를 순서대로 (하루 캐시). 노선 검색과 같은 캐시를 씁니다.</summary>
    public async Task<RouteStopsResponse> RouteStopsAsync(string region, string routeId, CancellationToken ct)
    {
        var stops = region switch
        {
            "seoul" => StopParser.SeoulRouteStops(
                await Cached($"route-stops:seoul:{routeId}", StaticTtl, () => Src.SeoulRouteStopsAsync(routeId, ct))),
            "gyeonggi" => StopParser.GyeonggiRouteStops(
                await Cached($"route-stops:gg:{routeId}", StaticTtl, () => Src.GyeonggiRouteStopsAsync(routeId, ct))),
            _ => throw new ArgumentException("region은 seoul 또는 gyeonggi만 됩니다."),
        };
        return new(Source, region, routeId, stops.Select(s => new RouteStopItem(s.Seq, s.IsTurn, s.Stop)).ToList());
    }

    // 같은 번호가 먼저, 그다음 번호로 시작하는 노선, 최대 5개
    private static IEnumerable<StopParser.SeoulRoute> Best(List<StopParser.SeoulRoute> routes, string q) =>
        routes.OrderBy(r => r.Name == q ? 0 : r.Name.StartsWith(q, StringComparison.Ordinal) ? 1 : 2)
              .ThenBy(r => r.Name.Length)
              .Take(5);

    /// <summary>방면별로 가장 가까운 정류장 하나씩. 위치가 없으면 빈 목록.</summary>
    private static IReadOnlyList<BusStop> Nearest(List<StopParser.RouteStop> stops, double? lat, double? lng)
    {
        if (lat is not { } la || lng is not { } ln) return [];
        return stops
            .Where(s => s.Stop.Latitude is not null && s.Stop.Longitude is not null)
            .Select(s => WithDistance(s.Stop, la, ln))
            .GroupBy(s => s.Direction ?? "")
            .Select(g => g.MinBy(s => s.DistanceMeters)!)
            .OrderBy(s => s.DistanceMeters)
            .ToList();
    }

    private static BusStop WithDistance(BusStop s, double lat, double lng) =>
        s.Latitude is { } a && s.Longitude is { } b ? s with { DistanceMeters = StopParser.DistanceMeters(lat, lng, a, b) } : s;

    private static string Key(string kind, double lat, double lng, int radius) =>
        FormattableString.Invariant($"stops:{kind}:{lat}:{lng}:{radius}");

    private static async Task<List<T>> Try<T>(List<string> warnings, string what, Func<Task<List<T>>> run)
    {
        try
        {
            return await run();
        }
        catch (UpstreamException e)
        {
            warnings.Add($"{what}: {e.Message}");
            return [];
        }
        catch (HttpRequestException)
        {
            warnings.Add($"{what}: 공공 API에 연결하지 못했습니다.");
            return [];
        }
        catch (TaskCanceledException)
        {
            warnings.Add($"{what}: 공공 API 응답이 늦습니다.");
            return [];
        }
        catch (System.Text.Json.JsonException)
        {
            warnings.Add($"{what}: 응답 형식을 읽지 못했습니다.");
            return [];
        }
    }

    private async Task<string> Cached(string key, TimeSpan ttl, Func<Task<string>> fetch)
    {
        if (cache.TryGetValue(key, out string? hit) && hit is not null) return hit;
        var gate = Locks.GetOrAdd(key, _ => new SemaphoreSlim(1, 1));
        await gate.WaitAsync();
        try
        {
            if (cache.TryGetValue(key, out hit) && hit is not null) return hit;
            var json = await fetch();
            cache.Set(key, json, ttl);
            return json;
        }
        finally
        {
            gate.Release();
        }
    }
}
