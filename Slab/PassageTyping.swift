import Foundation

/// The passage typed out in full to end a lock early. It is the same text
/// Snorkle asks for to end its focus mode early
/// (github.com/laffan/snorkle, `blocklist::UNBLOCK_PASSAGE`).
enum UnlockPassage {
    static let text = "The only way to get rid of a temptation is to yield to it. Resist it, and your soul grows sick with longing for the things it has forbidden to itself, with desire for what its monstrous laws have made monstrous and unlawful."
}

/// What has been typed toward a passage. Only typing counts: one character
/// added at the end, or the last one deleted. Any other change (a paste, a
/// drop, dictation, a suggestion, an edit away from the end) is ignored,
/// so the passage has to be typed out letter by letter.
struct PassageTyping {
    let passage: String
    private(set) var typed = ""

    init(passage: String) {
        self.passage = passage
    }

    /// How many characters from the start are typed correctly.
    var correctCount: Int {
        zip(typed, passage).prefix { $0 == $1 }.count
    }

    var isComplete: Bool { typed == passage }

    var status: String {
        if isComplete { return "Done." }
        if correctCount < typed.count { return "A letter is wrong: delete back to it." }
        let remaining = passage.count - typed.count
        return remaining == 1 ? "1 letter to go" : "\(remaining) letters to go"
    }

    /// Applies a text field's proposed edit, which replaces `range` (in
    /// UTF-16 units of the typed text) with `replacement`. Returns whether
    /// the edit was accepted.
    @discardableResult
    mutating func apply(range: NSRange, replacement: String) -> Bool {
        let length = (typed as NSString).length
        guard range.location != NSNotFound, range.location + range.length == length else {
            return false
        }
        if replacement.isEmpty {
            // Delete: only the last character.
            guard let last = typed.last, range.length == String(last).utf16.count else { return false }
            typed.removeLast()
            return true
        }
        // Insert: one character, at the end, up to the passage's length.
        guard range.length == 0,
              replacement.count == 1,
              !replacement.contains(where: \.isNewline),
              typed.count < passage.count else {
            return false
        }
        typed.append(replacement)
        return true
    }
}
