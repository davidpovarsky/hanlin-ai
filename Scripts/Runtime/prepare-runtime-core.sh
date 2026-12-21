#!/usr/bin/env bash
set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly REPOSITORY_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
readonly LOCK_FILE="${REPOSITORY_ROOT}/RuntimeDependencies.lock.json"
# Explicit CI retention mode; the no-argument staging route is unchanged.
RETENTION_ONLY=false
if [[ "$#" -ne 0 ]]; then
  if [[ "$#" -ne 1 || "$1" != "--retain-verified-release" ]]; then
    echo "Usage: prepare-runtime-core.sh [--retain-verified-release]" >&2
    exit 1
  fi
  RETENTION_ONLY=true
fi
readonly RETENTION_ONLY
readonly RETENTION_OUTPUT_ROOT="${REPOSITORY_ROOT}/build/verified-release-retention"
if [[ "${RETENTION_ONLY}" == "true" && -n "${RUNTIME_CORE_ARTIFACT_RUN_ID:-}" ]]; then
  echo "Verified release retention requires the explicit release route, not an artifact run override." >&2
  exit 1
fi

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
if [[ "${RETENTION_ONLY}" == "true" && -z "${DEPENDENCY_HASH}" ]]; then
  echo "Verified release retention requires an explicit locked artifact dependency hash." >&2
  exit 1
fi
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
command -v gh >/dev/null
if [[ -n "${RUNTIME_CORE_ARTIFACT_RUN_ID:-}" ]]; then
  python3 "${SCRIPT_DIR}/runtime_bundle_source.py" "${RELEASE_REPOSITORY}" \
    "${RUNTIME_CORE_ARTIFACT_RUN_ID}" "${ARTIFACT_DEPENDENCY_HASH}" "${EXPECTED_BUNDLE_SHA256}" "${WORK_ROOT}"
else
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

# Retain only after every original archive/native/provenance check above passed.
# Original payload/provenance bytes stay unchanged; this does not run fresh smoke.
if [[ "${RETENTION_ONLY}" == "true" ]]; then
  if [[ -L "${REPOSITORY_ROOT}/build" || -e "${RETENTION_OUTPUT_ROOT}" || -L "${RETENTION_OUTPUT_ROOT}" ]]; then
    echo "Refusing an existing or redirected verified release retention output." >&2
    exit 1
  fi
  mkdir -p "${REPOSITORY_ROOT}/build"
  mkdir "${RETENTION_OUTPUT_ROOT}"
  mkdir "${RETENTION_OUTPUT_ROOT}/runtime-bundle"
  cp "${BUNDLE_ARCHIVE}" "${RETENTION_OUTPUT_ROOT}/${BUNDLE_NAME}"
  for retained_metadata in RuntimeManifest.json RuntimeProvenance.json NodeMobile-smoke.json; do
    cp "${PAYLOAD_ROOT}/${retained_metadata}" "${RETENTION_OUTPUT_ROOT}/runtime-bundle/${retained_metadata}"
  done
  retained_bundle_sha256="$(shasum -a 256 "${RETENTION_OUTPUT_ROOT}/${BUNDLE_NAME}" | awk '{print $1}')"
  if [[ "${retained_bundle_sha256}" != "${EXPECTED_BUNDLE_SHA256}" ]]; then
    echo "Retained RuntimeCore archive differs from the verified locked bytes." >&2
    exit 1
  fi
  node - "${REPOSITORY_ROOT}" "${PAYLOAD_ROOT}" "${RETENTION_OUTPUT_ROOT}" \
    "${ARTIFACT_DEPENDENCY_HASH}" "${BUNDLE_NAME}" "${retained_bundle_sha256}" <<'RETENTION_NODE'
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const [repositoryRoot, payloadRoot, outputRoot, artifactHash, bundleName, archiveSHA256] = process.argv.slice(2);
const sha256 = bytes => crypto.createHash('sha256').update(bytes).digest('hex');
const lockBytes = fs.readFileSync(path.join(repositoryRoot, 'RuntimeDependencies.lock.json'));
const lock = JSON.parse(lockBytes);
const declared = lock.runtimeBundle;
const run = {
  repository: process.env.GITHUB_REPOSITORY,
  runId: process.env.GITHUB_RUN_ID,
  attempt: process.env.GITHUB_RUN_ATTEMPT,
  head: process.env.GITHUB_SHA,
  workflowRef: process.env.GITHUB_WORKFLOW_REF,
  workflowSHA: process.env.GITHUB_WORKFLOW_SHA,
  job: process.env.GITHUB_JOB
};
if (run.repository !== declared.releaseRepository ||
    !/^[1-9][0-9]*$/.test(run.runId || '') || !/^[1-9][0-9]*$/.test(run.attempt || '') ||
    !/^[a-f0-9]{40}$/.test(run.head || '') || !/^[a-f0-9]{40}$/.test(run.workflowSHA || '') ||
    typeof run.workflowRef !== 'string' ||
    !run.workflowRef.startsWith(run.repository + '/.github/workflows/') ||
    !run.workflowRef.includes('@') ||
    typeof run.job !== 'string' || run.job.length === 0) {
  throw new Error('Verified release retention requires the actual same-repository CI run and workflow identity');
}
if (declared.artifactDependencyHash !== artifactHash || declared.sha256 !== archiveSHA256 ||
    !/^[a-f0-9]{64}$/.test(declared.nativeInputSHA256 || '') ||
    !/^[a-f0-9]{40}$/.test(declared.sourceCommit || '') ||
    bundleName !== 'hanlin-runtime-' + artifactHash + '.zip') {
  throw new Error('Retention metadata does not match the explicit native lock declarations');
}
const originalMetadata = ['RuntimeManifest.json', 'RuntimeProvenance.json', 'NodeMobile-smoke.json'].map(name => {
  const original = fs.readFileSync(path.join(payloadRoot, name));
  const retained = fs.readFileSync(path.join(outputRoot, 'runtime-bundle', name));
  if (!original.equals(retained)) throw new Error('Original runtime metadata changed during retention: ' + name);
  return {path: 'runtime-bundle/' + name, bytes: retained.length, sha256: sha256(retained), exactOriginalBytes: true};
});
const sourceFiles = [
  'RuntimeDependencies.lock.json',
  '.github/workflows/build-runtime-bundle.yml',
  'Scripts/Runtime/prepare-runtime-core.sh',
  'Scripts/Runtime/runtime_native_identity.py'
].map(name => {
  const bytes = fs.readFileSync(path.join(repositoryRoot, name));
  return {path: name, bytes: bytes.length, sha256: sha256(bytes)};
});
const identityFiles = [
  ['runtime-bundle.sha256', archiveSHA256 + '  ' + bundleName + '\n'],
  ['runtime-dependency-hash.txt', artifactHash + '\n'],
  ['runtime-bundle-name.txt', bundleName + '\n']
].map(([name, text]) => {
  const bytes = Buffer.from(text, 'utf8');
  fs.writeFileSync(path.join(outputRoot, name), bytes, {flag: 'wx'});
  return {path: name, bytes: bytes.length, sha256: sha256(bytes), derivedFromVerifiedLock: true};
});
const receipt = {
  schemaVersion: 1,
  operation: 'VERIFIED_RELEASE_RETENTION',
  status: 'VERIFIED_LOCKED_BYTES_RETAINED',
  retentionRun: run,
  retentionSourceFiles: sourceFiles,
  sourceRelease: {
    repository: declared.releaseRepository,
    tag: declared.releaseTagPrefix + artifactHash,
    assetName: bundleName,
    route: 'EXPLICIT_LOCKED_RELEASE',
    releaseAssetId: null,
    separateReleaseMetadataReceiptCaptured: false
  },
  originalNativeDeclarations: {
    artifactDependencyHash: artifactHash,
    bundleSHA256: declared.sha256,
    nodeXCFrameworkSHA256: lock.node.xcframeworkSha256,
    nativeInputSHA256: declared.nativeInputSHA256,
    lockDeclaredSourceCommit: declared.sourceCommit
  },
  retainedArchive: {
    path: bundleName,
    bytes: fs.statSync(path.join(outputRoot, bundleName)).size,
    sha256: archiveSHA256,
    exactDownloadedArchiveBytes: true
  },
  retainedOriginalMetadata: originalMetadata,
  derivedIdentityFiles: identityFiles,
  validation: {
    originalLockValidationPassed: true,
    originalNativeInputVerificationPassed: true,
    originalArchiveSHA256Passed: true,
    originalRequiredMemberAndFrameworkChecksPassed: true,
    originalRecordedProvenanceAndSmokeConditionsPassed: true,
    exportedArchiveSHA256Passed: true,
    exportedOriginalMetadataByteEqualityPassed: true
  },
  boundaries: {
    originalProvenanceRewritten: false,
    originalNativeSourceRelabeled: false,
    freshNativeBuildExecuted: false,
    freshNativeSmokeExecuted: false,
    hostPreparationOrTestsExecutedHere: false,
    currentCandidateProofProduced: false,
    immutableReleaseModified: false,
    sourceCustodyAdded: 0
  }
};
fs.writeFileSync(path.join(outputRoot, 'RuntimeRetention.json'), JSON.stringify(receipt, null, 2) + '\n', {flag: 'wx'});
RETENTION_NODE
  echo "Retained verified release ${ARTIFACT_DEPENDENCY_HASH}; no native build, fresh smoke or candidate proof was produced."
  exit 0
fi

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
python3 "${SCRIPT_DIR}/runtime_host_archive.py" sync "${host_resource}"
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
