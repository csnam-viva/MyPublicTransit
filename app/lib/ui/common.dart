import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../state/providers.dart';

final _hms = DateFormat('HH:mm:ss');
String formatTime(DateTime? t) => t == null ? '--:--:--' : _hms.format(t.toLocal());

/// 새로 받는 동안에도 이전 값을 그대로 보여 줍니다. 첫 로딩만 진행 표시.
class AsyncView<T> extends StatelessWidget {
  const AsyncView({super.key, required this.value, required this.builder, this.compact = false});
  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (value.hasValue) {
      final child = builder(value.requireValue);
      if (!value.hasError) return child;
      // 이전 값은 보여 주고, 이번 갱신이 실패했다는 표시만 덧붙입니다.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [child, ErrorText('갱신 실패: ${value.error}', small: true)],
      );
    }
    if (value.hasError) return ErrorText(value.error.toString());
    return Padding(
      padding: EdgeInsets.all(compact ? 8 : 24),
      child: const Center(child: CircularProgressIndicator()),
    );
  }
}

class ErrorText extends StatelessWidget {
  const ErrorText(this.message, {super.key, this.small = false});
  final String message;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: small ? 14 : 18, color: cs.error),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: cs.error, fontSize: small ? 12 : 14),
            ),
          ),
        ],
      ),
    );
  }
}

/// 서버가 키 없이 예시 데이터(mock)를 줄 때 보이는 표시
class SourceBadge extends StatelessWidget {
  const SourceBadge(this.source, {super.key});
  final String source;

  @override
  Widget build(BuildContext context) {
    if (source != 'mock') return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(color: cs.tertiaryContainer, borderRadius: BorderRadius.circular(4)),
      child: Text('예시 데이터', style: TextStyle(fontSize: 11, color: cs.onTertiaryContainer)),
    );
  }
}

/// "08:12:30 갱신" 한 줄
class UpdatedAt extends StatelessWidget {
  const UpdatedAt(this.time, {super.key, this.source});
  final DateTime? time;
  final String? source;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text('${formatTime(time)} 갱신', style: Theme.of(context).textTheme.bodySmall),
      if (source != null) SourceBadge(source!),
    ],
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
    child: Row(
      children: [
        Expanded(child: Text(text, style: Theme.of(context).textTheme.titleMedium)),
        ?trailing,
      ],
    ),
  );
}

/// 즐겨찾기가 비었을 때 설정으로 보내는 안내
class EmptyHint extends ConsumerWidget {
  const EmptyHint(this.text, {super.key, required this.onGo, this.buttonText = '설정에서 추가'});
  final String text;
  final VoidCallback onGo;
  final String buttonText;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton.tonal(onPressed: onGo, child: Text(buttonText)),
        ],
      ),
    ),
  );
}

/// "지금 갱신" 버튼. 누르면 바로 다시 불러오고, 받는 동안 돌아가는 표시를 보여 줍니다.
class RefreshNowButton extends StatefulWidget {
  const RefreshNowButton({super.key, required this.onRefresh, this.compact = false});
  final Future<void> Function() onRefresh;

  /// true면 앱바용 아이콘 버튼
  final bool compact;

  @override
  State<RefreshNowButton> createState() => _RefreshNowButtonState();
}

class _RefreshNowButtonState extends State<RefreshNowButton> {
  bool busy = false;

  Future<void> _run() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const spinner = SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2));
    if (widget.compact) {
      return IconButton(
        tooltip: '지금 갱신',
        onPressed: busy ? null : _run,
        icon: busy ? spinner : const Icon(Icons.refresh),
      );
    }
    return FilledButton.tonalIcon(
      onPressed: busy ? null : _run,
      icon: busy ? spinner : const Icon(Icons.refresh, size: 18),
      label: const Text('지금 갱신'),
    );
  }
}

/// "30초마다 자동 갱신 [지금 갱신]" 한 줄
class RefreshBar extends ConsumerWidget {
  const RefreshBar({super.key, required this.onRefresh, this.leading});
  final Future<void> Function() onRefresh;
  final Widget? leading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seconds = ref.watch(settingsProvider.select((s) => s.refreshSeconds));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 8)],
          Expanded(child: Text('$seconds초마다 자동 갱신', style: Theme.of(context).textTheme.bodySmall)),
          RefreshNowButton(onRefresh: onRefresh),
        ],
      ),
    );
  }
}
