# Equal Loss: AIPW interval coverage at equal prediction loss

![Observed AIPW interval coverage by sample size for cancelling, partly cancelling and reinforcing outcome-model errors.](validation/equal-loss.png)

<sub>Coverage of nominal 95% intervals for the average treatment effect (ATE), from paired simulations with equal population mean squared prediction error in each stratum and treatment arm.</sub>

Equal Loss studies how the direction of outcome prediction errors affects augmented inverse probability weighting (AIPW). With better overlap and **4,000 observations**, changing the error signs alone produced a **94.25-percentage-point** coverage gap. Vary overlap, error rates and sign patterns to see when the gap persists. [Interactive article](docs/index.html) · [Fixed-model results](validation/fixed_coverage.csv)

## Installation

Install R and Node.js at the versions in `environment.lock`. The charts use R's native PNG device and the repository's figure style, which selects Arial and Georgia where available. [R](https://cran.r-project.org/) · [Node.js](https://nodejs.org/) · [Environment lock](environment.lock) · [Figure style](R/figure_style.R)

## Usage

From the project root, run the analysis, rebuild the figures and browser data, and run the checks.

```sh
make all
```

Open `docs/index.html` locally to explore the results. The `docs/` directory can also serve as a static site. With Chrome installed, `node tests/browser.mjs` checks the coverage controls, displays and refit diagnostics.

### Call the R functions

From the repository root, use the core score function on observations with already fitted nuisance predictions. This example also retrieves the exact population moments of a synthetic design.

```r
source("R/fixed.R")
scores <- aipw_score(y = c(0, 2), a = c(0, 1), q = c(0.5, 0.5),
                     m0 = c(0, 0), m1 = c(1, 1))
mean(scores)

design <- fixed_design(n = 4000L, overlap = "good", rate = "fixed", alignment = "reinforcing")
moments <- fixed_moments(design)
c(ate = moments$truth, bias = moments$bias, expected_mse = moments$mse)
```

`aipw_score()` takes equally long, nonempty vectors of finite values. Treatment `a` is binary and also accepts a logical vector. `q` contains fitted probabilities strictly between zero and one. `m0` and `m1` contain fitted outcomes under control and treatment for the same rows. The function returns one score per observation. For `fixed_design()`, `n` is an integer of at least 250. The overlap options are `good` and `weak`. The rate and alignment options are listed in the design function. [R entry points](R/fixed.R)

## Method

For stratum $x$, let $w_x$ be its mass, $e_x$ its true treatment propensity and $q_x$ its working propensity. Let $d_{ax}=g_a(x)-m_a(x)$ be the working outcome error in arm $a$. The stratum’s AIPW bias contribution under the data-generating model is

$$
B_x=w_x(q_x-e_x)\left(\frac{d_{1x}}{q_x}+\frac{d_{0x}}{1-q_x}\right).
$$

The squared outcome errors determine expected factual prediction loss in each cell. Flipping their signs preserves this expectation while changing the signed bias. Observed squared errors can differ because they also depend on the outcome noise. The technical note gives sharp bias bounds for the discrete sign patterns, the Riesz norm bound at fixed total excess risk, and a standardized bound for shared-arm signs and a constant effect. [Technical note](paper/method.md) · [Exact sign checks](validation/shared_sign_bounds.csv)

## Validation

### Fixed nuisance models

At the highlighted sample size, the paired coverage gap is **94.25 percentage points**, with a paired Monte Carlo standard error of **0.34 points**. The reinforcing bias is **4.32** population standard errors. The normal reference gives **0.91%** coverage and subtracting the exact bias from the same simulated estimates restores coverage to **95.50%**. The rate grid shows how improving nuisance estimates and weaker overlap change the finite-sample behavior. [Paired counts](validation/fixed_pairs.csv) · [Bias and variance ablation](validation/normal_ablation.csv) · [Rate grid](validation/rate-grid.png)

All rates use common draws at the same sample size and overlap, so the coinciding designs at the smallest sample size have identical simulation results. The critical product rate has a nonvanishing limiting shift when the signed contributions reinforce. With heterogeneous effects, the finite-support example gives different variances at the same loss and zero bias. [Critical-rate limit](validation/fixed_critical_limit.csv) · [Fixed total loss bound](validation/fixed_risk_bounds.csv) · [Heterogeneous effect example](validation/heterogeneous_signs.csv)

### Refitted nuisance models

With good overlap at **4,000 observations**, **60.85%** of paired runs meet the declared independent-validation loss tolerances. In that subset, the two prespecified candidates cover **92.63%** and **28.95%**, a **63.68-point** gap with paired Monte Carlo standard error **0.91 points**. Under weak overlap, one of those candidates has zero limiting bias, yet its average score standard error is **0.03174** versus empirical estimator SD **0.05915** across all runs at that sample size. The archived grid records each setting's stream position. Source `R/refit.R` and `analysis/refit_study.R` in R, then use `replay_refit_summary("good", 4000L)` to reproduce the highlighted setting. [Refit results](validation/refit_summary.csv) · [Refit figure](validation/refit.png) · [Replay code](analysis/refit_study.R)

Under weak overlap, the feasible U-only interval uses a fold-fitted group propensity for its standard error and keeps the original point estimate. Coverage is **94.93%** using that standard error and **94.67%** when also using the group propensity for the point estimate, compared with **70.68%** for the ordinary interval on the same runs. For an unequal **80/20** split, the separate benchmark finds **939/1,000** hits with the fold-weighted variance correction and **477/1,000** with the ordinary score interval. The benchmark also reports joint hit counts for the empirical sandwich and full-refit bootstrap across overlap, sample size and fold allocation. [Propensity comparison](validation/refit_summary.csv) · [Interval benchmark](validation/refit_bootstrap.csv) · [Joint hit counts](validation/refit_interval_pairs.csv)

Holding the outcome coefficients fixed, weaker overlap reduces U-only ordinary coverage from **93.12%** to **70.75%** in paired draws. The variance-only interval covers **95.22%** and **94.83%**, with a wider mean interval under weaker overlap. In a separate sparse benchmark, the sandwich is unavailable in **3/100** draws. The table reports coverage among available intervals and counts for paired comparisons. [Fixed-signal overlap](validation/refit_fixed_signal_overlap.csv) · [Sparse benchmark](validation/refit_bootstrap.csv)

In the shared-propensity design, the validation Brier comparison always passes. A separate experiment fits two different propensity models with the same population Brier risk. Among **1,755** pairs passing both validation gates, ordinary intervals cover in **1,669** U-only runs and **0** V-only runs. The Wilson upper bound for the zero count is **0.218%**. [Validation sensitivity](validation/refit_sensitivity.csv) · [Separate propensity experiment](validation/refit_independent_propensity.csv)

In the continuous weak-overlap experiment at **4,000** observations, ordinary intervals cover in **49.50%** of draws after choosing by validation MSE and **49.16%** in expectation under independent random selection at the same model-choice frequency. The U-only sandwich interval covers **95.30%** when prespecified, while selecting between the sandwich intervals by MSE gives **51.10%**. A finite-support perturbation separately shows that equal limiting MSE and Brier risk can accompany two biased candidates. [Selection and variance comparisons](validation/refit_continuous_comparators.csv) · [Equal-risk perturbation](validation/refit_independent_nonzero_bias.csv)

In the nonlinear benchmark, two arm-specific spline models compete on independent validation MSE without equating their population risks. In the setting where V-only has lower population MSE, it is selected in **1,191/1,200** runs. The selected sandwich interval covers **1.00%**, compared with **93.17%** for prespecified U-only. [Nonlinear selection results](validation/refit_nonlinear_selection.csv)

On the same nonlinear draws, making a two-variable spline eligible raises the selected sandwich coverage to **81.67%**. In a separate design with two assignment predictors and a prognostic variable, screening on held-out Brier loss before selecting by MSE gives **93.10%** ordinary coverage versus **76.40%** for unrestricted MSE when both assignment predictors carry substantial signal. The screen gives **92.60%** versus **91.90%** when V has weaker assignment signal. [Expanded candidate set](validation/refit_nonlinear_expanded.csv) · [Propensity screen](validation/refit_brier_screen.csv)

The semi-synthetic check resamples 2019 employment and participation rates from **33** Canadian metropolitan areas. These covariates are highly correlated (**0.9837**). With simulated treatment and outcomes, **1,993/2,000** repetitions pass the near-tie rule. The sandwich interval selected by MSE has a **93.55%** simulated hit rate. The matched random rule's estimated expected coverage is **93.92%**. [Semi-synthetic results](validation/refit_semisynthetic_selection.csv) · [Statistics Canada source and licence](data/README.md)

## Limitations

Treatment and outcomes are simulated throughout, including in the check that uses public regional covariates. The study assumes observed confounders, positive treatment probabilities and deliberately simple candidates. The reported near-tie frequencies apply to the specified designs and validation sizes. The oracle bias and variance calculations use known features of the simulations. [Validation index](validation/README.md)

## Reporting near-tied validation losses

Keep the target population, estimand and evaluation folds fixed. State the loss differences and tolerance, then show both ATE estimates, intervals, propensity overlap and fold variation. A disagreement is evidence that the analysis is sensitive to the chosen nuisance models. Agreement in prediction or estimates leaves the signed nuisance error and inferential validity unresolved. [Reporting example](paper/method.md#reporting-near-tied-validation-losses)

## Related methods

The bias identity is established. Existing misspecification studies derive it, and AIPW and DoubleML already provide estimation routines and simulation examples. Equal Loss contributes a controlled sign experiment under exact cellwise predictive loss, a sharp standardized-bias calculation for its shared-sign family, and a refitted example where identical limiting predictive loss hides both bias and variance failure. [Bias identity](https://doi.org/10.1002/bimj.202100118) · [AIPW](https://yqzhong7.github.io/AIPW/reference/AIPW_nuis.html) · [DoubleML coverage](https://docs.doubleml.org/doubleml-coverage/irm/irm.html)

## Citation and license

Use the citation metadata to cite the study. The code and original analysis use the MIT license. The data note records the separate source terms for the regional covariates. [Citation metadata](CITATION.cff) · [MIT license](LICENSE) · [Data licence](data/README.md)
