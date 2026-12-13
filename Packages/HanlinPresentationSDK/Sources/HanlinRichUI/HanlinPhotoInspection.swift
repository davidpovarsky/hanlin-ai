#if canImport(SwiftUI) && (canImport(UIKit) || canImport(AppKit))
import SwiftUI
import HanlinPresentationKit
import HanlinLocalization

struct HanlinInspectionScope: Sendable {
    let state: MessageOpenUIStateStore
    let part: MessageRichPart
    let policy: OpenUIRendererPolicy
}
private struct HanlinInspectionScopeKey: EnvironmentKey {
    static let defaultValue: HanlinInspectionScope? = nil
}
extension EnvironmentValues {
    var hanlinInspectionScope: HanlinInspectionScope? {
        get { self[HanlinInspectionScopeKey.self] }
        set { self[HanlinInspectionScopeKey.self] = newValue }
    }
}

/// Shared zoom/pan surface extracted from HanlinImageViewer's original
/// scaled-to-fit, bounded-pan interaction. No media acquisition occurs here.
public struct HanlinImageViewerSurface: View {
    let image: Image
    let imageSize: CGSize?
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    public init(image: Image, imageSize: CGSize? = nil) {
        self.image = image; self.imageSize = imageSize
    }
    public var body: some View {
        GeometryReader { geometry in
            image.resizable().scaledToFit()
                .scaleEffect(scale).offset(offset)
                .frame(width: geometry.size.width, height: geometry.size.height)
                .contentShape(Rectangle())
                .gesture(MagnifyGesture()
                    .onChanged { v in
                        scale = min(8, max(1, lastScale * v.magnification))
                        offset = clampedOffset(lastOffset, in: geometry.size)
                    }.onEnded { _ in lastScale = scale; lastOffset = offset })
                .simultaneousGesture(DragGesture(minimumDistance: 8)
                    .onChanged { v in
                        guard scale > 1 else { return }
                        offset = clampedOffset(.init(width:lastOffset.width+v.translation.width,
                            height:lastOffset.height+v.translation.height), in:geometry.size)
                    }.onEnded { _ in lastOffset=offset })
                .onTapGesture(count: 2) {
                    scale = scale > 1 ? 1 : 2.5; lastScale = scale
                    offset = .zero; lastOffset = .zero
                }
                .accessibilityIdentifier("hanlin-photo-zoom-surface")
        }.clipped()
    }
    private func clampedOffset(_ proposed: CGSize, in container: CGSize) -> CGSize {
        guard container.width > 0, container.height > 0 else { return .zero }
        let fitted: CGSize
        if let imageSize, imageSize.width > 0, imageSize.height > 0 {
            let factor = min(container.width/imageSize.width,container.height/imageSize.height)
            fitted = .init(width:imageSize.width*factor,height:imageSize.height*factor)
        } else { fitted = container }
        let x=max(0,(fitted.width*scale-container.width)/2)
        let y=max(0,(fitted.height*scale-container.height)/2)
        return .init(width:min(x,max(-x,proposed.width)),height:min(y,max(-y,proposed.height)))
    }
}

struct HanlinPhotoInspectionEntry: Identifiable {
    let id: String
    let url: String
    let alt: String
    let loaded: Image?
}
struct HanlinPhotoInspectionRequest: Identifiable {
    let id = UUID()
    let entries: [HanlinPhotoInspectionEntry]
    let initialID: String
}
@MainActor struct HanlinPhotoInspection: View {
    let request: HanlinPhotoInspectionRequest
    let configuration: OpenUIRendererConfiguration
    let close: () -> Void
    @State private var selected: String
    init(request: HanlinPhotoInspectionRequest, configuration: OpenUIRendererConfiguration, close: @escaping () -> Void) {
        self.request=request;self.configuration=configuration;self.close=close
        _selected=State(initialValue:request.initialID)
    }
    var body: some View {
        VStack(spacing: 10) {
            HStack {
                if request.entries.count > 1 {
                    Text("\((request.entries.firstIndex(where:{$0.id==selected}) ?? 0)+1) / \(request.entries.count)")
                        .font(HanlinTypography.caption).monospacedDigit()
                }
                Spacer()
                Button(action:close) {
                    Image(systemName:"xmark").frame(minWidth:44,minHeight:44)
                        .accessibilityLabel(Text("Close",bundle:HanlinLocalization.bundle))
                }.buttonStyle(.plain).accessibilityIdentifier("openui-native-gallery-preview-close")
            }.padding(.horizontal)
            TabView(selection:$selected) {
                ForEach(request.entries) { entry in
                    VStack(spacing:10) {
                        loaded(entry)
                            .frame(maxWidth:.infinity,maxHeight:.infinity)
                            .accessibilityElement(children: .contain)
                            .accessibilityLabel(Text(verbatim:entry.alt))
                            .accessibilityIdentifier("openui-native-gallery-preview-image")
                        Text(entry.alt).font(HanlinTypography.subheadline).foregroundStyle(.secondary)
                    }.padding(.horizontal,12).tag(entry.id)
                }
            }
            #if canImport(UIKit)
            .tabViewStyle(.page(indexDisplayMode:request.entries.count>1 ? .automatic:.never))
            #endif
        }
        .padding(.vertical,10)
        .frame(idealWidth:720,idealHeight:560)
    }
    @ViewBuilder private func loaded(_ entry: HanlinPhotoInspectionEntry) -> some View {
        if configuration.mediaPolicy == .bundledOnly {
            if let image = configuration.bundledImages[entry.url] {
                HanlinImageViewerSurface(image:image)
            } else { Text(entry.alt).foregroundStyle(.secondary) }
        } else if let image = entry.loaded ?? configuration.bundledPreviewImage?(entry.url) {
            HanlinImageViewerSurface(image:image)
        } else if configuration.policy == .live,
                  let url=URL(string:entry.url),url.scheme?.lowercased()=="https",url.host != nil,
                  url.user == nil,url.password == nil {
            AsyncImage(url:url) { phase in
                if let image=phase.image { HanlinImageViewerSurface(image:image) }
                else if phase.error != nil { Text(entry.alt).foregroundStyle(.secondary) }
                else { ProgressView() }
            }
        } else { Text(entry.alt).foregroundStyle(.secondary) }
    }
}
#endif
