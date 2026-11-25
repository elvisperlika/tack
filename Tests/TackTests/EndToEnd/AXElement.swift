import ApplicationServices
import CoreGraphics

/// One element of another app's interface, read through Accessibility — how the end-to-end tests
/// see Tack the way VoiceOver does: what is on screen, what it is called, and where it is.
struct AXElement {
    let raw: AXUIElement

    func value(_ attribute: String) -> AnyObject? {
        var value: AnyObject?
        return AXUIElementCopyAttributeValue(raw, attribute as CFString, &value) == .success ? value : nil
    }

    var role: String? { value(kAXRoleAttribute) as? String }
    var label: String { (value(kAXDescriptionAttribute) as? String) ?? (value(kAXTitleAttribute) as? String) ?? "" }
    var children: [AXElement] { ((value(kAXChildrenAttribute) as? [AXUIElement]) ?? []).map(AXElement.init) }
    /// Everything under this element, depth first. Hidden views are not in the tree at all.
    var descendants: [AXElement] { children.flatMap { [$0] + $0.descendants } }

    /// On screen, origin top-left: the same coordinates the cursor is driven in.
    var frame: CGRect? {
        guard let position = value(kAXPositionAttribute), let size = value(kAXSizeAttribute) else { return nil }
        var origin = CGPoint.zero, extent = CGSize.zero
        AXValueGetValue(position as! AXValue, .cgPoint, &origin)  // these two attributes are always AXValues
        AXValueGetValue(size as! AXValue, .cgSize, &extent)
        return CGRect(origin: origin, size: extent)
    }

    @discardableResult func press() -> Bool {
        AXUIElementPerformAction(raw, kAXPressAction as CFString) == .success
    }
}
