import Foundation
import JavaScriptCore
import Dispatch

@main struct Audit {
    static func main() throws {
        func read(_ name: String) throws -> String {
            try String(contentsOfFile: name, encoding: .utf8)
        }
        let bundle = try read("ExpoWidgets.bundle")
        let interactions = try read("HanlinExpoWidgetInteractions.js")
        let layout = try read("expo-compiled.js")
        func render(_ props: [String: Any]) throws -> Data {
            guard let ctx = JSContext() else { throw NSError(domain:"Audit",code:1) }
            let check: @convention(block) () -> Void = {}
            ctx.setObject(check, forKeyedSubscript: "__scriptWidgetCheckExecution" as NSString)
            ctx.evaluateScript(bundle)
            ctx.evaluateScript(interactions)
            let prepared = ctx.evaluateScript("(" + layout + ")")
            ctx.setObject(prepared, forKeyedSubscript:"__expoWidgetLayout" as NSString)
            let environment: [String:Any] = ["widgetFamily":"systemMedium","family":"systemMedium","timestamp":1800000000000 as Int64]
            let node = ctx.objectForKeyedSubscript("__expoWidgetRender").call(withArguments:[props, environment])
            guard ctx.exception == nil, let node, !node.isUndefined, !node.isNull,
                  let text = ctx.objectForKeyedSubscript("JSON").invokeMethod("stringify",withArguments:[node])?.toString()
            else { throw NSError(domain:"Audit",code:2,userInfo:[NSLocalizedDescriptionKey:ctx.exception?.toString() ?? "No tree"]) }
            let data = Data(text.utf8)
            _ = try JSONSerialization.jsonObject(with:data)
            return data
        }
        func ms(_ since: UInt64) -> Double { Double(DispatchTime.now().uptimeNanoseconds-since)/1_000_000 }
        func stats(_ values:[Double]) -> [String:Double] {
            let v=values.sorted()
            return ["p50_ms":v[v.count/2],"p95_ms":v[Int(ceil(Double(v.count)*0.95))-1]]
        }
        var output = [[String:Any]]()
        for rows in [1,6,24] {
            let props:[String:Any] = ["label":"בדיקות פיתוח","value":0.78,"rows":rows]
            let reference = try Data(contentsOf:URL(fileURLWithPath:"expo-tree-\(rows).json"))
            let expected = try JSONSerialization.jsonObject(with:reference) as! NSDictionary
            let first = try render(props)
            let actual = try JSONSerialization.jsonObject(with:first) as! NSDictionary
            guard actual.isEqual(expected) else { throw NSError(domain:"Audit",code:3,userInfo:[NSLocalizedDescriptionKey:"Node/JSC tree differs for \(rows) rows"]) }
            let changed = try render(["label":"עדכון","value":0.91,"rows":rows])
            guard String(decoding:changed,as:UTF8.self).contains("עדכון"), changed != first else { throw NSError(domain:"Audit",code:4) }
            var cold=[Double](), parse=[Double]()
            for _ in 0..<30 {
                let start=DispatchTime.now().uptimeNanoseconds
                let data=try render(props)
                cold.append(ms(start))
                guard data == first else { throw NSError(domain:"Audit",code:5) }
            }
            for _ in 0..<1000 {
                let start=DispatchTime.now().uptimeNanoseconds
                let tree=try JSONSerialization.jsonObject(with:first)
                parse.append(ms(start))
                guard let dictionary=tree as? NSDictionary, dictionary.count>0 else { throw NSError(domain:"Audit",code:6) }
            }
            output.append(["rows":rows,"treeBytes":first.count,"nodeTreeMatches":true,"renderSamples":30,"parseSamples":1000,"coldJSCAndFoundationDecode":stats(cold),"preparedFoundationDecode":stats(parse)])
        }
        let report:[String:Any]=["scope":"macOS JavaScriptCore original verified Expo JS assets + standalone wrapper mirroring runtime call; not iOS/WidgetKit/SwiftUI render or package integration","results":output]
        let bytes=try JSONSerialization.data(withJSONObject:report,options:[.sortedKeys,.prettyPrinted])
        print(String(decoding:bytes,as:UTF8.self))
    }
}
