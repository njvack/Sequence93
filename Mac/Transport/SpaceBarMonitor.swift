import AppKit

/// Makes Space play and pause whatever has the focus.
///
/// The Playback menu has Space as its shortcut, but AppKit offers a key with
/// no modifiers to the focused view first. A list, button or slider can use it
/// up before the menu sees it.
final class SpaceBarMonitor {
    private var monitor: Any?

    /// Starts calling `action` for each press of Space. Call once.
    func start(action: @escaping () -> Void) {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard Self.isUnmodifiedSpace(event), let window = event.window, Self.shouldTakeKeys(from: window) else {
                return event
            }
            if !event.isARepeat {
                action()
            }
            return nil
        }
    }

    static func isUnmodifiedSpace(_ event: NSEvent) -> Bool {
        event.charactersIgnoringModifiers == " "
            && event.modifierFlags.isDisjoint(with: [.command, .option, .control, .shift])
    }

    /// Alerts, sheets and panels keep Space for their own buttons, and a text
    /// field being edited keeps it for typing.
    static func shouldTakeKeys(from window: NSWindow) -> Bool {
        if window is NSPanel || window.isSheet || window.attachedSheet != nil {
            return false
        }
        let textView = window.firstResponder as? NSTextView
        return textView?.isEditable != true
    }
}
