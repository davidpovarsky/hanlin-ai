import HanlinChatUI
import HanlinPresentationKit
import HanlinLocalization
import HanlinPlatformContracts
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The single Apps Hub card for every active Mini App engine.
///
/// Driven entirely by `HanlinAppDescriptor` so the same card component renders
/// both compiled Swift and NativeScript Mini Apps with identical geometry.
struct MiniAppCardView: View {
    let descriptor: HanlinAppDescriptor
    let icon: HanlinToolIdentityIcon
    let isEditing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var wiggle = false

    private var title: String {
        descriptor.name.preferredValue(forLocale: Locale.current.identifier)
    }

    private var subtitle: String {
        descriptor.summary.preferredValue(forLocale: Locale.current.identifier)
    }

    private var accent: Color {
        Color(nativeAppHex: descriptor.appearance.accentHex?.replacingOccurrences(of: "#", with: "") ?? "5CB88A")
    }

    private var isBeta: Bool {
        descriptor.appearance.isBeta
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [accent.opacity(0.96), accent.opacity(0.72)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    if isBeta {
                        Text("BETA", bundle: HanlinLocalization.bundle)
                            .font(HanlinTypography.caption2.weight(.bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(.white.opacity(0.2), in: Capsule())
                    }
                    Spacer()
                    icon
                        .padding(3)
                        .background(.background, in: RoundedRectangle(cornerRadius: 9))
                }

                Spacer(minLength: 8)

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(HanlinTypography.title3.weight(.semibold))
                        .lineLimit(2)
                        .truncationMode(.tail)
                    Text(subtitle)
                        .font(HanlinTypography.caption)
                        .lineLimit(2)
                        .truncationMode(.tail)
                        .opacity(0.82)
                }
            }
            .foregroundStyle(.white)
            .padding(18)
        }
        .frame(height: 168)
        .clipShape(RoundedRectangle(cornerRadius: 27, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 27, style: .continuous)
                .stroke(.white.opacity(0.17), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.08), radius: 12, y: 6)
        .rotationEffect(.degrees(isEditing && !reduceMotion ? (wiggle ? 0.9 : -0.9) : 0))
        .task(id: isEditing && !reduceMotion) {
            guard isEditing, !reduceMotion else {
                withAnimation(.easeOut(duration: 0.16)) { wiggle = false }
                return
            }
            wiggle = false
            let phase = descriptor.id.rawValue.utf8.reduce(0) { ($0 + Int($1)) % 7 }
            do { try await Task.sleep(for: .milliseconds(phase * 20)) }
            catch { return }
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.15).repeatForever(autoreverses: true)) {
                wiggle = true
            }
        }
        .animation(.easeOut(duration: 0.16), value: isEditing)
        .animation(.easeOut(duration: 0.16), value: reduceMotion)
    }
}
