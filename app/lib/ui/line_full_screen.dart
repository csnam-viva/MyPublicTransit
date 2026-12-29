import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/line_stations.dart';
import '../logic/commute.dart';
import '../models/transit.dart';
import '../state/providers.dart';
import 'common.dart';
import 'line_graph.dart';

/// 노선 전체: 역 상세의 노선 그래프를 누르면 열립니다.
/// 위에서 아래로 열차가 달리는 순서로 노선 전체 역과 열차 위치를 보여 주고,
/// 고른 역에는 이 방향 도착 예정 열차를 씁니다. 역 상세와 같은 데이터를 써서 공공 API 호출은 늘지 않습니다.
class LineFullScreen extends ConsumerStatefulWidget {
  const LineFullScreen({super.key, required this.line, required this.station, required this.direction});

  final String line;
  final String station;

  /// 처음 보여 줄 방향 (누른 그래프의 방향)
  final String direction;

  @override
  ConsumerState<LineFullScreen> createState() => _LineFullScreenState();
}

class _LineFullScreenState extends ConsumerState<LineFullScreen> {
  late LineInfo variant = lineFor(widget.line, widget.station) ?? lineVariants[widget.line]!.first;
  late String direction = widget.direction;
  final selectedKey = GlobalKey();
  bool scrolled = false;

  void _change(VoidCallback f) => setState(() {
    f();
    scrolled = false;
  });

  @override
  Widget build(BuildContext context) {
    final line = widget.line;
    final station = officialStation(widget.station);
    final positions = ref.watch(trainPositionsProvider(line));
    final arrivals = ref.watch(subwayArrivalsProvider(widget.station));
    final variants = lineVariants[line] ?? [variant];
    final stations = travelOrder(variant, direction, station: station);
    final selIdx = stations.indexWhere((s) => s.key == stationKey(station));
    final trains = positions.hasValue
        ? placeDirectionTrains(
            stations,
            positions.requireValue.trains,
            direction,
            selIdx < 0 ? stations.length : selIdx,
            label: (no) => displayTrainNo(line, no),
            eta: arrivals.hasValue
                ? etaByTrain(
                    line,
                    arrivals.requireValue.trains.where((t) => t.lineName.isEmpty || t.lineName == line),
                    direction: direction,
                  )
                : null,
          )
        : const <GraphTrain>[];
    final coming = arrivals.hasValue
        ? arrivals.requireValue.trains
              .where((t) => (t.lineName.isEmpty || t.lineName == line) && t.direction == direction)
              .take(2)
              .toList()
        : const <SubwayArrival>[];
    // 도착 정보에 빠졌지만 위치로는 오고 있는 열차 (예: 1호선 신창·천안행)
    final arrivalNos = {
      if (arrivals.hasValue)
        for (final t in arrivals.requireValue.trains)
          if (t.lineName.isEmpty || t.lineName == line) displayTrainNo(line, t.trainNo),
    };
    final missing =
        selIdx < 0 || !arrivals.hasValue
              ? const <({GraphTrain train, int away})>[]
              : [
                  for (final t in trainsMissingFromArrivals(trains, arrivalNos))
                    (train: t, away: stationsAway(t, selIdx)),
                ]
          ..sort((a, b) => a.away.compareTo(b.away));

    // 처음 열 때(또는 갈래·방향을 바꿀 때) 고른 역이 화면 가운데쯤 오게
    if (!scrolled && positions.hasValue && selIdx >= 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = selectedKey.currentContext;
        if (ctx == null || scrolled) return;
        scrolled = true;
        Scrollable.ensureVisible(ctx, alignment: 0.4);
      });
    }

    Future<void> refresh() => refreshNow(ref, stations: [widget.station], lines: [line]);

    return Scaffold(
      appBar: AppBar(
        title: Text('$station역 · $line'),
        actions: [RefreshNowButton(onRefresh: refresh, compact: true)],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(
            '실시간 열차 위치',
            trailing: positions.hasValue
                ? UpdatedAt(positions.requireValue.fetchedAt, source: positions.requireValue.source)
                : null,
          ),
          if (variants.length > 1)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final v in variants)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text('${v.stations.first.name} - ${v.stations.last.name}'),
                        selected: identical(v, variant),
                        onSelected: (_) => _change(() => variant = v),
                      ),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [
                for (final d in lineDirections(variant))
                  ButtonSegment(value: d, label: Text(directionTabLabel(variant, d))),
              ],
              selected: {direction},
              onSelectionChanged: (s) => _change(() => direction = s.first),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: AsyncView(
              value: positions,
              // 역이 많아도(1호선 약 100역) 한꺼번에 그려야 고른 역으로 바로 스크롤할 수 있습니다.
              builder: (_) => SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, s) in stations.indexed) ...[
                      _StationRow(
                        key: i == selIdx ? selectedKey : null,
                        name: s.name,
                        first: i == 0,
                        last: i == stations.length - 1,
                        selected: i == selIdx,
                        trains: trains.where((t) => t.slot == i.toDouble()).toList(),
                        coming: i == selIdx ? coming : null,
                        missing: i == selIdx ? missing.take(2).toList() : const [],
                        comingLoaded: arrivals.hasValue,
                      ),
                      if (i < stations.length - 1 && trains.any((t) => t.slot == i + 0.5))
                        _BetweenRow(trains: trains.where((t) => t.slot == i + 0.5).toList()),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

const double _labelWidth = 92;
const double _railWidth = 32;

/// 역 한 줄: 왼쪽 열차 번호표, 가운데 노선 선과 역 점(열차가 있으면 열차 아이콘), 오른쪽 역 이름
class _StationRow extends StatelessWidget {
  const _StationRow({
    super.key,
    required this.name,
    required this.first,
    required this.last,
    required this.selected,
    required this.trains,
    this.coming,
    this.comingLoaded = false,
    this.missing = const [],
  });

  final String name;
  final bool first, last, selected;
  final List<GraphTrain> trains;
  final List<SubwayArrival>? coming;
  final bool comingLoaded;

  /// 도착 정보에 없고 위치로만 보이는 오는 열차
  final List<({GraphTrain train, int away})> missing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Container(
      color: selected ? cs.primaryContainer.withValues(alpha: 0.35) : null,
      constraints: const BoxConstraints(minHeight: 56),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: _labelWidth,
              child: _TrainLabels(trains: trains),
            ),
            SizedBox(
              width: _railWidth,
              child: CustomPaint(
                painter: _RailPainter(color: cs.primary, top: !first, bottom: !last),
                child: Center(
                  child: trains.isEmpty
                      ? _Dot(selected: selected, color: cs.primary, fill: cs.surface)
                      : _TrainIcon(train: trains.first),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 10, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      name,
                      style: selected
                          ? theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)
                          : theme.textTheme.bodyLarge,
                    ),
                    if (coming != null && comingLoaded)
                      if (coming!.isEmpty && missing.isEmpty)
                        Text('이 방향 도착 예정 열차가 없어요', style: theme.textTheme.bodySmall)
                      else
                        for (final t in coming!)
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: arrivalText(t.secondsToArrival, t.arrivalStatus),
                                  style: TextStyle(color: cs.error, fontWeight: FontWeight.bold),
                                ),
                                TextSpan(text: ' · ${t.destination}행${t.isExpress ? ' (급행)' : ''}'),
                              ],
                            ),
                            style: theme.textTheme.bodyMedium,
                          ),
                    for (final m in missing)
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: m.away == 0 ? '곧 도착' : '${m.away}역 전',
                              style: TextStyle(color: cs.error, fontWeight: FontWeight.bold),
                            ),
                            TextSpan(
                              text:
                                  ' · ${m.train.position?.destination ?? ''}행'
                                  '${m.train.position?.isExpress == true ? ' (급행)' : ''} · 위치 정보',
                            ),
                          ],
                        ),
                        style: theme.textTheme.bodyMedium,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 두 역 사이를 달리는 열차 줄
class _BetweenRow extends StatelessWidget {
  const _BetweenRow({required this.trains});
  final List<GraphTrain> trains;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: _labelWidth,
            child: _TrainLabels(trains: trains),
          ),
          SizedBox(
            width: _railWidth,
            child: CustomPaint(
              painter: _RailPainter(color: cs.primary, top: true, bottom: true),
              child: Center(child: _TrainIcon(train: trains.first)),
            ),
          ),
          const Expanded(child: SizedBox(height: 40)),
        ],
      ),
    );
  }
}

class _TrainLabels extends StatelessWidget {
  const _TrainLabels({required this.trains});
  final List<GraphTrain> trains;

  @override
  Widget build(BuildContext context) {
    if (trains.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 8, top: 4, bottom: 4),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final t in trains)
            Container(
              margin: const EdgeInsets.symmetric(vertical: 1),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                border: Border.all(color: t.arriving ? theme.colorScheme.primary : theme.colorScheme.outlineVariant),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text:
                          '${t.trainNo}\n${t.position?.destination ?? ''}행${t.position?.isExpress == true ? ' 급' : ''}',
                    ),
                    // 고른 역까지 남은 시간
                    if (t.etaText != null)
                      TextSpan(
                        text: '\n${t.etaText}',
                        style: TextStyle(color: theme.colorScheme.error, fontWeight: FontWeight.bold),
                      ),
                  ],
                ),
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall,
              ),
            ),
        ],
      ),
    );
  }
}

class _TrainIcon extends StatelessWidget {
  const _TrainIcon({required this.train});
  final GraphTrain train;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = train.arriving ? cs.primary : cs.outline;
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: cs.surface,
        shape: BoxShape.circle,
        border: Border.all(color: color, width: 2),
      ),
      child: Icon(Icons.train, size: 16, color: color),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.selected, required this.color, required this.fill});
  final bool selected;
  final Color color, fill;

  @override
  Widget build(BuildContext context) {
    final size = selected ? 16.0 : 10.0;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: fill,
        shape: BoxShape.circle,
        border: Border.all(color: color, width: selected ? 3 : 2),
      ),
    );
  }
}

/// 노선 선: 위쪽 반, 아래쪽 반을 따로 그려 첫 역·끝 역에서 선이 끊기게 합니다.
class _RailPainter extends CustomPainter {
  _RailPainter({required this.color, required this.top, required this.bottom});
  final Color color;
  final bool top, bottom;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 6;
    final x = size.width / 2, mid = size.height / 2;
    if (top) canvas.drawLine(Offset(x, 0), Offset(x, mid), p);
    if (bottom) canvas.drawLine(Offset(x, mid), Offset(x, size.height), p);
  }

  @override
  bool shouldRepaint(covariant _RailPainter old) => old.color != color || old.top != top || old.bottom != bottom;
}
