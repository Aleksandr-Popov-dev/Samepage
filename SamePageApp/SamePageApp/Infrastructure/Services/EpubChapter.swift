import Foundation

nonisolated struct EpubChapter {
    private static let skipped: Set<String> = ["script", "style", "svg", "nav", "noscript", "template"]
    private static let headings: Set<String> = ["h1", "h2", "h3", "h4", "h5", "h6"]
    private static let blocks: Set<String> = Set([
        "p", "div", "section", "article", "li", "br", "blockquote", "pre", "hr", "tr", "td", "dt", "dd"
    ]).union(headings)

    static func parse(_ data: Data, number: Int) throws -> Chapter? {
        let reader = EpubXMLReader(lowercaseTags: true)
        var hasBody = false
        var ignoredDepth: Int?
        var headingDepth: Int?
        var heading = ""
        var documentTitle = ""
        var line = ""
        var text = ""

        func finishLine() {
            let paragraph = normalized(line)
            if paragraph.isEmpty == false {
                if text.isEmpty == false { text.append("\n") }
                text += paragraph
            }
            line = ""
        }

        reader.onStart = { tags, attributes in
            guard let tag = tags.last, ignoredDepth == nil else { return }
            if skipped.contains(tag) || attributes["hidden"] != nil {
                ignoredDepth = tags.count
                return
            }
            guard tags.count >= 2, tags[1] == "body" else { return }
            hasBody = true
            if blocks.contains(tag) { finishLine() }
            if headings.contains(tag), text.isEmpty, heading.isEmpty, headingDepth == nil {
                headingDepth = tags.count
            }
        }
        reader.onText = { tags, value in
            guard ignoredDepth == nil else { return }
            if tags == ["html", "head", "title"] {
                documentTitle += value
            } else if headingDepth != nil {
                heading += value
            } else if tags.count >= 2, tags[1] == "body" {
                line += value
            }
        }
        reader.onEnd = { tags in
            if ignoredDepth != nil {
                if ignoredDepth == tags.count { ignoredDepth = nil }
                return
            }
            if headingDepth == tags.count { headingDepth = nil }
            if let tag = tags.last, blocks.contains(tag) { finishLine() }
        }
        try reader.read(data, root: "html")
        guard hasBody else { throw BookImportError.invalidStructure }
        finishLine()
        guard text.isEmpty == false else { return nil }
        let title = [heading, documentTitle].map(normalized).first { $0.isEmpty == false }
        if let title, let newline = text.firstIndex(of: "\n"), text[..<newline] == title {
            text.removeSubrange(...newline)
        }
        return Chapter(id: number, title: title ?? "Глава \(number)", text: text)
    }

    private static func normalized(_ value: String) -> String {
        var result = ""
        var needsSpace = false
        for scalar in value.unicodeScalars {
            if scalar.properties.isWhitespace {
                needsSpace = result.isEmpty == false
            } else {
                if needsSpace { result.append(" ") }
                result.unicodeScalars.append(scalar)
                needsSpace = false
            }
        }
        return result
    }
}
