import assert from 'node:assert/strict';
import { parseCsv } from '../scripts/data.mjs';

assert.deepEqual(parseCsv('"a","b","c"\r\n"comma, yes",-1.2e-3,NA\r\n"a""b",0,TRUE\r\n'), [
  { a: 'comma, yes', b: -0.0012, c: null },
  { a: 'a"b', b: 0, c: true },
]);
assert.deepEqual(parseCsv('a,b\n"NA","1"'), [{ a: 'NA', b: '1' }]);
assert.deepEqual(parseCsv('a,b\n"multi\nline",2\n'), [{ a: 'multi\nline', b: 2 }]);
assert.throws(() => parseCsv('a,b\nx\n'), /column/);
assert.throws(() => parseCsv('a,b\n"unfinished'), /quoted/);
console.log('CSV transport and malformed-input checks passed.');
