import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { readCsv } from '../scripts/data.mjs';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright-core');
const article = new URL('../docs/index.html', import.meta.url).href;
const browser = await chromium.launch({ channel: 'chrome' });

async function checkFavicon(page) {
  const icon = page.locator('head link[rel~="icon"]');
  assert.equal(await icon.count(), 1, 'The page should declare a favicon');
  assert.ok(await icon.evaluate(async link => {
    const image = new Image();
    image.src = link.href;
    await image.decode();
    return image.naturalWidth > 0 && image.naturalHeight > 0;
  }), 'Chrome should be able to load and decode the favicon');
}

async function checkCoverageTargetLayering(page) {
  const { maxGap, aboveCurves } = await page.locator('#plot-drawing').evaluate(drawing => {
    const target = [...drawing.querySelectorAll('path[d*="H"][stroke-dasharray]')].at(-1);
    const curves = [...drawing.querySelectorAll('polyline')];
    const targetY = target.getBBox().y;
    return {
      maxGap: Math.max(...Array.from(curves[0].points, point => Math.abs(point.y - targetY))),
      aboveCurves: curves.every(curve => curve.compareDocumentPosition(target) & Node.DOCUMENT_POSITION_FOLLOWING),
    };
  });
  assert.ok(maxGap < 0.001, 'The Cancelling normal reference should sit at the 95% target');
  assert.ok(aboveCurves, 'The dashed 95% target should be drawn above both coverage curves');
}

async function checkCoverageTargetLabel(page) {
  const labels = await page.locator('#coverage-plot .endpoint').allTextContents();
  assert.ok(labels.includes('95% target'), 'The chart should label the reference line 95% target');
}

try {
  const page = await browser.newPage();
  page.setDefaultTimeout(5000);
  await page.goto(article);
  await checkCoverageTargetLabel(page);
  await checkFavicon(page);

  const readout = page.locator('#coverage-readout');
  await page.getByRole('slider', { name: 'Sample size' }).press('ArrowLeft');
  assert.equal(await page.locator('#sample-size-value').textContent(), '2,000');
  assert.match(await page.locator('#plot-title').textContent(), /^At 2,000 observations,/);
  const betterOverlap = await readout.textContent();
  await page.locator('#overlap').selectOption('weak');
  const weakerOverlap = await readout.textContent();
  assert.notEqual(weakerOverlap, betterOverlap, 'Changing overlap should update the coverage readout');
  await page.locator('#rate').selectOption('critical');
  assert.notEqual(await readout.textContent(), weakerOverlap, 'Changing rate should update the coverage readout');

  const plotOptions = page.locator('#plot-options summary');
  const plotSubtitle = page.locator('#coverage-subtitle');
  assert.equal(await plotOptions.textContent(), 'Plot options');
  assert.match(await plotSubtitle.textContent(), /^Wald coverage · reinforcing errors/);
  await plotOptions.click();
  await page.locator('#comparison').selectOption('partial');
  await page.locator('#metric').selectOption('normal_coverage');
  await plotOptions.click();
  assert.equal(await plotOptions.textContent(), 'Plot options');
  assert.match(await plotSubtitle.textContent(), /^Normal reference · partially cancelling errors/);
  assert.ok(await plotSubtitle.isVisible());
  await checkCoverageTargetLayering(page);

  const [download] = await Promise.all([
    page.waitForEvent('download'),
    page.getByRole('link', { name: 'Coverage CSV', exact: true }).click(),
  ]);
  assert.equal(download.suggestedFilename(), 'fixed_coverage.csv');
  assert.deepEqual(readCsv(await download.path()), readCsv(new URL('../validation/fixed_coverage.csv', import.meta.url)));

  const phone = await browser.newPage({ viewport: { width: 390, height: 844 }, isMobile: true, hasTouch: true });
  phone.setDefaultTimeout(5000);
  await phone.goto(article);
  await phone.locator('#coverage-plot').waitFor();
  await checkCoverageTargetLabel(phone);
  const widths = await phone.evaluate(() => [document.documentElement.clientWidth, document.documentElement.scrollWidth]);
  assert.deepEqual(widths, [390, 390], 'The page should fit a 390 px viewport without horizontal scrolling');

  console.log(`Chrome ${browser.version()} checked the coverage target, favicon, control updates, CSV download and 390 px layout.`);
} finally {
  await browser.close();
}
