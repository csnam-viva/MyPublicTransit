using MyPublicTransit.Relay.Parsing;

namespace MyPublicTransit.Relay.Tests;

/// <summary>역 이름을 실시간 API 이름으로 맞추기</summary>
public class StationNameTests
{
    [Theory]
    [InlineData("가산디지털", "가산디지털단지")]
    [InlineData("가산디지털역", "가산디지털단지")]
    [InlineData(" 가산디지털단지 ", "가산디지털단지")]
    [InlineData("구로디지털", "구로디지털단지")]
    [InlineData("강남역", "강남")]
    [InlineData("서울역", "서울")]
    [InlineData("역삼", "역삼")]
    [InlineData("동대문 역사문화공원", "동대문역사문화공원")]
    public void 줄인_이름과_역_글자를_공식_이름으로_바꾼다(string input, string expected) =>
        Assert.Equal(expected, StationNames.Normalize(input));
}
