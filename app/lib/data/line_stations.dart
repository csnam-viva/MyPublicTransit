// 노선 그래프용 역 순서표.
// 2호선은 서울 지하철 API의 역 ID(statnId) 순서, 다른 노선은 역 이름 순서입니다.
// 열차 위치는 역 ID가 있으면 ID로, 없으면 역 이름(괄호·공백 뺀 이름)으로 맞춥니다.
// 목록은 상행 끝(index 0) → 하행 끝 순서입니다. 상행 열차는 index가 작아지는 쪽으로 갑니다.
// 2호선 외 노선의 순서는 노선도를 보고 넣은 것이라, 실제 위치 데이터로 한 번 더 확인해야 합니다.

class LineStation {
  const LineStation(this.id, this.name);
  final String id;
  final String name;

  /// 이름 맞추기용 키: 괄호 안·공백·끝의 '역'을 뺍니다. 예: '쌍용(나사렛대)' → '쌍용'
  String get key => stationKey(name);
}

String stationKey(String name) {
  var s = name.replaceAll(RegExp(r'\(.*?\)'), '').replaceAll(' ', '').trim();
  if (s.length > 2 && s.endsWith('역')) s = s.substring(0, s.length - 1);
  return s;
}

/// 흔히 줄여 부르는 이름 → 실시간 API의 역 이름 (서버의 StationNames와 같은 표)
const stationAliases = {
  '가산디지털': '가산디지털단지',
  '가디': '가산디지털단지',
  '구로디지털': '구로디지털단지',
  '구디': '구로디지털단지',
  '디엠씨': '디지털미디어시티',
  'DMC': '디지털미디어시티',
  '동대문운동장': '동대문역사문화공원',
  '동역사': '동대문역사문화공원',
  '서울역': '서울',
};

/// 사용자가 적은 역 이름을 API 이름으로. 예: '가산디지털역' → '가산디지털단지', '강남역' → '강남'
String officialStation(String input) {
  final s = input.trim().replaceAll(' ', '');
  final a = stationAliases[s];
  if (a != null) return a;
  final k = s.length > 2 && s.endsWith('역') ? s.substring(0, s.length - 1) : s;
  return stationAliases[k] ?? k;
}

class LineInfo {
  const LineInfo({required this.name, required this.isLoop, required this.stations, this.branch});
  final String name;
  final bool isLoop; // 2호선 본선처럼 순환하는 노선
  final List<LineStation> stations;

  /// 갈래가 있는 노선의 갈래 이름 (예: 1호선 경부선 방면)
  final String? branch;
}

/// 노선 이름 목록 (역 추가 화면의 선택지). 서버의 노선 ID 표와 같은 이름입니다.
const lineNames = [
  '1호선',
  '2호선',
  '3호선',
  '4호선',
  '5호선',
  '6호선',
  '7호선',
  '8호선',
  '9호선',
  '경의중앙선',
  '공항철도',
  '경춘선',
  '수인분당선',
  '신분당선',
  '우이신설선',
  '서해선',
  '신림선',
  'GTX-A',
];

const _line2Names = [
  '시청',
  '을지로입구',
  '을지로3가',
  '을지로4가',
  '동대문역사문화공원',
  '신당',
  '상왕십리',
  '왕십리',
  '한양대',
  '뚝섬',
  '성수',
  '건대입구',
  '구의',
  '강변',
  '잠실나루',
  '잠실',
  '잠실새내',
  '종합운동장',
  '삼성',
  '선릉',
  '역삼',
  '강남',
  '교대',
  '서초',
  '방배',
  '사당',
  '낙성대',
  '서울대입구',
  '봉천',
  '신림',
  '신대방',
  '구로디지털단지',
  '대림',
  '신도림',
  '문래',
  '영등포구청',
  '당산',
  '합정',
  '홍대입구',
  '신촌',
  '이대',
  '아현',
  '충정로',
];

List<LineStation> _named(String names) => [
  for (final n in names.split(' ').where((e) => e.isNotEmpty)) LineStation('', n),
];

// 1호선: 연천 ~ 구로까지는 같고, 구로에서 경부선(신창)과 경인선(인천)으로 갈라집니다.
// 광명·서동탄 지선은 아직 넣지 않았습니다.
const _line1North =
    '연천 전곡 청산 소요산 동두천 보산 동두천중앙 지행 덕정 덕계 양주 녹양 가능 의정부 회룡 망월사 도봉산 도봉 방학 '
    '창동 녹천 월계 광운대 석계 신이문 외대앞 회기 청량리 제기동 신설동 동묘앞 동대문 종로5가 종로3가 종각 시청 '
    '서울 남영 용산 노량진 대방 신길 영등포 신도림 구로 ';
const _line1Gyeongbu =
    '가산디지털단지 독산 금천구청 석수 관악 안양 명학 금정 군포 당정 의왕 성균관대 화서 수원 세류 병점 세마 오산대 '
    '오산 진위 송탄 서정리 평택지제 평택 성환 직산 두정 천안 봉명 쌍용 아산 탕정 배방 온양온천 신창';
const _line1Gyeongin = '구일 개봉 오류동 온수 역곡 소사 부천 중동 송내 부개 부평 백운 동암 간석 주안 도화 제물포 도원 동인천 인천';

const _line3 =
    '대화 주엽 정발산 마두 백석 대곡 화정 원당 원흥 삼송 지축 구파발 연신내 불광 녹번 홍제 무악재 독립문 경복궁 안국 '
    '종로3가 을지로3가 충무로 동대입구 약수 금호 옥수 압구정 신사 잠원 고속터미널 교대 남부터미널 양재 매봉 도곡 대치 '
    '학여울 대청 일원 수서 가락시장 경찰병원 오금';
const _line4 =
    '진접 오남 별내별가람 당고개 상계 노원 창동 쌍문 수유 미아 미아사거리 길음 성신여대입구 한성대입구 혜화 동대문 '
    '동대문역사문화공원 충무로 명동 회현 서울 숙대입구 삼각지 신용산 이촌 동작 총신대입구 사당 남태령 선바위 경마공원 '
    '대공원 과천 정부과천청사 인덕원 평촌 범계 금정 산본 수리산 대야미 반월 상록수 한대앞 중앙 고잔 초지 안산 신길온천 '
    '정왕 오이도';
const _line5Trunk =
    '방화 개화산 김포공항 송정 마곡 발산 우장산 화곡 까치산 신정 목동 오목교 양평 영등포구청 영등포시장 신길 여의도 '
    '여의나루 마포 공덕 애오개 충정로 서대문 광화문 종로3가 을지로4가 동대문역사문화공원 청구 신금호 행당 왕십리 마장 '
    '답십리 장한평 군자 아차산 광나루 천호 강동 ';
const _line5Hanam = '길동 굽은다리 명일 고덕 상일동 강일 미사 하남풍산 하남시청 하남검단산';
const _line5Macheon = '둔촌동 올림픽공원 방이 오금 개롱 거여 마천';
const _line6 =
    '응암 새절 증산 디지털미디어시티 월드컵경기장 마포구청 망원 합정 상수 광흥창 대흥 공덕 효창공원앞 삼각지 녹사평 '
    '이태원 한강진 버티고개 약수 청구 신당 동묘앞 창신 보문 안암 고려대 월곡 상월곡 돌곶이 석계 태릉입구 화랑대 봉화산 신내';
const _line7 =
    '장암 도봉산 수락산 마들 노원 중계 하계 공릉 태릉입구 먹골 중화 상봉 면목 사가정 용마산 중곡 군자 어린이대공원 '
    '건대입구 뚝섬유원지 청담 강남구청 학동 논현 반포 고속터미널 내방 이수 남성 숭실대입구 상도 장승배기 신대방삼거리 '
    '보라매 신풍 대림 남구로 가산디지털단지 철산 광명사거리 천왕 온수 까치울 부천종합운동장 춘의 신중동 부천시청 상동 '
    '삼산체육관 굴포천 부평구청 산곡 석남';
const _line8 =
    '별내 다산 동구릉 구리 장자호수공원 암사역사공원 암사 천호 강동구청 몽촌토성 잠실 석촌 송파 가락시장 문정 장지 '
    '복정 남위례 산성 남한산성입구 단대오거리 신흥 수진 모란';
const _line9 =
    '개화 김포공항 공항시장 신방화 마곡나루 양천향교 가양 증미 등촌 염창 신목동 선유도 당산 국회의사당 여의도 샛강 '
    '노량진 노들 흑석 동작 구반포 신반포 고속터미널 사평 신논현 언주 선정릉 삼성중앙 봉은사 종합운동장 삼전 석촌고분 '
    '석촌 송파나루 한성백제 올림픽공원 둔촌오륜 중앙보훈병원';

LineInfo _plain(String name, String names, {String? branch}) =>
    LineInfo(name: name, isLoop: false, stations: _named(names), branch: branch);

/// 노선 이름 → 순서표(갈래가 있으면 여러 개). 역을 찾을 때 앞의 것부터 봅니다.
final Map<String, List<LineInfo>> lineVariants = {
  '1호선': [
    _plain('1호선', _line1North + _line1Gyeongbu, branch: '경부선'),
    _plain('1호선', _line1North + _line1Gyeongin, branch: '경인선'),
  ],
  '2호선': [
    LineInfo(
      name: '2호선',
      isLoop: true,
      stations: [for (var i = 0; i < _line2Names.length; i++) LineStation('1002000${201 + i}', _line2Names[i])],
    ),
  ],
  '3호선': [_plain('3호선', _line3)],
  '4호선': [_plain('4호선', _line4)],
  '5호선': [
    _plain('5호선', _line5Trunk + _line5Hanam, branch: '하남'),
    _plain('5호선', _line5Trunk + _line5Macheon, branch: '마천'),
  ],
  '6호선': [_plain('6호선', _line6)],
  '7호선': [_plain('7호선', _line7)],
  '8호선': [_plain('8호선', _line8)],
  '9호선': [_plain('9호선', _line9)],
};

/// 이 노선에서 [station]이 있는 순서표. 없으면 null.
LineInfo? lineFor(String line, String station) {
  final key = stationKey(officialStation(station));
  for (final v in lineVariants[line] ?? const <LineInfo>[]) {
    if (v.stations.any((s) => s.key == key)) return v;
  }
  return null;
}

/// 예전 이름 유지: 노선의 첫 순서표
Map<String, LineInfo> get lineTable => {for (final e in lineVariants.entries) e.key: e.value.first};
