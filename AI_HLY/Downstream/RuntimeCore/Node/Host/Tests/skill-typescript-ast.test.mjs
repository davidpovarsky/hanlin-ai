import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { createRequire } from 'node:module';
import { test } from 'node:test';

const { analyzeTypeScriptSource } = await import(
    process.env.HANLIN_RUNTIME_HOST_STAGED_TESTS === '1'
        ? './Fixtures/hanlin_typescript_ast.mjs'
        : '../../../../AgentSkills/Analysis/Resources/hanlin_typescript_ast.mjs'
);

const ts = createRequire(import.meta.url)('typescript');

for (const [kind, source, reason] of [
    ['type-only', "import type T = require('fixture-module');\n", 'typeOnlyImportNotRuntimeRequirement'],
    ['runtime', "import T = require('fixture-module');\n", 'literalImportEqualsNotPackageResolution'],
]) {
    test(`Skill AST classifies ${kind} import-equals`, () => {
        const file = 'import-equals.ts';
        const report = analyzeTypeScriptSource(ts, { file, utf8: Buffer.from(source) });

        assert.equal(report.completion, 'complete');
        assert.equal(report.provenance.scanner, 'typescript.CompilerAPI/6.0.3');
        assert.equal(report.sourceSHA256, createHash('sha256').update(source).digest('hex'));
        assert.deepEqual(report.findings, [{
            kind: 'moduleReference', value: 'fixture-module', confidence: 'literalSyntax',
            source: { file, line: 1, utf8Column: 1, byteOffset: 0, byteLength: Buffer.byteLength(source) - 1 },
            reason,
        }]);
    });
}
