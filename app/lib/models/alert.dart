// 도착 알림. 휴대폰 안(SharedPreferences)에 저장하고, 알림은 휴대폰이 정해진 시각에 띄웁니다.

enum AlertMode {
  /// 열차·버스가 도착하기 N분 전
  arrival,

  /// 지금 나가야 탈 수 있는 시각 (도착 시각 - 도보 시간)
  leave,
}

class ArrivalAlert {
  const ArrivalAlert({
    required this.id,
    required this.kind,
    required this.stationKey,
    required this.targetKey,
    required this.title,
    required this.dueAt,
    required this.leadMinutes,
    required this.mode,
  });

  /// 알림 번호 (휴대폰 알림 id로도 씀)
  final int id;

  /// "subway" 또는 "bus"
  final String kind;

  /// 지하철: 역 이름("강남"), 버스: "seoul|22009"
  final String stationKey;

  /// 지하철: 열차 번호("2214"), 버스: 노선 이름("146")
  final String targetKey;

  /// 알림에 보일 이름 (예: "강남 외선 2214 성수행")
  final String title;

  /// 예상 도착 시각. 앱이 켜져 있는 동안 새 정보로 고쳐집니다.
  final DateTime dueAt;

  /// 도착 몇 분 전에 알릴지 (나갈 시간 알림이면 도보 시간)
  final int leadMinutes;
  final AlertMode mode;

  DateTime get notifyAt => dueAt.subtract(Duration(minutes: leadMinutes));

  String get body => switch (mode) {
    AlertMode.arrival => '$leadMinutes분 뒤 도착 예정이에요.',
    AlertMode.leave => '지금 나가면 탈 수 있어요. (도보 $leadMinutes분)',
  };

  ArrivalAlert copyWith({DateTime? dueAt}) => ArrivalAlert(
    id: id,
    kind: kind,
    stationKey: stationKey,
    targetKey: targetKey,
    title: title,
    dueAt: dueAt ?? this.dueAt,
    leadMinutes: leadMinutes,
    mode: mode,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind,
    'stationKey': stationKey,
    'targetKey': targetKey,
    'title': title,
    'dueAt': dueAt.toUtc().toIso8601String(),
    'leadMinutes': leadMinutes,
    'mode': mode.name,
  };

  static ArrivalAlert? fromJson(Map<String, dynamic> j) {
    final due = j['dueAt'] is String ? DateTime.tryParse(j['dueAt'] as String) : null;
    if (due == null || j['id'] is! int) return null;
    return ArrivalAlert(
      id: j['id'] as int,
      kind: j['kind'] as String? ?? 'subway',
      stationKey: j['stationKey'] as String? ?? '',
      targetKey: j['targetKey'] as String? ?? '',
      title: j['title'] as String? ?? '',
      dueAt: due,
      leadMinutes: j['leadMinutes'] as int? ?? 3,
      mode: AlertMode.values.asNameMap()[j['mode']] ?? AlertMode.arrival,
    );
  }
}
