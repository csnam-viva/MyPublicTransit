import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/bus_route.dart';
import '../logic/commute.dart';
import '../models/favorites.dart';
import '../models/transit.dart';
import '../state/providers.dart';
import 'common.dart';

/// 노선을 누르면 노선지도를 엽니다. 노선 ID가 없으면(공공 API가 안 줄 때) 안내만 합니다.
void openBusRoute(BuildContext context, BusFavorite stop, BusRouteArrival route) {
  final id = route.routeId;
  if (id == null || id.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${route.routeName}번은 노선 정보가 없어 노선지도를 못 열어요.')));
    return;
  }
  Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => BusRouteScreen(stop: stop, routeName: route.routeName, routeId: id, direction: route.direction),
    ),
  );
}

/// 버스 노선지도: 노선의 정류장을 세로로, 내 정류장 강조, 내 정류장으로 오는 버스 위치(몇 번째 전).
class BusRouteScreen extends ConsumerStatefulWidget {
  const BusRouteScreen({super.key, required this.stop, required this.routeName, required this.routeId, this.direction});

  /// 보고 있던 정류장 (즐겨찾기)
  final BusFavorite stop;
  final String routeName;
  final String routeId;

  /// 이 정류장에서 버스가 가는 방면
  final String? direction;

  @override
  ConsumerState<BusRouteScreen> createState() => _BusRouteScreenState();
}

class _BusRouteScreenState extends ConsumerState<BusRouteScreen> {
  final selectedKey = GlobalKey();
  bool scrolled = false;

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final busKey = (region: w.stop.region, stationId: w.stop.stationId);
    final stops = ref.watch(routeStopsProvider((region: w.stop.region, routeId: w.routeId)));
    final arrivals = ref.watch(busArrivalsProvider(busKey));
    final theme = Theme.of(context);

    final route = arrivals.hasValue
        ? arrivals.requireValue.routes.where((r) => r.routeName == w.routeName).firstOrNull
        : null;

    Future<void> refresh() => refreshNow(ref, stops: [busKey]);

    return Scaffold(
      appBar: AppBar(
        title: Text('${w.routeName}번 노선'),
        actions: [RefreshNowButton(onRefresh: refresh, compact: true)],
      ),
      body: AsyncView(
        value: stops,
        builder: (data) {
          final list = data.stops;
          final sel = selectedStopIndex(list, w.stop.stationId, direction: w.direction);
          final buses = placeApproachingBuses(sel, route?.buses ?? const []);
          if (!scrolled && sel >= 0) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              final ctx = selectedKey.currentContext;
              if (ctx == null || scrolled) return;
              scrolled = true;
              Scrollable.ensureVisible(ctx, alignment: 0.4);
            });
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${w.stop.name.isEmpty ? w.stop.stationId : w.stop.name}'
                        '${w.direction == null || w.direction!.isEmpty ? '' : ' · ${w.direction} 방면'}',
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    if (arrivals.hasValue)
                      UpdatedAt(arrivals.requireValue.fetchedAt, source: arrivals.requireValue.source),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text('버스 위치는 이 정류장 도착 정보로 짐작해, 이 정류장으로 오는 버스만 보여요.', style: theme.textTheme.bodySmall),
              ),
              if (sel < 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text('이 노선 목록에서 내 정류장을 찾지 못했어요.', style: TextStyle(color: theme.colorScheme.error)),
                ),
              const Divider(height: 1),
              Expanded(
                child: list.isEmpty
                    ? const Center(child: Text('노선 정류장 정보가 없어요.'))
                    : SingleChildScrollView(
                        padding: const EdgeInsets.only(bottom: 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final (i, s) in list.indexed)
                              _StopRow(
                                key: i == sel ? selectedKey : null,
                                item: s,
                                first: i == 0,
                                last: i == list.length - 1,
                                selected: i == sel,
                                buses: [
                                  for (final b in buses)
                                    if (b.index == i) b.bus,
                                ],
                                eta: i == sel ? route?.buses.take(2).toList() : null,
                              ),
                          ],
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _StopRow extends StatelessWidget {
  const _StopRow({
    super.key,
    required this.item,
    required this.first,
    required this.last,
    required this.selected,
    required this.buses,
    this.eta,
  });

  final RouteStopItem item;
  final bool first, last, selected;
  final List<BusArrivalItem> buses;

  /// 내 정류장이면 도착 예정 버스
  final List<BusArrivalItem>? eta;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final s = item.stop;
    return Container(
      color: selected ? cs.primaryContainer.withValues(alpha: 0.35) : null,
      constraints: const BoxConstraints(minHeight: 60),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 96,
              child: Padding(
                padding: const EdgeInsets.only(left: 8, top: 4, bottom: 4),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final b in buses) _BusLabel(bus: b),
                    if (item.isTurn) _Badge(text: '회차', color: cs.outline),
                  ],
                ),
              ),
            ),
            SizedBox(
              width: 32,
              child: CustomPaint(
                painter: _RoadPainter(color: cs.secondary, top: !first, bottom: !last),
                child: Center(
                  child: buses.isNotEmpty
                      ? Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(color: cs.secondary, borderRadius: BorderRadius.circular(6)),
                          child: Icon(Icons.directions_bus, size: 18, color: cs.onSecondary),
                        )
                      : Container(
                          width: selected ? 16 : 10,
                          height: selected ? 16 : 10,
                          decoration: BoxDecoration(
                            color: cs.surface,
                            shape: BoxShape.circle,
                            border: Border.all(color: cs.secondary, width: selected ? 3 : 2),
                          ),
                        ),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      s.name,
                      style: selected
                          ? theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)
                          : theme.textTheme.bodyLarge,
                    ),
                    if (s.number != null && s.number!.isNotEmpty) Text(s.number!, style: theme.textTheme.bodySmall),
                    if (eta != null)
                      if (eta!.isEmpty)
                        Text('도착 정보 없음', style: theme.textTheme.bodySmall)
                      else
                        for (final b in eta!)
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: arrivalText(b.secondsToArrival, b.message),
                                  style: TextStyle(color: cs.error, fontWeight: FontWeight.bold),
                                ),
                                if (b.stopsAway != null) TextSpan(text: ' · ${b.stopsAway}번째 전'),
                                if (b.congestion != '정보없음') TextSpan(text: ' · ${b.congestion}'),
                              ],
                            ),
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

class _BusLabel extends StatelessWidget {
  const _BusLabel({required this.bus});
  final BusArrivalItem bus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final b = bus;
    final plate = b.plateNo == null || b.plateNo!.length < 4 ? null : b.plateNo!.substring(b.plateNo!.length - 4);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 1),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.secondary),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '${[?plate, if (b.isLowFloor) '저상'].join(' ')}\n${arrivalText(b.secondsToArrival, b.message)}',
        textAlign: TextAlign.center,
        style: theme.textTheme.labelSmall,
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(vertical: 1),
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      border: Border.all(color: color),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(text, style: Theme.of(context).textTheme.labelSmall),
  );
}

class _RoadPainter extends CustomPainter {
  _RoadPainter({required this.color, required this.top, required this.bottom});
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
  bool shouldRepaint(covariant _RoadPainter old) => old.color != color || old.top != top || old.bottom != bottom;
}
