//
//  PromptRepo.swift
//  AI_Hanlin
//
//  Created by 哆啦好多梦 on 18/3/25.
//

import Foundation
import HanlinLocalization
import SwiftData

@Model
class PromptRepo {
    var id: UUID = UUID()
    var name: String? = nil
    var content: String? = nil
    var position: Int?
    var timestamp: Date = Date()

    public init(
        id: UUID = UUID(),
        name: String? = nil,
        content: String? = nil,
        position: Int? = nil,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.content = content
        self.position = position
        self.timestamp = timestamp
    }
}

// Legacy installations assigned random IDs to both seeds. Match the original pair
// exactly, never a translated title, row position, or a user's edited template.
extension PromptRepo {
    static let builtInTemplates: [(key: String, name: String, content: String)] = [
        ("writing", "专业写作改进", "改进下面文本的用词、语法、清晰、简洁和整体可读性，同时分解长句，减少重复，并提供改进建议。请只提供文本的更正版本，避免包括解释。请从编辑以下文本开始："),
        ("english", "英语润色翻译", "我希望你能充当英语翻译、拼写纠正者和改进者。我将用任何语言与你交谈，你将检测语言，翻译它，并在我的文本的更正和改进版本中用英语回答。我希望你用更漂亮、更优雅、更高级的英语单词和句子来取代我的简化 A0 级单词和句子。保持意思不变，但让它们更有文学性。我希望你只回答更正，改进，而不是其他，不要写解释。我的第一句话是："),
    ]

    func presentation(language: String? = nil) -> (name: String, content: String) {
        guard let template = Self.builtInTemplates.first(where: {
            $0.name == name && $0.content == content
        }) else {
            return (name ?? ComposerTemplateCopy.text("new.title", language: language), content ?? "")
        }
        return (ComposerTemplateCopy.text(template.key + ".title", language: language),
                ComposerTemplateCopy.text(template.key + ".body", language: language))
    }

    func editName(_ value: String) {
        let shown = presentation()
        guard value != shown.name else { return }
        if content != shown.content { content = shown.content }
        name = value
    }

    func editContent(_ value: String) {
        let shown = presentation()
        guard value != shown.content else { return }
        if name != shown.name { name = shown.name }
        content = value
    }
}
