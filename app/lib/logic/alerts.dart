import '../models/alert.dart';
import '../models/transit.dart';

/// 새로 받은 지하철 도착 정보로 예상 도착 시각을 고칩니다. 같은 열차 번호를 찾습니다.
/// 열차가 목록에서 사라지면(이미 도착 등) 원래 시각을 그대로 둡니다.
DateTime? subwayDueAt(SubwayArrivals data, String trainNo, DateTime now) {
  for (final t in data.trains) {
    if (t.trainNo == trainNo && t.secondsToArrival != null) {
      return now.add(Duration(seconds: t.secondsToArrival!));
    }
  }
  return null;
}

/// 버스는 차량 번호가 없을 때가 많아, 그 노선 버스 중 지금 정해 둔 시각과 가장 가까운 버스로 맞춥니다.
/// 5분 넘게 차이 나면 다른 버스로 보고 고치지 않습니다.
DateTime? busDueAt(BusArrivals data, String routeName, DateTime current, DateTime now) {
  DateTime? best;
  for (final r in data.routes) {
    if (r.routeName != routeName) continue;
    for (final b in r.buses) {
      final s = b.secondsToArrival;
      if (s == null) continue;
      final due = now.add(Duration(seconds: s));
      if (best == null || (due.difference(current).abs() < best.difference(current).abs())) best = due;
    }
  }
  if (best == null || best.difference(current).inSeconds.abs() > 300) return null;
  return best;
}

/// 시각이 20초 넘게 바뀌었을 때만 다시 예약합니다 (잦은 재예약 방지).
bool dueChanged(DateTime a, DateTime b) => a.difference(b).inSeconds.abs() >= 20;

/// 알림 시각이 2분 넘게 지난 알림은 목록에서 뺍니다.
bool isExpired(ArrivalAlert a, DateTime now) => now.difference(a.notifyAt).inSeconds > 120;
