'use strict';

(function startDemo() {
  const element = id => document.getElementById(id);
  const data = globalThis.EQUAL_LOSS_DATA;
  const lab = globalThis.EqualLossLab;
  if (!data || !lab) {
    element('data-error').hidden = false;
    element('data-error').textContent = 'Study results could not load. Run make all and reopen this page.';
    return;
  }

  const integers = new Intl.NumberFormat('en-US');
  function percentage(value) {
    if (!Number.isFinite(value)) return '—';
    const percent = 100 * value;
    if (percent > 0 && percent < 0.005) {
      return `${percent >= 0.001 ? percent.toFixed(5) : percent.toExponential(2)}%`;
    }
    return `${percent.toFixed(2)}%`;
  }

  const formats = {
    percent: percentage,
    points: number => Number.isFinite(number) ? `${(100 * number).toFixed(2)} pp` : '—',
    four: number => Number.isFinite(number) ? number.toFixed(4) : '—',
    fixed: number => Number.isFinite(number) ? number.toFixed(3) : '—',
    signed: number => {
      if (!Number.isFinite(number)) return '—';
      if (Math.abs(number) < 0.0005) return '0.000';
      return `${number < 0 ? '−' : '+'}${Math.abs(number).toFixed(3)}`;
    },
  };
  const labels = { cancelling: 'Cancelling', partial: 'Partial cancellation', reinforcing: 'Reinforcing' };
  const metrics = {
    coverage: 'Simulated Wald coverage',
    normal_coverage: 'Normal approximation',
    centered_coverage: 'Oracle-recentered coverage',
  };
  const comparisonMeasures = {
    coverage: 'Simulated Wald difference',
    normal_coverage: 'Normal-reference difference',
    centered_coverage: 'Oracle-recentered difference',
  };
  const initial = { overlap: 'good', rate: 'fixed', comparison: 'reinforcing', n: 4000, metric: 'coverage' };
  const state = { ...initial, alignment: initial.comparison };
  const isInitialView = () => Object.keys(initial).every(key => state[key] === initial[key]);
  const sizes = data.meta?.sampleSizes ?? [...new Set([initial.n, ...[data.coverage, data.paired, data.strata].flatMap(rows => (
    Array.isArray(rows) ? rows.map(row => row?.n).filter(n => Number.isSafeInteger(n) && n > 0) : []
  ))])].sort((left, right) => left - right);

  function write(id, value) {
    element(id).textContent = value;
  }

  function create(tag, text, className) {
    const node = document.createElement(tag);
    if (text !== undefined) node.textContent = text;
    if (className) node.className = className;
    return node;
  }

  function fixedHero(view) {
    write('hero-n', integers.format(initial.n));
    write('hero-nominal', `${100 * view.baseline.nominal_coverage}%`);
    write('hero-result', `${formats.percent(view.baseline.coverage)} versus ${formats.percent(view.comparison.coverage)}`);
    write('hero-truth', formats.fixed(view.baseline.truth));
  }

  const shortLabels = { cancelling: 'Cancelling', partial: 'Partial', reinforcing: 'Reinforcing' };
  const baselineColor = '#4d4d4d';
  const comparisonColor = '#006699';
  const fixedResults = ['coverage-subtitle', 'fixed-results', 'bias-results', 'precision-results'].map(element);
  let fixedAvailable = false;
  let chartWidth;

  function separateLabels(entries, minY, maxY) {
    const ordered = [...entries].sort((a, b) => a.y - b.y);
    let nextY = minY;
    for (const entry of ordered) {
      entry.labelY = Math.max(entry.y, nextY);
      nextY = entry.labelY + 17;
    }
    const offset = Math.max(0, ordered.at(-1).labelY - maxY);
    for (const entry of ordered) entry.labelY -= offset;
    return entries;
  }

  function drawChart(view, baseline, comparison, comparisonLabel) {
    const plot = element('coverage-plot');
    chartWidth = Math.round(plot.clientWidth);
    const width = chartWidth || 920;
    const compact = width < 540;
    const height = compact ? 270 : 328;
    const left = compact ? 45 : 48;
    const right = width - (compact ? 94 : 116);
    const top = 25;
    const bottom = height - 44;
    plot.setAttribute('viewBox', `0 0 ${width} ${height}`);

    const logMin = Math.log2(baseline[0].n);
    const logSpan = Math.log2(baseline.at(-1).n) - logMin || 1;
    const x = n => left + (right - left) * (Math.log2(n) - logMin) / logSpan;
    const y = value => bottom - (bottom - top) * value;
    const selected = x(state.n);
    const nominalY = y(view.baseline.nominal_coverage);
    const nominalPercent = `${100 * view.baseline.nominal_coverage}%`;
    const grid = [0, 0.25, 0.5, 0.75, 1].map(tick => (
      `<path d="M${left},${y(tick)}H${right}" stroke="var(--grid)"/>` +
      `<text x="${left - 7}" y="${y(tick) + 4.5}" text-anchor="end">${100 * tick}%</text>`
    )).join('');
    const ticks = baseline.map(({ n }) => {
      const label = compact && n >= 1000 ? `${n / 1000}k` : integers.format(n);
      const className = n === state.n ? 'is-selected' : '';
      return `<text x="${x(n)}" y="${bottom + 19}" text-anchor="middle" class="${className}">${label}</text>`;
    }).join('');

    function series(points, color, alignment, diamond) {
      const lines = points.map(point => `${x(point.n)},${y(point.value)}`).join(' ');
      const dots = points.map(({ n, value }) => {
        const size = n === state.n ? 4.8 : 2.8;
        const cx = x(n), cy = y(value);
        const tooltip = `<title>${labels[alignment]} at ${integers.format(n)} observations: ${formats.percent(value)}</title>`;
        if (diamond) {
          return `<path d="M${cx},${cy - size} l${size},${size} l${-size},${size} l${-size},${-size} Z">${tooltip}</path>`;
        }
        return `<circle cx="${cx}" cy="${cy}" r="${size}">${tooltip}</circle>`;
      }).join('');
      return `<polyline points="${lines}" fill="none" stroke="${color}" stroke-width="1.8" stroke-linejoin="round"/>` +
        `<g fill="${color}" stroke="white" stroke-width=".7">${dots}</g>`;
    }

    const endLabels = separateLabels([
      { text: 'Cancelling', y: y(baseline.at(-1).value), color: baselineColor },
      { text: shortLabels[state.comparison], y: y(comparison.at(-1).value), color: comparisonColor },
      { text: compact ? `${nominalPercent} target` : `Nominal ${nominalPercent}`, y: nominalY, color: '#818181' },
    ], top - 11, bottom + 2).map(entry => (
      `<path d="M${right},${entry.y} L${right + 10},${entry.labelY}" stroke="${entry.color}" stroke-width=".8"/>` +
      `<text class="endpoint" x="${right + 14}" y="${entry.labelY + 4}">${entry.text}</text>`
    )).join('');
    const labelOnRight = state.n === baseline[0].n || (compact && state.n === baseline[1].n);
    const valueX = selected + (labelOnRight ? 8 : -8);
    const textAnchor = labelOnRight ? 'start' : 'end';
    const selectedLabels = separateLabels([
      { text: formats.percent(view.baseline[state.metric]), y: y(view.baseline[state.metric]) - 11, color: baselineColor },
      { text: formats.percent(view.comparison[state.metric]), y: y(view.comparison[state.metric]) - 11, color: comparisonColor },
    ], top - 11, bottom - 8).map(entry => (
      `<text class="selected-value" x="${valueX}" y="${entry.labelY}" text-anchor="${textAnchor}" style="fill:${entry.color}">${entry.text}</text>`
    )).join('');
    const xTitle = `<text id="x-axis-label" x="${(left + right) / 2}" y="${height - 5}" text-anchor="middle">Sample size (log₂ scale)</text>`;

    element('plot-drawing').innerHTML = grid +
      `<path d="M${left},${nominalY}H${right}" stroke="#818181" stroke-dasharray="4 4"/>` +
      `<path d="M${selected},${top - 6}V${bottom}" stroke="#b3b3b3" stroke-dasharray="2 4"/>` +
      series(baseline, baselineColor, 'cancelling', false) +
      series(comparison, comparisonColor, state.comparison, true) + endLabels + selectedLabels + ticks + xTitle;

    const n = integers.format(state.n);
    const baselinePercent = metricCoverage(view.baseline, state.metric);
    const comparisonPercent = metricCoverage(view.comparison, state.metric);
    write('plot-title', `At ${n} observations, coverage is ${baselinePercent} with cancelling errors and ${comparisonPercent} with ${comparisonLabel} errors.`);
    write('plot-desc', `${metrics[state.metric]} for cancelling and ${comparisonLabel} errors. `
      + 'The horizontal axis shows sample size on a base-two logarithmic scale.');
    write('plot-nominal', nominalPercent);
    const basis = state.metric === 'normal_coverage' ? 'Population score SD and fixed interval width'
      : `${integers.format(view.paired.replicates)} pairs per size`;
    write('coverage-subtitle', basis);
    element('coverage-readout').classList.toggle('visually-hidden', isInitialView());
    element('coverage-readout').replaceChildren(
      create('strong', baselinePercent), ' with cancelling errors and ',
      create('strong', comparisonPercent), ` with ${comparisonLabel} errors.`,
    );
    const { difference, mcse } = lab.coverageComparison(view, state.metric);
    const gap = `${comparisonMeasures[state.metric]} (cancelling − ${comparisonLabel}) ${formats.points(difference)}`;
    write('pair-readout', mcse === null ? `${gap}.` : `${gap} ± ${formats.points(mcse)} Monte Carlo SE.`);
  }

  function showBias(view) {
    const baselineActive = state.alignment === 'cancelling';
    const fill = baselineActive ? baselineColor : comparisonColor;
    const rows = view.strata.map(({ stratum, bias }) => {
      const row = create('li', undefined, 'stratum');
      const track = create('span', undefined, 'track');
      const bar = create('span', undefined, 'bar');
      const width = view.barMaximum > 0 ? 48 * Math.abs(bias) / view.barMaximum : 0;
      track.setAttribute('aria-hidden', 'true');
      bar.style.left = `${bias < 0 ? 50 - width : 50}%`;
      bar.style.width = `${width}%`;
      bar.style.background = fill;
      track.append(bar);
      row.append(create('span', stratum), track, create('strong', formats.signed(bias)));
      return row;
    });
    element('strata').replaceChildren(...rows);
    write('bias-total', formats.signed(view.biasTotal));
    const explanations = {
      cancelling: 'Positive and negative contributions offset in expectation.',
      reinforcing: 'The contributions add in the same direction. Narrower intervals can still miss the true effect.',
      partial: 'Some contributions offset, leaving a residual bias.',
    };
    write('bias-explanation', `${explanations[state.alignment]} Sharp absolute bias bound ${formats.fixed(view.active.envelope)}.`);
    const alignment = element('bias-alignment');
    alignment.options[1].value = state.comparison;
    alignment.options[1].textContent = labels[state.comparison];
    alignment.value = state.alignment;
  }

  function resultRow(label, left, right) {
    const row = create('tr');
    const header = create('th', label);
    header.scope = 'row';
    row.append(header, create('td', left), create('td', right));
    return row;
  }

  function simulatedCoverage(hits, replicates) {
    const interval = lab.coverageFromCounts(hits, replicates);
    if (replicates > 0 && hits === 0) {
      const upper = (100 * interval.upper).toFixed(3);
      return `0/${integers.format(replicates)} hits (95% Wilson upper ${upper}%)`;
    }
    return formats.percent(interval.coverage);
  }

  function metricCoverage(row, metric) {
    if (metric === 'normal_coverage') return formats.percent(row.normal_coverage);
    const count = metric === 'coverage' ? row.cover_count : row.centered_cover_count;
    return simulatedCoverage(count, row.replicates);
  }

  const precisionFields = [
    ['Population outcome MSE', 'mse', formats.four],
    ['Population propensity Brier score', 'brier', formats.four],
    ['Exact AIPW bias', 'bias', formats.signed],
    ['Standardized bias (B / exact SE)', 'standardized_bias', formats.signed],
    ['Empirical estimator SD', 'empirical_sd', formats.four],
    ['Average estimated SE', 'mean_se', formats.four],
    ['Average interval width', 'mean_width', formats.four],
    ['Simulated Wald coverage', 'coverage', (_, row) => metricCoverage(row, 'coverage')],
    ['Marginal coverage Monte Carlo SE', 'coverage_mcse', (value, row) => row.cover_count === 0 ? '—' : formats.points(value)],
    ['Normal-approximation coverage', 'normal_coverage', formats.percent],
    ['Oracle-recentered coverage', 'centered_coverage', (_, row) => metricCoverage(row, 'centered_coverage')],
  ];

  function showPrecision(view) {
    const overlap = element('overlap').selectedOptions[0].textContent;
    const rate = element('rate').selectedOptions[0].textContent;
    write('precision-context', `Table 1. ${integers.format(state.n)} observations · ${overlap} overlap · ${rate}`);
    write('precision-comparison', labels[state.comparison]);
    const rows = precisionFields.map(([label, key, format]) => (
      resultRow(label, format(view.baseline[key], view.baseline), format(view.comparison[key], view.comparison))
    ));
    element('precision-rows').replaceChildren(...rows);
    element('precision-zero-note').hidden = ![view.baseline, view.comparison].some(row => (
      row.cover_count === 0 || row.centered_cover_count === 0
    ));
  }

  function showFixed() {
    const size = integers.format(state.n);
    const error = element('fixed-error');
    write('sample-size-value', size);
    element('sample-size').setAttribute('aria-valuetext', `${size} observations`);
    try {
      const measure = element('metric').selectedOptions[0].textContent;
      const comparisonLabel = element('comparison').selectedOptions[0].textContent.toLowerCase();
      write('plot-options-label', `${measure} · ${comparisonLabel} errors`);
      const view = lab.summarize(data, state);
      const baseline = lab.plotPoints(data, state, 'cancelling');
      const comparison = lab.plotPoints(data, state, state.comparison);
      if ([baseline, comparison].some(points => points.length !== sizes.length
        || points.some(({ n }, index) => n !== sizes[index]))) {
        throw new Error('Incomplete series in study results.');
      }
      fixedResults.forEach(result => { result.hidden = false; });
      drawChart(view, baseline, comparison, comparisonLabel);
      showBias(view);
      showPrecision(view);
      if (isInitialView()) fixedHero(view);
      fixedAvailable = true;
      error.hidden = true;
      error.textContent = '';
    } catch {
      fixedAvailable = false;
      fixedResults.forEach(result => { result.hidden = true; });
      const overlap = element('overlap').selectedOptions[0].textContent.toLowerCase();
      const rate = element('rate').selectedOptions[0].textContent;
      error.hidden = false;
      error.textContent = `Fixed-model results are unavailable for ${size} observations with ${overlap} overlap `
        + `and ${rate.toLowerCase()} nuisance errors. Choose another setting or run make all to regenerate the data.`;
    }
  }

  function setOptions(select, values, initial) {
    for (const number of values) {
      const option = create('option', integers.format(number));
      option.value = number;
      select.append(option);
    }
    select.value = values.includes(initial) ? initial : values[0];
  }

  function refitCoverage(row, model) {
    return simulatedCoverage(row[`cover_count_${model}`], row.reps_subset);
  }

  const refitFields = [
    ['U-only Wald coverage', row => refitCoverage(row, 'u')],
    ['V-only Wald coverage', row => refitCoverage(row, 'v')],
    ['Correctly specified benchmark', row => refitCoverage(row, 'correct')],
    ['Coverage gap (U − V)', (_, contrast) => formats.points(contrast.difference)],
    ['Paired gap Monte Carlo SE', (_, contrast) => formats.points(contrast.mcse)],
    ['U-only empirical SD / mean SE', row => `${formats.four(row.empirical_sd_u)} / ${formats.four(row.mean_se_u)}`],
    ['V-only empirical SD / mean SE', row => `${formats.four(row.empirical_sd_v)} / ${formats.four(row.mean_se_v)}`],
    ['U-only coverage with estimated first-order SE', row => refitCoverage(row, 'feasible_u')],
    ['U-only mean estimated first-order SE', row => formats.four(row.mean_se_feasible_u)],
    ['U-only coverage with oracle first-order SE', row => formats.percent(row.coverage_if_u)],
    ['U-only coverage with fitted q(U)', row => row.cover_count_group_propensity_u === undefined ? '—' : refitCoverage(row, 'group_propensity_u')],
    ['Coverage change from fitting q(U)', row => {
      const change = formats.points(row.coverage_diff_group_vs_original_u);
      const mcse = formats.points(row.paired_mcse_group_vs_original_u);
      return mcse === '—' ? change : `${change} ± ${mcse} MCSE`;
    }],
    ['Coverage when choosing by validation MSE', row => formats.percent(row.mse_selected_coverage)],
    ['V-only chosen by validation MSE', row => formats.percent(row.mse_selected_v_rate)],
  ];

  function showSensitivity() {
    const overlap = element('refit-overlap');
    const rows = (data.refitSensitivity ?? []).filter(row => row.overlap === overlap.value);
    element('refit-sensitivity').hidden = !rows.length;
    if (!rows.length) return;
    const { n, seed } = rows[0];
    write('sensitivity-caption', `Table 3. Near ties at ${integers.format(n)} estimation observations with ${overlap.selectedOptions[0].textContent.toLowerCase()} overlap.`);
    write('sensitivity-draws', `This sweep uses its own simulation draws (seed ${seed}) at a fixed estimation sample size. `
      + 'Near-tie frequencies can differ from Table 2 even when the validation settings coincide.');
    element('sensitivity-rows').replaceChildren(...rows.map(row => {
      const counts = `${integers.format(row.tie_count)} / ${integers.format(row.reps_total)}`;
      const pair = `${formats.percent(row.tie_rate)} (${counts})`;
      return resultRow(integers.format(row.validation_n), String(row.mse_tolerance), pair);
    }));
  }

  function showIndependentRefit() {
    const rows = data.refitIndependentPropensity ?? [];
    const all = rows.find(row => row.subset === 'all');
    const both = rows.find(row => row.subset === 'tie');
    const population = data.refitIndependentPopulation?.find(row => row.candidate === 'u');
    if (!all || !population) return;
    write('independent-losses', `Each candidate fits both nuisances with its own covariate. Both population projections `
      + `have outcome MSE ${formats.four(population.factual_mse)} and Brier score ${formats.four(population.brier)}.`);
    write('independent-gates', `${integers.format(all.tie_count)} of ${integers.format(all.reps_total)} replicates passed both validation gates. `
      + `Absolute loss differences may be at most ${all.mse_tolerance} for MSE and ${all.brier_tolerance} for Brier. `
      + `The MSE gate excluded ${formats.percent(all.mse_fail_rate)} of all replicates and the Brier gate excluded `
      + `${formats.percent(all.brier_fail_rate)}. A replicate can fail both.`);
    write('independent-caption', `Table 4. Simulated Wald coverage with ${integers.format(all.n)} estimation `
      + `observations and ${integers.format(all.validation_n)} validation observations.`);
    const candidates = [['U-only with q(U)', 'u'], ['V-only with q(V)', 'v']];
    element('independent-rows').replaceChildren(...candidates.map(([label, model]) => (
      resultRow(label, refitCoverage(all, model), both?.reps_subset > 0 ? refitCoverage(both, model) : '—')
    )));
    element('refit-independent').hidden = false;
  }

  function showRefit() {
    showSensitivity();
    const overlap = element('refit-overlap');
    const overlapLabel = overlap.selectedOptions[0].textContent.toLowerCase();
    const n = Number(element('refit-n').value);
    const scenario = `${integers.format(n)} observations with ${overlapLabel} overlap`;
    const error = element('refit-error');
    const results = element('refit-results');
    try {
      const selection = data.refit.filter(row => row?.overlap === overlap.value && row.n === n);
      const [all, ...extraAll] = selection.filter(row => row.subset === 'all');
      const [tie, ...extraTies] = selection.filter(row => row.subset === 'tie');
      const tieSize = tie ? tie.reps_subset : 0;
      if (!all || extraAll.length || extraTies.length || all.reps_total < 1
        || all.reps_subset !== all.reps_total || tieSize !== all.tie_count) {
        throw new Error('Incomplete refit slice.');
      }
      const { coverage: tieRate } = lab.coverageFromCounts(all.tie_count, all.reps_total);
      const tieMcse = Math.sqrt(tieRate * (1 - tieRate) / all.reps_total);
      const allContrast = lab.refitComparison(all);
      const tieContrast = tieSize > 0 ? lab.refitComparison(tie) : null;
      const rows = refitFields.map(([label, value]) => (
        resultRow(label, value(all, allContrast), tieContrast ? value(tie, tieContrast) : '—')
      ));
      const tied = `${integers.format(all.tie_count)} of ${integers.format(all.reps_total)}`;
      const seed = Number.isSafeInteger(all.seed) ? ` (seed ${all.seed})` : '';
      write('refit-caption', `Table 2. Refitted coverage at ${scenario}${seed}.`);
      write('refit-ties', `Near-tied scores in ${tied} replicates (${formats.percent(tieRate)}). `
        + `Monte Carlo SE ${formats.points(tieMcse)}.`);
      write('refit-tolerance', `A near tie requires an absolute outcome MSE difference of at most ${all.mse_tolerance} on an independent `
        + `validation sample of ${integers.format(all.validation_n)} observations. The Brier difference is always zero because the candidates share the same fitted propensity.`);
      element('refit-rows').replaceChildren(...rows);
      error.hidden = true;
      error.textContent = '';
      results.hidden = false;
    } catch {
      results.hidden = true;
      write('refit-caption', '');
      write('refit-ties', '');
      write('refit-tolerance', '');
      element('refit-rows').replaceChildren();
      error.hidden = false;
      error.textContent = `Refitted results are unavailable for ${scenario}. Choose another setting or run make all to regenerate the data.`;
    }
  }

  function bindDownload(id, rows) {
    if (!Array.isArray(rows) || !rows.length || rows.some(row => !row || typeof row !== 'object')) return;
    const headers = Object.keys(rows[0]);
    const encode = value => {
      if (value == null) return 'NA';
      if (typeof value === 'number') return String(value);
      if (typeof value === 'boolean') return value ? 'TRUE' : 'FALSE';
      return `"${String(value).replaceAll('"', '""')}"`;
    };
    const csv = [headers.map(encode).join(','), ...rows.map(row => headers.map(key => encode(row[key])).join(','))].join('\n');
    element(id).href = URL.createObjectURL(new Blob([`${csv}\n`], { type: 'text/csv;charset=utf-8' }));
  }

  try {
    const slider = element('sample-size');
    slider.max = sizes.length - 1;
    slider.value = sizes.indexOf(state.n);
    slider.addEventListener('input', event => {
      state.n = sizes[Number(event.target.value)];
      showFixed();
    });
    for (const id of ['overlap', 'rate', 'comparison', 'metric']) {
      element(id).addEventListener('change', event => {
        const value = event.target.value;
        if (id === 'comparison' && state.alignment !== 'cancelling') state.alignment = value;
        state[id] = value;
        showFixed();
      });
    }
    element('bias-alignment').addEventListener('change', event => {
      state.alignment = event.target.value;
      showFixed();
    });
    showFixed();
    new ResizeObserver(() => {
      if (fixedAvailable && Math.round(element('coverage-plot').clientWidth) !== chartWidth) {
        showFixed();
      }
    }).observe(element('coverage-plot'));

    if (data.refit?.length) {
      const refitSizes = [...new Set(data.refit.map(row => row?.n).filter(n => Number.isSafeInteger(n) && n > 0))].sort((a, b) => a - b);
      setOptions(element('refit-n'), refitSizes, state.n);
      element('refit-overlap').addEventListener('change', showRefit);
      element('refit-n').addEventListener('change', showRefit);
      showRefit();
    } else {
      element('refit-error').hidden = false;
      write('refit-error', 'Refitted results are unavailable. Run make all to regenerate the complete study data.');
    }
    showIndependentRefit();
    bindDownload('download-fixed', data.coverage);
    bindDownload('download-paired', data.paired);
    bindDownload('download-strata', data.strata);
    bindDownload('download-refit', data.refit);
    bindDownload('download-sensitivity', data.refitSensitivity);
    bindDownload('download-independent', data.refitIndependentPropensity);
  } catch (error) {
    element('data-error').hidden = false;
    element('data-error').textContent = error.message;
  }
}());
