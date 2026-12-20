import SwiftUI
import HanlinLocalization
import HanlinPlatformContracts

extension EnvironmentValues {
    @Entry var hanlinPinnedCapabilityConfirmation = false
}

/// The same action can live in the fixed Morph toolbar or an embedded form.
public struct HanlinCapabilityConfirmation: View {
    public let id: UUID
    private let isEnabled: Bool
    private let action: () -> Void

    public init(id: UUID, isEnabled: Bool, action: @escaping () -> Void) {
        self.id = id
        self.isEnabled = isEnabled
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: "checkmark")
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
        .accessibilityLabel(Text("hanlin.composer.capabilities.done", bundle: HanlinLocalization.bundle))
        .disabled(!isEnabled)
        .accessibilityIdentifier("hanlin-capability-configuration-done")
    }
}

/// Configuration is edited in the host's existing composer surface. A custom
/// panel receives only a value binding; no tool is invoked by this view.
public struct HanlinCapabilityConfigurationView<CustomPanel: View>: View {
    public let capability: HanlinComposerCapabilityDescriptor
    @Binding private var attachment: HanlinCapabilityAttachment
    @Environment(\.hanlinCapabilityCustomPanelProvider) private var environmentPanelProvider
    @Environment(\.hanlinPinnedCapabilityConfirmation) private var pinnedConfirmation
    private let customPanel: (String, Binding<HanlinJSONValue>) -> CustomPanel
    private let supportsCustomPanel: (String) -> Bool
    private let onDone: () -> Void
    @State private var selectedPanelID: String

    public init(
        capability: HanlinComposerCapabilityDescriptor,
        attachment: Binding<HanlinCapabilityAttachment>,
        supportsCustomPanel: @escaping (String) -> Bool = { _ in true },
        onDone: @escaping () -> Void,
        @ViewBuilder customPanel: @escaping (String, Binding<HanlinJSONValue>) -> CustomPanel
    ) {
        self.capability = capability
        self._attachment = attachment
        self.supportsCustomPanel = supportsCustomPanel
        self.onDone = onDone
        self.customPanel = customPanel
        _selectedPanelID = State(initialValue: capability.configuration?.panels.first?.id ?? "")
    }

    private var panels: [HanlinComposerPanel] { capability.configuration?.panels ?? [] }
    private var selectedPanel: HanlinComposerPanel? {
        panels.first { $0.id == selectedPanelID } ?? panels.first
    }
    private var issues: [HanlinComposerValidationIssue] {
        capability.validationIssues(for: attachment)
    }
    private var hasUnsupportedPanel: Bool {
        panels.contains { panel in
            if let id = panel.customViewID {
                return !supportsCustomPanel(id)
                    && environmentPanelProvider?.supports(id, for: capability.reference) != true
            }
            return false
        }
    }

    @ViewBuilder
    private func customPanelContent(for panelID: String) -> some View {
        if supportsCustomPanel(panelID) {
            customPanel(panelID, $attachment.configuration)
        } else if let panel = environmentPanelProvider?.panel(
            for: panelID, reference: capability.reference, configuration: $attachment.configuration
        ) {
            panel
        } else {
            Text("hanlin.composer.capabilities.customUnavailable", bundle: HanlinLocalization.bundle)
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HanlinToolIdentityIcon(capability: capability)
                Text(capability.composerDisplayName)
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 4)
                if !pinnedConfirmation {
                    HanlinCapabilityConfirmation(id: attachment.id,
                        isEnabled: issues.isEmpty && !hasUnsupportedPanel, action: onDone)
                }
            }
            HanlinToolIdentityEditor(capability: capability)
            if !capability.actions.isEmpty {
                Picker(String(localized: "hanlin.composer.capabilities.action", bundle: HanlinLocalization.bundle),
                       selection: $attachment.actionID) {
                    Text("hanlin.composer.capabilities.chooseActionAutomatically", bundle: HanlinLocalization.bundle)
                        .tag(nil as String?)
                    ForEach(capability.actions) { action in
                        Text(action.composerDisplayName).tag(Optional(action.id))
                    }
                }
                .pickerStyle(.menu)
                .frame(minHeight: 44)
                .accessibilityIdentifier("hanlin-capability-action")
            }
            if panels.count > 1 {
                Picker(String(localized: "hanlin.composer.capabilities.options", bundle: HanlinLocalization.bundle),
                       selection: $selectedPanelID) {
                    ForEach(panels) { panel in Text(panel.title).tag(panel.id) }
                }
                .pickerStyle(.menu)
                .frame(minHeight: 44)
                .accessibilityIdentifier("hanlin-capability-panel")
            }
            if let panel = selectedPanel {
                if let customViewID = panel.customViewID {
                    customPanelContent(for: customViewID)
                        .accessibilityIdentifier("hanlin-capability-custom-panel")
                }
                ForEach(panel.fields) { field in
                    HanlinCapabilityFieldView(field: field, configuration: $attachment.configuration)
                }
            }
            if panels.isEmpty && capability.actions.isEmpty {
                Text("hanlin.composer.capabilities.attachedExplanation", bundle: HanlinLocalization.bundle)
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(issues) { issue in
                Label(String(localized: String.LocalizationValue(issue.message), table: "ComposerNativeTools", bundle: HanlinLocalization.bundle),
                      systemImage: "exclamationmark.circle")
                    .font(.caption).foregroundStyle(.red)
            }
        }
        .font(.subheadline)
        .controlSize(.small)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-capability-configuration")
    }
}

extension HanlinCapabilityConfigurationView where CustomPanel == Text {
    public init(capability: HanlinComposerCapabilityDescriptor,
                attachment: Binding<HanlinCapabilityAttachment>,
                onDone: @escaping () -> Void) {
        self.init(capability: capability, attachment: attachment,
                  supportsCustomPanel: { _ in false }, onDone: onDone) { _, _ in
            Text("hanlin.composer.capabilities.customUnavailable", bundle: HanlinLocalization.bundle)
        }
    }
}

private struct HanlinCapabilityFieldView: View {
    let field: HanlinComposerField
    @Binding var configuration: HanlinJSONValue
    @FocusState private var textIsFocused: Bool

    private var value: HanlinJSONValue? {
        guard case let .object(values) = configuration else { return nil }
        return values[field.key]
    }

    private func setValue(_ value: HanlinJSONValue?) {
        var values: HanlinObject<HanlinJSONValue>
        if case let .object(existing) = configuration { values = existing } else { values = [:] }
        values[field.key] = value
        configuration = .object(values)
    }

    private var stringValue: Binding<String> {
        Binding(get: { if case let .string(text)? = value { text } else { "" } },
                set: { setValue($0.isEmpty && !field.required ? nil : .string($0)) })
    }

    private var numericValue: Binding<HanlinJSONValue?> {
        Binding(get: { value }, set: setValue)
    }

    var body: some View {
        Group {
            switch field.kind {
            case .text:
                LabeledContent(field.composerLabel) {
                    TextField(field.placeholder ?? "", text: stringValue, axis: .vertical)
                        .accessibilityLabel(field.composerLabel)
                        .lineLimit(1...4)
                        .textFieldStyle(.roundedBorder)
                        .focused($textIsFocused)
                        .hanlinComposerFieldFocus(textIsFocused)
                        .hanlinPanelDragControl()
                        .accessibilityIdentifier("hanlin-capability-input-\(field.key)")
                }
            case .toggle:
                switchRow(field.composerLabel, isOn: Binding(
                    get: { if case let .bool(flag)? = value { flag } else { false } },
                    set: { setValue(.bool($0)) }))
            case .number:
                HanlinCapabilityNumberField(title: field.composerLabel, value: numericValue,
                                            accessibilityID: "hanlin-capability-input-\(field.key)")
            case .duration:
                HanlinCapabilityNumberField(title: field.composerLabel, value: numericValue,
                                            accessibilityID: "hanlin-capability-input-\(field.key)")
                Text("hanlin.composer.temporal.seconds", tableName: "ComposerNativeTools", bundle: HanlinLocalization.bundle)
                    .font(.caption).foregroundStyle(.secondary)
            case .date, .time, .dateTime:
                HanlinCapabilityTemporalField(field: field, value: numericValue)
            case .dateRange:
                HanlinCapabilityDateRangeField(field: field, value: numericValue)
            case .choice:
                Picker(field.composerLabel, selection: stringValue) {
                    Text("hanlin.composer.capabilities.noSelection", bundle: HanlinLocalization.bundle).tag("")
                    ForEach(field.options) { option in Text(option.title).tag(option.id) }
                }
                .pickerStyle(.menu)
            case .multiChoice:
                GroupBox(field.composerLabel) {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(field.options) { option in selectionToggle(option) }
                    }
                }
            case .catalog:
                GroupBox(field.composerLabel) {
                    VStack(alignment: .leading, spacing: 8) {
                        OutlineGroup(field.options, children: \.composerChildren) { option in
                            selectionToggle(option)
                        }
                    }
                }
            case .location:
                HanlinCapabilityLocationField(title: field.composerLabel, fieldKey: field.key, value: numericValue,
                                              minimumRadius: field.minimum, maximumRadius: field.maximum)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-capability-field-\(field.key)")
    }

    private func selectionToggle(_ option: HanlinComposerOption) -> some View {
        switchRow(option.title, isOn: Binding(
            get: {
                guard case let .array(items)? = value else { return false }
                return items.contains(.string(option.id))
            },
            set: { selected in
                var items: [HanlinJSONValue]
                if case let .array(existing)? = value { items = existing } else { items = [] }
                items.removeAll { $0 == .string(option.id) }
                if selected { items.append(.string(option.id)) }
                setValue(.array(items))
            }
        ))
        .accessibilityIdentifier("hanlin-capability-option-\(field.key)-\(option.id)")
    }

    // On iPad the native switch exposes the full row to accessibility, but
    // taps between its title and thumb can miss both. Keep the two touch
    // targets disjoint and expose a single native switch to VoiceOver.
    private func switchRow(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 0) {
            Button {
                isOn.wrappedValue.toggle()
            } label: {
                Text(title)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .fixedSize()
        }
        .accessibilityRepresentation {
            Toggle(title, isOn: isOn).toggleStyle(.switch)
        }
    }
}

private extension HanlinComposerOption {
    var composerChildren: [HanlinComposerOption]? { children.isEmpty ? nil : children }
}

/// Keeps the exact native edit until a different bound value arrives. Echoing
/// a parsed value must not turn "0.0" into "0" before the next digit is entered.
struct HanlinCapabilityNumberInputState {
    private(set) var text: String
    private let locale: Locale

    init(value: HanlinJSONValue?, locale: Locale = .current) {
        self.locale = locale
        text = Self.display(value, locale: locale)
    }

    var value: HanlinJSONValue? {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return nil }
        if let number = try? Double(text, format: .number.locale(locale), lenient: false),
           number.isFinite {
            return .number(number)
        }
        // Invalid and intermediate edits reach the schema validator immediately;
        // the field never leaves the previous valid number in the outgoing draft.
        return .string(text)
    }

    mutating func edit(_ text: String) {
        self.text = text
    }

    mutating func synchronize(with value: HanlinJSONValue?) {
        guard self.value != value else { return }
        text = Self.display(value, locale: locale)
    }

    private static func display(_ value: HanlinJSONValue?, locale: Locale) -> String {
        switch value {
        case let .string(raw)?: return raw
        case let .integer(number)?:
            return number.formatted(.number.grouping(.never).locale(locale))
        case let .number(number)?:
            // External map changes retain enough precision to round-trip the
            // coordinate instead of displaying a different three-decimal value.
            return number.formatted(.number.grouping(.never).precision(.significantDigits(1...17)).locale(locale))
        default: return ""
        }
    }
}

/// The shared numeric control keeps raw text locally while the draft receives
/// the parsed number or the actual invalid value on every edit.
struct HanlinCapabilityNumberField: View {
    let title: String
    @Binding var value: HanlinJSONValue?
    var accessibilityID: String = ""
    let usesRemainingWidth: Bool
    @State private var input: HanlinCapabilityNumberInputState
    @FocusState private var inputIsFocused: Bool

    init(title: String, value: Binding<HanlinJSONValue?>, accessibilityID: String = "",
         usesRemainingWidth: Bool = false) {
        self.title = title
        _value = value
        self.accessibilityID = accessibilityID
        self.usesRemainingWidth = usesRemainingWidth
        _input = State(initialValue: HanlinCapabilityNumberInputState(value: value.wrappedValue))
    }

    private var text: Binding<String> {
        Binding(get: { input.text }, set: { raw in
            input.edit(raw)
            value = input.value
        })
    }

    var body: some View {
        // Keep the accessibility frame on the actual editor. In wide forms
        // LabeledContent combined the entire row into one off-target text field.
        // Give precise map coordinates the available row width. Keep the
        // original editor binding and raw digits even when the field loses focus.
        HStack {
            Text(title)
                .frame(maxWidth: usesRemainingWidth ? nil : .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .contentShape(Rectangle())
                .onTapGesture { inputIsFocused = true }
                .accessibilityHidden(true)
            TextField("", text: text)
                .accessibilityLabel(title)
                .textFieldStyle(.roundedBorder)
                .focused($inputIsFocused)
                .hanlinComposerFieldFocus(inputIsFocused)
                .hanlinPanelDragControl()
                .multilineTextAlignment(.trailing)
                .frame(minWidth: 80, idealWidth: 100, maxWidth: usesRemainingWidth ? .infinity : 150)
                .accessibilityIdentifier(accessibilityID)
                #if canImport(UIKit)
                .keyboardType(.numbersAndPunctuation)
                #endif
        }
        .onChange(of: value) { _, updated in
            input.synchronize(with: updated)
        }
    }
}
