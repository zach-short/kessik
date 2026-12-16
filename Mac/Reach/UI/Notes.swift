import Foundation

extension Conversation {
    var notes: [String] { savedNotes[project.id] ?? [] }

    // A drop and a Note click always carry data, even when the text looks like a request.
    mutating func takeNote(_ text: String) {
        guard !text.trimmed.isEmpty, text.utf8.count <= 8000 else {
            stop("Choose up to 8 KB of test text.")
            return
        }
        stop("Saved in \(project.name) until you quit.")
        if notes.last != text { savedNotes[project.id, default: []].append(text) }
        answer = Answer(project: project.name, literal: text)
    }

    mutating func recall(_ i: Int) {
        guard notes.indices.contains(i) else { stop("Save a note in this project first."); return }
        stop("Saved text in \(project.name).")
        answer = Answer(project: project.name, literal: notes[i])
    }

    mutating func handleNote(_ request: String, _ q: String) -> Bool {
        if ["note this", "note that", "take note of this", "note this line"].contains(q) {
            guard let a = answer else { stop("Drop selected text here or type a note and click Note."); return true }
            takeNote(a.literal ?? a.section ?? a.failure ?? a.body)
            return true
        }
        let raw = request.trimmed
        if let prefix = ["take note of ", "take a note ", "note ", "remember "].first(where: { raw.lowercased().hasPrefix($0) }) {
            takeNote(String(raw.dropFirst(prefix.count)))
            return true
        }
        if ["recall", "my note", "last note", "show my note", "show saved text"].contains(q) {
            recall(notes.count - 1)
            return true
        }
        if let prefix = ["enter in claude: ", "enter in chatgpt: ", "enter in chrome: "].first(where: { raw.lowercased().hasPrefix($0) }) {
            let literal = String(raw.dropFirst(prefix.count))
            let app = Product.allCases.first { prefix.contains($0.rawValue.lowercased()) }
            stop("Review the text before you drag it.")
            answer = Answer(project: project.name, literal: literal, destination: app?.rawValue)
            return true
        }
        if var a = answer, let text = a.literal, q.matches("^(leave out|drop|omit|remove) ") {
            var lines = text.components(separatedBy: "\n")
            let last = ["leave out that line", "omit the last line", "remove the last line"].contains(q)
            let number = last ? lines.count : Int(q.split(separator: " ").last ?? "") ?? 0
            guard (last || q.contains("line ")), number > 0, number <= lines.count, lines.count > 1 else {
                status = "Specify a line number and keep at least one line."
                return true
            }
            lines.remove(at: number - 1)
            a.literal = lines.joined(separator: "\n")
            answer = a
            status = "Updated the preview. The original note is unchanged."
            return true
        }
        let entry = q.matches("^(enter|put|insert|fill) ")
        guard entry || (answer?.literal != nil && q.matches("^(draft for |use |in |to )?(chatgpt|claude|chrome)( instead)?$")) else {
            return false
        }
        guard q.matches(#"^(?:(?:enter|put|insert|fill) (?:it |that |this |the note |my note )?(?:in |into |for |to )?|draft for |use |in |to )?(?:chatgpt|claude|chrome)(?: instead)?$"#),
              let app = Product.allCases.first(where: { q.contains($0.rawValue.lowercased()) }) else {
            stop("Choose one empty Chrome, ChatGPT or Claude test field. Terminal entry is blocked.")
            return true
        }
        guard let text = answer?.literal ?? notes.last else { stop("Save a note in this project first."); return true }
        stop("Review the text before you drag it.")
        answer = Answer(project: project.name, literal: text, destination: app.rawValue)
        return true
    }
}
