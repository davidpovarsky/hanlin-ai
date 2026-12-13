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
const temporary = mkdtempSync(path.join(tmpdir(), 'hanlin-w4-demo-models-'));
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
const quiz = compileModel('expo-form-quiz');
const reading = compileModel('expo-reading-study');

function answeredQuiz(name = 'נועה') {
  let state = quiz.withName(quiz.initialState(), name);
  for (const question of quiz.QUESTIONS) state = quiz.withAnswer(state, question.id, question.correct);
  return state;
}

test('form + quiz checks all answers and derives the score instead of trusting stored totals', () => {
  const state = answeredQuiz();
  assert.equal(quiz.completedAnswers(state), 3);
  assert.equal(quiz.score(state), 3);
  const wrong = quiz.withAnswer(state, 'focus', 'letter-count');
  assert.equal(quiz.score(wrong), 2);
  assert.equal(quiz.submit(wrong).submitted, true);
  assert.throws(() => quiz.validateState({...wrong, score: 3}), /fields/);
});

test('quiz refuses incomplete submission and rejects answers from other questions', () => {
  assert.throws(() => quiz.submit(quiz.initialState()), /Complete/);
  assert.throws(() => quiz.submit(quiz.withName(quiz.initialState(), '   ')), /Complete/);
  assert.throws(() => quiz.submit(quiz.withAnswer(quiz.withName(quiz.initialState(), 'A'), 'focus', 'main-idea')), /Complete/);
  assert.throws(() => quiz.withAnswer(quiz.initialState(), 'focus', 'save-action'), /answer/);
  assert.throws(() => quiz.withAnswer(quiz.initialState(), '__proto__', 'main-idea'), /question/);
});

test('editing a checked quiz removes the old result and preserves the original snapshot', () => {
  const submitted = quiz.submit(answeredQuiz());
  const changed = quiz.withAnswer(submitted, 'check', 'guess');
  assert.equal(changed.submitted, false);
  assert.equal(quiz.score(changed), 2);
  assert.equal(submitted.submitted, true);
  assert.equal(submitted.answers.check, 'explain');
  assert.equal(quiz.withName(submitted, 'Another learner').submitted, false);
});

test('quiz persisted schema rejects extra, missing, inherited and malformed fields', () => {
  const state = answeredQuiz();
  for (const value of [
    null, [], {...state, schemaVersion: 2}, {...state, language: 'fr'},
    {...state, learnerName: 'A'.repeat(81)}, {...state, learnerName: 'A\nB'},
    {...state, answers: {...state.answers, extra: 'main-idea'}},
    {...state, answers: {focus: null, check: null}}, {...state, submitted: 'yes'},
    {...quiz.initialState(), submitted: true},
    Object.assign(Object.create({schemaVersion: 1}), {language: 'he', learnerName: 'A', answers: state.answers, submitted: false}),
  ]) assert.throws(() => quiz.validateState(value));
});

test('quiz JSON preserves exact Hebrew, emoji and canonically distinct strings across save/reopen', () => {
  for (const name of ['נֹעָה 😀', 'Café', 'Cafe\u0301']) {
    const state = quiz.submit(answeredQuiz(name));
    const encoded = quiz.encodeState(state);
    assert.ok(encoded.every(byte => byte < 128), 'writer produces valid ASCII-subset UTF-8 JSON');
    assert.deepEqual(quiz.decodeState(encoded), state);
    assert.deepEqual(JSON.parse(Buffer.from(encoded).toString('utf8')), state);
    assert.deepEqual(quiz.decodeState(Buffer.from(JSON.stringify(state), 'utf8')), state);
  }
  assert.notEqual(quiz.decodeState(quiz.encodeState(answeredQuiz('Café'))).learnerName,
    quiz.decodeState(quiz.encodeState(answeredQuiz('Cafe\u0301'))).learnerName);
});

test('both readers reject empty, oversized, corrupt and invalid UTF-8 saved data', () => {
  for (const model of [quiz, reading]) {
    for (const bytes of [
      new Uint8Array(), new Uint8Array(16_385),
      Uint8Array.from([0xc0, 0xaf]), Uint8Array.from([0xff]),
      Buffer.from('{broken'), Buffer.from('{"schemaVersion":2}'), Buffer.from('null'),
    ]) assert.throws(() => model.decodeState(bytes));
  }
});

test('reading progress records explicit reversible marks and remains sorted without duplicates', () => {
  let state = reading.initialState();
  assert.equal(reading.readingProgress(state), 0);
  state = reading.toggleRead(reading.goTo(state, 4));
  state = reading.toggleRead(reading.goTo(state, 1));
  assert.deepEqual(state.readParagraphs, [1, 4]);
  assert.equal(reading.readingProgress(state), 2 / 5);
  state = reading.toggleRead(state);
  assert.deepEqual(state.readParagraphs, [4]);
  assert.equal(reading.readingProgress(state), 1 / 5);
  for (let index = 0; index < 4; index++) state = reading.toggleRead(reading.goTo(state, index));
  assert.equal(reading.readingProgress(state), 1);
});

test('reading navigation and bookmarks never change read progress or escape the content', () => {
  let state = reading.goTo(reading.initialState(), 3);
  state = reading.toggleBookmark(state);
  assert.equal(state.bookmarkIndex, 3);
  const moved = reading.goTo(state, 0);
  assert.equal(moved.bookmarkIndex, 3);
  assert.deepEqual(moved.readParagraphs, []);
  assert.equal(reading.goTo(moved, moved.bookmarkIndex).paragraphIndex, 3);
  assert.equal(reading.toggleBookmark(state).bookmarkIndex, null);
  for (const index of [-1, 5, NaN, Infinity, 0.5]) assert.throws(() => reading.goTo(state, index));
});

test('reading persisted schema binds content and validates all bounds and unique mark order', () => {
  const state = reading.initialState();
  for (const value of [
    null, [], {...state, schemaVersion: 2}, {...state, contentID: 'different-book'},
    {...state, language: 'fr'}, {...state, extra: true},
    {...state, paragraphIndex: 5}, {...state, paragraphIndex: '1'},
    {...state, bookmarkIndex: -1}, {...state, bookmarkIndex: 0.5},
    {...state, readParagraphs: [1, 1]}, {...state, readParagraphs: [3, 2]},
    {...state, readParagraphs: [5]}, {...state, readParagraphs: ['1']},
    {...state, fontSize: 14}, {...state, fontSize: 30}, {...state, fontSize: 19},
    {...state, fontSize: NaN}, {...state, fontSize: Infinity},
  ]) assert.throws(() => reading.validateState(value));
});

test('reading save/reopen retains language, font, bookmark, position and actual progress', () => {
  const state = reading.validateState({...reading.toggleRead(reading.goTo(reading.initialState('en'), 2)),
    bookmarkIndex: 4, fontSize: 28});
  assert.deepEqual(reading.decodeState(reading.encodeState(state)), state);
  assert.deepEqual(reading.decodeState(Buffer.from(JSON.stringify(state), 'utf8')), state);
  const decoded = reading.validateState(state);
  decoded.readParagraphs.push(3);
  assert.deepEqual(state.readParagraphs, [2], 'decoder does not alias the original mutable array');
  assert.deepEqual(reading.initialState('en'), {
    schemaVersion: 1, contentID: reading.CONTENT_ID, language: 'en',
    paragraphIndex: 0, readParagraphs: [], bookmarkIndex: null, fontSize: 20,
  });
});

test('original example index and manifests bind both projects to Expo and files-only authority', () => {
  const projects = JSON.parse(readFileSync(path.join(repo, 'Scripts/MiniApps/Examples/index.json'), 'utf8')).projects;
  const ids = ['expo-form-quiz', 'expo-reading-study'];
  const appIDs = new Set();
  for (const id of ids) {
    const rows = projects.filter(project => project.id === id);
    assert.equal(rows.length, 1);
    assert.equal(rows[0].engine, 'expo');
    assert.equal(rows[0].directory, id);
    const directory = path.join(repo, 'Scripts/MiniApps/Examples', id);
    const manifest = JSON.parse(readFileSync(path.join(directory, 'script.json'), 'utf8'));
    const authoring = JSON.parse(readFileSync(path.join(directory, 'hanlin.authoring.json'), 'utf8'));
    assert.deepEqual(manifest.capabilities, ['files']);
    assert.equal(manifest.hanlinRuntime, 'hanlin-expo');
    assert.equal(authoring.engine, 'expo');
    assert.equal(manifest.runInApp, true);
    assert.equal(typeof manifest.localizedNames.he, 'string');
    assert.equal(typeof manifest.localizedNames.en, 'string');
    assert.ok(!appIDs.has(manifest.hanlinAppID));
    appIDs.add(manifest.hanlinAppID);
    // Syntax-only UI guard; actual original-SDK resolution and native execution
    // are separate gates. Do not describe this as an application typecheck.
    const app = readFileSync(path.join(directory, 'App.tsx'), 'utf8');
    const parsed = ts.createSourceFile('App.tsx', app, ts.ScriptTarget.ES2023, true, ts.ScriptKind.TSX);
    assert.deepEqual(parsed.parseDiagnostics, []);
  }
});
