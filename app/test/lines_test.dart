import 'package:flutter_test/flutter_test.dart';
import 'package:my_public_transit/data/line_stations.dart';
import 'package:my_public_transit/logic/commute.dart';
import 'package:my_public_transit/models/favorites.dart';
import 'package:my_public_transit/models/transit.dart';
import 'package:my_public_transit/ui/line_graph.dart';

void main() {
  test('줄인 역 이름은 실시간 API의 공식 이름으로 바뀐다', () {
    expect(officialStation('가산디지털'), '가산디지털단지');
    expect(officialStation('가산디지털역'), '가산디지털단지');
    expect(officialStation('강남역'), '강남');
    expect(officialStation('서울역'), '서울');
    expect(SubwayFavorite.normalizeStation(' 구로디지털 '), '구로디지털단지');
  });

  test('1호선 가산디지털단지는 경부선 갈래에서 찾는다', () {
    final line = lineFor('1호선', '가산디지털')!;
    expect(line.branch, '경부선');
    expect(stationWindow(line, '가산디지털', 2)!.map((s) => s.name), ['신도림', '구로', '가산디지털단지', '독산', '금천구청']);
  });

  test('1호선 개봉은 경인선 갈래, 구로는 첫 갈래', () {
    expect(lineFor('1호선', '개봉')!.branch, '경인선');
    expect(lineFor('1호선', '구로')!.branch, '경부선');
    expect(lineFor('1호선', '없는역'), isNull);
    expect(lineFor('없는선', '구로'), isNull);
  });

  test('3~9호선 순서표에 주요 역이 있다', () {
    expect(lineFor('3호선', '교대'), isNotNull);
    expect(lineFor('4호선', '사당'), isNotNull);
    expect(lineFor('5호선', '마천')!.branch, '마천');
    expect(lineFor('5호선', '하남검단산')!.branch, '하남');
    expect(lineFor('7호선', '가산디지털단지'), isNotNull);
    expect(lineFor('9호선', '신논현'), isNotNull);
    for (final e in lineVariants.entries) {
      for (final v in e.value) {
        expect(v.stations.map((s) => s.key).toSet(), hasLength(v.stations.length), reason: '${e.key} ${v.branch} 중복 역');
      }
    }
  });

  test('역 ID가 없는 노선은 역 이름으로 열차를 놓는다 (괄호 이름도)', () {
    // 1호선 가산디지털단지 상행: 독산 쪽에서 와서 구로 쪽으로
    final line = lineFor('1호선', '가산디지털단지')!;
    final w = directionWindow(line, '가산디지털단지', '상행', before: 2)!;
    expect(w.map((s) => s.name), ['금천구청', '독산', '가산디지털단지', '구로']);
    final placed = placeDirectionTrains(
      w,
      const [
        TrainPosition(
          trainNo: 'K1',
          stationId: '1001080142',
          stationName: '가산디지털단지',
          direction: '상행',
          destination: '',
          status: '도착',
        ),
        TrainPosition(trainNo: 'K2', stationId: 'x', stationName: '독산', direction: '상행', destination: '', status: '출발'),
        TrainPosition(trainNo: 'K3', stationId: 'y', stationName: '구로', direction: '하행', destination: '', status: '출발'),
      ],
      '상행',
      2,
    );
    expect(placed.map((t) => t.trainNo), ['K2', 'K1']);
    expect(placed[0].slot, 1.5);
    expect(placed[1].slot, 2);
    expect(placed.every((t) => t.arriving), isTrue);
    expect(stationKey('쌍용(나사렛대)'), '쌍용');
  });
}
