#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(PhotosUI)
import Foundation
import Photos
import PhotosUI
import QuickLook
import HanlinPlatformContracts
import SwiftUI
import UIKit
import HanlinScriptDeviceServices

struct HanlinApplePhotosView: View {
    let context: NativeAppContext
    @State private var controller: HanlinApplePhotosController?
    @State private var setupError: String?

    var body: some View {
        Group {
            if let controller {
                HanlinApplePhotoDetailView(controller: controller)
            } else if let setupError {
                ContentUnavailableView(HanlinApplePhotosText.string("photosNative.unavailable"),
                    systemImage: "photo.badge.exclamationmark", description: Text(setupError))
            } else {
                ProgressView(HanlinApplePhotosText.string("photosNative.loading"))
            }
        }
        .navigationTitle(HanlinApplePhotosText.string("photosNative.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: context.session?.id) {
            controller?.cancel(); controller = nil; setupError = nil
            do { controller = try HanlinApplePhotosController(context: context) }
            catch { setupError = error.localizedDescription }
        }
        .onDisappear { controller?.cancel() }
    }
}

private struct HanlinApplePhotoDetailView: View {
    @Bindable var controller: HanlinApplePhotosController
    @Environment(\.openURL) private var openURL
    @State private var pickerSelection: PhotosPickerItem?
    @State private var fullSize = false
    @State private var width = 1280
    @State private var height = 1280
    @State private var version: HanlinPhotosImageVersion = .current
    @State private var format: HanlinPhotosImageFormat = .jpeg
    @State private var networkAccess = false

    private var imageOptions: HanlinPhotosImageOptions {
        var options = HanlinPhotosImageOptions()
        if !fullSize { options.width = width; options.height = height }
        options.version = version; options.format = format
        options.contentMode = .aspectFit; options.networkAccessAllowed = networkAccess
        return options
    }

    var body: some View {
        HanlinHostForm {
            Section {
                PhotosPicker(selection: $pickerSelection, matching: .any(of: [.images, .videos]),
                    photoLibrary: .shared()) {
                    Label(HanlinApplePhotosText.string("photosNative.choose"), systemImage: "photo.on.rectangle")
                }
                if let authorization = controller.authorizationStatus {
                    LabeledContent(HanlinApplePhotosText.string("photosNative.access"),
                        value: accessTitle(authorization))
                }
                Button(HanlinApplePhotosText.string("photosNative.requestAccess")) {
                    controller.authorize(options: imageOptions)
                }
                .disabled(controller.isWorking)
                Button(HanlinApplePhotosText.string("photosNative.settings")) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }

            if controller.isWorking {
                Section {
                    HStack {
                        ProgressView()
                        Text(HanlinApplePhotosText.string(controller.statusKey))
                        Spacer()
                        Button(HanlinApplePhotosText.string("photosNative.cancel")) { controller.cancel() }
                    }
                    .accessibilityElement(children: .contain)
                }
            }
            if let error = controller.errorMessage {
                Section {
                    Label(HanlinApplePhotosText.string("photosNative.unavailable"), systemImage: "exclamationmark.triangle")
                    Text(error).font(.footnote).textSelection(.enabled)
                    Text(HanlinApplePhotosText.string("photosNative.accessExplanation"))
                        .font(.footnote).hanlinSecondaryForeground()
                }
            }

            if let preview = controller.preview {
                Section(header: Text(HanlinApplePhotosText.string("photosNative.preview")).hanlinHostSecondaryText()) {
                    NativeUIEmbeddedImage(block: previewBlock(preview))
                    LabeledContent(HanlinApplePhotosText.string("photosNative.bytes"),
                        value: ByteCountFormatter.string(fromByteCount: Int64(preview.byteCount), countStyle: .file))
                    if let w = preview.pixelWidth, let h = preview.pixelHeight {
                        LabeledContent(HanlinApplePhotosText.string("photosNative.dimensions"), value: "\(w) × \(h)")
                    }
                    if preview.metadataStripped {
                        Text(HanlinApplePhotosText.string("photosNative.previewMetadata"))
                            .font(.footnote).hanlinSecondaryForeground()
                    }
                    HStack {
                        Button { controller.exportPreview(share: false) } label: {
                            Label(HanlinApplePhotosText.string("photosNative.open"), systemImage: "arrow.up.left.and.arrow.down.right")
                        }
                        Button { controller.exportPreview(share: true) } label: {
                            Label(HanlinApplePhotosText.string("photosNative.share"), systemImage: "square.and.arrow.up")
                        }
                    }
                    .buttonStyle(.bordered).disabled(controller.isWorking)
                }
            }

            if controller.assetID != nil {
                Section(header: Text(HanlinApplePhotosText.string("photosNative.previewOptions")).hanlinHostSecondaryText()) {
                    Toggle(HanlinApplePhotosText.string("photosNative.fullSize"), isOn: $fullSize)
                    if !fullSize {
                        LabeledContent(HanlinApplePhotosText.string("photosNative.width")) {
                            TextField(HanlinApplePhotosText.string("photosNative.width"), value: $width, format: .number)
                                .keyboardType(.numberPad).multilineTextAlignment(.trailing)
                        }
                        LabeledContent(HanlinApplePhotosText.string("photosNative.height")) {
                            TextField(HanlinApplePhotosText.string("photosNative.height"), value: $height, format: .number)
                                .keyboardType(.numberPad).multilineTextAlignment(.trailing)
                        }
                    }
                    Picker(HanlinApplePhotosText.string("photosNative.version"), selection: $version) {
                        ForEach(HanlinPhotosImageVersion.allCases, id: \.self) { value in
                            Text(HanlinApplePhotosText.string("photosNative.version." + value.rawValue)).tag(value)
                        }
                    }
                    Picker(HanlinApplePhotosText.string("photosNative.format"), selection: $format) {
                        Text("JPEG").tag(HanlinPhotosImageFormat.jpeg)
                        Text("PNG").tag(HanlinPhotosImageFormat.png)
                    }
                    Toggle(HanlinApplePhotosText.string("photosNative.network"), isOn: $networkAccess)
                    Button(HanlinApplePhotosText.string("photosNative.refresh")) { controller.open(options: imageOptions) }
                        .disabled(controller.isWorking)
                }
            }

            if let asset = controller.asset {
                Section(header: Text(HanlinApplePhotosText.string("photosNative.details")).hanlinHostSecondaryText()) {
                    NativeUIRenderer(blocks: [detailsBlock(asset)], presentationMode: .expanded, onLaunchRequest: nil)
                    DisclosureGroup(HanlinApplePhotosText.string("photosNative.allMetadata")) {
                        Text(metadataJSON(asset)).font(.system(.footnote, design: .monospaced)).textSelection(.enabled)
                    }
                    if asset.mediaType == "image" {
                        HStack {
                            Button(HanlinApplePhotosText.string("photosNative.openNative")) {
                                controller.exportOriginal(version: version, networkAccess: networkAccess, share: false)
                            }
                            Button(HanlinApplePhotosText.string("photosNative.shareNative")) {
                                controller.exportOriginal(version: version, networkAccess: networkAccess, share: true)
                            }
                        }
                        .buttonStyle(.bordered).disabled(controller.isWorking)
                    }
                }
            }

            if !controller.resources.isEmpty {
                Section(header: Text(HanlinApplePhotosText.string("photosNative.resources")).hanlinHostSecondaryText()) {
                    ForEach(controller.resources, id: \.reference.index) { resource in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(resource.reference.filename ?? resource.reference.contentType).font(.headline)
                            Text(resource.reference.contentType).font(.caption).hanlinSecondaryForeground()
                            if let count = resource.byteCount {
                                Text(ByteCountFormatter.string(fromByteCount: Int64(count), countStyle: .file)).font(.caption)
                            }
                            HStack {
                                Button(HanlinApplePhotosText.string("photosNative.open")) {
                                    controller.exportResource(resource.reference, networkAccess: networkAccess, share: false)
                                }
                                Button(HanlinApplePhotosText.string("photosNative.share")) {
                                    controller.exportResource(resource.reference, networkAccess: networkAccess, share: true)
                                }
                            }
                            .buttonStyle(.bordered).disabled(controller.isWorking)
                        }
                    }
                }
            }
            if !controller.warnings.isEmpty {
                Section(header: Text(HanlinApplePhotosText.string("photosNative.nativeNotes")).hanlinHostSecondaryText()) {
                    ForEach(controller.warnings, id: \.self) { Text($0).font(.footnote).textSelection(.enabled) }
                }
            }
        }
        .quickLookPreview($controller.previewURL)
        .sheet(item: $controller.sharingFile) { ActivityViewController(activityItems: [$0.url]) }
        .task { controller.open(options: imageOptions) }
        .onChange(of: pickerSelection) { _, item in
            guard let item else { return }
            guard let identifier = item.itemIdentifier else { controller.selectionUnavailable(); return }
            controller.select(assetID: identifier, options: imageOptions)
        }
        .onDisappear { controller.cancel() }
        .accessibilityIdentifier("hanlin-photos-native-detail")
    }

    private func previewBlock(_ preview: HanlinPhotosArtifact) -> NativeUIBlock {
        var block = NativeUIBlock(type: .card, title: controller.asset?.originalFilename
            ?? HanlinApplePhotosText.string("photosNative.preview"))
        block.embeddedImageBase64 = preview.dataBase64
        return block
    }

    private func detailsBlock(_ asset: HanlinPhotosAsset) -> NativeUIBlock {
        func field(_ key: String, _ value: String) -> NativeUIKeyValue {
            .init(key: HanlinApplePhotosText.string(key), value: value)
        }
        var values = [
            field("photosNative.identifier", asset.id),
            field("photosNative.contentType", asset.contentType),
            field("photosNative.dimensions", "\(asset.pixelWidth) × \(asset.pixelHeight)"),
            field("photosNative.favorite", HanlinApplePhotosText.string(asset.favorite ? "photosNative.yes" : "photosNative.no")),
            field("photosNative.hidden", HanlinApplePhotosText.string(asset.hidden ? "photosNative.yes" : "photosNative.no"))
        ]
        if let created = asset.creationDate { values.append(field("photosNative.created", created)) }
        if let modified = asset.modificationDate { values.append(field("photosNative.modified", modified)) }
        if asset.duration > 0 { values.append(field("photosNative.duration", String(format: HanlinApplePhotosText.string("photosNative.seconds"), asset.duration.formatted()))) }
        if let caption = asset.caption { values.append(field("photosNative.caption", caption)) }
        if let location = asset.location {
            values.append(field("photosNative.coordinates", "\(location.latitude), \(location.longitude)"))
        }
        var block = NativeUIBlock(type: .keyValueList)
        block.keyValues = values
        return block
    }

    private func accessTitle(_ value: String) -> String {
        let known = ["authorized", "limited", "denied", "restricted", "notDetermined", "unknown"]
        return known.contains(value) ? HanlinApplePhotosText.string("photosNative.access." + value) : value
    }

    private func metadataJSON(_ asset: HanlinPhotosAsset) -> String {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return (try? encoder.encode(asset)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }
}
#endif
