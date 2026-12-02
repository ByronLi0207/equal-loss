import { copyFileSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { resolve, join } from 'node:path';
import { collectData, serializeData } from './data.mjs';

const lock = Object.fromEntries(readFileSync('environment.lock', 'utf8').trim().split('\n').map(line => line.split('=')));
if (process.versions.node !== lock.NODE) throw new Error(`Use Node.js ${lock.NODE} from environment.lock`);
const work = resolve('.work');
const temp = join(work, 'tmp');
mkdirSync(temp, { recursive: true });
const stage = mkdtempSync(join(work, 'run-'));
const validation = join(stage, 'validation');
const figures = join(stage, 'figures');
try {
  const result = spawnSync('Rscript', ['--vanilla', 'analysis/run.R', validation, figures, lock.R], {
    env: { ...process.env, TMPDIR: temp, LC_ALL: lock.LOCALE, TZ: lock.TIMEZONE },
    stdio: 'inherit',
  });
  if (result.error) throw result.error;
  if (result.status !== 0) throw new Error('R analysis failed');
  for (const figure of ['equal-loss.png', 'cover.png', 'rate-grid.png', 'refit.png']) {
    const header = readFileSync(join(figures, figure)).subarray(0, 8);
    if (!header.equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]))) throw new Error(`Invalid figure: ${figure}`);
  }
  const asset = join(stage, 'study-data.js');
  writeFileSync(asset, serializeData(collectData(validation)));
  for (const [from, to] of [[validation, 'validation'], [figures, 'validation']]) {
    mkdirSync(to, { recursive: true });
    for (const file of readdirSync(from)) copyFileSync(join(from, file), join(to, file));
  }
  copyFileSync(asset, 'docs/study-data.js');
  console.log('Rebuilt validation tables, figures and browser data.');
} finally {
  rmSync(stage, { recursive: true });
}
