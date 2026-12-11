# Usage

Run the examples from the checkout root. See [Get the code](../README.md#get-the-code) for setup.

## Compare two outcome models from a CSV

The file has one row per unit with `y,a,q,m0_a,m1_a,m0_b,m1_b`. The suffixes `_a` and `_b` label the two outcome models.

Use UTF-8 CSV with one physical line per observation. Include both treated and control observations, with complete numeric data and out-of-sample predictions from both models on the same rows. The candidates share `q`, which must be strictly between 0 and 1.

Use unique column names. Headers may contain surrounding spaces and use either case. Extra columns, blank lines, a UTF-8 BOM and CRLF are accepted. The leading row-name column from base R's `write.csv()` is ignored.

Use a period as the decimal mark. A quoted `"1,240"` is read as 1240. If a comma is the decimal mark in your source, export `1.240` for that value.

See the [job-training case](case-nsw.md#prepare-the-input) for a train/test split and the commands that build this CSV from public data.

## Prepare predictions from an experiment CSV

The [synthetic coupon experiment](../examples/crm-offer.csv) has 24 customers in each month. The outcome is net margin over 30 days in USD per customer. The recorded offer probabilities are 0.40 for email and 0.60 for app.

Use October to train and November to compare. Model A uses prior margin, orders and channel. Model B adds prior app sessions. The script fits each model with base R's linear regression separately for the two treatment groups.

```sh
Rscript --vanilla scripts/compare-aipw.R --prepare examples/crm-offer.csv \
  --output crm-aipw.csv --id customer_id --date campaign_month \
  --treatment offer_assigned --probability offer_probability \
  --outcome net_margin_30d_usd --train 2026-10 --holdout 2026-11 \
  --categorical assignment_channel \
  --model-a '~ prior_30d_net_margin_usd + prior_30d_orders + assignment_channel' \
  --model-b '~ prior_30d_net_margin_usd + prior_30d_orders + assignment_channel + prior_30d_app_sessions'
```

```text
Prepared predictions for 24 held-out rows using 24 training rows.
Wrote crm-aipw.csv.
```

The CSV keeps the original ID, observed outcome `y`, treatment `a`, assignment probability `q` and the four predictions. In `m0_a` and `m1_a`, `0` means control, `1` means treated and `_a` means model A. The `_b` columns are for model B. Import IDs as text to keep leading zeros.

Keep the preparation command and the outcome unit with the CSV for reference. Older commands may still pass `--unit` and `--format csv`.

To rerun for another pair of months, set `--train` and `--holdout` in YYYY-MM order. The date column accepts YYYY-MM, YYYY-MM-DD, YYYY/MM/DD and M/D/YYYY. Blank lines, surrounding header spaces and case differences are accepted. Put column names with internal spaces in backticks inside the formula. Use a decimal point and quote thousands separators in the CSV.

Use one row per unit across the two months, with both treatment groups in each month. Use assignment probabilities from the experiment and predictors measured before treatment. List each text predictor with its own `--categorical` option. Every held-out category must appear in both training groups for the models that use it.

Use the `crm-aipw.csv` created above for the paired comparison.

```sh
Rscript --vanilla scripts/compare-aipw.R --diagnostics crm-aipw.csv
```

```text
A minus B is -0.671576 (SE 3.39443, nominal 95% Wald interval [-7.32454, 5.98139]). The interval includes zero.
```

To see all preparation options, run the preparation help command.

```sh
Rscript --vanilla scripts/compare-aipw.R --prepare --help
```

```text
Usage: Rscript --vanilla scripts/compare-aipw.R --prepare <experiment.csv>
       --output <path> --id <column> --date <column>
       --treatment <column> --probability <column> --outcome <column>
       --train <YYYY-MM> --holdout <YYYY-MM>
       --model-a '~ predictor' --model-b '~ predictor + another'
       [--categorical <column>]

Fit each formula separately in the control and treated training rows.
Write a CSV of held-out predictions with the original IDs.
Use the recorded assignment probabilities between 0 and 1.
Predictors are numeric unless listed with --categorical (repeat as needed).
```

## Write a monthly Markdown report

Run the block below to create `crm-margin-predictions.csv` from the [synthetic retail example](../examples/crm-margin.csv) and write the report. The 72 customers are split between September and October. Offer probabilities are 0.40 for email, 0.60 for app push and 0.50 for SMS. The outcome is the 30-day net margin after coupon cost, in CAD per customer.

The two commands share the months and formulas set at the top of the block.

```sh
Rscript --vanilla scripts/compare-aipw.R --prepare examples/crm-margin.csv \
  --output crm-margin-predictions.csv --id customer_id --date assignment_date \
  --treatment offer_assigned --probability offer_probability \
  --outcome net_margin_30d_cad --categorical acquisition_channel \
  --train 2026-09 --holdout 2026-10 \
  --model-a '~ prior_30d_net_margin_cad + prior_30d_orders + acquisition_channel' \
  --model-b '~ prior_30d_net_margin_cad + prior_30d_orders + acquisition_channel + prior_30d_app_sessions'
Rscript --vanilla scripts/compare-aipw.R --report crm-margin-predictions.csv \
  --output crm-margin-report.md --unit 'CAD per customer' \
  --train 2026-09 --holdout 2026-10 \
  --model-a '~ prior_30d_net_margin_cad + prior_30d_orders + acquisition_channel' \
  --model-b '~ prior_30d_net_margin_cad + prior_30d_orders + acquisition_channel + prior_30d_app_sessions'
```

Set `--unit` to the unit of the observed outcome. The report gets the group counts from the prediction rows. Use the original `customer_id` in `crm-margin-predictions.csv` to look up a customer.

```text
Prepared predictions for 36 held-out rows using 36 training rows.
Wrote crm-margin-predictions.csv.
A minus B is 3.15226 (SE 2.99125, nominal 95% Wald interval [-2.71049, 9.01501]). The interval includes zero.
Wrote crm-margin-report.md.
```

The report contains the following Markdown.

```markdown
# Held-out model comparison

- Prediction file: `crm-margin-predictions.csv`
- Outcome unit: `CAD per customer`. Mean squared prediction error uses squared outcome units.
- Training month: 2026-09
- Holdout month: 2026-10
- Holdout rows: 36 (20 control, 16 treated)
- Model A formula: `~ prior_30d_net_margin_cad + prior_30d_orders + acquisition_channel`
- Model B formula: `~ prior_30d_net_margin_cad + prior_30d_orders + acquisition_channel + prior_30d_app_sessions`

| Model | Estimated effect | Nominal 95% Wald interval | Mean squared prediction error |
| --- | ---: | ---: | ---: |
| A | 11.3294 | [-0.853665, 23.5126] | 136.979 |
| B | 8.17718 | [0.295829, 16.0585] | 107.372 |
| A minus B | 3.15226 | [-2.71049, 9.01501] | N/A |
```

If weights are concentrated, the terminal prints `Warning: concentrated weights. See the report for details.` The note below the table gives each flagged group's weight effective sample size, row count and largest weight share.

To see all report options, run the report help command.

```sh
Rscript --vanilla scripts/compare-aipw.R --report --help
```

```text
Usage: Rscript --vanilla scripts/compare-aipw.R --report <predictions.csv>
       --output <report.md> --unit <outcome unit>
       --train <YYYY-MM> --holdout <YYYY-MM>
       --model-a '~ predictor' --model-b '~ predictor + another'

Write one Markdown table for model A, model B and their paired difference.
Use the months, outcome unit and formulas from the prediction preparation.
The report lists any groups with concentrated weights below the table.
```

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

Use the same synthetic customer spend example as in the README.

```sh
Rscript --vanilla scripts/compare-aipw.R --diagnostics examples/campaign-spend.csv
```

```text
A minus B is 105.781 (SE 55.2283, nominal 95% Wald interval [-2.46421, 214.027]). The interval includes zero.
```

Use `--diagnostics` alone for the A minus B conclusion. The estimate averages the per-unit AIPW score differences. The standard error is their sample standard deviation divided by the square root of the sample size. See the [conditions for the interval](#interpret-the-intervals).

## Export the paired difference and weights

```sh
Rscript --vanilla scripts/compare-aipw.R --diagnostics --details examples/campaign-spend.csv
```

```csv
n,delta_ate,delta_se,delta_ci_lower,delta_ci_upper,control_n,control_q_min,control_q_max,control_weight_min,control_weight_max,control_max_weight_share,treated_n,treated_q_min,treated_q_max,treated_weight_min,treated_weight_max,treated_max_weight_share,control_weight_ess,treated_weight_ess
8,105.78125,55.2282891550252,-2.46420767161335,214.026707671613,4,0.2,0.75,1.25,4,0.442736356648732,4,0.25,0.8,1.25,4,0.429530201342282,3.27261741566625,3.30322868620741
```

Each group reports its count, the range of `q`, the range of observed weights (`1/(1-q)` for controls and `1/q` for treated units), and the fraction of total group weight carried by its largest weight.
The CSV also reports weight effective sample size (ESS) for each group. It is the squared sum of the weights divided by the sum of their squares.
Every comparison warns on standard error if one row carries more than 50% of its group's weight or if weight ESS falls below 60% of the group's row count.
These cutoffs flag concentrated weights. Check the fitted treatment probabilities before interpreting the intervals.

## See command options

```sh
Rscript --vanilla scripts/compare-aipw.R --help
```

```text
Usage: Rscript --vanilla scripts/compare-aipw.R [--details] <predictions.csv>
       Rscript --vanilla scripts/compare-aipw.R --diagnostics [--details] <predictions.csv>
       Rscript --vanilla scripts/compare-aipw.R --report <predictions.csv> [options]

Compare two outcome models using predictions on the same held-out observations.
The CSV needs y,a,q,m0_a,m1_a,m0_b,m1_b and rows from both treatment groups.
Use a period as the decimal mark. A quoted "1,240" is read as 1240.
If a comma is the decimal mark in your source, export 1.240 instead of "1,240".
Use --details for CSV output with standard errors and the fitted probability range.
Use --diagnostics for the paired A minus B estimate and nominal 95% Wald interval.
Add --details for one CSV row with the paired result and both groups' weight diagnostics.
Use --report --help for a three-row Markdown report with the experiment settings.
Warn on stderr in any mode if one row carries more than 50% of its group's weight
or if a group's weight effective sample size is below 60% of its row count.
```

The help command exits with status 0. An input with only one treatment group exits with status 1.

## Interpret the intervals

The nominal 95% Wald intervals rely on independent observations and a reasonable normal approximation. A causal interpretation requires no unmeasured confounding and overlap between the treatment groups.

Out-of-sample fitting can still leave model bias and reduce coverage. See the [refitting results](../paper/method.md#sensitivity-to-the-near-tie-rule).

The study simulates treatments and outcomes in simple designs with known effects, including the design with public regional covariates. Effect sizes in real data depend on the models and the data.

## See how equal prediction error changes coverage

Coverage can differ sharply. It depends on how the outcome model's errors line up with errors in the estimated treatment probabilities.

Run the reinforcing example from the shell.

```sh
Rscript --vanilla -e 'source("R/fixed.R"); m <- fixed_moments(fixed_design(n=4000L, overlap="good", rate="fixed", alignment="reinforcing")); print(round(c(bias=m$bias,expected_mse=m$mse),4))'
```

Compare both patterns in R. The `#>` comments show the console output.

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

![Coverage of nominal 95% AIPW intervals by sample size and error pattern.](../validation/equal-loss.png)

When two candidates are nearly tied on validation loss, compare their effect estimates and intervals.

## Compute scores in R

`R/fixed.R` computes AIPW scores from fitted nuisance models.

```sh
Rscript --vanilla -e 'source("R/fixed.R"); scores <- aipw_score(y=c(0,2), a=c(0,1), q=c(0.5,0.5), m0=c(0,0), m1=c(1,1)); print(scores); print(mean(scores)); print(sd(scores)/sqrt(length(scores)))'
```

The output gives the scores, their mean and the standard error.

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

Use R and Node.js from the checkout root.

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
