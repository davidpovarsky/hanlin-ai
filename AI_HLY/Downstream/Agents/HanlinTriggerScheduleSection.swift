import HanlinPlatformContracts
import SwiftUI
import HanlinHostContracts

@MainActor
struct HanlinTriggerScheduleSection: View {
    @Binding var schedule: HanlinAgentSchedule
    let validity: (String, Bool) -> Void
    private func text(_ key: String) -> String { HanlinTriggerText.value(key) }

    var body: some View {
        Section {
            Picker(text("trigger.scheduleKind"), selection: Binding(get: { schedule.kind }, set: { kind in
                schedule.kind = kind
                if kind == .calendar, schedule.components == nil {
                    schedule.components = .init(hour: Calendar.current.component(.hour, from: schedule.startAt),
                                                minute: Calendar.current.component(.minute, from: schedule.startAt))
                }
                // Remove field errors only when the corresponding field is absent.
                if kind != .interval { validity("trigger-schedule-interval", true) }
                if kind != .calendar {
                    for field in ["year", "month", "day", "hour", "minute", "second", "weekday", "weekdayOrdinal", "weekOfMonth", "weekOfYear"] {
                        validity("trigger-schedule-component-" + field, true)
                    }
                }
            })) {
                ForEach(HanlinAgentSchedule.Kind.allCases, id: \.self) {
                    Text(text("trigger.schedule." + $0.rawValue)).tag($0)
                }
            }
            DatePicker(text("trigger.startAt"), selection: $schedule.startAt,
                       displayedComponents: [.date, .hourAndMinute])
                .environment(\.timeZone, TimeZone(identifier: schedule.timeZoneIdentifier) ?? .current)
            NavigationLink {
                HanlinTriggerTimeZonePicker(identifier: $schedule.timeZoneIdentifier)
            } label: { LabeledContent(text("trigger.timeZone"), value: schedule.timeZoneIdentifier) }
            if schedule.kind == .interval {
                HanlinAgentOptionalNumberField(text("trigger.intervalSeconds"), key: "trigger-schedule-interval",
                    value: $schedule.intervalSeconds, placeholder: text("trigger.required"), validity: validity)
            }
            if schedule.kind == .calendar {
                NavigationLink(text("trigger.calendarComponents")) {
                    HanlinTriggerCalendarComponentsView(components: Binding(
                        get: { schedule.components ?? .init() }, set: { schedule.components = $0 }),
                        validity: validity)
                }
                Picker(text("trigger.repeatedTime"), selection: $schedule.repeatedTimePolicy) {
                    ForEach(HanlinAgentSchedule.RepeatedTimePolicy.allCases, id: \.self) {
                        Text(text("trigger.repeatedTime." + $0.rawValue)).tag($0)
                    }
                }
            }
            Picker(text("trigger.missedRuns"), selection: Binding(get: { schedule.missedRunPolicy }, set: { policy in
                schedule.missedRunPolicy = policy
                if policy != .skip { validity("trigger-schedule-tolerance", true) }
            })) {
                ForEach(HanlinAgentSchedule.MissedRunPolicy.allCases, id: \.self) {
                    Text(text("trigger.missed." + $0.rawValue)).tag($0)
                }
            }
            if schedule.missedRunPolicy == .skip {
                HanlinAgentOptionalNumberField(text("trigger.toleranceSeconds"), key: "trigger-schedule-tolerance",
                    value: $schedule.latenessToleranceSeconds, positive: false, placeholder: "0", validity: validity)
            }
        } header: { Text(text("trigger.scheduleTitle")).hanlinHostSecondaryText() }
        footer: { Text(text("trigger.scheduleFooter")).hanlinHostSecondaryText() }
    }
}

@MainActor
private struct HanlinTriggerCalendarComponentsView: View {
    @Binding var components: HanlinAgentSchedule.Components
    let validity: (String, Bool) -> Void
    private func field(_ key: String, path: WritableKeyPath<HanlinAgentSchedule.Components, Int?>) -> some View {
        HanlinAgentOptionalNumberField(HanlinTriggerText.value("trigger.component." + key),
            key: "trigger-schedule-component-" + key,
            value: Binding(get: { components[keyPath: path].map(Double.init) },
                           set: { components[keyPath: path] = $0.flatMap { Int(exactly: $0) } }),
            integer: true, positive: false, placeholder: HanlinTriggerText.value("trigger.any"),
            validity: validity)
    }
    var body: some View {
        HanlinHostForm {
            Section {
                field("year", path: \.year)
                field("month", path: \.month)
                field("day", path: \.day)
                field("hour", path: \.hour)
                field("minute", path: \.minute)
                field("second", path: \.second)
            }
            Section {
                field("weekday", path: \.weekday)
                field("weekdayOrdinal", path: \.weekdayOrdinal)
                field("weekOfMonth", path: \.weekOfMonth)
                field("weekOfYear", path: \.weekOfYear)
            } footer: { Text(HanlinTriggerText.value("trigger.componentsFooter")).hanlinHostSecondaryText() }
        }
        .navigationTitle(HanlinTriggerText.value("trigger.calendarComponents"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct HanlinTriggerTimeZonePicker: View {
    @Binding var identifier: String
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    private var identifiers: [String] {
        TimeZone.knownTimeZoneIdentifiers.filter {
            query.isEmpty || $0.localizedStandardContains(query) ||
                (TimeZone(identifier: $0)?.localizedName(for: .standard, locale: .current)?.localizedStandardContains(query) ?? false)
        }
    }
    var body: some View {
        HanlinHostList {
            Section {
                Button {
                    identifier = TimeZone.current.identifier; dismiss()
                } label: {
                    LabeledContent(HanlinTriggerText.value("trigger.currentTimeZone"), value: TimeZone.current.identifier)
                }
            }
            ForEach(identifiers, id: \.self) { item in
                Button { identifier = item; dismiss() } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(item).foregroundStyle(.primary)
                            if let name = TimeZone(identifier: item)?.localizedName(for: .standard, locale: .current) {
                                Text(name).font(.caption).hanlinSecondaryForeground()
                            }
                        }
                        Spacer()
                        if identifier == item { Image(systemName: "checkmark").accessibilityLabel(HanlinTriggerText.value("trigger.selected")) }
                    }
                }
            }
        }
        .searchable(text: $query)
        .navigationTitle(HanlinTriggerText.value("trigger.timeZone"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
