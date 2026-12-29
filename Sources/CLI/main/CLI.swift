import ArgumentParser

struct CLI: AsyncParsableCommand, GlobalOptionsProviding {
    @OptionGroup var global: GlobalOptions

    static let configuration = CommandConfiguration(
        commandName: "apple-docs",
        abstract: "Access Apple developer documentation from the command line.",
        discussion: """
            Run 'apple-docs agent skills list' to see bundled Agent Skills with task-specific guidance.
            Read and follow the relevant bundled skill with:
              apple-docs agent skills get <name>
            No installation is required.
            """,
        version: BuildMetadata.formatted,
        subcommands: [
            TypesCommand.self,
            TechnologiesCommand.self,
            SupportCommand.self,
            CacheCommand.self,
            AgentCommand.self,
        ]
    )
}
