import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_public_transit/ui/app.dart';
import 'package:my_public_transit/ui/common.dart';
import 'package:my_public_transit/ui/line_graph.dart';

import 'fakes.dart';

Future<FakeApi> pumpApp(WidgetTester tester, {DateTime? now}) async {
  final api = FakeApi();
  final overrides = await testOverrides(api, now: now);
  await tester.pumpWidget(ProviderScope(overrides: overrides.cast(), child: const TransitApp()));
  await tester.pumpAndSettle();
  return api;
}

/// 화면의 세로 목록 (노선 그래프·칩의 가로 스크롤과 구분)
final vertical = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first;

void main() {
  testWidgets('홈: 출근 그룹, 양방향 열차, 지금 나가면, 내 버스', (tester) async {
    await pumpApp(tester);

    expect(find.text('강남역 · 2호선'), findsOneWidget);
    expect(find.text('내선 · 역삼 방면'), findsOneWidget);
    expect(find.text('외선 · 교대 방면'), findsOneWidget);
    expect(find.text('곧 도착'), findsOneWidget); // 30초
    expect(find.text('6분'), findsOneWidget); // 360초
    expect(find.text('${formatTime(FakeApi.fetched)} 갱신'), findsNWidgets(2));
    expect(find.text('예시 데이터'), findsNWidgets(2));
    // 도보 5분: 내선은 6분 뒤 열차, 외선은 10분 뒤 열차
    expect(find.text('지금 나가면 6분 뒤 성수행을 탈 수 있어요'), findsOneWidget);
    expect(find.text('지금 나가면 10분 뒤 성수행을 탈 수 있어요'), findsOneWidget);
    // 내 버스 146만 (740은 내 버스가 아님)
    expect(find.text('146'), findsOneWidget);
    expect(find.text('740'), findsNothing);
  });

  testWidgets('홈: 오후에는 퇴근 그룹, 버튼으로 출근 그룹을 고를 수 있다', (tester) async {
    await pumpApp(tester, now: DateTime(2026, 12, 17, 18, 0));
    expect(find.text('역삼역 · 2호선'), findsOneWidget);
    await tester.tap(find.text('출근').first);
    await tester.pumpAndSettle();
    expect(find.text('강남역 · 2호선'), findsOneWidget);
  });

  testWidgets('지하철 상세: 노선 그래프와 도착 예정·출발한 열차', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('강남역 · 2호선'));
    await tester.pumpAndSettle();

    expect(find.byType(LineGraph), findsOneWidget);
    expect(find.text('노선 그래프 (전후 3역)'), findsOneWidget);
    expect(find.text('도착 예정'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('출발한 열차'), 200, scrollable: vertical);
    // 도착 목록에 없는 2127(삼성), 2209(서초)는 지나간 열차
    expect(find.textContaining('2127 · 성수행'), findsOneWidget);
    expect(find.textContaining('2209 · 성수행'), findsOneWidget);
  });

  testWidgets('버스 상세: 내 버스만 보기를 끄면 다른 버스도 보인다', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('버스'));
    await tester.pumpAndSettle();

    expect(find.text('146'), findsNWidgets(2)); // 내 버스 칩 + 도착 카드
    expect(find.text('740'), findsNothing);
    expect(find.text('다른 버스 1개는 숨겼어요.'), findsOneWidget);
    expect(find.text('저상'), findsOneWidget);
    expect(find.text('여유'), findsOneWidget);

    await tester.tap(find.text('내 버스만 보기'));
    await tester.pumpAndSettle();
    expect(find.text('740'), findsOneWidget);
  });

  testWidgets('설정: 지하철역을 추가하면 홈에 나오고 저장된다', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('설정'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('지하철역 추가'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '선릉역');
    await tester.tap(find.text('추가'));
    await tester.pumpAndSettle();
    expect(find.text('선릉역 · 2호선'), findsOneWidget);

    await tester.tap(find.text('홈'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('선릉역 · 2호선'), 200, scrollable: vertical);
    expect(find.text('선릉역 · 2호선'), findsOneWidget);
  });

  testWidgets('설정: 가까운 정류장 찾기는 위치를 줄여 보내고 고른 정류장을 채운다', (tester) async {
    final api = await pumpApp(tester);
    await tester.tap(find.text('설정'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('가까운 정류장 찾기'));
    await tester.pumpAndSettle();
    expect(api.nearbyCalls, 1);
    expect(find.text('정류장 22008 · 140m'), findsOneWidget);

    await tester.tap(find.text('강남역'));
    await tester.pumpAndSettle();
    expect(find.text('버스 정류장 추가'), findsWidgets);
    expect(find.widgetWithText(TextField, '22008'), findsOneWidget);
  });
}
