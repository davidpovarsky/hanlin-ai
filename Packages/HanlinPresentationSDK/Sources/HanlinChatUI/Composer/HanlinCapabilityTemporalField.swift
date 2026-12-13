import SwiftUI
import HanlinLocalization
import HanlinPlatformContracts

/// A temporal value is committed only after an explicit selection. An empty or
/// invalid imported value never silently turns into the current date.
struct HanlinCapabilityTemporalField: View {
    let field: HanlinComposerField
    @Binding var value: HanlinJSONValue?
    @Environment(\.timeZone) private var timeZone

    // Civil dates and wall-clock values use a fixed picker zone, so a DST
    // transition cannot change their wire value. Absolute timestamps stay local.
    private var pickerTimeZone: TimeZone { field.kind == .dateTime ? timeZone : .gmt }

    private var selectedDate: Date? {
        HanlinComposerTemporalValue.date(from: value, kind: field.kind, timeZone: pickerTimeZone)
    }

    private var selection: Binding<Date> {
        Binding(
            get: { selectedDate ?? Date() },
            set: { value = HanlinComposerTemporalValue.value(
                from: $0, kind: field.kind, timeZone: pickerTimeZone
            ) }
        )
    }

    private var components: DatePickerComponents {
        switch field.kind {
        case .date: .date
        case .time: .hourAndMinute
        default: [.date, .hourAndMinute]
        }
    }

    var body: some View {
        Group {
            if selectedDate != nil {
                DatePicker(field.composerLabel, selection: selection, displayedComponents: components)
                    .environment(\.timeZone, pickerTimeZone)
                    .accessibilityIdentifier("hanlin-capability-input-\(field.key)")
                if !field.required {
                    Button {
                        value = nil
                    } label: {
                        Text("hanlin.composer.temporal.clear", tableName: "ComposerNativeTools", bundle: HanlinLocalization.bundle)
                    }
                    .accessibilityIdentifier("hanlin-capability-clear-\(field.key)")
                }
            } else {
                LabeledContent(field.composerLabel) {
                    Button {
                        value = HanlinComposerTemporalValue.value(
                            from: Date(), kind: field.kind, timeZone: timeZone
                        )
                    } label: {
                        Text("hanlin.composer.temporal.choose", tableName: "ComposerNativeTools", bundle: HanlinLocalization.bundle)
                    }
                    .accessibilityIdentifier("hanlin-capability-choose-\(field.key)")
                }
            }
        }
        .frame(minHeight: 44)
    }
}

struct HanlinCapabilityDateRangeField: View {
    let field: HanlinComposerField
    @Binding var value: HanlinJSONValue?

    private func endpoint(_ key: String) -> Binding<HanlinJSONValue?> {
        Binding(
            get: {
                guard case let .object(values)? = value else { return nil }
                return values[key]
            },
            set: { updated in
                var values: HanlinObject<HanlinJSONValue>
                if case let .object(existing)? = value { values = existing } else { values = [:] }
                values[key] = updated
                value = values.isEmpty ? nil : .object(values)
            }
        )
    }

    var body: some View {
        GroupBox(field.composerLabel) {
            VStack(alignment: .leading, spacing: 10) {
                HanlinCapabilityTemporalField(
                    field: .init(
                        key: field.key + ".start",
                        title: String(localized: "hanlin.composer.temporal.start", table: "ComposerNativeTools", bundle: HanlinLocalization.bundle),
                        kind: .dateTime, required: field.required
                    ),
                    value: endpoint("start")
                )
                HanlinCapabilityTemporalField(
                    field: .init(
                        key: field.key + ".end",
                        title: String(localized: "hanlin.composer.temporal.end", table: "ComposerNativeTools", bundle: HanlinLocalization.bundle),
                        kind: .dateTime, required: field.required
                    ),
                    value: endpoint("end")
                )
            }
        }
    }
}
