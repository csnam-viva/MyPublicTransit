import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/line_stations.dart';
import '../logic/commute.dart';
import '../models/favorites.dart';
import '../models/transit.dart';
import '../state/providers.dart';
import 'common.dart';
import 'alert_sheet.dart';
import 'favorites_editor.dart';
import 'line_graph.dart';

/// 2. 지하철 역 상세: 전후 3~4역 노선 그래프, 도착 예정·출발한 열차
class SubwayScreen extends ConsumerStatefulWidget {
  const SubwayScreen({super.key});

  @override
  ConsumerState<SubwayScreen> createState() => _SubwayScreenState();
}

class _SubwayScreenState extends ConsumerState<SubwayScreen> {
  bool editing = false;

  @override
  Widget build(BuildContext context) {
    final favs = ref.watch(allSubwayFavoritesProvider);
    final picked = ref.watch(selectedSubwayProvider);
    // 지운 역을 고르고 있었으면 첫 역으로
    final fav = (picked != null && favs.any((f) => f.key == picked.key)) ? picked : (favs.isEmpty ? null : favs.first);

    Future<void> refresh() async {
      if (fav == null) return;
      await refreshNow(ref, stations: [fav.station], lines: [if (lineFor(fav.line, fav.station) != null) fav.line]);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? '지하철역 편집' : (fav == null ? '지하철' : '${fav.station}역 · ${fav.line}')),
        actions: [
          if (!editing && fav != null) RefreshNowButton(onRefresh: refresh, compact: true),
          editing
              ? TextButton(onPressed: () => setState(() => editing = false), child: const Text('완료'))
              : IconButton(
                  tooltip: '추가·삭제',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => setState(() => editing = true),
                ),
        ],
      ),
      body: editing
          ? const FavoritesEditor(subway: true)
          : fav == null
          ? EmptyHint('즐겨찾기한 지하철역이 없어요.', onGo: () => setState(() => editing = true), buttonText: '역 추가')
          : RefreshIndicator(
              onRefresh: refresh,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  if (favs.length > 1)
                    SizedBox(
                      height: 48,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        children: [
                          for (final f in favs)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text('${f.station} ${f.line}'),
                                selected: f.key == fav.key,
                                onSelected: (_) => ref.read(selectedSubwayProvider.notifier).select(f),
                              ),
                            ),
                        ],
                      ),
                    ),
                  RefreshBar(onRefresh: refresh),
                  _StationDetail(fav: fav),
                ],
              ),
            ),
    );
  }
}

class _StationDetail extends ConsumerWidget {
  const _StationDetail({required this.fav});
  final SubwayFavorite fav;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final arrivals = ref.watch(subwayArrivalsProvider(fav.station));
    final range = ref.watch(settingsProvider.select((s) => s.range));
    final lineInfo = lineFor(fav.line, fav.station);
    // 고른 방향만 그래프로 (양방향이면 2개)
    final dirs = lineInfo == null ? const <String>[] : filterDirections(lineDirections(lineInfo), fav.directions);
    // 다가오는 쪽을 더 많이: 설정 역 수 + 1역, 지나간 쪽은 1역
    final before = range + 1;
    // 순서표가 있는 노선만 열차 위치를 부릅니다 (하루 호출 한도 절약).
    final positions = lineInfo == null ? null : ref.watch(trainPositionsProvider(fav.line));

    final arrivingTrains = arrivals.hasValue
        ? arrivals.requireValue.trains.where((t) => t.lineName.isEmpty || t.lineName == fav.line).toList()
        : <SubwayArrival>[];
    final selected = officialStation(fav.station);

    // 방향별 그래프 데이터
    final graphs = <({String dir, List<LineStation> stations, List<GraphTrain> trains})>[];
    if (lineInfo != null && positions != null && positions.hasValue) {
      for (final d in dirs) {
        final w = directionWindow(lineInfo, fav.station, d, before: before);
        if (w == null) continue;
        final sel = w.indexWhere((st) => st.key == stationKey(selected));
        graphs.add((
          dir: d,
          stations: w,
          trains: placeDirectionTrains(
            w,
            positions.requireValue.trains,
            d,
            sel,
            label: (no) => displayTrainNo(fav.line, no),
          ),
        ));
      }
    }
    final gone = [for (final g in graphs) ...g.trains.where((t) => !t.arriving)];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          '노선 그래프 (다가오는 $before역)',
          trailing: positions != null && positions.hasValue
              ? UpdatedAt(positions.requireValue.fetchedAt, source: positions.requireValue.source)
              : null,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: lineInfo == null
              ? Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    lineVariants.containsKey(fav.line)
                        ? '${fav.station}역을 ${fav.line} 순서표에서 찾지 못했어요. 역 이름을 공식 이름으로 바꿔 보세요.'
                        : '${fav.line}은 그래프용 역 순서표가 아직 없어요. 1~9호선만 그립니다.',
                  ),
                )
              : AsyncView(
                  value: positions!,
                  builder: (_) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final g in graphs)
                        LineGraph(
                          stations: g.stations,
                          selected: selected,
                          trains: g.trains,
                          title: '${directionTitle(g.dir)} · ${g.stations.last.name} 방면',
                        ),
                    ],
                  ),
                ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 16,
            children: [
              _Legend(color: Theme.of(context).colorScheme.primary, text: '이 역으로 오는 열차'),
              _Legend(color: Theme.of(context).colorScheme.outlineVariant, text: '지나간 열차'),
            ],
          ),
        ),
        SectionTitle(
          '도착 예정',
          trailing: arrivals.hasValue
              ? UpdatedAt(arrivals.requireValue.fetchedAt, source: arrivals.requireValue.source)
              : null,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: AsyncView(
            value: arrivals,
            builder: (data) => arrivingTrains.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(8),
                    // 역 전체에 열차가 하나도 없으면 역 이름이 API와 다를 가능성이 큽니다.
                    child: Text(
                      data.trains.isEmpty
                          ? '이 역의 열차 정보가 없어요. 운행 시간이 아니거나, 역 이름이 공식 이름과 달라요. 편집에서 공식 이름(예: 가산디지털단지)으로 다시 넣어 보세요.'
                          : '${fav.line} 도착 예정인 열차가 없어요.',
                    ),
                  )
                : Column(
                    children: [
                      for (final t in arrivingTrains) _ArrivalTile(train: t, station: fav.station, line: fav.line),
                    ],
                  ),
          ),
        ),
        if (graphs.isNotEmpty) ...[
          const SectionTitle('출발한 열차'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: gone.isEmpty
                ? const Padding(padding: EdgeInsets.all(8), child: Text('그래프 범위 안에 지나간 열차가 없어요.'))
                : Column(
                    children: [
                      for (final t in gone)
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.train_outlined),
                          title: Text('${t.trainNo} · ${t.position!.destination}행 (${t.position!.direction})'),
                          subtitle: Text('지금 ${t.position!.stationName} ${t.position!.status}'),
                        ),
                    ],
                  ),
          ),
        ],
      ],
    );
  }
}

class _ArrivalTile extends ConsumerWidget {
  const _ArrivalTile({required this.train, required this.station, required this.line});
  final SubwayArrival train;
  final String station;
  final String line;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = train;
    final towards = t.towards;
    final hasAlert = ref.watch(alertsProvider).any((a) => a.kind == 'subway' && a.targetKey == t.trainNo);
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.only(left: 16, right: 4),
      leading: CircleAvatar(radius: 16, child: Text(t.direction.isEmpty ? '?' : t.direction.substring(0, 1))),
      title: Text(
        '${t.destination}행${towards != null ? ' · $towards 방면' : ''}'
        '${t.isExpress ? ' · 급행' : ''}${t.isLastTrain ? ' · 막차' : ''}',
      ),
      subtitle: Text('${displayTrainNo(line, t.trainNo)} · ${t.message}'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            arrivalText(t.secondsToArrival, t.arrivalStatus),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          IconButton(
            tooltip: '도착 알림',
            icon: Icon(hasAlert ? Icons.notifications_active : Icons.notifications_none),
            onPressed: () => showAlertSheet(
              context,
              ref,
              kind: 'subway',
              stationKey: station,
              targetKey: t.trainNo,
              title: '$station ${t.direction} ${displayTrainNo(line, t.trainNo)} ${t.destination}행',
              secondsToArrival: t.secondsToArrival,
            ),
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.text});
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 4),
      Text(text, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}
