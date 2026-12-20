import SwiftUI

/// Original Telegram-iOS template assets. See HanlinTelegramCredits.txt in the SDK bundle.
public enum HanlinTelegramAssets {
    private static var bundle: Bundle {
        #if SWIFT_PACKAGE
        .module
        #else
        .main
        #endif
    }

    public static var fullscreen30: Image {
        Image("HanlinTelegramExpand", bundle: bundle).renderingMode(.template)
    }

    public static var smallscreen30: Image {
        Image("HanlinTelegramCollapse", bundle: bundle).renderingMode(.template)
    }

    public static var close: Image {
        Image("HanlinTelegramClose", bundle: bundle).renderingMode(.template)
    }

    public static var undo: Image {
        Image("HanlinTelegramUndo", bundle: bundle).renderingMode(.template)
    }

    public static var redo: Image {
        Image("HanlinTelegramRedo", bundle: bundle).renderingMode(.template)
    }
}
