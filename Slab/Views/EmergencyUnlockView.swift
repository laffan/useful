import SwiftUI

/// Ends a lock early once the unlock passage has been typed out exactly.
/// The passage is shown greyed out; each letter turns solid as it is typed,
/// a wrong letter shows inverted until it is deleted, and the next letter
/// to type is underlined.
struct EmergencyUnlockView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var typing = PassageTyping(passage: UnlockPassage.text)
    @State private var focusRequest = 0

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text(instructions)
                    .foregroundStyle(.secondary)

                passage
                    .font(.title3)
                    .lineSpacing(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                    .overlay {
                        PassageTypingField(typing: $typing, focusRequest: focusRequest, onSubmit: unlock)
                    }

                Text(typing.status)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .accessibilityAddTraits(.updatesFrequently)

                Spacer(minLength: 0)
            }
            .padding(24)
            .navigationTitle("Emergency Unlock")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Unlock Now", action: unlock)
                        .disabled(!typing.isComplete)
                }
            }
        }
        .onAppear { focusRequest += 1 }
        // The lock can run out while the sheet is open.
        .onChange(of: model.isLocked) { _, locked in
            if !locked { dismiss() }
        }
    }

    private var instructions: String {
        let goal = model.offline.isActive ? "To end this lock now and turn the internet back on" : "To end this lock now"
        return "\(goal), type out the passage below exactly. Pasting, dictation and suggestions don't work."
    }

    /// The passage, styled by how far it has been typed.
    private var passage: Text {
        let letters = Array(typing.passage)
        let typedCount = min(typing.typed.count, letters.count)
        let correct = typing.correctCount

        var done = AttributedString(String(letters[0..<correct]))
        done.foregroundColor = Color.primary

        var wrong = AttributedString(String(letters[correct..<typedCount]))
        wrong.foregroundColor = Color(uiColor: .systemBackground)
        wrong.backgroundColor = Color.primary

        var next = AttributedString(typedCount < letters.count ? String(letters[typedCount]) : "")
        next.foregroundColor = Color.primary.opacity(0.3)
        next.underlineStyle = Text.LineStyle(pattern: .solid, color: .accentColor)

        var rest = AttributedString(typedCount + 1 < letters.count ? String(letters[(typedCount + 1)...]) : "")
        rest.foregroundColor = Color.primary.opacity(0.3)

        done.append(wrong)
        done.append(next)
        done.append(rest)
        return Text(done)
    }

    private func unlock() {
        guard typing.isComplete else { return }
        if model.endLockEarly(passage: typing.typed) {
            dismiss()
        }
    }
}
