import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts

/// A reference to the original OpenUI program and its exact installed profile.
/// Version one is admitted only by the existing interactive Share surface.
public struct HanlinRichPresentationDescriptor: Codable, Hashable, Sendable {
    public let programRef: String
    public let programSHA256: String
    public let profileID: String
    public let profileVersion: Int
    public let resultStateKey: String
    public let allowedKinds: Set<HanlinNativePresentationKind>

    public init(programRef: String, programSHA256: String, profileID: String,
                profileVersion: Int, resultStateKey: String,
                allowedKinds: Set<HanlinNativePresentationKind> = [.share]) {
        self.programRef = programRef
        self.programSHA256 = programSHA256
        self.profileID = profileID
        self.profileVersion = profileVersion
        self.resultStateKey = resultStateKey
        self.allowedKinds = allowedKinds
    }

    public func validate() throws {
        try HanlinOpenUIPresentationMetadata(sourcePath: programRef,
            profileID: profileID, profileVersion: profileVersion,
            resultStateKey: resultStateKey).validate()
        guard allowedKinds == [.share] else { throw HanlinNativePresentationError.unavailable }
    }
}

public enum HanlinNativePresentationContentDescriptor: Hashable, Sendable {
    case widget(HanlinNativePresentationDescriptor)
    case openUI(HanlinRichPresentationDescriptor)

    public var programRef: String {
        switch self {
        case .widget(let descriptor): descriptor.programRef
        case .openUI(let descriptor): descriptor.programRef
        }
    }
    public var programSHA256: String {
        switch self {
        case .widget(let descriptor): descriptor.programSHA256
        case .openUI(let descriptor): descriptor.programSHA256
        }
    }
}

public struct HanlinPreparedRichPresentation: Sendable {
    public let request: HanlinNativePresentationRequest
    public let descriptor: HanlinRichPresentationDescriptor
    public let program: String
    public let revision: UInt64
    public let values: [String: HanlinValue]

    public init(request: HanlinNativePresentationRequest,
                descriptor: HanlinRichPresentationDescriptor, program: String,
                revision: UInt64, values: [String: HanlinValue]) {
        self.request = request
        self.descriptor = descriptor
        self.program = program
        self.revision = revision
        self.values = values
    }
}
