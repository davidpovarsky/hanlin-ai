#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(Translation)
import Foundation
import HanlinScriptDeviceServices

struct HanlinAppleTranslationDraft {
    struct Item: Identifiable {
        let id: UUID
        var text: String
        var clientIdentifier: String
        var includesClientIdentifier: Bool
        var spansJSON: String

        init(_ input: HanlinAppleTranslationInput = .init(text: "")) {
            id = UUID(); text = input.text; clientIdentifier = input.clientIdentifier ?? ""
            includesClientIdentifier = input.clientIdentifier != nil
            let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            spansJSON = (try? encoder.encode(input.spans ?? [])).map { String(decoding: $0, as: UTF8.self) } ?? "[]"
        }

        func input() throws -> HanlinAppleTranslationInput {
            // The canonical request decoder validates span keys, UTF-16 ranges,
            // Unicode boundaries and operation shape. No parallel UI validator.
            let spans = try JSONSerialization.jsonObject(with: Data(spansJSON.utf8))
            var object: [String: Any] = ["operation": "translate_text", "mode": "interactive",
                "text": text, "spans": spans]
            if includesClientIdentifier { object["clientIdentifier"] = clientIdentifier }
            let json = String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self)
            let request = try HanlinTranslationRequest.decode(json)
            return .init(text: text, clientIdentifier: request.clientIdentifier, spans: request.spans)
        }
    }

    var sourceLanguage = ""
    var targetLanguage = ""
    var preferredStrategy = ""
    var mode: HanlinTranslationMode = .interactive
    var isBatch = false
    var items: [Item] = [.init()]

    init(request: HanlinTranslationRequest? = nil) {
        guard let request else { return }
        sourceLanguage = request.sourceLanguage ?? ""
        targetLanguage = request.targetLanguage ?? ""
        preferredStrategy = request.preferredStrategy?.rawValue ?? ""
        mode = request.effectiveMode
        isBatch = request.operation == .translateBatch
        if let inputs = request.items { items = inputs.map(Item.init) }
        else if let text = request.text {
            items = [.init(.init(text: text, clientIdentifier: request.clientIdentifier, spans: request.spans))]
        }
    }

    func request(operation: HanlinTranslationOperation) throws -> HanlinTranslationRequest {
        var request = HanlinTranslationRequest(operation: operation)
        request.preferredStrategy = HanlinTranslationStrategy(rawValue: preferredStrategy)
        if operation != .supportedLanguages {
            request.targetLanguage = targetLanguage.isEmpty ? nil : targetLanguage
        }
        if operation == .languagePairStatus || operation.usesSession {
            request.sourceLanguage = sourceLanguage.isEmpty ? nil : sourceLanguage
        }
        if operation.usesSession {
            request.mode = operation == .prepareLanguages ? .interactive : mode
        }
        switch operation {
        case .translateText:
            guard let item = items.first else { throw HanlinAppleTranslationRoute.Failure.invalidRoute }
            let input = try item.input()
            request.text = input.text; request.spans = input.spans; request.clientIdentifier = input.clientIdentifier
        case .translateBatch: request.items = try items.map { try $0.input() }
        case .textLanguageStatus: request.text = items.first?.text
        default: break
        }
        try request.validate()
        return request
    }

    mutating func useUnreturnedInputs(from request: HanlinTranslationRequest,
                                     responses: [HanlinAppleTranslationResponse]) {
        guard request.operation == .translateBatch, let inputs = request.items else { return }
        let returned = Set(responses.map(\.requestIndex))
        self = .init(request: request)
        items = inputs.enumerated().filter { !returned.contains($0.offset) }.map { Item($0.element) }
    }
}
#endif
