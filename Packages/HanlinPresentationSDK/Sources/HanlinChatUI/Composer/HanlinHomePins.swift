import SwiftUI
import Foundation

/// Persist only stable catalog identities. Actions and availability always
/// come from the current host, never from a saved copy of a descriptor.
public struct HanlinHomePins: RawRepresentable, Equatable, Sendable {
    public static let key = "hanlin.composer.homePins.v1"
    public private(set) var ids: [String] = []

    public init() {}

    public init(rawValue: String) {
        let entries = (try? JSONDecoder().decode([String].self, from: Data(rawValue.utf8))) ?? []
        var seen = Set<String>()
        ids = entries.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    public var rawValue: String {
        (try? JSONEncoder().encode(ids)).map { String(decoding: $0, as: UTF8.self) } ?? "[]"
    }

    public func contains(_ id: String) -> Bool { ids.contains(id) }

    public mutating func toggle(_ id: String) {
        guard !id.isEmpty else { return }
        if contains(id) { ids.removeAll { $0 == id } }
        else { ids.insert(id, at: 0) }
    }

    public func available<T>(_ items: [T], id: (T) -> String) -> [T] {
        let catalog = Dictionary(items.map { (id($0), $0) }, uniquingKeysWith: { first, _ in first })
        return ids.compactMap { catalog[$0] }
    }
}

private struct HanlinPinMenu<Extra: View>: ViewModifier {
    let id: String
    let extra: Extra
    @AppStorage(HanlinHomePins.key) private var pins = HanlinHomePins()
    @Environment(\.locale) private var locale
    @Environment(\.layoutDirection) private var direction
    let hebrew: Bool?

    func body(content: Content) -> some View {
        let he = hebrew ?? (locale.language.languageCode?.identifier == "he" || direction == .rightToLeft)
        let pinned = pins.contains(id)
        let title = pinned ? (he ? "הסרת הצמדה" : "Unpin from home") : (he ? "הצמדה למסך הבית" : "Pin to home")
        content
            .contextMenu {
                Button { pins.toggle(id) } label: {
                    Label(title, systemImage: pinned ? "pin.slash" : "pin")
                }
                .accessibilityIdentifier((pinned ? "hanlin-unpin-" : "hanlin-pin-") + id)
                extra
            }
            .accessibilityAction(named: Text(title)) { pins.toggle(id) }
    }
}

public extension View {
    func hanlinHomePin(_ id: String, hebrew: Bool? = nil) -> some View {
        modifier(HanlinPinMenu(id: id, extra: EmptyView(), hebrew: hebrew))
    }

    func hanlinHomePin<Extra: View>(_ id: String, @ViewBuilder extra: () -> Extra) -> some View {
        modifier(HanlinPinMenu(id: id, extra: extra(), hebrew: nil))
    }
}
