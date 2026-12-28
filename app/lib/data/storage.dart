import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/alert.dart';
import '../models/favorites.dart';

// 휴대폰 안에 저장하는 키. 앱과 홈 화면 위젯의 백그라운드 새로고침이 함께 씁니다.
const settingsKey = 'settings.v1';
const favoritesKey = 'favorites.v1';
const alertsKey = 'alerts.v1';

AppSettings loadSettings(SharedPreferences p) {
  final raw = p.getString(settingsKey);
  if (raw == null) return const AppSettings();
  try {
    return AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  } catch (_) {
    return const AppSettings();
  }
}

Future<void> saveSettings(SharedPreferences p, AppSettings s) => p.setString(settingsKey, jsonEncode(s.toJson()));

List<FavoriteGroup> loadFavorites(SharedPreferences p) {
  final raw = p.getString(favoritesKey);
  if (raw == null) return FavoriteGroup.defaults();
  try {
    final list = (jsonDecode(raw) as List).whereType<Map<String, dynamic>>().map(FavoriteGroup.fromJson).toList();
    return list.isEmpty ? FavoriteGroup.defaults() : FavoriteGroup.withPinned(list);
  } catch (_) {
    return FavoriteGroup.defaults();
  }
}

Future<void> saveFavorites(SharedPreferences p, List<FavoriteGroup> groups) =>
    p.setString(favoritesKey, jsonEncode(groups.map((g) => g.toJson()).toList()));

List<ArrivalAlert> loadAlerts(SharedPreferences p) {
  final raw = p.getString(alertsKey);
  if (raw == null) return const [];
  try {
    return (jsonDecode(raw) as List)
        .whereType<Map<String, dynamic>>()
        .map(ArrivalAlert.fromJson)
        .whereType<ArrivalAlert>()
        .toList();
  } catch (_) {
    return const [];
  }
}

Future<void> saveAlerts(SharedPreferences p, List<ArrivalAlert> alerts) =>
    p.setString(alertsKey, jsonEncode(alerts.map((a) => a.toJson()).toList()));
