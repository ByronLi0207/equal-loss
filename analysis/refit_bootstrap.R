# Resample within each original fold and refit both nuisance models for each draw.
refit_bootstrap_draws <- function(fold_one, fold_two, design, replicates) {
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
  fit_one <- refit_fit(two, design, "u")
  fit_two <- refit_fit(one, design, "u")
  scores_one <- refit_atom_scores(design$atoms, fit_one)$score
  scores_two <- refit_atom_scores(design$atoms, fit_two)$score
  list(estimate = (colSums(one * scores_one) + colSums(two * scores_two)) / (n_one + n_two),
       fallback = fit_one$fallback | fit_two$fallback)
}

refit_bootstrap_estimates <- function(fold_one, fold_two, design, replicates) {
  refit_bootstrap_draws(fold_one, fold_two, design, replicates)$estimate
}

# Plug the empirical law into the U-only influence function. The full-sample
# arm means and unsmoothed group propensities solve the empirical equations.
refit_sandwich_se <- function(counts, design, first_fold_share = 0.5) {
  if (!is.numeric(first_fold_share) || length(first_fold_share) != 1L || !is.finite(first_fold_share) ||
      first_fold_share <= 0 || first_fold_share >= 1) stop("The first-fold share must be strictly between zero and one.")
  cells <- design$cells
  atoms <- design$atoms
  fit <- refit_fit(counts, design, "u")
  # The unsmoothed equations need both arms in each U group. A sparse column
  # leaves its sandwich SE unavailable without affecting the other repetitions.
  available <- !fit$fallback
  standard_error <- rep(NA_real_, ncol(counts))
  if (!any(available)) return(standard_error)
  counts <- counts[, available, drop = FALSE]
  fit <- lapply(fit[c("q", "m0", "m1")], function(m) m[, available, drop = FALSE])
  n <- colSums(counts)
  # A grouped propensity already makes the training derivatives vanish.
  adjust_fold_weights <- first_fold_share != 0.5 && !isTRUE(design$propensity_by_group)
  if (adjust_fold_weights) {
    pooled_q <- colSums(counts[atoms$a == 1L, , drop = FALSE]) / n
    fit$q[] <- rep(pooled_q, each = nrow(cells))
    pooled_score <- refit_atom_scores(atoms, fit)$score
  }
  for (group in unique(cells$u)) {
    member <- atoms$u == group
    treated <- colSums(counts[member & atoms$a == 1L, , drop = FALSE])
    total <- colSums(counts[member, , drop = FALSE])
    rows <- cells$u == group
    fit$q[rows, ] <- rep(treated / total, each = sum(rows))
  }
  score <- refit_atom_scores(atoms, fit)$score
  sum_squares <- function(x) {
    influence <- sweep(x, 2L, colSums(counts * x) / n)
    colSums(counts * influence^2)
  }
  squared <- sum_squares(score)
  if (adjust_fold_weights) {
    # The cross term cancels after weighting the two folds by their shares.
    imbalance <- (1 - 2 * first_fold_share)^2 / (first_fold_share * (1 - first_fold_share))
    squared <- squared + imbalance * sum_squares(score - pooled_score)
  }
  standard_error[available] <- sqrt(squared) / n
  standard_error
}

refit_interval_pair <- function(first, second) {
  total <- length(first)
  if (total != length(second)) stop("Coverage indicators must refer to the same repetitions.")
  available <- !is.na(first) & !is.na(second)
  first <- first[available]
  second <- second[available]
  difference <- first - second
  count <- length(difference)
  data.frame(both = sum(first & second), first_only = sum(first & !second),
             second_only = sum(!first & second), neither = sum(!first & !second),
             discordant = sum(first != second), coverage_diff = if (count > 0L) mean(difference) else NA_real_,
             paired_mcse = if (count > 1L) stats::sd(difference) / sqrt(count) else NA_real_,
             available_replicates = count, unavailable_replicates = total - count,
             unavailable_rate = if (total > 0L) (total - count) / total else NA_real_)
}

refit_bootstrap_scenario <- function(overlap, n, first_n, seed, replicates, bootstrap_reps) {
  design <- refit_design(overlap)
  population <- subset(refit_population(design), candidate == "u")
  probability <- design$atoms$probability
  set.seed(seed)
  fold_one <- stats::rmultinom(replicates, first_n, probability)
  fold_two <- stats::rmultinom(replicates, n - first_n, probability)
  # This comparison uses the prespecified U-only fit, without any validation selection.
  original <- refit_evaluate(fold_one, fold_two, holdout = NULL, design, "u", population)
  bootstrap <- vapply(seq_len(replicates), function(i) {
    draws <- refit_bootstrap_draws(fold_one[, i], fold_two[, i], design, bootstrap_reps)
    c(se = stats::sd(draws$estimate), fallback_count = sum(draws$fallback))
  }, numeric(2L))
  outer_fallback <- sum(original$fallback)
  inner_fallback <- sum(bootstrap["fallback_count", ])
  inner_total <- as.double(replicates) * bootstrap_reps
  fallback <- data.frame(outer_fallback_reps = outer_fallback, outer_fallback_rate = outer_fallback / replicates,
                         inner_fallback_draws = inner_fallback, inner_total_draws = inner_total,
                         inner_fallback_rate = inner_fallback / inner_total)
  z <- stats::qnorm((1 + design$coverage_level) / 2)
  first_fold_share <- first_n / n
  se <- list(score = original$se, feasible = original$se_feasible,
             sandwich = refit_sandwich_se(fold_one + fold_two, design, first_fold_share),
             bootstrap = bootstrap["se", ])
  hits <- lapply(se, function(standard_error) {
    ifelse(is.finite(standard_error), abs(original$estimate - design$tau) <= z * standard_error, NA)
  })
  config <- data.frame(seed, overlap, n, first_fold_n = first_n, second_fold_n = n - first_n,
                       replicates, bootstrap_reps)
  rows <- lapply(names(se), function(method) {
    standard_error <- se[[method]]
    covered <- hits[[method]]
    available <- !is.na(covered)
    count <- sum(available)
    p <- if (count > 0L) mean(covered[available]) else NA_real_
    paired_score <- refit_interval_pair(covered, original$coverage)
    mean_se <- if (count > 0L) mean(standard_error[available]) else NA_real_
    data.frame(method, config,
               nominal_coverage = design$coverage_level, cover_count = sum(covered[available]), coverage = p,
               coverage_mcse = sqrt(p * (1 - p) / count),
               coverage_difference_vs_score = paired_score$coverage_diff,
               paired_mcse_vs_score = paired_score$paired_mcse,
               empirical_estimator_sd = stats::sd(original$estimate[available]), mean_se,
               mean_width = 2 * z * mean_se, available_replicates = count,
               unavailable_replicates = replicates - count, unavailable_rate = (replicates - count) / replicates)
  })
  pairs <- utils::combn(names(se), 2L, simplify = FALSE, FUN = function(methods) {
    data.frame(config, first = methods[1L], second = methods[2L],
               refit_interval_pair(hits[[methods[1L]]], hits[[methods[2L]]]))
  })
  list(summary = cbind(do.call(rbind, rows), fallback), pairs = cbind(do.call(rbind, pairs), fallback))
}

run_refit_bootstrap <- function(validation) {
  scenarios <- data.frame(overlap = c("weak", "good", "weak", "weak", "weak"),
                          n = c(4000L, 4000L, 1000L, 4000L, 100L), first_n = c(2000L, 2000L, 500L, 3200L, 80L),
                          seed = c(20261207L, 20261220L, 20261221L, 20261222L, 1L),
                          replicates = c(rep(1000L, 4L), 100L), bootstrap_reps = c(rep(399L, 4L), 199L))
  results <- do.call(Map, c(list(f = refit_bootstrap_scenario), as.list(scenarios)))
  files <- c(summary = "refit_bootstrap.csv", pairs = "refit_interval_pairs.csv")
  for (field in names(files)) {
    utils::write.csv(do.call(rbind, lapply(results, `[[`, field)), file.path(validation, files[[field]]),
                     row.names = FALSE)
  }
}
