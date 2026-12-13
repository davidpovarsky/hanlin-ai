import Foundation
import UIKit
import Contacts
import MapKit
import LocalAuthentication
import Speech
@preconcurrency import WeatherKit
@preconcurrency import Translation
import CloudKit
import AVFoundation
import Vision
import PDFKit

import HanlinPlatformContracts
import HanlinScriptDeviceServices

public actor HanlinSystemServicesBroker {
    /// Encoded native progress values travel through the existing call's sink.
    /// This does not create an execution, owner, or second progress registry.
    public typealias ProgressHandler = @Sendable (String) async -> Void
    let contactsService = HanlinAppleContactsService()
    private let weatherService = HanlinAppleWeatherService()

    let cloudService: HanlinAppleCloudService?
    let cloudSharingPresenter: HanlinCloudSharingPresenter?
    let accessorySetupConfiguration: HanlinAppleAccessorySetupConfiguration?
    let accessorySetupBudget: HanlinAppleAccessorySetupBudget
    var screenCaptureRecordingLease: HanlinAppleScreenCaptureHostOutputLease?
    let prepareScreenCaptureBackgroundMicrophone:
        (@MainActor @Sendable () async throws -> HanlinScreenCaptureMicrophoneLease)?

    public init(cloudService: HanlinAppleCloudService? = nil,
                cloudSharingPresenter: HanlinCloudSharingPresenter? = nil,
                prepareScreenCaptureBackgroundMicrophone:
                    (@MainActor @Sendable () async throws -> HanlinScreenCaptureMicrophoneLease)? = nil,
                accessorySetupConfiguration: HanlinAppleAccessorySetupConfiguration? = nil,
                accessorySetupBudget: HanlinAppleAccessorySetupBudget = .standard) {
        self.cloudService = cloudService
        self.cloudSharingPresenter = cloudSharingPresenter
        self.accessorySetupConfiguration = accessorySetupConfiguration
        self.accessorySetupBudget = accessorySetupBudget
        self.prepareScreenCaptureBackgroundMicrophone = prepareScreenCaptureBackgroundMicrophone
    }
    
    // Helper to check capabilities
    nonisolated func requireCapability(_ cap: String, in context: HanlinHostCallContext) throws {
        let canonical = HanlinHostCapabilityAuthority.canonicalCapabilityID(cap)
        guard context.effectiveCapabilities.contains("all") || context.effectiveCapabilities.contains(where: {
            HanlinHostCapabilityAuthority.canonicalCapabilityID($0) == canonical
        }) else {
            throw HanlinHostServiceError.capabilityNotGranted(cap)
        }
    }
    
    // MARK: - 1. Contacts
    
    public func fetchContacts(query: String, context: HanlinHostCallContext) async throws -> [String] {
        try requireCapability("contacts", in: context)
        let parameters: HanlinJSONValue = .object(["query": .string(query)])
        let json = String(decoding: try parameters.canonicalJSONData(limits: .unbounded), as: UTF8.self)
        let response = try await executeApple(operationID: "contacts.search", parametersJSON: json, context: context)
        let result = try JSONDecoder().decode(HanlinContactOperationResult.self, from: Data(response.utf8))
        return result.contacts.map { $0.displayName }
    }

    // MARK: - 2. Camera/Microphone
    
    public func requestCameraAccess(context: HanlinHostCallContext) async throws -> Bool {
        try requireCapability("camera", in: context)
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        switch status {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .video)
        default: throw HanlinHostServiceError.systemAuthorizationDenied("camera")
        }
    }
    
    public func requestMicrophoneAccess(context: HanlinHostCallContext) async throws -> Bool {
        try requireCapability("microphone", in: context)
        let status = AVCaptureDevice.authorizationStatus(for: .audio)
        switch status {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .audio)
        default: throw HanlinHostServiceError.systemAuthorizationDenied("microphone")
        }
    }
    
    // MARK: - 3. Speech Recognition
    
    public func recognizeSpeech(audioURL: URL? = nil, context: HanlinHostCallContext) async throws -> String {
        try requireCapability("speech-recognition", in: context)
        guard let audioURL else {
            throw HanlinHostServiceError.invalidRequest("Audio URL is required for headless speech recognition.")
        }
        try requireAppleOperation("speech.transcribe_file", context: context)
        var request = HanlinSpeechOperationRequest(operation: .transcribeFile)
        request.engine = .legacy
        request.locale = Locale.current.identifier
        // This compatibility API receives an already authorized native URL;
        // free-code JSON never converts arbitrary paths into resource authority.
        let result = try await HanlinAppleSpeechService().execute(request, input: .fileURL(audioURL))
        return result.text ?? ""
    }
    
    // MARK: - 4. Translation
    
    public func translateText(_ text: String, context: HanlinHostCallContext) async throws -> String {
        try requireCapability("translation", in: context)
        try requireAppleOperation("translation.translate_text", context: context)
        var detection = HanlinNaturalLanguageRequest(operation: .detectLanguage)
        detection.text = text
        let detected = try await HanlinAppleNaturalLanguageService().execute(detection)
        guard let source = detected.dominantLanguage else {
            throw HanlinHostServiceError.invalidRequest("The text's language could not be identified. Supply sourceLanguage through translation.translate_text.")
        }
        var request = HanlinTranslationRequest(operation: .translateText)
        request.text = text
        request.sourceLanguage = source
        request.mode = .installed
        let result = try await HanlinAppleTranslationService().execute(request)
        guard let translated = result.responses.first else {
            throw HanlinHostServiceError.systemCapabilityUnavailable("The native translation session returned no translated text.")
        }
        return translated.targetText
    }

    /// A system-created SwiftUI session stays on its original main actor. The
    /// caller supplies the live scene's host context, never one decoded from JSON.
    @MainActor
    public func executeTranslation(
        _ request: HanlinTranslationRequest,
        session: TranslationSession,
        context: HanlinHostCallContext,
        progress: HanlinAppleTranslationService.ProgressHandler? = nil
    ) async throws -> HanlinTranslationResult {
        try requireCapability("translation", in: context)
        try requireAppleOperation("translation." + request.operation.rawValue, context: context)
        guard context.canPresentUI else {
            throw HanlinHostServiceError.invalidCallerContext("Interactive translation requires the original active UI context.")
        }
        return try await HanlinAppleTranslationService().execute(request, session: session, progress: progress)
    }
    
    // MARK: - 5. WeatherKit
    
    public func fetchWeather(latitude: Double, longitude: Double, context: HanlinHostCallContext) async throws -> String {
        try requireCapability("weather", in: context)
        let result = try await weatherService.execute(.init(
            operation: .current, coordinate: .init(latitude: latitude, longitude: longitude), units: .metric))
        guard let current = result.current else {
            throw HanlinHostServiceError.systemCapabilityUnavailable("Current weather is unavailable.")
        }
        return "\(current.temperature.value) \(current.temperature.unit)"
    }
    
    // MARK: - 6. Keychain
    
    public func readKeychainItem(account: String, context: HanlinHostCallContext) async throws -> String? {
        try requireCapability("keychain", in: context)
        
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: "\(context.appID?.rawValue ?? "agent")_\(account)",
            kSecReturnData as String: kCFBooleanTrue!,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        
        var dataTypeRef: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &dataTypeRef)
        
        guard status == errSecSuccess, let data = dataTypeRef as? Data else {
            if status == errSecItemNotFound {
                return nil
            }
            throw HanlinHostServiceError.invalidRequest("Keychain read failed with status: \(status)")
        }
        
        return String(data: data, encoding: .utf8)
    }
    
    // MARK: - 7. LocalAuthentication
    
    public func authenticateUser(reason: String, context: HanlinHostCallContext) async throws -> Bool {
        try requireCapability("local-authentication", in: context)
        let laContext = LAContext()
        var error: NSError?
        
        guard laContext.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            throw HanlinHostServiceError.systemCapabilityUnavailable("Biometrics not available")
        }
        
        return try await laContext.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason)
    }
    
    // MARK: - 8. iCloud/CloudKit
    
    public func fetchCloudStatus(context: HanlinHostCallContext) async throws -> CKAccountStatus {
        try requireCapability("cloud", in: context)
        return try await CKContainer.default().accountStatus()
    }
    
    // MARK: - 9. Share Sheet
    
    @MainActor
    public func presentShareSheet(items: [Any], context: HanlinHostCallContext) async throws {
        try requireCapability("share-sheet", in: context)
        guard context.canPresentUI else {
            throw HanlinHostServiceError.invalidCallerContext("Cannot present UI from this context")
        }
        
        guard let windowScene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene,
              let rootViewController = windowScene.windows.first(where: { $0.isKeyWindow })?.rootViewController else {
            throw HanlinHostServiceError.systemCapabilityUnavailable("No active UI window")
        }
        
        let activityVC = UIActivityViewController(activityItems: items, applicationActivities: nil)
        rootViewController.present(activityVC, animated: true, completion: nil)
    }
    
    // MARK: - 10. MapKit search
    
    @MainActor
    public func searchMap(query: String, context: HanlinHostCallContext) async throws -> [MKMapItem] {
        try requireCapability("maps", in: context)
        return try await HanlinAppleMapsService().searchNative(.init(operation: .search, query: query))
    }
    
    // MARK: - 11. PDF/Vision document utilities
    
    public func recognizeTextInDocument(pdfURL: URL, context: HanlinHostCallContext) async throws -> String {
        try requireCapability("document-utilities", in: context)
        var request = HanlinPDFOperationRequest(operation: .extractText)
        request.ocrMode = .never
        let result = try await HanlinApplePDFService().execute(request, inputs: [.fileURL(pdfURL)])
        return result.text ?? ""
    }
    
    // MARK: - 12. Routing to Real Device Services
    
    public func requestCalendarAccess(context: HanlinHostCallContext) async throws -> Bool {
        try requireCapability("calendar", in: context)
        let service = await MainActor.run { HanlinAppleCalendarService() }
        return try await service.requestCalendarAuthorization()
    }
    
    public func requestReminderAccess(context: HanlinHostCallContext) async throws -> Bool {
        try requireCapability("reminders", in: context)
        let service = await MainActor.run { HanlinAppleCalendarService() }
        return try await service.requestReminderAuthorization()
    }
    
    public func requestHealthAccess(context: HanlinHostCallContext) async throws -> Bool {
        try requireCapability("health", in: context)
        guard HanlinAppleHealthService.isHealthDataAvailable else {
            throw HanlinHostServiceError.systemCapabilityUnavailable("HealthKit data is not available on this platform/device.")
        }
        let service = HanlinAppleHealthService.shared
        try await service.requestReadAuthorization(for: [.steps, .walkingRunningDistance, .activeEnergy, .heartRate])
        return true
    }
    
    public func requestLocationAccess(context: HanlinHostCallContext) async throws -> Bool {
        try requireCapability("location", in: context)
        let service = await MainActor.run { HanlinAppleLocationService() }
        return try await service.requestAccess().granted
    }
    
    public func requestNotificationAccess(context: HanlinHostCallContext) async throws -> Bool {
        try requireCapability("notifications", in: context)
        let service = HanlinAppleNotificationService()
        return try await service.requestAuthorization()
    }
}


// MARK: - Unified Apple API transport

extension HanlinSystemServicesBroker {
    private nonisolated static var visionKitHostIsInstalled: Bool {
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(VisionKit) && canImport(UIKit)
        true
        #else
        false
        #endif
    }

    private nonisolated static var nfcHostIsInstalled: Bool {
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(CoreNFC) && canImport(UIKit)
        true
        #else
        false
        #endif
    }

    nonisolated static var bluetoothHostIsInstalled: Bool {
        #if os(iOS) && canImport(CoreBluetooth) && canImport(UIKit)
        true
        #else
        false
        #endif
    }

    private nonisolated static func mediaOperation(_ operationID: String) -> HanlinMediaOperation? {
        guard operationID.hasPrefix("media."),
              let operation = HanlinMediaOperation(rawValue: String(operationID.dropFirst("media.".count))) else { return nil }
        return operation
    }

    /// Metadata reads never invoke a service or request an OS permission.
    public func invokeApple(operation: String, payloadJSON: String, context: HanlinHostCallContext,
                            progress: ProgressHandler? = nil) async throws -> String {
        try Task.checkCancellation()
        switch operation {
        case "apple.catalog":
            var query = try JSONDecoder().decode(HanlinAppleCapabilityQuery.self, from: Data(payloadJSON.utf8))
            let requestedConsumer = query.consumer
            query.consumer = nil // Filter after applying this installed host's bindings.
            let snapshot = try await HanlinAppleCapabilityCatalog.liveSnapshot(query)
            let accessorySetupFacts: HanlinAppleAccessorySetupCapabilities?
            if snapshot.contains(where: { $0.family == "accessory_setup" }) {
                accessorySetupFacts = await HanlinAppleBluetoothService.accessorySetupCapabilities(
                    configuration: accessorySetupConfiguration, budget: accessorySetupBudget)
            } else {
                accessorySetupFacts = nil
            }
            let roomPlanFacts: HanlinAppleRoomPlanCapabilities?
            if snapshot.contains(where: { $0.family == "roomplan" }) {
                roomPlanFacts = await HanlinAppleVisionService().roomPlanCapabilities()
            } else {
                roomPlanFacts = nil
            }
            let entries = snapshot.filter {
                context.appleOperationIDs?.contains($0.operationID) ?? true
            }.map { descriptor in
                var entry = descriptor
                let bound = Self.mediaOperation(entry.operationID) != nil ||
                    HanlinAppleMediaAudioConversionHostRequest.operation(for: entry.operationID) != nil ||
                    HanlinAppleMediaVideoCodecHostRequest.operation(for: entry.operationID) != nil || ["music", "shazam", "music_understanding", "media_intelligence", "image", "cloudkit", "screen_capture", "tabular", "message_compose", "nfc", "bluetooth", "accessory_setup", "speechSynthesis", "dataDetection", "visionkit", "roomplan"].contains(entry.family) || entry.operationID.hasPrefix("calendar.") ||
                    entry.operationID.hasPrefix("contacts.") || entry.operationID.hasPrefix("maps.") ||
                    entry.operationID.hasPrefix("speech.") || entry.operationID.hasPrefix("translation.") ||
                    entry.operationID.hasPrefix("sound_analysis.") || entry.operationID.hasPrefix("motion.") || entry.operationID.hasPrefix("health.") ||
                    entry.operationID.hasPrefix("photos.") || entry.operationID.hasPrefix("natural_language.") || entry.operationID.hasPrefix("pdf.") || entry.operationID.hasPrefix("vision.") || entry.operationID.hasPrefix("alarms.") || entry.operationID.hasPrefix("location.") || entry.operationID.hasPrefix("weather.") || entry.operationID.hasPrefix("notifications.") || ["system.information", "system.network_information", "system.haptics_capabilities", "system.play_haptic_pattern"].contains(entry.operationID)
                if bound {
                    let configured = (entry.family != "cloudkit" || cloudService != nil || entry.operationID == "cloudkit.collections") &&
                        (entry.family != "accessory_setup" || entry.operationID == "accessory_setup.capabilities" ||
                         accessorySetupFacts?.configurationValid == true)
                    let allowed = context.allowsAppleAPI && configured &&
                        (entry.family != "nfc" || entry.operationID == "nfc.capabilities" || Self.nfcHostIsInstalled) &&
                        (entry.family != "bluetooth" || entry.operationID == "bluetooth.capabilities" || Self.bluetoothHostIsInstalled) &&
                        (entry.family != "accessory_setup" || entry.operationID == "accessory_setup.capabilities" ||
                         (Self.accessorySetupHostIsInstalled && accessorySetupFacts?.platformSupported == true)) &&
                        (entry.family != "roomplan" || entry.operationID == "roomplan.capabilities" ||
                         (Self.roomPlanHostIsInstalled && roomPlanFacts?.platformSupported == true &&
                          roomPlanFacts?.hardwareSupported == true && roomPlanFacts?.cameraUsageDescriptionPresent == true)) &&
                        (entry.family != "visionkit" || Self.visionKitHostIsInstalled) && (["system.information", "system.network_information", "system.haptics_capabilities", "system.play_haptic_pattern"].contains(entry.operationID)
                        || context.effectiveCapabilities.contains(where: {
                            HanlinHostCapabilityAuthority.canonicalCapabilityID($0) == HanlinHostCapabilityAuthority.canonicalCapabilityID(
                                entry.family == "accessory_setup" ? "bluetooth" : entry.family == "roomplan" ? "camera" : entry.family)
                        })
                        || context.effectiveCapabilities.contains("all"))
                    let nativeUIContinuation = (entry.family == "message_compose" && entry.operationID != "message_compose.capabilities") ||
                        (entry.family == "visionkit" && entry.operationID != "visionkit.capabilities") ||
                        (entry.family == "roomplan" && entry.operationID != "roomplan.capabilities") ||
                        (entry.family == "nfc" && entry.operationID != "nfc.capabilities") ||
                        (entry.family == "bluetooth" && entry.operationID != "bluetooth.capabilities") ||
                        (entry.family == "accessory_setup" && entry.operationID != "accessory_setup.capabilities")
                    for consumer in ["agent", "expo", "nativescript"] {
                        entry.exposure[consumer] = allowed && (!nativeUIContinuation || consumer == "agent") ? "exposed" : "notExposed"
                    }
                    for consumer in ["agentFreeCode", "node", "typescript", "python", "jsc"] {
                        entry.exposure[consumer] = allowed && !nativeUIContinuation && context.allowsAppleFreeCode ? "exposed" : "notExposed"
                    }
                    if entry.family == "notifications" { entry.toolIDs = ["apple_notifications"] }
                    if entry.family == "contacts" { entry.toolIDs = ["apple_contacts"] }
                    if entry.family == "message_compose" { entry.toolIDs = ["apple_message_compose"] }
                    if entry.family == "nfc" { entry.toolIDs = ["apple_nfc"] }
                    if entry.family == "bluetooth" || entry.family == "accessory_setup" { entry.toolIDs = ["apple_bluetooth"] }
                    if entry.family == "visionkit" || entry.family == "roomplan" { entry.toolIDs = ["apple_visionkit"] }
                    if entry.family == "maps" { entry.toolIDs = ["apple_maps"] }
                    if entry.family == "location" { entry.toolIDs = ["apple_location"] }
                    if entry.family == "weather" { entry.toolIDs = ["apple_weather"] }
                    if entry.family == "alarms" { entry.toolIDs = ["apple_alarms"] }
                    if entry.family == "vision" { entry.toolIDs = ["apple_vision"] }
                    if entry.family == "pdf" { entry.toolIDs = ["apple_pdf"] }
                    if entry.family == "natural_language" { entry.toolIDs = ["apple_natural_language"] }
                    if entry.family == "photos" { entry.toolIDs = ["apple_photos"] }
                    if entry.family == "speech" { entry.toolIDs = ["apple_speech"] }
                    if entry.family == "speechSynthesis" {
                        entry = HanlinAppleCapabilityCatalog.speechSynthesisHostDescriptor(entry)
                        entry.toolIDs = ["apple_speech_synthesis"]
                    }
                    if entry.family == "translation" { entry.toolIDs = ["apple_translation"] }
                    if entry.family == "sound_analysis" { entry.toolIDs = ["apple_sound_analysis"] }
                    if entry.family == "motion" { entry.toolIDs = ["apple_motion"] }
                    if entry.family == "health" { entry.toolIDs = ["apple_health"] }
                    if entry.family == "tabular" { entry.toolIDs = ["apple_tabular"] }
                    if entry.family == "dataDetection" { entry.toolIDs = ["apple_data_detection"] }
                    if ["music", "shazam", "music_understanding", "media_intelligence", "image"].contains(entry.family) { entry.toolIDs = ["apple_" + entry.family] }
                    if entry.family == "cloudkit" {
                        entry = Self.cloudHostDescriptor(entry)
                        entry.toolIDs = ["apple_cloud"]
                    }
                    if entry.family == "screen_capture" {
                        entry = Self.screenCaptureHostDescriptor(entry)
                        entry.toolIDs = ["apple_screen_capture"]
                    }
                    if entry.family == "media" {
                        if HanlinAppleMediaVideoCodecHostRequest.operation(for: entry.operationID) == nil {
                            let receiptSchema: [String: Any]? =
                                HanlinAppleMediaAudioConversionHostRequest.operation(for: entry.operationID) != nil
                                ? ["$ref": "#/$defs/HanlinMediaAudioConversionReceipt"] : nil
                            entry = Self.mediaHostDescriptor(entry, nativeReceiptSchema: receiptSchema)
                        }
                        entry.toolIDs = ["apple_media"]
                    }
                    if ["system.information", "system.network_information", "system.haptics_capabilities", "system.play_haptic_pattern"].contains(entry.operationID) { entry.toolIDs = ["apple_system_information"] }
                    entry.exposure["builtinTool"] = allowed && !entry.toolIDs.isEmpty ? "exposed" : "notExposed"
                }
                return entry
            }.filter { entry in
                requestedConsumer.map { entry.exposure[$0] == "exposed" } ?? true
            }
            return try Self.appleJSON(entries)
        case "apple.invoke":
            let data = Data(payloadJSON.utf8)
            guard case let .object(envelope) = try HanlinJSONValue.decodeCanonicalJSON(data, limits: .unbounded),
                  Set(envelope.keys).isSubset(of: ["operationID", "parameters", "schemaRevision"]),
                  case let .string(operationID)? = envelope["operationID"] else {
                throw HanlinHostServiceError.invalidRequest("apple.invoke requires operationID, an optional parameters object, and schemaRevision.")
            }
            let header = try JSONDecoder().decode(AppleInvocationHeader.self, from: data)
            let parameters = envelope["parameters"] ?? .object([:])
            guard case .object = parameters else {
                throw HanlinHostServiceError.invalidRequest("Apple API parameters must be a JSON object.")
            }
            return try await executeApple(
                operationID: operationID,
                parametersJSON: String(decoding: try parameters.canonicalJSONData(limits: .unbounded), as: UTF8.self),
                schemaRevision: header.schemaRevision ?? 1, context: context, progress: progress)
        default:
            throw HanlinHostServiceError.invalidRequest("Unknown Apple host operation: \(operation)")
        }
    }

    /// One native implementation per operation. A caller supplies data, never a
    /// substitute host identity, account, permission decision, or service handler.
    public func executeApple(
        operationID: String,
        parametersJSON: String = "{}",
        schemaRevision: Int = 1,
        context: HanlinHostCallContext,
        inputs: [HanlinAppleResourceInput] = [],
        comparisonInput: HanlinAppleResourceInput? = nil,
        progress: ProgressHandler? = nil
    ) async throws -> String {
        guard schemaRevision == HanlinAppleCapabilityCatalog.schemaRevision else {
            throw HanlinHostServiceError.invalidRequest("Unsupported Apple API schema revision: \(schemaRevision)")
        }
        try requireAppleOperation(operationID, context: context)
        try Task.checkCancellation()
        let inputFamily = String(operationID.prefix { $0 != "." })
        let mediaOperation = Self.mediaOperation(operationID)
        let mediaAudioConversion = HanlinAppleMediaAudioConversionHostRequest.operation(for: operationID)
        let tracksVisionObject = operationID == "vision.track_object"
        guard inputs.isEmpty || mediaOperation != nil || mediaAudioConversion != nil || ["speech", "sound_analysis", "pdf", "photos", "vision", "shazam", "music_understanding", "media_intelligence", "image", "cloudkit", "tabular"].contains(inputFamily),
              comparisonInput == nil || (inputFamily == "vision" && !tracksVisionObject),
              !["speech", "sound_analysis", "vision", "shazam", "music_understanding", "media_intelligence"].contains(inputFamily) || inputs.count <= 1 || tracksVisionObject else {
            throw HanlinHostServiceError.invalidRequest("Typed resources do not match the selected Apple operation.")
        }
        if HanlinAppleMediaVideoCodecHostRequest.operation(for: operationID) != nil {
            try requireCapability("media", in: context)
            let request = try HanlinAppleMediaVideoCodecHostRequest.decode(operationID: operationID,
                parametersJSON: parametersJSON, inputCount: inputs.count)
            return try await executeMediaVideoCodecRequest(request, context: context)
        }
        if mediaAudioConversion != nil {
            try requireCapability("media", in: context)
            // Admit the selected operation with its shared native policy before
            // generic parameter Data, JSON parsing, or resource access.
            let request = try HanlinAppleMediaAudioConversionHostRequest.decode(operationID: operationID,
                parametersJSON: parametersJSON, inputCount: inputs.count)
            return try await executeMediaAudioConversionRequest(request, inputs: inputs,
                context: context, progress: progress)
        }
        if tracksVisionObject {
            try requireCapability("vision", in: context)
            let request = try HanlinAppleVisionTrackingHostRequest.decode(operationID: operationID,
                parametersJSON: parametersJSON, inputCount: inputs.count)
            let result = try await HanlinAppleVisionService().trackObject(request, inputs: inputs,
                streamingProgress: { event in
                    if let progress, let encoded = try? Self.appleJSON([
                        "completedFrames": event.completedFrames, "totalFrames": event.totalFrames
                    ]) { await progress(encoded) }
                })
            try Task.checkCancellation()
            try requireAppleOperation(operationID, context: context)
            try requireCapability("vision", in: context)
            return try Self.appleJSON(result)
        }
        if ["system.haptics_capabilities", "system.play_haptic_pattern"].contains(operationID) {
            try requireCapability("system", in: context)
            guard inputs.isEmpty else {
                throw HanlinHostServiceError.invalidRequest("Haptic operations do not accept external file inputs.")
            }
            if operationID == "system.haptics_capabilities" {
                try HanlinAppleHapticPatternRequest.validateCapabilitiesJSON(parametersJSON)
                let result = try HanlinAppleSystemService.hapticsCapabilities()
                try Task.checkCancellation()
                try requireAppleOperation(operationID, context: context)
                return String(decoding: try HanlinAppleJSONValueTransport.encodedDTOData(result), as: UTF8.self)
            }
            let request = try HanlinAppleHapticPatternRequest.decode(parametersJSON)
            let result = try await HanlinAppleSystemService.playHapticPattern(request,
                checkCurrent: { [self] in
                    try requireAppleOperation(operationID, context: context)
                    try requireCapability("system", in: context)
                })
            // The original service enforces real application foreground state.
            // Feedback presents no UI and never manufactures presentation authority.
            // Preserve attempted/accepted native effects, including late context or
            // cleanup errors; the caller must never automatically replay them.
            return String(decoding: try HanlinAppleJSONValueTransport.encodedDTOData(result), as: UTF8.self)
        }
        if operationID == "system.network_information" {
            // Observe local native path state through the original system service.
            // Its strict request is admitted before generic parameter Data/JSON.
            let request = try HanlinAppleNetworkInformationRequest.decode(parametersJSON)
            let result = try await HanlinAppleSystemService.networkInformation(request)
            try Task.checkCancellation()
            try requireAppleOperation(operationID, context: context)
            return String(decoding: try HanlinAppleJSONValueTransport.encodedDTOData(result), as: UTF8.self)
        }
        if inputFamily == "roomplan" {
            try requireCapability("camera", in: context)
            let request = try Self.roomPlanRequest(operationID: operationID,
                parametersJSON: parametersJSON, inputCount: inputs.count)
            guard request.operation == .capabilities else {
                throw HanlinHostServiceError.invalidCallerContext(
                    "Room capture requires the original visible NativeApp continuation.")
            }
            let result = try await roomPlanCapabilities(context: context)
            try Task.checkCancellation()
            try requireAppleOperation(operationID, context: context)
            try requireCapability("camera", in: context)
            return String(decoding: try HanlinAppleJSONValueTransport.encodedDTOData(result), as: UTF8.self)
        }
        if inputFamily == "visionkit" {
            try requireCapability("camera", in: context)
            let request = try HanlinAppleVisionKitHostRequest.decode(operationID: operationID,
                parametersJSON: parametersJSON, inputCount: inputs.count)
            guard request.operation == .capabilities else {
                throw HanlinHostServiceError.invalidCallerContext(
                    "Scanning requires the original visible NativeApp continuation.")
            }
            #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(VisionKit) && canImport(UIKit)
            let result = try await visionKitCapabilities(context: context)
            try Task.checkCancellation()
            try requireAppleOperation(operationID, context: context)
            try requireCapability("camera", in: context)
            return String(decoding: try HanlinAppleJSONValueTransport.encodedDTOData(result), as: UTF8.self)
            #else
            throw HanlinHostServiceError.invalidCallerContext("Native VisionKit scanning is unavailable on this platform.")
            #endif
        }
        if inputFamily == "dataDetection" {
            try requireCapability("dataDetection", in: context)
            let request = try HanlinAppleDataDetectionHostRequest.decode(operationID: operationID,
                parametersJSON: parametersJSON, inputCount: inputs.count)
            let result = try await HanlinAppleDataDetectionService().execute(request)
            try Task.checkCancellation()
            try requireAppleOperation(operationID, context: context)
            try requireCapability("dataDetection", in: context)
            // The original DTO codec preserves native Date precision. The legacy
            // generic ISO8601 encoder is not the transport for this typed family.
            return String(decoding: try HanlinAppleJSONValueTransport.encodedDTOData(result), as: UTF8.self)
        }
        if inputFamily == "speech" {
            try requireCapability("speech", in: context)
            // The authorized method is known before generic parameter parsing.
            // The existing Host decoder retains its separate PCM admission.
            // File requests use the native family's compatible trusted policy
            // before that decoder allocates canonical parameter Data/JSON.
            if let operation = HanlinSpeechOperation(rawValue: String(operationID.dropFirst("speech.".count))),
               !operation.isPCMOperation {
                try HanlinSpeechOperationRequest.defaultFileInputBudget.validateWireByteCount(
                    parametersJSON.utf8.count, externalInputs: !inputs.isEmpty)
            }
            let request = try HanlinAppleSpeechHostRequest.decode(operationID: operationID,
                parametersJSON: parametersJSON, inputCount: inputs.count)
            let result = try await HanlinAppleSpeechService().execute(request,
                input: inputs.first, progress: { event in
                if let progress, let encoded = try? Self.appleJSON(event) { await progress(encoded) }
            })
            return try Self.appleJSON(result)
        }
        if inputFamily == "speechSynthesis" {
            let request = try HanlinAppleSpeechSynthesisHostRequest.decode(operationID: operationID,
                parametersJSON: parametersJSON, inputCount: inputs.count)
            return try await executeSpeechSynthesisRequest(request, context: context, progress: progress)
        }
        if inputFamily == "accessory_setup" {
            try requireCapability("bluetooth", in: context)
            let request = try Self.accessorySetupRequest(operationID: operationID,
                parametersJSON: parametersJSON, inputCount: inputs.count, budget: accessorySetupBudget)
            guard request.operation == .capabilities else {
                throw HanlinHostServiceError.invalidCallerContext(
                    "Accessory setup actions require the original visible NativeApp continuation.")
            }
            let facts = try await accessorySetupCapabilities(context: context)
            try requireAccessorySetupAuthority(operation: .capabilities, context: context)
            return String(decoding: try HanlinAppleJSONValueTransport.encodedDTOData(facts), as: UTF8.self)
        }
        if inputFamily == "bluetooth" {
            try requireCapability("bluetooth", in: context)
            let request = try Self.bluetoothRequest(operationID: operationID,
                parametersJSON: parametersJSON, inputCount: inputs.count)
            guard request.operation == .capabilities else {
                throw HanlinHostServiceError.invalidCallerContext(
                    "Bluetooth actions require the original visible NativeApp continuation.")
            }
            let result = try await bluetoothCapabilities(context: context)
            try requireBluetoothAuthority(operation: .capabilities, context: context)
            return String(decoding: try HanlinAppleJSONValueTransport.encodedDTOData(result), as: UTF8.self)
        }
        if inputFamily == "nfc" {
            try requireCapability("nfc", in: context)
            let request = try Self.nfcRequest(operationID: operationID,
                parametersJSON: parametersJSON, inputCount: inputs.count)
            guard request.operation == .capabilities else {
                throw HanlinHostServiceError.invalidCallerContext(
                    "NFC scanning requires the original visible NativeApp continuation.")
            }
            let result = try await nfcCapabilities(context: context)
            try requireNFCAuthority(operation: .capabilities, context: context)
            return String(decoding: try HanlinAppleJSONValueTransport.encodedDTOData(result), as: UTF8.self)
        }
        if inputFamily == "message_compose" {
            try requireCapability("message_compose", in: context)
            let request = try HanlinAppleMessageComposeHostRequest.decode(operationID: operationID,
                parametersJSON: parametersJSON)
            guard request.operation == .capabilities else {
                throw HanlinHostServiceError.invalidCallerContext(
                    "Message composition requires the original visible NativeApp continuation.")
            }
            #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(MessageUI)
            let result = await HanlinAppleMessageComposeService.capabilities()
            try Task.checkCancellation()
            try requireAppleOperation(operationID, context: context)
            try requireCapability("message_compose", in: context)
            return try Self.appleJSON(result)
            #else
            throw HanlinHostServiceError.invalidCallerContext("Native MessageUI is unavailable on this platform.")
            #endif
        }
        if inputFamily == "image" {
            // Direct typed dispatch already knows the authorized operation.
            // Bound its parameter string before any Data/JSON allocation here.
            try HanlinAppleImageInputBudget.standard.validateWireByteCount(parametersJSON.utf8.count)
        }
        if inputFamily == "vision" && !tracksVisionObject {
            // Tracking retains its original earlier typed Host decoder and route.
            try HanlinAppleVisionInputBudget.standard.validateWireByteCount(parametersJSON.utf8.count)
        }
        if inputFamily == "pdf" {
            // Typed dispatch knows the family before generic parameter parsing.
            try HanlinApplePDFInputBudget.standard.validateWireByteCount(parametersJSON.utf8.count)
        }
        if inputFamily == "contacts" {
            // Apply the original trusted Contacts policy before generic JSON parsing.
            try HanlinAppleContactsInputBudget.standard.validateWireByteCount(parametersJSON.utf8.count)
        }
        if inputFamily == "motion" {
            // Admit the known native family before generic parameter Data.
            try requireCapability("motion", in: context)
            try HanlinAppleMotionInputBudget.standard.validateWireByteCount(parametersJSON.utf8.count)
        }
        if inputFamily == "weather" {
            // Admit the registered native family before generic parameter Data.
            try requireCapability("weather", in: context)
            try HanlinAppleWeatherInputBudget.standard.validateWireByteCount(parametersJSON.utf8.count)
        }
        if inputFamily == "calendar" {
            // The original registered operation and authority are already known.
            // Admit its parameter bytes before generic Data and JSON parsing.
            try requireCapability("calendar", in: context)
            try HanlinAppleCalendarInputBudget.standard.validateWireByteCount(parametersJSON.utf8.count)
        }
        if inputFamily == "location" {
            // The registered native family supplies its trusted input policy.
            // Keep maps on its separate original contract.
            try requireCapability("location", in: context)
            try HanlinAppleLocationInputBudget.standard.validateWireByteCount(parametersJSON.utf8.count)
        }
        if inputFamily == "cloudkit" {
            // Reuse the original Cloud ceiling before generic parameter Data.
            // Container, collection and resource authority remain downstream.
            try requireCapability("cloud", in: context)
            try HanlinAppleCloudRequest.validateWireByteCount(parametersJSON.utf8.count)
        }
        if inputFamily == "music" {
            // Use the same trusted policy as direct native Music requests,
            // before generic parameter Data or canonical JSON is allocated.
            try requireCapability("music", in: context)
            try HanlinAppleMusicInputBudget.standard.validateWireByteCount(parametersJSON.utf8.count)
        }
        if inputFamily == "alarms" {
            // Admit the registered Alarm request with its original policy,
            // before generic parameter Data or canonical JSON is allocated.
            try requireCapability("alarms", in: context)
            try HanlinAppleAlarmInputBudget.standard.validateWireByteCount(parametersJSON.utf8.count)
        }
        if inputFamily == "maps" {
            // Apply the original MapKit request policy before generic parsing.
            // Native search, route and map output limits remain downstream.
            try requireCapability("maps", in: context)
            try HanlinAppleMapInputBudget.standard.validateWireByteCount(parametersJSON.utf8.count)
        }
        if inputFamily == "screen_capture" {
            // Admit the original capture request before generic parameter Data.
            // Session ownership and recording cleanup remain in the native route.
            try requireCapability("screen_capture", in: context)
            try HanlinAppleScreenCaptureInputBudget.standard.validateWireByteCount(parametersJSON.utf8.count)
        }
        if operationID == "notifications.schedule" {
            // Only scheduling uses this policy; read/removal operations retain
            // their original contracts. Admit before generic parameter Data.
            try HanlinAppleNotificationInputBudget.standard.validateWireByteCount(parametersJSON.utf8.count)
        }
        if inputFamily == "natural_language" {
            // The registered operation identifies the original policy before Data.
            try HanlinAppleNaturalLanguageInputBudget.standard.validateWireByteCount(parametersJSON.utf8.count)
        }
        if mediaOperation != nil || inputFamily == "media_intelligence" || inputFamily == "photos" {
            // Original typed resources determine the external-only wire branch.
            try HanlinAppleMediaInputBudget.standard.validateWireByteCount(
                parametersJSON.utf8.count, externalInputs: !inputs.isEmpty)
        }
        if inputFamily == "shazam" {
            // External audio can coexist with an inline custom catalog.
            try HanlinAppleMediaInputBudget.standard.validateWireByteCount(
                parametersJSON.utf8.count, externalInputs: false)
        }
        let data = Data(parametersJSON.utf8)
        guard case var .object(parameters) = try HanlinJSONValue.decodeCanonicalJSON(data, limits: .unbounded) else {
            throw HanlinHostServiceError.invalidRequest("Apple API parameters must be a JSON object.")
        }
        if operationID.hasPrefix("screen_capture.") {
            try requireCapability("screen_capture", in: context)
            let action = String(operationID.dropFirst("screen_capture.".count))
            if let supplied = parameters["operation"], supplied != .string(action) {
                throw HanlinHostServiceError.invalidRequest("Screen operationID and operation parameter disagree.")
            }
            parameters["operation"] = .string(action)
            let json = String(decoding: try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded), as: UTF8.self)
            return try await executeScreenCaptureRequest(HanlinScreenCaptureRequest.decode(json), context: context)
        }
        if operationID.hasPrefix("tabular.") {
            try requireCapability("tabular", in: context)
            let binding = try HanlinAppleTabularHostRequest.decode(operationID: operationID,
                parametersJSON: parametersJSON, inputCount: inputs.count)
            let result = try await HanlinAppleTabularService().execute(binding.request,
                input: binding.inputIndex.map { inputs[$0] },
                rightInput: binding.rightInputIndex.map { inputs[$0] })
            try Task.checkCancellation()
            try requireAppleOperation(operationID, context: context)
            try requireCapability("tabular", in: context)
            return try Self.appleJSON(result)
        }
        if operationID.hasPrefix("cloudkit.") {
            try requireCapability("cloud", in: context)
            return try await executeCloudOperation(operationID: operationID,
                parametersJSON: parametersJSON, inputs: inputs, context: context)
        }
        if operationID.hasPrefix("music.") {
            try requireCapability("music", in: context)
            let action = String(operationID.dropFirst("music.".count))
            if let supplied = parameters["operation"], supplied != .string(action) {
                throw HanlinHostServiceError.invalidRequest("Music operationID and operation parameter disagree.")
            }
            parameters["operation"] = .string(action)
            let json = String(decoding: try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded), as: UTF8.self)
            let request = try HanlinMusicRequest.decode(json)
            if request.operation == .requestAuthorization, !context.canPresentUI {
                throw HanlinHostServiceError.invalidCallerContext("Music authorization requires the original active application UI context.")
            }
            let result = try await HanlinAppleMusicService().execute(request)
            return String(decoding: try HanlinAppleJSONValueTransport.encodedDTOData(result), as: UTF8.self)
        }
        if operationID.hasPrefix("shazam.") {
            try requireCapability("shazam", in: context)
            let action = String(operationID.dropFirst("shazam.".count))
            if let supplied = parameters["operation"], supplied != .string(action) {
                throw HanlinHostServiceError.invalidRequest("Shazam operationID and operation parameter disagree.")
            }
            parameters["operation"] = .string(action)
            let json = String(decoding: try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded), as: UTF8.self)
            let request = try HanlinShazamRequest.decode(json, externalAudioProvided: !inputs.isEmpty)
            if request.usesNetwork { try requireCapability("network", in: context) }
            return try await Self.appleJSON(HanlinAppleShazamService().execute(request, input: inputs.first))
        }
        if operationID.hasPrefix("media_intelligence.") {
            try requireCapability("media_intelligence", in: context)
            let action = String(operationID.dropFirst("media_intelligence.".count))
            if let supplied = parameters["operation"], supplied != .string(action) {
                throw HanlinHostServiceError.invalidRequest("MediaIntelligence operationID and operation parameter disagree.")
            }
            parameters["operation"] = .string(action)
            let json = String(decoding: try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded), as: UTF8.self)
            let request = try HanlinMediaIntelligenceRequest.decode(json, externalVideoProvided: !inputs.isEmpty)
            return try await Self.appleJSON(HanlinAppleMediaIntelligenceService().execute(request, input: inputs.first))
        }
        if operationID.hasPrefix("music_understanding.") {
            try requireCapability("music_understanding", in: context)
            let action = String(operationID.dropFirst("music_understanding.".count))
            if let supplied = parameters["operation"], supplied != .string(action) {
                throw HanlinHostServiceError.invalidRequest("MusicUnderstanding operationID and operation parameter disagree.")
            }
            parameters["operation"] = .string(action)
            let json = String(decoding: try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded), as: UTF8.self)
            let request = try HanlinMusicUnderstandingRequest.decode(json, externalAudioProvided: !inputs.isEmpty)
            return try await Self.appleJSON(HanlinAppleMusicUnderstandingService().execute(request, input: inputs.first))
        }
        if operationID.hasPrefix("image.") {
            try requireCapability("image", in: context)
            let action = String(operationID.dropFirst("image.".count))
            if let supplied = parameters["operation"], supplied != .string(action) {
                throw HanlinHostServiceError.invalidRequest("Image operationID and operation parameter disagree.")
            }
            parameters["operation"] = .string(action)
            // The existing ordered, host-authorized resource channel carries
            // primary image first (when not inline), then zero-based overlays.
            // No JSON path, file URL or model-supplied identity grants access.
            let usesImage = action == "metadata" || action == "render"
            let primary = usesImage && parameters["imageBase64"] == nil ? inputs.first : nil
            let overlays = primary == nil ? inputs : Array(inputs.dropFirst())
            let json = String(decoding: try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded), as: UTF8.self)
            let request = try HanlinImageOperationRequest.decode(json, externalImageProvided: primary != nil,
                externalOverlayCount: overlays.count)
            return try await Self.appleJSON(HanlinAppleImageService().execute(request, input: primary, overlayInputs: overlays))
        }
        if operationID.hasPrefix("health.") {
            try requireCapability("health", in: context)
            let action = String(operationID.dropFirst("health.".count))
            if let supplied = parameters["operation"], supplied != .string(action) {
                throw HanlinHostServiceError.invalidRequest("Health operationID and operation parameter disagree.")
            }
            parameters["operation"] = .string(action)
            let json = String(decoding: try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded), as: UTF8.self)
            let result = try await executeHealthRequest(HanlinHealthRequest.decode(json), context: context, progress: { event in
                if let progress, let encoded = try? Self.appleJSON(event) { await progress(encoded) }
            })
            return try Self.appleJSON(result)
        }
        if operationID.hasPrefix("motion.") {
            try requireCapability("motion", in: context)
            let action = String(operationID.dropFirst("motion.".count))
            if let supplied = parameters["operation"], supplied != .string(action) {
                throw HanlinHostServiceError.invalidRequest("Motion operationID and operation parameter disagree.")
            }
            parameters["operation"] = .string(action)
            let json = String(decoding: try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded), as: UTF8.self)
            let result = try await HanlinAppleMotionService().execute(HanlinMotionRequest.decode(json), progress: { event in
                if let progress, let encoded = try? Self.appleJSON(event) { await progress(encoded) }
            })
            return try Self.appleJSON(result)
        }
        if let operation = mediaOperation {
            try requireCapability("media", in: context)
            if let supplied = parameters["operation"], supplied != .string(operation.rawValue) {
                throw HanlinHostServiceError.invalidRequest("Media operationID and operation parameter disagree.")
            }
            parameters["operation"] = .string(operation.rawValue)
            let json = String(decoding: try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded), as: UTF8.self)
            let request = try HanlinMediaRequest.decode(json, externalInputCount: inputs.isEmpty ? nil : inputs.count)
            return try await executeMediaRequest(request, inputs: inputs, context: context, progress: progress)
        }
        if operationID.hasPrefix("calendar.") {
            try requireCapability("calendar", in: context)
            let action = String(operationID.dropFirst("calendar.".count))
            if let supplied = parameters["operation"], supplied != .string(action) {
                throw HanlinHostServiceError.invalidRequest("Calendar operationID and operation parameter disagree.")
            }
            parameters["operation"] = .string(action)
            let json = String(decoding: try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded), as: UTF8.self)
            let request = try HanlinCalendarOperationRequest.decode(json)
            let service = await MainActor.run { HanlinAppleCalendarService() }
            // The existing service owns validation, permissions, stable IDs and
            // commit receipts. Do not replace its acknowledged write on cancellation.
            return try await service.execute(request).modelText
        }
        if operationID.hasPrefix("contacts.") {
            try requireCapability("contacts", in: context)
            let action = String(operationID.dropFirst("contacts.".count))
            if let supplied = parameters["operation"], supplied != .string(action) {
                throw HanlinHostServiceError.invalidRequest("Contact operationID and operation parameter disagree.")
            }
            parameters["operation"] = .string(action)
            let json = String(decoding: try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded), as: UTF8.self)
            let request = try HanlinContactOperationRequest.decode(json)
            let result = try await contactsService.execute(request)
            return try Self.appleJSON(result)
        }
        if operationID.hasPrefix("maps.") || operationID.hasPrefix("location.") {
            let family = operationID.hasPrefix("maps.") ? "maps" : "location"
            try requireCapability(family, in: context)
            let action = String(operationID.dropFirst(family.count + 1))
            if let supplied = parameters["operation"], supplied != .string(action) {
                throw HanlinHostServiceError.invalidRequest("Apple operationID and operation parameter disagree.")
            }
            parameters["operation"] = .string(action)
            let json = String(decoding: try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded), as: UTF8.self)
            if family == "maps" {
                let service = await MainActor.run { HanlinAppleMapsService() }
                let result = try await service.execute(HanlinMapOperationRequest.decode(json))
                return try Self.appleJSON(result)
            }
            let service = await MainActor.run { HanlinAppleLocationService() }
            let result = try await service.execute(HanlinLocationOperationRequest.decode(json))
            return try Self.appleJSON(result)
        }
        if operationID.hasPrefix("translation.") {
            try requireCapability("translation", in: context)
            let action = String(operationID.dropFirst("translation.".count))
            if let supplied = parameters["operation"], supplied != .string(action) {
                throw HanlinHostServiceError.invalidRequest("Apple operationID and operation parameter disagree.")
            }
            parameters["operation"] = .string(action)
            let json = String(decoding: try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded), as: UTF8.self)
            // Interactive sessions are supplied by executeTranslation on the
            // existing NativeApp host; this headless route never opens a window.
            let result = try await HanlinAppleTranslationService().execute(HanlinTranslationRequest.decode(json), progress: { event in
                if let progress, let encoded = try? Self.appleJSON(event) { await progress(encoded) }
            })
            return try Self.appleJSON(result)
        }
        if operationID.hasPrefix("sound_analysis.") {
            try requireCapability("sound_analysis", in: context)
            let action = String(operationID.dropFirst("sound_analysis.".count))
            if let supplied = parameters["operation"], supplied != .string(action) {
                throw HanlinHostServiceError.invalidRequest("SoundAnalysis operationID and operation parameter disagree.")
            }
            parameters["operation"] = .string(action)
            let json = String(decoding: try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded), as: UTF8.self)
            let result = try await HanlinAppleSoundAnalysisService().execute(
                HanlinSoundAnalysisRequest.decode(json, externalAudioProvided: !inputs.isEmpty),
                input: inputs.first, progress: { event in
                if let progress, let encoded = try? Self.appleJSON(event) { await progress(encoded) }
            })
            return try Self.appleJSON(result)
        }
        if operationID.hasPrefix("photos.") {
            try requireCapability("photos", in: context)
            let action = String(operationID.dropFirst("photos.".count))
            if let supplied = parameters["operation"], supplied != .string(action) {
                throw HanlinHostServiceError.invalidRequest("Photos operationID and operation parameter disagree.")
            }
            parameters["operation"] = .string(action)
            let json = String(decoding: try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded), as: UTF8.self)
            let result = try await HanlinApplePhotosService().execute(
                HanlinPhotosOperationRequest.decode(json, externalInputCount: inputs.count), inputs: inputs)
            return try Self.appleJSON(result)
        }
        if operationID.hasPrefix("natural_language.") {
            try requireCapability("natural_language", in: context)
            let action = String(operationID.dropFirst("natural_language.".count))
            if let supplied = parameters["operation"], supplied != .string(action) {
                throw HanlinHostServiceError.invalidRequest("NaturalLanguage operationID and operation parameter disagree.")
            }
            parameters["operation"] = .string(action)
            let json = String(decoding: try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded), as: UTF8.self)
            let result = try await HanlinAppleNaturalLanguageService().execute(HanlinNaturalLanguageRequest.decode(json))
            return try Self.appleJSON(result)
        }
        if operationID.hasPrefix("pdf.") {
            try requireCapability("pdf", in: context)
            let action = String(operationID.dropFirst("pdf.".count))
            if let supplied = parameters["operation"], supplied != .string(action) {
                throw HanlinHostServiceError.invalidRequest("PDF operationID and operation parameter disagree.")
            }
            parameters["operation"] = .string(action)
            let json = String(decoding: try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded), as: UTF8.self)
            let result = try await HanlinApplePDFService().execute(
                HanlinPDFOperationRequest.decode(json, externalInputCount: inputs.count), inputs: inputs)
            return try Self.appleJSON(result)
        }
        if operationID.hasPrefix("vision.") {
            try requireCapability("vision", in: context)
            let action = String(operationID.dropFirst("vision.".count))
            if let supplied = parameters["operation"], supplied != .string(action) {
                throw HanlinHostServiceError.invalidRequest("Vision operationID and operation parameter disagree.")
            }
            parameters["operation"] = .string(action)
            let json = String(decoding: try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded), as: UTF8.self)
            let result = try await HanlinAppleVisionService().execute(
                HanlinVisionOperationRequest.decode(json, externalImageProvided: !inputs.isEmpty,
                    externalComparisonProvided: comparisonInput != nil),
                input: inputs.first, comparisonInput: comparisonInput)
            return try Self.appleJSON(result)
        }
        if operationID.hasPrefix("alarms.") {
            try requireCapability("alarms", in: context)
            let action = String(operationID.dropFirst("alarms.".count))
            if let supplied = parameters["operation"], supplied != .string(action) {
                throw HanlinHostServiceError.invalidRequest("Alarm operationID and operation parameter disagree.")
            }
            parameters["operation"] = .string(action)
            let json = String(decoding: try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded), as: UTF8.self)
            let request = try HanlinAlarmOperationRequest.decode(json)
            let result = try await HanlinAppleAlarmService.shared.execute(request)
            return try Self.appleJSON(result)
        }
        if operationID.hasPrefix("weather.") {
            try requireCapability("weather", in: context)
            let action = String(operationID.dropFirst("weather.".count))
            if let supplied = parameters["operation"], supplied != .string(action) {
                throw HanlinHostServiceError.invalidRequest("Weather operationID and operation parameter disagree.")
            }
            parameters["operation"] = .string(action)
            let json = String(decoding: try HanlinJSONValue.object(parameters).canonicalJSONData(limits: .unbounded), as: UTF8.self)
            let result = try await weatherService.execute(HanlinWeatherOperationRequest.decode(json))
            // Preserve the native historical/baseline/metadata Date values
            // through the original DTO codec, including fractional seconds.
            return String(decoding: try HanlinAppleJSONValueTransport.encodedDTOData(result), as: UTF8.self)
        }
        switch operationID {
        case "system.information":
            guard parameters.isEmpty else { throw HanlinHostServiceError.invalidRequest("system.information takes no parameters.") }
            return try await Self.appleJSON(HanlinAppleSystemService.information())
        case "notifications.authorization_status", "notifications.request_authorization",
             "notifications.pending", "notifications.delivered", "notifications.schedule",
             "notifications.remove_pending", "notifications.remove_delivered":
            try requireCapability("notifications", in: context)
            let service = HanlinAppleNotificationService()
            switch operationID {
            case "notifications.authorization_status":
                guard parameters.isEmpty else { throw HanlinHostServiceError.invalidRequest("This notification operation takes no parameters.") }
                return try await Self.appleJSON(service.authorizationStatus())
            case "notifications.request_authorization":
                guard parameters.isEmpty else { throw HanlinHostServiceError.invalidRequest("This notification operation takes no parameters.") }
                let granted = try await service.requestAuthorization()
                return try Self.appleJSON(granted)
            case "notifications.pending":
                guard parameters.isEmpty else { throw HanlinHostServiceError.invalidRequest("This notification operation takes no parameters.") }
                return try await Self.appleJSON(service.pending())
            case "notifications.delivered":
                guard parameters.isEmpty else { throw HanlinHostServiceError.invalidRequest("This notification operation takes no parameters.") }
                return try await Self.appleJSON(service.delivered())
            case "notifications.schedule":
                let request = try HanlinAppleNotificationScheduleRequest.decode(parametersJSON)
                let receipt = try await service.scheduleWithReceipt(request.notification)
                return try Self.appleJSON(receipt)
            default:
                guard Set(parameters.keys) == ["ids"] else {
                    throw HanlinHostServiceError.invalidRequest("Notification removal requires only ids.")
                }
                let request = try JSONDecoder().decode(AppleIdentifierRequest.self, from: data)
                guard !request.ids.isEmpty, request.ids.allSatisfy({ !$0.isEmpty }) else {
                    throw HanlinHostServiceError.invalidRequest("Notification ids must be nonempty strings.")
                }
                let receipt: HanlinAppleMutationReceipt
                if operationID == "notifications.remove_pending" {
                    receipt = try await service.removePendingWithReceipt(ids: request.ids)
                } else {
                    receipt = try await service.removeDeliveredWithReceipt(ids: request.ids)
                }
                return try Self.appleJSON(receipt)
            }
        default:
            throw HanlinHostServiceError.unsupportedByPlatform("This catalog operation has no installed host binding: \(operationID)")
        }
    }

    nonisolated func requireAppleOperation(_ operationID: String, context: HanlinHostCallContext) throws {
        guard context.allowsAppleAPI, context.appleOperationIDs?.contains(operationID) ?? true else {
            throw HanlinHostServiceError.capabilityNotGranted(operationID)
        }
        guard HanlinAppleCapabilityCatalog.descriptor(for: operationID) != nil else {
            throw HanlinHostServiceError.invalidRequest("Unknown Apple API operation: \(operationID)")
        }
    }

    private nonisolated static func appleJSON<T: Encodable>(_ value: T) throws -> String {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }
}

private struct AppleInvocationHeader: Decodable {
    let operationID: String
    let schemaRevision: Int?
}

private struct AppleIdentifierRequest: Decodable {
    let ids: [String]
}
