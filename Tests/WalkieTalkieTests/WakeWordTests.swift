import XCTest
@testable import WalkieTalkie

/// `WakeWord.question(in:)` and `withoutWakeWord` — what a "Hey Claude"
/// sentence becomes (2026-11-12).
final class WakeWordTests: XCTestCase {

    /// `WT_WAKE_CONFIRM`: on (`base`) unless it says off; a size is passed through.
    func testConfirmIsOnByDefault() {
        XCTAssertEqual(WakeWord.confirm(raw: nil), "base")
        XCTAssertEqual(WakeWord.confirm(raw: " "), "base")
        XCTAssertEqual(WakeWord.confirm(raw: "small"), "small")
        XCTAssertNil(WakeWord.confirm(raw: "off"))
        XCTAssertNil(WakeWord.confirm(raw: "0"))
    }


    func testAnOutcomeIsOneLineBesideTheTriggersName() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("wake-\(UUID().uuidString)/outcomes.jsonl")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        WakeWord.note(id: "20261113-201522-santa-0.82", word: "hey santa", score: 0.82, outcome: "cancelled",
                      after: 2.04, why: "a cancel flick", to: file)
        WakeWord.note(id: nil, word: "hey claude", score: 0.97, outcome: "silent", to: file)
        let lines = try String(contentsOf: file, encoding: .utf8).split(separator: "\n").map {
            try JSONSerialization.jsonObject(with: Data($0.utf8)) as! [String: Any]
        }
        XCTAssertEqual(lines.count, 2)
        XCTAssertEqual(lines[0]["id"] as? String, "20261113-201522-santa-0.82")
        XCTAssertEqual(lines[0]["outcome"] as? String, "cancelled")
        XCTAssertEqual(lines[0]["after"] as? Double, 2.0)
        XCTAssertEqual(lines[1]["outcome"] as? String, "silent")
        XCTAssertNil(lines[1]["id"])
    }

    /// 2026-11-13: never on battery, whatever the switch says.
    func testItNeverListensOnBattery() {
        XCTAssertTrue(WakeWord.listens(enabled: true, onBattery: false))
        XCTAssertFalse(WakeWord.listens(enabled: true, onBattery: true))
        XCTAssertFalse(WakeWord.listens(enabled: false, onBattery: false))
        XCTAssertFalse(WakeWord.listens(enabled: false, onBattery: true))
    }

    /// 2026-11-27: the menu's override lets it listen on battery; never turns a
    /// switched-off wake on.
    func testTheBatteryOverrideListensOnBattery() {
        XCTAssertTrue(WakeWord.listens(enabled: true, onBattery: true, override: true))
        XCTAssertTrue(WakeWord.listens(enabled: true, onBattery: false, override: true))
        XCTAssertFalse(WakeWord.listens(enabled: false, onBattery: true, override: true))
    }

    func testAQuestionOpeningIsTakenOff() {
        XCTAssertEqual(WakeWord.question(in: "I have a question. What port does Grafana use?"),
                       "What port does Grafana use?")
        XCTAssertEqual(WakeWord.question(in: "i have a question, what is PERCLOS"), "what is PERCLOS")
        XCTAssertEqual(WakeWord.question(in: "Am o întrebare: cât e ceasul?"), "cât e ceasul?")
        XCTAssertEqual(WakeWord.question(in: "  I've got a question — why?"), "why?")
    }

    func testTheWakeWordsTailBeforeTheQuestionIsTolerated() {
        XCTAssertEqual(WakeWord.question(in: "Claude, I have a question. Is it raining?"), "Is it raining?")
        XCTAssertEqual(WakeWord.question(in: "Hey Claude I have a question why"), "why")
    }

    func testTheShortQuestionOpening() {
        XCTAssertEqual(WakeWord.question(in: "Question: what time is it in Tokyo?"), "what time is it in Tokyo?")
        XCTAssertEqual(WakeWord.question(in: "Hey Claude, question, why?"), "why?")
        XCTAssertEqual(WakeWord.question(in: "Întrebare: cât e ceasul?"), "cât e ceasul?")
    }

    func testWhatTheLateTakeKeepsOfTheOpeningIsTakenOff() {
        XCTAssertEqual(WakeWord.withoutQuestionRemnant("have a question, what time is it in Tokyo?"), "what time is it in Tokyo?")
        XCTAssertEqual(WakeWord.withoutQuestionRemnant("a question. Why?"), "Why?")
        XCTAssertEqual(WakeWord.withoutQuestionRemnant("What is the time in Tokyo?"), "What is the time in Tokyo?")
        XCTAssertEqual(WakeWord.withoutQuestionRemnant("o întrebare: de ce?"), "de ce?")
    }

    func testATaskIsNotAQuestion() {
        XCTAssertNil(WakeWord.question(in: "Fix the build in petclinic"))
        // Only as the opening: later in the sentence it is a task that mentions one.
        XCTAssertNil(WakeWord.question(in: "Write a test. I have a question about it later."))
        XCTAssertNil(WakeWord.question(in: ""))
        XCTAssertNil(WakeWord.question(in: "Questionable code in the hook, fix it"))
    }

    func testTheWakeWordIsTakenOffATask() {
        XCTAssertEqual(WakeWord.withoutWakeWord("Claude, fix the build"), "fix the build")
        XCTAssertEqual(WakeWord.withoutWakeWord("Hey Claude. Fix the build"), "Fix the build")
        XCTAssertEqual(WakeWord.withoutWakeWord("Fix Claude's hook"), "Fix Claude's hook")
        // A whole word only.
        XCTAssertEqual(WakeWord.withoutWakeWord("Claudette called"), "Claudette called")
    }

    /// 2026-12-05: the chip's phrase.
    func testThePhraseIsTitleCased() {
        XCTAssertEqual(WakeWord.phrase("hey santa"), "Hey Santa")
        XCTAssertEqual(WakeWord.phrase("hey claude"), "Hey Claude")
        XCTAssertEqual(WakeWord.phrase(""), "Hey Claude")
    }

    /// The `Hey Santa...` bar: the measured default until five verdicts are
    /// timed on that power source, then their p90, kept in 0.6…4 s.
    func testTheBarFollowsTheTimedVerdicts() {
        typealias C = WakeWord.ConfirmClock
        XCTAssertEqual(C.span(samples: [], onBattery: false), C.defaultAC)
        XCTAssertEqual(C.span(samples: [0.7, 0.7, 0.7, 0.7], onBattery: true), C.defaultBattery)
        XCTAssertEqual(C.span(samples: [0.6, 0.62, 0.65, 0.7, 0.71, 0.72, 0.75, 0.78, 0.8, 1.9], onBattery: false), 0.8, accuracy: 1e-9)
        XCTAssertEqual(C.span(samples: [0.1, 0.1, 0.1, 0.1, 0.1], onBattery: false), C.floor)
        XCTAssertEqual(C.span(samples: [9, 9, 9, 9, 9], onBattery: true), C.ceiling)

        let suite = "wake-clock-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        for _ in 0..<40 { C.record(2.3, onBattery: true, defaults: defaults) }
        C.record(15, onBattery: true, defaults: defaults)   // a stalled helper is not a decode
        XCTAssertEqual(C.samples(onBattery: true, defaults: defaults).count, C.keep)
        XCTAssertEqual(C.span(onBattery: true, defaults: defaults), 2.3, accuracy: 1e-9)
        XCTAssertEqual(C.span(onBattery: false, defaults: defaults), C.defaultAC, "AC and battery are timed apart")
    }
}
