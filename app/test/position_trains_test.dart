import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_public_transit/models/transit.dart';
import 'package:my_public_transit/ui/app.dart';
import 'package:my_public_transit/ui/line_graph.dart';

import 'fakes.dart';

/// 도착 API에는 없고 위치 API에만 있는 열차(2240, 선릉 출발 → 강남으로 오는 중)를 더한 가짜 API
class _MissingTrainApi extends FakeApi {
  @override
  Future<TrainPositions> trainPositions(String line) async {
    final base = await super.trainPositions(line);
    return TrainPositions(
      line: base.line,
      source: base.source,
      fetchedAt: base.fetchedAt,
      trains: [
        ...base.trains,
        const TrainPosition(
          trainNo: '2240',
          stationId: '1002000220',
          stationName: '선릉',
          direction: '내선',
          destination: '성수',
          status: '출발',
        ),
      ],
    );
  }
}

void main() {
  test('도착 정보에 빠진 오는 열차만 고른다', () {
    const trains = [
      GraphTrain(trainNo: 'A', slot: 1, arriving: true),
      GraphTrain(trainNo: 'B', slot: 2.5, arriving: true),
      GraphTrain(trainNo: 'C', slot: 5, arriving: false),
    ];
    final missing = trainsMissingFromArrivals(trains, {'A'});
    expect(missing.map((t) => t.trainNo), ['B']);
    expect(stationsAway(missing.single, 4), 2); // 2.5 → 4: 역 사이라 올림
    expect(stationsAway(trains.first, 1), 0);
  });

  testWidgets('역 상세 도착 예정에 위치로만 보이는 열차도 몇 역 전으로 나온다', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final overrides = await testOverrides(_MissingTrainApi());
    await tester.pumpWidget(ProviderScope(overrides: overrides.cast(), child: const TransitApp()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('강남역 · 2호선'));
    await tester.pumpAndSettle();

    final vertical = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;
    await tester.scrollUntilVisible(find.textContaining('2240'), 200, scrollable: vertical);
    expect(find.text('2240 · 지금 선릉 출발 · 위치 정보로 표시'), findsOneWidget);
    expect(find.text('2역 전'), findsOneWidget);
  });
}
