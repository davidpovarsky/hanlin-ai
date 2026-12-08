import Foundation
import Testing
import HanlinPresentationKit

@Suite("OpenUI stream framing and generation continuity")
struct OpenUIStreamContinuityTests {
    let owner = PresentationMessageIdentity(appID: "continuity.test", conversationID: UUID(), messageID: UUID())
    func part(_ program: String, complete: Bool = false,
              identity: PresentationMessageIdentity? = nil, target: OpenUIRenderTarget = .swiftui,
              catalog: PresentationReference = .init("openui.original")) -> MessageRichPart {
        .init(id: "block", identity: identity ?? owner, streamOrder: 0,
              catalogVersions: [catalog], payload: .openUI(program: program, target: target), isComplete: complete)
    }
    @Test func continuationVersusReplacement() {
        let a = part("root = Stack([")
        let b = part("root = Stack([TextContent(\"שלום\")])")
        let c = part("root = Stack([TextContent(\"שלום\")])", complete: true)
        #expect(OpenUIStreamContinuity.retainsRenderer(from:a,to:b))
        #expect(OpenUIStreamContinuity.retainsRenderer(from:b,to:c))
        #expect(OpenUIStreamContinuity.retainsRenderer(from:c,to:c))
        #expect(!OpenUIStreamContinuity.retainsRenderer(from:c,to:b))
        #expect(!OpenUIStreamContinuity.retainsRenderer(from:c,to:part("root = Stack([])",complete:true)))
        #expect(!OpenUIStreamContinuity.retainsRenderer(from:a,to:part("different")))
        #expect(!OpenUIStreamContinuity.retainsRenderer(from:a,to:part("root = Stack([",target:.react)))
        #expect(!OpenUIStreamContinuity.retainsRenderer(from:a,to:part("root = Stack([",catalog:.init("other"))))
        #expect(!OpenUIStreamContinuity.retainsRenderer(from:a,to:part("root = Stack([",identity:.init(appID:"continuity.test",conversationID:UUID(),messageID:UUID()))))
    }

    @Test func incompleteFenceNeverRetractsProgram() throws {
        let fence = String(repeating: String(UnicodeScalar(96)!), count: 3)
        let program = "root = Stack([TextContent(\"שלום\")])\n"
        let prefix = "Before\n" + fence + "openui-lang renderTarget=swiftui\n" + program
        var previous: MessageRichPart?
        for suffix in ["",String(fence.prefix(1)),String(fence.prefix(2)),fence,fence+"\n",fence+"\nAfter"] {
            let p = try #require(OpenUIInlineParts.split(prefix+suffix,identity:owner,
              catalogs:[.init("openui.original")],isStreaming:true).first {
                  if case .openUI = $0.payload { return true }; return false
              })
            #expect(p.payload == .openUI(program: program,target:.swiftui))
            if let previous { #expect(OpenUIStreamContinuity.retainsRenderer(from:previous,to:p)) }
            previous = p
        }
        let final = OpenUIInlineParts.split(prefix+fence,identity:owner,catalogs:[.init("openui.original")],isStreaming:false)
        #expect(final.last?.isComplete == true)
    }
}
