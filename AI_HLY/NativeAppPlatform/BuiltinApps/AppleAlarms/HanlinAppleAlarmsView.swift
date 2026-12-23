#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AlarmKit)
import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices
import HanlinPlatformContracts
import SwiftUI
import UIKit

@MainActor
struct HanlinAppleAlarmsView: View {
    private let routeError: String?
    @State private var selectedAlarmID: UUID?
    @State private var controller = HanlinAppleAlarmsController()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    init(initialAlarmID: UUID? = nil, routeError: String? = nil) {
        _selectedAlarmID = State(initialValue: initialAlarmID)
        self.routeError = routeError
    }

    private func text(_ key: String) -> String { HanlinAppleAlarmText.string(key) }

    var body: some View {
        Group {
            if let routeError {
                ContentUnavailableView {
                    Label(text("Alarm unavailable"), systemImage: "alarm")
                } description: { Text(routeError) }
            } else if !controller.isAuthorized {
                authorizationView
            } else if let id = selectedAlarmID {
                HanlinAppleAlarmDetailView(controller: controller, alarmID: id)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button {
                                selectedAlarmID = nil
                            } label: { Label(text("All alarms"), systemImage: "list.bullet") }
                        }
                    }
            } else {
                alarmsList
            }
        }
        .navigationTitle(text("Alarms and timers"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .secondaryAction) {
                Button {
                    Task { await controller.refresh() }
                } label: { Label(text("Refresh"), systemImage: "arrow.clockwise") }
                    .disabled(controller.isLoading)
                    .accessibilityIdentifier("hanlin-alarms-refresh")
            }
        }
        .task(id: controller.authorizationStatus + (scenePhase == .active ? ":active" : ":inactive")) {
            guard routeError == nil, scenePhase == .active else { return }
            await controller.observe()
        }
    }

    private var authorizationView: some View {
        ContentUnavailableView {
            Label(text("Allow alarms"), systemImage: "alarm")
        } description: {
            Text(controller.authorizationStatus == "denied"
                ? HanlinAppleAlarmText.naming("Allow alarms for %@ in Settings to control this alarm.")
                : HanlinAppleAlarmText.naming("%@ needs permission to show and control its alarms."))
            if let error = controller.loadError {
                Text(error).foregroundStyle(.red)
            }
        } actions: {
            if controller.authorizationStatus == "notDetermined" {
                Button(text("Allow alarms")) { Task { await controller.requestAuthorization() } }
                    .buttonStyle(.borderedProminent).hanlinHostProminentLabel()
                    .disabled(controller.requestingAuthorization)
                    .accessibilityIdentifier("hanlin-alarms-authorize")
            } else {
                Button(text("Open Settings")) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .buttonStyle(.borderedProminent).hanlinHostProminentLabel()
                .accessibilityIdentifier("hanlin-alarms-settings")
            }
            if controller.requestingAuthorization { ProgressView() }
        }
    }

    private var alarmsList: some View {
        HanlinHostList {
            if controller.isLoading && !controller.hasLoaded {
                ProgressView(text("Loading alarms"))
            }
            if let error = controller.loadError {
                Section {
                    Text(error).foregroundStyle(.red).textSelection(.enabled)
                        .accessibilityIdentifier("hanlin-alarms-error")
                }
            }
            if controller.hasLoaded && controller.alarms.isEmpty {
                ContentUnavailableView {
                    Label(text("No alarms"), systemImage: "alarm")
                } description: {
                    Text(HanlinAppleAlarmText.naming("Your %@ alarms and timers appear here."))
                }
            }
            ForEach(controller.alarms, id: \.id) { alarm in
                NavigationLink {
                    HanlinAppleAlarmDetailView(controller: controller, alarmID: alarm.id)
                } label: {
                    HanlinAppleAlarmRow(alarm: alarm, isUpdating: controller.busyIDs.contains(alarm.id))
                }
                .accessibilityIdentifier("hanlin-alarm-row-" + alarm.id.uuidString)
            }
        }
        .refreshable { await controller.refresh() }
        .accessibilityIdentifier("hanlin-alarms-list")
    }
}

@MainActor
private struct HanlinAppleAlarmRow: View {
    let alarm: HanlinAppleAlarmValue
    let isUpdating: Bool
    @Environment(\.locale) private var locale

    private var title: String {
        if let schedule = alarm.schedule {
            switch schedule.kind {
            case .fixed:
                if let date = schedule.fixedDate {
                    return date.formatted(.dateTime.month().day().hour().minute().locale(locale))
                }
            case .relative:
                if let hour = schedule.hour, let minute = schedule.minute {
                    return HanlinAppleAlarmDisplay.civilTime(hour: hour, minute: minute, locale: locale)
                }
            }
        }
        if let seconds = alarm.preAlertSeconds { return HanlinAppleAlarmDisplay.duration(seconds) }
        return HanlinAppleAlarmText.string("Alarm")
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: alarm.schedule == nil ? "timer" : "alarm")
                .foregroundStyle(.tint).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(HanlinAppleAlarmDisplay.state(alarm.state)).font(.subheadline).hanlinSecondaryForeground()
                if let schedule = alarm.schedule, schedule.kind == .relative {
                    Text(HanlinAppleAlarmDisplay.weekdays(schedule.weekdays ?? [], locale: locale))
                        .font(.caption).hanlinSecondaryForeground()
                }
            }
            if isUpdating { Spacer(); ProgressView() }
        }
        .padding(.vertical, 4)
    }
}

@MainActor
private struct HanlinAppleAlarmDetailView: View {
    let controller: HanlinAppleAlarmsController
    let alarmID: UUID
    @Environment(\.locale) private var locale

    private func text(_ key: String) -> String { HanlinAppleAlarmText.string(key) }

    var body: some View {
        Group {
            if let alarm = controller.alarm(id: alarmID) {
                details(alarm)
            } else if !controller.hasLoaded && controller.isLoading {
                ProgressView(text("Loading alarms"))
            } else {
                ContentUnavailableView {
                    Label(text("Alarm unavailable"), systemImage: "alarm")
                } description: {
                    Text(controller.loadError ?? text("This alarm is no longer available."))
                    if let notice = controller.notices[alarmID] { Text(notice) }
                    if let error = controller.actionErrors[alarmID] { Text(error).foregroundStyle(.red) }
                }
            }
        }
        .navigationTitle(text("Alarm details"))
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("hanlin-alarm-detail-" + alarmID.uuidString)
    }

    private func details(_ alarm: HanlinAppleAlarmValue) -> some View {
        HanlinHostForm {
            Section {
                LabeledContent(text("Status"), value: HanlinAppleAlarmDisplay.state(alarm.state))
                if controller.busyIDs.contains(alarm.id) { ProgressView(text("Updating alarm")) }
            }
            if let schedule = alarm.schedule {
                Section(header: Text(text("Schedule")).hanlinHostSecondaryText()) {
                    switch schedule.kind {
                    case .fixed:
                        if let date = schedule.fixedDate {
                            LabeledContent(text("Scheduled time")) {
                                Text(date, format: .dateTime.weekday().month().day().hour().minute())
                            }
                        }
                    case .relative:
                        if let hour = schedule.hour, let minute = schedule.minute {
                            LabeledContent(text("Time"), value: HanlinAppleAlarmDisplay.civilTime(
                                hour: hour, minute: minute, locale: locale))
                        }
                        LabeledContent(text("Repeats"), value: HanlinAppleAlarmDisplay.weekdays(
                            schedule.weekdays ?? [], locale: locale))
                    }
                }
            }
            if alarm.preAlertSeconds != nil || alarm.snoozeSeconds != nil {
                Section(header: Text(text("Duration")).hanlinHostSecondaryText()) {
                    if let seconds = alarm.preAlertSeconds {
                        LabeledContent(text("Countdown duration"), value: HanlinAppleAlarmDisplay.duration(seconds))
                    }
                    if let seconds = alarm.snoozeSeconds {
                        LabeledContent(text("Snooze duration"), value: HanlinAppleAlarmDisplay.duration(seconds))
                    }
                }
            }
            Section(header: Text(text("Actions")).hanlinHostSecondaryText()) {
                ForEach(HanlinAppleAlarmDisplay.actions(for: alarm), id: \.self) { operation in
                    let action = HanlinAppleAlarmDisplay.action(operation)
                    Button(role: operation == .cancel ? .destructive : nil) {
                        Task { await controller.perform(operation, id: alarm.id) }
                    } label: { Label(action.title, systemImage: action.symbol) }
                        .disabled(controller.busyIDs.contains(alarm.id))
                        .accessibilityIdentifier("hanlin-alarm-" + operation.rawValue + "-" + alarm.id.uuidString)
                }
            }
            if controller.notices[alarm.id] != nil || controller.actionErrors[alarm.id] != nil || controller.loadError != nil {
                Section {
                    if let notice = controller.notices[alarm.id] {
                        Text(notice).hanlinSecondaryForeground()
                            .accessibilityIdentifier("hanlin-alarm-operation-receipt")
                    }
                    if let error = controller.actionErrors[alarm.id] ?? controller.loadError {
                        Text(error).foregroundStyle(.red).textSelection(.enabled)
                            .accessibilityIdentifier("hanlin-alarm-operation-error")
                    }
                }
            }
            Section(header: Text(text("Alarm ID")).hanlinHostSecondaryText()) {
                Text(alarm.id.uuidString).font(.caption.monospaced()).textSelection(.enabled)
            }
        }
        .refreshable { await controller.refresh() }
    }
}
#endif
