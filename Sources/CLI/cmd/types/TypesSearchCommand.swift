import ArgumentParser
import Foundation

struct TypesSearchCommand: AsyncParsableCommand, GlobalOptionsProviding {
    #if DEBUG
        typealias Deps = any (
            TelemetryProvider & TerminalCapabilitiesProvider & DocumentationTypeSearchRepositoryProvider
                & DocumentationSearchRendererProvider & CommandOutputWriterProvider
        )
    #else
        typealias Deps = Dependencies
    #endif

    @OptionGroup var global: GlobalOptions
    @OptionGroup var output: OutputOptions

    static let configuration = CommandConfiguration(
        commandName: "search",
        abstract: "Search symbols and articles in an Apple documentation technology."
    )

    @Argument(help: "The symbol or article name or path to search for.")
    var query: String

    @Option(help: "The framework or technology whose documentation to search.")
    var technology: String

    mutating func run() async throws {
        try await run(deps: AppleDocs.dependencies)
    }

    func run(deps: Deps) async throws {
        // Search text can be user-authored, so it is deliberately excluded from telemetry context.
        let context = TelemetryCommandContext.typesSearch(technology: technology, json: output.json)
        deps.telemetry.startCommand(context)
        let runner = TypesSearchCommandRunner(
            client: deps.documentationRepository,
            renderer: deps.documentationSearchRenderer(output: output)
        )
        let result = try await runner.run(
            query: query, technology: technology, mode: deps.terminalCapabilities.mode(for: output))
        deps.telemetry.record(.typeSearch(matches: result.matchCount), context: context)
        if result.unavailableCollectionCount > 0 {
            let warning =
                "Warning: search results are incomplete. "
                + "\(result.unavailableCollectionCount) collections were unavailable.\n"
            deps.commandOutputWriter.writeWarning(warning)
        }
        deps.commandOutputWriter.write(result.output)
    }
}
