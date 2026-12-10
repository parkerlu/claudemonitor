import AppKit
import ApplicationServices

/// Reads whatever text is selected in the app you were just using.
///
/// Must be called while that app is still frontmost — once we activate, the
/// focused element is our own panel.
enum SelectionReader {

    /// Accessibility first, ⌘C only if that comes back empty.
    static func selectedText() -> String? {
        guard AXIsProcessTrusted() else { return nil }
        if let text = viaAccessibility(), !text.isEmpty { return text }
        return viaCopy()
    }

    // MARK: - Accessibility

    /// Free and instant where it works — no keystroke, no clipboard involvement.
    private static func viaAccessibility() -> String? {
        var focused: CFTypeRef?
        let system = AXUIElementCreateSystemWide()
        guard AXUIElementCopyAttributeValue(
                system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let value = focused,
              CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }

        let element = value as! AXUIElement
        if let selected = string(element, kAXSelectedTextAttribute) { return selected }
        // A focused single-line field with nothing highlighted: its whole value
        // is the obvious thing to have meant.
        return string(element, kAXValueAttribute)
    }

    private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success
        else { return nil }
        let text = value as? String
        return (text?.isEmpty ?? true) ? nil : text
    }

    // MARK: - ⌘C fallback

    /// For apps that expose nothing useful over Accessibility — a selected
    /// Excel cell being the case that prompted this. The clipboard is put back
    /// exactly as it was, so this stays invisible.
    private static func viaCopy() -> String? {
        let pasteboard = NSPasteboard.general
        let saved = snapshot(pasteboard)
        let before = pasteboard.changeCount

        sendCommandC()

        // Poll rather than sleep a fixed amount: usually it lands within a few
        // milliseconds, and waiting the worst case every time would make the
        // hot key feel sluggish.
        var copied: String?
        let deadline = Date().addingTimeInterval(0.25)
        while Date() < deadline {
            if pasteboard.changeCount != before {
                copied = pasteboard.string(forType: .string)
                break
            }
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.01))
        }

        restore(saved, to: pasteboard)
        guard let copied, !copied.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return nil }
        return copied
    }

    private static func sendCommandC() {
        let source = CGEventSource(stateID: .combinedSessionState)
        let c = CGKeyCode(8) // kVK_ANSI_C
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: c, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: c, keyDown: false)
        else { return }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    private static func snapshot(_ pasteboard: NSPasteboard) -> [[NSPasteboard.PasteboardType: Data]] {
        (pasteboard.pasteboardItems ?? []).map { item in
            var contents: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) { contents[type] = data }
            }
            return contents
        }
    }

    private static func restore(_ saved: [[NSPasteboard.PasteboardType: Data]],
                                to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        guard !saved.isEmpty else { return }
        pasteboard.writeObjects(saved.map { contents in
            let item = NSPasteboardItem()
            for (type, data) in contents { item.setData(data, forType: type) }
            return item
        })
    }
}
