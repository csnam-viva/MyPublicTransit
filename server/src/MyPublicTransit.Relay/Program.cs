using System.Text.Encodings.Web;
using System.Text.Unicode;
using Microsoft.AspNetCore.Diagnostics;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Options;
using MyPublicTransit.Relay;
using MyPublicTransit.Relay.Services;
using MyPublicTransit.Relay.Sources;

var builder = WebApplication.CreateBuilder(args);

// 인증키는 환경변수(Transit__SeoulSubwayKey, Transit__DataGoKrServiceKey)나 user-secrets로만 넣습니다.
builder.Services.Configure<TransitOptions>(builder.Configuration.GetSection(TransitOptions.Section));
var timeout = TimeSpan.FromSeconds(builder.Configuration.GetValue($"{TransitOptions.Section}:TimeoutSeconds", 10));

builder.Services.AddMemoryCache();
builder.Services.AddSingleton(TimeProvider.System);
builder.Services.AddHttpClient<LiveSubwaySource>(c =>
{
    c.BaseAddress = new Uri(LiveSubwaySource.BaseAddress);
    c.Timeout = timeout;
});
builder.Services.AddHttpClient(nameof(LiveBusSource), c => c.Timeout = timeout);
builder.Services.AddTransient<LiveBusSource>();
builder.Services.AddSingleton<MockSubwaySource>();
builder.Services.AddSingleton<MockBusSource>();
builder.Services.AddScoped(sp => new TransitService(
    sp.GetRequiredService<IMemoryCache>(),
    sp.GetRequiredService<IOptions<TransitOptions>>(),
    liveSubway: sp.GetRequiredService<LiveSubwaySource>(),
    mockSubway: sp.GetRequiredService<MockSubwaySource>(),
    liveBus: sp.GetRequiredService<LiveBusSource>(),
    mockBus: sp.GetRequiredService<MockBusSource>(),
    sp.GetRequiredService<TimeProvider>()));

builder.Services.AddTransient<LiveStopSource>();
builder.Services.AddSingleton<MockStopSource>();
builder.Services.AddScoped(sp => new StopFinderService(
    sp.GetRequiredService<IMemoryCache>(),
    sp.GetRequiredService<IOptions<TransitOptions>>(),
    live: sp.GetRequiredService<LiveStopSource>(),
    mock: sp.GetRequiredService<MockStopSource>(),
    liveBus: sp.GetRequiredService<LiveBusSource>(),
    mockBus: sp.GetRequiredService<MockBusSource>()));

builder.Services.AddProblemDetails();
builder.Services.AddExceptionHandler<ApiExceptionHandler>();

// 한글을 \uXXXX로 바꾸지 않고 그대로 내보내 브라우저에서 읽기 쉽게 합니다.
builder.Services.ConfigureHttpJsonOptions(o =>
    o.SerializerOptions.Encoder = JavaScriptEncoder.Create(UnicodeRanges.All));

var app = builder.Build();
app.UseExceptionHandler();

// 시작할 때 실제/예시 여부와 그 이유를 한 줄 남깁니다. 키 값은 남기지 않고 있음/없음만 씁니다.
{
    var o = app.Services.GetRequiredService<IOptions<TransitOptions>>().Value;
    app.Logger.LogInformation(
        "환경 {Env} | 지하철 {SubwayMode} (키 {SubwayKey}) | 버스 {BusMode} (키 {BusKey}) | UseMock {UseMock}",
        app.Environment.EnvironmentName,
        o.MockSubway ? "mock" : "live", KeyState(o.SeoulSubwayKey),
        o.MockBus ? "mock" : "live", KeyState(o.DataGoKrServiceKey),
        o.UseMock?.ToString() ?? "비움");
}

app.MapGet("/health", (TransitService svc, IOptions<TransitOptions> opt, IHostEnvironment env) => Results.Ok(new
{
    status = "ok",
    subway = svc.SubwayMode,
    bus = svc.BusMode,
    // mock으로 나올 때 원인을 보려고 넣은 항목. 키 값은 내보내지 않습니다.
    environment = env.EnvironmentName,
    subwayKey = KeyState(opt.Value.SeoulSubwayKey),
    busKey = KeyState(opt.Value.DataGoKrServiceKey),
    useMock = opt.Value.UseMock,
}));

var api = app.MapGroup("/api");

// 역별 도착 예정 열차. 예: /api/subway/강남
api.MapGet("/subway/{station}", async (string station, TransitService svc, CancellationToken ct) =>
{
    station = station.Trim();
    if (station.Length is 0 or > 30) return Results.BadRequest("역 이름을 확인하세요.");
    return Results.Ok(await svc.GetSubwayArrivalsAsync(station, ct));
});

// 노선 위 열차 위치. 예: /api/subway/lines/2호선/positions
api.MapGet("/subway/lines/{line}/positions", async (string line, TransitService svc, CancellationToken ct) =>
{
    line = line.Trim();
    if (line.Length is 0 or > 20) return Results.BadRequest("노선 이름을 확인하세요.");
    return Results.Ok(await svc.GetTrainPositionsAsync(line, ct));
});

// 가까운 서울 버스 정류장. 예: /api/bus/nearby?lat=37.498&lng=127.028&radius=300
api.MapGet("/bus/nearby", async (double lat, double lng, int? radius, TransitService svc, CancellationToken ct) =>
{
    if (lat is < 33 or > 39 || lng is < 124 or > 132) return Results.BadRequest("한국 안의 위도·경도를 넣으세요.");
    return Results.Ok(await svc.GetNearbyStopsAsync(lat, lng, radius ?? 300, ct));
});

// ── 정류장 찾기 (앱의 지도·검색 화면) ──
// 주변 정류장(서울+경기). 예: /api/bus/stops/nearby?lat=37.498&lng=127.028&radius=500
api.MapGet("/bus/stops/nearby", async (double lat, double lng, int? radius, StopFinderService svc, CancellationToken ct) =>
{
    if (lat is < 33 or > 39 || lng is < 124 or > 132) return Results.BadRequest("한국 안의 위도·경도를 넣으세요.");
    return Results.Ok(await svc.NearbyAsync(lat, lng, radius ?? 500, ct));
});

// 정류장 이름 또는 서울 표지판 번호 5자리. 예: /api/bus/stops/search?q=강남역
api.MapGet("/bus/stops/search", async (string? q, StopFinderService svc, CancellationToken ct) =>
{
    q = q?.Trim() ?? "";
    if (q.Length is < 2 or > 30) return Results.BadRequest("정류장 이름은 2~30자로 넣으세요.");
    return Results.Ok(await svc.SearchStopsAsync(q, ct));
});

// 버스 번호로 노선 찾기, 위치를 주면 방면별 가장 가까운 정류장. 예: /api/bus/routes/search?q=146&lat=37.498&lng=127.028
api.MapGet("/bus/routes/search", async (string? q, double? lat, double? lng, StopFinderService svc, CancellationToken ct) =>
{
    q = q?.Trim() ?? "";
    if (q.Length is 0 or > 15) return Results.BadRequest("버스 번호를 넣으세요.");
    if (lat is { } la && lng is { } ln && (la is < 33 or > 39 || ln is < 124 or > 132))
        return Results.BadRequest("한국 안의 위도·경도를 넣으세요.");
    return Results.Ok(await svc.SearchRoutesAsync(q, lat, lng, ct));
});

// 정류장 버스 도착. 예: /api/bus/22009?routes=146,341  /api/bus/200000150?region=gyeonggi
api.MapGet("/bus/{stationId}", async (string stationId, string? region, string? routes, TransitService svc, CancellationToken ct) =>
{
    if (stationId.Length is 0 or > 15 || !stationId.All(char.IsAsciiDigit))
        return Results.BadRequest("정류소 번호는 숫자만 넣습니다. 서울은 정류소 고유번호(예: 22009), 경기는 정류소 ID입니다.");
    var routeList = (routes ?? "").Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
    return Results.Ok(await svc.GetBusArrivalsAsync((region ?? "seoul").ToLowerInvariant(), stationId, routeList, ct));
});

// 개발 PC(Development)에서만: 공공 API 원본 응답을 그대로 보여 줍니다. 항목 이름과 코드값을 확인할 때 씁니다.
// 캐시를 거치지 않으므로 부를 때마다 하루 호출 한도에서 1건씩 빠집니다. 응답에 인증키는 들어 있지 않습니다.
if (app.Environment.IsDevelopment())
{
    var raw = app.MapGroup("/debug/raw");
    raw.MapGet("/subway/{station}", async (string station, LiveSubwaySource src, CancellationToken ct) =>
        Results.Text(await src.GetArrivalsJsonAsync(station.Trim(), ct), "application/json; charset=utf-8"));
    raw.MapGet("/subway/lines/{line}/positions", async (string line, LiveSubwaySource src, CancellationToken ct) =>
        Results.Text(await src.GetPositionsJsonAsync(line.Trim(), ct), "application/json; charset=utf-8"));
    // 정류장 찾기 원본 (서울·경기 각 기능). kind: seoul-pos, seoul-name, seoul-routes, seoul-route-stops,
    // gg-around, gg-name, gg-routes, gg-route-stops. 예: /debug/raw/stops/gg-around?lat=37.498&lng=127.028
    raw.MapGet("/stops/{kind}", async (string kind, double? lat, double? lng, string? q, LiveStopSource src, CancellationToken ct) =>
    {
        src.RejectXml = false;
        double la = lat ?? 37.498, ln = lng ?? 127.028;
        var body = kind switch
        {
            "seoul-pos" => await src.SeoulStopsByPosAsync(la, ln, 500, ct),
            "seoul-name" => await src.SeoulStopsByNameAsync(q ?? "강남역", ct),
            "seoul-routes" => await src.SeoulRoutesAsync(q ?? "146", ct),
            "seoul-route-stops" => await src.SeoulRouteStopsAsync(q ?? "", ct),
            "gg-around" => await src.GyeonggiStopsAroundAsync(la, ln, ct),
            "gg-name" => await src.GyeonggiStopsByKeywordAsync(q ?? "수원역", ct),
            "gg-routes" => await src.GyeonggiRoutesAsync(q ?? "M4403", ct),
            "gg-route-stops" => await src.GyeonggiRouteStopsAsync(q ?? "", ct),
            _ => null,
        };
        if (body is null) return Results.BadRequest("kind를 확인하세요.");
        var type = body.TrimStart().StartsWith('<') ? "application/xml; charset=utf-8" : "application/json; charset=utf-8";
        return Results.Text(body, type);
    });
    raw.MapGet("/bus/nearby", async (double lat, double lng, int? radius, LiveBusSource src, CancellationToken ct) =>
    {
        var body = await src.GetSeoulNearbyRawAsync(lat, lng, Math.Clamp(radius ?? 300, 100, 1000), rejectXml: false, ct);
        var type = body.TrimStart().StartsWith('<') ? "application/xml; charset=utf-8" : "application/json; charset=utf-8";
        return Results.Text(body, type);
    });
    raw.MapGet("/bus/{stationId}", async (string stationId, string? region, LiveBusSource src, CancellationToken ct) =>
    {
        if (!stationId.All(char.IsAsciiDigit)) return Results.BadRequest("정류소 번호는 숫자만 넣습니다.");
        var body = (region ?? "seoul").Equals("gyeonggi", StringComparison.OrdinalIgnoreCase)
            ? await src.GetGyeonggiStationRawAsync(stationId, rejectXml: false, ct)
            : await src.GetSeoulStationRawAsync(stationId, rejectXml: false, ct);
        // data.go.kr은 키 오류를 XML로 주므로 그대로 보여 줍니다.
        var type = body.TrimStart().StartsWith('<') ? "application/xml; charset=utf-8" : "application/json; charset=utf-8";
        return Results.Text(body, type);
    });
}

app.Run();

static string KeyState(string? key) => string.IsNullOrWhiteSpace(key) ? "없음" : "있음";

/// <summary>공공 API 오류는 502, 잘못된 요청은 400으로 돌려줍니다.</summary>
internal sealed class ApiExceptionHandler(IProblemDetailsService problems, ILogger<ApiExceptionHandler> log) : IExceptionHandler
{
    public async ValueTask<bool> TryHandleAsync(HttpContext ctx, Exception ex, CancellationToken ct)
    {
        (int status, string title, string? detail) = ex switch
        {
            UpstreamException u => (StatusCodes.Status502BadGateway, $"공공 API 오류 ({u.Api})", u.Message),
            ArgumentException a => (StatusCodes.Status400BadRequest, "잘못된 요청", a.Message),
            TaskCanceledException or TimeoutException => (StatusCodes.Status504GatewayTimeout, "공공 API 응답 지연", null),
            HttpRequestException => (StatusCodes.Status502BadGateway, "공공 API 연결 실패", null),
            _ => (StatusCodes.Status500InternalServerError, "서버 오류", null),
        };
        // 호출 주소에 인증키가 있으므로 예외 종류와 메시지만 남깁니다.
        log.LogWarning("{Title}: {Type} {Message}", title, ex.GetType().Name, ex is UpstreamException ? ex.Message : "");
        ctx.Response.StatusCode = status;
        return await problems.TryWriteAsync(new()
        {
            HttpContext = ctx,
            ProblemDetails = { Status = status, Title = title, Detail = detail },
        });
    }
}

public partial class Program;
