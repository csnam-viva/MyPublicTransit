import 'package:flutter_test/flutter_test.dart';
import 'package:my_public_transit/models/favorites.dart';
import 'package:my_public_transit/models/transit.dart';

void main() {
  test('지하철 도착 JSON을 읽고 방면을 뽑는다', () {
    final a = SubwayArrivals.fromJson({
      'station': '강남',
      'source': 'live',
      'fetchedAt': '2026-12-17T08:12:30+09:00',
      'trains': [
        {
          'trainNo': '2214',
          'direction': '외선',
          'heading': '성수행 - 교대방면',
          'destination': '성수',
          'message': '전역 도착',
          'secondsToArrival': 90,
        },
        {'trainNo': '2218', 'direction': '외선', 'destination': '성수', 'message': '곧 도착', 'secondsToArrival': null},
      ],
    });
    expect(a.trains, hasLength(2));
    expect(a.trains.first.towards, '교대');
    expect(a.trains.first.secondsToArrival, 90);
    expect(a.trains[1].towards, isNull);
    expect(a.trains[1].secondsToArrival, isNull);
    expect(a.fetchedAt, isNotNull);
  });

  test('버스 혼잡도가 비어 있으면 정보없음', () {
    final b = BusArrivalItem.fromJson({'message': '곧 도착', 'congestion': ''});
    expect(b.congestion, '정보없음');
  });

  test('즐겨찾기 그룹은 JSON으로 저장했다가 그대로 읽힌다', () {
    final groups = FavoriteGroup.defaults();
    final back = groups.map((g) => FavoriteGroup.fromJson(g.toJson())).toList();
    expect(back.first.items.first, isA<SubwayFavorite>());
    final bus = back.first.items[1] as BusFavorite;
    expect(bus.routes, ['146', '341', 'M4403']);
    expect(back[1].name, '퇴근');
  });

  test('역 이름과 정류장 번호 정리', () {
    expect(SubwayFavorite.normalizeStation(' 강남역 '), '강남');
    expect(SubwayFavorite.normalizeStation('역삼'), '역삼');
    expect(SubwayFavorite.normalizeStation('서울역'), '서울'); // API 이름은 "서울"
    expect(BusFavorite.normalizeId('22-009'), '22009');
  });

  test('설정에 모르는 값이 있어도 기본값으로 읽힌다', () {
    final s = AppSettings.fromJson({'range': 4});
    expect(s.range, 4);
    expect(s.refreshSeconds, 30);
    expect(s.serverUrl, AppSettings.defaultServerUrl);
  });

  group('서버 주소 확인', () {
    test('개발용은 http, https 모두 된다', () {
      expect(serverUrlProblem('http://100.1.2.3:7070', requireHttps: false), isNull);
      expect(serverUrlProblem('https://a.ts.net:10000', requireHttps: false), isNull);
      expect(serverUrlProblem('a.ts.net', requireHttps: false), isNotNull);
    });

    test('출시용은 https만 된다', () {
      expect(serverUrlProblem('https://a.ts.net:10000', requireHttps: true), isNull);
      expect(serverUrlProblem('http://100.1.2.3:7070', requireHttps: true), contains('https://'));
    });
  });
}
