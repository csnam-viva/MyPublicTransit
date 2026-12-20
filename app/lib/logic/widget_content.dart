import 'package:intl/intl.dart';

import '../models/favorites.dart';
import '../models/transit.dart';
import 'commute.dart';

/// 홈 화면 위젯에 보일 내용. 위젯은 앱이 안 켜져 있으면 저절로 갱신되지 않으므로
/// "N분 뒤" 대신 도착 예정 시각(08:21)으로 적어 시간이 지나도 뜻이 맞게 합니다.
class WidgetContent {
  const WidgetContent({required this.title, required this.lines});
  final String title;
  final List<String> lines;

  static const maxLines = 6;
}

final _hm = DateFormat('HH:mm');

String _at(DateTime now, int? seconds, String fallback) {
  if (seconds == null) return fallback.isEmpty ? '정보 없음' : fallback;
  return _hm.format(now.add(Duration(seconds: seconds)));
}

WidgetContent buildWidgetContent({
  required FavoriteGroup group,
  required Map<String, SubwayArrivals?> subway,
  required Map<String, BusArrivals?> bus,
  required DateTime now,
}) {
  final lines = <String>[];
  for (final item in group.items) {
    switch (item) {
      case SubwayFavorite f:
        final data = subway[f.station];
        if (data == null) {
          lines.add('${f.station} 정보 없음');
          break;
        }
        final byDir = trainsByDirection(data.trains, line: f.line);
        final dirs = filterDirections(byDir.keys, f.directions);
        if (dirs.isEmpty) lines.add('${f.station} 도착 예정 없음');
        for (final d in dirs) {
          final times = byDir[d]!.map((t) => _at(now, t.secondsToArrival, t.message)).join(' · ');
          lines.add('${f.station} $d $times');
        }
      case BusFavorite f:
        final data = bus[f.key];
        final label = f.name.isEmpty ? f.stationId : f.name;
        if (data == null) {
          lines.add('$label 정보 없음');
          break;
        }
        final routes = f.routes.isEmpty
            ? data.routes.take(3).toList()
            : data.routes.where((r) => f.routes.contains(r.routeName)).toList();
        if (routes.isEmpty) lines.add('$label 도착 예정 없음');
        for (final r in routes) {
          final times = r.buses.take(2).map((b) => _at(now, b.secondsToArrival, b.message)).join(' · ');
          lines.add('${r.routeName} ${times.isEmpty ? '정보 없음' : times}');
        }
    }
  }
  return WidgetContent(
    title: '${group.name} · ${_hm.format(now)} 기준',
    lines: lines.length > WidgetContent.maxLines ? lines.sublist(0, WidgetContent.maxLines) : lines,
  );
}
