import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import { collectData } from './data.mjs';
import lab from '../docs/lab.js';

const source = collectData('validation');
const browser = {};
runInNewContext(readFileSync('docs/study-data.js', 'utf8'), browser);
assert.deepEqual(JSON.parse(JSON.stringify(browser.EQUAL_LOSS_DATA)), source);
const equal = (actual, expected) => assert.ok(Math.abs(actual - expected) < 1e-11, `${actual} != ${expected}`);
const slice = (left, right) => ['overlap', 'rate', 'n'].every(key => left[key] === right[key]);
let states = 0;
for (const pair of source.paired) {
  const paired = lab.pairedFromCounts(pair);
  equal(paired.difference, pair.coverage_diff);
  equal(paired.mcse, pair.paired_mcse);
  let first;
  let second;
  for (const alignment of [pair.baseline, pair.comparison]) {
    const selection = { ...pair, alignment };
    const view = lab.summarize(source, selection);
    const row = source.coverage.find(row => slice(row, pair) && row.alignment === alignment);
    assert.deepEqual(view.active, row);
    equal(view.biasTotal, row.bias);
    equal(row.cover_count / row.replicates, row.coverage);
    if (alignment === pair.baseline) first = row;
    else second = row;
    for (const metric of ['coverage', 'normal_coverage', 'centered_coverage']) {
      const point = lab.plotPoints(source, { ...selection, metric }, alignment).find(point => point.n === pair.n);
      equal(point.value, row[metric]);
      states += 1;
    }
  }
  assert.equal(pair.both_covered + pair.baseline_only, first.cover_count);
  assert.equal(pair.both_covered + pair.comparison_only, second.cover_count);
  assert.equal(pair.both_covered + pair.baseline_only + pair.comparison_only + pair.neither_covered, pair.replicates);
}
for (const row of [...source.refit, ...source.refitPerturbed]) {
  equal(row.tie_count / row.reps_total, row.tie_rate);
  const paired = lab.pairedFromCounts({ baseline_only: row.u_only_covered,
    comparison_only: row.v_only_covered, replicates: row.reps_subset });
  equal(paired.difference, row.coverage_diff);
  equal(paired.mcse, row.paired_mcse);
  for (const name of ['u', 'v', 'correct']) equal(row[`cover_count_${name}`] / row.reps_subset, row[`coverage_${name}`]);
}
const report = [
  'All embedded browser data match the R validation CSVs cell for cell.',
  `Compared ${source.coverage.length} fixed-model rows, ${source.strata.length} signed contributions, and ${source.paired.length} paired contrasts.`,
  `Verified ${states} browser plot and comparison states against R output, including signed sums and coverage from hit counts.`,
  `Independently reconstructed paired errors for ${source.paired.length} fixed and ${source.refit.length + source.refitPerturbed.length} refit summaries.`,
].join('\n') + '\n';
writeFileSync('validation/browser-parity.txt', report);
process.stdout.write(report);
