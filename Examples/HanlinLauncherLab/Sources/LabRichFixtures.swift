import Foundation
import HanlinPresentationKit

struct LabSourceSheet: Identifiable {
    let id = UUID()
    let sources: [HanlinSourceReference]
}

enum LabRichFixtureError: Error { case externalActionDisabled }

/// Local example payloads through the original native interpreters, not alternate renderers.
enum LabRichFixtures {
    static let openUIAnswer = """
    Native OpenUI tabs rendered inside the original assistant message.

    ```openui-lang renderTarget=swiftui
    $first = "First א🌱"
    $second = "Second ב🌿"
    first = TabItem("first", "First", [TextContent($first)])
    second = TabItem("second", "Second", [TextContent($second)])
    root = Tabs([first, second])
    ```

    Select either tab. No service or tool is called.
    """
    static let formFrames = [
        #"{"version":"1.0","createSurface":{"surfaceId":"lab-form","catalogId":"https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json"}}"#,
        #"{"version":"1.0","updateDataModel":{"surfaceId":"lab-form","path":"/","value":{"name":"שלום"}}}"#,
        #"{"version":"1.0","updateComponents":{"surfaceId":"lab-form","components":[{"id":"root","component":"Card","child":"fields"},{"id":"fields","component":"Column","children":["greeting","name","submit"]},{"id":"greeting","component":"Text","text":{"@path":"/name"}},{"id":"name","component":"TextField","label":"Name","value":{"@path":"/name"}},{"id":"submit","component":"Button","child":"submitLabel","action":{"event":{"name":"submit","context":{"name":{"@path":"/name"}}}}},{"id":"submitLabel","component":"Text","text":"Continue"}]}}"#
    ]
}
