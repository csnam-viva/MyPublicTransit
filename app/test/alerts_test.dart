import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_public_transit/data/storage.dart';
import 'package:my_public_transit/logic/alerts.dart';
import 'package:my_public_transit/logic/widget_content.dart';
import 'package:my_public_transit/models/alert.dart';
import 'package:my_public_transit/models/favorites.dart';
import 'package:my_public_transit/models/transit.dart';
import 'package:my_public_transit/state/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

final now = DateTime(2026, 12, 17, 8, 12);

ArrivalAlert alert({int lead = 3, AlertMode mode = AlertMode.arrival, DateTime? due}) => ArrivalAlert(
  id: 1,
  kind: 'subway',
  stationKey: '강남',
  targetKey: '2214',
  title: '강남 외선 2214 성수행',
  dueAt: due ?? now.add(const Duration(minutes: 10)),
  leadMinutes: lead,
  mode: mode,
);

Future<ProviderContainer> container(
  FakeApi api,
  FakeScheduler scheduler, {
  Map<String, Object> prefs = const {},
}) async {
  final overrides = await testOverrides(api, scheduler: scheduler, prefs: prefs);
  return ProviderContainer(overrides: overrides.cast());
}

void main() {
  group('알림 계산', () {
    test('알림 시각 = 도착 시각 - 미리 알릴 분, JSON으로 저장했다가 읽힌다', () {
      final a = alert(lead: 3);
      expect(a.notifyAt, now.add(const Duration(minutes: 7)));
      final back = ArrivalAlert.fromJson(a.toJson())!;
      expect(back.notifyAt.isAtSameMomentAs(a.notifyAt), isTrue);
      expect(back.mode, AlertMode.arrival);
      expect(alert(mode: AlertMode.leave, lead: 5).body, contains('지금 나가면'));
    });

    test('같은 열차 번호로 도착 시각을 고친다', () async {
      final data = await FakeApi().subwayArrivals('강남');
      expect(subwayDueAt(data, '2214', now), now.add(const Duration(seconds: 90)));
      expect(subwayDueAt(data, '9999', now), isNull);
    });

    test('버스는 정해 둔 시각과 가장 가까운 버스로 맞추고, 5분 넘게 다르면 고치지 않는다', () async {
      final data = await FakeApi().busArrivals('seoul', '22009');
      // 146: 180초, 720초
      final current = now.add(const Duration(seconds: 200));
      expect(busDueAt(data, '146', current, now), now.add(const Duration(seconds: 180)));
      final later = now.add(const Duration(seconds: 600)); // 첫 버스(180초)보다 둘째(720초)가 가까움
      expect(busDueAt(data, '146', later, now), now.add(const Duration(seconds: 720)));
      expect(busDueAt(data, '146', now.add(const Duration(seconds: 1500)), now), isNull);
      expect(busDueAt(data, '없음', current, now), isNull);
    });

    test('알림 시각이 2분 넘게 지나면 만료', () {
      final a = alert(lead: 3, due: now); // 알림 시각 = now - 3분
      expect(isExpired(a, now), isTrue);
      expect(isExpired(alert(), now), isFalse);
    });
  });

  group('알림 저장·예약', () {
    test('추가하면 휴대폰에 예약하고, 같은 열차에 다시 걸면 하나만 남는다', () async {
      final scheduler = FakeScheduler();
      final c = await container(FakeApi(), scheduler);
      final n = c.read(alertsProvider.notifier);
      Future<bool> add(int lead) => n.add(
        kind: 'subway',
        stationKey: '강남',
        targetKey: '2214',
        title: 't',
        dueAt: now.add(const Duration(minutes: 10)),
        leadMinutes: lead,
        mode: AlertMode.arrival,
      );
      expect(await add(3), isTrue);
      expect(scheduler.scheduled.values.single.when, now.add(const Duration(minutes: 7)));
      expect(await add(5), isTrue);
      expect(c.read(alertsProvider), hasLength(1));
      expect(scheduler.scheduled.values.single.when, now.add(const Duration(minutes: 5)));

      // 저장되어 있어 다시 읽힌다
      final prefs = await SharedPreferences.getInstance();
      expect(loadAlerts(prefs), hasLength(1));

      await n.remove(c.read(alertsProvider).single.id);
      expect(scheduler.scheduled, isEmpty);
      expect(c.read(alertsProvider), isEmpty);
    });

    test('알림 권한이 없으면 걸지 않는다', () async {
      final scheduler = FakeScheduler()..allow = false;
      final c = await container(FakeApi(), scheduler);
      final ok = await c
          .read(alertsProvider.notifier)
          .add(
            kind: 'subway',
            stationKey: '강남',
            targetKey: '2214',
            title: 't',
            dueAt: now.add(const Duration(minutes: 10)),
            leadMinutes: 3,
            mode: AlertMode.arrival,
          );
      expect(ok, isFalse);
      expect(scheduler.scheduled, isEmpty);
    });

    test('새 도착 정보가 오면 알림 시각을 다시 맞춘다', () async {
      final scheduler = FakeScheduler();
      final api = FakeApi();
      final c = await container(api, scheduler);
      final n = c.read(alertsProvider.notifier);
      await n.add(
        kind: 'subway',
        stationKey: '강남',
        targetKey: '2218', // 600초 뒤 도착
        title: 't',
        dueAt: now.add(const Duration(seconds: 600)),
        leadMinutes: 3,
        mode: AlertMode.arrival,
      );
      // 열차가 늦어져 600초 → 700초
      api.elapsed = -100;
      n.applySubway('강남', await api.subwayArrivals('강남'));
      expect(c.read(alertsProvider).single.dueAt, now.add(const Duration(seconds: 700)));
      expect(scheduler.scheduled.values.single.when, now.add(const Duration(seconds: 520)));
    });
  });

  group('즐겨찾기 편집', () {
    test('그룹에 넣고 빼기, 모든 그룹에서 지우기', () async {
      final c = await container(FakeApi(), FakeScheduler());
      final n = c.read(favoritesProvider.notifier);
      const gangnam = SubwayFavorite(station: '강남', line: '2호선');
      n.setMembership('return', gangnam, true);
      expect(c.read(favoritesProvider)[1].items.any((i) => i.key == gangnam.key), isTrue);
      n.setMembership('return', gangnam, true); // 두 번 넣어도 하나
      expect(c.read(favoritesProvider)[1].items.where((i) => i.key == gangnam.key), hasLength(1));
      n.removeEverywhere(gangnam);
      expect(c.read(favoritesProvider).expand((g) => g.items).any((i) => i.key == gangnam.key), isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(loadFavorites(prefs).expand((g) => g.items).any((i) => i.key == gangnam.key), isFalse);
    });
  });

  test('위젯 내용: 도착 시각으로 적고, 내 버스만, 제목에 기준 시각', () async {
    final api = FakeApi();
    final group = FavoriteGroup.defaults().first; // 강남 2호선 + 22009(146, 341, M4403)
    final content = buildWidgetContent(
      group: group,
      subway: {'강남': await api.subwayArrivals('강남')},
      bus: {'seoul|22009': await api.busArrivals('seoul', '22009')},
      now: now,
    );
    expect(content.title, '출근 · 08:12 기준');
    expect(content.lines, ['강남 내선 08:12 · 08:18', '강남 외선 08:13 · 08:22', '146 08:15 · 08:24']);
  });

  test('위젯 내용: 정보를 못 받으면 정보 없음', () {
    final content = buildWidgetContent(
      group: FavoriteGroup.defaults().first,
      subway: const {'강남': null},
      bus: const <String, BusArrivals?>{},
      now: now,
    );
    expect(content.lines, ['강남 정보 없음', '강남역.신분당선 정보 없음']);
  });
}
