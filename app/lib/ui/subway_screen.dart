import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/line_stations.dart';
import '../logic/commute.dart';
import '../logic/report.dart';
import '../models/favorites.dart';
import '../models/transit.dart';
import '../state/providers.dart';
import 'common.dart';
import 'alert_sheet.dart';
import 'favorites_editor.dart';
import 'line_full_screen.dart';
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

    final lineTrains = arrivals.hasValue
        ? arrivals.requireValue.trains.where((t) => t.lineName.isEmpty || t.lineName == fav.line).toList()
        : <SubwayArrival>[];
    // 도착 예정도 즐겨찾기에 고른 방향만, 방향별로 묶어서
    final arrivalGroups = arrivalsByChosenDirection(lineTrains, lineInfo, fav.directions);
    final selected = officialStation(fav.station);

    // 방향별 그래프 데이터. 다가오는 쪽이 갈리는 역(예: 1호선 신도림 상행)은 갈래마다 그래프를 하나씩.
    final graphs = <({String dir, String? via, List<LineStation> stations, int sel, List<GraphTrain> trains})>[];
    if (lineInfo != null && positions != null && positions.hasValue) {
      for (final d in dirs) {
        for (final w in directionWindows(fav.line, fav.station, d, before: before)) {
          final sel = w.stations.indexWhere((st) => st.key == stationKey(selected));
          graphs.add((
            dir: d,
            via: w.via,
            stations: w.stations,
            sel: sel,
            trains: placeDirectionTrains(
              w.stations,
              positions.requireValue.trains,
              d,
              sel,
              label: (no) => displayTrainNo(fav.line, no),
              eta: etaByTrain(fav.line, lineTrains, direction: d),
            ),
          ));
        }
      }
    }
    // 갈래 그래프가 둘이면 갈리기 전 구간 열차가 양쪽에 나오므로 열차번호로 한 번만
    final goneNos = <String>{};
    final gone = [
      for (final g in graphs)
        for (final t in g.trains)
          if (!t.arriving && goneNos.add(t.trainNo)) t,
    ];
    // 도착 정보에 빠졌지만 열차 위치로는 이 역에 오고 있는 열차 (방향별)
    final arrivalNos = {for (final t in lineTrains) displayTrainNo(fav.line, t.trainNo)};
    final missing = <String, List<({GraphTrain train, int away})>>{};
    final missingNos = <String>{};
    for (final g in graphs) {
      for (final t in trainsMissingFromArrivals(g.trains, arrivalNos)) {
        if (missingNos.add(t.trainNo)) (missing[g.dir] ??= []).add((train: t, away: stationsAway(t, g.sel)));
      }
    }
    for (final l in missing.values) {
      l.sort((a, b) => a.away.compareTo(b.away));
    }
    final missingCount = missing.values.fold(0, (n, l) => n + l.length);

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
                      // 그래프를 누르면 그 방향으로 노선 전체 화면
                      for (final g in graphs)
                        InkWell(
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => LineFullScreen(line: fav.line, station: fav.station, direction: g.dir),
                            ),
                          ),
                          child: LineGraph(
                            stations: g.stations,
                            selected: selected,
                            trains: g.trains,
                            title:
                                '${directionTitle(g.dir)} · ${g.stations.last.name} 방면'
                                '${g.via == null ? '' : ' · ${g.via} 쪽에서 오는 열차'}',
                          ),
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
              if (graphs.isNotEmpty) Text('그래프를 누르면 노선 전체를 볼 수 있어요', style: Theme.of(context).textTheme.bodySmall),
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
            builder: (data) => lineTrains.isEmpty && missingCount == 0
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
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final g in arrivalGroups) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                          child: Text(
                            _groupTitle(lineInfo, fav.station, g.direction, g.trains),
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                        ),
                        if (g.trains.isEmpty && (missing[g.direction]?.isEmpty ?? true))
                          const Padding(padding: EdgeInsets.fromLTRB(16, 4, 16, 4), child: Text('이 방향 도착 예정 열차가 없어요.'))
                        else ...[
                          for (final t in g.trains) _ArrivalTile(train: t, station: fav.station, line: fav.line),
                          for (final m in missing[g.direction] ?? const <({GraphTrain train, int away})>[])
                            _PositionOnlyTile(train: m.train, away: m.away, direction: g.direction),
                        ],
                      ],
                    ],
                  ),
          ),
        ),
        // 실제와 다를 때: 지금 화면을 서버에 기록해 두면 나중에 공공 API 원본과 맞춰 볼 수 있습니다.
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
          child: Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              icon: const Icon(Icons.flag_outlined),
              label: const Text('이상해요 · 지금 화면 기록'),
              onPressed: () => _reportOdd(
                context,
                ref,
                buildSubwayReport(
                  fav: fav,
                  appTime: ref.read(clockProvider)(),
                  arrivals: arrivals.hasValue ? arrivals.requireValue : null,
                  positions: positions != null && positions.hasValue ? positions.requireValue : null,
                  graphs: [
                    for (final g in graphs)
                      (
                        direction: g.dir,
                        via: g.via,
                        stations: [for (final st in g.stations) st.name],
                        trains: g.trains,
                      ),
                  ],
                  missing: [for (final l in missing.values) ...l],
                ),
              ),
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

/// 메모를 받아 "이상해요" 기록을 서버로 보냅니다.
Future<void> _reportOdd(BuildContext context, WidgetRef ref, Map<String, dynamic> report) async {
  final messenger = ScaffoldMessenger.of(context);
  final text = await showDialog<String>(context: context, builder: (_) => const _ReportDialog());
  if (text == null) return;
  try {
    final saved = await ref.read(apiProvider).sendReport({...report, if (text.isNotEmpty) 'note': text});
    messenger.showSnackBar(
      SnackBar(content: Text('${saved == null ? '' : '${formatTime(saved)}에 '}기록했어요. NAS 기록 폴더에 남아요.')),
    );
  } on Exception catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('기록하지 못했어요: $e')));
  }
}

/// "이상해요" 메모 창. 기록을 누르면 메모(빈 문자열 가능), 취소면 null을 돌려줍니다.
class _ReportDialog extends StatefulWidget {
  const _ReportDialog();

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('이상해요'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('지금 화면의 도착 목록과 그래프를 서버에 기록해요. 서버에 남은 공공 API 원본과 나중에 맞춰 볼 수 있어요.'),
        const SizedBox(height: 8),
        TextField(
          controller: _note,
          maxLength: 200,
          decoration: const InputDecoration(labelText: '무엇이 달랐나요? (선택)', hintText: '예: 신창행이 안 보여요'),
        ),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('취소')),
      FilledButton(onPressed: () => Navigator.pop(context, _note.text.trim()), child: const Text('기록')),
    ],
  );
}

/// 도착 예정 묶음 제목: "내선순환 · 교대 방면". 순서표가 없으면 열차의 방면 정보를 씁니다.
String _groupTitle(LineInfo? line, String station, String direction, List<SubwayArrival> trains) {
  final next = line == null ? null : directionWindow(line, station, direction, before: 0)?.last.name;
  final towards = next ?? (trains.isEmpty ? null : trains.first.towards);
  return towards == null ? directionTitle(direction) : '${directionTitle(direction)} · $towards 방면';
}

/// 도착 정보에는 없고 열차 위치로만 보이는 열차. 남은 시간 대신 몇 역 전인지 씁니다.
class _PositionOnlyTile extends StatelessWidget {
  const _PositionOnlyTile({required this.train, required this.away, required this.direction});
  final GraphTrain train;
  final int away;
  final String direction;

  @override
  Widget build(BuildContext context) {
    final p = train.position;
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.only(left: 16, right: 16),
      leading: CircleAvatar(radius: 16, child: Text(direction.isEmpty ? '?' : direction.substring(0, 1))),
      title: Text('${p?.destination ?? ''}행${p?.isExpress == true ? ' · 급행' : ''}'),
      subtitle: Text('${train.trainNo} · 지금 ${p?.stationName ?? ''} ${p?.status ?? ''} · 위치 정보로 표시'),
      trailing: Text(
        away == 0 ? '곧 도착' : '$away역 전',
        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
      ),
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
