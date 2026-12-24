import 'package:flutter_test/flutter_test.dart';
import 'package:my_public_transit/data/line_stations.dart';
import 'package:my_public_transit/logic/commute.dart';
import 'package:my_public_transit/models/favorites.dart';
import 'package:my_public_transit/models/transit.dart';
import 'package:my_public_transit/ui/line_graph.dart';

SubwayArrival train(String no, String dir, int? sec) => SubwayArrival(
  trainNo: no,
  lineId: '1002',
  lineName: '2호선',
  direction: dir,
  destination: '성수',
  message: '',
  arrivalStatus: '',
  secondsToArrival: sec,
);

void main() {
  test('퇴근 시각 전에는 출근, 이후에는 퇴근 그룹', () {
    const s = AppSettings(returnFromHour: 14);
    expect(autoGroupId(DateTime(2026, 12, 17, 13, 59), s), 'commute');
    expect(autoGroupId(DateTime(2026, 12, 17, 14, 0), s), 'return');
  });

  test('방향별 다음 열차 2대', () {
    final trains = [train('1', '내선', 30), train('2', '외선', 90), train('3', '내선', 300), train('4', '내선', 600)];
    final map = trainsByDirection(trains);
    expect(map['내선']!.map((t) => t.trainNo), ['1', '3']);
    expect(map['외선']!.map((t) => t.trainNo), ['2']);
  });

  test('방향 필터: 내선·상행이 앞, 외선·하행이 뒤', () {
    expect(filterDirections(['외선', '내선'], DirectionFilter.both), ['내선', '외선']);
    expect(filterDirections(['하행', '상행'], DirectionFilter.first), ['상행']);
    expect(filterDirections(['하행', '상행'], DirectionFilter.second), ['하행']);
  });

  test('지금 나가면: 걷는 시간보다 늦게 오는 첫 열차', () {
    final trains = [train('1', '내선', 120), train('2', '내선', 420), train('3', '내선', 310), train('4', '내선', null)];
    expect(catchableTrain(trains, 5)!.trainNo, '3');
    expect(catchableTrain(trains, 8), isNull);
  });

  test('남은 시간 문장', () {
    expect(arrivalText(30, ''), '곧 도착');
    expect(arrivalText(125, ''), '2분');
    expect(arrivalText(null, '전역 도착'), '전역 도착');
    expect(arrivalText(null, ''), '정보 없음');
  });

  test('2호선은 순환선이라 시청 앞뒤가 이어진다', () {
    final line = lineTable['2호선']!;
    expect(line.stations, hasLength(43));
    expect(stationWindow(line, '강남', 3)!.map((s) => s.name), ['삼성', '선릉', '역삼', '강남', '교대', '서초', '방배']);
    expect(stationWindow(line, '시청', 2)!.map((s) => s.name), ['아현', '충정로', '시청', '을지로입구', '을지로3가']);
    expect(stationWindow(line, '없는역', 3), isNull);
  });

  test('2호선 신도림: 내선순환은 대림 쪽에서 와서 문래 쪽으로 간다 (역 행선표시장치와 같게)', () {
    final line = lineTable['2호선']!;
    final inner = directionWindow(line, '신도림', '내선', before: 4)!;
    expect(inner.map((s) => s.name), ['신림', '신대방', '구로디지털단지', '대림', '신도림', '문래']);
    final outer = directionWindow(line, '신도림', '외선', before: 4)!;
    expect(outer.map((s) => s.name), ['합정', '당산', '영등포구청', '문래', '신도림', '대림']);
    // 상왕십리 내선: 신당 → 상왕십리 → 왕십리
    expect(directionWindow(line, '상왕십리', '내선', before: 1)!.map((s) => s.name), ['신당', '상왕십리', '왕십리']);
    // 순환선은 시청에서 이어집니다
    expect(directionWindow(line, '시청', '외선', before: 1)!.map((s) => s.name), ['을지로입구', '시청', '충정로']);
  });

  test('한 방향 그래프: 고른 방향 열차만, 고른 역 왼쪽은 오는 열차', () {
    final line = lineTable['2호선']!;
    final w = directionWindow(line, '신도림', '내선', before: 4)!;
    final sel = w.indexWhere((s) => s.name == '신도림');
    expect(sel, 4);
    TrainPosition pos(String no, String id, String name, String dir, String status) =>
        TrainPosition(trainNo: no, stationId: id, stationName: name, direction: dir, destination: '', status: status);
    final placed = placeDirectionTrains(
      w,
      [
        pos('2384', '1002000232', '구로디지털단지', '내선', '도착'),
        pos('6378', '1002000233', '대림', '내선', '출발'),
        pos('2382', '1002000235', '문래', '내선', '도착'),
        pos('4409', '1002000235', '문래', '외선', '출발'), // 다른 방향: 빠짐
        pos('2001', '1002000201', '시청', '내선', '도착'), // 범위 밖: 빠짐
      ],
      '내선',
      sel,
      label: (no) => displayTrainNo('2호선', no),
    );
    expect(placed.map((t) => t.trainNo), ['2384', '2378', '2382']);
    expect(placed[0].slot, 2);
    expect(placed[0].arriving, isTrue);
    expect(placed[1].slot, 3.5); // 대림을 떠나 신도림 쪽(오른쪽)으로
    expect(placed[1].arriving, isTrue);
    expect(placed[2].slot, 5);
    expect(placed[2].arriving, isFalse);
  });

  test('열차번호: 2호선은 표시장치처럼 2xxx로, 다른 노선은 그대로', () {
    expect(displayTrainNo('2호선', '6378'), '2378');
    expect(displayTrainNo('2호선', '2384'), '2384');
    expect(displayTrainNo('1호선', '6378'), '6378');
    expect(displayTrainNo('2호선', 'K123'), 'K123');
  });

  test('고른 방향만: 내선만이면 내선, 양방향이면 둘 다', () {
    final line = lineTable['2호선']!;
    expect(filterDirections(lineDirections(line), DirectionFilter.first), ['내선']);
    expect(filterDirections(lineDirections(line), DirectionFilter.both), ['내선', '외선']);
    expect(movesForward(lineFor('1호선', '구로')!, '하행'), isTrue);
    expect(movesForward(lineFor('1호선', '구로')!, '상행'), isFalse);
  });
}
