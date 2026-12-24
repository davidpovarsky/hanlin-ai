/// Lets an embedding app call MiniApps by its own name.
///
/// An app may present them as "add-ons" or call the assistant something else.
/// Without this hook its menus say one name and our windows another. The key is
/// the English text; `nil` keeps the original wording, so other hosts see no change.
@MainActor
public enum MiniAppHostText {
    public static var resolve: (String) -> String? = { _ in nil }

    public static func string(_ key: String, original: @autoclosure () -> String) -> String {
        resolve(key) ?? original()
    }
}
