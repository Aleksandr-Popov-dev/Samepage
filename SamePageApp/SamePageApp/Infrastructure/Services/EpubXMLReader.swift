import Foundation

nonisolated final class EpubXMLReader: NSObject, XMLParserDelegate {
    var onStart: ([String], [String: String]) -> Void = { _, _ in }
    var onText: ([String], String) -> Void = { _, _ in }
    var onEnd: ([String]) -> Void = { _ in }

    private var path: [String] = []
    private var root: String?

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

    // В XHTML из EPUB 2 встречается &nbsp; из внешнего DTD. Внешние DTD не загружаем.
    private func xmlData(_ data: Data) -> Data {
        guard data.range(of: Data("&nbsp;".utf8)) != nil,
              let xml = String(data: data, encoding: .utf8) else { return data }
        return Data(xml.replacingOccurrences(of: "&nbsp;", with: "&#160;").utf8)
    }

    // MARK: - XMLParserDelegate

    func parser(
        _ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
        qualifiedName: String?, attributes: [String: String]
    ) {
        guard Task.isCancelled == false else { return parser.abortParsing() }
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
        guard path.last == name else { return parser.abortParsing() }
        onEnd(path)
        path.removeLast()
    }

    func parser(_ parser: XMLParser, foundInternalEntityDeclarationWithName name: String, value: String?) {
        parser.abortParsing()
    }
}
