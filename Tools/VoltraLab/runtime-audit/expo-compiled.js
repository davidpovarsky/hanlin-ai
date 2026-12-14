(function() {
const ScriptWidget = { createElement: React.createElement, Fragment: React.Fragment };
const factories = {"fixture.tsx": function(module, exports, require) {
"use strict";

Object.defineProperty(exports, "__esModule", {
  value: true
});
exports.default = Widget;

var _swiftUi = require("@expo/ui/swift-ui");

function Widget(props) {
  return /*#__PURE__*/ScriptWidget.createElement(_swiftUi.VStack, {
    spacing: 4
  }, /*#__PURE__*/ScriptWidget.createElement(_swiftUi.Text, null, props.label), /*#__PURE__*/ScriptWidget.createElement(_swiftUi.ProgressView, {
    value: props.value
  }), Array.from({
    length: props.rows
  }, (_, i) => /*#__PURE__*/ScriptWidget.createElement(_swiftUi.HStack, {
    key: i
  }, /*#__PURE__*/ScriptWidget.createElement(_swiftUi.Text, null, 'שלב ' + (i + 1)), /*#__PURE__*/ScriptWidget.createElement(_swiftUi.Spacer, null), /*#__PURE__*/ScriptWidget.createElement(_swiftUi.Text, null, String(i + 1)))));
}
}}; const cache = {};
function load(name, parent) {
if (["react", "react/jsx-runtime", "@expo/ui/swift-ui", "@expo/ui/swift-ui/modifiers"].includes(name)) return globalThis;
if (name[0] === ".") { const parts = parent.split("/"); parts.pop(); for (const part of name.split("/")) { if (part === "..") parts.pop(); else if (part !== ".") parts.push(part); } name = parts.join("/"); }
if (!factories[name]) { const resolved = [".js", ".jsx", ".ts", ".tsx"].map(ext => name + ext).find(p => factories[p]); if (!resolved) throw new Error("Unsupported widget import: " + name); name = resolved; }
if (cache[name]) return cache[name].exports; const module = {exports:{}}; cache[name] = module; factories[name](module, module.exports, child => load(child, name)); return module.exports; }
const entry = load("fixture.tsx", "");
if (typeof entry.default !== "function") throw new Error("Expo widget must export a default layout function");
return entry.default; })()