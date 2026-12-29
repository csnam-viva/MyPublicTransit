import 'package:material_ui/material_ui.dart';

import '../data/line_stations.dart';
import '../logic/commute.dart';
import '../models/transit.dart';

/// 그래프에 올릴 열차 한 대
class GraphTrain {
  const GraphTrain({required this.trainNo, required this.slot, required this.arriving, this.position, this.etaSeconds});
  final String trainNo;

  /// 고른 역까지 남은 초 (도착 정보에 같은 열차가 있을 때만)
  final int? etaSeconds;

  /// "3분", "곧 도착". 모르면 null
  String? get etaText => etaSeconds == null ? null : arrivalText(etaSeconds, '');

  /// 왼쪽부터 0, 1, 2 … 역 칸. 0.5 단위로 역 사이에 놓입니다.
  final double slot;

  /// 고른 역으로 오는 열차면 true, 이미 지나간 열차면 false
  final bool arriving;

  /// 원본 위치 정보 (지나간 열차 목록용)
  final TrainPosition? position;
}

/// 한 방향 열차를 그래프 칸으로 바꿉니다.
/// [stations]는 왼쪽부터 열차가 달리는 순서, [selected]는 고른 역의 칸 번호.
/// 고른 역보다 왼쪽(또는 그 역에 진입·도착)이면 오는 열차, 오른쪽이면 지나간 열차입니다.
List<GraphTrain> placeDirectionTrains(
  List<LineStation> stations,
  List<TrainPosition> positions,
  String direction,
  int selected, {
  String Function(String trainNo)? label,
  Map<String, int>? eta,
}) {
  // 역 ID가 있으면 ID로, 없으면(2호선 외 노선) 역 이름으로 맞춥니다.
  final byId = {
    for (final (i, s) in stations.indexed)
      if (s.id.isNotEmpty) s.id: i,
  };
  final byName = {for (final (i, s) in stations.indexed) s.key: i};
  final result = <GraphTrain>[];
  for (final p in positions) {
    if (p.direction != direction) continue;
    final i = byId[p.stationId] ?? byName[stationKey(p.stationName)];
    if (i == null) continue;
    final offset = switch (p.status) {
      '출발' => 0.5, // 이 역을 떠나 다음 역으로 가는 중
      '전역출발' => -0.5, // 앞 역을 떠나 이 역으로 오는 중
      _ => 0.0, // 진입·도착
    };
    final slot = (i + offset).clamp(0.0, stations.length - 1.0);
    final no = label?.call(p.trainNo) ?? p.trainNo;
    final arriving = slot <= selected;
    result.add(
      GraphTrain(
        trainNo: no,
        slot: slot,
        arriving: arriving,
        position: p,
        etaSeconds: arriving && eta != null ? eta[no] : null,
      ),
    );
  }
  result.sort((a, b) => a.slot.compareTo(b.slot));
  return result;
}

/// 고른 역으로 오는데 도착 정보(실시간 도착 API)에 빠진 열차.
/// 서울시 도착 API는 한 방향에 몇 대만 주고 가까운 열차를 빼먹을 때가 있어(예: 1호선 신창행),
/// 열차 위치 API로 보이는 열차를 목록에 보태려고 씁니다. [arrivalNos]는 화면용 열차번호입니다.
List<GraphTrain> trainsMissingFromArrivals(List<GraphTrain> trains, Set<String> arrivalNos) => [
  for (final t in trains)
    if (t.arriving && !arrivalNos.contains(t.trainNo)) t,
];

/// 고른 역까지 몇 역 남았는지 (역 사이를 달리는 중이면 올림). 0이면 이 역에 진입·도착.
int stationsAway(GraphTrain t, int selected) => (selected - t.slot).ceil().clamp(0, 999);

/// 한 방향 노선 그래프. 왼쪽에서 오른쪽으로 열차가 달리고, 고른 역을 크게 표시합니다.
class LineGraph extends StatelessWidget {
  const LineGraph({
    super.key,
    required this.stations,
    required this.selected,
    required this.trains,
    required this.title,
  });

  final List<LineStation> stations;
  final String selected;
  final List<GraphTrain> trains;

  /// 위쪽에 쓰는 방향 이름 (예: 내선순환)
  final String title;

  static const double minSlotWidth = 48;
  static const double height = 150;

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
          title: title,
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
          // 오른쪽(고른 역 쪽)이 먼저 보이게
          reverse: true,
          child: Semantics(
            label: '$title 노선 그래프: ${stations.map((s) => s.name).join(' → ')}',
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
    required this.title,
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
  final String title;
  final Color line, text, muted, arriving, departed, onTrain, surface;

  static const double lineY = 78, pad = 24;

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
    canvas.drawLine(Offset(left, lineY), Offset(right, lineY), linePaint);
    _label(canvas, '$title  →', Offset(left, 4), muted, 12, align: TextAlign.left);

    // 달리는 방향 표시 (역 사이 가운데에 작은 화살표)
    final chevron = Paint()
      ..color = surface
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < stations.length - 1; i++) {
      final x = _x(size, i + 0.5);
      canvas.drawPath(
        Path()
          ..moveTo(x - 3, lineY - 4)
          ..lineTo(x + 2, lineY)
          ..lineTo(x - 3, lineY + 4),
        chevron,
      );
    }

    final selKey = stationKey(selected);
    for (final (i, s) in stations.indexed) {
      final x = _x(size, i.toDouble());
      final isSel = s.key == selKey;
      final r = isSel ? 8.0 : 5.0;
      canvas.drawCircle(Offset(x, lineY), r, Paint()..color = surface);
      canvas.drawCircle(
        Offset(x, lineY),
        r,
        Paint()
          ..color = line
          ..style = PaintingStyle.stroke
          ..strokeWidth = isSel ? 3 : 2,
      );
      // 긴 이름이 겹치지 않게 역 이름을 두 줄에 번갈아 씁니다 (고른 역은 항상 첫 줄)
      final row = isSel ? 0 : (i % 2);
      _label(canvas, s.name, Offset(x, lineY + 14 + row * 18), isSel ? text : muted, isSel ? 14 : 11, bold: isSel);
    }

    // 열차: 선 위에 번호표
    for (final t in trains) {
      final x = _x(size, t.slot);
      final color = t.arriving ? arriving : departed;
      canvas.drawCircle(Offset(x, lineY), 6, Paint()..color = color);
      final tp = _layout(t.trainNo, 11, t.arriving ? onTrain : text, bold: true);
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x, lineY - 21), width: tp.width + 10, height: 18),
        const Radius.circular(9),
      );
      canvas.drawRRect(rect, Paint()..color = color);
      tp.paint(canvas, Offset(x - tp.width / 2, lineY - 21 - tp.height / 2));
      // 고른 역까지 남은 시간 (번호표 위)
      final eta = t.etaText;
      if (eta != null) _label(canvas, eta, Offset(x, lineY - 46), arriving, 12, bold: true);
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
