import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptExtensions
import HanlinWidgetCompiler
import Testing

@Suite("Standalone ScriptWidget TSX preparation and native execution")
struct HanlinStandaloneScriptWidgetTSXTests {
    @Test(arguments: [
        "const title: string = 'שלום'; $render(<text>{title}</text>);",
        "type P = { title: string }; function Card(p: P) { return <text>{p.title}</text>; } $render(<Card title='שלום'/>);",
        "const labels: string[] = ['שלום']; $render(<text>{labels[0]}</text>);",
        "const visible: boolean = true; $render(<text>{visible ? 'שלום' : 'אחר'}</text>);"
    ])
    func typedStandaloneSourceRunsThroughOriginalRuntime(source: String) throws {
        let path = "native/widget.tsx"
        let program = try HanlinWidgetCompiler.preparePresentation(
            .init(engine: .scriptwidget, sourcePath: path, sourceFormat: "tsx"),
            files: [path: Data(source.utf8)])
        let result = try HanlinScriptWidgetRuntime.shared.run(
            program: program, values: [:], environment: [:])
        #expect(result.node.tag == "text")
        #expect(result.node.children.contains(.value(.string("שלום"))))
    }

    @Test func typedStandaloneLoopKeepsNativeChildren() throws {
        let path = "native/list.tsx"
        let source = """
            const values: number[] = [1, 2, 3];
            $render(<vstack>{values.map(v => <text>{String(v)}</text>)}</vstack>);
            """
        let program = try HanlinWidgetCompiler.preparePresentation(
            .init(engine: .scriptwidget, sourcePath: path, sourceFormat: "tsx"),
            files: [path: Data(source.utf8)])
        let result = try HanlinScriptWidgetRuntime.shared.run(
            program: program, values: [:], environment: [:])
        #expect(result.node.tag == "vstack")
        let children = result.node.children.compactMap { child -> HanlinScriptWidgetPreparedNode? in
            if case let .element(node) = child { return node }
            return nil
        }
        #expect(children.map(\.tag) == ["text", "text", "text"])
        for (index, child) in children.enumerated() {
            #expect(child.children.contains(.value(.string(String(index + 1)))))
        }
    }
}
