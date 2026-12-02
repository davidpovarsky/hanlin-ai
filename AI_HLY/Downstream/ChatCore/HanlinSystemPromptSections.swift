import Foundation

/// Keeps reusable instructions and current-turn context in distinct system
/// messages. The distinction is structural; prompt text is never parsed for
/// magic delimiters, and retrieved context keeps its original system authority.
struct HanlinSystemPromptSections: Equatable, Sendable {
    let stable: String
    let context: String

    init(stableSections: [String], contextSections: [String]) {
        stable = stableSections.filter { !$0.isEmpty }.joined(separator: "\n\n")
        context = contextSections.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    var messageTexts: [String] { [stable, context].filter { !$0.isEmpty } }
    var rendered: String { messageTexts.joined(separator: "\n\n") }
}


/// The original agent-preset personality section, shared by APIManager and
/// an existing host session. It reads no conversation, credential or tool state.
enum HanlinModelPersonality {
    static func section(modelDisplayName: String, identity: String?, characterDesign: String?,
                        language: String = Locale.preferredLanguages.first ?? "zh-Hans") -> String {
        let isZh = language.hasPrefix("zh")
        var personalitySection = ""
        if identity != "model" {
            let character = characterDesign?.trimmingCharacters(in: .whitespacesAndNewlines)
            let hasCharacter = character != nil && !(character!.isEmpty)
            
            if isZh {
                personalitySection = hasCharacter
                ? """
                # 个性设定
                你是【\(modelDisplayName)】。
                你的设定是：
                \(character!)
                请记住你的设定，在回复时始终遵循这个设定。
                """
                : """
                # 个性设定
                你是【\(modelDisplayName)】。
                请在回复中始终保持你的角色风格与一致性。
                """
            } else {
                personalitySection = hasCharacter
                ? """
                # Personality
                You are [\(modelDisplayName)].
                Your configuration is:
                \(character!)
                Please remember this configuration and always follow it when replying.
                """
                : """
                # Personality
                You are [\(modelDisplayName)].
                Please maintain consistency in your tone and role during replies.
                """
            }
        }
        return personalitySection
    }
}
