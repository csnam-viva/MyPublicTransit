import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';


import '../logic/commute.dart';
import '../models/favorites.dart';
import '../models/transit.dart';
import '../state/providers.dart';
import 'alert_sheet.dart';
import 'bus_route_screen.dart';
import 'common.dart';

/// 1. 홈: 출근·퇴근 그룹, 지하철 방향마다 다음 열차 2대(한 줄), 내 버스(3대까지, 펼쳐보기)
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
    final theme = Theme.of(context);

    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          ref.read(selectedSubwayProvider.notifier).select(fav);
          ref.read(tabProvider.notifier).go(1);
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.subway, color: theme.colorScheme.primary, size: 20),
                  const SizedBox(width: 6),
                  Expanded(child: Text('${fav.station}역 · ${fav.line}', style: theme.textTheme.titleSmall)),
                  if (value.hasValue) UpdatedAt(value.requireValue.fetchedAt, source: value.requireValue.source),
                ],
              ),
              const SizedBox(height: 4),
              AsyncView(
                value: value,
                compact: true,
                builder: (data) {
                  final byDir = trainsByDirection(data.trains, line: fav.line);
                  final dirs = filterDirections(byDir.keys, fav.directions);
                  if (dirs.isEmpty) return const Text('지금 도착 예정인 열차가 없어요.');
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [for (final d in dirs) _DirectionRow(direction: d, trains: byDir[d]!)],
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

/// 한 방향 한 줄: "외선 · 신당 방면 | 3분 성수행 | 5분 성수행"
class _DirectionRow extends StatelessWidget {
  const _DirectionRow({required this.direction, required this.trains});
  final String direction;
  final List<SubwayArrival> trains;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final towards = trains.first.towards;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 4,
            child: Text(
              towards == null ? direction : '$direction · $towards 방면',
              style: theme.textTheme.labelMedium,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          for (final (i, t) in trains.take(2).indexed)
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    arrivalText(t.secondsToArrival, t.message),
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: i == 0 ? FontWeight.bold : null),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${t.destination}행${t.isExpress ? ' · 급행' : ''}${t.isLastTrain ? ' · 막차' : ''}',
                    style: theme.textTheme.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          if (trains.length < 2) const Spacer(flex: 3),
        ],
      ),
    );
  }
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
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          ref.read(selectedBusProvider.notifier).select(fav);
          ref.read(tabProvider.notifier).go(2);
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.directions_bus, color: theme.colorScheme.secondary, size: 20),
                  const SizedBox(width: 6),
                  Expanded(child: Text(fav.name.isEmpty ? fav.stationId : fav.name, style: theme.textTheme.titleSmall)),
                  if (value.hasValue) UpdatedAt(value.requireValue.fetchedAt, source: value.requireValue.source),
                ],
              ),
              const SizedBox(height: 2),
              AsyncView(
                value: value,
                compact: true,
                builder: (data) {
                  final routes = fav.routes.isEmpty
                      ? data.routes
                      : data.routes.where((r) => fav.routes.contains(r.routeName)).toList();
                  if (routes.isEmpty) return const Text('내 버스 도착 정보가 없어요.');
                  return _BusRouteList(fav: fav, routes: routes, walkMinutes: walk);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 버스가 많으면 처음 [collapsedCount]대만 보이고 "펼쳐보기"로 전체를 봅니다. 펼친 상태는 카드마다 기억합니다.
class _BusRouteList extends StatefulWidget {
  const _BusRouteList({required this.fav, required this.routes, required this.walkMinutes});
  final BusFavorite fav;
  final List<BusRouteArrival> routes;
  final int walkMinutes;

  static const collapsedCount = 3;

  @override
  State<_BusRouteList> createState() => _BusRouteListState();
}

class _BusRouteListState extends State<_BusRouteList> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final all = widget.routes;
    final more = all.length - _BusRouteList.collapsedCount;
    final shown = _expanded || more <= 0 ? all : all.take(_BusRouteList.collapsedCount);
    return Column(
      children: [
        for (final r in shown)
          // 노선을 누르면 노선지도
          InkWell(
            onTap: () => openBusRoute(context, widget.fav, r),
            child: _BusRow(route: r, walkMinutes: widget.walkMinutes),
          ),
        if (more > 0)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              icon: Icon(_expanded ? Icons.expand_less : Icons.expand_more, size: 18),
              label: Text(_expanded ? '접기' : '펼쳐보기 ($more개 더)'),
              onPressed: () => setState(() => _expanded = !_expanded),
            ),
          ),
      ],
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
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 96,
            child: Text(
              route.routeName,
              style: theme.textTheme.titleSmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            child: Text(
              first == null ? '도착 정보 없음' : arrivalText(first.secondsToArrival, first.message),
              style: theme.textTheme.titleSmall?.copyWith(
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
