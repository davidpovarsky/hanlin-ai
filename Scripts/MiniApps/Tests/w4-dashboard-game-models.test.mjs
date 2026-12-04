import assert from 'node:assert/strict';
import {after, test} from 'node:test';
import {createRequire} from 'node:module';
import {mkdtempSync, readFileSync, rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const require = createRequire(import.meta.url);
const repo = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..');
const compilerPath = process.env.HANLIN_EXPO_TYPESCRIPT_PATH
  ?? path.join(repo, 'Scripts/Expo/node_modules/typescript');
const ts = require(compilerPath);
const temporary = mkdtempSync(path.join(tmpdir(), 'hanlin-w4-dashboard-game-'));
after(() => rmSync(temporary, {recursive: true, force: true}));

function compileModel(id) {
  const source = path.join(repo, 'Scripts/MiniApps/Examples', id);
  const output = path.join(temporary, id);
  const program = ts.createProgram([path.join(source, 'model.ts'), path.join(source, 'json-state.ts')], {
    target: ts.ScriptTarget.ES2023,
    module: ts.ModuleKind.Node16,
    moduleResolution: ts.ModuleResolutionKind.Node16,
    strict: true, types: [], noEmitOnError: true, skipLibCheck: false,
    rootDir: source, outDir: output,
  });
  const diagnostics = ts.getPreEmitDiagnostics(program);
  assert.equal(diagnostics.length, 0, ts.formatDiagnosticsWithColorAndContext(diagnostics, {
    getCurrentDirectory: () => repo, getCanonicalFileName: name => name, getNewLine: () => '\n',
  }));
  assert.equal(program.emit().emitSkipped, false);
  return require(path.join(output, 'model.js'));
}
const dashboard = compileModel('expo-study-dashboard');
const game = compileModel('expo-lights-game');

test('dashboard starts empty and calculates totals only from entered values', () => {
  assert.deepEqual(dashboard.summary(dashboard.initialState()), {
    total: 0, average: 0, activeDays: 0, goalDays: 0, weeklyGoal: 210, goalProgress: 0,
  });
  let state = dashboard.setDayMinutes(dashboard.initialState(), 0, 30);
  state = dashboard.setDayMinutes(state, 2, 15);
  state = dashboard.setDayMinutes(state, 6, 60);
  assert.deepEqual(dashboard.summary(state), {
    total: 105, average: 15, activeDays: 3, goalDays: 2, weeklyGoal: 210, goalProgress: 0.5,
  });
  const full = dashboard.validateState({...state, minutes: [240, 240, 240, 240, 240, 240, 240], dailyGoal: 5});
  assert.equal(dashboard.summary(full).goalProgress, 1);
  assert.equal(dashboard.summary(full).total, 1680);
});

test('dashboard chart points retain values and day order in both language directions', () => {
  const state = dashboard.validateState({...dashboard.initialState(), minutes: [5, 10, 15, 20, 25, 30, 35]});
  const he = dashboard.chartData(state);
  const en = dashboard.chartData({...state, language: 'en', chartType: 'line'});
  assert.deepEqual(he.map(point => point.y), [5, 10, 15, 20, 25, 30, 35]);
  assert.deepEqual(en.map(point => point.y), he.map(point => point.y));
  assert.deepEqual(en.map(point => point.x), ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat']);
  assert.equal(he[0].x, 'יום א׳');
  assert.equal(he[6].x, 'שבת');
});

test('dashboard editing preserves previous snapshots and validates every bound', () => {
  const original = dashboard.initialState();
  const changed = dashboard.setDayMinutes(original, 3, 45);
  assert.deepEqual(original.minutes, [0, 0, 0, 0, 0, 0, 0]);
  assert.deepEqual(changed.minutes, [0, 0, 0, 45, 0, 0, 0]);
  for (const minutes of [-5, 245, 1, 5.5, NaN, Infinity, '30']) {
    assert.throws(() => dashboard.setDayMinutes(original, 0, minutes));
  }
  for (const day of [-1, 7, 1.5, NaN, '1']) assert.throws(() => dashboard.setDayMinutes(original, day, 30));
});

test('dashboard rejects stale versions, forged summaries, sparse series and unknown fields', () => {
  const state = dashboard.initialState();
  for (const value of [
    null, [], {...state, schemaVersion: 2}, {...state, language: 'ar'}, {...state, total: 100},
    {...state, minutes: [5, 10]}, {...state, minutes: new Array(7)},
    {...state, minutes: [0, 0, 0, 0, 0, 0, null]}, {...state, dailyGoal: 0},
    {...state, dailyGoal: 241}, {...state, dailyGoal: 31}, {...state, dailyGoal: NaN},
    {...state, selectedDay: -1}, {...state, selectedDay: 7}, {...state, chartType: 'custom'},
  ]) assert.throws(() => dashboard.validateState(value));
});

test('dashboard save/reopen preserves the real chart, selection, goal and language', () => {
  const state = dashboard.validateState({...dashboard.setDayMinutes(dashboard.initialState('en'), 4, 85),
    selectedDay: 4, dailyGoal: 45, chartType: 'line'});
  assert.deepEqual(dashboard.decodeState(dashboard.encodeState(state)), state);
  const restored = dashboard.validateState(state);
  restored.minutes[4] = 0;
  assert.equal(state.minutes[4], 85);
});

test('Lights uses exact orthogonal neighbors without row wrapping', () => {
  const empty = Array(9).fill(false);
  assert.deepEqual(game.pressCells(empty, 0), [true, true, false, true, false, false, false, false, false]);
  assert.deepEqual(game.pressCells(empty, 2), [false, true, true, false, false, true, false, false, false]);
  assert.deepEqual(game.pressCells(empty, 4), [false, true, false, true, true, true, false, true, false]);
  assert.deepEqual(game.boardFor(game.initialState()), [true, false, false, false, true, false, false, false, true]);
  assert.deepEqual(empty, Array(9).fill(false));
  assert.throws(() => game.pressCells(Array(9).fill(1), 0));
  assert.throws(() => game.pressCells(new Array(9), 0));
});

test('Lights reaches a real solved board, refuses post-win moves and permits undo', () => {
  let state = game.initialState();
  for (const cell of [0, 4, 8]) state = game.play(state, cell);
  assert.equal(game.isSolved(state), true);
  assert.deepEqual(game.boardFor(state), Array(9).fill(false));
  assert.deepEqual(state.presses, [0, 4, 8]);
  assert.throws(() => game.play(state, 0), /unavailable/);
  const undone = game.undo(state);
  assert.equal(game.isSolved(undone), false);
  assert.equal(game.isSolved(game.play(undone, 8)), true);
  assert.deepEqual(state.presses, [0, 4, 8], 'undo preserves the completed snapshot');
});

test('Lights repeated presses reverse and every original puzzle is actually solvable', () => {
  const initial = game.initialState();
  assert.deepEqual(game.boardFor(game.play(game.play(initial, 0), 0)), game.boardFor(initial));
  for (let puzzle = 0; puzzle < game.PUZZLES.length; puzzle++) {
    let state = game.initialState('en', puzzle);
    assert.equal(game.isSolved(state), false);
    for (const cell of [...game.PUZZLES[puzzle].scramble].reverse()) state = game.play(state, cell);
    assert.equal(game.isSolved(state), true);
  }
});

test('Lights replays persisted history and rejects impossible, oversized or forged payloads', () => {
  const state = game.initialState();
  for (const value of [
    null, [], {...state, schemaVersion: 2}, {...state, language: 'ar'},
    {...state, puzzle: -1}, {...state, puzzle: 3}, {...state, puzzle: 0.5},
    {...state, presses: [9]}, {...state, presses: [-1]}, {...state, presses: [0.5]},
    {...state, presses: ['0']}, {...state, presses: [NaN]}, {...state, presses: new Array(2)},
    {...state, presses: Array(201).fill(0)}, {...state, presses: [0, 4, 8, 0]},
    {...state, cells: Array(9).fill(false)}, {...state, solved: true},
  ]) assert.throws(() => game.validateState(value));
});

test('Lights bounds history, supports recovery at its limit and retains exact moves on reopen', () => {
  const atLimit = game.validateState({...game.initialState('en'), presses: Array(200).fill(0)});
  assert.equal(game.isSolved(atLimit), false);
  assert.throws(() => game.play(atLimit, 0), /unavailable/);
  assert.equal(game.play(game.undo(atLimit), 0).presses.length, 200);
  assert.deepEqual(game.decodeState(game.encodeState(atLimit)), atLimit);
  const state = game.play(game.play(game.initialState('he', 2), 3), 1);
  assert.deepEqual(game.decodeState(game.encodeState(state)), state);
  const clone = game.validateState(state);
  clone.presses.push(7);
  assert.deepEqual(state.presses, [3, 1]);
});

test('dashboard and Lights reject corrupt bytes and cross-example saved payloads', () => {
  for (const model of [dashboard, game]) {
    for (const bytes of [new Uint8Array(), new Uint8Array(16_385), Uint8Array.from([0xc0, 0xaf]),
      Buffer.from('{invalid'), Buffer.from('null')]) assert.throws(() => model.decodeState(bytes));
  }
  assert.throws(() => dashboard.decodeState(game.encodeState(game.initialState())));
  assert.throws(() => game.decodeState(dashboard.encodeState(dashboard.initialState())));
});

test('dashboard and Lights extend the original index with files-only manifests and syntactically valid UI', () => {
  const projects = JSON.parse(readFileSync(path.join(repo, 'Scripts/MiniApps/Examples/index.json'), 'utf8')).projects;
  const appIDs = new Set();
  for (const id of ['expo-study-dashboard', 'expo-lights-game']) {
    const rows = projects.filter(project => project.id === id);
    assert.equal(rows.length, 1);
    assert.equal(rows[0].engine, 'expo');
    assert.equal(rows[0].directory, id);
    const directory = path.join(repo, 'Scripts/MiniApps/Examples', id);
    const manifest = JSON.parse(readFileSync(path.join(directory, 'script.json'), 'utf8'));
    assert.deepEqual(manifest.capabilities, ['files']);
    assert.equal(manifest.hanlinRuntime, 'hanlin-expo');
    assert.equal(manifest.runInApp, true);
    assert.equal(typeof manifest.localizedNames.he, 'string');
    assert.equal(typeof manifest.localizedNames.en, 'string');
    assert.ok(!appIDs.has(manifest.hanlinAppID));
    appIDs.add(manifest.hanlinAppID);
    const app = readFileSync(path.join(directory, 'App.tsx'), 'utf8');
    const parsed = ts.createSourceFile('App.tsx', app, ts.ScriptTarget.ES2023, true, ts.ScriptKind.TSX);
    assert.deepEqual(parsed.parseDiagnostics, []); // Syntax only, not SDK/app/native admission.
  }
});
