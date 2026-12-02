source("R/refit.R")

close_refit <- function(x, y, tolerance = 1e-10) {
  stopifnot(isTRUE(all.equal(x, y, tolerance = tolerance, check.attributes = FALSE)))
}

# Population identities for two arms with symmetric selection and independent U and V.
for (overlap in c("good", "weak")) {
  design <- refit_design(overlap)
  result <- refit_population(design)
  shift <- if (overlap == "good") 0.2 else 0.42
  c_squared <- 0.01 * (1 - 4 * shift^2)
  close_refit(sum(design$atoms$probability), 1)
  close_refit(result$bias, c(0, 0.4 * shift, 0))
  close_refit(result$factual_mse, c(1 + c_squared, 1 + c_squared, 1))
  close_refit(result$brier, c(0.25, 0.25, 0.25 - shift^2))
  close_refit(result$score_sd[1:2], rep(2 * sqrt(1 + c_squared), 2))
  close_refit(result$if_sd[1], result$score_sd[1] / sqrt(1 - 4 * shift^2))
  close_refit(result$if_sd[2:3], result$score_sd[2:3])

  # Differentiate the population refit functional directly, fitting each model anew.
  atoms <- design$atoms
  project <- function(probability, candidate) {
    groups <- switch(candidate, u = atoms$u, v = atoms$v, correct = atoms$cell)
    estimate <- function(treated) vapply(groups, function(group) {
      subset <- groups == group & atoms$a == treated
      weighted.mean(atoms$y[subset], probability[subset])
    }, numeric(1))
    m0 <- estimate(0)
    m1 <- estimate(1)
    prop_groups <- if (candidate == "correct") groups else rep(1, nrow(atoms))
    q <- vapply(prop_groups, function(group) {
      subset <- prop_groups == group
      weighted.mean(atoms$a[subset], probability[subset])
    }, numeric(1))
    score <- ifelse(atoms$a == 1, m1 - m0 + (atoms$y - m1) / q,
                    m1 - m0 - (atoms$y - m0) / (1 - q))
    sum(probability * score)
  }
  probability <- atoms$probability
  for (candidate in result$candidate) {
    atom_shifts <- diag(nrow(atoms)) - probability
    derivatives <- apply(atom_shifts, 2, function(direction) {
      step <- 1e-6
      (project(probability + step * direction, candidate) -
         project(probability - step * direction, candidate)) / (2 * step)
    })
    row <- result[result$candidate == candidate, ]
    close_refit(project(probability, candidate) - 1, row$bias)
    close_refit(sqrt(sum(probability * derivatives^2)), row$if_sd, 1e-8)
  }
}

# Off calibration, increasing the V signal raises the factual risk of the U-only fit.
off <- refit_population(refit_design("good", v_scale = 1.5))
close_refit(off$factual_mse[1:2], c(1.0189, 1.0084))
close_refit(off$bias[1:2], c(0, 0.08))

# Out-of-fold nuisances for a hand-expandable fixture and an independent holdout.
design <- refit_design("weak")
atoms <- design$atoms
first <- c(3, 1, 2, 4, 1, 1, 3, 2, 2, 2, 3, 1, 4, 2, 1, 2)
second <- c(2, 2, 3, 1, 4, 2, 1, 2, 3, 1, 2, 4, 1, 1, 3, 2)
holdout <- c(2, 1, 1, 3, 2, 3, 4, 1, 1, 3, 2, 1, 2, 1, 2, 4)
rows <- function(counts) atoms[rep(seq_len(nrow(atoms)), counts), ]
fit_u_by_hand <- function(train, evaluation) {
  prop <- (sum(train$a) + 0.5) / (nrow(train) + 1)
  fitted_means <- sapply(0:1, function(arm) {
    sapply(evaluation$u, function(u) mean(train$y[train$a == arm & train$u == u]))
  })
  difference <- fitted_means[, 2] - fitted_means[, 1]
  observed_mean <- fitted_means[cbind(seq_len(nrow(evaluation)), evaluation$a + 1)]
  residual <- evaluation$y - observed_mean
  list(score = difference + ifelse(evaluation$a == 1, residual / prop, -residual / (1 - prop)),
       mse = mean(residual^2), brier = mean((evaluation$a - prop)^2))
}
hand_first <- fit_u_by_hand(rows(second), rows(first))
hand_second <- fit_u_by_hand(rows(first), rows(second))
hand_scores <- c(hand_first$score, hand_second$score)
hand_valid_first <- fit_u_by_hand(rows(second), rows(holdout))
hand_valid_second <- fit_u_by_hand(rows(first), rows(holdout))
fit_result <- refit_evaluate(
  matrix(first), matrix(second), matrix(holdout), design, "u", refit_population(design)[1, ]
)
close_refit(fit_result$estimate, mean(hand_scores))
close_refit(fit_result$se, sd(hand_scores) / sqrt(length(hand_scores)))
validation_weight <- sum(first) / sum(first + second)
close_refit(fit_result$mse, validation_weight * hand_valid_first$mse +
              (1 - validation_weight) * hand_valid_second$mse)
close_refit(fit_result$brier, validation_weight * hand_valid_first$brier +
              (1 - validation_weight) * hand_valid_second$brier)

# When a training fold contains only one atom, the prespecified fallbacks keep scores finite.
sparse <- matrix(c(3, rep(0, nrow(atoms) - 1)))
for (candidate in c("u", "v", "correct")) {
  fit <- refit_fit(sparse, design, candidate)
  stopifnot(all(is.finite(fit$m0)), all(is.finite(fit$m1)), fit$fallback)
  stopifnot(all(fit$q > 0 & fit$q < 1))
}

set.seed(301)
draws <- refit_replications(design, n = 201, reps = 125, validation_n = 151)
stopifnot(nrow(draws) == 125, all(is.finite(draws$estimate_u)),
          identical(draws$brier_u, draws$brier_v), is.logical(draws$tie))

draws$coverage_u[1:4] <- c(TRUE, TRUE, FALSE, FALSE)
draws$coverage_v[1:4] <- c(FALSE, FALSE, TRUE, FALSE)
draws$tie <- seq_len(nrow(draws)) <= 4
summary <- refit_summarize(draws, design, 201)
ties <- summary[summary$subset == "tie", ]
close_refit(ties$coverage_diff, 0.25)
close_refit(ties$paired_mcse, sqrt(0.6875 / 3))
close_refit(ties$tie_rate, 4 / 125)
stopifnot(ties$reps_subset == 4)
close_refit(unlist(ties[c("u_only_covered", "v_only_covered", "both_covered", "neither_covered")]),
            c(2, 1, 0, 1))

# A missing tie subset has an explicit replicate count and missing estimates.
draws$tie <- FALSE
summary <- refit_summarize(draws, design, 201)
ties <- summary[summary$subset == "tie", ]
stopifnot(ties$reps_subset == 0, is.na(ties$coverage_diff), is.na(ties$paired_mcse))

stopifnot(inherits(try(refit_replications(design, n = 1, reps = 1), silent = TRUE), "try-error"),
          inherits(try(refit_design("unknown"), silent = TRUE), "try-error"))
cat("Refit checks passed: population identity, influence derivative, fold holdout, sparse fits, and paired MCSE.\n")
