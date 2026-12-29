import ArgumentParser

struct SupportAppReviewCommand: AsyncParsableCommand, GlobalOptionsProviding {
    @OptionGroup var global: GlobalOptions

    static let configuration = CommandConfiguration(
        commandName: "app-review", abstract: "Browse the App Review Guidelines.",
        subcommands: [SupportAppReviewContentsCommand.self, SupportAppReviewViewCommand.self])
}

struct SupportAppReviewContentsCommand: SupportExecutableCommand {
    @OptionGroup var global: GlobalOptions
    @OptionGroup var output: OutputOptions

    static let configuration = CommandConfiguration(
        commandName: "contents", abstract: "List App Review sections, rules, and clauses.")

    var request: SupportRequest { .appReviewContents }
}

struct SupportAppReviewViewCommand: SupportExecutableCommand {
    @OptionGroup var global: GlobalOptions
    @OptionGroup var output: OutputOptions
    @Option(help: "A section, rule number, clause, or Apple page anchor. Omit to read the whole document.")
    var section: String?

    static let configuration = CommandConfiguration(
        commandName: "view", abstract: "Read the App Review Guidelines or a selected section.")

    var request: SupportRequest { .appReviewView(section: section) }
}
