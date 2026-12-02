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
    if (![baseline_only, comparison_only, replicates].every(Number.isInteger)
      || baseline_only < 0 || comparison_only < 0 || replicates < 2
      || baseline_only + comparison_only > replicates) {
      throw new Error('Invalid paired counts.');
    }
    const difference = (baseline_only - comparison_only) / replicates;
    const secondMoment = (baseline_only + comparison_only) / replicates;
    const mcse = Math.sqrt(Math.max(0, secondMoment - difference ** 2) / (replicates - 1));
    return { difference, mcse };
  }

  const lab = { summarize, plotPoints, pairedFromCounts };
  if (typeof module === 'object' && module.exports) {
    module.exports = lab;
  } else {
    root.EqualLossLab = lab;
  }
}(globalThis));
