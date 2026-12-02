import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { EventEmitter } from 'node:events';
import { mkdirSync, mkdtempSync, rmSync } from 'node:fs';
import { join } from 'node:path';
import { setTimeout as pause } from 'node:timers/promises';
import { fileURLToPath, pathToFileURL } from 'node:url';

const repo = fileURLToPath(new URL('../', import.meta.url));
const work = join(repo, '.work');
mkdirSync(work, { recursive: true });
const scratch = mkdtempSync(join(work, 'browser-'));
const chrome = process.env.CHROME_BIN || (process.platform === 'darwin'
  ? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome' : 'google-chrome');

function launchChrome() {
  const child = spawn(chrome, ['--headless=new', '--disable-background-networking', '--disable-component-update',
    '--disable-extensions', '--disable-sync', '--no-first-run', '--no-default-browser-check',
    `--user-data-dir=${join(scratch, 'profile')}`, '--window-size=1280,1000', '--remote-debugging-pipe', 'about:blank'],
  { stdio: ['ignore', 'ignore', 'pipe', 'pipe', 'pipe'], env: { ...process.env, TMPDIR: scratch } });
  const commands = new Map();
  const events = new EventEmitter();
  let nextId = 0;
  let buffer = '';
  let stderr = '';
  let pipeError = '';
  let lastMethod = '';
  let stopped = false;
  const exited = new Promise(resolve => {
    child.once('error', error => resolve(`Could not start ${chrome}: ${error.message}`));
    child.once('close', (status, signal) => {
      stopped = true;
      resolve(`Chrome exited before completing page checks (${signal ?? `status ${status}`}).`);
    });
  });
  child.stderr.setEncoding('utf8').on('data', chunk => { stderr = (stderr + chunk).slice(-6000); });
  for (const stream of [child.stdio[3], child.stdio[4]]) {
    stream.on('error', error => { pipeError = error.message; });
  }
  child.stdio[4].setEncoding('utf8').on('data', chunk => {
    const messages = (buffer + chunk).split('\0');
    buffer = messages.pop();
    for (const message of messages) {
      const { id, method, params, result, error } = JSON.parse(message);
      if (method) events.emit(method, params);
      if (commands.has(id)) {
        const { resolve, reject } = commands.get(id);
        commands.delete(id);
        if (error) reject(new Error(error.message));
        else resolve(result);
      }
    }
  });
  return {
    events, exited,
    diagnostics: () => [`Last DevTools command: ${lastMethod}`, pipeError, stderr.trim()].filter(Boolean).join('\n'),
    send(method, params = {}, sessionId) {
      const id = ++nextId;
      const reply = Promise.withResolvers();
      lastMethod = method;
      commands.set(id, reply);
      child.stdio[3].write(JSON.stringify({ id, method, params, sessionId }) + '\0');
      return reply.promise;
    },
    async close() {
      if (stopped) return;
      this.send('Browser.close').catch(() => {});
      await Promise.race([exited, pause(1000, undefined, { ref: false })]);
      if (!stopped) {
        child.kill('SIGKILL');
        child.stdio.forEach(stream => stream?.destroy());
      }
      await exited;
    },
  };
}

function inspectPage() {
  const byId = id => document.getElementById(id);
  const text = id => byId(id).textContent;
  const select = (id, value) => {
    byId(id).value = value;
    byId(id).dispatchEvent(new Event('change', { bubbles: true }));
  };
  const resizeSample = index => {
    byId('sample-size').value = index;
    byId('sample-size').dispatchEvent(new Event('input', { bubbles: true }));
  };
  const tableCell = label => [...byId('precision-rows').rows]
    .find(row => row.cells[0].textContent === label).cells[2].textContent;
  const pageErrors = [];
  window.addEventListener('error', event => pageErrors.push(event.message));
  const defaultReadoutClass = byId('coverage-readout').className;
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
  const dynamicReadoutClass = byId('coverage-readout').className;
  resizeSample(byId('sample-size').max);
  select('metric', 'normal_coverage');
  const smallReference = text('coverage-readout');
  select('overlap', 'weak');
  const tinyReference = text('coverage-readout');
  select('metric', 'coverage');
  const zeroHits = tableCell('Simulated Wald coverage');
  const zeroReadout = text('coverage-readout');
  const selectedSizes = globalThis.EQUAL_LOSS_DATA.coverage;
  const index = selectedSizes.findIndex(row => (
    row.overlap === 'weak' && row.rate === 'fixed' && row.n === 4000 && row.alignment === 'reinforcing'
  ));
  const missing = selectedSizes.splice(index, 1)[0];
  resizeSample(Number(byId('sample-size').max) - 1);
  const invalidFixed = () => ({
    message: byId('fixed-error')?.textContent,
    role: byId('fixed-error')?.getAttribute('role'),
    plotVisible: Boolean(byId('coverage-plot').getClientRects().length),
    precisionVisible: Boolean(byId('precision-rows').getClientRects().length),
    biasVisible: Boolean(byId('strata').getClientRects().length),
  });
  const missingFixed = invalidFixed();
  selectedSizes.splice(index, 0, missing);
  const normalValue = missing.normal_coverage;
  missing.normal_coverage = null;
  select('metric', 'normal_coverage');
  const corruptFixed = invalidFixed();
  select('overlap', 'good');
  const recoveredFixed = { ...invalidFixed(), readout: text('coverage-readout') };
  missing.normal_coverage = normalValue;
  select('refit-overlap', 'weak');
  const feasibleRefit = text('refit-rows');
  const independent = byId('refit-independent');
  const independentInitiallyOpen = independent?.open;
  independent?.querySelector('summary').click();
  const independentRefit = {
    initiallyOpen: independentInitiallyOpen,
    opened: independent?.open,
    hidden: independent?.hidden,
    losses: byId('independent-losses')?.textContent,
    gates: byId('independent-gates')?.textContent,
    rows: byId('independent-rows')?.textContent,
  };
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
  return {
    charts, headline, coverageReadout, refit, feasibleRefit, sparseRefit, nearTieCells, missingTieRows, independentRefit,
    settingsInitiallyOpen, settingsOpened, defaultReadoutClass, dynamicReadoutClass, smallReference, tinyReference,
    zeroHits, zeroReadout, missingFixed, corruptFixed, recoveredFixed, pageErrors,
    bodyWidth: document.documentElement.clientWidth,
    scrollWidth: document.documentElement.scrollWidth,
    error: text('data-error'),
  };
}

async function inspectChrome(browser) {
  const { product } = await browser.send('Browser.getVersion');
  const { targetId } = await browser.send('Target.createTarget', { url: 'about:blank' });
  const { sessionId } = await browser.send('Target.attachToTarget', { targetId, flatten: true });
  const send = (method, params) => browser.send(method, params, sessionId);
  const exceptions = [];
  browser.events.on('Runtime.exceptionThrown', ({ exceptionDetails: { exception, text } }) => {
    exceptions.push(exception?.description ?? text);
  });
  await send('Runtime.enable');
  await send('Page.enable');
  await send('Page.setLifecycleEventsEnabled', { enabled: true });
  const load = Promise.withResolvers();
  const loaded = new Set();
  let pageLoader;
  const watchLoad = ({ name, loaderId }) => {
    if (name !== 'load') return;
    loaded.add(loaderId);
    if (loaderId === pageLoader) load.resolve();
  };
  browser.events.on('Page.lifecycleEvent', watchLoad);
  const pageUrl = pathToFileURL(join(repo, 'docs', 'index.html')).href;
  const navigation = await send('Page.navigate', { url: pageUrl });
  assert.ok(!navigation.errorText, `Chrome could not load ${pageUrl}: ${navigation.errorText}`);
  pageLoader = navigation.loaderId;
  if (!loaded.has(pageLoader)) await load.promise;
  browser.events.off('Page.lifecycleEvent', watchLoad);

  async function evaluate(expression) {
    const { result, exceptionDetails } = await send('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true });
    if (exceptionDetails) throw new Error(exceptionDetails.exception?.description ?? exceptionDetails.text);
    return result.value;
  }
  const output = await evaluate(`(${inspectPage})()`);
  await send('Emulation.setDeviceMetricsOverride', { width: 400, height: 850, deviceScaleFactor: 1, mobile: true });
  const mobile = await evaluate(`new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(() => {
    const plot = document.getElementById('coverage-plot');
    resolve({ bodyWidth: document.documentElement.clientWidth, scrollWidth: document.documentElement.scrollWidth,
      plotWidth: plot.clientWidth, viewBoxWidth: plot.viewBox.baseVal.width });
  })))`);
  return { output, mobile, product, exceptions };
}

const browser = launchChrome();
let timeout;
let audit;
try {
  audit = await Promise.race([
    inspectChrome(browser),
    browser.exited.then(reason => { throw new Error(reason); }),
    new Promise((_, reject) => {
      timeout = setTimeout(() => reject(new Error('Chrome did not finish the page checks within 30 seconds.')), 30000);
    }),
  ]);
} catch (error) {
  throw new Error([error.message, `Chrome binary: ${chrome}`, browser.diagnostics()].filter(Boolean).join('\n'), { cause: error });
} finally {
  clearTimeout(timeout);
  await browser.close();
  rmSync(scratch, { recursive: true, force: true });
}

const { output, mobile, exceptions, product } = audit;
assert.equal(output.error, '');
assert.equal(output.headline, '95.25% versus 1.00%');
assert.equal(output.settingsInitiallyOpen, false);
assert.equal(output.settingsOpened, true);
assert.doesNotMatch(output.coverageReadout, /At 4,000 observations/i);
assert.match(output.charts.coverage, /Wald difference.*94\.25 pp.*0\.34 pp/);
assert.match(output.charts.normal_coverage, /Normal.reference difference/i);
assert.doesNotMatch(output.charts.normal_coverage, /Monte Carlo SE/i);
assert.match(output.charts.centered_coverage, /Recentered difference.*[−-]0\.25 pp.*Monte Carlo SE/i);
assert.deepEqual({
  smallReferenceIsPositive: /0\.00164%/.test(output.smallReference),
  tinyReferenceIsPositive: /3\.65e-13%/.test(output.tinyReference),
  zeroHitsHasWilson: /0\/6,000 hits.*Wilson upper 0\.064%/.test(output.zeroHits),
  zeroReadoutHasWilson: /0\/6,000 hits.*Wilson upper 0\.064%/.test(output.zeroReadout),
  missingFixedHasAlert: output.missingFixed.role === 'alert' && /4,000 observations.*weaker overlap/i.test(output.missingFixed.message),
  missingFixedHidesPriorResults: !output.missingFixed.plotVisible && !output.missingFixed.precisionVisible && !output.missingFixed.biasVisible,
  corruptFixedHasAlert: output.corruptFixed.role === 'alert' && /4,000 observations.*weaker overlap/i.test(output.corruptFixed.message),
  corruptFixedHidesPriorResults: !output.corruptFixed.plotVisible,
  recovers: output.recoveredFixed.plotVisible && output.recoveredFixed.precisionVisible && output.recoveredFixed.biasVisible
    && /95\.00%.*0\.91%/.test(output.recoveredFixed.readout),
  noUncaughtError: output.pageErrors.length === 0,
  noDefaultEcho: /visually-hidden/.test(output.defaultReadoutClass) && !/visually-hidden/.test(output.dynamicReadoutClass),
}, {
  smallReferenceIsPositive: true, tinyReferenceIsPositive: true, zeroHitsHasWilson: true, zeroReadoutHasWilson: true,
  missingFixedHasAlert: true, missingFixedHidesPriorResults: true, corruptFixedHasAlert: true, corruptFixedHidesPriorResults: true,
  recovers: true, noUncaughtError: true, noDefaultEcho: true,
}, JSON.stringify({ smallReference: output.smallReference, tinyReference: output.tinyReference,
  zeroHits: output.zeroHits, missingFixed: output.missingFixed, pageErrors: output.pageErrors }));
assert.match(output.refit, /0\/6,000 hits.*Wilson upper 0\.064%/);
assert.match(output.feasibleRefit, /estimated first-order SE94\.93%/);
assert.match(output.feasibleRefit, /fitted q\(U\)94\.67%/);
assert.equal(output.independentRefit.hidden, false);
assert.equal(output.independentRefit.initiallyOpen, false);
assert.equal(output.independentRefit.opened, true);
assert.match(output.independentRefit.losses, /MSE 1\.0213.*Brier score 0\.2100/);
assert.match(output.independentRefit.gates, /1,755 of 6,000.*48\.72%.*42\.70%/);
assert.match(output.independentRefit.rows, /94\.97%95\.10%/);
assert.match(output.independentRefit.rows, /0\/1,755 hits.*95% Wilson upper 0\.218%/);
assert.match(output.sparseRefit, /0 of 6,000 replicates/);
assert.ok(output.nearTieCells.length > 0 && output.nearTieCells.every(cell => cell === '—'));
assert.match(output.missingTieRows, /0\/6,000 hits.*Wilson upper 0\.064%/);
assert.equal(output.bodyWidth, output.scrollWidth);
assert.deepEqual(exceptions, []);
assert.equal(mobile.bodyWidth, 400);
assert.equal(mobile.bodyWidth, mobile.scrollWidth);
assert.ok(mobile.plotWidth > 0);
assert.equal(mobile.plotWidth, mobile.viewBoxWidth);
console.log(`${product} checked fixed-model coverage, error recovery, refitted coverage and the 400 px layout.`);
