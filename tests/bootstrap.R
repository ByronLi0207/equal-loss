source("analysis/refit_bootstrap.R")

design <- refit_design("weak")
fold_one <- rep(c(2, 1, 3, 4), length.out = nrow(design$atoms))
fold_two <- rep(c(1, 5, 2), length.out = nrow(design$atoms))
bootstrap_reps <- 11L

set.seed(72L)
actual <- refit_bootstrap_estimates(fold_one, fold_two, design, bootstrap_reps)
set.seed(72L)
resampled_one <- stats::rmultinom(bootstrap_reps, sum(fold_one), fold_one)
resampled_two <- stats::rmultinom(bootstrap_reps, sum(fold_two), fold_two)
score_individual <- function(held_out, training) {
  atoms <- design$atoms
  fit <- refit_fit(matrix(training), design, "u")
  sampled <- atoms[rep(seq_len(nrow(atoms)), times = held_out), ]
  m0 <- fit$m0[sampled$cell, 1L]
  m1 <- fit$m1[sampled$cell, 1L]
  q <- fit$q[sampled$cell, 1L]
  m1 - m0 + ifelse(sampled$a == 1L, (sampled$y - m1) / q, -(sampled$y - m0) / (1 - q))
}
expected <- vapply(seq_len(bootstrap_reps), function(i) {
  a <- resampled_one[, i]
  b <- resampled_two[, i]
  mean(c(score_individual(a, b), score_individual(b, a)))
}, numeric(1))
stopifnot(isTRUE(all.equal(actual, expected, tolerance = 1e-12)))
stopifnot(stats::sd(actual) > 0)

single_atom <- rep(0, nrow(design$atoms))
single_atom[1L] <- 5
stopifnot(stats::sd(refit_bootstrap_estimates(single_atom, single_atom, design, 3L)) == 0)
stopifnot(inherits(try(refit_bootstrap_estimates(fold_one, fold_two[-1L], design, 3L), silent = TRUE), "try-error"))
stopifnot(identical(refit_bootstrap_draws(single_atom, single_atom, design, 3L)$fallback, rep(TRUE, 3L)))

missing_group_arm <- function(counts) {
  atoms <- design$atoms
  colSums(rowsum(counts, paste(atoms$u, atoms$a)) == 0L) > 0L
}
set.seed(72L)
diagnostics <- refit_bootstrap_draws(fold_one, fold_two, design, bootstrap_reps)
stopifnot(identical(diagnostics$estimate, actual),
          identical(diagnostics$fallback, missing_group_arm(resampled_one) | missing_group_arm(resampled_two)))

# Compare the empirical sandwich to a numerical derivative of g-computation.
counts <- fold_one + fold_two
n <- sum(counts)
probability <- counts / n
g_computation <- function(p) {
  atoms <- design$atoms
  sum(vapply(unique(atoms$u), function(group) {
    member <- atoms$u == group
    arm_mean <- function(arm) {
      idx <- member & atoms$a == arm
      stats::weighted.mean(atoms$y[idx], p[idx])
    }
    sum(p[member]) * (arm_mean(1L) - arm_mean(0L))
  }, numeric(1)))
}
step <- 1e-5
influence <- vapply(seq_along(probability), function(j) {
  direction <- as.numeric(seq_along(probability) == j) - probability
  (g_computation(probability + step * direction) - g_computation(probability - step * direction)) / (2 * step)
}, numeric(1))
expected_se <- sqrt(sum(probability * influence^2) / n)
stopifnot(abs(refit_sandwich_se(matrix(counts), design) - expected_se) < 1e-9)
within_batch <- refit_sandwich_se(cbind(counts, single_atom, counts), design)
stopifnot(all(abs(within_batch[c(1L, 3L)] - expected_se) < 1e-9), is.na(within_batch[2L]),
          all(is.na(refit_sandwich_se(cbind(single_atom, single_atom), design, 0.8))))

# Unequal folds contribute different training weights to the original estimator.
fit_at_counts <- refit_fit(matrix(counts), design, "u")
fit_at_counts$q[] <- sum(counts * design$atoms$a) / n
ordinary <- drop(refit_atom_scores(design$atoms, fit_at_counts)$score)
ordinary <- ordinary - sum(probability * ordinary)
share <- 0.8
first <- ordinary + (1 - share) / share * (influence - ordinary)
second <- ordinary + share / (1 - share) * (influence - ordinary)
expected_unequal <- sqrt(sum(probability * (share * first^2 + (1 - share) * second^2)) / n)
stopifnot(abs(refit_sandwich_se(matrix(counts), design, share) - expected_unequal) < 1e-9)

# A grouped propensity already centers the outcome equations within group.
grouped_design <- refit_independent_design()
set.seed(141L)
grouped_counts <- stats::rmultinom(1L, 4000L, grouped_design$atoms$probability)
stopifnot(identical(refit_sandwich_se(grouped_counts, grouped_design, 0.5),
                    refit_sandwich_se(grouped_counts, grouped_design, 0.8)))

first <- c(TRUE, TRUE, TRUE, FALSE, FALSE)
second <- c(TRUE, TRUE, FALSE, TRUE, FALSE)
pair <- refit_interval_pair(first, second)
stopifnot(pair$both == 2L, pair$first_only == 1L, pair$second_only == 1L, pair$neither == 1L,
          pair$discordant == 2L, pair$coverage_diff == 0,
          abs(pair$paired_mcse - stats::sd(first - second) / sqrt(length(first))) < 1e-14)

pair <- refit_interval_pair(c(TRUE, FALSE, NA, FALSE), c(FALSE, FALSE, TRUE, NA))
stopifnot(pair$available_replicates == 2L, pair$unavailable_replicates == 2L,
          pair$unavailable_rate == 0.5, pair$first_only == 1L, pair$neither == 1L,
          pair$coverage_diff == 0.5, abs(pair$paired_mcse - 0.5) < 1e-14)
no_pair <- refit_interval_pair(c(TRUE, NA), c(NA, FALSE))
stopifnot(no_pair$available_replicates == 0L, no_pair$unavailable_rate == 1,
          is.na(no_pair$coverage_diff), is.na(no_pair$paired_mcse))

# The reviewer fixture misses an arm in three empirical laws, all sandwich-only failures.
sparse_trial <- refit_bootstrap_scenario("weak", 100L, 80L, 1L, 100L, 2L)
summary <- sparse_trial$summary
pairs <- sparse_trial$pairs
sandwich <- summary$method == "sandwich"
sandwich_pair <- pairs$first == "sandwich" | pairs$second == "sandwich"
stopifnot(identical(as.numeric(summary$available_replicates), ifelse(sandwich, 97, 100)),
          identical(as.numeric(summary$unavailable_replicates), ifelse(sandwich, 3, 0)),
          identical(as.numeric(pairs$available_replicates), ifelse(sandwich_pair, 97, 100)),
          identical(as.numeric(pairs$unavailable_replicates), ifelse(sandwich_pair, 3, 0)),
          all(summary$cover_count / summary$available_replicates == summary$coverage),
          all(pairs$both + pairs$first_only + pairs$second_only + pairs$neither == pairs$available_replicates),
          all(pairs$first_only + pairs$second_only == pairs$discordant))

fallback_trial <- refit_bootstrap_scenario("weak", 100L, 80L, 1L, 100L, 199L)
for (table in fallback_trial) {
  stopifnot(all(table$outer_fallback_reps == 73L), all(table$outer_fallback_rate == 0.73),
            all(table$inner_fallback_draws == 17801L), all(table$inner_total_draws == 19900L),
            all(table$inner_fallback_rate == 17801 / 19900), "outer_fallback_rate" %in% names(table))
}
