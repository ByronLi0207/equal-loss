# equal-loss

This simulation study is for analysts estimating the average effect of a treatment.
It asks whether two outcome models with the same prediction error give equally
reliable confidence intervals for that effect.

The study uses augmented inverse probability weighting (AIPW), which combines
predicted outcomes with the probabilities of receiving treatment.

[Open the coverage demo](https://byronli0207.github.io/equal-loss/).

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

With correct treatment assignment probabilities and predictions on data held out from training, A minus B averages to zero across samples. Compare the models' interval widths to judge precision.
This eight-row example uses synthetic spending data in dollars to show the output format. In small samples, [the intervals can cover the true effect less than 95% of the time](docs/usage.md#interpret-the-intervals).

## More commands

Run these commands from the root of the cloned repository.
For the job-training case, follow the linked setup first.

| Task | Command |
| --- | --- |
| [Estimate the paired difference](docs/usage.md#estimate-the-difference-between-the-models) | `Rscript --vanilla scripts/compare-aipw.R --diagnostics examples/campaign-spend.csv` |
| [Export comparison CSV](docs/usage.md#export-the-comparison-as-csv) | `Rscript --vanilla scripts/compare-aipw.R --details examples/campaign-spend.csv` |
| [Prepare predictions](docs/usage.md#prepare-predictions-from-an-experiment-csv) | Use the [coupon experiment CSV](examples/crm-offer.csv) to export held-out predictions with customer IDs. |
| [Write a monthly report](docs/usage.md#write-a-monthly-markdown-report) | Run the two commands in the linked section: `--prepare` on `examples/crm-margin.csv`, then `--report`. |
| [Compare job-training models](docs/case-nsw.md#prepare-the-input) | `Rscript --vanilla scripts/compare-aipw.R .work/nsw-case/nsw-aipw.csv` |

The [usage guide](docs/usage.md) shows how to [export the paired difference and weight diagnostics](docs/usage.md#export-the-paired-difference-and-weights), [save experiment settings for a monthly report](docs/usage.md#save-experiment-settings-for-a-monthly-report), [share prediction rows and a run record](docs/usage.md#share-prediction-rows-and-a-run-record) or [summarize several campaigns](docs/usage.md#summarize-several-campaigns) and lists all [command options](docs/usage.md#see-command-options).

## Input format

See the [required columns and accepted CSV formats](docs/usage.md#compare-two-outcome-models-from-a-csv).

## Limits

See the [conditions for interpreting the intervals](docs/usage.md#interpret-the-intervals).

## Run the tests

See [how to run the checks](docs/usage.md#run-the-tests).

## Sources and license

The regional covariates use 2019 employment and participation rates from Statistics Canada, Table 14-10-0096-01, under the Statistics Canada Open Licence. [Source and licence](data/README.md)

See the [method and validation results](paper/method.md).

MIT license.

Developed with AI coding assistants under the author's direction.
