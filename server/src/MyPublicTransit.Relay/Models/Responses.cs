namespace MyPublicTransit.Relay.Models;

/// <summary>GET /api/subway/{station}</summary>
public sealed record SubwayArrivalsResponse(
    string Station,
    string Source,              // "live" 또는 "mock"
    DateTimeOffset FetchedAt,   // 공공 API에서 받아온 시각 (캐시면 그 시각)
    IReadOnlyList<SubwayArrival> Trains);

public sealed record SubwayArrival(
    string TrainNo,
    string LineId,
    string LineName,
    string Direction,           // 상행·하행, 2호선은 내선·외선
    string? Heading,            // 예: "성수행 - 역삼방면"
    string Destination,         // 종착역
    string Message,             // 예: "3분 후 (교대)"
    string? CurrentLocation,    // 예: "교대"
    string ArrivalCode,
    string ArrivalStatus,       // 진입·도착·출발·전역출발 등
    int? SecondsToArrival,      // recptnDt 기준으로 지난 시간을 뺀 남은 초. 정보가 없으면 null
    bool IsExpress,
    bool IsLastTrain,
    DateTimeOffset? ReceivedAt);

/// <summary>GET /api/subway/lines/{line}/positions</summary>
public sealed record TrainPositionsResponse(
    string Line,
    string Source,
    DateTimeOffset FetchedAt,
    IReadOnlyList<TrainPosition> Trains);

public sealed record TrainPosition(
    string TrainNo,
    string StationId,
    string StationName,
    string Direction,
    string Destination,
    string Status,              // 진입·도착·출발·전역출발
    bool IsExpress,
    bool IsLastTrain,
    DateTimeOffset? ReceivedAt);

/// <summary>GET /api/bus/{stationId}</summary>
public sealed record BusArrivalsResponse(
    string Region,              // "seoul" 또는 "gyeonggi"
    string StationId,
    string? StationName,
    string Source,
    DateTimeOffset FetchedAt,
    IReadOnlyList<BusRouteArrival> Routes);

public sealed record BusRouteArrival(
    string RouteName,
    string? RouteId,
    string? Direction,
    IReadOnlyList<BusArrivalItem> Buses);

public sealed record BusArrivalItem(
    string Message,
    int? SecondsToArrival,
    int? StopsAway,
    string? PlateNo,
    bool IsLowFloor,
    string Congestion,          // 여유·보통·혼잡·매우혼잡·정보없음
    int? RemainingSeats,
    bool IsLastBus);

/// <summary>GET /api/bus/nearby</summary>
public sealed record NearbyStopsResponse(
    string Source,
    IReadOnlyList<NearbyStop> Stops);

public sealed record NearbyStop(
    string ArsId,               // 정류소 고유번호 (버스 도착 조회에 씀)
    string Name,
    int? DistanceMeters,
    double? Latitude,
    double? Longitude);
