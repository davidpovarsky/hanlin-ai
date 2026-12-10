import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdtemp, mkdir, readFile, readdir, rm, writeFile} from 'node:fs/promises';
import {createHash} from 'node:crypto';
import os from 'node:os';
import path from 'node:path';
import * as originalRefresh from '../refresh-original-sources.mjs';
const {mergeOriginal, originalInHostTarget, refreshScriptWidgetSettingsDiagnostic} = originalRefresh;

const metadataTarget = 'Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Common/ScriptMetadata.swift';

// Exact text-setting validation case from everettjf/scriptwidget
// e033a4962e9dff2e131f8a68a86798cfac31a1ea, Shared/ScriptWidgetRuntime/Common/
// ScriptMetadata.swift, Git blob 482f7cae3ca1235441e8661d6af1ac1ea2f4c84e.
// These source/merge regressions do not execute the unpatched native conversion.
const originalTextCase = String.raw`            case "text":
                let maximum = setting.maxLength ?? Double(defaultTextLength)
                if maximum.rounded() != maximum || maximum < 1 || maximum > Double(maximumText) {
                    error("invalid_setting_length", "Setting \(name) needs a maxLength from 1 to \(maximumText).")
                }
                if let value = setting.default {
                    if case .string(let text) = value, Double(text.count) <= maximum {} else {
                        error("invalid_setting_default", "Setting \(name) needs a text default of at most \(Int(maximum)) characters.")
                    }
                }
                if let placeholder = setting.placeholder, placeholder.count > maximumPlaceholder {
                    error("invalid_setting_placeholder", "Setting \(name) has a placeholder longer than \(maximumPlaceholder) characters.")
                }
`;
const safeTextCase = String.raw`            case "text":
                let maximum = setting.maxLength ?? Double(defaultTextLength)
                if maximum.rounded() != maximum || maximum < 1 || maximum > Double(maximumText) {
                    error("invalid_setting_length", "Setting \(name) needs a maxLength from 1 to \(maximumText).")
                }
                if let value = setting.default {
                    if case .string(let text) = value, Double(text.count) <= maximum {} else {
                        let maximumDescription = Int(exactly: maximum.rounded(.towardZero)).map { String($0) } ?? String(maximum)
                        error("invalid_setting_default", "Setting \(name) needs a text default of at most \(maximumDescription) characters.")
                    }
                }
                if let placeholder = setting.placeholder, placeholder.count > maximumPlaceholder {
                    error("invalid_setting_placeholder", "Setting \(name) has a placeholder longer than \(maximumPlaceholder) characters.")
                }
`;
const prefix = '// Existing host boundary.\n// First retained line.\n// Second retained line.\n// Third retained line.\n';
// The later normalization function is retained byte-for-byte from that same original source.
const suffix = String.raw`    /// Whether a saved value fits its declaration.
    static func isValid(_ setting: WidgetPackageSetting, value: Any) -> Bool {
        switch setting.type {
        case "toggle": return isBool(value)
        case "choice":
            guard let text = value as? String else { return false }
            return (setting.options ?? []).contains { $0.value == text }
        case "text":
            guard let text = value as? String else { return false }
            let maximum = Int(setting.maxLength ?? Double(defaultTextLength))
            let forbidden = text.unicodeScalars.contains { scalar in
                (scalar.value < 0x20 && ![0x09, 0x0A, 0x0D].contains(scalar.value)) || scalar.value == 0x7F
            }
            return text.count <= maximum && !forbidden
        case "number":
            guard let number = number(value), let min = setting.min, let max = setting.max else { return false }
            return number >= min && number <= max
        case "date": return (value as? String).map(validDate) ?? false
        case "color": return (value as? String).map(validColor) ?? false
        case "place":
            guard let place = value as? [String: Any], Set(place.keys).isSubset(of: ["name", "latitude", "longitude"]),
                  let name = place["name"] as? String, !name.trimmingCharacters(in: .whitespaces).isEmpty, name.count <= maximumPlaceName,
                  let latitude = place["latitude"].flatMap(number), let longitude = place["longitude"].flatMap(number) else { return false }
            return (-90...90).contains(latitude) && (-180...180).contains(longitude)
        case "calendar":
            guard let text = value as? String else { return false }
            return !text.isEmpty && text.count <= maximumCalendarID
        default: return false
        }
    }

`;
const original = prefix + originalTextCase + suffix;
const repaired = prefix + safeTextCase + suffix;

async function withCache(action) {
  const cache = await mkdtemp(path.join(os.tmpdir(), 'hanlin-settings-diagnostic-'));
  try { return await action(cache); }
  finally { await rm(cache, {recursive: true, force: true}); }
}

test('only text-default diagnostic formatting changes; original validation and normalization remain intact', () => {
  assert.equal(originalInHostTarget(Buffer.from(original), metadataTarget).toString(), repaired);
  assert.equal(safeTextCase.replace(
    'let maximumDescription = Int(exactly: maximum.rounded(.towardZero)).map { String($0) } ?? String(maximum)\n                        ',
    '').replace('\\(maximumDescription)', '\\(Int(maximum))'), originalTextCase);
  for (const code of ['invalid_setting_length', 'invalid_setting_default', 'invalid_setting_placeholder']) {
    assert.equal(safeTextCase.split('"' + code + '"').length, 2, code);
  }
});

test('the correction is confined to the exact original metadata destination', () => {
  for (const target of [
    metadataTarget.replace('ScriptMetadata.swift', 'ScriptWidgetSettingsView.swift'),
    metadataTarget.replace('/Original/Common/', '/Original/Widget/API/'),
  ]) assert.equal(originalInHostTarget(Buffer.from(original), target).toString(), original);
  const previousSource = Buffer.from('import Foundation\n// Previous upstream did not declare Settings.\n');
  assert.deepEqual(originalInHostTarget(previousSource, metadataTarget), previousSource);
});

test('repeated refresh is idempotent and ambiguous original diagnostics stop the transformation', () => {
  const once = originalInHostTarget(Buffer.from(original), metadataTarget);
  assert.deepEqual(originalInHostTarget(once, metadataTarget), once);
  assert.throws(() => originalInHostTarget(Buffer.from(original + originalTextCase), metadataTarget), /diagnostic is ambiguous/);
});

test('an unchanged upstream repairs the local source before the original merge equality shortcut', async () => {
  await withCache(async cache => {
    const local = original.replace('Existing host boundary.', 'Retained local host boundary.');
    const actual = await mergeOriginal({
      local: Buffer.from(local), previous: Buffer.from(original), next: Buffer.from(original),
      cache, label: 'unchanged original Settings diagnostic', target: metadataTarget,
    });
    assert.equal(actual.toString(), repaired.replace('Existing host boundary.', 'Retained local host boundary.'));
    assert.deepEqual(await readdir(cache), []);
  });
});

test('real three-way merge preserves independent host and original Settings edits', async () => {
  await withCache(async cache => {
    const local = original.replace('Existing host boundary.', 'Retained local host boundary.');
    const next = original.replace('has a placeholder longer than', 'has a text placeholder longer than');
    const actual = await mergeOriginal({
      local: Buffer.from(local), previous: Buffer.from(original), next: Buffer.from(next),
      cache, label: 'independent original Settings edits', target: metadataTarget,
    });
    assert.equal(actual.toString(), repaired
      .replace('Existing host boundary.', 'Retained local host boundary.')
      .replace('has a placeholder longer than', 'has a text placeholder longer than'));
    assert.deepEqual(await readdir(cache), []);
  });
});

test('conflicting validation-rule edits stop the original merge and retain its evidence', async () => {
  await withCache(async cache => {
    await assert.rejects(mergeOriginal({
      local: Buffer.from(original.replace('maximum < 1', 'maximum < 0')),
      previous: Buffer.from(original),
      next: Buffer.from(original.replace('maximum < 1', 'maximum < 2')),
      cache, label: 'conflicting original Settings edits', target: metadataTarget,
    }), /Original source merge needs repair/);
    const directories = await readdir(cache);
    assert.equal(directories.length, 1);
    const conflict = await readFile(path.join(cache, directories[0], 'conflict.diff'), 'utf8');
    assert.match(conflict, /<<<<<<<[\s\S]*maximum < 0/);
    assert.match(conflict, />>>>>>>/);
    assert.match(conflict, /maximum < 2/);
  });
});

const digest = value => createHash('sha256').update(value).digest('hex');
const gitBlob = value => createHash('sha1').update('blob ' + Buffer.byteLength(value) + '\0').update(value).digest('hex');

async function preparedFixture(action) {
  await withCache(async temporary => {
    const root = path.join(temporary, 'prepared'), cache = path.join(temporary, 'cache');
    const manifestPath = 'docs/widget-engines/UPSTREAM_SOURCE_MANIFEST.json';
    const commit = 'e033a4962e9dff2e131f8a68a86798cfac31a1ea';
    const upstream = 'Shared/ScriptWidgetRuntime/Common/ScriptMetadata.swift';
    const originalURL = 'https://raw.githubusercontent.com/everettjf/scriptwidget/' + commit + '/' + upstream;
    const cachedOriginal = path.join(cache, 'immutable-originals', digest(originalURL));
    const unrelated = {local: 'retained-other.swift', localSHA256: '0'.repeat(64), adaptation: 'untouched'};
    const manifest = {schemaVersion: 2, nativeLinkStatus: 'SOURCE_INPUTS_UPDATED_REQUIRES_CURRENT_HOST_NATIVE_BUILD',
      files: [{repository: 'everettjf/scriptwidget', commit, upstream, upstreamBlob: gitBlob(original),
        local: metadataTarget, localSHA256: digest(original), byteIdentical: true, adaptation: 'Original validation fixture.'}, unrelated]};
    await mkdir(path.dirname(path.join(root, metadataTarget)), {recursive: true});
    await mkdir(path.dirname(path.join(root, manifestPath)), {recursive: true});
    await mkdir(path.dirname(cachedOriginal), {recursive: true});
    await writeFile(path.join(root, metadataTarget), original);
    await writeFile(path.join(root, manifestPath), JSON.stringify(manifest, null, 2) + '\n');
    await writeFile(cachedOriginal, original);
    await action({root, cache, manifestPath, manifest, cachedOriginal});
  });
}

test('frozen refresh returns only the corrected source and computed provenance without writing prepared inputs', async () => {
  await preparedFixture(async ({root, cache, manifestPath, manifest}) => {
    const manifestBefore = await readFile(path.join(root, manifestPath));
    const result = await refreshScriptWidgetSettingsDiagnostic({root, cache});
    assert.deepEqual([...result.files.keys()], [metadataTarget, manifestPath]);
    assert.equal(result.files.get(metadataTarget).toString(), repaired);
    assert.equal(result.receipt.sourceBeforeSHA256, digest(original));
    assert.equal(result.receipt.sourceAfterSHA256, digest(repaired));
    assert.equal(result.receipt.manifestBeforeSHA256, digest(manifestBefore));
    assert.equal(result.receipt.original.gitBlob, gitBlob(original));
    assert.equal(result.receipt.mode, 'ORIGINAL_HOST_ADAPTATION_ONLY');
    assert.equal(result.receipt.fullUpstreamResolutionExecuted, false);
    assert.equal(result.receipt.nativeExecuted, false);
    const updated = JSON.parse(result.files.get(manifestPath));
    assert.deepEqual(updated.files[1], manifest.files[1]);
    assert.equal(updated.files[0].localSHA256, digest(repaired));
    assert.equal(updated.files[0].byteIdentical, false);
    assert.equal(updated.files[0].upstreamBlob, manifest.files[0].upstreamBlob);
    assert.equal(updated.files[0].commit, manifest.files[0].commit);
    assert.match(updated.files[0].adaptation, /failable integer conversion/);
    assert.deepEqual(await readFile(path.join(root, manifestPath)), manifestBefore);
    assert.equal(await readFile(path.join(root, metadataTarget), 'utf8'), original);
    for (const [relative, bytes] of result.files) await writeFile(path.join(root, relative), bytes);
    const repeated = await refreshScriptWidgetSettingsDiagnostic({root, cache});
    assert.deepEqual(repeated.files.get(metadataTarget), result.files.get(metadataTarget));
    assert.deepEqual(repeated.files.get(manifestPath), result.files.get(manifestPath));
  });
});

test('frozen refresh rejects dirty prepared source, missing cache and a mismatched immutable Git blob', async () => {
  await preparedFixture(async ({root, cache, cachedOriginal}) => {
    await writeFile(path.join(root, metadataTarget), original + '// unqualified edit\n');
    await assert.rejects(refreshScriptWidgetSettingsDiagnostic({root, cache}), /metadata hash changed/);
    await writeFile(path.join(root, metadataTarget), original);
    await rm(cachedOriginal);
    await assert.rejects(refreshScriptWidgetSettingsDiagnostic({root, cache}), /cache input is missing/);
    await writeFile(cachedOriginal, original + '// altered cache\n');
    await assert.rejects(refreshScriptWidgetSettingsDiagnostic({root, cache}), /Git blob changed/);
    const manifestPath = path.join(root, 'docs/widget-engines/UPSTREAM_SOURCE_MANIFEST.json');
    const manifest = JSON.parse(await readFile(manifestPath));
    manifest.files[0].upstreamPublication = {package: 'unsupported-publication-form'};
    await writeFile(manifestPath, JSON.stringify(manifest));
    await writeFile(cachedOriginal, original);
    await assert.rejects(refreshScriptWidgetSettingsDiagnostic({root, cache}), /immutable original commit/);
    assert.equal(await readFile(path.join(root, metadataTarget), 'utf8'), original);
  });
});
