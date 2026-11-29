#!/usr/bin/env bash
set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly REPOSITORY_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
readonly LOCK_FILE="${REPOSITORY_ROOT}/RuntimeDependencies.lock.json"
readonly WORK_ROOT="$(mktemp -d)"

cleanup() {
  rm -rf "${WORK_ROOT}"
}
trap cleanup EXIT

read_lock() {
  node -e "const lock=require(process.argv[1]); process.stdout.write(String($1));" "${LOCK_FILE}"
}

node "${SCRIPT_DIR}/validate-runtime-lock.mjs" "${LOCK_FILE}"

readonly CURRENT_DEPENDENCY_HASH="$(node "${SCRIPT_DIR}/compute-runtime-dependency-hash.mjs" "${LOCK_FILE}")"
readonly DEPENDENCY_HASH="$(read_lock 'lock.runtimeBundle.artifactDependencyHash || ""')"
# Existing verified binaries can serve a changed JS Host only when all native
# source/archive/patch/build-script inputs still match their recorded producer.
if [[ -n "${DEPENDENCY_HASH}" ]]; then
  python3 "${SCRIPT_DIR}/runtime_native_identity.py" --repository "${REPOSITORY_ROOT}" --verify-reuse
else
  echo "Runtime lock has no explicit artifact provenance; using its current dependency identity."
fi
readonly ARTIFACT_DEPENDENCY_HASH="${DEPENDENCY_HASH:-${CURRENT_DEPENDENCY_HASH}}"
readonly RELEASE_REPOSITORY="$(read_lock 'lock.runtimeBundle.releaseRepository')"
readonly RELEASE_TAG_PREFIX="$(read_lock 'lock.runtimeBundle.releaseTagPrefix')"
readonly EXPECTED_BUNDLE_SHA256="$(read_lock 'lock.runtimeBundle.sha256')"
readonly EXPECTED_NODE_SHA256="$(read_lock 'lock.node.xcframeworkSha256')"
readonly NODE_VERSION="$(read_lock 'lock.node.version')"
readonly PYTHON_VERSION="$(read_lock 'lock.python.version')"
readonly RELEASE_TAG="${RELEASE_TAG_PREFIX}${ARTIFACT_DEPENDENCY_HASH}"
readonly BUNDLE_NAME="hanlin-runtime-${ARTIFACT_DEPENDENCY_HASH}.zip"
readonly BUNDLE_ARCHIVE="${WORK_ROOT}/${BUNDLE_NAME}"
readonly PAYLOAD_ROOT="${WORK_ROOT}/payload"

[[ "${RELEASE_REPOSITORY}" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]
# An authenticated build coordinator may transfer the exact lock-pinned archive.
# Local and downloaded bytes pass through the same verification below.
if [[ -n "${RUNTIME_CORE_BUNDLE_ARCHIVE:-}" ]]; then
  cp "${RUNTIME_CORE_BUNDLE_ARCHIVE}" "${BUNDLE_ARCHIVE}"
elif [[ -n "${RUNTIME_CORE_ARTIFACT_RUN_ID:-}" ]]; then
  command -v gh >/dev/null
  python3 "${SCRIPT_DIR}/runtime_bundle_source.py" "${RELEASE_REPOSITORY}" \
    "${RUNTIME_CORE_ARTIFACT_RUN_ID}" "${ARTIFACT_DEPENDENCY_HASH}" "${EXPECTED_BUNDLE_SHA256}" "${WORK_ROOT}"
else
  command -v gh >/dev/null
  gh release download "${RELEASE_TAG}" \
    --repo "${RELEASE_REPOSITORY}" \
    --pattern "${BUNDLE_NAME}" \
    --dir "${WORK_ROOT}"
fi

actual_bundle_sha256="$(shasum -a 256 "${BUNDLE_ARCHIVE}" | awk '{print $1}')"
if [[ "${actual_bundle_sha256}" != "${EXPECTED_BUNDLE_SHA256}" ]]; then
  echo "RuntimeCore bundle checksum mismatch: expected ${EXPECTED_BUNDLE_SHA256}, received ${actual_bundle_sha256}." >&2
  exit 1
fi

mkdir -p "${PAYLOAD_ROOT}"
ditto -x -k "${BUNDLE_ARCHIVE}" "${PAYLOAD_ROOT}"

required_paths=(
  "NodeMobile.xcframework/Info.plist"
  "NodeMobile.xcframework/ios-arm64/NodeMobile.framework/NodeMobile"
  "NodeMobile.xcframework/ios-arm64-simulator/NodeMobile.framework/NodeMobile"
  "Python.xcframework/Info.plist"
  "Python.xcframework/ios-arm64/Python.framework/Python"
  "Python.xcframework/ios-arm64_x86_64-simulator/Python.framework/Python"
  "Python-VERSIONS"
  "RuntimeHostResources.zip"
  "RuntimeManifest.json"
  "RuntimeProvenance.json"
  "NodeMobile-smoke.json"
)
for relative_path in "${required_paths[@]}"; do
  test -e "${PAYLOAD_ROOT}/${relative_path}" || {
    echo "RuntimeCore bundle is missing ${relative_path}." >&2
    exit 1
  }
done

plutil -lint "${PAYLOAD_ROOT}/NodeMobile.xcframework/Info.plist"
plutil -lint "${PAYLOAD_ROOT}/Python.xcframework/Info.plist"
[[ "$(lipo -archs "${PAYLOAD_ROOT}/NodeMobile.xcframework/ios-arm64/NodeMobile.framework/NodeMobile")" == "arm64" ]]
[[ "$(lipo -archs "${PAYLOAD_ROOT}/NodeMobile.xcframework/ios-arm64-simulator/NodeMobile.framework/NodeMobile")" == "arm64" ]]
grep -Fq "Python version: ${PYTHON_VERSION}" "${PAYLOAD_ROOT}/Python-VERSIONS"
unzip -tq "${PAYLOAD_ROOT}/RuntimeHostResources.zip" >/dev/null

node -e '
  const fs = require("node:fs");
  const [root, lockPath, dependencyHash, nodeHash, nodeVersion] = process.argv.slice(1);
  const lock = JSON.parse(fs.readFileSync(lockPath, "utf8"));
  const manifest = JSON.parse(fs.readFileSync(`${root}/RuntimeManifest.json`, "utf8"));
  const provenance = JSON.parse(fs.readFileSync(`${root}/RuntimeProvenance.json`, "utf8"));
  const smoke = JSON.parse(fs.readFileSync(`${root}/NodeMobile-smoke.json`, "utf8"));
  const nodeRuntime = manifest.runtimes.find(runtime => runtime.id === "node");
  if (provenance.dependencyHash !== dependencyHash) throw new Error("Runtime provenance dependency hash mismatch");
  if (provenance.nodeXCFrameworkSha256 !== nodeHash) throw new Error("Runtime provenance Node hash mismatch");
  if (nodeRuntime?.bundleHash !== nodeHash) throw new Error("Runtime manifest Node hash mismatch");
  if (JSON.stringify(provenance.nodeSourcePatches ?? []) !== JSON.stringify(lock.node.sourcePatches ?? [])) {
    throw new Error("Runtime provenance Node source patches mismatch");
  }
  if ((lock.node.sourcePatches?.length ?? 0) > 0 && (!smoke.descriptorOwnership || smoke.fdWarningCount !== 0)) {
    throw new Error("Patched embedded Node descriptor ownership smoke is incomplete");
  }
  if (!smoke.ok || smoke.nodeVersion !== nodeVersion || !smoke.workerThreads || !smoke.hostStartup) {
    throw new Error("Embedded Node smoke evidence is incomplete");
  }
  if (lock.runtimeBundle.verificationStatus !== "verified" || lock.node.verificationStatus !== "verified") {
    throw new Error("Runtime lock verification is not finalized");
  }
' "${PAYLOAD_ROOT}" "${LOCK_FILE}" "${ARTIFACT_DEPENDENCY_HASH}" "${EXPECTED_NODE_SHA256}" "${NODE_VERSION}"

node_vendor="${REPOSITORY_ROOT}/Vendor/NodeMobile"
python_vendor="${REPOSITORY_ROOT}/Vendor/Python"
host_resource="${REPOSITORY_ROOT}/AI_HLY/RuntimeHostResources.zip"
manifest_resource="${REPOSITORY_ROOT}/AI_HLY/Downstream/RuntimeCore/Resources/RuntimeManifest.json"

mkdir -p "${node_vendor}" "${python_vendor}" "$(dirname "${manifest_resource}")"
rm -rf "${node_vendor}/NodeMobile.xcframework" "${python_vendor}/Python.xcframework"
ditto "${PAYLOAD_ROOT}/NodeMobile.xcframework" "${node_vendor}/NodeMobile.xcframework"
ditto "${PAYLOAD_ROOT}/Python.xcframework" "${python_vendor}/Python.xcframework"
cp "${PAYLOAD_ROOT}/Python-VERSIONS" "${python_vendor}/Python-VERSIONS"
cp "${PAYLOAD_ROOT}/RuntimeHostResources.zip" "${host_resource}"
# Source-only overlays are valid only while the dependency closure is identical.
# Exact simulator selectors still need the current Host's required packages.
if [[ "${HOST_PROOF_MODE:-}" == "host191-verified-reuse-v1" ]]; then
  # This explicit continuation must stop on a stale proof; sync may build/tests
  # on a cache miss, so it is never a fallback for this already-executed cohort.
  python3 "${SCRIPT_DIR}/host191_verified_reuse.py" install "${host_resource}"
else
  python3 "${SCRIPT_DIR}/runtime_host_archive.py" sync "${host_resource}"
fi
if [[ -d "${REPOSITORY_ROOT}/build/SimulatorDerivedData" ]]; then
  find "${REPOSITORY_ROOT}/build/SimulatorDerivedData" -name "RuntimeHostResources.zip" -path "*/AI_Hanlin.app/*" -delete || true
fi
node "${SCRIPT_DIR}/generate-runtime-manifest.mjs" "${LOCK_FILE}" "${manifest_resource}"

# CPython's installer derives extension-framework identifiers from the host app
# identifier, and its template marks those dynamic frameworks as APPL bundles.
# App Store Connect consequently tries to resolve each module as a separate app.
# Keep this narrow downstream patch beside the generated vendor payload.
python_build_utils="${python_vendor}/Python.xcframework/build/utils.sh"
python_dylib_plist="${python_vendor}/Python.xcframework/build/iOS-dylib-Info-template.plist"
node -e '
  const fs = require("node:fs");
  const file = process.argv[1];
  const source = fs.readFileSync(file, "utf8");
  const original = `    FRAMEWORK_BUNDLE_ID=$(echo $PRODUCT_BUNDLE_IDENTIFIER.$FULL_MODULE_NAME | tr "_" "-")`;
  const replacement = `    FRAMEWORK_MODULE_ID=$(echo "$FULL_MODULE_NAME" | tr "_." "--")
    FRAMEWORK_BUNDLE_ID="org.python.runtime.module-$FRAMEWORK_MODULE_ID"`;
  if (source.split(original).length !== 2) {
    throw new Error("Unexpected CPython framework bundle identifier implementation");
  }
  fs.writeFileSync(file, source.replace(original, replacement));
' "${python_build_utils}"
plutil -replace CFBundlePackageType -string FMWK "${python_dylib_plist}"
plutil -lint "${python_dylib_plist}"

test -d "${node_vendor}/NodeMobile.xcframework"
test -d "${python_vendor}/Python.xcframework"
grep -Fq 'FRAMEWORK_BUNDLE_ID="org.python.runtime.module-$FRAMEWORK_MODULE_ID"' "${python_build_utils}"
test "$(plutil -extract CFBundlePackageType raw "${python_dylib_plist}")" = FMWK
test -f "${host_resource}"
test -f "${manifest_resource}"

echo "Verified native artifact ${ARTIFACT_DEPENDENCY_HASH}; current Host dependency closure ${CURRENT_DEPENDENCY_HASH}."
echo "Prepared verified RuntimeCore ${CURRENT_DEPENDENCY_HASH}: Node ${NODE_VERSION}, Python ${PYTHON_VERSION}."
