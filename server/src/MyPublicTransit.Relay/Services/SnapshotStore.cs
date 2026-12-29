using System.IO.Compression;
using System.Text;
using System.Text.Json;
using Microsoft.Extensions.Options;

namespace MyPublicTransit.Relay.Services;

/// <summary>
/// 공공 API 원본 응답과 "이상해요" 기록을 날짜(한국 시각) 폴더에 JSON 한 줄씩 붙여 씁니다.
/// 예: data/snapshots/2026-12-29/subway-arrivals.jsonl, reports.jsonl
/// 지난 날짜는 .jsonl.gz로 압축하고 KeepDays가 지난 폴더는 지웁니다(<see cref="Maintain"/>).
/// 저장에 실패해도 앱 응답에는 영향을 주지 않습니다.
/// </summary>
public sealed class SnapshotStore(IOptions<SnapshotOptions> options, TimeProvider clock, IHostEnvironment env, ILogger<SnapshotStore> log)
{
    private static readonly TimeSpan Kst = TimeSpan.FromHours(9);
    private static readonly JsonSerializerOptions Json = new() { Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping };
    private readonly Lock gate = new();
    private DateOnly reportDay;
    private int reportsToday;
    private long? totalBytes;
    private DateTimeOffset lastWarning = DateTimeOffset.MinValue;

    private SnapshotOptions Opt => options.Value;
    public bool Enabled => Opt.Enabled;

    /// <summary>마지막으로 폴더에 써 봤을 때 됐는지 (null이면 아직 안 써 봄). /health에 보여 줍니다.</summary>
    public bool? Writable { get; private set; }

    public string Root => Path.IsPathRooted(Opt.Directory) ? Opt.Directory : Path.Combine(env.ContentRootPath, Opt.Directory);

    /// <summary>공공 API 원본 응답 한 건. [kind] 예: subway-arrivals, subway-positions. [key]는 역·노선 이름.</summary>
    public void SaveRaw(string kind, string key, string raw)
    {
        if (!Enabled) return;
        var now = clock.GetUtcNow().ToOffset(Kst);
        Append(now, kind, JsonSerializer.Serialize(new { at = now, kind, key, raw }, Json));
    }

    /// <summary>앱의 "이상해요" 기록. 저장했으면 저장 시각, 못 했으면 이유.</summary>
    public (DateTimeOffset? SavedAt, string? Problem) SaveReport(JsonElement report)
    {
        if (!Enabled) return (null, "서버의 기록 기능이 꺼져 있어요.");
        var now = clock.GetUtcNow().ToOffset(Kst);
        lock (gate)
        {
            var today = DateOnly.FromDateTime(now.DateTime);
            if (today != reportDay)
            {
                reportDay = today;
                reportsToday = 0;
            }
            if (reportsToday >= Opt.MaxReportsPerDay) return (null, "오늘 받을 수 있는 기록 수를 넘었어요.");
            reportsToday++;
        }
        return Append(now, "reports", JsonSerializer.Serialize(new { at = now, report }, Json))
            ? (now, null)
            : (null, "서버에 기록을 쓰지 못했어요.");
    }

    private bool Append(DateTimeOffset now, string kind, string line)
    {
        try
        {
            var bytes = Encoding.UTF8.GetBytes(line + "\n");
            lock (gate)
            {
                totalBytes ??= FolderSize();
                if (totalBytes + bytes.Length > (long)Opt.MaxTotalMb * 1024 * 1024)
                {
                    Warn($"기록 폴더가 {Opt.MaxTotalMb}MB를 넘어 저장을 멈췄어요.");
                    return false;
                }
                var dir = Path.Combine(Root, now.ToString("yyyy-MM-dd"));
                Directory.CreateDirectory(dir);
                using (var f = new FileStream(Path.Combine(dir, $"{Safe(kind)}.jsonl"), FileMode.Append, FileAccess.Write, FileShare.Read))
                    f.Write(bytes);
                totalBytes += bytes.Length;
                Writable = true;
            }
            return true;
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            Writable = false;
            Warn($"기록을 쓰지 못했어요 ({ex.GetType().Name}). 폴더 {Root}의 쓰기 권한을 확인하세요.");
            return false;
        }
    }

    /// <summary>지난 날짜 파일을 압축하고 오래된 폴더를 지웁니다. 서버 시작 때와 한 시간마다 부릅니다.</summary>
    public void Maintain()
    {
        if (!Enabled) return;
        try
        {
            // 쓸 수 있는지 먼저 확인합니다 (NAS 폴더 권한 문제를 /health와 로그로 바로 알 수 있게).
            Directory.CreateDirectory(Root);
            var probe = Path.Combine(Root, ".write-test");
            File.WriteAllText(probe, "ok");
            File.Delete(probe);
            Writable = true;

            var today = DateOnly.FromDateTime(clock.GetUtcNow().ToOffset(Kst).DateTime);
            lock (gate)
            {
                foreach (var dir in Directory.GetDirectories(Root))
                {
                    if (!DateOnly.TryParseExact(Path.GetFileName(dir), "yyyy-MM-dd", out var day)) continue;
                    if (day <= today.AddDays(-Math.Max(1, Opt.KeepDays)))
                    {
                        Directory.Delete(dir, recursive: true);
                        continue;
                    }
                    if (day == today) continue;
                    foreach (var file in Directory.GetFiles(dir, "*.jsonl"))
                    {
                        using (var src = File.OpenRead(file))
                        using (var dst = new GZipStream(File.Create(file + ".gz"), CompressionLevel.SmallestSize))
                            src.CopyTo(dst);
                        File.Delete(file);
                    }
                }
                totalBytes = FolderSize();
            }
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            Writable = false;
            Warn($"기록 폴더 {Root}에 쓰거나 정리하지 못했어요 ({ex.GetType().Name}). 폴더 권한을 확인하세요.");
        }
    }

    private long FolderSize() =>
        Directory.Exists(Root) ? new DirectoryInfo(Root).EnumerateFiles("*", SearchOption.AllDirectories).Sum(f => f.Length) : 0;

    private static string Safe(string kind) => new(kind.Where(c => char.IsAsciiLetterOrDigit(c) || c == '-').ToArray());

    private void Warn(string message)
    {
        var now = clock.GetUtcNow();
        if (now - lastWarning < TimeSpan.FromMinutes(10)) return;
        lastWarning = now;
        log.LogWarning("{Message}", message);
    }
}

/// <summary>시작할 때와 한 시간마다 기록 폴더를 정리합니다.</summary>
public sealed class SnapshotMaintenance(SnapshotStore store) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        store.Maintain();
        using var timer = new PeriodicTimer(TimeSpan.FromHours(1));
        while (await timer.WaitForNextTickAsync(stoppingToken)) store.Maintain();
    }
}
