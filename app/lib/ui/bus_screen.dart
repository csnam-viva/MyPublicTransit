import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/commute.dart';
import '../models/favorites.dart';
import '../models/transit.dart';
import '../state/providers.dart';
import 'common.dart';

/// 3. 버스 정류장 상세: 도착 예정 버스, 내 버스만 보기, 혼잡도·저상
class BusScreen extends ConsumerWidget {
  const BusScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favs = ref.watch(allBusFavoritesProvider);
    final picked = ref.watch(selectedBusProvider);
    final fav = picked ?? (favs.isEmpty ? null : favs.first);

    return Scaffold(
      appBar: AppBar(title: Text(fav == null ? '버스' : (fav.name.isEmpty ? fav.stationId : fav.name))),
      body: fav == null
          ? EmptyHint('즐겨찾기한 버스 정류장이 없어요.', onGo: () => ref.read(tabProvider.notifier).go(3))
          : ListView(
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
                              label: Text(f.name.isEmpty ? f.stationId : f.name),
                              selected: f.region == fav.region && f.stationId == fav.stationId,
                              onSelected: (_) => ref.read(selectedBusProvider.notifier).select(f),
                            ),
                          ),
                      ],
                    ),
                  ),
                _StopDetail(key: ValueKey('${fav.region}|${fav.stationId}'), fav: fav),
              ],
            ),
    );
  }
}

class _StopDetail extends ConsumerStatefulWidget {
  const _StopDetail({super.key, required this.fav});
  final BusFavorite fav;

  @override
  ConsumerState<_StopDetail> createState() => _StopDetailState();
}

class _StopDetailState extends ConsumerState<_StopDetail> {
  late bool mineOnly = widget.fav.routes.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final fav = widget.fav;
    final value = ref.watch(busArrivalsProvider((region: fav.region, stationId: fav.stationId)));

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(
        '${fav.region == 'gyeonggi' ? '경기' : '서울'} · 정류장 ${fav.stationId}',
        trailing: value.hasValue ? UpdatedAt(value.requireValue.fetchedAt, source: value.requireValue.source) : null,
      ),
      if (fav.routes.isNotEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(spacing: 8, runSpacing: 4, children: [
            FilterChip(
              label: const Text('내 버스만 보기'),
              selected: mineOnly,
              onSelected: (v) => setState(() => mineOnly = v),
            ),
            for (final r in fav.routes) Chip(label: Text(r), visualDensity: VisualDensity.compact),
          ]),
        ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: AsyncView(
          value: value,
          builder: (data) {
            final shown = mineOnly ? data.routes.where((r) => fav.routes.contains(r.routeName)).toList() : data.routes;
            final hidden = data.routes.length - shown.length;
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (shown.isEmpty)
                const Padding(padding: EdgeInsets.all(8), child: Text('도착 예정인 버스가 없어요.')),
              for (final r in shown) _RouteCard(route: r),
              if (hidden > 0)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text('다른 버스 $hidden개는 숨겼어요.', style: Theme.of(context).textTheme.bodySmall),
                ),
            ]);
          },
        ),
      ),
    ]);
  }
}

class _RouteCard extends StatelessWidget {
  const _RouteCard({required this.route});
  final BusRouteArrival route;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(route.routeName, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(width: 8),
            if (route.direction != null && route.direction!.isNotEmpty)
              Expanded(child: Text('${route.direction} 방면', style: theme.textTheme.bodySmall))
            else
              const Spacer(),
          ]),
          const SizedBox(height: 6),
          if (route.buses.isEmpty) const Text('도착 정보 없음'),
          for (final (i, b) in route.buses.take(2).indexed) _BusLine(bus: b, first: i == 0),
        ]),
      ),
    );
  }
}

class _BusLine extends StatelessWidget {
  const _BusLine({required this.bus, required this.first});
  final BusArrivalItem bus;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final b = bus;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        SizedBox(
          width: 76,
          child: Text(arrivalText(b.secondsToArrival, b.message),
              style: (first ? theme.textTheme.titleMedium : theme.textTheme.bodyLarge)
                  ?.copyWith(fontWeight: first ? FontWeight.bold : null)),
        ),
        if (b.stopsAway != null) Text('${b.stopsAway}번째 전  ', style: theme.textTheme.bodySmall),
        CongestionChip(b.congestion),
        if (b.isLowFloor) const _Tag('저상'),
        if (b.remainingSeats != null) _Tag('빈자리 ${b.remainingSeats}'),
        if (b.isLastBus) const _Tag('막차'),
      ]),
    );
  }
}

class CongestionChip extends StatelessWidget {
  const CongestionChip(this.level, {super.key});
  final String level;

  @override
  Widget build(BuildContext context) {
    if (level == '정보없음') return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final (bg, fg) = switch (level) {
      '여유' => (Colors.green.shade100, Colors.green.shade900),
      '보통' => (Colors.amber.shade100, Colors.brown.shade800),
      _ => (cs.errorContainer, cs.onErrorContainer), // 혼잡·매우혼잡
    };
    return Container(
      margin: const EdgeInsets.only(right: 4),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
      child: Text(level, style: TextStyle(fontSize: 12, color: fg)),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(right: 4),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(border: Border.all(color: cs.outline), borderRadius: BorderRadius.circular(4)),
      child: Text(text, style: const TextStyle(fontSize: 12)),
    );
  }
}
