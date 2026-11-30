//
//  ScriptWidgetElementTagButton.swift
//  ScriptWidget
//
//  Created by zhufeng on 2023/10/7.
//
import Foundation
import SwiftUI
import SwiftyJSON

@MainActor
class ScriptWidgetElementTagButton {

    private enum ButtonAction {
        case reload
        case declared(String)
        case callFunction(String)
    }

    static func buildView(_ element: ScriptWidgetRuntimeElement, _ context: ScriptWidgetElementContext) -> AnyView {
        return AnyView(Self.buildButton(
            element: element,
            context: context
        ))
    }

    @ViewBuilder private static func buildButton(element: ScriptWidgetRuntimeElement, context: ScriptWidgetElementContext) -> some View {
        if let declaration = context.declaration(for: element) {
            let command = context.command(for: element, declaration: declaration)
            // Hanlin adaptation: only an explicitly declared Host action leaves
            // the original ScriptWidget callback runtime for foreground work.
            if declaration.kind == .hostAction {
                if context.actionContext.presentation == nil,
                   let intent = try? HanlinWidgetHostActionIntent(command: command) {
                    Button(intent: intent) { buttonLabel(element: element, context: context) }
                        .modifier(ScriptWidgetAttributeGeneralModifier(element, context))
                } else {
                    Button(action: {}) { buttonLabel(element: element, context: context) }
                        .disabled(true)
                        .accessibilityHint("Widget action is unavailable")
                        .modifier(ScriptWidgetAttributeGeneralModifier(element, context))
                }
            } else if let builder = context.nativeActionBuilder {
                builder(command, AnyView(buttonLabel(element: element, context: context)))
                    .modifier(ScriptWidgetAttributeGeneralModifier(element, context))
            } else if let intent = try? HanlinGenericWidgetActionIntent(command: command) {
                if context.actionContext.presentation != nil || context.actionContext.environment["liveActivity"] == .bool(true) {
                    Button(intent: intent) { buttonLabel(element: element, context: context) }
                        .modifier(ScriptWidgetAttributeGeneralModifier(element, context))
                } else if let widgetIntent = try? HanlinWidgetExtensionActionIntent(wrapping: intent) {
                    Button(intent: widgetIntent) { buttonLabel(element: element, context: context) }
                        .modifier(ScriptWidgetAttributeGeneralModifier(element, context))
                } else {
                    Button(action: {}) { buttonLabel(element: element, context: context) }
                        .disabled(true)
                        .accessibilityHint("Widget action is unavailable")
                        .modifier(ScriptWidgetAttributeGeneralModifier(element, context))
                }
            }
        } else {
            Button(action: {}) { buttonLabel(element: element, context: context) }
                .disabled(true)
                .accessibilityHint("Widget action is unavailable")
                .modifier(ScriptWidgetAttributeGeneralModifier(element, context))
        }
    }

    @ViewBuilder private static func buttonLabel(element: ScriptWidgetRuntimeElement, context: ScriptWidgetElementContext) -> some View {
        ForEach(element.childrenAsElements()) { item -> AnyView in
            ScriptWidgetElementView.buildView(element: item, context: context)
        }
    }

    private static func getButtonAction(_ element: ScriptWidgetRuntimeElement) -> ButtonAction {
        if let action = element.getPropString("action")?.lowercased(), action == "reload" {
            return .reload
        }
        if let actionID = element.getPropString("actionID"), !actionID.isEmpty {
            return .declared(actionID)
        }
        let functionName = element.getPropString("onClick") ?? ""
        return .callFunction(functionName)
    }

}
