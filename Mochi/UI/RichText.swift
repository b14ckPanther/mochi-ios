import SwiftUI

/// Inline markdown (**bold**, `code`) from the lesson content.
func md(_ s: String) -> AttributedString {
    var a = (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    for run in a.runs where run.inlinePresentationIntent?.contains(.code) == true {
        a[run.range].foregroundColor = .mochiText
        a[run.range].font = .system(.body, design: .monospaced)
    }
    return a
}

/// Paragraphs and code blocks.
struct Blocks: View {
    let blocks: [Block]
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, b in
                switch b.kind {
                case .p:
                    Text(md(b.text)).fixedSize(horizontal: false, vertical: true)
                case .code:
                    CodeBlock(code: b.text)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Read-only code, scrollable sideways, with Python colours.
struct CodeBlock: View {
    let code: String
    /// Wrap long lines instead of scrolling sideways (for one-line calls).
    var wrap = false
    var body: some View {
        Group {
            if wrap {
                Text(Python.highlight(code))
                    .font(.system(.callout, design: .monospaced))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(Python.highlight(code))
                        .font(.system(.callout, design: .monospaced))
                        .textSelection(.enabled)
                        .padding(14)
                }
            }
        }
        .background(Color.codeBackground, in: .rect(cornerRadius: 14, style: .continuous))
        .accessibilityLabel(Text(code))
    }
}

/// A tiny Python highlighter: keywords, builtins, strings, numbers and comments.
enum Python {
    static let keywords: Set<String> = ["def", "return", "for", "in", "if", "elif", "else", "while", "and", "or", "not", "import", "from",
                                        "True", "False", "None", "lambda", "break", "continue", "pass", "is", "with", "as", "class", "yield"]
    static let builtins: Set<String> = ["len", "range", "sorted", "max", "min", "sum", "enumerate", "print", "list", "dict", "set", "Counter", "deque", "abs", "zip", "str", "int"]

    static func highlight(_ code: String) -> AttributedString {
        var out = AttributedString()
        let chars = Array(code)
        var i = 0
        func push(_ s: String, _ color: Color?) {
            var a = AttributedString(s)
            if let c = color { a.foregroundColor = c }
            out += a
        }
        let kw = Color.mochiText, str = Color.good, num = Color(red: 0.55, green: 0.55, blue: 0.95), com = Color.secondary, bi = Color(red: 0.85, green: 0.6, blue: 0.2)
        while i < chars.count {
            let c = chars[i]
            if c == "#" {
                var j = i
                while j < chars.count, chars[j] != "\n" { j += 1 }
                push(String(chars[i ..< j]), com)
                i = j
            } else if c == "\"" || c == "'" {
                var j = i + 1
                while j < chars.count, chars[j] != c, chars[j] != "\n" { j += 1 }
                j = min(j + 1, chars.count)
                push(String(chars[i ..< j]), str)
                i = j
            } else if c.isNumber {
                var j = i
                while j < chars.count, chars[j].isNumber || chars[j] == "." { j += 1 }
                push(String(chars[i ..< j]), num)
                i = j
            } else if c.isLetter || c == "_" {
                var j = i
                while j < chars.count, chars[j].isLetter || chars[j].isNumber || chars[j] == "_" { j += 1 }
                let w = String(chars[i ..< j])
                push(w, keywords.contains(w) ? kw : builtins.contains(w) ? bi : nil)
                i = j
            } else {
                var j = i
                while j < chars.count, !(chars[j].isLetter || chars[j].isNumber || chars[j] == "_" || chars[j] == "#" || chars[j] == "\"" || chars[j] == "'") { j += 1 }
                push(String(chars[i ..< j]), nil)
                i = j
            }
        }
        return out
    }
}
