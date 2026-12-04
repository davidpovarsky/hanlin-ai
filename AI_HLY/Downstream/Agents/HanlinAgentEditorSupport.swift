import Foundation
import SwiftUI
import UniformTypeIdentifiers
import HanlinLocalization
import HanlinHostContracts
import HanlinPlatformContracts

enum HanlinAgentEditorText {
    static func string(_ key: String) -> String {
        String(localized: String.LocalizationValue(key), table: "AgentProfiles", bundle: HanlinLocalization.bundle)
    }

    static func exposure(_ value: HanlinAgentToolExposure) -> String {
        switch value {
        case .direct: string("Direct")
        case .deferred: string("Discover when needed")
        case .disabled: string("Disabled")
        }
    }

    static func memory(_ value: HanlinAgentMemoryScope) -> String {
        switch value {
        case .conversation: string("This conversation")
        case .agent: string("This agent")
        case .shared: string("Shared workspace")
        case .off: string("Off")
        }
    }

    static func home(_ value: HanlinAgentHomeConfiguration.Kind) -> String {
        switch value {
        case .standard: string("Standard")
        case .starterPrompts: string("Conversation starters")
        case .openUI: string("Interactive page")
        case .miniApp: string("MiniApp")
        }
    }
}

/// The picker uses row IDs; profiles retain the original provider/model reference.
@MainActor
enum HanlinAgentEditorFallbackModelSelection {
    static func binding(reference: Binding<HanlinModelReference?>, models: [AllModels]) -> Binding<UUID?> {
        Binding(
            get: {
                guard let selected = reference.wrappedValue else { return nil }
                return models.first {
                    $0.identity == "model" && $0.company == selected.provider
                        && restoreBaseModelName(from: $0.name ?? "")
                            == restoreBaseModelName(from: selected.modelID)
                }?.id
            },
            set: { id in
                reference.wrappedValue = models.first { $0.id == id }.map {
                    HanlinModelReference(provider: $0.company ?? "",
                        modelID: restoreBaseModelName(from: $0.name ?? ""))
                }
            })
    }
}

struct HanlinAgentProfileDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data

    @MainActor
    init(profile: HanlinAgentProfile) throws {
        // The original codec also persists profiles. Enforce credential-free
        // sharing at this boundary without rewriting stored configuration.
        try Self.requireShareable(profile)
        data = try profile.exportedData()
    }

    @MainActor
    private static func requireShareable(_ profile: HanlinAgentProfile) throws {
        if let finding = try HanlinAgentCreatorPrivacy.credentialFindings(in: profile).first(where: \.blocksSave) {
            throw HanlinAgentProfileError.invalid(finding.explanation)
        }
        // Team profiles carry the same editable instructions as their parent.
        for team in profile.teams {
            for member in team.members {
                if let child = member.dynamicProfile { try requireShareable(child) }
            }
        }
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        _ = try HanlinAgentProfile.imported(from: data)
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// Keep the actual edit, including a trailing newline, while publishing only
/// durable references. Echoing the array must not erase the next empty line.
struct HanlinAgentLineListField: View {
    let title: String
    @Binding var values: [String]
    @State private var text: String

    init(title: String, values: Binding<[String]>) {
        self.title = title
        _values = values
        _text = State(initialValue: values.wrappedValue.joined(separator: "\n"))
    }
    private static func lines(_ text: String) -> [String] {
        text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
    var body: some View {
        TextEditor(text: $text)
            .frame(minHeight: 100)
            .accessibilityLabel(title)
            .onChange(of: text) { _, newValue in values = Self.lines(newValue) }
            .onChange(of: values) { _, newValue in
                if Self.lines(text) != newValue { text = newValue.joined(separator: "\n") }
            }
    }
}

/// Invalid native text is visibly retained. It never turns into an unbounded
/// execution setting or silently changes the previously selected value.
struct HanlinAgentOptionalNumberField: View {
    let title: String
    let key: String
    let integer: Bool
    let positive: Bool
    let placeholder: String?
    @Binding var value: Double?
    let validity: (String, Bool) -> Void
    @State private var text: String
    @State private var invalid = false
    @Environment(\.locale) private var locale

    init(_ title: String, key: String, value: Binding<Double?>, integer: Bool = false,
         positive: Bool = true, placeholder: String? = nil, validity: @escaping (String, Bool) -> Void) {
        self.title = title; self.key = key; self.integer = integer; self.positive = positive; self.placeholder = placeholder
        self._value = value; self.validity = validity
        _text = State(initialValue: value.wrappedValue.map { $0.formatted(.number.grouping(.never).precision(.significantDigits(1...17))) } ?? "")
    }

    private func edit(_ raw: String) {
        text = raw
        if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            value = nil; invalid = false; validity(key, true); return
        }
        guard let number = try? Double(raw, format: .number.locale(locale), lenient: false),
              number.isFinite, !positive || number > 0,
              !integer || (number.rounded(.towardZero) == number && Int(exactly: number) != nil) else {
            invalid = true; validity(key, false); return
        }
        invalid = false; validity(key, true); value = number
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent(title) {
                TextField(placeholder ?? HanlinAgentEditorText.string("No user limit"), text: Binding(get: { text }, set: edit))
                    .multilineTextAlignment(.trailing)
                    .keyboardType(.numbersAndPunctuation)
                    .accessibilityIdentifier("hanlin-agent-number-" + key)
            }
            if invalid {
                Text(HanlinAgentEditorText.string(integer ? (positive ? "Enter a positive whole number or leave empty." : "Enter a whole number or leave empty.") : "Enter a valid number or leave empty."))
                    .font(.caption).foregroundStyle(.red)
            }
        }
        .onChange(of: value) { _, newValue in
            guard !invalid else { return }
            let parsed = try? Double(text, format: .number.locale(locale), lenient: false)
            if parsed != newValue {
                text = newValue.map { $0.formatted(.number.grouping(.never).precision(.significantDigits(1...17)).locale(locale)) } ?? ""
            }
        }
    }
}

struct HanlinAgentJSONField: View {
    let title: String
    let key: String
    @Binding var value: HanlinJSONValue?
    let requiredObject: Bool
    let validity: (String, Bool) -> Void
    @State private var text: String
    @State private var invalid = false

    init(_ title: String, key: String, value: Binding<HanlinJSONValue?>,
         requiredObject: Bool = false, validity: @escaping (String, Bool) -> Void) {
        self.title = title; self.key = key; self._value = value
        self.requiredObject = requiredObject; self.validity = validity
        _text = State(initialValue: Self.display(value.wrappedValue))
    }
    private static func display(_ value: HanlinJSONValue?) -> String {
        guard let value, let data = try? value.canonicalJSONData() else { return "" }
        return String(decoding: data, as: UTF8.self)
    }
    private func edit(_ raw: String) {
        text = raw
        if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !requiredObject {
            value = nil; invalid = false; validity(key, true); return
        }
        do {
            let parsed = try HanlinJSONValue.decodeCanonicalJSON(Data(raw.utf8))
            if requiredObject {
                guard case .object = parsed else { throw CocoaError(.propertyListReadCorrupt) }
            }
            value = parsed; invalid = false; validity(key, true)
        } catch { invalid = true; validity(key, false) }
    }
    var body: some View {
        VStack(alignment: .leading) {
            Text(title).font(.subheadline)
            TextEditor(text: Binding(get: { text }, set: edit))
                .font(.system(.body, design: .monospaced))
                .frame(minHeight: 100)
                .environment(\.layoutDirection, .leftToRight)
                .accessibilityLabel(title)
                .accessibilityIdentifier("hanlin-agent-json-" + key)
            if invalid {
                Text(HanlinAgentEditorText.string("Enter valid JSON.")).font(.caption).foregroundStyle(.red)
            }
        }
        .onChange(of: value) { _, updated in
            guard !invalid, (try? HanlinJSONValue.decodeCanonicalJSON(Data(text.utf8))) != updated else { return }
            text = Self.display(updated)
        }
    }
}
