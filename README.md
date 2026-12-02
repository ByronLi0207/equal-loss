# Equal Loss

Equal Loss tests whether identical predictive loss can hide failures of augmented inverse probability weighting (AIPW) intervals for the average treatment effect (ATE). In a controlled simulation at **4,000 observations**, the same nominal **95%** interval covered **95.25%** of the time when outcome errors cancelled and **1.00%** when they reinforced. Open the [interactive study](docs/index.html) from a checkout to change the overlap, error rates and signs. [Fixed-model results](validation/fixed_coverage.csv)

![Coverage across sample sizes for three equal-loss sign patterns, with positive and negative stratum bias contributions shown beside the curves.](validation/equal-loss.png)

```sh
make all
```

Run from the project root with [R](https://cran.r-project.org/) and [Node.js](https://nodejs.org/) at the versions in [environment.lock](environment.lock). Figure generation uses R’s native PNG device. This rebuilds the synthetic results, figures and offline demo, runs the unit tests, and verifies the browser values. The checked-in demo opens directly from `docs/index.html` and the `docs/` directory can serve as a static site.

## Why equal loss hides bias

For stratum $x$, let $w_x$ be its mass, $e_x$ its true treatment propensity and $q_x$ the working propensity. Let $d_{ax}=g_a(x)-m_a(x)$ be the working outcome error in arm $a$. The stratum’s AIPW bias contribution under the data-generating model is

$$
B_x=w_x(q_x-e_x)\left(\frac{d_{1x}}{q_x}+\frac{d_{0x}}{1-q_x}\right).
$$

Squared prediction loss fixes the magnitude of these outcome errors on the finite support. Flipping their signs leaves the loss unchanged while changing the signed sum of the contributions. The note derives a sharp bound on both absolute bias and, for shared-arm signs and a constant treatment effect, bias in standard-error units. [Technical note](paper/method.md) · [Exact sign checks](validation/shared_sign_bounds.csv)

## What the checks show

**Fixed nuisance models.** At the highlighted sample size, the paired coverage gap is **94.25 percentage points**, with a paired Monte Carlo standard error of **0.34 points**. The reinforcing bias is **4.32** population standard errors. The normal reference gives **0.91%** coverage and subtracting the exact bias from the same simulated estimates restores coverage to **95.50%**. The rate grid shows how improving nuisance estimates and weaker overlap change the finite-sample behavior. [Paired counts](validation/fixed_pairs.csv) · [Bias and variance ablation](validation/normal_ablation.csv) · [Rate grid](validation/rate-grid.png)

**Refitted nuisance models.** With good overlap at **4,000 observations**, **60.85%** of paired runs meet the declared independent-validation loss tolerances. In that subset, the two prespecified candidates cover **92.63%** and **28.95%**, a **63.68-point** gap with paired Monte Carlo standard error **0.91 points**. Under weak overlap, one of those candidates has zero limiting bias, yet its average score standard error is **0.03174** versus empirical estimator SD **0.05915** across all runs at that sample size. Using the exact first-order variance in the simulation raises its coverage to **94.63%**. [Refit results](validation/refit_summary.csv) · [Perturbation](validation/refit_perturbed.csv) · [Refit figure](validation/refit.png)

## What to report when validation losses are close

Keep the target population, estimand and evaluation folds fixed. State the loss differences and tolerance, then show both ATE estimates, intervals, propensity overlap and fold variation. A disagreement is evidence that the analysis is sensitive to the chosen nuisance models. Agreement in prediction or estimates leaves the signed nuisance error and inferential validity unresolved. The exact bias and first-order variance corrections here require the simulated truth. [Reporting example and limits](paper/method.md#using-the-result)

## Relationship to existing work

The bias identity is established. Existing misspecification studies derive it, and AIPW and DoubleML already provide estimation routines and simulation examples. Equal Loss contributes a controlled sign experiment under exact cellwise predictive loss, a sharp standardized-bias calculation for its shared-sign family, and a refitted example where identical limiting predictive loss hides both bias and variance failure. [Bias identity](https://doi.org/10.1002/bimj.202100118) · [AIPW](https://yqzhong7.github.io/AIPW/reference/AIPW_nuis.html) · [DoubleML coverage](https://docs.doubleml.org/doubleml-coverage/irm/irm.html)

All data are synthetic. The study assumes observed confounders, positive treatment probabilities and deliberately simple candidate classes. The tie frequencies describe this particular calibrated design and validation sample. The repository is an executable research study with base R functions and an offline browser interface. [Validation index](validation/README.md) · [License](LICENSE) · [Citation](CITATION.cff)
