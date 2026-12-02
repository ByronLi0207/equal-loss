'use strict';

(function attachLab(root) {
  const metrics = new Set(['coverage', 'normal_coverage', 'centered_coverage']);
  const sameDesign = (row, selection) => row && row.overlap === selection.overlap && row.rate === selection.rate;
  const sameSlice = (row, selection) => sameDesign(row, selection) && row.n === selection.n;
  const inUnitInterval = value => Number.isFinite(value) && value >= 0 && value <= 1;
  const close = (left, right) => Math.abs(left - right) < 1e-12;
  const tableFields = ['truth', 'mse', 'brier', 'bias', 'standardized_bias', 'empirical_sd', 'mean_se',
    'mean_width', 'coverage_mcse', 'envelope'];

  function completeCoverage(row) {
    return row && Number.isSafeInteger(row.replicates) && row.replicates > 0
      && tableFields.every(field => Number.isFinite(row[field]))
      && [...metrics, 'nominal_coverage'].every(metric => inUnitInterval(row[metric]))
      && [['coverage', 'cover_count'], ['centered_coverage', 'centered_cover_count']].every(([value, count]) => (
        Number.isSafeInteger(row[count]) && close(row[value], row[count] / row.replicates)
      ));
  }

  function completePair(pair, baseline, comparison) {
    return pair && pair.replicates === baseline.replicates && pair.replicates === comparison.replicates
      && [['', 'cover_count'], ['centered_', 'centered_cover_count']].every(([prefix, count]) => {
        const [both, first, second, neither] = ['both_covered', 'baseline_only', 'comparison_only', 'neither_covered']
          .map(key => pair[prefix + key]);
        return [both, first, second, neither].every(value => Number.isSafeInteger(value) && value >= 0)
          && both + first + second + neither === pair.replicates
          && both + first === baseline[count] && both + second === comparison[count];
      });
  }

  function completeStrata(rows) {
    return new Set(rows.map(row => row.stratum)).size === rows.length
      && rows.every(row => typeof row.stratum === 'string' && inUnitInterval(row.w) && Number.isFinite(row.bias))
      && close(rows.reduce((total, row) => total + row.w, 0), 1);
  }

  function summarize(data, selection) {
    const [baseline, ...duplicateBaseline] = data.coverage.filter(row => sameSlice(row, selection) && row.alignment === 'cancelling');
    const [comparison, ...duplicateComparison] = data.coverage.filter(row => sameSlice(row, selection) && row.alignment === selection.comparison);
    const [paired, ...duplicatePairs] = data.paired.filter(row => sameSlice(row, selection)
      && row.baseline === 'cancelling' && row.comparison === selection.comparison);
    const firstStrata = data.strata.filter(row => sameSlice(row, selection) && row.alignment === 'cancelling');
    const secondStrata = data.strata.filter(row => sameSlice(row, selection) && row.alignment === selection.comparison);
    if (!['cancelling', selection.comparison].includes(selection.alignment)
      || duplicateBaseline.length || duplicateComparison.length || duplicatePairs.length
      || !completeCoverage(baseline) || !completeCoverage(comparison) || !completePair(paired, baseline, comparison)
      || !completeStrata(firstStrata) || !completeStrata(secondStrata)) {
      throw new Error('Incomplete slice in study results. Regenerate the study asset.');
    }
    const cancelling = selection.alignment === 'cancelling';
    const strata = cancelling ? firstStrata : secondStrata;
    const active = cancelling ? baseline : comparison;
    return {
      baseline, comparison, active, paired, strata,
      biasTotal: strata.reduce((sum, row) => sum + row.bias, 0),
      barMaximum: Math.max(...[...firstStrata, ...secondStrata].map(row => Math.abs(row.bias))),
    };
  }

  function plotPoints(data, selection, alignment) {
    if (!metrics.has(selection.metric)) {
      throw new Error(`Unknown coverage metric: ${selection.metric}`);
    }
    const points = data.coverage.filter(row => sameDesign(row, selection) && row.alignment === alignment)
      .map(row => ({ n: row.n, value: row[selection.metric] }))
      .sort((left, right) => left.n - right.n);
    if (points.some(({ n, value }, index) => !Number.isSafeInteger(n) || n < 1
      || !inUnitInterval(value) || points[index - 1]?.n === n)) {
      throw new Error('Incomplete series in study results. Regenerate the study asset.');
    }
    return points;
  }

  function pairedFromCounts({ baseline_only, comparison_only, replicates }) {
    if (![baseline_only, comparison_only, replicates].every(Number.isSafeInteger)
      || baseline_only < 0 || comparison_only < 0 || replicates < 0
      || baseline_only + comparison_only > replicates) {
      throw new Error('Invalid paired counts.');
    }
    if (replicates === 0) return { difference: null, mcse: null };
    const difference = (baseline_only - comparison_only) / replicates;
    if (replicates === 1) return { difference, mcse: null };
    const secondMoment = (baseline_only + comparison_only) / replicates;
    const mcse = Math.sqrt(Math.max(0, secondMoment - difference ** 2) / (replicates - 1));
    return { difference, mcse };
  }

  function coverageComparison(view, metric) {
    if (!metrics.has(metric)) throw new Error(`Unknown coverage metric: ${metric}`);
    if (metric === 'coverage') return pairedFromCounts(view.paired);
    if (metric === 'normal_coverage') {
      return { difference: view.baseline.normal_coverage - view.comparison.normal_coverage, mcse: null };
    }
    const { centered_baseline_only, centered_comparison_only, replicates } = view.paired;
    return pairedFromCounts({ baseline_only: centered_baseline_only, comparison_only: centered_comparison_only, replicates });
  }

  function refitComparison(row) {
    const { u_only_covered: uOnly, v_only_covered: vOnly, both_covered: both,
      neither_covered: neither, reps_subset: replicates } = row;
    const result = pairedFromCounts({ baseline_only: uOnly, comparison_only: vOnly, replicates });
    if (![both, neither].every(count => Number.isSafeInteger(count) && count >= 0)
      || uOnly + vOnly + both + neither !== replicates
      || uOnly + both !== row.cover_count_u || vOnly + both !== row.cover_count_v) {
      throw new Error('Inconsistent refit coverage counts.');
    }
    return result;
  }

  function coverageFromCounts(covered, replicates) {
    if (![covered, replicates].every(Number.isSafeInteger) || covered < 0 || covered > replicates) {
      throw new Error('Invalid coverage counts.');
    }
    if (replicates === 0) return { coverage: null, lower: null, upper: null };
    const coverage = covered / replicates;
    const z = 1.959963984540054;
    const precision = z * z / replicates;
    const center = coverage + precision / 2;
    const spread = z * Math.sqrt((coverage * (1 - coverage) + precision / 4) / replicates);
    const lower = covered === 0 ? 0 : Math.max(0, (center - spread) / (1 + precision));
    const upper = covered === replicates ? 1 : Math.min(1, (center + spread) / (1 + precision));
    return { coverage, lower, upper };
  }

  const lab = { summarize, plotPoints, pairedFromCounts, coverageComparison, refitComparison, coverageFromCounts };
  if (typeof module === 'object' && module.exports) {
    module.exports = lab;
  } else {
    root.EqualLossLab = lab;
  }
}(globalThis));
