using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Options;
using MyPublicTransit.Relay.Services;
using MyPublicTransit.Relay.Sources;

namespace MyPublicTransit.Relay.Tests;

/// <summary>인증키 없이 예시 응답(mock)으로 서버 전체를 띄워 봅니다.</summary>
public class ApiTests(WebApplicationFactory<Program> factory) : IClassFixture<WebApplicationFactory<Program>>
{
    private HttpClient Client => factory.WithWebHostBuilder(b =>
    {
        b.UseSetting("Transit:UseMock", "true");
    }).CreateClient();

    [Fact]
    public async Task 헬스체크는_mock모드를_알려준다()
    {
        var json = await Client.GetFromJsonAsync<JsonElement>("/health");
        Assert.Equal("mock", json.GetProperty("subway").GetString());
        Assert.Equal("mock", json.GetProperty("bus").GetString());
    }

    [Fact]
    public async Task 지하철_도착정보()
    {
        var json = await Client.GetFromJsonAsync<JsonElement>("/api/subway/" + Uri.EscapeDataString("강남"));
        Assert.Equal("강남", json.GetProperty("station").GetString());
        Assert.Equal("mock", json.GetProperty("source").GetString());
        var trains = json.GetProperty("trains");
        Assert.Equal(4, trains.GetArrayLength());
        // 예시 응답은 20초 전에 만든 것으로 되어 있어 90초가 약 70초로 줄어 있어야 합니다.
        var t2214 = trains.EnumerateArray().Single(t => t.GetProperty("trainNo").GetString() == "2214");
        Assert.InRange(t2214.GetProperty("secondsToArrival").GetInt32(), 60, 70);
    }

    [Fact]
    public async Task 열차_위치()
    {
        var json = await Client.GetFromJsonAsync<JsonElement>("/api/subway/lines/" + Uri.EscapeDataString("2호선") + "/positions");
        Assert.Equal(6, json.GetProperty("trains").GetArrayLength());
    }

    [Fact]
    public async Task 서울버스_노선필터()
    {
        var json = await Client.GetFromJsonAsync<JsonElement>("/api/bus/22009?routes=146,341");
        Assert.Equal("seoul", json.GetProperty("region").GetString());
        var names = json.GetProperty("routes").EnumerateArray().Select(r => r.GetProperty("routeName").GetString()).ToList();
        Assert.Equal(["146", "341"], names);
    }

    [Fact]
    public async Task 경기버스()
    {
        var json = await Client.GetFromJsonAsync<JsonElement>("/api/bus/200000150?region=gyeonggi");
        Assert.Equal(2, json.GetProperty("routes").GetArrayLength());
    }

    [Theory]
    [InlineData("/api/bus/22-009")]
    [InlineData("/api/bus/22009?region=busan")]
    public async Task 잘못된_요청은_400(string url)
    {
        var res = await Client.GetAsync(url);
        Assert.Equal(HttpStatusCode.BadRequest, res.StatusCode);
    }
}

public class CacheTests
{
    private sealed class CountingSubway : ISubwaySource
    {
        public int Calls;
        public Task<string> GetArrivalsJsonAsync(string station, CancellationToken ct)
        {
            Interlocked.Increment(ref Calls);
            return Task.FromResult("""{ "errorMessage": { "code": "INFO-000" }, "realtimeArrivalList": [] }""");
        }
        public Task<string> GetPositionsJsonAsync(string line, CancellationToken ct) => throw new NotImplementedException();
    }

    [Fact]
    public async Task 같은역은_캐시시간동안_공공API를_한번만_부른다()
    {
        var counting = new CountingSubway();
        var services = new ServiceCollection()
            .AddMemoryCache()
            .AddSingleton(TimeProvider.System)
            .Configure<TransitOptions>(o => { o.SeoulSubwayKey = "test"; o.UseMock = false; o.CacheSeconds = 30; })
            .AddSingleton<ISubwaySource>(counting)
            .BuildServiceProvider();
        var svc = new TransitService(
            services.GetRequiredService<IMemoryCache>(),
            services.GetRequiredService<IOptions<TransitOptions>>(),
            liveSubway: counting,
            mockSubway: new MockSubwaySource(),
            liveBus: null!,
            mockBus: new MockBusSource(),
            TimeProvider.System);

        await Task.WhenAll(Enumerable.Range(0, 10).Select(_ => svc.GetSubwayArrivalsAsync("캐시시험역", default)));

        Assert.Equal(1, counting.Calls);
    }
}

public class NearbyTests(WebApplicationFactory<Program> factory) : IClassFixture<WebApplicationFactory<Program>>
{
    [Fact]
    public async Task 가까운_정류장은_거리순()
    {
        var client = factory.WithWebHostBuilder(b => b.UseSetting("Transit:UseMock", "true")).CreateClient();
        var json = await client.GetFromJsonAsync<JsonElement>("/api/bus/nearby?lat=37.4979&lng=127.0276");
        var stops = json.GetProperty("stops");
        Assert.Equal(3, stops.GetArrayLength());
        Assert.Equal("22009", stops[0].GetProperty("arsId").GetString());
        Assert.Equal(85, stops[0].GetProperty("distanceMeters").GetInt32());
    }

    [Fact]
    public async Task 한국_밖_좌표는_400()
    {
        var client = factory.WithWebHostBuilder(b => b.UseSetting("Transit:UseMock", "true")).CreateClient();
        var res = await client.GetAsync("/api/bus/nearby?lat=0&lng=0");
        Assert.Equal(HttpStatusCode.BadRequest, res.StatusCode);
    }
}
