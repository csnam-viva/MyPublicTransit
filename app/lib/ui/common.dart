import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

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
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        child,
        ErrorText('갱신 실패: ${value.error}', small: true),
      ]);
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
      child: Row(children: [
        Icon(Icons.error_outline, size: small ? 14 : 18, color: cs.error),
        const SizedBox(width: 6),
        Expanded(
          child: Text(message,
              style: TextStyle(color: cs.error, fontSize: small ? 12 : 14)),
        ),
      ]),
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
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Text('${formatTime(time)} 갱신', style: Theme.of(context).textTheme.bodySmall),
        if (source != null) SourceBadge(source!),
      ]);
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
        child: Row(children: [
          Expanded(child: Text(text, style: Theme.of(context).textTheme.titleMedium)),
          ?trailing,
        ]),
      );
}

/// 즐겨찾기가 비었을 때 설정으로 보내는 안내
class EmptyHint extends ConsumerWidget {
  const EmptyHint(this.text, {super.key, required this.onGo});
  final String text;
  final VoidCallback onGo;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(text, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.tonal(onPressed: onGo, child: const Text('설정에서 추가')),
          ]),
        ),
      );
}
