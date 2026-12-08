import SwiftUI
import HanlinLocalization
import HanlinPlatformContracts
import HanlinPresentationKit

/// Explicit message choices, distinct from the host's enabled-capability chips.
public struct HanlinCapabilityAttachmentChips: View {
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var timeZone
    public let attachments: [HanlinCapabilityAttachment]
    public let capabilities: [HanlinComposerCapabilityDescriptor]
    public let onEdit: ((HanlinCapabilityAttachment) -> Void)?
    public let onRemove: ((UUID) -> Void)?
    public let onChipFrame: ((UUID, CGRect) -> Void)?

    public init(attachments: [HanlinCapabilityAttachment],
                capabilities: [HanlinComposerCapabilityDescriptor] = [],
                onEdit: ((HanlinCapabilityAttachment) -> Void)? = nil,
                onRemove: ((UUID) -> Void)? = nil,
                onChipFrame: ((UUID, CGRect) -> Void)? = nil) {
        self.attachments = attachments
        self.capabilities = capabilities
        self.onEdit = onEdit
        self.onRemove = onRemove
        self.onChipFrame = onChipFrame
    }

    public var body: some View {
        if !attachments.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(attachments) { attachment in
                        chip(attachment)
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                                onChipFrame?(attachment.id, frame)
                            }
                    }
                }
                .padding(.horizontal, 12)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("hanlin-capability-attachments")
        }
    }

    /// The original individual chip, also used for an inert send snapshot.
    /// It retains its actual layout and saved configuration.
    public func chip(_ attachment: HanlinCapabilityAttachment) -> some View {
        HStack(spacing: 6) {
            if let onEdit {
                Button { onEdit(attachment) } label: {
                    attachmentLabel(attachment)
                        .frame(minWidth: HanlinControlMetrics.minimumHitTarget,
                               minHeight: HanlinControlMetrics.minimumHitTarget)
                        .contentShape(Rectangle())
                }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("hanlin-capability-edit-\(attachment.id.uuidString)-\(attachment.reference.id)")
            } else {
                attachmentLabel(attachment)
            }
            if let onRemove {
                Button { onRemove(attachment.id) } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        .frame(minWidth: HanlinControlMetrics.minimumHitTarget,
                               minHeight: HanlinControlMetrics.minimumHitTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "hanlin.composer.capabilities.remove",
                                           bundle: HanlinLocalization.bundle) + " " + displayName(attachment))
                .accessibilityIdentifier("hanlin-capability-remove-\(attachment.id.uuidString)")
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, onRemove == nil ? 12 : 2)
        .frame(minHeight: 40)
        .background(Color.accentColor.opacity(0.1), in: Capsule())
        .accessibilityElement(children: .contain)
    }

    private func descriptor(_ attachment: HanlinCapabilityAttachment) -> HanlinComposerCapabilityDescriptor? {
        capabilities.first { $0.reference == attachment.reference &&
            ($0.configuration?.schemaVersion ?? 1) == attachment.configurationVersion }
    }

    private func displayName(_ attachment: HanlinCapabilityAttachment) -> String {
        descriptor(attachment)?.composerDisplayName
            ?? HanlinCapabilityDisplay.name(attachment.title, fallback: attachment.reference.kind.composerTitle)
    }

    private func attachmentLabel(_ attachment: HanlinCapabilityAttachment) -> some View {
        let descriptor = descriptor(attachment)
        let detail = descriptor.map {
            HanlinCapabilityDisplay.summary(attachment, descriptor: $0, locale: locale, timeZone: timeZone)
        } ?? ""
        return HStack(spacing: 6) {
            HanlinToolIdentityIcon(
                key: descriptor?.presentationIconKey ?? attachment.presentationIconKey
                    ?? HanlinToolIdentityKey.capability(attachment.reference),
                symbol: descriptor?.systemImage ?? attachment.reference.kind.composerSymbol,
                icons: descriptor?.presentationIcons, size: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(displayName(attachment)).font(.caption.weight(.semibold)).lineLimit(1)
                if !detail.isEmpty {
                    Text(detail).font(.caption2).lineLimit(1).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: 220, alignment: .leading)
        }
        .frame(minHeight: 40)
        .contentShape(Rectangle())
    }
}

public extension HanlinComposerCapabilityDescriptor {
    var composerDisplayName: String {
        HanlinCapabilityDisplay.name(title, fallback: reference.kind.composerTitle)
    }
}

extension HanlinComposerField {
    var composerLabel: String {
        HanlinCapabilityDisplay.name(title, fallback: String(localized: "hanlin.composer.capabilities.options",
                                                            bundle: HanlinLocalization.bundle))
    }
}

extension HanlinComposerAction {
    var composerDisplayName: String {
        HanlinCapabilityDisplay.name(title, fallback: String(localized: "hanlin.composer.capabilities.action",
                                                            bundle: HanlinLocalization.bundle))
    }
}

/// Presentation reads the saved selection, never a guessed runtime operation.
/// Missing metadata cannot turn provider keys or retired options into UI labels.
enum HanlinCapabilityDisplay {
    static func name(_ title: String, fallback: String) -> String {
        let value = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, UUID(uuidString: value) == nil else { return fallback }
        if value.contains("_"), !value.contains(" ") {
            return value.replacingOccurrences(of: "_", with: " ").capitalized
        }
        return value
    }

    static func summary(_ attachment: HanlinCapabilityAttachment,
                        descriptor: HanlinComposerCapabilityDescriptor,
                        locale: Locale, timeZone: TimeZone) -> String {
        guard descriptor.reference == attachment.reference,
              (descriptor.configuration?.schemaVersion ?? 1) == attachment.configurationVersion else { return "" }
        var parts = [String]()
        if let action = descriptor.actions.first(where: { $0.id == attachment.actionID }) {
            parts.append(action.composerDisplayName)
        }
        let fields = descriptor.configuration?.panels.flatMap(\.fields) ?? []
        // Put changes before defaults, preserving schema order within each group.
        let saved = fields.compactMap { field -> (HanlinComposerField, HanlinJSONValue)? in
            guard let value = attachment.value(forKey: field.key), field.validationIssues(for: value).isEmpty else { return nil }
            return (field, value)
        }
        for (field, value) in saved.filter({ $0.0.defaultValue != $0.1 }) + saved.filter({ $0.0.defaultValue == $0.1 }) {
            if field.kind == .choice, value == .string("model"), field.defaultValue == value { continue }
            guard let text = display(value, field: field, locale: locale, timeZone: timeZone), !text.isEmpty else { continue }
            switch (field.key, field.kind) {
            case ("limit", .number) where field.title == String(localized: "Maximum results", bundle: HanlinLocalization.bundle):
                let format = String(localized: "hanlin.composer.compact.results", table: "ComposerNativeTools", bundle: HanlinLocalization.bundle)
                parts.append(String(format: format, locale: locale, text))
            case ("query", .text):
                let search = String(localized: "Search", bundle: HanlinLocalization.bundle)
                parts.append((attachment.actionID == nil ? search + " · " : "") + text)
            case (_, .choice), (_, .multiChoice), (_, .catalog):
                parts.append(text)
            default:
                parts.append(field.composerLabel + " · " + text)
            }
            if parts.count == 3 { break }
        }
        return parts.joined(separator: " · ")
    }

    private static func display(_ value: HanlinJSONValue, field: HanlinComposerField,
                                locale: Locale, timeZone: TimeZone) -> String? {
        func option(_ id: String, in options: [HanlinComposerOption]) -> String? {
            for item in options {
                if item.id == id { return item.title }
                if let nested = option(id, in: item.children) { return nested }
            }
            return nil
        }
        func date(_ value: Date, zone: TimeZone, day: Bool = true, clock: Bool = true) -> String {
            value.formatted(Date.FormatStyle(date: day ? .abbreviated : .omitted,
                                             time: clock ? .shortened : .omitted,
                                             locale: locale, timeZone: zone))
        }
        switch field.kind {
        case .date, .time, .dateTime:
            let zone = field.kind == .dateTime ? timeZone : .gmt
            guard let instant = HanlinComposerTemporalValue.date(from: value, kind: field.kind, timeZone: zone) else { return nil }
            return date(instant, zone: zone, day: field.kind != .time, clock: field.kind != .date)
        case .dateRange:
            guard let interval = HanlinComposerTemporalValue.dateRange(value) else { return nil }
            return date(interval.start, zone: timeZone) + " – " + date(interval.end, zone: timeZone)
        default: break
        }
        switch value {
        case .string(let raw):
            if field.kind == .choice { return option(raw, in: field.options) }
            if let instant = HanlinComposerTemporalValue.dateTime(raw) { return date(instant, zone: timeZone) }
            guard UUID(uuidString: raw) == nil else { return nil }
            return raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        case .array(let items):
            return items.compactMap { item -> String? in
                guard case .string(let key) = item else { return nil }
                return option(key, in: field.options)
            }.joined(separator: ", ")
        case .bool(let enabled):
            return enabled ? String(localized: "hanlin.composer.capabilities.on", bundle: HanlinLocalization.bundle)
                           : String(localized: "hanlin.composer.capabilities.off", bundle: HanlinLocalization.bundle)
        case .integer(let number): return number.formatted(.number.locale(locale))
        case .number(let number): return number.formatted(.number.precision(.significantDigits(1...15)).locale(locale))
        case .object(let location):
            guard let lat = location["latitude"]?.composerNumber, let lon = location["longitude"]?.composerNumber else { return nil }
            let style = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(3)).locale(locale)
            let point = lat.formatted(style) + ", " + lon.formatted(style)
            guard let radius = location["radiusMeters"]?.composerNumber else { return point }
            let distance = Measurement(value: radius, unit: UnitLength.meters)
            return point + " · " + distance.formatted(.measurement(width: .abbreviated, usage: .asProvided).locale(locale))
        case .null: return nil
        }
    }
}

extension HanlinJSONValue {
    var composerNumber: Double? {
        switch self {
        case let .number(value): value
        case let .integer(value): Double(value)
        default: nil
        }
    }
}

/// Read-only rendering for a submitted message or another SDK host.
public struct HanlinCapabilityAttachmentSummary: View {
    public let attachments: [HanlinCapabilityAttachment]
    public let capabilities: [HanlinComposerCapabilityDescriptor]

    public init(attachments: [HanlinCapabilityAttachment],
                capabilities: [HanlinComposerCapabilityDescriptor] = []) {
        self.attachments = attachments
        self.capabilities = capabilities
    }

    public var body: some View {
        HanlinCapabilityAttachmentChips(attachments: attachments, capabilities: capabilities)
    }
}
