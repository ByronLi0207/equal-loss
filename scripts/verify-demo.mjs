import assert from 'node:assert/strict';
import { readFileSync, writeFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import { collectData, readCsv } from './data.mjs';
import lab from '../docs/lab.js';

const source = collectData('validation');
const browser = {};
runInNewContext(readFileSync('docs/study-data.js', 'utf8'), browser);
assert.deepEqual(JSON.parse(JSON.stringify(browser.EQUAL_LOSS_DATA)), source);
function equal(actual, expected) {
  if (actual === null || expected === null) {
    assert.equal(actual, expected);
    return;
  }
  assert.ok(Number.isFinite(actual) && Number.isFinite(expected) && Math.abs(actual - expected) < 1e-11,
    `${actual} != ${expected}`);
}
const slice = (left, right) => ['overlap', 'rate', 'n'].every(key => left[key] === right[key]);
const fixedKey = row => [row.overlap, row.rate, row.n, row.alignment].join('/');
const fixedIntervals = new Map(readCsv('validation/mc_intervals.csv').map(row => [fixedKey(row), row]));
assert.equal(fixedIntervals.size, source.coverage.length);
for (const row of source.coverage) {
  const interval = lab.coverageFromCounts(row.cover_count, row.replicates);
  const reference = fixedIntervals.get(fixedKey(row));
  assert.ok(reference, `Missing Wilson interval for ${fixedKey(row)}`);
  assert.equal(row.cover_count, reference.cover_count);
  assert.equal(row.replicates, reference.replicates);
  equal(interval.coverage, row.coverage);
  equal(interval.coverage, reference.coverage);
  equal(interval.lower, reference.wilson_lower);
  equal(interval.upper, reference.wilson_upper);
  equal(lab.coverageFromCounts(row.centered_cover_count, row.replicates).coverage, row.centered_coverage);
}
let states = 0;
for (const pair of source.paired) {
  let first;
  let second;
  for (const alignment of [pair.baseline, pair.comparison]) {
    const selection = { ...pair, alignment };
    const view = lab.summarize(source, selection);
    const row = source.coverage.find(row => slice(row, pair) && row.alignment === alignment);
    assert.deepEqual(view.active, row);
    equal(view.biasTotal, row.bias);
    if (alignment === pair.baseline) first = row;
    else second = row;
    for (const metric of ['coverage', 'normal_coverage', 'centered_coverage']) {
      const point = lab.plotPoints(source, { ...selection, metric }, alignment).find(point => point.n === pair.n);
      equal(point.value, row[metric]);
      states += 1;
    }
  }
  const view = { paired: pair, baseline: first, comparison: second };
  for (const [metric, prefix, count] of [
    ['coverage', '', 'cover_count'],
    ['centered_coverage', 'centered_', 'centered_cover_count'],
  ]) {
    const result = lab.coverageComparison(view, metric);
    equal(result.difference, pair[`${prefix}coverage_diff`]);
    equal(result.mcse, pair[`${prefix}paired_mcse`]);
    equal(result.difference, first[metric] - second[metric]);
    assert.equal(pair[`${prefix}both_covered`] + pair[`${prefix}baseline_only`], first[count]);
    assert.equal(pair[`${prefix}both_covered`] + pair[`${prefix}comparison_only`], second[count]);
    assert.equal(['both_covered', 'baseline_only', 'comparison_only', 'neither_covered']
      .reduce((total, cell) => total + pair[prefix + cell], 0), pair.replicates);
  }
  const reference = lab.coverageComparison(view, 'normal_coverage');
  equal(reference.difference, first.normal_coverage - second.normal_coverage);
  assert.equal(reference.mcse, null);
}
const refitRows = [...source.refit, ...source.refitPerturbed, ...source.refitSensitivity, ...source.refitIndependentPropensity];
let groupPropensityRows = 0;
for (const row of refitRows) {
  equal(row.tie_count / row.reps_total, row.tie_rate);
  const paired = lab.pairedFromCounts({ baseline_only: row.u_only_covered,
    comparison_only: row.v_only_covered, replicates: row.reps_subset });
  equal(paired.difference, row.coverage_diff);
  equal(paired.mcse, row.paired_mcse);
  assert.equal(row.u_only_covered + row.v_only_covered + row.both_covered + row.neither_covered, row.reps_subset);
  for (const name of ['u', 'v', 'correct']) {
    const interval = lab.coverageFromCounts(row[`cover_count_${name}`], row.reps_subset);
    equal(interval.coverage, row[`coverage_${name}`]);
    equal(interval.lower, row[`coverage_wilson_lower_${name}`]);
    equal(interval.upper, row[`coverage_wilson_upper_${name}`]);
  }
  const feasible = lab.coverageFromCounts(row.cover_count_feasible_u, row.reps_subset);
  equal(feasible.coverage, row.coverage_feasible_u);
  if (Object.hasOwn(row, 'cover_count_group_propensity_u')) {
    const grouped = lab.coverageFromCounts(row.cover_count_group_propensity_u, row.reps_subset);
    equal(grouped.coverage, row.coverage_group_propensity_u);
    equal(grouped.lower, row.coverage_wilson_lower_group_propensity_u);
    equal(grouped.upper, row.coverage_wilson_upper_group_propensity_u);
    if (row.reps_subset > 0) equal(grouped.coverage - row.coverage_u, row.coverage_diff_group_vs_original_u);
    groupPropensityRows += 1;
  }
  equal(lab.coverageFromCounts(row.mse_selected_cover_count, row.reps_subset).coverage, row.mse_selected_coverage);
  equal(lab.coverageFromCounts(row.mse_selected_v_count, row.reps_subset).coverage, row.mse_selected_v_rate);
}
const population = source.refitIndependentPopulation;
const populationU = population.find(row => row.candidate === 'u');
const populationV = population.find(row => row.candidate === 'v');
equal(populationU.factual_mse, populationV.factual_mse);
equal(populationU.brier, populationV.brier);
const independent = source.refitIndependentPropensity;
const all = independent.find(row => row.subset === 'all');
assert.equal(all.tie_count, independent.find(row => row.subset === 'tie').reps_subset);
for (const loss of ['mse', 'brier']) {
  assert.equal(all[`${loss}_fail_count`] + independent.find(row => row.subset === `${loss}_tie`).reps_subset, all.reps_total);
  equal(all[`${loss}_fail_rate`], all[`${loss}_fail_count`] / all.reps_total);
}
const report = [
  'All embedded browser data match the R validation CSVs cell for cell.',
  `Compared ${source.coverage.length} fixed-model rows, ${source.strata.length} signed contributions, and ${source.paired.length} paired contrasts.`,
  `Verified ${states} browser plot and comparison states against R output, including signed sums and coverage from hit counts.`,
  `Compared fixed-model Wald Wilson intervals for all ${fixedIntervals.size} rows with validation/mc_intervals.csv.`,
  `Independently reconstructed Wald and recentered paired errors for ${source.paired.length} fixed contrasts, plus paired errors and Wilson bounds for ${refitRows.length} refit summaries.`,
  `Checked grouped-propensity coverage and Wilson bounds for ${groupPropensityRows} summaries, and validation gate counts and population losses for the separately fitted propensities.`,
].join('\n') + '\n';
writeFileSync('validation/browser-parity.txt', report);
process.stdout.write(report);
