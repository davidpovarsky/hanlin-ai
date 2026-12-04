import Foundation
import HanlinLocalization
import SwiftUI

enum SkillInvocationArgumentsL10n {
    static func string(_ key: String) -> String {
        HanlinLocalization.bundle.localizedString(forKey: key, value: nil, table: "SkillInvocationArguments")
    }
}

/// Each native text field supplies exactly one argv value to the original executor.
struct SkillInvocationArgumentsEditor: View {
    @Binding var arguments: SkillInvocationArguments

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(SkillInvocationArgumentsL10n.string("Arguments")).font(.headline)
            ForEach($arguments.items) { $item in
                let index = arguments.items.firstIndex(where: { $0.id == item.id }) ?? 0
                let title = String(format: SkillInvocationArgumentsL10n.string("Argument %lld"), Int64(index + 1))
                HStack(alignment: .top) {
                    TextField(title, text: $item.value, axis: .vertical)
                        .font(.body.monospaced())
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .autocorrectionDisabled()
                        .accessibilityLabel(title)
                        .accessibilityIdentifier("hanlin-skill-argument-\(index + 1)")
                    Menu {
                        Button {
                            arguments.move(id: item.id, by: -1)
                        } label: {
                            Label(SkillInvocationArgumentsL10n.string("Move up"), systemImage: "arrow.up")
                        }
                        .disabled(index == 0)
                        Button {
                            arguments.move(id: item.id, by: 1)
                        } label: {
                            Label(SkillInvocationArgumentsL10n.string("Move down"), systemImage: "arrow.down")
                        }
                        .disabled(index == arguments.items.count - 1)
                        Button(role: .destructive) {
                            arguments.remove(id: item.id)
                        } label: {
                            Label(SkillInvocationArgumentsL10n.string("Remove argument"), systemImage: "minus.circle")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel(title)
                    .accessibilityIdentifier("hanlin-skill-argument-options-\(index + 1)")
                }
            }
            Button {
                arguments.append()
            } label: {
                Label(SkillInvocationArgumentsL10n.string("Add argument"), systemImage: "plus")
            }
            .accessibilityIdentifier("hanlin-skill-add-argument")
            Text(SkillInvocationArgumentsL10n.string("Each row is one argument. Empty rows, spaces, and line breaks are kept."))
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
}
