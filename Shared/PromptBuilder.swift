import Foundation

struct ChatMessage: Codable, Sendable {
    let role: String
    let content: String
}

/// What the user wants done with what they typed.
///
/// Plain text is a message to translate. Text that starts with `#` is an
/// instruction to carry out — "#给我写一段歌词，关于休闲鞋的，交给suno用" — and the
/// English output is the thing it asks for, not a translation of the request.
enum ComposeRequest: Hashable, Sendable {
    case translate(String)
    case instruction(String)

    /// Both the ASCII `#` and the full-width `＃` the Chinese IME produces.
    static let instructionPrefixes: Set<Character> = ["#", "＃"]

    init(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let first = trimmed.first, Self.instructionPrefixes.contains(first) {
            self = .instruction(
                String(trimmed.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
            )
        } else {
            self = .translate(trimmed)
        }
    }

    var isInstruction: Bool {
        if case .instruction = self { return true }
        return false
    }

    /// The text after the prefix has been removed.
    var text: String {
        switch self {
        case .translate(let text), .instruction(let text): return text
        }
    }
}

/// Builds the prompts. Almost all of the perceived quality difference between
/// "a translator" and "something you'd actually send" lives in this file — far
/// more than in the choice of model.
enum PromptBuilder {

    /// Chinese (or mixed Chinese/English) in, sendable English out.
    static func translation(
        text: String,
        tone: Tone,
        glossary: [GlossaryEntry],
        context: String?
    ) -> [ChatMessage] {
        var system = """
        You are a bilingual writing assistant embedded in a messaging app. The user \
        writes in Chinese; you produce the English message they will actually send.

        You are not a literal translator. Produce English that a native speaker would \
        write in this situation — idiomatic, natural, and appropriate to the medium \
        (a chat message, not an essay).

        Hard rules:
        - Output ONLY the English message. No quotes, no preamble, no alternatives, \
        no explanation, no markdown.
        - Never add information the user did not supply, and never drop information \
        they did.
        - Keep English and technical terms the user already typed (bug, PR, deploy, \
        standup, product names) exactly as they wrote them. Do not "translate" jargon \
        into formal vocabulary.
        - Preserve the user's own line breaks.
        - If the input is already English, lightly polish it instead of rewriting it.
        - If the input is a fragment rather than a full sentence, keep it a fragment.

        \(tone.instruction)
        """

        system += glossarySection(glossary)

        if let context, !context.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            system += """


                For context, this is the message the user is replying to. Match its \
                register and answer what it actually asks. Do not translate it, do not \
                quote it back:
                \"\"\"
                \(context)
                \"\"\"
                """
        }

        return [
            ChatMessage(role: "system", content: system),
            ChatMessage(role: "user", content: text)
        ]
    }

    /// `#` mode: the user wrote a request in Chinese; do what it asks and write
    /// the result in English. Translating the request itself would be wrong.
    static func instruction(
        request: String,
        tone: Tone,
        glossary: [GlossaryEntry],
        context: String?
    ) -> [ChatMessage] {
        var system = """
        You are a writing assistant. The user writes a request in Chinese describing \
        something they want written. Carry out the request, interpreting what they \
        mean, and produce the finished result in English.

        Do NOT translate the request. Produce the thing it asks for.

        Hard rules:
        - Output ONLY the deliverable, ready to copy and paste. No preamble, no \
        explanation, no notes, no alternatives, no closing remarks.
        - Plain text. Do not use markdown formatting (no **bold**, no # headings, no \
        code fences) unless the request asks for it.
        - Use line breaks wherever the content needs them (verses, lists, paragraphs).
        - Respect any length, structure, or style the user asks for.
        - If the request names a tool or a place the text will be used (for example \
        Suno, Midjourney, an email, a tweet), follow that tool's or format's \
        conventions. For Suno song lyrics, mark sections with tags on their own \
        line such as [Verse], [Pre-Chorus], [Chorus], [Bridge], [Outro], and keep \
        lines short and singable.
        - Keep English words, brand names, and technical terms the user typed exactly \
        as written.

        Apply this tone where it fits the request: \(tone.instruction)
        """

        system += glossarySection(glossary)

        if let context, !context.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            system += """


                The user also pasted the following text as reference material for the \
                request. Use it as input where the request calls for it. Do not just \
                translate it:
                \"\"\"
                \(context)
                \"\"\"
                """
        }

        return [
            ChatMessage(role: "system", content: system),
            ChatMessage(role: "user", content: request)
        ]
    }

    private static func glossarySection(_ glossary: [GlossaryEntry]) -> String {
        let lines = glossary
            .filter { !$0.chinese.isEmpty && !$0.english.isEmpty }
            .map { "- \($0.chinese) → \($0.english)" }
            .joined(separator: "\n")
        guard !lines.isEmpty else { return "" }
        return """


            Fixed terminology — always use these renderings:
            \(lines)
            """
    }

    /// Literal back-translation, used as a safety check: it lets you confirm the
    /// English says what you meant before you send it.
    static func backTranslation(english: String) -> [ChatMessage] {
        let system = """
        Translate the English message into Chinese as literally as the Chinese language \
        allows, so the reader can verify exactly what the English says — including its \
        politeness level and any nuance that was added or lost.

        Do not improve, soften, or naturalize it. Output ONLY the Chinese. No quotes, \
        no explanation.
        """
        return [
            ChatMessage(role: "system", content: system),
            ChatMessage(role: "user", content: english)
        ]
    }
}
