import SwiftUI
import UIKit
import HanlinPresentationKit
import HanlinChatUI

/// The production Hanlin morph cards' exact typography, spacing, dimensions,
/// ordering conventions and colors, using the public SDK design tokens.
/// In this experiment only the outer SDK composer supplies Liquid Glass.
struct LabActionTile: View {
    let title: String
    let subtitle: String
    let symbol: String
    var enabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 4) {
                    Image(systemName: symbol).font(HanlinTypography.title3)
                    Spacer(minLength: 0)
                    if enabled {
                        Image(systemName: "checkmark.circle.fill")
                            .font(HanlinTypography.caption).accessibilityHidden(true)
                    }
                }
                Text(title)
                    .font(HanlinTypography.subheadline.weight(.semibold))
                    .lineLimit(1).minimumScaleFactor(0.8)
                Text(subtitle)
                    .font(HanlinTypography.caption2)
                    .foregroundStyle(.white.opacity(0.88))
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: HanlinMorphStyle.cardMinimumHeight, alignment: .leading)
            .padding(.horizontal, HanlinMorphStyle.cardHorizontalInset)
            .padding(.vertical, HanlinMorphStyle.cardVerticalInset)
            .background(HanlinMorphStyle.blue, in: RoundedRectangle(cornerRadius: HanlinMorphStyle.cardCornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: HanlinMorphStyle.cardCornerRadius)
                    .strokeBorder(HanlinMorphStyle.azure.opacity(0.58), lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .contentShape(RoundedRectangle(cornerRadius: HanlinMorphStyle.cardCornerRadius))
        }
        .buttonStyle(LabSolidPressStyle())
        .accessibilityValue(enabled ? "On" : "")
    }
}

struct LabSolidPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.77 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.13), value: configuration.isPressed)
    }
}

struct LabAttachmentTileLabel: View {
    let title: String
    let icon: String
    var body: some View {
        VStack(spacing: 7) {
            Image(systemName: icon)
                .font(HanlinTypography.title3)
                .foregroundStyle(HanlinMorphStyle.azure)
            Text(title)
                .font(HanlinTypography.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1).minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, minHeight: HanlinMorphStyle.attachmentMinimumHeight)
        .padding(.horizontal, 3)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: HanlinMorphStyle.cardCornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: HanlinMorphStyle.cardCornerRadius)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.7)
                .allowsHitTesting(false)
        }
        .contentShape(Rectangle())
    }
}

struct LabModePanel: View {
    let store: LabPluginStore
    let page: String
    let hebrew: Bool
    @State private var promptChoice = "summary"
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch page {
            case "search":
                toggle(hebrew ? "חיפוש באינטרנט" : "Web search", hebrew ? "מידע ומקורות עדכניים" : "Current information and sources", "globe", value: Binding(get: { store.searchEnabled }, set: { store.searchEnabled = $0 }))
            case "thinking":
                toggle(hebrew ? "חשיבה מתקדמת" : "Deep thinking", hebrew ? "ניתוח ותכנון" : "Analysis and planning", "brain.head.profile", value: Binding(get: { store.thinkingEnabled }, set: { store.thinkingEnabled = $0 }))
                HanlinThinkingLevelPicker(selection: Binding(get: { store.thinkingLength }, set: { store.thinkingLength = $0 }),
                    capability: .init(supportsReasoning: true,supportsThinkingLengthMenu: true),
                    tint: HanlinMorphStyle.azure)
                    .environment(\.locale, Locale(identifier: hebrew ? "he" : "en"))
                    .disabled(!store.thinkingEnabled)
                    .padding(12)
                    .background(Color(uiColor: .secondarySystemBackground),in: RoundedRectangle(cornerRadius: 15))

            case "creation":
                toggle(hebrew ? "יצירה" : "Creation", hebrew ? "תמונה ושמע" : "Image and audio", "paintbrush.fill", value: Binding(get: { store.creationEnabled }, set: { store.creationEnabled = $0 }))
            default:
                VStack(alignment: .leading, spacing: 10) {
                    HanlinInferenceValueControl(hebrew ? "טמפרטורה" : "Temperature",
                        value: Binding(get: { store.temperature },set: { store.temperature = $0 }),
                        spec: LabInferenceContract.temperature,
                        format: { $0.formatted(.number.precision(.fractionLength(2))) })
                        .accessibilityIdentifier("lab-temperature")
                    Divider()
                    HanlinInferenceValueControl("Top P",
                        value: Binding(get: { store.topP },set: { store.topP = $0 }),
                        spec: LabInferenceContract.topP,
                        format: { $0.formatted(.number.precision(.fractionLength(2))) })
                        .accessibilityIdentifier("lab-top-p")
                    Divider()
                    HanlinInferenceValueControl(hebrew ? "מגבלת טוקני פלט" : "Output token limit",
                        value: Binding(get: { Double(store.tokenBudget) },set: { store.tokenBudget = Int($0) }),
                        spec: LabInferenceContract.maxTokens,
                        format: { Int($0).formatted() })
                        .accessibilityIdentifier("lab-token-budget")
                    Button(hebrew ? "איפוס פרמטרים" : "Reset parameters") { store.resetParameters() }
                        .font(.footnote)
                        .accessibilityIdentifier("lab-reset-inference")
                }
                .padding(13)
                .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 15))
            }
            Text(hebrew ? "הגדרות הדגמה מקומיות בלבד. לא מחובר ספק מודלים." : "Local demonstration settings. No model provider is connected.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func toggle(_ title: String, _ subtitle: String, _ icon: String, value: Binding<Bool>) -> some View {
        Toggle(isOn: value) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .foregroundStyle(HanlinMorphStyle.azure)
                    .frame(width: 36, height: 36)
                    .background(HanlinMorphStyle.azure.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.subheadline.weight(.semibold))
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .tint(HanlinMorphStyle.azure)
        .padding(12)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 15))
        .accessibilityIdentifier("lab-mode-toggle-" + page)
    }
}

/// Uses the system's real camera only when available. No camera is fabricated
/// in the simulator. Captures are held locally in the current draft.
struct LabCameraPicker: UIViewControllerRepresentable {
    let completion: (UIImage?) -> Void
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let controller = UIImagePickerController()
        controller.sourceType = .camera
        controller.delegate = context.coordinator
        return controller
    }
    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(completion: completion) }
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let completion: (UIImage?) -> Void
        init(completion: @escaping (UIImage?) -> Void) { self.completion = completion }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { completion(nil) }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
            completion(info[.originalImage] as? UIImage)
        }
    }
}
