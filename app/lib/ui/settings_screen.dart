import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/favorites.dart';
import '../state/providers.dart';
import 'add_favorite.dart';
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
    final alertsCount = ref.watch(alertsProvider).length;
    final setS = ref.read(settingsProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('즐겨찾기·설정')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          SectionTitle(
            '즐겨찾기 그룹',
            trailing: SegmentedButton<String>(
              segments: [for (final g in groups) ButtonSegment(value: g.id, label: Text(g.name))],
              selected: {group.id},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => editingGroup = s.first),
            ),
          ),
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
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.subway),
                  label: const Text('지하철역 추가'),
                  onPressed: () => addSubwayFlow(context, ref, initialGroups: {group.id}),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.directions_bus),
                  label: const Text('버스 정류장 추가'),
                  onPressed: () => addBusFlow(context, ref, initialGroups: {group.id}),
                ),
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('정류장 찾기 (지도)'),
                  onPressed: () => findBusStopFlow(context, initialGroups: {group.id}),
                ),
              ],
            ),
          ),
          const Divider(height: 32),
          const SectionTitle('화면'),
          _Row(
            label: '노선 그래프 전후 역 수',
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 3, label: Text('3역')),
                ButtonSegment(value: 4, label: Text('4역')),
              ],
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
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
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
              ],
            ),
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
          const SectionTitle('알림·위젯'),
          const _ExactAlarmRow(),
          ListTile(
            leading: const Icon(Icons.notifications_active_outlined),
            title: const Text('예정된 도착 알림'),
            subtitle: Text(alertsCount == 0 ? '없음 (지하철·버스 화면의 종 모양 버튼으로 추가)' : '$alertsCount개 (홈 화면 위에서 취소)'),
          ),
          ListTile(
            leading: const Icon(Icons.widgets_outlined),
            title: const Text('홈 화면 위젯 지금 갱신'),
            subtitle: const Text('휴대폰 바탕화면을 길게 눌러 위젯 > 출퇴근 도착을 추가하세요.'),
            trailing: const Icon(Icons.refresh),
            onTap: () async {
              await ref.read(widgetRefresherProvider)();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('위젯을 갱신했어요.')));
              }
            },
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
    child: Row(
      children: [
        Expanded(child: Text(label)),
        child,
      ],
    ),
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
    final problem = serverUrlProblem(url, requireHttps: AppSettings.requireHttps);
    if (problem != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(problem)));
      return;
    }
    ref.read(settingsProvider.notifier).update((v) => v.copyWith(serverUrl: url));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('서버 주소를 $url 로 바꿨어요.')));
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(labelText: '서버 주소', hintText: AppSettings.defaultServerUrl),
                onSubmitted: (_) => _save(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(onPressed: _save, child: const Text('저장')),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          AppSettings.requireHttps
              ? '기본 주소: ${AppSettings.defaultServerUrl}'
              : '기본 ${AppSettings.defaultServerUrl}. 개발 중에는 PC 내부 IP나 NAS의 Tailscale 주소(http)도 쓸 수 있어요.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    ),
  );
}

/// 정확한 시각 알림: 꺼져 있으면 휴대폰이 알림을 몇 분 늦게 띄울 수 있습니다.
class _ExactAlarmRow extends ConsumerStatefulWidget {
  const _ExactAlarmRow();

  @override
  ConsumerState<_ExactAlarmRow> createState() => _ExactAlarmRowState();
}

class _ExactAlarmRowState extends ConsumerState<_ExactAlarmRow> with WidgetsBindingObserver {
  bool? exact;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // 휴대폰 설정에서 돌아오면 다시 확인
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final v = await ref.read(alertSchedulerProvider).canExact();
    if (mounted) setState(() => exact = v);
  }

  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.alarm),
    title: const Text('정확한 시각에 알림'),
    subtitle: Text(switch (exact) {
      null => '확인 중',
      true => '켜짐',
      false => '꺼짐: 알림이 몇 분 늦을 수 있어요. 눌러서 휴대폰 설정에서 켤 수 있어요.',
    }),
    onTap: exact == false ? () => ref.read(alertSchedulerProvider).openExactSettings() : null,
  );
}
