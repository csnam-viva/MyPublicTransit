import '../models/favorites.dart';
import '../models/transit.dart';
import '../ui/line_graph.dart';

/// 노선 그래프 한 개 (보고서용)
typedef ReportGraph = ({String direction, String? via, List<String> stations, List<GraphTrain> trains});

/// "이상해요" 기록: 그 순간 앱이 보여 준 것을 서버에 남길 JSON으로 만듭니다.
/// 위치·기기 정보는 넣지 않습니다. 서버는 같은 시각의 공공 API 원본을 따로 보관하므로 둘을 맞춰 보면 됩니다.
Map<String, dynamic> buildSubwayReport({
  required SubwayFavorite fav,
  required DateTime appTime,
  String note = '',
  SubwayArrivals? arrivals,
  TrainPositions? positions,
  List<ReportGraph> graphs = const [],
  List<({GraphTrain train, int away})> missing = const [],
}) => {
  'kind': 'subway',
  'appTime': appTime.toIso8601String(),
  'station': fav.station,
  'line': fav.line,
  'directions': fav.directions.name,
  if (note.trim().isNotEmpty) 'note': note.trim(),
  'arrivals': arrivals == null
      ? null
      : {
          'fetchedAt': arrivals.fetchedAt?.toIso8601String(),
          'source': arrivals.source,
          'trains': [
            for (final t in arrivals.trains)
              {
                'trainNo': t.trainNo,
                'line': t.lineName,
                'direction': t.direction,
                'destination': t.destination,
                'message': t.message,
                'secondsToArrival': t.secondsToArrival,
                'express': t.isExpress,
              },
          ],
        },
  'positionsFetchedAt': positions?.fetchedAt?.toIso8601String(),
  'graphs': [
    for (final g in graphs)
      {
        'direction': g.direction,
        'via': g.via,
        'stations': g.stations,
        'trains': [for (final t in g.trains) _train(t, g.stations)],
      },
  ],
  'positionOnly': [
    for (final m in missing) {..._train(m.train, null), 'stationsAway': m.away},
  ],
};

Map<String, dynamic> _train(GraphTrain t, List<String>? stations) => {
  'trainNo': t.trainNo,
  'slot': t.slot,
  if (stations != null && stations.isNotEmpty) 'near': stations[t.slot.round().clamp(0, stations.length - 1)],
  'station': t.position?.stationName,
  'status': t.position?.status,
  'destination': t.position?.destination,
  'arriving': t.arriving,
  'etaSeconds': t.etaSeconds,
};
