import AppKit
import SwiftUI

struct TranslationTextView: NSViewRepresentable {
    @Binding var text: String
    var isEditable: Bool
    var focusRequest: Int
    var onSubmit: () -> Void
    var onCancel: () -> Void
    var onFocusChange: (Bool) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder

        let textView = SubmitTextView()
        textView.delegate = context.coordinator
        textView.onSubmit = onSubmit
        textView.onCancel = onCancel
        textView.onFocusChange = { [weak coordinator = context.coordinator] focused in
            coordinator?.parent.onFocusChange(focused)
        }
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.backgroundColor = .clear
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainerInset = NSSize(width: 8, height: 8)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.lineFragmentPadding = 0
        textView.font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.string = text

        scrollView.documentView = textView
        context.coordinator.textView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? SubmitTextView else {
            return
        }

        textView.onSubmit = onSubmit
        textView.onCancel = onCancel
        textView.isEditable = isEditable
        textView.isSelectable = true

        if textView.string != text, !context.coordinator.isApplyingText {
            context.coordinator.isApplyingText = true
            let selectedRange = textView.selectedRange()
            textView.string = text
            let location = min(selectedRange.location, (text as NSString).length)
            textView.setSelectedRange(
                NSRange(location: location, length: 0)
            )
            context.coordinator.isApplyingText = false
        }

        guard context.coordinator.lastFocusRequest != focusRequest else {
            return
        }
        context.coordinator.lastFocusRequest = focusRequest
        DispatchQueue.main.async {
            textView.window?.makeFirstResponder(textView)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            textView.window?.makeFirstResponder(textView)
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: TranslationTextView
        weak var textView: SubmitTextView?
        var isApplyingText = false
        var lastFocusRequest = -1

        init(parent: TranslationTextView) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard !isApplyingText,
                  let textView = notification.object as? NSTextView else {
                return
            }
            parent.text = textView.string
        }
    }
}

final class SubmitTextView: NSTextView {
    var onSubmit: (() -> Void)?
    var onCancel: (() -> Void)?
    var onFocusChange: ((Bool) -> Void)?

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted {
            onFocusChange?(true)
        }
        return accepted
    }

    override func resignFirstResponder() -> Bool {
        let accepted = super.resignFirstResponder()
        if accepted {
            onFocusChange?(false)
        }
        return accepted
    }

    override func keyDown(with event: NSEvent) {
        let isTab = event.keyCode == 48
        let hasOption = event.modifierFlags.contains(.option)
        if isTab, !hasOption, !hasMarkedText() {
            if event.modifierFlags.contains(.shift) {
                window?.selectPreviousKeyView(nil)
            } else {
                window?.selectNextKeyView(nil)
            }
            return
        }

        if event.keyCode == 53 {
            if hasMarkedText() {
                super.keyDown(with: event)
            } else {
                onCancel?()
            }
            return
        }

        if event.keyCode == 36 || event.keyCode == 76 {
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if modifiers.contains(.shift) || hasMarkedText() {
                super.keyDown(with: event)
            } else {
                onSubmit?()
            }
            return
        }

        super.keyDown(with: event)
    }
}
