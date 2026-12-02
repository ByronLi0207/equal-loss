# Resample within each original fold and refit both nuisance models for each draw.
refit_bootstrap_estimates <- function(fold_one, fold_two, design, replicates) {
  valid_fold <- function(counts) {
    length(counts) == nrow(design$atoms) && refit_valid_counts(counts, 0) &&
      sum(counts) > 0 && sum(counts) <= .Machine$integer.max
  }
  if (!valid_fold(fold_one) || !valid_fold(fold_two)) stop("Provide nonempty atom count vectors for both folds.")
  if (length(replicates) != 1L || !refit_valid_counts(replicates, 2)) stop("Use at least two bootstrap replicates.")
  n_one <- sum(fold_one)
  n_two <- sum(fold_two)
  one <- stats::rmultinom(replicates, n_one, fold_one)
  two <- stats::rmultinom(replicates, n_two, fold_two)
  scores_one <- refit_atom_scores(design$atoms, refit_fit(two, design, "u"))$score
  scores_two <- refit_atom_scores(design$atoms, refit_fit(one, design, "u"))$score
  (colSums(one * scores_one) + colSums(two * scores_two)) / (n_one + n_two)
}

# Plug the empirical law into the U-only influence function. The full-sample
# arm means and unsmoothed group propensities solve the empirical equations.
refit_sandwich_se <- function(counts, design) {
  cells <- design$cells
  atoms <- design$atoms
  fit <- refit_fit(counts, design, "u")
  if (any(fit$fallback)) stop("The sandwich comparison requires both arms in each U group.")
  for (group in unique(cells$u)) {
    member <- atoms$u == group
    treated <- colSums(counts[member & atoms$a == 1L, , drop = FALSE])
    total <- colSums(counts[member, , drop = FALSE])
    rows <- cells$u == group
    fit$q[rows, ] <- rep(treated / total, each = sum(rows))
  }
  score <- refit_atom_scores(atoms, fit)$score
  n <- colSums(counts)
  center <- colSums(counts * score) / n
  influence <- sweep(score, 2L, center)
  sqrt(colSums(counts * influence^2)) / n
}

run_refit_bootstrap <- function(validation) {
  seed <- 20261207L
  n <- 4000L
  replicates <- 1000L
  bootstrap_reps <- 399L
  design <- refit_design("weak")
  population <- subset(refit_population(design), candidate == "u")
  probability <- design$atoms$probability
  set.seed(seed)
  fold_one <- stats::rmultinom(replicates, n / 2L, probability)
  fold_two <- stats::rmultinom(replicates, n / 2L, probability)
  # This comparison uses the prespecified U-only fit, without any validation selection.
  original <- refit_evaluate(fold_one, fold_two, holdout = NULL, design, "u", population)
  bootstrap_se <- vapply(seq_len(replicates), function(i) {
    estimates <- refit_bootstrap_estimates(fold_one[, i], fold_two[, i], design, bootstrap_reps)
    stats::sd(estimates)
  }, numeric(1))
  z <- stats::qnorm((1 + design$coverage_level) / 2)
  se <- list(score = original$se, feasible = original$se_feasible,
             sandwich = refit_sandwich_se(fold_one + fold_two, design), bootstrap = bootstrap_se)
  rows <- lapply(names(se), function(method) {
    standard_error <- se[[method]]
    covered <- abs(original$estimate - design$tau) <= z * standard_error
    p <- mean(covered)
    paired_difference <- covered - original$coverage
    data.frame(method, seed, overlap = design$overlap, n, replicates, bootstrap_reps,
               nominal_coverage = design$coverage_level, cover_count = sum(covered), coverage = p,
               coverage_mcse = sqrt(p * (1 - p) / replicates),
               coverage_difference_vs_score = mean(paired_difference),
               paired_mcse_vs_score = stats::sd(paired_difference) / sqrt(replicates),
               empirical_estimator_sd = stats::sd(original$estimate), mean_se = mean(standard_error),
               mean_width = 2 * z * mean(standard_error))
  })
  utils::write.csv(do.call(rbind, rows), file.path(validation, "refit_bootstrap.csv"), row.names = FALSE)
}
