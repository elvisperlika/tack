import AppKit
import Testing
@testable import swift_executable

@MainActor
struct ShortcutRecorderTests {
    @Test func endsOnClickAway() {
        _ = NSApplication.shared  // a window needs the app object, even one that never runs
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 100), styleMask: [.borderless],
            backing: .buffered, defer: false)
        let recorder = ShortcutRecorder(title: "Test")
        recorder.frame = NSRect(x: 0, y: 0, width: 180, height: 30)
        window.contentView?.addSubview(recorder)
        var cancelled = 0
        recorder.onCancel = { cancelled += 1 }
        func click(_ x: CGFloat) -> NSEvent {
            NSEvent.mouseEvent(
                with: .leftMouseDown, location: NSPoint(x: x, y: 10), modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        recorder.start()
        #expect(recorder.handle(click(50)) != nil && cancelled == 0, "a click on the field passes through and keeps listening")
        #expect(recorder.handle(click(300)) != nil && cancelled == 1, "a click anywhere else ends the recording")
        recorder.start()
        let escape = NSEvent(cgEvent: CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: true)!)!
        #expect(recorder.handle(escape) == nil && cancelled == 2, "Esc is swallowed and ends it")
    }
}
