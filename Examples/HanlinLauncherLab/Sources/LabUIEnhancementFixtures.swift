import SwiftUI
import Observation
import HanlinChatUI
import HanlinAgentActivityCore

/// An explicit offline model contract. These values are not provider capability
/// claims; the production host must supply its actual supported parameters.
struct LabInferenceSnapshot: Equatable {
    let modelID: String
    let thinkingEnabled: Bool
    let thinkingLength: Int
    let temperature: Double
    let topP: Double
    let maxTokens: Int
}

enum LabInferenceContract {
    static let temperature = HanlinInferenceParameterSpec(minimum: 0, maximum: 2, step: 0.05, defaultValue: 0.7)
    static let topP = HanlinInferenceParameterSpec(minimum: 0, maximum: 1, step: 0.05, defaultValue: 0.95)
    static let maxTokens = HanlinInferenceParameterSpec(minimum: 512, maximum: 32768, step: 512, defaultValue: 4096)
}

struct LabRemoteConversation: Identifiable {
    let id = UUID()
    let title: String
    let snippet: String
    let date: String
    let answer: String
}

/// A cancellable asynchronous *local* history fixture. No network request
/// and no fabricated live conversation list. Cache is kept on refresh.
@MainActor @Observable
final class LabRemoteHistory {
    enum Outcome: String { case success, failure, empty }
    enum Phase: Equatable { case idle, loading, loaded, failed }
    private(set) var phase: Phase = .idle
    private(set) var records: [LabRemoteConversation] = []
    private(set) var requestID: UUID?
    private var outcome: Outcome = .success
    var showsSkeleton: Bool { phase == .loading && records.isEmpty }

    func request(clearCache: Bool, outcome: Outcome = .success) {
        if clearCache { records.removeAll() }
        self.outcome = outcome
        phase = .loading
        requestID = UUID()
    }

    func load(_ id: UUID, hebrew: Bool, delay: Duration = .seconds(2)) async {
        guard requestID == id else { return }
        do { try await Task.sleep(for: delay) } catch { return }
        guard !Task.isCancelled, requestID == id else { return }
        switch outcome {
        case .failure: phase = .failed
        case .empty: records.removeAll(); phase = .loaded
        case .success:
            if records.isEmpty {
                let titles = hebrew
                    ? ["סקירת מסמכים", "רעיונות לעיצוב", "בדיקת התראות", "תכנון שבועי", "מחקר מקורות"]
                    : ["Document review", "Design ideas", "Notification checks", "Weekly plan", "Source research"]
                records = titles.enumerated().map { i,title in
                    LabRemoteConversation(title: title,
                        snippet: hebrew ? "שיחת דוגמה מקומית · תוכן \(i+1)" : "Local sample · Content \(i+1)",
                        date: hebrew ? "דוגמה" : "Sample",
                        answer: hebrew ? "זו שיחת דוגמה בלבד, שנועדה לבדוק את מצב טעינת ההיסטוריה." :
                            "This local sample is used to inspect history loading and the conversation row.")
                }
            }
            phase = .loaded
        }
    }
}

struct LabRemoteHistorySection: View {
    let history: LabRemoteHistory
    let hebrew: Bool
    let open: (LabRemoteConversation) -> Void

    var body: some View {
        Section {
            if history.showsSkeleton {
                ForEach(0..<5,id: \.self) { _ in
                    HanlinConversationLoadingRows(count: 1,label: hebrew ? "טוען שיחות לדוגמה" : "Loading sample conversations")
                }
            } else {
                ForEach(history.records) { record in
                    Button { open(record) } label: {
                        HanlinConversationSummaryRow(title: record.title,snippet: record.snippet,date: record.date)
                    }.buttonStyle(.plain)
                    .accessibilityIdentifier("lab-remote-conversation")
                }
                if history.phase == .failed {
                    HStack {
                        Text(hebrew ? "טעינת הדוגמה נכשלה" : "Sample loading failed").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button(hebrew ? "נסה שוב" : "Retry") { history.request(clearCache: false) }
                            .accessibilityIdentifier("lab-remote-retry")
                    }
                } else if history.phase == .loaded && history.records.isEmpty {
                    Text(hebrew ? "אין שיחות" : "No conversations").font(.caption).foregroundStyle(.secondary)
                } else if history.phase == .loading {
                    HStack { ProgressView().controlSize(.small); Text(hebrew ? "מרענן" : "Refreshing").font(.caption) }
                }
            }
            Menu {
                Button(hebrew ? "טעינה ללא מטמון" : "Load without cache") { history.request(clearCache: true) }
                    .accessibilityIdentifier("lab-history-cold-load")
                Button(hebrew ? "רענון עם מטמון" : "Refresh cached rows") { history.request(clearCache: false) }
                Button(hebrew ? "הדמיית שגיאה" : "Simulate failure") { history.request(clearCache: true,outcome: .failure) }
                Button(hebrew ? "הדמיית רשימה ריקה" : "Simulate empty list") { history.request(clearCache: true,outcome: .empty) }
            } label: {
                Label(hebrew ? "בדיקת טעינת שיחות" : "Test history loading",systemImage: "arrow.clockwise")
                    .font(.subheadline)
            }.accessibilityIdentifier("lab-remote-history-menu")
        } header: {
            Text(hebrew ? "היסטוריה מרוחקת · הדגמה מקומית" : "Remote history · local demo")
                .textCase(nil)
        }
    }
}

extension LabActivityReceipts {
    /// These receipts describe actual local fixture phases, never private
    /// model reasoning or claims about external operations.
    static func publishSamplePlan(in run: inout AgentRun, hebrew: Bool, now: Date) {
        guard HanlinPublicWorkPlan(run: run).steps.isEmpty else { return }
        let titles = hebrew ? ["הכנת תשובת ההדגמה", "הצגת התשובה", "השלמת התצוגה"]
                            : ["Prepare demo response", "Display the response", "Finish presentation"]
        for (i,title) in titles.enumerated() {
            run.steps.append(.init(externalID: "public-plan:\(i)",sequence: run.steps.count,
                kind: .planning,title: title,userFacingSummary: title,summarySource: .applicationGenerated,
                status: i == 0 ? .running : .pending,startedAt: now))
        }
    }

    static func advanceSamplePlan(to stage: Int, in run: inout AgentRun, now: Date = .now) {
        for index in run.steps.indices {
            guard run.steps[index].kind == .planning,
                  let key = run.steps[index].externalID, key.hasPrefix("public-plan:"),
                  let number = Int(key.dropFirst("public-plan:".count)) else { continue }
            let state = run.steps[index].status
            guard state == .pending || state == .running else { continue }
            if number < stage {
                run.steps[index].status = .completed; run.steps[index].completedAt = now
            } else if number == stage && state == .pending {
                run.steps[index].status = .running; run.steps[index].startedAt = now
            }
        }
    }
}
