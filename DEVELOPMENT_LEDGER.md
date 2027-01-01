# DEVELOPMENT_LEDGER — Selective VPN Bypass

> **목적:** README는 사용자를 위한 현재 사용법만 설명하고, 이 파일은 개발 과정의 관측·결정·패치·실패·검증·회귀 위험을 시간순으로 남기는 **누적 개발 원장**이다.
>
> **시간 규칙:** 표기는 모두 한국 표준시(KST, UTC+09:00), `YYYY-MM-DD HH:mm:ss KST`. 시간이 분 단위로만 확인되면 `HH:mm KST (초 미확인)`으로 기록한다. 시각 미확인 사건에 임의 시각을 부여하지 않는다. GitHub 기록은 커밋 시각 기준이고, 사용자 관측은 실제 대화·명령 출력 기준이다.
>
> **신뢰성 규칙:** **OBSERVED**(사용자 환경에서 출력·스크린샷 확인), **COMMITTED**(GitHub 커밋 확인), **BUILT-LOCAL**(제작 환경에서 패키지 생성), **UNVERIFIED**(실기 검증 없음), **BLOCKED**(검증 불가), **PROPOSED**(예정)로 구별한다. 코드가 존재한다는 사실과 실제 Windows에서 기능이 정상이라는 주장은 다르다.
>
> **프라이버시:** 공용 문서에는 사용자의 로컬/학교 IP, 사설 네트워크 주소, VPN 서버 주소, 사용자별 예외 목록, 개인 계정 로그 등을 싣지 않는다. 테스트 IP는 모두 `<REDACTED>`로 취급한다. 실제 사례의 사이트명도 꼭 필요할 때만 대표성 있게 기술하며 사용자의 사적 예외 목록을 그대로 재현하지 않는다.
>
> **작성 권한:** 메인테이너 커밋은 `WhoSia` 계정에 귀속. GitHub Actions는 컴파일과 아티팩트 업로드만 담당하며 커밋, 태그, 자동 릴리스 작성 금지. 외부 기여자는 자신의 PR 커밋에 자신의 저자 표시를 유지한다.

---

## 2026-10-14 08:24 KST (초 미확인) — Windows + SoftEther 분할 라우팅의 초기 질문 [OBSERVED]

- 최초 문제: SoftEther VPN Gate 공개 서버에 연결한 Windows PC에서 도메인별로 VPN과 직접 인터넷 연결을 분리할 방법 탐색.
- Windows 라우팅은 목적지 **IP** 기준이다. 도메인 문자열 단독으로는 경로를 지정할 수 없다는 제약 확인.
- 정적 `/32` 경로, DNS 갱신, PAC/프록시, 인터페이스 기반 분리를 비교. PAC에는 별도 프록시가 필요하다는 한계를 확인.
- 최종 제품 요구는 이후 대화에서 **SoftEther를 기본 경로로 유지하면서 선택한 도메인·IPv4만 Wi-Fi로 직접 보내는 예외 관리 앱**으로 확정됨.
- **검증 수준:** 요구 분석. 프로그램 구현 성공을 뜻하지 않음.

## 2026-10-14 08:29~08:36 KST — 실제 라우팅 구조 관측 및 수동 구성의 실패 [OBSERVED]

- Windows PowerShell에서 Wi-Fi, VPN Gate 가상 어댑터, 별개 Tailscale 인터페이스 확인.
- VPN 가상 어댑터가 IPv4 기본 경로를 점유한 상태 확인. Wi-Fi에는 초기에 기본 경로가 없었고, DHCP/라우팅 자동 조정의 개입 가능성 존재.
- Wi-Fi 게이트웨이에 대한 ICMP 응답은 확인됐으나, Wi-Fi 기본 경로와 VPN 기본 경로를 조절하는 도중 **전체 기본 경로가 사라져 외부 TCP 접속에 실패**한 사건 발생.
- 이후 Wi-Fi 기본 경로를 재추가하여 인터넷을 복구. VPN이 여전히 작은 메트릭으로 기본 트래픽을 점유하는 구조 확인.
- 조치: VPN 기본 경로를 삭제하지 않고, 메트릭과 구체적인 목적지 경로를 별도 관리하는 방향으로 변경.
- **제품 영향:** 우선순위보다 먼저 복구 가능성과 변경 소유권 추적을 설계해야 함. Tailscale 경로는 변경 대상에서 제외.

## 2026-10-14 08:39 KST 전후 — 명령형 PowerShell 도구 도입 [OBSERVED / UNVERIFIED]

- 초기 `Selective-VPN-Bypass.ps1`는 `status/apply/restore`로 시작.
- PowerShell의 실행 정책이 서명되지 않은 스크립트 실행을 막았음. 해당 프로세스에 국한한 정책 변경으로 진단·실행 가능해짐.
- SoftEther 미연결 시 `apply`가 중단되는 동작 확인. 대상 인터페이스 상태를 변경 전 확인해야 함.
- 이후 `add/remove/list/dns` 추가, 도메인 목록의 JSON 저장, IPv4 입력 처리, GUI 실행기 제공.
- 초기 도구는 기존 사용자별 `/32` 경로를 소유권 없이 변경하지 않아, 충돌 시 `Skipped` 경고를 출력했음.
- **회귀 위험:** 명령이 성공 메시지를 출력해도 목적지 경로는 여전히 VPN일 수 있다.

## 2026-10-14 (시각 미확인) — 예외 IP와 DNS 응답의 분리 문제 확인 [OBSERVED]

- 특정 호스트에서 VPN ON일 때 HTTPS 403 응답, VPN OFF일 때 302 리디렉션을 관측.
- 최초 비교에는 `HEAD`/`GET`, DNS로 선택한 실제 원격 IP가 달라지는 교란 요인이 있었음. 이후 같은 원격 IP로 고정해 비교.
- VPN OFF에서 정상 응답한 원격 IP와 VPN ON 기본 DNS가 반환한 두 IP의 응답이 서로 달랐음.
- Wi-Fi DNS 서버와 VPN DNS 서버를 **각각 명시하여** 조회하자 서로 다른 A 레코드 집합을 반환함을 확인.
- `--resolve`만으로 연결 대상 IP를 바꾸더라도 Windows 경로 선택이 자동으로 Wi-Fi로 전환되는 것은 아님. `Find-NetRoute`로 VPN 기본 경로 사용을 확인.
- 결론: **DNS의 출처와 IP 라우팅은 별개다.** 예외 도메인의 DNS 조회·NRPT·Wi-Fi 경로가 일관돼야 함. 단, 서버측 403의 내부 차단 규칙은 외부에서 확정하지 못함.
- 초기 DNS 수집 로직이 DNS `Additional` 구역 주소까지 수집할 수 있던 결함 확인. 실제 `Answer` 섹션 및 질의 대상 이름 필터가 필요.

## 2026-10-14 (시각 미확인) — Windows GUI 시제품의 실패와 공개 배포 전환 [OBSERVED]

- Go 실행기가 PowerShell WinForms 화면을 띄우는 시제품 제작. PyQt 사용 아님.
- 실제 Windows 캡처에서 버튼/목록이 패널 뒤에 가려지는 Z-order 문제, DPI 스케일에 따른 흐림, 일부 입력 시 오류 발생 관측.
- 명시적인 오류: WinForms 개체의 `Enabled` 속성이 없다는 미처리 예외. 입력 변수로 PowerShell 자동 변수 `$input`을 사용한 설계 문제도 제기됨.
- 선택 삭제가 실제 사용자 환경에서 작동하지 않았고, 문구상 허용되는 도메인도 입력 거부 사례가 발생. 특정 TLD만 허용한다고 입증된 것은 아니지만 검증을 재설계할 필요가 있음.
- 가장 심각한 공개 배포 결함: 프로그램이 기존 개인 설정 JSON을 자동 발견하여 새 실행에서도 기존 예외 항목을 표시함.
- 조치 결정: 설치 직후 **기본 예외 목록 0개**, 이전 설정 **명시적 가져오기만 허용**, Windows 배율 100/125/150/200% 검증, Remove 선택 동작, 저장 후 재로드 회귀 테스트.
- **검증 수준:** 시제품 결함 실기 재현. 새 소스의 수정 효과는 아직 실기 검증 전.

## 2026-10-14 11:34:35 KST — GitHub 정본 초기화 [COMMITTED]

- 커밋 `6c3b1b0`: README 최초 작성.
- 레포: [WhoSia/Selective-VPN-Bypass](https://github.com/WhoSia/Selective-VPN-Bypass).
- 독립적인 개발 정본을 GitHub로 이동하는 첫 단계.
- 실행 가능한 전체 코드, 테스트, CI는 이 시점에 아직 갖추지 못함.

## 2026-10-14 12:30:58 KST — 초기 자동 빌드 워크플로 기록 [COMMITTED]

- 커밋 `7d4d927`: Windows portable ZIP 빌드 및 태그 릴리스 자동화 초안 작성.
- 이후 **자동 릴리스·봇 작성자 귀속 금지** 정책에 맞추어 초기 워크플로를 제거하고 다시 작성.
- GitHub의 `Code → Download ZIP`은 **소스 다운로드**이지 portable EXE가 아님. 실행용 ZIP은 Actions artifact 또는 메인테이너가 게시한 Release asset을 이용해야 함.

## 2026-10-14 12:36:15 KST — GUI 코드 재구성 [COMMITTED / UNVERIFIED]

- 커밋 `bd71db9`: `src/Gui.ps1` 추가.
- 표 형태의 레이아웃, 빈 상태의 예외 목록, 목록 선택·추가·삭제 버튼, SoftEther·Wi-Fi 상태 텍스트, Apply/Restore/Status/DNS 동작 연결.
- 흐린 글자와 레이아웃 파손을 줄이기 위한 DPI AutoScale 사용. **고해상도 네이티브 렌더링을 보장하는 수준은 아님**.
- 기존 사용자 설정을 기본값으로 다시 입력하지 않도록 코드 구성.
- **미검증:** 사용자 Windows에서 버튼 클릭·DPI·예외 처리 성공을 재현해야 함.

## 2026-10-14 12:36:59 KST — DNS/라우팅 백엔드 코드 추가 [COMMITTED / UNVERIFIED]

- 커밋 `1292bea`: `src/Core.ps1` 추가.
- 도메인과 IPv4 입력을 구별하고 JSON 목록 저장; 명시한 Wi-Fi DNS로 A 레코드 조회 후 IP 기반 경로 추가.
- 소유 상태 기록, NRPT 규칙 추가, 적용 시 기존 비소유 충돌을 확인하고 복구 작업을 시도하도록 설계.
- VPN 기본 경로·Tailscale은 의도적으로 수정하지 않는 정책 반영.
- **위험:** DNS 캐시, Windows NRPT 지원 방식, IPv6, 브라우저 DoH, 공유 CDN IP, DHCP 변경, 중간 장애 발생 시 롤백 누락 등을 Windows 실기에서 검증해야 함.

## 2026-10-14 12:37:35 KST — 자동 빌드 권한 제한 [COMMITTED / UNVERIFIED]

- 커밋 `d5248cd`: `.github/workflows/build-windows.yml` 새로 추가.
- 워크플로 권한 `contents: read`: Go 빌드 및 ZIP 아티팩트 생성만 수행.
- **금지:** Actions[bot]가 commit/push/tag/release를 작성하는 구성. 작성자 `WhoSia` 귀속이 보장되지 않으면 쓰기 자동화를 허용하지 않음.
- **검증 상태:** 워크플로 파일의 존재를 확인했지만, GitHub push 실행에 관한 독립적인 성공/실패 로그는 아직 확보하지 못함.

## 2026-10-14 12:38:24 KST — 다운로드·기여 안내 정합성 갱신 [COMMITTED]

- 커밋 `b2378b2`: README를 현재 아키텍처와 배포 정책에 맞게 수정.
- `main.go`, `go.mod`, `src/Gui.ps1`, `src/Core.ps1`, `src/Worker.ps1`, `CONTRIBUTING.md`, `LICENSE`, `.gitignore` 및 워크플로의 존재 확인.
- 메인테이너 커밋의 author/committer가 모두 `WhoSia`로 기록된 사례 확인.
- **정책:** MIT 오픈소스, 외부 참여는 PR로 허용하되 타인의 저자 표기를 임의로 `WhoSia`로 위장하지 않음.

## 2026-10-14 12:40 KST (초 미확인) — 개발 원장 제도화 및 Actions 결과 신고 [OBSERVED / BLOCKED]

- 사용자가 README 외에 Research OS형 **패치·검증 누적 원장**을 요청. 버전·세대별 명칭 대신 날짜·시각 단위의 사건 기록을 선택.
- 사용자가 “Actions 결과는 나왔다”고 보고함. **성공/실패 여부·실행 URL·로그·아티팩트 존재는 이 시점에 미제공**.
- GitHub 연결의 일반 상태 API에서는 검사 결과가 비어 있었고, PR 기반 조회에 한정된 Workflow Runs API에서도 해당 push 실행을 확인하지 못함. **결과 없음은 빌드 실패 또는 성공의 증거가 아니다.**
- 다음 확인 순서: Actions run URL/ID 확보 → Windows 빌드 job과 step 결과 확인 → ZIP artifact 목록·크기·SHA 확인 → 실제 Windows에서 빈 목록, 입력, 선택 삭제, DPI, Apply/Restore를 검증 → Preview Release 승인 여부 결정.
- 사용자 요구에 따라 메인테이너 측 변경 커밋은 `WhoSia` 계정으로만 수행.

---

---

## 2026-10-14 13:09~13:13 KST — CI 회귀 검증 체계 구축 및 WinForms DPI 초기화 보완 [COMMITTED / UNVERIFIED]

### 문제 배경
- 앞선 시제품에서 실제 관측된 화면 흐림, 컨트롤 미표시, 입력 삭제 실패, 개인 설정 자동 가져오기 등의 재발을 방지할 검증 게이트가 부족했다.
- 이전 자동 빌드는 소스 파싱·기초 동작 검증 없이 EXE·ZIP을 생성할 수 있는 구조였다. **빌드 성공만으로 실제 UI가 동작한다고 말할 수 없다.**
- 사용자는 Actions 결과가 생성됐다고 보고했으나, 현재 연결된 GitHub API가 제공하는 조회는 일반 push 실행의 상세 run 상태를 반환하지 않았다. **빌드 결과를 성공으로 추정하지 않는다.**

### 실제 수정과 GitHub 커밋
- [`ce695b3`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/ce695b33ce763549a16732ca63fe2abff4b12773) — `tests/test-core.ps1` 신규 추가. Windows PowerShell 파서 검사, 빈 초기 목록, `.com/.kr/.wiki` 입력, 문서용 IPv4 입력, 대소문자 정규화, 중복 제거, JSON 지속성, 목록에서 한 항목만 삭제하기, URL·와일드카드·잘못된 IP 거부를 각각 검사. 테스트 데이터는 임시 디렉터리에만 저장하며 실제 네트워크 경로를 변경하지 않는다.
- [`68bc70d`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/68bc70d9b927b38d4c193930f6526f33c1f821e9) — CI에 PowerShell 회귀 테스트 및 `go vet`, Go 컴파일·ZIP 존재·SHA-256 출력을 추가. `tests/**` 변경도 CI 트리거에 포함.
- [`419981f`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/419981f87f40471d5b930d4bc081b00a9347a0a6) — WinForms 초기화 전에 Windows DPI awareness 컨텍스트 설정을 *시도*하도록 P/Invoke 추가. OS/호스트 정책상 설정 거부 시 GUI 기동 자체를 막지 않도록 실패 허용. **이것이 DPI 흐림 해소를 입증하지는 않는다.**
- [`6c2230d`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/6c2230daa2caf6295b6fc5d49b124e8477c8d544) — `Gui.ps1`에 `-SmokeTest` 추가. 폼을 실제로 띄우지 않고 컨트롤 구성·빈 초기 목록을 검사하는 진입점. 자동화된 UI 초기화 검사와 실제 사용자 클릭·화면 렌더링 검사를 분리.
- [`052f810`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/052f8104c876328ac7e20cbd70441585d8edee59) — Windows runner의 별도 단계에서 비대화형 WinForms 초기화 검사를 수행하고, 실패하면 후속 portable 빌드 단계로 진행하지 않도록 구성.

### 안전성·개방성
- GitHub Actions의 `permissions: contents: read` 유지. 자동 커밋·자동 태그·자동 릴리스 추가 없음.
- 커밋은 GitHub 연결의 `WhoSia` 계정으로 수행. 외부 기여자의 독립 저자 표기를 변경하지 않음.
- 기본 JSON에 사용자별 도메인·IP 설정을 하드코딩하지 않음. 테스트용 IPv4는 RFC 5737 문서 예제 대역을 사용.
- 시험은 관리자 권한이나 실제 SoftEther/학교 네트워크에 의존하지 않도록 분리.

### 검증 판정
- **COMMITTED:** 신규 회귀 테스트, GUI 초기화 스모크 테스트, 빌드 게이트, DPI 처리 코드.
- **LOCAL CHECK (LIMITED):** 제작 환경의 *이전 로컬 스냅샷*에서 Windows x64 PE 교차 컴파일은 성공했으나, 이 결과는 최신 GitHub HEAD에 대한 검증이 아니다.
- **UNVERIFIED:** 새 Actions 워크플로의 실제 PASS/FAIL, 출력 ZIP의 정확성, 사용자 Windows GUI DPI·입력·삭제 동작, 관리자 승인 및 Apply/Restore 복구.
- **NEXT:** 실행 URL 또는 run ID 확보 → Actions job/step 로그 조회 → 실패한 정확한 테스트만 수정 → 사용자 Windows에서 빈 설정·추가·선택 삭제·저장 재실행·해상도별 표시 확인 → 별도 승인 전까지 Preview Release 보류.

---

## 2026-10-14 13:12:12~13:13:36 KST — Windows Actions #10 최초 검증 확정 [CI PASS / FIELD UNVERIFIED]

- **검증 소스:** [Actions run #10](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/38510172616), `main`의 커밋 `052f8104c876328ac7e20cbd70441585d8edee59`. 사용자 대화의 'Actions 결과가 나왔다'는 관측과 독립적으로 GitHub Run API, Job API, 실제 로그, Artifact API를 대조했다.
- **Run:** ID `38510172616`, job ID `115676624546`, 결론 `success`, 작성·트리거 사용자 `WhoSia`. Workflow 단계: checkout PASS, Go 설치 PASS, `tests/test-core.ps1` PASS, WinForms 초기화 SmokeTest PASS, `go vet`·Windows x64 컴파일 PASS, Artifact upload PASS.
- **테스트 로그에 실제 포함된 성공 문구:** `PowerShell syntax PASS.`; `Empty defaults, domain/IP add, case normalization, persistence, remove and rejection PASS.`; `GUI controls initialization PASS (no interactive display or DPI test).`
- **빌드 파일:** `SelectiveVPNBypass_GUI.exe` (Windows x64 PE), EXE와 README를 묶은 `SelectiveVPNBypass_Portable_Windows_x64.zip`. ZIP 내부 목록을 별도 다운로드 후 직접 점검했다.
- **Windows portable ZIP SHA-256:** `9d3d8bb75e731a8611eb46c3c321ea37e404c8477bea74c9b8e06acdacf9fd84`. Actions Artifact 래퍼 ZIP의 별도 SHA-256: `4daf3b0a12445a03fc57cc3931cac8486c91db4f37f16f0aa6ff886a15716829` (아티팩트 ID `11868954106`).
- **코드 작성자 귀속:** Source 커밋의 `author`/`committer`가 `WhoSia`임을 별도 확인. Runner의 `github-actions[bot]`는 새 소스 커밋을 수행하지 않았다. Workflow는 `permissions: contents: read` 유지.
- **판정:** **CI PASS / PE+ZIP VERIFIED.** 단, UI의 실제 시각적 선명도(100~200% DPI), 마우스 클릭 후 삭제 선택 동작, SoftEther 네트워크 `apply`/`restore`, DNS 정책 충돌, 실제 공인 출구 검증은 CI에서 수행되지 않았다. 이 범위를 **FIELD UNVERIFIED**로 유지.
- **동기화 기준:** Run #10 이후 수정은 README와 DEVELOPMENT_LEDGER 문서 커밋이며, 빌드에 임베드된 `main.go`, `src/*`, `go.mod`의 내용은 동일하다. 따라서 정본 소스와 배포 PE 내용 불일치로 표현하지 않는다.
- **다음 결정:** CI 아티팩트를 내려받을 수 있게 공개하되 안정성 전체를 단정하는 'production certified' 문구는 사용하지 않음. 추후 실기 검증 증거를 획득하면 새로운 시각 항목을 **추가**하여 판정한다.

## 2026-10-14 13:29:20~13:30:17 KST — 공개 portable ZIP 패키징 확정 [CI PASS / DISTRIBUTION VERIFIED / FIELD UNVERIFIED]

- 변경 동기: 직전 패키지에서 MIT 라이선스가 실행용 ZIP 내부에 누락됨. MIT 규정의 라이선스 포함 요건을 공개 배포에서도 준수하기 위해 워크플로 수정.
- [커밋 `d522d55`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/d522d557b590d1e39fb1224fea06f44402ae30f4) — `.github/workflows/build-windows.yml`에 `LICENSE` 패키징 및 ZIP 내부의 EXE·README·LICENSE 존재 검사를 추가. 저장소 권한은 계속 `contents: read`로 유지.
- [Actions 실행 #38511636823](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/38511636823): 전체 job `success`. PowerShell 회귀 테스트, WinForms 초기화 스모크 테스트, Windows x64 Go 컴파일, artifact 업로드가 모두 성공.
- Actions ZIP artifact ID `11869854276`, artifact 래퍼 SHA-256 `945e381ddcd9ffe10da202ca30f788c740632c5ec1f1e57fc27285c578168392`. artifact는 생성 시점에 만료되지 않은 상태.
- 실제 다운로드 후 2중 압축 아카이브를 검사하여 실행용 `SelectiveVPNBypass_Portable_Windows_x64.zip`을 추출. **배포용 ZIP SHA-256:** `a566965739f12c57f39f9b5f5a5c22b3a76854fabc772a4ce297df28046b2c1a`.
- 실행용 ZIP 실제 파일 목록: `SelectiveVPNBypass_GUI.exe` (1,789,952 bytes), `README.md` (3,733 bytes), `LICENSE` (1,084 bytes). 모든 압축 항목 무결성 검사 통과, EXE Windows PE32+ x86-64 GUI 형식 확인.
- 공개 배포 프라이버시 검사: 과거 개인 도메인·학교망 주소가 실행 파일에 평문 상수로 내장되지 않은 것을 대상 문자열별로 확인. 이 검사는 유출 가능성의 전체 보증이 아니라 알려진 개인 설정값에 대한 검사다.
- **판정:** GitHub 기반 자동 빌드 및 다운로드 가능한 ZIP 완성. **Windows 실기 GUI 가독성, Add/Remove 실제 클릭, Apply/Restore 후 네트워크 통신·복구는 아직 실기 증거 미확보.** 따라서 '전체 기능 production proven'이라고 서술하지 않는다.
- **배포 방식:** GitHub Actions artifact에서 portable ZIP 내려받기, 또는 확인된 동일 바이트의 아티팩트를 제공. Github Actions[bot]가 커밋·태그·릴리스를 발행하도록 구성하지 않는다.

## 2026-10-14 13:37~13:39 KST — GUI 두 번째 입력·Apply/Restore 먹통 수정 및 버튼 이벤트 반복 검증 [OBSERVED / CI PASS / FIELD HOLD]

### 재현 증상 및 원인
- 사용자 Windows에서 예외 목록에 첫 도메인을 추가한 뒤 두 번째 도메인/IP 추가가 되지 않고, Apply 뒤 작업이 멈추며 프로그램 재시작 후 Restore가 한 번 작동했다가 또 멈추는 현상이 보고되었다.
- 기존 `src/Gui.ps1`의 타이머 콜백은 `GetNewClosure()`를 사용하고 종료 후 `$script:running = $false`를 기록했다. 해당 콜백의 스크립트 범위가 본체와 달라질 수 있어 **본체가 읽는 실행 잠금 플래그가 해제되지 않을 위험**이 있었다.
- 장애 원인은 이 스코프 분리 문제가 가장 유력하지만 사용자의 이전 프로세스 메모리 덤프가 없어 단일 원인으로 단정하지 않는다.
- 테스트 결함: 과거 GUI 스모크 테스트는 컨트롤이 존재하는지만 검사했으며, 한 번 작동한 이후에도 입력·삭제·복구 버튼을 누를 수 있는지 검증하지 않았다.

### 패치
- [`789e151`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/789e151b18bac75598eabe2429557d51770df4c7) — `src/Gui.ps1`에서 `GetNewClosure()` 제거. GUI 본체가 소유하는 단일 WinForms 타이머와 `$script:activeProcess`, `$script:activeLogPath`, `$script:activeAction`, `$script:running`으로 완료 여부를 추적하도록 변경. 완료·실패 시 자원 정리, 사용자 로그 표시, 목록·연결 상태 갱신. 오래 실행되는 작업 중에도 진행 시간을 표시.
- [`1cd09df`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/1cd09dfbd11e4c2de32d5f399242c598f7abfcaf) — GitHub Actions에 WinForms 반복 동작 테스트를 신규 게이트로 추가. 오프라인 모의 워커로 Apply/Restore를 실행해 실제 VPN·라우팅은 변경하지 않음.
- [`c927c0e`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/c927c0eb411b2c092dba8a318063faf4b62000c7) — 더 강한 UI 테스트: 실제 WinForms `Button.OnClick` 이벤트를 호출해 도메인·IPv4 4개 연속 추가, 선택된 항목만 삭제, Apply → Restore 3회 반복, 이후 도메인 재추가를 확인. 직접 `Run-Action`만 호출하는 종전 검사에서 벗어남.

### 자동화 검증 증거
- [Windows Actions 실행 #38512413831](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/38512413831), source HEAD `c927c0eb411b2c092dba8a318063faf4b62000c7`, job ID `115683676095`.
- 원본 로그: `PowerShell syntax PASS.`, `GUI controls initialization PASS (no interactive display or DPI test).`, `GUI button-click regression PASS: multi-add, selected remove, 3 simulated apply/restore pairs, post-restore add.`
- 회귀 테스트, GUI 초기화, 반복 버튼 이벤트 검사, Go Windows x64 컴파일, ZIP 아티팩트 업로드 **모두 PASS**.
- [GitHub artifact ID `11870930913`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/38512413831): ZIP 래퍼 SHA-256 `6bc3d91cc03e48ce6fff05d675b7bfd0115548e4d3796711a06ba8edb2898c7d`.
- 추출된 **실행용 ZIP SHA-256:** `a86703a0bac8257f237c9a9f24196fdcea6ee67043c1efa58f3ceb6292fc2ef6`. 내부 `SelectiveVPNBypass_GUI.exe`, `README.md`, `LICENSE` 존재 및 ZIP CRC 검사 PASS.
- Source 커밋 author/committer `WhoSia`. Actions 워크플로는 여전히 `contents: read`, 봇 커밋 없음.

### 한계·잔여 위험
- 자동 검사는 Windows runner에서 **인터랙션 이벤트 및 비동기 잠금 해제**를 검증했으나, 실제 사용자 PC의 화면·DPI 선명도, UAC 승인, SoftEther 연결, Wi-Fi DNS 및 NRPT 적용, 실제 경로와 응답, 롤백 완결성을 검증하지 못했다.
- 사용자 PC의 이전 EXE에 저장된 예외 JSON과 관리 상태는 자동 삭제하지 않는다. 새 버전은 ZIP을 별도 폴더에 풀어 테스트한 뒤 설정을 필요한 경우에만 수동 이전하도록 안내.
- 이후 첫 실기 테스트: 빈 목록 → 도메인 두 개 순차 추가 → 단일 항목 삭제 → VPN ON Apply → Restore → 다시 Add·Apply. GUI가 유지되는지와 원장에 남길 민감 정보 없는 오류 메시지 확인.
- **판정:** 반복 조작 잠금 수정과 Windows CI 검증 PASS. 실제 SoftEther 네트워크 적용은 **FIELD HOLD**.

## 2026-10-14 13:41:35~13:42:33 KST — GUI 중복 클릭·실패 경로 복구 및 최종 Windows 빌드 재검증 [CI PASS / FIELD UNVERIFIED]

- **관측 근거:** 사용자는 기존 EXE에서 도메인/IP 한 개만 추가 가능한 현상, Apply 후 먹통, 프로그램 재시작 및 Restore 후 재잠금을 보고. 이전에 추가한 반복 버튼 검사가 성공했지만, 워커가 실패하거나 작업 도중 추가 버튼을 클릭하는 상황에 대한 검증이 부족했다.
- [WhoSia 커밋 `2f290ec`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/2f290ec3f9ebd68b879f245d2171c4821edb7d7f): `src/Gui.ps1`에서 `Set-UiBusy`로 작업 중 Add/Remove/Apply/Restore/Status/DNS 버튼 비활성화, 비동기 작업 잠금해제 후 재활성화. 작업 도중 추가 시 텍스트를 무조건 지우지 않고 사용자가 입력한 내용을 보존. `Run-Action`이 작업 시작 여부를 Boolean으로 알려주도록 수정.
- 모의 워커에 실패 종료코드 `7` 경로를 추가하고, GUI가 실패를 `FAILED` 로그로 표시하며 작업 상태를 풀어 이후 새 도메인을 추가할 수 있는지 검사.
- Windows runner의 **실제 WinForms Button.OnClick 이벤트**를 사용해 다중 Add, 선택 Remove, Apply/Restore 3쌍 반복, 작업 중 추가 시도, 실패 후 재추가를 검사했다. 여기서 Apply/Restore는 **모의 워커**이므로 실제 VPN 경로 변경이 수행되지 않았다.
- [GitHub Actions 실행 `38512704727`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/38512704727), job `115684595541`: `success`; PowerShell 구문, 빈 목록, 도메인/IP 저장·삭제, GUI 초기화, 버튼 클릭·실패 복구, Go Windows x64 빌드, ZIP 업로드 전부 PASS.
- 원본 로그 근거: `GUI button-click regression PASS: multi-add, selected remove, 3 simulated apply/restore pairs, busy click, failed worker recovery, post-restore add.` (`2026-10-14 13:42:20 KST`)
- Actions 래퍼 artifact ID `11870107551`; 래퍼 SHA-256 `e8a237523ab7998fb1c422056f8ceaecbc156a2bbbbd5d588b53a27d279b8345`. 추출 후 Windows portable ZIP SHA-256: `c960f18fe5075d5730092ffed10e634060ff3a1880f50b7331a709633e067b59`.
- **배포물 직접 검증:** 내부 `SelectiveVPNBypass_GUI.exe` (PE32+ x64, 1,796,096 bytes), `README.md`, `LICENSE` 확인, ZIP CRC 검사 통과. ZIP은 사용자 환경 테스트를 요구하는 CI 검증 시제품이다.
- **귀속:** 코드 author/committer `WhoSia`; Actions에는 읽기 전용 권한만 유지하고 봇 커밋 생성하지 않음.
- **미해결:** 실제 SoftEther VPN 연결 중 `namu.wiki` 대상 DNS/NRPT/라우팅 적용 성공률, 관리자 UAC, DPI 표시 품질, Windows에서 실제로 클릭한 뒤 복구되는지 등은 현장 실행이 필요. 네트워크 변경 자체가 실패하면 이 패치는 오류를 명확히 보여줄 뿐 성공한 라우팅으로 만들지는 않는다.
- **다음 실기 회귀 조건:** 설정 JSON 백업 → 새 폴더에서 EXE 실행 → 도메인 2개 이상 추가 → 1개 삭제 → VPN 연결 후 Apply → Restore → 다시 Add/Apply → 각 단계 상태·경로·오류 확인. 문제가 나타나면 종료 전에 GUI 로그를 기록하되 공개 이슈에 실제 네트워크 주소를 올리지 말 것.

## 2026-10-14 (GitHub 커밋 시각 기준) — 키보드 중심 예외 관리 UX 추가 [COMMITTED / CI TESTING]

- 사용자 요구: Add 버튼을 마우스로 누르지 않고 입력창에서 Enter만으로 도메인/IP 추가. 함께 예외 목록에서 선택 후 Delete, 입력창 Escape 초기화, 작업 완료 후 입력창 포커스 복귀를 추가.
- [`0cba8e0`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/0cba8e0032d7079b062db0499a0048fed6e292ba): `src/Gui.ps1`에 입력창 `KeyDown` Enter → Add, 목록 Delete → Remove, 입력창 Escape → Clear 등록. 처리된 키 입력은 기본 알림음을 방지. 선택이 없으면 Remove 비활성화, 작업 도중 중복 조작 방지 및 텍스트 유지.
- CI 환경의 화면 없는 WinForms 컨트롤에 실제 키 입력 이벤트를 강제하는 테스트는 중단될 수 있음이 관측되어, 해당 비대화형 이벤트 테스트는 배포 게이트로 채택하지 않음. 키보드 조작은 실제 Windows 데스크톱에서 별도 확인이 필요.
- [`e118005`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/e11800533d1500b158bbc8ca6d9ba6ea76d6ceed): headless 검사 도중 잘못된 입력 대화상자가 runner를 가로막지 않도록 테스트 전용 실패 처리 강화.
- [`d037a06`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/d037a06cd4e44044773a92bb4719f0914486c020): 강제 키 이벤트 검사 제거. 실제 GUI의 단축키 동작은 유지.
- [`e64ea6f`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/e64ea6f7cd9a51855abc3de8a29b43666ea932c9): 폼 핸들 생성 전 `BeginInvoke`를 호출하지 않도록 포커스 복귀를 보호. 실제 GUI에서는 작업 종료 후 입력창 포커스 복귀 의도를 보존.
- CI 판정: [Actions run 38514015240](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/38514015240), 코드 커밋 `e64ea6f` — Windows PowerShell 구문/목록 회귀, WinForms 초기화, 반복 Add/Remove/모의 Apply/Restore, Windows EXE 빌드, ZIP 업로드 전부 PASS. 아티팩트 이름 `SelectiveVPNBypass-Portable-Windows-x64`, ID `11870069392`. 단축키의 실제 물리 키 입력과 DPI는 별도 실기 미검증.
- **잔여 실기 UX 검증:** 입력창에 타이핑한 뒤 Enter → 여러 도메인 추가, 목록 선택 Delete → 해당 항목만 삭제, 입력창 Escape → 비우기, 실제 모니터에서 포커스 및 키보드 접근성. 이 기능들은 배포 환경에서 직접 누르는 테스트가 아직 없음.
- WhoSia 계정으로만 소스 커밋 작성. CI `contents: read` 유지; GitHub Actions[bot] 커밋 없음.

## 2026-10-14 (시각: GitHub 커밋 참조) — 도메인별 VPN 안내 페이지 관측과 DNS/라우팅 읽기 전용 진단 [OBSERVED / COMMITTED / FIELD OPEN]

- 사용자 실기 보고: 일부 IPv4 직접 예외와 특정 학교 관련 도메인 예외는 정상 작동했지만, 별도 위키 사이트는 접속 시 **“VPN을 종료하신 뒤에 다시 시도하세요”**라는 서버 응답을 표시했다. 실제 사용자별 IP·도메인 목록은 이 공개 원장에 반복 수록하지 않는다.
- 사건을 GUI 실패와 구별: 브라우저가 사이트 응답을 수신한 사실만으로 Wi‑Fi/VPN 어느 인터페이스를 사용했는지 확정할 수 없다. 서버 VPN 판정, DNS 응답 선택, AAAA IPv6, 브라우저 DoH·연결 캐시, CDN 차이를 경쟁 가설로 남김.
- 실제 코드를 검토한 결과 Apply는 첫 번째 Wi-Fi DNS 서버의 A 레코드만 모아 `/32` 라우팅을 수행. 브라우저의 다른 DNS 응답이나 IPv6에 대해 포괄적인 도메인별 직접 연결을 보장하지 않는다.
- [커밋 `e2db5bc`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/e2db5bcb71f4d161991c36dc70e9e863690bb8f8): `src/Core.ps1`의 기존 DNS 기능을 읽기 전용 진단으로 확장. Wi-Fi DNS 각각의 A 응답과 Windows 시스템 A 응답 비교, AAAA 존재 여부 안내, 관리 상태에 기록된 /32 경로·시스템 경로, 가능한 경우 선택 경로 `Find-NetRoute` 출력. GUI의 선택 항목 → DNS 버튼을 사용하여 확인 가능.
- **안전:** 진단은 라우팅, NRPT, DNS 설정 또는 VPN 기본 경로를 수정하지 않음. IPv6 전체 차단, VPN 기본 경로 제거, CDN 대역 전체를 강제 우회하는 조치는 수행하지 않음.
- **가설별 구별:** Windows A가 Wi-Fi 조회 IP와 다르면 DNS 응답 불일치 가능성, AAAA 존재하면 IPv6 경로 가능성, /32 경로가 없거나 선택 라우트가 VPN이면 직접 경로 누락 가능성. 모두 일치하더라도 서버 자체의 IP 평판/세션 판정 가능성이 남음.
- **남은 실기 검증:** 해당 사이트를 선택하여 DNS 버튼 → 출력 중 실제 네트워크 주소는 비공개로 보존하고 경로의 인터페이스 명·경고 문구만 확인. VPN ON/OFF에서 동일 서버 주소·브라우저 상태를 통제한 비교가 필요.
- **배포 조건:** 이 커밋이 포함된 최신 Windows Actions 회귀 테스트와 Portable 빌드가 PASS인지 확인 후 링크 제공. 사용자별 개인정보는 커밋하지 않는다.

## 2026-10-14 15:04:45 KST — 소유 NRPT 규칙과의 자기 충돌 안전 복구 [COMMITTED / CI VALIDATION]

- **실제 증상:** 사용자가 Apply 시 `Existing DNS policy conflicts with namu.wiki` 오류를 보고했음. 읽기 전용 PowerShell 조회에서 `namu.wiki`와 `.namu.wiki`의 규칙 2개가 발견되었고, 두 규칙의 `Comment`가 프로그램 식별자인 `Selective-VPN-Bypass-owned`와 일치했음. 각 규칙은 2개의 Wi-Fi DNS 서버를 가리키고 있었음. Wi-Fi 연결 끊김 자체가 직접 오류라는 증거는 없음.
- **코드 원인:** 이전 `apply`는 기존 NRPT Namespace가 하나라도 있으면 규칙의 소유권·DNS 서버를 확인하지 않은 채 무조건 예외를 던짐. 저장된 상태 파일 밖에 남은 자사 규칙이 자기 충돌을 유발할 수 있음. 상태 파일 불일치의 최초 발생 이유는 관측되지 않아 미확정.
- [`d9b5c33`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/d9b5c3394c25703a609833bee1757779dc694ac3), [`0bb9e39`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/0bb9e390aa597aec3accb5b92952a61f6159f75f) — `Test-CompatibleOwnedNrpt` 및 Namespace 조회 헬퍼 도입. 기존 규칙이 단 하나이고, Comment 정확히 일치, 네임스페이스가 정확히 한 개이며 동일 문자열, DNS 서버들의 정규화된 집합이 일치할 경우에만 **기존 규칙을 재사용하고 관리 state 파일에 Name을 기록**. 기존 규칙 제거는 하지 않음. 충돌하는 외부 규칙, 변경된 DNS 서버, 중복 규칙은 안전하게 거부.
- [`8512f8c`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/8512f8cac9dc7379ca1f199651f2da15d117ef9b) — `tests/test-core.ps1`에 정상 자사 규칙·외부 소유권·DNS 서버 불일치·정확 일치하지 않는 Namespace·하나의 규칙이 복수 Namespace를 가진 경우에 대한 회귀 판정 추가. 실제 네트워크를 수정하지 않는 메모리 객체 검사.
- **주의:** 관리 태그는 강한 암호학적 신원 증거가 아니라 문자열 식별자임. 다른 앱 인스턴스가 같은 규칙을 관리하는 상황은 구별 불가. 새 동작은 동일 사용자 구성의 잔존 규칙 회복을 우선하되, **소유권 및 DNS가 다르면 자동 채택하지 않는다**.
- **검증 결과:** [Actions #38520125595](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/38520125595) Windows PowerShell NRPT 회귀 테스트 PASS, GUI 반복 동작 PASS, Windows x64 컴파일 PASS, ZIP artifact 업로드 PASS. 아티팩트 ID `11873860690`, 이름 `SelectiveVPNBypass-Portable-Windows-x64`. **검증 한계:** CI의 메모리 객체 판정이 Windows의 실제 `Add-DnsClientNrptRule`/Restore 동작까지 입증하지 않음. 실기에서 새 Portable을 받고 기존 설정을 보존한 상태로 Apply → Restore → Apply 반복해 검증할 필요가 있음. 사용자별 IP/DNS 값은 원장에 기록하지 않음.
- **기여 정책:** 소스 커밋은 `WhoSia` 명의, Actions는 컴파일 전용이며 봇 소스 커밋 없음.

## 2026-11-09 14:11 KST — 정적 코드 감사, 장애·보안·복구 위험 12건 식별 [REVIEWED / NOT PATCHED]

- 전수 범위: `main.go`, `src/Core.ps1`, `src/Gui.ps1`, `src/Worker.ps1`, `tests/test-core.ps1`, `.github/workflows/build-windows.yml`, README. 완결된 감사 보고서는 [AUDIT_2026-11-09.md](AUDIT_2026-11-09.md).
- 중대 3건: (1) OS 객체 생성 이후 상태 기록 전 크래시 시 orphan route/NRPT 위험, (2) 사용자 수정 가능한 PowerShell 파일 경로를 관리자 권한으로 재실행하는 신뢰 경계, (3) 단일 writer·transaction identity·concurrent apply/restore 보호 부재.
- 높은 우선순위 4건: route 프리픽스만 검사하는 충돌 사전검증, 부분 Restore 후 상태 불일치, 도메인-IP/CDN/IPv6 변동, 인터페이스 alias 하드코딩.
- 품질·설계 5건: `_v3.state.json`과 schema version=4 불일치, GUI/백엔드 결합, 실제 NRPT/라우트에 대한 fault injection 테스트 부족, CI 도구 SHA 미고정, 설정 저장 위치/진단 로그의 휴대성·프라이버시.
- MCP-Hub `hub_discover_reviewed_skills`로 Ponytail v5.3.3 고정 소스 메타데이터를 확인했지만, `hub_get_tool_status`는 `callable_in_public_gateway=false`, `installed_in_chatgpt=false`를 반환. 따라서 **Ponytail 자동 검수를 실행했다고 표기하지 않는다**. 정적 소스 검토와 코드 위치/재현 시나리오 분석을 수행.
- 이 감사의 GitHub 커밋은 문서 생성에 한정. **소스 로직·Actions·릴리스 변경 없음**. 실사용 성공 보고를 부정하지 않지만, 정식 안정판의 오류 복구 보장을 입증하지 못함.
- 종료 조건: 관리자 helper 무결성, 저널/복구 멱등성, 프로세스 동시성 통제, 소유권 검증, 격리 Windows VM의 crash/failure matrix, 실제 DNS/라우트 반복 검증.

## 2026-11-09 14:19~14:26 KST — Write-ahead IPv4 route intent + 단일 작성자 잠금 구현 [COMMITTED / TESTED-ON-CI]

### 목표와 정본
- 근거: [2026-11-09 공학적 코드 감사](AUDIT_2026-11-09.md)의 A-01(상태 기록 전 크래시), A-03(동시 실행), A-04(라우트 소유권), A-05(Restore 멱등성).
- 사용자별 예외 목록, 주소, VPN 서버 정보는 공개 기록에 넣지 않는다. 이전 JSON/NRPT 설정을 일괄 삭제하거나 자동 재작성하지 않는다.

### 소스 패치
- [`c925f6f`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/c925f6f9941d714285dc38d4a21c6d091664f93d): `Core.ps1`에 설정 경로 SHA-256 기반 Windows named mutex(현재 로그인 세션의 `Local\\` 범위)와 5초 경합 제한 도입. Add/Remove/Apply/Restore 작업이 동일 설정 경로에서 직렬화된다. 정밀 라우트 식별 함수는 prefix·gateway·interfaceIndex·RouteMetric(1)을 대조. 같은 IP 프리픽스지만 타 인터페이스/게이트웨이인 라우트는 사전 검증에서 차단.
- `version=5` state에 `pendingRoutes` 도입. `New-NetRoute` 호출 **전** 경로 의도를 JSON으로 기록하고, 성공 시 `routes`로 이동. `Restore-Own`은 구형 `routes`와 신규 `pendingRoutes`를 병합·중복 제거한 후, 정확히 일치하는 Windows 라우트만 삭제 시도한다. 구형 state의 `pendingRoutes` 부재는 허용.
- [`865e71a`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/865e71aaaac3bb2d02fe9155d127d1d68382733e): `Save-Json`을 고유 임시파일+Windows `File.Replace` 기반 상태 교체로 수정.
- [`fbdc6a5`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/fbdc6a576f7559869a3b5ca8cc3e3819f72a1a4f): Windows PowerShell 5.1에서 named Mutex 생성에 `[Threading.Mutex]::new(...)` 명시.
- **실패 재현·수정:** [Actions `42566762273`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/42566762273) 초기 회귀 테스트에서 `File.Replace(..., $null)`가 `The path is not of a legal form.`으로 실패. [`de35ed1`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/de35ed1c5ab9d033fb22747b7443b9de7ec99e45)에서 백업 경로를 항상 명시하도록 수정. **실패한 빌드는 배포 대상으로 간주하지 않음.**
- [`0835b02`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/0835b02fdc819a46c7061b2ef8c3fda06bf1f69d): README에 동시성 범위·복구 한계 명시, 로컬 빌드 ZIP에 LICENSE 포함.

### 회귀 검증
- [`4d0acab`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/4d0acabf797b036c74c17fa6641f648096cd7515): PowerShell 테스트에 pending-only 상태 복구 대상 인식, 중복 제거, 구형 상태 호환, exact tuple 비교, **별도 프로세스 잠금 경합** 시나리오 추가.
- [Actions `42566960193`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/42566960193): Windows PowerShell 구문 PASS, NRPT 소유권 회귀 PASS, route journal/legacy/tuple PASS, cross-process mutex PASS, GUI 초기화 및 반복 버튼 테스트 PASS, Windows x64 Go 빌드 PASS, ZIP 업로드 PASS. 배포 ZIP SHA-256 `2a67bd5dff3098662fe9a71661faa5d54b44c4c6dd31558c7f8a72aeeeda2390`. 해당 빌드의 source SHA는 `de35ed1c5ab9d033fb22747b7443b9de7ec99e45`.
- [`9fa6dd9`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/9fa6dd990d20bdc5cbe3d19fa8b4b121c79ca29a): 동일한 prefix이지만 다른 gateway의 모의 Windows route를 함께 두고, `Restore-Own`이 pending 소유 경로 한 개만 제거하고 타사 경로는 보존하는 테스트 신규 추가. [Actions **42567252728**](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/42567252728) 결과: **PASS**. 원본 job 로그에 `Mocked Restore PASS: pending route removed, same-prefix foreign route retained.` 기록. 네트워크 실기 아닌 모의 객체 기반 검사임.

- **최종 Windows CI:** 실행 [`42567252728`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/42567252728), source SHA `9fa6dd990d20bdc5cbe3d19fa8b4b121c79ca29a`. PowerShell syntax, NRPT ownership predicate, pending/legacy journal, cross-process Mutex, mocked Restore, GUI 초기화·반복 버튼, Go Windows x64 빌드, ZIP 업로드 모두 PASS. `SelectiveVPNBypass-Portable-Windows-x64` artifact ID `13651902180`. ZIP SHA-256: `6fa92d7d4bc6b437b12cd34d08357992c0940ee19c0c8aa99d9f2b21c914c82b` (Actions 내부 ZIP 해시). 배포 가능하나 실제 SoftEther 경로 변경·크래시 주입·UAC는 여전히 미검증.

### 보장 범위와 남은 차단점
- 이번 write-ahead는 **IPv4 route에 한정**. NRPT의 Windows-assigned ID를 생성 후 기록하기 전 종료될 경우 orphan NRPT가 남는 문제는 아직 해결되지 않았음.
- Mutex는 **같은 configuration directory + 같은 Windows session** 범위에 대한 단일 작성자 보장. 별도의 portable 폴더, 다른 사용자 세션, 상승/비상승 토큰 ACL, 외부 프로그램과의 경쟁 전부를 방지하지 못한다.
- CI는 mock objects와 테스트 프로세스를 활용했으나 실제 VPN 연결, 강제 프로세스 종료, OS 라우팅 스택의 full restore, 관리자 UAC 및 네트워크 손실은 증명하지 못함. 따라서 정식 안정판 인증으로 승격하지 않는다.
- 다음 주요 작업: NRPT를 포함한 crash-reconciled journal, 인스턴스별 소유권 ID, 승격 관리자 helper 무결성, 격리 Windows VM fault-injection.

## 2026-11-09 — NRPT Intent Journal + Embedded Privileged Worker + Isolated Windows Restore [CI PASS / LIVE ISOLATED PASS / FIELD HOLD]

### 목표·소스 기준
- 전 차수 감사 [AUDIT_2026-11-09.md](AUDIT_2026-11-09.md)의 A-01/A-02/A-10에 대응.
- 테스트 대상은 오직 사용자가 승인한 GitHub 저장소 및 GitHub가 제공하는 일회성 Windows runner. 실제 사용자 네트워크/도메인/설정 파일은 읽거나 수정하지 않음.

### 1. NRPT 크래시 복구 저널
- [`182c21f`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/182c21fd0a48014b76e7d2d6bb9f7ce6ccf39628): state schema v6에 `pendingRules` (namespace, DNS 서버 집합) 추가. `Add-DnsClientNrptRule` **전** intent 저장; 성공 시 ID가 있는 `rules`로 이동. Restore는 이름이 기록된 규칙을 먼저 제거하고 미완료 NRPT를 namespace+소유 태그+DNS 서버 정확 일치·단 하나의 규칙인 경우에만 정리.
- [`950cdf0`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/950cdf0fb78aa473432e4332a7f2781950096f70): 실제 네트워크를 변경하지 않는 mock crash/collision 테스트. 생성 후 journal update 미완료 상태에 놓인 정확한 자사 규칙을 제거하고 타사 namespace는 유지, 같은 namespace의 타사 정책은 거부하고 journal을 보존.
- 소유 태그 `Selective-VPN-Bypass-owned`는 여전히 일반 문자열임. 같은 태그의 독립 인스턴스는 암호학적 소유권으로 구별하지 못함. 이전 v3/v4/v5 상태의 복구는 제거하지 않고 기존 `rules`/`routes` 경로로 취급.

### 2. 관리자 실행 신뢰 경계 강화
- [`3f84741`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/3f84741fcc798107f95164a96ee1fa4431d6b0d9): `embedded_worker.go` 생성. 관리자 Go helper는 `go:embed`로 EXE 내부에 봉인된 `Core.ps1` 바이트를 읽고 PowerShell stdin + 짧은 `-EncodedCommand` 부트스트랩으로 실행. **승격 실행 시 사용자 수정 가능한 `runtime-v4/Core.ps1` 또는 `Worker.ps1` 파일을 로드하지 않음**.
- [`63eb1cf`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/63eb1cff36656e110fb4c91f4c540bdd86691691), [`3f38922`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/3f38922c48164c9c6a54abbde567a6b5090bc72a): `main.go`에서 `--worker` 진입점을 분리하고 GUI의 Apply/Restore가 원본 EXE를 UAC `runas`로 실행하도록 변경. Go helper는 `apply/restore`만 허용, 경로가 EXE 디렉터리와 다르면 거부, 로그 파일명 형식을 검증. 일반 편집/진단은 기존 비승격 워커 사용.
- [`80f6926`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/80f692609ed039c4a6bd98fbb6966588f390ccc6), [`4ca4319`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/4ca43191e2832f151ce87d2facaffe1ccce93a11): 메모리 부트스트랩 함수 분리, 인자 우회·따옴표 이스케이프·PowerShell 5.1 stdin 실행에 대한 Go 테스트.
- [`c03d844`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/c03d8441d5226e238d3f827050eb3c5cb382f7ff): Windows 빌드 전에 `go test ./... -v` 게이트 추가.
- **Residual:** 코드 서명, 전체 설치 ACL/소유권 모델, 표준 사용자→별도 관리자 계정의 UAC 실기 경로, helper 로그 파일 출력 경계, config JSON 권한/신뢰성은 정식 인증 전 추가 검증 필요.

### 3. Windows ephemeral runner 실제 OS 객체·프로세스 종료 재현
- [`6847b10`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/6847b1027a76d08ceb5db82ea52f8d4ce2dde826): `tests/test-live-recovery.ps1` 작성. GitHub-hosted `GITHUB_ACTIONS` 가드와 관리자 권한 확인을 통과해야만 실행. 문서용 네트워크 TEST-NET-2의 단일 /32와 `.invalid` 랜덤 네임스페이스만 사용. 생성 전 충돌 사전 검사, 별도 자식 PowerShell 프로세스에서 NRPT+route 생성 후 종료(완료 ID/경로 기록 없음), 부모가 v6 pending journal 기반 `Restore-Own` 실행, OS 객체와 상태 파일 소멸 확인. finally에서 해당 테스트 객체만 정리.
- [`af813ad`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/af813adf90c1b0d5e843005d8beee6992a2d79cc): 주 빌드와 분리한 `Isolated Windows network recovery integration` 워크플로. 읽기 전용 저장소 권한.
- **실패→수정:** [실패 run `42571483738`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/42571483738)에서 테스트 변수 `$domain`이 Core dot-source 과정의 `$Domain` 매개변수에 덮여 자식 호출 인자가 비어 실패. 네트워크 객체 생성 전 실패. [`382a2ec`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/382a2ec994579a44af2af94007aa90e593ab682e)에서 `$testNamespace`로 명명 분리.
- [**Windows live run `42571566919` PASS**](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/42571566919), job `129009888300` 원본 로그: `LIVE isolated Windows NRPT+route crash recovery PASS: orphaned OS objects reconciled after child exit.` (2026-11-09 06:12:00 UTC). 실제 Windows cmdlet로 생성한 DNS 규칙과 IPv4 /32 라우트를 journal만으로 삭제했으며, 삭제 후 두 객체와 state 파일 부재를 확인함.
- **주의:** 정상적인 자식 프로세스 종료 후 저널 기록 누락을 재현한 fault test다. `TerminateProcess` 임의 지점 강제 중단/전원 상실/사용자 PC 실제 SoftEther 네트워크 장애를 완전히 재현하지는 않는다.

### 배포/테스트
- [**Windows Portable CI `42571566855` PASS**](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/42571566855), source `382a2ec994579a44af2af94007aa90e593ab682e`, artifact `SelectiveVPNBypass-Portable-Windows-x64` ID `13652949670`. 원본 job 로그에 NRPT mock 복구·충돌 거부, Go `TestWorkerArgumentBoundary`, `TestPowerShellSingleQuoteEscaping`, `TestEmbeddedPowerShellBootstrapList` 및 GUI 반복 PASS 기록. 내부 Portable ZIP SHA-256 `38e854bfd6485147543ea87aa28985f730f8de3d7cba0ae8ef4823199430ad36`.
- Actions/워크플로에서 소스 커밋·태그·GitHub Releases 자동 생성 없음. 모든 저장소 변경은 `WhoSia` 명의; 배포 파일은 Actions에서 다운로드하고 샌드박스 복사본 제공하지 않음.

### 남은 조건
- 실제 SoftEther VPN 경로를 가진 일반 Windows 사용자 PC의 UAC 승인·Apply/Restore 통합 테스트는 별도.
- 실행 파일 코드 서명/배포 무결성, 저널의 완전한 소유권 증명, 실패 주입 범위 확장, 동일 도메인의 타 앱 정책 충돌, 다른 Windows 세션/portable config 디렉터리 간 경합은 여전히 보증 밖.
- 테스트 결과를 정식 운영 제품의 '완전 복구' 보증으로 과장하지 않는다.

## 열린 검증 항목

| 항목 | 기준 | 현재 판정 |
| --- | --- | --- |
| GitHub Actions Windows Go 빌드 | run conclusion success + build step 성공 | **미확인** |
| Portable ZIP 아티팩트 | 지정 이름의 ZIP 제공, 압축 구조 및 실행기 포함 | **미확인** |
| 빈 초기 예외 목록 | 새 폴더 최초 실행 시 0개, 이전 Downloads 설정 미자동 탐색 | **코드 반영·실기 미검증** |
| 입력 검증 | `.kr`, `.wiki`, `.com`, 유효 IPv4, 거부 케이스 | **코드 반영·실기 미검증** |
| 선택 삭제 | 선택된 항목만 제거하고 JSON에 저장 및 화면 갱신 | **실기 미검증** |
| DPI | 100%, 125%, 150%, 200% 크기·텍스트 선명도·오버플로 없음 | **실기 미검증** |
| 상태·DNS | SoftEther/Wi-Fi 연결과 Wi-Fi DNS 결과 정확성 | **실기 미검증** |
| Apply | 목표 경로·NRPT·소유권을 검증하고 실패 시 원상 복구 | **실기 미검증** |
| Restore | 관리하는 경로만 제거하고 타 클라이언트 경로 유지 | **실기 미검증** |
| 첫 Preview Release | 위 검증 및 리스크 공지 후 WhoSia가 수동 배포 | **보류** |

## 2026-11-09 15:19:07 KST — 세 가지 감사 과제 재검증 및 네트워크 복구 테스트 실행 트리거 보강 [COMMITTED / CI PASS]

- **기존 구현 재감사:** 저장소 최신 `Core.ps1`은 `pendingRules` 및 `pendingRoutes`를 기록하고, 미완료 NRPT 규칙을 네임스페이스·DNS 서버·소유 표시의 유일한 정확 일치 조건에서만 복구하도록 구현되어 있음. 현재 상태 파일의 `version=6`을 확인. 이름이 부여된 기존 규칙 기록(`rules`)과 생성 중 상태(`pendingRules`)를 별도로 취급함.
- **권한 경계 확인:** `embedded_worker.go`는 관리자 권한으로 실행하는 `apply`·`restore`를 Go 실행 파일의 내장 `Core.ps1` 소스에서 구성해 PowerShell 표준 입력으로 전달함. `runtime-v4/*.ps1`를 관리자 권한 실행 경로로 읽지 않도록 한 점은 개선. 하지만 EXE가 코드 서명되지 않은 상태이고, 사용자가 쓸 수 있는 배포 폴더의 실행 파일 교체와 로컬 공격 전반의 방어는 **미입증**.
- **격리 통합 테스트 확인:** [Actions `42571566919`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/42571566919)에서 GitHub-hosted Windows runner의 테스트용 예약 도메인·IPv4 경로를 실제 생성한 다음, 완료 ID가 기록되지 않은 저널을 통한 Restore 검증이 PASS. 이는 **자식 프로세스의 정상 종료로 미완료 저널 상태를 재현**하는 것이며 강제 프로세스 종료·사용자 SoftEther·UAC를 입증하지 않음.
- **새로 발견한 CI 누락:** 기존 `.github/workflows/live-recovery.yml`은 테스트 파일/워크플로 수정 시에만 실행되므로, 복구 본체인 `src/Core.ps1`을 수정해도 이 안전성 검사가 자동 트리거되지 않았음.
- **패치:** [`8d9db44`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/8d9db44345b3fb6f4484cb1f17fe51ea425a2fa9)에서 live recovery 워크플로 `push.paths`에 `src/Core.ps1`, `tests/test-core.ps1`을 추가. 실패 시 다른 애플리케이션의 임의 정책을 자동 변경하지 않도록 기존 예약 테스트 객체 범위와 정밀 정리 원칙은 유지.
- **검증:** [Actions `42572216124`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/42572216124)에서 새 변경으로 자동 트리거된 `Ephemeral Windows NRPT and route fault-injection acceptance` 단계 **success**, 전체 job **success**. 위 코드 수정 없이 CI 게이트의 실행 조건만 강화했음.
- **미해결:** 실제 OS 강제 종료 타이밍 전수 검증, 동시 다른 portable 구성 폴더의 동일 NRPT 소유권, 관리자 helper 실행 파일 교체 내성, 포괄적인 rollback 재시도 안전성, SoftEther 실기 반복 검증. 제품의 안정성 인증/릴리스 승격으로 오해하지 말 것.
- **커밋 작성 정책:** WhoSia 명의 직접 변경, Actions 봇 소스 커밋 없음.

## 2026-11-22 01:40:40 KST — 사용자 부담·보안·복구·설치 경계 역공학 재감사 [COMMITTED / CI PASS]

- **요청 범위:** Selective-VPN-Bypass의 초창기 CLI → GUI → Portable 경로와 현재 main 코드를 전체 재검토. Windows 11/SoftEther와 Tailscale 공존, 일부 도메인·IPv4 예외, Windows 네트워크 품질 변동, JSON 데이터 보존, 키보드 UX 및 GitHub Actions 다운로드 운영을 원래의 제품 제약으로 유지. 학교나 관리 네트워크에 대한 접근제한 회피는 개발 범위에서 제외.
- **정본 보고서:** [AUDIT_2026-11-22.md](AUDIT_2026-11-22.md)에 위험·사용자 부담·실패 행렬·증거 수준·요구사항 차이를 기록. 기존 [AUDIT_2026-11-09.md](AUDIT_2026-11-09.md)는 역사적 문서로 보존.
- **새 판단:** 실제 Windows 라우팅·NRPT 상태 / EXE 폴더의 원하는 구성·저널 / AppData 실행 복사본 / TEMP 작업 로그가 독립적으로 존재한다. 이동·설치 위치 변경·비정상 종료·DNS/게이트웨이 변동에서 이들 상태의 불일치를 사용자가 스스로 해결해야 하는 과도한 부담이 발생할 수 있음.
- **검증된 UX 결함 1:** GUI `Update-Status`가 `Test-Path $state`를 `Applied: True/False`로 표시하여, 저널 존재와 네트워크의 실제 적용 성공을 혼동하게 만듦. [`9edbfcf`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/9edbfcf616253d407bbaebacc355f9159620885d)에서 `Journal: present (unverified)/absent`로 의미를 정확하게 교정하고 주의 문구를 추가.
- **검증된 UX 결함 2:** Add 클릭 후 worker가 단지 시작됐다는 이유로 텍스트를 즉시 삭제함. 같은 소스 커밋에서 `pendingAddText`를 사용해 worker가 종료 코드 0으로 완료되었을 때만 입력창을 비우도록 수정. 오류·시작 실패 시 입력 유지.
- **실패 재현 테스트 강화:** [`99a314f`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/99a314f064332a1779973b35bf8fd80f040eebc7)에서 실제 Add worker에 존재하지 않는 backend를 전달해 종료 코드 오류를 유도; `FAILED: add`, 사용자 입력 `retry.example` 유지, 비정상 항목 미저장을 검증.
- **최신 빌드 근거:** [Windows Actions `44925697625`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/44925697625), `99a314f` 소스: PowerShell syntax, NRPT ownership, pending route, mutex, 모의 Restore, NRPT collision, GUI 실패 재현·복원, Go helper tests, x64 compile, portable upload 모두 PASS. Artifact `SelectiveVPNBypass-Portable-Windows-x64`, ID `14715725518`. Actions 패키지 안쪽 ZIP SHA-256 `13d10f4ca31f50187d908729b12562143962f682ed8d81c3f35e0dc9a4401508`.
- **사용자 문서:** [`f71c6f4`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/f71c6f4615883e3576503c11ccceacef946d4b88) README에 저널과 실제 적용의 구분, 오류 후 입력 보존, 폴더 이동 시 주의, 최신 Actions 및 전체 감사 링크 추가.
- **미해결 핵심:** ① 다른 portable 폴더/Windows 세션 간 경합 ② 불명확한 관리 NRPT 소유권 ③ 사용자 수정 가능한 저장 위치와 관리자 Helper 신뢰 경계 ④ 작업 타임아웃 부재 ⑤ 네트워크 변경 이후 상태·복구 UI 부재 ⑥ 실제 DPI/UAC/키보드/SoftEther 경로의 자동 검증 부재. 소스 감사만으로 보안 인증을 주장하지 않음.
- **제약:** 이번 변경은 GUI·테스트·문서에 한정. Windows 라우트 또는 DNS 규칙을 변경하는 로직 자체는 수정하지 않음. 개인 네트워크의 실시간 설정, 프라이버시 민감 정보는 공개 기록에 저장하지 않음. GitHub Actions 봇 커밋 없음.

## 2026-11-22 (GitHub 커밋·Actions 시각 기준) — Recovery Inspector v1, 보수적 복구 진단 [COMMITTED / CI PASS]

- **요청·근거:** [2026-11-22 제품·실패모드 감사](AUDIT_2026-11-22.md)의 R-01/R-04/R-11/R-12/R-13. 상태 JSON 파일이 존재하는 것만으로 Apply 성공을 주장하지 않으며, 사용자가 Windows NRPT·라우트 설정을 직접 삭제하기 전에 읽기 전용 점검 근거를 제공.
- **구현:** [`219579f`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/219579fd3741c61e3c2553a544a6f67f78f1bda0) — `src/Core.ps1`에 비관리자 `inspect` 액션과 `Inspect-JournalSnapshot` 함수 도입. 저널과 Windows NRPT/IPv4 라우트 snapshot을 대조하여 `NO_JOURNAL`, `MATCHED_SNAPSHOT`, `INCOMPLETE`, `MISMATCH`, `CONFLICT`, `UNKNOWN` 구분. 출력은 개인정보를 줄이기 위해 정책 이름/IP 대신 개수·원인 문구 중심. 오류 시에도 읽기 전용을 유지.
- [`8af8994`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/8af8994e749f20828af21fe52c5cc8f1b3ebe0dc) — 일반 권한의 `src/Worker.ps1`에 `inspect` 전달 허용, 관리자 Helper는 기존처럼 Apply/Restore만 허용.
- [`50edb79`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/50edb790a83d726e72fb8c69ef0e4f925764bb84) — GUI에 `Inspect` 버튼 추가·작업 중 비활성화. 실제 네트워크 설정을 변경하는 호출 없음.
- [`c581f42`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/c581f428a8abb42575477f4a93c3403cbdd16bc1) — 분류 매트릭스 회귀 테스트 추가.
- **실패 관측:** [Actions `44929343414`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/44929343414)의 GUI 모의 Apply 단계가 실패했음. inspector의 분류 테스트는 PASS. 원본 실패 로그에 대한 출력 강화 [`d1c3ce5`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/d1c3ce5c5a1b9ccb757af243f97c2a2e1462d05a) 후 재실행 [`44929468956`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/44929468956)은 전체 PASS. 반복성/환경 변동 가능성이 있으므로 이전 실패를 삭제하거나 재현성을 검증했다고 주장하지 않음.
- [`f273802`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/f273802fb222ae01a07613257fdf266f44d1afa6) — **빈 저널도 정상으로 오판하지 않게 INCOMPLETE 판정**. [`2b86a79`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/2b86a79f1ae134fcda54dd222ec42c69dacb0c3f) — 해당 경계 테스트 보강.
- [`45260b5`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/45260b55838613e163e2d709eb250ba171324a77) — 기존 Status 출력의 `Applied state`를 저널 존재 여부로 명확하게 교정.
- [`2d86d00`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/2d86d00f451cfc9557c9bd7057581f5306f64cbb) — 실제 `inspect` 명령을 호출해 저널이 없을 때 `NO_JOURNAL` 반환·상태 파일 미생성 테스트 보강.
- **최종 CI:** [Windows Portable Actions `44929618071`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/44929618071) 전체 PASS. `Recovery Inspector PASS: matched, no journal, empty journal, pending, missing, conflict, invalid schema`, `Read-only recovery inspection command PASS`, GUI 반복 작업, Go 테스트, Windows x64 빌드·ZIP artifact 업로드 확인. artifact ID `14717017296`, 이름 `SelectiveVPNBypass-Portable-Windows-x64`, 내부 ZIP SHA-256 `3f5c0e3850937fbb62fb9a43b2e9ce7fb1c20443198daa1526cc637a4102a784`.
- **격리 통합 CI:** [Actions `44929618046`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/44929618046) 성공. 이 테스트는 예약용 객체를 사용한 Windows 라우트·NRPT 복구로, 이번 변경에서 라우팅 Apply/Restore 본체는 수정하지 않았음.
- **한계/후속:** 완료 NRPT는 과거 저널에 Rule Name만 저장되어 있어 네임스페이스/DNS 서버의 완전 동일성까지 검증할 수 없음. `MATCHED_SNAPSHOT`은 단순 관측 일치이지 실제 접속·도메인 분리·안전 인증이 아님. 상태가 없을 때 다른 폴더의 정책 존재 여부를 결론낼 수 없으며, UAC·실제 화면 키 입력·오프라인 장시간 대기·다중 Portable 폴더 간 소유권은 추후 검증 필요.
- WhoSia 명의 커밋만 작성하고, GitHub Actions[bot]의 소스 커밋 없음. 배포 아티팩트는 Actions 직접 다운로드 방식 유지.

## 2026-11-22 — 손상 설정·귀속 불명 NRPT 정책·장시간 작업 UX 개선 [COMMITTED / CI PASS]

- **이번 개발 목표:** 지난 감사에서 남긴 ① 설정 파일 손상 시 데이터 보존 및 안전 진단 ② 다른 Portable 폴더와의 잠재적 NRPT 소유권 충돌 탐지 ③ 장시간 작업 중 사용자 혼란 완화. 기존 DNS/라우팅 정책을 적용하거나 삭제하는 본체는 변경하지 않았다.
- [`37963b7`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/37963b712e63e9fad34a049aad3fdad34642bb3c): `Core.ps1`에 `Get-ConfigHealth`(ABSENT/OK/INVALID) 및 `Get-UnattributedOwnedNrpt` 도입. Inspect 실행 시 손상 JSON은 `CONFIG_INVALID`, 현재 저널에 귀속되지 않는 owner-tagged NRPT 정책은 중대한 저널 오류가 없을 때 `UNATTRIBUTED_POLICIES`로 표시. 후자는 **타 설치본이라는 증명이 아니며**, 생성자 불명 또는 잔존 정책일 수 있음을 경고. 자동 채택·삭제 금지.
- [`4357f8c`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/4357f8cadb9e41c142dffb5336ec2a0d03ff21ab): 고의로 손상한 JSON 바이트의 검사 전후 동일성, 정상 파일 인식, 관리 저널로 귀속되지 않는 NRPT 소유 태그와 실제로 알려진 Rule ID의 구분을 PowerShell 회귀 테스트에 추가.
- [`86a33ce`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/86a33ce39c30eb2dce8390930c0a3553f46d12ed): GUI 실행 시간이 30초·120초 이상이면 조작 중단 및 후속 Inspect 경로를 설명. Apply/Restore 강제 종료로 중간 상태를 악화시키지 않기 위해 자동 타임아웃/종료는 추가하지 않음. GUI 모의 작업 테스트에 경계 문구 검사 포함.
- [`5954177`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/5954177b228bee97b84bc865790d443e2bcf700b): WinForms가 손상된 예외 JSON을 빈 목록처럼 보이지 않도록 `Saved list: INVALID` 표시 및 Add/Remove 임시 비활성화, 원본 보존. 복구 후 정상 동작으로 돌아오는 회귀 테스트 추가.
- **검증:** [Windows Portable CI `44930698872`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/44930698872) 전체 PASS. Windows PowerShell 회귀·GUI 초기화·반복 조작·Go 단위 테스트·Windows x64 컴파일·ZIP 업로드 성공. Artifact `SelectiveVPNBypass-Portable-Windows-x64`, ID `14717426921`, 내부 ZIP SHA-256 `81c0c66fd3fc2f10d11167af9de7a2faa723a216ea69590d94a3416d521a6e73`. 격리 실기 [`44930567872`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/44930567872) PASS, 테스트용 격리 네트워크의 기존 Restore 범위이며 이번 GUI 상태 안내의 현장 검증은 아님.
- **불충분한 증거:** 여러 Portable 폴더 간 '소유자 식별'은 실제로 해결되지 않음(서명된 설치 ID 부재). 단지 현재 저널이 설명하지 못하는 owner-tagged NRPT의 존재를 경고. 실제 Windows 다중 인스턴스·사용자 전환·UAC·장시간 DNS 조회 장애는 미검증. `Get-ConfigHealth`는 JSON 구조·대상 항목 형식만 검사하며 저장/복구 전체 의미의 강한 무결성 검증이 아님.
- **다음 개발 판단:** OS 전역 설치 인스턴스 정체성/소유권 및 별도 Portable 폴더 간 교차 확인, 초기/장기 작업의 단계별 진행 이벤트, 보존용 복구 스냅샷과 명시적 내보내기/가져오기 UI(적용 상태 파일은 무단 이관 금지). 안정판 판정은 계속 보류.
- 기존 `main` 변경; Author/Committer WhoSia, Actions 봇 소스 커밋 금지 지속.

## 2026-11-22 — NRPT v7 작업별 소유권 및 레거시 보존 감사 [COMMITTED / CI PASS]

- **시작 상태:** `Core.ps1`이 NRPT 규칙 Comment로 `Selective-VPN-Bypass-owned`를 공통 사용하여 서로 다른 Portable 폴더가 생성한 규칙을 정확하게 구별할 수 없었음. 이름·DNS 서버만 같은 기존 규칙을 신규 Apply가 채택할 수 있었음. Windows IPv4 Route 자체에는 애플리케이션 소유권 필드가 없어 별도 취급한다.
- **소스 변경:** [`a4accd8`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/a4accd8bf9dade4baf47529e1c11d9f6da40afe9)에서 `Get-JournalOwnerComment` 도입. 신규 Apply는 `version=7`, `ownerId=GUID`를 기록하고 NRPT Comment를 `Selective-VPN-Bypass-owned:<GUID>`로 설정. Restore와 Inspector의 NRPT 소유권 대조에 예상 Comment를 전달. `Get-UnattributedOwnedNrpt`는 신규·레거시 소유권 표시를 모두 감지하지만 근거 없는 소유권 확정은 하지 않음.
- [`1823c5b`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/1823c5b7e3dc3a048b71b1f9b9b31e251e2833a2)에서 신규 Apply의 레거시 orphan 자동 채택 경로 제거. 출처 불명 동일 네임스페이스 NRPT가 있으면 중단하며 삭제하지 않음. 구형 v6 저널의 Restore 경로는 그대로 유지.
- **모의 회귀:** [`1ded714`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/1ded714558edb32f2b83d3750940a43aeea035e9)에서 같은 namespace/DNS의 두 GUID를 만들고 다른 인스턴스 정책 복구 거부·현재 저널 보존·정확 일치 규칙 복구·잘못된 GUID 거부·레거시 동작 유지 테스트 추가.
- **Windows 실제 NRPT 통합:** [`d3b0891`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/d3b089124f788217ae94f8ea24be5267d0a4ab1e)에서 격리 GitHub-hosted Windows runner 예약 `.invalid` 네임스페이스에 신규 v7 Comment 정책을 실제 생성. 이종 owner GUID의 규칙은 Restore가 삭제하지 않고 저널을 유지하며, 동일 GUID의 규칙은 복구. 예외 정리도 예약 네임스페이스+앱 태그 범위로 한정.
- **추가 fail-closed 보강:** [`c9a1c7b`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/c9a1c7bdff7ee39579ff2cacd3cf810d0426faad)에서 **v7 저널의 ownerId 누락을 구형 Comment로 강등시키지 않도록 예외 처리**. [`f67c9f6`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/f67c9f68990ebb40060b8305d8f9ef4006c1cff7)에서 잘못된/누락된 식별자 거부와 v6 호환 회귀 테스트.
- **검증 근거:** [Windows Build `44933145046`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/44933145046) 전체 PASS. PowerShell 회귀 로그 `Per-operation ownership PASS: two-instance conflict, matching recovery, invalid GUID, legacy behavior.`, WinForms 반복 회귀 및 Windows x64 컴파일·아티팩트 업로드 PASS. Artifact `SelectiveVPNBypass-Portable-Windows-x64`, ID `14718402949`. ZIP SHA-256 `be94111153e46774b484ef1e080d5d0d95c223ff4c6fed3e82926069ca5d653f`. [격리 Windows 복구 `44933145024`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/44933145024) 전체 PASS.
- **신뢰 보장 한계:** GUID/NRPT Comment는 같은 이름을 우연히 공유하는 문제를 줄이지만 암호학적 신원 확인이 아니며 관리자 권한 앱은 이를 모방할 수 있음. IPv4 route의 생성 주체와 각 폴더를 연결하는 강한 검증이 아직 없고, 동일 tuple 라우트 소유권·복수 프로세스/서로 다른 세션·전원 종료는 미해결. 여러 폴더에서 동일 호스트 정책 관리 사용은 계속 지양.
- **사용자 마이그레이션:** 신규 Apply가 레거시 orphan 규칙을 자동 채택하지 않기 때문에 기존 복구 저널 없이 규칙만 남은 환경에서는 수동 진단이 필요할 수 있음. 기존 설정·저널을 보존하고 Inspect를 우선 실행해야 함. 무단 삭제·자동 상태 파일 이동 없음.
- **GitHub 운영:** `main`에 WhoSia 직접 커밋, GitHub Actions[bot] 소스 기여 없음. ZIP/EXE는 GitHub Actions 아티팩트만 배포.

## 2026-11-22 — Cross-folder Mutex · Route Collision Fail-Closed · Journal Validation [COMMITTED / CI PASS]

- **연구·개발 목표:** `AUDIT_2026-11-22.md`에서 남은 서로 다른 Portable 폴더 간 네트워크 변경 경합과 라우트 원본 소유권의 불확실성, 관리자 권한 Restore의 JSON 입력 신뢰 문제를 동시에 줄임. 프로그램의 예외 범위 확장이나 외부 네트워크 접근 기능 추가는 없음.
- [`1882c99`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/1882c99cf8d9357ad2ef283438f391392c406766): `Local\\SelectiveVPNBypass-NetworkWriter` named mutex 도입. 동일 Windows 세션에서 다른 설정 폴더의 Apply/Restore를 직렬화하고, 기존 설정 폴더별 잠금과 함께 획득·해제. `Restore-Own`은 동일 tuple로 일치하는 Windows Route가 2개 이상이면 삭제하지 않고 상태 파일을 보존.
- [`180df75`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/180df75aad58844f2e8d361f8200d2a16baced2d): 서로 다른 설정 디렉터리에서 발생한 별도 PowerShell 프로세스의 경합 테스트, 모의 duplicate route 2개의 삭제 거부 및 상태 보존 테스트.
- **저널 검증:** [`35f0e85`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/35f0e85c22d5cc05541ff5992adc484e6c06dc64)에서 `Assert-RecoveryJournal` 함수 추가. 복구 전에 version, wifiIndex, 필수 배열, IPv4 /32+gateway와 pending DNS 구조를 검사하고 `Inspect`는 실패를 `UNKNOWN`으로 판정. [`9173aa6`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/9173aa68547a0f3f0190d06b715d649058376874)에서 유효한 v5 예제·지원되지 않는 버전·누락 v7 ownerId·기본 경로(/0)·유효하지 않은 게이트웨이 등에 대한 회귀 테스트 추가.
- **중간 실패를 숨기지 않음:** [Actions `44967599914`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/44967599914) 및 [`44967616569`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/44967616569)에서 저널 검사 블록을 GitHub 소스에 삽입하는 JS 문자열 치환 특수 시퀀스(`$'`)가 예상치 못한 소스 복제를 일으켜 PowerShell ParserError가 발생. 손상 전 [`180df75`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/180df75aad58844f2e8d361f8200d2a16baced2d) 소스에서 안전한 함수형 치환으로 다시 구성해 복구. 이후 [Actions `44967703910`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/44967703910)에서는 구형 저널에 없는 `pendingRules`가 null로 해석되어 `Invalid pending DNS journal entry`가 발생함을 발견, [`f43f4f6`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/f43f4f6d5944d62e9e1a767c589638391e78573e)에서 선택적 필드 부재를 허용하는 방식으로 수정.
- **최종 회귀 검증:** [Windows Portable `44967787678`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/44967787678) 전체 성공. Cross-process single-writer mutex PASS, **Cross-folder same-session network mutex PASS**, Mocked Restore PASS, **Ambiguous duplicate route Restore fail-closed PASS**, 기존 NRPT v7 소유권·구형 저널·Recovery Inspector·설정 무결성·GUI 버튼 회귀 PASS. Go 테스트, Windows x64 컴파일, ZIP 업로드 PASS. Artifact `SelectiveVPNBypass-Portable-Windows-x64`, ID `14731274893`, ZIP SHA-256 `18970d378d493ec2538ad3b6a7d603b252cf8c4e772ca987e7eeefd17e2704c2`. [격리 Windows 복구 `44967787722`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/44967787722) PASS.
- **검증되지 않은 위험:** `Local\\` Mutex는 같은 사용자 세션 외 프로세스 전체를 통제하지 않으며, 관리자 권한이 다른 프로그램이 만든 동일 라우트를 원래 소유자로부터 구별할 증거가 없음. JSON 스키마 검증은 파일 변경의 탐지에 제한적이며 암호학적 진본성 보장이 아님. Windows 강제 종료 모든 경계·UAC 취소·학교/기업 관리 네트워크에서의 정책 변경 결과는 검증하지 않음.
- **문서:** [README.md](README.md) 안전성 경계와 [Build Actions `44967787678`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/44967787678) 최신 Portable 링크 동기화. 기존 main 중심 운영을 유지하고, 소스 커밋 작성자·커미터 WhoSia로 설정, Actions[bot] 소스 커밋 없음.
- **후속 게이트:** 복구 저널의 신뢰/권한 분리와 타 Windows 세션 소유권 경계, 동일 tuple 라우트의 출처 불명 문제에 대한 보수적 정책, 실제 VM fault-injection test의 다중 인스턴스 시나리오.

## 2026-11-22 — Restore 전 대상 검증 및 사후 재관측 [COMMITTED / CI PASS]

- **문제 근거:** `Restore-Own`이 NRPT부터 삭제하고 마지막에 IPv4 라우트 후보의 모호성을 알 수 있어, 뒤쪽 충돌 때문에 앞쪽 정책만 지워진 부분 복구 상태가 발생할 수 있었다. 첨부 독립 Claude 리뷰는 코드 미확인이라는 한계를 명시했으므로, 본 결함은 직접 확인한 `src/Core.ps1` 실행 순서로 따로 판정했다.
- [`ef165a3`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/ef165a3010c2b261bc3cbfa903d173807fc6502a) — `Get-RestorePreflight` 추가. 실제 삭제 전 저널 구조, 완료된 NRPT Name/Comment, 미완료 NRPT namespace·DNS·owner, 모든 기록 라우트의 단일 일치 후보와 인터페이스를 읽기 전용 검사. 발견한 모호성은 전체 삭제 시작을 차단한다. 삭제 직전에 객체를 재조회하고, 삭제 이후 같은 preflight를 다시 실행해 잔여 객체가 확인되거나 관측 실패 시 저널을 보존한다. 네트워크 설정의 **원자성은 보장하지 않는다**.
- [`c055242`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/c0552424612139eb76525dd2e26da5250908b1d1) — 두 회귀 테스트 추가. (1) 선행 NRPT와 후행 중복 라우트를 함께 둬 **preflight 단계에서 아무 삭제도 수행하지 않음**을 확인. (2) Remove cmdlet이 성공을 반환하지만 NRPT가 남는 모의 상태에서 **postcondition 실패 및 저널 보존**을 확인. 기존 mock은 실제 삭제 시 객체 목록도 제거하도록 수정하여 사후 관측을 반영.
- **검증:** [Windows Portable Actions `44970319662`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/44970319662) 전체 PASS. 로그에 `Restore all-object preflight PASS: late route ambiguity prevents earlier DNS deletion.` 및 `Restore postcondition PASS: API-reported success but OS rule remains keeps journal.` 확인. PowerShell/GUI/Go/Windows x64 빌드 및 ZIP 아티팩트 업로드 PASS. 이름 `SelectiveVPNBypass-Portable-Windows-x64`, artifact ID `14733004938`, 내부 ZIP SHA-256 `0b221170f754422dfb986dfdbc5ac9f0367d3179bda1b5c86f30a81f010c9fed`. 격리 Windows 네트워크 복구 [`44970319639`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/44970319639) PASS.
- **잔여 위험과 설계 선택:** 현재는 첫 preflight에서 개별 위험 항목이 발견되면 나머지 독립 정책도 건드리지 않는 전체 차단 정책이다. 이는 초기 부분 삭제를 줄이지만 회복 가능한 항목까지 정리하지 못하는 tradeoff가 있다. 삭제 중 동시 외부 변경/크래시/디스크 실패는 여전히 부분 상태를 남길 수 있다. 추가 `Get-RestorePreflight` 사후 검증은 관측된 부재를 확인하지만, 재생성되는 객체나 레거시 저널 위조를 완전히 방어하지 않는다. 관리자 전용 인증된 저널과 항목별 종료 상태 기록은 후속 단계.
- **운영:** GitHub main 직접 변경, WhoSia 명의 작성. Actions 봇의 소스 커밋 없음. README의 최신 다운로드 링크와 안정성 경계를 동기화.

## 2026-11-22 — 항목별 Restore 완료 상태·재부팅 수렴·저널 신뢰 경계 설계 [COMMITTED / CI PASS]

- **문제 선정:** 직전 Preflight/Postcondition은 명백한 사전 충돌을 막고 사후 잔여를 검사하지만, 여러 규칙 중 일부만 제거 후 실패하면 원래 저널의 모든 항목을 다음 실행에서 다시 검토한다. 동일 OS 객체가 외부에서 재생성된 경우 재삭제 위험이 있고, ActiveStore 라우트가 재부팅으로 사라진 상황의 수렴성을 명시적으로 검증할 필요가 있었다.
- **항목별 상태:** [`9198a62`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/9198a6221539b4b1b2e65555222f28da5c734109)에서 저널에 선택적 `restoreDoneRules`, `restoreDoneIntents`, `restoreDoneRoutes` 배열을 추가. 삭제 후 재조회로 OS 객체의 부재를 확인한 뒤 완료 기록을 즉시 저장하고, 재실행 시 완료한 대상으로 삭제하지 않는다. 기존 v6/v7 필수 스키마 변경 없음. [`ca8754f`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/ca8754faddd73d46e76b11ad971e170ec9704908)에서 NRPT 전체 inventory 조회 결과를 Name으로 필터링해 '없는 규칙'과 cmdlet 조회 오류를 구별.
- **테스트:** [`7360afc`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/7360afc6bbdbdb96063035089047211dfb79279c) — 첫 NRPT 삭제 성공, 두 번째 삭제 실패, 완료 기록 유지 후 같은 Name의 외부 재생성 정책 보존·재시도 수렴을 모의. [`b8b229f`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/b8b229fe84d89077152256ca93624392e6c55b38) — 이전 인터페이스 9→15, ActiveStore route 부재는 성공적으로 저널 정리하지만 기존 route가 남으면 중단하는 회귀 테스트.
- **Inspector:** [`da2928b`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/da2928bc35dd7a78ddd66db94b0432be8055cb2c)에서 `RESTORE_PARTIAL` 코드, 완료/미해결 수량 계산 도입. [`5c43c48`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/5c43c487c2f3499fe06ed35e19388bba83e37d76)에서 완료된 규칙 부재를 손상으로 오인하지 않는 테스트 추가. [`de9ee2f`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/de9ee2f9387d2434f3eb13a750a3f7625d125ef5) — 사용자 Inspector 출력에 완료 수량 표시.
- **완료 기록 구조검증:** [`184a5ae`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/184a5ae786ae39ac323c42da08a372b9be171b1a)에서 완료 배열의 개수·문자열 형식 및 원본 저널에 존재하는 기록과의 대응을 검사, [`9e5d692`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/9e5d692cfa12864bdad823682f05f16d6d579470)에서 존재하지 않는 완료 rule ID 거부 테스트.
- **실패 및 보완:** [Build `44970956779`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/44970956779), [격리 Windows `44970956813`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/44970956813)에서 완료 rule ID가 저널의 `rules`에 없다는 검증 오류. 원인은 `pendingRules`는 생성 직후 Windows가 부여한 Name을 미처 저널에 남기지 못하는 정상적인 crash-recovery 경로이기 때문. [`27d33df`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/27d33df91b4c3ba5fe17e6ab8a10353ad5080759)에서 Preflight의 `IntentNames` 연계를 통해 이런 경우 완료 기록을 Name이 아닌 기존 pending namespace로 저장하도록 수정. 과거 실패 빌드는 배포 대상에서 제외.
- **최종 CI:** [Windows Portable `44971175149`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/44971175149), 소스 `de9ee2f`, 전체 PASS. 핵심 로그: `Completion record validation PASS`, `Restore completion journal PASS: first success persists, later failure retains state, retry skips replacement.`, `Reboot convergence PASS: absent route completes; still-present route with changed interface blocks.`, 기존 Preflight/Postcondition·GUI 반복 회귀·Go 단위 테스트·Windows x64 빌드·ZIP 업로드 PASS. Artifact `SelectiveVPNBypass-Portable-Windows-x64`, ID `14733148534`, 내부 ZIP SHA-256 `6be4c84a59469f2384bebcf94500ccd518214d563ade4738f71b5e90d0da9b47`. [격리 Windows NRPT/route 복구 `44971175123`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/44971175123) PASS.
- **관리자 권한 신뢰 경계:** [`451e479`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/451e479b37c8f8f914e9cfe5ccbd7e1bbced5ff7)에 [설계 게이트](SECURITY_BOUNDARY_PLAN_2026-11-22.md) 작성. 관리자/SYSTEM 쓰기 전용 ProgramData 권위 저널, 사용자 입력과 정리 권한 분리, 레거시 비파괴 마이그레이션, ACL·reparse point·세션 동시성·위조 파일·전원 손실 수락 테스트 명시. **아직 구현하지 않았으며** 관리자 전용 파일 저장/레지스트리 변경·기존 저널 이동 없음.
- **잔여 위험:** 완료 기록은 사용자 쓰기 가능 JSON 내에 저장되므로 진본성을 증명하지 못함. OS 객체 제거 직후 완료 상태 영속화 직전 중단 시, 외부에서 동일 식별 객체를 재생성하면 여전히 재삭제 위험이 있음. IPv4 라우트의 OS 수준 생성자 고유 ID 부재, 세션 간 동시성, 전원 차단에서의 flush 내구성, 실제 SoftEther 반복 테스트는 보장되지 않음.
- **운영:** GitHub `main`에서 WhoSia 명의의 소스·테스트·설계 문서 커밋, GitHub Actions[bot] 소스 커밋 없음. README 최신 검증 빌드 링크 반영.

## 2026-11-22 — Read-only Privileged Store Diagnostics & Absent NRPT Recovery [COMMITTED / CI PASS]

- **범위 선정:** `SECURITY_BOUNDARY_PLAN_2026-11-22.md`의 관리자 저널 분리 설계를 실제로 이관하기 전, 비파괴 경로·ACL 진단을 먼저 검증하고 과거 Restore 실행경로의 빈 NRPT inventory 오류를 교정. 새로운 트래픽 우회 기능이나 방화벽·DNS 정책 변경 범위 확대 없음.
- **실제 소스에서 확인한 복구 결함:** `Get-RestorePreflight`의 `$r=@(Get-DnsClientNrptRule ...)` 결과가 빈 배열일 때 `$null -eq $r`가 참이라고 가정해, 삭제된 NRPT rule을 `ambiguous or mismatched`로 판단할 수 있었음. [`65b559d`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/65b559d328f914c2e1e5e2230873e95c7acf009d)에서 `$r.Count -eq 0`를 정확한 부재 판정으로 교체. [`29c099d`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/29c099dbd7576f0e7294bc1b06b8a86785ee4472)에서 이미 사라진 rule에 대해 삭제 없이 Restore 수렴·저널 정리하는 PowerShell 회귀 테스트 추가.
- **읽기 전용 관리자 저장소 진단:** [`5ef5eea`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/5ef5eea596c85dc7d23ce5382bbcc7a276990f78)에서 `Get-PrivilegedStoreHealth` 추가. Windows CommonApplicationData의 미래 `SelectiveVPNBypass` 디렉터리를 찾고 `NOT_CONFIGURED` / `UNSAFE_PATH` / `REPARSE_POINT` / `BROAD_WRITE_ACE` / `ACL_UNVERIFIED` / `UNKNOWN` 구분. Windows ACL의 일부 ACE는 위험 지표일 뿐 유효 접근 권한·진본성 검증이 아님. 작업 대상 디렉터리 생성·ACL 수정·OS 라우팅 변경·레거시 이관 없음.
- [`b5b4265`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/b5b42657c761da58f3dff8d74aea2fa644001f44)에서 가짜 CommonData 경로에 대한 미설치, 디렉터리 대신 파일이 존재하는 경우, 디렉터리의 ACL 관측과 **검사 전후 파일 바이트·디렉터리 내용 불변성** 테스트 추가.
- [`c96ca6d`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/c96ca6dd4407458c84091a9ac190161cc8d23cf2)에서 기존 GUI의 Inspect에 연결된 출력 위치를 이동해, 네트워크 inventory 조회가 실패한 경우에도 권한·저장소 진단은 표시하도록 수정. 별도의 버튼이나 UAC 요구 없이 기존 UX 재사용.
- **Windows CI 근거:** [Windows Portable Run `45021001339`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/45021001339), head SHA `c96ca6dd4407458c84091a9ac190161cc8d23cf2`, 전체 SUCCESS. 원본 로그에 `Missing NRPT convergence PASS: empty inventory treated as absent.`, `Privileged store read-only diagnostics PASS: absent store, invalid object, ACL observation, zero writes.`, 기존 저널·NRPT·라우트·Mutex·GUI 반복·Go 단위 테스트 PASS. Windows x64 EXE+ZIP 업로드, artifact `SelectiveVPNBypass-Portable-Windows-x64` ID `14754305433`, ZIP SHA-256 `297a5d8f0e421282af21f24a84addca233fcd6881e2ccbdac9e16451404fc8c0`. [격리 Windows 네트워크 복구 `45021001380`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/45021001380) SUCCESS.
- **Docs:** [README.md](README.md) 새 read-only 보안 진단의 상태 정의·비보장과 최신 빌드 링크 반영. 소스 변경은 기존 `src/Core.ps1` 및 `tests/test-core.ps1`에만 한정.
- **추가 확인이 필요한 핵심 위험:** 현 설계의 portable 저널은 여전히 사용자 쓰기 가능 폴더에서 읽힐 수 있음. 미래 ProgramData 위치를 검사만 했으며 ACL 권한 분리, 서명된 실행 파일, 마이그레이션 로직, 세션 간 OS 전역 잠금은 미구현. `Get-Acl` 결과는 효과적인 권한 평가나 경로 전체의 reparse 검증을 대신하지 못함. 온전한 관리자 저널 도입 전에 설계 게이트의 B-01~B-10 검증 필요.
- **운영:** GitHub `main`에 WhoSia 작성자·커미터로 커밋; GitHub Actions[bot] 소스 커밋 없음. 사용자 PC 또는 학교/관리 네트워크에 접근하거나 설정을 바꾸지 않았음.

## 2026-11-23 KST — Privileged Worker Output Boundary, Failure Taxonomy & Portable Targets Backup [CI PASS]

- **목표:** 관리자 저널의 완전 이관에 앞서 즉각 악용·오작동 가능성이 있는 권한 상승 Helper의 로그 출력 경계를 강화하고, 실제 사용자의 오류 판단과 설정 백업 부담을 줄임. 기존 NRPT·IPv4 라우트 Apply/Restore 정책 본체는 수정하지 않음.
- **확인한 권한 경계:** `embedded_worker.go`의 권한 상승 helper는 과거 `-LogPath`를 정규식 파일명만 확인한 뒤 elevated PowerShell `Set-Content` 대상으로 그대로 전달했다. 작업 결과 로그의 위치·기존 파일 덮어쓰기와 사용자 입력 경계가 불충분했다.
- [`1217760`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/1217760f4e0c846fd058fb338e00cf74cad686d2): 기존 파일 재사용을 거부하고, Go helper의 프로세스 TEMP 바로 아래에 있는 UUID 형식 로그 경로만 허용. Go가 `O_CREATE|O_EXCL`로 신설 파일 핸들을 열고 elevated PowerShell의 표준출력/표준오류를 해당 핸들에 수집하도록 변경. PowerShell의 caller-supplied 경로 직접 `Set-Content`/재오픈 제거.
- [`5df1480`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/5df1480baa2d751004cb4b464ec1f7f894096b32): worker 인자/로그 경로 거부와 새 Go 출력 수집 방식의 read-only PowerShell 실행 테스트 수정. [`4ef16e8`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/4ef16e86cde3e2fe07f93f12db5806d379deaae2)에서 exclusive log 생성 호출을 단일 헬퍼로 분리하고, [`7381011`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/73810116e4e01d64cd42d2c8904e324deaf1f72e)에서 사전 파일의 기존 바이트 보존 및 신설 파일 기록을 직접 검증.
- **CI 사각지대 교정:** [`4f2d57a`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/4f2d57a2a9f4cd993433937132fad187e61d7f40)에서 `.github/workflows/build-windows.yml`의 `main.go` 파일 한정 트리거를 `*.go`로 확장. 그 전에는 `embedded_worker.go`, `embedded_worker_test.go`만 바꿔도 Portable CI가 자동 실행되지 않는 결함이 있었음.
- **사용자 장애 진단:** [`77185ee`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/77185ee20bae3d020744ccf26514e1994fdf292f)에서 UAC 취소, 로그 생성 실패, 저널 손상, 소유권 충돌, 네트워크 어댑터·경로 문제와 일반 worker 실패를 코드로 분류하고 조치 안내를 제공. 최초 [Windows Build `45038795398`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/45038795398)에서는 `duplicate matching route` 사례가 `WORKER_FAILED`로 잘못 분류되어 **GUI regression FAILED**. [`c63b7e7`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/c63b7e796abdc6173079ab50a1c44f85c12788ad)에서 해당 케이스 추가. [`64dec5d`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/64dec5dc666273871ddebd0f453cb7847e73426b)에서 'Recovery journal retained'를 손상으로 오인하지 않도록 분류 조건 보강. [`cfaa12e`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/cfaa12e9f696e8ceb8133e060b5f0e9aee432941)에서 Worker가 로그를 생성하기 전에 실패한 상황을 `NO_RESULT_LOG`로 표시.
- **Portable 안전 백업:** [`d1e2d45`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/d1e2d45098af60bd8d8fccf81e5475bd00857730)에서 GUI `Backup` 버튼·`Get-TargetsBackupJson`을 추가. `SelectiveVPNBypass.TargetsBackup.v1` JSON에는 예외 도메인·IPv4 목록과 생성 시각만 포함, 권한 있는 복구 저널·NRPT Rule ID·IPv4 경로는 포함하지 않음. [`2b3830b`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/2b3830b607163590fa4282e3e52008644fab585d)에서 `CreateNew` 배타적 저장과 원본 파일 바이트 불변성 테스트. Backup은 일반 권한으로 동작하며 Import는 현재 미구현.
- **유니코드 진단:** [`0d3d497`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/0d3d497b62f85803eec8cb3f35cdfcf7e8ac2991)에서 bootstrap의 Input/OutputEncoding을 UTF-8로 설정, [`6aa5abe`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/6aa5abe3adbe50584fd349338bb5be99f47d8740)에서 GUI가 로그를 명시적으로 UTF-8로 읽도록 개선. [`e33b1cf`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/e33b1cf37ca2e55ca6b5feed5d3878aeee412dde)에서 한국어 `진단 완료: 연결 정상` 로그 왕복 테스트 PASS.
- **작업 중 창 닫기:** [`76c7255`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/76c72558cfbc096321ac07a5a5f1f956f9222764)에서 Apply/Restore 등 진행 중 창 닫기 경고를 추가해 GUI 종료가 Worker 취소·롤백을 보장하지 않음을 안내. 종료를 강제로 막지 않되, 사용자의 명시적 확인과 사후 Inspect를 권고. 초기 창의 'No changes applied'라는 미확인 성공 암시 문구도 교정. 실제 UAC 팝업과 GUI 폼 닫기 상호작용은 무인 CI에서 완전히 검증되지 않음.
- **최종 검증 근거:** [Windows Portable CI `45039328840`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/45039328840), 코드 HEAD `76c72558cfbc096321ac07a5a5f1f956f9222764`: 전체 SUCCESS. PowerShell 저널·NRPT·Route/Mutex 회귀, WinForms GUI 초기화 및 반복 버튼 테스트, Backup·진단 가드, Go `TestWorkerLogExclusive`, `TestEmbeddedWorkerUnicodeLog`, bootstrap test, Windows x64 빌드·ZIP 업로드 모두 통과. Artifact ID `14760518066`, 이름 `SelectiveVPNBypass-Portable-Windows-x64`, ZIP SHA-256 `B5CB74CAF6135671202E43E7EC34DCAF6347FF73867857C1C171ABF4187186F5`. 기존 네트워크 로직의 격리 Windows 통합 테스트 [`45021001380`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/45021001380) PASS(이번 GUI/Helper 새 기능을 직접 검증한 실기 테스트는 아님).
- **미해결 경계:** Portable 복구 저널은 여전히 사용자 쓰기 가능하여 서명/권위성을 보장하지 못함. `O_EXCL` 방식도 원본 로그의 암호학적 진위 또는 TEMP 디렉터리의 모든 reparse race를 보장하는 것은 아님. 다른 계정의 관리자 자격 증명으로 UAC 상승하면 TEMP 경로가 달라져 작업을 안전하게 거부할 수 있음. 실제 키 입력·DPI·창 닫기·UAC 취소·전원 차단은 VM에서 추후 검증해야 함. 백업에는 민감한 호스트명/IP가 포함될 수 있으므로 사용자가 안전하게 보관해야 하며 자동 import/OS 상태 재현은 제공하지 않음.
- **다음 P0/P1:** 관리자 전용 권위 저널의 비파괴 이관 설계/VM 접근권한 테스트, Worker 경로·인자·reparse 처리 감사, 교차 사용자 계정의 고장 없는 로그 전달 방식, 실제 인터랙티브 Windows UAC 및 장애 주입 시나리오 확장. 지금 CI 성공만으로 안정판/보안 인증을 주장하지 않음.
- **운영:** `main` 브랜치 직접 커밋, Author/Committer WhoSia, GitHub Actions[bot] 소스 커밋 없음.

## 2026-11-23 — v8 NRPT Exact Tuple, Fail-safe JSON Save, Elevated Path Check and Preflight Efficiency [MAIN / WINDOWS CI PASS]

- **범위:** 이전 성공 기록을 추인하지 않고 관리자 복구의 소유권 근거, 저널 저장 실패, 경로 재지정 및 Windows 조회 부하를 별도로 검토. 신규 라우트 우회 기능·외부 연결 확장은 하지 않음. 기존 v3–v7 Restore 호환 유지.
- **v8 소유권 향상:** [`2e7eec6`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/2e7eec6781f4f9a866f6f0ecc0a9b7a24299dff7)에서 새 Apply 저널을 `version=8`로 올리고, `ruleDetails`(Name/namespace/NameServers) 저장 및 구조 검증. 기존 Comment·UUID뿐 아니라 완료된 NRPT 규칙의 DNS tuple을 Preflight/Restore/Inspector가 비교. v8 세부기록 누락·중복 시 fail closed. 이 구조는 **사용자 수정 가능한 저널의 진본성 증명은 아님**.
- **모의 회귀:** [`429df8c`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/429df8c730f739986e38cc3fad9d5e251901cf78)에서 같은 NRPT rule Name·Comment에도 네임스페이스나 DNS 서버가 바뀌면 삭제하지 않고 저널을 보존하며 Inspector가 CONFLICT를 보고하는 사례를 추가. 정확히 같은 tuple만 복구. 이전 v7 테스트도 계속 PASS.
- **데이터 보존:** [`8e431b7`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/8e431b737d0ecba17c664b837cb9d66da84c28fd)에서 `Save-Json`의 Replace/Move 성공 여부를 기록해 실패 시 생성된 `.bak`를 무조건 지우지 않음. [`91348d4`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/91348d4d7546f794a2dd2acb36280b0529562a67)에서 Windows 파일 핸들을 배타적으로 잠근 교체 실패 주입; 원래 JSON 바이트 불변·스테이징 tmp 정리 PASS. FS write-through/power-loss 내구성은 증명하지 않음.
- **Elevated Worker 경로 검사:** [`414907f`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/414907f1e30ac41cd112a8e2ce8c6961f01800a0)에서 elevated 실행 전 Portable 폴더·도메인 설정·복구 저널 `Lstat` 검사. 심볼릭 링크·비정규 파일/폴더를 거부하고 원본을 변경하지 않음. [`c851d0c`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/c851d0c0a7bcff5397e81c902f1375d4f4ceb9f1)에서 파일 대신 디렉터리, 지원 시 symlink, 정상 파일을 Go 테스트로 검증. **부모 디렉터리 junction, hardlink, TOCTOU, ACL 진본성은 미해결**이며 심볼릭 링크 Portable 설치본에 대한 호환성 제한을 만들 수 있음.
- **실제 Windows NRPT 확장:** [`e4b38e3`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/e4b38e30ccc5317080765d47064c1679c4019a64)에서 ephemeral GitHub-hosted Windows의 예약 `.invalid` namespace에 v8 실제 규칙을 만들어, DNS 서버 변경 시 복구 거부·저널 보존 및 정확한 tuple 복구를 검증. 테스트 예외 정리는 기존의 예약 네임스페이스/전용 tag 한정.
- **사전검증 성능:** [`c96a726`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/c96a726af62c8adea36ed2aab51f0d409cf3b13f)에서 완료된 여러 NRPT 기록에 대한 각 루프의 Windows 전체 조회를 제거해 preflight당 한 번의 snapshot 조회로 통합. 실제 삭제 직전·직후 재확인은 유지. [`43d7072`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/43d7072992291265379f886c0695f2ea013b0ee2)에서 두 rule의 preflight Windows inventory 조회가 정확히 1회임을 회귀 검증.
- **중간 실패도 보존:** [Windows Build `45053698102`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/45053698102)은 GUI 반복 Apply 조작에서 `Simulated apply did not complete: Running apply ...` 오류로 실패. 다른 작업의 GUI 테스트는 성공했지만, 이 단일 실패를 단순한 무해한 환경 흔들림이라고 확정하지 않음. 재현/타이머 상태 계측과 실제 UAC/창 닫기 테스트는 다음 P1.
- **최종 CI 검증:** [Windows Portable `45053913858`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/45053913858) **SUCCESS**, 테스트 코드 HEAD `43d7072992291265379f886c0695f2ea013b0ee2`. Windows PowerShell 구문·저널 레거시·v8 tuple·원본 저장 보존·NRPT snapshot 최적화·GUI 반복·Go 경로 확인·x64 빌드·ZIP upload PASS. Artifact `SelectiveVPNBypass-Portable-Windows-x64`, ID `14766985792`, 내부 ZIP SHA-256 `EBE7A4D7918F59D2E8259B0F8986420749138E78E29054F62CA4F207DC3DE8B1`. [격리 Windows 네트워크 복구 `45053913882`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/45053913882) **SUCCESS** 및 실제 v8 tuple 복구 PASS. 문서 커밋은 ZIP 코드 HEAD 이후이며 변경된 실행 코드는 없음.
- **독립·비판적 자체 감사:** [`3fa7385`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/3fa7385fafe017e4071c6efa167a6274800e70c3)에 [MAINTAINER_ADVERSARIAL_REVIEW_2026-11-23.md](MAINTAINER_ADVERSARIAL_REVIEW_2026-11-23.md) 기록. P0은 **elevated Restore가 사용자 쓰기 가능한 JSON을 신뢰하는 현 구조**, P1은 전체 복구 비원자성, 동일 라우트 tuple의 출처 불확실, 다른 관리자 계정의 TEMP 경로 불일치, 간헐적 GUI 타이밍 문제. 새 v8도 user-writable JSON이라는 신뢰 경계를 바꾸지 못했다는 점을 명시.
- **운영:** main 브랜치에 WhoSia 작성자·커미터 직접 커밋, GitHub Actions 봇 소스 커밋 금지. 이전 복구 저널을 자동 이관·삭제하거나 사용자 PC 네트워크 설정을 변경하지 않았음.
- **다음 우선순위 판정:** (P0) 관리자만 쓸 수 있는 권위 저널의 비파괴 VM 프로토타입·구형 저널 마이그레이션; (P1) 실제 사용자/관리자 계정 분리 UAC와 GUI 실패 상황을 재현·계측; (P1) 강제 종료 위치별 v8 journal convergence; (P2) 복구·진단 프라이버시 기반 내보내기. 새 우회·라우트 모드는 유보.

## 2026-11-23 — GUI lifecycle reliability, worker-result honesty and legacy migration read-only gate [MAIN / WINDOWS CI PASS]

- **개발 범위 및 우선순위:** 이전 감사에서 관측된 GUI 완료 화면의 간헐적 `Running apply ...` 잔류를 재현 가능한 테스트 대상으로 지정하고, 결과 로그/프로세스 종료의 불일치에 대한 사용자 오인을 줄임. 다음 관리자 신뢰 경계 구축 전 read-only 이관 차단 게이트를 추가. 신규 우회 모드 또는 Windows 네트워크 설정 변경 범위 확장은 하지 않음.
- [`c3296a7`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/c3296a72ba2e164905dacfc624ab3b43367d6e69): Go/PowerShell worker 프로세스 종료코드 0만으로 GUI Add 입력을 지우지 않고, **결과 로그가 읽힌 경우에만** `Completed` 및 입력 초기화를 수행.
- [`ee372b5`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/ee372b52e54ba7600e90cde6fc65149520337efe): exit 0이지만 결과 파일이 없는 모의 Worker에 대해 `NO_RESULT_LOG` 실패 판정 회귀 추가.
- [`2f6fd7d`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/2f6fd7d18e42f65b684c965f4eb6baf23861796a): GUI `Run-Action` 성공 시작 횟수·타이머에서 완료한 횟수를 테스트 오류 메시지에 반영하고, 모의 Apply 클릭 후 새 프로세스가 실제로 시작됐는지 검증. Worker's progress label이 그대로인데 idle로 판정되면 명시적 오류 보고. **기존 간헐적 실패를 근본 해결했다고 주장하지 않음**.
- [`d4a6fe0`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/d4a6fe0f3fd3228a28e3282260921fbc3eede02a): Windows Actions의 GUI interaction 테스트를 각기 다른 temp 디렉터리에서 **3회 반복**해 타이밍 이슈 노출 강화.
- [`0252b3e`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/0252b3ec3a715bc2b8eee16d9096cbca3d07f380): exit 0이면서 결과 로그가 공백/빈 문자열인 경우에도 `EMPTY_RESULT_LOG` 판정, 실패 안내 및 Add 입력 보존. 빈 로그 모의 실행 테스트 추가. Worker 성공 문구와 실제 OS 상태 확인을 혼동하지 않음.
- [`69fe236`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/69fe23642af508886d697ef70a1cf2d7c04fb0af): `Get-JournalMigrationGate` read-only 분류 도입. `NO_LOCAL_JOURNAL`, `BLOCKED_INVALID_JOURNAL`, `BLOCKED_LEGACY_OWNER`, `BLOCKED_PENDING`, `BLOCKED_RECORDED_OBJECTS`, `EMPTY_JOURNAL_REVIEW` 상태 및 읽기 실패 시 `BLOCKED_UNREADABLE`. Windows NRPT/route 조회 오류가 발생해도 별도 이관 제약 안내를 출력. 어떤 상태도 **자동으로 관리자 권위 저널 이관을 허가하지 않음**.
- [`9db1ba1`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/9db1ba11c155a0f0852a5c5e7cded7f56bad6c58): 구형·신형 저널, 미완료 작업, 기록 객체, 손상 구조, 비어 있는 저널을 포함한 6가지 migration gate 회귀 테스트 추가. 파일 또는 Windows 네트워크 설정 변경 없이 완료됨을 수락 조건으로 명시.
- **문서화:** [`cf53067`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/cf53067d1e1621b21d758515f6494b99865f70b4) README 비파괴 진단/GUI 동작 설명 추가, [`bd82475`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/bd82475fe776d06f339cdeb3c28f64b961a0e77b) 독립적 자체 감사의 맹점/우선순위 재검토. [`cc0509e`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/cc0509e4dfc98fc01c453b0cefc15443daab2eb6) 최신 검증 빌드 링크 갱신.
- **수락 테스트:** [Windows Portable Actions `45056497157`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/45056497157), 마지막 코드 HEAD `9db1ba11c155a0f0852a5c5e7cded7f56bad6c58`: PowerShell 회귀, `Privileged journal migration gate PASS`, 독립 temp 폴더 **GUI interaction trial 1·2·3 각각 PASS**, Go unit tests, Windows x64 컴파일, ZIP 아티팩트 업로드 전체 SUCCESS. Artifact `SelectiveVPNBypass-Portable-Windows-x64`, ID `14766844107`, ZIP SHA-256 `C805C1A90BFEBFE16DF4869A83639C9BED58E541BB7266DEF55F23E88E5FE425`. [격리 Windows NRPT/route 복구 `45056497117`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/45056497117) SUCCESS.
- **확인 가능한 미해결:** GUI 간헐적 완료 지연은 3회 테스트 모두 성공했지만 실제 원인은 재현·입증하지 못함. 관리자 권위 저널 보호(ACL/서명·경로 및 구형 이관), 별도 관리자 계정 UAC/TEMP 전달, 강제종료·전원 손실 직후 OS와 저널의 수렴성, 인터넷/IPv6/DoH 애플리케이션 단위 검증은 해결되지 않음. `Get-JournalMigrationGate`는 판정만 제공하며 생성/이관/삭제를 실행하지 않음.
- **운영:** main에서 직접 변경 및 WhoSia Author/Committer 사용, GitHub Actions[bot] 소스 커밋 없음. 이번에 사용자 PC의 실제 네트워크 정책을 변경하지 않음. 브랜치 추가 없음.
- **후속 우선순위 판단:** P0—관리자 권위 저장소 설계·격리 VM ACL 수락 테스트 및 구형 저널 비파괴 마이그레이션; P1—GUI 완료 타이밍의 상호작용·로그·프로세스 실기 추적, 다중 관리자 계정의 UAC, 중간 종료 뒤 OS/저널 검증; P2—정보 누출 최소화된 진단 보고서. 새 우회 기능 추가보다는 검증이 우선.

## 2026-11-23 — Redacted Support Report, ACL Read-Only Rights Fix & Privileged Store Uncertainty [MAIN / CI PASS]

- **개발 방침:** 이전 우선순위 P0 관리자 복구 저널의 신뢰 경계를 계속 release blocker로 유지하되, 실제 권위 저장소 이관 전 **읽기 전용 장애 진단의 정보 노출과 ACL 오진 위험**을 먼저 낮춤. 새로운 우회 모드나 Windows 경로·DNS 변경 범위 확대 없음.
- [`a343d48`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/a343d486518f5278d884e65f710445c04982a8b8): 저널이 없을 때 Inspector가 `Rules/Routes/Missing/Conflicts/Pending/Completed`를 모두 0으로 출력하도록 정규화해 사용자·자동 진단의 모호성 제거.
- [`8eaca6b`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/8eaca6b598745acdc46eb6f66e5f0072a1c34815): `Get-RedactedDiagnosticSummary` 추가. `Inspect`가 `SVB-DIAG-v1` 정형 JSON 요약 출력. 정해진 코드·숫자만 내보내며 설정 도메인, IP, 사용자 이름, 경로, NRPT 고유 ID, 복구 저널 바이트는 포함하지 않음. `VerifiedTraffic=false` 명시해 실제 브라우저/앱 경로에 대한 검증으로 오인하지 않도록 함.
- [`517666d`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/517666d15f4ca35fbb071794643b548d94bff656), [`13d7523`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/13d7523472c23fca25836e74eb91dd08dda54ca4): 개인정보 유사 문자열을 포함하는 모의 Reason을 넣고 redacted JSON에서 정보가 누출되지 않는지 확인, 비정상 상태코드/수량 sanitize, 일반 CLI `inspect` 경로에서 단 하나의 비식별 요약이 출력되고 없는 저널을 생성하지 않는지 검증.
- **ACL 진단 오진:** [`2c9d675`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/2c9d675d99ae818d4735c6ef22af6ccfb525c61a)에서 기존 쓰기 가능 권한 식별에 `FullControl`이 포함돼 **READ 비트도 쓰기 위험으로 분류할 수 있음**을 발견하고 권한 판정을 함수로 분리. [`1a83c9d`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/1a83c9d588276e0217fd82820060b4d38a05f2d8)에서 `Modify`도 복합 읽기 비트를 포함하므로 마스크에서 제외하여 `Write/Delete/DeleteSubdirectoriesAndFiles/ChangePermissions/TakeOwnership` 등 쓰기·삭제·권한 변경 비트만 검사. [`566793f`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/566793facb6e660d3c1e269f5c7a6a47b1cb796f)에서 ReadAndExecute는 거짓, Write/Modify/ChangePermissions는 참이어야 함을 회귀 테스트.
- **저장소 상태 불확실성:** [`610802e`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/610802e7840fc08402dca376acea7cfe1b246a71)에서 `Test-Path`의 단순 false가 access denied를 저장소 없음으로 오판할 수 있어 `Get-Item -ErrorAction Stop` 기반으로 분기. 경로 부재는 `NOT_CONFIGURED`, 메타데이터 접근 실패는 `UNKNOWN`. [`4737d91`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/4737d91e12072810e52f88564fba29fb932b008c)에서 모의 UnauthorizedAccessException을 주입해 `UNKNOWN` 유지 검증.
- **UAC 장애 안내:** [`606f31a`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/606f31ae0a541d4ba23d23798fe7c932bb201e15)에서 `NO_RESULT_LOG`에 다른 관리자 계정이 별도 TEMP를 사용할 가능성을 명시하되, 원인 확정이나 작업 성공으로 오인하지 않도록 GUI 안내 개선.
- **독립적 자기비판:** [`90ff51e`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/90ff51e991bffe2612f44da979ecbe7283b3e48f)에 [MAINTAINER_ADVERSARIAL_REVIEW_2026-11-23.md](MAINTAINER_ADVERSARIAL_REVIEW_2026-11-23.md) 보강. 비식별 요약은 전체 로그 공유를 안전하게 만들지 않으며, ACL 상태코드는 파일 신원·실효 권한·사용자 수정 가능 복구 저널의 진위 검증이 아니라는 한계를 기록.
- **CI 수락:** [Windows Portable `45057250008`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/45057250008), 마지막 실행 코드 `4737d91`: **SUCCESS**. 원본 로그 `Redacted support report PASS`, `ACL rights predicate PASS`, `Privileged store read-only diagnostics PASS` 확인. GUI interaction trial 1·2·3 전부 PASS, Go tests, Windows x64 compile, Portable ZIP upload PASS. Artifact `SelectiveVPNBypass-Portable-Windows-x64`, ID `14768022001`, ZIP SHA-256 `8089EF14EFD396B86053D723B2B3F7E6694161915EFFD033008D421B6F620C69`. [격리 Windows NRPT/라우트 `45057249979`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/45057249979) **SUCCESS**. 후속 README/원장/감사 문서만 변경하며 배포 코드 수정 없음.
- **남은 위험:** 사용자 쓰기 가능 저널에 대한 관리자 Restore의 신뢰, 동일 IPv4 라우트의 소유권 불확실, UAC 다른 계정에서 실제 경로·로그 전송, OS 객체 삭제와 완료 기록 사이 크래시, GUI 실제 상호작용 기반 간헐 오류는 해결되지 않음. `Get-PrivilegedStoreHealth`는 일부 ACL 위험 신호만 탐지하며 실효 권한/전체 reparse 경로/TOCTOU/하드링크/서명 검증은 수행하지 않음. 사용자 PC나 관리형 네트워크에 접근·변경하지 않음.
- **다음 게이트:** P0—격리 Windows VM에서 ACL과 고정 경로에 기반한 권위 저널 프로토타입을 별도 수락, 구버전 무단 이관 금지. P1—서로 다른 관리자 계정 UAC, 강제 종료 및 교차 세션 접근 검증. P2—비식별 요약만 복사하는 사용자 UX, 저장 데이터 최소화. 과도한 새 우회 기능 확장 지양.
- **운영:** `main`에 WhoSia 직접 작성·커밋, GitHub Actions[bot] source commit 없음, 새 브랜치 만들지 않음.

## 2026-11-23 — Follow-up P0 read-only safety regression tests [MAIN / CI PENDING]

- **기준:** Chat Archive `1—20261014.md` 마지막 개발 우선순위 및 현재 main `9418911` 재검토. 관리자 전용 권위 저널 미구현, 구형 저널 무단 이관 금지 원칙 유지.
- [`2e078f1`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/2e078f136cabbab2677955f7379a2d13199d66e9): 격리된 모의 ACL에서 `Everyone: Write`를 `BROAD_WRITE_ACE`로, `BUILTIN\\Users: ReadAndExecute`를 `ACL_UNVERIFIED`로 분리하는 읽기 전용 회귀 테스트. 실제 호스트 ACL/저널/네트워크 변경 없음.
- [`06e51e1`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/06e51e1a1d2b4ff38960ce8e3c248aae358a7597): v8 복구 저널의 미완료 IPv4 경로와 완료된 NRPT 규칙을 각각 `BLOCKED_PENDING`, `BLOCKED_RECORDED_OBJECTS`로 분류하는 테스트 추가. 마이그레이션을 승인하거나 실행하는 기능은 추가하지 않음.
- **미해결:** 관리자 권한 복구가 사용자 쓰기 가능 로컬 저널을 신뢰함. 동일 IPv4 라우트의 소유권 불명, 다른 관리자 계정 UAC, 교차 세션 Lock, 크래시 시점 원자성, GUI 간헐적 실패 모두 독립 수락 전.
- **수락 상태:** 변경된 회귀 테스트를 main에 커밋했으나 최종 Windows CI 결과는 이 기록 시점에 아직 확인하지 않음. 결과 확인 전 PASS라고 기재하지 않는다.
- **다음:** Windows CI/실제 Windows 격리 검증 후 `ProgramData` ACL·경로 신원·레거시 비파괴 프로토타입을 검토. 제품 Apply/Restore의 권위 저장소 자동 변경은 계속 금지.

## 2026-11-23 — Ancestor redirection preflight for elevated Portable worker [MAIN / CI PENDING]

- **재검토:** `embedded_worker.go`의 `validatePortableFileBoundary`는 기존에 마지막 Portable 디렉터리와 JSON 2개만 `Lstat`했다. 마지막 폴더가 정상 디렉터리라도 상위 디렉터리가 junction/symlink이면 관리자 Worker의 경로 가정이 어긋날 수 있다.
- [`e52d2ca`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/e52d2ca78584c0ffee60ce64cd2a41ac002c5fb9): 최종 Portable 디렉터리부터 볼륨 루트까지 상위 구성 요소 각각을 `os.Lstat`으로 조회하고 리디렉션 및 비디렉터리를 거부. 기존 네트워크 Apply/Restore 동작은 유지하되 해당 경로에 해당하면 명시적 실패.
- [`62c9cfe`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/62c9cfe0e32b24134679f8cf9e206cf5d35fdd6f): 정상 하위 폴더/리디렉션된 상위 폴더를 비교하는 Go 테스트 추가. Windows에서 symlink 생성 권한이 없는 경우 검사는 건너뛰므로 **junction/ACL/TOCTOU 전체 검증 통과라고 주장하지 않는다.**
- **한계:** 파일 식별자를 고정한 핸들 기반 검증이 아니며 경로 치환 경쟁, hardlink, ACL 소유권 증명, 교차 관리자 계정 UAC 문제는 남는다. 사용자 수정 가능 복구 저널의 권위 문제(P0) 역시 그대로 남아 있다.
- **검증 상태:** 새 코드의 Windows Portable CI 결과 확인 전; 격리 Windows 실제 NRPT/route 변경은 이 변경 단위에서 시행하지 않음. 성공 여부는 실제 Actions 완료 후 판정.
- **방향:** 안전한 거부 경계 강화와 권위 저장소 구축을 구분하여, disposable Windows VM에서 경로 정체성/ACL/크래시 복구를 독립적으로 수락하기 전 자동 마이그레이션 금지.

## 2026-12-30 22:58 KST — Q85 보안·신뢰성 안전 패치 (d0c5bbe 동등 반영, 재부팅 비대칭 진단, junction 차단) [COMMITTED / CI PENDING]

- **동기:** 2026-12-30 라인 단위 감사(`#28113`)에서 확인된 미푸시 로컬 커밋 `d0c5bbe`(domains 검증), `apply` 저널 `pendingRules` 미초기화, 강제 재부팅 후 NRPT만 남는 비대칭, `os.ModeSymlink`가 놓치는 NTFS junction/reparse point를 사용자 승인(`#28162`)에 따라 `main`에 직접 미세 커밋으로 반영. OS `PolicyStore` 동작은 바꾸지 않음(실제 Windows 검증 전 변경 금지).
- **d0c5bbe 대조:** 원격 `WhoSia/Selective-VPN-Bypass` branches에는 `main`만 있고 GitHub API `commits/d0c5bbe`는 `No commit found for SHA`. Drive `ChatGPT CHAT ARCHIVE`의 `2—20261123.md`를 읽기 전용으로 확인한 결과, 로컬 커밋 `d0c5bbe`는 "목록 조회·추가·삭제가 모두 이런 파일을 거부 … 잘못된 원본의 바이트 유지 … 빈 배열과 단일 도메인 배열도 테스트"로 기록돼 있었고, 이번 수정은 그와 동등한 범위를 구현함.
- [`7a52078`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/7a52078a8c69fc97a737e855f4061b61380c8320): `ConvertFrom-ValidatedDomains` 공유 검증기 추가. `Targets`가 `[string]` 강제 변환 대신 `domains` 비배열·비문자열·중첩 배열·null 항목을 거부하고 `Get-ConfigHealth`도 같은 검증기를 사용. 거부 시 원본 바이트 보존. 테스트: 손상 JSON·비배열 `domains`·비문자열 항목에 대해 list/add/remove/inspect 거부 + 바이트 보존, 빈 배열·단일 도메인 배열 허용 회귀.
- [`bd2f354`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/bd2f35463df4fa15cb080d1f807eaf0683a4f028): `apply`가 만드는 새 v8 저널에 `pendingRules=@()` 명시 초기화. (apply는 관리자 권한·실제 어댑터가 필요해 자동 회귀 테스트 없음 — 컴파일·정적 검증만.)
- [`ca700d6`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/ca700d6d76eca92fa06a1a936a5f30b3a185d9ff): `Test-OwnerTaggedNrpt`·`Get-RebootAsymmetry` 읽기 전용 헬퍼 추가. `Add-DnsClientNrptRule`(영구) vs `New-NetRoute -PolicyStore ActiveStore`(재부팅 시 소멸) 비대칭을 `DNS_ONLY`/`ROUTE_ONLY`/`BALANCED`로 분류. `inspect`는 `REBOOT_ASYMMETRY` 코드·카운트·경고를, `status`는 `Reboot asymmetry check:` 줄·경고를 출력. `PolicyStore` 수정 없음. 모의 저널·NRPT/라우트로 헬퍼 6경우와 읽기 전용 inspect CLI(저널 바이트 불변) 회귀 테스트 추가.
- [`0cdfe39`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/0cdfe393f7f468f5494ff6e6b2790f2738d25eb0): `reparse_windows.go`(`syscall.GetFileAttributes` + `FILE_ATTRIBUTE_REPARSE_POINT`)·`reparse_other.go`(비Windows 스텁) 추가, `validatePortableFileBoundary`의 모든 상위 경로와 데이터 파일 2종에 연결. `reparse_windows_test.go`는 `mklink /J` NTFS junction으로 상위 경로·데이터 파일 차단을 검사(Windows CI 실행용), `reparse_other_test.go`는 스텁 확인.
- **실행/테스트 환경:**
  - 샌드박스에 Go가 없어 `.local/go`에 `go1.27.5` 설치 후 `GOOS=windows GOARCH=amd64 go build ./...` PASS, `go vet ./...`(Windows) PASS, `GOOS=windows GOARCH=amd64 go test -c` PASS.
  - Linux에서 `go test ./...`는 `main.go`가 빌드 태그 없이 Windows 전용 `syscall.NewLazyDLL`을 쓰므로 패키지 컴파일 자체가 불가(기존 한계). 비공식 스크래치 하네스(`main.go` 대체, 커밋 안 함)에서 플랫폼 중립 5/5 테스트 PASS, `powershell.exe`를 호출하는 기존 테스트 2건은 Linux에서 실패(예상).
  - `pwsh` 없음: PowerShell 7.7.1/7.4.22 리눅스 빌드를 시도했으나 샌드박스에 `/etc/passwd`가 없고 `RLIMIT_DATA=2GB`라 runspace 초기화 전 OOM으로 중단. PowerShell AST/런타임 검증은 수행하지 못함. 대신 Python 구조 검사(따옴표·here-string·괄호 균형)로 `.ps1` 5개 PASS.
  - **미검증(정직 표기):** 모든 PowerShell 런타임 동작(새 `domains` 회귀, `Get-RebootAsymmetry` 테스트, `inspect` CLI 모의 테스트, GUI 스모크/상호작용, live NRPT/route 통합)은 로컬에서 실행하지 못했고 GitHub Actions `windows-latest` 결과로만 확인된다. NTFS junction 테스트는 컴파일만 확인. Windows PowerShell 5.1 실행 결과는 CI 완료 후 별도 기록.
  - CI 결과: 이 기록 작성 시점에는 push 후 실행 중. 완료 후 결과를 추가 기록 예정.
- **범위 밖 기존 한계(변경 없음):** IPv4 `/32`만 지원(IPv6/DoH/QUIC/CDN 미해결); 일반 GUI가 `%LOCALAPPDATA%\SelectiveVPNBypass\runtime-v4`에 `.ps1`을 풀어 `-ExecutionPolicy Bypass`로 실행하는 TOCTOU 경로; `Local\` 뮤텍스의 세션 한정; 어댑터 이름 `Wi-Fi`/`VPN - VPN Client` 하드코딩; 사용자 쓰기 가능 저널 신뢰(P0); 전역 `PolicyStore` 설계.
- **다음 검증(사용자 Windows PC):** (1) `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\test-core.ps1`, (2) CI Windows Portable + 격리 Windows NRPT/route 통합 결과 확인, (3) 실제 강제 재부팅 뒤 `Inspect`의 `REBOOT_ASYMMETRY`/`DNS_ONLY` 경고 확인 후 `Apply` 또는 `Restore`로 복구, (4) junction 상위 경로 Portable 폴더에서 관리자 worker 거부 확인.

## 2026-12-30 23:03 KST — Q85 CI 결과 및 테스트 모의 소유자 ID 정정 [COMMITTED / CI SUCCESS]

- [`4637bea`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/4637bea3656d8938abdc47a6a5fd8ffdf6a5c47c): 직전 `c217dbc`의 Windows Portable CI(실행 `52764992601`)가 새 `inspect` CLI 모의 테스트에서 `Recovery inspection: CONFLICT`로 실패. 원인은 테스트 설정 오류—모의 NRPT 정책의 owner GUID와 v8 저널 `ownerId`가 서로 다른 난수여서 `Inspect-JournalSnapshot`이 정상적으로 `CONFLICT`로 판정했고 `REBOOT_ASYMMETRY` 코드까지 도달하지 않음. 저널과 모의 정책이 같은 `ownerId`를 쓰도록 정정(제품 코드 변경 없음). `c217dbc` 실행에서도 기존 회귀와 새 saved-list 검증·`Get-RebootAsymmetry` 단위 테스트는 Windows PowerShell 5.1에서 모두 PASS였음.
- **최종 CI (`4637bea`, 모두 SUCCESS):**
  - [Build Windows portable `52765254449`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/52765254449): Windows PowerShell `tests/test-core.ps1` PASS(`Strict saved-list validation PASS`, `Reboot asymmetry diagnostic PASS`, `Reboot asymmetry inspect CLI PASS` 포함), WinForms 초기화 스모크 PASS, GUI 3회 상호작용 스모크 PASS, Go `go test ./... -v` PASS(7개, `TestReparsePointDetectsNTFSJunction` 실제 NTFS junction PASS 포함), Windows x64 컴파일·ZIP 아티팩트 업로드 PASS. ZIP SHA-256 `103907AD3E8C144DAD014E5DD28268E3FAE760D8440E8ED3C63C3A9B8E349D19`.
  - [Isolated Windows network recovery integration `52765254644`](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/52765254644): 격리 runner에서 실제 NRPT/ActiveStore 경로 주입·복구(v7/v8) PASS.
- **미검증으로 남는 것:** 샌드박스에서 `pwsh` 미실행으로 AST·정적 검사는 Python 구조 검사만 수행(Windows PowerShell 5.1 실제 실행은 위 CI가 담당). `apply`의 `pendingRules=@()` 초기화는 관리자 권한·실제 어댑터가 필요한 경로라 자동 테스트 미포함 — 사용자 PC에서 실제 `Apply`→강제 재부팅→`Inspect`의 `REBOOT_ASYMMETRY`/`DNS_ONLY` 경고 및 `Restore` 확인 권장.

## 2027-01-02 03:43 KST — Q458 IPv4 정규형 경계 강화 [COMMITTED / CI PENDING]

- **동기:** `Is-IPv4`가 .NET Framework `IPAddress.TryParse`에만 의존해 축약형(`1`, `1.2.3`)과 0 패딩 옥텟(`010.0.2.1`)을 IPv4로 통과시켰다. `Assert-RecoveryJournal`의 게이트웨이·라우트 주소·v8 `ruleDetails`/`pendingRules` DNS 서버 검증과 `Normalize-Target` IPv4 분기가 같은 느슨한 파서를 사용했다. 네트워크 설정 변경 없음.
- [`b44ea20`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/b44ea20): `Is-IPv4`에 정규 점표기 4옥텟(0–255, 선행 0 금지) 정규식 가드를 추가하고, `Normalize-Target`과 `Assert-RecoveryJournal`의 라우트 주소·게이트웨이 검증을 `Is-IPv4`로 통일. `src/Core.ps1` 1파일 12줄 변경.
- [`fb2f437`](https://github.com/WhoSia/Selective-VPN-Bypass/commit/fb2f437): 회귀 테스트 추가 — 축약형·0 패딩·범위 초과 IPv4 거부(허용 목록 3건 보존), `Normalize-Target` 거부, 저널 게이트웨이/prefix/v8 서버/`pendingRules` 서버 거부. `tests/test-core.ps1` +37줄.
- **실행/테스트 환경:** 샌드박스에 PowerShell 없음(로컬 런타임 미실행). GitHub Actions `Build Windows portable` [53182470710](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/53182470710), `Isolated Windows network recovery integration` [53182470888](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/53182470888) 대기 중. 실제 네트워크 설정 변경 없음.
- **범위 밖 유지:** IPv6/DoH/QUIC/CDN 미지원, 사용자 쓰기 가능 저널 신뢰(P0), `PolicyStore` 설계, 어댑터 이름 하드코딩.

## 2027-01-02 03:45 KST — Q458 CI 결과 [COMMITTED / CI SUCCESS]

- `fb2f437`+`a323072`(수정·테스트·원장 기록) 기준 두 워크플로 모두 성공:
- [Build Windows portable 53182470710](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/53182470710): SUCCESS. Windows PowerShell 5.1 회귀 테스트에 새 줄 `Canonical IPv4 boundary PASS: shorthand, zero-padded and out-of-range forms rejected; valid quads preserved.` 출력 확인, WinForms 초기화·GUI 3회 스모크·Go 테스트 7건·Windows x64 빌드 모두 PASS.
- [Isolated Windows network recovery integration 53182470888](https://github.com/WhoSia/Selective-VPN-Bypass/actions/runs/53182470888): SUCCESS.
- `a323072`은 원장 기록만 변경(.md, CI path filter 밖)이라 새 실행 없음. 실제 네트워크 설정 변경 없음.

## 이후 기록 템플릿

```markdown
## YYYY-MM-DD HH:mm:ss KST — 변경의 실제 내용 [OBSERVED / COMMITTED / ...]
- 동기 및 증상:
- 변경 전 상태(근거 링크):
- 수정한 파일/함수와 변경 요약:
- 근거가 되는 커밋:
- 실행/테스트 환경:
- PASS/FAIL/HOLD 및 재현 명령:
- 회귀 위험과 반례:
- 남은 문제 및 다음 검증:
```

**운영 원칙:** 실패를 성공으로 소급 표기하지 않는다. 구버전 오류는 삭제하지 않고 새 시각의 정정 항목을 추가한다. 필요 시 원장 길이에 따라 연도·월별 파일로 분할하되, 최초 정본은 이 파일을 유지한다.
