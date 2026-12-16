import SwiftUI

/// The privacy policy, bundled with the app so it is always readable, even offline.
struct PrivacyView: View {
    private var blocks: [(kind: Character, text: String)] {
        guard let url = Bundle.main.url(forResource: "privacy", withExtension: "md"), let s = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return s.split(separator: "\n").map(String.init).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.map { line in
            if line.hasPrefix("## ") { return ("h", String(line.dropFirst(3))) }
            if line.hasPrefix("# ") { return ("t", String(line.dropFirst(2))) }
            if line.hasPrefix("- ") { return ("l", String(line.dropFirst(2))) }
            return ("p", line)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(blocks.enumerated()), id: \.offset) { _, b in
                    switch b.kind {
                    case "t": Text(b.text).font(.largeTitle.weight(.bold)).accessibilityAddTraits(.isHeader)
                    case "h": Text(b.text).font(.title3.weight(.bold)).padding(.top, 10).accessibilityAddTraits(.isHeader)
                    case "l":
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("•").foregroundStyle(Color.mochiText)
                            Text(md(b.text)).fixedSize(horizontal: false, vertical: true)
                        }
                    default: Text(md(b.text)).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: 680, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
    }
}
