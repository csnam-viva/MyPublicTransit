import '../data/line_stations.dart';
import '../models/favorites.dart';
import '../models/transit.dart';

/// 시간으로 출근·퇴근 그룹을 고릅니다. 사용자가 직접 고르면 그것을 씁니다.
String autoGroupId(DateTime now, AppSettings s) => now.hour >= s.returnFromHour ? 'return' : 'commute';

/// 방향별로 묶고 각 방향에서 먼저 오는 열차 [count]대씩
Map<String, List<SubwayArrival>> trainsByDirection(List<SubwayArrival> trains, {int count = 2, String? line}) {
  final map = <String, List<SubwayArrival>>{};
  for (final t in trains) {
    if (line != null && t.lineName.isNotEmpty && t.lineName != line) continue;
    (map[t.direction] ??= []).add(t);
  }
  for (final e in map.entries) {
    if (e.value.length > count) map[e.key] = e.value.sublist(0, count);
  }
  return map;
}

/// 방향 필터: first = 정렬했을 때 앞 방향(내선·상행), second = 뒤 방향(외선·하행)
List<String> filterDirections(Iterable<String> directions, DirectionFilter f) {
  final sorted = directions.toList()..sort(_directionOrder);
  return switch (f) {
    DirectionFilter.both => sorted,
    DirectionFilter.first => sorted.take(1).toList(),
    DirectionFilter.second => sorted.skip(1).take(1).toList(),
  };
}

int _directionOrder(String a, String b) => _rank(a).compareTo(_rank(b));
int _rank(String d) => switch (d) {
  '내선' || '상행' => 0,
  '외선' || '하행' => 1,
  _ => 2,
};

/// 지금 나가면 탈 수 있는 첫 열차: 도착까지 남은 시간이 걷는 시간 이상인 열차 중 가장 빠른 것
SubwayArrival? catchableTrain(Iterable<SubwayArrival> trains, int walkMinutes) {
  SubwayArrival? best;
  for (final t in trains) {
    final s = t.secondsToArrival;
    if (s == null || s < walkMinutes * 60) continue;
    if (best == null || s < best.secondsToArrival!) best = t;
  }
  return best;
}

/// 남은 시간 문장. 초 정보가 없으면 API 메시지를 그대로 씁니다.
String arrivalText(int? seconds, String fallback) {
  if (seconds == null) return fallback.isEmpty ? '정보 없음' : fallback;
  if (seconds < 60) return '곧 도착';
  return '${seconds ~/ 60}분';
}

/// 노선 그래프에 그릴 역: 지정 역 앞뒤 [range]역. 순환선이면 끝에서 이어집니다.
/// 순서표에 없는 역이면 null.
List<LineStation>? stationWindow(LineInfo line, String station, int range) {
  final key = stationKey(officialStation(station));
  final idx = line.stations.indexWhere((s) => s.key == key);
  if (idx < 0) return null;
  final n = line.stations.length;
  final result = <LineStation>[];
  for (var i = idx - range; i <= idx + range; i++) {
    if (line.isLoop) {
      result.add(line.stations[(i % n + n) % n]);
    } else if (i >= 0 && i < n) {
      result.add(line.stations[i]);
    }
  }
  return result;
}

/// 이 방향 열차가 순서표에서 index가 커지는 쪽으로 달리면 true.
/// 2호선: 내선순환은 시청 → 을지로입구 → … → 대림 → 신도림 → 문래 (index 커짐), 외선은 반대.
/// 그 밖의 노선: 순서표가 상행 끝부터라 하행이 index 커지는 쪽, 상행이 작아지는 쪽.
bool movesForward(LineInfo line, String direction) => line.isLoop ? direction == '내선' : direction == '하행';

/// 노선의 두 방향 이름 (앞 = 내선·상행)
List<String> lineDirections(LineInfo line) => line.isLoop ? const ['내선', '외선'] : const ['상행', '하행'];

/// 방향 이름을 화면용으로: 내선 → 내선순환
String directionTitle(String d) => switch (d) {
  '내선' => '내선순환',
  '외선' => '외선순환',
  _ => d,
};

/// 한 방향 그래프의 역. 왼쪽에서 오른쪽이 열차가 달리는 순서이고,
/// 다가오는 쪽 [before]역, 지나간 쪽 [after]역을 넣습니다. 순서표에 없는 역이면 null.
List<LineStation>? directionWindow(
  LineInfo line,
  String station,
  String direction, {
  required int before,
  int after = 1,
}) {
  final key = stationKey(officialStation(station));
  final idx = line.stations.indexWhere((s) => s.key == key);
  if (idx < 0) return null;
  final step = movesForward(line, direction) ? 1 : -1;
  final n = line.stations.length;
  final result = <LineStation>[];
  for (var k = -before; k <= after; k++) {
    final i = idx + k * step;
    if (line.isLoop) {
      result.add(line.stations[(i % n + n) % n]);
    } else if (i >= 0 && i < n) {
      result.add(line.stations[i]);
    }
  }
  return result;
}

/// 2호선 열차번호를 역 행선표시장치와 같게 보여 줍니다.
/// 서울시 API는 2호선 번호의 첫 자리를 2가 아닌 숫자(3·4·6·8 등)로 줄 때가 있는데,
/// 표시장치는 같은 열차를 2xxx로 보여 줍니다(2026-12-24 신도림: API 6378 = 표시장치 2378).
/// 뒤 세 자리는 같습니다. 다른 노선은 그대로 둡니다.
String displayTrainNo(String line, String trainNo) {
  if (line == '2호선' && RegExp(r'^\d{4}$').hasMatch(trainNo)) {
    return '2${trainNo.substring(1)}';
  }
  return trainNo;
}
