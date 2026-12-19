#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import HanlinLocalization

/// The host admits an isolated draft or explicitly returns its unsent input.
public struct HanlinPrivateModeButton: View {
    private let isPrivate: Bool
    private let action: @MainActor () -> Void

    public init(isPrivate: Bool, action: @escaping @MainActor () -> Void) {
        self.isPrivate = isPrivate
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Label {
                Text(" 临 时 对 话 模 式 ", bundle: HanlinLocalization.bundle)
            } icon: {
                Image(systemName: isPrivate ? "lock.fill" : "lock.open")
                    .contentTransition(.symbolEffect(.replace))
            }
            .labelStyle(.iconOnly)
        }
        .accessibilityAddTraits(isPrivate ? .isSelected : [])
        .accessibilityIdentifier("hanlin-temporary-chat-toggle")
    }
}

/// Modular native toolbar. The host owns its destination, menus and principal
/// content; the SDK never creates, clears or renames a conversation on its own.
/// The system owns placement, glass grouping, RTL and overflow.
public struct HanlinChatNavigationToolbar<Principal: View, Actions: View>: ToolbarContent {
    private let principal: Principal
    private let actions: Actions
    private let onNewChat: (@MainActor () -> Void)?
    private let newChatEnabled: Bool
    private let showsMore: Bool

    public init(onNewChat: (@MainActor () -> Void)? = nil, newChatEnabled: Bool = true,
                showsMore: Bool = true,
                @ViewBuilder principal: () -> Principal,
                @ViewBuilder actions: () -> Actions) {
        self.onNewChat = onNewChat; self.newChatEnabled = newChatEnabled
        self.showsMore = showsMore
        self.principal = principal(); self.actions = actions()
    }

    public var body: some ToolbarContent {
        ToolbarItem(placement: .principal) { principal }
        ToolbarItemGroup(placement: .topBarTrailing) {
            if let onNewChat {
                Button(action: onNewChat) {
                    Label { Text("New chat", bundle: HanlinLocalization.bundle) } icon: {
                        Image(systemName: "square.and.pencil")
                    }.labelStyle(.iconOnly)
                }
                .disabled(!newChatEnabled)
                .accessibilityIdentifier("hanlin-chat-compose-new")
            }
            if showsMore {
                Menu {
                    actions
                } label: {
                    Label { Text("More", bundle: HanlinLocalization.bundle) } icon: {
                        Image(systemName: "ellipsis")
                    }.labelStyle(.iconOnly)
                }
                .accessibilityIdentifier("hanlin-chat-more-menu")
            }
        }
    }
}
#endif
