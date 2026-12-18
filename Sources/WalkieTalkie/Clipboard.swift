import AppKit

/// **Every touch of the general pasteboard, one at a time** (2026-10-09).
///
/// The app crashed at 14:24:51 on the main thread, inside AppKit:
///
///     EXC_BAD_ACCESS — objc_retain → -[NSConcreteMapTable keyEnumerator]
///       → -[_NSPasteboardOwnersCollection handleOwnershipChange]
///       → -[NSPasteboard changeCount] → PasteboardTimeline.tick()
///
/// `changeCount` is not the read-only integer it looks like: when another app
/// has taken the board over, it walks and prunes the set of this process's
/// past owners. The 20 Hz `tick` was doing that on main while a drag-release
/// selection probe (`SelectionCapture.readViaClipboardProbe`, on
/// `selectionQueue`) was doing the same through its own ⌘C wait loop — the ⌘C
/// is exactly the ownership change both of them noticed — and one thread freed
/// an entry the other was enumerating. The log's last line was a drag probe
/// 8 s earlier; the next one died before it could log.
///
/// NSPasteboard is not thread-safe, and this app reaches it from main, from
/// `selectionQueue`, from delivery threads and from a global queue. Confining
/// all of that to main would park the main thread on another app's promised
/// data; a lock costs nothing when uncontended and makes the overlap
/// impossible. Recursive, because `PasteboardTimeline.noteOwnWrite` reads the
/// count from inside a write that already holds it.
///
/// **Never hold it across a sleep or a keystroke** — take it per call.
enum Clipboard {
    private static let lock = NSRecursiveLock()

    static func with<T>(_ body: (NSPasteboard) throws -> T) rethrows -> T {
        lock.lock(); defer { lock.unlock() }
        return try body(NSPasteboard.general)
    }

    /// **Every read of the board's contents, on the main thread** (2026-12-18).
    ///
    /// The app died at 15:57:31 on `selectionQueue`, inside CoreFoundation,
    /// while the drag probe was saving the board before its ⌘C:
    ///
    ///     EXC_BAD_ACCESS — CFGetTypeID → __CFXPCDictionaryApplier
    ///       → _CFXPCCreateXPCObjectFromCFObject
    ///       → -[_CFPasteboardEntry requestDataForPasteboard:generation:…]
    ///       → CFPasteboardCopyData → -[NSPasteboard dataForType:]
    ///       → SelectionCapture.snapshotClipboard()
    ///
    /// No other thread of ours was in pasteboard code — the lock above held.
    /// The other party is AppKit: for **every event the main thread dequeues**
    /// (`-[NSApplication _nextEventMatchingEventMask:…]` →
    /// `_NS_SetBasicPasteTelemetry` → `CFPasteboardSetTelemetry`) it builds a
    /// fresh *paste telemetry* dictionary and swaps it into the general
    /// pasteboard — release the old, retain the new, no lock, no queue. And a
    /// read whose bytes are not yet in this process (`requestDataForPasteboard`,
    /// the round trip to the pasteboard daemon) serialises that same dictionary
    /// into its XPC request without retaining it. A background read plus one
    /// event on main in that instant is a use-after-free in macOS's own code
    /// (26.7.3, read off the disassembly; main was in `sendEvent` with a
    /// window-moved event it had just dequeued). AppKit's unwritten contract is
    /// that the board is *read* on the thread that dequeues events.
    ///
    /// So a read hops to main, where no event can be dequeued under it. The
    /// price is the one 2026-10-09 refused: main waits while another app
    /// supplies promised data — as every app's main thread does on ⌘V.
    /// `changeCount` and the writes never reach that request and stay on the
    /// caller's thread, under the lock (the event tap must not wait on main).
    ///
    /// **Never call it from inside `with` off the main thread** — the caller
    /// would hold the lock main is about to take.
    static func read<T>(_ body: (NSPasteboard) -> T) -> T {
        if Thread.isMainThread { return with(body) }
        return DispatchQueue.main.sync { with(body) }
    }

    static var changeCount: Int { with { $0.changeCount } }

    /// Replace the board with one string — every write this app makes.
    static func write(_ text: String) {
        with { $0.clearContents(); $0.setString(text, forType: .string) }
    }
}
