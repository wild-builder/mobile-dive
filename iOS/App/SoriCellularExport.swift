// SoriDive · Wild Builder
import SwiftUI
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

struct CellularShortcutExport: View {
    @State private var exporting = false
    @State private var failure = false
    private static let document: ShortcutDocument? = {
        guard let url = Bundle.main.url(forResource: "SoriDiveCellular", withExtension: "dat"),
              let data = try? Data(contentsOf: url), data.starts(with: "AEA1".utf8) else { return nil }
        return ShortcutDocument(data: data)
    }()
    var body: some View {
        if let document = Self.document {
            Button { exporting = true } label: {
                FlightRow(title: LocalizedStringKey(SoriBrand.text("단축어 파일 저장", "Save shortcut file")),
                          note: LocalizedStringKey(SoriBrand.text("파일 앱에서 열고 원래 이름으로 추가하세요.", "Open it in Files and keep its original name.")),
                          icon: "square.and.arrow.down")
            }
            .buttonStyle(RowButton()).accessibilityIdentifier("settings.saveCellularShortcut")
            .fileExporter(isPresented: $exporting, document: document,
                          contentType: ShortcutDocument.readableContentTypes[0],
                          defaultFilename: CellularShortcut.name + ".shortcut") { result in
                if case .failure = result { failure = true }
            }
            .alert(SoriBrand.text("파일을 저장할 수 없어요", "Couldn’t save the shortcut"), isPresented: $failure) {
                Button("OK", role: .cancel) {}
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
                "단축어가 안 열리면 다른 이름 형식을 선택해 보세요. 편집 화면이 열리면 소리다이브로 돌아와 통화 시작을 누르세요. 처음 사용하는 경우에만 파일을 저장해 추가하세요.",
                "If the editor won’t open, try a different name format. Once the editor opens, return to SoriDive and tap Start call. Only save and add the file if you don’t already have the shortcut."
            ))) {
                ShortcutNameRows()
                CellularShortcutExport()
            }
        }
    }
}
