import SwiftUI
import UIKit

/// A blank, local search field. Text comes exclusively from taps in the UI test.
final class SearchField: UITextField {
    override var textInputContextIdentifier: String? { "keyboard-grid-test" }
    override var textInputMode: UITextInputMode? {
        let language = CommandLine.arguments.contains("english") ? "en" : "ko"
        return UITextInputMode.activeInputModes.first {
            $0.primaryLanguage?.hasPrefix(language) == true
        } ?? super.textInputMode
    }
}

struct SearchBar: UIViewRepresentable {
    func makeUIView(context: Context) -> UITextField {
        let field = SearchField(frame: .zero)
        field.accessibilityIdentifier = "query"
        field.placeholder = "검색어를 입력하세요"
        field.returnKeyType = .search
        field.borderStyle = .roundedRect
        field.autocapitalizationType = .none
        if CommandLine.arguments.contains("web") { field.keyboardType = .webSearch }
        if CommandLine.arguments.contains("noauto") { field.autocorrectionType = .no }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { field.becomeFirstResponder() }
        return field
    }
    func updateUIView(_ view: UITextField, context: Context) {}
}

@main struct SearchApp: App {
    var body: some Scene {
        WindowGroup {
            if CommandLine.arguments.contains("-draft") {
                Editor().ignoresSafeArea(.keyboard)
            } else {
                VStack {
                    SearchBar().frame(height: 50)
                    Spacer()
                }.padding()
            }
        }
    }
}
