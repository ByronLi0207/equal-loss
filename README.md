# equal-loss

This simulation study is for analysts estimating the average effect of a treatment.
It asks whether two outcome models with the same prediction error give equally
reliable confidence intervals for that effect.

![Coverage of nominal 95% AIPW intervals against sample size, for outcome-model errors that cancel, partly cancel or reinforce the propensity errors. Coverage stays near 95% when they cancel and collapses as the sample grows when they reinforce.](validation/equal-loss.png)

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
See README.md for when to use these intervals. Use --details for the full CSV output.
```

The example uses synthetic customer spend in dollars.
Both models have the same prediction error, but their estimated effects differ.
The interval for model B includes zero.

## More commands

| Task | Command | Usage |
| --- | --- | --- |
| Export the comparison as CSV | `Rscript --vanilla scripts/compare-aipw.R --details examples/campaign-spend.csv` | [Comparison CSV](docs/usage.md#export-the-comparison-as-csv) |
| Estimate the difference between the effects | `Rscript --vanilla scripts/compare-aipw.R --diagnostics examples/campaign-spend.csv` | [Paired difference](docs/usage.md#estimate-the-difference-between-the-models) |
| Export the paired difference and look for large weights | `Rscript --vanilla scripts/compare-aipw.R --diagnostics --details examples/campaign-spend.csv` | [Weight diagnostics](docs/usage.md#export-the-paired-difference-and-weights) |
| See the command options | `Rscript --vanilla scripts/compare-aipw.R --help` | [Help and exit status](docs/usage.md#see-command-options) |
| Compute bias and expected MSE in R | `Rscript --vanilla -e 'source("R/fixed.R"); m <- fixed_moments(fixed_design(n=4000L, overlap="good", rate="fixed", alignment="reinforcing")); print(round(c(bias=m$bias,expected_mse=m$mse),4))'` | [Bias, MSE and coverage](docs/usage.md#see-how-equal-prediction-error-changes-coverage) |
| Compute scores and a standard error in R | `Rscript --vanilla -e 'source("R/fixed.R"); scores <- aipw_score(y=c(0,2), a=c(0,1), q=c(0.5,0.5), m0=c(0,0), m1=c(1,1)); print(scores); print(mean(scores)); print(sd(scores)/sqrt(length(scores)))'` | [AIPW scores](docs/usage.md#compute-scores-in-r) |
| Rebuild the study tables and figures | `make all` | [Reproduce the study](docs/usage.md#reproduce-the-study) |

## Input format

- Use UTF-8 CSV with one physical line per observation.
- Include `y,a,q,m0_a,m1_a,m0_b,m1_b`. The suffixes `_a` and `_b` label the two models.
- Use complete numeric data, with `a` equal to 0 or 1 and both groups present.
- Supply out-of-sample predictions from both models on the same rows and a shared `q` strictly between 0 and 1.
- Use unique column names. See the [accepted CSV formats](docs/usage.md#compare-two-outcome-models-from-a-csv).

## Limits

- The nominal 95% Wald intervals rely on independent observations and a reasonable normal approximation.
- A causal interpretation requires no unmeasured confounding and overlap between the treatment groups.
- Out-of-sample fitting can still leave model bias and reduce coverage.
  [Refitting results](docs/results.md#refitted-nuisance-models)
- Treatments and outcomes are simulated throughout, including in the check that uses public regional covariates.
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
