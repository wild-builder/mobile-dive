# 소리다이브 아이콘

실제 앱에는 Wave D를 사용합니다. Xcode의 Icon Composer에서 `iOS/App/AppIcon.icon`을 열면 위쪽 D와 아래쪽 파도 레이어, 밝은 배경과 어두운 배경의 색을 각각 조절할 수 있습니다. 아이콘 마스크는 iOS가 처리합니다.

저장소 루트에서 `bash Tools/WildBuilder/Brand/preview.sh`를 실행하면 Xcode 27에 포함된 Icon Composer로 세 가지 시안과 여섯 가지 홈 화면 스타일을 렌더링합니다. 결과는 `build/SoriDive/Icon-Concepts.png`, `build/SoriDive/Icon-Appearances.png`, `build/SoriDive/Icons/`에 저장됩니다. 대안 두 가지도 `build/SoriDive/Concepts/`에서 Icon Composer 문서로 열 수 있습니다. 미리보기의 색조는 청록색으로 지정했으며 기기에서는 사용자가 고른 색조를 따릅니다. Ripple과 Flow S 시안은 앱에 포함되지 않습니다.

심벌 윤곽을 수정할 때는 앱의 `SoriMark`, 시작 화면의 `LaunchMark` 두 가지 색상, 제어 센터의 `Skydive.symbolset`도 함께 확인합니다. 기존 제어 센터 연결과 호환되도록 리소스 이름과 Ultralight-S, Regular-S, Black-S 글리프를 유지합니다.

## 오프라인 화면 미리보기

저장소 루트에서 `bash Tools/WildBuilder/Brand/capture_ui.sh`를 실행하면 테스트용 iPhone 시뮬레이터로 한국어 화면 8종을 밝은 모드와 어두운 모드에서 각각 캡처합니다. 계정과 음성, 기기 제어는 테스트 대역을 사용합니다. 생성된 `build/SoriDive/SoriDive.html`에는 이미지가 포함되어 있어 인터넷 연결 없이 열 수 있습니다. 장면은 화살표 키나 스와이프로, 화면 모드는 T 키로 변경할 수 있습니다. 새로 캡처하지 않고 갤러리만 다시 만들 때는 `python3 -B Tools/WildBuilder/Brand/preview_ui.py`를 실행하세요.

기본 기기는 iOS 27.3의 iPhone 18 Pro입니다. 설치된 다른 iOS 27 런타임을 사용하려면 `FLIGHT_SIM_RUNTIME`에 해당 시뮬레이터 런타임 식별자를 지정하세요. 실기기 화면이나 개인 대화는 갤러리 입력으로 사용하지 않습니다.
