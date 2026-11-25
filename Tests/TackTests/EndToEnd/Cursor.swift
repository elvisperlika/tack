import CoreGraphics
import Foundation

/// The real cursor, driven with system events — what lets the end-to-end tests hover, enter,
/// leave and drag the way a hand does, so every tracking area on the way fires for real.
@MainActor
enum Cursor {
    static var location: CGPoint { CGEvent(source: nil)?.location ?? .zero }

    static func move(to point: CGPoint) { post(.mouseMoved, at: point) }

    /// Along a path in small steps, so the window server sees the way and not a teleport.
    static func glide(to point: CGPoint, steps: Int = 10) async throws {
        let start = location
        for i in 1...steps {
            move(to: start + (point - start) * (CGFloat(i) / CGFloat(steps)))
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    /// Press at `start`, drag in `steps` to `end`, let go. `between` runs after every step, with
    /// the button still down — where a check of what a drag does in flight goes.
    static func drag(
        from start: CGPoint, to end: CGPoint, steps: Int,
        between: @MainActor (CGPoint) async throws -> Void = { _ in }
    ) async throws {
        post(.leftMouseDown, at: start)
        try await Task.sleep(for: .milliseconds(80))
        for i in 1...steps {
            let point = start + (end - start) * (CGFloat(i) / CGFloat(steps))
            post(.leftMouseDragged, at: point)
            try await Task.sleep(for: .milliseconds(25))
            try await between(point)
        }
        post(.leftMouseUp, at: end)
    }

    /// A move with the button held down, from inside `drag`'s `between`: what a hand makes while
    /// it drags, as opposed to a plain move.
    static func dragged(to point: CGPoint) { post(.leftMouseDragged, at: point) }

    private static func post(_ type: CGEventType, at point: CGPoint) {
        CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?
            .post(tap: .cghidEventTap)
    }
}

private func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
private func - (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x - b.x, y: a.y - b.y) }
private func * (a: CGPoint, k: CGFloat) -> CGPoint { CGPoint(x: a.x * k, y: a.y * k) }
