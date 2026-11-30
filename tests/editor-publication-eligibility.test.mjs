import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { createRequire } from 'node:module';
import { fileURLToPath, pathToFileURL } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'editor-publication-eligibility-'));
const compiler = createRequire(import.meta.url).resolve('typescript/lib/tsc.js');
execFileSync(process.execPath, [compiler, 'lib/editor-publication-eligibility.ts',
 '--target', 'ES2022', '--module', 'commonjs', '--strict', '--skipLibCheck',
 '--outDir', tmp], { cwd: root });
const { default: lib } = await import(pathToFileURL(path.join(tmp, 'editor-publication-eligibility.js')).href);
after(() => fs.rmSync(tmp, { recursive: true, force: true }));

const block = (id, overrides = {}) => ({
 id, kind: 'kpi', title: 'Recebidas', x: 0, y: 0, w: 3, h: 2,
 source: 'listar_filas', metric: 'received', chartOrientation: 'vertical', text: '',
 ...overrides,
});
const textBlock = (id, overrides = {}) => block(id, {
 kind: 'text', title: 'Nota', source: null, metric: '', text: 'Análise da operação',
 ...overrides,
});
const approvedText = [{ kind: 'text', source: null, dataMode: 'static' }];
const approvedQueue = [{ kind: 'kpi', source: 'listar_filas', dataMode: 'latest_snapshot' }];
const codes = result => result.issues.map(item => item.code);

test('production has no homologated published renderers or accidental publish unlock', () => {
 assert.deepEqual(lib.HOMOLOGATED_PUBLICATION_RENDERERS, []);
 const result = lib.assessEditorPublication([textBlock('t1'), block('k1', { x: 4 })]);
 assert.equal(result.eligible, false);
 assert.equal(result.componentCount, 2);
 assert.equal(result.blockedComponents, 2);
 assert.deepEqual(codes(result), ['RENDERER_NOT_HOMOLOGATED', 'RENDERER_NOT_HOMOLOGATED']);
});

test('empty and malformed documents cannot be published', () => {
 assert.deepEqual(codes(lib.assessEditorPublication([])), ['EMPTY_DASHBOARD']);
 for (const invalid of [
  null, {}, '[]', [block('k', { extra: 'injected SQL' })],
  [block('k', { source: 'unknown' })],
  [block('k', { w: 100 })],
  [block('k'), block('k', { x: 4 })],
  [block('k'), block('other', { x: 2 })],
  [block('k', { queueConfig: { selection: {mode: 'selected', ids: []},
   sortBy: 'name', direction: 'asc', limit: 10 } })],
 ]) {
  const result = lib.assessEditorPublication(invalid);
  assert.equal(result.eligible, false);
  assert.deepEqual(codes(result), ['INVALID_LAYOUT']);
 }
});

test('one incomplete component blocks a dashboard with otherwise valid content', () => {
 const blocks = [textBlock('t1'), textBlock('t2', { x: 4, text: '  ' })];
 const result = lib.assessEditorPublication(blocks, approvedText);
 assert.equal(result.eligible, false);
 assert.equal(result.componentCount, 2);
 assert.equal(result.blockedComponents, 1);
 assert.equal(result.issues[0].blockId, 't2');
 assert.deepEqual(codes(result), ['EMPTY_TEXT']);
 assert.equal(blocks[1].text, '  ', 'validation must not mutate the draft');
});

test('titles and content require non-whitespace characters', () => {
 const result = lib.assessEditorPublication([textBlock('t1', { title: '   ', text: '' })], approvedText);
 assert.deepEqual(codes(result), ['EMPTY_TITLE', 'EMPTY_TEXT']);
 assert.equal(result.blockedComponents, 1);
});

test('an approved static text renderer can pass the pure contract when installed', () => {
 const result = lib.assessEditorPublication([textBlock('t1')], approvedText);
 assert.equal(result.eligible, true);
 assert.equal(result.blockedComponents, 0);
 assert.equal(result.issues.length, 0);
});

test('legacy queue metrics and unsupported chart kinds remain blocked', () => {
 assert.deepEqual(codes(lib.assessEditorPublication([
  block('k', { metric: 'tma' }),
 ], approvedQueue)), ['METRIC_NOT_HOMOLOGATED']);
 assert.deepEqual(codes(lib.assessEditorPublication([
  block('k', { kind: 'line' }),
 ], approvedQueue)), ['KIND_NOT_HOMOLOGATED']);
});

test('historical candidates are rejected even if a caller claims renderer approval', () => {
 const historical = block('k', { source: 'relatorio_chamadas', metric: 'quantidade_chamadas' });
 const result = lib.assessEditorPublication([historical], [
  { kind: 'kpi', source: 'relatorio_chamadas', dataMode: 'historical_interval' },
 ]);
 assert.equal(result.eligible, false);
 assert.deepEqual(codes(result), ['HISTORICAL_SOURCE_NOT_HOMOLOGATED']);
});

test('approval of a static or wrong renderer cannot authorize a queue snapshot', () => {
 const wrong = lib.assessEditorPublication([block('k')], approvedText);
 assert.deepEqual(codes(wrong), ['RENDERER_NOT_HOMOLOGATED']);
 const wrongMode = lib.assessEditorPublication([block('k')], [
  { kind: 'kpi', source: 'listar_filas', dataMode: 'historical_interval' },
 ]);
 assert.deepEqual(codes(wrongMode), ['RENDERER_NOT_HOMOLOGATED']);
 const simulatedFuture = lib.assessEditorPublication([block('k')], approvedQueue);
 assert.equal(simulatedFuture.eligible, true,
  'hypothetical approval models the contract but must never unlock current production');
});

test('queue V2 settings must be valid; empty metric explicitly shows all three metrics', () => {
 const queueConfig = { selection: { mode: 'selected', ids: [1, 3] },
  sortBy: 'answered', direction: 'desc', limit: 10 };
 const valid = lib.assessEditorPublication([
  block('k', { metric: '', queueConfig }),
 ], approvedQueue);
 assert.equal(valid.eligible, true);
 assert.equal(lib.assessEditorPublication([
  block('k', { metric: '', queueConfig: { ...queueConfig, limit: 100 } }),
 ], approvedQueue).eligible, false);
});

test('a mixed dashboard is never partly eligible', () => {
 const result = lib.assessEditorPublication([
  textBlock('t1'), block('k1', { x: 4, source: null, metric: '' }),
 ], approvedText);
 assert.equal(result.eligible, false);
 assert.equal(result.blockedComponents, 1);
 assert.deepEqual(codes(result), ['SOURCE_REQUIRED']);
});
