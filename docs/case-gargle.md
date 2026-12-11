# Licorice gargle and sore throat after surgery

A hospital anesthesia team wants to know whether the estimated effect of a licorice gargle depends on which patient variables the outcome model uses.

In a double-blind trial, adults having elective thoracic surgery were randomly assigned to gargle with licorice or with sugar water just before anesthesia. The data set has 235 patients. The outcome is sore throat pain at rest 30 minutes after arrival in the recovery room, on a 0 to 10 scale. [Trial report](https://doi.org/10.1213/ANE.0b013e318299a650)

The data come from the `licorice_gargle` table in the `medicaldata` R package, which is MIT licensed. The file was downloaded on 2026-12-11. [Package source](https://github.com/cran/medicaldata) [Teaching data page](https://www.causeweb.org/tshs/licorice-gargle/)

## Prepare the input

From the checkout root, download the table and use base R to create `gargle-aipw.csv` in a working directory.

```sh
mkdir -p .work/gargle-case
curl -fsSL https://raw.githubusercontent.com/cran/medicaldata/fef80c78c05cd1df6fc9e704333fc8b1c919d352/data/licorice_gargle.rda -o .work/gargle-case/gargle.rda
Rscript --vanilla - <<'RS'
d <- get(load(".work/gargle-case/gargle.rda"))
d <- na.omit(data.frame(y = d$pacu30min_throatPain, a = d$treat, female = d$preOp_gender, age = d$preOp_age,
  bmi = d$preOp_calcBMI, smoking = factor(d$preOp_smoking), size = factor(d$intraOp_surgerySize)))
set.seed(2026)
keep <- sample.int(nrow(d), floor(nrow(d) / 2))
train <- d[keep, ]
test <- d[-keep, ]
fit <- function(formula, arm) predict(lm(formula, train[train$a == arm, ]), test)
p <- data.frame(y = test$y, a = test$a, q = mean(train$a),
                m0_a = fit(y ~ female + age, 0), m1_a = fit(y ~ female + age, 1),
                m0_b = fit(y ~ female + age + bmi + smoking + size, 0), m1_b = fit(y ~ female + age + bmi + smoking + size, 1))
write.csv(p, ".work/gargle-case/gargle-aipw.csv")
RS
```

Two patients with a missing pain score are dropped. Half of the rest train the models and half are held out.
Model A uses sex and age. Model B adds body mass index, smoking status and surgery size. Both use the licorice share of the training rows as `q`.

## Compare the models

```sh
Rscript --vanilla scripts/compare-aipw.R .work/gargle-case/gargle-aipw.csv
```

```text
Estimated average treatment effects are -0.475726 for model A and -0.47799 for model B.
Mean squared prediction errors are 1.53711 for model A and 1.44062 for model B.
Nominal 95% intervals are [-0.946788, -0.00466485] for model A and [-0.936383, -0.0195968] for model B. Width ratio (B/A) is 0.973107.
Recommendation: prefer B for precision (2.69% narrower interval). The paired 95% interval includes zero.
Compared 117 rows (63 control, 54 treated).
See README.md for when to use these intervals. Use --details for the full CSV output.
```

```sh
Rscript --vanilla scripts/compare-aipw.R --diagnostics .work/gargle-case/gargle-aipw.csv
```

```text
A minus B is 0.00226367 (SE 0.0500969, nominal 95% Wald interval [-0.0959244, 0.100452]). The interval includes zero.
```

Both models estimate that licorice lowers the pain score by about half a point. Model B has lower prediction error, but the two estimates are almost the same. Both intervals end just below zero, so the evidence for a benefit on this half of the trial is weak.
Independent check: a short Python script computed the AIPW scores from the same CSV and got -0.475726 and -0.47799, with the same intervals.
This run uses one split of a small trial. It cannot check interval coverage, say whether the effect lasts beyond the recovery room, or say how it carries over to other surgeries or tube types.
