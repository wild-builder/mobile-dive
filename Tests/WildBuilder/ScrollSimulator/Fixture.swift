import SwiftUI
import WebKit

@main struct FixtureApp: App {
    var body: some Scene { WindowGroup { Fixture().ignoresSafeArea() } }
}

struct Fixture: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Reader { Reader() }
    func updateUIViewController(_ view: Reader, context: Context) {}
}

final class Reader: UIViewController {
    private var observation: NSKeyValueObservation?
    private let readout = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        let scroll: UIScrollView
        if ProcessInfo.processInfo.arguments.contains("--web") {
            let config = WKWebViewConfiguration()
            config.websiteDataStore = .nonPersistent()
            let web = WKWebView(frame: view.bounds, configuration: config)
            web.autoresizingMask = [.flexibleHeight, .flexibleWidth]
            view.addSubview(web)
            scroll = web.scrollView
            let html = """
            <meta name="viewport" content="width=device-width">
            <style>p{height:180px;border-bottom:1px solid gray}</style>
            """ + (0..<100).map { "<p>로컬 문서 \($0)</p>" }.joined()
            web.loadHTMLString(html, baseURL: nil)
        } else {
            scroll = UIScrollView(frame: view.bounds)
            scroll.autoresizingMask = [.flexibleHeight, .flexibleWidth]
            scroll.contentSize = CGSize(width: 1, height: 20000)
            for i in 0..<100 {
                let row = UILabel(frame: CGRect(x: 12, y: 200 * i, width: 240, height: 60))
                row.text = "테스트 게시물 \(i)"
                scroll.addSubview(row)
            }
            view.addSubview(scroll)
        }
        scroll.contentInsetAdjustmentBehavior = .never
        // A compact middle panel can sit between fixed controls and a bottom
        // sheet. Both permanently intercept a drag whose first contact lands there.
        let cover: CGFloat = ProcessInfo.processInfo.arguments.contains("--panel") ? 0.30 : 0.20
        for bottom in [false, true] {
            let band = UIView()
            band.backgroundColor = .secondarySystemBackground
            band.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(band)
            NSLayoutConstraint.activate([
                band.widthAnchor.constraint(equalTo: view.widthAnchor),
                band.heightAnchor.constraint(equalTo: view.heightAnchor, multiplier: cover),
                band.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                bottom ? band.bottomAnchor.constraint(equalTo: view.bottomAnchor)
                       : band.topAnchor.constraint(equalTo: view.topAnchor)
            ])
        }
        readout.frame = CGRect(x: 16, y: 68, width: 200, height: 40)
        readout.accessibilityIdentifier = "offset"
        readout.isUserInteractionEnabled = false
        view.addSubview(readout)
        observation = scroll.observe(\.contentOffset, options: [.initial, .new]) { [weak self] scroller, _ in
            self?.readout.text = String(Int(scroller.contentOffset.y.rounded()))
        }
    }
}
