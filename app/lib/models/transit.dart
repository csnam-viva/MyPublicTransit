// 중계 서버가 돌려주는 JSON 모양 (server/src/MyPublicTransit.Relay/Models/Responses.cs와 같음)

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;
int? _int(Object? v) => v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);
String _str(Object? v) => v?.toString() ?? '';
List<Map<String, dynamic>> _list(Object? v) => v is List ? v.whereType<Map<String, dynamic>>().toList() : const [];

class SubwayArrival {
  const SubwayArrival({
    required this.trainNo,
    required this.lineId,
    required this.lineName,
    required this.direction,
    this.heading,
    required this.destination,
    required this.message,
    this.currentLocation,
    required this.arrivalStatus,
    this.secondsToArrival,
    this.isExpress = false,
    this.isLastTrain = false,
    this.receivedAt,
  });

  final String trainNo;
  final String lineId;
  final String lineName;
  final String direction; // 상행·하행, 2호선은 내선·외선
  final String? heading; // 예: "성수행 - 교대방면"
  final String destination;
  final String message;
  final String? currentLocation;
  final String arrivalStatus;
  final int? secondsToArrival;
  final bool isExpress;
  final bool isLastTrain;
  final DateTime? receivedAt;

  /// "교대방면"처럼 방면만 뽑습니다. 없으면 null.
  String? get towards {
    final h = heading;
    if (h == null) return null;
    final i = h.lastIndexOf('-');
    final part = (i >= 0 ? h.substring(i + 1) : h).trim();
    return part.isEmpty ? null : part.replaceAll('방면', '').trim();
  }

  factory SubwayArrival.fromJson(Map<String, dynamic> j) => SubwayArrival(
    trainNo: _str(j['trainNo']),
    lineId: _str(j['lineId']),
    lineName: _str(j['lineName']),
    direction: _str(j['direction']),
    heading: j['heading'] as String?,
    destination: _str(j['destination']),
    message: _str(j['message']),
    currentLocation: j['currentLocation'] as String?,
    arrivalStatus: _str(j['arrivalStatus']),
    secondsToArrival: _int(j['secondsToArrival']),
    isExpress: j['isExpress'] == true,
    isLastTrain: j['isLastTrain'] == true,
    receivedAt: _date(j['receivedAt']),
  );
}

class SubwayArrivals {
  const SubwayArrivals({required this.station, required this.source, this.fetchedAt, required this.trains});
  final String station;
  final String source;
  final DateTime? fetchedAt;
  final List<SubwayArrival> trains;

  factory SubwayArrivals.fromJson(Map<String, dynamic> j) => SubwayArrivals(
    station: _str(j['station']),
    source: _str(j['source']),
    fetchedAt: _date(j['fetchedAt']),
    trains: _list(j['trains']).map(SubwayArrival.fromJson).toList(),
  );
}

class TrainPosition {
  const TrainPosition({
    required this.trainNo,
    required this.stationId,
    required this.stationName,
    required this.direction,
    required this.destination,
    required this.status,
    this.isExpress = false,
    this.isLastTrain = false,
  });

  final String trainNo;
  final String stationId;
  final String stationName;
  final String direction;
  final String destination;
  final String status; // 진입·도착·출발·전역출발
  final bool isExpress;
  final bool isLastTrain;

  factory TrainPosition.fromJson(Map<String, dynamic> j) => TrainPosition(
    trainNo: _str(j['trainNo']),
    stationId: _str(j['stationId']),
    stationName: _str(j['stationName']),
    direction: _str(j['direction']),
    destination: _str(j['destination']),
    status: _str(j['status']),
    isExpress: j['isExpress'] == true,
    isLastTrain: j['isLastTrain'] == true,
  );
}

class TrainPositions {
  const TrainPositions({required this.line, required this.source, this.fetchedAt, required this.trains});
  final String line;
  final String source;
  final DateTime? fetchedAt;
  final List<TrainPosition> trains;

  factory TrainPositions.fromJson(Map<String, dynamic> j) => TrainPositions(
    line: _str(j['line']),
    source: _str(j['source']),
    fetchedAt: _date(j['fetchedAt']),
    trains: _list(j['trains']).map(TrainPosition.fromJson).toList(),
  );
}

class BusArrivalItem {
  const BusArrivalItem({
    required this.message,
    this.secondsToArrival,
    this.stopsAway,
    this.plateNo,
    this.isLowFloor = false,
    this.congestion = '정보없음',
    this.remainingSeats,
    this.isLastBus = false,
  });

  final String message;
  final int? secondsToArrival;
  final int? stopsAway;
  final String? plateNo;
  final bool isLowFloor;
  final String congestion; // 여유·보통·혼잡·매우혼잡·정보없음
  final int? remainingSeats;
  final bool isLastBus;

  factory BusArrivalItem.fromJson(Map<String, dynamic> j) => BusArrivalItem(
    message: _str(j['message']),
    secondsToArrival: _int(j['secondsToArrival']),
    stopsAway: _int(j['stopsAway']),
    plateNo: j['plateNo'] as String?,
    isLowFloor: j['isLowFloor'] == true,
    congestion: _str(j['congestion']).isEmpty ? '정보없음' : _str(j['congestion']),
    remainingSeats: _int(j['remainingSeats']),
    isLastBus: j['isLastBus'] == true,
  );
}

class BusRouteArrival {
  const BusRouteArrival({required this.routeName, this.routeId, this.direction, required this.buses});
  final String routeName;
  final String? routeId;
  final String? direction;
  final List<BusArrivalItem> buses;

  factory BusRouteArrival.fromJson(Map<String, dynamic> j) => BusRouteArrival(
    routeName: _str(j['routeName']),
    routeId: j['routeId'] as String?,
    direction: j['direction'] as String?,
    buses: _list(j['buses']).map(BusArrivalItem.fromJson).toList(),
  );
}

class BusArrivals {
  const BusArrivals({
    required this.region,
    required this.stationId,
    this.stationName,
    required this.source,
    this.fetchedAt,
    required this.routes,
  });
  final String region;
  final String stationId;
  final String? stationName;
  final String source;
  final DateTime? fetchedAt;
  final List<BusRouteArrival> routes;

  factory BusArrivals.fromJson(Map<String, dynamic> j) => BusArrivals(
    region: _str(j['region']),
    stationId: _str(j['stationId']),
    stationName: j['stationName'] as String?,
    source: _str(j['source']),
    fetchedAt: _date(j['fetchedAt']),
    routes: _list(j['routes']).map(BusRouteArrival.fromJson).toList(),
  );
}

class NearbyStop {
  const NearbyStop({required this.arsId, required this.name, this.distanceMeters});
  final String arsId;
  final String name;
  final int? distanceMeters;

  factory NearbyStop.fromJson(Map<String, dynamic> j) =>
      NearbyStop(arsId: _str(j['arsId']), name: _str(j['name']), distanceMeters: _int(j['distanceMeters']));
}

// ── 정류장 찾기 (지도·검색) ──

double? _double(Object? v) => v is num ? v.toDouble() : (v is String ? double.tryParse(v) : null);
List<String> _strings(Object? v) => v is List ? v.map((e) => e.toString()).toList() : const [];

/// 찾은 정류장. 서울은 id가 정류소 고유번호(5자리), 경기는 정류소 ID입니다.
class BusStop {
  const BusStop({
    required this.region,
    required this.id,
    required this.name,
    this.number,
    this.latitude,
    this.longitude,
    this.distanceMeters,
    this.direction,
  });

  final String region; // "seoul" 또는 "gyeonggi"
  final String id;
  final String name;
  final String? number; // 표지판 번호
  final double? latitude;
  final double? longitude;
  final int? distanceMeters; // 서버가 (줄인 좌표로) 잰 거리
  final String? direction; // 노선 검색에서의 방면

  bool get hasPosition => latitude != null && longitude != null;
  String get regionName => region == 'gyeonggi' ? '경기' : '서울';
  String get key => '$region|$id';

  factory BusStop.fromJson(Map<String, dynamic> j) => BusStop(
    region: _str(j['region']).isEmpty ? 'seoul' : _str(j['region']),
    id: _str(j['id']),
    name: _str(j['name']),
    number: j['number'] as String?,
    latitude: _double(j['latitude']),
    longitude: _double(j['longitude']),
    distanceMeters: _int(j['distanceMeters']),
    direction: j['direction'] as String?,
  );
}

class StopsResult {
  const StopsResult({required this.source, required this.stops, this.warnings = const []});
  final String source;
  final List<BusStop> stops;

  /// 한쪽 지역만 실패했을 때의 안내 (예: 경기 API 활용신청 전)
  final List<String> warnings;

  factory StopsResult.fromJson(Map<String, dynamic> j) => StopsResult(
    source: _str(j['source']),
    stops: _list(j['stops']).map(BusStop.fromJson).where((s) => s.id.isNotEmpty).toList(),
    warnings: _strings(j['warnings']),
  );
}

class RouteMatch {
  const RouteMatch({
    required this.region,
    required this.routeId,
    required this.routeName,
    this.routeType,
    this.start,
    this.end,
    required this.nearestStops,
  });
  final String region;
  final String routeId;
  final String routeName;
  final String? routeType;
  final String? start;
  final String? end;
  final List<BusStop> nearestStops;

  factory RouteMatch.fromJson(Map<String, dynamic> j) => RouteMatch(
    region: _str(j['region']),
    routeId: _str(j['routeId']),
    routeName: _str(j['routeName']),
    routeType: j['routeType'] as String?,
    start: j['start'] as String?,
    end: j['end'] as String?,
    nearestStops: _list(j['nearestStops']).map(BusStop.fromJson).toList(),
  );
}

class RouteSearchResult {
  const RouteSearchResult({required this.source, required this.routes, this.warnings = const []});
  final String source;
  final List<RouteMatch> routes;
  final List<String> warnings;

  factory RouteSearchResult.fromJson(Map<String, dynamic> j) => RouteSearchResult(
    source: _str(j['source']),
    routes: _list(j['routes']).map(RouteMatch.fromJson).toList(),
    warnings: _strings(j['warnings']),
  );
}

/// 노선지도의 정류장 한 곳
class RouteStopItem {
  const RouteStopItem({required this.seq, required this.isTurn, required this.stop});
  final int seq;
  final bool isTurn; // 회차 정류장
  final BusStop stop;

  factory RouteStopItem.fromJson(Map<String, dynamic> j) => RouteStopItem(
    seq: _int(j['seq']) ?? 0,
    isTurn: j['isTurn'] == true,
    stop: BusStop.fromJson(j['stop'] is Map<String, dynamic> ? j['stop'] as Map<String, dynamic> : const {}),
  );
}

/// 노선지도: 노선의 정류장 전체 (순서대로)
class RouteStops {
  const RouteStops({required this.source, required this.region, required this.routeId, required this.stops});
  final String source;
  final String region;
  final String routeId;
  final List<RouteStopItem> stops;

  factory RouteStops.fromJson(Map<String, dynamic> j) => RouteStops(
    source: _str(j['source']),
    region: _str(j['region']),
    routeId: _str(j['routeId']),
    stops: _list(j['stops']).map(RouteStopItem.fromJson).toList()..sort((a, b) => a.seq.compareTo(b.seq)),
  );
}
