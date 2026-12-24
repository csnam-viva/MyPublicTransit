import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_public_transit/ui/app.dart';

import 'fakes.dart';

final vertical = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;

Future<({FakeApi api, FakeScheduler scheduler})> pumpApp(WidgetTester tester) async {
  final api = FakeApi();
  final scheduler = FakeScheduler();
  final overrides = await testOverrides(api, scheduler: scheduler);
  await tester.pumpWidget(ProviderScope(overrides: overrides.cast(), child: const TransitApp()));
  await tester.pumpAndSettle();
  return (api: api, scheduler: scheduler);
}

void main() {
  testWidgets('지금 갱신 버튼을 누르면 바로 다시 받는다', (tester) async {
    final r = await pumpApp(tester);
    final before = r.api.subwayCalls;
    final busBefore = r.api.busCalls;
    await tester.tap(find.text('지금 갱신'));
    await tester.pumpAndSettle();
    expect(r.api.subwayCalls, before + 1);
    expect(r.api.busCalls, busBefore + 1);
  });

  testWidgets('지하철 탭: 편집에서 역을 지우고 되돌릴 수 있다', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('지하철'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('추가·삭제'));
    await tester.pumpAndSettle();

    expect(find.text('지하철역 편집'), findsOneWidget);
    expect(find.text('강남역 · 2호선'), findsOneWidget);
    expect(find.text('역삼역 · 2호선'), findsOneWidget);

    await tester.tap(find.byTooltip('삭제').first);
    await tester.pumpAndSettle();
    expect(find.text('강남역 · 2호선'), findsNothing);
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(find.text('강남역 · 2호선'), findsOneWidget);

    await tester.tap(find.text('완료'));
    await tester.pumpAndSettle();
    expect(find.text('도착 예정'), findsOneWidget);
  });

  testWidgets('지하철 탭: 편집에서 역을 추가하면 고른 그룹에 들어간다', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('지하철'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('추가·삭제'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('지하철역 추가'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '선릉');
    // 기본은 지금 그룹(출근). 퇴근도 고릅니다.
    await tester.tap(find.widgetWithText(FilterChip, '퇴근').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('추가'));
    await tester.pumpAndSettle();
    expect(find.text('선릉역 · 2호선'), findsOneWidget);
    // 카드의 출근·퇴근 칩이 둘 다 선택됨
    final card = find.ancestor(of: find.text('선릉역 · 2호선'), matching: find.byType(Card));
    final chips = tester.widgetList<FilterChip>(find.descendant(of: card, matching: find.byType(FilterChip)));
    expect(chips.every((c) => c.selected), isTrue);
  });

  testWidgets('버스 탭: 편집에서 퇴근 칩을 눌러 그룹에 넣는다', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('버스'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('추가·삭제'));
    await tester.pumpAndSettle();
    expect(find.text('버스 정류장 편집'), findsOneWidget);
    expect(find.text('정류장 찾기 (지도)'), findsOneWidget);

    FilterChip chip(String name) => tester.widget<FilterChip>(find.widgetWithText(FilterChip, name));
    expect(chip('퇴근').selected, isFalse);
    await tester.tap(find.widgetWithText(FilterChip, '퇴근'));
    await tester.pumpAndSettle();
    expect(chip('퇴근').selected, isTrue);
  });

  testWidgets('지하철 상세: 종 버튼으로 도착 3분 전 알림을 걸고 홈에서 취소한다', (tester) async {
    final r = await pumpApp(tester);
    await tester.tap(find.text('지하철'));
    await tester.pumpAndSettle();

    // 2218 (600초 뒤) 열차의 종 버튼
    await tester.scrollUntilVisible(find.textContaining('2218 ·'), 200, scrollable: vertical);
    final tile = find.ancestor(of: find.textContaining('2218 ·'), matching: find.byType(ListTile));
    final bell = find.descendant(of: tile, matching: find.byTooltip('도착 알림'));
    await tester.drag(vertical, const Offset(0, -150)); // 아래 탭 막대에 가리지 않게
    await tester.pumpAndSettle();
    await tester.tap(bell);
    await tester.pumpAndSettle();
    await tester.tap(find.text('도착 3분 전'));
    await tester.pumpAndSettle();

    expect(r.scheduler.scheduled, hasLength(1));
    final s = r.scheduler.scheduled.values.single;
    expect(s.when, DateTime(2026, 12, 17, 8, 12).add(const Duration(seconds: 600 - 180)));
    expect(s.title, contains('2218'));

    await tester.tap(find.text('홈'));
    await tester.pumpAndSettle();
    expect(find.textContaining('08:19 알림'), findsOneWidget);
    await tester.tap(find.byTooltip('알림 취소'));
    await tester.pumpAndSettle();
    expect(r.scheduler.scheduled, isEmpty);
  });

  testWidgets('홈: 나갈 때 알림은 도착 시각에서 도보 시간을 뺀 시각에 예약된다', (tester) async {
    final r = await pumpApp(tester);
    // 내선: 지금 나가면 탈 수 있는 열차 = 600초 뒤 2218, 도보 5분 → 5분 뒤 알림
    await tester.tap(find.text('나갈 때 알림').first);
    await tester.pumpAndSettle();
    final s = r.scheduler.scheduled.values.single;
    expect(s.when, DateTime(2026, 12, 17, 8, 12).add(const Duration(seconds: 600 - 300)));
    expect(s.body, contains('지금 나가면'));
  });

  testWidgets('버스 상세: 종 버튼으로 나갈 시간 알림', (tester) async {
    final r = await pumpApp(tester);
    await tester.tap(find.text('버스'));
    await tester.pumpAndSettle();
    // 146 첫 버스 720초? 아니요, 180초라 도보 5분 알림은 이미 지남 → 도착 1분 전만 가능
    await tester.tap(find.byTooltip('도착 알림').first);
    await tester.pumpAndSettle();
    expect(find.text('이미 지난 시각이에요'), findsWidgets);
    await tester.tap(find.text('도착 1분 전'));
    await tester.pumpAndSettle();
    expect(r.scheduler.scheduled.values.single.title, contains('146번'));
  });
}
