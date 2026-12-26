namespace MyPublicTransit.Relay;

/// <summary>
/// appsettings.json의 "Transit" 구역. 인증키는 이 파일에 쓰지 말고
/// 환경변수(Transit__SeoulSubwayKey)나 user-secrets로 넣습니다.
/// </summary>
public sealed class TransitOptions
{
    public const string Section = "Transit";

    /// <summary>서울 열린데이터광장 실시간 지하철 인증키</summary>
    public string? SeoulSubwayKey { get; set; }

    /// <summary>공공데이터포털(data.go.kr) 일반 인증키 (Decoding 키)</summary>
    public string? DataGoKrServiceKey { get; set; }

    /// <summary>true면 항상 예시 응답, false면 항상 실제 API, 비우면 키가 있을 때만 실제 API</summary>
    public bool? UseMock { get; set; }

    /// <summary>같은 요청을 다시 공공 API로 보내지 않는 시간(초)</summary>
    public int CacheSeconds { get; set; } = 30;

    public int TimeoutSeconds { get; set; } = 10;

    /// <summary>
    /// 서울 실시간 지하철 API를 하루에 부를 최대 횟수. 인증키 하루 한도보다 조금 낮게 둡니다.
    /// 넘으면 다음 날 0시(한국 시각)까지 503으로 답합니다. 0이면 세기만 하고 막지 않습니다.
    /// </summary>
    public int SubwayDailyLimit { get; set; } = 900;

    public bool MockSubway => UseMock ?? string.IsNullOrWhiteSpace(SeoulSubwayKey);
    public bool MockBus => UseMock ?? string.IsNullOrWhiteSpace(DataGoKrServiceKey);
}
