namespace MyPublicTransit.Relay;

/// <summary>
/// appsettings.json의 "Snapshot" 구역. 앱 화면이 실제와 다를 때 나중에 원인을 보려고
/// 서울 지하철 공공 API 원본 응답과 앱의 "이상해요" 기록을 날짜별 파일로 잠깐 보관합니다.
/// 응답에는 인증키가 들어 있지 않고, 위치가 들어가는 버스 주변 검색은 저장하지 않습니다.
/// </summary>
public sealed class SnapshotOptions
{
    public const string Section = "Snapshot";

    /// <summary>true면 저장합니다. NAS compose에서 켭니다.</summary>
    public bool Enabled { get; set; }

    /// <summary>저장 폴더. 상대 경로면 서버 폴더(/app) 기준입니다. NAS는 server/nas/data를 /app/data로 연결합니다.</summary>
    public string Directory { get; set; } = "data/snapshots";

    /// <summary>오늘을 포함해 며칠치를 남길지. 지난 날짜 파일은 gzip으로 압축합니다.</summary>
    public int KeepDays { get; set; } = 3;

    /// <summary>폴더 전체가 이 크기(MB)를 넘으면 더 저장하지 않습니다.</summary>
    public int MaxTotalMb { get; set; } = 500;

    /// <summary>하루에 받는 "이상해요" 기록 수</summary>
    public int MaxReportsPerDay { get; set; } = 300;

    /// <summary>"이상해요" 기록 한 건의 최대 크기(바이트)</summary>
    public int MaxReportBytes { get; set; } = 64 * 1024;
}
