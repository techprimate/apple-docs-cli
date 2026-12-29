import Foundation

struct AppReviewGuidelines: Encodable, Sendable {
    static let path = "app-store/review/guidelines"

    let title: String
    let url: URL
    let language: String
    let lastUpdated: Update?
    let alternates: [Alternate]
    var content: [AppReviewItem]
    var contextURL: URL?

    struct Update: Encodable, Sendable {
        let date: String
        let announcementURL: URL?
    }

    struct Alternate: Encodable, Sendable {
        let language: String
        let url: URL
    }

    func selected(_ section: String) throws -> Self {
        let identifier = section.hasPrefix("#") ? String(section.dropFirst()) : section
        guard let (entry, anchor) = find(identifier, in: content, ancestor: nil) else {
            throw SupportServiceError.notFound(kind: "App Review section", name: section)
        }
        var result = self
        result.content = [.entry(entry)]
        if let anchor { result.contextURL = urlWithAnchor(anchor) }
        return result
    }

    func contents() -> Self {
        var result = self
        result.content = content.compactMap(\.outline)
        return result
    }

    func urlWithAnchor(_ anchor: String) -> URL? {
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        components?.fragment = anchor
        return components?.url
    }

    private func find(_ id: String, in items: [AppReviewItem], ancestor: String?) -> (AppReviewEntry, String?)? {
        for item in items {
            switch item {
            case .entry(let entry):
                let anchor = entry.anchors.contains(id) ? id : entry.anchors.first ?? ancestor
                if entry.id == id || entry.anchors.contains(id) { return (entry, anchor) }
                if let found = find(id, in: entry.content, ancestor: anchor) { return found }
            case .list(_, _, let items):
                for item in items {
                    if let found = find(id, in: item.content, ancestor: ancestor) { return found }
                }
            case .block: break
            }
        }
        return nil
    }
}

struct AppReviewEntry: Encodable, Sendable {
    enum Kind: String, Encodable, Sendable { case section, rule, clause }

    let kind: Kind
    let id: String
    let title: String?
    let anchors: [String]
    let notarizationMarked: Bool
    var content: [AppReviewItem] = []

    var label: String {
        if kind == .section, Int(id) == nil { return title ?? id }
        return [id, title].compactMap { $0 }.joined(separator: kind == .section ? ". " : " ")
    }
}

struct AppReviewListItem: Encodable, Sendable {
    let notarizationMarked: Bool
    let content: [AppReviewItem]
}

indirect enum AppReviewItem: Encodable, Sendable {
    case entry(AppReviewEntry)
    case block(SupportContentBlock, notarizationMarked: Bool)
    case list(ordered: Bool, start: Int, items: [AppReviewListItem])

    var outline: Self? {
        guard case .entry(var entry) = self else { return nil }
        entry.content = entry.content.compactMap(\.outline)
        return .entry(entry)
    }

    private enum CodingKeys: String, CodingKey { case kind, block, notarizationMarked, ordered, start, items }

    func encode(to encoder: any Encoder) throws {
        switch self {
        case .entry(let entry): try entry.encode(to: encoder)
        case .block(let block, let marked):
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode("block", forKey: .kind)
            try container.encode(block, forKey: .block)
            try container.encode(marked, forKey: .notarizationMarked)
        case .list(let ordered, let start, let items):
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode("list", forKey: .kind)
            try container.encode(ordered, forKey: .ordered)
            try container.encode(start, forKey: .start)
            try container.encode(items, forKey: .items)
        }
    }
}
