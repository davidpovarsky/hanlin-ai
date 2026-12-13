import SwiftUI
import HanlinPresentationKit
import HanlinChatUIControls
@testable import HanlinRichUI

@main struct InteractionRegressionApp: App {
    var body: some Scene { WindowGroup { RegressionRoot() } }
}

struct RegressionRoot: View {
    @State private var temperature = 0.8
    @State private var showDocument = false
    @State private var documentStatus = "Preparing file"
    private let documentText = "Hanlin native document content\nמסמך תצוגה מקדימה מקורי"
    private var documentURL: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-native-quicklook.txt")
    }
    @State private var runtime = OpenUIBridgeModel()
    private let arguments = ProcessInfo.processInfo.arguments
    private var chartCase: Bool { arguments.contains("-chart") }
    private var isRTL: Bool { arguments.contains("-rtl") }
    private let photoURLs = ["https://science.nasa.gov/earth", "https://science.nasa.gov/mars", "https://science.nasa.gov/jupiter"]

    var body: some View {
        NavigationStack {
            if arguments.contains("-quicklook") { document } else if arguments.contains("-inference") { inference } else if chartCase { chart } else { photos }
        }
        .environment(\.layoutDirection, isRTL ? .rightToLeft : .leftToRight)
        .preferredColorScheme(arguments.contains("-dark") ? .dark : .light)
    }


    private var document: some View {
        VStack(spacing: 24) {
            Button("Open original native document") { showDocument = true }
                .accessibilityIdentifier("regression-open-document")
                .disabled(documentStatus == "Preparing file")
            Text(documentStatus).accessibilityIdentifier("regression-document-status")
        }
        .task {
            do {
                try documentText.write(to: documentURL, atomically: true, encoding: .utf8)
                documentStatus = "File ready"
            } catch {
                documentStatus = "File error: \(error.localizedDescription)"
            }
        }
        .fullScreenCover(isPresented: $showDocument, onDismiss: {
            let retained = try? String(contentsOf: documentURL, encoding: .utf8)
            documentStatus = retained == documentText ? "File retained" : "File missing or changed"
        }) {
            HanlinFileQuickLook(file: documentURL, closeLabel: "Close document")
        }
    }

    private var inference: some View {
        VStack(spacing: 24) {
            HanlinInferenceValueControl("Temperature / טמפרטורה", value: $temperature,
                spec: .init(minimum: 0, maximum: 2, step: 0.1, defaultValue: 0.8),
                accent: .green, format: { String(format: "%.2f", $0) })
                .accessibilityIdentifier("regression-inference")
            Text(String(format: "%.2f", temperature))
                .accessibilityIdentifier("regression-bound-value")
        }.padding(32)
    }

    private var chart: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 20) {
                    Text("Original Hanlin chart").font(.title).accessibilityIdentifier("regression-top")
                    ForEach(0..<12) { index in
                        Text("Context \(index)").frame(maxWidth: .infinity).frame(height: 65)
                    }
                    HanlinDataChart(kind: .line, points: [
                        .init(id: "earth", sourceIndex: 0, seriesID: "distance", seriesLabel: "AU", label: "Earth כדור הארץ", value: 1),
                        .init(id: "mars", sourceIndex: 1, seriesID: "distance", seriesLabel: "AU", label: "Mars מאדים", value: 1.52),
                        .init(id: "jupiter", sourceIndex: 2, seriesID: "distance", seriesLabel: "AU", label: "Jupiter צדק", value: 5.2),
                        .init(id: "saturn", sourceIndex: 3, seriesID: "distance", seriesLabel: "AU", label: "Saturn שבתאי", value: 9.58)
                    ], title: "Orbital distance / מרחק מסלול", height: 280,
                        editorialStyle: true, xLabel: "Planet", yLabel: "AU")
                        .id("chart")
                    ForEach(0..<15) { index in
                        Text("Transcript \(index) — המשך השיחה").frame(maxWidth: .infinity).frame(height: 80)
                    }
                }.padding()
            }
            .accessibilityIdentifier("regression-transcript")
            .task { reader.scrollTo("chart", anchor: .center) }
        }
    }

    private var photos: some View {
        ScrollView {
            VStack(spacing: 20) {
                Text("Original shared photo components").font(.title)
                NativeOpenUINode(value: .object([
                    "id": .string("photos"),
                    "typeName": .string("MotionParallaxPhotos"),
                    "enabled": .bool(true),
                    "props": .object([
                        "height": .number(260),
                        "style": .string("parallax"),
                        "items": .array(photoURLs.enumerated().map { index, url in
                            .object(["id": .string("planet-\(index)"), "src": .string(url),
                                     "alt": .string(["Earth כדור הארץ", "Mars מאדים", "Jupiter צדק"][index])])
                        })
                    ])
                ]), runtime: runtime, configuration: .init(policy: .localPreview, editorialStyle: true,
                    bundledPreviewImage: { url in
                        guard let index = photoURLs.firstIndex(of: url) else { return nil }
                        return Image("photo-\(index)", bundle: .main)
                    }))
                Text("End of original component").accessibilityIdentifier("regression-bottom")
            }.padding()
        }
    }
}
