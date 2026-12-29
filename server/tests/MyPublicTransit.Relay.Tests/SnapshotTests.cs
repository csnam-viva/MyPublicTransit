using System.IO.Compression;
using System.Net;
using System.Net.Http.Json;
using System.Text;
using System.Text.Json;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using MyPublicTransit.Relay.Services;
using MyPublicTransit.Relay.Sources;

namespace MyPublicTransit.Relay.Tests;

public class SnapshotStoreTests : IDisposable
{
    private readonly string dir = Path.Combine(Path.GetTempPath(), "snap-" + Guid.NewGuid().ToString("N"));

    private sealed class FakeClock(DateTimeOffset now) : TimeProvider
    {
        public DateTimeOffset Now { get; set; } = now;
        public override DateTimeOffset GetUtcNow() => Now;
    }

    private sealed class Env(string root) : IHostEnvironment
    {
        public string EnvironmentName { get; set; } = "Production";
        public string ApplicationName { get; set; } = "test";
        public string ContentRootPath { get; set; } = root;
        public Microsoft.Extensions.FileProviders.IFileProvider ContentRootFileProvider { get; set; } = null!;
    }

    private SnapshotStore Store(FakeClock clock, int keepDays = 3, int maxReports = 300) => new(
        Options.Create(new SnapshotOptions { Enabled = true, Directory = dir, KeepDays = keepDays, MaxReportsPerDay = maxReports }),
        clock, new Env(dir), NullLogger<SnapshotStore>.Instance);

    public void Dispose()
    {
        if (Directory.Exists(dir)) Directory.Delete(dir, true);
    }

    [Fact]
    public void 원본은_한국_날짜_폴더에_한줄씩()
    {
        // 2026-12-29 00:30 KST = 12-28 15:30 UTC
        var store = Store(new FakeClock(new DateTimeOffset(2026, 12, 28, 15, 30, 0, TimeSpan.Zero)));
        store.SaveRaw("subway-arrivals", "신도림", """{"realtimeArrivalList":[]}""");
        store.SaveRaw("subway-arrivals", "신도림", """{"realtimeArrivalList":[1]}""");
        var lines = File.ReadAllLines(Path.Combine(dir, "2026-12-29", "subway-arrivals.jsonl"));
        Assert.Equal(2, lines.Length);
        var first = JsonDocument.Parse(lines[0]).RootElement;
        Assert.Equal("신도림", first.GetProperty("key").GetString());
        Assert.Equal("""{"realtimeArrivalList":[]}""", first.GetProperty("raw").GetString());
    }

    [Fact]
    public void 지난날은_압축하고_오래된_날은_지운다()
    {
        var clock = new FakeClock(new DateTimeOffset(2026, 12, 26, 3, 0, 0, TimeSpan.Zero));
        var store = Store(clock, keepDays: 3);
        store.SaveRaw("subway-positions", "1호선", "{}");   // 12-26
        clock.Now = clock.Now.AddDays(1);
        store.SaveRaw("subway-positions", "1호선", "{}");   // 12-27
        clock.Now = clock.Now.AddDays(2);                     // 12-29: 3일치(27·28·29)만 남김
        store.SaveRaw("subway-positions", "1호선", "{}");
        store.Maintain();

        Assert.False(Directory.Exists(Path.Combine(dir, "2026-12-26")));
        var gz = Path.Combine(dir, "2026-12-27", "subway-positions.jsonl.gz");
        Assert.True(File.Exists(gz));
        Assert.False(File.Exists(Path.Combine(dir, "2026-12-27", "subway-positions.jsonl")));
        using var r = new StreamReader(new GZipStream(File.OpenRead(gz), CompressionMode.Decompress));
        Assert.Contains("\"key\":\"1호선\"", r.ReadToEnd());
        Assert.True(File.Exists(Path.Combine(dir, "2026-12-29", "subway-positions.jsonl")));   // 오늘은 그대로
    }

    [Fact]
    public void 이상해요_기록은_하루_개수를_넘으면_거절()
    {
        var store = Store(new FakeClock(DateTimeOffset.UtcNow), maxReports: 1);
        var body = JsonDocument.Parse("""{"station":"신도림"}""").RootElement;
        Assert.NotNull(store.SaveReport(body).SavedAt);
        Assert.NotNull(store.SaveReport(body).Problem);
    }

    [Fact]
    public async Task 실제_지하철_호출만_보관하고_캐시는_보관하지_않는다()
    {
        var clock = new FakeClock(DateTimeOffset.UtcNow);
        var opt = Options.Create(new TransitOptions { SeoulSubwayKey = "k", UseMock = false, CacheSeconds = 30 });
        var store = Store(clock);
        var svc = new TransitService(new MemoryCache(new MemoryCacheOptions()), opt,
            liveSubway: new OneSubway(), mockSubway: new MockSubwaySource(), liveBus: null!, mockBus: new MockBusSource(),
            clock, null, store);
        await svc.GetSubwayArrivalsAsync("신도림", default);
        await svc.GetSubwayArrivalsAsync("신도림", default);
        var files = Directory.GetFiles(dir, "subway-arrivals.jsonl", SearchOption.AllDirectories);
        Assert.Single(File.ReadAllLines(files.Single()));
    }

    private sealed class OneSubway : ISubwaySource
    {
        public Task<string> GetArrivalsJsonAsync(string station, CancellationToken ct) =>
            Task.FromResult("""{ "errorMessage": { "code": "INFO-000" }, "realtimeArrivalList": [] }""");
        public Task<string> GetPositionsJsonAsync(string line, CancellationToken ct) => throw new NotImplementedException();
    }
}

public class ReportApiTests(WebApplicationFactory<Program> factory) : IClassFixture<WebApplicationFactory<Program>>, IDisposable
{
    private readonly string dir = Path.Combine(Path.GetTempPath(), "rep-" + Guid.NewGuid().ToString("N"));

    public void Dispose()
    {
        if (Directory.Exists(dir)) Directory.Delete(dir, true);
    }

    private HttpClient Client(bool enabled) => factory.WithWebHostBuilder(b =>
    {
        b.UseSetting("Transit:UseMock", "true");
        b.UseSetting("Snapshot:Enabled", enabled.ToString());
        b.UseSetting("Snapshot:Directory", dir);
        b.UseSetting("Snapshot:MaxReportBytes", "200");
    }).CreateClient();

    [Fact]
    public async Task 기록을_남기면_reports_파일에_쌓인다()
    {
        var res = await Client(true).PostAsJsonAsync("/api/reports", new { station = "신도림", line = "1호선", note = "신창행 없음" });
        Assert.Equal(HttpStatusCode.OK, res.StatusCode);
        var file = Directory.GetFiles(dir, "reports.jsonl", SearchOption.AllDirectories).Single();
        Assert.Contains("신창행 없음", File.ReadAllText(file));
    }

    [Fact]
    public async Task 너무_크면_413_꺼져_있으면_503()
    {
        var big = new StringContent(JsonSerializer.Serialize(new { note = new string('가', 300) }), Encoding.UTF8, "application/json");
        Assert.Equal((HttpStatusCode)413, (await Client(true).PostAsync("/api/reports", big)).StatusCode);
        var off = await Client(false).PostAsJsonAsync("/api/reports", new { station = "신도림" });
        Assert.Equal(HttpStatusCode.ServiceUnavailable, off.StatusCode);
    }
}
