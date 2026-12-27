import Foundation
import Testing
@testable import AI_Hanlin

@Suite("Application save relevance")
struct HanlinApplicationSaveRelevanceTests {
    private typealias Change = HanlinSaveChange

    @Test(arguments: ["APIKeys", "AllModels", "PromptRepo"])
    func sameStoreChangesIncludeEveryPublicationInput(_ entity: String) {
        let own = Change(storeID: "catalog", entity: entity)
        let other = Change(storeID: "other", entity: entity)
        #expect(Change.isRelevant([own], storeIDs: ["catalog"]))
        #expect(!Change.isRelevant([other], storeIDs: ["catalog"]))
        #expect(Change.isRelevant([other, own], storeIDs: ["chat", "catalog"]))
    }

    @Test func storeAndEntityMustMatchOnTheSameIdentifier() {
        let unrelated = Change(storeID: "catalog", entity: "ChatRecords")
        let foreign = Change(storeID: "reader", entity: "APIKeys")
        #expect(!Change.isRelevant([unrelated, foreign], storeIDs: ["catalog"]))
        #expect(!Change.isRelevant([.init(storeID: "reader", entity: "ReadingPosition")], storeIDs: ["catalog"]))
        #expect(!Change.isRelevant([.init(storeID: "catalog", entity: "ChatMessages")], storeIDs: ["catalog"]))
    }

    @Test func unknownOrIncompleteChangesAreDelivered() {
        let unrelated = Change(storeID: "catalog", entity: "ChatRecords")
        #expect(Change.isRelevant([], storeIDs: ["catalog"]))
        #expect(Change.isRelevant([unrelated], storeIDs: []))
        #expect(Change.isRelevant([unrelated, .init(storeID: nil, entity: "APIKeys")], storeIDs: ["catalog"]))
        #expect(Change.isRelevant([.init(storeID: "", entity: "AllModels")], storeIDs: ["catalog"]))
        #expect(Change.isRelevant([.init(storeID: "catalog", entity: "")], storeIDs: ["catalog"]))
    }
}
