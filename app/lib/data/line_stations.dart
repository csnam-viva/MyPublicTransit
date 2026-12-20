// 노선 그래프용 역 순서표.
// 서울 지하철 API의 역 ID(statnId) 순서입니다. 지금은 2호선 본선만 넣었고,
// 다른 노선은 공식 역 정보 데이터로 같은 모양을 채우면 그래프가 그려집니다.

class LineStation {
  const LineStation(this.id, this.name);
  final String id;
  final String name;
}

class LineInfo {
  const LineInfo({required this.name, required this.isLoop, required this.stations});
  final String name;
  final bool isLoop; // 2호선 본선처럼 순환하는 노선
  final List<LineStation> stations;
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

final Map<String, LineInfo> lineTable = {
  '2호선': LineInfo(
    name: '2호선',
    isLoop: true,
    stations: [for (var i = 0; i < _line2Names.length; i++) LineStation('1002000${201 + i}', _line2Names[i])],
  ),
};
