# Validation index

Run `make all` to regenerate the outputs and run the runnable checks. The simulated input distributions are specified by [the fixed design](../R/fixed.R) and [the refit design](../R/refit.R). The code generates every observation from the stated finite distributions. The generated tables and figures are distributed with the study under the [MIT license](../LICENSE). See [the technical note](../paper/method.md) for estimands, assumptions and formulas.

## Fixed working models

| File | Role |
|---|---|
| [fixed_config.csv](fixed_config.csv) | Seeds, sample sizes, repetition counts, outcome noise, overlap and rate settings. |
| [fixed_strata.csv](fixed_strata.csv) | Joint-support parameters and signed bias contribution for each stratum. |
| [fixed_coverage.csv](fixed_coverage.csv) | Coverage and hit counts, exact and Monte Carlo bias, score SD, empirical estimator SD, mean SE and width, normal-reference and recentered coverage, predictive losses. The headline uses good overlap, fixed errors and sample size 4,000. |
| [fixed_pairs.csv](fixed_pairs.csv) | Paired coverage differences, their Monte Carlo SEs and the four joint counts. |
| [fixed_checks.csv](fixed_checks.csv) | Calculated and reference values for each analytic check. |
| [score_reference.csv](score_reference.csv) | Discrepancies against separately implemented scalar support enumeration. |
| [paired_reference.csv](paired_reference.csv) | Discrepancies after reconstructing paired statistics directly from joint counts. |
| [shared_sign_bounds.csv](shared_sign_bounds.csv) | Sharp absolute and standardized bias bounds for shared-arm signs. Each row includes an independently enumerated comparator. |
| [normal_ablation.csv](normal_ablation.csv) | Normal coverage after changing bias and then score variance, plus observed and recentered coverage. Loss columns are signed changes in probability units. |
| [mc_intervals.csv](mc_intervals.csv) | Wilson Monte Carlo intervals for each marginal coverage proportion. Use these to interpret cases with zero observed hits. |
| [equal-loss.png](equal-loss.png) · [rate-grid.png](rate-grid.png) | Headline comparison and the full crossed overlap and rate grid. |

## Refitted working models

| File | Role |
|---|---|
| [refit_parameters.csv](refit_parameters.csv) · [refit_support.csv](refit_support.csv) | Complete refit design and population support, including the stronger-outcome-signal perturbation. |
| [refit_population.csv](refit_population.csv) | Population predictive risks, AIPW bias, score SD and first-order SD accounting for nuisance refits. `bias_per_if_sd` uses the score scale and is multiplied by the square root of sample size for an estimate-scale drift. |
| [refit_summary.csv](refit_summary.csv) | Default refit runs. `subset=all` covers all draws, `subset=tie` conditions on both validation losses falling within the declared tolerances. The `u`, `v` and `correct` suffixes refer to the three fitted models. `coverage_if` uses the exact first-order SD, and `coverage_centered_if` also subtracts the exact limiting bias. |
| [reporting_example.csv](reporting_example.csv) | The first loss tie from a separate seeded run, presented as an example report. |
| [refit_perturbed.csv](refit_perturbed.csv) · [refit.png](refit.png) | Sensitivity to changing the outcome signal and figure for the main near-tie comparison. |

The [R tests](../tests) cover hand-checkable scores, analytic limits, the two doubly robust corners, reconstruction of the refit influence function by independent numerical differentiation, and fold predictions checked against individual observations. [Browser parity](browser-parity.txt) records the independent checks of the browser asset, summaries and paired Monte Carlo errors.
