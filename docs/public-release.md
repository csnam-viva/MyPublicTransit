# 공개 주소 준비: 호출 제한과 앱 https 주소

Tailscale Funnel(또는 Cloudflare Tunnel)로 중계 서버를 인터넷에 열면 누구나 부를 수 있습니다.
Funnel에는 호출 제한 기능이 없으므로, 서버와 앱에서 아래 세 가지를 막습니다.

| 할 일 | 어디서 | 기본값 |
| --- | --- | --- |
| IP 하나가 너무 자주 부르면 막기 | 중계 서버 `RateLimit` | 60초에 120번, 넘으면 429 |
| 서울 지하철 인증키 하루 한도 지키기 | 중계 서버 `Transit:SubwayDailyLimit` | 하루 900번, 넘으면 0시(한국 시각)까지 503 |
| 앱이 http로 나가지 않게 하기 | 앱 출시용(release) 빌드 | https 주소만, 기본 주소는 빌드할 때 넣음 |

## 1. 중계 서버 설정

NAS에서는 `server/nas/.env`에 필요한 줄만 넣고 프로젝트를 다시 빌드합니다. 비우면 기본값입니다.

```
RateLimit__PermitLimit=120
RateLimit__WindowSeconds=60
Transit__SubwayDailyLimit=900
```

- `RateLimit__PermitLimit=0`이면 IP별 제한을 끕니다. `Transit__SubwayDailyLimit=0`이면 세기만 하고 막지 않습니다.
- 지하철 하루 횟수는 캐시에 없어서 실제로 공공 API를 부른 횟수만 셉니다. 서버를 다시 시작하면 0부터 다시 셉니다.
- 휴대폰 통신사는 여러 사람을 같은 공인 IP로 내보내기도 합니다. 사용자가 늘어 429가 자주 보이면 `RateLimit__PermitLimit`을 올리세요.
- `/health`는 제한을 받지 않습니다.

### 실제 사용자 IP로 세는지 확인

Funnel은 NAS 안에서 `localhost:7070`으로 요청을 넘깁니다. 서버는 같은 컴퓨터(127.0.0.1)에서 온 요청에 한해서만
`X-Forwarded-For` 헤더를 믿고 그 값을 사용자 IP로 씁니다.

휴대폰(Tailscale 끄고 LTE)에서 `https://공개주소/health`를 열어 확인합니다.

| 항목 | 정상 | 아닐 때 |
| --- | --- | --- |
| `viaProxy` | `true` | `false`면 Funnel이 IP 헤더를 넘기지 않는 것. 모든 사용자가 한 IP로 세어지므로 알려 주세요 |
| `subwayCallsToday` | 앱을 쓸수록 늘어남 | 계속 0이면 예시 응답(mock)일 수 있음. `subway` 값 확인 |
| `subwayDailyLimit` | 설정한 값 | 기본값 900이면 `.env`가 안 읽힌 것 |

## 2. 앱 출시용 빌드

공개 서버 주소는 저장소에 올리지 않고 빌드할 때 넣습니다.

1. `app/config/release.example.json`을 `app/config/release.json`으로 복사하고 주소를 바꿉니다. 이 파일은 git에 올라가지 않습니다.

   ```json
   { "RELAY_URL": "https://기기이름.테일넷이름.ts.net:10000" }
   ```

2. 빌드합니다.

   ```
   cd app
   flutter build appbundle --dart-define-from-file=config/release.json
   ```

   휴대폰에 바로 깔아 볼 때는 `flutter build apk --release --dart-define-from-file=config/release.json` 후
   `flutter install`을 씁니다.

출시용 빌드에서 바뀌는 점:

- 설정의 서버 주소 기본값이 `RELAY_URL`입니다. https가 아닌 주소는 저장되지 않습니다.
- 예전에 http 주소를 저장해 둔 휴대폰도 출시용으로 업데이트하면 기본 주소로 돌아갑니다.
- 안드로이드의 http 허용(`usesCleartextTraffic`)이 없습니다. 개발용(debug)·profile 빌드에만 있어서
  지금처럼 PC나 NAS의 http 주소로 개발할 수 있습니다.

`--dart-define-from-file` 없이 출시용으로 빌드하면 기본 주소가 개발용(`http://10.0.2.2:5080`)이 되고, 출시용은 http를
막으므로 앱이 서버에 닿지 않습니다. 빌드한 뒤 설정 화면 아래 "기본 주소"가 공개 주소인지 확인하세요.
