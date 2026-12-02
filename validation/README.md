# Validation index

Run `make all` to regenerate the outputs and run the checks. The simulations generate treatment and outcomes from stated designs, including a semi-synthetic check that uses a frozen public covariate extract. The data note records the source and terms for that extract and the associated experiment. [Fixed design](../R/fixed.R) · [Finite refit design](../R/refit.R) · [Continuous design](../analysis/continuous_refit.R) · [Technical note](../paper/method.md) · [Data source and licence](../data/README.md) · [MIT license](../LICENSE)

## Fixed working models

| File | Role |
|---|---|
| [fixed_config.csv](fixed_config.csv) | Seeds, sample sizes, repetition counts, outcome noise, overlap and rate settings. |
| [fixed_strata.csv](fixed_strata.csv) | Joint-support parameters and signed bias contribution for each stratum. |
| [fixed_coverage.csv](fixed_coverage.csv) | Coverage and hit counts, exact and Monte Carlo bias, score SD, empirical estimator SD, mean SE and width, normal-reference and recentered coverage, and population predictive losses. The headline uses good overlap, fixed errors and sample size 4,000. |
| [fixed_pairs.csv](fixed_pairs.csv) | Paired coverage differences, their Monte Carlo SEs and the four joint counts, for ordinary Wald and oracle-recentered intervals. |
| [fixed_risk_bounds.csv](fixed_risk_bounds.csv) | Sharp bias bounds at a fixed total excess factual MSE, with attaining error directions checked against the loss budget. |
| [fixed_critical_limit.csv](fixed_critical_limit.csv) | Analytic coverage limit for the critical product rate and its large-sample numerical check. |
| [fixed_arm_signs.csv](fixed_arm_signs.csv) · [heterogeneous_signs.csv](heterogeneous_signs.csv) | Equal-loss and equal-bias configurations with different score dispersion, using independent arm signs or heterogeneous treatment effects. |
| [fixed_checks.csv](fixed_checks.csv) | Calculated and reference values for each analytic check. |
| [score_reference.csv](score_reference.csv) | Discrepancies against separately implemented scalar support enumeration. |
| [paired_reference.csv](paired_reference.csv) | Discrepancies after reconstructing paired statistics directly from joint counts. |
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
| [refit_bootstrap.csv](refit_bootstrap.csv) · [refit_interval_pairs.csv](refit_interval_pairs.csv) | Paired benchmark holding the U-only center fixed. Compares score, variance-only, empirical sandwich and full-refit bootstrap widths. Coverage uses `available_replicates` as its denominator. Paired counts use jointly available intervals. `unavailable_replicates` and `unavailable_rate` track failures, including sparse sandwich cases. |
| [refit_fixed_signal_overlap.csv](refit_fixed_signal_overlap.csv) | Common covariates, error and assignment uniforms under two overlaps with the same outcome signal. Marginal results cover all runs and near ties. Cross-overlap paired differences use all matched draws. |
| [refit_heterogeneous.csv](refit_heterogeneous.csv) | Refit results with a binary treatment-effect modifier and analytically equal limiting factual outcome risk. |
| [refit_sensitivity.csv](refit_sensitivity.csv) | Near-tie counts and conditional coverage over validation sample sizes and MSE tolerances on common draws. Uses its own recorded seed, separate from the main refit grid. U-only and V-only share propensity predictions. |
| [refit_independent_population.csv](refit_independent_population.csv) · [refit_independent_propensity.csv](refit_independent_propensity.csv) | Separate propensity fits with equal limiting factual MSE and Brier risk. Coverage is tabulated across all draws and conditional on the MSE gate, Brier gate, or both. `mse_fail_count` and `brier_fail_count` count failures across all draws. Hit counts and Wilson Monte Carlo intervals accompany ordinary coverage. |
| [refit_independent_nonzero_population.csv](refit_independent_nonzero_population.csv) · [refit_independent_nonzero_bias.csv](refit_independent_nonzero_bias.csv) | Paired perturbation of the treatment-effect interaction. Each setting preserves equality of both limiting predictive risks across candidates. The second setting gives both candidates nonzero bias. Population bias and paired coverage changes are recorded. |
| [refit_continuous_selection.csv](refit_continuous_selection.csv) | Coverage after selecting by held-out factual MSE between two arm-specific linear regressions on continuous covariates. Rows distinguish all repetitions and near ties, with prespecified and selected Wald coverage, Wilson bounds and paired comparisons with U-only. |
| [refit_continuous_comparators.csv](refit_continuous_comparators.csv) | Ordinary and sandwich widths using the same cross-fitted center. Includes the expected coverage of independent random selection at the MSE selection frequency, the paired Monte Carlo error for their gap, empirical SDs, and marginal Gaussian coverage references on the `all` rows. `unavailable` counts draws with a non-estimable sandwich. |
| [refit_nonlinear_selection.csv](refit_nonlinear_selection.csv) | Two prespecified outcome signals with different population MSEs, fitted with arm-specific splines. Reports selection coverage, matched random coverage, rank fallbacks, and unavailable intervals. `selected_noncoverage` is the complement of selected coverage among available intervals. |
| [refit_semisynthetic_selection.csv](refit_semisynthetic_selection.csv) | Corresponding interval and selection comparisons on paired 2019 Canadian labour-force covariates. Reports the exact equal-risk calibration, population biases, and coverage under simulated treatment and outcomes. |
| [reporting_example.csv](reporting_example.csv) | The first loss tie in a separate seeded run. Includes fold-level ATEs, pooled and grouped fitted propensity ranges on scored observations, the simulation's true propensity range, and the original, variance-only and group-propensity intervals. |
| [refit_perturbed.csv](refit_perturbed.csv) · [refit.png](refit.png) | Sensitivity to changing the outcome signal and figure for the main near-tie comparison. |

The [R tests](../tests) cover hand-checkable scores, analytic limits, the two doubly robust corners, reconstruction of the refit influence function by independent numerical differentiation, and fold predictions checked against individual observations. [Browser parity](browser-parity.txt) records the independent checks of the browser asset, summaries and paired Monte Carlo errors.
