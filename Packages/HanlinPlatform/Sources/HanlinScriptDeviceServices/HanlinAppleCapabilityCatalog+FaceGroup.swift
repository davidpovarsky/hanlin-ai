import Foundation

extension HanlinAppleCapabilityCatalog {
    static var faceGroupOperations: [HanlinAppleCapabilityDescriptor] {
        let strings: [String: Any] = ["type": "array", "items": string]
        let identifiers: [String: Any] = ["type": "array", "minItems": 1, "uniqueItems": true,
            "items": ["type": "string", "minLength": 1]]
        let bounds = object(["x": number, "y": number, "width": number, "height": number,
                             "coordinateSpace": ["type": "string", "const": "native"]],
                            required: ["x", "y", "width", "height", "coordinateSpace"])
        let face = object(["faceID": string, "assetID": string, "entityID": string, "bounds": bounds],
                          required: ["faceID", "assetID", "bounds"])
        let faces: [String: Any] = ["type": "array", "items": face]
        let imageFaces = object(["assetID": string, "faces": faces], required: ["assetID", "faces"])
        let entityFaces = object(["entityID": string, "faces": faces], required: ["entityID", "faces"])
        let entityAssets = object(["entityID": string, "assetIDs": strings], required: ["entityID", "assetIDs"])
        let capability = object(["apiAvailable": boolean, "minimumOSVersion": string, "modelReadiness": string,
            "workingDirectoryRequirement": string, "nativeSessionPolicy": string, "newNativeSessionAvailable": boolean, "unavailableReason": string],
            required: ["apiAvailable", "minimumOSVersion", "modelReadiness", "workingDirectoryRequirement", "nativeSessionPolicy", "newNativeSessionAvailable"])
        let response = object(["operation": string, "capabilities": capability, "state": string, "acknowledged": boolean,
            "imageObservations": ["type": "array", "items": imageFaces], "faces": faces, "entityIDs": strings, "assetIDs": strings,
            "facesByEntity": ["type": "array", "items": entityFaces], "assetsByEntity": ["type": "array", "items": entityAssets],
            "warnings": strings], required: ["operation", "acknowledged", "warnings"])
        let titles: [HanlinFaceGroupOperation: (String, String)] = [
            .capabilities: ("Inspect the public native face grouping API", "בדיקת ממשק קיבוץ הפנים המקורי"),
            .state: ("Read native gallery processing state", "קריאת מצב עיבוד הגלריה המקורית"),
            .insertOrUpdateImages: ("Insert or update authorized native image assets", "הוספה או עדכון של תמונות מורשות"),
            .identifyImages: ("Analyze supplied images against the native gallery without inserting them", "ניתוח תמונות מול הגלריה המקורית ללא שמירתן"),
            .updateGroups: ("Update native face group assignments", "עדכון קבוצות הפנים המקוריות"),
            .allFaces: ("Read all native face observations", "קריאת כל ממצאי הפנים המקוריים"),
            .allEntities: ("Read all native group identifiers", "קריאת כל מזהי הקבוצות המקוריים"),
            .allAssets: ("Read all native image asset identifiers", "קריאת כל מזהי התמונות המקוריים"),
            .allFacesByEntity: ("Read native face observations by group", "קריאת ממצאי פנים לפי קבוצה מקורית"),
            .allAssetsByEntity: ("Read native image identifiers by group", "קריאת מזהי תמונות לפי קבוצה מקורית"),
            .facesByID: ("Fetch native faces by their exact identifiers", "שליפת פנים לפי המזהים המקוריים המדויקים"),
            .facesForEntities: ("Fetch native faces for exact group identifiers", "שליפת פנים לפי מזהי קבוצות מדויקים"),
            .facesInAssets: ("Fetch native faces in exact image assets", "שליפת פנים בתמונות המקוריות המדויקות"),
            .assetsForEntities: ("Fetch native image identifiers for exact groups", "שליפת מזהי תמונות לקבוצות המקוריות המדויקות"),
            .deleteAssets: ("Delete selected native assets and their face data", "מחיקת התמונות הנבחרות ונתוני הפנים שלהן מהגלריה"),
            .deleteAllAssets: ("Delete all assets from the admitted native gallery", "מחיקת כל התמונות מהגלריה המקורית שאושרה"),
            .purge: ("Purge native analysis data in the admitted working directory", "מחיקת נתוני הניתוח בתיקיית העבודה שאושרה")
        ]
        return HanlinFaceGroupOperation.allCases.map { operation in
            var properties: [String: Any] = ["operation": ["type": "string", "const": operation.rawValue]]
            var required = ["operation"]
            if operation.usesImages {
                properties["sourceIdentifiers"] = identifiers
                properties["imagesBase64"] = ["type": "array", "minItems": 1,
                    "items": ["type": "string", "minLength": 1, "contentEncoding": "base64"]]
                required.append("sourceIdentifiers")
            }
            for key in ["faceIDs", "entityIDs", "assetIDs"] where operation.requestKeys.contains(key) {
                properties[key] = identifiers; required.append(key)
            }
            let title = titles[operation]!
            var entry = descriptor(operationID: "face_group." + operation.rawValue,
                family: "face_group", framework: "MediaIntelligence", english: title.0, hebrew: title.1,
                request: object(properties, required: required), response: response,
                swiftSymbol: "HanlinAppleFaceGroupService.execute(_: HanlinFaceGroupRequest, session: HanlinAppleFaceGroupSession?, inputs: [HanlinAppleResourceInput]?, onObservation: (@Sendable (HanlinFaceGroupImageFaces) async -> Void)?) async throws -> HanlinFaceGroupResult",
                sourceFile: "HanlinAppleFaceGroupService.swift", sideEffect: operation.mutatesGallery ? "write" : "read",
                limitations: [
                    "The original public iOS/macOS 27 FaceGroupAnalyzer alone detects/groups faces and owns persistence. No alternative model, database, schema, migration or cross-gallery copy is implemented.",
                    "The original Host must derive its actual owned root and dedicated child from its existing file scope, admit a HanlinFaceGroupDirectoryGrant, and retain one original HanlinAppleFaceGroupSession for that owner lifetime. No model-provided/correlation path becomes authority. Both existing local writable directories, strict direct-child containment, non-alias identities and unchanged filesystem identities are checked before native construction and every call.",
                    "Capabilities is passive and accepts no native session or image inputs. API presence does not establish model readiness or positive face grouping acceptance.",
                    "Ingest/identify accept exactly one ordered set of original host-authorized image resources or inline image bytes, with stable unique sourceIdentifiers. ImageIO requires successful native decoding and its reported complete status before opening persistent state. This is decodability, not encoded-file integrity: Apple may tolerate truncated input. Original coordinated snapshots and byte-identical temporary type-hinted files are held until actual native sequence completion.",
                    "Use stable source identifiers for the same image across updates. Native face, asset and entity identifiers are returned verbatim, including nil entity assignments before native grouping. They are not real-person names, permission tokens, Apple Photos IDs or links.",
                    "Bounds retain Apple's raw CGRect fields with coordinateSpace=native. No unverified orientation, normalization or Vision-origin conversion is applied.",
                    "Native ingest observations can be streamed through the Swift callback but remain provisional. A final native mutation acknowledgment is set only after its async operation or sequence completes. No observed row alone certifies persistence.",
                    "Apple documents faceGroupProcessing rollback for insertOrUpdateAssets/deleteAssets failures. Native errors propagate; other failure types are not mislabeled as a verified rollback or partial commit. Query actual gallery state to reconcile an indeterminate outcome.",
                    "Task cancellation is checked before admission and after completed read operations. Images remain alive through native completion. A completed mutation acknowledgment survives late cancellation with a warning; the operation is never automatically repeated.",
                    "Calls fail fast while another operation owns the same retained session. The original Host must prevent another session/process from owning its directory. No registry shares analyzers across owners. A process-lifetime Boolean fence admits only one native analyzer construction attempt, after input/directory validation. It is never reset on construction failure, cancellation after admission, close or purge. Capabilities reports this limit and whether a new session can currently be admitted. Repeated native instances are rejected before Apple API access because the public SDK crashed with multiple models.",
                    "identifyImages uses the public read-only identifyFaces API without inserting images. Ingest does not silently call updateGroups. Purge requires this session to have opened its own admitted analyzer, retires the session before irreversible dispatch, releases its analyzer reference and never reopens the purged gallery.",
                    "No positive face fixture, host/agent/SDK/tool UI binding, directory-grant integration or physical-device acceptance is inferred from an empty/no-face native scenario. Those gates remain distinct."
                ])
            entry.frameworks = ["MediaIntelligence", "ImageIO", "UniformTypeIdentifiers"]
            entry.allowedContexts = ["mainApplication", "appIntent", "backgroundTask"]
            entry.presentation = [
                "activity": "native operation lifetime and provisional source observations; no invented percentage or commit",
                "result": "actual native asset/face/group IDs, state and original source correlation; empty observations remain empty",
                "composer": "original host-authorized image set and retained native session issued from its original file scope",
                "open": "Only an independently issued original file reference may preview the source. Never derive a Photos/Apple URL from IDs."
            ]
            entry.errorSemantics = [
                "Unknown, irrelevant or null JSON fields, duplicate/empty identifiers and mismatched image sets fail before resource/native access.",
                "Missing/non-local/symbolic-link/out-of-root directories, root aliases, changed filesystem identities, retired sessions, natively undecodable images and a busy retained session are rejected explicitly.",
                "No native failure is converted to invented faces, groups or an acknowledgment. Provisional rows cannot override a native rollback."
            ]
            entry.documentationURLs = ["https://developer.apple.com/documentation/mediaintelligence/facegroupanalyzer",
                "https://developer.apple.com/documentation/mediaintelligence/mediaintelligenceimageasset",
                "https://developer.apple.com/documentation/mediaintelligence/mediaintelligenceerror/facegroupprocessing"]
            entry.examples = [.init(consumer: "swift", language: "swift",
                code: operation == .capabilities
                    ? "let result = try await HanlinAppleFaceGroupService().execute(.init(operation: .capabilities))"
                    : operation.usesImages
                        ? "let result = try await HanlinAppleFaceGroupService().execute(validatedRequest, session: hostRetainedSession, inputs: authorizedImageInputs)"
                        : "let result = try await HanlinAppleFaceGroupService().execute(validatedRequest, session: hostRetainedSession)",
                verification: "sourceReviewed; nativeExecutionNOT_RUN")]
            return entry
        }
    }
}
