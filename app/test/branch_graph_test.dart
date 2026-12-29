import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_public_transit/data/storage.dart';
import 'package:my_public_transit/logic/commute.dart';
import 'package:my_public_transit/ui/app.dart';
import 'package:my_public_transit/ui/line_graph.dart';

import 'fakes.dart';

void main() {
  test('신도림 상행은 경부선·경인선 두 갈래, 갈리는 곳 너머 첫 역으로 이름', () {
    final w = directionWindows('1호선', '신도림', '상행', before: 4);
    expect(w.length, 2);
    expect(w.map((e) => e.via), ['가산디지털단지', '구일']);
    // 둘 다 신도림 다음 영등포 방면으로 끝남
    expect(w.every((e) => e.stations.last.name == '영등포'), isTrue);
    expect(w[0].stations.map((s) => s.name), containsAllInOrder(['가산디지털단지', '구로', '신도림']));
    expect(w[1].stations.map((s) => s.name), containsAllInOrder(['구일', '구로', '신도림']));
  });

  test('신도림 하행은 다가오는 쪽이 같아서 그래프 하나', () {
    final w = directionWindows('1호선', '신도림', '하행', before: 4);
    expect(w.single.via, isNull);
    expect(w.single.stations.first.name, '노량진');
  });

  test('구로 하행처럼 지나간 쪽만 갈리면 하나', () {
    expect(directionWindows('1호선', '구로', '하행', before: 4).length, 1);
  });

  test('갈래가 없는 노선은 그대로 하나', () {
    expect(directionWindows('2호선', '강남', '내선', before: 4).single.via, isNull);
  });

  test('5호선 강동 상행도 하남·마천 두 갈래', () {
    final w = directionWindows('5호선', '강동', '상행', before: 4);
    expect(w.map((e) => e.via), ['길동', '둔촌동']);
  });

  testWidgets('신도림 1호선 상세: 하행 1개 + 상행 갈래 2개 그래프', (tester) async {
    final overrides = await testOverrides(
      FakeApi(),
      prefs: {
        favoritesKey:
            '[{"id":"commute","name":"출근","items":[{"type":"subway","station":"신도림","line":"1호선","directions":"both"}]},'
            '{"id":"return","name":"퇴근","items":[]}]',
      },
    );
    await tester.pumpWidget(ProviderScope(overrides: overrides.cast(), child: const TransitApp()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('신도림역 · 1호선'));
    await tester.pumpAndSettle();
    expect(find.byType(LineGraph), findsNWidgets(3));
  });
}
