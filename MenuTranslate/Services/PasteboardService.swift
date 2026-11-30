import AppKit

protocol PasteboardWriting {
    @MainActor
    func copy(_ text: String) -> Bool
}

struct SystemPasteboardWriter: PasteboardWriting {
    @MainActor
    func copy(_ text: String) -> Bool {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string)
    }
}

