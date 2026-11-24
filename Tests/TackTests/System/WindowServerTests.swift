import CoreGraphics
import Testing
@testable import swift_executable

@MainActor
struct WindowServerTests {
    /// A note keeps following its own window once its app is in the background, and hides
    /// under whatever other app's window covers it.
    @Test func windowPicking() {
        func win(_ pid: Int, _ number: Int, x: CGFloat, layer: Int = 0) -> [String: Any] {
            [
                kCGWindowOwnerPID as String: pid, kCGWindowNumber as String: number,
                kCGWindowLayer as String: layer,
                kCGWindowBounds as String: CGRect(x: x, y: 0, width: 100, height: 100)
                    .dictionaryRepresentation,
            ]
        }
        // front to back: a floating note, another app, our app's sheet, our app's document
        let screen = [win(9, 1, x: 0, layer: 3), win(2, 20, x: 200), win(1, 11, x: 400), win(1, 10, x: 600)]

        let front = WindowServer.pick(from: screen, pid: 1, number: nil)
        #expect(front?.number == 11, "no number means the app's frontmost window")
        let doc = WindowServer.pick(from: screen, pid: 1, number: 10)
        #expect(doc?.frame.bounds.minX == 600, "a number follows that window, not the frontmost")
        #expect(
            doc?.frame.covering == [CGRect(x: 200, y: 0, width: 100, height: 100)],
            "only other apps' normal windows cover it: \(String(describing: doc?.frame.covering))")
        #expect(WindowServer.pick(from: screen, pid: 1, number: 99) == nil, "a window that left the screen is no window")
    }

    /// Window lists recorded on a 1440×900 screen: at rest, in the middle of a swipe to the next
    /// desktop, and with Mission Control open.
    @Test func rearrangingIsDetected() {
        func dock(x: CGFloat, y: CGFloat = 0, w: CGFloat = 1440, h: CGFloat = 900, layer: Int = -2_147_483_624) -> [String: Any] {
            [
                kCGWindowOwnerName as String: "Dock", kCGWindowLayer as String: layer,
                kCGWindowBounds as String: CGRect(x: x, y: y, width: w, height: h).dictionaryRepresentation,
            ]
        }
        let app: [String: Any] = [
            kCGWindowOwnerName as String: "Ghostty", kCGWindowLayer as String: 0,
            kCGWindowBounds as String: CGRect(x: 510, y: 25, width: 1440, height: 875).dictionaryRepresentation,
        ]
        let screen = [CGRect(x: 0, y: 0, width: 1440, height: 900)]
        let bar = dock(x: 0, y: 826, h: 74, layer: 20)  // the Dock itself
        #expect(!WindowServer.isRearranging(in: [bar, app, dock(x: 0)], displays: screen), "one wallpaper, where the screen is: at rest")
        let swipe = [app, dock(x: -1556, y: 33, w: 117, h: 97, layer: -2_147_483_603), dock(x: 1640), dock(x: -1368), dock(x: 136)]
        #expect(WindowServer.isRearranging(in: swipe, displays: screen), "wallpapers off the screen's own rect: mid-swipe")
        #expect(WindowServer.isRearranging(in: [dock(x: 1)], displays: screen), "the first pixel of a swipe counts")
        let two = screen + [CGRect(x: 1440, y: 0, width: 1440, height: 900)]
        #expect(!WindowServer.isRearranging(in: [dock(x: 0), dock(x: 1440)], displays: two), "a second screen's wallpaper is at rest too")
        #expect(!WindowServer.isRearranging(in: [dock(x: 300, w: 500, h: 400)], displays: screen), "a Dock window that is no wallpaper says nothing")
        // Mission Control: the wallpaper hasn't moved, but the Dock has a window among the normal ones.
        #expect(WindowServer.isRearranging(in: [app, dock(x: 0, layer: 0), dock(x: 0)], displays: screen), "a normal-level Dock window: Mission Control")
    }
}
