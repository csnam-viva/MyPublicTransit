# 회사 시놀로지 NAS에 중계 서버 올리기

대상: DS920+ (Intel Celeron J4125, x86-64), 메모리 20GB, DSM 7.3.2
구성: NAS의 Container Manager가 중계 서버를 Docker로 띄우고, 휴대폰은 Tailscale 사설망으로만 붙습니다.
공유기 포트 포워딩, QuickConnect, 외부 포트 공개는 쓰지 않습니다.

> 회사 NAS입니다. 패키지 설치(Container Manager, Tailscale)와 Tailscale 연결은 **먼저 NAS 관리자 허락**을 받으세요.
> DSM 메뉴 이름은 영어 화면 기준이고, 한국어 화면 이름을 괄호에 적었습니다.

## 먼저 알아 둘 것 (2026-12-24 실제 설치에서 확인)

- **포트 7070:** 이 NAS는 8080을 GitLab 컨테이너가 이미 씁니다. 중계 서버는 **7070**에서 듣게 합니다.
- **host 네트워크:** 회사 DSM 방화벽 환경에서는 Docker 기본(bridge) 네트워크의 컨테이너가 바깥으로 나가지 못했습니다
  (컨테이너 안에서 DNS 조회 실패, 로그에 `공공 API 응답 지연: TaskCanceledException`). NAS 자체는 공공 API에 바로 닿았습니다.
  그래서 NAS용 compose는 `network_mode: host`로 띄웁니다. 이 파일은 **`server/nas/docker-compose.yml`** 에 따로 있고,
  `server/docker-compose.yml`(집 PC·클라우드용, bridge·8080)은 그대로 둡니다.
- **host 방식의 포트:** 컨테이너가 NAS의 7070에서 바로 듣습니다(`ASPNETCORE_URLS=http://+:7070`). `ports:` 줄은 쓰지 않습니다.
  bridge 방식(`server/docker-compose.yml`)이라면 `"7070:8080"`처럼 **앞이 NAS 포트, 뒤가 컨테이너 포트(8080)** 입니다. `"7070:7070"`은 안 됩니다.

## 명령은 어디서 치나

| 표시 | 어디서 |
|---|---|
| **[PC]** | 회사 PC의 Windows PowerShell |
| **[NAS]** | PC에서 `ssh 계정@NAS사내IP`로 NAS에 들어간 뒤 그 창에서 |
| **[휴대폰]** | 휴대폰 크롬 주소창 |

`grep`, `sudo docker …` 같은 명령은 **[NAS]** 명령입니다. PowerShell에 그대로 치면 `grep`이 없다는 오류가 납니다. 먼저 `ssh`로 NAS에 들어가세요.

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
│  │   └ 프로젝트 mypublictransit (host 네트워크)      │  │
│  │      └ relay가 NAS의 7070에서 직접 들음 ← nas/.env │  │
│  │  (8080은 GitLab이 사용 중)                         │  │
│  └───────────────────────────────────────────────────┘  │
└────────────────────────┬────────────────────────────────┘
                         │ 나가는 연결만 (80, 443)
                         ▼
   서울 지하철 swopenapi.seoul.go.kr:80
   서울 버스   ws.bus.go.kr:80
   경기 버스·정류장 apis.data.go.kr:443
```

## 1. 준비물

- NAS 관리자 계정(또는 관리자 허락과 도움)
- 저장소: https://github.com/csnam-viva/MyPublicTransit (공개). 최신 작업 브랜치를 받습니다.
- 인증키 2개(서울 열린데이터광장 지하철 키, 공공데이터포털 Decoding 키). 키는 채팅에 붙여 넣지 마세요.
- NAS가 회사 인터넷으로 `mcr.microsoft.com`(이미지), `api.nuget.org`(빌드)에 나갈 수 있어야 합니다.

## 2. SSH 켜고 NAS에 들어가기

1. DSM → **Control Panel(제어판) → Terminal & SNMP(터미널 및 SNMP)** → **Enable SSH service(SSH 서비스 활성화)** 체크 → Apply(적용)
   이미 켜져 있으면 적용을 눌러도 아무 반응이 없습니다. 정상입니다.
2. **[PC]**
   ```powershell
   ssh 관리자계정@NAS사내IP
   ```
   처음에는 `yes`를 치고, DSM 비밀번호를 넣습니다. 프롬프트가 `계정@NAS이름:~$`로 바뀌면 들어간 것입니다.

확인: **[NAS]** `sudo docker ps`가 비밀번호를 한 번 더 묻고 컨테이너 목록을 보여 주면 됩니다.

## 3. Container Manager 설치

DSM → **Package Center(패키지 센터)** → `Container Manager` 검색 → **Install(설치)**. 공유 폴더 **docker**(`/volume1/docker`)가 생깁니다.

확인: **[NAS]** `sudo docker version`에 Client와 Server 버전이 둘 다 나오면 됩니다.

## 4. 쓸 포트 확인 (8080이 이미 쓰이는지)

**[NAS]**
```sh
sudo docker ps                       # PORTS 열에 0.0.0.0:8080->… 이 있으면 8080은 다른 컨테이너가 사용 중
sudo netstat -tlnp | grep ':8080'    # 무언가 나오면 사용 중 (이 NAS는 GitLab)
sudo netstat -tlnp | grep ':7070'    # 아무것도 안 나오면 7070은 비어 있음 → 7070 사용
```
7070도 쓰이고 있으면 비어 있는 다른 번호를 고르고, 아래의 7070을 모두 그 번호로 바꿉니다.

## 5. 코드 받기 (git 없이)

1. PC 브라우저로 저장소를 열고, 브랜치를 작업 브랜치로 바꾼 뒤 **Code → Download ZIP**
2. DSM → **File Station** → `docker` 안에 `mypublictransit` 폴더 만들기
3. ZIP을 올리고 오른쪽 클릭 → **Extract → Extract here**
4. 풀린 폴더 이름을 `MyPublicTransit`으로 바꿉니다(선택). 아래는 `/docker/mypublictransit/MyPublicTransit`으로 씁니다.

확인: `server/nas` 폴더에 `docker-compose.yml`이 있고, `server` 폴더에 `Dockerfile`, `src`가 있으면 맞습니다.

## 6. 인증키와 포트를 nas/.env에 넣기

`.env`는 **`server/nas` 폴더**에 둡니다(프로젝트 경로와 같은 폴더).

1. Package Center에서 **Text Editor** 설치
2. File Station에서 `server/.env.example`을 `server/nas`에 복사하고 이름을 `.env`로 바꾸기
3. 오른쪽 클릭 → **Open with Text Editor** → 아래처럼 채우고 저장

```
Transit__SeoulSubwayKey=(서울 지하철 키)
Transit__DataGoKrServiceKey=(공공데이터포털 Decoding 키)
RELAY_PORT=7070
```

권한: **Control Panel → Shared Folder(공유 폴더) → docker → Edit → Permissions**에서 관리자 말고는 No access. `.env`를 메일·메신저로 보내지 마세요.

확인(키 값은 화면에 내지 않고 이름만 봅니다): **[NAS]**
```sh
cut -d= -f1 /volume1/docker/mypublictransit/MyPublicTransit/server/nas/.env
```
`Transit__SeoulSubwayKey`, `Transit__DataGoKrServiceKey`, `RELAY_PORT` 세 줄이 나오면 됩니다.

## 7. 프로젝트 만들고 띄우기

1. **Container Manager → Project(프로젝트) → Create(생성)**
2. **Project name**: `mypublictransit`
3. **Path**: **Set path** → `/docker/mypublictransit/MyPublicTransit/server/nas`
4. **Source**: 폴더의 `docker-compose.yml`을 그대로 씁니다(고치지 않음)
5. **Web portal**(Web Station)은 쓰지 않음 → Next
6. 생성 후 시작에 체크 → **Done**. 처음 빌드는 몇 분 걸립니다.

상태는 **Container(컨테이너)** 화면에서 봅니다(실행 상태·포트·로그). **Image(이미지)** 화면은 이미지 목록만 보여 줍니다.
컨테이너 이름은 `mypublictransit-relay-1`입니다.

확인:

| 어디서 | 명령 | 정상 | 안 될 때 |
|---|---|---|---|
| [NAS] | `sudo docker ps` | `mypublictransit-relay-1`이 `Up …`. host 방식이라 PORTS 열은 비어 있음 | 없거나 `Restarting`이면 아래 로그 확인 |
| [NAS] | `sudo docker logs --tail 50 mypublictransit-relay-1` | `지하철 live (키 있음)`, `Now listening on: http://[::]:7070`(또는 `0.0.0.0:7070`) 같은 줄 | `키 없음`이면 6단계 `.env` 위치·이름 확인. 듣는 포트가 8080이면 프로젝트 경로가 `server/nas`인지 확인 |
| [NAS] | `curl http://localhost:7070/health` | `{"status":"ok","subway":"live","bus":"live",…}` | 연결 거부면 컨테이너가 안 떴거나 포트가 다름. `mock`이면 키가 안 들어감 |
| [NAS] | `sudo docker inspect mypublictransit-relay-1 --format '{{.HostConfig.NetworkMode}}'` | `host` | `bridge`나 `…_default`면 `server/docker-compose.yml`로 만든 것. 경로를 `server/nas`로 다시 |
| [PC] | `Test-NetConnection NAS사내IP -Port 7070` | `TcpTestSucceeded : True` | False면 컨테이너 상태와 DSM 방화벽(12단계) 확인 |
| [PC] | 브라우저 `http://NAS사내IP:7070/health` | 위와 같은 글자 | |

회사 **공인 주소(도메인)** 로 `Test-NetConnection`을 하면 False가 나옵니다. 인터넷에 열지 않았으니 **정상**입니다.

역 이름 확인: **[PC]** 브라우저로 `http://NAS사내IP:7070/api/subway/가산디지털단지` 를 열면 그 역의 도착 정보가 JSON으로 나옵니다.
`"trains":[]`이면 운행 시간이 아니거나 역 이름이 API와 다른 것입니다(예: `가산디지털`이 아니라 `가산디지털단지`).

## 8. 공공 API에 나가는지 확인 (응답 지연이 날 때)

앱에서 "공공 API 응답이 늦어요"가 나오거나 로그에 `공공 API 응답 지연: TaskCanceledException`이 있으면, 컨테이너가 바깥으로 못 나가는 것입니다.

**[NAS] 호스트에서** (NAS에는 `getent`가 없으니 `nslookup`을 씁니다)
```sh
nslookup swopenapi.seoul.go.kr
curl -s -o /dev/null -w '%{http_code} %{time_total}s\n' http://swopenapi.seoul.go.kr/
```
주소가 나오고 숫자 코드와 짧은 시간(예: `0.06s`)이 나오면 NAS 자체는 나갈 수 있습니다.

**[NAS] 컨테이너 안에서**
```sh
sudo docker exec mypublictransit-relay-1 getent hosts swopenapi.seoul.go.kr
sudo docker exec mypublictransit-relay-1 bash -c 'timeout 5 bash -c "echo > /dev/tcp/swopenapi.seoul.go.kr/80" && echo OK || echo FAIL'
sudo docker inspect mypublictransit-relay-1 --format '{{.HostConfig.NetworkMode}} {{.HostConfig.Dns}}'
```

| 결과 | 뜻 | 할 일 |
|---|---|---|
| getent가 주소를 내고 `OK` | 컨테이너도 나갈 수 있음 | 키·API 쪽 문제. 로그의 오류 문장 확인 |
| getent가 아무것도 안 내고 `FAIL` | 컨테이너가 DNS·바깥 연결 모두 막힘 | 네트워크 모드가 `host`인지 확인(`bridge`면 7단계 경로를 `server/nas`로). bridge에서 `dns: 8.8.8.8`을 넣어도 이 회사망에서는 풀리지 않았습니다 |
| 호스트도 실패 | NAS 자체가 못 나감 | 회사 방화벽·프록시를 관리자에게 확인 |

## 9. Tailscale 설치와 로그인

Tailscale 공식 안내는 Package Center의 Tailscale이 예전 버전이라며 Tailscale 사이트의 패키지를 권합니다.

1. **[PC]** `https://pkgs.tailscale.com/stable/#spks` 를 엽니다.
   첫 화면(`pkgs.tailscale.com`)에는 Synology가 안 보이니 주소 끝의 `/stable/#spks`까지 넣습니다.
2. Synology 부분의 **Find my model** 목록에서 **DS920+** 를 고릅니다. 목록은 모델을 찾는 용도이고, 받을 파일은 표의 **DSM 7** 열에 있습니다.
   **DSM 7 열의 x86_64** 링크를 받습니다(파일 이름이 `tailscale-x86_64-…-dsm7.spk`, `dsm6`이 아닌지 확인).
3. **Package Center → Manual Install(수동 설치)** → 받은 `.spk` 설치
4. DSM 메인 메뉴 → **Tailscale** → Log in → 휴대폰에서 쓸 계정으로 로그인
5. 관리 페이지 https://login.tailscale.com/admin/machines 에서 NAS의 **100.x.y.z** 주소를 적어 둡니다.
6. 같은 화면에서 NAS 오른쪽 메뉴 → **Disable key expiry**(만료되면 연결이 끊김)

확인: **[NAS]**
```sh
sudo /var/packages/Tailscale/target/bin/tailscale status    # NAS와 휴대폰이 목록에 보이면 됨
```

하지 말 것: **Subnet router**, **Exit node** 켜기(사내망 전체가 노출됨), 공유기 포트 포워딩, QuickConnect를 앱 주소로 쓰기.

## 10. Tailscale에서 NAS 7070만 허용 (권장)

기본 정책은 내 기기끼리 모든 포트를 허용합니다. 그러면 휴대폰에서 NAS의 DSM 화면(5000/5001), GitLab(8080)에도 닿습니다.

1. 관리 페이지 왼쪽 **Access controls** 를 펼치고 **JSON editor** 를 엽니다(새 화면은 목록 보기가 먼저 나옵니다).
2. 기본 정책에는 모두 허용하는 **`grants`** 가 들어 있습니다. 아래에 `acls`를 **따로 추가하면 효과가 없습니다**(기본 grants가 계속 모두 허용).
   `grants` 안의 줄을 아래 한 줄로 **바꿉니다**. 다른 기기끼리도 Tailscale을 쓰고 있다면 그 규칙은 남겨 둡니다.

```json
{
  "grants": [
    { "src": ["autogroup:member"], "dst": ["100.x.y.z"], "ip": ["tcp:7070"] }
  ]
}
```

3. `100.x.y.z`는 **Machines 화면의 NAS 주소**로 바꿉니다. 이것은 Tailscale 설정이고, 앱의 서버 주소(11단계)와는 다른 곳입니다.
4. Save.

확인: **[휴대폰]** `http://100.x.y.z:7070/health`는 열리고, `http://100.x.y.z:5000`은 **열리지 않으면** 됩니다.

## 11. 휴대폰 연결과 앱 설정

1. 휴대폰에 Tailscale 앱 → 같은 계정으로 로그인 → 켜기
2. **[휴대폰]** `http://100.x.y.z:7070/health`
3. 앱 **설정 → 서버 주소**에 `http://100.x.y.z:7070` 저장

직접 연결인지 확인: **[NAS]** 에서 **휴대폰의** 100 주소로 쏩니다(NAS 자기 주소로 쏘면 `is local Tailscale IP`가 나옵니다).
```sh
sudo /var/packages/Tailscale/target/bin/tailscale ping 휴대폰100주소
```
- `pong from … via 아이피:포트 in 37ms` → **직접 연결**(빠름)
- `via DERP(…)` → **중계 연결**. 동작은 하지만 느릴 수 있고, 조금 지나면 직접 연결로 바뀌기도 합니다.
- 첫 접속은 연결을 잡느라 몇 초 느릴 수 있습니다. 한 번 새로고침해 보세요.

## 12. DSM 방화벽 (사내 PC 접근을 막고 싶을 때만)

위치: **Control Panel(제어판) → Security(보안) → Firewall(방화벽) → Edit Rules(규칙 편집)**

이 회사 NAS는 대한민국·사내망만 허용하는 방화벽 프로필을 씁니다. 실제 설치에서는 Tailscale로 이미 연결이 됐기 때문에
Tailscale 대역 규칙(`100.64.0.0` / `255.192.0.0`)을 따로 넣을 필요가 없었습니다. 휴대폰 연결이 안 될 때만 넣어 보세요.

사내 PC에서 7070을 막으려면(선택): 포트 7070/TCP, 출발지 관리 PC IP → 허용, 같은 포트 나머지 → 거부.
넣은 뒤 **[PC]** 다른 사내 PC에서 `Test-NetConnection NAS사내IP -Port 7070`이 False인지, 휴대폰은 여전히 되는지 확인합니다.
방화벽을 바꿀 때는 DSM 관리 포트(5000/5001)를 막지 않도록 관리자와 같이 하세요.

## 13. 재부팅 후 자동 시작

`restart: unless-stopped`라 NAS를 다시 켜면 relay도 다시 켜집니다. Tailscale 패키지도 부팅 때 켜집니다.
직접 Stop한 컨테이너는 꺼진 채로 남으니 Project → Start로 켭니다.

확인: 재부팅 뒤 **[NAS]** `sudo docker ps`에 `Up`, **[휴대폰]** `/health`.

## 14. 고친 판으로 바꾸기

1. 새 ZIP을 같은 자리에 풀어 덮어씁니다. `server/nas/.env`는 ZIP에 없으므로 그대로 남습니다.
2. **Container Manager → Project → mypublictransit → Action → Build**(안 보이면 Stop 뒤 Build)
3. 확인: **[NAS]** `sudo docker logs --tail 20 mypublictransit-relay-1`, **[휴대폰]** `/health`

### 이미 `server/docker-compose.yml`을 직접 고쳐 쓰고 있다면

지금처럼 `server/docker-compose.yml`에 host 방식을 직접 넣어 쓰고 있다면 그대로 동작합니다. 다만 ZIP으로 덮어쓰면 그 수정이 사라집니다.
다음 업데이트 때 한 번 옮겨 두세요.
1. Project → mypublictransit → Stop → Delete(프로젝트만 지움, 폴더는 남김)
2. `server/.env`를 `server/nas/.env`로 옮기고 `RELAY_PORT=7070` 줄 추가
3. 7단계대로 경로 `server/nas`로 다시 만들기

## 15. 분석용 기록 폴더 (stage5f부터)

앱 화면이 실제와 다를 때 맞춰 보려고 지하철 공공 API 원본과 앱 "이상해요" 기록을 `server/nas/data`에 3일 남깁니다.
처음 한 번, **Build 전에** 폴더를 만들고 권한을 줘야 합니다. 방법과 꺼내 보는 법은 [snapshots.md](snapshots.md)에 있습니다.

## 회사 보안 정리

| 항목 | 설정 |
|---|---|
| 인터넷 → NAS 7070 | 열지 않음(공유기 포트 포워딩 없음). 공인 주소로 False가 정상 |
| QuickConnect | 앱 서버 주소로 쓰지 않음 |
| Tailscale | 관리자 허락 후 설치, Subnet router·Exit node 끔, grants로 NAS tcp:7070만 |
| 사내망 → NAS 7070 | 기본으로 열림. 막으려면 12단계 |
| 인증키 | `server/nas/.env`에만, docker 폴더는 관리자만 |
| 나가는 연결 | 공공 API 80/443, 빌드 때 mcr.microsoft.com·api.nuget.org |

## 자주 막히는 곳 (실제 설치에서 헤맨 부분)

1. **Tailscale 파일이 안 보임** — `pkgs.tailscale.com` 첫 화면이 아니라 `/stable/#spks`. Find my model에서 DS920+를 고르고, **오른쪽 표의 DSM 7 열 x86_64** 파일을 받습니다.
2. **포트를 `"7070:7070"`으로 씀** — bridge 방식에서는 앞=NAS, 뒤=컨테이너(8080)라 `"7070:8080"`. NAS에서는 host 방식(`server/nas`)이라 ports 없이 7070에서 바로 듣습니다.
3. **PowerShell에서 `grep`이 없다는 오류** — NAS 명령입니다. 먼저 `ssh 계정@NAS사내IP`로 들어가서 칩니다. SSH가 이미 켜져 있으면 DSM의 적용 버튼이 반응 없는 게 정상입니다.
4. **이미지 화면에서 상태를 찾음** — 실행 상태·포트·로그는 **컨테이너** 화면(또는 `sudo docker ps`, `sudo docker logs`)에 있습니다.
5. **공인 주소로 연결이 False** — 인터넷에 열지 않았으니 정상입니다. 사내 IP로 True면 됩니다.
6. **Access controls를 못 찾음 / ACL이 안 먹음** — 왼쪽 Access controls 펼침 → JSON editor. 기본 `grants`가 모두 허용이라 `acls`를 덧붙여도 효과가 없습니다. `grants`를 NAS tcp:7070 한 줄로 바꿉니다. 100.x.y.z는 Machines의 NAS 주소입니다.
7. **`tailscale ping`이 `is local Tailscale IP`** — NAS에서 NAS 자기 주소로 쏜 것입니다. 휴대폰 100 주소로 쏩니다. `via 아이피:포트`=직접, `via DERP`=중계.
8. **"공공 API 응답이 늦어요"** — 8단계 진단. 회사망 bridge 컨테이너는 바깥으로 못 나가므로 host 방식(`server/nas`)으로 띄웁니다.
9. **방화벽 Tailscale 대역 규칙** — Tailscale 연결이 이미 되면 필요 없었습니다.
10. **역 도착이 안 나옴** — 역 이름이 API와 달라서일 수 있습니다(`가산디지털` → `가산디지털단지`). 7단계 끝의 역 이름 확인 주소로 봅니다. 새 서버는 흔한 줄임 이름을 자동으로 바꿉니다.

## 출처

- Tailscale: Access Synology NAS from anywhere — https://tailscale.com/docs/integrations/synology
- Tailscale 패키지 목록 — https://pkgs.tailscale.com/stable/#spks
- Synology: Container Manager — https://www.synology.com/en-uk/dsm/feature/docker
- WunderTech: Synology Container Manager 사용법(2026-08) — https://www.wundertech.net/how-to-use-docker-on-a-synology-nas

DSM 7.3 화면의 일부 메뉴 이름(프로젝트 Source 선택, Action 메뉴)은 화면에 따라 조금 다를 수 있습니다.
