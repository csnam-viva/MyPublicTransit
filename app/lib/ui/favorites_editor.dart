import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/favorites.dart';
import '../state/providers.dart';
import 'add_favorite.dart';

/// 지하철·버스 탭의 편집 화면: 별로 홈 즐겨찾기에 넣고, 출근·퇴근 칩으로 그룹을 바꾸고,
/// 연필로 고치고, 휴지통으로 지우고, 아래 버튼으로 추가합니다.
class FavoritesEditor extends ConsumerWidget {
  const FavoritesEditor({super.key, required this.subway});

  /// true면 지하철역, false면 버스 정류장
  final bool subway;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(favoritesProvider);
    final active = ref.watch(activeGroupProvider);
    final items = subway ? ref.watch(allSubwayFavoritesProvider) : ref.watch(allBusFavoritesProvider);
    final notifier = ref.read(favoritesProvider.notifier);
    final pinned = ref.watch(pinnedGroupProvider);
    final chipGroups = groups.where((g) => !g.isPinned).toList();
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text('별을 누르면 홈 맨 위 즐겨찾기에 늘 보여요. 칩으로 출근·퇴근 그룹에 넣거나 빼고, 연필로 고칩니다.', style: theme.textTheme.bodySmall),
        ),
        if (items.isEmpty)
          Padding(padding: const EdgeInsets.all(16), child: Text(subway ? '즐겨찾기한 지하철역이 없어요.' : '즐겨찾기한 버스 정류장이 없어요.')),
        for (final item in items)
          Card(
            margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
              child: Row(
                children: [
                  Icon(subway ? Icons.subway : Icons.directions_bus, color: theme.colorScheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_title(item), style: theme.textTheme.titleMedium),
                        Text(_subtitle(item), style: theme.textTheme.bodySmall),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          children: [
                            for (final g in chipGroups)
                              FilterChip(
                                label: Text(g.name),
                                visualDensity: VisualDensity.compact,
                                selected: g.items.any((i) => i.key == item.key),
                                onSelected: (v) => notifier.setMembership(g.id, item, v),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Builder(
                    builder: (context) {
                      final starred = pinned.items.any((i) => i.key == item.key);
                      return IconButton(
                        tooltip: starred ? '홈 즐겨찾기에서 빼기' : '홈 즐겨찾기에 넣기',
                        icon: Icon(
                          starred ? Icons.star : Icons.star_border,
                          color: starred ? Colors.amber.shade700 : null,
                        ),
                        onPressed: () => notifier.togglePinned(item),
                      );
                    },
                  ),
                  IconButton(
                    tooltip: '수정',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => editFavoriteFlow(context, ref, item),
                  ),
                  IconButton(
                    tooltip: '삭제',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () {
                      // 되돌리기용으로 지우기 전 소속 그룹을 기억합니다.
                      final memberOf = {
                        for (final g in groups)
                          if (g.items.any((i) => i.key == item.key)) g.id,
                      };
                      notifier.removeEverywhere(item);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('${_title(item)}을(를) 지웠어요.'),
                          action: SnackBarAction(label: '되돌리기', onPressed: () => notifier.addToGroups(item, memberOf)),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (subway)
                FilledButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('지하철역 추가'),
                  onPressed: () => addSubwayFlow(context, ref, initialGroups: {active.id}),
                )
              else ...[
                FilledButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('정류장 번호로 추가'),
                  onPressed: () => addBusFlow(context, ref, initialGroups: {active.id}),
                ),
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('정류장 찾기 (지도)'),
                  onPressed: () => findBusStopFlow(context, initialGroups: {active.id}),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  String _title(FavoriteItem item) => switch (item) {
    SubwayFavorite f => '${f.station}역 · ${f.line}',
    BusFavorite f => f.name.isEmpty ? '정류장 ${f.stationId}' : f.name,
  };

  String _subtitle(FavoriteItem item) => switch (item) {
    SubwayFavorite f => switch (f.directions) {
      DirectionFilter.both => '양방향',
      DirectionFilter.first => '상행·내선만',
      DirectionFilter.second => '하행·외선만',
    },
    BusFavorite f =>
      '${f.region == 'gyeonggi' ? '경기' : '서울'} ${f.stationId} · ${f.routes.isEmpty ? '모든 버스' : f.routes.join(', ')}',
  };
}
