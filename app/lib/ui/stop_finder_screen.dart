import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../models/favorites.dart';
import '../models/transit.dart';
import '../state/providers.dart';
import 'common.dart';

/// 서울시청 (위치를 못 읽었을 때 지도 시작점)
const _cityHall = LatLng(37.5663, 126.9779);
const _distance = Distance();

/// 내 위치에서 정류장까지 거리(m). 앱 안에서 정확한 위치로 다시 잽니다.
int? _metersFrom(LatLng? me, BusStop s) => me == null || !s.hasPosition
    ? s.distanceMeters
    : _distance.as(LengthUnit.Meter, me, LatLng(s.latitude!, s.longitude!)).round();

String _distanceText(int? m) => m == null ? '' : (m < 1000 ? '${m}m' : '${(m / 1000).toStringAsFixed(1)}km');

/// 버스 정류장 찾기: 내 주변(지도), 버스 번호, 정류장 검색. 고르면 즐겨찾기에 넣고 닫힙니다.
class StopFinderScreen extends ConsumerStatefulWidget {
  const StopFinderScreen({super.key, required this.initialGroups});
  final Set<String> initialGroups;

  @override
  ConsumerState<StopFinderScreen> createState() => _StopFinderScreenState();
}

class _StopFinderScreenState extends ConsumerState<StopFinderScreen> {
  /// 정확한 내 위치 (휴대폰 안에서만 씀). 서버에는 약 100m 단위로 줄여 보냅니다.
  LatLng? me;
  String? locationError;
  bool locating = true;

  @override
  void initState() {
    super.initState();
    _locate();
  }

  Future<void> _locate() async {
    setState(() {
      locating = true;
      locationError = null;
    });
    try {
      final p = await ref.read(locationReaderProvider)();
      if (mounted) setState(() => me = LatLng(p.lat, p.lng));
    } catch (e) {
      if (mounted) setState(() => locationError = e.toString());
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  Future<void> pick(BusStop stop, {List<String> routes = const []}) async {
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => StopPickSheet(stop: stop, preChecked: routes, initialGroups: widget.initialGroups),
    );
    if (added == true && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('버스 정류장 찾기'),
        bottom: const TabBar(
          tabs: [
            Tab(text: '내 주변'),
            Tab(text: '버스 번호'),
            Tab(text: '정류장 검색'),
          ],
        ),
      ),
      body: TabBarView(
        physics: const NeverScrollableScrollPhysics(), // 지도를 옆으로 끌 때 탭이 넘어가지 않게
        children: [
          _NearbyTab(finder: this),
          _RouteTab(finder: this),
          _SearchTab(finder: this),
        ],
      ),
    ),
  );
}

/// 위치를 못 읽었을 때 한 줄 안내
class _LocationNote extends StatelessWidget {
  const _LocationNote({required this.finder, required this.text});
  final _StopFinderScreenState finder;
  final String text;

  @override
  Widget build(BuildContext context) {
    if (finder.locating || finder.me != null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${finder.locationError ?? '위치를 읽지 못했어요.'} $text',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          TextButton(onPressed: finder._locate, child: const Text('다시 읽기')),
        ],
      ),
    );
  }
}

class _Warnings extends StatelessWidget {
  const _Warnings(this.warnings);
  final List<String> warnings;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final w in warnings)
        Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: ErrorText(w, small: true)),
    ],
  );
}

// ── 내 주변 (지도) ─────────────────────────────────────

class _NearbyTab extends ConsumerStatefulWidget {
  const _NearbyTab({required this.finder});
  final _StopFinderScreenState finder;

  @override
  ConsumerState<_NearbyTab> createState() => _NearbyTabState();
}

class _NearbyTabState extends ConsumerState<_NearbyTab> with AutomaticKeepAliveClientMixin {
  final map = MapController();
  LatLng? searchedAt; // 마지막으로 찾은 지도 가운데
  LatLng? center; // 지금 지도 가운데
  Future<StopsResult>? result;
  bool mapReady = false;
  bool searchedMe = false;

  @override
  bool get wantKeepAlive => true;

  _StopFinderScreenState get finder => widget.finder;

  void _search(LatLng at) {
    setState(() {
      searchedAt = at;
      result = ref.read(apiProvider).stopsNearby(at.latitude, at.longitude);
    });
  }

  void _goToMe() {
    final me = finder.me;
    if (me == null) return;
    if (mapReady) map.move(me, 16);
    _search(me);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final me = finder.me;
    // 위치를 처음 읽으면 그 자리에서 한 번 찾습니다.
    if (me != null && !searchedMe) {
      searchedMe = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _goToMe());
    }
    if (me == null && !finder.locating && searchedAt == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && searchedAt == null) _search(_cityHall);
      });
    }
    final moved = center != null && searchedAt != null && _distance.as(LengthUnit.Meter, center!, searchedAt!) > 150;
    final tiles = ref.watch(mapTilesProvider);
    final cs = Theme.of(context).colorScheme;

    return FutureBuilder<StopsResult>(
      future: result,
      builder: (context, snap) {
        final stops = snap.data?.stops ?? const <BusStop>[];
        final reference = me ?? searchedAt;
        final sorted = [...stops]
          ..sort((a, b) => (_metersFrom(reference, a) ?? 1 << 30).compareTo(_metersFrom(reference, b) ?? 1 << 30));

        return Column(
          children: [
            SizedBox(
              height: 300,
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: map,
                    options: MapOptions(
                      initialCenter: me ?? _cityHall,
                      initialZoom: 16,
                      minZoom: 10,
                      maxZoom: 19,
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                      ),
                      onMapReady: () => mapReady = true,
                      onPositionChanged: (camera, hasGesture) {
                        if (hasGesture) setState(() => center = camera.center);
                      },
                    ),
                    children: [
                      if (tiles)
                        TileLayer(
                          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'io.github.csnamviva.my_public_transit',
                          maxZoom: 19,
                        ),
                      MarkerLayer(
                        markers: [
                          for (final s in stops.where((s) => s.hasPosition))
                            Marker(
                              point: LatLng(s.latitude!, s.longitude!),
                              width: 36,
                              height: 36,
                              child: GestureDetector(
                                onTap: () => finder.pick(s),
                                child: Semantics(
                                  label: '${s.name} 정류장',
                                  button: true,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: s.region == 'gyeonggi' ? cs.tertiary : cs.secondary,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: cs.surface, width: 2),
                                    ),
                                    child: Icon(Icons.directions_bus, size: 18, color: cs.onSecondary),
                                  ),
                                ),
                              ),
                            ),
                          if (me != null)
                            Marker(
                              point: me,
                              width: 22,
                              height: 22,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Colors.blue,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 3),
                                ),
                              ),
                            ),
                        ],
                      ),
                      SimpleAttributionLayer(
                        builder: (_) => const Text('© OpenStreetMap 기여자', style: TextStyle(fontSize: 11)),
                      ),
                    ],
                  ),
                  Positioned(
                    left: 8,
                    top: 8,
                    child: Row(
                      children: [
                        if (me != null)
                          FloatingActionButton.small(
                            heroTag: 'me',
                            tooltip: '내 위치',
                            onPressed: _goToMe,
                            child: const Icon(Icons.my_location),
                          ),
                      ],
                    ),
                  ),
                  if (moved)
                    Positioned(
                      top: 8,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: FilledButton.icon(
                          icon: const Icon(Icons.search),
                          label: const Text('이 지역에서 찾기'),
                          onPressed: () => _search(center!),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            _LocationNote(finder: finder, text: '지도를 옮겨 "이 지역에서 찾기"를 누르세요.'),
            if (snap.hasData) _Warnings(snap.data!.warnings),
            Expanded(
              child: switch (snap.connectionState) {
                ConnectionState.none => const Center(child: Text('위치를 읽는 중이에요…')),
                ConnectionState.waiting || ConnectionState.active => const Center(child: CircularProgressIndicator()),
                _ when snap.hasError => Padding(
                  padding: const EdgeInsets.all(16),
                  child: ErrorText(snap.error.toString()),
                ),
                _ when sorted.isEmpty => const Center(child: Text('이 근처(500m)에 정류장이 없어요.')),
                _ => ListView(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${me != null ? '내 위치' : '지도 가운데'}에서 가까운 순 · ${sorted.length}곳',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          SourceBadge(snap.data!.source),
                        ],
                      ),
                    ),
                    for (final s in sorted)
                      _StopTile(stop: s, meters: _metersFrom(reference, s), onTap: () => finder.pick(s)),
                  ],
                ),
              },
            ),
          ],
        );
      },
    );
  }
}

class _StopTile extends StatelessWidget {
  const _StopTile({required this.stop, required this.meters, required this.onTap, this.subtitlePrefix});
  final BusStop stop;
  final int? meters;
  final VoidCallback onTap;
  final String? subtitlePrefix;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.directions_bus),
    title: Text(stop.name),
    subtitle: Text([?subtitlePrefix, '${stop.regionName} ${stop.number ?? stop.id}'].join(' · ')),
    trailing: Text(_distanceText(meters)),
    onTap: onTap,
  );
}

// ── 버스 번호 ──────────────────────────────────────────

class _RouteTab extends ConsumerStatefulWidget {
  const _RouteTab({required this.finder});
  final _StopFinderScreenState finder;

  @override
  ConsumerState<_RouteTab> createState() => _RouteTabState();
}

class _RouteTabState extends ConsumerState<_RouteTab> with AutomaticKeepAliveClientMixin {
  final query = TextEditingController();
  Future<RouteSearchResult>? result;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  void _search() {
    final q = query.text.trim();
    if (q.isEmpty) return;
    FocusScope.of(context).unfocus();
    final me = widget.finder.me;
    setState(() {
      result = ref.read(apiProvider).searchRoutes(q, lat: me?.latitude, lng: me?.longitude);
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final me = widget.finder.me;
    final theme = Theme.of(context);
    return Column(
      children: [
        _SearchField(controller: query, hint: '버스 번호 (예: 146, M4403)', onSearch: _search),
        _LocationNote(finder: widget.finder, text: '가까운 정류장 없이 노선만 보여요.'),
        Expanded(
          child: FutureBuilder<RouteSearchResult>(
            future: result,
            builder: (context, snap) {
              if (result == null) {
                return const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('버스 번호를 넣으면, 그 버스가 서는 정류장 중 내 위치에서 가까운 곳을 방면별로 보여 줘요.'),
                );
              }
              if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
              if (snap.hasError) {
                return Padding(padding: const EdgeInsets.all(16), child: ErrorText(snap.error.toString()));
              }
              final data = snap.requireData;
              return ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  _Warnings(data.warnings),
                  if (data.routes.isEmpty)
                    const Padding(padding: EdgeInsets.all(16), child: Text('그 번호의 버스를 찾지 못했어요.')),
                  for (final r in data.routes)
                    Card(
                      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              child: Row(
                                children: [
                                  Text(
                                    r.routeName,
                                    style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      [
                                        r.region == 'gyeonggi' ? '경기' : '서울',
                                        ?r.routeType,
                                        if (r.start != null && r.end != null) '${r.start} ↔ ${r.end}',
                                      ].join(' · '),
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (r.nearestStops.isEmpty)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                                child: Text(
                                  me == null ? '위치가 없어 가까운 정류장을 고르지 못했어요.' : '정류장 정보가 없어요.',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                            for (final s in r.nearestStops)
                              _StopTile(
                                stop: s,
                                meters: _metersFrom(me, s),
                                subtitlePrefix: s.direction == null ? null : '${s.direction} 방면',
                                onTap: () => widget.finder.pick(s, routes: [r.routeName]),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

// ── 정류장 검색 ────────────────────────────────────────

class _SearchTab extends ConsumerStatefulWidget {
  const _SearchTab({required this.finder});
  final _StopFinderScreenState finder;

  @override
  ConsumerState<_SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends ConsumerState<_SearchTab> with AutomaticKeepAliveClientMixin {
  final query = TextEditingController();
  Future<StopsResult>? result;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  void _search() {
    final q = query.text.trim().replaceAll('-', '');
    if (q.length < 2) return;
    FocusScope.of(context).unfocus();
    setState(() {
      result = ref.read(apiProvider).searchStops(q);
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final me = widget.finder.me;
    return Column(
      children: [
        _SearchField(controller: query, hint: '정류장 이름 또는 번호 (예: 강남역, 22009)', onSearch: _search),
        Expanded(
          child: FutureBuilder<StopsResult>(
            future: result,
            builder: (context, snap) {
              if (result == null) {
                return const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('정류장 이름이나 표지판의 번호(서울 5자리)로 찾아요. 집에 있으면서 회사 앞 정류장을 고를 때 좋아요.'),
                );
              }
              if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
              if (snap.hasError) {
                return Padding(padding: const EdgeInsets.all(16), child: ErrorText(snap.error.toString()));
              }
              final data = snap.requireData;
              final stops = [...data.stops];
              if (me != null) {
                stops.sort((a, b) => (_metersFrom(me, a) ?? 1 << 30).compareTo(_metersFrom(me, b) ?? 1 << 30));
              }
              return ListView(
                children: [
                  _Warnings(data.warnings),
                  if (stops.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('찾는 정류장이 없어요.')),
                  for (final s in stops)
                    _StopTile(
                      stop: s,
                      meters: me == null ? null : _metersFrom(me, s),
                      onTap: () => widget.finder.pick(s),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.hint, required this.onSearch});
  final TextEditingController controller;
  final String hint;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => onSearch(),
            decoration: InputDecoration(hintText: hint, prefixIcon: const Icon(Icons.search)),
          ),
        ),
        const SizedBox(width: 8),
        FilledButton(onPressed: onSearch, child: const Text('찾기')),
      ],
    ),
  );
}

// ── 고르기 창 ─────────────────────────────────────────

/// 정류장을 고른 뒤: 이름, 내 버스(이 정류장에 오는 노선 체크), 넣을 그룹을 정해 추가합니다.
class StopPickSheet extends ConsumerStatefulWidget {
  const StopPickSheet({super.key, required this.stop, required this.preChecked, required this.initialGroups});
  final BusStop stop;
  final List<String> preChecked;
  final Set<String> initialGroups;

  @override
  ConsumerState<StopPickSheet> createState() => _StopPickSheetState();
}

class _StopPickSheetState extends ConsumerState<StopPickSheet> {
  late final name = TextEditingController(text: widget.stop.name);
  late Set<String> routes = {...widget.preChecked};
  late Set<String> groups = {...widget.initialGroups};

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  void _add() {
    final s = widget.stop;
    final fav = BusFavorite(region: s.region, stationId: s.id, name: name.text.trim(), routes: routes.toList()..sort());
    ref.read(favoritesProvider.notifier).addToGroups(fav, groups);
    final groupNames = ref.read(favoritesProvider).where((g) => groups.contains(g.id)).map((g) => g.name).join('·');
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${fav.name}을(를) $groupNames에 넣었어요.')));
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.stop;
    final theme = Theme.of(context);
    final allGroups = ref.watch(favoritesProvider);
    final arrivals = ref.watch(busArrivalsProvider((region: s.region, stationId: s.id)));

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${s.regionName} 정류장 ${s.number ?? s.id}', style: theme.textTheme.bodySmall),
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: '이름 (내가 알아볼 이름)'),
              ),
              const SizedBox(height: 12),
              Text('내 버스 (비우면 모든 버스)', style: theme.textTheme.titleSmall),
              const SizedBox(height: 4),
              AsyncView(
                value: arrivals,
                compact: true,
                builder: (data) {
                  final names = {...data.routes.map((r) => r.routeName), ...widget.preChecked}.toList()..sort();
                  if (names.isEmpty) return const Text('지금 이 정류장에 오는 버스 정보가 없어요.');
                  return Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final n in names)
                        FilterChip(
                          label: Text(n),
                          selected: routes.contains(n),
                          onSelected: (v) => setState(() => v ? routes.add(n) : routes.remove(n)),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              Text('넣을 그룹', style: theme.textTheme.titleSmall),
              Wrap(
                spacing: 8,
                children: [
                  for (final g in allGroups)
                    FilterChip(
                      label: Text(g.name),
                      selected: groups.contains(g.id),
                      onSelected: (v) => setState(() => v ? groups.add(g.id) : groups.remove(g.id)),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: groups.isEmpty || name.text.trim().isEmpty && s.name.isEmpty ? null : _add,
                  child: const Text('즐겨찾기에 추가'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
