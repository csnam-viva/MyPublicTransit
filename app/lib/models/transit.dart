// 중계 서버가 돌려주는 JSON 모양 (server/src/MyPublicTransit.Relay/Models/Responses.cs와 같음)

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;
int? _int(Object? v) => v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);
String _str(Object? v) => v?.toString() ?? '';
List<Map<String, dynamic>> _list(Object? v) =>
    v is List ? v.whereType<Map<String, dynamic>>().toList() : const [];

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

  factory NearbyStop.fromJson(Map<String, dynamic> j) => NearbyStop(
        arsId: _str(j['arsId']),
        name: _str(j['name']),
        distanceMeters: _int(j['distanceMeters']),
      );
}
