# 출퇴근 도착 정보 앱 (3단계: 알림·위젯)

Flutter 안드로이드 앱입니다. 공공 API를 직접 부르지 않고 `server/`의 중계 서버만 부르므로 앱에는 인증키가 없습니다.

## 화면

| 아래 탭 | 내용 |
| --- | --- |
| 홈 | 출근·퇴근 그룹(퇴근 시각 이후 자동 전환, 버튼으로 바꾸기), 지하철 방향별 다음 열차 2대, "지금 나가면 탈 수 있는 열차", 내 버스 도착 시간, 갱신 시각 |
| 지하철 | 즐겨찾기 역의 전후 3~4역 노선 그래프(열차 번호, 이 역으로 오는 열차와 지나간 열차 색 구분), 도착 예정 열차, 출발한 열차 |
| 버스 | 도착 예정 버스, 내 버스만 보기, 혼잡도·저상·빈자리·막차 |
| 설정 | 출근/퇴근 그룹에 지하철역·버스 정류장 추가·삭제, 가까운 정류장 찾기, 전후 역 수, 새로고침 주기, 도보 시간, 퇴근 그룹 시각, 정확한 시각 알림, 위젯 갱신, 서버 주소 |

### 3단계에서 더한 것

- **지금 갱신:** 홈·지하철·버스 화면 위쪽의 "지금 갱신" 버튼(앱바의 새로고침 아이콘, 화면을 아래로 당기기도 같음)을 누르면 바로 다시 받습니다. 중계 서버도 30초 동안은 같은 응답을 저장해 두므로, 30초 안에 다시 누르면 같은 내용이 올 수 있습니다.
- **지하철·버스 탭 편집:** 앱바의 연필 버튼을 누르면 편집 화면이 됩니다. 항목마다 출근·퇴근 칩으로 그룹에 넣고 빼고, 휴지통으로 지웁니다(바로 아래 "되돌리기" 가능). 아래 버튼으로 역·정류장을 추가하고, 추가 창에서 넣을 그룹을 고릅니다.
- **도착 알림:** 지하철 상세의 열차마다, 버스 상세의 노선마다 있는 종 버튼으로 "도착 1·3·5분 전" 또는 "나갈 시간(도착 - 도보 시간)" 알림을 겁니다. 홈의 "지금 나가면" 줄에 있는 "나갈 때 알림"도 같은 알림입니다. 예정된 알림은 홈 위쪽에 보이고 거기서 취소합니다.
  - 앱이 켜져 있는 동안은 새 도착 정보로 알림 시각을 계속 맞춥니다. 앱을 닫으면 마지막으로 받은 예상 시각에 휴대폰이 알림을 띄웁니다(열차가 늦어지면 조금 이르게 울릴 수 있음).
  - "정확한 시각에 알림"이 꺼져 있으면 휴대폰이 몇 분 늦게 띄울 수 있습니다. 설정 화면에서 눌러 켤 수 있습니다.
- **홈 화면 위젯:** 지금 시간대 그룹(출근·퇴근)의 다음 열차·버스를 도착 시각(08:21처럼)으로 보여 줍니다. 앱을 열거나 내릴 때, 위젯의 새로고침 버튼을 누를 때(앱이 꺼져 있어도) 갱신됩니다. 저절로 주기 갱신은 하지 않습니다(서버 호출 한도 절약).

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

### 3단계 확인 순서 (휴대폰)

1. `git pull` 후 `cd app`, `flutter pub get`, `flutter run`
2. 지하철 탭 > 열차 옆 종 버튼 > "도착 1분 전" → 처음 한 번 알림 권한을 물으면 허용 → 앱을 내리고(홈 버튼) 기다려 알림이 오는지 확인. 예시 데이터(mock)는 남은 시간이 늘 같아서, 앱을 켜 둔 채로 두면 알림 시각이 계속 뒤로 밀립니다. 실제 인증키로는 그렇지 않습니다.
3. 설정 > "정확한 시각에 알림"이 꺼짐이면 눌러서 켜기
4. 휴대폰 바탕화면을 길게 누르기 > 위젯 > "출퇴근 도착"을 끌어다 놓기 → 줄이 채워지는지, 새로고침 버튼이 동작하는지 확인
5. 지하철·버스 탭의 연필 버튼으로 추가·삭제, 홈의 "지금 갱신" 확인

### Android SDK 37이 필요합니다

알림 패키지(flutter_local_notifications)와 androidx.core 1.19가 Android SDK 37로 컴파일하기를 요구해서 `android/app/build.gradle.kts`에 `compileSdk = 37`을 넣었습니다. SDK 37이 없으면 Android Studio > Settings > Languages & Frameworks > Android SDK > SDK Platforms에서 Android API 37을 설치하세요. targetSdk·minSdk는 그대로라 설치할 수 있는 휴대폰 범위는 바뀌지 않습니다.

빌드할 때 나오는 "plugins that apply Kotlin Gradle Plugin (KGP): home_widget" 경고는 위젯 패키지 쪽 문제라 지금은 빌드에 영향이 없습니다. 패키지가 새 방식(Built-in Kotlin)으로 바뀐 판이 나오면 올리겠습니다.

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
  data/storage.dart       즐겨찾기·설정·알림 저장 (앱과 위젯 백그라운드가 함께 씀)
  data/notifications.dart 휴대폰 알림 예약
  data/home_widget_sync.dart 홈 화면 위젯 갱신 (백그라운드 새로고침 포함)
  logic/commute.dart      그룹 전환, 방향별 열차, 지금 나가면, 그래프 역 범위
  logic/alerts.dart       알림 시각 맞추기
  logic/widget_content.dart 위젯에 보일 줄 만들기
  state/providers.dart    Riverpod 상태 (저장, 자동 새로고침, 알림)
  ui/                     화면 4개, 노선 그래프, 편집, 추가 창, 알림 창
android/app/src/main/kotlin/.../TransitWidgetProvider.kt  위젯 화면 (res/layout/transit_widget.xml)
```

## 아직 확인하지 못한 것

- 노선 그래프의 열차 진행 방향은 "상행·내선은 역 번호가 작아지는 쪽, 하행·외선은 커지는 쪽"으로 그렸습니다. 2호선은 외선이 시계 방향(시청→을지로입구→…→강남→교대)이라 이 규칙과 맞지만, 실제 응답으로 확인해야 합니다. 다르면 `ui/line_graph.dart`의 `isUpperDirection`을 고칩니다.
- 2호선 외 노선은 역 순서표가 없어 그래프 대신 안내 문장이 나옵니다. 도착 정보는 모든 노선이 보입니다.
- 이 개발 환경에는 안드로이드 SDK가 없어 APK 빌드, 알림, 위젯은 PC·휴대폰에서 처음 해 보게 됩니다. 특히 위젯(Kotlin·XML)과 알림 설정(desugaring, 수신기)은 빌드로 확인하지 못했습니다.
- 삼성 등 일부 휴대폰은 배터리 절약 설정이 앱의 예약 알림을 늦추거나 막을 수 있습니다. 그때는 휴대폰 설정 > 앱 > 출퇴근 도착 > 배터리를 "제한 없음"으로 바꿉니다.

## 다음에 할 것 (승인 후)

버스 정류장 찾기(내 주변·버스 번호·이름 검색)와 지도에서 고르기.
