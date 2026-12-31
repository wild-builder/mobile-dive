import SwiftUI
import UIKit

// Local fixtures. The send target and Return only advance counters,
// and paste is intercepted without touching the system clipboard.
final class KoreanBox: UITextView {
    override var textInputContextIdentifier: String? { "soridive-grid-draft-79" }
    override var textInputMode: UITextInputMode? {
        UITextInputMode.activeInputModes.first { $0.primaryLanguage?.hasPrefix("ko") == true } ?? super.textInputMode
    }
    var onPaste: (() -> Void)?
    override func paste(_ sender: Any?) { onPaste?() }
}

final class EditorController: UIViewController, UITextViewDelegate {
    let chat = CommandLine.arguments.contains("-chat")
    let box = KoreanBox()
    let spy = UILabel()
    var pasted=0, returned=0, sent=0
    func update() { spy.text = "Send \(sent) Return \(returned) Paste \(pasted)" }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let context = UILabel()
        context.text = chat ? "Self-chat draft • offline" : "New note • offline"
        context.textAlignment = .center
        context.font = .preferredFont(forTextStyle: .headline)
        spy.accessibilityIdentifier = "counts"
        spy.textAlignment = .center
        update()
        box.accessibilityIdentifier = "draft"
        box.autocorrectionType = .no
        box.autocapitalizationType = .none
        box.returnKeyType = chat ? .send : .default
        box.font = .systemFont(ofSize:18)
        box.backgroundColor = .secondarySystemBackground
        box.layer.cornerRadius = 10
        box.delegate = self
        box.onPaste = { [weak self] in self?.pasted += 1; self?.update() }
        let button=UIButton(type:.system)
        button.setTitle("Send",for:.normal)
        button.accessibilityIdentifier = "send"
        button.addTarget(self, action:#selector(send), for:.touchUpInside)
        button.isHidden = !chat
        for v in [context,spy,box,button] {
            view.addSubview(v)
            v.translatesAutoresizingMaskIntoConstraints=false
        }
        NSLayoutConstraint.activate([
            context.topAnchor.constraint(equalTo:view.safeAreaLayoutGuide.topAnchor,constant:8),
            context.centerXAnchor.constraint(equalTo:view.centerXAnchor),
            spy.topAnchor.constraint(equalTo:context.bottomAnchor,constant:12),
            spy.centerXAnchor.constraint(equalTo:view.centerXAnchor),
            box.leadingAnchor.constraint(equalTo:view.leadingAnchor,constant:12),
            box.trailingAnchor.constraint(equalTo:view.trailingAnchor,constant:chat ? -76 : -12),
            box.bottomAnchor.constraint(equalTo:view.keyboardLayoutGuide.topAnchor,constant:-8),
            chat ? box.heightAnchor.constraint(equalToConstant:132) : box.topAnchor.constraint(equalTo:spy.bottomAnchor,constant:20),
            button.centerYAnchor.constraint(equalTo:box.centerYAnchor),
            button.trailingAnchor.constraint(equalTo:view.trailingAnchor,constant:-14)
        ])
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        DispatchQueue.main.asyncAfter(deadline:.now()+0.45) { self.box.becomeFirstResponder() }
    }
    @objc func send() { sent += 1; update() }
    func textView(_ t:UITextView,shouldChangeTextIn r:NSRange,replacementText s:String)->Bool {
        if s.contains(where: { $0.isNewline }) { returned += 1; update();return false }
        return true
    }
}

struct Editor: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> EditorController { EditorController() }
    func updateUIViewController(_ uiViewController: EditorController, context: Context) {}
}
