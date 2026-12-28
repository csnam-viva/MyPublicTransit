import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:intl/intl.dart';

import '../logic/commute.dart';
import '../models/alert.dart';
import '../models/favorites.dart';
import '../models/transit.dart';
import '../state/providers.dart';
import 'alert_sheet.dart';
import 'bus_route_screen.dart';
import 'common.dart';

/// 1. 홈: 출근·퇴근 그룹, 지하철 양방향 다음 열차 2대, 내 버스, "지금 나가면"
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(favoritesProvider).where((g) => !g.isPinned).toList();
    final active = ref.watch(activeGroupProvider);
    final pinned = ref.watch(pinnedGroupProvider);
    // 즐겨찾기에 이미 있는 항목은 출근·퇴근 묶음에서 한 번 더 그리지 않습니다.
    final groupItems = active.items.where((i) => !pinned.items.any((p) => p.key == i.key)).toList();
    final shown = [...pinned.items, ...groupItems];

    // 화면에 보이는 역·정류장만 바로 다시 받습니다.
    Future<void> refresh() => refreshNow(
      ref,
      stations: shown.whereType<SubwayFavorite>().map((f) => f.station).toSet(),
      stops: shown.whereType<BusFavorite>().map((f) => (region: f.region, stationId: f.stationId)),
    );

    Widget card(FavoriteItem item) => switch (item) {
      SubwayFavorite f => SubwayHomeCard(fav: f),
      BusFavorite f => BusHomeCard(fav: f),
    };

    return Scaffold(
      appBar: AppBar(
        title: const Text('출퇴근 도착 정보'),
        actions: [RefreshNowButton(onRefresh: refresh, compact: true)],
      ),
      body: RefreshIndicator(
        onRefresh: refresh,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            RefreshBar(onRefresh: refresh),
            const AlertList(),
            if (pinned.items.isNotEmpty) ...[
              const SectionTitle('즐겨찾기'),
              for (final item in pinned.items) card(item),
              const SizedBox(height: 8),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: SegmentedButton<String>(
                  segments: [for (final g in groups) ButtonSegment(value: g.id, label: Text(g.name))],
                  selected: {active.id},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => ref.read(groupOverrideProvider.notifier).set(s.first),
                ),
              ),
            ),
            if (active.items.isEmpty)
              EmptyHint('${active.name} 그룹에 역이나 정류장이 없어요.', onGo: () => ref.read(tabProvider.notifier).go(3)),
            for (final item in groupItems) card(item),
          ],
        ),
      ),
    );
  }
}

class SubwayHomeCard extends ConsumerWidget {
  const SubwayHomeCard({super.key, required this.fav});
  final SubwayFavorite fav;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(subwayArrivalsProvider(fav.station));
    final walk = ref.watch(settingsProvider.select((s) => s.walkMinutes));
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          ref.read(selectedSubwayProvider.notifier).select(fav);
          ref.read(tabProvider.notifier).go(1);
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.subway, color: theme.colorScheme.primary),
                  const SizedBox(width: 6),
                  Expanded(child: Text('${fav.station}역 · ${fav.line}', style: theme.textTheme.titleMedium)),
                  if (value.hasValue) UpdatedAt(value.requireValue.fetchedAt, source: value.requireValue.source),
                ],
              ),
              const SizedBox(height: 8),
              AsyncView(
                value: value,
                compact: true,
                builder: (data) {
                  final byDir = trainsByDirection(data.trains, line: fav.line);
                  final dirs = filterDirections(byDir.keys, fav.directions);
                  if (dirs.isEmpty) return const Text('지금 도착 예정인 열차가 없어요.');
                  final all = data.trains.where((t) => t.lineName.isEmpty || t.lineName == fav.line);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final d in dirs)
                        _DirectionRow(
                          direction: d,
                          trains: byDir[d]!,
                          walkMinutes: walk,
                          all: all,
                          station: fav.station,
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DirectionRow extends ConsumerWidget {
  const _DirectionRow({
    required this.direction,
    required this.trains,
    required this.walkMinutes,
    required this.all,
    required this.station,
  });
  final String direction;
  final List<SubwayArrival> trains;
  final int walkMinutes;
  final Iterable<SubwayArrival> all;
  final String station;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final towards = trains.first.towards;
    final catchable = catchableTrain(all.where((t) => t.direction == direction), walkMinutes);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(towards == null ? direction : '$direction · $towards 방면', style: theme.textTheme.labelLarge),
          const SizedBox(height: 4),
          Row(
            children: [
              for (final (i, t) in trains.indexed)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        arrivalText(t.secondsToArrival, t.message),
                        style: i == 0
                            ? theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)
                            : theme.textTheme.titleLarge,
                      ),
                      Text(
                        '${t.destination}행${t.isExpress ? ' · 급행' : ''}${t.isLastTrain ? ' · 막차' : ''}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  catchable == null
                      ? '지금 나가면(도보 $walkMinutes분) 탈 수 있는 열차 정보가 아직 없어요'
                      : '지금 나가면 ${arrivalText(catchable.secondsToArrival, '')} 뒤 ${catchable.destination}행을 탈 수 있어요',
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.primary),
                ),
              ),
              if (catchable != null && catchable.secondsToArrival != null)
                TextButton.icon(
                  icon: const Icon(Icons.directions_walk, size: 18),
                  label: const Text('나갈 때 알림'),
                  onPressed: () => _leaveAlert(context, ref, catchable, station),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// "지금 나가면" 열차에 나갈 시간 알림을 겁니다 (도착 시각 - 도보 시간).
Future<void> _leaveAlert(BuildContext context, WidgetRef ref, SubwayArrival t, String station) async {
  final messenger = ScaffoldMessenger.of(context);
  final walk = ref.read(settingsProvider).walkMinutes;
  final due = ref.read(clockProvider)().add(Duration(seconds: t.secondsToArrival!));
  final ok = await ref
      .read(alertsProvider.notifier)
      .add(
        kind: 'subway',
        stationKey: station,
        targetKey: t.trainNo,
        title: '$station ${t.direction} ${displayTrainNo(t.lineName, t.trainNo)} ${t.destination}행',
        dueAt: due,
        leadMinutes: walk,
        mode: AlertMode.leave,
      );
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        ok
            ? '${DateFormat('HH:mm').format(due.subtract(Duration(minutes: walk)))}에 나갈 시간을 알려 드릴게요.'
            : '알림 권한이 없어서 알림을 걸지 못했어요. 휴대폰 설정 > 앱 > 알림에서 허용할 수 있어요.',
      ),
    ),
  );
}

class BusHomeCard extends ConsumerWidget {
  const BusHomeCard({super.key, required this.fav});
  final BusFavorite fav;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(busArrivalsProvider((region: fav.region, stationId: fav.stationId)));
    final walk = ref.watch(settingsProvider.select((s) => s.walkMinutes));
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          ref.read(selectedBusProvider.notifier).select(fav);
          ref.read(tabProvider.notifier).go(2);
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.directions_bus, color: theme.colorScheme.secondary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(fav.name.isEmpty ? fav.stationId : fav.name, style: theme.textTheme.titleMedium),
                  ),
                  if (value.hasValue) UpdatedAt(value.requireValue.fetchedAt, source: value.requireValue.source),
                ],
              ),
              const SizedBox(height: 6),
              AsyncView(
                value: value,
                compact: true,
                builder: (data) {
                  final routes = fav.routes.isEmpty
                      ? data.routes
                      : data.routes.where((r) => fav.routes.contains(r.routeName)).toList();
                  if (routes.isEmpty) return const Text('내 버스 도착 정보가 없어요.');
                  return Column(
                    children: [
                      for (final r in routes)
                        // 노선을 누르면 노선지도
                        InkWell(
                          onTap: () => openBusRoute(context, fav, r),
                          child: _BusRow(route: r, walkMinutes: walk),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BusRow extends StatelessWidget {
  const _BusRow({required this.route, required this.walkMinutes});
  final BusRouteArrival route;
  final int walkMinutes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final first = route.buses.isNotEmpty ? route.buses.first : null;
    final second = route.buses.length > 1 ? route.buses[1] : null;
    final late = first?.secondsToArrival != null && first!.secondsToArrival! < walkMinutes * 60;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(width: 72, child: Text(route.routeName, style: theme.textTheme.titleMedium)),
          Expanded(
            child: Text(
              first == null ? '도착 정보 없음' : arrivalText(first.secondsToArrival, first.message),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: late ? theme.colorScheme.outline : null,
              ),
            ),
          ),
          if (second != null)
            Text('다음 ${arrivalText(second.secondsToArrival, second.message)}', style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}
