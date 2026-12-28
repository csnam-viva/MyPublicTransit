import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/line_stations.dart';
import '../models/favorites.dart';
import '../models/transit.dart';
import '../state/providers.dart';
import 'stop_finder_screen.dart';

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

/// 즐겨찾기 수정 창을 열고, 고친 내용으로 바꿉니다. 들어 있던 그룹이 처음에 골라져 있습니다. 바꿨으면 true.
Future<bool> editFavoriteFlow(BuildContext context, WidgetRef ref, FavoriteItem item) async {
  final groups = ref.read(favoritesProvider);
  final memberOf = {
    for (final g in groups)
      if (g.items.any((i) => i.key == item.key)) g.id,
  };
  final r = await showDialog<AddedFavorite>(
    context: context,
    builder: (_) => switch (item) {
      SubwayFavorite f => AddSubwayDialog(groups: groups, initialGroupIds: memberOf, initial: f),
      BusFavorite f => AddBusDialog(groups: groups, initialGroupIds: memberOf, initial: f),
    },
  );
  if (r == null) return false;
  ref.read(favoritesProvider.notifier).replaceItem(item, r.item, r.groupIds);
  // 지하철·버스 탭에서 보고 있던 항목이면 고친 것으로 계속 봅니다.
  switch (r.item) {
    case SubwayFavorite f when ref.read(selectedSubwayProvider)?.key == item.key:
      ref.read(selectedSubwayProvider.notifier).select(f);
    case BusFavorite f when ref.read(selectedBusProvider)?.key == item.key:
      ref.read(selectedBusProvider.notifier).select(f);
    default:
  }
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

/// 정류장 찾기 화면(지도·버스 번호·이름 검색)을 엽니다. 고르면 즐겨찾기에 들어갑니다.
Future<bool> findBusStopFlow(BuildContext context, {required Set<String> initialGroups}) async {
  final added = await Navigator.push<bool>(
    context,
    MaterialPageRoute(builder: (_) => StopFinderScreen(initialGroups: initialGroups)),
  );
  return added == true;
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
  const AddSubwayDialog({super.key, required this.groups, required this.initialGroupIds, this.initial});
  final List<FavoriteGroup> groups;
  final Set<String> initialGroupIds;

  /// 수정할 때 원래 값
  final SubwayFavorite? initial;

  @override
  State<AddSubwayDialog> createState() => _AddSubwayDialogState();
}

class _AddSubwayDialogState extends State<AddSubwayDialog> {
  late final name = TextEditingController(text: widget.initial?.station ?? '');
  late String line = widget.initial?.line ?? '2호선';
  late DirectionFilter dir = widget.initial?.directions ?? DirectionFilter.both;
  late Set<String> groupIds = {...widget.initialGroupIds};
  bool get editing => widget.initial != null;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loop = lineTable[line]?.isLoop ?? false;
    final typed = name.text.trim().replaceAll(' ', '');
    final plain = typed.length > 2 && typed.endsWith('역') ? typed.substring(0, typed.length - 1) : typed;
    final official = officialStation(typed);
    return AlertDialog(
      title: Text(editing ? '지하철역 수정' : '지하철역 추가'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: name,
              autofocus: true,
              decoration: InputDecoration(
                labelText: '역 이름',
                hintText: '예: 강남',
                helperText: plain.isNotEmpty && official != plain ? '공식 이름 "$official"(으)로 저장해요' : null,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: lineNames.contains(line) ? line : null,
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
            if (!lineVariants.containsKey(line))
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
          child: Text(editing ? '저장' : '추가'),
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
    this.initial,
  });
  final List<FavoriteGroup> groups;
  final Set<String> initialGroupIds;
  final String? initialId;
  final String? initialName;

  /// 수정할 때 원래 값
  final BusFavorite? initial;

  @override
  State<AddBusDialog> createState() => _AddBusDialogState();
}

class _AddBusDialogState extends State<AddBusDialog> {
  late final id = TextEditingController(text: widget.initial?.stationId ?? widget.initialId ?? '');
  late final name = TextEditingController(text: widget.initial?.name ?? widget.initialName ?? '');
  late final routes = TextEditingController(text: widget.initial?.routes.join(', ') ?? '');
  late String region = widget.initial?.region ?? 'seoul';
  bool get editing => widget.initial != null;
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
    title: Text(editing ? '버스 정류장 수정' : '버스 정류장 추가'),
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
        child: Text(editing ? '저장' : '추가'),
      ),
    ],
  );
}
