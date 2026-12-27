# Mobile Dive

Read README.md and Docs/Development.md first. Edit iOS, Tests, Tools and Website. Generated build trees are disposable. Keep the local tunnel scoped, preserve owner consent, foreground checks and sensitive-screen protections. Use offline tests before a device run. Use a physical device, paid service, signing team or release channel only when authorized. Never log or commit credentials, device records, pairing material, personal captures or developer support payloads.

## Code Review Rules

- 한국어로 리뷰합니다. 변경된 줄에 근거해 회귀가 발생하는 동작, 재현 조건과 병합 전에 필요한 수정 또는 검증을 구체적으로 설명합니다. 정적 분석과 실제 기기에서 확인한 결과를 구분합니다.
- `PhoneSession`부터 `FlightLive`와 `FlightDriver`까지 추적합니다. 긴 한국어 문장이 키 단위로 나뉘거나, 자모가 분리되거나, 재시도에서 중복 입력되는 변경을 확인합니다. 입력 직전의 전면 앱·화면 검사가 사라지면 다른 앱으로 입력이 유출될 수 있습니다.
- 메모와 카카오톡만 한 줄 붙여넣기를 허용합니다. 카카오톡 초안 테스트에서 전송·엔터가 실행되거나, 쿠팡·네이버 등에서 자판 인식 실패 후 클립보드로 대체하는 변경을 확인합니다. 일반 통화에서는 전송 차단을 보장하지 않습니다.
- 키보드 경로는 한글이 포함된 최대 32자·80키입니다. 한 줄 입력은 NFC 변환 전후 각각 UTF-8 4096바이트 이내여야 합니다. 변경된 제한과 한글 테스트의 누락을 살펴봅니다. 자동 승인, 병합, 배포는 하지 않습니다.
