import AppKit
import Testing
@testable import Sequence93

@MainActor
struct SpaceBarMonitorTests {
    private func keyDown(_ characters: String, _ modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent {
        try #require(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: modifiers,
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: characters,
            charactersIgnoringModifiers: characters,
            isARepeat: false,
            keyCode: 0
        ))
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        return window
    }

    @Test func onlyPlainSpaceCounts() throws {
        #expect(SpaceBarMonitor.isUnmodifiedSpace(try keyDown(" ")))
        #expect(SpaceBarMonitor.isUnmodifiedSpace(try keyDown(" ", .capsLock)))
        #expect(!SpaceBarMonitor.isUnmodifiedSpace(try keyDown(" ", .command)))
        #expect(!SpaceBarMonitor.isUnmodifiedSpace(try keyDown("a")))
    }

    @Test func takesSpaceFromAFocusedControl() {
        let window = makeWindow()
        let table = NSTableView()
        window.contentView = table
        window.makeFirstResponder(table)
        #expect(SpaceBarMonitor.shouldTakeKeys(from: window))
    }

    @Test func leavesSpaceToTextBeingEdited() {
        let window = makeWindow()
        let textView = NSTextView()
        window.contentView = textView
        window.makeFirstResponder(textView)
        #expect(!SpaceBarMonitor.shouldTakeKeys(from: window))
    }

    @Test func leavesSpaceToPanels() {
        let panel = NSPanel(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: true)
        panel.isReleasedWhenClosed = false
        #expect(!SpaceBarMonitor.shouldTakeKeys(from: panel))
    }
}
