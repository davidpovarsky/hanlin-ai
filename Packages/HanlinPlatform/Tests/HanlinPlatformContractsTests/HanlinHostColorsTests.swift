#if canImport(SwiftUI)
import SwiftUI
import Testing
@testable import HanlinPlatformContracts

/// Nothing set means the original look: every other application depends on it.
@Test func emptyHostColorsKeepEveryOriginalColor() {
    let styles: [HanlinHostStyle] = [.background(or: .red), .surface(or: .red), .foreground(or: .red),
                                     .accent(or: .red), .accentForeground(or: .red), .original(.red)]
    #expect(EnvironmentValues().hanlinHostColors == .original)
    for style in styles { #expect(style.color(in: .original) == .red) }
}

@Test func hostColorsReplaceOnlyTheirOwnRole() {
    let colors = HanlinHostColors(surface: .brown, accent: .orange)
    #expect(HanlinHostStyle.surface(or: .red).color(in: colors) == .brown)
    #expect(HanlinHostStyle.accent(or: .red).color(in: colors) == .orange)
    #expect(HanlinHostStyle.background(or: .red).color(in: colors) == .red)
    // Status colours beside an accent stay what they are.
    #expect(HanlinHostStyle.original(.green).color(in: colors) == .green)
    #expect(HanlinHostStyle.accent(or: .red).opacity(0.5).color(in: colors) == .orange.opacity(0.5))
}

@Test func nestedHostColorsKeepTheirOwnValuesFirst() {
    let merged = HanlinHostColors(accent: .orange).fillingMissing(with: .init(background: .brown, accent: .blue))
    #expect(merged == .init(background: .brown, accent: .orange))
}
#endif
