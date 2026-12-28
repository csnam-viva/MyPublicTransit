# 중계 서버 (1단계, 이후 가까운 정류장·정류장 찾기 추가)

앱이 공공 API를 직접 부르지 않도록 사이에 두는 ASP.NET Core Minimal API 서버입니다.
인증키를 서버에만 두고, 같은 요청은 30초 동안 캐시해서 하루 호출 한도를 아끼고,
지하철·서울 버스·경기 버스의 서로 다른 응답을 한 가지 모양으로 맞춰 앱에 돌려줍니다.

인증키가 없으면 `MockData` 폴더의 예시 응답으로 동작하므로, 키를 받기 전에도 바로 실행해 볼 수 있습니다.

## 폴더

```
server/
├─ MyPublicTransit.Relay.sln
├─ src/MyPublicTransit.Relay/       서버
│  ├─ Program.cs                    엔드포인트, 설정
│  ├─ Services/TransitService.cs    캐시, 실제/예시 응답 선택
│  ├─ Sources/                      공공 API 호출(Live)과 예시 응답(Mock)
│  ├─ Parsing/                      공공 API 응답 → 앱용 모양으로 정리
│  ├─ Models/Responses.cs           앱이 받는 JSON 모양
│  ├─ MockData/                     예시 응답 (강남역 2호선, 강남역.신분당선 정류장 등)
│  └─ MyPublicTransit.Relay.http    바로 보내 볼 수 있는 요청 모음
├─ tests/MyPublicTransit.Relay.Tests  xUnit 테스트
├─ Dockerfile, docker-compose.yml, .env.example
```

## 실행

필요한 것: [.NET 10 SDK](https://dotnet.microsoft.com/download/dotnet/10.0).
Visual Studio 2026에서 `MyPublicTransit.Relay.sln`을 열고 F5, 또는 명령창에서:

```
cd server
dotnet run --project src/MyPublicTransit.Relay --launch-profile http
```

브라우저에서 열어 보면 됩니다.

- http://localhost:5080/health → `{"status":"ok","subway":"mock","bus":"mock"}` (키가 없으면 mock)
- http://localhost:5080/api/subway/강남
- http://localhost:5080/api/subway/lines/2호선/positions
- http://localhost:5080/api/bus/22009?routes=146,341
- http://localhost:5080/api/bus/200000150?region=gyeonggi
- http://localhost:5080/api/bus/nearby?lat=37.498&lng=127.028

휴대폰(실기기)에서 PC 서버에 붙을 때는 `http-lan` 프로필로 실행합니다. 같은 와이파이의 다른 기기에서 접속할 수 있게 모든 네트워크 주소(0.0.0.0)에서 받습니다.

```
dotnet run --project src/MyPublicTransit.Relay --launch-profile http-lan
```

Windows 방화벽이 물으면 "개인 네트워크"만 허용하세요. 앱 설정의 서버 주소에는 PC의 내부 IP(예: `http://192.168.0.10:5080`, 명령창 `ipconfig`의 IPv4 주소)를 넣습니다.

테스트: `dotnet test` (인증키 없이 예시 응답으로 전부 돕니다)

## 엔드포인트

| 주소 | 내용 | 공공 API |
| --- | --- | --- |
| `GET /api/subway/{역이름}` | 역에 들어오는 열차 목록. 방향(상행·하행, 2호선은 내선·외선), 종착역, 도착 메시지, 남은 초 | 실시간 도착정보 realtimeStationArrival |
| `GET /api/subway/lines/{노선}/positions` | 노선 위 모든 열차의 현재 역과 상태(진입·도착·출발) | 실시간 열차 위치정보 realtimePosition |
| `GET /api/bus/{정류소번호}?routes=146,341` | 서울 정류장 버스 도착. `routes`로 내 버스만 | 서울 정류소정보조회 getStationByUid (정류소 고유번호, 예: 22009) |
| `GET /api/bus/{정류소ID}?region=gyeonggi` | 경기 정류장 버스 도착, 남은 좌석·혼잡도 | 경기도 버스도착정보 v2 getBusArrivalListv2 |
| `GET /api/bus/nearby?lat=&lng=&radius=300` | 가까운 서울 버스 정류장(거리순). 위치는 서버에서 소수점 셋째 자리(약 100m)로 줄여 캐시 키로 씁니다. 반경 100~1000m | 서울 정류소정보조회 getStationByPos |
| `GET /api/bus/stops/nearby?lat=&lng=&radius=500` | 앱의 지도 화면용 주변 정류장 (서울+경기, 거리순, 최대 40곳). 위치는 약 100m 단위로 줄여 10분 캐시 | 서울 getStationByPos + 경기 정류소 조회 getBusStationAroundListv2 |
| `GET /api/bus/stops/search?q=강남역` | 정류장 이름, 또는 서울 표지판 번호 5자리로 찾기 (하루 캐시) | 서울 getStationByName (번호는 getStationByUid) + 경기 getBusStationListv2 |
| `GET /api/bus/routes/search?q=146&lat=&lng=` | 버스 번호로 노선 찾기(지역별 최대 5개). 위치를 주면 방면별로 가장 가까운 정류장 (하루 캐시) | 서울 노선정보조회 getBusRouteList·getStaionByRoute + 경기 노선 조회 getBusRouteListv2·getBusRouteStationListv2 |
| `GET /api/bus/routes/{seoul\|gyeonggi}/{노선ID}/stops` | 노선지도용 노선 정류장 전체(순서, 회차 여부). 노선 ID는 버스 도착 응답의 `routeId` (하루 캐시) | 서울 getStaionByRoute, 경기 getBusRouteStationListv2 (정류장 찾기와 같은 활용신청) |
| `GET /health` | 서버 상태, 실제(live)/예시(mock) 여부, 오늘 지하철 API 호출 수(`subwayCallsToday`), 공개 주소를 거친 요청인지(`viaProxy`). 호출 제한을 받지 않습니다 | 없음 |

- 응답의 `source`가 `mock`이면 예시 응답입니다.
- `fetchedAt`은 공공 API에서 받아온 시각입니다. 캐시된 응답이면 그 시각이 그대로 옵니다.
- `secondsToArrival`은 데이터 생성 시각(`recptnDt`) 이후 지난 시간을 요청 때마다 다시 빼서 줍니다. 캐시된 응답이어도 시간이 맞게 줄어듭니다.
- 공공 API 오류는 502, 응답 지연은 504, 잘못된 요청은 400으로 돌려줍니다.
- `/api`는 IP 하나당 60초에 120번까지 받습니다. 넘으면 429와 `Retry-After`(초)를 돌려줍니다. 서울 실시간 지하철 API는 하루 900번까지만 부르고, 넘으면 한국 시각 0시까지 503으로 답합니다. 설정은 [공개 주소 준비](../docs/public-release.md)를 보세요.
- 정류장 찾기 3개는 서울·경기 중 한쪽만 실패하면 나머지를 돌려주고 `warnings`에 이유를 넣습니다 (예: 경기 API 활용신청 전). 앱은 이 문장을 화면에 보여 줍니다.

### 정류장 찾기에 필요한 활용신청

같은 공공데이터포털 인증키 하나로 부르지만, 서비스마다 따로 활용신청해야 합니다.

| 서비스 | 쓰는 곳 | 활용신청 |
| --- | --- | --- |
| 서울특별시_정류소정보조회 | 서울 주변·이름 검색 (버스 도착에도 씀) | 1단계에서 이미 신청 |
| 서울특별시_노선정보조회 | 버스 번호 검색(서울) | [신청](https://www.data.go.kr/data/15000193/openapi.do) |
| 경기도_정류소 조회 | 경기 주변·이름 검색 | [신청](https://www.data.go.kr/data/15080666/openapi.do) |
| 경기도_노선 조회 | 버스 번호 검색(경기) | 공공데이터포털에서 "경기도_노선 조회" 검색 |

## 인증키 받기

키는 소스에 넣지 않습니다. 아래 순서로 받고, 다음 절의 방법으로 넣어 주세요.

1. **실시간 지하철 인증키** (서울 열린데이터광장, [이용 안내](https://data.seoul.go.kr/together/guide/useGuide.do))
   로그인 → 인증키 신청에서 **실시간 지하철** 인증키를 신청합니다. 일반 인증키와 따로 발급되며 하루 1,000건 제한이 있습니다.
2. **공공데이터포털 인증키** (data.go.kr)
   로그인 후 아래 두 API 페이지에서 각각 **활용신청**을 합니다. 키는 하나이고, 마이페이지의 **일반 인증키(Decoding)** 값을 씁니다.
   - [서울특별시_정류소정보조회 서비스](https://www.data.go.kr/data/15000303/openapi.do) (서울 버스 도착, 주변 정류장 찾기)
   - [경기도_버스도착정보 조회](https://www.data.go.kr/data/15080346/openapi.do)
   - 다음 단계에 쓸 [서울특별시_버스도착정보조회 서비스](https://www.data.go.kr/data/15000314/openapi.do)도 함께 신청해 두면 좋습니다.

## 인증키 넣기

설정 이름은 `Transit:SeoulSubwayKey`, `Transit:DataGoKrServiceKey`입니다. 셋 중 편한 방법을 쓰세요.

**개발 PC (user-secrets, 저장소 밖에 저장됨)**

```
cd server/src/MyPublicTransit.Relay
dotnet user-secrets set "Transit:SeoulSubwayKey" "발급받은키"
dotnet user-secrets set "Transit:DataGoKrServiceKey" "Decoding키"
```

**환경변수** (Windows PowerShell 예)

```
$env:Transit__SeoulSubwayKey = "발급받은키"
$env:Transit__DataGoKrServiceKey = "Decoding키"
```

**Docker**: `.env.example`을 `.env`로 복사해 키를 채운 뒤

```
cd server
docker compose up -d --build
```

Docker로 띄우면 포트가 **8080**입니다(`docker-compose.yml`의 `8080:8080`). 같은 PC면 http://localhost:8080/health, NAS 등 다른 기기면 http://서버주소:8080/health 에서 `live`로 바뀌었는지 확인합니다. 8080을 이미 쓰고 있다면 compose의 앞쪽 숫자만 바꿉니다(예: `"18080:8080"` → http://localhost:18080). `.env`는 `.gitignore`에 있어 올라가지 않습니다.

포트 정리: Visual Studio나 `dotnet run --launch-profile http`로 실행하면 **5080**(`launchSettings.json`), Docker로 실행하면 **8080**입니다.

### 키를 넣었는데 mock으로 나올 때

서버를 시작하면 `환경 Development | 지하철 mock (키 없음) | 버스 mock (키 없음) | UseMock 비움` 같은 한 줄이 로그에 찍히고,
`/health`에도 `environment`, `subwayKey`, `busKey`(있음·없음), `useMock`이 나옵니다. 키 값은 어디에도 찍히지 않습니다.

- `키 없음`이고 user-secrets를 썼다면: `src/MyPublicTransit.Relay` 폴더에서 `dotnet user-secrets list`로 이름이 `Transit:SeoulSubwayKey`, `Transit:DataGoKrServiceKey`인지 봅니다. server 폴더에서 실행하면 프로젝트를 못 찾아 저장되지 않습니다.
- user-secrets는 `environment`가 `Development`일 때만 읽힙니다. VS에서 http 프로필로 실행하거나 `--launch-profile http`를 붙입니다.
- 환경변수는 이름이 `Transit__SeoulSubwayKey`(밑줄 두 개)이고, 그 창에서 띄운 프로그램에만 적용됩니다. Visual Studio는 껐다 켜야 새 값을 읽습니다.
- `useMock`이 `true`면 키가 있어도 mock입니다.
- 키를 바꾼 뒤에는 서버를 다시 시작해야 합니다.
- `live`인데 502가 나면 키 자체 문제입니다. 공공데이터포털은 Decoding 키를 넣었는지, 활용신청이 승인됐는지(승인 후 반영까지 시간이 걸릴 수 있음) 확인합니다.

그 밖의 설정 (`appsettings.json`의 `Transit`)

| 항목 | 기본값 | 내용 |
| --- | --- | --- |
| `UseMock` | 비움 | `true`면 항상 예시 응답, `false`면 항상 실제 API, 비우면 키가 있을 때만 실제 API |
| `CacheSeconds` | 30 | 같은 역·정류장을 다시 물어도 공공 API를 부르지 않는 시간 |
| `TimeoutSeconds` | 10 | 공공 API 응답을 기다리는 시간 |

인증키가 주소에 들어가는 API가 있어서, `System.Net.Http.HttpClient` 로그는 Warning 이상만 남기고 오류 메시지에도 주소를 넣지 않습니다.

## 키를 받은 뒤 확인할 점

키 값은 채팅이나 이슈, 커밋에 붙여 넣지 마세요. 확인은 아래 순서로 합니다.

### 1. 키 받기와 활성화

| 키 | 신청할 곳 | 쓰는 기능 | 주의 |
| --- | --- | --- | --- |
| 실시간 지하철 인증키 | 서울 열린데이터광장 → 인증키 신청 → 실시간 지하철 | 지하철 도착, 열차 위치 | 일반 인증키와 따로 발급. 하루 1,000건 |
| 공공데이터포털 일반 인증키 | data.go.kr에서 API마다 활용신청 (15000303, 15080346, 다음 단계용 15000314) | 서울·경기 버스 | 키는 하나지만 API마다 활용신청이 따로 필요. **Decoding 키**를 넣음 |

- 공공데이터포털은 승인 직후 바로 동작하지 않는 경우가 많습니다. 키 오류가 나면 1~2시간쯤 뒤에 다시 해 봅니다.
- Encoding 키를 넣으면 서버가 한 번 더 인코딩해서 인증 오류가 납니다. 마이페이지에서 Decoding 키를 복사합니다.

### 2. 키 넣고 다시 시작

```
cd server\src\MyPublicTransit.Relay
dotnet user-secrets set "Transit:SeoulSubwayKey" "발급받은키"
dotnet user-secrets set "Transit:DataGoKrServiceKey" "Decoding키"
dotnet user-secrets list
```

서버를 다시 시작하고 http://localhost:5080/health 를 엽니다(Docker면 8080).
정상이면 `environment`가 `Development`, `subwayKey`·`busKey`가 `있음`, `useMock`이 `null`, `subway`·`bus`가 `live`입니다.

### 3. 실제 호출 시험

정리된 응답(앱이 받을 모양):

- http://localhost:5080/api/subway/강남
- http://localhost:5080/api/subway/lines/2호선/positions
- http://localhost:5080/api/bus/22009 (서울 정류소 고유번호 5자리, 정류장 표지판의 번호에서 `-`를 뺀 값)
- http://localhost:5080/api/bus/200000150?region=gyeonggi (경기 정류소 ID 9자리)

공공 API 원본 응답(Development에서만, 캐시 없이 매번 1건씩 호출됨):

- http://localhost:5080/debug/raw/subway/강남
- http://localhost:5080/debug/raw/subway/lines/2호선/positions
- http://localhost:5080/debug/raw/bus/22009
- http://localhost:5080/debug/raw/bus/200000150?region=gyeonggi
- http://localhost:5080/debug/raw/bus/nearby?lat=37.498&lng=127.028
- 정류장 찾기 원본: http://localhost:5080/debug/raw/stops/{종류} — 종류는 `seoul-pos`, `seoul-name?q=강남역`, `seoul-routes?q=146`, `seoul-route-stops?q=노선ID`, `gg-around`, `gg-name?q=수원역`, `gg-routes?q=M4403`, `gg-route-stops?q=노선ID` (위치는 `lat`, `lng`)

### 4. 원본 응답에서 확인할 항목

예시 응답과 정리 코드는 공개 명세와 사용 예를 기준으로 만들었고, 실제 응답으로는 아직 확인하지 못했습니다.
아래가 다르면 `Parsing/` 코드와 `MockData/`를 고칩니다.

| 확인할 것 | 원본에서 볼 곳 | 코드 위치 |
| --- | --- | --- |
| 도착 코드 의미 (0 진입, 1 도착, 2 출발, 3 전역출발, 4 전역진입, 5 전역도착, 99 운행중) | 지하철 원본의 `arvlCd`와 `arvlMsg2`를 같이 보고 맞는지 | `SeoulSubwayParser.ArrivalCodes` |
| 남은 시간 | `barvlDt`가 0이 아닌 값으로 오는지, `recptnDt` 형식 | `ParseArrivals` |
| 열차 상태 (0 진입, 1 도착, 2 출발, 3 전역출발) | 열차 위치 원본의 `trainSttus` | `SeoulSubwayParser.TrainStatus` |
| 2호선 내선·외선 방향 | 강남역 원본에서 `updnLine`이 내선인 열차의 `trainLineNm`이 "교대방면"인지 "역삼방면"인지 | 예시 응답은 실제 운행 방향대로 외선=교대방면(역 번호가 커지는 쪽), 내선=역삼방면으로 넣었습니다 |
| 서울 버스 항목 이름 | `arrmsg1`, `busType1`, `isLast1`, `plainNo1`이 있는지 | `BusParser.ParseSeoul` |
| 서울 버스 혼잡도 | `congestion1`이 있는지, 없으면 `rerdie_Div1`/`reride_Num1`인지, 값 범위(3~6) | `BusParser.SeoulCongestion` |
| 가까운 정류장 좌표 | `/debug/raw/bus/nearby` 원본에 강남역 근처 정류장이 나오는지. 안 나오면 `tmX`·`tmY`가 위경도(WGS84)가 아닌 것 | `LiveBusSource.GetSeoulNearbyRawAsync`, `BusParser.ParseSeoulNearby` |
| 정류장 찾기 항목 이름 | 서울 `getStationByName`의 `tmX`·`tmY`가 위경도인지, `getStaionByRoute`의 `direction`·`gpsX`·`gpsY`, 경기 `busStationAroundList`·`busStationList`의 `stationId`·`mobileNo`·`x`·`y`·`regionName`, 노선 `busRouteList`·`busRouteStationList`의 `turnYn` | `Parsing/StopParser.cs` |
| 경기 노선의 서울 정류장 | 경기 노선 정류장 중 서울 정류장의 `stationId`가 1로 시작하는 9자리이고 `mobileNo`가 서울 표지판 번호(22-009)인지. 그러면 서울 정류장으로 바꿔 서울 도착 정보로 봅니다 | `StopParser.AsSeoulIfSeoulStop` |
| 경기 버스 항목 이름 | `routeName`, `predictTime1`, `locationNo1`, `crowded1`, `remainSeatCnt1`, `predictTimeSec1`, `routeDestName`이 있는지 | `BusParser.ParseGyeonggi` |

### 5. 자주 나는 오류

| 보이는 것 | 뜻 | 할 일 |
| --- | --- | --- |
| `/health`가 `mock` | 키를 못 읽음 | 위 "키를 넣었는데 mock으로 나올 때" 참고 |
| 502 `인증키가 설정되지 않았습니다` | `useMock`이 false인데 키가 비어 있음 | 키 넣기 |
| 502, 지하철, `INFO-100` | 인증키 오류 | 실시간 지하철 키인지(일반 키 아님) 확인 |
| 502, 지하철, `ERROR-337` | 하루 호출 한도 초과 | 다음 날까지 기다림. `/debug/raw`를 자주 부르지 않기 |
| 지하철 결과가 빈 목록 | `INFO-200` 데이터 없음 | 역 이름 확인("강남역" 말고 "강남"), 서울 구간 밖 역인지, 운행 시간인지 |
| 502 `JSON이 아닌 응답` (버스) | data.go.kr이 XML로 오류를 줌 (키 미등록, 활용신청 미승인, 한도 초과 등) | `/debug/raw/bus/...`로 원본의 `returnAuthMsg` 확인. Decoding 키인지, 승인 후 1~2시간 지났는지 |
| 502 `HTTP 4xx/5xx` | 공공 API 서버 쪽 문제 | 잠시 뒤 다시. 계속되면 원본 주소와 활용신청 상태 확인 |
| 504 | 공공 API 응답이 10초 넘게 없음 | 잠시 뒤 다시, 필요하면 `TimeoutSeconds` 늘리기 |

## 이번 단계에서 하지 않은 것

- 지정 역 전후 3~4역만 골라 주는 기능(`?range=3`): 노선별 역 순서표가 필요해서, 계획서 0단계의 역 순서표를 정한 뒤 붙입니다. 지금은 노선 전체 열차 위치를 돌려줍니다.
- 실제 서버(NAS·클라우드)에 올리는 일: Docker 이미지까지만 만들었습니다.
