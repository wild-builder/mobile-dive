"""Exercise the production Local AI log and OpenRouter confirmation paths offline."""

from pathlib import Path
import subprocess
import tempfile
import unittest


APP = Path(__file__).resolve().parents[2] / "iOS/App"


def swift(source):
    # No app, simulator, microphone or signing account. Use only synthetic text.
    with tempfile.TemporaryDirectory() as scratch:
        subprocess.run(["swift", "-"], cwd=scratch, input="import Foundation\n" + source,
                       text=True, check=True, timeout=45)


class LocalPrivacyTests(unittest.TestCase):
    def test_log_upgrade_redaction_backup_and_removal(self):
        src = (APP / "MindLog.swift").read_text()
        # Replace all app storage paths with a fresh temporary directory.
        log = src[src.index("enum MindLog {"):src.index("    static func vitals()")]
        log = log.replace("URL.applicationSupportDirectory", "URL.currentDirectory()")
        log = log.replace("at: .applicationSupportDirectory,", "at: URL.currentDirectory(),")
        self.assertNotIn("applicationSupportDirectory", log)
        swift(log + r'''
    static func vitals() -> String { "test" }
}
enum FlightReport { static func heading(_ fault: Int?) -> String { "test build" } }
let root = URL.currentDirectory()
let old = root.appending(path: "on-this-iphone.log")
let file = root.appending(path: "on-this-iphone-2.log")
let marker = "한글 입력 123"
try Data(marker.utf8).write(to: old)
MindLog.woke()
let failure = NSError(domain: "example", code: 71, userInfo: [NSLocalizedDescriptionKey: marker])
MindLog.add("typed " + MindLog.size(marker))
MindLog.add("failed " + MindLog.failure(failure))
let read = MindLog.read()
precondition(!FileManager.default.fileExists(atPath: old.path))
precondition(!read.contains(marker))
precondition(read.contains("typed 9 characters") && read.contains("71"))
let flags = try file.resourceValues(forKeys: [.isExcludedFromBackupKey])
precondition(flags.isExcludedFromBackup == true)
MindLog.add("still queued")
MindLog.clear()
precondition(MindLog.read().isEmpty && !FileManager.default.fileExists(atPath: file.path))
MindLog.add("new test")
let after = MindLog.read()
precondition(after.contains("new test") && !after.contains("typed") && !after.contains("queued"))
MindLog.clear()
''')
        phone = (APP / "PhoneMind.swift").read_text().split("    func remove() {", 1)[1].split("// MARK:", 1)[0]
        self.assertIn("MindLog.clear()", phone)
        self.assertNotIn("MindLog.add(", phone)

    def test_confirmation_and_names(self):
        # Run the actual per-response dispatcher and confirmation branch.
        # Only the consent answer, clock, input gate and action sink are doubles.
        src = (APP / "RouterCall.swift").read_text()
        types = src[src.index("    private struct Step {"):src.index("    private func serve(")]
        dispatch = src[src.index("            func act(_ index:"):src.index("            do {\n                for try await piece")]
        branch = src[src.index("        case .confirm(let question):"):src.index("        case .hangUp(let quoted):")]
        swift(r'''
struct Gate { func wait() async -> Bool { true } }
enum Action { case confirm(String), input }
struct Test {
''' + types + r'''
    static func check(_ answer: Bool?) async {
        precondition(Step(name: "한글 입력").kind == "other")
        precondition(Step(name: "type_text").kind == "type_text")
        let gate = Gate(), active = true, now = 1.0, words = ""
        var first = 0.0, answers = 0, moved = 0.0, jumped = false, patience = 0.0, over = false
        var inputs = 0, outcomes = [Outcome]()
        var steps = [Step(name: "confirm"), Step(name: "type_text"), Step(name: "press")]
        func keep() {}
        func consent(_ question: String) async -> Bool { answer == true }
        func carryOut(_ step: Step, words: String, first: Bool, moved: inout Double,
                      jumped: inout Bool, patience: inout Double, over: inout Bool) async -> Outcome {
            func outcome(_ ok: Bool, _ note: String = "") -> Outcome { Outcome(step: step, ok: ok, note: note) }
            switch step.name == "confirm" ? Action.confirm("allow") : .input {
''' + branch + r'''
            case .input: inputs += 1; return outcome(true)
            }
        }
''' + dispatch + r'''
        for index in steps.indices { _ = await act(index) }
        precondition(inputs == (answer == true ? 2 : 0))
        precondition(outcomes.count == 3 && outcomes.allSatisfy { $0.ok == (answer == true) })
    }
}
await Test.check(false)
await Test.check(nil)
await Test.check(true)
''')

    def test_report_sources(self):
        guardrails = {
            "PhoneMind": [r'\($0.row.name)', "answer.text.debugDescription"],
            "PhoneEars": [r'\(guess)', r'\(whole)'],
            "FlightLive": [r'in front: \(name)'],
            "RouterCall": [r'\(step.arguments)', r'\(steps[0].arguments)', r'\(result?.note',
                           r'\(question)', r'\(words)', r'\(trail.words)', "MindLog.brief("],
        }
        for file, prohibited in guardrails.items():
            source = (APP / (file + ".swift")).read_text()
            calls = [line for line in source.splitlines() if "MindLog.add(" in line or "note(" in line]
            self.assertTrue(calls)
            for leak in prohibited:
                self.assertFalse(any(leak in line for line in calls), f"{file} diagnostic contains {leak}")


if __name__ == "__main__":
    unittest.main()
