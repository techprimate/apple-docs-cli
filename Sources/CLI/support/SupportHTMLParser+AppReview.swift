import Foundation
import SwiftSoup

extension SupportHTMLParser {
    func appReviewGuidelines() throws -> AppReviewGuidelines {
        let main = try required("main")
        let root = try required("#content-container", in: main)
        let heading = try required("h1", in: main)
        let url = try canonicalURL()
        let language = try required("html[lang]").attr("lang")
        guard url == (try SupportDestination(path: AppReviewGuidelines.path).url), language == "en" else {
            throw layoutError
        }

        var content = try heading.nextElementSibling().map { try appReviewItems([$0], parentID: nil) } ?? []
        var section: AppReviewEntry?
        var update: AppReviewGuidelines.Update?
        var hasRules = false
        for child in root.children() {
            if child.tagName() == "h3", child.hasAttr("data-sidenav") {
                if let section { content.append(.entry(section)) }
                section = try appReviewSection(child)
            } else if let lastUpdated = try appReviewUpdate(child) {
                update = lastUpdated
            } else {
                let items = try appReviewItems([child], parentID: section?.id)
                hasRules =
                    hasRules
                    || items.contains {
                        if case .entry(let entry) = $0 { return entry.kind == .rule }
                        return false
                    }
                if section == nil { content += items } else { section?.content += items }
            }
        }
        if let section { content.append(.entry(section)) }
        guard hasRules else { throw layoutError }
        return AppReviewGuidelines(
            title: try nonemptyText(heading), url: url, language: language, lastUpdated: update,
            alternates: try document.select("head link[rel=alternate][hreflang][href]").map {
                try AppReviewGuidelines.Alternate(language: $0.attr("hreflang"), url: resolve($0.attr("href")))
            }, content: content)
    }

    private func appReviewSection(_ element: Element) throws -> AppReviewEntry {
        let anchors = try appReviewAnchors(element)
        guard let anchor = anchors.first else { throw layoutError }
        let label = try nonemptyText(element)
        if let match = label.prefixMatch(of: #/([0-9]+)\.\s*(.+)/#) {
            return AppReviewEntry(
                kind: .section, id: String(match.1), title: String(match.2), anchors: anchors,
                notarizationMarked: element.hasAttr("data-nr"))
        }
        return AppReviewEntry(
            kind: .section, id: anchor, title: label, anchors: anchors, notarizationMarked: element.hasAttr("data-nr"))
    }

    private func appReviewUpdate(_ element: Element) throws -> AppReviewGuidelines.Update? {
        let prefix = "Last Updated:"
        guard element.tagName() == "p", element.ownText().hasPrefix(prefix) else { return nil }
        let link = try element.select("a[href]").first()
        let label =
            try link?.text() ?? String(element.text().dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "MMMM d, yyyy"
        guard let date = formatter.date(from: label) else { return nil }
        formatter.dateFormat = "yyyy-MM-dd"
        return try AppReviewGuidelines.Update(
            date: formatter.string(from: date), announcementURL: link.map { try resolve($0.attr("href")) })
    }

    private func appReviewAnchors(_ element: Element) throws -> [String] {
        let values =
            try [element.attr("id")]
            + element.children().array()
            .filter { $0.tagName() == "span" && $0.hasAttr("id") }.map { try $0.attr("id") }
        return values.filter { !$0.isEmpty }
    }

    private func appReviewItems(_ nodes: [Node], parentID: String?) throws -> [AppReviewItem] {
        var result: [AppReviewItem] = []
        var prose: [Node] = []
        func flush() throws {
            result += try blocks(from: prose).map { .block($0, notarizationMarked: false) }
            prose.removeAll(keepingCapacity: true)
        }
        for node in nodes {
            guard let element = node as? Element else {
                prose.append(node)
                continue
            }
            switch element.tagName() {
            case "ul", "ol":
                try flush()
                result += try appReviewList(element, parentID: parentID)
            case "div":
                try flush()
                result += try appReviewItems(element.getChildNodes(), parentID: parentID)
            case "p":
                try flush()
                result += try block(element).map { .block($0, notarizationMarked: element.hasAttr("data-nr")) }
            default:
                prose.append(node)
            }
        }
        try flush()
        return result
    }

    private func appReviewList(_ list: Element, parentID: String?) throws -> [AppReviewItem] {
        var result: [AppReviewItem] = []
        var bullets: [AppReviewListItem] = []
        let start = try Int(list.attr("start")) ?? 1
        let ordered = list.tagName() == "ol"
        let ruleList = !ordered && list.hasClass("no-bullet")
        func flush() {
            guard !bullets.isEmpty else { return }
            result.append(.list(ordered: ordered, start: start, items: bullets))
            bullets = []
        }
        for element in list.children() where element.tagName() == "li" {
            if ruleList, let entry = try appReviewRule(element, parentID: parentID) {
                flush()
                appendAppReviewRule(entry, to: &result)
                continue
            }
            if ruleList, bullets.isEmpty, try appendAppReviewClauseList(element, to: &result) { continue }
            bullets.append(
                AppReviewListItem(
                    notarizationMarked: element.hasAttr("data-nr"),
                    content: try appReviewItems(element.getChildNodes(), parentID: parentID)))
        }
        flush()
        return result
    }

    private func appendAppReviewClauseList(_ element: Element, to items: inout [AppReviewItem]) throws -> Bool {
        // Apple sometimes puts a rule's clauses in a separate, otherwise empty list item.
        guard element.ownText().isEmpty, element.children().size() == 1,
            let list = element.children().first(), list.tagName() == "ul", list.hasClass("no-bullet"),
            case .entry(var preceding) = items.last, preceding.kind == .rule
        else { return false }
        preceding.content += try appReviewList(list, parentID: preceding.id)
        items[items.count - 1] = .entry(preceding)
        return true
    }

    private func appendAppReviewRule(_ rule: AppReviewEntry, to items: inout [AppReviewItem]) {
        // Explicitly numbered clauses can be siblings of their parent rule in the HTML.
        guard rule.kind == .clause, case .entry(var preceding) = items.last, preceding.kind == .rule,
            rule.id.hasPrefix(preceding.id + "(")
        else {
            items.append(.entry(rule))
            return
        }
        preceding.content.append(.entry(rule))
        items[items.count - 1] = .entry(preceding)
    }

    private func appReviewRule(_ element: Element, parentID: String?) throws -> AppReviewEntry? {
        guard let heading = element.children().array().first(where: { $0.tagName() != "span" }),
            heading.tagName() == "strong"
        else { return nil }
        let label = try heading.text()
        guard let match = label.wholeMatch(of: #/([0-9]+(?:\.[0-9]+)+(?:\([a-z]+\))?|\([a-z]+\))\s*(.*)/#) else {
            return nil
        }
        let number = String(match.1)
        let id: String
        if number.hasPrefix("(") {
            guard let parentID else { return nil }
            id = parentID + number
        } else {
            id = number
        }
        let title = String(match.2).trimmingCharacters(in: .whitespaces)
        let titleWithoutColon = title.hasSuffix(":") ? String(title.dropLast()) : title
        let nodes = element.getChildNodes().drop(while: { $0 !== heading }).dropFirst()
            .drop(while: { node in
                if let text = node as? TextNode { return text.isBlank() }
                if let element = node as? Element {
                    return element.tagName() == "br" || element.hasClass("custom-tooltip-icon")
                }
                return true
            })
        return try AppReviewEntry(
            kind: number.contains("(") ? .clause : .rule, id: id,
            title: titleWithoutColon.isEmpty ? nil : titleWithoutColon,
            anchors: appReviewAnchors(element), notarizationMarked: element.hasAttr("data-nr"),
            content: appReviewItems(Array(nodes), parentID: id))
    }
}
