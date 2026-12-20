import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/line_stations.dart';
import '../models/favorites.dart';
import '../models/transit.dart';
import '../state/providers.dart';
import 'common.dart';

/// 추가 창에서 고른 항목과 넣을 그룹
typedef AddedFavorite = ({FavoriteItem item, Set<String> groupIds});

/// 지하철역 추가 창을 열고, 고른 그룹에 넣습니다. 추가했으면 true.
Future<bool> addSubwayFlow(BuildContext context, WidgetRef ref, {required Set<String> initialGroups}) async {
  final r = await showDialog<AddedFavorite>(
    context: context,
    builder: (_) => AddSubwayDialog(groups: ref.read(favoritesProvider), initialGroupIds: initialGroups),
  );
  if (r == null) return false;
  ref.read(favoritesProvider.notifier).addToGroups(r.item, r.groupIds);
  return true;
}

/// 버스 정류장 추가 창 (번호를 직접 넣기)
Future<bool> addBusFlow(
  BuildContext context,
  WidgetRef ref, {
  required Set<String> initialGroups,
  NearbyStop? from,
}) async {
  final r = await showDialog<AddedFavorite>(
    context: context,
    builder: (_) => AddBusDialog(
      groups: ref.read(favoritesProvider),
      initialGroupIds: initialGroups,
      initialId: from?.arsId,
      initialName: from?.name,
    ),
  );
  if (r == null) return false;
  ref.read(favoritesProvider.notifier).addToGroups(r.item, r.groupIds);
  return true;
}

/// 가까운 정류장 목록에서 고른 뒤 추가 창을 엽니다.
Future<bool> addNearbyBusFlow(BuildContext context, WidgetRef ref, {required Set<String> initialGroups}) async {
  final stop = await showModalBottomSheet<NearbyStop>(
    context: context,
    showDragHandle: true,
    builder: (_) => const NearbyStopsSheet(),
  );
  if (stop == null || !context.mounted) return false;
  return addBusFlow(context, ref, initialGroups: initialGroups, from: stop);
}

/// 넣을 그룹 고르기 (출근·퇴근)
class _GroupChips extends StatelessWidget {
  const _GroupChips({required this.groups, required this.selected, required this.onChanged});
  final List<FavoriteGroup> groups;
  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 12),
      const Text('넣을 그룹'),
      const SizedBox(height: 4),
      Wrap(
        spacing: 8,
        children: [
          for (final g in groups)
            FilterChip(
              label: Text(g.name),
              selected: selected.contains(g.id),
              onSelected: (v) => onChanged(v ? {...selected, g.id} : ({...selected}..remove(g.id))),
            ),
        ],
      ),
      if (selected.isEmpty)
        Text('그룹을 하나 이상 고르세요.', style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12)),
    ],
  );
}

/// 지하철역 추가
class AddSubwayDialog extends StatefulWidget {
  const AddSubwayDialog({super.key, required this.groups, required this.initialGroupIds});
  final List<FavoriteGroup> groups;
  final Set<String> initialGroupIds;

  @override
  State<AddSubwayDialog> createState() => _AddSubwayDialogState();
}

class _AddSubwayDialogState extends State<AddSubwayDialog> {
  final name = TextEditingController();
  String line = '2호선';
  DirectionFilter dir = DirectionFilter.both;
  late Set<String> groupIds = {...widget.initialGroupIds};

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loop = lineTable[line]?.isLoop ?? false;
    return AlertDialog(
      title: const Text('지하철역 추가'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: name,
              autofocus: true,
              decoration: const InputDecoration(labelText: '역 이름', hintText: '예: 강남'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: line,
              decoration: const InputDecoration(labelText: '노선'),
              items: [for (final l in lineNames) DropdownMenuItem(value: l, child: Text(l))],
              onChanged: (v) => setState(() => line = v ?? line),
            ),
            const SizedBox(height: 12),
            const Text('방향'),
            const SizedBox(height: 4),
            SegmentedButton<DirectionFilter>(
              segments: [
                const ButtonSegment(value: DirectionFilter.both, label: Text('양방향')),
                ButtonSegment(value: DirectionFilter.first, label: Text(loop ? '내선' : '상행')),
                ButtonSegment(value: DirectionFilter.second, label: Text(loop ? '외선' : '하행')),
              ],
              selected: {dir},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => dir = s.first),
            ),
            if (!lineTable.containsKey(line))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('이 노선은 아직 노선 그래프 없이 도착 정보만 보여요.', style: Theme.of(context).textTheme.bodySmall),
              ),
            _GroupChips(groups: widget.groups, selected: groupIds, onChanged: (v) => setState(() => groupIds = v)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('취소')),
        FilledButton(
          onPressed: groupIds.isEmpty
              ? null
              : () {
                  final station = SubwayFavorite.normalizeStation(name.text);
                  if (station.isEmpty) return;
                  Navigator.pop<AddedFavorite>(context, (
                    item: SubwayFavorite(station: station, line: line, directions: dir),
                    groupIds: groupIds,
                  ));
                },
          child: const Text('추가'),
        ),
      ],
    );
  }
}

/// 버스 정류장 추가 (가까운 정류장에서 고르면 번호·이름이 채워진 채로 열림)
class AddBusDialog extends StatefulWidget {
  const AddBusDialog({
    super.key,
    required this.groups,
    required this.initialGroupIds,
    this.initialId,
    this.initialName,
  });
  final List<FavoriteGroup> groups;
  final Set<String> initialGroupIds;
  final String? initialId;
  final String? initialName;

  @override
  State<AddBusDialog> createState() => _AddBusDialogState();
}

class _AddBusDialogState extends State<AddBusDialog> {
  late final id = TextEditingController(text: widget.initialId ?? '');
  late final name = TextEditingController(text: widget.initialName ?? '');
  final routes = TextEditingController();
  String region = 'seoul';
  late Set<String> groupIds = {...widget.initialGroupIds};

  @override
  void dispose() {
    id.dispose();
    name.dispose();
    routes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('버스 정류장 추가'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'seoul', label: Text('서울')),
              ButtonSegment(value: 'gyeonggi', label: Text('경기')),
            ],
            selected: {region},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => region = s.first),
          ),
          TextField(
            controller: id,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: region == 'seoul' ? '정류장 번호 (표지판 5자리)' : '정류소 ID',
              hintText: region == 'seoul' ? '예: 22009' : '예: 200000078',
            ),
          ),
          TextField(
            controller: name,
            decoration: const InputDecoration(labelText: '이름 (내가 알아볼 이름)'),
          ),
          TextField(
            controller: routes,
            decoration: const InputDecoration(labelText: '내 버스 (쉼표로 구분, 비우면 전체)', hintText: '146, 341'),
          ),
          _GroupChips(groups: widget.groups, selected: groupIds, onChanged: (v) => setState(() => groupIds = v)),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('취소')),
      FilledButton(
        onPressed: groupIds.isEmpty
            ? null
            : () {
                final stationId = BusFavorite.normalizeId(id.text);
                if (stationId.isEmpty) return;
                final list = routes.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
                Navigator.pop<AddedFavorite>(context, (
                  item: BusFavorite(region: region, stationId: stationId, name: name.text.trim(), routes: list),
                  groupIds: groupIds,
                ));
              },
        child: const Text('추가'),
      ),
    ],
  );
}

/// 가까운 서울 버스 정류장 (위치는 약 100m 단위로 줄여서 서버에 보냄)
class NearbyStopsSheet extends ConsumerStatefulWidget {
  const NearbyStopsSheet({super.key});

  @override
  ConsumerState<NearbyStopsSheet> createState() => _NearbyStopsSheetState();
}

class _NearbyStopsSheetState extends ConsumerState<NearbyStopsSheet> {
  late Future<List<NearbyStop>> future = _load();

  Future<List<NearbyStop>> _load() async {
    final loc = await ref.read(locationReaderProvider)();
    return ref.read(apiProvider).nearbyStops(loc.lat, loc.lng);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('가까운 버스 정류장 (서울, 300m 안)', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          FutureBuilder<List<NearbyStop>>(
            future: future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snap.hasError) {
                return Column(
                  children: [
                    ErrorText(snap.error.toString()),
                    TextButton(onPressed: () => setState(() => future = _load()), child: const Text('다시 찾기')),
                  ],
                );
              }
              final stops = snap.requireData;
              if (stops.isEmpty) return const Text('300m 안에 정류장이 없어요.');
              return ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 360),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final s in stops)
                      ListTile(
                        leading: const Icon(Icons.directions_bus),
                        title: Text(s.name),
                        subtitle: Text('정류장 ${s.arsId}${s.distanceMeters != null ? ' · ${s.distanceMeters}m' : ''}'),
                        onTap: () => Navigator.pop(context, s),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    ),
  );
}
