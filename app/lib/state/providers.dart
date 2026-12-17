import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/location.dart';
import '../data/relay_api.dart';
import '../logic/commute.dart';
import '../models/favorites.dart';
import '../models/transit.dart';

/// main()에서 실제 SharedPreferences로 바꿔 끼웁니다.
final sharedPrefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError('main에서 override'));

const _settingsKey = 'settings.v1';
const _favoritesKey = 'favorites.v1';

// ── 설정 ──────────────────────────────────────────────
class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() {
    final raw = ref.read(sharedPrefsProvider).getString(_settingsKey);
    if (raw == null) return const AppSettings();
    try {
      return AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const AppSettings();
    }
  }

  void update(AppSettings Function(AppSettings) change) {
    state = change(state);
    ref.read(sharedPrefsProvider).setString(_settingsKey, jsonEncode(state.toJson()));
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

// ── 즐겨찾기 (출근·퇴근 그룹) ───────────────────────────
class FavoritesNotifier extends Notifier<List<FavoriteGroup>> {
  @override
  List<FavoriteGroup> build() {
    final raw = ref.read(sharedPrefsProvider).getString(_favoritesKey);
    if (raw == null) return FavoriteGroup.defaults();
    try {
      final list = (jsonDecode(raw) as List).whereType<Map<String, dynamic>>().map(FavoriteGroup.fromJson).toList();
      return list.isEmpty ? FavoriteGroup.defaults() : list;
    } catch (_) {
      return FavoriteGroup.defaults();
    }
  }

  FavoriteGroup group(String id) => state.firstWhere((g) => g.id == id, orElse: () => state.first);

  void addItem(String groupId, FavoriteItem item) =>
      _edit(groupId, (items) => [...items, item]);

  void removeAt(String groupId, int index) =>
      _edit(groupId, (items) => [...items]..removeAt(index));

  void replaceAt(String groupId, int index, FavoriteItem item) =>
      _edit(groupId, (items) => [...items]..[index] = item);

  void _edit(String groupId, List<FavoriteItem> Function(List<FavoriteItem>) change) {
    state = [for (final g in state) g.id == groupId ? g.copyWith(items: change(g.items)) : g];
    ref.read(sharedPrefsProvider).setString(_favoritesKey, jsonEncode(state.map((g) => g.toJson()).toList()));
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
  final id = ref.watch(groupOverrideProvider) ??
      autoGroupId(ref.watch(clockProvider)(), ref.watch(settingsProvider));
  return groups.firstWhere((g) => g.id == id, orElse: () => groups.first);
});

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
