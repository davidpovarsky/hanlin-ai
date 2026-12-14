#!/usr/bin/env python3
"""Prepare the bounded original-consent source fixture, without building the app.

Consent and ApprovalStore are compiled whole. Platform/HostContracts are the
unchanged original source closure. ChatCore/AgentCore contain ONLY their exact
approval DTO declarations: this fixture is not Core/provider/app integration.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess


def digest(data):
    return hashlib.sha256(data).hexdigest()


def blob(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()


def declaration(data, name):
    text = data.decode("utf-8")
    start = text.index("public struct " + name + ":")
    opening = text.index("{", start)
    depth = 1
    end = opening + 1
    while depth:
        if text[end] == "{":
            depth += 1
        elif text[end] == "}":
            depth -= 1
        end += 1
    return (text[start:end] + "\n").encode()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("repository", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--revision", default="3ef963d26b718128738a3d13817b4ca29a5dcf74")
    parser.add_argument("--source-overrides", type=Path,
                        help="Exact original files, keyed by repository-relative path; hashes must match Git.")
    parser.add_argument("--candidate", type=Path, required=True)
    parser.add_argument("--tests", type=Path, required=True)
    args = parser.parse_args()
    if args.output.exists():
        raise SystemExit("Fixture output must be a new directory.")
    env = dict(os.environ, GIT_NO_LAZY_FETCH="1")
    git = ["git", "-C", str(args.repository)]
    entries = subprocess.check_output(git + ["ls-tree", "-r", "-z", args.revision], env=env)
    tree = {}
    for entry in entries.split(b"\0"):
        if entry:
            metadata, path = entry.split(b"\t", 1)
            mode, kind, sha = metadata.split()
            if kind == b"blob":
                tree[os.fsdecode(path)] = sha.decode()
    receipt = {"revision": args.revision, "scope": "whole original Consent/Store; original Contracts; approval DTO-only Core dependencies", "inputs": []}

    def original(path):
        candidates = ([args.source_overrides / path] if args.source_overrides else []) + [args.repository / path]
        for candidate in candidates:
            if candidate.is_file():
                data = candidate.read_bytes()
                if blob(data) == tree[path]:
                    break
        else:
            data = subprocess.check_output(git + ["cat-file", "blob", args.revision + ":" + path], env=env)
        if blob(data) != tree[path]:
            raise ValueError("Original source differs: " + path)
        receipt["inputs"].append({"path": path, "gitBlob": tree[path], "sha256": digest(data), "bytes": len(data)})
        return data

    files = {}
    roots = {
        "Packages/HanlinPlatform/Sources/HanlinPlatformContracts/": "Sources/HanlinPlatformContracts/",
        "Packages/HanlinAgentSDK/Sources/HanlinHostContracts/": "Sources/HanlinHostContracts/",
    }
    for path in sorted(tree):
        for source, destination in roots.items():
            if path.startswith(source):
                files[destination + path[len(source):]] = original(path)
    consent_path = "AI_HLY/Downstream/ChatCore/HanlinAppToolConsent.swift"
    files["Sources/AI_Hanlin/HanlinAppToolConsent.swift"] = original(consent_path)
    files["Sources/AI_Hanlin/HanlinToolApprovalStore.swift"] = original(
        "AI_HLY/Downstream/ChatCore/HanlinToolApprovalStore.swift")
    chat_dto = declaration(original("Packages/HanlinPlatform/Sources/HanlinChatCore/HanlinAISDKModels.swift"),
                           "HanlinAISDKToolApprovalRequest")
    agent_dto = declaration(original("Packages/HanlinAgentSDK/Sources/HanlinAgentCore/HanlinAgentSession.swift"),
                            "HanlinAgentToolApproval")
    files["Sources/HanlinChatCore/ApprovalDTO.swift"] = b"// DTO-only dependency slice; not the ChatCore implementation.\nimport Foundation\n" + chat_dto
    files["Sources/HanlinAgentCore/ApprovalDTO.swift"] = b"// DTO-only dependency slice; not the AgentCore implementation.\nimport Foundation\nimport HanlinChatCore\nimport HanlinHostContracts\n" + agent_dto
    files["Tests/ConsentTests/HanlinAppToolConsentTests.swift"] = args.tests.read_bytes()
    files["Package.swift"] = b'''// swift-tools-version: 6.2
import PackageDescription
let package = Package(name: "HanlinOriginalConsentFixture", platforms: [.macOS(.v26)], targets: [
    .target(name: "HanlinPlatformContracts", resources: [.process("Resources")]),
    .target(name: "HanlinHostContracts", dependencies: ["HanlinPlatformContracts"]),
    .target(name: "HanlinChatCore"),
    .target(name: "HanlinAgentCore", dependencies: ["HanlinHostContracts", "HanlinChatCore"]),
    .target(name: "AI_Hanlin", dependencies: ["HanlinHostContracts", "HanlinAgentCore"]),
    .testTarget(name: "ConsentTests", dependencies: ["AI_Hanlin", "HanlinHostContracts", "HanlinPlatformContracts"])
], swiftLanguageModes: [.v6])
'''
    candidate = args.candidate.read_bytes()
    receipt["candidate"] = {"path": consent_path, "sha256": digest(candidate), "gitBlob": blob(candidate)}
    receipt["dtoDeclarations"] = {"HanlinAISDKToolApprovalRequest": digest(chat_dto), "HanlinAgentToolApproval": digest(agent_dto)}
    receipt["fixtureFiles"] = [{"path": path, "sha256": digest(data), "bytes": len(data)} for path, data in sorted(files.items())]
    args.output.mkdir(parents=True)
    for path, data in files.items():
        target = args.output / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
    (args.output / "candidate.swift.input").write_bytes(candidate)
    (args.output / "INPUTS.json").write_text(json.dumps(receipt, indent=2) + "\n")
    print(json.dumps({"files": len(files), "bytes": sum(map(len, files.values())), "candidate": receipt["candidate"], "output": str(args.output)}))


if __name__ == "__main__":
    main()
