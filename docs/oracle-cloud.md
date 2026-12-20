# Oracle Cloud 무료 VM에 중계 서버 올리기 (Docker + Tailscale)

> **보류 (2026-12-20):** 신규 무료 가입 화면에 서울 리전이 없어 보류했습니다. 지금은 회사 시놀로지 NAS에 올립니다: [synology-nas.md](synology-nas.md)

그림이 들어간 같은 내용의 페이지도 있습니다 (작업 스레드의 링크). 계정 만들기와 배포는 직접 하시는 일이고, 이 문서는 순서만 정리했습니다. Oracle 콘솔 메뉴 이름은 바뀔 수 있어 비슷한 이름을 찾으시면 됩니다. (2026-12-20 기준)

## 한눈에 보기

```
[휴대폰 앱] --Tailscale(암호화된 사설망)--> [Oracle VM 서울 리전]
                                              ├─ tailscale (100.x.x.x)
                                              └─ Docker 컨테이너 relay :8080
                                                     └─ 바깥으로 ─> 서울 열린데이터광장(지하철, http 80)
                                                                 ─> ws.bus.go.kr(서울 버스, http 80)
                                                                 ─> apis.data.go.kr(경기 버스, https 443)
인터넷 → VM: SSH 22번만 열림 (선택하면 이것도 닫음). 8080은 인터넷에 열지 않음.
```

- 휴대폰은 Tailscale 주소(100으로 시작)로만 서버에 닿습니다. 인터넷의 다른 사람은 8080에 닿을 수 없어 접속 암호가 따로 필요 없습니다.
- 공공 API는 한국(서울 리전)에서 부릅니다.
- 인증키는 VM 안의 `server/.env`에만 둡니다. 저장소와 앱에는 넣지 않습니다.

## 무료 한도와 주의 (Oracle 공식 문서 기준)

| 항목 | 내용 |
| --- | --- |
| Arm(Ampere A1) | 한 달 1,500 OCPU시간·9,000GB시간 = 2코어·12GB를 1~2대에 나눠 씀. 이 서버는 1코어·6GB면 충분 |
| AMD 작은 VM (E2.1.Micro) | 2대까지, 1/8코어·메모리 1GB. Arm 자리가 없을 때 대안 |
| 디스크 | 부트+블록 합쳐 200GB (부트 기본 50GB) |
| 나가는 데이터 | 한 달 10TB |
| 리전 | 무료 VM은 가입 때 고른 홈 리전에만 만들 수 있고, 홈 리전은 나중에 못 바꿈. **Arm은 춘천(South Korea North)에 만들 수 없어 서울(South Korea Central)을 고릅니다** |
| 쉬는 VM 회수 | 무료 계정에서 7일 동안 CPU(95백분위)·네트워크·메모리(Arm만)가 모두 20% 미만이면 쉬는 VM으로 보고 정지할 수 있음. 이 서버는 사용량이 적어 해당될 수 있음 |
| 카드 | 가입 때 본인 확인용으로 필요 (선불·가상 카드 안 됨) |

쉬는 VM 회수를 피하는 방법으로 Pay As You Go(사용한 만큼 결제) 계정 전환이 알려져 있습니다. 무료 한도 안에서만 쓰면 요금이 나오지 않지만, 한도를 넘는 자원을 만들면 카드로 결제됩니다. 전환은 직접 판단하실 일이고, 전환한다면 콘솔의 Billing > Budgets에서 예산 알림(예: 1달러)을 걸어 두세요. 전환하지 않는다면 회수 메일이 왔을 때 콘솔에서 VM을 다시 시작하면 됩니다(정지일 때).

## 단계별 구축

### 1. 가입과 홈 리전

1. Oracle Cloud Free Tier 페이지에서 가입합니다.
2. 홈 리전은 **South Korea Central (Seoul)** 로 고릅니다.
3. 카드로 본인 확인을 마칩니다.

### 2. VM 만들기

콘솔 왼쪽 위 메뉴 ☰ > Compute > Instances > Create instance

| 항목 | 고를 것 |
| --- | --- |
| Name | `transit-relay` |
| Image | Change image > Canonical Ubuntu 24.04 |
| Shape | Change shape > Ampere > `VM.Standard.A1.Flex`, OCPU 1, Memory 6GB ("Always Free-eligible" 표시 확인) |
| Networking | 새 VCN과 공개 서브넷 만들기, Public IPv4 주소 자동 할당 |
| SSH keys | Generate a key pair for me > **Save private key** (내려받은 파일을 잘 보관) |
| Boot volume | 기본값 (50GB) |

"Out of capacity" 오류가 나면 다른 시간에 다시 하거나, Shape을 `VM.Standard.E2.1.Micro`(AMD, 무료)로 바꿉니다. 이때는 5단계 전에 스왑을 만듭니다(문제 해결 참고).

만든 뒤 인스턴스 화면의 **Public IP address**를 적어 둡니다.

### 3. SSH로 접속 (Windows PowerShell)

```
ssh -i <내려받은 개인키 파일> ubuntu@<공인 IP>
```

"UNPROTECTED PRIVATE KEY FILE" 오류가 나면 키 파일 권한을 본인만 읽게 바꿉니다.

```
icacls <개인키 파일> /inheritance:r /grant:r "$($env:USERNAME):R"
```

### 4. Docker 설치

```
sudo apt update && sudo apt -y upgrade
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker ubuntu
exit
```

다시 접속한 뒤 확인합니다.

```
docker --version
docker compose version
```

### 5. Tailscale 설치

```
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up
```

화면에 나오는 로그인 주소를 PC 브라우저로 열어, 휴대폰에서 쓸 것과 같은 계정으로 로그인합니다. VM의 Tailscale 주소를 확인합니다.

```
tailscale ip -4
```

### 6. 서버 올리기

```
git clone https://github.com/csnam-viva/MyPublicTransit.git
cd MyPublicTransit
git checkout feature/stage3b-bus-stop-finder
cd server
cp .env.example .env
nano .env
```

`.env`에 키 두 개(`Transit__SeoulSubwayKey`, `Transit__DataGoKrServiceKey`, 공공데이터포털은 Decoding 키)를 넣고 Ctrl+O, Enter, Ctrl+X로 저장합니다. 키는 채팅에 붙여 넣지 마세요.

```
chmod 600 .env
docker compose up -d --build
curl http://localhost:8080/health
```

`"subway":"live","bus":"live"`가 나오면 됩니다. Arm에서 처음 빌드는 몇 분 걸립니다. `restart: unless-stopped`라 VM을 다시 켜도 서버가 다시 뜹니다.

### 7. 휴대폰 연결

1. 휴대폰에 Tailscale 앱을 깔고 같은 계정으로 로그인해 켭니다.
2. 휴대폰 브라우저로 `http://<VM의 100 주소>:8080/health`를 열어 봅니다.
3. 앱 설정 > 서버 주소에 `http://<VM의 100 주소>:8080`을 넣고 저장합니다.

### 8. (선택) 인터넷에 열린 포트를 0개로

Tailscale로 SSH도 하면 VCN의 22번 규칙을 지울 수 있습니다.

```
sudo tailscale up --ssh
```

PC에도 Tailscale을 깔고 `ssh ubuntu@<VM의 100 주소>`로 접속되는지 확인한 뒤, 콘솔 > Networking > Virtual cloud networks > 내 VCN > Security Lists > Default Security List에서 22번(0.0.0.0/0) 들어오는 규칙을 지웁니다. Tailscale이 멈추면 같은 화면에서 규칙을 다시 넣으면 됩니다.

### 9. 서버 고친 판으로 바꾸기

```
cd ~/MyPublicTransit && git pull && cd server && docker compose up -d --build
```

## 열리는 포트 정리

| 어디서 → 어디로 | 포트 | 막는 곳·여는 곳 |
| --- | --- | --- |
| 인터넷 → VM | 22/TCP (SSH) | VCN 보안 목록 기본 규칙. 8단계에서 지울 수 있음 |
| 인터넷 → VM | 8080 | **열지 않음** (보안 목록에 규칙 없음) |
| 휴대폰 → VM | 8080 (Tailscale 사설망 안) | 보안 목록 변경 필요 없음. Tailscale은 VM에서 바깥으로 연결을 맺어 들어오는 규칙이 필요 없음 |
| VM → 컨테이너 | 8080 → 8080 | Docker (`docker-compose.yml`의 ports) |
| 컨테이너 → 공공 API | 80 (http), 443 (https) | VCN 기본 나가는 규칙이 모두 허용 |

Oracle의 Ubuntu 이미지에는 SSH 말고는 들어오는 연결을 거절하는 iptables 규칙이 기본으로 들어 있습니다. Docker의 8080은 이 규칙과 별도의 경로(전달)로 처리되고, Tailscale은 자기 연결을 허용하는 규칙을 스스로 넣어서 보통은 손댈 필요가 없습니다.

## 문제 해결

- **휴대폰에서 100 주소로 `/health`가 안 열림:**
  1. VM에서 `curl http://localhost:8080/health`가 되는지 봅니다. 안 되면 서버 문제입니다 (`docker compose logs --tail 50`).
  2. 휴대폰과 VM이 Tailscale에서 같은 계정으로 연결됐는지(`tailscale status`) 봅니다.
  3. 그래도 안 되면 방화벽 규칙을 저장해 보내 주세요. 어떤 규칙이 막는지 보고 고칠 명령을 알려 드리겠습니다.
     ```
     sudo iptables-save > ~/iptables-now.txt
     ```
- **AMD 작은 VM에서 빌드가 메모리 부족으로 멈춤:** 스왑 2GB를 만듭니다.
  ```
  sudo fallocate -l 2G /swapfile && sudo chmod 600 /swapfile && sudo mkswap /swapfile && sudo swapon /swapfile
  echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
  ```
- **`/health`가 mock:** `.env` 이름과 키를 확인하고 `docker compose up -d`로 다시 띄웁니다. `docker compose logs --tail 50`의 시작 줄에 키 있음·없음이 나옵니다.
- **공공 API 오류(502):** `docker compose logs -f`로 어떤 API가 실패하는지 보고, server/README.md의 "자주 나는 오류" 표를 봅니다.

## 참고한 곳

- Oracle: [Always Free Resources](https://docs.oracle.com/iaas/Content/FreeTier/resourceref.htm), [Free Tier](https://docs.oracle.com/iaas/Content/FreeTier/freetier.htm), [Free Tier FAQ](https://www.oracle.com/uk/cloud/free/faq/), [무료 한도 축소 (InfoQ, 2026-07)](https://infoq.com/news/2026/07/oracle-cloud-free-tier-limits/)
- [Tailscale: Oracle Cloud 문제 해결](https://tailscale.com/docs/reference/troubleshooting/cloud/oracle-cloud)
- [쉬는 VM 회수와 Pay As You Go 전환 (개인 블로그)](https://51sec.org/2023/02/24/oracle-cloud-cleaning-up-idle-compute-instances-how-to-keep-it)
