// SoriDive · Wild Builder
import SwiftUI

extension SoriSharing {
    var notice: String {
        let t = SoriSharing.text
        let who: String
        switch self {
        case .local: return ""
        case .skydive:
            who = t("음성 명령을 처리하기 위해 알림을 포함한 전체 화면, 음성, 작성한 답변과 동작 결과를 OpenAI에 전송합니다.",
                    "To act on your requests, OpenAI receives your entire screen including notifications, your voice, written replies and action results.")
        case let .routed(_, model, _, _, _):
            who = t("명령 처리를 위해 OpenRouter를 통해 음성은 ElevenLabs에, 알림을 포함한 전체 화면과 인식한 문장, 동작 결과는 선택한 모델(\(model))의 처리 업체에 보냅니다. 라우팅 설정에 따라 다른 업체가 처리할 수 있습니다.",
                    "OpenRouter sends voice to ElevenLabs and shares your entire screen, including notifications, transcripts and action results with providers running your selected model (\(model)) to act on requests. Routing settings may select other providers.")
        }
        return who + "\n\n" + t("다른 앱에서 입력과 전송이 가능합니다. 매 통화에 iOS 승인이 필요하며, Settings → Privacy에서 동의를 철회할 수 있습니다.",
                                 "This enables typing and sending in other apps. Each call needs iOS approval. Withdraw consent in Settings → Privacy.")
    }
}

struct SoriPrivacy: View {
    let withdraw: () -> Void
    @AppStorage(SoriSharing.key) private var grant = ""
    private let t = SoriSharing.text
    var body: some View {
        ChoicePage(title: "Privacy") {
            VStack(alignment: .leading, spacing: 12) {
                Label(t("화면과 음성 공유", "Screen and voice sharing"), systemImage: "hand.raised.fill")
                    .font(.headline).foregroundStyle(FlightPalette.ink)
                Text(verbatim: grant.isEmpty
                     ? t("외부 AI에 공유하기 전 동의를 요청합니다.", "You will be asked before sharing with an external AI.")
                     : (grant == "openai.skydive"
                        ? t("OpenAI에 화면과 음성 공유를 허용했습니다.", "Sharing with OpenAI is allowed.")
                        : t("OpenRouter를 통한 공유를 허용했습니다. 수신자가 바뀌면 다시 확인합니다.", "Sharing through OpenRouter is allowed. Changes to recipients require new consent.")))
                    .font(.subheadline).foregroundStyle(FlightPalette.detail)
                    .accessibilityIdentifier("privacy.status")
                if !grant.isEmpty {
                    Button(role: .destructive, action: withdraw) {
                        Text(verbatim: t("공유 동의 철회", "Withdraw consent")).font(.body.weight(.medium)).frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("privacy.revoke")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(18).flightCard()
            SoriPolicyView()
        }
    }
}

struct SoriPolicyView: View {
    struct Paragraph: Decodable { let ko: [String]; let en: [String] }
    private static let policy: [Paragraph] = {
        guard let url = Bundle.main.url(forResource: "SoriPrivacy", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let rows = try? JSONDecoder().decode([Paragraph].self, from: data),
              rows.allSatisfy({ $0.ko.count == 2 && $0.en.count == 2 }) else { return [] }
        return rows
    }()
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(verbatim: SoriSharing.text("소리다이브 개인정보 처리방침", "SoriDive privacy policy"))
                .font(.title2.bold()).accessibilityAddTraits(.isHeader).accessibilityIdentifier("privacy.policy")
            if Self.policy.isEmpty {
                Text(verbatim: SoriSharing.text("처리방침을 열 수 없습니다. TestFlight의 개발자 연락처로 문의하세요.", "Policy unavailable. Use the developer contact in TestFlight."))
            }
            ForEach(Self.policy.indices, id: \.self) { index in
                let row = SoriSharing.korean ? Self.policy[index].ko : Self.policy[index].en
                VStack(alignment: .leading, spacing: 7) {
                    Text(verbatim: row[0]).font(.headline).accessibilityAddTraits(.isHeader)
                    Text(verbatim: row[1]).font(.callout).lineSpacing(4).foregroundStyle(FlightPalette.detail)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}
