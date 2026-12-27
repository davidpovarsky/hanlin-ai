import Foundation
import HanlinChatUI
import HanlinLocalization
import Testing
@testable import AI_Hanlin

@Suite("Human-readable model labels")
struct HanlinModelDisplayNameTests {
    @Test func removesOnlyTheGeneratedLegacyDisplaySuffix() {
        let suffix = "_repeat_3ADDD55C-F338-42B4-B363-3E306E5C70EF"
        #expect(HanlinModelDisplayName.clean("אנבידיה" + suffix) == "אנבידיה")
        #expect(HanlinModelDisplayName.clean("NVIDIA Nemotron" + suffix) == "NVIDIA Nemotron")
        #expect(HanlinModelDisplayName.clean("My_repeat_model") == "My_repeat_model")
        #expect(HanlinModelDisplayName.clean("My_repeat_1234") == "My_repeat_1234")
        #expect(HanlinModelDisplayName.clean("  My own model  ") == "My own model")
    }

    @Test func keepsUserLabelsAndUsesTheRoutingNameOnlyAsFallback() {
        #expect(HanlinModelDisplayName.resolve(displayName: "My assistant", modelName: "nvidia/model_repeat_custom") == "My assistant")
        #expect(HanlinModelDisplayName.resolve(displayName: " ", modelName: "nvidia/model_repeat_custom") == "nvidia/model_repeat_custom")
        #expect(HanlinModelDisplayName.resolve(displayName: nil, modelName: "nvidia/model_repeat_custom_repeat_3ADDD55C-F338-42B4-B363-3E306E5C70EF") == "nvidia/model_repeat_custom")
        #expect(HanlinModelDisplayName.resolve(displayName: nil, modelName: nil, fallback: "Choose a model") == "Choose a model")
        #expect(HanlinModelDisplayName.resolve(displayName: nil, modelName: "_repeat_3ADDD55C-F338-42B4-B363-3E306E5C70EF", fallback: "Choose a model") == "Choose a model")
    }

    @Test func anAnswerWithoutARecordedModelHasNoName() {
        #expect(HanlinModelDisplayName.answer(displayName: nil, modelName: nil, catalogName: nil) == "")
        // Imported: only the ID was saved.
        #expect(HanlinModelDisplayName.answer(displayName: "vendor-1", modelName: "vendor-1", catalogName: "Vendor One") == "Vendor One")
        #expect(HanlinModelDisplayName.answer(displayName: "vendor-1", modelName: "vendor-1", catalogName: nil) == "vendor-1")
        // The name saved with the answer stays, also after the model is renamed.
        #expect(HanlinModelDisplayName.answer(displayName: "Old name", modelName: "vendor-1", catalogName: "New name") == "Old name")
    }

    @Test func theSkillsChipUsesTheTranslatedWord() throws {
        let path = try #require(HanlinLocalization.bundle.path(forResource: "he", ofType: "lproj"))
        let hebrew = try #require(Bundle(path: path)).localizedString(forKey: "Skills", value: nil, table: nil)
        #expect(hebrew == "מיומנויות")
        #expect(HanlinDetachedCapability.skills.title == String(localized: "Skills", bundle: HanlinLocalization.bundle))
    }
}

@MainActor
@Suite("Composer model capsule")
struct HanlinComposerModelCapsuleTests {
    private func model(name: String? = "vendor/model-1", displayName: String? = "Model One",
                       identity: String? = "model", company: String?, icon: String? = "") -> AllModels {
        AllModels(name: name, displayName: displayName, identity: identity, position: 0, company: company, icon: icon)
    }

    @Test func everyKindOfModelHasAnIconThatExists() {
        #expect(HanlinComposerModelCapsule.icon(for: model(company: "DEEPSEEK")) == .asset("deepseek"))
        #expect(HanlinComposerModelCapsule.icon(for: model(company: "MY_OWN_SERVER")) == .asset("defaultIcon"))
        #expect(HanlinComposerModelCapsule.icon(for: model(company: nil)) == .asset("defaultIcon"))
        #expect(HanlinComposerModelCapsule.icon(for: model(company: "COREAI")) == .symbol("cpu"))
        #expect(HanlinComposerModelCapsule.existingAsset("no-such-company-asset") == "defaultIcon")
    }

    /// The stored default is an empty string, which draws an empty space.
    @Test(arguments: [nil, "", "no.such.symbol"] as [String?])
    func aMissingSymbolFallsBack(icon: String?) {
        #expect(HanlinComposerModelCapsule.icon(for: model(identity: "agent", company: "QWEN", icon: icon))
            == .symbol("circle.dotted.circle"))
    }

    @Test func theNameIsTheModelsOwn() {
        #expect(model(company: "QWEN").presentationName == "Model One")
        #expect(model(displayName: nil, company: "QWEN").presentationName == "vendor/model-1")
    }
}
