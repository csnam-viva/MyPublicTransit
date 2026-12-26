using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Options;
using MyPublicTransit.Relay.Services;
using MyPublicTransit.Relay.Sources;

namespace MyPublicTransit.Relay.Tests;

/// <summary>공개 주소(Funnel)로 열었을 때 필요한 IP별 호출 제한</summary>
public class RateLimitTests(WebApplicationFactory<Program> factory) : IClassFixture<WebApplicationFactory<Program>>
{
    private HttpClient ClientWithLimit(int limit) => factory.WithWebHostBuilder(b =>
    {
        b.UseSetting("Transit:UseMock", "true");
        b.UseSetting("RateLimit:PermitLimit", limit.ToString());
        b.UseSetting("RateLimit:WindowSeconds", "60");
    }).CreateClient();

    [Fact]
    public async Task 한도를_넘으면_429와_RetryAfter()
    {
        var client = ClientWithLimit(3);
        for (var i = 0; i < 3; i++)
            Assert.Equal(HttpStatusCode.OK, (await client.GetAsync("/api/bus/22009")).StatusCode);

        var res = await client.GetAsync("/api/bus/22009");
        Assert.Equal(HttpStatusCode.TooManyRequests, res.StatusCode);
        Assert.True(res.Headers.RetryAfter is not null, "Retry-After 헤더가 있어야 합니다.");
        var body = await res.Content.ReadFromJsonAsync<JsonElement>();
        Assert.Equal("요청이 너무 많아요", body.GetProperty("title").GetString());
    }

    [Fact]
    public async Task 헬스체크는_제한하지_않는다()
    {
        var client = ClientWithLimit(1);
        for (var i = 0; i < 5; i++)
            Assert.Equal(HttpStatusCode.OK, (await client.GetAsync("/health")).StatusCode);
    }

    [Fact]
    public async Task 한도_0이면_제한을_끈다()
    {
        var client = ClientWithLimit(0);
        for (var i = 0; i < 10; i++)
            Assert.Equal(HttpStatusCode.OK, (await client.GetAsync("/api/bus/22009")).StatusCode);
    }

    [Fact]
    public async Task 헬스체크는_하루_호출수와_프록시_여부를_알려준다()
    {
        var json = await ClientWithLimit(10).GetFromJsonAsync<JsonElement>("/health");
        Assert.Equal(0, json.GetProperty("subwayCallsToday").GetInt32());
        Assert.Equal(900, json.GetProperty("subwayDailyLimit").GetInt32());
        Assert.False(json.GetProperty("viaProxy").GetBoolean());
    }
}

/// <summary>서울 지하철 API 하루 한도</summary>
public class DailyQuotaTests
{
    private sealed class FakeClock(DateTimeOffset now) : TimeProvider
    {
        public DateTimeOffset Now { get; set; } = now;
        public override DateTimeOffset GetUtcNow() => Now;
    }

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

    private static IOptions<TransitOptions> Opt(int limit, bool mock = false) => Options.Create(new TransitOptions
    {
        SeoulSubwayKey = "test", UseMock = mock, CacheSeconds = 30, SubwayDailyLimit = limit,
    });

    [Fact]
    public void 한국_시각_0시에_다시_센다()
    {
        // 2026-12-26 23:59 KST = 14:59 UTC
        var clock = new FakeClock(new DateTimeOffset(2026, 12, 26, 14, 59, 0, TimeSpan.Zero));
        var quota = new DailyQuota(clock, Opt(2));
        quota.Take();
        quota.Take();
        Assert.Throws<QuotaExceededException>(quota.Take);

        clock.Now = clock.Now.AddMinutes(1);   // 12-27 00:00 KST
        Assert.Equal(0, quota.UsedToday);
        quota.Take();
        Assert.Equal(1, quota.UsedToday);
    }

    [Fact]
    public async Task 한도를_넘으면_공공API를_부르지_않는다_캐시된_역은_그대로()
    {
        var clock = new FakeClock(DateTimeOffset.UtcNow);
        var counting = new CountingSubway();
        var opt = Opt(2);
        var svc = new TransitService(new MemoryCache(new MemoryCacheOptions()), opt,
            liveSubway: counting, mockSubway: new MockSubwaySource(), liveBus: null!, mockBus: new MockBusSource(),
            clock, new DailyQuota(clock, opt));

        await svc.GetSubwayArrivalsAsync("가역", default);
        await svc.GetSubwayArrivalsAsync("나역", default);
        await svc.GetSubwayArrivalsAsync("가역", default);   // 캐시: 세지 않음
        await Assert.ThrowsAsync<QuotaExceededException>(() => svc.GetSubwayArrivalsAsync("다역", default));
        Assert.Equal(2, counting.Calls);
    }

    [Fact]
    public async Task 예시응답은_세지_않는다()
    {
        var clock = new FakeClock(DateTimeOffset.UtcNow);
        var opt = Opt(1, mock: true);
        var quota = new DailyQuota(clock, opt);
        var svc = new TransitService(new MemoryCache(new MemoryCacheOptions()), opt,
            liveSubway: null!, mockSubway: new MockSubwaySource(), liveBus: null!, mockBus: new MockBusSource(),
            clock, quota);

        await svc.GetSubwayArrivalsAsync("강남", default);
        await svc.GetTrainPositionsAsync("2호선", default);
        Assert.Equal(0, quota.UsedToday);
    }
}
