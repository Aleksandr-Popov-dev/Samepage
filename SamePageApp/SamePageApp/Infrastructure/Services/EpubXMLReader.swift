import Foundation

nonisolated final class EpubXMLReader: NSObject, XMLParserDelegate {
    var onStart: ([String], [String: String]) -> Void = { _, _ in }
    var onText: ([String], String) -> Void = { _, _ in }
    var onEnd: ([String]) -> Void = { _ in }

    private static let namedEntities: [String: String] = [
        "nbsp": "\u{00A0}", "mdash": "—", "ndash": "–", "laquo": "«", "raquo": "»",
        "hellip": "…", "copy": "©", "reg": "®", "trade": "™", "lsquo": "‘", "rsquo": "’",
        "ldquo": "“", "rdquo": "”", "sbquo": "‚", "bdquo": "„", "bull": "•", "middot": "·",
        "deg": "°", "plusmn": "±", "times": "×", "divide": "÷", "para": "¶", "sect": "§",
        "euro": "€", "pound": "£", "cent": "¢", "yen": "¥", "shy": "\u{00AD}",
        "thinsp": "\u{2009}", "ensp": "\u{2002}", "emsp": "\u{2003}", "prime": "′", "Prime": "″",
        "larr": "←", "rarr": "→", "uarr": "↑", "darr": "↓", "frac12": "½", "frac14": "¼",
        "frac34": "¾", "iexcl": "¡", "iquest": "¿", "dagger": "†", "Dagger": "‡"
    ]

    private let lowercaseTags: Bool
    private var path: [String] = []
    private var root: String?

    init(lowercaseTags: Bool = false) {
        self.lowercaseTags = lowercaseTags
    }

    func read(_ data: Data, root expected: String) throws {
        try Task.checkCancellation()
        let parser = XMLParser(data: xmlData(data))
        parser.shouldProcessNamespaces = true
        parser.externalEntityResolvingPolicy = .never
        parser.delegate = self
        let parsed = parser.parse()
        try Task.checkCancellation()
        guard parsed, parser.parserError == nil, root == expected, path.isEmpty else {
            throw BookImportError.invalidStructure
        }
    }

    // Разрешаем типографские сущности EPUB без внешнего DTD. В CDATA текст буквальный.
    private func xmlData(_ data: Data) -> Data {
        guard data.contains(0x26), let xml = String(data: data, encoding: .utf8) else { return data }
        let pattern = #/<!\[CDATA\[[\s\S]*?\]\]>|<!--[\s\S]*?-->|&([A-Za-z][A-Za-z0-9]*);/#
        let prepared = xml.replacing(pattern) { match in
            guard let name = match.1, let symbol = Self.namedEntities[String(name)] else {
                return String(match.0)
            }
            return symbol
        }
        return Data(prepared.utf8)
    }

    // MARK: - XMLParserDelegate

    func parser(
        _ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
        qualifiedName: String?, attributes: [String: String]
    ) {
        guard Task.isCancelled == false else { return parser.abortParsing() }
        let name = lowercaseTags ? name.lowercased() : name
        if path.isEmpty { root = name }
        path.append(name)
        onStart(path, attributes)
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard Task.isCancelled == false else { return parser.abortParsing() }
        onText(path, string)
    }

    func parser(_ parser: XMLParser, foundCDATA data: Data) {
        onText(path, String(decoding: data, as: UTF8.self))
    }

    func parser(
        _ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?
    ) {
        guard path.last == (lowercaseTags ? name.lowercased() : name) else { return parser.abortParsing() }
        onEnd(path)
        path.removeLast()
    }

    func parser(_ parser: XMLParser, foundInternalEntityDeclarationWithName name: String, value: String?) {
        parser.abortParsing()
    }
}
