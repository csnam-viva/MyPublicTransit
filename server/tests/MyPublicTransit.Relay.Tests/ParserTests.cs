using MyPublicTransit.Relay;
using MyPublicTransit.Relay.Parsing;

namespace MyPublicTransit.Relay.Tests;

public class SeoulSubwayParserTests
{
    private static readonly DateTimeOffset Now = new(2026, 12, 16, 8, 0, 30, TimeSpan.FromHours(9));

    [Fact]
    public void 도착정보_남은시간은_데이터생성후_지난시간만큼_줄어든다()
    {
        const string json = """
        { "errorMessage": { "status": 200, "code": "INFO-000" },
          "realtimeArrivalList": [
            { "subwayId": "1002", "updnLine": "외선", "btrainNo": "2131", "bstatnNm": "성수", "barvlDt": "180",
              "recptnDt": "2026-12-16 08:00:00", "arvlMsg2": "3분 후 (교대)", "arvlMsg3": "교대", "arvlCd": "99", "lstcarAt": "1", "ordkey": "11003성수0" },
            { "subwayId": "1002", "updnLine": "내선", "btrainNo": "2214", "bstatnNm": "성수", "barvlDt": "0",
              "recptnDt": "2026-12-16 08:00:10.0", "arvlMsg2": "전역 도착", "arvlMsg3": "역삼", "arvlCd": "5", "btrainSttus": "급행", "ordkey": "01000성수0" }
          ] }
        """;

        var list = SeoulSubwayParser.ParseArrivals(json, Now);

        Assert.Equal(2, list.Count);
        var inner = list[0];
        Assert.Equal("내선", inner.Direction);
        Assert.Equal("전역도착", inner.ArrivalStatus);
        Assert.Null(inner.SecondsToArrival);          // barvlDt 0이면 시간 정보 없음
        Assert.True(inner.IsExpress);
        Assert.Equal("2호선", inner.LineName);

        var outer = list[1];
        Assert.Equal(150, outer.SecondsToArrival);    // 180초 - 지난 30초
        Assert.True(outer.IsLastTrain);
        Assert.Equal(TimeSpan.FromHours(9), outer.ReceivedAt!.Value.Offset);
    }

    [Fact]
    public void 데이터없음은_빈목록()
    {
        const string json = """{ "status": 500, "code": "INFO-200", "message": "해당하는 데이터가 없습니다." }""";
        Assert.Empty(SeoulSubwayParser.ParseArrivals(json, Now));
    }

    [Fact]
    public void 한도초과등_오류코드는_예외()
    {
        const string json = """{ "errorMessage": { "status": 500, "code": "ERROR-337", "message": "일별 트래픽 제한을 넘었습니다." } }""";
        var ex = Assert.Throws<UpstreamException>(() => SeoulSubwayParser.ParseArrivals(json, Now));
        Assert.Contains("ERROR-337", ex.Message);
    }

    [Fact]
    public void 열차위치_2호선은_내선외선으로_표시()
    {
        const string json = """
        { "errorMessage": { "code": "INFO-000" },
          "realtimePositionList": [
            { "subwayId": "1002", "statnId": "1002000222", "statnNm": "강남", "trainNo": "2131", "updnLine": "1", "statnTnm": "성수", "trainSttus": "0", "directAt": "0", "lstcarAt": "0" },
            { "subwayId": "1004", "statnId": "1004000426", "statnNm": "서울", "trainNo": "4100", "updnLine": "0", "statnTnm": "당고개", "trainSttus": "2", "directAt": "1", "lstcarAt": "0" }
          ] }
        """;

        var list = SeoulSubwayParser.ParsePositions(json);

        Assert.Equal("외선", list[0].Direction);
        Assert.Equal("진입", list[0].Status);
        Assert.Equal("상행", list[1].Direction);
        Assert.Equal("출발", list[1].Status);
        Assert.True(list[1].IsExpress);
    }
}

public class BusParserTests
{
    [Theory]
    [InlineData("3분12초후[2번째 전]", 192, 2)]
    [InlineData("5분후[3번째 전]", 300, 3)]
    [InlineData("40초후[1번째 전]", 40, 1)]
    [InlineData("곧 도착", 0, 0)]
    [InlineData("운행종료", null, null)]
    [InlineData("출발대기", null, null)]
    public void 서울버스_도착메시지에서_초와_정거장수를_읽는다(string msg, int? seconds, int? stops)
    {
        Assert.Equal((seconds, stops), BusParser.ParseSeoulMessage(msg));
    }

    [Fact]
    public void 서울버스_저상_혼잡도_막차()
    {
        const string json = """
        { "msgHeader": { "headerCd": "0" },
          "msgBody": { "itemList": [
            { "stNm": "강남역", "rtNm": "146", "busRouteId": "1", "arrmsg1": "곧 도착", "arrmsg2": "운행종료",
              "busType1": "1", "congestion1": "5", "isLast1": "1", "plainNo1": "서울00가0001" },
            { "stNm": "강남역", "rtNm": "341", "arrmsg1": "2분후[1번째 전]", "rerdie_Div1": "4", "reride_Num1": "3" }
          ] } }
        """;

        var (name, routes) = BusParser.ParseSeoul(json);

        Assert.Equal("강남역", name);
        var bus = routes[0].Buses[0];
        Assert.True(bus.IsLowFloor);
        Assert.Equal("혼잡", bus.Congestion);
        Assert.True(bus.IsLastBus);
        Assert.Equal("여유", routes[1].Buses[0].Congestion);   // congestion 대신 재차구분 4
    }

    [Fact]
    public void 서울버스_결과없음과_오류()
    {
        Assert.Empty(BusParser.ParseSeoul("""{ "msgHeader": { "headerCd": "4", "headerMsg": "결과가 없습니다." } }""").Routes);
        Assert.Throws<UpstreamException>(() =>
            BusParser.ParseSeoul("""{ "msgHeader": { "headerCd": "7", "headerMsg": "인증 실패" } }"""));
    }

    [Fact]
    public void 경기버스_목록이_1건이면_객체로_와도_읽는다()
    {
        const string json = """
        { "response": { "msgHeader": { "resultCode": 0 },
          "msgBody": { "busArrivalList":
            { "routeName": 7800, "routeId": 1, "predictTime1": 7, "locationNo1": 4, "lowPlate1": 1,
              "remainSeatCnt1": -1, "crowded1": 3, "predictTime2": "" } } } }
        """;

        var routes = BusParser.ParseGyeonggi(json);

        var r = Assert.Single(routes);
        Assert.Equal("7800", r.RouteName);
        var b = Assert.Single(r.Buses);
        Assert.Equal(420, b.SecondsToArrival);
        Assert.Equal(4, b.StopsAway);
        Assert.True(b.IsLowFloor);
        Assert.Equal("혼잡", b.Congestion);
        Assert.Null(b.RemainingSeats);
    }
}
