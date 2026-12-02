'use strict';

(function attachLab(root) {
  const metrics = new Set(['coverage', 'normal_coverage', 'centered_coverage']);
  const sameDesign = (row, selection) => row.overlap === selection.overlap && row.rate === selection.rate;
  const sameSlice = (row, selection) => sameDesign(row, selection) && row.n === selection.n;

  function summarize(data, selection) {
    const rows = data.coverage.filter(row => sameSlice(row, selection));
    const baseline = rows.find(row => row.alignment === 'cancelling');
    const comparison = rows.find(row => row.alignment === selection.comparison);
    const active = rows.find(row => row.alignment === selection.alignment);
    const paired = data.paired.find(row => sameSlice(row, selection)
      && row.baseline === 'cancelling' && row.comparison === selection.comparison);
    const strataForPair = data.strata.filter(row => sameSlice(row, selection)
      && (row.alignment === 'cancelling' || row.alignment === selection.comparison));
    const strata = strataForPair.filter(row => row.alignment === selection.alignment);
    if (!baseline || !comparison || !active || !paired || strata.length === 0) {
      throw new Error('Incomplete slice in study results. Regenerate the study asset.');
    }
    return {
      baseline, comparison, active, paired, strata,
      biasTotal: strata.reduce((sum, row) => sum + row.bias, 0),
      barMaximum: Math.max(...strataForPair.map(row => Math.abs(row.bias))),
    };
  }

  function plotPoints(data, selection, alignment) {
    if (!metrics.has(selection.metric)) {
      throw new Error(`Unknown coverage metric: ${selection.metric}`);
    }
    return data.coverage.filter(row => sameDesign(row, selection) && row.alignment === alignment)
      .map(row => ({ n: row.n, value: row[selection.metric] }))
      .sort((left, right) => left.n - right.n);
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

  const lab = { summarize, plotPoints, pairedFromCounts, coverageComparison, coverageFromCounts };
  if (typeof module === 'object' && module.exports) {
    module.exports = lab;
  } else {
    root.EqualLossLab = lab;
  }
}(globalThis));
