import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices
import HanlinAgentActivityCore

/// Typed content for the original NativeUIBlock renderer. No media engine,
/// identity lookup, navigation scheme or presentation model is introduced here.
struct HanlinAppleMusicDiscoveryPresentation {
    static let observationPreviewLimit = 64
    var localize: (String) -> String = { $0 }
    var locale: Locale = .current

    static func decode<T: Decodable>(_ json: String, as type: T.Type = T.self) throws -> T {
        // Match the original Host DTO codec, including native subsecond dates
        // and its compatibility fallback for earlier whole-second ISO values.
        try HanlinAppleJSONValueTransport.decodedDTOData(type, from: Data(json.utf8))
    }

    static func sourceFile(_ json: String) throws -> NativeUIFileReference? {
        struct HostFields: Decodable { var hostSourceFile: NativeUIFileReference? }
        return try decode(json, as: HostFields.self).hostSourceFile
    }

    func music(_ result: HanlinMusicResult) -> [NativeUIBlock] {
        var values: [NativeUIKeyValue] = []
        var children: [NativeUIBlock] = []
        if let status = result.authorizationStatus { values.append(field("Music access", status)) }
        if let subscription = result.subscription {
            values += [field("Can play catalog content", yes(subscription.canPlayCatalogContent)),
                       field("Cloud library enabled", yes(subscription.hasCloudLibraryEnabled)),
                       field("Subscription offer available", yes(subscription.canBecomeSubscriber))]
        }
        for (index, page) in result.pages.enumerated() {
            var pageValues = [field("Returned items", String(page.items.count))]
            if let offset = page.nextOffset { pageValues.append(field("Next offset", String(offset))) }
            children.append(.init(id: "music-page-\(index)", type: .searchResults,
                title: text(kindTitle(page.kind)),
                body: page.items.isEmpty ? text("No music items were returned.") : nil,
                footnote: page.hasNextBatch ? text("More native results are available.") : nil,
                items: page.items.enumerated().map { musicItem($0.element, index: $0.offset) },
                keyValues: pageValues, compactItemLimit: 4, allowsExpansion: true))
        }
        if let item = result.item {
            children.append(.init(type: .card, title: text("Music item"),
                items: [musicItem(item, index: 0)], allowsExpansion: true))
        }
        if let playback = result.playback {
            var playbackValues = [field("Playback status", playback.status),
                                  field("Prepared for playback", yes(playback.isPreparedToPlay))]
            if let seconds = playback.seconds { playbackValues.append(field("Playback position", secondsText(seconds))) }
            if let rate = playback.playbackRate { playbackValues.append(field("Playback rate", number(Double(rate)))) }
            if let mode = playback.repeatMode { playbackValues.append(field("Repeat mode", mode.rawValue)) }
            if let mode = playback.shuffleMode { playbackValues.append(field("Shuffle mode", mode.rawValue)) }
            var queueChildren: [NativeUIBlock] = []
            if let current = playback.currentEntry {
                queueChildren.append(.init(type: .card, title: text("Current queue entry"),
                    items: [queueEntry(current, index: 0)], allowsExpansion: true))
            }
            children.append(.init(type: .card, title: text("Application music player"),
                body: playback.entries.isEmpty ? text("The native queue is empty.") : nil,
                items: playback.entries.enumerated().map { queueEntry($0.element, index: $0.offset) },
                keyValues: playbackValues, children: queueChildren, compactItemLimit: 4, allowsExpansion: true))
        }
        let body: String
        if result.acknowledged {
            // Acknowledgment survives late cancellation and presentation errors.
            // It does not assert that audio played or that a later query succeeded.
            body = text("Apple accepted the requested operation.")
        } else if [.catalogSearch, .librarySearch, .libraryItems].contains(result.operation),
                  result.pages.allSatisfy({ $0.items.isEmpty }) {
            body = text("No music items were returned.")
        } else { body = text("Native music response received.") }
        return [.init(type: .card, title: text("Music"), body: body,
            footnote: joined(result.warnings), systemImage: "music.note", keyValues: values,
            children: children, allowsExpansion: true)]
    }

    func shazam(_ result: HanlinShazamResult, sourceFile: NativeUIFileReference? = nil) -> [NativeUIBlock] {
        var values: [NativeUIKeyValue] = []
        var children = sourceChildren(sourceFile)
        var body = text("Native recognition response received.")
        if let match = result.match {
            values += [field("Recognition status", match.status),
                       field("Query duration", secondsText(match.queryDurationSeconds))]
            children.append(catalogInfo(match.catalog))
            if match.status == "no_match" { body = text("No music match was returned.") }
            else if !match.items.isEmpty { body = text("Native music matches were returned.") }
            children.append(.init(type: .searchResults, title: text("Music matches"),
                body: match.items.isEmpty ? text("No music match was returned.") : nil,
                items: match.items.enumerated().map { shazamItem($0.element, index: $0.offset) },
                keyValues: [field("Returned matches", String(match.items.count))],
                compactItemLimit: 4, allowsExpansion: true))
        } else if let info = result.catalogInfo { children.append(catalogInfo(info)) }
        if let signature = result.signature {
            children.append(.init(type: .card, title: text("Native audio signature"),
                keyValues: [field("Signature duration", secondsText(signature.durationSeconds))], allowsExpansion: true))
        }
        if !result.slices.isEmpty {
            children.append(.init(type: .card, title: text("Native signature slices"),
                items: result.slices.enumerated().map { index, signature in
                    .init(id: "signature-slice-\(index)", title: format("Slice %lld", Int64(index + 1)),
                        body: secondsText(signature.durationSeconds))
                }, keyValues: [field("Returned slices", String(result.slices.count))],
                compactItemLimit: 4, allowsExpansion: true))
        }
        if result.customCatalogBase64 != nil { values.append(field("Custom catalog returned", yes(true))) }
        return [.init(type: .card, title: text("Music recognition"), body: body,
            footnote: joined(result.warnings), systemImage: "waveform.badge.magnifyingglass",
            keyValues: values, children: children, allowsExpansion: true)]
    }

    func musicUnderstanding(_ result: HanlinMusicUnderstandingResult,
                            sourceFile: NativeUIFileReference? = nil) -> [NativeUIBlock] {
        if let capability = result.capabilities {
            return [capabilities(title: "Music analysis", available: capability.apiAvailable,
                analyses: capability.declaredAnalyses.map { text(analysisTitle($0)) },
                minimumOS: capability.minimumOSVersion, reason: capability.unavailableReason)]
        }
        var children = sourceChildren(sourceFile)
        if let analysis = result.result {
            if let instrument = analysis.instrumentActivity {
                let names = Set(instrument.ranges.keys).union(instrument.activity.keys).sorted()
                var groups: [NativeUIBlock] = []
                for name in names {
                    var sections: [NativeUIBlock] = []
                    if let ranges = instrument.ranges[name] { sections.append(rangeRows("Instrument time ranges", ranges)) }
                    if let activity = instrument.activity[name] { sections.append(scalarRows("Native instrument activity", activity)) }
                    groups.append(.init(type: .card, title: name, children: sections, allowsExpansion: true))
                }
                children.append(.init(type: .card, title: text("Instrument activity"),
                    body: names.isEmpty ? text("No instrument observations were returned.") : nil,
                    children: groups, allowsExpansion: true))
            }
            if let loudness = analysis.loudness {
                children.append(.init(type: .card, title: text("Loudness"),
                    keyValues: [field("Integrated loudness", scalar(loudness.integrated.value)),
                                field("Peak loudness", scalar(loudness.peak.value))],
                    actions: [copyTime(loudness.integrated.time, title: "Copy integrated observation time"),
                              copyTime(loudness.peak.time, title: "Copy peak observation time")],
                    children: [scalarRows("Momentary loudness", loudness.momentary),
                               scalarRows("Short-term loudness", loudness.shortTerm)], allowsExpansion: true))
            }
            if let pace = analysis.pace {
                children.append(observationRows("Native pace", count: pace.count, items: pace.prefix(Self.observationPreviewLimit).enumerated().map {
                    .init(id: "pace-\($0.offset)", title: scalar($0.element.value), body: rangeText($0.element.range),
                        actions: [copyRange($0.element.range)])
                }))
            }
            if let rhythm = analysis.rhythm {
                var rhythmValues: [NativeUIKeyValue] = []
                if let bpm = rhythm.beatsPerMinute { rhythmValues.append(field("Beats per minute", scalar(bpm))) }
                children.append(.init(type: .card, title: text("Rhythm"), keyValues: rhythmValues,
                    children: [timeRows("Beats", rhythm.beats), timeRows("Bars", rhythm.bars)], allowsExpansion: true))
            }
            if let structure = analysis.structure {
                children.append(.init(type: .card, title: text("Musical structure"),
                    children: [rangeRows("Sections", structure.sections), rangeRows("Segments", structure.segments),
                               rangeRows("Phrases", structure.phrases)], allowsExpansion: true))
            }
            if let keys = analysis.key {
                children.append(observationRows("Musical key", count: keys.count, items: keys.prefix(Self.observationPreviewLimit).enumerated().map {
                    .init(id: "key-\($0.offset)", title: $0.element.tonic + " · " + $0.element.mode,
                        body: rangeText($0.element.range), actions: [copyRange($0.element.range)])
                }))
            }
        }
        for requested in result.requestedAnalyses where !returned(requested, in: result.result) {
            children.append(.init(type: .text, title: text(analysisTitle(requested)),
                body: text("Apple did not return a result for this requested analysis.")))
        }
        return [.init(type: .card, title: text("Music analysis"), body: text("Native music analysis response received."),
            systemImage: "waveform.path", keyValues: [field("Requested analyses", result.requestedAnalyses.map { text(analysisTitle($0)) }.joined(separator: ", "))],
            children: children, preferredExpandedPresentation: .fullScreen, allowsExpansion: true)]
    }

    func mediaIntelligence(_ result: HanlinMediaIntelligenceResult,
                           sourceFile: NativeUIFileReference? = nil) -> [NativeUIBlock] {
        if let capability = result.capabilities {
            return [capabilities(title: "Video analysis", available: capability.apiAvailable,
                analyses: capability.declaredVideoAnalyses.map { $0 == "key_frame" ? text("Representative frame") : $0 == "highlights" ? text("Video highlights") : $0 },
                minimumOS: capability.minimumOSVersion, reason: capability.unavailableReason)]
        }
        var values: [NativeUIKeyValue] = []
        var actions: [NativeUIAction] = []
        var children = sourceChildren(sourceFile)
        if let identifier = result.sourceIdentifier {
            values.append(field("Source identifier", identifier))
            actions.append(copy(identifier, title: "Copy source identifier"))
        }
        if let duration = result.sourceDuration { values.append(field("Source duration", timeText(duration))) }
        if let frame = result.keyFrame {
            values.append(field("Representative frame", timeText(frame)))
            actions.append(copyTime(frame, title: "Copy representative frame time"))
        }
        if let highlights = result.highlights { children.append(rangeRows("Video highlights", highlights)) }
        if let levels = result.levels {
            children.append(observationRows("Native highlight levels", count: levels.count, items: levels.prefix(Self.observationPreviewLimit).enumerated().map {
                // Preserve Apple's textual Float. Its scale is not a probability.
                .init(id: "highlight-level-\($0.offset)", title: $0.element.nativeLevel,
                    body: rangeText($0.element.timeRange), actions: [copyRange($0.element.timeRange)])
            }))
        }
        let body = result.operation == .highlights && result.highlights?.isEmpty == true
            ? text("Apple returned no highlight ranges for this video.") : text("Native video analysis response received.")
        return [.init(type: .card, title: text("Video analysis"), body: body, systemImage: "film.stack",
            keyValues: values, actions: actions, children: children,
            preferredExpandedPresentation: .fullScreen, allowsExpansion: true)]
    }

    func retainedArtifact(_ file: NativeUIFileReference) -> NativeUIBlock {
        .init(type: .card, title: file.fileName, body: text("The native output is saved."),
            systemImage: "doc", keyValues: [field("Bytes", String(file.byteCount))],
            actions: [.init(type: .shareFile, title: text("Share"), systemImage: "square.and.arrow.up", file: file)],
            allowsExpansion: true, file: file)
    }

    private func musicItem(_ item: HanlinAppleMusicItem, index: Int) -> NativeUIListItem {
        var detail = [text(item.reference.source == .catalog ? "Catalog" : "Library") + " · " + text(kindTitle(item.reference.kind))]
        if let album = item.albumTitle { detail.append(album) }
        if let duration = item.durationSeconds { detail.append(secondsText(duration)) }
        if !item.genreNames.isEmpty { detail.append(item.genreNames.joined(separator: ", ")) }
        if let date = item.releaseDate { detail.append(text("Released") + ": " + date.formatted(.dateTime.year().month().day().locale(locale))) }
        if let date = item.libraryAddedDate { detail.append(text("Added to library") + ": " + date.formatted(.dateTime.year().month().day().locale(locale))) }
        var actions = open(item.url, title: "Open in Apple Music")
        actions.append(copy(item.reference.identifier, title: "Copy item identifier"))
        return .init(id: "\(item.reference.source.rawValue):\(item.reference.kind.rawValue):\(item.reference.identifier):\(index)",
            title: item.title, subtitle: item.subtitle, body: detail.joined(separator: "\n"),
            imageURL: returnedWebURL(item.artworkURL), url: returnedWebURL(item.url), actions: actions)
    }

    private func queueEntry(_ entry: HanlinAppleMusicQueueEntry, index: Int) -> NativeUIListItem {
        // Queue entry identities have no catalog/library provenance. Do not turn
        // nativeItemID into an Apple Music URL or an authorization reference.
        var detail: [String] = []
        if let kind = entry.nativeItemKind { detail.append(kind) }
        return .init(id: "queue:\(entry.id):\(index)", title: entry.title, subtitle: entry.subtitle,
            body: joined(detail), imageURL: returnedWebURL(entry.artworkURL),
            actions: [copy(entry.id, title: "Copy queue entry identifier")])
    }

    private func shazamItem(_ item: HanlinShazamMediaItem, index: Int) -> NativeUIListItem {
        var detail = [item.artist, item.subtitle].compactMap { $0 }
        if !item.genres.isEmpty { detail.append(item.genres.joined(separator: ", ")) }
        detail += [text("Match offset") + ": " + secondsText(item.matchOffsetSeconds),
                   text("Predicted current offset") + ": " + secondsText(item.predictedCurrentMatchOffsetSeconds),
                   text("Native confidence") + ": " + number(Double(item.confidence)),
                   text("Frequency skew") + ": " + number(Double(item.frequencySkew))]
        if item.explicitContent { detail.append(text("Explicit content")) }
        var actions = open(item.appleMusicURL, title: "Open in Apple Music")
        for action in open(item.webURL, title: "Open recognition result") + open(item.videoURL, title: "Open video") {
            if !actions.contains(where: { $0.url == action.url }) { actions.append(action) }
        }
        if let identifier = item.customIdentifier { actions.append(copy(identifier, title: "Copy custom reference identifier")) }
        if let identifier = item.shazamID { actions.append(copy(identifier, title: "Copy Shazam identifier")) }
        if let identifier = item.appleMusicID { actions.append(copy(identifier, title: "Copy Apple Music identifier")) }
        return .init(id: "shazam-match-\(index)", title: item.title ?? text("Recognized music"),
            body: detail.joined(separator: "\n"), imageURL: returnedWebURL(item.artworkURL),
            url: returnedWebURL(item.appleMusicURL) ?? returnedWebURL(item.webURL), actions: actions)
    }

    private func catalogInfo(_ info: HanlinShazamCatalogInfo) -> NativeUIBlock {
        .init(type: .keyValueList, title: text("Recognition catalog"), keyValues: [
            field("Catalog", text(info.source == .custom ? "Custom catalog" : "Shazam catalog")),
            field("Minimum query duration", secondsText(info.minimumQueryDurationSeconds)),
            field("Maximum query duration", secondsText(info.maximumQueryDurationSeconds))], allowsExpansion: true)
    }
    private func capabilities(title: String, available: Bool, analyses: [String], minimumOS: String, reason: String?) -> NativeUIBlock {
        .init(type: .card, title: text(title), body: text("Model readiness is not reported by Apple."),
            footnote: reason, keyValues: [field("Native API available", yes(available)),
                field("Minimum OS version", minimumOS), field("Declared analyses", analyses.joined(separator: ", "))], allowsExpansion: true)
    }
    private func sourceChildren(_ file: NativeUIFileReference?) -> [NativeUIBlock] {
        guard let file else { return [] }
        return [.init(type: .card, title: text("Source media"), body: file.fileName, actions: [
            .init(type: .previewFile, title: text("Preview"), systemImage: "play.rectangle", file: file),
            .init(type: .shareFile, title: text("Share"), systemImage: "square.and.arrow.up", file: file)],
            allowsExpansion: true, file: file)]
    }
    private func observationRows(_ title: String, count: Int, items: [NativeUIListItem]) -> NativeUIBlock {
        .init(type: .card, title: text(title), body: count == 0 ? text("No native observations were returned.") : nil,
            footnote: count > items.count ? format("Showing %lld of %lld native observations.", Int64(items.count), Int64(count)) : nil,
            items: items, keyValues: [field("Native observations", String(count))],
            compactItemLimit: 4, allowsExpansion: true)
    }
    private func scalarRows(_ title: String, _ values: [HanlinMusicTimedScalar]) -> NativeUIBlock {
        observationRows(title, count: values.count, items: values.prefix(Self.observationPreviewLimit).enumerated().map {
            .init(id: "observation-\($0.offset)", title: scalar($0.element.value), body: timeText($0.element.time),
                actions: [copyTime($0.element.time)])
        })
    }
    private func timeRows(_ title: String, _ values: [HanlinMediaTime]) -> NativeUIBlock {
        observationRows(title, count: values.count, items: values.prefix(Self.observationPreviewLimit).enumerated().map {
            .init(id: "time-\($0.offset)", title: timeText($0.element), actions: [copyTime($0.element)])
        })
    }
    private func rangeRows(_ title: String, _ values: [HanlinMediaTimeRange]) -> NativeUIBlock {
        observationRows(title, count: values.count, items: values.prefix(Self.observationPreviewLimit).enumerated().map {
            .init(id: "range-\($0.offset)", title: rangeText($0.element), actions: [copyRange($0.element)])
        })
    }
    private func returned(_ selection: HanlinMusicAnalysis, in result: HanlinMusicUnderstandingAnalysisResult?) -> Bool {
        switch selection {
        case .instrumentActivity: result?.instrumentActivity != nil
        case .loudness: result?.loudness != nil
        case .pace: result?.pace != nil
        case .rhythm: result?.rhythm != nil
        case .structure: result?.structure != nil
        case .key: result?.key != nil
        }
    }
    private func analysisTitle(_ selection: HanlinMusicAnalysis) -> String {
        switch selection {
        case .instrumentActivity: "Instrument activity"
        case .loudness: "Loudness"
        case .pace: "Native pace"
        case .rhythm: "Rhythm"
        case .structure: "Musical structure"
        case .key: "Musical key"
        }
    }
    private func kindTitle(_ kind: HanlinMusicKind) -> String {
        switch kind { case .song: "Songs"; case .album: "Albums"; case .artist: "Artists"; case .playlist: "Playlists" }
    }
    private func scalar(_ value: HanlinMusicAnalysisScalar) -> String {
        if let finite = value.finiteValue { return number(finite) }
        switch value.specialValue {
        case .positiveInfinity: return "+∞"
        case .negativeInfinity: return "−∞"
        case .notANumber: return "NaN"
        case nil: return text("Unavailable")
        }
    }
    private func timeText(_ value: HanlinMediaTime) -> String {
        if let seconds = value.seconds, seconds.isFinite { return secondsText(seconds) }
        return text("Native time state") + ": " + value.kind
    }
    private func exactTime(_ value: HanlinMediaTime) -> String {
        "\(value.value)/\(value.timescale) s; epoch=\(value.epoch); flags=\(value.flags); kind=\(value.kind)"
    }
    private func rangeText(_ range: HanlinMediaTimeRange) -> String {
        timeText(range.start) + " · " + text("Duration") + ": " + timeText(range.duration)
    }
    private func copyTime(_ value: HanlinMediaTime, title: String = "Copy exact native time") -> NativeUIAction {
        copy(exactTime(value), title: title)
    }
    private func copyRange(_ value: HanlinMediaTimeRange) -> NativeUIAction {
        copy("start: " + exactTime(value.start) + "\nduration: " + exactTime(value.duration), title: "Copy exact native time range")
    }
    private func returnedWebURL(_ raw: String?) -> String? {
        guard let raw, let url = URLComponents(string: raw),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = url.host, !host.isEmpty, url.user == nil, url.password == nil else { return nil }
        return raw
    }
    private func open(_ raw: String?, title: String) -> [NativeUIAction] {
        guard let url = returnedWebURL(raw) else { return [] }
        return [.init(type: .openURL, title: text(title), systemImage: "arrow.up.forward.app", url: url)]
    }
    private func copy(_ value: String, title: String) -> NativeUIAction {
        .init(type: .copyText, title: text(title), systemImage: "doc.on.doc", text: value)
    }
    private func field(_ title: String, _ value: String) -> NativeUIKeyValue { .init(key: text(title), value: value) }
    private func text(_ key: String) -> String { localize(key) }
    private func format(_ key: String, _ arguments: CVarArg...) -> String { String(format: text(key), locale: locale, arguments: arguments) }
    private func yes(_ value: Bool) -> String { text(value ? "Yes" : "No") }
    private func number(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0...6)).locale(locale)) }
    private func secondsText(_ value: Double) -> String { format("%@ s", number(value)) }
    private func joined(_ values: [String]) -> String? { values.isEmpty ? nil : values.joined(separator: "\n") }
}

// AppleNativeTool is the original UIKit application host. The typed mapping
// above also builds with the original shared SDK types on macOS; that focused
// mapping gate does not claim execution of this iOS host/artifact boundary.
#if os(iOS)
extension AppleNativeTool {
    func musicResultBlocks(json: String, context: NativeToolExecutionContext) async throws -> [NativeUIBlock] {
        discoveryPresentation(context).music(try HanlinAppleMusicDiscoveryPresentation.decode(json))
    }

    func shazamResultBlocks(json: String, context: NativeToolExecutionContext) async throws -> [NativeUIBlock] {
        let presentation = discoveryPresentation(context)
        let result: HanlinShazamResult = try HanlinAppleMusicDiscoveryPresentation.decode(json)
        var blocks = presentation.shazam(result, sourceFile: try HanlinAppleMusicDiscoveryPresentation.sourceFile(json))
        var artifacts: [(String, String)] = []
        if let signature = result.signature { artifacts.append(("signature.shazamsignature", signature.dataBase64)) }
        artifacts += result.slices.enumerated().map { ("signature-slice-\($0.offset + 1).shazamsignature", $0.element.dataBase64) }
        if let catalog = result.customCatalogBase64 { artifacts.append(("catalog.shazamcatalog", catalog)) }
        for (name, bytes) in artifacts {
            do {
                if let file = try await retainArtifact(["dataBase64": bytes, "mimeType": "application/octet-stream"], fallbackFileName: name) {
                    blocks[0].children.append(presentation.retainedArtifact(file))
                }
            } catch {
                // Native results remain in the original tool response. Do not
                // repeat recognition or replace native acknowledgments on failure.
                blocks[0].children.append(.init(type: .error, title: RuntimeL10n.appleNative("Native output could not be retained"),
                    body: error.localizedDescription, allowsExpansion: true))
            }
        }
        return blocks
    }

    func musicUnderstandingResultBlocks(json: String, context: NativeToolExecutionContext) async throws -> [NativeUIBlock] {
        discoveryPresentation(context).musicUnderstanding(try HanlinAppleMusicDiscoveryPresentation.decode(json),
            sourceFile: try HanlinAppleMusicDiscoveryPresentation.sourceFile(json))
    }

    func mediaIntelligenceResultBlocks(json: String, context: NativeToolExecutionContext) async throws -> [NativeUIBlock] {
        discoveryPresentation(context).mediaIntelligence(try HanlinAppleMusicDiscoveryPresentation.decode(json),
            sourceFile: try HanlinAppleMusicDiscoveryPresentation.sourceFile(json))
    }

    private func discoveryPresentation(_ context: NativeToolExecutionContext) -> HanlinAppleMusicDiscoveryPresentation {
        .init(localize: RuntimeL10n.appleNative, locale: Locale(identifier: context.localeIdentifier))
    }
}
#endif
