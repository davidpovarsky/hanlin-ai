import test, {after} from 'node:test';
import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
import {mkdtempSync, readFileSync, rmSync, writeFileSync} from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const require = createRequire(import.meta.url);
const compilerPath = process.env.HANLIN_TYPESCRIPT_PATH;
if (!compilerPath) throw new Error('Set HANLIN_TYPESCRIPT_PATH to the original NativeScript TypeScript compiler.');
const ts = require(compilerPath);
assert.equal(ts.version, '5.9.3');
const root = path.resolve(import.meta.dirname, '../../..');
const input = path.join(root, 'Scripts/MiniApps/Examples/nativescript-image-drawing/model.ts');
const temporary = mkdtempSync(path.join(os.tmpdir(), 'hanlin-image-model-'));
after(() => rmSync(temporary, {recursive: true, force: true}));
writeFileSync(path.join(temporary, 'package.json'), '{"type":"commonjs"}\n');
const options = {strict: true, skipLibCheck: false, types: [], noEmitOnError: true,
  target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.CommonJS,
  moduleResolution: ts.ModuleResolutionKind.Node10, outDir: temporary};
const program = ts.createProgram([input], options);
const diagnostics = ts.getPreEmitDiagnostics(program);
assert.equal(diagnostics.length, 0, ts.formatDiagnosticsWithColorAndContext(diagnostics, {
  getCanonicalFileName: value => value, getCurrentDirectory: () => root, getNewLine: () => '\n',
}));
assert.equal(program.emit().emitSkipped, false);
const m = require(path.join(temporary, 'model.js'));

test('image state roundtrips both languages without mutating independent initial sessions', () => {
  const first = m.initialState(), second = m.initialState();
  assert.notEqual(first, second);
  assert.deepEqual(first, {schemaVersion: 1, sourceID: 'native-drawing-v1', language: 'he',
    rotation: 0, scalePercent: 100, offsetX: 0, offsetY: 0});
  for (const language of ['he', 'en']) {
    const value = m.withLanguage(m.edit(first, 'right'), language);
    assert.deepEqual(m.decodeState(m.encodeState(value)), value);
  }
  assert.deepEqual(first, second);
});

test('image saved payload rejects foreign versions, fields, prototypes and unsafe geometry', () => {
  const good = m.initialState();
  const missing = {...good}; delete missing.offsetY;
  const inherited = Object.create(good);
  for (const bad of [null, [], missing, inherited, {...good, extra: true},
    {...good, schemaVersion: 2}, {...good, sourceID: 'another-image'}, {...good, language: 'fr'},
    {...good, rotation: 360}, {...good, rotation: NaN}, {...good, scalePercent: 99},
    {...good, offsetX: 7}, {...good, offsetY: 32}, {...good, offsetY: -32},
    {...good, offsetX: Infinity}, {...good, offsetY: 1.5}, {...good, offsetY: undefined}]) {
    assert.throws(() => m.validateState(bad));
  }
  assert.deepEqual(m.validateState(Object.assign(Object.create(null), good)), good);
});

test('original angle cycle and bounded zoom and position actions remain deterministic', () => {
  let value = m.initialState();
  for (const angle of [45, 90, 180, 0]) {
    value = m.edit(value, 'rotate');
    assert.equal(value.rotation, angle);
  }
  for (let index = 0; index < 10; index++) value = m.edit(m.edit(m.edit(value, 'zoomIn'), 'right'), 'down');
  assert.deepEqual([value.scalePercent, value.offsetX, value.offsetY], [150, 24, 24]);
  for (let index = 0; index < 10; index++) value = m.edit(m.edit(m.edit(value, 'zoomOut'), 'left'), 'up');
  assert.deepEqual([value.scalePercent, value.offsetX, value.offsetY], [50, -24, -24]);
});

test('every supported transform keeps the original canvas and translates around the image center', () => {
  for (const rotation of m.ROTATIONS) for (const scalePercent of m.SCALES)
    for (let offsetX = -24; offsetX <= 24; offsetX += 8)
      for (let offsetY = -24; offsetY <= 24; offsetY += 8) {
        const value = {...m.initialState(), rotation, scalePercent, offsetX, offsetY};
        const result = m.geometry(value);
        assert.deepEqual(result.canvas, {width: 128, height: 128});
        assert.equal(result.rectangle.width / result.rectangle.height, 2);
        assert.equal(result.rectangle.width, 80 * scalePercent / 100);
        assert.equal(result.rectangle.height, 40 * scalePercent / 100);
        assert.equal(result.rectangle.x + result.rectangle.width / 2, 64 + offsetX);
        assert.equal(result.rectangle.y + result.rectangle.height / 2, 64 + offsetY);
        assert.equal(result.rotationDegrees, rotation);
        assert.deepEqual(value, {...m.initialState(), rotation, scalePercent, offsetX, offsetY});
      }
});

test('bounded undo restores transforms and retains the currently selected language', () => {
  let value = m.initialState(), history = [];
  const snapshots = [value];
  for (let index = 0; index < 25; index++) {
    history = m.remember(history, value);
    value = m.edit(value, 'rotate');
    snapshots.push(value);
  }
  assert.equal(history.length, m.UNDO_LIMIT);
  value = m.withLanguage(value, 'en');
  for (let index = 0; index < 20; index++) {
    const previous = m.undo(value, history);
    value = previous.state; history = previous.history;
    assert.equal(value.language, 'en');
  }
  assert.deepEqual(value, {...snapshots[5], language: 'en'});
  assert.deepEqual(history, []);
  assert.deepEqual(m.undo(value, history), {state: value, history: []});
  assert.equal(snapshots[5].language, 'he');
});

test('saved text validation rejects empty, malformed and oversized input', () => {
  for (const text of ['', ' ', '{', 'null', '[]', ' '.repeat(m.MAX_STATE_TEXT + 1)]) {
    assert.throws(() => m.decodeState(text));
  }
  assert.throws(() => m.encodeState({...m.initialState(), offsetX: NaN}));
  assert.throws(() => m.decodeState(JSON.stringify({...m.initialState(), extra: 'unexpected'})));
});

test('untyped invalid actions and transforms fail before entering the native renderer', () => {
  const original = m.initialState();
  assert.throws(() => m.edit(original, 'arbitrary'));
  assert.throws(() => m.edit({...original, rotation: 12}, 'right'));
  assert.throws(() => m.geometry({...original, scalePercent: 100000}));
  assert.throws(() => m.geometry({...original, offsetX: NaN}));
  assert.deepEqual(original, m.initialState());
});

test('dirty comparison tracks every persisted edit and explicit reset reconstructs the source state', () => {
  const saved = m.initialState();
  assert.equal(m.statesEqual(saved, null), false);
  assert.equal(m.statesEqual({...saved}, saved), true);
  for (const edited of [m.edit(saved, 'rotate'), m.edit(saved, 'zoomIn'), m.edit(saved, 'right'),
    m.edit(saved, 'down'), m.withLanguage(saved, 'en')]) assert.equal(m.statesEqual(edited, saved), false);
  const reset = m.initialState('en');
  assert.deepEqual(m.geometry(reset), {canvas: {width: 128, height: 128},
    rectangle: {x: 24, y: 44, width: 80, height: 40}, rotationDegrees: 0});
  assert.equal(reset.language, 'en');
});
