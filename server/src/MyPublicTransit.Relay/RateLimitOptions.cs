namespace MyPublicTransit.Relay;

/// <summary>
/// appsettings.json의 "RateLimit" 구역. 앱 사용자 한 명(IP 하나)이 /api를 너무 자주 부르지 않게 막습니다.
/// Tailscale Funnel에는 호출 제한 기능이 없어서 서버에서 막습니다.
/// </summary>
public sealed class RateLimitOptions
{
    public const string Section = "RateLimit";

    /// <summary>창(WindowSeconds) 하나에 IP 하나가 부를 수 있는 /api 요청 수. 0이면 제한을 끕니다.</summary>
    public int PermitLimit { get; set; } = 120;

    /// <summary>호출 수를 세는 창의 길이(초)</summary>
    public int WindowSeconds { get; set; } = 60;
}
