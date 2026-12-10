# equal-loss

A simulation study, with the R code behind it, of one question about doubly robust effect estimates: if two outcome models have the same prediction error, do they give equally good confidence intervals for the average treatment effect?

They do not. What matters is how the outcome model's errors line up with the errors of the propensity model. Two fitted models with the same mean squared error can leave the AIPW estimate unbiased or clearly biased.

```r
source("R/fixed.R")

reinforcing <- fixed_moments(fixed_design(n = 4000L, overlap = "good", rate = "fixed", alignment = "reinforcing"))
cancelling  <- fixed_moments(fixed_design(n = 4000L, overlap = "good", rate = "fixed", alignment = "cancelling"))

round(c(bias = reinforcing$bias, expected_mse = reinforcing$mse), 4)
#>         bias expected_mse
#>       0.1469       1.1225
round(c(bias = cancelling$bias, expected_mse = cancelling$mse), 4)
#>         bias expected_mse
#>       0.0000       1.1225
```

The same prediction loss, and a bias of 0.15 against a true effect of 1 in one case and none in the other. With 4,000 observations that bias is enough to push the coverage of a nominal 95% interval far below 95%:

![Coverage of nominal 95% AIPW intervals against sample size, for outcome-model errors that cancel, partly cancel or reinforce the propensity errors. Coverage stays near 95% when they cancel and collapses as the sample grows when they reinforce.](validation/equal-loss.png)

The practical point: choosing the outcome model by validation loss alone does not tell you which candidate gives valid intervals. When two candidates are nearly tied on loss, report the effect estimate under both.

## Using the code

The repository is a set of R scripts, not a package. It needs R (base packages only) and, for the browser page and the full reproduction, Node.js.

`R/fixed.R` has the AIPW score itself, which works on any data once the nuisance models are fitted:

```r
source("R/fixed.R")
scores <- aipw_score(y = c(0, 2), a = c(0, 1), q = c(0.5, 0.5),
                     m0 = c(0, 0), m1 = c(1, 1))
scores        # 1 3
mean(scores)  # 2, the effect estimate; sd(scores) / sqrt(n) is its standard error
```

`y` is the outcome, `a` the 0/1 treatment, `q` the fitted treatment probability, and `m0`, `m1` the fitted outcomes under control and treatment.

[docs/index.html](docs/index.html) is a page where the overlap, the error rates and the sign pattern can be changed. It runs from a local copy.

### Compare two outcome models from a CSV

The file has one row per unit: the outcome `y`, the treatment `a`, the fitted treatment probability `q`, and each candidate's fitted outcomes as `m0_<name>` and `m1_<name>`.

```sh
Rscript --vanilla scripts/compare-aipw.R examples/campaign-spend.csv
```

```csv
candidate,n,mse,ate,se,ci_lower,ci_upper,q_min,q_max
a,8,2087.5,158.272569444444,44.08813929216,71.8614042864257,244.683734602463,0.2,0.8
b,8,2087.5,52.4913194444444,27.0436994972009,-0.513357578793183,105.495996467682,0.2,0.8
```

Provide out-of-sample predictions on the same observations in `y,a,q,m0_a,m1_a,m0_b,m1_b`. The candidates share `q`, which must be strictly between 0 and 1. The suffixes `_a` and `_b` identify the candidate models. The command accepts case-insensitive headers, extra columns, blank lines, a UTF-8 BOM, CRLF, and quoted thousands separators such as `"1,240"`. Use one physical line per observation and at least two observations.

The output gives observed-arm MSE, the AIPW estimate, its score-based standard error and 95% Wald interval for independent observations, and the range of the fitted propensities. The example is synthetic customer spend in dollars.

## Reproducing the study

```sh
make all
```

runs the simulations, redraws the figures and runs the checks. `make test` runs the checks alone. The versions used are in `environment.lock`.

## Limits

Treatments and outcomes are simulated throughout, including in the check that uses public regional covariates. The designs are deliberately simple, with known truth. The size of the effect in real data depends on the models and the data.

The method and all results are in [docs/results.md](docs/results.md) and [paper/method.md](paper/method.md).

MIT license.

Developed with AI coding assistants under the author's direction.
