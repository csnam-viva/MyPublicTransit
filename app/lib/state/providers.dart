import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/home_widget_sync.dart';
import '../data/location.dart';
import '../data/notifications.dart';
import '../data/storage.dart';
import '../data/relay_api.dart';
import '../logic/alerts.dart';
import '../logic/commute.dart';
import '../models/alert.dart';
import '../models/favorites.dart';
import '../models/transit.dart';

/// main()에서 실제 SharedPreferences로 바꿔 끼웁니다.
final sharedPrefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError('main에서 override'));

// ── 설정 ──────────────────────────────────────────────
class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() => loadSettings(ref.read(sharedPrefsProvider));

  void update(AppSettings Function(AppSettings) change) {
    state = change(state);
    saveSettings(ref.read(sharedPrefsProvider), state);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

// ── 즐겨찾기 (출근·퇴근 그룹) ───────────────────────────
class FavoritesNotifier extends Notifier<List<FavoriteGroup>> {
  @override
  List<FavoriteGroup> build() => loadFavorites(ref.read(sharedPrefsProvider));

  void addItem(String groupId, FavoriteItem item) => _edit(groupId, (items) => [...items, item]);

  void removeAt(String groupId, int index) => _edit(groupId, (items) => [...items]..removeAt(index));

  /// 여러 그룹에 한 번에 추가 (이미 있으면 건너뜀)
  void addToGroups(FavoriteItem item, Iterable<String> groupIds) {
    for (final id in groupIds) {
      _edit(id, (items) => items.any((i) => i.key == item.key) ? items : [...items, item]);
    }
  }

  /// 그룹에 넣거나 뺍니다 (지하철·버스 탭의 출근·퇴근 칩)
  void setMembership(String groupId, FavoriteItem item, bool member) => _edit(
    groupId,
    (items) => member
        ? (items.any((i) => i.key == item.key) ? items : [...items, item])
        : items.where((i) => i.key != item.key).toList(),
  );

  /// 수정: [old]를 [updated]로 바꾸고 [groupIds] 그룹에만 남깁니다. 있던 자리는 그대로 둡니다.
  /// 바꾼 결과가 다른 항목과 같은 역·정류장이면 하나로 합칩니다.
  void replaceItem(FavoriteItem old, FavoriteItem updated, Set<String> groupIds) {
    state = [for (final g in state) g.copyWith(items: _replaced(g.items, old, updated, groupIds.contains(g.id)))];
    saveFavorites(ref.read(sharedPrefsProvider), state);
  }

  static List<FavoriteItem> _replaced(List<FavoriteItem> items, FavoriteItem old, FavoriteItem updated, bool keep) {
    final at = items.indexWhere((i) => i.key == old.key);
    final rest = items.where((i) => i.key != old.key && i.key != updated.key).toList();
    if (!keep) return rest;
    final pos = at < 0 ? rest.length : at.clamp(0, rest.length);
    return [...rest]..insert(pos, updated);
  }

  /// 홈의 즐겨찾기 묶음에 넣거나 뺍니다 (편집 화면의 별 버튼)
  void togglePinned(FavoriteItem item) {
    final pinned = state.firstWhere((g) => g.isPinned, orElse: () => FavoriteGroup.pinned);
    setMembership(pinned.id, item, !pinned.items.any((i) => i.key == item.key));
  }

  /// 모든 그룹에서 지웁니다
  void removeEverywhere(FavoriteItem item) {
    for (final g in state) {
      setMembership(g.id, item, false);
    }
  }

  void _edit(String groupId, List<FavoriteItem> Function(List<FavoriteItem>) change) {
    state = [for (final g in state) g.id == groupId ? g.copyWith(items: change(g.items)) : g];
    saveFavorites(ref.read(sharedPrefsProvider), state);
  }
}

final favoritesProvider = NotifierProvider<FavoritesNotifier, List<FavoriteGroup>>(FavoritesNotifier.new);

/// 지금 시각 (테스트에서 바꿔 끼움)
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// 홈에서 사용자가 직접 고른 그룹. null이면 시간으로 자동 선택
class GroupOverrideNotifier extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String? id) => state = id;
}

final groupOverrideProvider = NotifierProvider<GroupOverrideNotifier, String?>(GroupOverrideNotifier.new);

final activeGroupProvider = Provider<FavoriteGroup>((ref) {
  final groups = ref.watch(favoritesProvider);
  final id = ref.watch(groupOverrideProvider) ?? autoGroupId(ref.watch(clockProvider)(), ref.watch(settingsProvider));
  return groups.firstWhere((g) => g.id == id, orElse: () => groups.firstWhere((g) => !g.isPinned));
});

/// 홈 맨 위 "즐겨찾기" 묶음
final pinnedGroupProvider = Provider<FavoriteGroup>(
  (ref) => ref.watch(favoritesProvider).firstWhere((g) => g.isPinned, orElse: () => FavoriteGroup.pinned),
);

// ── 서버 호출 ──────────────────────────────────────────
final apiProvider = Provider<RelayApi>((ref) => RelayApi(ref.watch(settingsProvider.select((s) => s.serverUrl))));

/// N초마다 1씩 올라가는 값. 화면이 이것을 보고 있으면 데이터를 다시 받습니다.
final tickProvider = StreamProvider<int>((ref) {
  final seconds = ref.watch(settingsProvider.select((s) => s.refreshSeconds));
  return Stream.periodic(Duration(seconds: seconds), (i) => i + 1);
});

void _refreshOnTick(Ref ref) => ref.watch(tickProvider);

final subwayArrivalsProvider = FutureProvider.autoDispose.family<SubwayArrivals, String>((ref, station) {
  _refreshOnTick(ref);
  return ref.watch(apiProvider).subwayArrivals(station);
});

final trainPositionsProvider = FutureProvider.autoDispose.family<TrainPositions, String>((ref, line) {
  _refreshOnTick(ref);
  return ref.watch(apiProvider).trainPositions(line);
});

typedef BusKey = ({String region, String stationId});

final busArrivalsProvider = FutureProvider.autoDispose.family<BusArrivals, BusKey>((ref, key) {
  _refreshOnTick(ref);
  return ref.watch(apiProvider).busArrivals(key.region, key.stationId);
});

typedef RouteKey = ({String region, String routeId});

/// 노선지도의 정류장 목록. 자주 바뀌지 않아 자동 새로고침하지 않습니다 (서버도 하루 캐시).
final routeStopsProvider = FutureProvider.autoDispose.family<RouteStops, RouteKey>(
  (ref, key) => ref.watch(apiProvider).routeStops(key.region, key.routeId),
);

// ── 화면 사이 이동 ─────────────────────────────────────
/// 아래 탭: 0 홈, 1 지하철, 2 버스, 3 설정
class TabNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void go(int index) => state = index;
}

final tabProvider = NotifierProvider<TabNotifier, int>(TabNotifier.new);

/// 지하철 탭에서 보고 있는 역. null이면 즐겨찾기 첫 역
class SelectedSubwayNotifier extends Notifier<SubwayFavorite?> {
  @override
  SubwayFavorite? build() => null;
  void select(SubwayFavorite f) => state = f;
}

final selectedSubwayProvider = NotifierProvider<SelectedSubwayNotifier, SubwayFavorite?>(SelectedSubwayNotifier.new);

class SelectedBusNotifier extends Notifier<BusFavorite?> {
  @override
  BusFavorite? build() => null;
  void select(BusFavorite f) => state = f;
}

final selectedBusProvider = NotifierProvider<SelectedBusNotifier, BusFavorite?>(SelectedBusNotifier.new);

/// 모든 그룹의 지하철 즐겨찾기 (같은 역·노선은 한 번만). 지금 그룹 것이 앞에 옵니다.
final allSubwayFavoritesProvider = Provider<List<SubwayFavorite>>((ref) {
  final active = ref.watch(activeGroupProvider);
  final groups = ref.watch(favoritesProvider);
  final seen = <String>{};
  return [
    for (final g in [active, ...groups])
      for (final i in g.items.whereType<SubwayFavorite>())
        if (seen.add('${i.station}|${i.line}')) i,
  ];
});

final allBusFavoritesProvider = Provider<List<BusFavorite>>((ref) {
  final active = ref.watch(activeGroupProvider);
  final groups = ref.watch(favoritesProvider);
  final seen = <String>{};
  return [
    for (final g in [active, ...groups])
      for (final i in g.items.whereType<BusFavorite>())
        if (seen.add('${i.region}|${i.stationId}')) i,
  ];
});

/// 현재 위치 읽기 (테스트에서 바꿔 끼움)
final locationReaderProvider = Provider<Future<({double lat, double lng})> Function()>((ref) => currentLocation);

// ── 지금 갱신 ──────────────────────────────────────────
/// 화면에 보이는 도착 정보를 바로 다시 받습니다. 서버도 30초 동안은 같은 응답을 줄 수 있습니다.
Future<void> refreshNow(
  WidgetRef ref, {
  Iterable<String> stations = const [],
  Iterable<BusKey> stops = const [],
  Iterable<String> lines = const [],
}) async {
  await Future.wait<Object?>([
    for (final s in stations)
      ref.refresh(subwayArrivalsProvider(s).future).then<Object?>((v) => v, onError: (_) => null),
    for (final k in stops) ref.refresh(busArrivalsProvider(k).future).then<Object?>((v) => v, onError: (_) => null),
    for (final l in lines) ref.refresh(trainPositionsProvider(l).future).then<Object?>((v) => v, onError: (_) => null),
  ]);
}

// ── 도착 알림 ──────────────────────────────────────────
/// main()에서 실제 알림 창구로 바꿔 끼웁니다.
final alertSchedulerProvider = Provider<AlertScheduler>((ref) => NoopAlertScheduler());

class AlertsNotifier extends Notifier<List<ArrivalAlert>> {
  @override
  List<ArrivalAlert> build() {
    final now = ref.read(clockProvider)();
    return loadAlerts(ref.read(sharedPrefsProvider)).where((a) => !isExpired(a, now)).toList();
  }

  AlertScheduler get _scheduler => ref.read(alertSchedulerProvider);

  /// 알림을 추가하고 휴대폰에 예약합니다. 권한이 없으면 false.
  Future<bool> add({
    required String kind,
    required String stationKey,
    required String targetKey,
    required String title,
    required DateTime dueAt,
    required int leadMinutes,
    required AlertMode mode,
  }) async {
    if (!await _scheduler.requestPermission()) return false;
    final used = state.map((a) => a.id).toSet();
    var id = ref.read(clockProvider)().millisecondsSinceEpoch ~/ 1000 % 1000000;
    while (used.contains(id)) {
      id++;
    }
    final alert = ArrivalAlert(
      id: id,
      kind: kind,
      stationKey: stationKey,
      targetKey: targetKey,
      title: title,
      dueAt: dueAt,
      leadMinutes: leadMinutes,
      mode: mode,
    );
    // 같은 열차·버스, 같은 종류의 알림은 하나만 둡니다.
    for (final old in state.where((a) => _same(a, alert))) {
      await _scheduler.cancel(old.id);
    }
    _set([...state.where((a) => !_same(a, alert)), alert]);
    await _scheduler.schedule(alert.id, alert.notifyAt, alert.title, alert.body);
    return true;
  }

  bool _same(ArrivalAlert a, ArrivalAlert b) =>
      a.kind == b.kind && a.stationKey == b.stationKey && a.targetKey == b.targetKey && a.mode == b.mode;

  Future<void> remove(int id) async {
    await _scheduler.cancel(id);
    _set(state.where((a) => a.id != id).toList());
  }

  /// 새 도착 정보로 예상 시각을 고치고, 바뀌었으면 다시 예약합니다.
  void applySubway(String station, SubwayArrivals data) =>
      _apply((a) => a.kind == 'subway' && a.stationKey == station, (a, now) => subwayDueAt(data, a.targetKey, now));

  void applyBus(String stationKey, BusArrivals data) => _apply(
    (a) => a.kind == 'bus' && a.stationKey == stationKey,
    (a, now) => busDueAt(data, a.targetKey, a.dueAt, now),
  );

  void _apply(bool Function(ArrivalAlert) match, DateTime? Function(ArrivalAlert, DateTime) newDue) {
    final now = ref.read(clockProvider)();
    var changed = false;
    final next = <ArrivalAlert>[];
    for (final a in state) {
      if (isExpired(a, now)) {
        changed = true;
        continue;
      }
      final due = match(a) ? newDue(a, now) : null;
      if (due != null && dueChanged(due, a.dueAt) && a.notifyAt.isAfter(now)) {
        final updated = a.copyWith(dueAt: due);
        _scheduler.schedule(updated.id, updated.notifyAt, updated.title, updated.body);
        next.add(updated);
        changed = true;
      } else {
        next.add(a);
      }
    }
    if (changed) _set(next);
  }

  void _set(List<ArrivalAlert> list) {
    state = list;
    saveAlerts(ref.read(sharedPrefsProvider), list);
  }
}

final alertsProvider = NotifierProvider<AlertsNotifier, List<ArrivalAlert>>(AlertsNotifier.new);

/// 앱이 켜져 있는 동안 알림 대상 역·정류장의 도착 정보를 계속 받아 알림 시각을 고칩니다.
final alertSyncProvider = Provider<void>((ref) {
  final alerts = ref.watch(alertsProvider);
  final notifier = ref.read(alertsProvider.notifier);
  for (final station in alerts.where((a) => a.kind == 'subway').map((a) => a.stationKey).toSet()) {
    ref.listen(subwayArrivalsProvider(station), (_, next) {
      if (next.hasValue && !next.isLoading) notifier.applySubway(station, next.requireValue);
    });
  }
  for (final key in alerts.where((a) => a.kind == 'bus').map((a) => a.stationKey).toSet()) {
    final parts = key.split('|');
    if (parts.length != 2) continue;
    ref.listen(busArrivalsProvider((region: parts[0], stationId: parts[1])), (_, next) {
      if (next.hasValue && !next.isLoading) notifier.applyBus(key, next.requireValue);
    });
  }
});

/// 홈 화면 위젯 갱신 (테스트에서 바꿔 끼움)
final widgetRefresherProvider = Provider<Future<void> Function()>((ref) {
  final prefs = ref.watch(sharedPrefsProvider);
  return () async {
    try {
      await refreshHomeWidget(prefs);
    } catch (_) {
      // 위젯이 없는 환경 등: 앱 동작에는 영향 없음
    }
  };
});

/// 지도 바탕(OpenStreetMap 타일)을 그릴지. 테스트에서는 인터넷을 쓰지 않도록 끕니다.
final mapTilesProvider = Provider<bool>((ref) => true);
