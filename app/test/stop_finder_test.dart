import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_public_transit/models/favorites.dart';
import 'package:my_public_transit/models/transit.dart';
import 'package:my_public_transit/state/providers.dart';
import 'package:my_public_transit/ui/stop_finder_screen.dart';

import 'fakes.dart';

Future<ProviderContainer> pumpFinder(WidgetTester tester, {bool locationFails = false}) async {
  final api = FakeApi();
  final overrides = await testOverrides(
    api,
    location: locationFails ? () async => throw Exception('위치 권한을 허용하지 않았어요.') : null,
  );
  final container = ProviderContainer(overrides: overrides.cast());
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: StopFinderScreen(initialGroups: {'commute'})),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

List<FavoriteItem> group(ProviderContainer c, String id) =>
    c.read(favoritesProvider).firstWhere((g) => g.id == id).items;

void main() {
  test('정류장 JSON 읽기', () {
    final r = StopsResult.fromJson({
      'source': 'live',
      'stops': [
        {
          'region': 'gyeonggi',
          'id': '200000078',
          'name': '수원역',
          'number': '02-158',
          'latitude': 37.26,
          'longitude': 127.0,
        },
        {'region': 'seoul', 'id': '', 'name': '번호 없음'},
      ],
      'warnings': ['경기: 오류'],
    });
    expect(r.stops, hasLength(1));
    expect(r.stops.first.regionName, '경기');
    expect(r.stops.first.hasPosition, isTrue);
    expect(r.warnings, ['경기: 오류']);
  });

  testWidgets('내 주변: 내 위치에서 가까운 순으로 보이고, 골라서 노선과 그룹을 정해 추가한다', (tester) async {
    final c = await pumpFinder(tester);
    // 앱 안에서 정확한 위치로 다시 잰 거리순: 22009(강남역.신분당선)가 먼저
    final names = tester.widgetList<ListTile>(find.byType(ListTile)).map((t) => (t.title as Text).data).toList();
    expect(names.take(2), ['강남역.신분당선', '강남역']);
    expect(find.text('내 위치에서 가까운 순 · 3곳'), findsOneWidget);

    await tester.tap(find.text('강남역.신분당선'));
    await tester.pumpAndSettle();
    // 이 정류장에 오는 노선(가짜 도착 정보: 146, 740)
    await tester.tap(find.widgetWithText(FilterChip, '740'));
    await tester.tap(find.widgetWithText(FilterChip, '퇴근'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('즐겨찾기에 추가'));
    await tester.pumpAndSettle();

    final added = group(c, 'return').whereType<BusFavorite>().single;
    expect(added.stationId, '22009');
    expect(added.routes, ['740']);
    // 출근에는 원래 22009가 있었으므로 하나만 있음
    expect(group(c, 'commute').whereType<BusFavorite>().where((b) => b.stationId == '22009'), hasLength(1));
  });

  testWidgets('버스 번호: 방면별 가까운 정류장을 고르면 그 버스가 체크되어 있다', (tester) async {
    final c = await pumpFinder(tester);
    await tester.tap(find.text('버스 번호'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '146');
    await tester.tap(find.text('찾기'));
    await tester.pumpAndSettle();

    expect(find.text('강남역 방면 · 서울 22009'), findsOneWidget);
    expect(find.text('상계주공7단지 방면 · 서울 22008'), findsOneWidget);

    await tester.tap(find.text('상계주공7단지 방면 · 서울 22008'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilterChip>(find.widgetWithText(FilterChip, '146')).selected, isTrue);
    await tester.tap(find.text('즐겨찾기에 추가'));
    await tester.pumpAndSettle();
    final added = group(c, 'commute').whereType<BusFavorite>().firstWhere((b) => b.stationId == '22008');
    expect(added.routes, ['146']);
  });

  testWidgets('정류장 검색: 이름으로 찾는다', (tester) async {
    await pumpFinder(tester);
    await tester.tap(find.text('정류장 검색'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '강남역');
    await tester.tap(find.text('찾기'));
    await tester.pumpAndSettle();
    expect(find.text('강남역12번출구'), findsOneWidget);
  });

  testWidgets('위치를 못 읽으면 안내하고 서울시청 근처에서 찾는다', (tester) async {
    await pumpFinder(tester, locationFails: true);
    expect(find.textContaining('위치 권한을 허용하지 않았어요.'), findsOneWidget);
    expect(find.text('다시 읽기'), findsOneWidget);
    expect(find.text('지도 가운데에서 가까운 순 · 3곳'), findsOneWidget);
  });
}
