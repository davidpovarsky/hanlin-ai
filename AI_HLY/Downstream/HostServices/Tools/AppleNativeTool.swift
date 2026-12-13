import Foundation
import HanlinLocalization
import CryptoKit
import UIKit
import ImageIO
import UniformTypeIdentifiers
import HanlinPlatformContracts
import HanlinScriptDeviceServices

/// Native tools and rich presentations over the existing host broker. Service
/// implementation and API schemas remain in HanlinScriptDeviceServices.
@MainActor
struct AppleNativeTool: NativeTool {
    enum Kind: CaseIterable, Sendable { case system, notifications, contacts, messageCompose, nfc, bluetooth, maps, location, weather, alarms, vision, visionKit, pdf, naturalLanguage, dataDetection, photos, speech, speechSynthesis, translation, soundAnalysis, media, music, shazam, musicUnderstanding, mediaIntelligence, imageEditing, cloud, screenCapture, tabular, motion, health, catalog }
    let kind: Kind

    var name: String {
        switch kind {
        case .system: "apple_system_information"
        case .notifications: "apple_notifications"
        case .contacts: "apple_contacts"
        case .messageCompose: "apple_message_compose"
        case .nfc: "apple_nfc"
        case .bluetooth: "apple_bluetooth"
        case .maps: "apple_maps"
        case .location: "apple_location"
        case .weather: "apple_weather"
        case .alarms: "apple_alarms"
        case .vision: "apple_vision"
        case .visionKit: "apple_visionkit"
        case .pdf: "apple_pdf"
        case .naturalLanguage: "apple_natural_language"
        case .dataDetection: "apple_data_detection"
        case .photos: "apple_photos"
        case .speech: "apple_speech"
        case .speechSynthesis: "apple_speech_synthesis"
        case .translation: "apple_translation"
        case .soundAnalysis: "apple_sound_analysis"
        case .media: "apple_media"
        case .music: "apple_music"
        case .shazam: "apple_shazam"
        case .musicUnderstanding: "apple_music_understanding"
        case .mediaIntelligence: "apple_media_intelligence"
        case .imageEditing: "apple_image"
        case .cloud: "apple_cloud"
        case .screenCapture: "apple_screen_capture"
        case .tabular: "apple_tabular"
        case .motion: "apple_motion"
        case .health: "apple_health"
        case .catalog: "apple_capabilities"
        }
    }
    private var title: String {
        let key = switch kind {
        case .system: "Device information"
        case .notifications: "Apple notifications"
        case .contacts: "Apple contacts"
        case .messageCompose: "messageComposeNative.title"
        case .nfc: "nfcNative.title"
        case .bluetooth: "bluetoothNative.title"
        case .maps: "Apple Maps"
        case .location: "Location"
        case .weather: "Apple Weather"
        case .alarms: "Alarms and timers"
        case .vision: "Image analysis"
        case .visionKit: "visionKitNative.title"
        case .pdf: "PDF documents"
        case .naturalLanguage: "Language analysis"
        case .dataDetection: "Data detection"
        case .photos: "Photos and albums"
        case .speech: "Speech recognition"
        case .speechSynthesis: "Speech synthesis"
        case .translation: "Apple translation"
        case .soundAnalysis: "Sound analysis"
        case .media: "Audio and video"
        case .music: "Apple Music"
        case .shazam: "Music recognition"
        case .musicUnderstanding: "Music analysis"
        case .mediaIntelligence: "Video analysis"
        case .imageEditing: "Image editing"
        case .cloud: "CloudKit"
        case .screenCapture: "Screen capture"
        case .tabular: "Tabular data"
        case .motion: "Motion and fitness"
        case .health: "Health"
        case .catalog: "Apple API catalog"
        }
        return RuntimeL10n.appleNative(key)
    }
    private var image: String {
        switch kind {
        case .system: "iphone"
        case .notifications: "bell.badge"
        case .contacts: "person.crop.rectangle.stack"
        case .messageCompose: "envelope"
        case .nfc: "wave.3.right.circle"
        case .bluetooth: "antenna.radiowaves.left.and.right"
        case .maps: "map"
        case .location: "location"
        case .weather: "cloud.sun"
        case .alarms: "alarm"
        case .vision: "viewfinder"
        case .visionKit: "doc.viewfinder"
        case .pdf: "doc.richtext"
        case .naturalLanguage: "textformat.abc"
        case .dataDetection: "text.magnifyingglass"
        case .photos: "photo.on.rectangle.angled"
        case .speech: "waveform"
        case .speechSynthesis: "waveform.badge.plus"
        case .translation: "character.bubble"
        case .soundAnalysis: "waveform.path"
        case .media: "film.stack"
        case .music: "music.note.list"
        case .shazam: "shazam.logo"
        case .musicUnderstanding: "waveform.path"
        case .mediaIntelligence: "film"
        case .imageEditing: "photo.badge.checkmark"
        case .cloud: "icloud"
        case .screenCapture: "rectangle.dashed.badge.record"
        case .tabular: "tablecells"
        case .motion: "sensor.fill"
        case .health: "heart.text.square"
        case .catalog: "apple.terminal"
        }
    }
    private var family: String? {
        switch kind {
        case .system: "system"
        case .notifications: "notifications"
        case .contacts: "contacts"
        case .messageCompose: "message_compose"
        case .nfc: "nfc"
        case .bluetooth: "bluetooth"
        case .maps: "maps"
        case .location: "location"
        case .weather: "weather"
        case .alarms: "alarms"
        case .vision: "vision"
        case .visionKit: "visionkit"
        case .pdf: "pdf"
        case .naturalLanguage: "natural_language"
        case .dataDetection: "dataDetection"
        case .photos: "photos"
        case .speech: "speech"
        case .speechSynthesis: "speechSynthesis"
        case .translation: "translation"
        case .soundAnalysis: "sound_analysis"
        case .media: "media"
        case .music: "music"
        case .shazam: "shazam"
        case .musicUnderstanding: "music_understanding"
        case .mediaIntelligence: "media_intelligence"
        case .imageEditing: "image"
        case .cloud: "cloudkit"
        case .screenCapture: "screen_capture"
        case .tabular: "tabular"
        case .motion: "motion"
        case .health: "health"
        case .catalog: nil
        }
    }
    private var descriptors: [HanlinAppleCapabilityDescriptor] {
        let entries = HanlinAppleCapabilityCatalog.search(.init(family: family))
        switch kind {
        case .cloud: return entries.map(HanlinSystemServicesBroker.cloudHostDescriptor)
        case .screenCapture: return entries.map(HanlinSystemServicesBroker.screenCaptureHostDescriptor)
        case .speechSynthesis: return entries.map(HanlinAppleCapabilityCatalog.speechSynthesisHostDescriptor)
        case .visionKit:
            let rooms = HanlinAppleCapabilityCatalog.search(.init(family: "roomplan")).filter {
                $0.operationID == "roomplan.capabilities" || HanlinSystemServicesBroker.roomPlanHostIsInstalled
            }
            return entries + rooms
        case .bluetooth:
            let bluetooth = entries.filter {
                $0.operationID == "bluetooth.capabilities" || HanlinSystemServicesBroker.bluetoothHostIsInstalled
            }
            // Only original global membership can expose this additive family.
            let setup = HanlinAppleCapabilityCatalog.search(.init(family: "accessory_setup")).filter {
                $0.operationID == "accessory_setup.capabilities" || HanlinSystemServicesBroker.accessorySetupHostIsInstalled
            }
            return bluetooth + setup
        default: return entries
        }
    }

    var catalogEntry: NativeToolCatalogEntry {
        .init(name: name, title: title, summary: toolDescription,
              categories: ["apple", family ?? "developer"],
              keywords: descriptors.flatMap(\.keywords) + ["Apple", "native", "מקורי"],
              systemImage: image,
              presentationProfile: RuntimeToolSupport.profile(
                name: name, image: image, running: "Working with Apple services",
                completed: "Apple service response received", arguments: ["operationID", "family", "text"]),
              composerConfiguration: composer)
    }

    private var toolDescription: String {
        switch kind {
        case .system:
            "Read current native device information, one fresh network-path observation, or actual Core Haptics hardware support; explicitly play a finite haptic-only pattern through the original native System service. Omit operationID for the original device-information call. system.network_information accepts only an optional bounded timeoutSeconds and preserves actual status, cost, constraints, IP/DNS support and interfaces. A satisfied path does not prove Internet or server access; no connection probe or ongoing monitor is started. Haptic playback requires the actual application foreground and the original selected operation's typed parameters. Preserve native submission, first terminal outcome, completion and separate context/cleanup errors. No automatic replay, custom audio, loop or invented permission is supported. Native completion does not prove feedback was physically felt. Missing optional values mean unavailable, not zero."
        case .catalog:
            "Discover implemented native Apple APIs, exact input/output schemas, Swift symbols, consumer bindings, examples, OS and permission requirements, and verification status. Discovery never requests system permission. An exposed API may still require OS authorization."
        case .notifications:
            "Read authorization, pending and delivered notifications; request OS permission; schedule or replace by stable ID; remove pending/delivered requests. Only this application's notifications are accessible. A committed schedule means the OS accepted it, not that delivery occurred. Removal is requested asynchronously; read again to reconcile. Parameters follow the selected operation's catalog schema."
        case .maps:
            "Search real MapKit places, nearby categories, route steps and ETA; generate supported Apple Maps links. Supply actual coordinates. Public transit supports ETA or native Maps navigation; unsupported route options are rejected."
        case .location:
            "Inspect/request system location authorization, current location with caller-defined freshness and accuracy, forward/reverse geocoding and distance. An authorization request returns its actual outcome. Geocoding and location requests support cancellation."
        case .weather:
            "Read native WeatherKit current, hourly, daily and minute forecasts, alerts, availability, historical daily summaries and hourly/daily/monthly statistics. Historical temperature and precipitation datasets retain independent order, baseline dates, metadata and paging. Hour/day statistics use native UTC year indices; month statistics use Gregorian month indices, not invented observation dates. Preserve actual measurement units, unavailable regional data, Apple Weather attribution and legal links. Entitled native service availability is required; no synthetic weather or unverified Weather-app destination is supplied."
        case .alarms:
            "Schedule native AlarmKit alarms and countdown timers; inspect authorization and actual saved IDs/states; pause, resume, snooze, stop or cancel. Fixed dates preserve their instant; relative clock schedules use the device time zone. Provide a stable UUID for each new alarm. An OS acknowledgment means acceptance, not proof of delivery. Only this application’s alarms are accessible; never replace an existing UUID implicitly."
        case .naturalLanguage:
            "Analyze actual text locally with Apple NaturalLanguage: identify languages and hypotheses, tokenize and locate units, label syntax/names/lemmas/sentiment, compile/query gazetteers, inspect native embeddings, calculate vectors/distances/neighbors, discover contextual models, explicitly request system model assets, and return contextual token vectors. Text offsets are UTF-16 and validated against the original string. Models and assets report actual availability; no automatic downloads or invented vectors. Native contextual sequence limits are reported. Counts are caller-controlled."
        case .speech:
            "Use Apple's shared native Speech service to inspect authorization, supported and installed locales, actual engine availability, native PCM format and streaming limits; explicitly reserve, release, install or end model retention; transcribe authorized files or finite caller-owned PCM chunks. Speech activity detection requires an explicit companionEngine (transcriber or dictation) and locale. Preserve detector identity and require installed combined assets in the actual consumer. Files use parameters.audioBase64 or a scoped audioAttachment; PCM operations reject file attachments and use exact native-format contiguous chunks with the original documented bounds. No arbitrary path or URL is accepted. Partial transcripts, empty detector event lists and asset progress retain actual native meaning. No microphone, resampling, model installation or cloud fallback occurs implicitly. Native asset/permission acknowledgments survive late cancellation; never automatically repeat them."
        case .translation:
            "Discover actual Apple Translation languages, pair availability and installed-session readiness; translate one text or an ordered streaming batch, with caller identifiers and UTF-16 formatting spans. Installed mode requires sourceLanguage and uses installed native models without a download prompt. Interactive operations, including explicit prepare_languages, require an active system-supplied TranslationSession in the original native translation screen. A returned open-screen action is not an executed translation or model download. Partial batches contain only actual completed native responses and must not be described as fully completed."
        case .soundAnalysis:
            "Inspect Apple's actual sound classifier labels and native window constraints; analyze an authorized audio file or caller-owned PCM buffers using SoundAnalysis. Choose window duration, overlap, identifiers, confidence and result counts. Exact native window times and frame positions are preserved; progress contains only observed classifications. Use audioAttachment or parameters.audioBase64 for a file. PCM supports finite chunks; the same Swift service supports AsyncSequence input. No microphone or recording session starts implicitly. includeWindows:false streams observations without retaining every window in the final result. Partial failure retains actual native observations and is not a complete success."
        case .speechSynthesis:
            Self.speechSynthesisToolDescription
        case .dataDetection:
            Self.dataDetectionToolDescription
        case .media:
            Self.mediaToolDescription + " " + Self.mediaAudioConversionToolDescription + " " + Self.mediaVideoCodecToolDescription
        case .music:
            "Use original MusicKit for explicit authorization, subscription availability, catalog/library search, supported playlist changes and application-player control. Native account and OS authorization are required as reported; discovery and reads never request permission. Keep catalog versus library identity and only open MusicKit-returned URLs. Never automatically repeat an acknowledged mutation."
        case .shazam:
            "Generate, inspect and slice native Shazam signatures, create a caller-owned custom catalog and recognize authorized audio/signatures. Select custom or Apple Shazam catalog explicitly. Use parameters.audioBase64 or this caller's audioAttachment. Apple catalog matching requires network access and the registered App Service. Native no-match, confidence and offsets remain unchanged. No microphone or playback starts."
        case .musicUnderstanding:
            "Analyze authorized audio with public MusicUnderstanding: select instrument activity, loudness, pace, rhythm, structure or key. Use parameters.audioBase64 or a scoped audioAttachment. Preserve original exact media times and tagged nonfinite values. Discovery does not claim model readiness or run inference. No microphone, player or model download starts."
        case .mediaIntelligence:
            "Use the original public MediaIntelligence VideoAnalyzer for representative frame times and highlight ranges from self-contained authorized video. Supply parameters.videoBase64 or videoAttachment and a sourceIdentifier for correlation only. Native empty results and exact media times are preserved; no confidence or Apple URLs are invented. No capture or playback starts."
        case .imageEditing:
            "Inspect, edit and encode actual images with CoreImage/ImageIO/CoreText, or generate QR images. Use parameters.imageBase64 or imageAttachment. Ordered overlayImageAttachments match overlayInputIndex in composite edits. Pixel coordinates use the current oriented image with top-left origin. Original images stay unchanged; output preserves native dimensions and selected metadata policy. Export/preview use original scoped storage."
        case .cloud:
            Self.cloudToolDescription
        case .screenCapture:
            Self.screenCaptureToolDescription
        case .messageCompose:
            Self.messageComposeToolDescription
        case .nfc:
            Self.nfcToolDescription
        case .bluetooth:
            Self.bluetoothToolDescription + " " + Self.accessorySetupToolDescription
        case .visionKit:
            Self.visionKitToolDescription + " " + Self.roomPlanToolDescription
        case .tabular:
            "Read authorized CSV or typed tables with original Apple TabularData. Inspect, select, filter, sort, join, group, summarize, handle missing values and export CSV. Each input or right object contains a typed table, csvBase64, or optional csvOptions with a resource in inputAttachments. Handles bind only external sides in left-then-right order. Use no filesystem paths. Scalar strings preserve exact Int64 and distinguish missing values from empty strings; numeric summaries report native precision. Row limits bound previews, not full admitted CSV exports. Original inputs remain unchanged."
        case .motion:
            Self.motionToolDescription
        case .health:
            Self.healthToolDescription
        case .photos:
            "Query actual PhotoKit assets and albums with explicit filters, inspect native metadata/resources, render previews, export original image/video/resource bytes, create and edit assets/albums/membership/order, inspect authorization and persistent changes. Use real returned IDs and resource revisions. Asset creation accepts ordered scoped inputAttachments or parameters.inputsBase64 matching its resource descriptors. Read-write and add-only access are distinct; limited access never grants the entire library. Native commit receipts survive presentation failures; never automatically repeat a mutation. Original exports may retain metadata; rendered previews explicitly report stripping. Caller controls pagination, rendering and network access. Returned files support native preview and sharing."
        case .pdf:
            "Read, search, OCR, render, create, combine, split, reorder, rotate, bookmark, annotate, create/fill forms and export actual PDFs through native PDFKit and shared Vision. Supply ordered scoped inputAttachments or parameters.inputsBase64. Page numbers/ranges are one-based; PDF coordinates use points and bottom-left origin. Every edit returns a new document; source files remain unchanged. Native encryption and permissions are enforced; explicitly choose output encryption when needed. Passwords are write-only inputs and are masked in diagnostics. Actual output files can be previewed or shared through the original native UI; complete response bytes remain in the original result store."
        case .vision:
            "Analyze actual images with Apple Vision: OCR and text candidates, barcode payloads, rectangles, image classes, faces and landmarks, people, body/hand poses, saliency, foreground/background masks, segmentation and image similarity. Use a scoped imageAttachment handle from this chat or parameters.imageBase64; comparison accepts its own scoped handle or bytes. Coordinates are normalized in the oriented image with a top-left origin. Returned confidence and availability come from the installed Vision revision. Output images and full results are retained through the original result store. vision.track_object follows one native object across an ordered image sequence using inputAttachments or parameters.inputsBase64 and explicit initialBounds. Native tracked/lost/missing outcomes preserve real observations; the confidence threshold classifies without discarding them. Trusted frame, byte and pixel budgets cannot be raised by JSON; tracking does not capture a camera or predict missing geometry."
        case .contacts:
            "Search, read, create, patch and delete real Contacts records; manage groups and membership; inspect containers; import/export vCard. Use actual returned identifiers. Omitted patch fields stay unchanged; empty arrays clear. Limited system access is respected. Never infer a committed change from a search or from an ID alone."
        }
    }

    func openAIToolSchema() -> [String: Any] {
        let parameters: [String: Any]
        if kind == .system {
            parameters = Self.systemToolSchema()
        } else if kind == .catalog {
            parameters = NativeToolSchema.object(properties: [
                "text": NativeToolSchema.string(description: "Text in identifiers, descriptions or keywords."),
                "family": NativeToolSchema.string(description: "Optional native API family."),
                "framework": NativeToolSchema.string(description: "Optional Apple framework name."),
                "consumer": NativeToolSchema.string(description: "Return only APIs exposed to this installed consumer.",
                    enumValues: ["swift", "sdk", "agent", "agentFreeCode", "node", "typescript", "python", "jsc", "expo", "nativescript", "builtinTool"]),
                "implementedOnly": NativeToolSchema.boolean(description: "Defaults to true. Availability and test status are separate.")
            ])
        } else {
            // All fields come from the same native contracts. Operation-specific
            // required fields and validation are enforced by the native service.
            var properties: [String: Any] = [:]
            var operationNotes: [String] = []
            var definitions: [String: Any] = [:]
            for entry in descriptors {
                if let schema = try? entry.requestSchemaObject(),
                   let declared = schema["properties"] as? [String: Any] {
                    for (key, value) in declared where key != "operation" { properties[key] = value }
                    for (key, value) in schema["$defs"] as? [String: Any] ?? [:] { definitions[key] = value }
                    let required = (schema["required"] as? [String] ?? []).filter { $0 != "operation" }
                    operationNotes.append(entry.operationID + ": " + (entry.summary["en"] ?? "") +
                        (required.isEmpty ? "" : "; requires " + required.joined(separator: ", ")))
                }
            }
            if kind == .health { properties["query"] = Self.healthToolQuerySchema }
            if kind == .cloud { properties["scope"] = Self.cloudToolScopeSchema }
            var argumentSchema = NativeToolSchema.object(properties: properties)
            argumentSchema["description"] = operationNotes.joined(separator: "\n")
            var envelopeProperties: [String: Any] = [
                "operationID": NativeToolSchema.string(description: "Exact native operation.",
                    enumValues: descriptors.map(\.operationID)),
                "parameters": argumentSchema
            ]
            if kind == .vision {
                envelopeProperties["imageAttachment"] = NativeToolSchema.string(
                    description: "An existing image attachment handle authorized for this chat. Alternative to parameters.imageBase64; supply exactly one for image operations.")
                envelopeProperties["comparisonImageAttachment"] = NativeToolSchema.string(
                    description: "A second authorized image attachment for vision.compare_images. Alternative to parameters.comparisonImageBase64.")
                envelopeProperties["inputAttachments"] = NativeToolSchema.stringArray(
                    description: "Ordered authorized image handles only for vision.track_object, as an alternative to parameters.inputsBase64. Preserve every frame and its order. Single-image and comparison handles cannot be combined with tracking.")
            }
            if kind == .mediaIntelligence {
                envelopeProperties["videoAttachment"] = NativeToolSchema.string(
                    description: "An existing authorized video attachment handle. Alternative to parameters.videoBase64. sourceIdentifier is only a correlation ID.")
            }
            if kind == .imageEditing {
                envelopeProperties["imageAttachment"] = NativeToolSchema.string(
                    description: "An existing authorized image handle. Alternative to parameters.imageBase64 for metadata/render.")
                envelopeProperties["overlayImageAttachments"] = NativeToolSchema.stringArray(
                    description: "Ordered authorized overlay handles. Every index must be used by a composite edit; cannot replace the primary image.")
            }
            if kind == .pdf {
                envelopeProperties["inputAttachments"] = NativeToolSchema.stringArray(
                    description: "Ordered existing attachment handles from this chat. Exactly one PDF except merge or create_from_images. Alternative to parameters.inputsBase64.")
            }
            if kind == .photos {
                envelopeProperties["inputAttachments"] = NativeToolSchema.stringArray(
                    description: "Ordered authorized chat attachment handles for photos.create_asset. Each handle matches the resource descriptor at the same index. Alternative to parameters.inputsBase64; invalid contracts are rejected before reading any attachment.")
            }
            if kind == .tabular {
                envelopeProperties["inputAttachments"] = NativeToolSchema.stringArray(
                    description: "Ordered authorized CSV attachment handles. Supply exactly the external sides: input first, then right for join. Inline table/csvBase64 sides consume no handle. An external side is an object with optional csvOptions. No destination or filesystem paths are accepted.")
            }
            if kind == .cloud {
                envelopeProperties["inputAttachments"] = NativeToolSchema.stringArray(
                    description: "Exact unique authorized attachment handles referenced by mutation.assets. The original host binds them in sorted handle order; no filesystem path is accepted.")
            }
            if kind == .media {
                envelopeProperties["inputAttachments"] = NativeToolSchema.stringArray(
                    description: "Ordered authorized audio/video attachment handles. Exactly one asset except compose. Alternative to parameters.inputBase64. Original files remain unchanged; output destinations are assigned by the original host.")
            }
            if kind == .speech || kind == .soundAnalysis || kind == .shazam || kind == .musicUnderstanding {
                envelopeProperties["audioAttachment"] = NativeToolSchema.string(
                    description: "An existing audio attachment handle authorized by the original caller. Alternative to parameters.audioBase64; only for native operations that accept an audio file.")
            }
            var completeSchema = NativeToolSchema.object(properties: envelopeProperties, required: ["operationID"])
            if !definitions.isEmpty { completeSchema["$defs"] = definitions }
            parameters = completeSchema
        }
        return NativeToolSchema.function(name: name, description: toolDescription, parameters: parameters)
    }

    func execute(argumentsJSON: String, context: NativeToolExecutionContext) async -> NativeToolResult {
        var nativeResponse: String?
        var visionRequest: HanlinVisionOperationRequest?
        var isVisionTracking = false
        var isMediaAudioConversion = false
        var isMediaVideoCodec = false
        var isAccessorySetup = false
        var isRoomPlan = false
        var systemOperationID: String?
        var visionSourceFile: NativeUIFileReference?
        var translationRequest: HanlinTranslationRequest?
        do {
            if kind == .bluetooth {
                // The one original Tool admits two native request families.
                // Bound the shared envelope before Data/JSON allocation; each
                // selected family retains its stricter native request policy.
                let maximum = max(HanlinAppleBluetoothBudget.standard.maximumWireBytes,
                    HanlinAppleAccessorySetupBudget.standard.maximumWireBytes) + 4_096
                guard argumentsJSON.utf8.count <= maximum else {
                    throw HanlinHostServiceError.invalidRequest("The Bluetooth tool request exceeds its combined native wire limit.")
                }
            }
            if kind == .nfc, argumentsJSON.utf8.count > HanlinAppleNFCBudget.standard.maximumWireBytes + 4_096 {
                throw HanlinHostServiceError.invalidRequest("The NFC request exceeds its original wire limit.")
            }
            if kind == .messageCompose, argumentsJSON.utf8.count > HanlinAppleMessageComposeRequest.maximumWireBytes + 4_096 {
                throw HanlinHostServiceError.invalidRequest("The composition request exceeds its original wire limit.")
            }
            if kind == .speechSynthesis, argumentsJSON.utf8.count > 262_144 + 4_096 {
                throw HanlinHostServiceError.invalidRequest("The speech synthesis request exceeds its original Host wire limit.")
            }
            if kind == .dataDetection, argumentsJSON.utf8.count > HanlinDataDetectionRequest.maximumRequestBytes + 4_096 {
                throw HanlinHostServiceError.invalidRequest("The data detection request exceeds its original Host wire limit.")
            }
            if kind == .visionKit {
                let maximum = max(HanlinAppleVisionKitBudget.standard.maximumRequestBytes,
                    HanlinAppleRoomPlanBudget.standard.maximumWireBytes) + 4_096
                guard argumentsJSON.utf8.count <= maximum else {
                    throw HanlinHostServiceError.invalidRequest("The scanner request exceeds its combined native wire limit.")
                }
            }
            if kind == .imageEditing {
                // The fixed tool family is known before its envelope is parsed.
                // Reuse the original trusted input policy for the whole envelope.
                try HanlinAppleImageInputBudget.standard.validateWireByteCount(argumentsJSON.utf8.count)
            }
            if kind == .vision {
                // This original tool also admits Tracking; preserve both native
                // family ceilings before selecting their stricter request decoder.
                try HanlinAppleVisionInputBudget.standard.validateToolEnvelopeWireByteCount(argumentsJSON.utf8.count)
            }
            if kind == .pdf {
                // Admit the known PDF envelope with the original trusted policy
                // before the Tool allocates Data or parses caller JSON.
                try HanlinApplePDFInputBudget.standard.validateWireByteCount(argumentsJSON.utf8.count)
            }
            if kind == .contacts {
                // Bound the known Contacts envelope before allocating its JSON data.
                try HanlinAppleContactsInputBudget.standard.validateWireByteCount(argumentsJSON.utf8.count)
            }
            if kind == .motion {
                // The fixed Tool family supplies the original native wire policy.
                try HanlinAppleMotionInputBudget.standard.validateWireByteCount(argumentsJSON.utf8.count)
            }
            if kind == .weather {
                // Reuse the trusted native policy before parsing this fixed family.
                try HanlinAppleWeatherInputBudget.standard.validateWireByteCount(argumentsJSON.utf8.count)
            }
            if kind == .naturalLanguage {
                // Bound the known family before allocating or parsing its envelope.
                try HanlinAppleNaturalLanguageInputBudget.standard.validateWireByteCount(argumentsJSON.utf8.count)
            }
            if kind == .media || kind == .mediaIntelligence || kind == .shazam || kind == .photos {
                // The fixed tool family is known before attachment keys are parsed.
                // Media/video/Photos requests later apply the stricter external-only limit.
                // Shazam can retain an inline custom catalog with external audio.
                try HanlinAppleMediaInputBudget.standard.validateWireByteCount(
                    argumentsJSON.utf8.count, externalInputs: false)
            }
            if kind == .speech {
                // This envelope admits both original file and PCM operations.
                // Keep each selected decoder's tighter policy after routing.
                let maximum = max(try HanlinSpeechOperationRequest.defaultFileInputBudget.maximumRequestByteCount(),
                    HanlinAppleSpeechStreamLimits.standard.maximumWireBytes)
                guard argumentsJSON.utf8.count <= maximum else {
                    throw HanlinHostServiceError.invalidRequest("The Speech request exceeds its original input wire limit.")
                }
            }
            let response: String
            if kind == .catalog {
                response = try await AgentHostServicesAdapter.appleCapabilities(queryJSON: argumentsJSON)
            } else if kind == .system {
                let invocation = try Self.systemToolInvocation(argumentsJSON)
                systemOperationID = invocation.operationID
                response = try await AgentHostServicesAdapter.invokeApple(operationID: invocation.operationID,
                    parametersJSON: invocation.parametersJSON)
            } else {
                var allowedKeys: Set<String> = ["operationID", "parameters"]
                if kind == .vision { allowedKeys.formUnion(["imageAttachment", "comparisonImageAttachment", "inputAttachments"]) }
                if kind == .pdf || kind == .photos || kind == .media || kind == .cloud || kind == .tabular { allowedKeys.insert("inputAttachments") }
                if kind == .speech || kind == .soundAnalysis || kind == .shazam || kind == .musicUnderstanding { allowedKeys.insert("audioAttachment") }
                if kind == .imageEditing { allowedKeys.formUnion(["imageAttachment", "overlayImageAttachments"]) }
                if kind == .mediaIntelligence { allowedKeys.insert("videoAttachment") }
                guard case let .object(arguments) = try HanlinJSONValue.decodeCanonicalJSON(Data(argumentsJSON.utf8), limits: .unbounded),
                      Set(arguments.keys).isSubset(of: allowedKeys),
                      case let .string(operationID)? = arguments["operationID"],
                      descriptors.contains(where: { $0.operationID == operationID }),
                      case var .object(parameters) = arguments["parameters"] ?? .object([:]) else {
                    throw HanlinHostServiceError.invalidRequest("Select a supported operationID and provide a parameters object.")
                }
                isRoomPlan = kind == .visionKit && operationID.hasPrefix("roomplan.")
                if kind == .visionKit && !isRoomPlan,
                   argumentsJSON.utf8.count > HanlinAppleVisionKitBudget.standard.maximumRequestBytes + 4_096 {
                    throw HanlinHostServiceError.invalidRequest("The scanner request exceeds its original Host wire limit.")
                }
                isVisionTracking = kind == .vision && operationID == "vision.track_object"
                try applyComposer(context.composerConfiguration, operationID: operationID, parameters: &parameters)
                if kind == .visionKit {
                    if isRoomPlan {
                        let request = try Self.roomPlanRequest(operationID: operationID, parameters: parameters)
                        if request.operation == .captureRoom {
                            try Task.checkCancellation()
                            return try Self.roomPlanSessionRequired(request)
                        }
                    } else {
                        let request = try Self.visionKitRequest(operationID: operationID, parameters: parameters)
                        if request.operation != .capabilities {
                            try Task.checkCancellation()
                            return try Self.visionKitSessionRequired(request)
                        }
                    }
                }
                if kind == .bluetooth {
                    isAccessorySetup = operationID.hasPrefix("accessory_setup.")
                    if !isAccessorySetup,
                       argumentsJSON.utf8.count > HanlinAppleBluetoothBudget.standard.maximumWireBytes + 4_096 {
                        throw HanlinHostServiceError.invalidRequest("The Bluetooth request exceeds its original wire limit.")
                    }
                    if isAccessorySetup {
                        let request = try Self.accessorySetupRequest(operationID: operationID, parameters: parameters)
                        if request.operation != .capabilities {
                            try Task.checkCancellation()
                            return try Self.accessorySetupSessionRequired(request)
                        }
                    } else {
                        let request = try Self.bluetoothRequest(operationID: operationID, parameters: parameters)
                        if request.operation != .capabilities {
                            try Task.checkCancellation()
                            return try Self.bluetoothSessionRequired(request)
                        }
                    }
                }
                if kind == .nfc {
                    let request = try Self.nfcRequest(operationID: operationID, parameters: parameters)
                    if request.operation != .capabilities {
                        try Task.checkCancellation()
                        return try Self.nfcSessionRequired(request)
                    }
                }
                if kind == .messageCompose {
                    let request = try Self.messageComposeRequest(operationID: operationID, parameters: parameters)
                    if request.operation != .capabilities {
                        try Task.checkCancellation()
                        return try Self.messageComposeSessionRequired(request)
                    }
                }
                if kind == .screenCapture {
                    let request = try Self.screenCaptureRequest(operationID: operationID, parameters: parameters)
                    if request.operation == .requestSelection {
                        try Task.checkCancellation()
                        return try Self.screenCaptureSessionRequired(request)
                    }
                }
                if kind == .music, operationID == "music.request_authorization" {
                    return try Self.musicAuthorizationSessionRequired(operationID: operationID, parameters: parameters)
                }
                if kind == .speechSynthesis {
                    try Self.validateSpeechSynthesisInputs(operationID: operationID, parameters: parameters, inputCount: 0)
                }
                if kind == .dataDetection {
                    try Self.validateDataDetectionInputs(operationID: operationID, parameters: parameters, inputCount: 0)
                }
                var attachmentHandles: [String] = []
                if kind == .tabular {
                    attachmentHandles = try HanlinAppleDiscoveryInputs.validateTabularInputs(operationID: operationID,
                        parameters: parameters, attachments: arguments["inputAttachments"])
                }
                if kind == .cloud {
                    attachmentHandles = try Self.validateCloudInputs(operationID: operationID,
                        parameters: parameters, attachments: arguments["inputAttachments"])
                }
                if kind == .media {
                    isMediaVideoCodec = HanlinAppleMediaVideoCodecHostRequest.operation(for: operationID) != nil
                    isMediaAudioConversion = HanlinAppleMediaAudioConversionHostRequest.operation(for: operationID) != nil
                    if isMediaVideoCodec {
                        attachmentHandles = try Self.validateMediaVideoCodecInputs(operationID: operationID,
                            parameters: parameters, attachments: arguments["inputAttachments"])
                    } else if isMediaAudioConversion {
                        attachmentHandles = try Self.validateMediaAudioConversionInputs(operationID: operationID,
                            parameters: parameters, attachments: arguments["inputAttachments"])
                    } else {
                        attachmentHandles = try Self.validateMediaInputs(operationID: operationID,
                            parameters: parameters, attachments: arguments["inputAttachments"])
                    }
                }
                if kind == .shazam || kind == .musicUnderstanding {
                    attachmentHandles = try Self.validateAppleAudioAnalysisInputs(operationID: operationID,
                        parameters: parameters, attachment: arguments["audioAttachment"])
                }
                if kind == .mediaIntelligence {
                    attachmentHandles = try Self.validateAppleVideoAnalysisInputs(operationID: operationID,
                        parameters: parameters, attachment: arguments["videoAttachment"])
                }
                if kind == .imageEditing {
                    attachmentHandles = try Self.validateImageEditingInputs(operationID: operationID,
                        parameters: parameters, primary: arguments["imageAttachment"], overlays: arguments["overlayImageAttachments"])
                }
                if kind == .speech {
                    // The original outer Tool envelope has already selected an
                    // admitted method. Reject PCM file inputs before resolving
                    // any attachment and reuse the bounded native Host decoder.
                    _ = try HanlinAppleSpeechHostRequest.decode(operationID: operationID,
                        parametersJSON: String(decoding: try HanlinJSONValue.object(parameters)
                            .canonicalJSONData(limits: .unbounded), as: UTF8.self),
                        inputCount: arguments["audioAttachment"] == nil ? 0 : 1)
                    if let value = arguments["audioAttachment"] {
                        guard case let .string(handle) = value, !handle.isEmpty, parameters["audioBase64"] == nil else {
                            throw HanlinHostServiceError.invalidRequest("Use exactly one authorized audio attachment or base64 audio.")
                        }
                        try Task.checkCancellation()
                        attachmentHandles.append(handle)
                    }
                }
                if kind == .soundAnalysis {
                    var validation = parameters
                    let operation = String(operationID.dropFirst("sound_analysis.".count))
                    if let supplied = validation["operation"], supplied != .string(operation) {
                        throw HanlinHostServiceError.invalidRequest("SoundAnalysis operationID and operation parameter disagree.")
                    }
                    validation["operation"] = .string(operation)
                    _ = try HanlinSoundAnalysisRequest.decode(
                        String(decoding: try HanlinJSONValue.object(validation).canonicalJSONData(limits: .unbounded), as: UTF8.self),
                        externalAudioProvided: arguments["audioAttachment"] != nil)
                    if let value = arguments["audioAttachment"] {
                        guard case let .string(handle) = value, !handle.isEmpty, parameters["audioBase64"] == nil else {
                            throw HanlinHostServiceError.invalidRequest("Use exactly one authorized audio attachment or base64 audio.")
                        }
                        try Task.checkCancellation()
                        attachmentHandles.append(handle)
                    }
                }
                if kind == .vision {
                    if isVisionTracking {
                        attachmentHandles = try Self.validateVisionTrackingInputs(operationID: operationID,
                            parameters: parameters, attachments: arguments["inputAttachments"],
                            singleImage: arguments["imageAttachment"], comparisonImage: arguments["comparisonImageAttachment"])
                    } else {
                        guard arguments["inputAttachments"] == nil else {
                            throw HanlinHostServiceError.invalidRequest("Ordered frame attachments are only accepted by vision.track_object.")
                        }
                        // Validate the native contract before any authorized file is read.
                        // Discovery and wrong-operation fields never consume attachment bytes.
                        var validation = parameters
                        let operation = String(operationID.dropFirst("vision.".count))
                        if let supplied = validation["operation"], supplied != .string(operation) {
                            throw HanlinHostServiceError.invalidRequest("Vision operationID and operation parameter disagree.")
                        }
                        validation["operation"] = .string(operation)
                        _ = try HanlinVisionOperationRequest.decode(
                            String(decoding: try HanlinJSONValue.object(validation).canonicalJSONData(limits: .unbounded), as: UTF8.self),
                            externalImageProvided: arguments["imageAttachment"] != nil,
                            externalComparisonProvided: arguments["comparisonImageAttachment"] != nil)
                        for (handleKey, dataKey) in [("imageAttachment", "imageBase64"),
                                                      ("comparisonImageAttachment", "comparisonImageBase64")] {
                            if let value = arguments[handleKey] {
                                guard case let .string(handle) = value, !handle.isEmpty, parameters[dataKey] == nil else {
                                    throw HanlinHostServiceError.invalidRequest("Use exactly one authorized image attachment or base64 image per input.")
                                }
                                try Task.checkCancellation()
                                attachmentHandles.append(handle)
                            }
                        }
                    }
                }
                if kind == .pdf || kind == .photos {
                    var handles: [String] = []
                    if let input = arguments["inputAttachments"] {
                        guard case let .array(values) = input, !values.isEmpty else {
                            throw HanlinHostServiceError.invalidRequest("Choose one or more existing attachments for this operation.")
                        }
                        handles = try values.map { value in
                            guard case let .string(handle) = value, !handle.isEmpty else {
                                throw HanlinHostServiceError.invalidRequest("Attachment handles must be nonempty strings.")
                            }
                            return handle
                        }
                    }
                    var validation = parameters
                    let prefix = kind == .pdf ? "pdf." : "photos."
                    let operation = String(operationID.dropFirst(prefix.count))
                    if let supplied = validation["operation"], supplied != .string(operation) {
                        throw HanlinHostServiceError.invalidRequest("Apple operationID and operation parameter disagree.")
                    }
                    validation["operation"] = .string(operation)
                    let validationJSON = String(decoding: try HanlinJSONValue.object(validation).canonicalJSONData(limits: .unbounded), as: UTF8.self)
                    if kind == .pdf {
                        _ = try HanlinPDFOperationRequest.decode(validationJSON, externalInputCount: handles.count)
                    } else {
                        _ = try HanlinPhotosOperationRequest.decode(validationJSON, externalInputCount: handles.count)
                    }
                    attachmentHandles.append(contentsOf: handles)
                }
                let parametersJSON = String(decoding: try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded), as: UTF8.self)
                if kind == .vision && !isVisionTracking {
                    var effective = parameters
                    effective["operation"] = .string(String(operationID.dropFirst("vision.".count)))
                    visionRequest = try HanlinVisionOperationRequest.decode(String(decoding:
                        try HanlinJSONValue.object(effective).canonicalJSONData(limits: .unbounded), as: UTF8.self),
                        externalImageProvided: arguments["imageAttachment"] != nil,
                        externalComparisonProvided: arguments["comparisonImageAttachment"] != nil)
                }
                if kind == .translation {
                    var effective = parameters
                    let operation = String(operationID.dropFirst("translation.".count))
                    if let supplied = effective["operation"], supplied != .string(operation) {
                        throw HanlinHostServiceError.invalidRequest("Translation operationID and operation parameter disagree.")
                    }
                    effective["operation"] = .string(operation)
                    let request = try HanlinTranslationRequest.decode(String(decoding:
                        try HanlinJSONValue.object(effective).canonicalJSONData(limits: .unbounded), as: UTF8.self))
                    translationRequest = request
                    if request.operation.usesSession && request.effectiveMode == .interactive {
                        return try translationSessionRequired(request)
                    }
                }
                let sink = context.progressHandler
                let selectedKind = kind
                let selectedVisionTracking = isVisionTracking
                let selectedMediaAudioConversion = isMediaAudioConversion
                let selectedMediaVideoCodec = isMediaVideoCodec
                let attachments = try await Self.resolveInputs(attachmentHandles, context: context,
                    trackingBudget: selectedVisionTracking ? .standard : nil)
                let hasVisionImage = arguments["imageAttachment"] != nil
                let hasVisionComparison = arguments["comparisonImageAttachment"] != nil
                let hostContext = HanlinHostCallContext.forAgent()
                let leased = try await Self.withAttachmentLeases(attachments) { resources in
                    let inputs = selectedKind == .vision && !selectedVisionTracking
                        ? (hasVisionImage ? Array(resources.prefix(1)) : []) : resources
                    let comparison = selectedKind == .vision && !selectedVisionTracking && hasVisionComparison ? resources.last : nil
                    let result = try await AgentHostServicesAdapter.invokeApple(
                        operationID: operationID, parametersJSON: parametersJSON, context: hostContext,
                        inputs: inputs, comparisonInput: comparison, progress: { encoded in
                            if !selectedVisionTracking && !selectedMediaAudioConversion, sink == nil { return }
                            do { try await Self.requireCurrentAttachments(attachments) }
                            catch {
                                if selectedVisionTracking || selectedMediaAudioConversion {
                                    // The awaited receiver runs in the original native
                                    // task. Stop further reads and uncommitted output.
                                    withUnsafeCurrentTask { $0?.cancel() }
                                }
                                return
                            }
                            guard let sink else { return }
                            await Self.deliverNativeProgress(encoded, kind: selectedKind,
                                mediaAudioConversion: selectedMediaAudioConversion, sink: sink)
                        })
                    var output = LeasedNativeOutput(response: result)
                    if selectedKind == .vision, hasVisionImage,
                       let decoded = try? JSONDecoder().decode(HanlinVisionOperationResult.self, from: Data(result.utf8)),
                       decoded.image != nil {
                        do {
                            output.visionSourceFile = try await Self.retainVisionSource(
                                inputs[0], attachment: attachments[0], context: hostContext)
                        } catch {
                            output.presentationFailure = AgentDiagnosticsRedactor.sanitize(error.localizedDescription)
                        }
                    }
                    return output
                }
                if !leased.authorityValidAfterAccess {
                    // A real PhotoKit commit is an effect receipt, never a reason to
                    // replay the mutation. Read/derived bytes are not delivered after
                    // the original attachment authority has been revoked.
                    if selectedKind == .photos,
                       let result = try? JSONDecoder().decode(HanlinPhotosOperationResult.self,
                            from: Data(leased.value.response.utf8)), result.receipt?.committed == true {
                        nativeResponse = leased.value.response
                    }
                    if selectedKind == .media, !selectedMediaVideoCodec,
                       (selectedMediaAudioConversion ? Self.hasCommittedMediaAudioConversionFile(leased.value.response)
                        : Self.hasCommittedMediaFile(leased.value.response)) {
                        // Preserve a real file-publication receipt on late cancellation
                        // or revocation. Inline/read bytes still require a live lease.
                        nativeResponse = leased.value.response
                    }
                    if selectedKind == .cloud {
                        nativeResponse = Self.cloudWriteReceiptAfterRevocation(leased.value.response)
                    }
                    if selectedKind == .speechSynthesis, Self.hasCommittedSpeechSynthesisFile(leased.value.response) {
                        nativeResponse = leased.value.response
                    }
                    throw HanlinHostServiceError.capabilityNotGranted("The original attachment scope ended during native processing.")
                }
                response = leased.value.response
                visionSourceFile = leased.value.visionSourceFile
                if let failure = leased.value.presentationFailure {
                    nativeResponse = response
                    throw HanlinHostServiceError.invalidRequest(failure)
                }
            }
            // Keep the actual native acknowledgment even if presentation or file
            // retention subsequently fails. Never turn that ambiguity into a replay.
            nativeResponse = response
            let blocks: [NativeUIBlock]
            if kind == .system, systemOperationID == "system.network_information" {
                blocks = try Self.networkInformationResultBlocks(json: response)
            } else if kind == .system, let systemOperationID, Self.hapticsOperationIDs.contains(systemOperationID) {
                blocks = try Self.hapticsResultBlocks(operationID: systemOperationID, json: response)
            } else if kind == .bluetooth && isAccessorySetup {
                blocks = try Self.accessorySetupResultBlocks(json: response)
            } else if kind == .visionKit && isRoomPlan {
                blocks = try Self.roomPlanResultBlocks(json: response)
            } else {
                blocks = try await resultBlocks(json: response, context: context, visionTracking: isVisionTracking,
                    visionRequest: visionRequest, visionSourceFile: visionSourceFile,
                    translationRequest: translationRequest, mediaAudioConversion: isMediaAudioConversion,
                    mediaVideoCodec: isMediaVideoCodec)
            }
            let partial = (kind == .translation &&
                (try? JSONDecoder().decode(HanlinTranslationResult.self, from: Data(response.utf8)))?.completionStatus == "partial") ||
                (kind == .soundAnalysis &&
                (try? JSONDecoder().decode(HanlinSoundAnalysisResult.self, from: Data(response.utf8)))?.completionStatus == "partial") ||
                (kind == .media && !isMediaVideoCodec &&
                 (isMediaAudioConversion
                  ? blocks.contains(where: { $0.type == .error })
                  : (try? JSONDecoder().decode(HanlinMediaResult.self, from: Data(response.utf8)))?.completionStatus != "completed")) ||
                (kind == .system && systemOperationID == "system.play_haptic_pattern" && Self.hapticsResultIsIncomplete(response)) ||
                (kind == .motion && Self.motionResultIsIncomplete(response)) ||
                (kind == .health && Self.healthResultIsIncomplete(response)) ||
                (kind == .cloud && Self.cloudResultIsIncomplete(response)) ||
                (kind == .screenCapture && Self.screenCaptureResultIsIncomplete(response)) ||
                (kind == .speechSynthesis && Self.speechSynthesisResultIsIncomplete(response))
            return NativeToolResult(
                modelText: response, userText: blocks.first?.body ?? title, uiBlocks: blocks,
                outcome: partial ? .failed : .succeeded,
                diagnostics: NativeToolExecutionDiagnostics(
                    backendRoute: "host-services/system-broker", source: "native",
                    failureCategory: partial ? "native-partial-result" : nil,
                    capabilityDecision: "allowed", availabilityDecision: partial ? "native-partial-response" : "native-response",
                    modelResultByteCount: response.utf8.count,
                    uiBlockTypes: blocks.map { $0.type.rawValue }, callerIdentity: "agent"),
                isStoreEligible: true, fullResultMIMEType: "application/json")
        } catch {
            var result = RuntimeToolSupport.failure(error, title: title)
            result.diagnostics.backendRoute = "host-services/system-broker"
            if let nativeResponse {
                let actual = (try? HanlinJSONValue.decodeCanonicalJSON(
                    Data(nativeResponse.utf8), limits: .unbounded)) ?? .string(nativeResponse)
                let envelope = HanlinJSONValue.object([
                    "nativeOperationResult": actual,
                    "presentationFailure": .string(AgentDiagnosticsRedactor.sanitize(error.localizedDescription)),
                    "automaticRetryAllowed": .bool(false)
                ])
                result.modelText = (try? envelope.canonicalJSONData(limits: .unbounded))
                    .map { String(decoding: $0, as: UTF8.self) } ?? nativeResponse
                result.userText = RuntimeL10n.string("The native operation finished, but its result could not be displayed or saved. Its original response is included. Do not repeat the operation automatically.")
                result.uiBlocks = [.init(type: .error, title: title, body: result.userText,
                    actions: [.init(type: .copyText, title: RuntimeL10n.string("Copy response"),
                        systemImage: "doc.on.doc", text: nativeResponse)], allowsExpansion: true)]
                result.fullResultPayload = nativeResponse
                result.fullResultMIMEType = "application/json"
                result.isStoreEligible = true
                result.diagnostics.failureCategory = "native-result-presentation"
                result.diagnostics.availabilityDecision = "native-response-received"
                result.diagnostics.modelResultByteCount = result.modelText.utf8.count
                result.diagnostics.userResultByteCount = result.userText?.utf8.count ?? 0
                result.diagnostics.uiBlockTypes = result.uiBlocks.map { $0.type.rawValue }
            }
            return result
        }
    }

    private enum ResolvedInput: Sendable {
        case file(AuthorizedAttachmentRegistry.FileAccess)
        /// Compatibility for original callers that still supply authorized bytes.
        case bytes(Data)
    }

    private struct LeasedNativeOutput: Sendable {
        let response: String
        var visionSourceFile: NativeUIFileReference?
        var presentationFailure: String?
    }

    private struct LeasedValue<Value: Sendable>: Sendable {
        let value: Value
        let authorityValidAfterAccess: Bool
    }

    private static func resolveInputs(_ handles: [String], context: NativeToolExecutionContext,
                                      trackingBudget: HanlinAppleVisionTrackingBudget? = nil) async throws -> [ResolvedInput] {
        var inputs: [ResolvedInput] = []
        var admittedTrackingBytes = 0
        for handle in handles {
            try Task.checkCancellation()
            if let file = try await context.resolveAttachmentFile(handle: handle) {
                if let trackingBudget {
                    try HanlinAppleVisionTrackingHostRequest.admitResourceBytes(file.metadata.byteCount,
                        totalBytes: &admittedTrackingBytes, budget: trackingBudget)
                }
                inputs.append(.file(file))
            } else {
                let bytes = try await context.resolveAttachment(handle: handle)
                if let trackingBudget {
                    try HanlinAppleVisionTrackingHostRequest.admitResourceBytes(bytes.count,
                        totalBytes: &admittedTrackingBytes, budget: trackingBudget)
                }
                inputs.append(.bytes(bytes))
            }
        }
        return inputs
    }

    private static func requireCurrentAttachments(_ attachments: [ResolvedInput]) async throws {
        try Task.checkCancellation()
        for case let .file(file) in attachments { try await file.requireCurrentAuthority() }
    }

    /// Every descriptor stays leased until the one native service returns. Resource
    /// URLs exist only in typed Swift arguments; no path becomes model authority.
    private static func withAttachmentLeases<Value: Sendable>(
        _ attachments: [ResolvedInput], index: Int = 0,
        inputs: [HanlinAppleResourceInput] = [],
        body: @escaping @MainActor @Sendable ([HanlinAppleResourceInput]) async throws -> Value
    ) async throws -> LeasedValue<Value> {
        guard index < attachments.count else {
            return .init(value: try await body(inputs), authorityValidAfterAccess: true)
        }
        switch attachments[index] {
        case .bytes(let data):
            var next = inputs; next.append(.data(data))
            return try await withAttachmentLeases(attachments, index: index + 1, inputs: next, body: body)
        case .file(let file):
            let leased = try await file.withAuthorizedFile { url, _, _ in
                var next = inputs; next.append(.fileURL(url))
                return try await withAttachmentLeases(attachments, index: index + 1, inputs: next, body: body)
            }
            return .init(value: leased.value.value,
                authorityValidAfterAccess: leased.authorityValidAfterAccess && leased.value.authorityValidAfterAccess)
        }
    }

    /// Preserve the actual image for overlay rendering using the original streamed
    /// file writer. A large attachment is never base64-expanded for presentation.
    private static func retainVisionSource(_ resource: HanlinAppleResourceInput,
        attachment: ResolvedInput, context: HanlinHostCallContext) async throws -> NativeUIFileReference {
        let source: CGImageSource?
        switch resource {
        case .data(let data): source = CGImageSourceCreateWithData(data as CFData, nil)
        case .fileURL(let url): source = CGImageSourceCreateWithURL(url as CFURL, nil)
        }
        guard let source, let typeID = CGImageSourceGetType(source) else {
            throw HanlinHostServiceError.invalidRequest("The native image source cannot be retained.")
        }
        let type = UTType(typeID as String)
        let fileName = "vision-source." + (type?.preferredFilenameExtension ?? "image")
        let virtualPath = "AppleOutputs/" + UUID().uuidString.lowercased() + "/" + fileName
        let chunks: AsyncThrowingStream<Data, Error>
        let count: Int
        switch attachment {
        case .file(let file):
            chunks = try await file.readStream(); count = file.metadata.byteCount
        case .bytes(let data):
            chunks = AsyncThrowingStream { continuation in
                continuation.yield(data); continuation.finish()
            }
            count = data.count
        }
        let receipt = try await HanlinFileService.writeStream(chunks, virtualPath: virtualPath,
            area: .documents, context: context, expectedByteCount: count, validateAuthority: {
                if case let .file(file) = attachment { try await file.requireCurrentAuthority() }
            })
        return .init(virtualPath: virtualPath, area: .documents, scope: .agent,
            fileName: fileName, mimeType: type?.preferredMIMEType ?? "application/octet-stream",
            byteCount: receipt.byteCount, sha256: receipt.sha256, agentWorkspace: context.agentWorkspace)
    }

    private var composer: HanlinComposerConfiguration? {
        switch kind {
        case .media:
            nil // Native media request options are already available in the tool schema.
        case .motion:
            nil // Motion request options are available in the tool schema; dedicated composer UI has its own owner.
        case .health:
            nil // Functional query options are in the shared schema; dedicated Health UI has its own owner.
        case .soundAnalysis:
            .init(panels: [.init(id: "sound-analysis-options", title: RuntimeL10n.string("Sound analysis settings"), fields: [
                .init(key: "windowDurationSeconds", title: RuntimeL10n.string("Analysis window in seconds"), kind: .number, minimum: 0),
                .init(key: "overlapFactor", title: RuntimeL10n.string("Window overlap"), kind: .number, minimum: 0, maximum: 1),
                .init(key: "minimumConfidence", title: RuntimeL10n.string("Minimum confidence"), kind: .number, minimum: 0, maximum: 1),
                .init(key: "maximumClassificationsPerWindow", title: RuntimeL10n.string("Classifications per window"), kind: .number, minimum: 0),
                .init(key: "includeWindows", title: RuntimeL10n.string("Keep analyzed windows in the result"), kind: .toggle)
            ])])
        case .speech: Self.speechComposer
        case .translation:
            .init(panels: [.init(id: "translation-options", title: RuntimeL10n.string("Translation settings"), fields: [
                .init(key: "sourceLanguage", title: RuntimeL10n.string("Source language code"), kind: .text),
                .init(key: "targetLanguage", title: RuntimeL10n.string("Target language code"), kind: .text),
                .init(key: "mode", title: RuntimeL10n.string("Translation session"), kind: .choice,
                    defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.string("From your message")),
                        .init(id: "installed", title: RuntimeL10n.string("Installed language models")),
                        .init(id: "interactive", title: RuntimeL10n.string("Native interactive session"))
                    ]),
                .init(key: "preferredStrategy", title: RuntimeL10n.string("Preferred translation strategy"), kind: .choice,
                    defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.string("From your message")),
                        .init(id: "lowLatency", title: RuntimeL10n.string("Low latency")),
                        .init(id: "highFidelity", title: RuntimeL10n.string("High fidelity"))
                    ])
            ])])
        case .notifications:
            .init(panels: [.init(id: "notification-settings", title: RuntimeL10n.string("Notification settings"), fields: [
                .init(key: "delivery", title: RuntimeL10n.string("Delivery"), kind: .choice, defaultValue: .string("model"), options: [
                    .init(id: "model", title: RuntimeL10n.string("From your message")),
                    .init(id: "immediate", title: RuntimeL10n.string("Immediately")),
                    .init(id: "after", title: RuntimeL10n.string("After a duration")),
                    .init(id: "onDate", title: RuntimeL10n.string("At a date and time"))
                ]),
                .init(key: "delaySeconds", title: RuntimeL10n.string("Delay"), kind: .duration, minimum: 0.001),
                .init(key: "deliveryDate", title: RuntimeL10n.string("Delivery date"), kind: .dateTime),
                .init(key: "silent", title: RuntimeL10n.string("Silent notification"), kind: .toggle)
            ])])
        case .contacts:
            .init(panels: [.init(id: "contact-search", title: RuntimeL10n.string("Contact search"), fields: [
                .init(key: "query", title: RuntimeL10n.string("Search contacts"), kind: .text),
                .init(key: "includeImage", title: RuntimeL10n.string("Include contact photos"), kind: .toggle)
            ])])
        case .maps:
            .init(panels: [.init(id: "map-options", title: RuntimeL10n.string("Map options"), fields: [
                .init(key: "searchArea", title: RuntimeL10n.string("Nearby search area"), kind: .location),
                .init(key: "routeSource", title: RuntimeL10n.string("Route start"), kind: .location),
                .init(key: "routeDestination", title: RuntimeL10n.string("Route destination"), kind: .location),
                .init(key: "transport", title: RuntimeL10n.string("Transport"), kind: .choice, options: [
                    .init(id: "automobile", title: RuntimeL10n.string("Driving")),
                    .init(id: "walking", title: RuntimeL10n.string("Walking")),
                    .init(id: "cycling", title: RuntimeL10n.string("Cycling")),
                    .init(id: "transit", title: RuntimeL10n.string("Public transport"))
                ])
            ])])
        case .location:
            .init(panels: [.init(id: "location-options", title: RuntimeL10n.string("Location options"), fields: [
                .init(key: "maximumAgeSeconds", title: RuntimeL10n.string("Maximum location age"), kind: .duration, minimum: 0),
                .init(key: "maximumHorizontalAccuracyMeters", title: RuntimeL10n.string("Required accuracy in meters"), kind: .number, minimum: 0)
            ])])
        case .weather:
            .init(panels: [.init(id: "weather-options", title: RuntimeL10n.string("Weather options"), fields: [
                .init(key: "coordinate", title: RuntimeL10n.string("Forecast location"), kind: .location),
                .init(key: "units", title: RuntimeL10n.string("Units"), kind: .choice, options: [
                    .init(id: "metric", title: RuntimeL10n.string("Metric")),
                    .init(id: "imperial", title: RuntimeL10n.string("Imperial"))
                ])
            ])])
        case .alarms:
            .init(panels: [.init(id: "alarm-options", title: RuntimeL10n.string("Alarm settings"), fields: [
                .init(key: "scheduleMode", title: RuntimeL10n.string("Schedule"), kind: .choice,
                    defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.string("From your message")),
                        .init(id: "relative", title: RuntimeL10n.string("Local clock time")),
                        .init(id: "fixed", title: RuntimeL10n.string("At a date and time"))
                    ]),
                .init(key: "clockTime", title: RuntimeL10n.string("Alarm time"), kind: .time),
                .init(key: "fixedDate", title: RuntimeL10n.string("Alarm date"), kind: .dateTime),
                .init(key: "durationSeconds", title: RuntimeL10n.string("Timer duration"), kind: .duration, minimum: 0.001),
                .init(key: "snoozeSeconds", title: RuntimeL10n.string("Snooze duration"), kind: .duration, minimum: 0.001)
            ])])
        case .vision:
            .init(panels: [.init(id: "vision-options", title: RuntimeL10n.string("Image analysis settings"), fields: [
                .init(key: "recognitionLevel", title: RuntimeL10n.string("Text recognition"), kind: .choice,
                    defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.string("From your message")),
                        .init(id: "accurate", title: RuntimeL10n.string("Accurate")),
                        .init(id: "fast", title: RuntimeL10n.string("Fast"))
                    ]),
                .init(key: "recognitionLanguages", title: RuntimeL10n.string("Recognition languages"), kind: .text),
                .init(key: "automaticallyDetectsLanguage", title: RuntimeL10n.string("Detect text language"), kind: .toggle),
                .init(key: "maximumImageDimension", title: RuntimeL10n.string("Maximum image dimension"), kind: .number, minimum: 1),
                .init(key: "minimumConfidence", title: RuntimeL10n.string("Minimum confidence"), kind: .number, minimum: 0, maximum: 1),
                .init(key: "trackingInitialX", title: RuntimeL10n.appleNative("Initial object x"), kind: .number, minimum: 0, maximum: 1),
                .init(key: "trackingInitialY", title: RuntimeL10n.appleNative("Initial object y"), kind: .number, minimum: 0, maximum: 1),
                .init(key: "trackingInitialWidth", title: RuntimeL10n.appleNative("Initial object width"), kind: .number, minimum: 0, maximum: 1),
                .init(key: "trackingInitialHeight", title: RuntimeL10n.appleNative("Initial object height"), kind: .number, minimum: 0, maximum: 1)
            ])])
        case .pdf:
            .init(panels: [.init(id: "pdf-options", title: RuntimeL10n.string("PDF settings"), fields: [
                .init(key: "pageSelection", title: RuntimeL10n.string("Page numbers"), kind: .text),
                .init(key: "ocrMode", title: RuntimeL10n.string("PDF text recognition"), kind: .choice,
                    defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.string("From your message")),
                        .init(id: "never", title: RuntimeL10n.string("Embedded text only")),
                        .init(id: "ifNeeded", title: RuntimeL10n.string("Recognize scanned pages")),
                        .init(id: "always", title: RuntimeL10n.string("Recognize every page"))
                    ]),
                .init(key: "dpi", title: RuntimeL10n.string("Resolution in DPI"), kind: .number, minimum: 0.001),
                .init(key: "maximumPixelDimension", title: RuntimeL10n.string("Maximum image dimension"), kind: .number, minimum: 1)
            ])])
        case .naturalLanguage:
            .init(panels: [.init(id: "language-options", title: RuntimeL10n.string("Language analysis settings"), fields: [
                .init(key: "language", title: RuntimeL10n.string("Language code"), kind: .text),
                .init(key: "unit", title: RuntimeL10n.string("Text unit"), kind: .choice,
                    defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.string("From your message")),
                        .init(id: "word", title: RuntimeL10n.string("Words")),
                        .init(id: "sentence", title: RuntimeL10n.string("Sentences")),
                        .init(id: "paragraph", title: RuntimeL10n.string("Paragraphs")),
                        .init(id: "document", title: RuntimeL10n.string("Whole document"))
                    ]),
                .init(key: "maximumCount", title: RuntimeL10n.string("Requested result count"), kind: .number, minimum: 1)
            ])])
        case .photos:
            .init(panels: [.init(id: "photos-options", title: RuntimeL10n.string("Photos settings"), fields: [
                .init(key: "mediaType", title: RuntimeL10n.string("Media type"), kind: .choice,
                    defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.string("From your message")),
                        .init(id: "all", title: RuntimeL10n.string("All media")),
                        .init(id: "image", title: RuntimeL10n.string("Photos")),
                        .init(id: "video", title: RuntimeL10n.string("Videos")),
                        .init(id: "audio", title: RuntimeL10n.string("Audio"))
                    ]),
                .init(key: "favoriteScope", title: RuntimeL10n.string("Favorites filter"), kind: .choice,
                    defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.string("From your message")),
                        .init(id: "all", title: RuntimeL10n.string("All items")),
                        .init(id: "favorites", title: RuntimeL10n.string("Favorites only")),
                        .init(id: "nonFavorites", title: RuntimeL10n.string("Other items"))
                    ]),
                .init(key: "includeHidden", title: RuntimeL10n.string("Include hidden assets"), kind: .toggle),
                .init(key: "limit", title: RuntimeL10n.string("Requested result count"), kind: .number, minimum: 1),
                .init(key: "creationStart", title: RuntimeL10n.string("Created after"), kind: .dateTime),
                .init(key: "creationEnd", title: RuntimeL10n.string("Created before"), kind: .dateTime),
                .init(key: "version", title: RuntimeL10n.string("Image version"), kind: .choice,
                    defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.string("From your message")),
                        .init(id: "current", title: RuntimeL10n.string("Current version")),
                        .init(id: "original", title: RuntimeL10n.string("Original version")),
                        .init(id: "unadjusted", title: RuntimeL10n.string("Without adjustments"))
                    ]),
                .init(key: "width", title: RuntimeL10n.string("Preview width"), kind: .number, minimum: 1),
                .init(key: "height", title: RuntimeL10n.string("Preview height"), kind: .number, minimum: 1),
                .init(key: "networkAccessAllowed", title: RuntimeL10n.string("Allow downloading from iCloud Photos"), kind: .toggle)
            ])])
        case .music: Self.musicDiscoveryComposer
        case .shazam: Self.shazamDiscoveryComposer
        case .musicUnderstanding: Self.musicUnderstandingComposer
        case .imageEditing: Self.imageEditingComposer
        case .mediaIntelligence: nil
        case .screenCapture: Self.screenCaptureComposer
        case .tabular: Self.tabularComposer
        case .messageCompose: Self.messageComposeComposer
        case .visionKit: Self.visionKitAndRoomPlanComposer
        case .speechSynthesis: Self.speechSynthesisComposer
        case .dataDetection: Self.dataDetectionComposer
        case .system, .cloud, .nfc, .bluetooth, .catalog: nil
        }
    }

    private func applyComposer(_ value: HanlinJSONValue?, operationID: String,
                               parameters: inout HanlinObject<HanlinJSONValue>) throws {
        guard let value else { return }
        if let composer, !composer.validationIssues(for: value).isEmpty {
            throw HanlinHostServiceError.invalidRequest("Invalid Apple tool composer configuration.")
        }
        guard case let .object(configuration) = value else { return }
        if kind == .visionKit {
            try Self.applyVisionKitAndRoomPlanComposer(configuration: configuration, operationID: operationID, parameters: &parameters)
        }
        if kind == .messageCompose {
            try Self.applyMessageComposeComposer(configuration: configuration, operationID: operationID, parameters: &parameters)
        }
        if kind == .speechSynthesis {
            try Self.applySpeechSynthesisComposer(configuration: configuration, operationID: operationID, parameters: &parameters)
        }
        if kind == .dataDetection {
            try Self.applyDataDetectionComposer(configuration: configuration, operationID: operationID, parameters: &parameters)
        }
        try Self.applyAppleDiscoveryComposer(kind: kind, configuration: configuration,
            operationID: operationID, parameters: &parameters)
        if kind == .screenCapture {
            try Self.applyScreenCaptureComposer(value, operationID: operationID, parameters: &parameters)
        }
        if kind == .soundAnalysis,
           let operation = HanlinSoundAnalysisOperation(rawValue: String(operationID.dropFirst("sound_analysis.".count))) {
            for key in ["windowDurationSeconds", "overlapFactor", "minimumConfidence", "maximumClassificationsPerWindow", "includeWindows"] where operation.requestKeys.contains(key) {
                if let value = configuration[key] { parameters[key] = value }
            }
        }
        if kind == .speech {
            try Self.applySpeechComposer(configuration: configuration, operationID: operationID, parameters: &parameters)
        }
        if kind == .translation,
           let operation = HanlinTranslationOperation(rawValue: String(operationID.dropFirst("translation.".count))) {
            for key in ["sourceLanguage", "targetLanguage", "mode", "preferredStrategy"] where operation.requestKeys.contains(key) {
                if let value = configuration[key] {
                    if case let .string(text) = value, text.isEmpty || text == "model" { continue }
                    parameters[key] = value
                }
            }
        }
        if kind == .photos,
           let operation = HanlinPhotosOperation(rawValue: String(operationID.dropFirst("photos.".count))) {
            if operation == .queryAssets {
                guard case var .object(query) = parameters["query"] ?? .object([:]) else {
                    throw HanlinHostServiceError.invalidRequest("Photos query must be an object.")
                }
                if case let .string(type)? = configuration["mediaType"], type != "model" {
                    query["mediaTypes"] = type == "all" ? nil : .array([.string(type)])
                }
                if case let .string(scope)? = configuration["favoriteScope"], scope != "model" {
                    query["favorite"] = scope == "all" ? nil : .bool(scope == "favorites")
                }
                for key in ["includeHidden", "limit", "creationStart", "creationEnd"] {
                    if let value = configuration[key] { query[key] = value }
                }
                parameters["query"] = .object(query)
            }
            if operation == .listAlbums, let limit = configuration["limit"] { parameters["limit"] = limit }
            if [.image, .imageData].contains(operation) {
                guard case var .object(options) = parameters["imageOptions"] ?? .object([:]) else {
                    throw HanlinHostServiceError.invalidRequest("Photos imageOptions must be an object.")
                }
                if case let .string(version)? = configuration["version"], version != "model" {
                    options["version"] = .string(version)
                }
                if let network = configuration["networkAccessAllowed"] { options["networkAccessAllowed"] = network }
                if operation == .image {
                    for key in ["width", "height"] {
                        if let value = configuration[key] { options[key] = value }
                    }
                }
                parameters["imageOptions"] = .object(options)
            }
            if operation == .readResource, let network = configuration["networkAccessAllowed"] {
                parameters["networkAccessAllowed"] = network
            }
        }
        if kind == .contacts {
            if operationID == "contacts.search", let query = configuration["query"] { parameters["query"] = query }
            if ["contacts.search", "contacts.get"].contains(operationID), let image = configuration["includeImage"] {
                parameters["includeImage"] = image
            }
        }
        if kind == .maps {
            if operationID == "maps.nearby", case let .object(area)? = configuration["searchArea"] {
                parameters["coordinate"] = .object(["latitude": area["latitude"]!, "longitude": area["longitude"]!])
                parameters["radiusMeters"] = area["radiusMeters"]
                parameters["region"] = nil
            }
            if ["maps.directions", "maps.eta", "maps.map_url"].contains(operationID) {
                for (field, parameter) in [("routeSource", "source"), ("routeDestination", "destination")] {
                    if case let .object(coordinate)? = configuration[field] {
                        parameters[parameter] = .object(["latitude": coordinate["latitude"]!, "longitude": coordinate["longitude"]!])
                    }
                }
                if let transport = configuration["transport"] { parameters["transport"] = transport }
            }
        }
        if operationID == "location.current_location" {
            for key in ["maximumAgeSeconds", "maximumHorizontalAccuracyMeters"] {
                if let value = configuration[key] { parameters[key] = value }
            }
        }
        if kind == .weather, operationID != "weather.attribution" {
            if case let .object(coordinate)? = configuration["coordinate"] {
                parameters["coordinate"] = .object(["latitude": coordinate["latitude"]!, "longitude": coordinate["longitude"]!])
            }
            if let units = configuration["units"] { parameters["units"] = units }
        }
        if kind == .naturalLanguage,
           let operation = HanlinNaturalLanguageOperation(rawValue:
                String(operationID.dropFirst("natural_language.".count))) {
            for key in ["language", "unit", "maximumCount"] where operation.requestKeys.contains(key) {
                if let value = configuration[key] {
                    if case let .string(text) = value, text.isEmpty || text == "model" { continue }
                    parameters[key] = value
                }
            }
        }
        if kind == .pdf {
            if ["pdf.info", "pdf.extract_text", "pdf.search", "pdf.render_pages",
                "pdf.split", "pdf.reorder_pages", "pdf.rotate_pages", "pdf.annotations",
                "pdf.form_fields", "pdf.highlight_text"].contains(operationID),
               case let .string(raw)? = configuration["pageSelection"], !raw.isEmpty {
                let tokens = raw.split(separator: ",", omittingEmptySubsequences: false)
                let pages = try tokens.map { token -> HanlinJSONValue in
                    guard let page = Int64(token.trimmingCharacters(in: .whitespacesAndNewlines)), page >= 1 else {
                        throw HanlinHostServiceError.invalidRequest("Use positive page numbers separated by commas.")
                    }
                    return .integer(page)
                }
                parameters["pageNumbers"] = .array(pages)
                parameters["pageRange"] = nil
                parameters["pageGroups"] = nil
            }
            if operationID == "pdf.extract_text",
               case let .string(mode)? = configuration["ocrMode"], mode != "model" {
                parameters["ocrMode"] = .string(mode)
            }
            if ["pdf.extract_text", "pdf.render_pages"].contains(operationID) {
                for key in ["dpi", "maximumPixelDimension"] {
                    if let value = configuration[key] { parameters[key] = value }
                }
            }
        }
        if kind == .vision {
            if operationID == "vision.track_object" {
                try Self.applyVisionTrackingComposer(configuration: configuration, parameters: &parameters)
            }
            let action = String(operationID.dropFirst("vision.".count))
            if let operation = HanlinVisionOperation(rawValue: action) {
                if ![.supportedLanguages, .supportedSymbologies].contains(operation),
                   let dimension = configuration["maximumImageDimension"] {
                    parameters["maximumImageDimension"] = dimension
                }
                if [.recognizeText, .supportedLanguages].contains(operation),
                   case let .string(level)? = configuration["recognitionLevel"], level != "model" {
                    parameters["recognitionLevel"] = .string(level)
                }
                if operation == .recognizeText {
                    if case let .string(languages)? = configuration["recognitionLanguages"] {
                        let values = languages.split(whereSeparator: { $0 == "," || $0 == "\n" })
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                        if !values.isEmpty { parameters["recognitionLanguages"] = .array(values.map(HanlinJSONValue.string)) }
                    }
                    if let automatic = configuration["automaticallyDetectsLanguage"] {
                        parameters["automaticallyDetectsLanguage"] = automatic
                    }
                }
                if [.recognizeText, .barcodes, .rectangles, .classifyImage, .faces, .faceLandmarks,
                    .humanRectangles, .bodyPose, .handPose, .attentionSaliency, .objectSaliency].contains(operation),
                   let confidence = configuration["minimumConfidence"] {
                    parameters["minimumConfidence"] = confidence
                }
            }
        }
        if kind == .alarms {
            if operationID == "alarms.start_timer", let value = configuration["durationSeconds"] {
                parameters["durationSeconds"] = value
            }
            if ["alarms.start_timer", "alarms.schedule_alarm"].contains(operationID),
               let value = configuration["snoozeSeconds"] {
                parameters["snoozeSeconds"] = value
            }
            if operationID == "alarms.schedule_alarm",
               case let .string(mode)? = configuration["scheduleMode"], mode != "model" {
                if mode == "fixed" {
                    guard case let .string(raw)? = configuration["fixedDate"],
                          HanlinComposerTemporalValue.dateTime(raw) != nil else {
                        throw HanlinHostServiceError.invalidRequest("Choose a valid alarm date and time.")
                    }
                    parameters["schedule"] = .object(["kind": .string("fixed"), "fixedDate": .string(raw)])
                } else if mode == "relative" {
                    guard case let .string(raw)? = configuration["clockTime"],
                          HanlinComposerTemporalValue.isValidTime(raw) else {
                        throw HanlinHostServiceError.invalidRequest("Choose a valid alarm clock time.")
                    }
                    let parts = raw.split(separator: ":").compactMap { Int64($0) }
                    guard parts[2] == 0 else {
                        throw HanlinHostServiceError.invalidRequest("AlarmKit relative alarms support hours and minutes. Use an absolute date for second precision.")
                    }
                    var schedule: HanlinObject<HanlinJSONValue> = [
                        "kind": .string("relative"), "hour": .integer(parts[0]), "minute": .integer(parts[1])
                    ]
                    // Preserve explicitly requested repeat days when the composer changes the time.
                    if case let .object(existing)? = parameters["schedule"], let days = existing["weekdays"] {
                        schedule["weekdays"] = days
                    }
                    parameters["schedule"] = .object(schedule)
                }
            }
        }
        guard operationID == "notifications.schedule" else { return }
        if let silent = configuration["silent"] { parameters["silent"] = silent }
        guard case let .string(delivery)? = configuration["delivery"], delivery != "model" else { return }
        switch delivery {
        case "immediate":
            parameters["trigger"] = .object(["kind": .string("immediate")])
        case "after":
            guard let seconds = configuration["delaySeconds"] else {
                throw HanlinHostServiceError.invalidRequest("Choose a notification delay in the composer.")
            }
            parameters["trigger"] = .object(["kind": .string("timeInterval"), "seconds": seconds, "repeats": .bool(false)])
        case "onDate":
            guard case let .string(raw)? = configuration["deliveryDate"],
                  let date = HanlinComposerTemporalValue.dateTime(raw) else {
                throw HanlinHostServiceError.invalidRequest("Choose the notification date and time in the composer.")
            }
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(secondsFromGMT: 0)!
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
            var values: HanlinObject<HanlinJSONValue> = [:]
            for (key, number) in [("year", components.year), ("month", components.month), ("day", components.day),
                                  ("hour", components.hour), ("minute", components.minute), ("second", components.second)] {
                if let number { values[key] = .integer(Int64(number)) }
            }
            parameters["trigger"] = .object(["kind": .string("calendar"), "components": .object(values),
                                             "timeZoneIdentifier": .string("UTC"), "repeats": .bool(false)])
        default: throw HanlinHostServiceError.invalidRequest("Unknown notification delivery configuration.")
        }
    }

    /// Only records fetched into the original contacts DTO receive a contact
    /// route. The native screen rechecks its own session, grant and exact record.
    static func contactResultItems(_ result: HanlinContactOperationResult) -> [NativeUIListItem] {
        let mayOpen = ["authorized", "limited"].contains(result.authorizationStatus)
        var items = result.contacts.map { contact -> NativeUIListItem in
            let details = ((contact.fields.phones ?? []) + (contact.fields.emails ?? []))
                .map(\.value).joined(separator: "\n")
            var actions: [NativeUIAction] = []
            if mayOpen, let route = try? HanlinAppleContactsRoute.route(identifier: contact.identifier) {
                actions.append(.init(type: .openAppRoute, title: RuntimeL10n.appleNative("contactsNative.open"),
                    systemImage: "person.crop.rectangle", route: route))
            }
            if !details.isEmpty {
                actions.append(.init(type: .copyText, title: RuntimeL10n.appleNative("contactsNative.copyDetails"),
                    systemImage: "doc.on.doc", text: details))
            }
            return .init(id: "contact:" + contact.identifier, title: contact.displayName,
                subtitle: contact.identifier, body: details, actions: actions)
        }
        items += result.groups.map {
            .init(id: "group:" + $0.identifier, title: $0.name, subtitle: $0.identifier)
        }
        items += result.containers.map {
            .init(id: "container:" + $0.identifier, title: $0.name, subtitle: $0.identifier)
        }
        return items
    }

    static func contactAccessAction(_ result: HanlinContactOperationResult) -> NativeUIAction? {
        guard result.authorizationStatus == "limited" else { return nil }
        return .init(type: .openAppRoute, title: RuntimeL10n.appleNative("contactsNative.manageAccess"),
            systemImage: "person.crop.circle.badge.checkmark", route: HanlinAppleContactsRoute.accessRoute())
    }

    private func resultBlocks(json: String, context: NativeToolExecutionContext, visionTracking: Bool = false,
                              visionRequest: HanlinVisionOperationRequest? = nil,
                              visionSourceFile: NativeUIFileReference? = nil,
                              translationRequest: HanlinTranslationRequest? = nil,
                              mediaAudioConversion: Bool = false, mediaVideoCodec: Bool = false) async throws -> [NativeUIBlock] {
        if kind == .vision && visionTracking { return try Self.visionTrackingResultBlocks(json: json) }
        if kind == .messageCompose { return try Self.messageComposeResultBlocks(json: json) }
        if kind == .nfc { return try Self.nfcResultBlocks(json: json) }
        if kind == .bluetooth { return try Self.bluetoothResultBlocks(json: json) }
        if kind == .visionKit { return try Self.visionKitResultBlocks(json: json) }
        if kind == .speechSynthesis { return try await speechSynthesisResultBlocks(json: json) }
        if kind == .dataDetection { return try await dataDetectionResultBlocks(json: json, context: context) }
        if kind == .tabular { return try await tabularResultBlocks(json: json) }
        if kind == .media {
            if mediaVideoCodec { return try Self.mediaVideoCodecResultBlocks(json: json) }
            if mediaAudioConversion { return try Self.mediaAudioConversionResultBlocks(json: json) }
            return try Self.mediaResultBlocks(json: json)
        }
        if kind == .motion { return try Self.motionResultBlocks(json: json) }
        if kind == .health { return try Self.healthResultBlocks(json: json) }
        if kind == .cloud { return try Self.cloudResultBlocks(json: json) }
        if kind == .screenCapture { return try Self.screenCaptureResultBlocks(json: json) }
        if kind == .music { return try await musicResultBlocks(json: json, context: context) }
        if kind == .shazam { return try await shazamResultBlocks(json: json, context: context) }
        if kind == .musicUnderstanding { return try await musicUnderstandingResultBlocks(json: json, context: context) }
        if kind == .imageEditing { return try await imageEditingResultBlocks(json: json, context: context) }
        if kind == .mediaIntelligence { return try await mediaIntelligenceResultBlocks(json: json, context: context) }
        let value = try JSONSerialization.jsonObject(with: Data(json.utf8), options: [.fragmentsAllowed])
        let copy = NativeUIAction(type: .copyText, title: RuntimeL10n.string("Copy response"),
                                  systemImage: "doc.on.doc", text: json)
        let settings = NativeUIAction(type: .openURL, title: RuntimeL10n.string("Open notification settings"),
                                      systemImage: "gear", url: UIApplication.openNotificationSettingsURLString)
        if kind == .catalog, let entries = value as? [[String: Any]] {
            let language = context.isHebrew ? "he" : "en"
            return [.init(type: .card, title: title, body: RuntimeL10n.string("Available API definitions"),
                systemImage: image, items: entries.map { entry in
                    .init(id: entry["operationID"] as? String ?? UUID().uuidString,
                          title: entry["operationID"] as? String ?? "",
                          subtitle: (entry["summary"] as? [String: String])?[language],
                          body: entry["swiftSymbol"] as? String,
                          actions: (entry["documentationURLs"] as? [String] ?? []).prefix(1).map {
                              .init(type: .openURL, title: RuntimeL10n.string("Apple documentation"), systemImage: "book", url: $0)
                          })
                }, actions: [copy], compactItemLimit: 4, allowsExpansion: true)]
        }
        if kind == .soundAnalysis, let object = value as? [String: Any] {
            let result = try JSONDecoder().decode(HanlinSoundAnalysisResult.self, from: Data(json.utf8))
            let windows = result.windows.enumerated().map { index, window in
                NativeUIListItem(id: String(index),
                    title: RuntimeL10n.format("Audio from %.3f to %.3f seconds", window.timeRange.start.seconds,
                        window.timeRange.start.seconds + window.timeRange.duration.seconds),
                    body: window.classifications.map {
                        $0.identifier + ": " + $0.confidence.formatted(.percent.precision(.fractionLength(1)))
                    }.joined(separator: "\n"))
            }
            var children: [NativeUIBlock] = []
            if let info = result.classifierInfo {
                children.append(.init(type: .card, title: RuntimeL10n.string("Supported sound classifications"),
                    items: info.knownClassifications.map { .init(id: $0, title: $0) },
                    compactItemLimit: 4, allowsExpansion: true))
            }
            return [.init(type: .card, title: title,
                body: result.completionStatus == "partial" ? RuntimeL10n.string("Sound analysis stopped after partial results.") :
                    RuntimeL10n.format("Analyzed %lld audio windows", Int64(result.observedWindowCount)),
                footnote: (result.warnings + [result.failure?.description].compactMap { $0 }).joined(separator: "\n"),
                systemImage: image, items: windows, keyValues: scalarValues(object), actions: [copy], children: children,
                compactItemLimit: 4, preferredExpandedPresentation: .fullScreen, allowsExpansion: true)]
        }
        if kind == .speech, let object = value as? [String: Any] {
            let result = try JSONDecoder().decode(HanlinSpeechOperationResult.self, from: Data(json.utf8))
            var actions = [copy]
            if let text = result.text, !text.isEmpty {
                actions.insert(.init(type: .copyText, title: RuntimeL10n.string("Copy transcript"),
                    systemImage: "doc.on.doc", text: text), at: 0)
            }
            let segments = result.segments.enumerated().map { index, segment in
                NativeUIListItem(id: String(index), title: segment.text,
                    subtitle: segment.isFinal ? RuntimeL10n.string("Final transcript") : RuntimeL10n.string("Partial transcript"),
                    body: segment.audioRange.map { String(format: "%.3f–%.3f s", $0.startSeconds, $0.startSeconds + $0.durationSeconds) },
                    actions: [.init(type: .copyText, title: RuntimeL10n.string("Copy transcript"), systemImage: "doc.on.doc", text: segment.text)])
            }
            var values = scalarValues(object.filter { !["text", "metadata"].contains($0.key) })
            for key in ["supportedLocales", "installedLocales", "reservedLocales"] {
                if let locales = object[key] as? [String] {
                    values.append(.init(key: fieldTitle(key), value: locales.joined(separator: ", ")))
                }
            }
            var children = Self.speechStreamingDetailBlocks(result)
            if let metadata = object["metadata"] as? [String: Any] {
                children.append(.init(type: .keyValueList, title: RuntimeL10n.string("Speech metadata"),
                    keyValues: scalarValues(metadata), allowsExpansion: true))
            }
            if !result.activity.isEmpty {
                children.append(.init(type: .card, title: RuntimeL10n.string("Speech activity"),
                    items: result.activity.enumerated().map { index, activity in
                        .init(id: String(index), title: activity.speechDetected ? RuntimeL10n.string("Speech detected") : RuntimeL10n.string("No speech detected"),
                            subtitle: activity.isFinal ? RuntimeL10n.string("Final observation") : RuntimeL10n.string("Partial observation"),
                            body: activity.audioRange.map { String(format: "%.3f–%.3f s", $0.startSeconds, $0.startSeconds + $0.durationSeconds) })
                    }, compactItemLimit: 4, allowsExpansion: true))
            }
            return [.init(type: .card, title: title, body: result.text,
                footnote: result.warnings.joined(separator: "\n"), systemImage: image,
                items: segments, keyValues: values, actions: actions, children: children,
                compactLineLimit: 6, compactItemLimit: 4, preferredExpandedPresentation: .fullScreen, allowsExpansion: true)]
        }
        if kind == .translation, let object = value as? [String: Any] {
            let result = try JSONDecoder().decode(HanlinTranslationResult.self, from: Data(json.utf8))
            var actions = [copy]
            if !result.responses.isEmpty {
                actions.insert(.init(type: .copyText, title: RuntimeL10n.string("Copy translation"), systemImage: "doc.on.doc",
                    text: result.responses.map(\.targetText).joined(separator: "\n\n")), at: 0)
            }
            actions.append(.init(type: .openAppRoute, title: RuntimeL10n.string("Open native translation"),
                systemImage: image, route: try HanlinAppleTranslationRoute.route(request: translationRequest)))
            var items = result.responses.map { response in
                NativeUIListItem(id: String(response.requestIndex), title: response.targetText,
                    subtitle: response.sourceLanguage + " → " + response.targetLanguage, body: response.sourceText,
                    actions: [.init(type: .copyText, title: RuntimeL10n.string("Copy translation"), systemImage: "doc.on.doc", text: response.targetText)])
            }
            items.append(contentsOf: (result.supportedLanguages ?? []).map { language in
                .init(id: language.identifier, title: language.localizedName ?? language.identifier, subtitle: language.identifier)
            })
            return [.init(type: .card, title: title,
                body: result.completionStatus == "partial" ? RuntimeL10n.string("Only part of the translation batch completed.") : nil,
                footnote: (result.warnings + [result.failure?.description].compactMap { $0 }).joined(separator: "\n"),
                systemImage: image, items: items, keyValues: scalarValues(object), actions: actions,
                compactItemLimit: 4, preferredExpandedPresentation: .fullScreen, allowsExpansion: true)]
        }
        if kind == .contacts, let object = value as? [String: Any] {
            let result = try JSONDecoder().decode(HanlinContactOperationResult.self, from: Data(json.utf8))
            let actions = Self.contactAccessAction(result).map { [$0, copy] } ?? [copy]
            return [.init(type: .card, title: title, body: result.verificationWarning,
                          systemImage: image, items: Self.contactResultItems(result), keyValues: scalarValues(object),
                          actions: actions, compactItemLimit: 4, allowsExpansion: true)]
        }
        if kind == .maps, let object = value as? [String: Any] {
            let places = object["items"] as? [[String: Any]] ?? []
            let routes = object["routes"] as? [[String: Any]] ?? []
            var actions = [copy]
            if let url = object["mapURL"] as? String {
                actions.insert(.init(type: .openURL, title: RuntimeL10n.string("Open in Maps"), systemImage: "map", url: url), at: 0)
            }
            var items: [NativeUIListItem] = places.map { place in
                .init(title: place["name"] as? String ?? "", subtitle: place["address"] as? String,
                      body: place["phoneNumber"] as? String,
                      actions: (place["mapURL"] as? String).map {
                          [.init(type: .openURL, title: RuntimeL10n.string("Open in Maps"), systemImage: "map", url: $0)]
                      } ?? [])
            }
            items += (object["categories"] as? [[String: Any]] ?? []).map {
                .init(title: $0["name"] as? String ?? "", subtitle: $0["rawValue"] as? String)
            }
            let children = routes.map { route in
                NativeUIBlock(type: .card, title: route["name"] as? String,
                    systemImage: "arrow.triangle.turn.up.right.diamond",
                    items: (route["steps"] as? [[String: Any]] ?? []).map {
                        .init(title: $0["instructions"] as? String ?? "", body: $0["notice"] as? String)
                    }, keyValues: scalarValues(route), compactItemLimit: 3, allowsExpansion: true)
            }
            let card = NativeUIBlock(type: .card, title: title, systemImage: image, items: items,
                keyValues: (object["eta"] as? [String: Any]).map(scalarValues) ?? scalarValues(object),
                actions: actions, children: children, compactItemLimit: 4, allowsExpansion: true)
            // Optional display data never replaces the completed native response,
            // exact per-item actions, textual rows or original receipt.
            guard let native = try? HanlinAppleJSONValueTransport.decodedDTOData(
                HanlinMapOperationResult.self, from: Data(json.utf8)) else { return [card] }
            return [Self.attachingMapPresentation(to: card, from: native)]
        }
        if kind == .alarms, let object = value as? [String: Any] {
            let records = object["alarms"] as? [[String: Any]] ?? []
            let receipt = object["receipt"] as? [String: Any]
            let items = records.map { alarm in
                NativeUIListItem(id: alarm["id"] as? String ?? UUID().uuidString,
                    title: RuntimeL10n.string(alarm["state"] as? String ?? "Alarm"),
                    subtitle: alarm["id"] as? String,
                    body: scalarValues(alarm).map { $0.key + ": " + $0.value }.joined(separator: "\n"),
                    actions: [.init(type: .openAppRoute, title: RuntimeL10n.string("Open alarms"),
                        systemImage: "alarm", route: HanlinAppleAlarmRoute.route(
                            id: (alarm["id"] as? String).flatMap(UUID.init(uuidString:))))])
            }
            var children: [NativeUIBlock] = []
            if let receipt {
                children.append(.init(type: .keyValueList, title: RuntimeL10n.string("System acknowledgment"),
                    keyValues: scalarValues(receipt), allowsExpansion: true))
            }
            return [.init(type: .card, title: title, body: object["verificationWarning"] as? String,
                systemImage: image, items: items, keyValues: scalarValues(object),
                actions: [.init(type: .openAppRoute, title: RuntimeL10n.string("Open alarms"),
                    systemImage: "alarm", route: HanlinAppleAlarmRoute.route()), copy],
                children: children, compactItemLimit: 4, allowsExpansion: true)]
        }
        if kind == .location, let object = value as? [String: Any] {
            let children = ["authorization", "location"].compactMap { key -> NativeUIBlock? in
                guard let values = object[key] as? [String: Any] else { return nil }
                return .init(type: .keyValueList, title: fieldTitle(key), keyValues: scalarValues(values), allowsExpansion: true)
            }
            let places = (object["placemarks"] as? [[String: Any]] ?? []).map { place in
                NativeUIListItem(title: place["name"] as? String ?? place["formattedAddress"] as? String ?? title,
                                 body: scalarValues(place).map { $0.key + ": " + $0.value }.joined(separator: "\n"))
            }
            return [.init(type: .card, title: title, systemImage: image, items: places,
                          keyValues: scalarValues(object), actions: [copy], children: children, compactItemLimit: 4, allowsExpansion: true)]
        }
        if kind == .weather, let object = value as? [String: Any] {
            let attribution = object["attribution"] as? [String: Any] ?? [:]
            var actions = [copy]
            if let url = attribution["legalPageURL"] as? String {
                actions.insert(.init(type: .openURL, title: RuntimeL10n.string("Weather data attribution"), systemImage: "info.circle", url: url), at: 0)
            }
            var children: [NativeUIBlock] = []
            if ["dailySummary", "hourlyStatistics", "dailyStatistics", "monthlyStatistics"]
                .contains(object["operation"] as? String ?? "") {
                let result = try HanlinAppleJSONValueTransport.decodedDTOData(
                    HanlinWeatherOperationResult.self, from: Data(json.utf8))
                children = try Self.weatherHistoryDetailBlocks(result)
            }
            if let current = object["current"] as? [String: Any] {
                children.append(.init(type: .keyValueList, title: current["condition"] as? String,
                                      systemImage: current["symbolName"] as? String, keyValues: scalarValues(current), allowsExpansion: true))
            }
            for key in ["hourly", "daily", "minute", "alerts"] {
                if let records = object[key] as? [[String: Any]] {
                    children.append(.init(type: .card, title: RuntimeL10n.string(key),
                        items: records.map { record in
                            .init(title: record["date"] as? String ?? record["summary"] as? String ?? "",
                                  subtitle: record["condition"] as? String ?? record["severity"] as? String,
                                  body: scalarValues(record).map { $0.key + ": " + $0.value }.joined(separator: "\n"),
                                  actions: (record["detailsURL"] as? String).map {
                                      [.init(type: .openURL, title: RuntimeL10n.string("Open"), systemImage: "arrow.up.forward.app", url: $0)]
                                  } ?? [])
                        }, compactItemLimit: 3, allowsExpansion: true))
                }
            }
            if let availability = object["availability"] as? [String: Any] {
                children.append(.init(type: .keyValueList, title: RuntimeL10n.string("Availability"), keyValues: scalarValues(availability)))
            }
            return [.init(type: .card, title: title, footnote: attribution["legalAttributionText"] as? String,
                          systemImage: image, imageURL: attribution["squareMarkURL"] as? String,
                          actions: actions, children: children, allowsExpansion: true)]
        }
        if kind == .naturalLanguage, let object = value as? [String: Any] {
            var children: [NativeUIBlock] = []
            for key in ["languageHypotheses", "embedding"] {
                if let values = object[key] as? [String: Any] {
                    children.append(.init(type: .keyValueList, title: fieldTitle(key),
                        keyValues: scalarValues(values), allowsExpansion: true))
                }
            }
            for key in ["tokens", "neighbors", "contextualModels"] {
                let records = object[key] as? [[String: Any]] ?? []
                if !records.isEmpty {
                    children.append(.init(type: .card, title: fieldTitle(key),
                        items: records.map { record in
                            var details = scalarValues(record)
                            if let vector = record["vector"] as? [Double] {
                                details.append(.init(key: RuntimeL10n.string("Vector dimensions"),
                                    value: String(vector.count)))
                            }
                            return .init(title: record["text"] as? String ?? record["modelIdentifier"] as? String ?? "",
                                subtitle: record["tag"] as? String ?? record["scheme"] as? String,
                                body: details.map { $0.key + ": " + $0.value }.joined(separator: "\n"))
                        }, compactItemLimit: 5, preferredExpandedPresentation: .fullScreen, allowsExpansion: true))
                }
            }
            var values = scalarValues(object.filter { $0.key != "gazetteerDataBase64" })
            if let vector = object["vector"] as? [Double] {
                values.append(.init(key: RuntimeL10n.string("Vector dimensions"), value: String(vector.count)))
            }
            for key in ["availableSchemes", "unavailableSchemes"] {
                if let list = object[key] as? [String] {
                    values.append(.init(key: fieldTitle(key), value: list.joined(separator: ", ")))
                }
            }
            return [.init(type: .card, title: title,
                footnote: (object["warnings"] as? [String])?.joined(separator: "\n"),
                systemImage: image, keyValues: values, actions: [copy], children: children,
                preferredExpandedPresentation: .fullScreen, allowsExpansion: true)]
        }
        if kind == .photos, let object = value as? [String: Any] {
            var children: [NativeUIBlock] = []
            let assets = object["assets"] as? [[String: Any]] ?? []
            let albums = object["albums"] as? [[String: Any]] ?? []
            let assetIDs = Set(assets.compactMap { $0["id"] as? String })
            var items: [NativeUIListItem] = (assets + albums).map { item in
                let identifier = item["id"] as? String ?? ""
                var details = scalarValues(item.filter { !["id", "caption", "originalFilename", "title"].contains($0.key) })
                    .map { $0.key + ": " + $0.value }.joined(separator: "\n")
                if let keywords = item["keywords"] as? [String], !keywords.isEmpty {
                    details += "\n" + RuntimeL10n.string("Keywords") + ": " + keywords.joined(separator: ", ")
                }
                return .init(id: identifier, title: item["title"] as? String ?? item["originalFilename"] as? String
                    ?? item["caption"] as? String ?? RuntimeL10n.string("Photo library item"),
                    subtitle: identifier, body: details,
                    actions: photoPreviewActions(assetID: assetIDs.contains(identifier) ? identifier : nil) + [
                        .init(type: .copyText, title: RuntimeL10n.string("Copy identifier"),
                        systemImage: "doc.on.doc", text: identifier)])
            }
            for resource in object["resources"] as? [[String: Any]] ?? [] {
                let reference = resource["reference"] as? [String: Any] ?? [:]
                items.append(.init(title: reference["filename"] as? String ?? RuntimeL10n.string("Photo resource"),
                    subtitle: reference["assetID"] as? String,
                    body: scalarValues(resource).map { $0.key + ": " + $0.value }.joined(separator: "\n")))
            }
            for (index, artifact) in (object["artifacts"] as? [[String: Any]] ?? []).enumerated() {
                let mimeType = artifact["mimeType"] as? String
                let isImage = mimeType?.hasPrefix("image/") == true
                let retained = try await retainArtifact(artifact, fallbackFileName: "photo-resource-\(index + 1)")
                children.append(.init(type: .card, title: artifact["filename"] as? String ?? RuntimeL10n.string("Photo resource"),
                    subtitle: artifact["assetID"] as? String,
                    embeddedImageBase64: isImage ? artifact["dataBase64"] as? String : nil,
                    embeddedImageMIMEType: isImage ? mimeType : nil,
                    keyValues: scalarValues(artifact.filter { $0.key != "dataBase64" }),
                    actions: photoPreviewActions(assetID: artifact["assetID"] as? String),
                    preferredExpandedPresentation: .fullScreen, allowsExpansion: true, file: retained))
            }
            if let receipt = object["receipt"] as? [String: Any] {
                var values = scalarValues(receipt)
                if let ids = receipt["ids"] as? [String] {
                    values.append(.init(key: RuntimeL10n.string("Affected identifiers"), value: ids.joined(separator: "\n")))
                }
                children.append(.init(type: .keyValueList, title: RuntimeL10n.string("System acknowledgment"),
                    keyValues: values, allowsExpansion: true))
            }
            for change in object["changes"] as? [[String: Any]] ?? [] {
                var values: [NativeUIKeyValue] = []
                for key in ["insertedIDs", "updatedIDs", "deletedIDs"] {
                    if let ids = change[key] as? [String] {
                        values.append(.init(key: fieldTitle(key), value: ids.joined(separator: "\n")))
                    }
                }
                children.append(.init(type: .keyValueList, title: change["objectType"] as? String,
                    keyValues: values, allowsExpansion: true))
            }
            var values = scalarValues(object.filter { !["changeTokenBase64", "receipt"].contains($0.key) })
            for key in ["inaccessibleAssetIDs", "inaccessibleAlbumIDs"] {
                if let ids = object[key] as? [String], !ids.isEmpty {
                    values.append(.init(key: fieldTitle(key), value: ids.joined(separator: "\n")))
                }
            }
            return [.init(type: .card, title: title,
                footnote: (object["warnings"] as? [String])?.joined(separator: "\n"), systemImage: image,
                items: items, keyValues: values, actions: [copy], children: children,
                compactItemLimit: 4, preferredExpandedPresentation: .fullScreen, allowsExpansion: true)]
        }
        if kind == .pdf, let object = value as? [String: Any] {
            var children: [NativeUIBlock] = []
            for (index, document) in (object["inputDocuments"] as? [[String: Any]] ?? []).enumerated() {
                children.append(.init(type: .keyValueList,
                    title: "\(RuntimeL10n.string("Document")) \(index + 1)",
                    keyValues: scalarValues(document), allowsExpansion: true))
            }
            for page in object["pages"] as? [[String: Any]] ?? [] {
                let preview = page["image"] as? [String: Any]
                let retained: NativeUIFileReference?
                if let preview {
                    retained = try await retainArtifact(preview,
                        fallbackFileName: "page-\(page["pageNumber"] ?? "image").png")
                } else { retained = nil }
                children.append(.init(type: .card,
                    title: "\(RuntimeL10n.string("Page")) \(page["pageNumber"] ?? "")",
                    subtitle: page["textSource"] as? String, body: page["text"] as? String,
                    embeddedImageBase64: preview?["dataBase64"] as? String,
                    embeddedImageMIMEType: preview?["mimeType"] as? String,
                    keyValues: scalarValues(page.filter { !["text", "image"].contains($0.key) }),
                    compactLineLimit: 5, preferredExpandedPresentation: .fullScreen,
                    allowsExpansion: true, file: retained))
            }
            for artifact in object["artifacts"] as? [[String: Any]] ?? [] {
                let isImage = (artifact["mimeType"] as? String)?.hasPrefix("image/") == true
                let retained = try await retainArtifact(artifact, fallbackFileName: "document.pdf")
                children.append(.init(type: .card, title: artifact["fileName"] as? String,
                    embeddedImageBase64: isImage ? artifact["dataBase64"] as? String : nil,
                    embeddedImageMIMEType: isImage ? artifact["mimeType"] as? String : nil,
                    keyValues: scalarValues(artifact.filter { $0.key != "dataBase64" }),
                    allowsExpansion: true, file: retained))
            }
            var items: [NativeUIListItem] = (object["matches"] as? [[String: Any]] ?? []).map { match in
                .init(title: match["text"] as? String ?? "",
                    body: (match["locations"] as? [[String: Any]] ?? []).map {
                        scalarValues($0).map { $0.key + ": " + $0.value }.joined(separator: "\n")
                    }.joined(separator: "\n\n"))
            }
            for key in ["annotations", "formFields"] {
                let records = object[key] as? [[String: Any]] ?? []
                if !records.isEmpty {
                    children.append(.init(type: .card, title: fieldTitle(key),
                        items: records.map { record in
                            .init(title: record["fieldName"] as? String ?? record["type"] as? String ?? "",
                                subtitle: record["contents"] as? String,
                                body: scalarValues(record).map { $0.key + ": " + $0.value }.joined(separator: "\n"))
                        }, compactItemLimit: 4, allowsExpansion: true))
                }
            }
            var pending = Array((object["bookmarks"] as? [[String: Any]] ?? []).reversed())
            while let bookmark = pending.popLast() {
                items.append(.init(title: bookmark["title"] as? String ?? "",
                    body: scalarValues(bookmark).map { $0.key + ": " + $0.value }.joined(separator: "\n")))
                pending.append(contentsOf: (bookmark["children"] as? [[String: Any]] ?? []).reversed())
            }
            var actions = [copy]
            if let text = object["text"] as? String, !text.isEmpty {
                actions.insert(.init(type: .copyText, title: RuntimeL10n.string("Copy document text"),
                    systemImage: "doc.on.doc", text: text), at: 0)
            }
            return [.init(type: .card, title: title,
                footnote: (object["warnings"] as? [String])?.joined(separator: "\n"), systemImage: image,
                items: items, keyValues: scalarValues(object.filter { $0.key != "text" }),
                actions: actions, children: children, compactItemLimit: 3,
                preferredExpandedPresentation: .fullScreen, allowsExpansion: true)]
        }
        if kind == .vision, let object = value as? [String: Any] {
            let nativeResult = try JSONDecoder().decode(HanlinVisionOperationResult.self, from: Data(json.utf8))
            var sourceFile = visionSourceFile
            if sourceFile == nil, nativeResult.image != nil, let encoded = visionRequest?.imageBase64,
               let bytes = Data(base64Encoded: encoded), let source = CGImageSourceCreateWithData(bytes as CFData, nil),
               let typeID = CGImageSourceGetType(source) {
                let type = UTType(typeID as String)
                sourceFile = try await retainArtifact([
                    "dataBase64": encoded,
                    "mimeType": type?.preferredMIMEType ?? "application/octet-stream"
                ], fallbackFileName: "vision-source." + (type?.preferredFilenameExtension ?? "image"))
            }
            let analysis = HanlinVisionPresentation.analysis(result: nativeResult, request: visionRequest, sourceFile: sourceFile)
            var actions = [copy]
            if let text = object["text"] as? String, !text.isEmpty {
                actions.insert(.init(type: .copyText, title: RuntimeL10n.string("Copy recognized text"),
                    systemImage: "doc.on.doc", text: text), at: 0)
            }
            var children: [NativeUIBlock] = []
            for (index, output) in (object["outputImages"] as? [[String: Any]] ?? []).enumerated() {
                let retained = try await retainArtifact(output, fallbackFileName: "vision-\(index + 1).png")
                children.append(.init(type: .card, title: output["kind"] as? String,
                    embeddedImageBase64: output["dataBase64"] as? String,
                    embeddedImageMIMEType: output["mimeType"] as? String,
                    keyValues: scalarValues(output.filter { $0.key != "dataBase64" }),
                    preferredExpandedPresentation: .fullScreen, allowsExpansion: true, file: retained))
            }
            for observation in object["observations"] as? [[String: Any]] ?? [] {
                let text = observation["text"] as? String
                var details = scalarValues(observation.filter {
                    !["text", "payloadBase64", "supplementalPayloadBase64"].contains($0.key)
                })
                for (index, candidate) in (observation["textCandidates"] as? [[String: Any]] ?? []).enumerated() {
                    details.append(.init(key: "\(RuntimeL10n.string("Candidate")) \(index + 1)",
                        value: "\(candidate["text"] as? String ?? "") · \(candidate["confidence"] ?? "")"))
                }
                children.append(.init(type: .card,
                    title: observation["identifier"] as? String ?? observation["symbology"] as? String
                        ?? observation["kind"] as? String,
                    body: text, keyValues: details,
                    actions: text.map { [.init(type: .copyText, title: RuntimeL10n.string("Copy"),
                        systemImage: "doc.on.doc", text: $0)] } ?? [],
                    allowsExpansion: true))
            }
            var values = scalarValues(object.filter {
                !["text", "featurePrint"].contains($0.key)
            })
            for key in ["supportedLanguages", "effectiveLanguages", "supportedSymbologies", "instanceIDs"] {
                if let items = object[key] as? [Any] {
                    values.append(.init(key: fieldTitle(key), value: items.map { String(describing: $0) }.joined(separator: ", ")))
                }
            }
            if let feature = object["featurePrint"] as? [String: Any] {
                children.append(.init(type: .keyValueList, title: RuntimeL10n.string("Image feature print"),
                    keyValues: scalarValues(feature.filter { $0.key != "dataBase64" }), allowsExpansion: true))
            }
            return [.init(type: .card, title: title, body: object["text"] as? String,
                footnote: (object["warnings"] as? [String])?.joined(separator: "\n"), systemImage: image,
                keyValues: values, actions: actions, children: children, compactLineLimit: 6,
                preferredExpandedPresentation: .fullScreen, allowsExpansion: true, file: sourceFile, imageAnalysis: analysis)]
        }
        if let items = value as? [[String: Any]], kind == .notifications {
            return [.init(type: .card, title: title,
                          body: items.isEmpty ? RuntimeL10n.string("No notifications") : nil, systemImage: image,
                          items: items.map { item in
                              .init(id: item["id"] as? String ?? UUID().uuidString,
                                    title: item["title"] as? String ?? "",
                                    subtitle: item["nextTriggerDate"] as? String ?? item["deliveredDate"] as? String,
                                    body: item["body"] as? String)
                          }, actions: [settings, copy], compactItemLimit: 4, allowsExpansion: true)]
        }
        let object = value as? [String: Any]
        let acknowledgment: String?
        if object?["meaning"] as? String == "acceptedBySystem" {
            acknowledgment = RuntimeL10n.string("Accepted by iOS. Delivery depends on system settings.")
        } else if object?["meaning"] as? String == "requested" {
            acknowledgment = RuntimeL10n.string("Removal requested. Refresh the list to confirm.")
        } else { acknowledgment = nil }
        return [.init(type: .keyValueList, title: title, body: acknowledgment,
                      systemImage: image, keyValues: object.map(scalarValues) ?? [.init(key: title, value: String(describing: value))],
                      actions: kind == .notifications ? [settings, copy] : [copy], allowsExpansion: true)]
    }

    private static func deliverNativeProgress(_ encoded: String, kind: Kind,
                                               mediaAudioConversion: Bool = false,
                                               sink: @MainActor @Sendable (String) -> Void) {
        let data = Data(encoded.utf8)
        if kind == .speechSynthesis {
            deliverSpeechSynthesisProgress(encoded, sink: sink)
        } else if kind == .media {
            if mediaAudioConversion { deliverMediaAudioConversionProgress(encoded, sink: sink) }
            else { deliverMediaProgress(encoded, sink: sink) }
        } else if kind == .vision {
            deliverVisionTrackingProgress(encoded, sink: sink)
        } else if kind == .motion {
            deliverMotionProgress(encoded, sink: sink)
        } else if kind == .health {
            deliverHealthProgress(encoded, sink: sink)
        } else if kind == .speech, let event = try? JSONDecoder().decode(HanlinAppleSpeechProgress.self, from: data) {
            if let transcript = event.transcript {
                sink(RuntimeL10n.string(transcript.isFinal ? "Final transcript" : "Partial transcript") + ": " + transcript.text)
            } else if let activity = event.activity {
                sink(RuntimeL10n.string(activity.speechDetected ? "Speech detected" : "No speech detected"))
            } else if let fraction = event.fractionCompleted, fraction.isFinite {
                sink(RuntimeL10n.format("Installing speech model: %.0f%%", fraction * 100))
            } else {
                let key: String
                switch event.stage {
                case "preparingAudio": key = "Preparing audio"
                case "installingAssets": key = "Installing speech model"
                case "assetsInstalled": key = "Speech model installed"
                case "operationAcknowledged": key = "System acknowledgment received"
                default: key = "Analyzing speech"
                }
                sink(RuntimeL10n.string(key))
            }
        } else if kind == .soundAnalysis,
                  let event = try? JSONDecoder().decode(HanlinAppleSoundProgress.self, from: data) {
            if let count = event.observedWindowCount {
                sink(RuntimeL10n.format("Analyzed %lld audio windows", Int64(count)))
            } else {
                sink(RuntimeL10n.string(event.stage == "preparingAudio" ? "Preparing audio" : "Analyzing sounds"))
            }
        } else if kind == .translation,
                  let event = try? JSONDecoder().decode(HanlinAppleTranslationProgress.self, from: data) {
            if let completed = event.completedUnitCount, let total = event.totalUnitCount {
                sink(RuntimeL10n.format("Translated %lld of %lld items", Int64(completed), Int64(total)))
            } else {
                let key: String
                switch event.stage {
                case "preparingLanguages": key = "Preparing translation languages"
                case "languagesReady": key = "Translation languages are ready"
                case "languagesNotReady": key = "Translation languages are not ready"
                case "partial": key = "Only part of the translation batch completed."
                default: key = "Translating"
                }
                sink(RuntimeL10n.string(key))
            }
        }
    }

    private func translationSessionRequired(_ request: HanlinTranslationRequest) throws -> NativeToolResult {
        let message = RuntimeL10n.string("Open native translation to continue with Apple's interactive session. This operation has not run.")
        let route = try HanlinAppleTranslationRoute.route(request: request)
        let response: HanlinJSONValue = .object([
            "status": .string("requiresInteractiveSession"),
            "operationID": .string("translation." + request.operation.rawValue),
            "operationExecuted": .bool(false),
            "message": .string(message)
        ])
        return NativeToolResult(modelText: String(decoding: try response.canonicalJSONData(limits: .unbounded), as: UTF8.self),
            userText: message,
            uiBlocks: [.init(type: .card, title: title, body: message, systemImage: image,
                actions: [.init(type: .openAppRoute, title: RuntimeL10n.string("Open native translation"), systemImage: image, route: route)],
                allowsExpansion: true)],
            outcome: .rejectedByAvailability,
            diagnostics: .init(backendRoute: "host-services/system-broker", source: "native",
                failureCategory: "interactive-session-required", capabilityDecision: "allowed",
                availabilityDecision: "awaiting-original-ui-session", callerIdentity: "agent"),
            isStoreEligible: true, fullResultMIMEType: "application/json")
    }

    private func photoPreviewActions(assetID: String?) -> [NativeUIAction] {
        #if os(iOS) && !targetEnvironment(macCatalyst)
        guard let assetID, !assetID.isEmpty else { return [] }
        return [.init(type: .openAppRoute,
                      title: HanlinApplePhotosText.string("photosNative.preview"),
                      systemImage: "photo", route: HanlinApplePhotosRoute.route(assetID: assetID))]
        #else
        return []
        #endif
    }

    private func fieldTitle(_ key: String) -> String {
        RuntimeL10n.string(key == "location" ? "Location" : key)
    }

    /// Writes the actual output bytes through the existing scoped Host file service.
    /// This transports the native artifact; no PDF/image processing is duplicated.
    func retainArtifact(_ output: [String: Any],
                                fallbackFileName: String) async throws -> NativeUIFileReference? {
        guard let encoded = output["dataBase64"] as? String else { return nil }
        guard let bytes = Data(base64Encoded: encoded) else {
            throw HanlinHostServiceError.invalidRequest("Native output contains invalid base64 bytes.")
        }
        let fileName = output["fileName"] as? String ?? output["filename"] as? String ?? fallbackFileName
        guard !fileName.isEmpty, fileName != ".", fileName != "..",
              !fileName.contains("/"), !fileName.contains("\\"),
              !fileName.contains("\0") else {
            throw HanlinHostServiceError.invalidRequest("Native output filename must be a single path component.")
        }
        let virtualPath = "AppleOutputs/" + UUID().uuidString.lowercased() + "/" + fileName
        let context = HanlinHostCallContext.forAgent()
        try await HanlinHostServicesBroker.shared.writeFile(
            virtualPath: virtualPath, area: .documents, data: bytes, context: context)
        return NativeUIFileReference(virtualPath: virtualPath, area: .documents, scope: .agent,
            fileName: fileName, mimeType: output["mimeType"] as? String ?? "application/octet-stream",
            byteCount: bytes.count,
            sha256: SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined(),
            agentWorkspace: context.agentWorkspace)
    }

    private func scalarValues(_ object: [String: Any]) -> [NativeUIKeyValue] {
        object.keys.sorted().compactMap { key in
            guard let value = object[key], !(value is [Any]), !(value is NSNull) else { return nil }
            if let measurement = value as? [String: Any] {
                if let amount = measurement["value"], let unit = measurement["unit"] as? String {
                    return .init(id: key, key: fieldTitle(key), value: "\(amount) \(unit)")
                }
                let details = scalarValues(measurement).map { $0.key + ": " + $0.value }.joined(separator: "\n")
                return details.isEmpty ? nil : .init(id: key, key: fieldTitle(key), value: details)
            }
            if let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() {
                return .init(id: key, key: fieldTitle(key), value: RuntimeL10n.string(number.boolValue ? "Yes" : "No"))
            }
            return .init(id: key, key: fieldTitle(key), value: String(describing: value))
        }
    }
}

extension NativeToolCatalog {
    func registerAppleTools() {
        for kind in AppleNativeTool.Kind.allCases { register(AppleNativeTool(kind: kind)) }
    }
}
