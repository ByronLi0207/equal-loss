# Class size and kindergarten math scores

A school district analyst wants to know whether the estimated effect of small classes depends on which pupil background variables the outcome model uses.

Tennessee's Project STAR randomly assigned kindergarten pupils and teachers to small classes, regular classes or regular classes with an aide, within each school, in 1985-1986.
The outcome is the kindergarten math score on the Stanford Achievement Test, in scaled score points. This case compares small classes with regular classes and drops the classes with an aide.

The data come from the `STAR` table in the `AER` R package, which is GPL-2 or GPL-3 licensed. The file was downloaded on 2026-12-11. [Package source](https://github.com/cran/AER) [Original STAR data](https://doi.org/10.7910/DVN/SIWH9F)

## Prepare the input

From the checkout root, download the table and use base R to create `star-aipw.csv` in a working directory.

```sh
mkdir -p .work/star-case
curl -fsSL https://raw.githubusercontent.com/cran/AER/342a1842306047a279e47026c3800718221a3b2c/data/STAR.rda -o .work/star-case/star.rda
Rscript --vanilla - <<'RS'
d <- get(load(".work/star-case/star.rda"))
d <- na.omit(d[d$stark %in% c("regular", "small"), c("stark", "mathk", "gender", "ethnicity", "lunchk", "schoolk")])
d$a <- as.integer(d$stark == "small")
d$afam <- as.integer(d$ethnicity == "afam")
set.seed(2026)
keep <- sample.int(nrow(d), floor(nrow(d) / 2))
train <- d[keep, ]
test <- d[-keep, ]
fit <- function(formula, arm) predict(lm(formula, train[train$a == arm, ]), test)
p <- data.frame(y = test$mathk, a = test$a, q = mean(train$a),
                m0_a = fit(mathk ~ gender + lunchk, 0), m1_a = fit(mathk ~ gender + lunchk, 1),
                m0_b = fit(mathk ~ gender + lunchk + afam + schoolk, 0), m1_b = fit(mathk ~ gender + lunchk + afam + schoolk, 1))
write.csv(p, ".work/star-case/star-aipw.csv")
RS
```

Pupils with a missing score or covariate are dropped. Half of the rest train the models and half are held out.
Model A uses gender and free-lunch status. Model B adds an African American indicator and the school's location type. Both use the treated share of the training rows as `q`.

## Compare the models

```sh
Rscript --vanilla scripts/compare-aipw.R .work/star-case/star-aipw.csv
```

```text
Estimated average treatment effects are 7.58307 for model A and 7.46233 for model B.
Mean squared prediction errors are 2244.51 for model A and 2243.06 for model B.
Nominal 95% intervals are [3.27973, 11.8864] for model A and [3.16588, 11.7588] for model B. Width ratio (B/A) is 0.998398.
Recommendation: prefer B for precision (0.16% narrower interval). The paired 95% interval includes zero.
Compared 1892 rows (1017 control, 875 treated).
See README.md for when to use these intervals. Use --details for the full CSV output.
```

```sh
Rscript --vanilla scripts/compare-aipw.R --diagnostics .work/star-case/star-aipw.csv
```

```text
A minus B is 0.120741 (SE 0.188821, nominal 95% Wald interval [-0.249341, 0.490823]). The interval includes zero.
```

Both models give an effect of about 7.5 points, and both intervals exclude zero. The extra variables barely change prediction error or the estimate.
Pupils were randomized within schools, so the true assignment probability varies by school. One overall `q` is a simplification. This run cannot check interval coverage, separate teacher effects from class size, or say how the effect carries over to other grades or states.
