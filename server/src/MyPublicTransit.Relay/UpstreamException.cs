namespace MyPublicTransit.Relay;

/// <summary>공공 API가 오류를 돌려줬을 때. 메시지에 인증키나 호출 주소를 넣지 않습니다.</summary>
public sealed class UpstreamException(string api, string message) : Exception(message)
{
    public string Api { get; } = api;
}
