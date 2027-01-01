// SoriDive · Inspect the last call and share only aggregate typing measurements.
import SwiftUI
import UniformTypeIdentifiers

struct SoriTypingPage: View {
    private let store = SoriTypingArchive.shared
    @State private var copied = false
    @State private var confirm = false
    @State private var turnOff = false

    var body: some View {
        ChoicePage(title: "Korean typing diagnostics") {
            if store.storageError {
                Label("Could not access the saved summary. Unlock this iPhone and try again.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(FlightPalette.warning).font(.subheadline)
            }
            if let report = store.latest, store.enabled {
                overview(report)
                actions(report)
                if !report.lines.isEmpty {
                    FlightSection(title: "Input requests",
                                  footer: "A slowdown counts a switch to 85 ms due to a delay. Mandatory waits are counted separately.", inset: 18) {
                        ForEach(report.lines.indices.reversed(), id: \.self) { index in
                            SoriTypingDetail(number: report.requests - report.lines.count + index + 1,
                                             line: report.lines[index])
                        }
                    }
                }
            } else {
                VStack(spacing: 16) {
                    Image(systemName: "keyboard").font(.largeTitle).foregroundStyle(FlightPalette.accent)
                    Text(store.enabled ? "After a Skydive call, this page shows how fast the Korean keyboard responded." :
                            "Storage is off. Future calls will not be recorded.")
                        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("typing.empty")
                }
                .padding(28).frame(maxWidth: .infinity).flightCard()
            }
            storage
        }
        .confirmationDialog(turnOff ? "Turn off diagnostics and delete the summary?" : "Delete the saved summary?",
                            isPresented: $confirm, titleVisibility: .visible) {
            Button(turnOff ? "Turn off and delete" : "Delete summary", role: .destructive) {
                if turnOff { store.setEnabled(false) } else { store.clear() }
                copied = false
            }.accessibilityIdentifier("typing.confirm")
            Button("Cancel", role: .cancel) {}
        }
    }

    private func overview(_ report: SoriTypingReport) -> some View {
        let rate = report.charactersPerSecond
        let count = report.lines.count
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Last Skydive call", systemImage: "waveform")
                Spacer()
                Text(report.ended, format: .dateTime.month().day().hour().minute())
            }.font(.footnote).foregroundStyle(FlightPalette.detail)
            if let rate {
                let speed = rate.formatted(.number.precision(.fractionLength(2)))
                Text(verbatim: SoriBrand.text("\(speed)자/초", "\(speed) chars/s"))
                    .font(.largeTitle.weight(.semibold)).monospacedDigit().foregroundStyle(FlightPalette.accent)
                    .minimumScaleFactor(0.7).accessibilityIdentifier("typing.speed")
                let duration = (Double(report.elapsedMS) / 1000).formatted(.number.precision(.fractionLength(2)))
                Text(verbatim: SoriBrand.text("자판 전달 완료 \(report.completed.count)건 · \(report.characters)자 · \(duration)초",
                                            "Keyboard completed · \(report.completed.count) requests · \(report.characters) chars · \(duration)s"))
                    .font(.subheadline.weight(.medium))
                Text("Speed covers completed keyboard requests from first tap to last receipt. It excludes pastes and interrupted requests. Receipts do not confirm the text on screen.")
                    .font(.footnote).foregroundStyle(FlightPalette.detail).lineSpacing(2)
            } else if count == 0 {
                Text("No Korean input request reached the typing service during this call.")
                    .accessibilityIdentifier("typing.none")
            } else {
                Text(verbatim: SoriBrand.text("속도를 계산할 수 있는 자판 입력이 없습니다.", "No completed keyboard entry to measure."))
            }
            if report.requests > count {
                Text(verbatim: SoriBrand.text("총 \(report.requests)건 중 최근 \(count)건 기준", "Showing the last \(count) of \(report.requests) requests"))
                    .font(.footnote).foregroundStyle(FlightPalette.detail)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(18).frame(maxWidth: .infinity, alignment: .leading).flightCard()
    }

    private func actions(_ report: SoriTypingReport) -> some View {
        FlightSection(footer: "Paste the summary into a chat for analysis. Copy replaces the clipboard on this iPhone. Nothing is sent automatically.") {
            Button {
                UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: report.summary]],
                                             options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(600)])
                copied = true
            } label: {
                FlightRow(title: copied ? "Copied" : "Copy summary", icon: copied ? "checkmark" : "doc.on.doc") {}
            }
            .buttonStyle(RowButton()).accessibilityIdentifier("typing.copy")
            .task(id: copied) {
                guard copied else { return }
                do { try await Task.sleep(for: .seconds(2)); copied = false } catch {}
            }
            ShareLink(item: report.summary) {
                FlightRow(title: "Share summary", icon: "square.and.arrow.up") {}
            }.buttonStyle(RowButton()).accessibilityIdentifier("typing.share")
        }
    }

    private var storage: some View {
        FlightSection(footer: "Only the last Skydive call is kept on this iPhone, up to 12 requests. No typed text, voice, screen or app names are stored.") {
            Switch(title: "Save the last call", icon: "internaldrive",
                   on: Binding(get: { store.enabled }, set: { value in
                if !value && store.latest != nil { turnOff = true; confirm = true }
                else { store.setEnabled(value) }
            })).accessibilityIdentifier("typing.save")
            if store.latest != nil || store.storageError {
                Button { turnOff = false; confirm = true } label: {
                    FlightRow(title: "Delete summary", icon: "trash") {}.foregroundStyle(FlightPalette.stop)
                }.buttonStyle(RowButton()).accessibilityIdentifier("typing.clear")
            }
        }
    }
}

private struct SoriTypingDetail: View {
    let number: Int
    let line: SoriTypingLine

    private var route: String {
        switch line.route {
        case .keyboard: SoriBrand.text("화면 자판", "Keyboard")
        case .paste: SoriBrand.text("붙여넣기", "Paste")
        case .blocked: SoriBrand.text("입력 전 중지", "Stopped before typing")
        }
    }

    var body: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 12) {
                if let issue = line.issue {
                    Text(issue.guidance).font(.subheadline).foregroundStyle(FlightPalette.warning)
                }
                if line.taps > 0 {
                    if let pct = line.fastPercent {
                        measure("Fastest stage", pct.formatted(.number.precision(.fractionLength(1))) + "%")
                    }
                    measure("Slowdowns", String(line.slowdowns))
                    measure("Returns to fastest stage", String(line.recoveries))
                    measure("Longest run at fastest stage", String(line.longestFastRun))
                    let avg = Double(line.totalReceiptMS) / Double(line.taps)
                    measure("Average and longest response", "\(Int(avg.rounded())) / \(line.longestReceiptMS) ms")
                    Divider()
                    Text("Extra wait after each tap").font(.subheadline.weight(.semibold))
                    measure("0 ms", String(line.noWait))
                    measure("25 ms", String(line.shortWait))
                    measure("45 ms", String(line.warmup))
                    measure("85 ms", String(line.cautious))
                    Divider()
                    Text("Reasons for the 85 ms wait").font(.subheadline.weight(.semibold))
                    measure("Keyboard transitions and final keys", String(line.boundary))
                    measure("Foreground and keyboard checks", String(line.verification))
                    measure("Touch response", String(line.receipt))
                    measure("Next key preparation", String(line.nextKey))
                } else if line.issue == nil {
                    Text(verbatim: SoriBrand.text("붙여넣기는 속도 측정에서 제외합니다.", "Pasting is excluded from speed measurements."))
                }
            }.padding(.top, 12).font(.footnote)
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: "#\(number)  \(route) · " + (line.issue == nil ? SoriBrand.text("전달 완료", "Delivered") : SoriBrand.text("미완료", "Incomplete")))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(line.issue == nil ? FlightPalette.ink : FlightPalette.warning)
                if line.characters > 0 {
                    Text(verbatim: detail).font(.footnote).monospacedDigit().foregroundStyle(FlightPalette.detail)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .tint(FlightPalette.accent).padding(18)
    }

    private var detail: String {
        var fields = [SoriBrand.text("요청 \(line.characters)자", "\(line.characters) chars requested")]
        if line.taps > 0 {
            fields.append(SoriBrand.text("\(line.taps)타", "\(line.taps) taps"))
            let d = (Double(line.elapsedMS) / 1000).formatted(.number.precision(.fractionLength(2)))
            fields.append(SoriBrand.text("\(d)초", "\(d)s"))
        }
        if let cps = line.charactersPerSecond {
            let speed = cps.formatted(.number.precision(.fractionLength(2)))
            fields.append(SoriBrand.text("\(speed)자/초", "\(speed) chars/s"))
        }
        return fields.joined(separator: " · ")
    }

    private func measure(_ label: LocalizedStringKey, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).foregroundStyle(FlightPalette.detail).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Text(verbatim: value).monospacedDigit().fontWeight(.medium)
        }.accessibilityElement(children: .combine)
    }
}
