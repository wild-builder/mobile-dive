// SoriDive · Wild Builder
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The signed shortcut is scoped to this build's bundle ID. It is optional for
/// independent builds. No website, account, clipboard or share URL is needed.
private struct ShortcutDocument: FileDocument {
    static var readableContentTypes: [UTType] { [UTType(filenameExtension: "shortcut") ?? .data] }
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// Anchor the system's Open In menu to the actual SwiftUI button, including
/// when it lives in a settings sheet. Keep the controller alive while open.
@MainActor private final class ShortcutInstaller: NSObject, @MainActor UIDocumentInteractionControllerDelegate {
    weak var anchor: UIView?
    private var controller: UIDocumentInteractionController?

    func present(_ data: Data, format: CellularShortcut.NameFormat) -> Bool {
        guard controller == nil else { return true }
        guard let anchor, anchor.window != nil, !anchor.bounds.isEmpty else { return false }
        // Reuse a private temporary file for the selected name. Never edit the signed bytes or
        // remove the file while the receiving app may still be opening it.
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent(format.title + ".shortcut")
        do {
            try data.write(to: file, options: [.atomic, .completeFileProtection])
        } catch { return false }
        let picker = UIDocumentInteractionController(url: file)
        picker.uti = "com.apple.shortcut"
        picker.delegate = self
        controller = picker
        if picker.presentOpenInMenu(from: anchor.bounds, in: anchor, animated: true) { return true }
        controller = nil
        return false
    }

    func documentInteractionControllerDidDismissOpenInMenu(_ controller: UIDocumentInteractionController) {
        if controller === self.controller { self.controller = nil }
    }
}

private struct ShortcutAnchor: UIViewRepresentable {
    let installer: ShortcutInstaller
    func makeUIView(context: Context) -> UIView { UIView() }
    func updateUIView(_ view: UIView, context: Context) { installer.anchor = view }
}

struct CellularShortcutInstallation: View {
    @AppStorage(CellularShortcut.nameFormatKey) private var format = CellularShortcut.NameFormat.standard
    @AppStorage(CellularShortcut.confirmedFormatKey) private var confirmed = ""
    @State private var installer = ShortcutInstaller()
    @State private var needsFile = false
    @State private var exporting = false
    @State private var failure = false
    private var connected: Bool { confirmed == format.rawValue }
    private let t = SoriBrand.text
    private static let document: ShortcutDocument? = {
        guard let url = Bundle.main.url(forResource: "SoriDiveCellular", withExtension: "dat"),
              let data = try? Data(contentsOf: url), data.starts(with: "AEA1".utf8) else { return nil }
        return ShortcutDocument(data: data)
    }()
    var body: some View {
        if let document = Self.document {
            Button {
                guard !connected else { return }
                needsFile = !installer.present(document.data, format: format)
            } label: {
                if connected {
                    FlightRow(title: LocalizedStringKey(t("단축어 연결 완료", "Shortcut connected")),
                              note: LocalizedStringKey(format.title), icon: "checkmark.circle.fill")
                } else {
                    FlightRow(title: LocalizedStringKey(t("단축어 설치하기", "Install shortcut")),
                              note: LocalizedStringKey(t("‘단축어’에서 열고 추가하세요. 이미 있다면 셀룰러 통화로 확인해요.",
                                                        "Open in Shortcuts and add it. Already added? Start a cellular call to verify.")),
                              icon: "plus.app") { RowArrow(leaves: true) }
                }
            }
            .buttonStyle(RowButton())
            .background(ShortcutAnchor(installer: installer).allowsHitTesting(false))
            .disabled(connected)
            .accessibilityIdentifier("settings.installCellularShortcut")
            .alert(t("파일 앱에서 추가해 주세요", "Use Files to add the shortcut"), isPresented: $needsFile) {
                Button(t("파일에 저장", "Save to Files")) { exporting = true }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(verbatim: t("단축어 열기 메뉴를 사용할 수 없어요. 저장한 파일을 열고 ‘단축어 추가’를 누르세요.",
                                 "Open In is unavailable. Open the saved file and tap Add Shortcut."))
            }
            .fileExporter(isPresented: $exporting, document: document,
                          contentType: ShortcutDocument.readableContentTypes[0],
                          defaultFilename: format.title + ".shortcut") { result in
                if case .failure(let error) = result, (error as? CocoaError)?.code != .userCancelled { failure = true }
            }
            .alert(SoriBrand.text("파일을 저장할 수 없어요", "Couldn’t save the shortcut"), isPresented: $failure) {
                Button("OK", role: .cancel) {}
            }
        }
        ShortcutNameRows()
        recovery
    }

    @ViewBuilder private var recovery: some View {
        if Self.document != nil {
            if connected {
                Button { confirmed = "" } label: {
                    FlightRow(title: LocalizedStringKey(t("단축어 다시 연결", "Reconnect shortcut")),
                              note: LocalizedStringKey(t("단축어를 삭제했다면 설치 버튼을 다시 켜세요.", "Enable installation again if you deleted the shortcut.")),
                              icon: "arrow.clockwise")
                }
                .buttonStyle(RowButton()).accessibilityIdentifier("settings.reconnectCellularShortcut")
            } else {
                Button { exporting = true } label: {
                    FlightRow(title: LocalizedStringKey(t("단축어 파일 저장", "Save shortcut file")),
                              note: LocalizedStringKey(t("목록에 ‘단축어’가 없으면 저장 후 파일 앱에서 여세요.", "If Shortcuts isn’t listed, save and open the file in Files.")),
                              icon: "square.and.arrow.down")
                }
                .buttonStyle(RowButton()).accessibilityIdentifier("settings.saveCellularShortcut")
            }
        }
    }
}

private extension CellularShortcut.NameFormat {
    var label: String {
        switch self {
        case .decomposed: SoriBrand.text("한글 분리형", "Korean (NFD)")
        case .composed: SoriBrand.text("한글 완성형", "Korean (NFC)")
        case .english: SoriBrand.text("영문", "English")
        }
    }
}

struct ShortcutNameRows: View {
    @AppStorage(CellularShortcut.nameFormatKey) private var format = CellularShortcut.NameFormat.standard
    private let t = SoriBrand.text

    private var hint: String {
        switch format {
        case .decomposed:
            t("파일에서 추가한 ‘소리다이브 외출 통화’에 권장해요.", "Recommended for “소리다이브 외출 통화” added from a file.")
        case .composed:
            t("‘소리다이브 외출 통화’를 직접 입력한 경우에 사용하세요.", "For a shortcut you renamed to “소리다이브 외출 통화” by typing.")
        case .english:
            t("단축어 앱에서 기존 이름을 SoriDiveCellular로 바꾸세요.", "Rename the existing shortcut to SoriDiveCellular in Shortcuts.")
        }
    }
    var body: some View {
        FlightRow(title: LocalizedStringKey(t("단축어 이름 형식", "Shortcut name format")),
                  note: LocalizedStringKey(hint), icon: "textformat") {
            Picker(t("단축어 이름 형식", "Shortcut name format"), selection: $format) {
                ForEach(CellularShortcut.NameFormat.allCases, id: \.self) { mode in
                    Text(verbatim: mode.label).tag(mode)
                }
            }
            .labelsHidden().pickerStyle(.menu).tint(FlightPalette.accent)
            .accessibilityIdentifier("settings.shortcutNameFormat")
        }
        if let url = CellularShortcut.url(for: format, destination: .editor) {
            Link(destination: url) {
                FlightRow(title: LocalizedStringKey(t("단축어 이름 확인", "Check shortcut name")),
                          note: LocalizedStringKey(t("통화를 시작하지 않고 단축어 편집 화면만 열어요.", "Open the editor without starting a call.")),
                          icon: "magnifyingglass") { RowArrow(leaves: true) }
            }
            .buttonStyle(RowButton()).accessibilityIdentifier("settings.checkShortcutName")
        }
    }
}

struct ShortcutNameHelp: View {
    let close: () -> Void
    var body: some View {
        FlightPage(title: LocalizedStringKey(SoriBrand.text("단축어 연결", "Cellular shortcut")), close: close) {
            FlightSection(footer: LocalizedStringKey(SoriBrand.text(
                "이미 추가했다면 이름 형식을 확인하세요. 편집 화면이 열리면 소리다이브로 돌아와 통화 시작을 누르세요.",
                "If you already added the shortcut, check its name format. Once the editor opens, return to SoriDive and tap Start call."
            ))) {
                CellularShortcutInstallation()
            }
        }
    }
}
