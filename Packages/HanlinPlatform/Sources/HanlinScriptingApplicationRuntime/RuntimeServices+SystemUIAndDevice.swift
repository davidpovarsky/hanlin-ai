import Foundation

public enum HanlinScriptingSystemUIRequest: Sendable {
    case pickFiles(
        allowsMultipleSelection: Bool,
        shouldShowFileExtensions: Bool,
        contentTypeIdentifiers: [String],
        initialDirectory: URL?
    )
    case pickDirectory(initialDirectory: URL?)
    case exportFiles(urls: [URL], initialDirectory: URL?)
    case previewURLs([URL])
    case previewText(String)
    case previewImage(Data)
    case pickPhotos(limit: Int)
    case takePhoto
    case dialog(HanlinScriptingDialogRequest)
    case editor(HanlinScriptingEditorRequest)
    case safari(url: URL, fullscreen: Bool)
}

public struct HanlinScriptingEditorRequest: Sendable {
    public let content: String
    public let fileExtension: String
    public let readOnly: Bool
    public let navigationTitle: String?
    public let fullscreen: Bool

    public init(
        content: String,
        fileExtension: String,
        readOnly: Bool,
        navigationTitle: String? = nil,
        fullscreen: Bool = false
    ) {
        self.content = content
        self.fileExtension = fileExtension
        self.readOnly = readOnly
        self.navigationTitle = navigationTitle
        self.fullscreen = fullscreen
    }
}

public enum HanlinScriptingDialogKind: String, Equatable, Sendable {
    case alert
    case confirm
    case prompt
    case actionSheet
}

public struct HanlinScriptingDialogAction: Sendable {
    public let label: String
    public let destructive: Bool

    public init(label: String, destructive: Bool = false) {
        self.label = label
        self.destructive = destructive
    }
}

public struct HanlinScriptingDialogRequest: Sendable {
    public let kind: HanlinScriptingDialogKind
    public let title: String?
    public let message: String?
    public let confirmLabel: String?
    public let cancelLabel: String?
    public let defaultValue: String?
    public let placeholder: String?
    public let obscureText: Bool
    public let selectAll: Bool
    public let keyboardType: String?
    public let cancelButton: Bool
    public let actions: [HanlinScriptingDialogAction]

    public init(
        kind: HanlinScriptingDialogKind,
        title: String? = nil,
        message: String? = nil,
        confirmLabel: String? = nil,
        cancelLabel: String? = nil,
        defaultValue: String? = nil,
        placeholder: String? = nil,
        obscureText: Bool = false,
        selectAll: Bool = false,
        keyboardType: String? = nil,
        cancelButton: Bool = true,
        actions: [HanlinScriptingDialogAction] = []
    ) {
        self.kind = kind
        self.title = title
        self.message = message
        self.confirmLabel = confirmLabel
        self.cancelLabel = cancelLabel
        self.defaultValue = defaultValue
        self.placeholder = placeholder
        self.obscureText = obscureText
        self.selectAll = selectAll
        self.keyboardType = keyboardType
        self.cancelButton = cancelButton
        self.actions = actions
    }
}

public enum HanlinScriptingSystemUIResult: Sendable {
    case urls([URL])
    case images([Data])
    case image(Data?)
    case boolean(Bool)
    case text(String?)
    case index(Int?)
    case completed
}

public typealias HanlinScriptingSystemUILoader = @MainActor @Sendable (
    HanlinScriptingSystemUIRequest
) async throws -> HanlinScriptingSystemUIResult

public typealias HanlinScriptingImageJPEGEncoder = @MainActor @Sendable (
    _ encodedImage: Data,
    _ compressionQuality: Double
) throws -> Data

public enum HanlinScriptingUnavailableImageJPEGEncoder {
    public static func encode(_ encodedImage: Data, compressionQuality: Double) throws -> Data {
        _ = encodedImage
        _ = compressionQuality
        throw HanlinScriptingNativeError(
            name: "Error",
            code: "image_codec_unavailable",
            message: "Image encoding is unavailable."
        )
    }
}

public enum HanlinScriptingUnavailableSystemUILoader {
    public static func load(_ request: HanlinScriptingSystemUIRequest) async throws -> HanlinScriptingSystemUIResult {
        _ = request
        throw HanlinScriptingNativeError(
            name: "Error",
            code: "system_ui_unavailable",
            message: "The requested system UI is unavailable."
        )
    }
}

public struct HanlinScriptingDeviceSnapshot: Hashable, Sendable {
    public struct Screen: Hashable, Sendable {
        public let width: Double
        public let height: Double
        public let scale: Double

        public init(width: Double, height: Double, scale: Double) {
            self.width = width
            self.height = height
            self.scale = scale
        }
    }

    public let model: String
    public let localizedModel: String
    public let systemVersion: String
    public let systemName: String
    public let isiPad: Bool
    public let isiPhone: Bool
    public let screen: Screen
    public let batteryState: String
    public let batteryLevel: Double
    public let proximityState: Bool
    public let orientation: String
    public let colorScheme: String
    public let isiOSAppOnMac: Bool
    public let systemLocale: String
    public let preferredLanguages: [String]
    public let systemLanguageTag: String
    public let systemLanguageCode: String
    public let systemCountryCode: String?
    public let systemScriptCode: String?

    public init(
        model: String,
        localizedModel: String,
        systemVersion: String,
        systemName: String,
        isiPad: Bool,
        isiPhone: Bool,
        screen: Screen,
        batteryState: String,
        batteryLevel: Double,
        proximityState: Bool,
        orientation: String,
        colorScheme: String,
        isiOSAppOnMac: Bool,
        systemLocale: String,
        preferredLanguages: [String],
        systemLanguageTag: String,
        systemLanguageCode: String,
        systemCountryCode: String? = nil,
        systemScriptCode: String? = nil
    ) {
        self.model = model
        self.localizedModel = localizedModel
        self.systemVersion = systemVersion
        self.systemName = systemName
        self.isiPad = isiPad
        self.isiPhone = isiPhone
        self.screen = screen
        self.batteryState = batteryState
        self.batteryLevel = batteryLevel
        self.proximityState = proximityState
        self.orientation = orientation
        self.colorScheme = colorScheme
        self.isiOSAppOnMac = isiOSAppOnMac
        self.systemLocale = systemLocale
        self.preferredLanguages = preferredLanguages
        self.systemLanguageTag = systemLanguageTag
        self.systemLanguageCode = systemLanguageCode
        self.systemCountryCode = systemCountryCode
        self.systemScriptCode = systemScriptCode
    }

    public static let unavailable = Self(
        model: "Unknown",
        localizedModel: "Unknown",
        systemVersion: "",
        systemName: "Unknown",
        isiPad: false,
        isiPhone: false,
        screen: .init(width: 0, height: 0, scale: 1),
        batteryState: "unknown",
        batteryLevel: -1,
        proximityState: false,
        orientation: "unknown",
        colorScheme: "light",
        isiOSAppOnMac: false,
        systemLocale: "und",
        preferredLanguages: [],
        systemLanguageTag: "und",
        systemLanguageCode: "und"
    )

    var nativeObject: [String: Any] {
        var object: [String: Any] = [
            "model": model,
            "localizedModel": localizedModel,
            "systemVersion": systemVersion,
            "systemName": systemName,
            "isiPad": isiPad,
            "isiPhone": isiPhone,
            "screen": ["width": screen.width, "height": screen.height, "scale": screen.scale],
            "batteryState": batteryState,
            "batteryLevel": batteryLevel,
            "proximityState": proximityState,
            "orientation": orientation,
            "isLandscape": orientation == "landscapeLeft" || orientation == "landscapeRight",
            "isPortrait": orientation == "portrait" || orientation == "portraitUpsideDown",
            "isFlat": orientation == "faceUp" || orientation == "faceDown",
            "colorScheme": colorScheme,
            "isiOSAppOnMac": isiOSAppOnMac,
            "systemLocale": systemLocale,
            "preferredLanguages": preferredLanguages,
            "systemLocales": preferredLanguages,
            "systemLanguageTag": systemLanguageTag,
            "systemLanguageCode": systemLanguageCode,
        ]
        if let systemCountryCode { object["systemCountryCode"] = systemCountryCode }
        if let systemScriptCode { object["systemScriptCode"] = systemScriptCode }
        return object
    }
}
