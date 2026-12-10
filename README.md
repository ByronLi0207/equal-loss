# equal-loss

This simulation study is for analysts estimating the average effect of a treatment. It asks whether two outcome models with the same prediction error give equally reliable confidence intervals for that effect.

Coverage can differ sharply. It depends on how the outcome model's errors line up with errors in the estimated treatment probabilities.

## Get the code

Install R, then clone the repository. Run the examples from the checkout root. The R scripts only use base and recommended packages included with R.

```sh
git clone https://github.com/ByronLi0207/equal-loss.git
cd equal-loss
```

After cloning, open `docs/index.html` from the checkout in your browser. The page works offline. Change the sample size, overlap, error rate or sign pattern to see how coverage changes.

## See how equal prediction error changes coverage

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

Both models have the same prediction loss. One has a bias of about 0.15 against a true effect of 1. At 4,000 observations that bias pushes coverage of a nominal 95% interval far below 95%.

![Coverage of nominal 95% AIPW intervals against sample size, for outcome-model errors that cancel, partly cancel or reinforce the propensity errors. Coverage stays near 95% when they cancel and collapses as the sample grows when they reinforce.](validation/equal-loss.png)

When two candidates are nearly tied on validation loss, compare their effect estimates and intervals.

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

### Compare two outcome models from a CSV

The file has one row per unit with `y,a,q,m0_a,m1_a,m0_b,m1_b`. The suffixes `_a` and `_b` label the two outcome models.

```sh
Rscript --vanilla scripts/compare-aipw.R examples/campaign-spend.csv
```

```text
Estimated average treatment effects are 158.273 for model A and 52.4913 for model B.
Mean squared prediction errors are 2087.5 for model A and 2087.5 for model B.
Nominal 95% intervals are [71.8614, 244.684] for model A and [-0.513358, 105.496] for model B.
See README.md for when to use these intervals. Use --details for the full CSV output.
```

The example uses synthetic customer spend in dollars. The nominal 95% Wald intervals rely on independent observations and a reasonable normal approximation. A causal interpretation requires no unmeasured confounding and overlap between the treatment groups. Out-of-sample fitting can still leave model bias and reduce coverage. [Refitting results](docs/results.md#refitted-nuisance-models)

Use `--details` for CSV with more digits, score-based standard errors and the fitted probability range.

```sh
Rscript --vanilla scripts/compare-aipw.R --details examples/campaign-spend.csv
```

```csv
candidate,n,mse,ate,se,ci_lower,ci_upper,q_min,q_max
a,8,2087.5,158.272569444444,44.08813929216,71.8614042864257,244.683734602463,0.2,0.8
b,8,2087.5,52.4913194444444,27.0436994972009,-0.513357578793183,105.495996467682,0.2,0.8
```

Use UTF-8 CSV with one physical line per observation. Include both treated and control observations, with complete numeric data and out-of-sample predictions from both models on the same rows. The candidates share `q`, which must be strictly between 0 and 1.

Use unique column names. Headers may contain surrounding spaces and use either case. Extra columns, blank lines, a UTF-8 BOM, CRLF and quoted thousands separators such as `"1,240"` are accepted.

Run `Rscript --vanilla scripts/compare-aipw.R --help` for usage. It exits with status 0. An input with only one treatment group exits with status 1.

```text
Usage: Rscript --vanilla scripts/compare-aipw.R [--details] <predictions.csv>

Compare two outcome models using predictions on the same held-out observations.
The CSV needs y,a,q,m0_a,m1_a,m0_b,m1_b and rows from both treatment groups.
Use --details for CSV output with standard errors and the fitted probability range.
```

## Reproducing the study

Use make, R 4.5.2 with PNG support, and Node.js 24 or later. See [environment.lock](environment.lock).

```sh
make all
```

This runs the simulations, redraws the figures and runs the checks. `make test` runs the tests without rerunning the study.

To check the interactive page with an installed copy of Google Chrome, run the browser smoke test from the checkout root.

```sh
pw_dir=$(mktemp -d)
npm install --prefix "$pw_dir" --cache "$pw_dir/cache" --no-save --no-package-lock playwright-core@1.65.2
NODE_PATH="$pw_dir/node_modules" node tests/browser.mjs
```

```text
Chrome 158.0.8127.90 checked control updates, the coverage CSV download and the 390 px layout.
```

## Limits

Treatments and outcomes are simulated throughout, including in the check that uses public regional covariates. The designs are deliberately simple, with known truth. The size of the effect in real data depends on the models and the data.

The regional covariates use 2019 employment and participation rates from Statistics Canada, Table 14-10-0096-01, under the Statistics Canada Open Licence. [Source and licence](data/README.md)

The method and all results are in [docs/results.md](docs/results.md) and [paper/method.md](paper/method.md).

MIT license.

Developed with AI coding assistants under the author's direction.
