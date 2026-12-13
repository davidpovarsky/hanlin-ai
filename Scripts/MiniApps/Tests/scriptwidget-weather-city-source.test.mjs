import test from 'node:test';
import assert from 'node:assert/strict';
import {mkdtemp, readFile, readdir, rm} from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import {mergeOriginal, originalInHostTarget} from '../refresh-original-sources.mjs';

const cityTarget = 'Packages/HanlinPlatform/Sources/HanlinScriptWidgetOriginal/Original/Common/ScriptWidgetWeatherCity.swift';

// Exact declaration from everettjf/scriptwidget e033a4962e9dff2e131f8a68a86798cfac31a1ea,
// Shared/ScriptWidgetRuntime/Common/ScriptWidgetRecordsView.swift, Git blob
// f3988eb8d0d9b0356b7829f072e74497c6ee0af0. The app screen remains excluded.
const originalCity = String.raw`struct ScriptWidgetWeatherCity: Identifiable {
    let name: String
    let latitude: Double
    let longitude: Double
    var id: String { "\(name):\(latitude):\(longitude)" }
}
`;
const projectedCity = 'import Foundation\n\n' + originalCity;

// Unrelated surrounding source must not become a runtime dependency. The full
// original declaration above is the golden value, independent of the extractor.
const recordsSource = 'import SwiftUI\nimport MapKit\n\n' + originalCity +
  '\n// Original record-browser source follows this shared declaration.\n';

async function withCache(action) {
  const cache = await mkdtemp(path.join(os.tmpdir(), 'hanlin-weather-city-'));
  try { return await action(cache); }
  finally { await rm(cache, {recursive: true, force: true}); }
}

test('the shared original city declaration is projected exactly and idempotently', () => {
  const actual = originalInHostTarget(Buffer.from(recordsSource), cityTarget);
  assert.equal(actual.toString(), projectedCity);
  assert.deepEqual(originalInHostTarget(actual, cityTarget), actual);
  assert.equal((actual.toString().match(/struct ScriptWidgetWeatherCity/g) ?? []).length, 1);
  assert.doesNotMatch(actual.toString(), /import SwiftUI|import MapKit|record-browser/);
});

test('the city projection is confined to its exact destination', () => {
  const original = Buffer.from(recordsSource);
  for (const target of [
    cityTarget.replace('ScriptWidgetWeatherCity.swift', 'ScriptWidgetSettingsView.swift'),
    cityTarget.replace('ScriptWidgetWeatherCity.swift', 'ScriptWidgetRecordsView.swift'),
    cityTarget.replace('/Original/Common/', '/Original/Widget/API/'),
  ]) assert.deepEqual(originalInHostTarget(original, target), original);
});

test('missing, ambiguous, or unbalanced original city declarations fail closed', () => {
  assert.throws(() => originalInHostTarget(Buffer.from('import SwiftUI\n'), cityTarget), /missing or ambiguous/);
  assert.throws(() => originalInHostTarget(Buffer.from(originalCity + '\n' + originalCity), cityTarget), /missing or ambiguous/);
  assert.throws(() => originalInHostTarget(Buffer.from(originalCity.slice(0, -2)), cityTarget), /Unbalanced original Swift declaration/);
});

test('unchanged upstream still projects every side before the merge equality shortcut', async () => {
  await withCache(async cache => {
    const original = Buffer.from(recordsSource);
    const actual = await mergeOriginal({
      local: original, previous: original, next: original,
      cache, label: 'unchanged original city', target: cityTarget,
    });
    assert.equal(actual.toString(), projectedCity);
    assert.deepEqual(await readdir(cache), []);
  });
});

test('an upstream record-screen-only edit cannot expand the projected runtime source', async () => {
  await withCache(async cache => {
    const actual = await mergeOriginal({
      local: Buffer.from(projectedCity), previous: Buffer.from(recordsSource),
      next: Buffer.from(recordsSource.replace('record-browser source follows', 'updated record-browser source follows')),
      cache, label: 'unrelated original screen update', target: cityTarget,
    });
    assert.equal(actual.toString(), projectedCity);
    assert.deepEqual(await readdir(cache), []);
  });
});

test('real three-way merge preserves independent host and upstream city edits', async () => {
  await withCache(async cache => {
    const local = projectedCity.replace('let name: String', 'let name: String // retained host annotation');
    const next = recordsSource.replace('let longitude: Double', 'let longitude: Double // updated upstream annotation');
    const actual = await mergeOriginal({
      local: Buffer.from(local), previous: Buffer.from(recordsSource), next: Buffer.from(next),
      cache, label: 'independent city edits', target: cityTarget,
    });
    assert.equal(actual.toString(), local.replace('let longitude: Double', 'let longitude: Double // updated upstream annotation'));
    assert.deepEqual(await readdir(cache), []);
  });
});

test('real conflicting city edits stop the merge and preserve its conflict evidence', async () => {
  await withCache(async cache => {
    await assert.rejects(mergeOriginal({
      local: Buffer.from(projectedCity.replace('let name: String', 'var name: String')),
      previous: Buffer.from(recordsSource),
      next: Buffer.from(recordsSource.replace('let name: String', 'let name: Substring')),
      cache, label: 'conflicting city edits', target: cityTarget,
    }), /Original source merge needs repair/);
    const directories = await readdir(cache);
    assert.equal(directories.length, 1);
    const conflict = await readFile(path.join(cache, directories[0], 'conflict.diff'), 'utf8');
    assert.match(conflict, /<<<<<<<[\s\S]*var name: String/);
    assert.match(conflict, />>>>>>>/);
    assert.match(conflict, /let name: Substring/);
  });
});
