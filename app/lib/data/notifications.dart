import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

/// 알림 예약 창구. 테스트에서는 가짜로 바꿔 끼웁니다.
abstract class AlertScheduler {
  Future<void> schedule(int id, DateTime when, String title, String body);
  Future<void> cancel(int id);

  /// 알림 권한을 묻습니다 (안드로이드 13 이상). 허용되면 true.
  Future<bool> requestPermission();

  /// 정확한 시각 알림이 가능한지. 아니면 휴대폰이 몇 분 늦게 띄울 수 있습니다.
  Future<bool> canExact();

  /// 정확한 시각 알림 허용 화면을 엽니다 (사용자가 직접 켬).
  Future<void> openExactSettings();
}

class LocalAlertScheduler implements AlertScheduler {
  LocalAlertScheduler(this._plugin);
  final FlutterLocalNotificationsPlugin _plugin;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'arrival',
      '도착 알림',
      channelDescription: '지하철·버스 도착과 나갈 시간을 알려 줍니다.',
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.reminder,
    ),
  );

  static Future<LocalAlertScheduler> init() async {
    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
    );
    return LocalAlertScheduler(plugin);
  }

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  @override
  Future<void> schedule(int id, DateTime when, String title, String body) async {
    // 이미 지난 시각이면 바로 띄웁니다.
    if (!when.isAfter(DateTime.now().add(const Duration(seconds: 5)))) {
      await _plugin.show(id: id, title: title, body: body, notificationDetails: _details);
      return;
    }
    await _plugin.zonedSchedule(
      id: id,
      scheduledDate: tz.TZDateTime.from(when.toUtc(), tz.UTC),
      notificationDetails: _details,
      androidScheduleMode: await canExact()
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      title: title,
      body: body,
    );
  }

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Future<bool> requestPermission() async => await _android?.requestNotificationsPermission() ?? true;

  @override
  Future<bool> canExact() async => await _android?.canScheduleExactNotifications() ?? false;

  @override
  Future<void> openExactSettings() async => _android?.requestExactAlarmsPermission();
}

/// 휴대폰 밖(테스트 등)에서 쓰는 아무것도 안 하는 예약 창구
class NoopAlertScheduler implements AlertScheduler {
  @override
  Future<void> schedule(int id, DateTime when, String title, String body) async {}
  @override
  Future<void> cancel(int id) async {}
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<bool> canExact() async => false;
  @override
  Future<void> openExactSettings() async {}
}
