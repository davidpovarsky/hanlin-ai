import SwiftUI
import UIKit
import HanlinChatUI

/// These are local, deterministic fixtures. No request is sent to a model.
private enum ResponseFixture: String, CaseIterable, Identifiable {
    case shortHebrew, shortEnglish, mixedDirection, longAnswer, markdown, table, code, math,
         unicode, links, rapidBursts, slowStream, longThinking, activityPhases, images, imagesOnly,
         empty, cancellation, history, custom

    var id: String { rawValue }
    var title: String {
        switch self {
        case .shortHebrew: "עברית · תשובה קצרה"
        case .shortEnglish: "English · short reply"
        case .mixedDirection: "עברית / English · mixed RTL"
        case .longAnswer: "Long · multiple paragraphs"
        case .markdown: "Markdown · headings and lists"
        case .table: "Markdown · table"
        case .code: "Code · fenced block"
        case .math: "Math · inline and block"
        case .unicode: "Unicode · emoji, nikud, accents"
        case .links: "Links · inline formatting"
        case .rapidBursts: "Burst · irregular fast deltas"
        case .slowStream: "Slow · sparse deltas"
        case .longThinking: "Thinking · 12-second wait"
        case .activityPhases: "Thinking · nine orb phases"
        case .images: "Images · text then photo cards"
        case .imagesOnly: "Images · image-only reply"
        case .empty: "Empty response"
        case .cancellation: "Cancel · halfway through"
        case .history: "History · completed, no replay"
        case .custom: "Custom · edit your own answer"
        }
    }
    var text: String {
        switch self {
        case .shortHebrew: "שלום! הנה תשובה קצרה שמדגימה את הופעת המילים, את הטשטוש ואת המעבר מחשיבה לתשובה."
        case .shortEnglish: "Here is a short answer. Watch how the new words arrive as the response streams in."
        case .mixedDirection: "הנה בדיקה של Hanlin SDK 27.0 עם English words, מספרים 12345, וקישור [Apple](https://developer.apple.com). האם המעבר בין הכיוונים נראה טבעי?"
        case .longAnswer: (1...12).map { i in "## Paragraph \(i)\n\nA native chat transcript should remain readable as a response grows. The earlier paragraphs stay in place while new text arrives. Scroll upward, select text, and return to the latest paragraph. זהו משפט בעברית לבדיקת מעברים ושבירת שורות." }.joined(separator: "\n\n")
        case .markdown: "# A structured answer\n\n**Bold words**, *italic emphasis*, and `inline code`.\n\n## Three steps\n\n1. Think through the question.\n2. Stream the next words.\n3. Finish without replaying history.\n\n- A bullet\n- Another bullet\n\n> A quotation to test paragraph layout."
        case .table: "### Sample results\n\n| Item | Value | State |\n| --- | ---: | --- |\n| Alpha | 12 | Ready |\n| Beta | 39 | Waiting |\n| Gamma | 101 | Done |\n\nThe final paragraph follows the table."
        case .code: "Here is a Swift example:\n\n```swift\nstruct Result: Codable {\n    let message: String\n    let count: Int\n}\n\nfunc greet(_ name: String) -> String {\n    return \"Hello, \\(name)!\"\n}\n```\n\nThe code fence should remain selectable."
        case .math: "Inline math: $E = mc^2$.\n\n$$\\frac{-b \\pm \\sqrt{b^2-4ac}}{2a}$$\n\nThe equation and surrounding text should remain intact."
        case .unicode: "שָׁלוֹם עוֹלָם! Café — café. 👨‍👩‍👧‍👦 🧑🏽‍💻 🇮🇱 🇹🇭. こんにちは、世界。 Ελληνικά. العربية."
        case .links: "Visit [Apple Developer](https://developer.apple.com), then [GitHub](https://github.com). **Bold**, ~~struck out~~, *italic*, and `let x = 1` remain interactive Markdown."
        case .rapidBursts: "This stream arrives in irregular bursts. Some updates contain a whole sentence, others only a short fragment. The renderer must not restart the already displayed text. " + String(repeating: "One more burst arrives with several fresh words. ", count: 7)
        case .slowStream: "One word at a time. Each delta arrives slowly enough to inspect its animation."
        case .longThinking: "After twelve seconds of local simulated thinking, the answer begins. The timer stops when the first delta arrives."
        case .activityPhases: "The nine selected activity states are complete. Each transition was driven by an explicit local fixture phase."
        case .images: "Here's a chill week: Bangkok for two days of street food and temples, Chiang Mai for three days of night markets and a cooking class, then two beach days in Krabi."
        case .imagesOnly, .empty: ""
        case .cancellation: String(repeating: "This deliberately long answer can be stopped halfway through. ", count: 14)
        case .history: "This response was already completed before it was displayed. **No entrance animation should replay.**"
        case .custom: "Write your own response below. You can test your own Markdown, Hebrew, English, emoji, and code."
        }
    }
    var includesImages: Bool { self == .images || self == .imagesOnly }
}

private enum ChunkStyle: String, CaseIterable, Identifiable {
    case characters, words, bursts
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

@MainActor
struct LabResponseMotionView: View {
    @Binding var selection: HanlinResponseMotion
    let hebrew: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var fixture: ResponseFixture = .shortHebrew
    @State private var chunkStyle: ChunkStyle = .words
    @State private var interval = 75.0
    @State private var wait = 2.0
    @State private var text = ""
    @State private var custom = ResponseFixture.custom.text
    @State private var chunks: [String] = []
    @State private var cursor = 0
    @State private var task: Task<Void, Never>?
    @State private var generation = UUID()
    @State private var began: Date?
    @State private var phase = HanlinOrbPhase.scanning
    @State private var phaseTitle = "Thinking"
    @State private var running = false
    @State private var thinking = false
    @State private var paused = false
    @State private var pausedAt: Date?
    @State private var stepping = false
    @State private var cancelled = false
    @State private var showsImages = false
    @State private var imageReplay = 0
    @State private var scheme: ColorScheme? = nil
    @State private var rtl = false
    @State private var reduce = false
    @State private var orbSize = 90.0
    @State private var particles = 170.0

    private var fixtureText: String { fixture == .custom ? custom : fixture.text }
    private var status: String {
        if thinking { return paused ? "Paused thinking" : "Thinking" }
        if running { return paused ? "Paused" : "Streaming" }
        if cancelled { return "Stopped" }
        if cursor > 0 || began != nil { return "Finished" }
        return "Ready · press Run"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    controls
                    preview
                    orbInspector
                    photoInspector
                    Text("Local fixtures only. The word-reveal setting uses ML-231 motion in the existing native Markdown renderer; images are bundled test assets. History is never sent to a model.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .padding(20)
                .frame(maxWidth: 850)
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("Response Animation Lab")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { halt(); dismiss() }
                }
            }
        }
        .hanlinResponseMotion(selection)
        .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
        .hanlinChatMotion(reduce ? .none : .relaxed)
        .preferredColorScheme(scheme)
        .onAppear { rtl = hebrew; fixture = hebrew ? .shortHebrew : .shortEnglish }
        .onDisappear { halt() }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Independent SDK options").font(.headline)
            Picker("Thinking animation", selection: $selection.thinking) {
                Text("Original").tag(HanlinThinkingAnimation.original)
                Text("Dot Orb").tag(HanlinThinkingAnimation.dotOrb)
            }.pickerStyle(.segmented).accessibilityIdentifier("motion-thinking-picker")
            Picker("Streaming animation", selection: $selection.streaming) {
                Text("Original").tag(HanlinStreamingAnimation.original)
                Text("Word reveal").tag(HanlinStreamingAnimation.wordReveal)
            }.pickerStyle(.segmented).accessibilityIdentifier("motion-streaming-picker")
            Divider()
            Picker("Scenario", selection: $fixture) {
                ForEach(ResponseFixture.allCases) { Text($0.title).tag($0) }
            }.accessibilityIdentifier("motion-fixture-picker")
                .onChange(of: fixture) { _, next in
                    reset()
                    switch next {
                    case .rapidBursts: chunkStyle = .bursts; interval = 20; wait = 0.5
                    case .slowStream: chunkStyle = .words; interval = 450; wait = 0.5
                    case .longThinking: wait = 12
                    case .activityPhases: wait = 9
                    case .unicode: chunkStyle = .characters; interval = 45; wait = 1
                    default: chunkStyle = .words; interval = 75; wait = 2
                    }
                }
            if fixture == .custom {
                TextEditor(text: $custom).frame(minHeight: 100)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(.secondary.opacity(0.3)))
            }
            Picker("Chunk type", selection: $chunkStyle) {
                ForEach(ChunkStyle.allCases) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented)
            Text("Delta interval: \(Int(interval)) ms").font(.caption.monospacedDigit())
            Slider(value: $interval, in: 15...700, step: 5)
            Text("Thinking delay: \(wait, specifier: "%.1f") s").font(.caption.monospacedDigit())
            Slider(value: $wait, in: 0...15, step: 0.5)
            HStack {
                Picker("Appearance", selection: $scheme) {
                    Text("System").tag(nil as ColorScheme?)
                    Text("Light").tag(ColorScheme.light as ColorScheme?)
                    Text("Dark").tag(ColorScheme.dark as ColorScheme?)
                }
                Toggle("RTL", isOn: $rtl)
                Toggle("No motion (test)", isOn: $reduce)
            }.font(.subheadline)
            HStack {
                Button { run() } label: { Label("Run / Replay", systemImage: "play.fill") }
                    .buttonStyle(.borderedProminent).accessibilityIdentifier("motion-run")
                Button { pauseOrResume() } label: {
                    Label(paused ? "Resume" : "Pause", systemImage: paused ? "play.fill" : "pause.fill")
                }.buttonStyle(.bordered).disabled(!running && !paused)
                Button("Stop", role: .cancel) { halt() }.buttonStyle(.bordered).disabled(!running && !paused).accessibilityIdentifier("motion-stop")
                Button("Step") { step() }.buttonStyle(.bordered).disabled(stepping).accessibilityIdentifier("motion-step")
                Button("Reset") { reset() }.buttonStyle(.bordered).accessibilityIdentifier("motion-reset")
            }
            HStack {
                Text(status).font(.subheadline.weight(.medium)).accessibilityIdentifier("motion-status")
                Spacer()
                Text("\(cursor) / \(chunks.count) deltas").font(.caption.monospacedDigit()).accessibilityIdentifier("motion-delta-count")
            }
        }
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Actual Hanlin SDK transcript").font(.headline)
            HanlinUserMessageBubble(text: fixture.title, containerWidth: 680)
            HanlinAssistantMessageBubble(isResponding: running) {
                if let began, fixture != .history {
                    HanlinThinkingIndicator(title: phaseTitle, startedAt: began, phase: phase,
                                            isThinking: thinking, isResponding: running && !paused, stoppedAt: pausedAt)
                }
                if !text.isEmpty {
                    HanlinMessageMarkdownView(text: text, isStreaming: (running && !paused && !thinking) || stepping)
                    HanlinMessageActionBar(actions: .init(copy: { UIPasteboard.general.string = text }),
                                           state: .init(isCopied: false))
                }
                if showsImages {
                    LabMotionPhotos(replay: imageReplay)
                }
                if !running && began != nil && text.isEmpty && !showsImages {
                    Text(cancelled ? "Stopped before receiving text." : "No text in this response.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(.secondary.opacity(0.15)))
    }

    private var orbInspector: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("All nine original orb shapes").font(.headline)
            HanlinThinkingOrb(phase: phase, isActive: true, size: orbSize, particles: Int(particles))
                .frame(maxWidth: .infinity).frame(height: 160)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 105))]) {
                ForEach(HanlinOrbPhase.allCases, id: \.rawValue) { mode in
                    Button(String(describing: mode).capitalized) {
                        phase = mode; phaseTitle = String(describing: mode).capitalized
                    }.buttonStyle(.bordered).tint(phase == mode ? .accentColor : .secondary)
                }
            }
            Text("Size: \(Int(orbSize)) pt")
            Slider(value: $orbSize, in: 36...155)
            Text("Particles: \(Int(particles))")
            Slider(value: $particles, in: 100...320, step: 10)
        }
    }

    private var photoInspector: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Image entrance and swipe").font(.headline)
            HStack {
                Button("Reveal / Replay photos") { imageReplay += 1; showsImages = true }
                    .buttonStyle(.borderedProminent).accessibilityIdentifier("motion-show-images")
                Button("Hide photos") { showsImages = false }.buttonStyle(.bordered)
            }
            Text("The original city, mountain and beach photos appear in the transcript above. Swipe the actual cards.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func makeChunks(_ source: String) -> [String] {
        switch chunkStyle {
        case .characters: return source.map(String.init)
        case .words:
            // Preserve all original whitespace and punctuation, including newlines.
            var result: [String] = []
            var token = ""
            for character in source {
                token.append(character)
                if character.isWhitespace { result.append(token); token = "" }
            }
            if !token.isEmpty { result.append(token) }
            return result
        case .bursts:
            let chars = Array(source)
            let sizes = [1, 3, 17, 7, 36, 2, 23, 9]
            var result: [String] = []
            var start = 0
            while start < chars.count {
                let end = min(chars.count, start + sizes[result.count % sizes.count])
                result.append(String(chars[start..<end]))
                start = end
            }
            return result
        }
    }

    private func run() {
        reset()
        chunks = makeChunks(fixtureText)
        if fixture == .history {
            text = fixtureText; cursor = chunks.count
            return
        }
        began = .now
        phase = .scanning
        phaseTitle = rtl ? "חושב" : "Thinking"
        thinking = wait > 0
        running = true
        continueRun(delay: wait)
    }

    private func continueRun(delay: Double) {
        let run = UUID()
        generation = run
        task = Task { @MainActor in
            if delay > 0 && thinking {
                let stages: [HanlinOrbPhase] = fixture == .activityPhases ? HanlinOrbPhase.allCases : [.scanning]
                for mode in stages {
                    guard !Task.isCancelled, generation == run else { return }
                    phase = mode
                    if fixture == .activityPhases { phaseTitle = String(describing: mode).capitalized }
                    try? await Task.sleep(for: .seconds(delay / Double(stages.count)))
                }
            }
            guard !Task.isCancelled, generation == run else { return }
            thinking = false
            while cursor < chunks.count {
                guard !Task.isCancelled, generation == run else { return }
                appendOne()
                if fixture == .cancellation && cursor >= max(1, chunks.count / 2) {
                    halt(); return
                }
                try? await Task.sleep(for: .milliseconds(Int(interval)))
            }
            guard !Task.isCancelled, generation == run else { return }
            finish()
        }
    }

    private func appendOne() {
        guard cursor < chunks.count else { return }
        text += chunks[cursor]; cursor += 1
    }

    private func finish() {
        thinking = false; paused = false; pausedAt = nil; stepping = false; running = false; task = nil
        if fixture.includesImages { imageReplay += 1; showsImages = true }
    }

    private func pauseOrResume() {
        if paused {
            var remaining = 0.0
            if let pausedAt, let began, thinking {
                remaining = max(0, wait - pausedAt.timeIntervalSince(began))
                self.began = began.addingTimeInterval(Date().timeIntervalSince(pausedAt))
            }
            pausedAt = nil; paused = false; stepping = false; running = true
            continueRun(delay: thinking ? remaining : 0)
        } else {
            generation = UUID(); task?.cancel(); task = nil
            running = false; paused = true; pausedAt = .now; stepping = false
        }
    }

    private func step() {
        if chunks.isEmpty {
            reset(); chunks = makeChunks(fixtureText); began = .now
        }
        generation = UUID(); task?.cancel(); task = nil
        thinking = false; paused = true; pausedAt = .now; running = false
        guard cursor < chunks.count else { finish(); return }
        stepping = true
        appendOne()
        let token = generation
        task = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, generation == token else { return }
            stepping = false
            if cursor >= chunks.count { finish() }
        }
    }

    private func halt() {
        generation = UUID(); task?.cancel(); task = nil
        cancelled = running || paused
        running = false; paused = false; pausedAt = nil; stepping = false; thinking = false
    }

    private func reset() {
        halt()
        text = ""; chunks = []; cursor = 0; began = nil
        showsImages = false; cancelled = false
    }
}

private struct LabMotionPhotos: View {
    let replay: Int
    var body: some View {
        HanlinResponsePhotoCarousel(photos: [
            .init(id: "city", image: Image("ml231-city"), title: "Bangkok", subtitle: "2 days"),
            .init(id: "mountains", image: Image("ml231-mountains"), title: "Chiang Mai", subtitle: "3 days"),
            .init(id: "beach", image: Image("ml231-beach"), title: "Krabi", subtitle: "2 days")
        ], revealID: replay)
        .accessibilityIdentifier("motion-photo-carousel")
    }
}
