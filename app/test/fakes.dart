import 'package:my_public_transit/data/notifications.dart';
import 'package:my_public_transit/data/relay_api.dart';
import 'package:my_public_transit/models/transit.dart';
import 'package:my_public_transit/state/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 서버 없이 화면을 시험하는 가짜 API (서버 mock 응답과 같은 모양)
class FakeApi extends RelayApi {
  FakeApi() : super('http://fake');

  int nearbyCalls = 0;
  int subwayCalls = 0;
  int busCalls = 0;

  /// 다음 응답의 남은 초를 이만큼 줄입니다 (시간이 흐른 것처럼)
  int elapsed = 0;
  ({double lat, double lng})? lastNearby;

  static final fetched = DateTime.parse('2026-12-17T08:12:30+09:00');

  @override
  Future<SubwayArrivals> subwayArrivals(String station) async {
    subwayCalls++;
    return SubwayArrivals.fromJson({
      'station': station,
      'source': 'mock',
      'fetchedAt': fetched.toIso8601String(),
      'trains': [
        _t('2131', '내선', '성수', '성수행 - 역삼방면', 30, '$station 진입'),
        _t('2135', '내선', '성수', '성수행 - 역삼방면', 360, '[3]번째 전역 (방배)'),
        _t('2214', '외선', '성수', '성수행 - 교대방면', 90, '전역 도착'),
        _t('2218', '외선', '성수', '성수행 - 교대방면', 600, '10분 후 (선릉)'),
      ].map((t) => {...t, 'secondsToArrival': (t['secondsToArrival'] as int) - elapsed}).toList(),
    });
  }

  static Map<String, dynamic> _t(String no, String dir, String dest, String heading, int sec, String msg) => {
    'trainNo': no,
    'lineId': '1002',
    'lineName': '2호선',
    'direction': dir,
    'heading': heading,
    'destination': dest,
    'message': msg,
    'arrivalStatus': '운행중',
    'secondsToArrival': sec,
  };

  @override
  Future<TrainPositions> trainPositions(String line) async => TrainPositions.fromJson({
    'line': line,
    'source': 'mock',
    'fetchedAt': fetched.toIso8601String(),
    'trains': [
      {
        'trainNo': '2131',
        'stationId': '1002000222',
        'stationName': '강남',
        'direction': '내선',
        'destination': '성수',
        'status': '진입',
      },
      {
        'trainNo': '2135',
        'stationId': '1002000225',
        'stationName': '방배',
        'direction': '내선',
        'destination': '성수',
        'status': '출발',
      },
      {
        'trainNo': '2127',
        'stationId': '1002000219',
        'stationName': '삼성',
        'direction': '내선',
        'destination': '성수',
        'status': '도착',
      },
      {
        'trainNo': '2214',
        'stationId': '1002000221',
        'stationName': '역삼',
        'direction': '외선',
        'destination': '성수',
        'status': '도착',
      },
      {
        'trainNo': '2209',
        'stationId': '1002000224',
        'stationName': '서초',
        'direction': '외선',
        'destination': '성수',
        'status': '출발',
      },
    ],
  });

  @override
  Future<BusArrivals> busArrivals(String region, String stationId) async {
    busCalls++;
    return BusArrivals.fromJson({
      'region': region,
      'stationId': stationId,
      'stationName': '강남역.신분당선',
      'source': 'mock',
      'fetchedAt': fetched.toIso8601String(),
      'routes': [
        {
          'routeName': '146',
          'direction': '상계주공7단지',
          'buses': [
            {'message': '3분후[1번째 전]', 'secondsToArrival': 180, 'stopsAway': 1, 'isLowFloor': true, 'congestion': '여유'},
            {'message': '12분후[6번째 전]', 'secondsToArrival': 720, 'stopsAway': 6, 'congestion': '혼잡'},
          ],
        },
        {
          'routeName': '740',
          'direction': '덕은동',
          'buses': [
            {'message': '5분후', 'secondsToArrival': 300, 'congestion': '보통'},
          ],
        },
      ],
    });
  }

  @override
  Future<List<NearbyStop>> nearbyStops(double lat, double lng, {int radius = 300}) async {
    nearbyCalls++;
    lastNearby = (lat: lat, lng: lng);
    return const [
      NearbyStop(arsId: '22009', name: '강남역.신분당선', distanceMeters: 85),
      NearbyStop(arsId: '22008', name: '강남역', distanceMeters: 140),
    ];
  }
}

/// 예약된 알림을 기록만 하는 가짜 알림 창구
class FakeScheduler implements AlertScheduler {
  final scheduled = <int, ({DateTime when, String title, String body})>{};
  bool allow = true;

  @override
  Future<void> schedule(int id, DateTime when, String title, String body) async =>
      scheduled[id] = (when: when, title: title, body: body);
  @override
  Future<void> cancel(int id) async => scheduled.remove(id);
  @override
  Future<bool> requestPermission() async => allow;
  @override
  Future<bool> canExact() async => true;
  @override
  Future<void> openExactSettings() async {}
}

/// 테스트용 ProviderScope 설정. 08시(출근 시간)로 고정하고 자동 새로고침은 끕니다.
Future<List> testOverrides(
  FakeApi api, {
  DateTime? now,
  Map<String, Object> prefs = const {},
  FakeScheduler? scheduler,
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final p = await SharedPreferences.getInstance();
  final clock = now ?? DateTime(2026, 12, 17, 8, 12);
  return [
    sharedPrefsProvider.overrideWithValue(p),
    apiProvider.overrideWithValue(api),
    clockProvider.overrideWithValue(() => clock),
    tickProvider.overrideWith((ref) => const Stream<int>.empty()),
    locationReaderProvider.overrideWithValue(() async => (lat: 37.49794, lng: 127.02762)),
    alertSchedulerProvider.overrideWithValue(scheduler ?? FakeScheduler()),
    widgetRefresherProvider.overrideWithValue(() async {}),
  ];
}
