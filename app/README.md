# 출퇴근 도착 정보 앱 (2단계: 앱 화면)

Flutter 안드로이드 앱입니다. 공공 API를 직접 부르지 않고 `server/`의 중계 서버만 부르므로 앱에는 인증키가 없습니다.

## 화면

| 아래 탭 | 내용 |
| --- | --- |
| 홈 | 출근·퇴근 그룹(퇴근 시각 이후 자동 전환, 버튼으로 바꾸기), 지하철 방향별 다음 열차 2대, "지금 나가면 탈 수 있는 열차", 내 버스 도착 시간, 갱신 시각 |
| 지하철 | 즐겨찾기 역의 전후 3~4역 노선 그래프(열차 번호, 이 역으로 오는 열차와 지나간 열차 색 구분), 도착 예정 열차, 출발한 열차 |
| 버스 | 도착 예정 버스, 내 버스만 보기, 혼잡도·저상·빈자리·막차 |
| 설정 | 출근/퇴근 그룹에 지하철역·버스 정류장 추가·삭제, 가까운 정류장 찾기, 전후 역 수, 새로고침 주기, 도보 시간, 퇴근 그룹 시각, 서버 주소 |

- 즐겨찾기와 설정은 휴대폰 안(SharedPreferences)에만 저장합니다.
- 가까운 정류장 찾기는 버튼을 누를 때 한 번만 위치를 읽고(앱 사용 중 권한만), 위도·경도를 소수점 셋째 자리(약 100m)로 줄여 서버에 보냅니다. 서울 정류장만 찾습니다.
- 서버가 예시 데이터(mock)를 주면 화면에 "예시 데이터" 표시가 붙습니다.

## PC에서 실행하기

필요한 것: Flutter SDK 3.50 이상(Dart 3.14가 필요합니다. `flutter upgrade`로 올릴 수 있습니다), Android Studio(안드로이드 SDK와 에뮬레이터), .NET 10 SDK.

1. 중계 서버 실행 (명령창 1)

   ```
   cd server
   dotnet run --project src/MyPublicTransit.Relay --launch-profile http
   ```

   브라우저에서 http://localhost:5080/health 가 열리면 됩니다. 키가 없으면 예시 데이터로 돕니다.

2. 에뮬레이터 켜기: Android Studio > Device Manager에서 가상 기기 실행.

3. 앱 실행 (명령창 2)

   ```
   cd app
   flutter pub get
   flutter run
   ```

   에뮬레이터 안에서 PC의 localhost는 `10.0.2.2`라서 기본 서버 주소가 `http://10.0.2.2:5080`입니다. 따로 바꿀 것이 없습니다.

VS Code를 쓰면 Flutter 확장을 깔고 `app` 폴더를 연 뒤 F5로도 됩니다.

### Windows에서 빌드가 실패할 때

`Could not close incremental caches ... compileDebugKotlin`이 나오면 프로젝트(예: D:)와 Flutter 패키지 캐시(보통 `C:\Users\<이름>\AppData\Local\Pub\Cache`)가 서로 다른 드라이브에 있어서 생기는 Kotlin 문제입니다. 이 저장소는 `android/gradle.properties`에 `kotlin.incremental=false`를 넣어 막아 두었습니다. 그래도 같은 오류가 나면:

1. `flutter clean` 후 다시 `flutter run`
2. 그래도 안 되면 둘을 같은 드라이브에 둡니다. 프로젝트를 C:로 옮기거나, 환경 변수 `PUB_CACHE`를 D: 폴더(예: `D:\PubCache`)로 정한 뒤 새 명령창에서 `flutter pub get`

빌드 로그의 `source value 8 is obsolete` 경고는 플러그인 쪽 설정이라 무시해도 됩니다(`android/build.gradle.kts`에서 숨김). `uses or overrides a deprecated API` 안내도 플러그인 코드라 빌드에 영향이 없습니다.

### 실제 휴대폰으로 볼 때

1. 휴대폰 개발자 옵션에서 USB 디버깅을 켜고 PC에 연결합니다.
2. 서버를 `--launch-profile http-lan`으로 실행합니다 (같은 와이파이에서 접속 허용). Windows 방화벽은 개인 네트워크만 허용합니다.
3. `flutter run`으로 설치한 뒤 앱의 설정 > 서버 주소에 PC 내부 IP(예: `http://192.168.0.10:5080`)를 넣고 저장합니다.

## 테스트

```
cd app
flutter analyze
flutter test
```

서버 없이 가짜 데이터로 홈·지하철·버스·설정 화면과 계산 로직(그룹 자동 전환, 지금 나가면, 노선 그래프 역 범위)을 시험합니다.

## 폴더

```
lib/
  main.dart               앱 시작 (저장소 준비)
  models/                 서버 응답 모양, 즐겨찾기·설정
  data/relay_api.dart     중계 서버 호출 (오류를 한국어 문장으로)
  data/line_stations.dart 노선 그래프용 역 순서표 (지금은 2호선)
  data/location.dart      현재 위치 1회 읽기
  logic/commute.dart      그룹 전환, 방향별 열차, 지금 나가면, 그래프 역 범위
  state/providers.dart    Riverpod 상태 (저장, 자동 새로고침)
  ui/                     화면 4개와 노선 그래프
```

## 아직 확인하지 못한 것

- 노선 그래프의 열차 진행 방향은 "상행·내선은 역 번호가 작아지는 쪽, 하행·외선은 커지는 쪽"으로 그렸습니다. 2호선은 외선이 시계 방향(시청→을지로입구→…→강남→교대)이라 이 규칙과 맞지만, 실제 응답으로 확인해야 합니다. 다르면 `ui/line_graph.dart`의 `isUpperDirection`을 고칩니다.
- 2호선 외 노선은 역 순서표가 없어 그래프 대신 안내 문장이 나옵니다. 도착 정보는 모든 노선이 보입니다.
- 이 개발 환경에는 안드로이드 SDK가 없어 APK 빌드와 에뮬레이터 실행은 PC에서 처음 해 보게 됩니다.

## 다음 단계(3단계)에서 할 것

도착 알림, 홈 화면 위젯.
