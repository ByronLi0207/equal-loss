# Equal Loss: AIPW interval coverage at equal prediction loss

![Observed AIPW interval coverage by sample size for cancelling, partly cancelling and reinforcing outcome-model errors.](validation/equal-loss.png)

<sub>Coverage of nominal 95% intervals for the average treatment effect (ATE), from paired simulations with equal outcome prediction losses in each stratum and treatment arm.</sub>

Equal Loss studies how the direction of outcome prediction errors affects augmented inverse probability weighting (AIPW). At **4,000 observations**, the interval covered the true ATE in **95.25%** of simulations with cancelling errors and **1.00%** with reinforcing errors. The [interactive article](docs/index.html) lets you vary overlap, error rates and sign patterns in the same experiment. [Fixed-model results](validation/fixed_coverage.csv)

## Installation

Install [R](https://cran.r-project.org/) and [Node.js](https://nodejs.org/) at the versions in [environment.lock](environment.lock). Figure generation uses R’s native PNG device.

## Usage

From the project root, run the analysis, rebuild the figures and browser data, and run the checks.

```sh
make all
```

Open `docs/index.html` locally to explore the results. The `docs/` directory can also serve as a static site. With Chrome installed, `node tests/browser.mjs` checks the coverage controls, displays and refit diagnostics.

## Method

For stratum $x$, let $w_x$ be its mass, $e_x$ its true treatment propensity and $q_x$ its working propensity. Let $d_{ax}=g_a(x)-m_a(x)$ be the working outcome error in arm $a$. The stratum’s AIPW bias contribution under the data-generating model is

$$
B_x=w_x(q_x-e_x)\left(\frac{d_{1x}}{q_x}+\frac{d_{0x}}{1-q_x}\right).
$$

Squared prediction loss fixes the magnitude of these outcome errors on the finite support. Flipping their signs leaves the loss unchanged while changing the signed sum of the contributions. The technical note derives sharp bounds under cellwise fixed loss and under fixed total factual loss. It also derives a standardized bound for shared-arm signs and a constant treatment effect. [Technical note](paper/method.md) · [Exact sign checks](validation/shared_sign_bounds.csv)

## Validation

### Fixed nuisance models

At the highlighted sample size, the paired coverage gap is **94.25 percentage points**, with a paired Monte Carlo standard error of **0.34 points**. The reinforcing bias is **4.32** population standard errors. The normal reference gives **0.91%** coverage and subtracting the exact bias from the same simulated estimates restores coverage to **95.50%**. The rate grid shows how improving nuisance estimates and weaker overlap change the finite-sample behavior. [Paired counts](validation/fixed_pairs.csv) · [Bias and variance ablation](validation/normal_ablation.csv) · [Rate grid](validation/rate-grid.png)

All rates use common draws at the same sample size and overlap, so the coinciding designs at the smallest sample size have identical simulation results. The critical product rate has a nonvanishing limiting shift when the signed contributions reinforce. With heterogeneous effects, the finite-support example gives different variances at the same loss and zero bias. [Critical-rate limit](validation/fixed_critical_limit.csv) · [Fixed total loss bound](validation/fixed_risk_bounds.csv) · [Heterogeneous effect example](validation/heterogeneous_signs.csv)

### Refitted nuisance models

With good overlap at **4,000 observations**, **60.85%** of paired runs meet the declared independent-validation loss tolerances. In that subset, the two prespecified candidates cover **92.63%** and **28.95%**, a **63.68-point** gap with paired Monte Carlo standard error **0.91 points**. Under weak overlap, one of those candidates has zero limiting bias, yet its average score standard error is **0.03174** versus empirical estimator SD **0.05915** across all runs at that sample size. Using the exact first-order variance in the simulation raises its coverage to **94.63%**. [Refit results](validation/refit_summary.csv) · [Perturbation](validation/refit_perturbed.csv) · [Refit figure](validation/refit.png)

The feasible U-only interval uses the opposite fold to estimate the group propensity for its standard error and keeps the original point estimate. Under weak overlap at that same sample size, its coverage is **94.93%**, compared with **70.68%** for the ordinary score interval. With better overlap and the same MSE tolerance, increasing the independent validation sample from **500** to **20,000** changes the near-tie rate from **32.98%** to **97.50%**. These candidates share propensity predictions, so the Brier comparison always passes. [Feasible coverage](validation/refit_summary.csv) · [Validation sensitivity](validation/refit_sensitivity.csv)

## Limitations

All data are synthetic. The study assumes observed confounders, positive treatment probabilities and deliberately simple candidate classes. The tie frequencies describe this particular calibrated design and validation sample. The exact bias and first-order variance corrections require the simulated truth. [Validation index](validation/README.md)

## Reporting near-tied validation losses

Keep the target population, estimand and evaluation folds fixed. State the loss differences and tolerance, then show both ATE estimates, intervals, propensity overlap and fold variation. A disagreement is evidence that the analysis is sensitive to the chosen nuisance models. Agreement in prediction or estimates leaves the signed nuisance error and inferential validity unresolved. [Reporting example](paper/method.md#reporting-near-tied-validation-losses)

## Related methods

The bias identity is established. Existing misspecification studies derive it, and AIPW and DoubleML already provide estimation routines and simulation examples. Equal Loss contributes a controlled sign experiment under exact cellwise predictive loss, a sharp standardized-bias calculation for its shared-sign family, and a refitted example where identical limiting predictive loss hides both bias and variance failure. [Bias identity](https://doi.org/10.1002/bimj.202100118) · [AIPW](https://yqzhong7.github.io/AIPW/reference/AIPW_nuis.html) · [DoubleML coverage](https://docs.doubleml.org/doubleml-coverage/irm/irm.html)

## Citation and license

Use the metadata in [CITATION.cff](CITATION.cff) to cite the study. The project and generated results are provided under the [MIT license](LICENSE).
