using System.Globalization;
using System.Text.Json;
using MyPublicTransit.Relay.Models;

namespace MyPublicTransit.Relay.Parsing;

/// <summary>
/// 서울 열린데이터광장 실시간 지하철 API(realtimeStationArrival, realtimePosition) 응답 정리.
/// 코드값 의미는 개발 가이드 기준이며, 인증키를 받은 뒤 실제 응답으로 한 번 더 확인해야 합니다.
/// </summary>
public static class SeoulSubwayParser
{
    private static readonly TimeSpan Kst = TimeSpan.FromHours(9);

    private static readonly Dictionary<string, string> LineNames = new()
    {
        ["1001"] = "1호선", ["1002"] = "2호선", ["1003"] = "3호선", ["1004"] = "4호선",
        ["1005"] = "5호선", ["1006"] = "6호선", ["1007"] = "7호선", ["1008"] = "8호선",
        ["1009"] = "9호선", ["1061"] = "중앙선", ["1063"] = "경의중앙선", ["1065"] = "공항철도",
        ["1067"] = "경춘선", ["1075"] = "수인분당선", ["1077"] = "신분당선", ["1081"] = "경강선",
        ["1092"] = "우이신설선", ["1093"] = "서해선", ["1094"] = "신림선", ["1032"] = "GTX-A",
    };

    // arvlCd: 도착 코드 (확인 필요)
    private static readonly Dictionary<string, string> ArrivalCodes = new()
    {
        ["0"] = "진입", ["1"] = "도착", ["2"] = "출발", ["3"] = "전역출발",
        ["4"] = "전역진입", ["5"] = "전역도착", ["99"] = "운행중",
    };

    // trainSttus: 열차 상태 (확인 필요)
    private static readonly Dictionary<string, string> TrainStatus = new()
    {
        ["0"] = "진입", ["1"] = "도착", ["2"] = "출발", ["3"] = "전역출발",
    };

    public static string LineName(string? subwayId) =>
        subwayId is not null && LineNames.TryGetValue(subwayId, out var n) ? n : subwayId ?? "";

    public static IReadOnlyList<SubwayArrival> ParseArrivals(string json, DateTimeOffset now)
    {
        using var doc = JsonDocument.Parse(json);
        var root = doc.RootElement;
        if (!CheckResult(root)) return [];

        var list = new List<(string Sort, SubwayArrival Item)>();
        foreach (var t in root.Obj("realtimeArrivalList").Items())
        {
            var received = ParseKst(t.Str("recptnDt"));
            var baseSeconds = t.Int("barvlDt");
            int? seconds = null;
            if (baseSeconds is > 0)
            {
                // 데이터 생성 시각(recptnDt) 이후 지난 시간만큼 열차가 더 왔다고 보고 뺍니다.
                var elapsed = received is { } r ? (int)Math.Max(0, (now - r).TotalSeconds) : 0;
                seconds = Math.Max(0, baseSeconds.Value - elapsed);
            }

            var code = t.Str("arvlCd") ?? "";
            var item = new SubwayArrival(
                TrainNo: t.Str("btrainNo") ?? "",
                LineId: t.Str("subwayId") ?? "",
                LineName: LineName(t.Str("subwayId")),
                Direction: t.Str("updnLine") ?? "",
                Heading: t.Str("trainLineNm"),
                Destination: t.Str("bstatnNm") ?? "",
                Message: t.Str("arvlMsg2") ?? "",
                CurrentLocation: t.Str("arvlMsg3"),
                ArrivalCode: code,
                ArrivalStatus: ArrivalCodes.TryGetValue(code, out var s) ? s : "",
                SecondsToArrival: seconds,
                IsExpress: (t.Str("btrainSttus") ?? "").Contains("급행"),
                IsLastTrain: t.Str("lstcarAt") == "1",
                ReceivedAt: received);
            list.Add((t.Str("ordkey") ?? "", item));
        }

        return list
            .OrderBy(x => x.Item.LineId, StringComparer.Ordinal)
            .ThenBy(x => x.Item.Direction, StringComparer.Ordinal)
            .ThenBy(x => x.Sort, StringComparer.Ordinal)
            .Select(x => x.Item)
            .ToList();
    }

    public static IReadOnlyList<TrainPosition> ParsePositions(string json)
    {
        using var doc = JsonDocument.Parse(json);
        var root = doc.RootElement;
        if (!CheckResult(root)) return [];

        var list = new List<TrainPosition>();
        foreach (var t in root.Obj("realtimePositionList").Items())
        {
            var isLine2 = t.Str("subwayId") == "1002";
            var updn = t.Str("updnLine");
            var direction = updn switch
            {
                "0" => isLine2 ? "내선" : "상행",
                "1" => isLine2 ? "외선" : "하행",
                _ => updn ?? "",
            };
            var status = t.Str("trainSttus") ?? "";
            list.Add(new TrainPosition(
                TrainNo: t.Str("trainNo") ?? "",
                StationId: t.Str("statnId") ?? "",
                StationName: t.Str("statnNm") ?? "",
                Direction: direction,
                Destination: t.Str("statnTnm") ?? "",
                Status: TrainStatus.TryGetValue(status, out var s) ? s : status,
                IsExpress: t.Str("directAt") is "1" or "7",
                IsLastTrain: t.Str("lstcarAt") == "1",
                ReceivedAt: ParseKst(t.Str("recptnDt"))));
        }
        return list.OrderBy(p => p.StationId, StringComparer.Ordinal).ToList();
    }

    /// <summary>
    /// 정상이면 true, 데이터 없음(INFO-200)이면 false, 그 밖의 오류는 예외.
    /// 오류 정보는 "errorMessage" 안에 오기도 하고 최상위에 오기도 합니다.
    /// </summary>
    private static bool CheckResult(JsonElement root)
    {
        var err = root.Obj("errorMessage") ?? root;
        var code = err.Str("code");
        if (code is null || code == "INFO-000") return true;
        if (code == "INFO-200") return false;
        throw new UpstreamException("seoul-subway", $"{code} {err.Str("message")}".Trim());
    }

    internal static DateTimeOffset? ParseKst(string? text)
    {
        if (string.IsNullOrWhiteSpace(text)) return null;
        string[] formats = ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm:ss.f", "yyyy-MM-dd HH:mm:ss.ff", "yyyy-MM-dd HH:mm:ss.fff"];
        return DateTime.TryParseExact(text.Trim(), formats, CultureInfo.InvariantCulture, DateTimeStyles.None, out var dt)
            ? new DateTimeOffset(dt, Kst)
            : null;
    }
}
