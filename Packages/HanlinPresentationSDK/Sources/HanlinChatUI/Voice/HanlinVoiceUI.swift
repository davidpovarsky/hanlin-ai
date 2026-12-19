import SwiftUI

/// Host-supplied actions only. A missing capability is omitted, not emulated.
@MainActor
public struct HanlinVoiceActions {
    public var start: (@MainActor () -> Void)?
    public var toggleMute: (@MainActor () -> Void)?
    public var chooseAudioRoute: (@MainActor () -> Void)?
    public var interrupt: (@MainActor () -> Void)?
    public var end: (@MainActor () -> Void)?
    public var openMicrophoneSettings: (@MainActor () -> Void)?

    public init(
        start: (@MainActor () -> Void)? = nil,
        toggleMute: (@MainActor () -> Void)? = nil,
        chooseAudioRoute: (@MainActor () -> Void)? = nil,
        interrupt: (@MainActor () -> Void)? = nil,
        end: (@MainActor () -> Void)? = nil,
        openMicrophoneSettings: (@MainActor () -> Void)? = nil
    ) {
        self.start = start
        self.toggleMute = toggleMute
        self.chooseAudioRoute = chooseAudioRoute
        self.interrupt = interrupt
        self.end = end
        self.openMicrophoneSettings = openMicrophoneSettings
    }
}

/// Original local rendering inspired by signal-driven voice visualizers.
/// The shape changes only when its real level or host state changes.
/// It has no timer, shader dependency, audio capture, or render-loop ownership.
public struct HanlinVoiceOrb: View {
    public let phase: HanlinVoicePhase
    public let level: Double
    public let tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(phase: HanlinVoicePhase, level: Double, tint: Color = .accentColor) {
        self.phase = phase
        self.level = level.isFinite ? min(1, max(0, level)) : 0
        self.tint = tint
    }

    private var amplitude: Double {
        guard phase == .listening || phase == .speaking, !reduceMotion else { return 0 }
        return level
    }

    public var body: some View {
        ZStack {
            Circle()
                .fill(tint.opacity(0.07))
            Circle()
                .strokeBorder(tint.opacity(0.12), lineWidth: 1)
                .padding(4)
            ForEach(0..<4, id: \.self) { index in
                let offset = Double(index)
                HanlinVoiceContour(
                    amplitude: amplitude * (1 - offset * 0.14),
                    layer: offset
                )
                .stroke(tint.opacity(0.85 - offset * 0.15), lineWidth: 1.7)
                .padding(12 + CGFloat(index) * 10)
            }
            Image(systemName: symbol)
                .font(.system(size: 27, weight: .medium))
                .foregroundStyle(tint)
        }
        .aspectRatio(1, contentMode: .fit)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: amplitude)
        .accessibilityHidden(true)
    }

    private var symbol: String {
        switch phase {
        case .listening: "mic"
        case .speaking: "waveform"
        case .thinking: "ellipsis"
        case .connecting, .reconnecting: "link"
        case .muted: "mic.slash"
        case .error: "exclamationmark"
        case .ended: "checkmark"
        case .idle, .ready: "waveform"
        }
    }
}

private struct HanlinVoiceContour: Shape {
    var amplitude: Double
    let layer: Double

    var animatableData: Double {
        get { amplitude }
        set { amplitude = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let radius = Double(min(rect.width, rect.height)) / 2
        guard radius > 0 else { return Path() }
        var path = Path()
        for index in 0...72 {
            let theta = Double(index) * .pi * 2 / 72
            let ripple = (sin(theta * 3 + layer * 1.25) * 0.6
                + cos(theta * 5 - layer) * 0.4) * amplitude
            let distance = radius * (0.88 + ripple * 0.12)
            let point = CGPoint(
                x: rect.midX + CGFloat(cos(theta) * distance),
                y: rect.midY + CGFloat(sin(theta) * distance)
            )
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

/// Compact or full-size shared presentation. The owning app supplies a live
/// snapshot and commands from its existing session (Hanlin or CommunicationKit).
@MainActor
public struct HanlinVoiceUI: View {
    public enum Size { case compact, full, inChat }
    public let snapshot: HanlinVoiceSnapshot
    public let actions: HanlinVoiceActions
    public let size: Size
    public let tint: Color

    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showTranscript = true

    public init(
        snapshot: HanlinVoiceSnapshot,
        actions: HanlinVoiceActions,
        size: Size = .full,
        tint: Color = .accentColor
    ) {
        self.snapshot = snapshot
        self.actions = actions
        self.size = size
        self.tint = tint
        _showTranscript = State(initialValue: size != .inChat)
    }

    @ViewBuilder private func voiceContainer<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        if size == .inChat { content() }
        else { ScrollView { content() } }
    }

    public var body: some View {
        voiceContainer {
            VStack(spacing: size != .full ? 12 : 24) {
                VStack(spacing: 12) {
                    if size != .inChat {
                        HanlinVoiceOrb(phase: snapshot.phase, level: snapshot.visibleLevel, tint: tint)
                            .frame(maxWidth: size == .compact ? 104 : 232)
                    }
                    Text(statusText)
                        .font(size != .full ? .headline : .title2.weight(.semibold))
                        .accessibilityIdentifier("hanlin-voice-state")
                    if snapshot.connection == .connecting || snapshot.connection == .reconnecting {
                        ProgressView()
                            .controlSize(.small)
                            .accessibilityHidden(true)
                    }
                    if let error = snapshot.errorMessage, snapshot.phase == .error {
                        Text(error)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    if snapshot.permission == .requesting {
                        Text(word("Waiting for microphone permission…", "ממתין להרשאת מיקרופון…"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    if snapshot.isMuted && snapshot.phase != .muted && snapshot.connection == .connected {
                        Label(word("Microphone muted", "המיקרופון מושתק"), systemImage: "mic.slash.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if snapshot.permission == .denied || snapshot.permission == .restricted {
                        Text(word("Microphone access is unavailable.", "אין גישה למיקרופון."))
                            .foregroundStyle(.secondary)
                            .font(.subheadline)
                        if snapshot.permission == .denied, let settings = actions.openMicrophoneSettings {
                            Button(word("Open Settings", "פתיחת הגדרות")) { settings() }
                        }
                    }
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)

                if dynamicType.isAccessibilitySize {
                    VStack(spacing: 12) { controls }
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) { controls }
                        VStack(spacing: 12) { controls }
                    }
                }

                if !snapshot.transcript.isEmpty {
                    DisclosureGroup(word("Transcript", "תמלול"), isExpanded: $showTranscript) {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(snapshot.transcript) { entry in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(entry.speaker == .user ? word("You", "אתם") : word("Agent", "סוכן"))
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                    Text(entry.text)
                                        .font(.body)
                                        .foregroundStyle(.primary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    if !entry.isFinal {
                                        Text(word("Transcribing…", "התמלול מתעדכן…"))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                        .padding(.top, 8)
                    }
                    .padding(16)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20))
                    .accessibilityIdentifier("hanlin-voice-transcript")
                }
            }
            .frame(maxWidth: 540)
            .padding(size != .full ? 12 : 24)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .tint(tint)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: snapshot.phase)
    }

    @ViewBuilder private var controls: some View {
        if snapshot.connection == .idle || snapshot.connection == .ended || snapshot.connection == .failed {
            if let start = actions.start {
                control(word("Start voice", "התחלת שיחה"), "mic.fill", action: start)
                    .disabled(snapshot.permission == .restricted || snapshot.permission == .denied || snapshot.permission == .requesting)
            }
        }
        if snapshot.connection == .connected {
            if let toggleMute = actions.toggleMute, snapshot.permission == .granted {
                control(snapshot.isMuted ? word("Unmute", "ביטול השתקה") : word("Mute", "השתקה"),
                        snapshot.isMuted ? "mic.slash.fill" : "mic.fill", action: toggleMute)
                    .accessibilityIdentifier("hanlin-voice-mute")
            }
            if let route = actions.chooseAudioRoute {
                control(word("Audio", "שמע"), "speaker.wave.2", action: route)
            }
            if snapshot.activity == .speaking || snapshot.activity == .thinking, let interrupt = actions.interrupt {
                control(word("Interrupt", "הפסקת דיבור"), "pause.fill", action: interrupt)
            }
        }
        if snapshot.connection != .ended {
            if let end = actions.end {
                control(word("End", "סיום"), "phone.down.fill", action: end, destructive: true)
                    .accessibilityIdentifier("hanlin-voice-end")
            }
        }
    }

    private func control(_ label: String, _ icon: String, action: @escaping @MainActor () -> Void, destructive: Bool = false) -> some View {
        Button(role: destructive ? .destructive : nil, action: { action() }) {
            Label(label, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 5)
                .frame(minHeight: 44)
        }
        .buttonStyle(.bordered)
        .tint(destructive ? .red : tint)
    }

    private var statusText: String {
        switch snapshot.phase {
        case .idle: word("Ready to start", "מוכן להתחלת שיחה")
        case .connecting: word("Connecting", "מתחבר")
        case .reconnecting: word("Reconnecting", "מתחבר מחדש")
        case .ready: word("Connected", "מחובר")
        case .listening: word("Listening", "מקשיב")
        case .thinking: word("Thinking", "חושב")
        case .speaking: word("Speaking", "מדבר")
        case .muted: word("Microphone muted", "המיקרופון מושתק")
        case .ended: word("Conversation ended", "השיחה הסתיימה")
        case .error: word("Voice session error", "שגיאה בשיחה הקולית")
        }
    }

    private func word(_ english: String, _ hebrew: String) -> String {
        locale.language.languageCode?.identifier == "he" ? hebrew : english
    }
}
