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
      darkTheme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark)),
      home: const HomeShell(),
    );
  }
}

class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
              icon: Icon(Icons.directions_bus_outlined), selectedIcon: Icon(Icons.directions_bus), label: '버스'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: '설정'),
        ],
      ),
    );
  }
}
