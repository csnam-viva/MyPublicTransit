import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_public_transit/data/line_stations.dart';
import 'package:my_public_transit/logic/commute.dart';
import 'package:my_public_transit/models/favorites.dart';
import 'package:my_public_transit/models/transit.dart';
import 'package:my_public_transit/ui/app.dart';
import 'package:my_public_transit/ui/line_full_screen.dart';
import 'package:my_public_transit/ui/line_graph.dart';

import 'fakes.dart';

SubwayArrival _a(String no, String dir) => SubwayArrival(
  trainNo: no,
  lineId: '1002',
  lineName: '2호선',
  direction: dir,
  destination: '성수',
  message: '',
  arrivalStatus: '',
  secondsToArrival: 60,
);

void main() {
  group('노선 전체 순서', () {
    test('일반 노선: 하행은 순서표 그대로, 상행은 거꾸로', () {
      final gyeongin = lineVariants['1호선']![1];
      final down = travelOrder(gyeongin, '하행');
      final up = travelOrder(gyeongin, '상행');
      expect(down.last.name, '인천');
      expect(up.first.name, '인천');
      expect(directionTabLabel(gyeongin, '하행'), '인천 방면');
      expect(directionTabLabel(gyeongin, '상행'), '${gyeongin.stations.first.name} 방면');
    });

    test('2호선은 고른 역을 가운데 두고 한 바퀴, 내선은 교대 쪽으로 내려간다', () {
      final l2 = lineVariants['2호선']!.first;
      final order = travelOrder(l2, '내선', station: '강남역');
      expect(order.length, l2.stations.length);
      final i = order.indexWhere((s) => s.name == '강남');
      expect(i, l2.stations.length ~/ 2);
      expect(order[i + 1].name, '교대');
      expect(order[i - 1].name, '역삼');
      expect(directionTabLabel(l2, '외선'), '외선순환');
    });
  });

  group('도착 예정 방향 필터', () {
    final trains = [_a('1', '내선'), _a('2', '외선'), _a('3', '내선')];
    final l2 = lineVariants['2호선']!.first;

    test('양방향이면 두 묶음', () {
      final g = arrivalsByChosenDirection(trains, l2, DirectionFilter.both);
      expect(g.map((e) => e.direction), ['내선', '외선']);
      expect(g.first.trains.map((t) => t.trainNo), ['1', '3']);
    });

    test('한 방향만 고르면 그 방향만', () {
      expect(arrivalsByChosenDirection(trains, l2, DirectionFilter.first).single.direction, '내선');
      expect(arrivalsByChosenDirection(trains, l2, DirectionFilter.second).single.direction, '외선');
    });

    test('순서표가 없는 노선도 열차 방향으로 나눈다', () {
      final g = arrivalsByChosenDirection([_a('9', '하행')], null, DirectionFilter.second);
      expect(g.single.direction, '하행');
      expect(g.single.trains.single.trainNo, '9');
    });
  });

  testWidgets('역 상세: 도착 예정을 방향별로 나누고, 그래프를 누르면 노선 전체가 열린다', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final api = FakeApi();
    final overrides = await testOverrides(api);
    await tester.pumpWidget(ProviderScope(overrides: overrides.cast(), child: const TransitApp()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('강남역 · 2호선'));
    await tester.pumpAndSettle();

    expect(find.text('내선순환 · 교대 방면'), findsWidgets); // 그래프 제목 아님(그래프는 그림), 도착 묶음 제목
    expect(find.text('외선순환 · 역삼 방면'), findsWidgets);

    await tester.tap(find.byType(LineGraph).first);
    await tester.pumpAndSettle();

    expect(find.byType(LineFullScreen), findsOneWidget);
    expect(find.text('강남역 · 2호선'), findsOneWidget);
    expect(find.text('내선순환'), findsOneWidget);
    expect(find.text('외선순환'), findsOneWidget);
    // 내선: 역삼에 도착한 2214(오는 열차), 교대를 떠난 2209(지나간 열차)
    expect(find.textContaining('2214'), findsOneWidget);
    expect(find.textContaining('2209'), findsOneWidget);
    // 강남 행에 내선 도착 예정 (90초 = 1분, 600초 = 10분)
    expect(find.text('1분 · 성수행', findRichText: true), findsOneWidget);
    expect(find.text('10분 · 성수행', findRichText: true), findsOneWidget);

    await tester.tap(find.text('외선순환'));
    await tester.pumpAndSettle();
    expect(find.textContaining('2131'), findsOneWidget);
    expect(find.text('곧 도착 · 성수행', findRichText: true), findsOneWidget);
    expect(api.subwayCalls, 1); // 화면을 옮겨도 공공 API를 더 부르지 않음
  });
}
