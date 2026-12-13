#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins

/// A bounded, transient snapshot of the *actual* local UI, captured before
/// presenting the slider. No material, added background tint or private API.
/// It is discarded on dismissal, never saved, uploaded or used as chat data.
struct HanlinThinkingBackdrop {
    let image: UIImage
    let frame: CGRect
}

/// Elliptical smooth falloff: no hard edge or rounded-card silhouette.
/// The blur mask and compositing opacity both reach zero at the boundary.
public enum HanlinThinkingBlurProfile {
    public static func strength(x: Double,y: Double) -> Double {
        let distance = hypot(x,y)
        let t = min(1,max(0,(distance-0.28)/0.72))
        return 1-t*t*(3-2*t)
    }

    public static func region(around control: CGRect,viewport: CGRect,anchor: CGRect) -> CGRect {
        var area = control.insetBy(dx:-42,dy:-32).intersection(viewport)
        guard !area.isNull,!area.isEmpty else { return .zero }
        // Never freeze/cover the animated source icon or other footer
        // controls. Prefer a shorter feather above the control row.
        if control.maxY <= anchor.minY {
            area.size.height = max(0,min(area.maxY,anchor.minY-2)-area.minY)
        } else if control.minY >= anchor.maxY {
            let end = area.maxY
            area.origin.y = max(area.minY,anchor.maxY+2)
            area.size.height = max(0,end-area.minY)
        }
        return area.integral
    }

    public static func mask(width: Int,height: Int,center: CGPoint,radii: CGSize) -> CGImage? {
        guard width>0,height>0,radii.width>0,radii.height>0 else { return nil }
        var bytes = [UInt8](repeating:0,count:width*height)
        for y in 0..<height {
            for x in 0..<width {
                let dx = (Double(x)+0.5-center.x)/radii.width
                let dy = (Double(y)+0.5-center.y)/radii.height
                bytes[y*width+x] = UInt8((strength(x:dx,y:dy)*255).rounded())
            }
        }
        guard let data = CGDataProvider(data:Data(bytes) as CFData) else { return nil }
        return CGImage(width:width,height:height,bitsPerComponent:8,bitsPerPixel:8,
            bytesPerRow:width,space:CGColorSpaceCreateDeviceGray(),
            bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.none.rawValue),
            provider:data,decode:nil,shouldInterpolate:true,intent:.defaultIntent)
    }
}

@MainActor
final class HanlinThinkingBackdropCapture {
    weak var probe: UIView?
    private lazy var context = CIContext(options:[.cacheIntermediates:false])

    func capture(control: CGRect,viewport: CGRect,anchor: CGRect) -> HanlinThinkingBackdrop? {
        guard let probe,let window = probe.window,!probe.bounds.isEmpty,
              viewport.width>0,viewport.height>0 else { return nil }
        let region = HanlinThinkingBlurProfile.region(around:control,viewport:viewport,anchor:anchor)
        guard region.width>0,region.height>0 else { return nil }
        let local = region.offsetBy(dx:-viewport.minX,dy:-viewport.minY)
        let windowRect = probe.convert(local,to:window)
        guard window.bounds.insetBy(dx:-1,dy:-1).contains(windowRect) else { return nil }

        // Draw only the requested region, including UIKit editor content.
        // No capture of keyboard windows, other scenes, or protected views.
        let format = UIGraphicsImageRendererFormat()
        format.scale = min(2,max(1,window.traitCollection.displayScale))
        format.opaque = false
        var drawn = false
        let snapshot = UIGraphicsImageRenderer(size:windowRect.size,format:format).image { renderer in
            renderer.cgContext.translateBy(x:-windowRect.minX,y:-windowRect.minY)
            drawn = window.drawHierarchy(in:window.bounds,afterScreenUpdates:false)
        }
        guard drawn,let pixels = snapshot.cgImage else { return nil }

        let extent = CGRect(x:0,y:0,width:pixels.width,height:pixels.height)
        // A centered ellipse touches no rectangular edge. In a cropped
        // area (near the footer or screen edge), shorten the falloff.
        let center = CGPoint(x:extent.midX,y:extent.midY)
        guard let gradient = HanlinThinkingBlurProfile.mask(width:pixels.width,height:pixels.height,
            center:center,radii:CGSize(width:extent.width/2-1,height:extent.height/2-1)) else { return nil }
        let mask = CIImage(cgImage:gradient)
        let source = CIImage(cgImage:pixels)
        let blur = CIFilter.maskedVariableBlur()
        blur.inputImage = source.clampedToExtent()
        blur.mask = mask
        blur.radius = Float(15*format.scale)
        guard let blurred = blur.outputImage?.cropped(to:extent) else { return nil }
        // Zero-alpha perimeter blends into the live, untouched UI.
        // No white, black or glass-tinted fill is mixed into the pixels.
        let blend = CIFilter.blendWithMask()
        blend.inputImage = blurred
        blend.backgroundImage = CIImage(color:.clear).cropped(to:extent)
        blend.maskImage = mask
        guard let result = blend.outputImage,
              let cg = context.createCGImage(result,from:extent) else { return nil }
        return HanlinThinkingBackdrop(image:UIImage(cgImage:cg,scale:format.scale,orientation:.up),frame:region)
    }
}

/// Noninteractive coordinate probe in the real chat's layout. Draws no
/// pixels and is never a visual container for the slider.
struct HanlinThinkingBackdropProbe: UIViewRepresentable {
    let capture: HanlinThinkingBackdropCapture
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.isAccessibilityElement = false
        capture.probe = view
        return view
    }
    func updateUIView(_ uiView: UIView,context: Context) {
        capture.probe = uiView
    }
}

#endif
