import Foundation
import Logging
import Testing

@testable import CLI

@Suite("Article discovery and legacy paths")
struct AppleDocumentationRepositoryArticleTests {
    private let legacyPath = "in-app_purchase/testing_at_all_stages_of_development_with_xcode_and_the_sandbox"
    private let canonicalPath = "testing-at-all-stages-of-development-with-xcode-and-the-sandbox"

    @Test("search includes articles linked from collection groups without fetching article bodies")
    func searchesArticles() async throws {
        // -- Arrange --
        let transport = try transport()
        let repository = repository(transport)

        // -- Act --
        let result = try await repository.searchTypes(query: "testing", technology: "StoreKit")

        // -- Assert --
        #expect(result.types.map(\.path) == [canonicalPath])
        #expect(result.types.map(\.kind) == ["article"])
        #expect(result.unavailableCollections.isEmpty)
        #expect(Set(await transport.requestedURLs) == Set([try url("storekit"), try url("storekit/in-app-purchase")]))
    }

    @Test("recovers a legacy nested article path using its unique canonical reference")
    func recoversLegacyArticle() async throws {
        // -- Arrange --
        let transport = try transport()
        let repository = repository(transport)

        // -- Act --
        let result = try await repository.fetchPage(named: legacyPath, technology: "StoreKit")

        // -- Assert --
        #expect(result.page.title == "Testing at all stages of development with Xcode and the sandbox")
        #expect(result.page.destination.path == "/documentation/storekit/\(canonicalPath)")
        #expect(await transport.requestedURLs.contains(try url("storekit/\(canonicalPath)")))
    }

    @Test("does not choose between ambiguous canonical article paths")
    func rejectsAmbiguousArticles() async throws {
        // -- Arrange --
        let transport = try transport(ambiguous: true)
        let repository = repository(transport)

        // -- Act --
        let load = { try await repository.fetchPage(named: legacyPath, technology: "StoreKit") }

        // -- Assert --
        await #expect(throws: AppleDocumentationRepositoryError.self) { try await load() }
        #expect(await transport.requestedURLs.contains(try url("storekit/\(canonicalPath)")) == false)
    }

    @Test("does not recover an article when collection coverage is incomplete")
    func rejectsIncompleteCoverage() async throws {
        // -- Arrange --
        let transport = try transport(unavailableCollection: true)
        let repository = repository(transport)

        // -- Act --
        let load = { try await repository.fetchPage(named: legacyPath, technology: "StoreKit") }

        // -- Assert --
        await #expect(throws: AppleDocumentationRepositoryError.self) { try await load() }
        #expect(await transport.requestedURLs.contains(try url("storekit/\(canonicalPath)")) == false)
    }

    @Test("a stale canonical article reference retains discovery guidance")
    func handlesStaleReference() async throws {
        // -- Arrange --
        let repository = repository(try transport(articleStatus: 404))

        // -- Act --
        do {
            _ = try await repository.fetchPage(named: legacyPath, technology: "StoreKit")
            Issue.record("Expected missing documentation guidance")
        } catch let AppleDocumentationRepositoryError.typeNotFound(_, _, suggestion, _) {
            // -- Assert --
            #expect(suggestion?.path == canonicalPath)
        }
    }

    @Test("type lists remain symbol-only")
    func keepsTypeListsScoped() async throws {
        // -- Arrange --
        let transport = try transport()
        let repository = repository(transport)

        // -- Act --
        let types = try await repository.fetchTypes(technology: "StoreKit")

        // -- Assert --
        #expect(types.isEmpty)
        #expect(await transport.requestedURLs == [try url("storekit")])
    }

    private func repository(_ transport: HTTPTestTransport) -> DefaultAppleDocumentationRepository<
        DefaultAppleDocumentationClient<HTTPTestTransport>
    > {
        let logger = Logger(label: "test") { _ in SwiftLogNoOpLogHandler() }
        return DefaultAppleDocumentationRepository(
            logger: logger, dependencies: DefaultAppleDocumentationClient(logger: logger, dependencies: transport))
    }

    private func url(_ path: String) throws -> URL {
        try #require(URL(string: "https://developer.apple.com/tutorials/data/documentation/\(path).json"))
    }

    private func transport(
        ambiguous: Bool = false, unavailableCollection: Bool = false, articleStatus: Int = 200
    ) throws -> HTTPTestTransport {
        let extra =
            ambiguous
            ? """
            ,"duplicate":{"kind":"article","role":"article","title":"Another article",
            "url":"/documentation/storekit/other/\(canonicalPath)"}
            """
            : ""
        let unavailable =
            unavailableCollection
            ? """
            ,"missing":{"kind":"article","role":"collectionGroup","title":"Unavailable",
            "url":"/documentation/storekit/missing"}
            """
            : ""
        return HTTPTestTransport(responses: [
            try url("storekit/missing"): .http(statusCode: 404, data: Data()),
            try url("storekit/\(legacyPath)"): .http(statusCode: 404, data: Data()),
            try url("technologies"): .http(
                data: Data(
                    """
                    {"sections":[{"groups":[{"technologies":[{"title":"StoreKit",
                    "destination":{"identifier":"doc://com.apple.documentation/documentation/StoreKit"}}]}]}]}
                    """.utf8)),
            try url("storekit"): .http(
                data: Data(
                    """
                    {"references":{"iap":{"kind":"article","role":"collectionGroup",
                    "title":"Apple In-App Purchase","url":"/documentation/storekit/in-app-purchase"}\(unavailable)}}
                    """.utf8)),
            try url("storekit/in-app-purchase"): .http(
                data: Data(
                    """
                    {"references":{"testing":{"kind":"article","role":"article",
                    "title":"Testing at all stages of development with Xcode and the sandbox",
                    "url":"/documentation/storekit/\(canonicalPath)"},
                    "foreign":{"kind":"article","role":"article","title":"Testing elsewhere",
                    "url":"/documentation/xcode/\(canonicalPath)"}\(extra)}}
                    """.utf8)),
            try url("storekit/\(canonicalPath)"): .http(
                statusCode: articleStatus,
                data: Data(
                    """
                    {"kind":"article","metadata":{"role":"article",
                    "title":"Testing at all stages of development with Xcode and the sandbox"}}
                    """.utf8)),
        ])
    }
}
