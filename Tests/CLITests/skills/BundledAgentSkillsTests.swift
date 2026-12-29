import Testing

@testable import CLI

@Suite("Bundled agent skills")
struct BundledAgentSkillsTests {
    @Test("makes the research workflows discoverable by name")
    func listsBundledSkills() {
        // -- Arrange --
        let names = [
            "apple-docs", "apple-docs-discover-api", "apple-docs-check-availability",
            "apple-docs-support", "apple-docs-terms", "apple-docs-app-review",
        ]

        // -- Act --
        let skills = names.compactMap { BundledAgentSkills.skill(named: $0) }

        // -- Assert --
        #expect(skills.map(\.name) == names)
        #expect(Set(BundledAgentSkills.all.map(\.name)).count == BundledAgentSkills.all.count)
    }

    @Test("loads a bundled skill by name")
    func loadsBundledSkill() throws {
        // -- Arrange --
        let skill = try #require(BundledAgentSkills.skill(named: "apple-docs"))

        // -- Act --
        let content = skill.content

        // -- Assert --
        #expect(content.hasPrefix("---\nname: apple-docs\n"))
    }

    @Test("research examples select the agent audience and structured evidence uses both flags")
    func researchExamplesUseAgentMode() {
        // -- Arrange --
        let skills = BundledAgentSkills.all

        // -- Act --
        let examples = skills.flatMap { $0.content.split(separator: "\n") }.filter {
            $0.hasPrefix("apple-docs types ") || $0.hasPrefix("apple-docs technologies ")
        }

        // -- Assert --
        #expect(!examples.isEmpty)
        #expect(examples.allSatisfy { $0.contains("--agent") })
        #expect(examples.contains { $0.contains("--agent --json") })
        #expect(skills.allSatisfy { !$0.content.contains("aliases `--json`") })
    }

    @Test(
        "support research examples select executable commands with independent output flags",
        arguments: [
            "apple-docs-support", "apple-docs-terms", "apple-docs-app-review",
        ])
    func parsesSupportExamples(name: String) throws {
        // -- Arrange --
        let skill = try #require(BundledAgentSkills.skill(named: name))
        let examples = skill.content.split(separator: "\n").filter { $0.hasPrefix("apple-docs support ") }

        // -- Act --
        let commands = try examples.map { example in
            let pieces = example.split(separator: "\"", omittingEmptySubsequences: false)
            #expect(!pieces.count.isMultiple(of: 2), "Example has unbalanced double quotes")
            let arguments = pieces.enumerated().flatMap { index, piece in
                index.isMultiple(of: 2) ? piece.split(separator: " ").map(String.init) : [String(piece)]
            }
            return try #require(CLI.parseAsRoot(Array(arguments.dropFirst())) as? any SupportExecutableCommand)
        }

        // -- Assert --
        #expect(!commands.isEmpty)
        #expect(commands.allSatisfy { $0.output.agent })
        #expect(commands.contains { $0.output.json })
    }

    @Test("research skills quote identifiers and keep command examples on one line")
    func quotesResearchIdentifiers() {
        // -- Arrange --
        let skills = BundledAgentSkills.all
        let submissionPath = "help/app-store-connect/manage-submissions-to-app-review/submit-an-app"
        let unquotedArgument =
            #/ (?:--technology|--category|--name|--path|--query|--term|--section|types search|types view) [^"\s]/#

        // -- Act --
        let examples = skills.flatMap { $0.content.split(separator: "\n") }.filter {
            $0.hasPrefix("apple-docs types ") || $0.hasPrefix("apple-docs support ")
        }

        // -- Assert --
        #expect(!examples.isEmpty)
        #expect(examples.allSatisfy { $0.firstMatch(of: unquotedArgument) == nil })
        #expect(skills.allSatisfy { $0.content.contains("Quote") && $0.content.contains("single line") })
        #expect(
            BundledAgentSkills.skill(named: "apple-docs-support")?.content.contains(
                #"apple-docs support view --path "\#(submissionPath)" --agent"#
            ) == true)
    }

    @Test("App Review skill explains shell quoting for clauses and anchors")
    func quotesAppReviewSections() throws {
        // -- Arrange --
        let skill = try #require(BundledAgentSkills.skill(named: "apple-docs-app-review"))

        // -- Act --
        let content = skill.content

        // -- Assert --
        #expect(content.contains(#"apple-docs support app-review view --section "1.2.1(a)" --agent --json"#))
        #expect(content.contains("parentheses"))
    }

    @Test("returns no skill for an unknown name")
    func rejectsUnknownSkill() {
        // -- Arrange --
        let name = "unknown"

        // -- Act --
        let skill = BundledAgentSkills.skill(named: name)

        // -- Assert --
        #expect(skill == nil)
    }
}
