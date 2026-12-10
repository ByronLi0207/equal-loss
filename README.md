# equal-loss

This simulation study is for analysts estimating the average effect of a treatment.
It asks whether two outcome models with the same prediction error give equally
reliable confidence intervals for that effect.

![Coverage of nominal 95% AIPW intervals by sample size and error pattern.](validation/equal-loss.png)

## Get the code

Install R, then clone the repository. Run the examples from the checkout root. The R scripts only use base and recommended packages included with R.

```sh
git clone https://github.com/ByronLi0207/equal-loss.git
cd equal-loss
```

After cloning, open `docs/index.html` from the checkout in your browser. The page works offline. Change the sample size, overlap, error rate or sign pattern to see how coverage changes.

## Compare two outcome models from a CSV

```sh
Rscript --vanilla scripts/compare-aipw.R examples/campaign-spend.csv
```

```text
Estimated average treatment effects are 158.273 for model A and 52.4913 for model B.
Mean squared prediction errors are 2087.5 for model A and 2087.5 for model B.
Nominal 95% intervals are [71.8614, 244.684] for model A and [-0.513358, 105.496] for model B.
Compared 8 rows (4 control, 4 treated).
See README.md for when to use these intervals. Use --details for the full CSV output.
```

The example uses synthetic customer spend in dollars.
Both models have the same prediction error, but their estimated effects differ.
The interval for model B includes zero.

## More commands

| Task | Command |
| --- | --- |
| Compare models on a job-training experiment | [Follow the case instructions](docs/case-nsw.md#prepare-the-input) |
| [See prediction preparation options](docs/usage.md#prepare-predictions-from-an-experiment-csv) | `Rscript --vanilla scripts/compare-aipw.R --prepare --help` |
| Write a monthly report | [Prepare crm-margin-predictions.csv from the example](docs/usage.md#write-a-monthly-markdown-report), then run `Rscript --vanilla scripts/compare-aipw.R --report crm-margin-predictions.csv --output crm-margin-report.md --unit 'CAD per customer' --train 2026-09 --holdout 2026-10 --model-a '~ prior_30d_net_margin_cad + prior_30d_orders + acquisition_channel' --model-b '~ prior_30d_net_margin_cad + prior_30d_orders + acquisition_channel + prior_30d_app_sessions'` |
| [Export comparison CSV](docs/usage.md#export-the-comparison-as-csv) | `Rscript --vanilla scripts/compare-aipw.R --details examples/campaign-spend.csv` |
| [Estimate the paired difference](docs/usage.md#estimate-the-difference-between-the-models) | `Rscript --vanilla scripts/compare-aipw.R --diagnostics examples/campaign-spend.csv` |
| [Export the difference and weights](docs/usage.md#export-the-paired-difference-and-weights) | `Rscript --vanilla scripts/compare-aipw.R --diagnostics --details examples/campaign-spend.csv` |
| [See command options](docs/usage.md#see-command-options) | `Rscript --vanilla scripts/compare-aipw.R --help` |
| Use the R functions directly | [Run the score example](docs/usage.md#compute-scores-in-r) |
| [Check the published tables](docs/usage.md#run-the-tests) | `make check` |

## Input format

- Use UTF-8 CSV with one physical line per observation.
- Include `y,a,q,m0_a,m1_a,m0_b,m1_b`. The suffixes `_a` and `_b` label the two models.
- Use complete numeric data, with `a` equal to 0 or 1 and both groups present.
- Use a period as the decimal mark. A quoted `"1,240"` is read as 1240. Export `1.240` for the decimal value.
- Supply out-of-sample predictions from both models on the same rows and a shared `q` strictly between 0 and 1.
- Use unique column names. See the [accepted CSV formats](docs/usage.md#compare-two-outcome-models-from-a-csv).

## Limits

- The nominal 95% Wald intervals rely on independent observations and a reasonable normal approximation.
- A causal interpretation requires no unmeasured confounding and overlap between the treatment groups.
- Out-of-sample fitting can still leave model bias and reduce coverage.
  [Refitting results](docs/results.md#refitted-nuisance-models)
- The simulation study uses simulated treatments and outcomes, including in the check that uses public regional covariates.
  The designs are deliberately simple, with known truth.
  The size of the effect in real data depends on the models and the data.

## Run the tests

Run `make test && make check` from the checkout root.
The checks use R and Node.js.

## Sources and license

The regional covariates use 2019 employment and participation rates from Statistics Canada, Table 14-10-0096-01, under the Statistics Canada Open Licence. [Source and licence](data/README.md)

The method and all results are in [docs/results.md](docs/results.md) and [paper/method.md](paper/method.md).

MIT license.

Developed with AI coding assistants under the author's direction.
