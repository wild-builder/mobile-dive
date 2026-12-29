# 소리다이브 2.0 빌드 74 내부 비교 시험

원본 [Mobile Dive 1.0 빌드 45](https://github.com/PallavAg/mobile-dive/tree/bef38f141ced1b81f2e3dc215d571140e64e5d50)에서 분기했다. 원본의 통화 화면, 자판, 명령 처리, 화면 캡처와 터치 전달을 비교한다. PR #46, #47, #48, #63과 소리다이브의 한글 보완, 셀룰러 자동 단축어는 포함하지 않는다. 실험 결과는 이 브랜치에만 해당한다.

## 배포를 위해 유지한 변경

- 기존 앱과 두 확장의 식별자, 서명 팀, 권한과 키체인 순서를 이전 배포본과 비교한다. 본체의 기본 그룹이 로그인·페어링을 담고 제어 확장은 통화 상태 그룹만 사용한다.
- 앱 표시 이름과 권한 설명, 화면·음성 공유 동의 및 철회, 개인정보 선언, 진단 로그 최소화와 OpenRouter 승인 거절 후 동작 중단을 유지한다.
- 전면 앱 판독에 실패하면 앱 자체 연결만 다시 확인한다. 원본의 시스템 보조 프로세스 종료 경로는 제외했다. 이 제한으로 복구 동작은 원본과 차이가 있다.
- 잠긴 버전의 음성 라이브러리에서 쓰지 않는 모델 로더를 제외한다. 테스트와 배포용 파일은 앱에 넣지 않는다.

## 재현과 검증

저장소의 개발 환경은 [개발 문서](../../Docs/Development.md)를 따른다. 기존 로컬 서명 설정을 이용한다. 빌드 결과와 개발자 식별자, 인증 정보는 커밋하지 않는다.

```sh
python3 -B Tools/WildBuilder/prepare.py
bash Tools/WildBuilder/testflight_voice.sh
make test
make extended
make ui
python3 -B Tests/WildBuilder/local_privacy_test.py
python3 -B Tests/WildBuilder/privacy_test.py
```

Controls 대상은 기존 명시적 프로파일을 사용한다. 이전 IPA와 비교할 때 로컬 환경 변수 WB_BUNDLE_ID를 기존 앱의 번들 ID로 지정한다. 아카이브는 Tests/WildBuilder/sori_archive.py에 경로를 전달하고 Tests/WildBuilder/privacy_test.py에는 --archive 옵션으로 경로를 전달해 검사한다. 내보낸 IPA는 Tests/Flight/archive.py에 --testflight와 --previous-ipa를 전달해 확인한다. 내부 그룹에만 지정한다.

## 기기 확인

앱을 삭제하지 않고 업데이트한 뒤 로그인과 페어링 상태부터 확인한다. 제어가 끊길 때는 앱 실행, 첫 터치, 몇 초 뒤 후속 터치와 입력 단계 중 어디에서 멈췄는지 기록한다. 계산기에서 47 × 29와 이어서 10 더하기를 실행한 뒤 메모에서 새 메모를 만들어 본다. 통화가 끝나면 화면 공유를 중지한다. 비교 기준은 기존 안정 빌드 72다.
