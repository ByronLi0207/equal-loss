# equal-loss

A simulation study, with the R code behind it, of one question about doubly robust effect estimates: if two outcome models have the same prediction error, do they give equally good confidence intervals for the average treatment effect?

They do not. What matters is how the outcome model's errors line up with the errors of the propensity model. Two fitted models with the same mean squared error can leave the AIPW estimate unbiased or clearly biased.

## Get the code

Install R, then clone the repository. Run the examples from the checkout root. The R scripts only use base and recommended packages included with R.

```sh
git clone https://github.com/ByronLi0207/equal-loss.git
cd equal-loss
```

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

`R/fixed.R` computes AIPW scores from fitted nuisance models.

```r
source("R/fixed.R")
scores <- aipw_score(y = c(0, 2), a = c(0, 1), q = c(0.5, 0.5),
                     m0 = c(0, 0), m1 = c(1, 1))
scores                             # 1 3
mean(scores)                       # 2, the effect estimate
sd(scores) / sqrt(length(scores))  # 1, its standard error
```

`y` is the outcome, `a` the 0/1 treatment, `q` the fitted treatment probability, and `m0`, `m1` the fitted outcomes under control and treatment.

Open [docs/index.html](docs/index.html) directly in a browser to change the overlap, error rates and sign pattern.

### Compare two outcome models from a CSV

The file has one row per unit with `y,a,q,m0_a,m1_a,m0_b,m1_b`. The suffixes `_a` and `_b` label the two outcome models.

```sh
Rscript --vanilla scripts/compare-aipw.R examples/campaign-spend.csv
```

```csv
candidate,n,mse,ate,se,ci_lower,ci_upper,q_min,q_max
a,8,2087.5,158.272569444444,44.08813929216,71.8614042864257,244.683734602463,0.2,0.8
b,8,2087.5,52.4913194444444,27.0436994972009,-0.513357578793183,105.495996467682,0.2,0.8
```

Use UTF-8 CSV with one physical line per observation and at least two observations. Provide complete numeric data and out-of-sample predictions from both models on the same observations. The candidates share `q`, which must be strictly between 0 and 1.

Use unique column names. Headers may contain surrounding spaces and use either case. Extra columns, blank lines, a UTF-8 BOM, CRLF and quoted thousands separators such as `"1,240"` are accepted.

The output gives observed-arm MSE, the AIPW estimate, its score-based standard error and 95% Wald interval for independent observations, and the range of the fitted propensities. The example is synthetic customer spend in dollars.

## Reproducing the study

Use make, R 4.5.2 with PNG support, and Node.js 24.16.0 as pinned in [environment.lock](environment.lock).

```sh
make all
```

This runs the simulations, redraws the figures and runs the checks. `make test` runs the tests without rerunning the study.

## Limits

Treatments and outcomes are simulated throughout, including in the check that uses public regional covariates. The designs are deliberately simple, with known truth. The size of the effect in real data depends on the models and the data.

The method and all results are in [docs/results.md](docs/results.md) and [paper/method.md](paper/method.md).

MIT license.

Developed with AI coding assistants under the author's direction.
