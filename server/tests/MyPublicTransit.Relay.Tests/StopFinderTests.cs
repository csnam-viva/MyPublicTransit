using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using Microsoft.AspNetCore.Mvc.Testing;
using MyPublicTransit.Relay.Parsing;

namespace MyPublicTransit.Relay.Tests;

/// <summary>정류장 찾기 (지도·검색) — 예시 응답으로 확인</summary>
public class StopFinderTests(WebApplicationFactory<Program> factory) : IClassFixture<WebApplicationFactory<Program>>
{
    private HttpClient Client => factory.WithWebHostBuilder(b => b.UseSetting("Transit:UseMock", "true")).CreateClient();

    [Fact]
    public async Task 주변_정류장은_서울과_경기를_거리순으로_합치고_경기_API의_서울_정류장은_뺀다()
    {
        var json = await Client.GetFromJsonAsync<JsonElement>("/api/bus/stops/nearby?lat=37.4979&lng=127.0276&radius=500");
        var stops = json.GetProperty("stops").EnumerateArray().ToList();
        Assert.Equal(4, stops.Count);   // 서울 3 + 경기 1 (경기 응답의 서울 정류장 '신논현역.주류성'은 뺌)
        Assert.Equal("22009", stops[0].GetProperty("id").GetString());
        Assert.Contains(stops, s => s.GetProperty("region").GetString() == "gyeonggi" && s.GetProperty("id").GetString() == "228000710");
        Assert.DoesNotContain(stops, s => s.GetProperty("name").GetString() == "신논현역.주류성");
        var d = stops.Select(s => s.GetProperty("distanceMeters").GetInt32()).ToList();
        Assert.Equal(d.Order().ToList(), d);
        Assert.Empty(json.GetProperty("warnings").EnumerateArray());
    }

    [Fact]
    public async Task 반경보다_먼_정류장은_뺀다()
    {
        var json = await Client.GetFromJsonAsync<JsonElement>("/api/bus/stops/nearby?lat=37.4979&lng=127.0276&radius=100");
        Assert.All(json.GetProperty("stops").EnumerateArray(), s => Assert.True(s.GetProperty("distanceMeters").GetInt32() <= 100));
    }

    [Fact]
    public async Task 이름으로_찾기()
    {
        var json = await Client.GetFromJsonAsync<JsonElement>("/api/bus/stops/search?q=" + Uri.EscapeDataString("강남역"));
        var stops = json.GetProperty("stops").EnumerateArray().ToList();
        Assert.Equal("22009", stops[0].GetProperty("id").GetString());
        Assert.Equal(37.4979, stops[0].GetProperty("latitude").GetDouble());
    }

    [Fact]
    public async Task 서울_표지판_번호_5자리로_찾기()
    {
        var json = await Client.GetFromJsonAsync<JsonElement>("/api/bus/stops/search?q=22009");
        var first = json.GetProperty("stops")[0];
        Assert.Equal("seoul", first.GetProperty("region").GetString());
        Assert.Equal("강남역.신분당선", first.GetProperty("name").GetString());
    }

    [Fact]
    public async Task 버스_번호로_찾으면_같은_번호가_먼저이고_방면별_가까운_정류장이_붙는다()
    {
        var json = await Client.GetFromJsonAsync<JsonElement>("/api/bus/routes/search?q=146&lat=37.4979&lng=127.0276");
        var routes = json.GetProperty("routes").EnumerateArray().ToList();
        Assert.Equal("146", routes[0].GetProperty("routeName").GetString());
        Assert.Equal("간선", routes[0].GetProperty("routeType").GetString());
        var near = routes[0].GetProperty("nearestStops").EnumerateArray().ToList();
        Assert.Equal(2, near.Count);    // 강남역 방면, 상계주공7단지 방면
        Assert.Equal(["강남역", "상계주공7단지"], near.Select(s => s.GetProperty("direction").GetString()!).Order().ToArray());

        // 경기 노선이 서울 정류장에 서면 서울 정류장 번호로 바뀐다
        var m4403 = routes.Single(r => r.GetProperty("routeName").GetString() == "M4403");
        var stops = m4403.GetProperty("nearestStops").EnumerateArray().ToList();
        Assert.Contains(stops, s => s.GetProperty("region").GetString() == "seoul" && s.GetProperty("id").GetString() == "22009");
    }

    [Fact]
    public async Task 위치가_없으면_가까운_정류장은_비어_있다()
    {
        var json = await Client.GetFromJsonAsync<JsonElement>("/api/bus/routes/search?q=146");
        Assert.All(json.GetProperty("routes").EnumerateArray(), r => Assert.Empty(r.GetProperty("nearestStops").EnumerateArray()));
    }

    [Theory]
    [InlineData("/api/bus/stops/search?q=a")]
    [InlineData("/api/bus/routes/search?q=")]
    [InlineData("/api/bus/stops/nearby?lat=0&lng=0")]
    public async Task 잘못된_요청은_400(string url)
    {
        var res = await Client.GetAsync(url);
        Assert.Equal(HttpStatusCode.BadRequest, res.StatusCode);
    }

    [Fact]
    public void 경기_오류_코드는_예외()
    {
        const string json = """{"response":{"msgHeader":{"resultCode":30,"resultMessage":"SERVICE KEY IS NOT REGISTERED"},"msgBody":null}}""";
        var e = Assert.Throws<UpstreamException>(() => StopParser.GyeonggiStops(json, "busStationAroundList", true));
        Assert.Contains("30", e.Message);
    }

    [Fact]
    public void 결과_없음은_빈_목록()
    {
        Assert.Empty(StopParser.SeoulByName("""{"msgHeader":{"headerCd":"4","headerMsg":"결과없음"},"msgBody":{"itemList":null}}"""));
        Assert.Empty(StopParser.GyeonggiRoutes("""{"response":{"msgHeader":{"resultCode":4},"msgBody":null}}"""));
    }

    [Fact]
    public void 거리_계산()
    {
        // 강남역 → 신논현역 약 730m
        var d = StopParser.DistanceMeters(37.4979, 127.0276, 37.5045, 127.0250);
        Assert.InRange(d, 700, 780);
    }

    [Fact]
    public void 경기_노선_정류장은_회차_전후로_방면을_붙인다()
    {
        const string json = """
        {"response":{"msgHeader":{"resultCode":0},"msgBody":{"busRouteStationList":[
          {"stationId":1,"stationName":"A","x":127.1,"y":37.1,"stationSeq":1,"turnYn":"N"},
          {"stationId":2,"stationName":"B","x":127.2,"y":37.2,"stationSeq":2,"turnYn":"Y"},
          {"stationId":3,"stationName":"C","x":127.3,"y":37.3,"stationSeq":3,"turnYn":"N"}]}}}
        """;
        var stops = StopParser.GyeonggiRouteStops(json);
        Assert.Equal(["B", "A", "A"], stops.Select(s => s.Stop.Direction!).ToArray());
    }
}

public class RouteStopsTests(WebApplicationFactory<Program> factory) : IClassFixture<WebApplicationFactory<Program>>
{
    private HttpClient Client => factory.WithWebHostBuilder(b => b.UseSetting("Transit:UseMock", "true")).CreateClient();

    [Fact]
    public async Task 서울_노선의_정류장을_순서대로()
    {
        var json = await Client.GetFromJsonAsync<JsonElement>("/api/bus/routes/seoul/100100025/stops");
        var stops = json.GetProperty("stops").EnumerateArray().ToList();
        Assert.Equal(4, stops.Count);
        Assert.Equal([40, 41, 42, 43], stops.Select(s => s.GetProperty("seq").GetInt32()));
        Assert.Equal("22009", stops[1].GetProperty("stop").GetProperty("id").GetString());
        Assert.True(stops[1].GetProperty("isTurn").GetBoolean());
    }

    [Fact]
    public async Task 경기_노선도_된다()
    {
        var json = await Client.GetFromJsonAsync<JsonElement>("/api/bus/routes/gyeonggi/234000026/stops");
        Assert.Equal(4, json.GetProperty("stops").GetArrayLength());
    }

    [Theory]
    [InlineData("/api/bus/routes/busan/1/stops")]
    [InlineData("/api/bus/routes/seoul/12a/stops")]
    public async Task 잘못된_요청은_400(string url) =>
        Assert.Equal(HttpStatusCode.BadRequest, (await Client.GetAsync(url)).StatusCode);
}
