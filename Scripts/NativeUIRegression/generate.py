#!/usr/bin/env python3
"""Generate the native host from exact shared production sources.

This does not build Hanlin AI, validate signing, or certify the full product.
The caller owns the selected simulator and build directory.
"""
import argparse
import json
import pathlib
import shutil
import subprocess

parser = argparse.ArgumentParser()
parser.add_argument("--build-directory", required=True)
parser.add_argument("--xcodegen", default="xcodegen")
args = parser.parse_args()
here = pathlib.Path(__file__).resolve().parent
repo = here.parents[1]
build = pathlib.Path(args.build_directory).resolve()
if build == repo or repo in build.parents:
    raise SystemExit("Use a dedicated build directory outside the source checkout.")
build.mkdir(parents=True, exist_ok=True)
for name in ["App", "UITests"]:
    shutil.copytree(here / name, build / name, dirs_exist_ok=True)
(build / "Glue").mkdir(exist_ok=True)
for module in ["HanlinPlatformContracts", "HanlinPresentationKit", "HanlinLocalization", "HanlinRichUI"]:
    (build / "Glue" / (module + "Bundle.swift")).write_text(
        "import Foundation\nprivate final class ResourceBundleMarker {}\n"
        "extension Bundle { static let module = Bundle(for: ResourceBundleMarker.self) }\n")
assets = build / "App" / "Assets.xcassets"
assets.mkdir(exist_ok=True)
(assets / "Contents.json").write_text('{"info":{"author":"xcode","version":1}}')
original_assets = repo / "Examples/HanlinLauncherLab/Sources/EditorialAssets.xcassets"
for index, original_index in enumerate([3, 4, 5]):
    destination = assets / ("photo-" + str(index) + ".imageset")
    destination.mkdir(exist_ok=True)
    shutil.copy2(original_assets / ("editorial-nasa-" + str(original_index) + ".imageset") / "image.jpg",
                 destination / "image.jpg")
    (destination / "Contents.json").write_text(
        '{"images":[{"filename":"image.jpg","idiom":"universal"}],"info":{"author":"xcode","version":1}}')
spec = (here / "project-template.json").read_text().replace("$REPO", str(repo)).replace("$BUILD", str(build))
(build / "project.json").write_text(spec)
subprocess.run([args.xcodegen, "generate", "--spec", str(build / "project.json")],
               cwd=build, check=True)
print(build / "HanlinInteractionRegression.xcodeproj")
