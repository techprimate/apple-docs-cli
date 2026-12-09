import Foundation
import Logging
import Testing

@testable import CLI

@Suite("Apple documentation client errors")
struct AppleDocumentationRepositoryErrorTests {
    @Test("maps a missing type to discovery guidance")
    func mapsMissingTypeToDiscoveryGuidance() async throws {
        // -- Arrange --
        let typeURL = try #require(
            URL(string: "https://developer.apple.com/tutorials/data/documentation/swiftdata/model.json")
        )
        let technologiesURL = try #require(
            URL(string: "https://developer.apple.com/tutorials/data/documentation/technologies.json")
        )
        let rootURL = try #require(
            URL(string: "https://developer.apple.com/tutorials/data/documentation/swiftdata.json")
        )
        let client = makeDocumentationRepository(
            logger: Logger(label: "test") { _ in SwiftLogNoOpLogHandler() },
            dependencies: HTTPTestTransport(
                responses: [
                    typeURL: .http(statusCode: 404, data: Data()),
                    technologiesURL: .http(statusCode: 200, data: swiftDataCatalogData),
                    rootURL: .http(statusCode: 200, data: modelRootData),
                ]
            )
        )

        // -- Act --
        do {
            _ = try await client.fetchType(named: "Model", technology: "SwiftData")
            Issue.record("Expected the request to fail")
        } catch {
            // -- Assert --
            #expect(
                error.localizedDescription == """
                    Unable to retrieve Apple documentation for 'Model' in SwiftData at the requested path.

                    Did you mean:
                      Model()
                      https://developer.apple.com/documentation/swiftdata/model()

                    Browse available types:
                      apple-docs types list --technology "SwiftData"
                      https://developer.apple.com/documentation/swiftdata

                    Browse documentation topics, including articles:
                      apple-docs types view / --technology "SwiftData"
                    """
            )
        }
    }
}

private let swiftDataCatalogData = Data(
    """
    {
      "sections": [{
        "groups": [{
          "technologies": [{
            "destination": {
              "identifier": "doc://com.apple.documentation/documentation/SwiftData"
            },
            "title": "SwiftData"
          }]
        }]
      }]
    }
    """.utf8
)

private let modelRootData = Data(
    """
    {
      "references": {
        "doc://model": {
          "fragments": [{"kind": "keyword", "text": "macro"}],
          "kind": "symbol",
          "role": "symbol",
          "title": "Model()",
          "url": "/documentation/swiftdata/model()"
        }
      }
    }
    """.utf8
)
