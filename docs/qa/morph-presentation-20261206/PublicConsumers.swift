import SwiftUI
import HanlinChatUI

@MainActor
struct ExplicitMorphConsumer: View {
    @State private var expanded = false
    @State private var page: String?
    var body: some View {
        HanlinMorphComposer(isExpanded: $expanded, activePage: $page,
            presentation: HanlinMorphPresentation(isExpanded: expanded, activePage: page),
            availableHeight: 700, accessoryHeight: 0, inputHeight: 96,
            title: { _ in "Actions" }, subtitle: { _ in "" }, backIdentifier: { _ in "back" },
            onOpen: {}, onBackgroundTap: {}, onToolbarHeightChange: { _ in },
            home: { Text("Home") }, detail: { Text($0) }, input: { Text("Input") })
    }
}

@MainActor
struct ExistingBindingMorphConsumer: View {
    @State private var expanded = false
    @State private var page: String?
    var body: some View {
        HanlinMorphComposer(isExpanded: $expanded, activePage: $page,
            availableHeight: 700, accessoryHeight: 0, inputHeight: 96,
            title: { _ in "Actions" }, subtitle: { _ in "" }, backIdentifier: { _ in "back" },
            onOpen: {}, onBackgroundTap: {}, onToolbarHeightChange: { _ in },
            home: { Text("Home") }, detail: { Text($0) }, input: { Text("Input") })
    }
}
