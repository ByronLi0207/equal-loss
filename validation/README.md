# Validation index

Run `make all` to regenerate the outputs and run the checks. The simulations generate treatment and outcomes from stated designs, including a semi-synthetic check that uses a frozen public covariate extract. The data note records the source and terms for that extract and the associated experiment. [Fixed design](../R/fixed.R) · [Finite refit design](../R/refit.R) · [Continuous design](../analysis/continuous_refit.R) · [Technical note](../paper/method.md) · [Data source and licence](../data/README.md) · [MIT license](../LICENSE)

## Fixed working models

During reproduction, analytic checks compare calculated values with their references, and independent calculations verify score moments and paired statistics.

| File | Role |
|---|---|
| [fixed_config.csv](fixed_config.csv) | Seeds, sample sizes, repetition counts, outcome noise, overlap and rate settings. |
| [fixed_strata.csv](fixed_strata.csv) | Joint-support parameters and signed bias contribution for each stratum. |
| [fixed_coverage.csv](fixed_coverage.csv) | Coverage and hit counts, exact and Monte Carlo bias, score SD, empirical estimator SD, mean SE and width, normal-reference and recentered coverage, and population predictive losses. The headline uses good overlap, fixed errors and sample size 4,000. |
| [fixed_pairs.csv](fixed_pairs.csv) | Paired coverage differences, their Monte Carlo SEs and the four joint counts, for ordinary Wald and oracle-recentered intervals. |
| [fixed_risk_bounds.csv](fixed_risk_bounds.csv) | Sharp bias bounds at a fixed total excess factual MSE, with attaining error directions checked against the loss budget. |
| [fixed_critical_limit.csv](fixed_critical_limit.csv) | Analytic coverage limit for the critical product rate and its large-sample numerical check. |
| [fixed_arm_signs.csv](fixed_arm_signs.csv) · [heterogeneous_signs.csv](heterogeneous_signs.csv) | Equal-loss and equal-bias configurations with different score dispersion, using independent arm signs or heterogeneous treatment effects. |
| [shared_sign_bounds.csv](shared_sign_bounds.csv) | Sharp absolute and standardized bias bounds for shared-arm signs. Each row includes an independently enumerated comparator. |
| [normal_ablation.csv](normal_ablation.csv) | Gaussian reference with fixed width from the population score SD, changing bias and then score variance, plus observed and recentered coverage. Loss columns are signed changes in probability units. |
| [mc_intervals.csv](mc_intervals.csv) | Wilson Monte Carlo intervals for each marginal coverage proportion. Use these to interpret cases with zero observed hits. |
| [equal-loss.png](equal-loss.png) · [rate-grid.png](rate-grid.png) | Headline comparison and the full crossed overlap and rate grid. |

## Refitted working models

| File | Role |
|---|---|
| [refit_parameters.csv](refit_parameters.csv) · [refit_support.csv](refit_support.csv) | Complete refit design and population support, including the stronger-outcome-signal perturbation. |
| [refit_population.csv](refit_population.csv) | Population predictive risks, AIPW bias, score SD and first-order SD accounting for nuisance refits. `bias_per_if_sd` uses the score scale and is multiplied by the square root of sample size for an estimate-scale drift. |
| [refit_summary.csv](refit_summary.csv) | Default refit runs. `rng_grid_index` is the scenario's position in the single seeded stream. `replay_refit_summary()` reproduces that archived position. `subset=all` covers all draws. `subset=tie` requires both validation tolerances. `coverage_if` uses the exact first-order SD, and `coverage_centered_if` also subtracts the exact limiting bias. `coverage_feasible_u` uses the estimated U-only variance with the original point estimate. `coverage_group_propensity_u` also uses the estimated group propensity for the point estimate. `mse_selected_coverage` follows the lower validation MSE model, with an exact tie choosing U-only. |
| [refit_bootstrap.csv](refit_bootstrap.csv) · [refit_interval_pairs.csv](refit_interval_pairs.csv) | Paired benchmark holding the U-only center fixed. Compares score, variance-only, empirical sandwich and full-refit bootstrap widths. Coverage uses `available_replicates` as its denominator. Paired counts use jointly available intervals. `outer_fallback_reps` counts original fits with at least one empty-cell fallback. `inner_fallback_draws` and `inner_total_draws` count within-fold bootstrap refits with a fallback and all such refits. Fallback counts are separate from interval availability. |
| [refit_fixed_signal_overlap.csv](refit_fixed_signal_overlap.csv) | Common covariates, error and assignment uniforms under two overlaps with the same outcome signal. Marginal results cover all runs and near ties. Cross-overlap paired differences use all matched draws. |
| [refit_heterogeneous.csv](refit_heterogeneous.csv) | Refit results with a binary treatment-effect modifier and analytically equal limiting factual outcome risk. |
| [refit_sensitivity.csv](refit_sensitivity.csv) | Near-tie counts and conditional coverage over validation sample sizes and MSE tolerances on common draws. Uses its own recorded seed, separate from the main refit grid. U-only and V-only share propensity predictions. |
| [refit_independent_population.csv](refit_independent_population.csv) · [refit_independent_propensity.csv](refit_independent_propensity.csv) | Separate propensity fits with equal limiting factual MSE and Brier risk. Coverage is tabulated across all draws and conditional on the MSE gate, Brier gate, or both. `mse_fail_count` and `brier_fail_count` count failures across all draws. Hit counts and Wilson Monte Carlo intervals accompany ordinary coverage. |
| [refit_independent_nonzero_population.csv](refit_independent_nonzero_population.csv) · [refit_independent_nonzero_bias.csv](refit_independent_nonzero_bias.csv) | Paired perturbation of the treatment-effect interaction. Each setting preserves equality of both limiting predictive risks across candidates. The second setting gives both candidates nonzero bias. Population bias and paired coverage changes are recorded. |
| [refit_continuous_selection.csv](refit_continuous_selection.csv) | Coverage after selecting by held-out factual MSE between two arm-specific linear regressions on continuous covariates. Rows distinguish all repetitions and near ties, with prespecified and selected Wald coverage, Wilson bounds and paired comparisons with U-only. |
| [refit_continuous_comparators.csv](refit_continuous_comparators.csv) | Ordinary and sandwich widths using the same cross-fitted center. Includes the expected coverage of independent random selection at the MSE selection frequency, the paired Monte Carlo error for their gap, empirical SDs, and marginal Gaussian coverage references on the `all` rows. `unavailable` counts draws with a non-estimable sandwich. |
| [refit_nonlinear_selection.csv](refit_nonlinear_selection.csv) · [refit_sparse_selection.csv](refit_sparse_selection.csv) | Prespecified spline benchmarks and an intentionally sparse case. Reports selection coverage, matched random expected coverage, rank fallbacks and unavailable intervals. `selected_noncoverage` is the complement of selected coverage among available intervals. |
| [refit_nonlinear_expanded.csv](refit_nonlinear_expanded.csv) | Replays the stronger outcome signal with a two-variable additive spline added. Compares the original two-candidate MSE rule, the expanded MSE rule and the prespecified two-variable candidate, with ordinary and sandwich intervals. |
| [refit_brier_screen.csv](refit_brier_screen.csv) | Independent validation policies when two variables affect assignment and one is prognostic only. Reports ordinary score coverage, candidate choices, factual MSE, Brier loss, fit fallbacks, unavailable intervals and paired differences from unrestricted MSE in two assignment regimes. |
| [refit_semisynthetic_selection.csv](refit_semisynthetic_selection.csv) | Corresponding interval and selection comparisons on paired 2019 Canadian labour-force covariates. Reports the exact equal-risk calibration, population biases, and coverage under simulated treatment and outcomes. |
| [reporting_example.csv](reporting_example.csv) | The first loss tie in a separate seeded run. Includes fold-level ATEs, pooled and grouped fitted propensity ranges on scored observations, the simulation's true propensity range, and the original, variance-only and group-propensity intervals. |
| [refit_perturbed.csv](refit_perturbed.csv) · [refit.png](refit.png) | Sensitivity to changing the outcome signal and figure for the main near-tie comparison. |

Comparator tables distinguish `available_count_u` and `available_count_v` from `mse_selected_available_count`. Each coverage rate divides its own hit count by its corresponding available count. Operational coverage divides selected hits by `reps_subset`. `count` and `matched_random_count` are jointly available counts used for the matched random expectation and comparison. Fields ending in `_both_available` give MSE policy or candidate coverage on that same support.

The count-based refit interface builds each repetition from the two estimation-fold counts and a holdout. `refit_draws()` records the estimation total as `estimation_n`, and `refit_summarize()` verifies that the supplied sample size agrees with the count totals in every repetition. [Refit entry points](../R/refit.R) · [R tests](../tests)

## Run the validation checks

Use R and Node.js from the checkout root to run the tests and check the published tables together.

```sh
make test && make check
```

### Check the published tables

Run `make check` to compare the browser data with the R validation tables.

```sh
make check
```

```text
node scripts/verify-demo.mjs
All embedded browser data match the R validation CSVs cell for cell.
Compared 144 fixed-model rows, 576 signed contributions, and 96 paired contrasts.
Verified 576 browser plot and comparison states against R output, including signed sums and coverage from hit counts.
Compared fixed-model Wald Wilson intervals for all 144 rows with validation/mc_intervals.csv.
Independently reconstructed Wald and recentered paired errors for 96 fixed contrasts, plus paired errors and Wilson bounds for 44 refit summaries.
Checked grouped-propensity coverage and Wilson bounds for 40 summaries, and validation gate counts and population losses for the separately fitted propensities.
```

### Check the interactive page

To check the interactive page with an installed copy of Google Chrome, run the browser smoke test from the checkout root.

```sh
pw_dir=$(mktemp -d)
npm install --prefix "$pw_dir" --cache "$pw_dir/cache" --no-save --no-package-lock playwright-core@1.65.2
NODE_PATH="$pw_dir/node_modules" node tests/browser.mjs
```

The first line of the test result shows the installed Chrome version.

```text
Chrome 158.0.8127.90 checked control updates, the coverage CSV download and the 390 px layout.
```
