import Foundation
import Observation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI
@testable import HanlinLauncherLab

@MainActor @Suite("Actual mounted OpenUI stream continuity", .serialized)
struct LabOpenUIContinuityTests {
    @MainActor @Observable final class Driver {
        var part: MessageRichPart
        let state: MessageOpenUIStateStore
        var events: [PresentationRendererLifecycleEvent] = []
        var showsBlock = true
        var liveActions = 0
        init(part: MessageRichPart,state:MessageOpenUIStateStore) { self.part=part; self.state=state }
        func update(_ program: String, complete: Bool) {
            part = .init(id:part.id,identity:part.identity,streamOrder:part.streamOrder,
                catalogVersions:part.catalogVersions,payload:.openUI(program:program,target:.swiftui),isComplete:complete)
        }
        var mounts: [PresentationRendererGeneration] {
            events.compactMap { if case .mounted(let g) = $0 { return g }; return nil }
        }
        var invalidations: Int { events.filter { if case .invalidated = $0 { return true }; return false }.count }
    }
    struct Host: View {
        let driver: Driver
        var body: some View {
            ScrollView {
                OpenUIBlock(part:driver.part,state:driver.state,configuration:.init(policy:.localPreview),
                    onRendererLifecycle:{ driver.events.append($0) }) { _ in
                        throw LabRichFixtureError.externalActionDisabled
                    }
            }
        }
    }

    struct ReadOnlyHost: View {
        let driver: Driver
        var body: some View {
            ScrollView {
                if driver.showsBlock {
                    OpenUIBlock(part:driver.part,state:driver.state,
                      configuration:.init(policy:.live,editorialStyle:true)) { _ in
                        driver.liveActions += 1
                        throw LabRichFixtureError.externalActionDisabled
                    }
                }
            }
            .environment(\.locale,Locale(identifier:"en_US"))
            .environment(\.layoutDirection,.leftToRight)
        }
    }

    @Test func originalLiveReadOnlyProjectionSurvivesRemount() async throws {
        let host=try OpenUICatalogs.host(appID:"hanlin.launcher.lab")
        let identity=PresentationMessageIdentity(appID:host.appID,conversationID:UUID(),messageID:UUID())
        let profile=try ProfileResolver.resolve(host:host,conversationID:identity.conversationID)
        let state=MessageOpenUIStateStore(snapshot:.init(identity:identity,profile:profile))
        let part=MessageRichPart(id:"retained-live",identity:identity,streamOrder:0,
            catalogVersions:profile.catalogs.map(\.reference),
            payload:.openUI(program:"root = Stack([TextContent(\"Retained live information\")])",target:.swiftui),isComplete:true)
        let driver=Driver(part:part,state:state)
        let key=try #require(HanlinEditorialProjectionKey.admit(part:part,state:state,
          configuration:.init(policy:.live,editorialStyle:true),locale:"en_US",isRTL:false))
        let previewKey=try #require(HanlinEditorialProjectionKey.admit(part:part,state:state,
          configuration:.init(policy:.localPreview,editorialStyle:true),locale:"en_US",isRTL:false))
        #expect(key != previewKey)
        let scene=try #require(UIApplication.shared.connectedScenes.compactMap{$0 as? UIWindowScene}.first)
        let old=scene.windows.first{$0.isKeyWindow}
        let window=UIWindow(windowScene:scene)
        let controller=UIHostingController(rootView:ReadOnlyHost(driver:driver))
        window.rootViewController=controller;window.makeKeyAndVisible()
        controller.loadViewIfNeeded();controller.view.layoutIfNeeded()
        defer { window.isHidden=true;window.rootViewController=nil;old?.makeKey() }
        try await eventually("Original completed tree cached and evaluator retired") {
            HanlinEditorialProjectionCache.value(for:key) != nil && findWebView(controller.view) == nil
        }
        let tree=try #require(HanlinEditorialProjectionCache.value(for:key))
        #expect(String(decoding:try JSONEncoder().encode(tree),as:UTF8.self).contains("Retained live information"))
        #expect(HanlinEditorialProjectionCache.value(for:previewKey)==nil)
        driver.showsBlock=false
        try await Task.sleep(for:.milliseconds(150))
        driver.showsBlock=true
        try await Task.sleep(for:.milliseconds(200))
        controller.view.layoutIfNeeded()
        #expect(findWebView(controller.view)==nil)
        #expect(HanlinEditorialProjectionCache.value(for:key)==tree)
        #expect(driver.liveActions==0)
        print("LIVE_READ_ONLY_REMOUNT retained original projection, no additional live evaluator or action")
    }

    @Test func originalEditorialReplayHasNoAppendReset() throws {
        let host=try OpenUICatalogs.host(appID:"hanlin.launcher.lab")
        var changes=0
        var totalBlocks=0
        for fixture in ResponseFixture.editorialCases {
            let identity=PresentationMessageIdentity(appID:host.appID,conversationID:UUID(),messageID:UUID())
            let profile=try ProfileResolver.resolve(host:host,conversationID:identity.conversationID)
            var previous:[String:MessageRichPart]=[:], seen=Set<String>(), prefix=""
            let chunks=ChunkStyle.bursts.chunks(fixture.text)
            for (index,chunk) in chunks.enumerated() {
                prefix += chunk
                for p in OpenUIInlineParts.split(prefix,identity:identity,catalogs:profile.catalogs.map(\.reference),isStreaming:index < chunks.count-1) {
                    guard case .openUI = p.payload else { continue }
                    if let old=previous[p.id], old != p {
                        changes += 1
                        #expect(OpenUIStreamContinuity.retainsRenderer(from:old,to:p), "Append reset: \(fixture.rawValue) / \(p.id) / \(index)")
                    }
                    previous[p.id]=p; seen.insert(p.id)
                }
            }
            totalBlocks += seen.count
        }
        #expect(totalBlocks==20)
        #expect(changes>600)
        print("CONTINUITY_REPLAY \(totalBlocks) blocks, \(changes) append changes, zero replacements expected")
    }

    @Test func realWebKitKeepsGenerationAt15MillisecondsAndReplacesOnlyOnEdit() async throws {
        let host=try OpenUICatalogs.host(appID:"hanlin.launcher.lab")
        let identity=PresentationMessageIdentity(appID:host.appID,conversationID:UUID(),messageID:UUID())
        let profile=try ProfileResolver.resolve(host:host,conversationID:identity.conversationID)
        let state=MessageOpenUIStateStore(snapshot:.init(identity:identity,profile:profile))
        var program="root = Stack([TextContent(\"Initial\")"
        let driver=Driver(part:.init(id:"actual-stream",identity:identity,streamOrder:0,
            catalogVersions:profile.catalogs.map(\.reference),payload:.openUI(program:program,target:.swiftui),isComplete:false),state:state)
        let scene=try #require(UIApplication.shared.connectedScenes.compactMap{$0 as? UIWindowScene}.first)
        let old=scene.windows.first{$0.isKeyWindow}
        let window=UIWindow(windowScene:scene)
        let controller=UIHostingController(rootView:Host(driver:driver))
        window.rootViewController=controller;window.makeKeyAndVisible()
        controller.loadViewIfNeeded();controller.view.layoutIfNeeded()
        defer { window.isHidden=true; window.rootViewController=nil;old?.makeKey() }
        try await eventually("Initial renderer") { driver.mounts.count == 1 && findWebView(controller.view) != nil }
        let web=try #require(findWebView(controller.view))
        let first=try #require(driver.mounts.first)
        try await eventuallyAsync("Initial original interpreter ACK") {
            (try? await web.callAsyncJavaScript("await window.hanlinOpenUI.commit(generation,0);return true",
              arguments:["generation":first.generation],in:nil,contentWorld:.page) as? Bool) == true
        }
        _=try await web.callAsyncJavaScript("""
            window.__streamInputs=[];
            const original=window.hanlinOpenUI.update;
            window.hanlinOpenUI.update=input=>{window.__streamInputs.push({generation:input.generation,complete:input.complete,length:input.program.length,sequence:input.updateSequence});return original(input)};
            """,arguments:[:],in:nil,contentWorld:.page)
        for n in 1...40 {
            program += ",TextContent(\"Row \(n)\")"
            driver.update(program,complete:false)
            controller.view.layoutIfNeeded()
            try await Task.sleep(for:.milliseconds(15))
        }
        program += "])"
        driver.update(program,complete:true)
        try await eventuallyAsync("Final exact program frontier") {
            (try? await web.callAsyncJavaScript("return window.__streamInputs.at(-1)?.complete === true && window.__streamInputs.at(-1)?.length === length",
              arguments:["length":program.utf16.count],in:nil,contentWorld:.page) as? Bool)==true
        }
        let stats=try await web.callAsyncJavaScript("return window.__streamInputs",arguments:[:],in:nil,contentWorld:.page)
        let inputs=try #require(stats as? [[String:Any]])
        #expect(!inputs.isEmpty)
        #expect(inputs.count < 41)
        #expect(inputs.allSatisfy{$0["generation"] as? Int == first.generation})
        #expect(driver.mounts.count==1)
        #expect(driver.invalidations==0)
        #expect(findWebView(controller.view) === web)
        print("MOUNTED_STREAM_15MS inputs=\(inputs.count)/41 generation=\(first.generation) mounts=\(driver.mounts.count) invalidations=\(driver.invalidations)")
        driver.update("root = Stack([TextContent(\"Edited replacement\")])",complete:true)
        try await eventually("True replacement invalidates once") { driver.mounts.count==2 && driver.invalidations==1 }
        let replacement=try #require(driver.mounts.last)
        #expect(replacement.generation != first.generation)
        try await eventuallyAsync("Replacement original interpreter ACK") {
            (try? await web.callAsyncJavaScript("await window.hanlinOpenUI.commit(generation,0);return true",
              arguments:["generation":replacement.generation],in:nil,contentWorld:.page) as? Bool)==true
        }
        do {
            _=try await web.callAsyncJavaScript("await window.hanlinOpenUI.commit(generation,0)",arguments:["generation":first.generation],in:nil,contentWorld:.page)
            Issue.record("Stale generation was accepted")
        } catch { }
    }

    private func eventually(_ label:String, _ condition:@MainActor ()->Bool) async throws {
        let deadline=ContinuousClock.now.advanced(by:.seconds(15))
        while !condition() && ContinuousClock.now<deadline { try await Task.sleep(for:.milliseconds(30)) }
        try #require(condition(),Comment(rawValue:label))
    }
    private func eventuallyAsync(_ label:String,_ condition:@MainActor () async -> Bool) async throws {
        let deadline=ContinuousClock.now.advanced(by:.seconds(15))
        var done=await condition()
        while !done && ContinuousClock.now<deadline { try await Task.sleep(for:.milliseconds(30));done=await condition() }
        try #require(done,Comment(rawValue:label))
    }
    private func findWebView(_ view:UIView)->WKWebView? {
        if let w=view as? WKWebView{return w}
        for child in view.subviews { if let w=findWebView(child){return w} }
        return nil
    }
}
