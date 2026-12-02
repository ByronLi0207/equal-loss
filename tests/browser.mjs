import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { EventEmitter } from 'node:events';
import { mkdirSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { join } from 'node:path';
import { setTimeout as pause } from 'node:timers/promises';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { parseCsv, readCsv } from '../scripts/data.mjs';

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
  const isVisible = id => (
    byId(id).checkVisibility() && !byId(id).closest('details:not([open])')
  );
  const scenarioControlsVisible = ['sample-size', 'overlap', 'rate'].every(isVisible);
  const compactCurves = ['comparison', 'metric'].every(id => !isVisible(id));
  const initialPlotSettings = byId('plot-options').querySelector('summary').innerText;
  byId('plot-options')?.querySelector('summary').click();
  const curveControlsOpen = ['comparison', 'metric'].every(isVisible);
  const lead = [...document.querySelectorAll('main > p:not(.byline):not([hidden])')];
  const introduction = lead.map(p => p.textContent).join(' ');
  const figureCaption = document.querySelector('#fixed figcaption').textContent;
  const xAxisLabel = text('x-axis-label');
  const plotDescription = text('plot-desc');
  select('overlap', 'weak');
  select('rate', 'faster');
  const precisionRows = [...byId('precision-rows').rows];
  const currentCoverage = globalThis.EQUAL_LOSS_DATA.coverage.find(row => (
    row.overlap === 'weak' && row.rate === 'faster' && row.n === 4000 && row.alignment === 'reinforcing'
  ));
  const changedPrecision = {
    context: text('precision-context'),
    description: text('precision-description'),
    mse: precisionRows.find(row => row.cells[0].textContent.includes('MSE')).cells[2].textContent,
    brier: precisionRows.find(row => row.cells[0].textContent.includes('Brier score')).cells[2].textContent,
    expectedMse: currentCoverage.mse.toFixed(4),
    expectedBrier: currentCoverage.brier.toFixed(4),
  };
  select('rate', 'fixed');
  select('overlap', 'good');
  const charts = {};
  for (const metric of ['coverage', 'normal_coverage', 'centered_coverage']) {
    select('metric', metric);
    charts[metric] = text('pair-readout');
  }
  select('comparison', 'partial');
  const partialContrast = text('pair-readout');
  const partialPlotSettings = byId('plot-options').querySelector('summary').innerText;
  select('comparison', 'reinforcing');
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
    measureVisible: isVisible('coverage-subtitle'),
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
  const baselineSeedCaption = text('refit-caption');
  const baselineTieRate = text('refit-ties');
  const sensitivitySeedNote = text('sensitivity-draws');
  const sensitivityAtBaseline = [...byId('sensitivity-rows').rows].find(row => (
    row.cells[0].textContent === '2,000' && row.cells[1].textContent === '0.005'
  )).cells[2].textContent;
  const rows = globalThis.EQUAL_LOSS_DATA.refit;
  const baseline = rows.find(row => row.overlap === 'good' && row.n === 4000 && row.subset === 'all');
  const contrastText = () => [...byId('refit-rows').rows].filter(row => (
    /^(Coverage gap|Paired gap Monte Carlo SE)/.test(row.cells[0].textContent)
  )).map(row => row.cells[1].textContent);
  const originalContrast = contrastText();
  const { coverage_diff: coverageDiff, paired_mcse: pairedMcse } = baseline;
  baseline.coverage_diff = 0.01;
  baseline.paired_mcse = 0.01;
  select('refit-n', '4000');
  const contrastWithCorruptFields = contrastText();
  baseline.coverage_diff = coverageDiff;
  baseline.paired_mcse = pairedMcse;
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
  const isWeakEnd = row => row.overlap === 'weak' && row.n === 8000;
  const all = rows.find(row => isWeakEnd(row) && row.subset === 'all');
  const originalCount = all.cover_count_u;
  all.cover_count_u = all.reps_subset + 1;
  select('refit-n', '8000');
  const refitState = () => ({
    alert: byId('refit-error')?.textContent,
    alertRole: byId('refit-error')?.getAttribute('role'),
    alertHidden: byId('refit-error')?.hidden,
    rowsVisible: Boolean(byId('refit-rows').getClientRects().length),
    titleVisible: Boolean(byId('refit-ties').getClientRects().length),
    title: text('refit-ties'),
    sensitivityAvailable: !byId('refit-sensitivity').hidden,
    fixedPlotVisible: Boolean(byId('coverage-plot').getClientRects().length),
  });
  const badRefit = refitState();
  select('refit-overlap', 'good');
  const recoveredRefit = refitState();
  all.cover_count_u = originalCount;
  select('refit-overlap', 'weak');
  const refit = text('refit-rows');
  const nearTieIndex = rows.findIndex(row => isWeakEnd(row) && row.subset === 'tie');
  const [tie] = rows.splice(nearTieIndex, 1);
  select('refit-n', '8000');
  const missingNonemptyTie = refitState();
  rows.splice(nearTieIndex, 0, tie);
  select('refit-n', '8000');
  const recoveredTie = refitState();
  all.tie_count = 0;
  all.tie_rate = 0;
  tie.reps_subset = 0;
  select('refit-n', '8000');
  const sparseRefit = text('refit-ties');
  const nearTieCells = [...byId('refit-rows').querySelectorAll('td:last-child')].map(cell => cell.textContent);
  rows.splice(nearTieIndex, 1);
  select('refit-n', '8000');
  const missingTieRows = text('refit-rows');
  byId('plot-options').open = false;
  return {
    charts, headline, coverageReadout, refit, feasibleRefit, sparseRefit, nearTieCells, missingTieRows, independentRefit,
    introduction, leadParagraphCount: lead.length, figureCaption, xAxisLabel, plotDescription,
    scenarioControlsVisible, compactCurves, curveControlsOpen, initialPlotSettings, partialContrast, partialPlotSettings,
    defaultReadoutClass, dynamicReadoutClass, smallReference, tinyReference,
    zeroHits, zeroReadout, missingFixed, corruptFixed, recoveredFixed, pageErrors,
    badRefit, recoveredRefit, baselineSeedCaption, baselineTieRate, sensitivitySeedNote, sensitivityAtBaseline,
    changedPrecision, originalContrast, contrastWithCorruptFields, missingNonemptyTie, recoveredTie,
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

  async function evaluate(expression, userGesture = false) {
    const { result, exceptionDetails } = await send('Runtime.evaluate', {
      expression, returnByValue: true, awaitPromise: true, userGesture,
    });
    if (exceptionDetails) throw new Error(exceptionDetails.exception?.description ?? exceptionDetails.text);
    return result.value;
  }

  const downloadPath = join(scratch, 'downloads');
  mkdirSync(downloadPath);
  await browser.send('Browser.setDownloadBehavior', { behavior: 'allow', downloadPath, eventsEnabled: true });
  for (const [id, file] of [['download-fixed', 'fixed_coverage.csv'], ['download-paired', 'fixed_pairs.csv'],
    ['download-strata', 'fixed_strata.csv']]) {
    const download = Promise.withResolvers();
    let guid;
    const onStart = event => {
      guid = event.guid;
      if (event.suggestedFilename !== file) download.reject(new Error(`Unexpected download ${event.suggestedFilename}`));
    };
    const onProgress = event => {
      if (event.guid !== guid) return;
      if (event.state === 'completed') download.resolve();
      if (event.state === 'canceled') download.reject(new Error(`Chrome canceled ${file}`));
    };
    browser.events.on('Browser.downloadWillBegin', onStart);
    browser.events.on('Browser.downloadProgress', onProgress);
    assert.equal(await evaluate(`(() => {
      const link = document.getElementById(${JSON.stringify(id)});
      if (!link.closest('figcaption') || !link.href.startsWith('blob:')) return null;
      link.click();
      return link.download;
    })()`, true), file);
    await download.promise;
    browser.events.off('Browser.downloadWillBegin', onStart);
    browser.events.off('Browser.downloadProgress', onProgress);
    const downloaded = parseCsv(readFileSync(join(downloadPath, file), 'utf8'));
    assert.deepEqual(downloaded, readCsv(join(repo, 'validation', file)));
  }

  const output = await evaluate(`(${inspectPage})()`);
  await send('Emulation.setDeviceMetricsOverride', { width: 400, height: 850, deviceScaleFactor: 1, mobile: true });
  const mobile = await evaluate(`new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(() => {
    const plot = document.getElementById('coverage-plot');
    const axis = document.getElementById('x-axis-label');
    const bounds = axis?.getBBox();
    resolve({ bodyWidth: document.documentElement.clientWidth, scrollWidth: document.documentElement.scrollWidth,
      plotWidth: plot.clientWidth, viewBoxWidth: plot.viewBox.baseVal.width, xAxisLabel: axis?.textContent,
      axisFits: Boolean(bounds && bounds.x >= 0 && bounds.x + bounds.width <= plot.viewBox.baseVal.width) });
  })))`);
  const { root } = await send('DOM.getDocument');
  const { nodeId } = await send('DOM.querySelector', { nodeId: root.nodeId, selector: '#coverage-plot' });
  const { nodes: [accessiblePlot] } = await send('Accessibility.getPartialAXTree', { nodeId, fetchRelatives: false });
  return { output, mobile, product, exceptions, accessiblePlot };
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

const { output, mobile, exceptions, product, accessiblePlot } = audit;
assert.equal(output.error, '');
assert.equal(output.headline, '95.25% versus 1.00%');
assert.equal(output.xAxisLabel, 'Sample size (log₂ scale)');
assert.match(output.plotDescription, /base-two logarithmic scale/);
assert.match(output.introduction, /augmented inverse probability weighting \(AIPW\)/i);
assert.match(output.introduction, /better overlap and fixed errors/i);
assert.deepEqual({
  leadParagraphs: output.leadParagraphCount,
  exposesCurrentSettings: /Wald coverage.*reinforcing errors/i.test(output.initialPlotSettings),
  updatesCurrentSettings: /Oracle recentering.*partially cancelling errors/i.test(output.partialPlotSettings),
  namesDefaultContrast: /cancelling − reinforcing/i.test(output.charts.coverage),
  namesPartialContrast: /cancelling − partially cancelling/i.test(output.partialContrast),
}, {
  leadParagraphs: 1, exposesCurrentSettings: true, updatesCurrentSettings: true,
  namesDefaultContrast: true, namesPartialContrast: true,
}, JSON.stringify({ settings: output.initialPlotSettings, wald: output.charts.coverage, partial: output.partialContrast }));
assert.match(output.figureCaption, /simulated average treatment effect is 1\.000\./i);
assert.match(output.figureCaption, /dashed line marks the nominal 95% coverage level\./i);
assert.deepEqual(output.originalContrast, ['63.47 pp', '0.71 pp']);
assert.deepEqual({
  selectedLosses: /4,000 observations.*Weaker.*Faster/.test(output.changedPrecision.context)
    && output.changedPrecision.mse === output.changedPrecision.expectedMse
    && output.changedPrecision.brier === output.changedPrecision.expectedBrier
    && !/1\.1225|0\.1642/.test(output.changedPrecision.description),
  contrastFromCounts: output.originalContrast.join('|') === output.contrastWithCorruptFields.join('|'),
  missingPositiveTie: output.missingNonemptyTie.alertRole === 'alert' && !output.missingNonemptyTie.alertHidden
    && !output.missingNonemptyTie.rowsVisible && !output.missingNonemptyTie.titleVisible,
  tieRecovers: output.recoveredTie.alertHidden && output.recoveredTie.rowsVisible && output.recoveredTie.titleVisible,
  compactSecondaryChoices: output.compactCurves && output.curveControlsOpen,
}, {
  selectedLosses: true, contrastFromCounts: true, missingPositiveTie: true, tieRecovers: true, compactSecondaryChoices: true,
}, JSON.stringify({ precision: output.changedPrecision, originalContrast: output.originalContrast,
  contrastWithCorruptFields: output.contrastWithCorruptFields, missingNonemptyTie: output.missingNonemptyTie }));
assert.deepEqual({
  scopedAlert: output.badRefit.alertRole === 'alert' && !output.badRefit.alertHidden
    && /8,000 observations.*weaker overlap/i.test(output.badRefit.alert),
  noPriorTable: !output.badRefit.rowsVisible && !output.badRefit.titleVisible && output.badRefit.title === '',
  didRecover: output.recoveredRefit.rowsVisible && output.recoveredRefit.titleVisible && output.recoveredRefit.alertHidden,
  independentViewAvailable: output.badRefit.sensitivityAvailable && output.badRefit.fixedPlotVisible,
  noUnhandledError: output.pageErrors.length === 0,
  scenarioControlsVisible: output.scenarioControlsVisible,
}, {
  scopedAlert: true, noPriorTable: true, didRecover: true, independentViewAvailable: true, noUnhandledError: true,
  scenarioControlsVisible: true,
}, JSON.stringify(output.badRefit));
assert.match(output.baselineSeedCaption, /4,000 observations.*seed 20261203/);
assert.match(output.baselineTieRate, /60\.85%/);
assert.match(output.sensitivitySeedNote, /own simulation draws \(seed 20261204\)/);
assert.match(output.sensitivityAtBaseline, /59\.75%/);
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
  missingFixedHidesPriorResults: !output.missingFixed.plotVisible && !output.missingFixed.measureVisible
    && !output.missingFixed.precisionVisible && !output.missingFixed.biasVisible,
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
assert.equal(mobile.xAxisLabel, 'Sample size (log₂ scale)');
assert.equal(mobile.axisFits, true);
assert.match(accessiblePlot.description.value, /base-two logarithmic scale/);
console.log(`${product} checked fixed and refitted coverage, recovery, figure CSV downloads and the 400 px layout.`);
