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
