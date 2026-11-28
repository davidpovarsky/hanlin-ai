//
//  ScriptWidgetElementTagToggle.swift
//  ScriptWidget
//
//  Created by zhufeng on 2023/10/8.
//

import Foundation
import SwiftUI
import SwiftyJSON

@MainActor
class ScriptWidgetElementTagToggle {

    static func buildView(_ element: ScriptWidgetRuntimeElement, _ context: ScriptWidgetElementContext) -> AnyView {
        return AnyView(Self.buildToggle(
            element: element,
            context: context
        ))
    }

    @ViewBuilder private static func buildToggle(element: ScriptWidgetRuntimeElement, context: ScriptWidgetElementContext) -> some View {
        let on = self.getToggleValue(element)
        if let declaration = context.declaration(for: element),
           (element.getPropString("stateKey") == declaration.stateKey || declaration.kind == .function) {
            let command = context.command(for: element, declaration: declaration, desiredValue: !on)
            if let builder = context.nativeActionBuilder {
                // The host supplies a real native Toggle appropriate to its
                // surface; keep the original label and attribute modifiers.
                builder(command, AnyView(toggleLabel(element: element, context: context)))
                .modifier(ScriptWidgetAttributeGeneralModifier(element, context))
            } else if let intent = try? HanlinSetWidgetValueIntent(command: command, value: !on) {
                if context.actionContext.presentation != nil || context.actionContext.environment["liveActivity"] == .bool(true) {
                    Toggle(isOn: on, intent: intent) { toggleLabel(element: element, context: context) }
                        .modifier(ScriptWidgetAttributeGeneralModifier(element, context))
                } else if let widgetIntent = try? HanlinSetExtensionWidgetValueIntent(wrapping: intent) {
                    Toggle(isOn: on, intent: widgetIntent) { toggleLabel(element: element, context: context) }
                        .modifier(ScriptWidgetAttributeGeneralModifier(element, context))
                } else {
                    Toggle(isOn: .constant(on)) { toggleLabel(element: element, context: context) }
                        .disabled(true)
                        .modifier(ScriptWidgetAttributeGeneralModifier(element, context))
                }
            }
        } else {
            Toggle(isOn: .constant(on)) { toggleLabel(element: element, context: context) }
                .disabled(true)
                .modifier(ScriptWidgetAttributeGeneralModifier(element, context))
        }
    }

    @ViewBuilder private static func toggleLabel(element: ScriptWidgetRuntimeElement, context: ScriptWidgetElementContext) -> some View {
        ForEach(element.childrenAsElements()) { item -> AnyView in
            ScriptWidgetElementView.buildView(element: item, context: context)
        }
    }

    static func getToggleActionFunctionName(_ element: ScriptWidgetRuntimeElement) -> String {
        guard let functionName = element.getPropString("onClick") else { return "" }
        return functionName
    }

    static func getToggleValue(_ element: ScriptWidgetRuntimeElement) -> Bool {
        return element.getPropBool("on") ?? false
    }

}
