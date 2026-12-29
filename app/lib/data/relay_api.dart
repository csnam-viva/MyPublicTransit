import 'package:dio/dio.dart';

import '../models/transit.dart';

/// 중계 서버 호출. 공공 API 인증키는 서버에만 있고 앱에는 없습니다.
class RelayApi {
  RelayApi(String baseUrl, {Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: baseUrl,
              connectTimeout: const Duration(seconds: 5),
              receiveTimeout: const Duration(seconds: 15),
            ),
          );

  final Dio _dio;

  Future<SubwayArrivals> subwayArrivals(String station) async =>
      SubwayArrivals.fromJson(await _get('/api/subway/${Uri.encodeComponent(station)}'));

  Future<TrainPositions> trainPositions(String line) async =>
      TrainPositions.fromJson(await _get('/api/subway/lines/${Uri.encodeComponent(line)}/positions'));

  Future<BusArrivals> busArrivals(String region, String stationId) async =>
      BusArrivals.fromJson(await _get('/api/bus/$stationId', {'region': region}));

  /// 위치는 소수점 셋째 자리(약 100m)로 줄여서 보냅니다.
  Future<List<NearbyStop>> nearbyStops(double lat, double lng, {int radius = 300}) async {
    final j = await _get('/api/bus/nearby', {
      'lat': lat.toStringAsFixed(3),
      'lng': lng.toStringAsFixed(3),
      'radius': radius,
    });
    final stops = j['stops'];
    return stops is List ? stops.whereType<Map<String, dynamic>>().map(NearbyStop.fromJson).toList() : [];
  }

  /// 주변 정류장 (서울·경기). 위치는 소수점 셋째 자리(약 100m)로 줄여서 보냅니다.
  Future<StopsResult> stopsNearby(double lat, double lng, {int radius = 500}) async => StopsResult.fromJson(
    await _get('/api/bus/stops/nearby', {
      'lat': lat.toStringAsFixed(3),
      'lng': lng.toStringAsFixed(3),
      'radius': radius,
    }),
  );

  /// 정류장 이름 또는 서울 표지판 번호 5자리
  Future<StopsResult> searchStops(String query) async =>
      StopsResult.fromJson(await _get('/api/bus/stops/search', {'q': query}));

  /// 버스 번호로 노선 찾기. 위치를 주면 방면별로 가장 가까운 정류장이 붙습니다.
  Future<RouteSearchResult> searchRoutes(String number, {double? lat, double? lng}) async => RouteSearchResult.fromJson(
    await _get('/api/bus/routes/search', {
      'q': number,
      if (lat != null && lng != null) 'lat': lat.toStringAsFixed(3),
      if (lat != null && lng != null) 'lng': lng.toStringAsFixed(3),
    }),
  );

  /// 노선지도: 노선의 정류장 전체
  Future<RouteStops> routeStops(String region, String routeId) async =>
      RouteStops.fromJson(await _get('/api/bus/routes/$region/$routeId/stops'));

  /// "이상해요" 기록을 서버 기록 폴더에 남깁니다. 서버가 저장한 시각을 돌려줍니다.
  Future<DateTime?> sendReport(Map<String, dynamic> report) async {
    try {
      final res = await _dio.post<Map<String, dynamic>>('/api/reports', data: report);
      return DateTime.tryParse(res.data?['savedAt']?.toString() ?? '');
    } on DioException catch (e) {
      throw RelayException.fromDio(e);
    }
  }

  Future<Map<String, dynamic>> _get(String path, [Map<String, dynamic>? query]) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>(path, queryParameters: query);
      return res.data ?? const {};
    } on DioException catch (e) {
      throw RelayException.fromDio(e);
    }
  }
}

/// 화면에 그대로 보여 줄 수 있는 오류 문장
class RelayException implements Exception {
  RelayException(this.message);
  final String message;

  factory RelayException.fromDio(DioException e) {
    final data = e.response?.data;
    final detail = switch (data) {
      Map m => (m['detail'] ?? m['title'])?.toString(),
      String t when t.isNotEmpty => t, // 400은 문장 하나로 옴
      _ => null,
    };
    final status = e.response?.statusCode;
    return switch (e.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.connectionError => RelayException('중계 서버에 연결하지 못했어요. 설정의 서버 주소와 서버 실행 여부를 확인하세요.'),
      DioExceptionType.receiveTimeout => RelayException('서버 응답이 늦어요. 잠시 뒤 다시 시도합니다.'),
      _ when status == 502 => RelayException('공공 API 오류: ${detail ?? '알 수 없음'}'),
      _ when status == 504 => RelayException('공공 API 응답이 늦어요.'),
      _ when status == 400 => RelayException(detail ?? '잘못된 요청이에요.'),
      _ when status == 413 => RelayException(detail ?? '기록이 너무 커요.'),
      _ when status == 429 => RelayException('요청이 너무 많아요. 잠시 후 다시 시도하세요.'),
      _ when status == 503 => RelayException(detail ?? '오늘 조회 한도를 넘었어요.'),
      _ => RelayException('서버 오류${status != null ? ' ($status)' : ''}'),
    };
  }

  @override
  String toString() => message;
}
