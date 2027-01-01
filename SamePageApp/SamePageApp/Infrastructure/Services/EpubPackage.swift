import Foundation

nonisolated struct EpubPackage {
    let title: String
    let author: String
    let language: String
    var description: String?
    let translator: String?
    let publicationYear: Int?
    let coverPath: String?
    let documents: [String]

    init(archive: EpubArchive) throws {
        let path = try Self.packagePath(in: archive)
        let reader = EpubXMLReader()
        var title = ""
        var contributors: [(name: String, id: String?, role: String?, creator: Bool)] = []
        var roles: [String: String] = [:]
        var metadata: [String: String] = [:]
        var year: Int?
        var annotation: String?
        var language = ""
        var field = ""
        var manifest: [String: (href: String, mediaType: String?)] = [:]
        var coverID: String?
        var legacyID: String?
        var spine: [String] = []
        var invalid = false

        reader.onStart = { tags, attributes in
            guard tags.count == 3 else { return }
            switch (tags[1], tags[2]) {
            case ("metadata", _):
                if tags[2] == "meta", attributes["name"] == "cover" {
                    legacyID = attributes["content"]
                }
                metadata = attributes
                field = ""
            case ("manifest", "item"):
                guard let id = attributes["id"], id.isEmpty == false,
                      let href = attributes["href"], manifest[id] == nil else {
                    invalid = true
                    return
                }
                let mediaType = attributes["media-type"]?.prefix { $0 != ";" }
                    .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if attributes["properties"]?.split(whereSeparator: { $0.isWhitespace }).contains("cover-image") == true {
                    coverID = id
                }
                manifest[id] = (href, mediaType)
            case ("spine", "itemref"):
                guard let id = attributes["idref"] else {
                    invalid = true
                    return
                }
                if attributes["linear"] != "no" { spine.append(id) }
            default:
                break
            }
        }
        reader.onText = { tags, value in
            if tags.count >= 3, tags[1] == "metadata" { field += value }
        }
        reader.onEnd = { tags in
            guard tags.count == 3, tags[1] == "metadata" else { return }
            let value = field.trimmingCharacters(in: .whitespacesAndNewlines)
            switch tags[2] {
            case "description" where annotation == nil && !value.isEmpty: annotation = value
            case "title" where title.isEmpty: title = value
            case "creator", "contributor":
                if !value.isEmpty {
                    contributors.append((value, metadata["id"], metadata["role"] ?? metadata["opf:role"],
                                         tags[2] == "creator"))
                }
            case "meta" where metadata["property"] == "role":
                if let ref = metadata["refines"], ref.hasPrefix("#") { roles[String(ref.dropFirst())] = value }
            case "date" where year == nil:
                if value.count >= 4, let parsed = Int(value.prefix(4)), parsed > 0 { year = parsed }
            case "language" where language.isEmpty: language = value
            default: break
            }
        }
        try reader.read(archive.read(path), root: "package")
        guard invalid == false, spine.isEmpty == false else { throw BookImportError.invalidStructure }

        description = annotation
        self.title = title.isEmpty ? "Без названия" : String(title.unicodeScalars.prefix(500))
        var authors: [String] = []
        var translators: [String] = []
        for person in contributors {
            let role = person.id.flatMap { roles[$0] } ?? person.role
            if role == "trl" { translators.append(person.name) }
            else if person.creator || role == "aut" { authors.append(person.name) }
        }
        translator = translators.isEmpty ? nil : translators.joined(separator: ", ")
        publicationYear = year
        author = String(authors.joined(separator: ", ").unicodeScalars.prefix(300))
        self.language = String(language.unicodeScalars.prefix(16))
        coverPath = (coverID ?? legacyID).flatMap { manifest[$0] }.flatMap {
            try? Self.resolve($0.href, relativeTo: path)
        }
        documents = try spine.compactMap { id in
            guard let item = manifest[id] else { throw BookImportError.invalidStructure }
            let document = try Self.resolve(item.href, relativeTo: path)
            guard archive.contains(document) else { throw BookImportError.invalidStructure }
            if let type = item.mediaType, type != "application/xhtml+xml", type != "text/html" { return nil }
            return document
        }
    }

    // MARK: - Container

    private static func packagePath(in archive: EpubArchive) throws -> String {
        let reader = EpubXMLReader()
        var package: String?
        reader.onStart = { tags, attributes in
            if tags == ["container", "rootfiles", "rootfile"], package == nil {
                package = attributes["full-path"]
            }
        }
        try reader.read(archive.read("META-INF/container.xml"), root: "container")
        guard let package else { throw BookImportError.invalidStructure }
        return try resolve(package, relativeTo: "")
    }

    private static func resolve(_ href: String, relativeTo path: String) throws -> String {
        let reference = href.prefix { $0 != "#" && $0 != "?" }
        guard let decoded = reference.removingPercentEncoding, decoded.isEmpty == false,
              decoded.hasPrefix("/") == false, decoded.contains("\\") == false,
              decoded.split(separator: "/").first?.contains(":") == false else {
            throw BookImportError.invalidStructure
        }
        var components = Array(path.split(separator: "/").dropLast())
        for part in decoded.split(separator: "/") {
            if part == ".." {
                guard components.popLast() != nil else { throw BookImportError.invalidStructure }
            } else if part != "." {
                components.append(part)
            }
        }
        return components.joined(separator: "/")
    }
}
