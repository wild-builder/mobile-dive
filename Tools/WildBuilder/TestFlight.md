# 소리다이브 2.0 · TestFlight 후보 71

빌드 70은 기존 기능을 비교하는 기준이다. 설치 파일과 프로비저닝 정보는 저장소에 넣지 않는다. TestFlight로 전환하기 전에 기존 본체의 식별자, 키체인 및 페어링 유지를 검증한다. 업데이트와 신규 설치를 구분해 시험한다.

## 배포 적합성 확인

- 같은 iPhone의 개발자 서비스에 연결하기 위해 제한된 로컬 패킷을 같은 기기 쪽으로 돌려보낸다. 개발자 모드와 페어링이 필요하다. [TN3120](https://developer.apple.com/documentation/technotes/tn3120-expected-use-cases-for-network-extension-packet-tunnel-providers)에 따라 Apple에 이 사용 방식과 지원되는 대안을 확인한다. VPN 서비스로 분류하는지도 확인한다.
- 71에서는 전면 앱 확인 실패 시 시스템 보조 프로세스에 종료 신호를 보내는 경로를 제거했다. 자체 연결로 최대 다섯 번 재시도하며 확인할 수 없으면 시작 단계에서 MD-60으로 종료한다. 진행 중인 통화에서는 새 화면을 확인하기 전 입력을 중지한다. CoreDevice HID 기반 제어와 개발자 지원 이미지 준비 경로는 남아 있다. 정식 배포가 허용되는지는 따로 확인한다. [Apple 개발자 계약 3.3.1](https://developer.apple.com/support/terms/apple-developer-program-license-agreement/)
- Codex로 보일 수 있는 로그인 흐름과 Skydive 실시간 연결에 대해 외부 iOS 베타에서 이용해도 되는지 확인한다. [공식 오픈소스 로그인](https://developers.openai.com/siwc/quickstart)에 설명된 Responses API와 현재 통화 연동의 허용 범위를 구분한다. [심사 지침 5.2.2](https://developer.apple.com/app-store/review/guidelines/#intellectual-property)
- 실제 배포할 기능과 데이터 흐름을 심사 노트에 모두 밝힌다. 기본 제공되는 기기 연결 검사만으로 실제 통화 시험을 대체하지 않는다. 개인 계정, 인증 코드, 페어링 자료를 심사 노트에 넣지 않는다. 허용된 심사용 로그인 방법 또는 Apple이 동의한 데모 경로를 확보한다.

## App Store Connect 등록안

| 항목 | 입력안 |
| --- | --- |
| 플랫폼 및 기본 언어 | iOS, 한국어 |
| 이름 | 소리다이브 |
| 영문 이름 | SoriDive |
| SKU 후보 | WB-SORIDIVE-IOS-01 |
| 번들 ID | 빌드 70 본체와 동일한 개발팀의 기존 명시적 식별자 |
| 버전 | 2.0 (71), 업로드 이력 확인 후 확정 |
| 최소 환경 | iOS 27.0, iPhone |
| 내부 그룹 | SoriDive Internal, 최초에는 본인 계정만 추가 |
| 외부 그룹 | SoriDive Preview, 내부 검증이 끝난 뒤 생성. 승인 직후 자동 배포는 끔 |

멤버십과 계약, 등록 권한, 이름·SKU 중복 여부를 먼저 확인한다. 이미 앱 레코드가 있으면 같은 레코드를 쓴다. 피드백 이메일과 심사 담당자 이름·전화·이메일은 계정 소유자가 지정한 실제 연락처를 App Store Connect에만 입력한다. [앱 등록](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-a-new-app/)

## 빌드와 검증

실제 서명 및 업로드 전, 앱·터널과 동일한 App ID 접두사를 가진 Controls의 명시적 식별자와 프로파일을 확인한다. 개발팀이 일치해도 접두사는 다를 수 있다. 본체 첫 키체인 그룹은 로그인과 페어링에 계속 사용한다. 확장에는 통화 상태 그룹 하나만 허용한다.

로컬 git에 설정한 번들 ID와 같은 앱에 맞는 서명된 단축어를 사용한다. 아래는 저장소 루트에서 실행한다. 의존성이 없는 새 환경은 [개발 가이드](../../Docs/Development.md)에 따라 도구를 설치한다. 첫 준비에서 고정된 소스 다운로드가 필요한 경우에만 FLIGHT_FETCH_LOCKED=1을 지정한다.

```bash
python3 -B Tools/WildBuilder/prepare.py --cellular-shortcut "$SIGNED_SHORTCUT"
bash Tools/WildBuilder/testflight_voice.sh
python3 -B Tools/WildBuilder/Web/generate.py --check
make test
make extended
make ui
bash Tests/WildBuilder/sori_faults.sh
bash Tests/WildBuilder/input_check.sh "$(git rev-parse HEAD)"
python3 -B Tests/WildBuilder/control_signing_test.py
python3 -B Tests/WildBuilder/prepare_test.py
```

음성 모듈 준비 스크립트는 고정 버전의 FluidAudio에서 사용하지 않는 LFM3Audio 경로만 제외해 빌드한다. 기존 SDK 캐시와 원본 소스는 수정하지 않는다. 기본 준비를 다시 실행하면 음성 모듈 준비도 다시 실행한다.

Xcode에서 생성된 MobileDive 프로젝트를 열고, 팀·세 대상·버전·서명 권한을 확인한 뒤 Release를 일반 iOS 기기 대상으로 아카이브한다. 무서명 아카이브는 처음 두 검사에만 사용한다.

```bash
python3 -B Tests/WildBuilder/sori_archive.py "$ARCHIVE"
python3 -B Tests/WildBuilder/privacy_test.py --archive "$ARCHIVE"
export WB_BUNDLE_ID="$(git config --local --get wildbuilder.bundleid)"
python3 -B Tests/Flight/archive.py "$ARCHIVE" --previous-ipa "$PRIOR_IPA"
python3 -B Tests/Flight/archive.py "$STORE_IPA" --testflight --previous-ipa "$PRIOR_IPA"
```

일반 App Store Connect 배포 방식으로 내보낸 IPA를 검사한다. Xcode Validate App을 통과시키고, 암호화 기능과 배포 지역에 맞게 [수출 규정](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance/)을 확인한다. 외부 베타로 확장할 빌드는 Internal Only로 올리지 않는다. [Apple 배포 절차](https://developer.apple.com/documentation/xcode/distributing-your-app-for-beta-testing-and-releases)

## 개인정보와 지원 URL

[처리방침](Web/privacy.html)과 [지원](Web/support.html)은 한국어와 영어를 모두 제공한다. 호스팅에는 Web 폴더의 HTML 네 파일만 같은 위치에 올린다. 앱에 포함된 SoriPrivacy.json을 수정하면 generate.py로 다시 생성한다. 공개 전 운영자와 연락처, 제공자별 데이터 보관 및 삭제, 실제 호스팅 업체의 처리방침과 서버 로그를 확인한다. 외부에서 열리는 HTTPS URL을 등록하고 실기기에서 두 언어와 링크를 시험한다. 원작자의 사이트나 임시 설치 페이지는 사용하지 않는다.

## 내부 시험 통과 기준

1. 기존 70의 사용자 데이터를 보존한 업데이트와 이전 페어링 이력이 없는 별도 iPhone에서의 신규 설치를 분리한다. 재로그인이나 재페어링이 발생하면 확장 전에 원인을 확인한다.
2. 공유 동의 취소 시 통화와 셀룰러 단축어가 시작되지 않아야 한다. 외부 AI 로그인 변경과 동의 철회 후 앱에서 다시 동의를 받아야 한다. 매 통화마다 iOS 공유 승인과 중단이 가능해야 한다.
3. Wi-Fi, 셀룰러, 제어 센터, 앱 전환과 잠금, 연결 손실 및 복구를 확인한다. 제어 불능 중 새 터치가 발생하면 배포를 중지한다. 화면과 음성은 별도로 중단되는지 확인한다.
4. 개인정보가 없는 시험 대화에서만 한글·숫자·기호가 섞인 긴 문장을 확인한다. ChatGPT는 먼저 초안과 대화 제목을 확인한 뒤 사용자가 명시적으로 요청한 경우에만 전송한다. 카카오톡은 시험용 나와의 채팅에 입력까지만 확인한다. 결제·주문·외부 전송을 수행하지 않는다.
5. 최초 외부 그룹은 소수 인원에게 이메일로 초대한다. 내부 시험과 외부 심사 승인 전 공개 링크를 생성하지 않는다. [외부 초대 절차](https://developer.apple.com/help/app-store-connect/test-a-beta-version/invite-external-testers/)

## TestFlight 입력 문안

### 베타 설명

소리다이브는 한국어 음성으로 iPhone에서 앱을 열고 문장을 입력하도록 돕습니다. 기기를 연결하려면 처음에 Wi-Fi, 개발자 모드, 페어링 및 로컬 VPN 승인이 필요합니다. 기본 Skydive 통화에는 해당 서비스 사용 권한이 있는 계정이 필요합니다. 공유 중에는 전체 화면과 음성이 OpenAI로 전달됩니다. 민감한 화면을 피하고 동작을 지켜봐 주세요.

### 테스트할 내용

공유 요청을 취소한 다음 다시 통화를 시작해 보세요. 새 메모에 “이번 주 QA 결과를 A/B 표로 비교하고 예산을 10% 늘려 줘!”를 적어 보세요. ChatGPT에서는 시험용 기존 대화에 같은 문장을 입력만 하도록 요청해 보세요. 대화가 정확한지, 중복이나 누락이 없는지, 전송 전에 멈추는지 확인해 주세요. 마지막으로 통화를 종료하고 설정의 개인정보 보호에서 동의를 철회해 보세요. 문제를 알려 주실 때는 개인 화면과 대화 내용 없이 앱 버전, iOS 버전, 단계와 오류 코드만 적어 주세요.

### Beta App Review notes · 초안

SoriDive is an independent iPhone client based on Mobile Dive. It requires iOS 27 or later. Start on trusted Wi-Fi with an unlocked phone. Pair the device, allow local network access, follow the Developer Mode prompts and restart if requested. Check the connection and approve the temporary local VPN. This may interrupt an existing VPN.

The tunnel returns scoped packets to developer services on the same device. The app uses paired developer services for foreground app checks and HID input across apps. If missing, developer support files are retrieved from a community mirror on GitHub or jsDelivr and device identifiers are sent to Apple for authorization. The local tap test verifies the control path only. The optional cellular shortcut temporarily switches cellular data off and back on.

The default service uses an independent sign-in that may display Codex. During Skydive calls, OpenAI receives screen content including notifications, microphone audio, typed replies and action feedback. Other options include OpenRouter with ElevenLabs and a selected model provider, or on-device inference. First use of an external AI requires consent. The user approves iOS screen sharing for each call and can stop the session through the sharing indicator or in SoriDive.

Use a test device without private content. In Notes, ask for a new note with mixed Korean and English text. In the ChatGPT app, select an existing test conversation and request a draft only. Pasting may replace the system clipboard. Stop sharing and withdraw consent in Settings → Privacy. Verify that the next external call asks for consent again.

제출 전 실제 심사용 접근 방법과 기기 사전 준비 조건을 추가하고, 실제 검증된 동작과 일치하는지 확인한다.
