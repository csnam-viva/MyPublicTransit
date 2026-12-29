# 실제와 다를 때 분석용 기록 (원본 보관 + "이상해요")

앱 화면이 역의 행선 표시장치와 다를 때, 누가 틀렸는지 나중에 맞춰 보려고 두 가지를 NAS에 남깁니다.

| 파일 | 내용 | 언제 쌓이나 |
|---|---|---|
| `subway-arrivals.jsonl` | 서울 지하철 **도착 정보** API 원본 응답 | 서버가 공공 API를 실제로 부를 때마다 (같은 역은 30초 캐시라 30초에 한 번 이하) |
| `subway-positions.jsonl` | 서울 지하철 **열차 위치** API 원본 응답 | 위와 같음, 노선별 |
| `reports.jsonl` | 앱 "이상해요" 기록: 그 순간 앱이 보여 준 도착 목록·그래프 열차·위치로만 보인 열차와 메모 | 앱에서 버튼을 누를 때 |

- 폴더: `server/nas/data/snapshots/날짜(한국 시각)/`
- 오늘을 포함해 **3일치**만 남고, 지난 날짜는 `.jsonl.gz`로 압축됩니다. 한 시간마다 정리합니다.
- 폴더 전체가 500MB를 넘으면 더 쓰지 않습니다. "이상해요"는 하루 300건, 한 건 64KB까지 받습니다.
- 인증키, 휴대폰 위치, 접속 IP는 남기지 않습니다. 버스 주변 검색(위치가 들어감)은 저장하지 않습니다.
- 끄려면 `server/nas/.env`에 `Snapshot__Enabled=false`를 넣고 다시 Build. 보관 일수는 `Snapshot__KeepDays=7`처럼 바꿉니다.

## 처음 한 번: 기록 폴더 만들기 (Build 전에)

컨테이너는 보안상 일반 사용자(번호 1654)로 돕니다. 폴더를 미리 만들어 그 사용자에게 쓰기 권한을 주지 않으면, Docker가 root 소유로 만들어 기록이 쌓이지 않습니다.

**[NAS]** (SSH 접속 방법은 synology-nas.md 2단계)
```bash
cd /volume1/docker/mypublictransit/MyPublicTransit/server/nas
sudo mkdir -p data/snapshots
sudo chown -R 1654:1654 data
```

그다음 synology-nas.md 14단계대로 Build 합니다.

확인: **[휴대폰]** `/health`에 `"snapshots":true`. 지하철 화면을 한 번 연 뒤 `"snapshotsWritable":true`면 됩니다.
`false`면 위 `chown`을 다시 하고, **[NAS]** `sudo docker logs --tail 20 mypublictransit-relay-1`에 "쓰기 권한" 경고가 있는지 봅니다.

## 앱에서 기록 남기기

역 화면 도착 예정 목록 아래 **"이상해요 · 지금 화면 기록"** → 메모(선택, 예: `신창행이 안 보여요`) → **기록**.
"08:13:20에 기록했어요"처럼 나오면 서버에 남은 것입니다. 표시장치 사진도 같이 찍어 두면 비교가 쉽습니다.

## 기록 꺼내 보기

**PC에서:** DSM → **File Station** → `docker/mypublictransit/MyPublicTransit/server/nas/data/snapshots/날짜` → 파일 오른쪽 클릭 → **Download**.
`.jsonl`은 메모장으로 열립니다(한 줄 = 한 건). `.gz`는 7-Zip 등으로 풉니다.

**NAS에서 바로 찾기** **[NAS]**
```bash
cd /volume1/docker/mypublictransit/MyPublicTransit/server/nas/data/snapshots
# 오늘 남긴 "이상해요" 기록
cat $(date +%F)/reports.jsonl
# 열차번호 0641이 도착 응답에 있었는지 (지난 날짜는 zcat)
grep -c 0641 $(date +%F)/subway-arrivals.jsonl
zcat 2026-12-28/subway-positions.jsonl.gz | grep 0641 | head -3
```

## 맞춰 보는 법

1. `reports.jsonl`의 `appTime`(앱 시각)과 `station`·`line`을 봅니다.
2. 같은 날짜 `subway-arrivals.jsonl`에서 `"key":"그 역"`이고 `at`이 그 시각 바로 전인 줄을 찾습니다. `raw`가 공공 API가 준 원본입니다.
3. 같은 시각 `subway-positions.jsonl`의 `"key":"그 노선"` 줄과 비교합니다.
   - 원본에도 없으면: 공공 API가 빠뜨린 것 (서버·앱 문제 아님)
   - 원본에는 있는데 앱 `arrivals.trains`에 없으면: 서버나 앱 처리 문제 → 그 줄을 보내 주시면 고칩니다.
