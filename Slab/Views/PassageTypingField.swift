import SwiftUI
import UIKit

/// An invisible text field laid over the passage. It hands every proposed
/// edit to `PassageTyping`, which accepts only typing, and keeps the cursor
/// at the end. Paste and the edit menu are switched off, as are
/// autocorrection, predictive text, smart punctuation and Writing Tools.
struct PassageTypingField: UIViewRepresentable {
    @Binding var typing: PassageTyping
    /// Changing this number moves the keyboard focus to the field.
    var focusRequest: Int
    var onSubmit: () -> Void

    func makeUIView(context: Context) -> TypingOnlyTextField {
        let field = TypingOnlyTextField()
        field.delegate = context.coordinator
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.spellCheckingType = .no
        field.smartQuotesType = .no
        field.smartDashesType = .no
        field.smartInsertDeleteType = .no
        field.inlinePredictionType = .no
        if #available(iOS 18.0, *) {
            field.writingToolsBehavior = .none
        }
        field.keyboardType = .asciiCapable
        field.returnKeyType = .done
        // Nothing of the field shows; the passage above it does.
        field.textColor = .clear
        field.tintColor = .clear
        field.backgroundColor = .clear
        if let drop = field.textDropInteraction {
            field.removeInteraction(drop)
        }
        field.accessibilityLabel = "Type the passage shown"
        return field
    }

    func updateUIView(_ field: TypingOnlyTextField, context: Context) {
        context.coordinator.parent = self
        if field.text != typing.typed {
            field.text = typing.typed
        }
        if context.coordinator.handledFocusRequest != focusRequest {
            context.coordinator.handledFocusRequest = focusRequest
            DispatchQueue.main.async { field.becomeFirstResponder() }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: TypingOnlyTextField, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: PassageTypingField
        var handledFocusRequest = 0

        init(parent: PassageTypingField) {
            self.parent = parent
        }

        func textField(
            _ textField: UITextField,
            shouldChangeCharactersIn range: NSRange,
            replacementString string: String
        ) -> Bool {
            var typing = parent.typing
            if typing.apply(range: range, replacement: string) {
                parent.typing = typing
            }
            // The field never edits itself; it shows what was accepted.
            textField.text = typing.typed
            moveCursorToEnd(textField)
            return false
        }

        func textFieldDidChangeSelection(_ textField: UITextField) {
            moveCursorToEnd(textField)
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            parent.onSubmit()
            return false
        }

        private func moveCursorToEnd(_ field: UITextField) {
            let end = field.endOfDocument
            guard let selection = field.selectedTextRange else { return }
            if !selection.isEmpty || field.compare(selection.start, to: end) != .orderedSame {
                field.selectedTextRange = field.textRange(from: end, to: end)
            }
        }
    }
}

/// A text field with no edit menu: no paste, cut, copy or select, from the
/// menu or from keyboard shortcuts.
final class TypingOnlyTextField: UITextField {
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        false
    }
}
