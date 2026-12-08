import SwiftUI
import HanlinRichUI
import HanlinPresentationKit

/// Inspect the complete source inventory; only implemented adapters offer an
/// actual OpenUI preview. This is not a second renderer.
struct LabMotionCatalog: View {
    let hebrew: Bool
    @State private var inventory: HanlinMotionSourceInventory?
    @State private var failure: String?
    @State private var query = ""
    @State private var mappedOnly = false

    private var entries: [HanlinMotionSourceInventory.Entry] {
        (inventory?.entries ?? []).filter { entry in
            (!mappedOnly || !(entry.openUITypes ?? []).isEmpty) &&
            (query.isEmpty || [entry.id,entry.title,entry.english,entry.library,entry.group]
                .contains { $0.localizedCaseInsensitiveContains(query) })
        }
    }

    var body: some View {
        List {
            Section {
                Text(hebrew ? "מלאי המקור של Motion Lab. תצוגה חיה מוצעת רק לרכיבים שחוברו לקטלוג OpenUI." :
                    "Motion Lab source inventory. Live OpenUI previews are provided only for mapped components.")
                    .font(.subheadline).foregroundStyle(.secondary)
                Toggle(hebrew ? "רכיבים שחוברו בלבד" : "Mapped components only", isOn: $mappedOnly)
                Text("\(entries.count) / \(inventory?.entries.count ?? 0)")
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            if let failure { Text(failure).foregroundStyle(.secondary) }
            ForEach(entries) { entry in
                NavigationLink {
                    LabMotionCatalogDetail(entry: entry, hebrew: hebrew)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(hebrew ? entry.title : entry.english).font(.headline)
                        Text(entry.id + " · " + entry.library).font(.caption).foregroundStyle(.secondary)
                        Text(label(entry.openUIStatus)).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle(hebrew ? "קטלוג SwiftUI מקורי" : "Original SwiftUI catalog")
        .searchable(text: $query)
        .task {
            if inventory == nil {
                do { inventory = try HanlinMotionSourceInventory.load() }
                catch { failure = error.localizedDescription }
            }
        }
    }

    private func label(_ status: String) -> String {
        switch status {
        case "adapterCandidate": hebrew ? "מתאם מקורי · מועמד לבדיקה" : "Original adapter · candidate"
        case "licenseReview": hebrew ? "נדרשת בדיקת רישיון" : "License review required"
        case "referenceOnly": hebrew ? "חומר ייחוס בלבד" : "Reference only"
        case "sharedSDKReview": hebrew ? "נדרשת בדיקת SDK משותף" : "Shared SDK review"
        default: hebrew ? "טרם חובר ל־OpenUI" : "Not yet mapped"
        }
    }
}

@MainActor
private struct LabMotionCatalogDetail: View {
    let entry: HanlinMotionSourceInventory.Entry
    let hebrew: Bool
    @State private var state: MessageOpenUIStateStore?
    @State private var part: MessageRichPart?
    @State private var failure: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(entry.id + " · " + entry.library).font(.caption).foregroundStyle(.secondary)
                Text(entry.description)
                if let part, let state {
                    OpenUIBlock(part: part, state: state, configuration: .init(policy: .localPreview)) { _ in
                        throw LabRichFixtureError.externalActionDisabled
                    }
                    .accessibilityIdentifier("motion-catalog-original-preview")
                } else if let failure {
                    Text(failure).foregroundStyle(.secondary)
                } else if entry.openUITypes?.isEmpty != false {
                    Text(hebrew ? "רכיב זה נמצא במפת המקורות, אך עדיין אינו רכיב OpenUI פעיל." :
                        "This item is in the source inventory but is not an active OpenUI component.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                ForEach(Array(entry.sourceLinks.enumerated()), id: \.offset) { _, link in
                    if let url = URL(string: link.url), url.scheme == "https" {
                        Link(link.label, destination: url).font(.footnote)
                    }
                }
            }
            .padding()
            .frame(maxWidth: 680, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(hebrew ? entry.title : entry.english)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard state == nil, let types = entry.openUITypes, !types.isEmpty else { return }
            do {
                let host = try OpenUICatalogs.host(appID: "hanlin.motion.catalog.lab", motion: true)
                let conversationID = UUID()
                let profile = try ProfileResolver.resolve(host: host, conversationID: conversationID)
                let identity = PresentationMessageIdentity(appID: host.appID, conversationID: conversationID, messageID: UUID())
                let program = LabMotionPrograms.preview(types: types)
                state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile))
                part = MessageRichPart(id: "motion-preview", identity: identity, streamOrder: 0,
                    catalogVersions: profile.catalogs.map(\.reference),
                    payload: .openUI(program: program, target: .swiftui), isComplete: true)
            } catch { failure = error.localizedDescription }
        }
    }
}

enum LabMotionPrograms {
    static let names = ["MotionNumber","MotionGauge","MotionTicker","MotionBars","MotionLine","MotionRating","MotionCheck","MotionBoard","MotionMorphText","MotionDownload","MotionFan"]
    static func preview(types: [String]) -> String {
        let source: [String: String] = [
            "MotionNumber": #"MotionNumber($rating * 10,"Sample score",0)"#,
            "MotionGauge": #"MotionGauge($rating / 5,"Sample progress")"#,
            "MotionTicker": #"MotionTicker($rating * 12.5,"₪",2)"#,
            "MotionBars": #"MotionBars([10,23,18,32,27,42],"Monthly sample")"#,
            "MotionLine": #"MotionLine([10,23,18,32,27,42],"Sample trend")"#,
            "MotionRating": #"MotionRating("rating",5,3,$rating)"#,
            "MotionCheck": #"MotionCheck($rating == 5,"Target reached")"#,
            "MotionBoard": #"MotionBoard("HANLIN")"#,
            "MotionMorphText": #"MotionMorphText(["Plan","Build","Review"],$phase)"#,
            "MotionDownload": #"MotionDownload("Local example",$progress,@Set($progress,1))"#,
            "MotionFan": #"MotionFan([{title:"Plan",value:"42"},{title:"Build",value:"18"},{title:"Review",value:"6"}],$spread)"#,
        ]
        var lines = ["$rating = 3", "$spread = false", "$phase = 0", "$progress = null"]
        let chosen = types.compactMap { source[$0] }
        for (i, expression) in chosen.enumerated() { lines.append("component\(i) = " + expression) }
        if types.contains("MotionNumber") || types.contains("MotionGauge") || types.contains("MotionTicker") || types.contains("MotionCheck") {
            lines.append(#"control = MotionRating("sampleControl",5,3,$rating)"#)
            lines.append(#"controlLabel = TextContent("Change the sample rating")"#)
        }
        if types.contains("MotionFan") {
            lines.append(#"fanToggle = Button("Fan / stack",@Set($spread,!$spread))"#)
        }
        if types.contains("MotionMorphText") {
            lines.append(#"phaseToggle = Button("Next phase",@Set($phase,($phase + 1) % 3))"#)
        }
        if types.contains("MotionDownload") {
            lines.append(#"resetDownload = Button("Reset sample",@Reset($progress))"#)
        }
        let controls = ["controlLabel","control","fanToggle","phaseToggle","resetDownload"].filter { n in lines.contains { $0.hasPrefix(n + " = ") } }
        let children = (chosen.indices.map { "component\($0)" } + controls).joined(separator: ",")
        lines.append("root = Stack([" + children + "])")
        return lines.joined(separator: "\n")
    }

    static var answer: String {
        "## דוגמת Motion Library מקורית\nהנתונים להמחשה בלבד. כל תנועה מבוססת על ערך או פעולה מקומיים.\n\n" +
        "```openui-lang renderTarget=swiftui\n" + preview(types: names) + "\n```"
    }
}
