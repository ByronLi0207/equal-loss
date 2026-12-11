# Job training and later earnings

A labor program evaluator wants to know how much the estimated effect on earnings changes when the outcome model uses another year of prior earnings.

The National Supported Work Demonstration randomly assigned applicants to job training or control. This public experimental subset has 445 men. The outcome is earnings in 1978, in 1982 US dollars. [Experiment and earnings units](https://doi.org/10.1162/003465302317331982)

The `causaldata` copy was downloaded on 2026-12-10. The commands below build a CSV of held-out outcomes, treatment labels and fitted predictions. The data follow the upstream CC BY-NC 2.0 terms. [Original release and attribution](https://users.nber.org/~rdehejia/nswdata2.html) · [CC BY-NC 2.0](https://creativecommons.org/licenses/by-nc/2.0/)

The original release requests three citations. [Evaluating the Econometric Evaluations of Training Programs with Experimental Data](https://www.jstor.org/stable/1806062) · [Causal Effects in Nonexperimental Studies](https://doi.org/10.1080/01621459.1999.10473858) · [Propensity Score Matching Methods for Nonexperimental Causal Studies](https://doi.org/10.1162/003465302317331982)

## Prepare the input

From the checkout root, download the public data and use base R to create `nsw-aipw.csv` in a working directory.

```sh
mkdir -p .work/nsw-case
curl -fsSL https://raw.githubusercontent.com/NickCH-K/causaldata/94e0c05b394597b65fd7b3722b3fbd62f7a6c113/R/data/nsw_mixtape.rda -o .work/nsw-case/nsw.rda
Rscript --vanilla - <<'RS'
d <- as.data.frame(get(load(".work/nsw-case/nsw.rda")))
set.seed(2026)
keep <- sample.int(nrow(d), floor(nrow(d) / 2))
train <- d[keep, ]
test <- d[-keep, ]
fit <- function(formula, arm) predict(lm(formula, train[train$treat == arm, ]), test)
p <- data.frame(y = test$re78, a = test$treat, q = mean(train$treat),
                m0_a = fit(re78 ~ re75, 0), m1_a = fit(re78 ~ re75, 1),
                m0_b = fit(re78 ~ re74 + re75, 0), m1_b = fit(re78 ~ re74 + re75, 1))
write.csv(p, ".work/nsw-case/nsw-aipw.csv")
RS
```

Fit a separate regression in each arm on the training rows. Model A uses prior earnings in 1975. Model B adds earnings in 1974. Both models predict on the same held-out rows and use the same working probability `q`, the treated share of the training set.

## Compare the models

Run these commands from the checkout root after creating the predictions above.

```sh
Rscript --vanilla scripts/compare-aipw.R .work/nsw-case/nsw-aipw.csv
```

```text
Estimated average treatment effects are 2707.15 for model A and 2714.74 for model B.
Mean squared prediction errors are 5.20322e+07 for model A and 5.25867e+07 for model B.
Nominal 95% intervals are [480.947, 4933.35] for model A and [480.612, 4948.86] for model B. Width ratio (B/A) is 1.00356.
Recommendation: prefer A for precision (0.355% narrower interval). The paired 95% interval includes zero.
Compared 223 rows (122 control, 101 treated).
See README.md for when to use these intervals. Use --details for the full CSV output.
```

```sh
Rscript --vanilla scripts/compare-aipw.R --diagnostics .work/nsw-case/nsw-aipw.csv
```

```text
A minus B is -7.58627 (SE 36.6275, nominal 95% Wald interval [-79.3749, 64.2023]). The interval includes zero.
```

Model A has slightly lower prediction error. The effect estimates are close, and the paired interval includes zero. Mean squared prediction errors are in squared dollars. Effects and their intervals are in dollars.

This run compares two specifications on one split of the experimental sample. It cannot measure either model's bias or verify interval coverage. The paired interval leaves room for differences, and the comparison gives no estimate for other programs or populations.
