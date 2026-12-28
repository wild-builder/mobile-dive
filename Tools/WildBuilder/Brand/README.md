# 소리다이브 아이콘

실제 앱에는 Wave D를 사용합니다. Xcode의 Icon Composer에서 `iOS/App/AppIcon.icon`을 열면 위쪽 D와 아래쪽 파도 레이어, 밝은 배경과 어두운 배경의 색을 각각 조절할 수 있습니다. 아이콘 마스크는 iOS가 처리합니다.

저장소 루트에서 `bash Tools/WildBuilder/Brand/preview.sh`를 실행하면 Xcode 27에 포함된 Icon Composer로 세 가지 시안과 여섯 가지 홈 화면 스타일을 렌더링합니다. 결과는 `build/SoriDive/Icon-Concepts.png`, `build/SoriDive/Icon-Appearances.png`, `build/SoriDive/Icons/`에 저장됩니다. 대안 두 가지도 `build/SoriDive/Concepts/`에서 Icon Composer 문서로 열 수 있습니다. 미리보기의 색조는 청록색으로 지정했으며 기기에서는 사용자가 고른 색조를 따릅니다. Ripple과 Flow S 시안은 앱에 포함되지 않습니다.

심벌 윤곽을 수정할 때는 앱의 `SoriMark`, 시작 화면의 `LaunchMark` 두 가지 색상, 제어 센터의 `Skydive.symbolset`도 함께 확인합니다. 기존 제어 센터 연결과 호환되도록 리소스 이름과 Ultralight-S, Regular-S, Black-S 글리프를 유지합니다.
