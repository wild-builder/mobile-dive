# Wild Builder 관리 방법

### 브랜치와 태그

| 이름 | 역할 | 반영 방법 |
| --- | --- | --- |
| `upstream/main` | PallavAg 원본의 최신 커밋 | 읽기 전용으로 사용 |
| `origin/main` | Wild Builder의 원본 사본 | 원본 커밋으로만 fast-forward |
| `origin/wild` | 한국어 기능이 있는 기본 브랜치 | 테스트를 마친 변경만 반영 |
| `feature/작업명`, `fix/작업명` | 기능과 수정 작업 | `wild`에서 분기해 같은 저장소의 `wild`로 PR |
| `sync/upstream-날짜-커밋` | 원본 동기화 검토 | `wild`에서 분기해 원본을 병합하고 검증 |
| `wb-1.0-b65` 등 | 검증한 소스 기준점 | 배포 단위의 고정 태그. 기존 태그는 이동하지 않음 |

원본 병합 PR에는 **Create a merge commit**을 사용합니다. 원본 커밋이 `wild`의 조상으로 남아야 다음 동기화 때 이미 반영한 변경을 식별할 수 있습니다. 기능 PR은 독립적으로 squash할 수 있습니다. 장기간 유지하는 `wild`에는 rebase나 강제 푸시를 사용하지 않습니다.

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

### 원본 확인과 병합

업데이트가 잦을 때는 매주 한 번, 새 버전을 만들기 전에 한 번 더 확인합니다. 보안·페어링·통화 오류 수정은 우선 검토합니다. 이 포크에는 예약 실행이나 무인 병합을 설정하지 않았습니다.

```sh
git switch wild
git pull --ff-only origin wild
bash Tools/WildBuilder/sync.sh --check
```

`--check`는 원격 추적 참조를 갱신하고 메인 사본의 지연, 미반영 커밋, 예상 충돌 경로를 보여 줍니다. 작업 파일과 서버 브랜치를 변경하지 않습니다. Git 2.38 이상을 사용합니다. 충돌 예상 시 종료 코드는 1입니다. 사본이 원본과 갈라졌다면 강제로 덮어쓰지 말고 이력부터 확인합니다.

업데이트를 반영할 때는 검사 결과에 표시된 **해당 원본 커밋**을 확인하고, 안내된 `git push origin <커밋>:refs/heads/main`으로 사본만 갱신합니다. 이어서 다음 명령을 실행합니다.

```sh
bash Tools/WildBuilder/sync.sh --prepare
git status
git diff --cached --stat
git diff --cached --check
```

`--prepare`는 깨끗하고 최신인 로컬 `wild`에서 별도 동기화 브랜치를 만듭니다. 병합 커밋과 푸시는 자동으로 하지 않습니다. 충돌이 있으면 양쪽 의도를 검토하고 수정한 파일만 `git add`합니다. 중단하려면 병합이 진행 중일 때 `git merge --abort` 후 `git switch wild`를 실행합니다. 같은 이름의 동기화 브랜치가 이미 있다면 그 브랜치에서 이어서 작업합니다.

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
python3 -B Tests/WildBuilder/prepare_test.py
bash Tests/WildBuilder/sync_test.sh
FLIGHT_FETCH_LOCKED=1 python3 Tools/WildBuilder/prepare.py
open build/TestFlight/src/MobileDive.xcodeproj
```

의존성을 받아 둔 뒤에는 `python3 Tools/WildBuilder/prepare.py`로 준비합니다. 이 도구는 원본 준비 절차를 실행하고 생성 폴더의 세 대상에만 번들 ID와 [BUILD](BUILD)를 적용합니다. `WB_BUNDLE_ID`와 `WB_BUILD` 환경 변수로 일회성 재정의도 가능합니다. `--staged`는 이미 준비한 프로젝트의 설정만 다시 생성하므로 소스를 수정한 뒤에는 일반 준비 명령을 사용합니다.

한글 자판 처리 변경 시에는 `bash Tests/Flight/ShoppingSimulator/run.sh`로 격리된 시뮬레이터에서 검사합니다. 배포 전에 세 대상의 빌드 번호가 일치하는지 확인하고 서명된 Release 아카이브를 검사합니다.

```sh
WB_BUNDLE_ID="$(git config --local --get wildbuilder.bundleid)" python3 Tests/Flight/archive.py /path/to/MobileDive.xcarchive
```

빌드 번호를 올릴 때 [BUILD](BUILD)를 변경하고, 검증한 `wild` 커밋에 새 태그를 붙입니다. 공개 저장소에는 개인 설정, 인증서, 기기 식별자, 캡처, 생성 폴더와 서명된 앱을 커밋하지 않습니다.
