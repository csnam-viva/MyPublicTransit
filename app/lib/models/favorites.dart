import 'package:flutter/foundation.dart' show kReleaseMode;

import '../data/line_stations.dart';

// 즐겨찾기와 설정. 휴대폰 안(SharedPreferences)에 JSON으로 저장합니다.

enum DirectionFilter { both, first, second }

/// 즐겨찾기 한 줄: 지하철역 또는 버스 정류장
sealed class FavoriteItem {
  const FavoriteItem();
  Map<String, dynamic> toJson();

  /// 같은 역·정류장인지 가리는 값 (그룹 사이에서 같은 항목 찾기)
  String get key;

  static FavoriteItem? fromJson(Map<String, dynamic> j) => switch (j['type']) {
    'subway' => SubwayFavorite.fromJson(j),
    'bus' => BusFavorite.fromJson(j),
    _ => null,
  };
}

class SubwayFavorite extends FavoriteItem {
  const SubwayFavorite({required this.station, required this.line, this.directions = DirectionFilter.both});

  /// API에 넣는 역 이름 ("강남역"이 아니라 "강남")
  final String station;

  /// "2호선" 같은 노선 이름
  final String line;

  /// both: 양방향, first: 상행·내선만, second: 하행·외선만
  final DirectionFilter directions;

  @override
  String get key => 'subway|$station|$line';

  @override
  Map<String, dynamic> toJson() => {'type': 'subway', 'station': station, 'line': line, 'directions': directions.name};

  factory SubwayFavorite.fromJson(Map<String, dynamic> j) => SubwayFavorite(
    station: j['station'] as String? ?? '',
    line: j['line'] as String? ?? '',
    directions: DirectionFilter.values.asNameMap()[j['directions']] ?? DirectionFilter.both,
  );

  /// 사용자가 "강남역"이라고 적어도 API 이름 "강남"으로, "가산디지털"은 "가산디지털단지"로 바꿉니다.
  static String normalizeStation(String input) => officialStation(input);
}

class BusFavorite extends FavoriteItem {
  const BusFavorite({required this.region, required this.stationId, required this.name, this.routes = const []});

  /// "seoul" 또는 "gyeonggi"
  final String region;

  /// 서울: 정류소 고유번호 5자리(22009), 경기: 정류소 ID
  final String stationId;
  final String name;

  /// 내 버스. 비어 있으면 전체
  final List<String> routes;

  @override
  String get key => '$region|$stationId';

  @override
  Map<String, dynamic> toJson() => {
    'type': 'bus',
    'region': region,
    'stationId': stationId,
    'name': name,
    'routes': routes,
  };

  factory BusFavorite.fromJson(Map<String, dynamic> j) => BusFavorite(
    region: j['region'] as String? ?? 'seoul',
    stationId: j['stationId'] as String? ?? '',
    name: j['name'] as String? ?? '',
    routes: (j['routes'] as List?)?.map((e) => e.toString()).toList() ?? const [],
  );

  /// 표지판 번호 "22-009"를 "22009"로
  static String normalizeId(String input) => input.replaceAll(RegExp(r'[^0-9]'), '');
}

class FavoriteGroup {
  const FavoriteGroup({required this.id, required this.name, required this.items});
  final String id; // "commute", "return", "pinned"
  final String name;

  /// 홈 맨 위에 시간과 상관없이 늘 보이는 "즐겨찾기" 묶음 (편집 화면의 별 버튼)
  static const pinnedId = 'pinned';
  static const pinned = FavoriteGroup(id: pinnedId, name: '즐겨찾기', items: []);

  bool get isPinned => id == pinnedId;

  /// 예전에 저장한 목록에 즐겨찾기 묶음이 없으면 맨 뒤에 붙입니다.
  static List<FavoriteGroup> withPinned(List<FavoriteGroup> groups) =>
      groups.any((g) => g.isPinned) ? groups : [...groups, pinned];
  final List<FavoriteItem> items;

  FavoriteGroup copyWith({List<FavoriteItem>? items}) => FavoriteGroup(id: id, name: name, items: items ?? this.items);

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'items': items.map((e) => e.toJson()).toList()};

  factory FavoriteGroup.fromJson(Map<String, dynamic> j) => FavoriteGroup(
    id: j['id'] as String? ?? '',
    name: j['name'] as String? ?? '',
    items: (j['items'] as List? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(FavoriteItem.fromJson)
        .whereType<FavoriteItem>()
        .toList(),
  );

  /// 처음 설치했을 때 보이는 예시 (설정에서 바꿀 수 있음)
  static List<FavoriteGroup> defaults() => const [
    FavoriteGroup(
      id: 'commute',
      name: '출근',
      items: [
        SubwayFavorite(station: '강남', line: '2호선'),
        BusFavorite(region: 'seoul', stationId: '22009', name: '강남역.신분당선', routes: ['146', '341', 'M4403']),
      ],
    ),
    FavoriteGroup(
      id: 'return',
      name: '퇴근',
      items: [SubwayFavorite(station: '역삼', line: '2호선')],
    ),
    FavoriteGroup.pinned,
  ];
}

class AppSettings {
  const AppSettings({
    this.serverUrl = defaultServerUrl,
    this.range = 3,
    this.refreshSeconds = 30,
    this.walkMinutes = 5,
    this.returnFromHour = 14,
  });

  /// 기본 서버 주소. 출시용은 빌드할 때 넣습니다:
  /// `flutter build appbundle --dart-define-from-file=config/release.json` (RELAY_URL 항목).
  /// 넣지 않으면 개발용으로 안드로이드 에뮬레이터에서 PC의 localhost(10.0.2.2:5080)를 씁니다.
  static const defaultServerUrl = String.fromEnvironment('RELAY_URL', defaultValue: 'http://10.0.2.2:5080');

  /// 출시용(release) 빌드는 https 주소만 씁니다. http는 안드로이드 설정에서도 막혀 있습니다.
  static const requireHttps = kReleaseMode;

  final String serverUrl;
  final int range; // 노선 그래프 전후 역 수 (3 또는 4)
  final int refreshSeconds; // 15, 30, 60
  final int walkMinutes; // 역·정류장까지 걷는 시간
  final int returnFromHour; // 이 시각부터 퇴근 그룹을 먼저 보여 줌

  AppSettings copyWith({String? serverUrl, int? range, int? refreshSeconds, int? walkMinutes, int? returnFromHour}) =>
      AppSettings(
        serverUrl: serverUrl ?? this.serverUrl,
        range: range ?? this.range,
        refreshSeconds: refreshSeconds ?? this.refreshSeconds,
        walkMinutes: walkMinutes ?? this.walkMinutes,
        returnFromHour: returnFromHour ?? this.returnFromHour,
      );

  Map<String, dynamic> toJson() => {
    'serverUrl': serverUrl,
    'range': range,
    'refreshSeconds': refreshSeconds,
    'walkMinutes': walkMinutes,
    'returnFromHour': returnFromHour,
  };

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
    serverUrl: _savedServerUrl(j['serverUrl'] as String?),
    range: j['range'] as int? ?? 3,
    refreshSeconds: j['refreshSeconds'] as int? ?? 30,
    walkMinutes: j['walkMinutes'] as int? ?? 5,
    returnFromHour: j['returnFromHour'] as int? ?? 14,
  );
}

/// 저장된 서버 주소. 출시용 빌드에서 예전에 넣은 http 주소가 남아 있으면 기본 주소로 돌립니다.
String _savedServerUrl(String? saved) =>
    saved == null || serverUrlProblem(saved, requireHttps: AppSettings.requireHttps) != null
    ? AppSettings.defaultServerUrl
    : saved;

/// 서버 주소에 문제가 있으면 안내 문구, 없으면 null
String? serverUrlProblem(String url, {required bool requireHttps}) {
  if (requireHttps) {
    return url.startsWith('https://') ? null : '출시용 앱은 https:// 주소만 쓸 수 있어요.';
  }
  return RegExp(r'^https?://').hasMatch(url) ? null : 'http:// 또는 https://로 시작해야 해요.';
}
