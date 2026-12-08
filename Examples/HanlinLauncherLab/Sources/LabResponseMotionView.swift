import SwiftUI
import UIKit
import HanlinChatUI

/// These are local, deterministic fixtures. No request is sent to a model.
enum ResponseFixture: String, CaseIterable, Identifiable {
    case shortHebrew, shortEnglish, mixedDirection, longAnswer, markdown, table, code, math,
         unicode, links, rapidBursts, slowStream, longThinking, activityPhases, images, imagesOnly,
         empty, cancellation, history, custom
    case openUIMotionOriginal, openUI, openUIBusiness, openUITravel, openUIComparison, openUIBudget, openUIProject, openUIStudy
    case editorialSolar, editorialWater, editorialApollo
    case a2uiForm, reasoningOnly, timingOnly, workPlan
    case activityWebSearch, activityComputer, activityTerminal, activityParallel,
         activityDelegation, activityApproval, activityFailure, activityCancellation, activityCreative, activityAll

    var activityScenario: LabActivityScenario? {
        switch self {
        case .activityWebSearch: .webSearch
        case .activityComputer: .computer
        case .activityTerminal: .terminal
        case .activityParallel: .parallelTools
        case .activityDelegation: .delegation
        case .activityApproval: .approval
        case .activityFailure: .failure
        case .activityCancellation: .cancellation
        case .activityCreative: .creative
        case .activityAll: .all
        default: nil
        }
    }

    var id: String { rawValue }
    var title: String {
        switch self {
        case .workPlan: "תוכנית עבודה · Work plan"
        case .openUIMotionOriginal: "OpenUI · Original Motion Library"
        case .editorialSolar: "תשובה עשירה · מערכת השמש"
        case .editorialWater: "תשובה עשירה · המים בכדור הארץ"
        case .editorialApollo: "תשובה עשירה · אפולו 11"
        case .openUI: "OpenUI · native interactive tabs"
        case .openUIBusiness: "OpenUI · דשבורד עסקי"
        case .openUITravel: "OpenUI · תכנון חופשה"
        case .openUIComparison: "OpenUI · workstation comparison"
        case .openUIBudget: "OpenUI · מחשבון אירוע חי"
        case .openUIProject: "OpenUI · דוח פרויקט מפורט"
        case .openUIStudy: "OpenUI · לימוד אינטראקטיבי"
        case .a2uiForm: "A2UI · native form and action"
        case .reasoningOnly: "Thinking · public summary, no tools"
        case .timingOnly: "Thinking · duration only, no tools"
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
        case .activityWebSearch, .activityComputer, .activityTerminal, .activityParallel,
             .activityDelegation, .activityApproval, .activityFailure, .activityCancellation, .activityCreative, .activityAll:
            activityScenario?.title ?? "Activity"
        }
    }
    var text: String {
        switch self {
        case .workPlan: "This local demonstration shows a public work plan. Each status changes only when the corresponding presentation phase actually happens. No external model or tool is connected."
        case .openUIMotionOriginal: LabMotionPrograms.answer
        case .editorialSolar: LabEditorialFixtures.editorialSolar
        case .editorialWater: LabEditorialFixtures.editorialWater
        case .editorialApollo: LabEditorialFixtures.editorialApollo
        case .openUI: LabRichFixtures.openUIAnswer
        case .openUIBusiness: LabRichFixtures.businessDashboard
        case .openUITravel: LabRichFixtures.tripPlanner
        case .openUIComparison: LabRichFixtures.productComparison
        case .openUIBudget: LabRichFixtures.eventBudget
        case .openUIProject: LabRichFixtures.projectReport
        case .openUIStudy: LabRichFixtures.studyGuide
        case .reasoningOnly: "A local answer with a public activity summary and no tools. Open its elapsed-work header to read the summary."
        case .timingOnly: "A local answer with measured work time but no public activity summary."
        case .a2uiForm: "This is the original A2UI native renderer. Edit the sample name and tap Continue; only a local event is received."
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
        case .activityWebSearch, .activityComputer, .activityTerminal, .activityParallel,
             .activityDelegation, .activityApproval, .activityFailure, .activityCancellation, .activityCreative, .activityAll:
            activityScenario?.answer ?? ""
        }
    }
    static let editorialCases: [Self] = [.editorialSolar, .editorialWater, .editorialApollo]
    static let richOpenUICases: [Self] = [.openUIBusiness,.openUITravel,.openUIComparison,.openUIBudget,.openUIProject,.openUIStudy]
    var userPrompt: String {
        switch self {
        case .editorialSolar: "תסביר לי על מערכת השמש בצורה מפורטת, עם תמונות והשוואות בין כוכבי הלכת."
        case .editorialWater: "כמה מים יש בכדור הארץ, וכמה מהם מים מתוקים? תסביר בצורה ברורה ומפורטת."
        case .editorialApollo: "איך אפולו 11 הגיעה לירח וחזרה? תסביר לי את השלבים ואת חלוקת התפקידים."
        case .openUIBusiness: "תכין לי סקירה עסקית עם כל הנתונים, מגמות וגרפים."
        case .openUITravel: "תכנן לנו חופשה משפחתית בצפון איטליה כולל מסלול ותקציב."
        case .openUIComparison: "Compare three workstations for my design studio and help me choose."
        case .openUIBudget: "בנה לי מחשבון תקציב אינטראקטיבי לאירוע."
        case .openUIProject: "הצג דוח התקדמות מפורט, כולל בדיקות, גרפים ותוכנית המשך."
        case .openUIStudy: "הכן לי מדריך לימוד אינטראקטיבי על טיעונים לוגיים, בעברית ובאנגלית."
        default: title
        }
    }
    var includesImages: Bool { self == .images || self == .imagesOnly }
    var defaults: (ChunkStyle, Double, Double) {
        switch self {
        case .editorialSolar, .editorialWater, .editorialApollo, .openUIMotionOriginal, .openUIBusiness, .openUITravel, .openUIComparison, .openUIBudget, .openUIProject, .openUIStudy:
            return (.bursts, 15, 0.8)
        case .rapidBursts: return (.bursts, 20, 0.5)
        case .slowStream: return (.words, 450, 0.5)
        case .longThinking: return (.words, 75, 12)
        case .reasoningOnly, .timingOnly: return (.words, 75, 3)
        case .workPlan: return (.words, 180, 2.5)
        case .activityPhases: return (.words, 75, 9)
        case .unicode: return (.characters, 45, 1)
        default: return (.words, 75, 2)
        }
    }
}

enum ChunkStyle: String, CaseIterable, Identifiable {
    case characters, words, bursts
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}


extension ChunkStyle {
    func chunks(_ source: String) -> [String] {
        switch self {
        case .characters: return source.map(String.init)
        case .words:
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
}

/// Only controls; all answers are displayed by the main chat's actual rows.
@MainActor
struct LabResponseControls: View {
    @Bindable var session: LabSession
    let hebrew: Bool
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Menu {
                    Section("תשובות עשירות · Editorial answers") {
                        ForEach(ResponseFixture.editorialCases) { fixture in
                            Button {
                                session.selectFixture(fixture)
                            } label: {
                                if session.fixture == fixture { Label(fixture.title, systemImage: "checkmark") }
                                else { Text(fixture.title) }
                            }
                        }
                    }
                    Section("OpenUI · Rich conversations") {
                        ForEach(ResponseFixture.richOpenUICases) { fixture in
                            Button {
                                session.selectFixture(fixture)
                            } label: {
                                if session.fixture == fixture { Label(fixture.title, systemImage: "checkmark") }
                                else { Text(fixture.title) }
                            }
                        }
                    }
                    ForEach(ResponseFixture.allCases.filter { !ResponseFixture.richOpenUICases.contains($0) && !ResponseFixture.editorialCases.contains($0) }) { fixture in
                        Button {
                            session.selectFixture(fixture)
                        } label: {
                            if session.fixture == fixture { Label(fixture.title, systemImage: "checkmark") }
                            else { Text(fixture.title) }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                        Text(session.fixture.title).lineLimit(1)
                        Image(systemName: "chevron.up.chevron.down").font(.caption2)
                    }
                    .font(.subheadline.weight(.medium))
                }
                .accessibilityIdentifier("motion-fixture-picker")
                Spacer(minLength: 2)
                Button {
                    session.runDemo()
                } label: {
                    Label(hebrew ? "הפעל" : "Run", systemImage: "play.fill")
                }
                .buttonStyle(.borderedProminent).controlSize(.small)
                .disabled(session.pendingSendUserID != nil)
                .accessibilityIdentifier("motion-run")
                Button {
                    withAnimation(.snappy) { expanded.toggle() }
                } label: {
                    Image(systemName: expanded ? "chevron.up" : "slider.horizontal.3")
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Animation settings")
                .accessibilityIdentifier("motion-settings")
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button { session.pauseOrResume() } label: {
                        Label(session.demoPaused ? (hebrew ? "המשך" : "Resume") : (hebrew ? "השהה" : "Pause"),
                              systemImage: session.demoPaused ? "play.fill" : "pause.fill")
                    }.disabled(session.waitingForApproval || (!session.isStreaming && !session.demoPaused))
                    Button { session.stop() } label: { Label(hebrew ? "עצור" : "Stop", systemImage: "stop.fill") }
                        .disabled(!session.isResponseActive).accessibilityIdentifier("motion-stop")
                    Button { session.stepDemo() } label: { Label(hebrew ? "צעד" : "Step", systemImage: "forward.frame.fill") }
                        .disabled(session.demoStepping || !session.canStepResponse).accessibilityIdentifier("motion-step")
                    Button { session.resetDemo() } label: { Label(hebrew ? "איפוס" : "Reset", systemImage: "arrow.counterclockwise") }
                        .accessibilityIdentifier("motion-reset")
                    Text(session.demoStatus).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                        .accessibilityIdentifier("motion-status")
                    Text("\(session.demoCursor) / \(session.demoChunks.count)")
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        .accessibilityIdentifier("motion-delta-count")
                }.buttonStyle(.bordered).controlSize(.small)
            }
            if expanded {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(hebrew ? "אנימציית שליחת הודעה" : "Message send animation")
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                Text("\(Int(session.demoSendMilliseconds.rounded())) ms")
                                    .font(.subheadline.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .accessibilityIdentifier("motion-send-duration-value")
                            }
                            Slider(value: $session.demoSendMilliseconds,
                                   in: HanlinSendGeometry.durationMillisecondsRange, step: 50)
                                .accessibilityLabel(hebrew ? "משך אנימציית השליחה" : "Send animation duration")
                                .accessibilityValue("\(Int(session.demoSendMilliseconds.rounded())) ms")
                                .accessibilityIdentifier("motion-send-duration")
                            HStack {
                                Text(hebrew ? "מהיר" : "Fast")
                                Spacer()
                                Button(hebrew ? "800 ms · ברירת מחדל" : "800 ms · Default") {
                                    session.demoSendMilliseconds = 800
                                }
                                .buttonStyle(.borderless)
                                .accessibilityIdentifier("motion-send-duration-reset")
                                Spacer()
                                Text(hebrew ? "איטי" : "Slow")
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        Divider()
                        Text(hebrew ? "אנימציות עצמאיות" : "Independent animation styles").font(.caption.weight(.semibold))
                        Picker("Thinking", selection: $session.responseMotion.thinking) {
                            Text("Original").tag(HanlinThinkingAnimation.original)
                            Text("Dot Orb").tag(HanlinThinkingAnimation.dotOrb)
                            Text(hebrew ? "עליון" : "Toolbar").tag(HanlinThinkingAnimation.toolbarOrb)
                        }.pickerStyle(.segmented).accessibilityIdentifier("motion-thinking-picker")
                        Picker("Streaming", selection: $session.responseMotion.streaming) {
                            Text("Original").tag(HanlinStreamingAnimation.original)
                            Text("ML-231 Original").tag(HanlinStreamingAnimation.wordReveal)
                        }.pickerStyle(.segmented).accessibilityIdentifier("motion-streaming-picker")
                        if session.fixture == .custom {
                            TextEditor(text: $session.demoCustom)
                                .frame(minHeight: 90)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(.secondary.opacity(0.3)))
                                .accessibilityLabel("Custom response")
                        }
                        Picker("Chunk type", selection: $session.demoChunkStyle) {
                            ForEach(ChunkStyle.allCases) { Text($0.title).tag($0) }
                        }.pickerStyle(.segmented)
                        Text("Delta interval: \(Int(session.demoInterval)) ms").font(.caption.monospacedDigit())
                        Slider(value: $session.demoInterval, in: 15...700, step: 5)
                        Text("Thinking delay: \(session.demoWait, specifier: "%.1f") s").font(.caption.monospacedDigit())
                        Slider(value: $session.demoWait, in: 0...15, step: 0.5)
                        HStack {
                            Picker("Appearance", selection: $session.demoScheme) {
                                Text("System").tag(nil as ColorScheme?)
                                Text("Light").tag(ColorScheme.light as ColorScheme?)
                                Text("Dark").tag(ColorScheme.dark as ColorScheme?)
                            }
                            Toggle("No motion", isOn: $session.demoReduce)
                        }.font(.subheadline)
                        Menu {
                            ForEach(HanlinOrbPhase.allCases, id: \.rawValue) { phase in
                                Button(String(describing: phase).capitalized) { session.setDemoPhase(phase) }
                            }
                        } label: {
                            Label("Orb phase: " + (session.demoPhase.map { String(describing: $0).capitalized } ?? "Inactive"), systemImage: "circle.dotted")
                        }
                        .disabled(!session.canSelectDemoPhase)
                        Picker(hebrew ? "צבע הבהוב" : "Shimmer color", selection: $session.demoShimmerStyle) {
                            Text(hebrew ? "אפור" : "Neutral").tag(LabShimmerStyle.neutral)
                            Text(hebrew ? "צבע האפליקציה" : "Host accent").tag(LabShimmerStyle.host)
                            Text(hebrew ? "מותאם" : "Custom").tag(LabShimmerStyle.custom)
                        }.pickerStyle(.segmented)
                        .accessibilityIdentifier("motion-shimmer-style")
                        if session.demoShimmerStyle == .custom {
                            ColorPicker(hebrew ? "צבע" : "Highlight", selection: $session.demoShimmerColor, supportsOpacity: false)
                        }
                        Text("Orb size: \(Int(session.demoOrbSize)) pt").font(.caption)
                        Slider(value: $session.demoOrbSize, in: 36...155)
                        Text("Particles: \(Int(session.demoParticles))").font(.caption)
                        Slider(value: $session.demoParticles, in: 100...320, step: 10)
                        HStack {
                            Button("Reveal / Replay photos") { session.revealDemoPhotos() }
                                .accessibilityIdentifier("motion-show-images")
                            Button("Hide photos") { session.hideDemoPhotos() }
                        }.buttonStyle(.bordered).controlSize(.small)
                    }.padding(.vertical, 4)
                }.frame(maxHeight: 265)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .background(Color(uiColor: .secondarySystemBackground))
        .accessibilityIdentifier("motion-inline-controls")
    }
}

struct LabMotionPhotos: View {
    let replay: Int
    let presentation: HanlinPhotoCarouselPresentation
    var body: some View {
        HanlinResponsePhotoCarousel(photos: [
            .init(id: "city", image: Image("ml231-city"), title: "Bangkok", subtitle: "2 days"),
            .init(id: "mountains", image: Image("ml231-mountains"), title: "Chiang Mai", subtitle: "3 days"),
            .init(id: "beach", image: Image("ml231-beach"), title: "Krabi", subtitle: "2 days")
        ], revealID: replay, presentation: presentation)
        .accessibilityIdentifier("motion-photo-carousel")
    }
}
