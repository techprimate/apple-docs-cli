import Foundation

extension AppleDocumentationRepositoryError: LocalizedError, ExpectedCommandError {
    var isExpected: Bool {
        switch self {
        case .technologyNotFound, .typeNotFound, .unsupportedTechnology:
            return true
        }
    }

    var errorDescription: String? {
        switch self {
        case .technologyNotFound(let technology):
            return """
                Apple documentation technology '\(technology)' was not found.

                Browse available technologies:
                  apple-docs technologies list
                """
        case .typeNotFound(let name, let technology, let suggestion, let technologyURL):
            var sections = [
                "Unable to retrieve Apple documentation for '\(name)' in \(technology) at the requested path."
            ]
            if let suggestion {
                sections.append(
                    """
                    Did you mean:
                      \(suggestion.name)
                      \(suggestion.url)
                    """
                )
            }
            sections.append(
                """
                Browse available types:
                  apple-docs types list --technology "\(technology)"
                  \(technologyURL)

                Browse documentation topics, including articles:
                  apple-docs types view / --technology "\(technology)"
                """
            )
            return sections.joined(separator: "\n\n")
        case .unsupportedTechnology(let name, let url):
            return """
                Type retrieval is unavailable for \(name).

                Continue in the technology documentation:
                  \(url)
                """
        }
    }
}
