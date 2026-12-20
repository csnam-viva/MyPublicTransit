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

  test('그래프 칸: 위 선은 오른쪽, 아래 선은 왼쪽으로 달린다', () {
    // 화면 왼쪽부터 방배(0) … 강남(3) … 삼성(6)
    final stations = stationWindow(lineTable['2호선']!, '강남', 3)!.reversed.toList();
    expect(stations.first.name, '방배');
    final placed = placeTrains(
      stations,
      const [
        TrainPosition(
          trainNo: 'A',
          stationId: '1002000225',
          stationName: '방배',
          direction: '내선',
          destination: '',
          status: '출발',
        ),
        TrainPosition(
          trainNo: 'B',
          stationId: '1002000221',
          stationName: '역삼',
          direction: '외선',
          destination: '',
          status: '출발',
        ),
        TrainPosition(
          trainNo: 'C',
          stationId: '1002000222',
          stationName: '강남',
          direction: '외선',
          destination: '',
          status: '진입',
        ),
        TrainPosition(
          trainNo: 'D',
          stationId: '1002000201',
          stationName: '시청',
          direction: '외선',
          destination: '',
          status: '도착',
        ),
      ],
      {'A'},
    );
    final byNo = {for (final t in placed) t.trainNo: t};
    expect(byNo.containsKey('D'), isFalse); // 범위 밖
    expect(byNo['A']!.upper, isTrue);
    expect(byNo['A']!.slot, 0.5); // 방배를 떠나 서초 쪽(오른쪽)으로
    expect(byNo['A']!.arriving, isTrue);
    expect(byNo['B']!.upper, isFalse);
    expect(byNo['B']!.slot, 3.5); // 역삼(4)을 떠나 강남 쪽(왼쪽)으로
    expect(byNo['C']!.slot, 3.0);
  });
}
