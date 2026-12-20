# 4단계 준비: 서버 상시 실행, 실제 키 확인, 도착 시간 보정

계획서 4단계(실제 사용 1주)를 하기 전에 직접 하실 일을 정리했습니다. 코드는 바꾸지 않았습니다.

## 1. 서버 상시 실행

출퇴근 중에 휴대폰이 서버에 닿아야 합니다. 지금 서버에는 접속 암호가 없어서, 주소를 아는 사람은 누구나 불러 하루 호출 한도(지하철 1,000건)를 쓸 수 있습니다. 그래서 인터넷에 그대로 여는 방식보다 Tailscale을 권합니다.

| 방법 | 비용 | 휴대폰에서 접속 | 주의 |
| --- | --- | --- | --- |
| **집 PC·NAS + Tailscale (권장)** | 무료(개인용) | 어디서든 Tailscale 주소 `http://100.x.x.x:8080` | 인터넷에 열리지 않음. PC·NAS가 켜져 있어야 함 |
| 집 PC·NAS, 같은 와이파이만 | 무료 | 집에서만 `http://192.168.x.x:8080` | 밖에서는 안 됨 (4단계에는 부족) |
| 집 PC·NAS + 공유기 포트포워딩 | 무료 | 공인 IP나 DDNS 주소 | 누구나 접속 가능. 접속 암호·HTTPS를 먼저 넣어야 함 |
| 클라우드 (Oracle 무료 서버, AWS Lightsail 월 약 5달러 등) | 무료~유료 | 서버 공인 주소 | 위와 같이 접속 암호·HTTPS 필요. 키를 그 서버 환경변수에 둠 |

포트포워딩이나 클라우드로 가려면 말씀해 주세요. 앱과 서버에 간단한 접속 암호와 HTTPS 설정을 먼저 넣겠습니다.

### 권장: 집 PC(Windows)에서 Docker + Tailscale

1. Docker Desktop을 설치하고, 설정에서 "Start Docker Desktop when you sign in"을 켭니다.
2. `server` 폴더에서 `.env.example`을 `.env`로 복사하고 키 두 개를 넣습니다 (Decoding 키). `.env`는 git에 올라가지 않습니다.
3. `server` 폴더에서 실행합니다.
   ```
   docker compose up -d --build
   ```
   `restart: unless-stopped`라서 PC를 다시 켜도 Docker가 서버를 다시 띄웁니다.
4. 브라우저에서 http://localhost:8080/health 가 `"subway":"live","bus":"live"`인지 봅니다.
5. [Tailscale](https://tailscale.com/download)을 PC와 휴대폰에 설치하고 같은 계정으로 로그인합니다.
6. PC의 Tailscale 주소(100으로 시작)를 확인하고, 앱 설정 > 서버 주소에 `http://100.x.x.x:8080`을 넣고 저장합니다.
7. Windows 방화벽이 8080을 막으면 "개인 네트워크" 허용을 해 줍니다.
8. PC가 잠들면 서버도 멈춥니다. 전원 설정에서 절전을 끄거나 출퇴근 시간에는 깨어 있게 합니다.

Synology NAS라면 Container Manager > 프로젝트 > 만들기에서 `server` 폴더의 `docker-compose.yml`을 쓰고, NAS용 Tailscale 패키지를 깔면 같은 방식으로 됩니다.

서버를 고치면 `git pull` 후 같은 폴더에서 `docker compose up -d --build`로 다시 띄웁니다.

### 외부 무료 서비스 비교 (2026-12-20 조사)

조사만 했고 계정 만들기나 배포는 하지 않았습니다. 무료 조건은 자주 바뀌니 가입할 때 다시 확인하세요.

| 방법 | 지금 서버(.NET·Docker) 그대로 | 항상 켜짐 | 공공 API를 부르는 곳 | 접속 인증 | 카드 등록 | 비용 |
| --- | --- | --- | --- | --- | --- | --- |
| **Oracle Cloud 무료 VM (서울 리전) + Tailscale** | 그대로 (Docker) | 예 | 한국 | Tailscale (인터넷에 안 열림) | 필요 (본인 확인용) | 무료 |
| Cloudflare Tunnel (집 PC 유지) + Access | 그대로 | 집 PC가 켜져 있을 때만 | 한국 (집) | Access 서비스 토큰 (앱 수정 필요) | 무료 계정은 불필요 | 무료 + 도메인 (연 1~2만원) |
| Tailscale만 (집 PC 유지) | 그대로 | 집 PC가 켜져 있을 때만 | 한국 (집) | Tailscale | 불필요 | 무료 |
| Fly.io 무료 플랜 | 그대로 (Docker) | 예 (작은 기계 1대) | 해외 (도쿄 등) | 앱에 접속 암호 추가 필요 | 필요 | 매달 5달러 사용량 안에서 무료 |
| Render 무료 | 그대로 (Docker) | 아니요: 15분 쓰지 않으면 잠들고 깨는 데 약 1분 | 해외 | 접속 암호 추가 필요 | 무료만 쓰면 불필요 | 무료 (월 750시간) |
| Azure App Service F1 | 그대로 (.NET) | 아니요: 하루 CPU 60분, 무료 등급용 | 한국 리전 가능 | 접속 암호 추가 필요 | 필요 | 무료 |
| Cloudflare Workers | 아니요: 서버를 JavaScript로 다시 써야 함 | 예 | Cloudflare 서버 (위치 다양) | Access 또는 직접 | 불필요 | 무료 (하루 10만 요청, 요청당 CPU 10ms) |

알아 둘 점:

- **해외에서 부르는 경우:** 공공데이터포털 오류 코드 안내에는 차단된 IP 오류(BLACKLIST_IP_ACCESS_ERROR)만 있고 해외 IP를 막는다는 안내는 찾지 못했습니다. 서울 열린데이터광장(지하철)과 서울 버스(ws.bus.go.kr)도 해외 차단 안내를 찾지 못했지만, 실제로 되는지는 해외 서버에서 한 번 불러 봐야 압니다. 한국 리전이나 집에서 부르면 이 걱정이 없습니다.
- **Oracle Cloud:** 2026년 6월에 무료 Arm(Ampere A1) 한도가 4코어·24GB에서 2코어·12GB로 줄었습니다. 이 서버에는 그래도 충분합니다. 리전에 자리가 없다는 오류(out of host capacity)가 나면 작은 AMD 무료 VM(메모리 1GB)으로도 돕니다. 30일 넘게 쓰지 않은 계정은 정지될 수 있습니다. 가입 때 홈 리전을 서울로 고르면 공공 API를 한국에서 부릅니다 (무료 Arm VM은 춘천에 만들 수 없음). 무료 계정은 7일 동안 사용량이 아주 적은 VM을 정지할 수 있습니다 (oracle-cloud.md 참고).
- **Cloudflare Tunnel:** 집 PC에서 바깥으로 연결을 만들어 공유기 포트를 열지 않아도 됩니다. 고정 주소를 쓰려면 Cloudflare에 연결한 도메인이 필요합니다. 도메인 없이 쓰는 임시 주소(trycloudflare.com)는 다시 켤 때마다 바뀌어 앱에 쓰기 어렵습니다. 앱은 브라우저가 아니라서 Access의 이메일 로그인 대신 서비스 토큰(CF-Access-Client-Id·CF-Access-Client-Secret 헤더)을 보내야 하고, 이 기능은 앱 설정에 추가해야 합니다. Access는 50명까지 무료입니다.
- **인터넷에 여는 방법(Fly.io·Render·Azure·Cloudflare):** 지금 서버에는 접속 암호가 없어서, 주소를 아는 사람이 하루 호출 한도를 쓸 수 있습니다. 이쪽으로 가면 서버와 앱에 접속 암호를 먼저 넣어야 합니다.
- **키 보관:** 어느 방법이든 키는 그 서버의 환경변수(`Transit__SeoulSubwayKey`, `Transit__DataGoKrServiceKey`)나 서비스의 비밀값 설정에만 넣고, 저장소나 앱에는 넣지 않습니다.

**지금 쓰는 방법: 회사 시놀로지 NAS(DS920+) + Container Manager + Tailscale.** 설치 순서는 [synology-nas.md](synology-nas.md)에 있습니다. 아래 Oracle 추천은 신규 무료 가입 화면에 서울 리전이 없어 보류했습니다.

~~추천: Oracle Cloud 무료 VM(서울 리전) + Docker + Tailscale.~~ 단계별 구축은 [oracle-cloud.md](oracle-cloud.md)에 있습니다. (Arm VM은 춘천 리전에 만들 수 없습니다.) 지금 서버를 그대로 올리고, 항상 켜져 있고, 공공 API를 한국에서 부르고, 인터넷에 열지 않아 접속 암호를 따로 만들 필요가 없습니다. 카드 등록이 필요한 점이 단점입니다. 카드 등록이 싫으면 집 PC + Tailscale이 가장 간단합니다.

참고한 곳:
- [Cloudflare Tunnel 2026 정리 (개인 블로그)](https://recca0120.github.io/en/2026/04/14/cloudflare-tunnel-2026/)
- [Cloudflare Access 서비스 토큰](https://developers.cloudflare.com/cloudflare-one/access-controls/service-credentials/service-tokens/)
- [Cloudflare Workers 한도](https://developers.cloudflare.com/workers/platform/limits/)
- [Oracle Cloud Free Tier FAQ](https://www.oracle.com/uk/cloud/free/faq/)
- [Oracle 무료 한도 축소 (InfoQ, 2026-07)](https://infoq.com/news/2026/07/oracle-cloud-free-tier-limits/)
- [Render 무료 안내](https://render.com/docs/free)
- [Fly.io 요금](https://fly.io/pricing), [Fly.io 무료 플랜 소개](https://fly.io/changelog/introducing-the-free-plan.md)
- [Azure App Service 요금 (Linux)](https://azure.microsoft.com/en-us/pricing/details/app-service/linux/)
- [공공데이터포털 오류 코드 안내](https://www.data.go.kr/tcs/dss/selectErrCodePopupView.do)

## 2. 실제 키로 확인

원본 응답을 보는 `/debug/raw` 주소는 개발 모드에서만 열립니다. Docker(운영 모드)에서는 열리지 않으므로, 확인할 때만 PC에서 개발 모드로 띄웁니다.

```
cd server
dotnet run --project src/MyPublicTransit.Relay --launch-profile http
```

키는 user-secrets로 넣어 둔 것을 씁니다 (server/README.md "인증키 넣기"). 시작 로그에 "지하철 live (키 있음)"이 나오는지 먼저 봅니다.

브라우저로 아래 주소를 하나씩 열고, 화면 내용을 "다른 이름으로 저장"해서 파일로 보내 주세요. 응답에는 인증키가 들어 있지 않습니다. 지하철 키는 하루 1,000건 한도라 출퇴근 시간대에 한 번씩만 열어 주세요.

| 주소 | 보는 것 |
| --- | --- |
| http://localhost:5080/debug/raw/subway/강남 | 도착 코드(`arvlCd`)와 문장(`arvlMsg2`)이 맞는지, `barvlDt`가 0이 아닌지, 2호선 내선·외선이 어느 방면인지 |
| http://localhost:5080/debug/raw/subway/lines/2호선/positions | 열차 상태(`trainSttus`), 상행·하행 값 |
| http://localhost:5080/debug/raw/bus/22009 | 서울 버스 항목 이름, 혼잡도 항목 |
| http://localhost:5080/debug/raw/bus/{경기 정류소ID}?region=gyeonggi | 경기 버스 항목 이름 (경기 정류장을 쓰실 때만) |
| http://localhost:5080/debug/raw/stops/seoul-pos?lat=37.498&lng=127.028 | 주변 정류장 좌표가 위경도인지 |
| http://localhost:5080/debug/raw/stops/seoul-routes?q=146 | 버스 번호 검색 (노선정보조회 활용신청 뒤) |
| http://localhost:5080/debug/raw/stops/gg-around?lat=37.498&lng=127.028 | 경기 주변 정류장 (경기 정류소 조회 활용신청 뒤) |

역·정류장·버스 번호는 실제로 쓰실 것으로 바꿔도 됩니다. 응답이 XML(`<`로 시작)이면 활용신청이나 키 문제이니 그 화면 그대로 보내 주세요.

함께 알려 주실 것: 그 시각에 실제로 본 것 한 줄이면 됩니다. 예: "08:12 강남역 외선, 앱에 2분, 실제로 1분 40초 뒤 도착".

보내 주시면 `Parsing/` 코드와 예시 응답을 실제 응답에 맞게 고치고, 테스트에 실제 응답을 넣겠습니다.

## 3. 도착 시간 보정

1주일 동안 하루 몇 번, 아래 항목을 적어 주세요. 휴대폰 메모나 엑셀 어느 쪽이든 괜찮습니다. 5~10건이면 충분합니다.

| 항목 | 예 |
| --- | --- |
| 날짜·시각 (앱을 본 시각) | 12-22 08:12:30 |
| 역·정류장, 노선·방향 | 강남역 2호선 외선 / 22009 146번 |
| 앱이 보여 준 남은 시간 | 3분 |
| 앱 갱신 시각 (화면의 "08:12:10 갱신") | 08:12:10 |
| 실제 도착 시각 | 08:15:40 |
| (알림을 걸었다면) 알림이 온 시각과 원했던 시각 | 08:13:05 / 08:13:00 |
| 집·회사에서 역·정류장까지 실제 걸린 시간 | 6분 |

이것으로 고칠 수 있는 것:

- **남은 시간 보정:** 앱 시간이 늘 일정하게 빠르거나 늦으면, 서버에서 그만큼 더하거나 뺍니다 (지하철·버스 따로).
- **도보 시간:** 설정의 도보 시간을 실제 걸린 시간으로 맞추고, "지금 나가면" 판단에 여유 시간(예: 1분)을 둘지 정합니다.
- **알림:** 알림이 늦게 오면 "정확한 시각 알림"과 배터리 설정을 먼저 보고, 그래도 늦으면 알림을 미리 당깁니다.
- **새로고침 주기:** 갱신 시각과 실제 차이가 크면 출퇴근 시간대만 15초로 바꾸는 것을 검토합니다 (하루 호출 한도 안에서).
