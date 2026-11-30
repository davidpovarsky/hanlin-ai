"""Bind actual old emitted App Intents metadata; this is not saved-action acceptance."""
from collections import Counter
import hashlib
import json


def canonical(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=False, allow_nan=False)


def parameters_equal(actual, expected):
    if type(actual) is not list or type(expected) is not list or len(actual) != len(expected):
        return False
    for actual_parameter, expected_parameter in zip(actual, expected):
        if type(actual_parameter) is not dict or type(expected_parameter) is not dict:
            return False
        actual_parameter = dict(actual_parameter)
        expected_parameter = dict(expected_parameter)
        if actual_parameter.get("name") == expected_parameter.get("name") == "input":
            actual_types = actual_parameter.pop("resolvableInputTypes", None)
            expected_types = expected_parameter.pop("resolvableInputTypes", None)
            if type(actual_types) is not list or type(expected_types) is not list:
                return False
            if Counter(canonical(value) for value in actual_types) != Counter(canonical(value) for value in expected_types):
                return False
        if canonical(actual_parameter) != canonical(expected_parameter):
            return False
    return True


def admit(document, expected):
    actions = document["actions"]
    assert type(actions) is dict
    action = actions["HanlinRunMiniAppShortcutIntent"]
    assert action["identifier"] == "HanlinRunMiniAppShortcutIntent"
    assert action["fullyQualifiedTypeName"] == "HanlinMiniApps.HanlinRunMiniAppShortcutIntent"
    assert [row["name"] for row in action["parameters"]] == ["action", "inputType", "input", "jsonFile", "allowLongRunning"]
    assert parameters_equal(action["parameters"], expected["parameters"])
    assert canonical(action["outputType"]) == canonical(expected["outputType"])
    values = [row for row in document["enums"] if row["identifier"] == "MiniAppsShortcutInputType"]
    assert len(values) == 1
    assert [row["identifier"] for row in values[0]["cases"]] == ["text", "json", "jsonFile"]
    assert canonical(values[0]["cases"]) == canonical(expected["enumCases"])
    entity = document["entities"]["HanlinScriptActionEntity"]
    assert canonical(entity) == canonical(expected["entity"])
    assert canonical(action["actionConfiguration"]) == canonical(expected["actionConfiguration"])
    return {"action": action, "inputType": values[0], "actionEntity": entity}


def capture(app, evidence, binding):
    path = app / "Metadata.appintents/extract.actionsdata"
    assert path.is_file() and not path.is_symlink()
    raw = path.read_bytes()
    selected = admit(json.loads(raw), binding["expectedOldMetadata"])
    destination = evidence / "actual-old-app-metadata"
    destination.mkdir(exist_ok=False)
    copied = []
    for name in ("extract.actionsdata", "extract.packagedata", "version.json"):
        source = app / "Metadata.appintents" / name
        assert source.is_file() and not source.is_symlink()
        content = source.read_bytes()
        (destination / name).write_bytes(content)
        copied.append({"path": name, "bytes": len(content), "sha256": hashlib.sha256(content).hexdigest()})
    (destination / "selected-five-parameter-metadata.json").write_text(json.dumps(selected, indent=2) + "\n")
    return {"status": "ACTUAL_OLD_FIVE_PARAMETER_METADATA_EMITTED_AND_BOUND",
            "source": binding["source"], "productCodeBaseline": binding["productCodeBaseline"],
            "actionsDataSHA256": hashlib.sha256(raw).hexdigest(),
            "parameterIdentifiers": [row["name"] for row in selected["action"]["parameters"]],
            "enumCases": [row["identifier"] for row in selected["inputType"]["cases"]],
            "files": copied, "savedShortcutOrMigrationAcceptance": "NOT_RUN"}
