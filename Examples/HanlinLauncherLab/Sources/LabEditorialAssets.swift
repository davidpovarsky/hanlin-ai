import SwiftUI
import UIKit
import HanlinRichUI

/// Offline NASA/JPL photographs, admitted by exact source URL only.
/// Untrusted or altered URLs never resolve to local paths or the network.
@MainActor enum LabEditorialAssets {
    private static let names: [String: String] = [
        "https://assets.science.nasa.gov/dynamicimage/assets/science/psd/photojournal/pia/pia01/pia01341/PIA01341.jpg?crop=faces%2Cfocalpoint&fit=clip&h=2445&w=2000": "editorial-nasa-0",
        "https://science.nasa.gov/wp-content/uploads/2024/03/pia15162-mercury-basins-messenger-16x9-1.jpg?w=1024": "editorial-nasa-1",
        "https://science.nasa.gov/wp-content/uploads/2024/03/venus-mariner-10-pia23791-fig2-16x9-1.jpg?w=1024": "editorial-nasa-2",
        "https://science.nasa.gov/wp-content/uploads/2024/03/blue-marble-apollo-17-16x9-1.jpg?w=1024": "editorial-nasa-3",
        "https://science.nasa.gov/wp-content/uploads/2024/03/mars-full-globe-16x9-1.jpg?w=1024": "editorial-nasa-4",
        "https://science.nasa.gov/wp-content/uploads/2024/03/jupiter-marble-pia22946-16x9-1.jpg?w=1024": "editorial-nasa-5",
        "https://science.nasa.gov/wp-content/uploads/2023/05/saturn-farewell-pia21345-sse-banner-1920x640-1.jpg?w=1024": "editorial-nasa-6",
        "https://science.nasa.gov/wp-content/uploads/2024/03/uranus-pia18182-16x9-1.jpg?w=1024": "editorial-nasa-7",
        "https://science.nasa.gov/wp-content/uploads/2024/03/pia01492-neptune-full-disk-16x9-1.jpg?w=1024": "editorial-nasa-8"
    ]
    private static var decoded: [String: UIImage] = [:]
    static var configuration: OpenUIRendererConfiguration {
        .init(policy: .localPreview, editorialStyle: true, bundledPreviewImage: { url in
            guard let name = names[url] else { return nil }
            if let image = decoded[name] { return Image(uiImage: image) }
            guard let source = UIImage(named: name) else { return nil }
            let image = source.preparingForDisplay() ?? source
            decoded[name] = image
            return Image(uiImage: image)
        })
    }
}
