import Foundation

/// Native observations are distinct from implementation, host binding and profile
/// permission. These values never assert that an operation has executed.
public struct HanlinAppleCapabilityRuntimeObservation: Codable, Sendable {
    public let observedAt: Date
    public let authorization: [String: String]
    public let requirements: [String: String]
    public let notes: [String]

    public init(observedAt: Date, authorization: [String: String] = [:],
                requirements: [String: String] = [:], notes: [String] = []) {
        self.observedAt = observedAt; self.authorization = authorization
        self.requirements = requirements; self.notes = notes
    }
}

extension HanlinAppleCapabilityCatalog {
    /// Reads only nonprompt native status APIs. Host adapters separately decorate
    /// actual consumer bindings and caller/profile scope. The CLI exports static
    /// operations and never calls this method.
    @MainActor
    public static func liveSnapshot(_ query: HanlinAppleCapabilityQuery = .init()) async throws -> [HanlinAppleCapabilityDescriptor] {
        try Task.checkCancellation()
        var records = search(query)
        let families = Set(records.map(\.family))
        let appBundle = ["app", "appex"].contains(Bundle.main.bundleURL.pathExtension.lowercased())
        var permissions: [String: [String: String]] = [:]
        let motionCapabilities = families.contains("motion") ? HanlinAppleMotionService.capabilities() : nil
        if let motionCapabilities {
            permissions["motion"] = Dictionary(uniqueKeysWithValues: motionCapabilities.sensors.map {
                ($0.sensor.rawValue, $0.authorization.rawValue)
            })
        }
        #if os(iOS)
        if appBundle {
            if families.contains("calendar") {
                let value = HanlinAppleCalendarService.authorizationStatus()
                permissions["calendar"] = ["event": value.event, "reminder": value.reminder]
            }
            if families.contains("contacts") {
                permissions["contacts"] = ["contacts": HanlinAppleContactsService.authorizationStatus]
            }
            if families.contains("location") {
                let value = HanlinAppleLocationService().authorizationStatus()
                permissions["location"] = ["location": value.authorizationStatus,
                                           "accuracy": value.accuracyAuthorization,
                                           "servicesEnabled": String(value.locationServicesEnabled)]
            }
            #if !targetEnvironment(macCatalyst) && canImport(AlarmKit)
            if families.contains("alarms") {
                permissions["alarms"] = ["alarms": HanlinAppleAlarmService.authorizationStatus]
            }
            #endif
            if families.contains("notifications") {
                try Task.checkCancellation()
                let value = await HanlinAppleNotificationService().authorizationStatus()
                permissions["notifications"] = [
                    "notifications": value.authorizationStatus, "alertSetting": value.alertSetting,
                    "badgeSetting": value.badgeSetting, "soundSetting": value.soundSetting,
                    "notificationCenterSetting": value.notificationCenterSetting,
                    "lockScreenSetting": value.lockScreenSetting, "timeSensitiveSetting": value.timeSensitiveSetting
                ]
            }
        }
        #elseif canImport(Contacts)
        if appBundle && families.contains("contacts") {
            permissions["contacts"] = ["contacts": HanlinAppleContactsService.authorizationStatus]
        }
        #endif
        #if canImport(Photos)
        if appBundle && families.contains("photos") {
            permissions["photos"] = ["readWrite": HanlinApplePhotosService.authorizationStatus(for: .readWrite),
                                     "addOnly": HanlinApplePhotosService.authorizationStatus(for: .addOnly)]
        }
        #endif
        #if canImport(Speech) && canImport(AVFoundation)
        if appBundle && families.contains("speech") {
            permissions["speech"] = ["legacy": HanlinAppleSpeechService.authorizationStatus()]
        }
        #endif
        try Task.checkCancellation()
        let observedAt = Date()
        for index in records.indices {
            var entry = records[index]
            let authorization = permissions[entry.family] ?? [:]
            var requirements = ["applicationContext": appBundle ? "present" : "absent"]
            for key in entry.usageDescriptions {
                requirements[key] = usageDescriptionPresent(key) ? "present" : "missing"
            }
            for entitlement in entry.requiredEntitlements {
                requirements[entitlement] = "notInspected"
            }
            var notes: [String] = []
            switch entry.family {
            case "system":
                entry.runtimeAvailability = "available"
            case "health":
                #if os(iOS)
                let health = HanlinAppleHealthService.capabilities()
                requirements["healthDataAvailable"] = String(health.healthDataAvailable)
                requirements["readAuthorization"] = "notDisclosed"
                if ["health.capabilities", "health.types"].contains(entry.operationID) {
                    entry.runtimeAvailability = "available"
                } else if !health.healthDataAvailable {
                    entry.runtimeAvailability = "unavailable"
                } else if entry.operationID == "health.request_authorization" {
                    entry.runtimeAvailability = healthAuthorizationAvailability(
                        healthDataAvailable: health.healthDataAvailable,
                        applicationContext: health.applicationContext,
                        readUsageDescriptionPresent: health.readUsageDescriptionPresent,
                        writeUsageDescriptionPresent: health.writeUsageDescriptionPresent == true)
                    requirements["foregroundApplication"] = "evaluatedPerRequest"
                    requirements["usageDescriptionsForExplicitTypeSets"] = "evaluatedPerRequest"
                } else if ["health.write_samples", "health.delete_own_samples"].contains(entry.operationID) {
                    entry.runtimeAvailability = "unknown"
                    requirements["currentNativeSharingAuthorizationForEveryType"] = "evaluatedPerRequest"
                    if entry.operationID == "health.delete_own_samples" {
                        requirements["exactNativeIDsAndCurrentAppOwnership"] = "evaluatedPerRequest"
                    }
                } else { entry.runtimeAvailability = "unknown" }
                #else
                entry.runtimeAvailability = "unsupported"
                #endif
                notes.append("This shared Health implementation targets iOS. Discovery does not query records or request permission. Read authorization is not disclosed; explicit review sets and current Host context are evaluated by the operation. Supported sample writes and exact app-owned deletions require current native sharing authorization for every type; capability metadata and completed authorization requests do not grant it. Inability to present authorization UI is not a native mutation prohibition. Existing WidgetScript Health exports remain read-only. WorkoutKit scheduling is not exposed.")
            case "motion":
                if let motionCapabilities {
                    requirements["platform"] = motionCapabilities.platform
                    for sensor in motionCapabilities.sensors {
                        requirements[sensor.sensor.rawValue + "Hardware"] = sensor.availability
                    }
                    if ["motion.capabilities", "motion.authorization_status"].contains(entry.operationID) {
                        // Discovery itself works even when the data APIs are unsupported.
                        entry.runtimeAvailability = "available"
                    } else if motionCapabilities.sensors.allSatisfy({ $0.availability == "unsupportedByPlatform" }) {
                        entry.runtimeAvailability = "unsupported"
                    } else if !motionCapabilities.usageDescriptionPresent {
                        entry.runtimeAvailability = "unavailable"
                    } else if entry.operationID == "motion.query_pedometer",
                              let pedometer = motionCapabilities.availability(for: .pedometer) {
                        if pedometer.availability != "available" { entry.runtimeAvailability = "unavailable" }
                        else {
                            switch pedometer.authorization {
                            case .authorized: entry.runtimeAvailability = "available"
                            case .denied: entry.runtimeAvailability = "denied"
                            case .restricted: entry.runtimeAvailability = "restricted"
                            case .notDetermined: entry.runtimeAvailability = "permissionRequired"
                            default: entry.runtimeAvailability = "unknown"
                            }
                        }
                    } else {
                        entry.runtimeAvailability = "unknown"
                        requirements["selectedSensorAndReferenceFrame"] = "evaluatedPerRequest"
                    }
                }
                notes.append("Motion discovery does not start sensors or request permission. Hardware, native authorization, host configuration and the selected sensor/frame remain separate. Raw sensor authorization has no public status getter; macOS device-sensor APIs are unsupported.")
            case "maps":
                #if os(iOS)
                entry.runtimeAvailability = ["maps.map_url", "maps.categories"].contains(entry.operationID) ? "available" : "unknown"
                if entry.runtimeAvailability == "unknown" {
                    notes.append("MapKit network availability and service throttling are determined by the requested operation; discovery makes no network request.")
                }
                #else
                entry.runtimeAvailability = "unsupported"
                notes.append("This shared MapKit service implementation currently targets iOS.")
                #endif
            case "pdf":
                #if canImport(PDFKit) && canImport(ImageIO)
                entry.runtimeAvailability = "available"
                notes.append("PDFKit is present; caller artifact authorization, document passwords, PDF permissions and resource availability are evaluated for the requested document.")
                #else
                entry.runtimeAvailability = "unsupported"
                #endif
            case "vision":
                #if canImport(Vision)
                entry.runtimeAvailability = ["vision.supported_languages", "vision.supported_symbologies"].contains(entry.operationID) ? "available" : "unknown"
                notes.append("Vision analysis requires a valid authorized image and a supported native request/model. Discovery does not execute an image-analysis model.")
                #else
                entry.runtimeAvailability = "unsupported"
                #endif
            case "photos":
                #if canImport(Photos)
                requirements["NSPhotoLibraryUsageDescription"] = usageDescriptionPresent("NSPhotoLibraryUsageDescription") ? "present" : "missing"
                requirements["NSPhotoLibraryAddUsageDescription"] = usageDescriptionPresent("NSPhotoLibraryAddUsageDescription") ? "present" : "missing"
                if entry.operationID == "photos.authorization_status" {
                    entry.runtimeAvailability = appBundle ? "available" : "unknown"
                } else if entry.operationID == "photos.request_authorization" {
                    let host = Bundle.main.bundleURL.pathExtension.lowercased() == "app"
                    let description = usageDescriptionPresent("NSPhotoLibraryUsageDescription") || usageDescriptionPresent("NSPhotoLibraryAddUsageDescription")
                    entry.runtimeAvailability = host && description ? "available" : "unavailable"
                } else if let state = authorization["readWrite"] {
                    entry.runtimeAvailability = permissionAvailability(state)
                    if entry.operationID == "photos.create_asset", authorization["addOnly"] == "authorized",
                       !["authorized", "limited"].contains(state) {
                        entry.runtimeAvailability = "limited"
                        notes.append("Only explicit accessLevel:addOnly asset creation is authorized; it cannot read created assets or add them to an existing album.")
                    }
                } else { entry.runtimeAvailability = "unknown" }
                notes.append("Photos readWrite and addOnly authorization are independent. The selected access level determines which usage description is required. Limited library access does not grant all assets or albums.")
                #else
                entry.runtimeAvailability = "unsupported"
                #endif
            case "media":
                #if canImport(AVFoundation) && canImport(CoreGraphics) && canImport(ImageIO) && canImport(Darwin)
                entry.runtimeAvailability = "unknown"
                requirements["authorizedInput"] = "evaluatedPerRequest"
                requirements["nativeMediaCompatibility"] = "evaluatedPerRequest"
                requirements["newOutputDestinations"] = "hostAuthorizedWhenRequested"
                notes.append("AVFoundation is present. Input readability, native codecs, preset/type compatibility and output scope are evaluated per request. Discovery starts no capture, playback or export.")
                #else
                entry.runtimeAvailability = "unsupported"
                #endif
            case "sound_analysis":
                #if canImport(SoundAnalysis) && canImport(AVFAudio)
                entry.runtimeAvailability = "unknown"
                requirements["nativeClassifier"] = "evaluatedPerRequest"
                requirements["microphone"] = "notAcquiredBySuppliedAudioAPI"
                notes.append("SoundAnalysis is present, but model construction/inference and authorized file or PCM availability are evaluated per request. Discovery never creates an audio engine or requests microphone permission.")
                #else
                entry.runtimeAvailability = "unsupported"
                #endif
            case "translation":
                #if canImport(Translation) && (os(iOS) || os(macOS))
                entry.runtimeAvailability = entry.operationID == "translation.supported_languages" ? "available" : "unknown"
                requirements["installedLanguagePair"] = "evaluatedPerRequest"
                requirements["nativeDownloadUI"] = "requiredOnlyForExplicitInteractiveSession"
                notes.append("Translation discovery does not download models or create UI. Actual language-pair installation and device support are read through the shared Translation service; interactive translation requires a system-supplied session.")
                #else
                entry.runtimeAvailability = "unsupported"
                #endif
            case "speech":
                #if canImport(Speech) && canImport(AVFoundation)
                requirements["legacySpeechAuthorization"] = authorization["legacy"] ?? "notInspected"
                requirements["microphone"] = "notAcquiredByFileAPI"
                if entry.operationID == "speech.authorization_status" {
                    entry.runtimeAvailability = appBundle ? "available" : "unknown"
                } else if entry.operationID == "speech.request_authorization" {
                    entry.runtimeAvailability = appBundle && usageDescriptionPresent("NSSpeechRecognitionUsageDescription") ? "available" : "unavailable"
                } else if ["speech.supported_locales", "speech.availability", "speech.asset_status", "speech.reserved_locales"].contains(entry.operationID) {
                    entry.runtimeAvailability = "available"
                } else { entry.runtimeAvailability = "unknown" }
                notes.append("SpeechAnalyzer model/hardware/locale and file availability are resolved per request. Legacy speech authorization is independent; file analysis never starts a microphone or downloads assets implicitly.")
                #else
                entry.runtimeAvailability = "unsupported"
                #endif
            case "natural_language":
                #if canImport(NaturalLanguage)
                let discoveryOrLocal = ["detect_language", "tokenize", "token_range", "available_tag_schemes", "embedding_info", "contextual_models", "gazetteer_compile", "gazetteer_lookup"]
                entry.runtimeAvailability = discoveryOrLocal.contains(String(entry.operationID.dropFirst("natural_language.".count))) ? "available" : "unknown"
                requirements["systemAuthorization"] = "notRequired"
                notes.append("Native model assets and language support are determined per request. Discovery does not download models or compute embeddings.")
                #else
                entry.runtimeAvailability = "unsupported"
                #endif
            case "weather":
                #if os(iOS)
                entry.runtimeAvailability = "unknown"
                notes.append("WeatherKit entitlement, provider authorization and regional availability require the real requested query; discovery does not query the weather provider.")
                #else
                entry.runtimeAvailability = "unsupported"
                #endif
            case "alarms":
                #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AlarmKit)
                if let state = authorization["alarms"] {
                    entry.runtimeAvailability = ["alarms.authorization_status", "alarms.request_authorization"].contains(entry.operationID) ? "available" : permissionAvailability(state)
                } else { entry.runtimeAvailability = "unknown" }
                requirements["AlarmKitCountdownWidget"] = "hostIntegrationRequired"
                notes.append("Countdown and snooze require the host's matching AlarmAttributes<HanlinAppleAlarmMetadata> Widget Extension configuration; this nonprompt probe does not verify rendered widgets.")
                #else
                entry.runtimeAvailability = "unsupported"
                #endif
            case "contacts":
                if let state = authorization["contacts"] {
                    entry.runtimeAvailability = entry.operationID == "contacts.authorization_status" ||
                        entry.operationID == "contacts.request_access" ? "available" : permissionAvailability(state)
                } else { entry.runtimeAvailability = "unknown" }
            case "calendar":
                #if os(iOS)
                if entry.operationID == "calendar.authorization_status" || entry.operationID == "calendar.request_access" {
                    entry.runtimeAvailability = appBundle ? "available" : "unknown"
                } else if let operation = HanlinCalendarOperation(rawValue: String(entry.operationID.dropFirst("calendar.".count))),
                          let entity = operation.authorizationEntityType, let state = authorization[entity] {
                    entry.runtimeAvailability = permissionAvailability(state)
                } else {
                    entry.runtimeAvailability = "unknown"
                    notes.append("Availability depends on the call's entity_type; event and reminder authorization are reported separately.")
                }
                #else
                entry.runtimeAvailability = "unsupported"
                #endif
            case "notifications":
                #if os(iOS)
                if let state = authorization["notifications"] {
                    entry.runtimeAvailability = entry.operationID == "notifications.schedule" ? permissionAvailability(state) : "available"
                } else { entry.runtimeAvailability = "unknown" }
                #else
                entry.runtimeAvailability = "unsupported"
                #endif
            case "location":
                #if os(iOS)
                if ["location.geocode_address", "location.reverse_geocode"].contains(entry.operationID) {
                    entry.runtimeAvailability = "unknown"
                    notes.append("Geocoding uses MapKit's network service without requesting user location.")
                } else if entry.operationID == "location.distance" {
                    entry.runtimeAvailability = "available"
                } else if entry.operationID == "location.authorization_status" || entry.operationID == "location.request_access" {
                    entry.runtimeAvailability = appBundle ? "available" : "unknown"
                } else if authorization["servicesEnabled"] == "false" {
                    entry.runtimeAvailability = "unavailable"
                } else if let state = authorization["location"] {
                    entry.runtimeAvailability = permissionAvailability(state)
                } else { entry.runtimeAvailability = "unknown" }
                if entry.operationID == "location.request_full_accuracy" {
                    notes.append("The requested purposeKey must exist in the host's temporary location usage descriptions.")
                }
                #else
                entry.runtimeAvailability = "unsupported"
                #endif
            default:
                entry.runtimeAvailability = "unknown"
            }
            if !appBundle && ["contacts", "calendar", "notifications", "location", "alarms", "photos", "speech"].contains(entry.family) {
                notes.append("Permission probes requiring a host application were skipped outside an app/extension bundle.")
            }
            if applyUsageDescriptionAvailability(to: &entry, requirements: requirements, appBundle: appBundle) {
                notes.append("A required host usage description is missing.")
            }
            if !authorization.isEmpty {
                notes.append("Availability reflects native authorization, not a completed operation or a guarantee that a specific item exists.")
            }
            entry.runtimeObservation = .init(observedAt: observedAt, authorization: authorization,
                                             requirements: requirements, notes: notes)
            records[index] = entry
        }
        return records
    }


    /// Request authorization evaluates its explicit read/write type sets in the
    /// native service. Discovery reports both description observations, but a
    /// read-only host need not declare a write purpose (or vice versa).
    static func healthAuthorizationAvailability(
        healthDataAvailable: Bool, applicationContext: String,
        readUsageDescriptionPresent: Bool, writeUsageDescriptionPresent: Bool
    ) -> String {
        healthDataAvailable && applicationContext == "application"
            && (readUsageDescriptionPresent || writeUsageDescriptionPresent)
            ? "unknown" : "unavailable"
    }

    /// The common footer must not turn an alternative Health usage requirement
    /// into a conjunction. It may only restrict the family's native result;
    /// it never promotes unavailable, unsupported or non-UI contexts.
    @discardableResult
    static func applyUsageDescriptionAvailability(
        to entry: inout HanlinAppleCapabilityDescriptor,
        requirements: [String: String], appBundle: Bool
    ) -> Bool {
        guard entry.mayRequestSystemPermission, entry.family != "photos",
              appBundle, entry.runtimeAvailability != "unsupported" else { return false }
        let healthAuthorization = entry.family == "health"
            && entry.operationID == "health.request_authorization"
        let alternatives = ["NSHealthShareUsageDescription", "NSHealthUpdateUsageDescription"]
        let missing = entry.usageDescriptions.contains { key in
            if healthAuthorization && alternatives.contains(key) {
                return !alternatives.contains { requirements[$0] == "present" }
            }
            return requirements[key] == "missing"
        }
        guard missing else { return false }
        entry.runtimeAvailability = "unavailable"
        return true
    }

    static func permissionAvailability(_ state: String) -> String {
        switch state {
        case "authorized", "full", "authorizedAlways", "authorizedWhenInUse", "provisional", "ephemeral": "available"
        case "limited": "limited"
        case "notDetermined", "not_determined", "write_only": "permissionRequired"
        case "denied": "denied"
        case "restricted": "restricted"
        default: "unknown"
        }
    }

    private static func usageDescriptionPresent(_ key: String) -> Bool {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) else { return false }
        if let text = value as? String { return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if let values = value as? [String: String] { return !values.isEmpty }
        return false
    }
}
