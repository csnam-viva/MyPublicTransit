import '../models/transit.dart';

/// 노선지도에서 내 정류장의 줄 번호. 같은 정류장이 두 번 나오면(왕복 노선) 방면이 맞는 쪽을 고릅니다. 없으면 -1.
int selectedStopIndex(List<RouteStopItem> stops, String stationId, {String? direction}) {
  final hits = [
    for (final (i, s) in stops.indexed)
      if (s.stop.id == stationId || s.stop.number == stationId) i,
  ];
  if (hits.isEmpty) return -1;
  if (direction != null && direction.isNotEmpty) {
    for (final i in hits) {
      if (stops[i].stop.direction == direction) return i;
    }
  }
  return hits.first;
}

/// 내 정류장으로 오는 버스를 노선지도 줄에 놓습니다. "N번째 전"이면 내 정류장에서 N줄 앞입니다.
/// 공공 API가 이 정류장 도착 정보로 주는 버스(보통 2대)만 알 수 있어 노선 전체 버스가 아닙니다.
List<({int index, BusArrivalItem bus})> placeApproachingBuses(int selected, List<BusArrivalItem> buses) {
  if (selected < 0) return const [];
  return [
    for (final b in buses)
      if (b.secondsToArrival != null || b.stopsAway != null)
        (index: (selected - (b.stopsAway ?? 0)).clamp(0, selected), bus: b),
  ];
}
