import XCTest
@testable import WalkieTalkie

/// 🧠 🔽 → over a prompt: Opus / high → Fable / medium → Sonnet / high → Opus / high … (2026-12-09);
/// only a moved ring sends anything, and only this very session's switch is remembered (2026-11-25).
final class ModelSwitchTests: XCTestCase {
    private let tty = "/dev/ttys042"
    private let claude = TerminalBinding.TTYOwner(pid: 4242, started: 1_790_000_000)

    override func setUp() { super.setUp(); ModelSwitch.forgetAll() }
    override func tearDown() { ModelSwitch.forgetAll(); super.tearDown() }

    func testFromOpusTheRingGoesFableSonnetOpusAndRoundAgain() {
        var marked: ModelPick?
        marked = ModelSwitch.flick(marked: marked, session: .opusHigh)
        XCTAssertEqual(marked, .fableMedium)
        marked = ModelSwitch.flick(marked: marked, session: .opusHigh)
        XCTAssertEqual(marked, .sonnetHigh)
        marked = ModelSwitch.flick(marked: marked, session: .opusHigh)
        XCTAssertEqual(marked, .opusHigh, "back on Opus is a pick too: it stays on the chip (2026-12-09)")
        XCTAssertEqual(ModelSwitch.flick(marked: marked, session: .opusHigh), .fableMedium)
    }

    func testASessionAlreadyOnFableStartsFromThere() {
        XCTAssertEqual(ModelSwitch.flick(marked: nil, session: .fableMedium), .sonnetHigh)
        XCTAssertEqual(ModelSwitch.flick(marked: .sonnetHigh, session: .fableMedium), .opusHigh)
        XCTAssertEqual(ModelSwitch.flick(marked: .opusHigh, session: .fableMedium), .fableMedium)
    }

    func testAnUnknownSessionIsOpusHigh() {
        XCTAssertEqual(ModelSwitch.assumed, .opusHigh)
        XCTAssertEqual(ModelSwitch.flick(marked: nil, session: nil), .fableMedium, "every session starts on Opus")
        XCTAssertEqual(ModelSwitch.flick(marked: .fableMedium, session: nil), .sonnetHigh)
        XCTAssertEqual(ModelSwitch.flick(marked: .sonnetHigh, session: nil), .opusHigh)
    }

    func testTheChipRowShowsTheChangeThenTheModel() {
        XCTAssertEqual(ModelSwitch.row(pick: .fableMedium, session: nil, from: .opusHigh), "Opus/high → Fable/med")
        XCTAssertEqual(ModelSwitch.row(pick: .fableMedium, session: nil), "Fable/med")
        XCTAssertEqual(ModelSwitch.row(pick: nil, session: .sonnetHigh), "Sonnet/high", "kept in sight after a switch")
        XCTAssertNil(ModelSwitch.row(pick: nil, session: nil), "never switched: nothing to say")
    }

    func testTheDefaultModelLineIsReadAndPutBack() {
        let text = "{\n  \"env\": {\n    \"model\": \"inner\"\n  },\n  \"model\": \"fable\",\n  \"x\": 1\n}\n"
        XCTAssertEqual(ModelSwitch.defaultModel(in: text), "fable", "the top-level one, not a nested key")
        XCTAssertEqual(ModelSwitch.withDefault("opus", in: text),
                       "{\n  \"env\": {\n    \"model\": \"inner\"\n  },\n  \"model\": \"opus\",\n  \"x\": 1\n}\n")
        XCTAssertNil(ModelSwitch.withDefault("fable", in: text), "already right: nothing written")
    }

    func testNoPickInjectsNothing() {
        XCTAssertEqual(ModelSwitch.commands(for: nil), [])
        // Even right after a switch of that very session: a sentence whose ring was not moved
        // re-sends nothing.
        ModelSwitch.remember(.fableMedium, tty: tty, session: claude)
        XCTAssertEqual(ModelSwitch.commands(for: nil), [])
    }

    func testAPickInjectsModelAndEffort() {
        XCTAssertEqual(ModelSwitch.commands(for: .fableMedium), ["/model fable", "/effort medium"])
        XCTAssertEqual(ModelSwitch.commands(for: .opusHigh), ["/model opus", "/effort high"])
    }

    func testTheSameSessionIsKnown() {
        ModelSwitch.remember(.fableMedium, tty: tty, session: claude)
        XCTAssertTrue(ModelSwitch.knows(tty: tty))
        XCTAssertEqual(ModelSwitch.current(tty: tty, session: claude), .fableMedium)
    }

    func testAReusedTTYOrARestartedClaudeIsUnknown() {
        ModelSwitch.remember(.fableMedium, tty: tty, session: claude)
        let stranger = TerminalBinding.TTYOwner(pid: 5151, started: 1_790_000_900)
        XCTAssertNil(ModelSwitch.current(tty: tty, session: stranger))
        XCTAssertNil(ModelSwitch.current(tty: tty, session: nil), "no claude on the tty now")
        XCTAssertNil(ModelSwitch.current(tty: "/dev/ttys043", session: claude))
        XCTAssertEqual(ModelSwitch.flick(marked: nil, session: ModelSwitch.current(tty: tty, session: stranger)),
                       .fableMedium, "a stranger is a fresh session: Opus, so the first flick is Fable")
    }

    func testAfterARestartNothingIsAssumed() {
        // A fresh app run has an empty memory: no session has a known model.
        XCTAssertFalse(ModelSwitch.knows(tty: tty))
        XCTAssertNil(ModelSwitch.current(tty: tty, session: claude))
        XCTAssertNil(ModelSwitch.current(tty: nil, session: nil), "a spawn has no session yet")
    }

    func testAPickThatCannotBeTiedToItsSessionIsNotKept() {
        ModelSwitch.remember(.fableMedium, tty: tty, session: claude)
        ModelSwitch.remember(.sonnetHigh, tty: tty, session: nil)
        XCTAssertFalse(ModelSwitch.knows(tty: tty))
    }

    func testWhatEachOneSends() {
        XCTAssertEqual(ModelPick.opusHigh.commands, ["/model opus", "/effort high"])
        XCTAssertEqual(ModelPick.fableMedium.commands, ["/model fable", "/effort medium"])
        XCTAssertEqual(ModelPick.sonnetHigh.commands, ["/model sonnet", "/effort high"])
        XCTAssertEqual(ModelPick.sonnetHigh.cliFlags, "--model sonnet --effort high")
        XCTAssertEqual(ModelPick.sonnetHigh.label, "Sonnet/high")
    }
}
