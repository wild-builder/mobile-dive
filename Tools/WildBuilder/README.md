# 소리다이브 · SoriDive

**목소리로 움직이는 나의 아이폰.** Wild Builder에서 관리하는 Mobile Dive 기반의 독립 앱입니다. 한국어 환경에서는 소리다이브, 영어 환경에서는 SoriDive로 표시됩니다. Skydive를 기본으로 사용하며 설정에서 OpenRouter와 기기 내 AI도 선택할 수 있습니다.

- [대표 아이콘과 화면 미리보기](Brand/README.md)
- [새 설치 및 업데이트 확인 항목](SoriDive.md)
- [원본 프로젝트](https://github.com/PallavAg/mobile-dive) · [저작권 고지](../../NOTICE) · [라이선스](../../LICENSE)

### 브랜치와 태그

| 이름 | 역할 | 반영 방법 |
| --- | --- | --- |
| `upstream/main` | PallavAg 원본의 최신 커밋 | 읽기 전용으로 사용 |
| `origin/main` | Wild Builder의 원본 사본 | 주간 점검을 통과한 원본 커밋으로만 fast-forward |
| `origin/wild` | 한국어 기능이 있는 기본 브랜치 | 테스트를 마친 변경만 반영 |
| `origin/release/2.0` | 소리다이브 2.0 계열의 검증 소스 | 첫 출시 승인 시 생성하고 이후 해당 계열 태그와 함께 갱신 |
| `origin/release/1.0` | 1.0 계열에서 마지막으로 검증한 소스 | 배포를 결정한 시점에 태그와 함께 갱신 |
| `feature/작업명`, `fix/작업명` | 기능과 수정 작업 | `wild`에서 분기해 같은 저장소의 `wild`로 PR |
| `sync/upstream-날짜-커밋` | 원본 동기화 검토 | `wild`에서 분기해 원본을 병합하고 검증 |
| `wb-1.0-b65` 등 | 검증한 소스 기준점 | 배포 단위의 고정 태그. 기존 태그는 이동하지 않음 |

원본 병합 PR에는 **Create a merge commit**을 사용합니다. 원본 커밋이 `wild`의 조상으로 남아야 다음 동기화 때 이미 반영한 변경을 식별할 수 있습니다. 기능 PR은 독립적으로 squash할 수 있습니다. 장기간 유지하는 `wild`에는 rebase나 강제 푸시를 사용하지 않습니다.

GitHub 규칙으로 `main`, `wild`, `release/*`의 삭제와 강제 푸시를 막습니다. `wild` 변경은 PR을 거치며 혼자서도 병합할 수 있습니다. `wb-*` 태그는 이동하거나 삭제할 수 없습니다.

### 처음 설정

일반 Git 클론에는 다른 사용자의 로컬 설정이 포함되지 않습니다. 새로 받을 때는 다음 명령을 사용합니다. 기존 작업 폴더에서는 `git remote -v`로 확인하면 됩니다.

```sh
git clone -b wild https://github.com/wild-builder/mobile-dive.git
cd mobile-dive
git remote add upstream https://github.com/PallavAg/mobile-dive.git
git remote set-url --push upstream DISABLED
git config --local remote.pushDefault origin
git config --local pull.ff only
git config --local rerere.enabled true
git config --local rerere.autoupdate false
```

### 기능 개발

기능 하나마다 최신 `wild`에서 작업 브랜치를 만듭니다. 예를 들어 한글 입력을 개선할 때는 `feature/korean-input`에서 작업하고, 같은 저장소의 `wild`를 대상으로 PR을 만듭니다. 이미 원격에 있는 브랜치는 `git switch --track origin/feature/korean-input`으로 이어서 작업합니다. 원본 업데이트는 별도 PR로 검토합니다.

```sh
git switch wild
git pull --ff-only origin wild
git switch -c feature/my-change
# 코드를 수정하고 아래 검사를 마친 뒤 변경한 파일만 커밋합니다.
git push -u origin HEAD
gh pr create --repo wild-builder/mobile-dive --base wild --head "$(git branch --show-current)" --fill
```

### PR 필수 검사와 자동 병합

이 저장소의 `wild`에 병합하려면 최신 `wild`를 반영한 PR에서 두 [필수 검사](../../.github/workflows/required-tests.yml)가 모두 성공해야 합니다. GitHub의 [보호 규칙](https://github.com/wild-builder/mobile-dive/rules/30786726)이 수동 병합에도 적용됩니다.

| 검사 | GitHub 호스팅 환경 | 범위 |
| --- | --- | --- |
| SoriDive app | Ubuntu 또는 macOS | 한글 11,172자 변환, 앱별 입력 경로, 터치 결과와 응답 시간 검사 |
| SoriDive repository | Ubuntu | 주간 동기화와 충돌 대응, PR 병합 정책, 한국어 보고서와 알림, 프로젝트 준비와 서명 모의 검사, 릴리즈 브랜치와 태그 |

앱 소스, 앱 테스트, 빌드 도구가 달라지면 macOS에서 `make test`를 실행해 통화와 터치 연결 복구, 정지 화면, 중복 명령, 오디오와 연결을 확인합니다. 한영 오류 문구와 개인정보 검사도 수행합니다. 문서, 웹사이트, 지정된 CI 파일만 바뀌면 Ubuntu에서 공통 검사를 실행합니다. 분류되지 않은 파일은 macOS 검사를 받습니다.

[자동 병합 작업](../../.github/workflows/auto-merge.yml)은 기본 브랜치에 저장된 코드로 검사 결과와 현재 PR의 커밋을 대조합니다. 테스트 작업은 읽기 전용이며 병합 작업에서는 PR의 파일을 실행하지 않습니다.

- 같은 저장소에서 `feature/*`, `fix/*` 또는 주간 작업이 만든 `sync/upstream-날짜-커밋` 브랜치로 PR을 만듭니다. 두 검사가 통과하면 병합 커밋으로 반영합니다. 동기화 PR은 해당 커밋의 한국어 보고서가 필요하고 병합 보류 의견이 있으면 중단합니다.
- **아직 병합하고 싶지 않다면** 초안으로 열거나 `hold` 라벨을 붙입니다. 검토 준비로 전환하거나 라벨을 제거하면 필수 검사가 다시 실행됩니다. 외부 포크와 자동화 설정 변경은 직접 검토하고 병합합니다.
- 변경 요청, 미해결 대화, 진행 중인 Codex 검토, 충돌 또는 검사 이후 변경된 커밋이 있으면 병합하지 않습니다. 검토 대기 시간이 끝나면 사유를 확인하고 [필수 검사](https://github.com/wild-builder/mobile-dive/actions/workflows/required-tests.yml)에서 **Re-run all jobs**를 선택합니다. 일부 작업만 재실행한 결과로는 자동 병합하지 않습니다.
- `wild`가 먼저 갱신됐다면 작업 브랜치에서 `git fetch origin`, `git merge origin/wild`, `git push` 순으로 갱신합니다. 원본 동기화 PR의 후보가 바뀌었다면 두 검사를 다시 통과한 뒤 직접 검토하고 병합합니다.
- 검사 결과와 보류 사유는 [병합 작업 기록](https://github.com/wild-builder/mobile-dive/actions/workflows/auto-merge.yml)에서 확인합니다. 실기기 통화, 서명, TestFlight 배포, `release/*` 및 `wb-*` 갱신은 이 자동화에 포함되지 않습니다.

### GitHub Actions 주간 점검

매주 월요일 오전 9시 7분(한국 시간)에 [Mobile Dive upstream](https://github.com/wild-builder/mobile-dive/actions/workflows/weekly-upstream.yml)이 GitHub 호스팅 Ubuntu에서 실행됩니다. [워크플로](../../.github/workflows/weekly-upstream.yml)는 기본 브랜치 `wild`에서만 동작합니다. 릴리즈 전에는 Actions에서 **Run workflow**를 선택해 `wild`로 한 번 더 실행할 수 있습니다.

1. 읽기 전용 작업에서 임시 저장소의 동기화 시험을 실행하고, 원본과 사본의 이력 및 `wild` 병합 가능 여부를 검사합니다. 최신 상태면 동기화 절차만 종료합니다.
2. 반영할 변경이 있으면 새 작업에서 양쪽 커밋을 재확인하고 `main`만 원본으로 전진시킵니다. 충돌, 이력 분기, 검토 중 커밋 변경, 원본의 워크플로 변경은 자동 처리를 중단합니다. 로그를 확인하고 아래 수동 절차로 검토합니다.
3. `wild`에 반영이 필요하면 `sync/upstream-날짜-커밋`에 두 이력을 보존한 병합 커밋을 올리고 이 포크의 `wild`로 PR을 엽니다. 기존 PR이 있으면 재사용하며 닫힌 PR도 다시 열지 않습니다. PR 생성만 실패하면 브랜치는 남습니다. 권한을 확인하고 같은 원본 커밋으로 재실행하면 재시도합니다.

쓰기 작업은 `contents: write`와 `pull-requests: write`를 사용합니다. PR 생성에는 기본 `GITHUB_TOKEN`을 사용하고, 저장소 전용 `WB_PR_TOKEN` 시크릿을 설정한 경우에만 PR 명령에 그 토큰을 사용합니다. 한국어 보고서를 게시한 다음 별도 작업이 `actions: write`로 검증한 동기화 브랜치에서 필수 검사를 요청합니다. 봇이 생성한 PR도 같은 검사와 병합 정책을 따릅니다.

### 원본에 아직 병합되지 않은 새 PR

주간 점검의 `scan-open-prs` 작업은 원본 `main`에 변경이 없어도 실행됩니다. 이미 검토한 원본 68번까지는 제외하고 69번부터 `main`을 대상으로 열린 PR을 조회합니다. 초안은 검토 준비가 된 뒤에 확인합니다.

- 변경 파일의 Git 해시를 `wild`와 비교하고, iPhone 앱의 변경 줄과 제목에서 한글 입력, 터치·화면 갱신, 연결 복구, 페어링, 음성, 승인·개인정보 보호 등과 관련된 단서를 찾습니다. 원본 PR의 코드를 내려받아 실행하거나 병합하지 않습니다.
- 분류는 [규칙 기반](open_prs.py)입니다. 문서·테스트만 바뀌거나 iPad·디버그 전용인 변경, 키체인 초기화 위험이 있는 변경 등은 추천에서 제외합니다. GitHub가 변경 줄을 생략한 파일과 규칙에서 놓친 개선은 선별되지 않을 수 있습니다. 검토한 PR별 결과는 Actions 실행 요약에 남습니다.
- 후보가 있을 때만 `notify-open-prs`가 원본 PR의 상태와 커밋을 다시 확인합니다. [이 포크의 알림용 PR](https://github.com/wild-builder/mobile-dive/pull/10)에 링크와 한국어 점검 항목을 한 댓글로 묶고 `@boom109`를 멘션합니다. GitHub Mobile의 직접 멘션 알림과 iOS 알림을 허용해야 합니다.
- 이 댓글의 봇 기록으로 중복을 막습니다. 같은 PR은 이후 커밋이 추가돼도 다시 알리지 않습니다. 알림 전 코드가 바뀌면 다음 점검에서 다시 검토합니다. 새 후보가 없으면 댓글을 쓰지 않습니다. 알림용 PR의 댓글은 삭제하거나 잠그지 마세요.

### 한글 입력 검토와 알림

- **Codex**는 저장소의 자동 코드 리뷰 설정과 [검토 지침](../../AGENTS.md)을 사용합니다. 중요한 문제가 발견되면 PR 리뷰에서 확인합니다. 리뷰가 없다는 사실만으로 입력 동작이 안전하다고 판단하지 않습니다.
- **GitHub Actions**는 동기화 PR의 병합 후보와 첫 번째 부모를 비교해 한글 입력 관련 변경과 병합 권고를 한국어 댓글로 남깁니다. 규칙 기반 분석은 Codex 응답과 독립적으로 동작하며 OpenAI API 키를 쓰지 않습니다.
- `korean` 작업은 읽기 전용 Ubuntu 러너에서 후보의 한글 입력 소스 세 파일만 별도로 추출합니다. 네트워크를 차단하고 권한을 낮춘 환경에서 기존 검사를 사용해 11,172자 두벌식 변환, 완성형 한 줄, 길이 한도, 앱별 입력 경로를 시험합니다. 실제 터치, 음성 인식, 붙여넣기와 카카오톡 미전송은 실기기 확인이 필요합니다.
- `notify` 작업은 후보 코드를 실행하지 않습니다. PR의 대상·커밋과 병합 결과를 대조하고 검사 실패도 보고합니다. 같은 커밋의 Codex 리뷰 상태를 최대 2분 기다립니다. 지적 사항이 있거나 상태를 확인할 수 없으면 병합 보류를 권고합니다. 댓글은 작성 시점의 결과입니다. 늦게 끝난 리뷰는 PR에서 확인합니다. 같은 커밋으로 재실행하면 새 댓글을 추가하지 않고 기존 보고서를 갱신합니다. GitHub Mobile의 직접 멘션 알림과 iOS 알림을 허용해야 푸시가 표시됩니다.

GitHub 부하에 따라 실행이 늦어질 수 있습니다. 공개 저장소가 60일 동안 비활성 상태이면 예약이 중지될 수 있으므로 [Actions](https://github.com/wild-builder/mobile-dive/actions)에서 활성화 상태와 실행 기록을 확인합니다.

### 수동으로 원본 확인과 병합

이미 해당 커밋의 자동 PR이 있으면 그 브랜치에서 이어서 검토합니다. 보안·페어링·통화 오류 수정은 우선 검토합니다.

```sh
git switch wild
git pull --ff-only origin wild
bash Tools/WildBuilder/sync.sh --check
```

`--check`는 원격 추적 참조를 갱신하고 메인 사본의 지연, 미반영 커밋, 예상 충돌 경로를 보여 줍니다. 작업 파일과 서버 브랜치를 변경하지 않습니다. Git 2.38 이상을 사용합니다. 충돌 예상 시 종료 코드는 1입니다. 사본이 원본과 갈라졌다면 강제로 덮어쓰지 말고 이력부터 확인합니다.

검사 결과의 **Upstream 뒤에 나온 전체 커밋 SHA**와 변경 내역을 검토합니다. 아래 예시의 값을 그 SHA로 바꾸세요. 사본이 이미 최신이면 `--mirror`는 아무것도 푸시하지 않습니다. GitHub Actions 워크플로 변경이 있으면 자동 갱신이 중단되므로 권한과 동작을 직접 검토합니다.

```sh
reviewed='검토한 원본 커밋의 전체 SHA'
bash Tools/WildBuilder/sync.sh --mirror "$reviewed"
bash Tools/WildBuilder/sync.sh --prepare "$reviewed"
git status
git diff --cached --stat
git diff --cached --check
```

`--prepare`는 검토한 커밋이 원본 및 사본과 모두 일치할 때 깨끗하고 최신인 로컬 `wild`에서 별도 동기화 브랜치를 만듭니다. 새 커밋이 올라왔으면 검토부터 다시 시작합니다. 기존에 같은 원본 커밋을 다루는 브랜치가 있으면 해당 브랜치에서 작업을 이어 갑니다.

병합 커밋과 푸시는 자동으로 하지 않습니다. 충돌이 있으면 양쪽 의도를 검토하고 수정한 파일만 `git add`합니다. 중단하려면 병합이 진행 중일 때 `git merge --abort` 후 `git switch wild`를 실행합니다.

다음 항목을 검토한 후 아래의 검사를 실행합니다.

- `FlightLive.swift`에서 전면 앱과 화면 전환 검사가 각 입력 직전에도 유효한지 확인합니다.
- `PhoneSession.swift`의 한국어 안내와 단일 문장 처리, 중복 요청 처리, 권한 흐름을 비교합니다.
- `Tests/Flight/Session.sh`가 최신 함수 시그니처를 추출하는지 확인합니다. 모의 시험도 실제 처리 경로를 실행해야 합니다.
- `iOS/project.yml`의 대상·권한·SDK 변경을 확인합니다. 원본의 버전 번호와 포크의 배포 번호는 독립적입니다.
- 원본에서 같은 기능을 추가했다면 비교 시험 후 중복된 포크 코드를 줄입니다.

검사를 마친 **동기화 브랜치에서만** 다음 명령을 실행합니다. 원본 저장소로 실수로 PR을 보내지 않도록 대상을 명시합니다.

```sh
git commit -m "Merge upstream main into Wild Builder"
git push -u origin HEAD
gh pr create --repo wild-builder/mobile-dive --base wild --head "$(git branch --show-current)" --fill
```

PR은 일반 병합으로 반영합니다. GitHub에서 `wild`에 직접 **Sync fork**를 실행하면 위 검토 과정이 생략될 수 있습니다. 병합 후에는 `git switch wild`와 `git pull --ff-only origin wild`를 실행합니다. 문제가 있으면 마지막 검증 태그를 기준으로 수정 브랜치를 만듭니다.

### 빌드와 검사

[원본 개발 환경](../../Docs/Development.md)의 Xcode, XcodeGen, Rust 및 iOS 대상이 필요합니다. 본인의 번들 ID를 한 번 로컬 Git 설정에 지정합니다. 예시 값은 실제 서명할 ID로 교체하세요. 기존 설치를 업데이트할 때는 기존 ID와 팀을 유지합니다.

```sh
git config --local wildbuilder.bundleid com.example.my-mobile-dive
make test
bash Tests/WildBuilder/sori_faults.sh
make ui
python3 -B Tests/WildBuilder/prepare_test.py
bash Tests/WildBuilder/sync_test.sh
bash Tests/WildBuilder/weekly_test.sh
python3 -B Tests/WildBuilder/impact_test.py
python3 -B Tests/WildBuilder/notify_test.py
python3 -B Tests/WildBuilder/auto_merge_test.py
python3 -B Tests/WildBuilder/open_prs_test.py
python3 -B Tests/WildBuilder/open_alerts_test.py
bash Tests/WildBuilder/input_check.sh "$(git rev-parse HEAD)"
bash Tests/WildBuilder/release_test.sh
FLIGHT_FETCH_LOCKED=1 python3 Tools/WildBuilder/prepare.py
open build/TestFlight/src/MobileDive.xcodeproj
```

의존성을 받아 둔 뒤에는 `python3 Tools/WildBuilder/prepare.py`로 준비합니다. 이 도구는 원본 준비 절차를 실행하고 생성 폴더의 세 대상에만 번들 ID와 [BUILD](BUILD)를 적용합니다. `WB_BUNDLE_ID`와 `WB_BUILD` 환경 변수로 일회성 재정의도 가능합니다. `--staged`는 이미 준비한 프로젝트의 설정만 다시 생성하므로 소스를 수정한 뒤에는 일반 준비 명령을 사용합니다.

한글 자판 처리 변경 시에는 `bash Tests/Flight/ShoppingSimulator/run.sh`로 격리된 시뮬레이터에서 검사합니다. 배포 전에 세 대상의 빌드 번호가 일치하는지 확인하고 서명된 Release 아카이브를 검사합니다.

```sh
WB_BUNDLE_ID="$(git config --local --get wildbuilder.bundleid)" python3 Tests/Flight/archive.py /path/to/MobileDive.xcarchive
```

### 소리다이브 2.0 릴리즈

`MARKETING_VERSION`은 2.0이며, 첫 개발 빌드는 66입니다. iOS 프로젝트 생성 도구는 앱과 두 확장에 동일한 빌드 번호를 적용합니다. 개인 서명 정보는 계속 로컬에서 관리합니다. 기존 설치의 로그인과 페어링을 유지하려면 팀과 번들 ID를 유지해야 합니다.

`bash Tools/WildBuilder/release.sh --series 2.0 --check`로 원격 상태를 읽습니다. 아직 2.0 브랜치가 없으면 검증한 1.0 기준점을 표시합니다. 2.0 태그만 남은 경우에는 중단합니다.

출시 승인을 받은 뒤 검증한 `wild` 첫 부모 이력의 전체 SHA를 지정해 `bash Tools/WildBuilder/release.sh --series 2.0 --promote "$verified"`를 실행합니다. 새 빌드 번호는 기준점보다 커야 합니다. 도구는 `release/2.0`과 `wb-2.0-b빌드번호` 태그를 한 번에 게시하며 1.0 브랜치와 기존 태그를 유지합니다. 서명, 실기기 배포, TestFlight 업로드 및 GitHub 릴리즈 공개는 각각 별도 결정입니다.

### 1.0 계열 릴리즈

[빌드 65](https://github.com/wild-builder/mobile-dive/tree/wb-1.0-b65)는 실기기 기준점입니다. `wild`에 원본 업데이트나 새 기능을 병합해도 `release/1.0`과 기존 태그는 유지됩니다. 현재 릴리즈와 태그가 일치하는지 다음 명령으로 확인합니다.

```sh
bash Tools/WildBuilder/release.sh --check
```

다음 빌드는 [BUILD](BUILD)를 올려 PR로 병합하고, 배포할 `wild` 커밋에서 다시 빌드하여 검증합니다. 이때 빌드 번호를 환경 변수로 덮어쓰지 않습니다. **배포 기준점을 갱신하기로 결정했을 때만** 해당 커밋의 전체 SHA를 지정합니다.

```sh
verified='검증한 wild 커밋의 전체 SHA'
bash Tools/WildBuilder/release.sh --promote "$verified"
bash Tools/WildBuilder/release.sh --check
git fetch origin --tags
```

도구가 `release/1.0`과 새 태그를 한 번에 푸시합니다. 둘 중 하나라도 실패하면 둘 다 갱신되지 않습니다. 기존 태그를 재사용하거나 빌드 번호를 내릴 수 없습니다. 1.0 이외의 버전은 별도 릴리즈 계열을 준비한 후 전환합니다.

[GitHub Releases](https://github.com/wild-builder/mobile-dive/releases)에서 해당 태그를 선택해 변경점과 실제 검증 범위를 초안으로 작성합니다. 릴리즈 공개와 TestFlight 업로드는 별도 작업입니다. 공개 저장소에는 개인 설정, 인증서, 기기 식별자, 캡처, 생성 폴더와 서명된 앱을 올리지 않습니다.

### 주간 실행 결과 읽기

| Actions 결과 | 확인할 내용 |
| --- | --- |
| `check` 성공, `update` 생략 | 원본과 사본이 같고 `wild`에도 미반영 커밋이 없습니다. |
| `check` 실패 | 로그의 충돌 경로와 변경된 이력을 확인합니다. 원격 사본은 그대로입니다. |
| `update` 실패 | 먼저 `main`과 검토 브랜치가 생성된 위치를 확인합니다. PR 권한 오류가 있으면 저장소의 Actions 설정을 확인하고 최신 `wild`에서 다시 실행합니다. |
| `update` 성공 | 실행 요약의 PR 링크를 확인하고 해당 커밋에서 앱을 검증합니다. 이미 검토한 변경이면 기존 PR이 표시될 수 있습니다. |

자동 PR을 허용해도 이 작업은 PR을 승인하거나 병합하지 않습니다. `wild`와 릴리즈 이력은 별도로 검토합니다.
