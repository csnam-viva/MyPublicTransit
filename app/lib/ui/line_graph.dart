import 'package:material_ui/material_ui.dart';

import '../data/line_stations.dart';
import '../models/transit.dart';

/// 그래프에 올릴 열차 한 대
class GraphTrain {
  const GraphTrain({required this.trainNo, required this.slot, required this.upper, required this.arriving});
  final String trainNo;

  /// 왼쪽부터 0, 1, 2 … 역 칸. 0.5 단위로 역 사이에 놓입니다.
  final double slot;

  /// 위 선(상행·내선) 또는 아래 선(하행·외선)
  final bool upper;

  /// 이 역으로 오는 열차면 true, 이미 지나간 열차면 false
  final bool arriving;
}

/// 상행·내선은 역 번호가 작아지는 쪽, 하행·외선은 커지는 쪽으로 달린다고 봅니다.
/// 그래프는 왼쪽이 번호가 큰 역이라 위 선 열차는 오른쪽(→), 아래 선 열차는 왼쪽(←)으로 갑니다.
bool isUpperDirection(String direction) => direction == '상행' || direction == '내선';

/// 열차 위치 목록을 그래프 칸으로 바꿉니다. [stations]는 화면 왼쪽부터의 순서.
List<GraphTrain> placeTrains(List<LineStation> stations, List<TrainPosition> positions, Set<String> arrivingTrainNos) {
  // 역 ID가 있으면 ID로, 없으면(2호선 외 노선) 역 이름으로 맞춥니다.
  final byId = {
    for (final (i, s) in stations.indexed)
      if (s.id.isNotEmpty) s.id: i,
  };
  final byName = {for (final (i, s) in stations.indexed) s.key: i};
  final result = <GraphTrain>[];
  for (final p in positions) {
    final i = byId[p.stationId] ?? byName[stationKey(p.stationName)];
    if (i == null) continue;
    final upper = isUpperDirection(p.direction);
    final forward = upper ? 1.0 : -1.0; // 화면에서 달리는 방향
    final offset = switch (p.status) {
      '출발' => 0.5 * forward, // 이 역을 떠나 다음 역으로 가는 중
      '전역출발' => -0.5 * forward, // 앞 역을 떠나 이 역으로 오는 중
      _ => 0.0, // 진입·도착
    };
    final slot = (i + offset).clamp(0.0, stations.length - 1.0);
    result.add(
      GraphTrain(trainNo: p.trainNo, slot: slot, upper: upper, arriving: arrivingTrainNos.contains(p.trainNo)),
    );
  }
  return result;
}

/// 노선 선 그래프. 가운데 역을 크게 표시하고 열차 번호를 붙입니다.
class LineGraph extends StatelessWidget {
  const LineGraph({
    super.key,
    required this.stations,
    required this.selected,
    required this.trains,
    required this.upperLabel,
    required this.lowerLabel,
  });

  final List<LineStation> stations;
  final String selected;
  final List<GraphTrain> trains;
  final String upperLabel;
  final String lowerLabel;

  static const double minSlotWidth = 64;
  static const double height = 170;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, c) {
        final width = (stations.length * minSlotWidth).clamp(c.maxWidth, double.infinity);
        final painter = _LineGraphPainter(
          stations: stations,
          selected: selected,
          trains: trains,
          upperLabel: upperLabel,
          lowerLabel: lowerLabel,
          line: cs.primary,
          text: cs.onSurface,
          muted: cs.outline,
          arriving: cs.primary,
          departed: cs.outlineVariant,
          onTrain: cs.onPrimary,
          surface: cs.surface,
        );
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Semantics(
            label: '노선 그래프: ${stations.map((s) => s.name).join(', ')}',
            child: CustomPaint(size: Size(width, height), painter: painter),
          ),
        );
      },
    );
  }
}

class _LineGraphPainter extends CustomPainter {
  _LineGraphPainter({
    required this.stations,
    required this.selected,
    required this.trains,
    required this.upperLabel,
    required this.lowerLabel,
    required this.line,
    required this.text,
    required this.muted,
    required this.arriving,
    required this.departed,
    required this.onTrain,
    required this.surface,
  });

  final List<LineStation> stations;
  final String selected;
  final List<GraphTrain> trains;
  final String upperLabel, lowerLabel;
  final Color line, text, muted, arriving, departed, onTrain, surface;

  static const double upperY = 56, lowerY = 118, pad = 24;

  double _x(Size size, double slot) {
    final n = stations.length;
    if (n <= 1) return size.width / 2;
    return pad + (size.width - pad * 2) * slot / (n - 1);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = line
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    final left = _x(size, 0), right = _x(size, stations.length - 1.0);

    // 두 선과 달리는 방향
    for (final y in [upperY, lowerY]) {
      canvas.drawLine(Offset(left, y), Offset(right, y), linePaint);
    }
    _label(canvas, '$upperLabel →', Offset(left, upperY - 44), muted, 11, align: TextAlign.left);
    _label(canvas, '← $lowerLabel', Offset(left, lowerY + 32), muted, 11, align: TextAlign.left);

    // 역 점과 이름 (두 선 사이)
    for (final (i, s) in stations.indexed) {
      final x = _x(size, i.toDouble());
      final isSel = s.key == stationKey(selected);
      final r = isSel ? 7.0 : 5.0;
      for (final y in [upperY, lowerY]) {
        canvas.drawCircle(Offset(x, y), r, Paint()..color = surface);
        canvas.drawCircle(
          Offset(x, y),
          r,
          Paint()
            ..color = line
            ..style = PaintingStyle.stroke
            ..strokeWidth = isSel ? 3 : 2,
        );
      }
      _label(canvas, s.name, Offset(x, (upperY + lowerY) / 2 - 8), isSel ? text : muted, isSel ? 14 : 12, bold: isSel);
    }

    // 열차: 위 선은 선 위쪽, 아래 선은 선 아래쪽에 번호표
    for (final t in trains) {
      final x = _x(size, t.slot);
      final y = t.upper ? upperY : lowerY;
      final color = t.arriving ? arriving : departed;
      canvas.drawCircle(Offset(x, y), 6, Paint()..color = color);
      final tagY = t.upper ? y - 30 : y + 12;
      final tp = _layout(t.trainNo, 11, t.arriving ? onTrain : text, bold: true);
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x, tagY + 9), width: tp.width + 10, height: 18),
        const Radius.circular(9),
      );
      canvas.drawRRect(rect, Paint()..color = color);
      tp.paint(canvas, Offset(x - tp.width / 2, tagY + 9 - tp.height / 2));
    }
  }

  TextPainter _layout(String s, double size, Color color, {bool bold = false}) => TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(fontSize: size, color: color, fontWeight: bold ? FontWeight.bold : FontWeight.normal),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  void _label(
    Canvas canvas,
    String s,
    Offset at,
    Color color,
    double size, {
    bool bold = false,
    TextAlign align = TextAlign.center,
  }) {
    final tp = _layout(s, size, color, bold: bold);
    final dx = align == TextAlign.left ? at.dx - 8 : at.dx - tp.width / 2;
    tp.paint(canvas, Offset(dx, at.dy));
  }

  @override
  bool shouldRepaint(covariant _LineGraphPainter old) =>
      old.trains != trains || old.stations != stations || old.selected != selected || old.line != line;
}
