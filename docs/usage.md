# Usage

Run the examples from the checkout root. See [Get the code](../README.md#get-the-code) for setup.

## Compare two outcome models from a CSV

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

The example uses synthetic customer spend in dollars. The nominal 95% Wald intervals rely on independent observations and a reasonable normal approximation. A causal interpretation requires no unmeasured confounding and overlap between the treatment groups. Out-of-sample fitting can still leave model bias and reduce coverage. [Refitting results](results.md#refitted-nuisance-models)

Use UTF-8 CSV with one physical line per observation. Include both treated and control observations, with complete numeric data and out-of-sample predictions from both models on the same rows. The candidates share `q`, which must be strictly between 0 and 1.

Use unique column names. Headers may contain surrounding spaces and use either case. Extra columns, blank lines, a UTF-8 BOM, CRLF and quoted thousands separators such as `"1,240"` are accepted.

## Export the comparison as CSV

Use `--details` for CSV with more digits, score-based standard errors and the fitted probability range.

```sh
Rscript --vanilla scripts/compare-aipw.R --details examples/campaign-spend.csv
```

```csv
candidate,n,mse,ate,se,ci_lower,ci_upper,q_min,q_max
a,8,2087.5,158.272569444444,44.08813929216,71.8614042864257,244.683734602463,0.2,0.8
b,8,2087.5,52.4913194444444,27.0436994972009,-0.513357578793183,105.495996467682,0.2,0.8
```

## Estimate the difference between the models

From the cloned repository root, run this example on synthetic monthly customer spend in dollars.

```sh
Rscript --vanilla scripts/compare-aipw.R --diagnostics examples/promotion-orders.csv
```

```text
A minus B is 11.8825 (SE 20.1175, nominal 95% Wald interval [-27.5471, 51.312]). The interval includes zero.
```

Use `--diagnostics` alone for the A minus B conclusion. The estimate averages the per-unit AIPW score differences. The standard error is their sample standard deviation divided by the square root of the sample size. The nominal 95% Wald interval uses the conditions above and includes zero in this example.

## Export the paired difference and weights

```sh
Rscript --vanilla scripts/compare-aipw.R --diagnostics --details examples/promotion-orders.csv
```

```csv
n,delta_ate,delta_se,delta_ci_lower,delta_ci_upper,control_n,control_q_min,control_q_max,control_weight_min,control_weight_max,control_max_weight_share,treated_n,treated_q_min,treated_q_max,treated_weight_min,treated_weight_max,treated_max_weight_share
10,11.8824742412881,20.1174971357251,-27.5470956038208,51.312044086397,5,0.17,0.7,1.20481927710843,3.33333333333333,0.334211757056843,5,0.28,0.77,1.2987012987013,3.57142857142857,0.320407493587787
```

Each group reports its count, the range of `q`, the range of observed weights (`1/(1-q)` for controls and `1/q` for treated units), and the fraction of total group weight carried by its largest weight. A fraction above 0.5 triggers a warning on standard error output.

## See command options

Run `Rscript --vanilla scripts/compare-aipw.R --help` for usage. It exits with status 0. An input with only one treatment group exits with status 1.

```text
Usage: Rscript --vanilla scripts/compare-aipw.R [--details] <predictions.csv>
       Rscript --vanilla scripts/compare-aipw.R --diagnostics [--details] <predictions.csv>

Compare two outcome models using predictions on the same held-out observations.
The CSV needs y,a,q,m0_a,m1_a,m0_b,m1_b and rows from both treatment groups.
Use --details for CSV output with standard errors and the fitted probability range.
Use --diagnostics for the paired A minus B estimate and nominal 95% Wald interval.
Add --details for one CSV row with the paired result and both groups' weight diagnostics.
Warn when one observation carries more than 50% of its treatment group's weight.
```

## See how equal prediction error changes coverage

Coverage can differ sharply. It depends on how the outcome model's errors line up with errors in the estimated treatment probabilities.

Run this example in R. The `#>` comments show the console output without its trailing spaces.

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

![Coverage of nominal 95% AIPW intervals against sample size, for outcome-model errors that cancel, partly cancel or reinforce the propensity errors. Coverage stays near 95% when they cancel and collapses as the sample grows when they reinforce.](../validation/equal-loss.png)

When two candidates are nearly tied on validation loss, compare their effect estimates and intervals.

## Compute scores in R

`R/fixed.R` computes AIPW scores from fitted nuisance models.

```r
source("R/fixed.R")
scores <- aipw_score(y = c(0, 2), a = c(0, 1), q = c(0.5, 0.5),
                     m0 = c(0, 0), m1 = c(1, 1))
scores                             # 1 3
mean(scores)                       # 2, the effect estimate
sd(scores) / sqrt(length(scores))  # 1, its standard error
```

```text
[1] 1 3
[1] 2
[1] 1
```

`y` is the outcome, `a` the 0/1 treatment, `q` the fitted treatment probability, and `m0`, `m1` the fitted outcomes under control and treatment.

## Reproduce the study

Use make, R 4.5.2 with PNG support, and Node.js 24 or later. See [environment.lock](../environment.lock).

```sh
make all
```

This runs the simulations, redraws the figures and runs the checks. `make test` runs the tests without rerunning the study.

## Run the tests

```sh
make test && make check
```

`make check` checks the browser data against the validation tables.

## Check the interactive page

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
