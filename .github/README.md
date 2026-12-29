# Mobile Dive · Wild Builder

[원본 Mobile Dive](https://github.com/PallavAg/mobile-dive)에 한국어 입력 기능을 추가한 독립 포크입니다. 개발 기준은 [`wild` 브랜치](https://github.com/wild-builder/mobile-dive/tree/wild)이고, [`main`](https://github.com/wild-builder/mobile-dive/tree/main)은 원본 업데이트를 보관합니다.

**소리다이브 2.0 안정 버전**은 [빌드 72](https://github.com/wild-builder/mobile-dive/tree/wb-2.0-b72)입니다. 계열별 검증 소스는 [`release/2.0`](https://github.com/wild-builder/mobile-dive/tree/release/2.0)과 [`release/1.0`](https://github.com/wild-builder/mobile-dive/tree/release/1.0)에 보관합니다.

`wild`의 PR은 앱 검사와 저장소 검사를 통과해야 합니다. 병합을 미루려면 초안으로 만들거나 `hold` 라벨을 붙이세요. [자동 병합 대상 및 보류 조건](../Tools/WildBuilder/README.md#pr-필수-검사와-자동-병합)을 확인하세요.

## 한국어 입력

일반 Skydive 통화에서 한국어 문장을 요청하면 입력할 앱을 확인합니다. 별도 받아쓰기 시작어나 종료어가 필요하지 않습니다.

| 사용 환경 | 입력 방식 |
| --- | --- |
| 메모, 카카오톡, 공식 ChatGPT 앱 | 완성형 한글 한 줄을 클립보드로 전달하고 한 번 붙여넣습니다. 기존 클립보드가 바뀌며 iOS가 허용 여부를 물을 수 있습니다. |
| 그 밖의 앱 | 세로 화면의 전체 폭 한국어 표준 두벌식 자판을 확인한 뒤 키를 누릅니다. 한글을 포함한 최대 32자, 분해된 키 80개 이내의 한글·숫자·공백 조합을 지원합니다. |
| 자판을 확인할 수 없는 경우 | 입력을 멈춥니다. 키 입력 실패 후 클립보드로 재시도하지 않습니다. |

ChatGPT에서는 기존 대화 제목을 말하고 한글, 영문, 기호를 섞은 문장을 입력할 수 있습니다. “입력만 해 줘”로 초안을 확인한 뒤 “이제 보내 줘”라고 요청하세요. [사용 방법과 주의사항](../Tools/WildBuilder/SoriDive.md)

예를 들어 “네이버 앱에서 쇼핑 탭을 열고 검색창에 아이폰 18 케이스라고 입력만 해 줘”라고 요청할 수 있습니다. 자판 입력은 [로컬 모의 검색창](../Tests/Flight/ShoppingSimulator/)에서 검사했습니다. 실제 쇼핑 앱의 화면 이동과 인식 결과는 앱 버전에 따라 달라질 수 있습니다.

**통화 중 화면과 음성이 선택한 서비스로 전달됩니다.** 화면에 나타나는 개인정보와 알림에 주의하고 동작을 지켜보세요. 일반 실행에서 메시지 전송이나 주문을 일괄 차단하지 않습니다.

## 개발

- [Wild Builder 빌드 및 원본 업데이트 절차](../Tools/WildBuilder/README.md)
- [매주 월요일 오전 9시 7분(한국 시간) 원본 점검과 동기화 기록](https://github.com/wild-builder/mobile-dive/actions/workflows/weekly-upstream.yml)
- [원본 문서](../README.md)와 [개발 환경 준비](../Docs/Development.md)
- [원본과의 차이](https://github.com/wild-builder/mobile-dive/compare/main...wild)

로컬 빌드 번호는 [BUILD](../Tools/WildBuilder/BUILD)에서 관리합니다. 개발자 계정, 서명 키, 개인 번들 식별자, 기기 데이터와 앱 바이너리는 포크에 포함하지 않습니다. 원본 문서의 TestFlight 링크는 원본 개발팀의 배포판을 가리킵니다.

## 출처

원저작자는 PallavAg입니다. 이 포크는 한국어 입력, 회귀 테스트 및 빌드·동기화 도구를 추가했습니다. Apple, OpenAI 또는 원본 개발팀의 공식 배포판이 아닙니다. [Apache License 2.0](../LICENSE)과 [저작권 및 타사 고지](../NOTICE)를 확인하세요.
