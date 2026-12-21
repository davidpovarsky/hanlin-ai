#!/usr/bin/env python3
"""Project canonical SDK translations into the host table AppIntents can index."""
import argparse
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "Packages/HanlinPresentationSDK/Sources/HanlinLocalization/Resources/Localizable.xcstrings"
OUTPUT = ROOT / "Packages/HanlinWidgetSDK/HostResources/HanlinAppIntents.xcstrings"
KEYS = (
    "Script Action",
    "Run Script Action",
    "Runs an action from an installed Hanlin Script package.",
    "Action",
    "Input",
    "Widget instance",
    "Choose an installed instance. Placements using the same instance share state.",
    "Open Hanlin Camera",
    "Opens Hanlin’s camera and visual analysis.",
    "Enable Hanlin Notifications",
    "Enables notifications for Hanlin after you grant system permission.",
    "Schedule an Alarm with Hanlin",
    "Schedules a system alarm at the time you choose.",
    "Hour",
    "Minute",
    "Title",
    "Schedule Alarm",
    "Enable Notifications",
    'Ask Hanlin',
    'Send a question and attachments through your Hanlin model or agent and return its response.',
    'Question',
    'Files',
    'URLs',
    'Model or Agent',
    'Conversation ID',
    "Leave empty to start a new conversation. Use a previous response's Conversation ID to continue.",
    'Response Mode',
    'Use Tools',
    'Attached Capabilities',
    'Attach available tools, skills, MiniApps, or MCP servers using the same selection as chat.',
    'Use Search',
    'Use Reasoning',
    'Thinking Length',
    'System Message',
    'Allow',
    'Decline',
    'Ask More',
    'Finish',
    'Hanlin Model or Agent',
    'Hanlin Capability',
    'Hanlin Response Mode',
    'Return Only',
    'Show Response',
    'Hanlin Response',
    'Response',
    'Status',
    'Model ID',
    'Model Record ID',
    'Schema Version',
    'Response JSON',
    'Open Hanlin to finish configuring your models, then run this shortcut again.',
    'Add a question, file, or URL.',
    'Choose an existing conversation ID or start a new conversation.',
    'The selected model is no longer available. Choose a model in Hanlin.',
    'The selected model does not accept images.',
    'The selected model does not support search.',
    'The selected model does not support reasoning.',
    'Enable tools to attach capabilities.',
    'This tool needs your existing approval. Run Ask Hanlin with Show Response to review it.',
    'The selected attachment is not a readable file.',
    'Hanlin did not complete this response.',
)

# New standalone Shortcuts and shared receipt UI use the same canonical table.
KEYS += (
    "Run MiniApp Action",
    "Runs a saved MiniApp action and returns its actual text, JSON or file result.",
    "Input Type",
    "JSON File",
    "Allow Long Running",
    "MiniApp Input",
    "Text",
    "Dictionary or List (JSON)",
    "MiniApp Action Result",
    "Invocation",
    "Refresh MiniApp Result",
    "Wait for MiniApp Result",
    "Waits for an existing MiniApp action and returns its text or JSON result without running it again.",
    "Running MiniApp action",
    "Preparing app storage",
    "Running saved action",
    "Action completed",
    "Choose a JSON file as input.",
    "The JSON file must contain UTF-8 text.",
    "This MiniApp action is no longer available. Select it again.",
    "This operation requires an interactive MiniApp window.",
    "This action receipt is no longer available in this app.",
    "Refresh result",
    "Action unavailable",
    "Waiting to run",
    "Running in MiniApps",
    "Action failed",
    "Action cancelled",
    "Package changed",
    "Action expired",
    "Continue in the app",
    "Action acknowledged",
    "The action returned a result that is available in the app.",
    "The installed package changed. Select its current action again.",
    "The package does not declare this action or input.",
    "Open the app to continue this action.",
    "The package reported an error. Open the app for details.",
    "The app was interrupted before a result was recorded.",
    "This action could not be completed.",
    "This action expired before it completed.",
    "This MiniApp invocation could not be found in this app.",
    "The MiniApp action did not complete successfully (%@).",
)

# Optional native List parameters use the same canonical translations.
KEYS += (
    "Text List",
    "Integer List",
    "Number List",
    "Boolean List",
)

# Existing AlarmKit Live Activity intents use this same host-localized table.
KEYS += (
    "Pause alarm countdown",
    "Resume alarm countdown",
    "Stop alarm",
    "Snooze alarm",
    "Alarm ID",
)

# Ask Hanlin forwards these optional values to the original request policy.
KEYS += ('Use Knowledge', 'Temperature', 'Top P', 'Maximum Output Tokens', 'The selected model does not support knowledge retrieval.')

# Ask tool mode binds the original request policy, including an explicit empty bound.
KEYS += ('Tool Mode', 'Off', 'App Defaults', 'Selected Only')

# Temporary Ask storage uses the original canonical host-localized table.
KEYS += ('Conversation Storage', 'Saved Conversation', 'Temporary Conversation', 'Temporary conversations stay in memory while Hanlin is running. Reuse their ID with Temporary Conversation. Finish closes them.')

# Original MiniApp result, Share and native-presentation strings.
KEYS += (
    "Get MiniApp Result",
    "Gets the recorded text, JSON or file result for an exact MiniApp invocation without opening the app or running the action again.",
    "Enter the invocation identifier returned by the MiniApp action.",
    "This MiniApp action has not finished yet. Get its result after it finishes.",
    "Request MiniApp Cancellation",
    "Requests cancellation for an exact MiniApp invocation without opening the app. Returns its recorded status; running work may still finish.",
    "Run MiniApp Snippet",
    "Runs an interactive MiniApp snippet and returns its result after you confirm.",
    "The MiniApp changed after this control was displayed. Try the current control again.",
    "This MiniApp has not supplied a result to confirm.",
    "This MiniApp presentation has already ended.",
    "Prepare MiniApp Share",
    "Prepares an installed MiniApp request for the Share action. Share the file with MiniApps, then use its command.id with Get MiniApp Result.",
    "This MiniApp's result requirements could not be checked.",
    "Some values do not meet this MiniApp's requirements. Update them and try again.",
    "Show MiniApp Snippet",
    "Runs a native presentation supplied by an installed MiniApp and shows its interactive result in Shortcuts.",
    "MiniApp snippet",
    "MiniApp Native Result",
    "Update MiniApp Snippet",
    "Set MiniApp Snippet Value",
    "Native presentation",
    "Native action",
    "The native presentation returned an invalid view.",
    "This presentation requires an active native renderer.",
    "Parameters JSON",
    "MiniApp",
    "The native presentation input could not be read.",
    "This native presentation is unavailable in the current installed package.",
    "The native presentation does not declare this action.",
    "The native presentation changed. Open it again to use the current version.",
    "The native presentation returned invalid state.",
    "Try again",
    "Value",
    "Widget parameter",
)

def render():
    catalog = json.loads(SOURCE.read_text())
    selected = {}
    for key in KEYS:
        entry = catalog["strings"][key]
        for language in ("en", "he", "zh-Hans"):
            unit = entry["localizations"][language]["stringUnit"]
            if unit["state"] != "translated" or not unit["value"]:
                raise ValueError(f"Missing original translation: {key} / {language}")
        selected[key] = entry
    return json.dumps({
        "sourceLanguage": catalog["sourceLanguage"],
        "strings": selected,
        "version": catalog["version"],
    }, ensure_ascii=False, indent=2) + "\n"


SHORTCUT_SOURCE = ROOT / "AI_HLY/Downstream/SystemIntegrations/ChavrusaSystemIntegrations.swift"
HOST_SOURCE = ROOT / "AI_HLY/AI_HLY.swift"
HOST_BEGIN = "// BEGIN GENERATED HANLIN APP SHORTCUTS"
HOST_END = "// END GENERATED HANLIN APP SHORTCUTS"

def render_shortcuts_host():
    """Apple's extractor requires builder syntax in the actual application target."""
    source = SHORTCUT_SOURCE.read_text()
    declaration = "public struct ChavrusaChatShortcuts: AppShortcutsProvider {\n"
    if source.count(declaration) != 1:
        raise ValueError("Expected the one original SDK AppShortcuts provider")
    start = source.index(declaration)
    end = source.index("\n}\n", start) + len("\n}")
    original = source[start:end]
    # Project the original declaration without re-authoring intents, phrases or titles.
    projected = original.replace(
        "public struct ChavrusaChatShortcuts:", "struct HanlinAppShortcuts:", 1
    ).replace("    public static var appShortcuts:", "    static var appShortcuts:", 1)
    if projected == original or projected.count("AppShortcut(") == 0:
        raise ValueError("Original SDK shortcut builder is missing")
    host = HOST_SOURCE.read_text()
    if host.count(HOST_BEGIN) != 1 or host.count(HOST_END) != 1:
        raise ValueError("Expected the one generated application shortcut region")
    prefix, region = host.split(HOST_BEGIN + "\n", 1)
    _, suffix = region.split(HOST_END, 1)
    return (prefix + HOST_BEGIN + "\n"
            + "// Generated from ChavrusaChatShortcuts by Scripts/SDK/generate_app_intents_resources.py.\n"
            + "// Edit the original SDK provider; --check verifies this host projection.\n"
            + projected + "\n" + HOST_END + suffix)

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    outputs = {OUTPUT: render(), HOST_SOURCE: render_shortcuts_host()}
    for path, expected in outputs.items():
        if args.check:
            if not path.exists() or path.read_text() != expected:
                raise SystemExit(f"AppIntents host projection is stale: {path.relative_to(ROOT)}; run Scripts/SDK/generate_app_intents_resources.py")
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(expected)
    print(f"AppIntents host projection: {len(KEYS)} keys (18 original retained), en/he/zh-Hans; canonical translations and original shortcut builder retained")

if __name__ == "__main__":
    main()
