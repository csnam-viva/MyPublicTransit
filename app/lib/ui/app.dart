import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../state/providers.dart';
import 'bus_screen.dart';
import 'home_screen.dart';
import 'settings_screen.dart';
import 'subway_screen.dart';

class TransitApp extends StatelessWidget {
  const TransitApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF1B7F3B); // 2호선 초록
    return MaterialApp(
      title: '출퇴근 도착 정보',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: seed)),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark),
      ),
      home: const HomeShell(),
    );
  }
}

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // 앱을 내릴 때 홈 화면 위젯을 최신 정보로 맞춥니다.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) ref.read(widgetRefresherProvider)();
  }

  @override
  Widget build(BuildContext context) {
    // 알림이 걸린 역·정류장은 앱이 켜져 있는 동안 계속 받아 알림 시각을 맞춥니다.
    ref.watch(alertSyncProvider);
    final tab = ref.watch(tabProvider);
    return Scaffold(
      body: switch (tab) {
        1 => const SubwayScreen(),
        2 => const BusScreen(),
        3 => const SettingsScreen(),
        _ => const HomeScreen(),
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: ref.read(tabProvider.notifier).go,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: '홈'),
          NavigationDestination(icon: Icon(Icons.subway_outlined), selectedIcon: Icon(Icons.subway), label: '지하철'),
          NavigationDestination(
            icon: Icon(Icons.directions_bus_outlined),
            selectedIcon: Icon(Icons.directions_bus),
            label: '버스',
          ),
          NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: '설정'),
        ],
      ),
    );
  }
}
