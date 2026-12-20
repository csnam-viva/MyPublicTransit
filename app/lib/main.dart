import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/home_widget_sync.dart';
import 'data/notifications.dart';
import 'state/providers.dart';
import 'ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final scheduler = await LocalAlertScheduler.init();
  await registerHomeWidget();
  runApp(
    ProviderScope(
      overrides: [sharedPrefsProvider.overrideWithValue(prefs), alertSchedulerProvider.overrideWithValue(scheduler)],
      child: const TransitApp(),
    ),
  );
  // 앱을 열 때 위젯도 한 번 맞춥니다 (실패해도 앱에는 영향 없음).
  refreshHomeWidget(prefs).catchError((_) {});
}
