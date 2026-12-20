import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../logic/commute.dart';
import '../logic/widget_content.dart';
import '../models/favorites.dart';
import '../models/transit.dart';
import 'relay_api.dart';
import 'storage.dart';

/// 안드로이드 쪽 위젯 클래스 이름 (android/app/src/main/kotlin/.../TransitWidgetProvider.kt)
const widgetProviderName = 'TransitWidgetProvider';

/// 지금 시간대의 그룹(출근·퇴근) 정보를 서버에서 받아 위젯에 씁니다.
/// 앱에서도, 위젯의 새로고침 버튼(백그라운드)에서도 이 함수 하나로 갱신합니다.
Future<void> refreshHomeWidget(SharedPreferences prefs, {DateTime? now}) async {
  final settings = loadSettings(prefs);
  final groups = loadFavorites(prefs);
  final at = now ?? DateTime.now();
  final id = autoGroupId(at, settings);
  final group = groups.firstWhere((g) => g.id == id, orElse: () => groups.first);
  final api = RelayApi(settings.serverUrl);

  final subway = <String, SubwayArrivals?>{};
  final bus = <String, BusArrivals?>{};
  Future<T?> orNull<T>(Future<T> f) => f.then<T?>((v) => v, onError: (Object _) => null);
  await Future.wait([
    for (final s in group.items.whereType<SubwayFavorite>().map((f) => f.station).toSet())
      orNull(api.subwayArrivals(s)).then((v) => subway[s] = v),
    for (final f in group.items.whereType<BusFavorite>())
      orNull(api.busArrivals(f.region, f.stationId)).then((v) => bus[f.key] = v),
  ]);

  final content = buildWidgetContent(group: group, subway: subway, bus: bus, now: DateTime.now());
  await HomeWidget.saveWidgetData<String>('title', content.title);
  for (var i = 0; i < WidgetContent.maxLines; i++) {
    await HomeWidget.saveWidgetData<String>('line$i', i < content.lines.length ? content.lines[i] : '');
  }
  if (content.lines.isEmpty) {
    await HomeWidget.saveWidgetData<String>('line0', '앱 설정에서 역·정류장을 추가하세요');
  }
  await HomeWidget.updateWidget(androidName: widgetProviderName);
}

/// 위젯의 새로고침 버튼을 누르면 앱이 꺼져 있어도 이 함수가 백그라운드에서 돕니다.
@pragma('vm:entry-point')
Future<void> homeWidgetBackgroundCallback(Uri? uri) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await refreshHomeWidget(prefs);
  } catch (e) {
    debugPrint('위젯 새로고침 실패: $e');
  }
}

/// 앱 시작 때 한 번: 위젯 버튼이 부를 함수를 등록합니다.
Future<void> registerHomeWidget() async {
  try {
    await HomeWidget.registerInteractivityCallback(homeWidgetBackgroundCallback);
  } catch (e) {
    debugPrint('위젯 등록 실패: $e');
  }
}
