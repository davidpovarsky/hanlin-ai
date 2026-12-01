#!/usr/bin/env bash
# Validate the actual exported IPA with the complete original TestFlight block.
# This helper never installs identities, creates keychains, or changes profiles.
set -Eeuo pipefail
requested_source=""
while (($#)); do
  case "$1" in
    --source-sha) requested_source="$2"; shift 2 ;;
    --ipa) IPA_PATH="$2"; shift 2 ;;
    --build-number) BUILD_NUMBER="$2"; shift 2 ;;
    --build-dir) BUILD_DIR="$2"; shift 2 ;;
    --verify-dir) verify_dir_argument="$2"; shift 2 ;;
    --team-id) TEAM_ID="$2"; shift 2 ;;
    --runtime-artifact-run-id) RUNTIME_CORE_ARTIFACT_RUN_ID="$2"; shift 2 ;;
    *) echo "Unknown signed-release verification argument: $1" >&2; exit 2 ;;
  esac
done
test -n "$requested_source"
test -f "${IPA_PATH:?Actual IPA required}"
[[ "${BUILD_NUMBER:?Build number required}" =~ ^[0-9]+$ ]]
test -n "${BUILD_DIR:?Owned build directory required}"
test -n "${TEAM_ID:?Actual Apple team required}"
test -n "${verify_dir_argument:?Fresh owned verification directory required}"
test ! -e "$verify_dir_argument"
HANLIN_VERIFIED_RELEASE_SOURCE_SHA="$(python3 - "$requested_source" <<'IDENTITY'
from pathlib import Path
import sys
sys.path.insert(0, str(Path("Scripts/CI").resolve()))
from verify_testflight_build import validated_source_sha
print(validated_source_sha(Path.cwd(), sys.argv[1]))
IDENTITY
)"
export HANLIN_VERIFIED_RELEASE_SOURCE_SHA BUILD_DIR
export RUNTIME_CORE_ARTIFACT_RUN_ID="${RUNTIME_CORE_ARTIFACT_RUN_ID:-}"
APP_BUNDLE_ID=com.itorah.chavrusachat
SHARE_BUNDLE_ID=com.itorah.chavrusachat.share
WIDGETS_BUNDLE_ID=com.itorah.chavrusachat.widgets
TRANSLATION_BUNDLE_ID=com.itorah.chavrusachat.translation-provider
NOTIFICATION_BUNDLE_ID=com.itorah.chavrusachat.notification-service
PRIVATE_APP_GROUP=group.com.itorah.chavrusachat
SHARED_APP_GROUP=group.com.itorah.shared
ICLOUD_CONTAINER=iCloud.com.itorah.chavrusachat
mkdir -p "$BUILD_DIR/logs"
# BEGIN ORIGINAL SIGNED PRODUCT VALIDATION
set -Eeuo pipefail
verify_dir="$verify_dir_argument"
ditto -x -k "$IPA_PATH" "$verify_dir"
app=$(find "$verify_dir/Payload" -maxdepth 1 -type d -name '*.app' -print -quit)
test -d "$app"
python3 Scripts/CI/validate_chat_localization.py --app "$app" --output "$BUILD_DIR/logs/chat-localization-packaged.json"
python3 Scripts/SDK/verify_bundle_resources.py --app "$app" --module AI_Hanlin \
  --json-output "$BUILD_DIR/logs/sdk-bundle-resources.json"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")" = "$APP_BUNDLE_ID"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleDisplayName' "$app/Info.plist")" = "Hanlin AI"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$app/Info.plist")" = "$BUILD_NUMBER"

privacy_log="$BUILD_DIR/logs/main-privacy-purpose-strings.txt"
required_usage_descriptions=(
  NSAlarmKitUsageDescription
  NSCalendarsFullAccessUsageDescription
  NSCameraUsageDescription
  NSContactsUsageDescription
  NSFaceIDUsageDescription
  NSHealthClinicalHealthRecordsShareUsageDescription
  NSHealthShareUsageDescription
  NSHealthUpdateUsageDescription
  NSLocationAlwaysAndWhenInUseUsageDescription
  NSLocationWhenInUseUsageDescription
  NSMicrophoneUsageDescription
  NSPhotoLibraryAddUsageDescription
  NSPhotoLibraryUsageDescription
  NSRemindersFullAccessUsageDescription
  NSSpeechRecognitionUsageDescription
)
: > "$privacy_log"
for key in "${required_usage_descriptions[@]}"; do
  value=$(/usr/libexec/PlistBuddy -c "Print :$key" "$app/Info.plist" 2>/dev/null || true)
  trimmed_value=$(printf '%s' "$value" | tr -d '[:space:]')
  if [ -z "$trimmed_value" ]; then
    echo "::error::Final IPA Info.plist is missing a non-empty $key"
    exit 1
  fi
  printf '%s=%s\n' "$key" "$value" >> "$privacy_log"
done
echo "Verified ${#required_usage_descriptions[@]} non-empty privacy purpose strings in the final IPA"

codesign --verify --deep --strict --verbose=2 "$app"

verify_bundle() {
  local bundle="$1" expected_id="$2" role="$3"
  local entitlements="$BUILD_DIR/logs/${role}-signed-entitlements.plist"
  local profile="$BUILD_DIR/logs/${role}-embedded-profile.plist"
  codesign --display --entitlements - --xml "$bundle" > "$entitlements"
  security cms -D -i "$bundle/embedded.mobileprovision" > "$profile"
  test "$(/usr/libexec/PlistBuddy -c 'Print :com.apple.developer.team-identifier' "$entitlements")" = "$TEAM_ID"
  test "$(/usr/libexec/PlistBuddy -c 'Print :application-identifier' "$entitlements")" = "$TEAM_ID.$expected_id"
  test "$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:application-identifier' "$profile")" = "$TEAM_ID.$expected_id"
  local groups
  groups=$(/usr/libexec/PlistBuddy -c 'Print :com.apple.security.application-groups' "$entitlements")
  grep -Fq "$PRIVATE_APP_GROUP" <<< "$groups"
  grep -Fq "$SHARED_APP_GROUP" <<< "$groups"
}

verify_bundle "$app" "$APP_BUNDLE_ID" main
verify_extension() {
  local role="$1" bundle_name="$2" bundle_id="$3" container="${4:-PlugIns}"
  bundle="$app/$container/$bundle_name"
  test -d "$bundle"
  codesign --verify --strict --verbose=2 "$bundle"
  verify_bundle "$bundle" "$bundle_id" "$role"
  test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$bundle/Info.plist")" = "$BUILD_NUMBER"
}
verify_extension share ChavrusaChatShare.appex "$SHARE_BUNDLE_ID"
verify_extension widgets HanlinScriptingWidgets.appex "$WIDGETS_BUNDLE_ID"
verify_extension translation ChavrusaChatTranslationProvider.appex "$TRANSLATION_BUNDLE_ID" Extensions
verify_extension notification ChavrusaChatNotificationService.appex "$NOTIFICATION_BUNDLE_ID"

translation_info="$app/Extensions/ChavrusaChatTranslationProvider.appex/Info.plist"
test -n "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleDisplayName' "$translation_info")"
test "$(/usr/libexec/PlistBuddy -c 'Print :EXAppExtensionAttributes:EXExtensionPointIdentifier' "$translation_info")" = com.apple.public.translation-ui-provider
test "$(/usr/libexec/PlistBuddy -c 'Print :com.apple.developer.translation-ui-provider.network-access' "$app/Info.plist")" = true
test ! -e "$app/PlugIns/ChavrusaChatTranslationProvider.appex"

find "$app/Frameworks" -mindepth 1 -maxdepth 1 -type d -name '*.framework' -print0 |
  while IFS= read -r -d '' framework; do
    info="$framework/Info.plist"
    binary="$framework/$(basename "$framework" .framework)"
    test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundlePackageType' "$info")" = FMWK
    minimum=$(/usr/libexec/PlistBuddy -c 'Print :MinimumOSVersion' "$info")
    [[ "$minimum" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]]
    archs=$(lipo -archs "$binary")
    grep -qw arm64 <<< "$archs"
    ! grep -Eqw 'arm64e|i386|x86_64' <<< "$archs"
  done

# Signing changes binary bytes, but preserves the linked image UUID.
source_node="Vendor/NodeMobile/NodeMobile.xcframework/ios-arm64/NodeMobile.framework/NodeMobile"
packaged_node="$app/Frameworks/NodeMobile.framework/NodeMobile"
xcrun dwarfdump --uuid "$source_node" | awk '/^UUID:/ {print $2, $3}' > "$BUILD_DIR/logs/node-source-uuid.txt"
xcrun dwarfdump --uuid "$packaged_node" | awk '/^UUID:/ {print $2, $3}' > "$BUILD_DIR/logs/node-packaged-uuid.txt"
test -s "$BUILD_DIR/logs/node-source-uuid.txt"
cmp "$BUILD_DIR/logs/node-source-uuid.txt" "$BUILD_DIR/logs/node-packaged-uuid.txt"
python3 - "$app" <<'PY'
import hashlib, json, os, sys
from pathlib import Path
sys.path.insert(0, str(Path("Scripts/SDK").resolve()))
from verify_bundle_resources import module_bundle
app = Path(sys.argv[1])
resources = module_bundle(app, "AI_Hanlin")
expected = json.loads(Path("AI_HLY/Downstream/RuntimeCore/Resources/RuntimeManifest.json").read_text())
packaged = json.loads((resources / "RuntimeManifest.json").read_text())
if packaged != expected:
    raise SystemExit("Packaged Runtime manifest does not match the verified build input")
def sha256(path):
    checksum = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            checksum.update(chunk)
    return checksum.hexdigest()
host_hash = sha256(Path("AI_HLY/RuntimeHostResources.zip"))
if sha256(resources / "RuntimeHostResources.zip") != host_hash:
    raise SystemExit("Packaged Runtime Host archive does not match the verified build input")
lock = json.loads(Path("RuntimeDependencies.lock.json").read_text())
logs = Path(os.environ["BUILD_DIR"]) / "logs"
evidence = {
    "sourceSHA": os.environ["HANLIN_VERIFIED_RELEASE_SOURCE_SHA"],
    "runtimeBundleArtifactRunID": os.environ["RUNTIME_CORE_ARTIFACT_RUN_ID"],
    "runtimeBundleSha256": lock["runtimeBundle"]["sha256"],
    "nodeXCFrameworkSha256": lock["node"]["xcframeworkSha256"],
    "nodeImageUUIDs": (logs / "node-packaged-uuid.txt").read_text().splitlines(),
    "runtimeHostArchiveSha256": host_hash,
    "resourceBundle": str(resources.relative_to(app)),
    "packagedManifestMatches": True,
}
(logs / "runtime-distribution.json").write_text(json.dumps(evidence, indent=2) + "\n")
print("Verified packaged Node image UUID and Runtime manifest")
PY

main_entitlements="$BUILD_DIR/logs/main-signed-entitlements.plist"
containers=$(/usr/libexec/PlistBuddy -c 'Print :com.apple.developer.icloud-container-identifiers' "$main_entitlements")
services=$(/usr/libexec/PlistBuddy -c 'Print :com.apple.developer.icloud-services' "$main_entitlements")
grep -Fq "$ICLOUD_CONTAINER" <<< "$containers"
grep -Fq CloudDocuments <<< "$services"
grep -Fq CloudKit <<< "$services"
test "$(/usr/libexec/PlistBuddy -c 'Print :aps-environment' "$main_entitlements")" = production
test "$(/usr/libexec/PlistBuddy -c 'Print :com.apple.developer.siri' "$main_entitlements")" = true
test "$(/usr/libexec/PlistBuddy -c 'Print :com.apple.developer.translation-app' "$main_entitlements")" = true
test "$(/usr/libexec/PlistBuddy -c 'Print :com.apple.developer.weatherkit' "$main_entitlements")" = true
python3 Scripts/CI/verify_runtime_memory_entitlements.py \
  --profile "$BUILD_DIR/logs/main-embedded-profile.plist" --signed "$main_entitlements" \
  | tee "$BUILD_DIR/logs/runtime-memory-entitlements.json"
echo "Signed IPA verification passed for the app and all four extensions"
# END ORIGINAL SIGNED PRODUCT VALIDATION
