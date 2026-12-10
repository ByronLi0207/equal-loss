import assert from 'node:assert/strict';
import { parseCsv, parseRuntimeLock } from '../scripts/data.mjs';

assert.deepEqual(parseCsv('"a","b","c"\r\n"comma, yes",-1.2e-3,NA\r\n"a""b",0,TRUE\r\n'), [
  { a: 'comma, yes', b: -0.0012, c: null },
  { a: 'a"b', b: 0, c: true },
]);
assert.deepEqual(parseCsv('a,b\n"NA","1"'), [{ a: 'NA', b: '1' }]);
assert.deepEqual(parseCsv('\uFEFF"a",b\r\n1,2\r\n'), [{ a: 1, b: 2 }], 'A UTF-8 BOM should not become part of the first column name');
assert.deepEqual(parseCsv('a,b\n"multi\nline",2\n'), [{ a: 'multi\nline', b: 2 }]);
assert.throws(() => parseCsv('a,b\nx\n'), /column/);
assert.throws(() => parseCsv('a,b\n"unfinished'), /quoted/);
console.log('CSV transport and malformed-input checks passed.');

const expectedLock = { R: '4.5.2', NODE_MIN_MAJOR: '24', LOCALE: 'C', TIMEZONE: 'UTC' };
const lockEntries = Object.entries(expectedLock).map(([key, value]) => `${key}=${value}`);
for (const newline of ['\n', '\r\n']) {
  assert.deepEqual(parseRuntimeLock(lockEntries.join(newline) + newline), expectedLock);
}
assert.throws(() => parseRuntimeLock('R 4.5.2\n'), /lock entry/i);
console.log('Runtime lock checks passed for LF and CRLF.');
