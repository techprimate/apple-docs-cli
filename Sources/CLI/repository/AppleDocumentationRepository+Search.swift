import Foundation

extension DefaultAppleDocumentationRepository {
    func searchTypes(query: String, technology: String) async throws -> DocumentationSearchResult {
        let root = try await fetchDocumentationRoot(technology: technology)
        return try await searchDocumentation(query: query, root: root)
    }

    func legacyArticle(named name: String, root: DocumentationRoot) async throws -> DocumentationType? {
        guard name.contains("/"), let leaf = name.split(separator: "/").last else { return nil }
        let normalizedLeaf = normalizedSymbolName(String(leaf))
        let result = try await searchDocumentation(query: "", root: root)
        guard result.unavailableCollections.isEmpty else { return nil }
        // Only recover paths that Apple actually references. Punctuation normalization is used for
        // comparison, never to invent an endpoint, and ambiguous matches require user navigation.
        let matches = result.types.filter {
            $0.kind == "article"
                && normalizedSymbolName(String($0.path.split(separator: "/").last ?? "")) == normalizedLeaf
        }
        return matches.count == 1 ? matches.first : nil
    }

    private func searchDocumentation(query: String, root: DocumentationRoot) async throws -> DocumentationSearchResult {
        try Task.checkCancellation()
        let rootPath = "/documentation/\(root.slug.lowercased())"
        logger.debug("Traversing documentation collection groups", metadata: ["path": .string(rootPath)])
        var typesByPath: [String: DocumentationType] = [:]
        var unavailableCollections: [DocumentationCollectionFailure] = []
        for type in documentationTypes(in: root.page, technology: root.slug, includeArticles: true) {
            typesByPath[type.path] = type
        }
        var visitedPaths = Set([rootPath])
        var pendingPaths = collectionGroupPaths(in: root.page, technology: root.slug).filter {
            visitedPaths.insert($0).inserted
        }

        // Collection groups form a small curated graph. Batching limits pressure on Apple's service
        // while avoiding the thousands of requests required to crawl every individual symbol page.
        while !pendingPaths.isEmpty {
            try Task.checkCancellation()
            let batch = Array(pendingPaths.prefix(6))
            pendingPaths.removeFirst(batch.count)
            logger.trace(
                "Dequeued collection group batch",
                metadata: [
                    "batch_size": .stringConvertible(batch.count), "pending": .stringConvertible(pendingPaths.count),
                ])
            let pages = try await fetchDocumentationPages(paths: batch)

            for result in pages {
                guard case .page(let page) = result else {
                    if case .unavailable(let failure) = result { unavailableCollections.append(failure) }
                    continue
                }
                for type in documentationTypes(in: page, technology: root.slug, includeArticles: true) {
                    typesByPath[type.path] = type
                }
                for path in collectionGroupPaths(in: page, technology: root.slug)
                where visitedPaths.insert(path).inserted {
                    pendingPaths.append(path)
                }
            }
        }

        try Task.checkCancellation()
        return searchResult(
            query: query, root: root, types: Array(typesByPath.values), unavailableCollections: unavailableCollections)
    }

    private func searchResult(
        query: String, root: DocumentationRoot, types: [DocumentationType],
        unavailableCollections: [DocumentationCollectionFailure]
    ) -> DocumentationSearchResult {
        logger.debug(
            "Documentation search coverage",
            metadata: [
                "apple_docs.technology": .string(root.slug), "candidates": .stringConvertible(types.count),
                "unavailable": .stringConvertible(unavailableCollections.count),
            ])
        let normalizedQuery = query.lowercased()
        let matches = sortTypes(
            types.filter {
                normalizedQuery.isEmpty || $0.name.lowercased().contains(normalizedQuery)
                    || $0.path.lowercased().contains(normalizedQuery)
            }
        )
        if matches.isEmpty {
            logger.notice(
                "No matching documentation types",
                metadata: [
                    "query": .string(query), "apple_docs.technology": .string(root.name),
                    "candidates": .stringConvertible(types.count),
                ])
        }
        logger.info(
            "Documentation search completed",
            metadata: [
                "apple_docs.technology": .string(root.name), "matches": .stringConvertible(matches.count),
            ])
        return DocumentationSearchResult(
            technology: root.slug.lowercased(), types: matches,
            unavailableCollections: unavailableCollections.sorted { $0.path < $1.path })
    }

    private enum CollectionResult: Sendable {
        case page(TechnologyDocumentationPageDTO)
        case unavailable(DocumentationCollectionFailure)
    }

    private func fetchDocumentationPages(
        paths: [String]
    ) async throws -> [CollectionResult] {
        logger.debug("Fetching collection group batch", metadata: ["count": .stringConvertible(paths.count)])
        return try await withThrowingTaskGroup(of: CollectionResult.self) { group in
            for path in paths {
                group.addTask {
                    do {
                        return .page(try await fetchDocumentationPage(path: path))
                    } catch {
                        if error is CancellationError || (error as? URLError)?.code == .cancelled {
                            throw CancellationError()
                        }
                        guard let reason = DocumentationCollectionFailure.reason(for: error) else { throw error }
                        logger.warning(
                            "Skipping unavailable collection group",
                            metadata: [
                                "path": .string(path), "error_type": .string(String(reflecting: type(of: error))),
                            ])
                        return .unavailable(DocumentationCollectionFailure(path: path, reason: reason))
                    }
                }
            }

            var pages: [CollectionResult] = []
            for try await page in group {
                pages.append(page)
            }
            logger.debug(
                "Fetched collection group batch",
                metadata: [
                    "requested": .stringConvertible(paths.count), "received": .stringConvertible(pages.count),
                ])
            return pages
        }
    }

    private func collectionGroupPaths(
        in page: TechnologyDocumentationPageDTO,
        technology: String
    ) -> [String] {
        let pathPrefix = "/documentation/\(technology.lowercased())/"
        let paths: [String] = page.references.values.compactMap { reference in
            guard
                reference.role == "collectionGroup",
                let path = reference.url,
                path.lowercased().hasPrefix(pathPrefix)
            else {
                return nil
            }
            return path
        }
        logger.trace(
            "Filtered collection group paths",
            metadata: [
                "references": .stringConvertible(page.references.count), "count": .stringConvertible(paths.count),
            ])
        return paths
    }
}
