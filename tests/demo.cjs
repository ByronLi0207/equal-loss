const assert = require('node:assert/strict');
const { summarize, plotPoints, pairedFromCounts, coverageComparison, refitComparison, coverageFromCounts } = require('../docs/lab.js');

const slice = { overlap: 'good', rate: 'fixed', n: 4000 };
const shared = { ...slice, replicates: 10, truth: 1, nominal_coverage: 0.95, mse: 1.1225,
  brier: 0.1642, centered_coverage: 0.9, normal_coverage: 0.95, score_sd: 2.4,
  empirical_sd: 0.039, mean_se: 0.038, mean_width: 0.149, coverage_mcse: 0.1,
  centered_cover_count: 9, envelope: 0.2 };
const data = {
  coverage: [
    { ...shared, alignment: 'reinforcing', bias: 0.2, standardized_bias: 5.27, cover_count: 1, coverage: 0.1, normal_coverage: 0.2 },
    { ...shared, alignment: 'cancelling', bias: 0, standardized_bias: 0, cover_count: 9,
      coverage: 0.9, centered_coverage: 0.8, centered_cover_count: 8 },
    { ...shared, n: 250, alignment: 'reinforcing', coverage: 0.7 },
    { ...shared, n: 250, alignment: 'cancelling', coverage: 0.95 },
    { ...shared, overlap: 'weak', alignment: 'reinforcing', coverage: 0.2 },
  ],
  strata: [
    { ...slice, alignment: 'reinforcing', stratum: 'A', w: 0.5, bias: 0.12 },
    { ...slice, alignment: 'reinforcing', stratum: 'B', w: 0.5, bias: 0.08 },
    { ...slice, alignment: 'cancelling', stratum: 'A', w: 0.5, bias: 0.1 },
    { ...slice, alignment: 'cancelling', stratum: 'B', w: 0.5, bias: -0.1 },
  ],
  paired: [{ ...slice, baseline: 'cancelling', comparison: 'reinforcing', replicates: 10,
    both_covered: 1, baseline_only: 8, comparison_only: 0, neither_covered: 1,
    centered_both_covered: 7, centered_baseline_only: 1, centered_comparison_only: 2, centered_neither_covered: 0,
    coverage_diff: 0.8, paired_mcse: Math.sqrt(1.6 / 90) }],
};

const state = { ...slice, comparison: 'reinforcing', alignment: 'reinforcing', metric: 'coverage' };
const view = summarize(data, state);
assert.equal(view.baseline.coverage, 0.9);
assert.equal(view.comparison.coverage, 0.1);
assert.equal(view.biasTotal, 0.2);
assert.deepEqual(view.strata.map(row => row.stratum), ['A', 'B']);
assert.equal(view.barMaximum, 0.12);
assert.equal(view.paired.coverage_diff, 0.8);
assert.equal(summarize(data, { ...state, alignment: 'cancelling' }).biasTotal, 0);
assert.throws(() => summarize(data, { ...state, n: 42 }), /incomplete slice/i);
assert.throws(() => summarize({ ...data, strata: data.strata.slice(1) }, state), /incomplete slice/i);
assert.throws(() => summarize({ ...data, paired: [{ ...data.paired[0], both_covered: 0 }] }, state), /incomplete slice/i);
assert.deepEqual(plotPoints(data, state, 'reinforcing'), [{ n: 250, value: 0.7 }, { n: 4000, value: 0.1 }]);
assert.deepEqual(plotPoints(data, { ...state, metric: 'centered_coverage' }, 'reinforcing'),
  [{ n: 250, value: 0.9 }, { n: 4000, value: 0.9 }]);
assert.throws(() => plotPoints(data, { ...state, metric: 'wrong' }, 'reinforcing'), /unknown/i);
assert.throws(() => plotPoints({ ...data, coverage: [{ ...data.coverage[0], coverage: null }] }, state,
  'reinforcing'), /incomplete series/i);
const paired = pairedFromCounts(data.paired[0]);
assert.equal(paired.difference, 0.8);
assert.ok(Math.abs(paired.mcse - Math.sqrt(1.6 / 90)) < 1e-15);
assert.deepEqual(pairedFromCounts({ baseline_only: 0, comparison_only: 0, replicates: 10 }),
  { difference: 0, mcse: 0 });
assert.deepEqual(pairedFromCounts({ baseline_only: 0, comparison_only: 0, replicates: 0 }),
  { difference: null, mcse: null });
assert.deepEqual(pairedFromCounts({ baseline_only: 0, comparison_only: 1, replicates: 1 }),
  { difference: -1, mcse: null });
assert.throws(() => pairedFromCounts({ baseline_only: 1, comparison_only: 1, replicates: 1 }), /paired/i);
assert.throws(() => pairedFromCounts({ baseline_only: 0, comparison_only: -1, replicates: 0 }), /paired/i);
assert.throws(() => pairedFromCounts({ baseline_only: 0, comparison_only: 0.5, replicates: 1 }), /paired/i);

assert.deepEqual(coverageComparison(view, 'coverage'), paired);
assert.deepEqual(coverageComparison(view, 'normal_coverage'), { difference: 0.75, mcse: null });
const centered = coverageComparison(view, 'centered_coverage');
assert.equal(centered.difference, -0.1);
assert.ok(Math.abs(centered.mcse - Math.sqrt(0.29 / 9)) < 1e-15);
assert.throws(() => coverageComparison(view, 'wrong'), /unknown/i);

const refit = { reps_subset: 10, u_only_covered: 5, v_only_covered: 1, both_covered: 2,
  neither_covered: 2, cover_count_u: 7, cover_count_v: 3, coverage_diff: 0.01, paired_mcse: 0.01 };
const refitContrast = refitComparison(refit);
assert.equal(refitContrast.difference, 0.4);
assert.ok(Math.abs(refitContrast.mcse - Math.sqrt(0.44 / 9)) < 1e-15);
assert.throws(() => refitComparison({ ...refit, neither_covered: 3 }), /inconsistent refit coverage counts/i);
assert.throws(() => refitComparison({ ...refit, cover_count_u: 6 }), /inconsistent refit coverage counts/i);

const zero = coverageFromCounts(0, 6000);
assert.equal(zero.coverage, 0);
assert.equal(zero.lower, 0);
assert.equal((100 * zero.upper).toFixed(3), '0.064');
assert.equal(coverageFromCounts(6000, 6000).upper, 1);
assert.deepEqual(coverageFromCounts(0, 0), { coverage: null, lower: null, upper: null });
assert.throws(() => coverageFromCounts(1, 0), /coverage counts/i);
console.log('Demo model checks passed (fixed selection, paired refit counts, sparse pairs and Wilson bounds).');
