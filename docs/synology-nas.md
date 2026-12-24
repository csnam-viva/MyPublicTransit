# 회사 시놀로지 NAS에 중계 서버 올리기

대상: DS920+ (Intel Celeron J4125, x86-64), 메모리 20GB, DSM 7.3.2
구성: NAS의 Container Manager가 중계 서버를 Docker로 띄우고, 휴대폰은 Tailscale 사설망으로만 붙습니다.
공유기 포트 포워딩, QuickConnect, 외부 포트 공개는 쓰지 않습니다.

**포트:** NAS 바깥 포트는 **7070**, 컨테이너 안쪽 포트는 **8080**입니다. 휴대폰과 사내 PC는 7070으로 붙고, NAS가 이를 컨테이너의 8080으로 넘깁니다. 바깥 포트는 `.env`의 `RELAY_PORT=7070` 한 줄로 정합니다(`docker-compose.yml`은 고치지 않음).

> 회사 NAS입니다. 패키지 설치(Container Manager, Tailscale)와 Tailscale 연결은 **먼저 NAS 관리자 허락**을 받으세요.
> DSM 메뉴 이름은 영어 화면 기준입니다. 한국어 화면에서는 같은 자리에 같은 뜻의 이름으로 나옵니다.

## 한눈에 보기

```
[휴대폰: 앱 + Tailscale]
        │  Tailscale 사설망 (암호화, 공유기 포트 열지 않음)
        ▼  http://100.x.y.z:7070
┌──────────── 회사 네트워크 ─────────────────────────────┐
│  공유기/방화벽: 포트 포워딩 없음                        │
│  ┌──────── DS920+ (DSM 7.3.2) ──────────────────────┐  │
│  │  Tailscale 패키지 (100.x.y.z)                     │  │
│  │  Container Manager                                │  │
│  │   └ 프로젝트 mypublictransit                      │  │
│  │      └ 바깥 7070 → 컨테이너 relay :8080 ← .env      │  │
│  └───────────────────────────────────────────────────┘  │
└────────────────────────┬────────────────────────────────┘
                         │ 나가는 연결만 (80, 443)
                         ▼
   서울 지하철 swopenapi.seoul.go.kr:80
   서울 버스   ws.bus.go.kr:80
   경기 버스·정류장 apis.data.go.kr:443
```

## 1. 준비물과 확인

- NAS 관리자 계정(또는 관리자 허락과 도움)
- 저장소: https://github.com/csnam-viva/MyPublicTransit (공개), 브랜치 `feature/stage3b-bus-stop-finder`
- 인증키 2개(서울 열린데이터광장 지하철 키, 공공데이터포털 Decoding 키). 키는 채팅에 붙여 넣지 마세요.
- 회사 인터넷에서 NAS가 `mcr.microsoft.com`(이미지)과 `api.nuget.org`(빌드)에 나갈 수 있어야 합니다. 회사 프록시가 막으면 빌드가 실패합니다(문제 해결 참고).

## 2. Container Manager 설치

1. DSM 로그인 → **Package Center**
2. 검색창에 `Container Manager` → **Install**
3. 설치되면 공유 폴더 **docker**가 생깁니다(`/volume1/docker`).

## 3. 코드 받기 (git 없이)

1. PC 브라우저로 저장소를 열고 브랜치를 `feature/stage3b-bus-stop-finder`로 바꾼 뒤 **Code → Download ZIP**
   (주소로 받으려면: `https://github.com/csnam-viva/MyPublicTransit/archive/refs/heads/feature/stage3b-bus-stop-finder.zip`)
2. DSM → **File Station** → `docker` 공유 폴더 안에 `mypublictransit` 폴더 만들기
3. ZIP을 그 폴더에 올리고, 오른쪽 클릭 → **Extract** → **Extract here**
4. 풀린 폴더 안의 `server` 폴더 경로를 적어 둡니다.
   예: `/docker/mypublictransit/MyPublicTransit-feature-stage3b-bus-stop-finder/server`
   (폴더 이름이 길면 `MyPublicTransit`으로 바꿔도 됩니다. 아래는 `/docker/mypublictransit/MyPublicTransit/server`로 씁니다.)

`server` 폴더에 `Dockerfile`, `docker-compose.yml`, `.env.example`, `src`가 보이면 맞습니다.

## 4. 인증키를 .env에 넣기

NAS에서 바로 만들기:
1. Package Center에서 **Text Editor** 설치
2. File Station에서 `server/.env.example`을 오른쪽 클릭 → **Copy to** 같은 폴더 → 이름을 `.env`로 바꾸기
3. `.env`를 오른쪽 클릭 → **Open with Text Editor** → 두 줄의 `=` 뒤에 키를 넣고 저장

```
Transit__SeoulSubwayKey=(서울 지하철 키)
Transit__DataGoKrServiceKey=(공공데이터포털 Decoding 키)
RELAY_PORT=7070
```

`RELAY_PORT`는 NAS 바깥 포트입니다. `.env.example`에는 `# RELAY_PORT=7070`으로 주석 처리돼 있으니 맨 앞 `#`을 지우면 됩니다. 이 줄이 없으면 8080으로 열립니다.

PC에서 만들어 올려도 됩니다(메모장 → 다른 이름으로 저장 → 파일 이름 `.env`, 형식 "모든 파일", 인코딩 UTF-8).

권한:
- **Control Panel → Shared Folder → docker → Edit → Permissions**에서 관리자 말고는 **No access**로 둡니다.
- File Station에서 `.env` 오른쪽 클릭 → **Properties → Permission**에서 관리자만 읽기·쓰기인지 확인합니다.
- `.env`는 `.gitignore`에 있어 저장소에 올라가지 않습니다. 이 파일을 메일·메신저로 보내지 마세요.

## 5. 프로젝트 만들고 띄우기

1. **Container Manager → Project → Create**
2. **Project name**: `mypublictransit`
3. **Path**: **Set path** → `/docker/mypublictransit/MyPublicTransit/server`
4. **Source**: 폴더에 `docker-compose.yml`이 있으면 "기존 docker-compose.yml 사용"을 고릅니다(파일 내용을 고칠 필요 없음).
5. **Web portal settings**(Web Station)는 쓰지 않습니다. 그대로 **Next**
6. "생성 후 프로젝트 시작"에 체크 → **Done**
7. 처음엔 이미지를 NAS에서 직접 빌드하므로 몇 분 걸립니다. 진행 로그가 끝나면 **Container** 탭에 `relay`가 **Running**으로 보입니다.

확인(회사 PC 브라우저, 같은 사내망):
```
http://<NAS 사내 IP>:7070/health
```
`{"status":"ok","subway":"live","bus":"live"}`가 나오면 키가 들어간 것입니다. `mock`이면 문제 해결을 보세요.

포트: `docker-compose.yml`의 `"${RELAY_PORT:-8080}:8080"`이 NAS의 바깥 포트(`.env`의 `RELAY_PORT`, 여기서는 7070)를 컨테이너 안쪽 8080에 연결합니다. 안쪽 8080은 바꾸지 않습니다. `docker-compose.yml`에서 직접 `"7070:8080"`으로 고쳐도 같지만, 새 ZIP으로 덮어쓰면 되돌아가므로 `.env`에 두는 편이 낫습니다. `"7070:7070"`은 안 됩니다(컨테이너는 8080에서 듣습니다).

Container **relay → Details**에서 포트가 `7070 → 8080`(또는 `7070:8080`)으로 보이면 맞습니다.

## 6. Tailscale 설치와 로그인

Tailscale 공식 안내에 따르면 Package Center에 있는 Tailscale은 예전 버전이라, Tailscale 사이트의 패키지를 쓰라고 합니다.

1. PC에서 `https://pkgs.tailscale.com/stable/#spks` → Synology 부분의 **Find my model** 목록에서 **DS920+** 선택 → **DSM 7** 열의 **x86_64** 파일(`tailscale-x86_64-<버전>-…-dsm7.spk`) 받기
   (`dsm6`로 끝나는 파일이 아닌지 확인합니다.)
2. **Package Center → Manual Install** → 받은 `.spk` 선택 → 설치
3. DSM 메인 메뉴에서 **Tailscale** 열기 → **Log in** → 휴대폰에서 쓸 계정으로 로그인
4. Tailscale 화면이나 관리 페이지(https://login.tailscale.com/admin/machines)에서 NAS의 **100.x.y.z** 주소를 적어 둡니다.
5. 관리 페이지 **Machines**에서 NAS 오른쪽 메뉴 → **Disable key expiry**(만료되면 NAS 연결이 끊김)

하지 말 것(회사망 보호):
- **Subnet router**, **Exit node** 켜지 않기(사내망 전체가 내 Tailscale에 노출됨)
- 공유기 포트 포워딩, DSM **QuickConnect**로 앱 서버 주소 만들지 않기(QuickConnect는 DSM 관리 화면용이라 앱 서버 주소로 맞지 않습니다)

## 7. Tailscale에서 7070만 허용하기 (권장)

Tailscale 기본 설정은 내 기기끼리 모든 포트를 허용합니다. 그러면 휴대폰에서 NAS의 DSM 로그인 화면(5000/5001)이나 파일 공유에도 닿습니다. 관리 페이지 **Access controls**에서 NAS로는 7070만 열리게 바꿉니다. Tailscale은 NAS 바깥 포트를 보므로 8080이 아니라 7070을 적습니다.

```json
{
  "acls": [
    { "action": "accept", "src": ["autogroup:member"], "dst": ["100.x.y.z:7070"] }
  ]
}
```

`100.x.y.z`를 NAS 주소로 바꿉니다. 다른 기기끼리도 Tailscale을 쓰고 있다면 그 규칙을 같이 남겨야 합니다. 저장한 뒤 휴대폰에서 `http://100.x.y.z:5000`이 **열리지 않고**, `:7070/health`는 열리면 됩니다.

## 8. 휴대폰 연결과 앱 설정

1. 휴대폰에 Tailscale 앱 설치 → 같은 계정으로 로그인 → 켜기
2. 휴대폰 브라우저로 `http://100.x.y.z:7070/health` 확인
3. 앱 **설정 → 서버 주소**에 `http://100.x.y.z:7070` 저장

## 9. 재부팅 후 자동 시작

- `docker-compose.yml`에 `restart: unless-stopped`가 있어, NAS를 다시 켜면 Container Manager가 `relay`를 다시 띄웁니다.
- 직접 **Stop**한 컨테이너는 재부팅 뒤에도 꺼져 있습니다. 다시 쓰려면 **Project → mypublictransit → Start**.
- Tailscale 패키지도 부팅 때 자동으로 켜집니다.
- 확인: 재부팅 뒤 휴대폰에서 `/health`가 열리는지 한 번 봅니다.

## 10. 고친 판으로 바꾸기

1. 새 ZIP을 받아 같은 자리에 풀어 덮어씁니다(`.env`는 ZIP에 없으므로 그대로 남습니다).
2. **Container Manager → Project → mypublictransit → Action → Build**(이미지 새로 빌드 후 다시 시작)
   메뉴가 안 보이면 **Stop** → **Build** 순서로 합니다.
3. `/health` 확인.

## 회사 보안 정리

| 항목 | 설정 |
|---|---|
| 인터넷 → NAS 7070 | 열지 않음(공유기 포트 포워딩 없음) |
| QuickConnect | 앱 서버 주소로 쓰지 않음 |
| Tailscale | NAS 관리자 허락 후 설치, Subnet router·Exit node 끔, ACL로 7070만 |
| 사내망 → NAS 7070 | 사내 PC에서도 열림. 막으려면 DSM 방화벽에서 7070을 `100.64.0.0/10`(Tailscale)과 관리 PC만 허용 |
| 컨테이너 안쪽 8080 | NAS 밖에서 직접 쓰지 않음 |
| 인증키 | `server/.env`에만, docker 폴더는 관리자만 |
| 나가는 연결 | 공공 API 80/443, 빌드 때 mcr.microsoft.com·api.nuget.org |

DSM 방화벽 위치: **Control Panel → Security → Firewall**. 방화벽을 켤 때는 DSM 관리 포트(5000/5001)를 막지 않게 관리자와 같이 확인하세요. Tailscale 공식 안내도 방화벽을 켰다면 `100.64.0.0/10`을 허용하라고 합니다.

방화벽 규칙(예): 포트 **7070**/TCP, 출발지 `100.64.0.0/10` → 허용 · 출발지 관리 PC IP → 허용 · 같은 포트 나머지 → 거부. 규칙을 넣은 뒤 **다른 사내 PC에서 `http://<NAS 사내 IP>:7070/health`가 막히는지** 꼭 확인하세요. Docker 포트는 방화벽에서 컨테이너 쪽 포트로 걸러지는 경우가 있어, 7070 규칙만으로 막히지 않으면 같은 규칙을 8080에도 넣습니다.

## 문제 해결

- **`/health`가 mock**: `.env` 위치가 `docker-compose.yml`과 같은 `server` 폴더인지, 변수 이름(`Transit__` 뒤 밑줄 두 개)이 맞는지 봅니다. 고친 뒤 **Project → Action → Build**(또는 Stop 후 Start).
- **빌드 실패(이미지나 패키지 받기 실패)**: 회사 프록시·방화벽이 `mcr.microsoft.com`, `api.nuget.org`를 막는지 관리자에게 확인합니다. 그동안은 PC에서 이미지를 만들어 옮기는 방법도 있습니다(`docker build -t mypublictransit-relay .` → `docker save` → NAS **Image → Import**). 필요하면 이 방법을 따로 정리해 드립니다.
- **사내 IP:7070은 되는데 휴대폰(100 주소)은 안 됨**: 휴대폰과 NAS가 같은 Tailscale 계정인지, 휴대폰 Tailscale이 켜져 있는지, ACL의 IP·포트가 맞는지 봅니다. DSM 방화벽을 켰다면 `100.64.0.0/10` 허용 규칙을 확인합니다.
- **7070도 이미 사용 중**: `.env`의 `RELAY_PORT`를 다른 숫자로 바꾸고, ACL·방화벽·앱 서버 주소도 같은 숫자로 바꿉니다.
- **`.env`를 고쳤는데 포트가 그대로**: 포트는 컨테이너를 새로 만들 때 바뀝니다. **Project → Action → Build**(또는 Stop 후 Build)로 다시 띄웁니다.
- **로그 보기**: **Container → relay → Details → Log**. 시작 로그 첫 줄에 키 있음·없음이 나옵니다(키 값은 찍히지 않습니다).

## 출처

- Tailscale: Access Synology NAS from anywhere — https://tailscale.com/docs/integrations/synology
- Synology: Container Manager — https://www.synology.com/en-uk/dsm/feature/docker
- WunderTech: Synology Container Manager 사용법(2026-08) — https://www.wundertech.net/how-to-use-docker-on-a-synology-nas

DSM 7.3 화면의 메뉴 이름(특히 Project의 Source 선택과 Action 메뉴)은 실제 화면에서 확인하지 못했습니다. 이름이 조금 다르면 같은 뜻의 항목을 고르면 됩니다.
