import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_public_transit/ui/app.dart';

import 'fakes.dart';

void main() {
  testWidgets('이상해요: 메모와 지금 화면 목록을 서버에 보낸다', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final api = FakeApi();
    final overrides = await testOverrides(api);
    await tester.pumpWidget(ProviderScope(overrides: overrides.cast(), child: const TransitApp()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('강남역 · 2호선'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('이상해요 · 지금 화면 기록'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('이상해요 · 지금 화면 기록'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '2214가 표시장치와 달라요');
    await tester.tap(find.text('기록'));
    await tester.pumpAndSettle();

    final r = api.reports.single;
    expect(r['station'], '강남');
    expect(r['line'], '2호선');
    expect(r['note'], '2214가 표시장치와 달라요');
    expect((r['arrivals'] as Map)['trains'], hasLength(4));
    expect((r['graphs'] as List), hasLength(2)); // 내선·외선
    expect(jsonEncode(r), contains('"trainNo":"2214"')); // JSON으로 보낼 수 있어야 함
    expect(find.textContaining('기록했어요. NAS 기록 폴더에 남아요.'), findsOneWidget);
  });
}
