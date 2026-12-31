import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_public_transit/models/favorites.dart';
import 'package:my_public_transit/models/transit.dart';
import 'package:my_public_transit/ui/home_screen.dart';

import 'fakes.dart';

/// 노선이 6개인 정류장
class ManyBusApi extends FakeApi {
  @override
  Future<BusArrivals> busArrivals(String region, String stationId) async => BusArrivals.fromJson({
    'region': region,
    'stationId': stationId,
    'stationName': '가산디지털단지역9번출구',
    'source': 'mock',
    'fetchedAt': FakeApi.fetched.toIso8601String(),
    'routes': [
      for (final (i, n) in ['571', '652', '5012', '5528', 'M6660인천', '75부천'].indexed)
        {
          'routeName': n,
          'buses': [
            {'message': '${i + 1}분후', 'secondsToArrival': (i + 1) * 60},
          ],
        },
    ],
  });
}

void main() {
  testWidgets('홈 버스: 3대만 보이고 펼쳐보기로 전체, 접기로 다시 3대', (tester) async {
    final overrides = await testOverrides(ManyBusApi());
    const fav = BusFavorite(region: 'seoul', stationId: '17001', name: '가산디지털단지역9번출구');
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides.cast(),
        child: const MaterialApp(
          home: Scaffold(body: BusHomeCard(fav: fav)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('571'), findsOneWidget);
    expect(find.text('5012'), findsOneWidget);
    expect(find.text('5528'), findsNothing);
    expect(find.text('75부천'), findsNothing);

    await tester.tap(find.text('펼쳐보기 (3개 더)'));
    await tester.pumpAndSettle();
    expect(find.text('5528'), findsOneWidget);
    expect(find.text('M6660인천'), findsOneWidget);
    expect(find.text('75부천'), findsOneWidget);

    await tester.tap(find.text('접기'));
    await tester.pumpAndSettle();
    expect(find.text('75부천'), findsNothing);
  });

  testWidgets('홈 버스: 3대 이하면 펼쳐보기 버튼이 없다', (tester) async {
    final overrides = await testOverrides(FakeApi());
    const fav = BusFavorite(region: 'seoul', stationId: '22009', name: '강남역');
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides.cast(),
        child: const MaterialApp(
          home: Scaffold(body: BusHomeCard(fav: fav)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('146'), findsOneWidget);
    expect(find.text('740'), findsOneWidget);
    expect(find.textContaining('펼쳐보기'), findsNothing);
  });

  testWidgets('홈 지하철: 방향마다 한 줄로 두 열차가 보인다', (tester) async {
    final overrides = await testOverrides(FakeApi());
    const fav = SubwayFavorite(station: '강남', line: '2호선');
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides.cast(),
        child: MaterialApp(
          home: Scaffold(
            body: ListView(children: const [SubwayHomeCard(fav: fav)]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // 방향 이름과 그 방향 열차 두 대가 한 줄(Row)에 함께 있음
    for (final label in ['내선 · 교대 방면', '외선 · 역삼 방면']) {
      final row = find.ancestor(of: find.text(label), matching: find.byType(Row)).first;
      final texts = find.descendant(of: row, matching: find.textContaining('행'));
      expect(texts, findsNWidgets(2), reason: label);
    }
    // 머리줄 + 두 방향 줄. 예전(지금 나가면 줄 포함)은 300 가까이 됐어요
    expect(tester.getSize(find.byType(SubwayHomeCard)).height, lessThan(160));
  });
}
