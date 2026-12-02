# Two-fold refits with prespecified arm-specific outcome regressions.
refit_design <- function(overlap = c("good", "weak"),
                         mse_tolerance = 0.005, brier_tolerance = 0.005, v_scale = 1,
                         effect_modifier = 0) {
  overlap <- match.arg(overlap)
  nonnegative_scalar <- function(x) is.numeric(x) && length(x) == 1L && is.finite(x) && x >= 0
  if (!nonnegative_scalar(mse_tolerance) || !nonnegative_scalar(brier_tolerance)) {
    stop("Validation loss tolerances must be finite nonnegative scalars.")
  }
  if (!nonnegative_scalar(v_scale)) stop("The V signal scale must be a finite nonnegative scalar.")
  if (!is.numeric(effect_modifier) || length(effect_modifier) != 1L || !is.finite(effect_modifier)) {
    stop("The U effect modifier must be a finite scalar.")
  }
  s <- if (overlap == "good") 0.20 else 0.42
  b <- 0.10
  c <- v_scale * sqrt(mean(c(b, b + effect_modifier)^2)) * sqrt(1 - 4 * s^2)
  tau <- 1
  cells <- expand.grid(u = c(-1, 1), v = c(-1, 1))
  cells$mass <- 1 / nrow(cells)
  cells$e <- 0.5 + s * cells$u
  atoms <- expand.grid(cell = seq_len(nrow(cells)), a = 0:1, noise = c(-1, 1))
  atoms$u <- cells$u[atoms$cell]
  atoms$v <- cells$v[atoms$cell]
  atoms$y <- b * atoms$u + c * atoms$v + (tau + effect_modifier * atoms$u) * atoms$a + atoms$noise
  e <- cells$e[atoms$cell]
  atoms$probability <- cells$mass[atoms$cell] * ifelse(atoms$a == 1, e, 1 - e) / 2
  list(overlap = overlap, cells = cells, atoms = atoms, s = s, b = b, c = c,
       tau = tau, effect_modifier = effect_modifier, coverage_level = 0.95, mse_tolerance = mse_tolerance,
       brier_tolerance = brier_tolerance, v_scale = v_scale)
}

refit_independent_design <- function(mse_tolerance = 0.005, brier_tolerance = 0.005,
                                     interaction = NULL) {
  design <- refit_design("good", mse_tolerance = mse_tolerance, brier_tolerance = brier_tolerance)
  s <- design$s
  d <- 0.25 - s^2
  within_group_variance <- 1 - s^2 / d
  signed_variance <- 2 * s + 2 * s^3 / d
  v_coefficient <- 0.04
  if (is.null(interaction)) interaction <- v_coefficient / s
  if (!is.numeric(interaction) || length(interaction) != 1L || !is.finite(interaction)) {
    stop("The UV effect modifier must be a finite scalar.")
  }
  # Retune the U coefficient to equalize the population factual risks for every interaction.
  u_coefficient <- -v_coefficient - interaction * signed_variance / within_group_variance
  design$overlap <- "independent_propensity"
  design$propensity_by_group <- TRUE
  design$b <- u_coefficient
  design$c <- v_coefficient
  design$effect_modifier <- interaction
  design$cells$e <- with(design$cells, 0.5 + s * (u + v))
  e <- design$cells$e[design$atoms$cell]
  design$atoms$y <- with(design$atoms, u_coefficient * u + v_coefficient * v +
                           (design$tau + interaction * u * v) * a + noise)
  design$atoms$probability <- with(design$atoms, ifelse(a == 1, e, 1 - e) / 8)
  design
}

refit_model_groups <- function(design, candidate) {
  cells <- design$cells
  if (candidate == "u") return(cells$u)
  if (candidate == "v") return(cells$v)
  seq_len(nrow(cells))
}

refit_propensity <- function(counts, design, cell_groups) {
  atoms <- design$atoms
  q <- matrix(NA_real_, nrow(design$cells), ncol(counts))
  for (group in unique(cell_groups)) {
    idx <- cell_groups == group
    in_group <- idx[atoms$cell]
    group_total <- colSums(counts[in_group, , drop = FALSE])
    group_treated <- colSums(counts[in_group & atoms$a == 1, , drop = FALSE])
    # Jeffreys smoothing keeps the predicted propensity interior, including empty cells.
    rate <- (group_treated + 0.5) / (group_total + 1)
    q[idx, ] <- rep(rate, each = sum(idx))
  }
  q
}

refit_validate_count_matrix <- function(counts, design, label) {
  valid <- is.matrix(counts) && is.numeric(counts) && nrow(counts) == nrow(design$atoms) &&
    ncol(counts) >= 1L && all(is.finite(counts)) && all(counts >= 0 & counts == floor(counts))
  if (valid) {
    total <- colSums(counts)
    valid <- all(is.finite(total) & total > 0)
  }
  if (!valid) {
    stop(label, " counts must be a matrix of nonnegative atom counts with nonempty columns.")
  }
}

refit_fit <- function(counts, design, candidate = c("u", "v", "correct"), treated_offset = 0) {
  candidate <- match.arg(candidate)
  refit_validate_count_matrix(counts, design, "Training")
  atoms <- design$atoms
  cell_groups <- refit_model_groups(design, candidate)
  groups <- cell_groups[atoms$cell]
  arm <- atoms$a
  total <- colSums(counts)
  weighted_outcomes <- (atoms$y - treated_offset * arm) * counts
  pooled <- colSums(weighted_outcomes) / total
  outcome_model <- function(treated) {
    fallback <- rep(FALSE, ncol(counts))
    in_arm <- arm == treated
    arm_total <- colSums(counts[in_arm, , drop = FALSE])
    pooled_arm <- colSums(weighted_outcomes[in_arm, , drop = FALSE]) / pmax(arm_total, 1)
    missing_arm <- arm_total == 0
    # If all observations came from the opposite arm, express their pooled
    # mean on this arm's scale so the original-scale fallback stays the same.
    pooled_arm[missing_arm] <- pooled[missing_arm] + treated_offset * (1 - 2 * treated)
    fitted <- matrix(NA_real_, nrow(design$cells), ncol(counts))
    for (group in unique(cell_groups)) {
      in_group <- groups == group & in_arm
      group_total <- colSums(counts[in_group, , drop = FALSE])
      estimate <- colSums(weighted_outcomes[in_group, , drop = FALSE]) / pmax(group_total, 1)
      empty <- group_total == 0
      estimate[empty] <- pooled_arm[empty]
      fallback <- fallback | empty
      idx <- cell_groups == group
      fitted[idx, ] <- rep(estimate, each = sum(idx))
    }
    list(fitted = fitted, fallback = fallback)
  }
  prop_group <- if (candidate == "correct" || isTRUE(design$propensity_by_group)) {
    cell_groups
  } else {
    rep(1, nrow(design$cells))
  }
  q <- refit_propensity(counts, design, prop_group)
  m0 <- outcome_model(0)
  m1 <- outcome_model(1)
  list(q = q, m0 = m0$fitted, m1 = m1$fitted, fallback = m0$fallback | m1$fallback)
}

refit_atom_scores <- function(atoms, fit, treated_offset = 0) {
  m0 <- fit$m0[atoms$cell, , drop = FALSE]
  m1 <- fit$m1[atoms$cell, , drop = FALSE]
  q <- fit$q[atoms$cell, , drop = FALSE]
  a <- atoms$a
  y <- atoms$y - treated_offset * a
  observed_prediction <- a * m1 + (1 - a) * m0
  list(score = m1 - m0 + a * (y - m1) / q - (1 - a) * (y - m0) / (1 - q),
       squared_error = (y - observed_prediction)^2, brier = (a - q)^2)
}

refit_independent_population <- function(design) {
  atoms <- design$atoms
  p <- atoms$probability
  rows <- lapply(c("u", "v", "correct"), function(candidate) {
    groups <- refit_model_groups(design, candidate)
    atom_groups <- groups[atoms$cell]
    group_mean <- function(values, include) {
      vapply(groups, function(group) {
        keep <- include & atom_groups == group
        stats::weighted.mean(values[keep], p[keep])
      }, numeric(1))
    }
    q <- group_mean(atoms$a, rep(TRUE, nrow(atoms)))
    fit <- list(m0 = matrix(group_mean(atoms$y, atoms$a == 0)),
                m1 = matrix(group_mean(atoms$y, atoms$a == 1)), q = matrix(q))
    moments <- refit_atom_scores(atoms, fit)
    center <- sum(p * moments$score)
    bias <- center - design$tau
    score_sd <- sqrt(sum(p * (moments$score - center)^2))
    # Each candidate fits both nuisances on the same grouping, so the score is the
    # influence function for that grouping's adjusted contrast, which can differ from the ATE.
    data.frame(overlap = design$overlap, candidate = candidate, truth = design$tau,
               factual_mse = sum(p * moments$squared_error), brier = sum(p * moments$brier),
               bias = bias, enumerated_bias = bias, score_sd = score_sd, if_sd = score_sd,
               bias_per_if_sd = bias / score_sd, propensity_min = min(q), propensity_max = max(q))
  })
  do.call(rbind, rows)
}

refit_population <- function(design) {
  if (isTRUE(design$propensity_by_group)) return(refit_independent_population(design))
  cells <- design$cells
  atoms <- design$atoms
  p <- atoms$probability
  truth_m0 <- with(cells, design$b * u + design$c * v)
  effect <- design$tau + design$effect_modifier * cells$u
  sd_at <- function(score) sqrt(sum(p * (score - sum(p * score))^2))
  rows <- lapply(c("u", "v", "correct"), function(candidate) {
    if (candidate == "u") {
      m0 <- design$b * cells$u
      m1 <- m0 + effect
    } else if (candidate == "v") {
      m0 <- design$c * cells$v - 2 * design$b * design$s
      m1 <- design$c * cells$v + design$tau + 2 * (design$b + design$effect_modifier) * design$s
    } else {
      m0 <- truth_m0
      m1 <- truth_m0 + effect
    }
    q <- if (candidate == "correct") cells$e else rep(0.5, nrow(cells))
    fit <- list(m0 = matrix(m0), m1 = matrix(m1), q = matrix(q))
    moment <- refit_atom_scores(atoms, fit)
    center <- sum(p * moment$score)
    bias <- if (candidate == "v") 2 * design$s * (2 * design$b + design$effect_modifier) else 0
    # Outcome estimation within U changes the first-order variance when the working
    # propensity is pooled. The added training term replaces q by e(U) in the score.
    adjusted <- moment$score
    if (candidate == "u") {
      fit$q <- matrix(cells$e)
      adjusted <- refit_atom_scores(atoms, fit)$score
    }
    if_sd <- sd_at(adjusted)
    data.frame(overlap = design$overlap, candidate = candidate, truth = design$tau,
               factual_mse = sum(p * moment$squared_error), brier = sum(p * moment$brier),
               bias = bias, enumerated_bias = center - design$tau,
               score_sd = sd_at(moment$score), if_sd = if_sd, bias_per_if_sd = bias / if_sd)
  })
  do.call(rbind, rows)
}

refit_evaluate <- function(fold_one, fold_two, holdout, design, candidate, population) {
  # Work on the scale with the true effect subtracted from treated outcomes.
  # Adding it back to each estimate leaves the estimator unchanged algebraically.
  offset <- design$tau
  predict_one <- refit_fit(fold_two, design, candidate, treated_offset = offset)
  predict_two <- refit_fit(fold_one, design, candidate, treated_offset = offset)
  if (ncol(fold_one) != ncol(fold_two)) stop("Training folds must contain the same number of repetitions.")
  if (!is.null(holdout)) {
    refit_validate_count_matrix(holdout, design, "Holdout")
    if (ncol(holdout) != ncol(fold_one)) stop("Holdout counts must have one column per repetition.")
  }
  one <- refit_atom_scores(design$atoms, predict_one, treated_offset = offset)
  two <- refit_atom_scores(design$atoms, predict_two, treated_offset = offset)
  n_one <- colSums(fold_one)
  n_two <- colSums(fold_two)
  n <- n_one + n_two
  score_moments <- function(score_one, score_two) {
    mean_score <- (colSums(fold_one * score_one) + colSums(fold_two * score_two)) / n
    square_one <- colSums(fold_one * sweep(score_one, 2L, mean_score)^2)
    square_two <- colSums(fold_two * sweep(score_two, 2L, mean_score)^2)
    list(mean = mean_score, se = sqrt((square_one + square_two) / n / (n - 1)))
  }
  moments <- score_moments(one$score, two$score)
  se <- moments$se
  z <- stats::qnorm((1 + design$coverage_level) / 2)
  error <- moments$mean
  unbalanced <- n_one != n_two
  pooled_u <- candidate == "u" && !isTRUE(design$propensity_by_group)
  oracle_se <- population$if_sd / sqrt(n)
  oracle_margin <- z * population$if_sd / sqrt(n)
  if (pooled_u && any(unbalanced)) {
    # In the pooled U design, the training term is uncorrelated with the population
    # score: conditional residual variance is constant and the pooled rate is 1/2.
    # The two folds multiply the training term by their opposite sample-size ratios.
    training_variance <- population$if_sd^2 - population$score_sd^2
    imbalance <- (n_one[unbalanced] - n_two[unbalanced])^2 /
      (n_one[unbalanced] * n_two[unbalanced])
    oracle_se[unbalanced] <- sqrt((population$if_sd^2 + imbalance * training_variance) / n[unbalanced])
    oracle_margin[unbalanced] <- z * oracle_se[unbalanced]
  }
  holdout_loss <- function(name) {
    loss_one <- colSums(holdout * one[[name]])
    loss_two <- colSums(holdout * two[[name]])
    (n_one * loss_one + n_two * loss_two) / (colSums(holdout) * n)
  }
  propensity_range <- function(counts, fit) {
    # Summarize predicted propensities only at observations scored on this fold.
    cell_observed <- rowsum(counts, design$atoms$cell, reorder = TRUE) > 0
    lower <- upper <- fit$q
    lower[!cell_observed] <- Inf
    upper[!cell_observed] <- -Inf
    list(min = apply(lower, 2, min), max = apply(upper, 2, max))
  }
  q_one <- propensity_range(fold_one, predict_one)
  q_two <- propensity_range(fold_two, predict_two)
  result <- list(estimate = error + offset, se = se, width = 2 * z * se,
                 coverage = abs(error) <= z * se,
                 se_if = oracle_se, coverage_if = abs(error) <= oracle_margin,
                 coverage_centered_if = abs(error - population$bias) <= oracle_margin,
                 fallback = predict_one$fallback | predict_two$fallback,
                 estimate_fold_one = colSums(fold_one * one$score) / n_one + offset,
                 estimate_fold_two = colSums(fold_two * two$score) / n_two + offset,
                 q_min_fold_one = q_one$min, q_max_fold_one = q_one$max,
                 q_min_fold_two = q_two$min, q_max_fold_two = q_two$max)
  if (!is.null(holdout)) {
    result$mse <- holdout_loss("squared_error")
    result$brier <- holdout_loss("brier")
  }
  if (candidate == "u") {
    adjusted_moments <- moments
    q_one_group <- q_one
    q_two_group <- q_two
    if (pooled_u) {
      predict_one$q <- refit_propensity(fold_two, design, design$cells$u)
      predict_two$q <- refit_propensity(fold_one, design, design$cells$u)
      adjusted_one <- refit_atom_scores(design$atoms, predict_one, treated_offset = offset)$score
      adjusted_two <- refit_atom_scores(design$atoms, predict_two, treated_offset = offset)$score
      adjusted_moments <- score_moments(adjusted_one, adjusted_two)
      q_one_group <- propensity_range(fold_one, predict_one)
      q_two_group <- propensity_range(fold_two, predict_two)
    }
    result$se_feasible <- adjusted_moments$se
    if (pooled_u && any(unbalanced)) {
      # A fold's training contribution affects the opposite scoring fold. Keep its
      # multiplier separate from the grouped-propensity point estimator's score.
      apply_training_weight <- function(score, adjusted, own_n, other_n) {
        scored <- score[, unbalanced, drop = FALSE]
        difference <- adjusted[, unbalanced, drop = FALSE] - scored
        adjusted[, unbalanced] <- scored + sweep(difference, 2L, other_n[unbalanced] / own_n[unbalanced], `*`)
        adjusted
      }
      influence_one <- apply_training_weight(one$score, adjusted_one, n_one, n_two)
      influence_two <- apply_training_weight(two$score, adjusted_two, n_two, n_one)
      result$se_feasible <- score_moments(influence_one, influence_two)$se
    }
    result$coverage_feasible <- abs(error) <= z * result$se_feasible
    result$estimate_group_propensity <- adjusted_moments$mean + offset
    result$se_group_propensity <- adjusted_moments$se
    result$coverage_group_propensity <- abs(adjusted_moments$mean) <= z * adjusted_moments$se
    result$q_min_fold_one_group_propensity <- q_one_group$min
    result$q_max_fold_one_group_propensity <- q_one_group$max
    result$q_min_fold_two_group_propensity <- q_two_group$min
    result$q_max_fold_two_group_propensity <- q_two_group$max
  }
  result
}

refit_valid_counts <- function(x, minimum) {
  is.numeric(x) && length(x) > 0L && all(is.finite(x) & x >= minimum &
                                        x == floor(x) & x <= .Machine$integer.max)
}

refit_validate_simulation <- function(n, reps, validation_n) {
  if (length(n) != 1L || length(reps) != 1L || !refit_valid_counts(n, 2) ||
      !refit_valid_counts(reps, 1) || !refit_valid_counts(validation_n, 1)) {
    stop("Sample and repetition counts must be whole numbers with two nonempty training folds.")
  }
}

refit_draws <- function(design, fold_one, fold_two, holdout, validation_n) {
  if (is.null(holdout)) stop("Holdout counts are required for validation draws.")
  refit_validate_count_matrix(holdout, design, "Holdout")
  if (length(validation_n) != 1L || !refit_valid_counts(validation_n, 1) ||
      any(colSums(holdout) != validation_n)) {
    stop("validation_n must be one positive whole number matching each holdout column's total.")
  }
  population <- refit_population(design)
  columns <- lapply(seq_len(nrow(population)), function(i) {
    suffix <- population$candidate[i]
    values <- refit_evaluate(fold_one, fold_two, holdout, design, suffix, population[i, ])
    names(values) <- paste(names(values), suffix, sep = "_")
    values
  })
  draws <- as.data.frame(do.call(c, columns))
  draws$tie <- abs(draws$mse_u - draws$mse_v) <= design$mse_tolerance &
    abs(draws$brier_u - draws$brier_v) <= design$brier_tolerance
  draws$estimation_n <- colSums(fold_one) + colSums(fold_two)
  attr(draws, "validation_n") <- validation_n
  draws
}

refit_count_draws <- function(design, n, reps, validation_n) {
  refit_validate_simulation(n, reps, validation_n)
  if (length(validation_n) != 1L) stop("Provide one validation sample size.")
  p <- design$atoms$probability
  n_one <- n %/% 2
  list(fold_one = stats::rmultinom(reps, n_one, p),
       fold_two = stats::rmultinom(reps, n - n_one, p),
       holdout = stats::rmultinom(reps, validation_n, p))
}

refit_replications <- function(design, n, reps, validation_n = 2000L) {
  counts <- refit_count_draws(design, n, reps, validation_n)
  refit_draws(design, counts$fold_one, counts$fold_two, counts$holdout, validation_n)
}

refit_wilson_interval <- function(hits, count) {
  if (count == 0L) return(c(lower = NA_real_, upper = NA_real_))
  z <- stats::qnorm(0.975)
  rate <- hits / count
  denominator <- 1 + z^2 / count
  center <- (rate + z^2 / (2 * count)) / denominator
  half_width <- z * sqrt((rate * (1 - rate) + z^2 / (4 * count)) / count) / denominator
  c(lower = if (hits == 0L) 0 else center - half_width,
    upper = if (hits == count) 1 else center + half_width)
}

refit_summarize <- function(draws, design, n) {
  total <- nrow(draws)
  actual <- draws[["estimation_n"]]
  if (length(n) != 1L || !refit_valid_counts(n, 2) || length(actual) != total ||
      !refit_valid_counts(actual, 2) || any(actual != n)) {
    stop("The reported estimation sample size n must match the two estimation folds in every draw.")
  }
  ties <- sum(draws$tie)
  rate <- ties / total
  validation_n <- attr(draws, "validation_n")
  if (is.null(validation_n)) validation_n <- NA_integer_
  independent <- isTRUE(design$propensity_by_group)
  if (independent) {
    mse_tie <- abs(draws$mse_u - draws$mse_v) <= design$mse_tolerance
    brier_tie <- abs(draws$brier_u - draws$brier_v) <= design$brier_tolerance
    mse_fail_count <- sum(!mse_tie)
    brier_fail_count <- sum(!brier_tie)
  }
  summarize_subset <- function(subset, keep) {
    sample <- draws[keep, , drop = FALSE]
    count <- nrow(sample)
    mean_when_present <- function(x) if (count) mean(x) else NA_real_
    sd_when_replicated <- function(x) if (count >= 2L) stats::sd(x) else NA_real_
    paired <- as.numeric(sample$coverage_u) - as.numeric(sample$coverage_v)
    # The validation rule picks the smaller factual MSE. An exact numerical tie picks U.
    choose_v <- sample$mse_v < sample$mse_u
    selected_coverage <- ifelse(choose_v, sample$coverage_v, sample$coverage_u)
    common <- list(overlap = design$overlap, n = n, validation_n = validation_n,
                   subset = subset, reps_total = total, reps_subset = count, tie_count = ties,
                   tie_rate = rate, tie_mcse = sqrt(rate * (1 - rate) / total),
                   mse_tolerance = design$mse_tolerance, brier_tolerance = design$brier_tolerance,
                   u_only_covered = sum(paired == 1), v_only_covered = sum(paired == -1),
                   both_covered = sum(sample$coverage_u & sample$coverage_v),
                   neither_covered = sum(!sample$coverage_u & !sample$coverage_v),
                   coverage_diff = mean_when_present(paired),
                   paired_mcse = sd_when_replicated(paired) / sqrt(count),
                   coverage_feasible_u = mean_when_present(sample$coverage_feasible_u),
                   cover_count_feasible_u = sum(sample$coverage_feasible_u),
                   mean_se_feasible_u = mean_when_present(sample$se_feasible_u),
                   mse_selected_v_count = sum(choose_v),
                   mse_selected_v_rate = mean_when_present(choose_v),
                   mse_selected_cover_count = sum(selected_coverage),
                   mse_selected_coverage = mean_when_present(selected_coverage))
    fields <- lapply(c("u", "v", "correct"), function(candidate) {
      col <- function(name) sample[[paste(name, candidate, sep = "_")]]
      hits <- sum(col("coverage"))
      coverage <- mean_when_present(col("coverage"))
      wilson <- refit_wilson_interval(hits, count)
      metrics <- list(cover_count = hits, coverage = coverage,
                      coverage_mcse = sqrt(coverage * (1 - coverage) / count),
                      coverage_wilson_lower = wilson[["lower"]], coverage_wilson_upper = wilson[["upper"]],
                      coverage_if = mean_when_present(col("coverage_if")),
                      coverage_centered_if = mean_when_present(col("coverage_centered_if")),
                      bias = mean_when_present(col("estimate") - design$tau),
                      empirical_sd = sd_when_replicated(col("estimate")), mean_se = mean_when_present(col("se")),
                      mean_width = mean_when_present(col("width")), mean_mse = mean_when_present(col("mse")),
                      mean_brier = mean_when_present(col("brier")), fallback_rate = mean_when_present(col("fallback")))
      names(metrics) <- paste(names(metrics), candidate, sep = "_")
      metrics
    })
    if (independent) {
      gate_metrics <- list(mse_fail_count = mse_fail_count, brier_fail_count = brier_fail_count,
                           mse_fail_rate = mse_fail_count / total, brier_fail_rate = brier_fail_count / total)
    } else {
      hits <- sum(sample$coverage_group_propensity_u)
      wilson <- refit_wilson_interval(hits, count)
      coverage_difference <- as.numeric(sample$coverage_group_propensity_u) - as.numeric(sample$coverage_u)
      gate_metrics <- list(coverage_group_propensity_u = mean_when_present(sample$coverage_group_propensity_u),
                           cover_count_group_propensity_u = hits,
                           coverage_wilson_lower_group_propensity_u = wilson[["lower"]],
                           coverage_wilson_upper_group_propensity_u = wilson[["upper"]],
                           mean_se_group_propensity_u = mean_when_present(sample$se_group_propensity_u),
                           bias_group_propensity_u = mean_when_present(sample$estimate_group_propensity_u - design$tau),
                           empirical_sd_group_propensity_u = sd_when_replicated(sample$estimate_group_propensity_u),
                           coverage_diff_group_vs_original_u = mean_when_present(coverage_difference),
                           paired_mcse_group_vs_original_u = sd_when_replicated(coverage_difference) / sqrt(count))
    }
    as.data.frame(c(common, do.call(c, fields), gate_metrics))
  }
  all <- summarize_subset("all", rep(TRUE, total))
  both <- summarize_subset("tie", draws$tie)
  if (!independent) return(rbind(all, both))
  rbind(all, summarize_subset("mse_tie", mse_tie), summarize_subset("brier_tie", brier_tie), both)
}

refit_sensitivity <- function(design, n, reps, validation_sizes, mse_tolerances) {
  refit_validate_simulation(n, reps, validation_sizes)
  if (is.unsorted(validation_sizes, strictly = TRUE)) stop("Validation sizes must be strictly increasing.")
  if (!is.numeric(mse_tolerances) || length(mse_tolerances) == 0L ||
      any(!is.finite(mse_tolerances) | mse_tolerances < 0)) {
    stop("Provide at least one finite nonnegative MSE tolerance.")
  }
  p <- design$atoms$probability
  n_one <- n %/% 2
  fold_one <- stats::rmultinom(reps, n_one, p)
  fold_two <- stats::rmultinom(reps, n - n_one, p)
  holdout <- matrix(0L, nrow = length(p), ncol = reps)
  increments <- diff(c(0, validation_sizes))
  results <- vector("list", length(validation_sizes))
  for (index in seq_along(validation_sizes)) {
    # Independent increments make the validation draws nested within each repetition.
    holdout <- holdout + stats::rmultinom(reps, increments[index], p)
    draws <- refit_draws(design, fold_one, fold_two, holdout, validation_sizes[index])
    mse_gap <- abs(draws$mse_u - draws$mse_v)
    brier_gap <- abs(draws$brier_u - draws$brier_v)
    rows <- lapply(mse_tolerances, function(tolerance) {
      design$mse_tolerance <- tolerance
      draws$tie <- mse_gap <= tolerance & brier_gap <= design$brier_tolerance
      subset(refit_summarize(draws, design, n), subset == "tie")
    })
    results[[index]] <- do.call(rbind, rows)
  }
  do.call(rbind, results)
}
