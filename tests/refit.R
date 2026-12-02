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
  project <- function(probability, candidate, scoring_probability = probability) {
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
    sum(scoring_probability * score)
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

  # Perturb one fold law at a time to check the unequal-fold variance independently.
  fold_sizes <- c(3200L, 800L)
  weights <- fold_sizes / sum(fold_sizes)
  two_fold_functional <- function(p_one, p_two) {
    weights[1] * project(p_two, "u", p_one) + weights[2] * project(p_one, "u", p_two)
  }
  derivatives <- apply(atom_shifts, 2, function(direction) {
    step <- 1e-6
    plus <- probability + step * direction
    minus <- probability - step * direction
    c(two_fold_functional(plus, probability) - two_fold_functional(minus, probability),
      two_fold_functional(probability, plus) - two_fold_functional(probability, minus)) / (2 * step)
  })
  numerical_variance <- sum(rowSums(sweep(derivatives^2, 2L, probability, `*`)) / fold_sizes)
  one_counts <- matrix(rep(fold_sizes[1] / nrow(atoms), nrow(atoms)))
  two_counts <- matrix(rep(fold_sizes[2] / nrow(atoms), nrow(atoms)))
  unequal <- refit_evaluate(one_counts, two_counts, NULL, design, "u", result[1, ])
  close_refit(sqrt(numerical_variance), unequal$se_if, 1e-8)
}

# Off calibration, increasing the V signal raises the factual risk of the U-only fit.
off <- refit_population(refit_design("good", v_scale = 1.5))
close_refit(off$factual_mse[1:2], c(1.0189, 1.0084))
close_refit(off$bias[1:2], c(0, 0.08))

# A binary effect modifier leaves the population ATE fixed and changes both arm risks.
heterogeneous <- refit_design("weak", effect_modifier = 0.1)
heterogeneous_refit <- refit_population(heterogeneous)
close_refit(heterogeneous_refit$truth, rep(1, 3))
close_refit(heterogeneous_refit$factual_mse, c(rep(1 + 0.025 * (1 - 4 * 0.42^2), 2), 1))
close_refit(heterogeneous_refit$bias, c(0, 2 * 0.42 * (2 * 0.1 + 0.1), 0))
close_refit(heterogeneous_refit$enumerated_bias, heterogeneous_refit$bias)
close_refit(heterogeneous_refit$if_sd[1],
            sqrt(0.1^2 + (1 + heterogeneous$c^2) / (0.25 - 0.42^2)))

# Out-of-fold nuisances for a hand-expandable fixture and an independent holdout.
design <- refit_design("weak")
atoms <- design$atoms
first <- c(5, 1, 2, 4, 1, 1, 3, 2, 2, 2, 3, 1, 4, 2, 1, 2)
second <- c(2, 2, 3, 1, 4, 2, 1, 2, 3, 1, 2, 4, 1, 1, 3, 2)
holdout <- c(2, 1, 1, 3, 2, 3, 4, 1, 1, 3, 2, 1, 2, 1, 2, 4)
rows <- function(counts) atoms[rep(seq_len(nrow(atoms)), counts), ]
fit_u_by_hand <- function(train, evaluation) {
  prop <- (sum(train$a) + 0.5) / (nrow(train) + 1)
  prop_u <- vapply(evaluation$u, function(u) {
    same_group <- train$u == u
    (sum(train$a[same_group]) + 0.5) / (sum(same_group) + 1)
  }, numeric(1))
  fitted_means <- sapply(0:1, function(arm) {
    sapply(evaluation$u, function(u) mean(train$y[train$a == arm & train$u == u]))
  })
  difference <- fitted_means[, 2] - fitted_means[, 1]
  observed_mean <- fitted_means[cbind(seq_len(nrow(evaluation)), evaluation$a + 1)]
  residual <- evaluation$y - observed_mean
  list(score = difference + ifelse(evaluation$a == 1, residual / prop, -residual / (1 - prop)),
       fitted_if_score = difference + ifelse(evaluation$a == 1, residual / prop_u, -residual / (1 - prop_u)),
       q = prop, q_u = prop_u, mse = mean(residual^2), brier = mean((evaluation$a - prop)^2))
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
hand_feasible_scores <- c(hand_first$fitted_if_score, hand_second$fitted_if_score)
hand_fold_if <- function(hand, own_n, other_n) {
  hand$score + other_n / own_n * (hand$fitted_if_score - hand$score)
}
hand_unequal_if <- c(hand_fold_if(hand_first, sum(first), sum(second)),
                     hand_fold_if(hand_second, sum(second), sum(first)))
stopifnot(sum(first) != sum(second))
close_refit(fit_result$se_feasible, sd(hand_unequal_if) / sqrt(length(hand_unequal_if)))
close_refit(fit_result$coverage_feasible,
            abs(mean(hand_scores) - design$tau) <= qnorm(.975) * fit_result$se_feasible)
close_refit(fit_result$estimate_group_propensity, mean(hand_feasible_scores))
close_refit(fit_result$se_group_propensity, sd(hand_feasible_scores) / sqrt(length(hand_feasible_scores)))
close_refit(fit_result$coverage_group_propensity,
            abs(mean(hand_feasible_scores) - design$tau) <= qnorm(.975) * fit_result$se_group_propensity)
stopifnot(abs(mean(hand_scores) - mean(hand_feasible_scores)) > 1e-4)
close_refit(fit_result$estimate_fold_one, mean(hand_first$score))
close_refit(fit_result$estimate_fold_two, mean(hand_second$score))
close_refit(c(fit_result$q_min_fold_one, fit_result$q_max_fold_one), rep(hand_first$q, 2))
close_refit(c(fit_result$q_min_fold_two, fit_result$q_max_fold_two), rep(hand_second$q, 2))
close_refit(c(fit_result$q_min_fold_one_group_propensity, fit_result$q_max_fold_one_group_propensity),
            range(hand_first$q_u))
close_refit(c(fit_result$q_min_fold_two_group_propensity, fit_result$q_max_fold_two_group_propensity),
            range(hand_second$q_u))
validation_weight <- sum(first) / sum(first + second)
close_refit(fit_result$mse, validation_weight * hand_valid_first$mse +
              (1 - validation_weight) * hand_valid_second$mse)
close_refit(fit_result$brier, validation_weight * hand_valid_first$brier +
              (1 - validation_weight) * hand_valid_second$brier)

# The second repetition in a mixed batch has an intentionally uneven 80/20 split.
one <- cbind(first, first * 4)
two <- cbind(first, first)
oracle <- refit_population(design)[1, ]
mixed <- refit_evaluate(one, two, NULL, design, "u", oracle)
score_var <- oracle$score_sd^2
training_var <- oracle$if_sd^2 - score_var
size_one <- colSums(one)
size_two <- colSums(two)
total <- size_one + size_two
expected_oracle_se <- sqrt((total * score_var +
                              (size_two^2 / size_one + size_one^2 / size_two) * training_var) / total^2)
close_refit(mixed$se_if, expected_oracle_se)
close_refit(mixed$se_feasible[1], mixed$se_group_propensity[1])
stopifnot(mixed$se_feasible[2] > mixed$se_group_propensity[2])
stopifnot(is.null(mixed$mse), is.null(mixed$brier))

expect_count_error <- function(one, two, holdout, message) {
  error <- tryCatch(refit_evaluate(one, two, holdout, design, "u", oracle), error = conditionMessage)
  stopifnot(is.character(error), grepl(message, error, fixed = TRUE))
}
valid <- matrix(first)
expect_count_error(valid, valid, valid * 0, "Holdout counts")
expect_count_error(valid, valid, replace(valid, 1, -1), "Holdout counts")
expect_count_error(valid, valid, replace(valid, 1, NA_real_), "Holdout counts")
expect_count_error(valid, valid, replace(valid, 1, 0.5), "Holdout counts")
expect_count_error(valid, valid, cbind(valid, valid), "one column per repetition")
expect_count_error(valid, valid, valid[-1, , drop = FALSE], "Holdout counts")
expect_count_error(valid, cbind(valid, valid), NULL, "same number of repetitions")
expect_count_error(valid, valid * 0, NULL, "Training counts")

# A treated-outcome shift translates ATE estimates but leaves losses and uncertainty alone.
# Dyadic outcomes keep every atom exactly representable both before and after the shift.
dyadic <- design
dyadic$atoms$y <- round(dyadic$atoms$y * 16) / 16
delta <- 2^30
shifted <- dyadic
shifted$atoms$y <- shifted$atoms$y + delta * shifted$atoms$a
shifted$tau <- shifted$tau + delta
comparison_holdout <- cbind(holdout, holdout)
for (i in seq_len(nrow(refit_population(design)))) {
  population_row <- refit_population(design)[i, ]
  candidate <- population_row$candidate
  baseline <- refit_evaluate(one, two, comparison_holdout, dyadic, candidate, population_row)
  translated <- refit_evaluate(one, two, comparison_holdout, shifted, candidate, population_row)
  unchanged <- c("se", "width", "coverage", "coverage_if", "coverage_centered_if", "mse", "brier")
  estimates <- c("estimate", "estimate_fold_one", "estimate_fold_two")
  if (candidate == "u") {
    unchanged <- c(unchanged, "se_feasible", "coverage_feasible", "se_group_propensity",
                   "coverage_group_propensity")
    estimates <- c(estimates, "estimate_group_propensity")
  }
  close_refit(translated[unchanged], baseline[unchanged])
  for (name in estimates) close_refit(translated[[name]] - delta, baseline[[name]], 3e-7)
}

# Keep the existing pooled fallback when a training fold is missing either arm.
control_counts <- matrix(first * (atoms$a == 0))
treated_counts <- matrix(second * (atoms$a == 1))
control_score <- refit_atom_scores(atoms, refit_fit(treated_counts, design, "u"))$score
treated_score <- refit_atom_scores(atoms, refit_fit(control_counts, design, "u"))$score
fallback_reference <- c(rep(control_score, control_counts), rep(treated_score, treated_counts))
fallback_result <- refit_evaluate(control_counts, treated_counts, NULL, design, "u", oracle)
stopifnot(fallback_result$fallback)
close_refit(fallback_result$estimate, mean(fallback_reference))
close_refit(fallback_result$se, sd(fallback_reference) / sqrt(length(fallback_reference)))

metadata_error <- function(size) {
  held <- cbind(holdout, holdout)
  held[1, 2] <- held[1, 2] + 1L
  error <- tryCatch(refit_draws(design, one, two, held, size), error = conditionMessage)
  stopifnot(is.character(error), grepl("validation_n", error, fixed = TRUE))
}
metadata_error(sum(holdout))
metadata_error(sum(holdout) + 1L)
metadata_error(c(sum(holdout), sum(holdout) + 1L))
metadata_error(999L)
matching <- refit_draws(design, one, two, comparison_holdout, sum(holdout))
stopifnot(nrow(matching) == 2L, attr(matching, "validation_n") == sum(holdout))
expect_size_error <- function(draws, n) {
  error <- tryCatch(refit_summarize(draws, design, n), error = conditionMessage)
  stopifnot(is.character(error), grepl("estimation sample size", error, fixed = TRUE))
}
set.seed(50L)
minimal <- refit_replications(design, n = 2L, reps = 10L, validation_n = 1L)
expect_size_error(minimal, 4000L)
expect_size_error(minimal, c(2L, 2L))
expect_size_error(matching, sum(one[, 1L]) + sum(two[, 1L]))
stopifnot(identical(minimal$estimation_n, rep(2, 10L)), all(refit_summarize(minimal, design, 2L)$n == 2L))

# Propensity ranges omit cells with no observations in the scoring fold.
first_sparse <- first
first_sparse[atoms$cell != 1] <- 0L
full_result <- refit_evaluate(matrix(first_sparse), matrix(second), matrix(holdout),
                              design, "correct", refit_population(design)[3, ])
all_support <- refit_fit(matrix(second), design, "correct")$q
scored_support <- all_support[unique(atoms$cell[first_sparse > 0])]
stopifnot(!identical(range(scored_support), range(all_support)))
close_refit(c(full_result$q_min_fold_one, full_result$q_max_fold_one), range(scored_support))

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
draws$mse_u[1:4] <- c(1, 0, 1, 1)
draws$mse_v[1:4] <- c(0, 1, 0, 1)
draws$tie <- seq_len(nrow(draws)) <= 4
summary <- refit_summarize(draws, design, 201)
ties <- summary[summary$subset == "tie", ]
close_refit(ties$coverage_diff, 0.25)
close_refit(ties$paired_mcse, sqrt(0.6875 / 3))
close_refit(ties$tie_rate, 4 / 125)
stopifnot(ties$reps_subset == 4)
stopifnot(ties$mse_selected_v_count == 2, ties$mse_selected_cover_count == 2)
close_refit(ties$mse_selected_coverage, 0.5)
close_refit(unlist(ties[c("u_only_covered", "v_only_covered", "both_covered", "neither_covered")]),
            c(2, 1, 0, 1))

# A missing tie subset has an explicit replicate count and missing estimates.
draws$tie <- FALSE
summary <- refit_summarize(draws, design, 201)
ties <- summary[summary$subset == "tie", ]
stopifnot(ties$reps_subset == 0, is.na(ties$coverage_diff), is.na(ties$paired_mcse))
stopifnot(ties$cover_count_v == 0, is.na(ties$coverage_wilson_upper_v))

# One paired observation defines a difference, with no estimable paired MCSE.
draws$tie[1] <- TRUE
draws$coverage_u[1] <- TRUE
draws$coverage_v[1] <- FALSE
ties <- subset(refit_summarize(draws, design, 201), subset == "tie")
stopifnot(ties$reps_subset == 1, ties$coverage_diff == 1, is.na(ties$paired_mcse),
          ties$cover_count_v == 0, ties$coverage_wilson_lower_v == 0)
close_refit(ties$coverage_wilson_upper_v, qnorm(.975)^2 / (1 + qnorm(.975)^2))

# Zero observed hits has positive Wilson uncertainty, even with a zero plug-in MCSE.
draws$coverage_v[] <- FALSE
all_draws <- subset(refit_summarize(draws, design, 201), subset == "all")
stopifnot(all_draws$cover_count_v == 0, all_draws$coverage_v == 0, all_draws$coverage_mcse_v == 0,
          all_draws$coverage_wilson_lower_v == 0)
close_refit(all_draws$coverage_wilson_upper_v, qnorm(.975)^2 / (125 + qnorm(.975)^2))

# Shared training draws keep the all-inclusive estimate fixed across validation sizes.
set.seed(798)
sensitivity <- refit_sensitivity(design, n = 201, reps = 25,
                                 validation_sizes = c(50, 100), mse_tolerances = c(0, 0.01, 10))
stopifnot(nrow(sensitivity) == 6, identical(unique(sensitivity$validation_n), c(50, 100)),
          all(sensitivity$subset == "tie"))
for (size in c(50, 100)) {
  counts <- sensitivity$tie_count[sensitivity$validation_n == size]
  stopifnot(all(diff(counts) >= 0), counts[3] == 25)
}
wide <- subset(sensitivity, mse_tolerance == 10)
close_refit(wide$coverage_u[1], wide$coverage_u[2])
close_refit(wide$coverage_v[1], wide$coverage_v[2])
close_refit(wide$coverage_feasible_u[1], wide$coverage_feasible_u[2])

# The second experiment fits separate propensity models and calibrates both losses in population.
independent <- refit_independent_design()
population <- refit_population(independent)
close_refit(sum(independent$atoms$probability), 1)
close_refit(range(independent$cells$e), c(0.1, 0.9))
close_refit(population$brier, c(0.21, 0.21, 0.17))
close_refit(population$factual_mse, c(rep(1.021295238095238, 2), 1))
close_refit(population$bias, c(0, -0.188235294117647, 0))
close_refit(population$score_sd, population$if_sd)

perturbed_independent <- refit_independent_design(interaction = 0.25)
perturbed_population <- refit_population(perturbed_independent)
close_refit(independent$atoms$probability, perturbed_independent$atoms$probability)
close_refit(perturbed_population$brier, c(0.21, 0.21, 0.17))
close_refit(perturbed_population$factual_mse, c(rep(1.031354761904762, 2), 1))
close_refit(perturbed_population$bias, c(-0.009523809523810, -0.225770308123249, 0))

independent_atoms <- independent$atoms
for (variable in c("u", "v")) {
  fit <- refit_fit(matrix(second), independent, variable)
  training <- independent_atoms[rep(seq_len(nrow(independent_atoms)), second), ]
  manual_q <- vapply(independent$cells[[variable]], function(value) {
    treatment <- training$a[training[[variable]] == value]
    (sum(treatment) + 0.5) / (length(treatment) + 1)
  }, numeric(1))
  close_refit(as.vector(fit$q), manual_q)
}

set.seed(311)
independent_draws <- refit_replications(independent, n = 1000, reps = 250, validation_n = 1000)
stopifnot(any(independent_draws$brier_u != independent_draws$brier_v))
gated <- refit_summarize(independent_draws, independent, 1000)
stopifnot(identical(gated$subset, c("all", "mse_tie", "brier_tie", "tie")))
expected_mse_tie <- abs(independent_draws$mse_u - independent_draws$mse_v) <= independent$mse_tolerance
expected_brier_tie <- abs(independent_draws$brier_u - independent_draws$brier_v) <= independent$brier_tolerance
stopifnot(any(expected_mse_tie), any(!expected_mse_tie), any(expected_brier_tie), any(!expected_brier_tie),
          identical(independent_draws$tie, expected_mse_tie & expected_brier_tie),
          gated$mse_fail_count[1] == sum(!expected_mse_tie),
          gated$brier_fail_count[1] == sum(!expected_brier_tie),
          gated$reps_subset[4] == sum(expected_mse_tie & expected_brier_tie),
          gated$reps_subset[4] == sum(unlist(gated[4, c("u_only_covered", "v_only_covered", "both_covered", "neither_covered")])))

stopifnot(inherits(try(refit_replications(design, n = 1, reps = 1), silent = TRUE), "try-error"),
          inherits(try(refit_design("unknown"), silent = TRUE), "try-error"))
cat("Refit checks passed: population identities, unequal-fold variance, count validation, fitted propensities, dual validation gates, sparse fits, paired MCSE, Wilson limits, and nested sensitivity.\n")
