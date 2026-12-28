import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_public_transit/data/line_stations.dart';
import 'package:my_public_transit/data/storage.dart';
import 'package:my_public_transit/logic/bus_route.dart';
import 'package:my_public_transit/logic/commute.dart';
import 'package:my_public_transit/models/transit.dart';
import 'package:my_public_transit/ui/app.dart';
import 'package:my_public_transit/ui/bus_route_screen.dart';
import 'package:my_public_transit/ui/line_graph.dart' show placeDirectionTrains;
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

Future<FakeApi> pumpApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  final api = FakeApi();
  final overrides = await testOverrides(api);
  await tester.pumpWidget(ProviderScope(overrides: overrides.cast(), child: const TransitApp()));
  await tester.pumpAndSettle();
  return api;
}

RouteStopItem _s(int seq, String id, String dir) => RouteStopItem(
  seq: seq,
  isTurn: false,
  stop: BusStop(region: 'seoul', id: id, name: id, direction: dir),
);

void main() {
  group('즐겨찾기 묶음', () {
    test('예전에 저장한 목록에도 즐겨찾기 묶음이 붙는다', () async {
      SharedPreferences.setMockInitialValues({
        favoritesKey: '[{"id":"commute","name":"출근","items":[]},{"id":"return","name":"퇴근","items":[]}]',
      });
      final groups = loadFavorites(await SharedPreferences.getInstance());
      expect(groups.map((g) => g.id), ['commute', 'return', 'pinned']);
      expect(groups.last.name, '즐겨찾기');
    });
  });

  group('버스 노선지도', () {
    final stops = [_s(1, 'A', '종점'), _s(2, 'B', '종점'), _s(3, 'C', '종점'), _s(4, 'B', '기점')];

    test('같은 정류장이 두 번 나오면 방면이 맞는 쪽', () {
      expect(selectedStopIndex(stops, 'B', direction: '기점'), 3);
      expect(selectedStopIndex(stops, 'B', direction: '종점'), 1);
      expect(selectedStopIndex(stops, 'B'), 1);
      expect(selectedStopIndex(stops, 'Z'), -1);
    });

    test('N번째 전 버스는 내 정류장에서 N줄 앞', () {
      final placed = placeApproachingBuses(3, const [
        BusArrivalItem(message: '', secondsToArrival: 60, stopsAway: 1),
        BusArrivalItem(message: '', secondsToArrival: 600, stopsAway: 7),
      ]);
      expect(placed.map((p) => p.index), [2, 0]); // 7번째 전은 목록 첫 줄에 붙임
    });
  });

  group('노선도 도착 예정 시간', () {
    test('같은 열차번호에 고른 역까지 남은 시간을 붙인다', () {
      final l2 = lineVariants['2호선']!.first;
      final w = directionWindow(l2, '강남', '내선', before: 4)!;
      final arrivals = [
        const SubwayArrival(
          trainNo: '6214',
          lineId: '1002',
          lineName: '2호선',
          direction: '내선',
          destination: '성수',
          message: '',
          arrivalStatus: '',
          secondsToArrival: 90,
        ),
      ];
      final trains = placeDirectionTrains(
        w,
        const [
          TrainPosition(
            trainNo: '6214',
            stationId: '1002000221',
            stationName: '역삼',
            direction: '내선',
            destination: '성수',
            status: '도착',
          ),
        ],
        '내선',
        w.indexWhere((s) => s.name == '강남'),
        label: (no) => displayTrainNo('2호선', no),
        eta: etaByTrain('2호선', arrivals, direction: '내선'),
      );
      expect(trains.single.trainNo, '2214');
      expect(trains.single.etaText, '1분');
    });
  });

  testWidgets('지하철 편집: 연필로 역을 고치면 그룹은 그대로', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('지하철'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('추가·삭제'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('수정').first);
    await tester.pumpAndSettle();
    expect(find.text('지하철역 수정'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '선릉');
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();

    expect(find.text('선릉역 · 2호선'), findsOneWidget);
    expect(find.text('강남역 · 2호선'), findsNothing);
  });

  testWidgets('버스 편집: 별을 누르면 홈 맨 위 즐겨찾기에 나온다', (tester) async {
    await pumpApp(tester);
    expect(find.text('즐겨찾기'), findsNothing);
    await tester.tap(find.text('버스'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('추가·삭제'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('홈 즐겨찾기에 넣기').first);
    await tester.pumpAndSettle();
    expect(find.byTooltip('홈 즐겨찾기에서 빼기'), findsOneWidget);

    await tester.tap(find.text('홈'));
    await tester.pumpAndSettle();
    expect(find.text('즐겨찾기'), findsOneWidget);
  });

  testWidgets('버스: 노선을 누르면 노선지도가 열리고 오는 버스가 보인다', (tester) async {
    final api = await pumpApp(tester);
    await tester.tap(find.text('버스'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('146').last); // 도착 카드
    await tester.pumpAndSettle();

    expect(find.byType(BusRouteScreen), findsOneWidget);
    expect(find.text('146번 노선'), findsOneWidget);
    expect(api.routeStopsCalls, 1);
    expect(find.text('회차'), findsOneWidget);
    // 내 정류장(강남역.신분당선, 상계주공7단지 방면) 도착: 3분 1번째 전, 12분 6번째 전
    expect(find.textContaining('1번째 전', findRichText: true), findsOneWidget);
    expect(find.byIcon(Icons.directions_bus), findsWidgets);
  });
}
