import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/alert.dart';
import '../state/providers.dart';

/// 열차·버스 한 대에 도착 알림을 거는 아래 창.
/// [secondsToArrival]이 없으면 알림을 걸 수 없습니다.
Future<void> showAlertSheet(
  BuildContext context,
  WidgetRef ref, {
  required String kind,
  required String stationKey,
  required String targetKey,
  required String title,
  required int? secondsToArrival,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  if (secondsToArrival == null) {
    messenger.showSnackBar(const SnackBar(content: Text('남은 시간을 몰라서 알림을 걸 수 없어요.')));
    return;
  }
  final now = ref.read(clockProvider)();
  final due = now.add(Duration(seconds: secondsToArrival));
  final walk = ref.read(settingsProvider).walkMinutes;
  final choice = await showModalBottomSheet<(AlertMode, int)>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) {
      Widget option(AlertMode mode, int lead, String label) {
        final at = due.subtract(Duration(minutes: lead));
        final passed = !at.isAfter(now);
        return ListTile(
          leading: Icon(mode == AlertMode.leave ? Icons.directions_walk : Icons.notifications_outlined),
          title: Text(label),
          subtitle: Text(passed ? '이미 지난 시각이에요' : '${DateFormat('HH:mm').format(at)}에 알려요'),
          enabled: !passed,
          onTap: () => Navigator.pop(context, (mode, lead)),
        );
      }

      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('$title 알림', style: Theme.of(context).textTheme.titleMedium),
            ),
            option(AlertMode.leave, walk, '나갈 시간에 알림 (도보 $walk분)'),
            option(AlertMode.arrival, 1, '도착 1분 전'),
            option(AlertMode.arrival, 3, '도착 3분 전'),
            option(AlertMode.arrival, 5, '도착 5분 전'),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Text('앱이 켜져 있는 동안은 새 도착 정보로 알림 시각을 맞춰요. 앱을 닫으면 마지막으로 받은 예상 시각에 알려요.'),
            ),
          ],
        ),
      );
    },
  );
  if (choice == null) return;
  final ok = await ref
      .read(alertsProvider.notifier)
      .add(
        kind: kind,
        stationKey: stationKey,
        targetKey: targetKey,
        title: title,
        dueAt: due,
        leadMinutes: choice.$2,
        mode: choice.$1,
      );
  final at = due.subtract(Duration(minutes: choice.$2));
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        ok ? '${DateFormat('HH:mm').format(at)}에 알려 드릴게요.' : '알림 권한이 없어서 알림을 걸지 못했어요. 휴대폰 설정 > 앱 > 알림에서 허용할 수 있어요.',
      ),
    ),
  );
}

/// 홈 위쪽의 예정된 알림 목록
class AlertList extends ConsumerWidget {
  const AlertList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alerts = [...ref.watch(alertsProvider)]..sort((a, b) => a.notifyAt.compareTo(b.notifyAt));
    if (alerts.isEmpty) return const SizedBox.shrink();
    final hm = DateFormat('HH:mm');
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Column(
        children: [
          for (final a in alerts)
            ListTile(
              dense: true,
              leading: Icon(a.mode == AlertMode.leave ? Icons.directions_walk : Icons.notifications_active),
              title: Text(a.title),
              subtitle: Text(
                '${hm.format(a.notifyAt)} 알림 · ${a.mode == AlertMode.leave ? '나갈 시간' : '도착 ${a.leadMinutes}분 전'}',
              ),
              trailing: IconButton(
                tooltip: '알림 취소',
                icon: const Icon(Icons.close),
                onPressed: () => ref.read(alertsProvider.notifier).remove(a.id),
              ),
            ),
        ],
      ),
    );
  }
}
