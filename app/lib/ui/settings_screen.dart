import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/line_stations.dart';
import '../models/favorites.dart';
import '../models/transit.dart';
import '../state/providers.dart';
import 'common.dart';

/// 4. 즐겨찾기·설정
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  String? editingGroup;

  @override
  Widget build(BuildContext context) {
    final groups = ref.watch(favoritesProvider);
    final settings = ref.watch(settingsProvider);
    final groupId = editingGroup ?? ref.watch(activeGroupProvider).id;
    final group = groups.firstWhere((g) => g.id == groupId, orElse: () => groups.first);
    final favs = ref.read(favoritesProvider.notifier);
    final setS = ref.read(settingsProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('즐겨찾기·설정')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          SectionTitle('즐겨찾기 그룹',
              trailing: SegmentedButton<String>(
                segments: [for (final g in groups) ButtonSegment(value: g.id, label: Text(g.name))],
                selected: {group.id},
                showSelectedIcon: false,
                onSelectionChanged: (s) => setState(() => editingGroup = s.first),
              )),
          if (group.items.isEmpty)
            const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text('아직 없어요. 아래에서 추가하세요.')),
          for (final (i, item) in group.items.indexed)
            ListTile(
              leading: Icon(item is SubwayFavorite ? Icons.subway : Icons.directions_bus),
              title: Text(switch (item) {
                SubwayFavorite f => '${f.station}역 · ${f.line}',
                BusFavorite f => f.name.isEmpty ? '정류장 ${f.stationId}' : f.name,
              }),
              subtitle: Text(switch (item) {
                SubwayFavorite f => switch (f.directions) {
                    DirectionFilter.both => '양방향',
                    DirectionFilter.first => '상행·내선만',
                    DirectionFilter.second => '하행·외선만',
                  },
                BusFavorite f =>
                  '${f.region == 'gyeonggi' ? '경기' : '서울'} ${f.stationId} · ${f.routes.isEmpty ? '모든 버스' : f.routes.join(', ')}',
              }),
              trailing: IconButton(
                tooltip: '삭제',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => favs.removeAt(group.id, i),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.subway),
                label: const Text('지하철역 추가'),
                onPressed: () async {
                  final f = await showDialog<SubwayFavorite>(context: context, builder: (_) => const AddSubwayDialog());
                  if (f != null) favs.addItem(group.id, f);
                },
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.directions_bus),
                label: const Text('버스 정류장 추가'),
                onPressed: () async {
                  final f = await showDialog<BusFavorite>(context: context, builder: (_) => const AddBusDialog());
                  if (f != null) favs.addItem(group.id, f);
                },
              ),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.my_location),
                label: const Text('가까운 정류장 찾기'),
                onPressed: () async {
                  final stop = await showModalBottomSheet<NearbyStop>(
                    context: context,
                    showDragHandle: true,
                    builder: (_) => const NearbyStopsSheet(),
                  );
                  if (stop == null || !context.mounted) return;
                  final f = await showDialog<BusFavorite>(
                    context: context,
                    builder: (_) => AddBusDialog(initialId: stop.arsId, initialName: stop.name),
                  );
                  if (f != null) favs.addItem(group.id, f);
                },
              ),
            ]),
          ),
          const Divider(height: 32),
          const SectionTitle('화면'),
          _Row(
            label: '노선 그래프 전후 역 수',
            child: SegmentedButton<int>(
              segments: const [ButtonSegment(value: 3, label: Text('3역')), ButtonSegment(value: 4, label: Text('4역'))],
              selected: {settings.range},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setS.update((v) => v.copyWith(range: s.first)),
            ),
          ),
          _Row(
            label: '새로고침 주기',
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 15, label: Text('15초')),
                ButtonSegment(value: 30, label: Text('30초')),
                ButtonSegment(value: 60, label: Text('60초')),
              ],
              selected: {settings.refreshSeconds},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setS.update((v) => v.copyWith(refreshSeconds: s.first)),
            ),
          ),
          _Row(
            label: '역·정류장까지 걷는 시간',
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                icon: const Icon(Icons.remove),
                onPressed: settings.walkMinutes > 0
                    ? () => setS.update((v) => v.copyWith(walkMinutes: v.walkMinutes - 1))
                    : null,
              ),
              Text('${settings.walkMinutes}분'),
              IconButton(
                icon: const Icon(Icons.add),
                onPressed: settings.walkMinutes < 30
                    ? () => setS.update((v) => v.copyWith(walkMinutes: v.walkMinutes + 1))
                    : null,
              ),
            ]),
          ),
          _Row(
            label: '퇴근 그룹을 먼저 보여 줄 시각',
            child: DropdownButton<int>(
              value: settings.returnFromHour,
              items: [for (var h = 10; h <= 22; h++) DropdownMenuItem(value: h, child: Text('$h시부터'))],
              onChanged: (h) => h == null ? null : setS.update((v) => v.copyWith(returnFromHour: h)),
            ),
          ),
          const Divider(height: 32),
          const SectionTitle('중계 서버'),
          _ServerUrlField(initial: settings.serverUrl),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(children: [Expanded(child: Text(label)), child]),
      );
}

class _ServerUrlField extends ConsumerStatefulWidget {
  const _ServerUrlField({required this.initial});
  final String initial;

  @override
  ConsumerState<_ServerUrlField> createState() => _ServerUrlFieldState();
}

class _ServerUrlFieldState extends ConsumerState<_ServerUrlField> {
  late final controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void _save() {
    final url = controller.text.trim().replaceAll(RegExp(r'/+$'), '');
    if (!RegExp(r'^https?://').hasMatch(url)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('http:// 또는 https://로 시작해야 해요.')));
      return;
    }
    ref.read(settingsProvider.notifier).update((v) => v.copyWith(serverUrl: url));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('서버 주소를 $url 로 바꿨어요.')));
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: TextField(
                controller: controller,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: '서버 주소', hintText: 'http://192.168.0.10:5080'),
                onSubmitted: (_) => _save(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(onPressed: _save, child: const Text('저장')),
          ]),
          const SizedBox(height: 6),
          Text('에뮬레이터는 ${AppSettings.defaultServerUrl}, 실제 휴대폰은 PC의 내부 IP 주소를 넣으세요.',
              style: Theme.of(context).textTheme.bodySmall),
        ]),
      );
}

/// 지하철역 추가
class AddSubwayDialog extends StatefulWidget {
  const AddSubwayDialog({super.key});

  @override
  State<AddSubwayDialog> createState() => _AddSubwayDialogState();
}

class _AddSubwayDialogState extends State<AddSubwayDialog> {
  final name = TextEditingController();
  String line = '2호선';
  DirectionFilter dir = DirectionFilter.both;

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
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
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
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('취소')),
        FilledButton(
          onPressed: () {
            final station = SubwayFavorite.normalizeStation(name.text);
            if (station.isEmpty) return;
            Navigator.pop(context, SubwayFavorite(station: station, line: line, directions: dir));
          },
          child: const Text('추가'),
        ),
      ],
    );
  }
}

/// 버스 정류장 추가 (가까운 정류장에서 고르면 번호·이름이 채워진 채로 열림)
class AddBusDialog extends StatefulWidget {
  const AddBusDialog({super.key, this.initialId, this.initialName});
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
          child: Column(mainAxisSize: MainAxisSize.min, children: [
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
            TextField(controller: name, decoration: const InputDecoration(labelText: '이름 (내가 알아볼 이름)')),
            TextField(
              controller: routes,
              decoration: const InputDecoration(labelText: '내 버스 (쉼표로 구분, 비우면 전체)', hintText: '146, 341'),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('취소')),
          FilledButton(
            onPressed: () {
              final stationId = BusFavorite.normalizeId(id.text);
              if (stationId.isEmpty) return;
              final list = routes.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
              Navigator.pop(
                context,
                BusFavorite(region: region, stationId: stationId, name: name.text.trim(), routes: list),
              );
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
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('가까운 버스 정류장 (서울, 300m 안)', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            FutureBuilder<List<NearbyStop>>(
              future: future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
                }
                if (snap.hasError) {
                  return Column(children: [
                    ErrorText(snap.error.toString()),
                    TextButton(onPressed: () => setState(() => future = _load()), child: const Text('다시 찾기')),
                  ]);
                }
                final stops = snap.requireData;
                if (stops.isEmpty) return const Text('300m 안에 정류장이 없어요.');
                return ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: ListView(shrinkWrap: true, children: [
                    for (final s in stops)
                      ListTile(
                        leading: const Icon(Icons.directions_bus),
                        title: Text(s.name),
                        subtitle: Text('정류장 ${s.arsId}${s.distanceMeters != null ? ' · ${s.distanceMeters}m' : ''}'),
                        onTap: () => Navigator.pop(context, s),
                      ),
                  ]),
                );
              },
            ),
          ]),
        ),
      );
}
