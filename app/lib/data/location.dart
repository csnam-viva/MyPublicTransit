import 'package:geolocator/geolocator.dart';

/// 앱을 쓰는 동안 한 번만 위치를 읽습니다 (백그라운드 위치는 쓰지 않음).
/// 실패하면 화면에 보여 줄 문장을 담은 [LocationException]을 던집니다.
Future<({double lat, double lng})> currentLocation() async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw LocationException('휴대폰의 위치 서비스가 꺼져 있어요.');
  }
  var perm = await Geolocator.checkPermission();
  if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
  if (perm == LocationPermission.denied) throw LocationException('위치 권한을 허용하지 않았어요.');
  if (perm == LocationPermission.deniedForever) {
    throw LocationException('위치 권한이 꺼져 있어요. 휴대폰 설정 > 앱에서 허용할 수 있어요.');
  }
  final p = await Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 15)),
  );
  return (lat: p.latitude, lng: p.longitude);
}

class LocationException implements Exception {
  LocationException(this.message);
  final String message;
  @override
  String toString() => message;
}
