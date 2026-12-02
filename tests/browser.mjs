import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const repo = fileURLToPath(new URL('../', import.meta.url));
const work = join(repo, '.work');
mkdirSync(work, { recursive: true });
const scratch = mkdtempSync(join(work, 'browser-'));
const chrome = process.env.CHROME_BIN || (process.platform === 'darwin'
  ? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome' : 'google-chrome');

function inspectPage() {
  const byId = id => document.getElementById(id);
  const text = id => byId(id).textContent;
  const select = (id, value) => {
    byId(id).value = value;
    byId(id).dispatchEvent(new Event('change', { bubbles: true }));
  };
  const settings = document.querySelector('.comparison-settings');
  const settingsInitiallyOpen = settings.open;
  settings.querySelector('summary').click();
  const settingsOpened = settings.open;
  const charts = {};
  for (const metric of ['coverage', 'normal_coverage', 'centered_coverage']) {
    select('metric', metric);
    charts[metric] = text('pair-readout');
  }
  const headline = text('hero-result');
  const coverageReadout = text('coverage-readout');
  select('refit-overlap', 'weak');
  const feasibleRefit = text('refit-rows');
  select('refit-n', '8000');
  const refit = text('refit-rows');
  const rows = globalThis.EQUAL_LOSS_DATA.refit;
  const isWeakEnd = row => row.overlap === 'weak' && row.n === 8000;
  const all = rows.find(row => isWeakEnd(row) && row.subset === 'all');
  const nearTieIndex = rows.findIndex(row => isWeakEnd(row) && row.subset === 'tie');
  const tie = rows[nearTieIndex];
  all.tie_count = 0;
  all.tie_rate = 0;
  tie.reps_subset = 0;
  select('refit-n', '8000');
  const sparseRefit = text('refit-ties');
  const nearTieCells = [...byId('refit-rows').querySelectorAll('td:last-child')].map(cell => cell.textContent);
  rows.splice(nearTieIndex, 1);
  select('refit-n', '8000');
  const missingTieRows = text('refit-rows');
  const output = {
    charts, headline, coverageReadout, refit, feasibleRefit, sparseRefit, nearTieCells, missingTieRows,
    settingsInitiallyOpen, settingsOpened,
    bodyWidth: document.documentElement.clientWidth,
    scrollWidth: document.documentElement.scrollWidth,
    error: text('data-error'),
  };
  const marker = document.createElement('meta');
  marker.name = 'browser-audit';
  marker.content = encodeURIComponent(JSON.stringify(output));
  document.head.append(marker);
}

try {
  const source = readFileSync(join(repo, 'docs', 'index.html'), 'utf8');
  const base = pathToFileURL(join(repo, 'docs')).href + '/';
  const page = source.replace('<head>', `<head><base href="${base}">`)
    .replace('</body>', `<script>window.addEventListener('load', ${inspectPage});</script></body>`);
  const fixture = join(scratch, 'page.html');
  writeFileSync(fixture, page);
  const result = spawnSync(chrome, ['--headless=new', '--disable-background-networking', '--disable-component-update',
    '--disable-extensions', '--disable-sync', '--no-first-run', '--no-default-browser-check',
    `--user-data-dir=${join(scratch, 'profile')}`, '--window-size=1280,1000', '--dump-dom', pathToFileURL(fixture).href],
  { encoding: 'utf8', timeout: 20000, env: { ...process.env, TMPDIR: scratch } });
  if (result.error) throw result.error;
  assert.equal(result.status, 0);
  const marker = /<meta name="browser-audit" content="([^"]+)">/.exec(result.stdout);
  assert.ok(marker, 'Browser did not complete the page checks.');
  const output = JSON.parse(decodeURIComponent(marker[1]));
  assert.equal(output.error, '');
  assert.equal(output.headline, '95.25% versus 1.00%');
  assert.equal(output.settingsInitiallyOpen, false);
  assert.equal(output.settingsOpened, true);
  assert.doesNotMatch(output.coverageReadout, /At 4,000 observations/i);
  assert.match(output.charts.coverage, /Wald difference.*94\.25 pp.*0\.34 pp/);
  assert.match(output.charts.normal_coverage, /Normal.reference difference/i);
  assert.doesNotMatch(output.charts.normal_coverage, /Monte Carlo SE/i);
  assert.match(output.charts.centered_coverage, /Recentered difference.*[−-]0\.25 pp.*Monte Carlo SE/i);
  assert.match(output.refit, /0\/6,000 hits.*Wilson upper 0\.064%/);
  assert.match(output.feasibleRefit, /estimated first-order SE94\.93%/);
  assert.match(output.sparseRefit, /0 of 6,000 replicates/);
  assert.ok(output.nearTieCells.length > 0 && output.nearTieCells.every(cell => cell === '—'));
  assert.match(output.missingTieRows, /0\/6,000 hits.*Wilson upper 0\.064%/);
  assert.equal(output.bodyWidth, output.scrollWidth);
  console.log('Headless browser checked all coverage metrics, settings, estimated SE, zero hits and sparse refits.');
} finally {
  rmSync(scratch, { recursive: true, force: true });
}
