# Compare exported summaries with scalar arithmetic over the joint support.
reference_from_cells <- function(cells) {
  masses <- scores <- outcome_error <- propensity_error <- numeric()
  for (i in seq_len(nrow(cells))) {
    cell <- cells[i, ]
    contrast <- (cell$m1 - cell$m0) + (cell$d1 - cell$d0)
    for (a in 0:1) {
      pa <- if (a == 1L) cell$e else 1 - cell$e
      error <- if (a == 1L) cell$d1 else cell$d0
      for (noise in c(-1, 1)) {
        residual <- noise - error
        adjustment <- if (a == 1L) residual / cell$q else -residual / (1 - cell$q)
        scores <- c(scores, contrast + adjustment)
        masses <- c(masses, cell$w * pa / 2)
        outcome_error <- c(outcome_error, residual^2)
        propensity_error <- c(propensity_error, (a - cell$q)^2)
      }
    }
  }
  truth <- with(cells, sum(w * (m1 - m0)))
  mean_score <- sum(masses * scores)
  c(bias = mean_score - truth, variance = sum(masses * (scores - mean_score)^2),
    mse = sum(masses * outcome_error), brier = sum(masses * propensity_error))
}

normal_ablation <- function(coverage, pairs) {
  merge_cols <- c("overlap", "rate", "n")
  metrics <- c("alignment", "bias", "score_sd", "coverage", "centered_coverage")
  base <- coverage[coverage$alignment == "cancelling", c(merge_cols, metrics)]
  names(base)[-seq_along(merge_cols)] <- paste0("base_", metrics)
  comparison <- coverage[coverage$alignment != "cancelling", c(merge_cols, metrics)]
  contrasts <- merge(base, comparison, by = merge_cols)
  contrasts <- merge(contrasts, pairs, by.x = c(merge_cols, "alignment"),
                     by.y = c(merge_cols, "comparison"))
  contrasts$normal_baseline <- with(contrasts, coverage_reference(base_bias, base_score_sd, n))
  contrasts$normal_bias_only <- with(contrasts, coverage_reference(bias, base_score_sd, n))
  contrasts$normal_both <- with(contrasts, coverage_reference(bias, score_sd, n))
  contrasts$normal_loss_from_bias <- with(contrasts, normal_baseline - normal_bias_only)
  contrasts$normal_loss_from_variance <- with(contrasts, normal_bias_only - normal_both)
  contrasts
}

# Equal-risk cancellation under heterogeneous treatment effects. Both arm errors
# share a sign in each stratum. Reversing both signs preserves zero overall bias
# and flips the covariance between local treatment effects and score bias.
heterogeneous_sign_check <- function() {
  design <- data.frame(stratum = c("A", "B"), w = c(.5, .5), e = c(.25, .75), q = c(.5, .5),
                       m0 = c(0, 0), m1 = c(0, 2), d0 = c(.2, .2), d1 = c(.2, .2))
  effects <- design$m1 - design$m0
  truth <- sum(design$w * effects)
  group_term <- sum(design$w * (effects - truth)^2)
  residual_term <- with(design, sum(w * (1 + d0^2) * (e / q^2 + (1 - e) / (1 - q)^2)))
  rows <- lapply(c(1, -1), function(sign) {
    flipped <- design
    flipped$d0 <- flipped$d1 <- design$d0 * sign
    moment <- fixed_moments(flipped)
    covariance <- sum((effects - truth) * moment$stratum_bias)
    reference <- residual_term + group_term + 2 * covariance - moment$bias^2
    stopifnot(abs(reference - moment$variance) < 1e-12)
    data.frame(shared_sign = sign, truth = truth, factual_mse = moment$mse, exact_bias = moment$bias,
               local_bias_covariance = covariance, variance = moment$variance, reference_variance = reference)
  })
  do.call(rbind, rows)
}

run_independent_checks <- function(validation) {
  read <- function(name) utils::read.csv(file.path(validation, paste0(name, ".csv")))
  save <- function(table, name) utils::write.csv(table, file.path(validation, paste0(name, ".csv")), row.names = FALSE)
  coverage <- read("fixed_coverage")
  strata <- read("fixed_strata")
  pairs <- read("fixed_pairs")
  tolerance <- 1e-11
  errors <- lapply(seq_len(nrow(coverage)), function(i) {
    row <- coverage[i, ]
    cells <- strata[strata$overlap == row$overlap & strata$rate == row$rate &
                     strata$n == row$n & strata$alignment == row$alignment, ]
    reference <- reference_from_cells(cells)
    values <- with(row, c(bias, score_sd^2, mse, brier))
    direct <- abs(unname(reference) - values)
    normal <- abs(coverage_reference(row$bias, row$score_sd, row$n, row$nominal_coverage) - row$normal_coverage)
    data.frame(row[c("overlap", "rate", "n", "alignment")],
               bias_error = direct[1L], variance_error = direct[2L],
               mse_error = direct[3L], brier_error = direct[4L], normal_error = normal)
  })
  errors <- do.call(rbind, errors)
  stopifnot(max(unlist(errors[c("bias_error", "variance_error", "mse_error", "brier_error", "normal_error")])) < tolerance)
  save(errors, "score_reference")

  paired_reference <- with(pairs, {
    discordant <- baseline_only + comparison_only
    mean <- (baseline_only - comparison_only) / replicates
    se <- sqrt(pmax(0, discordant - replicates * mean^2) / (replicates * (replicates - 1)))
    stopifnot(all(discordant + both_covered + neither_covered == replicates),
              all(abs(mean - coverage_diff) < tolerance), all(abs(se - paired_mcse) < tolerance))
    data.frame(overlap, rate, n, comparison, difference_error = abs(mean - coverage_diff),
               mcse_error = abs(se - paired_mcse))
  })
  save(paired_reference, "paired_reference")

  base_cells <- strata[strata$alignment == "cancelling", ]
  by_design <- split(base_cells, interaction(base_cells$overlap, base_cells$rate, base_cells$n, drop = TRUE))
  envelopes <- lapply(by_design, function(cells) {
    limit <- shared_sign_limit(cells, cells$n[1L])
    signs <- as.matrix(expand.grid(rep(list(c(-1, 1)), nrow(cells))))
    references <- t(apply(signs, 1L, function(sign_row) {
      candidate <- cells
      candidate$d0 <- candidate$d1 <- abs(cells$d0) * sign_row
      reference <- reference_from_cells(candidate)
      c(bias = unname(reference['bias']), variance = unname(reference['variance']))
    }))
    measured_limit <- max(abs(references[, 'bias']) * sqrt(cells$n[1L] / references[, 'variance']))
    measured_second <- references[, 'variance'] + references[, 'bias']^2
    stopifnot(abs(measured_limit - limit$max_standardized_bias) < tolerance,
              max(abs(measured_second - limit$second_moment)) < tolerance)
    data.frame(cells[1L, c("overlap", "rate", "n")], enumerated_signs = nrow(signs),
               max_abs_bias = limit$max_abs_bias, second_moment = limit$second_moment,
               variance_at_limit = limit$variance_at_limit, standardized_limit = limit$max_standardized_bias,
               enumerated_standardized_limit = measured_limit)
  })
  save(do.call(rbind, envelopes), "shared_sign_bounds")
  save(normal_ablation(coverage, pairs), "normal_ablation")

  # A Wilson reference distinguishes zero observed coverages from zero probability.
  z <- stats::qnorm(.975)
  intervals <- within(coverage[c("overlap", "rate", "n", "alignment", "replicates", "cover_count", "coverage")], {
    center <- (coverage + z^2 / (2 * replicates)) / (1 + z^2 / replicates)
    half <- z * sqrt(coverage * (1 - coverage) / replicates + z^2 / (4 * replicates^2)) / (1 + z^2 / replicates)
    wilson_lower <- pmax(0, center - half)
    wilson_upper <- pmin(1, center + half)
    rm(center, half)
  })
  save(intervals, "mc_intervals")
  save(heterogeneous_sign_check(), "heterogeneous_signs")
  cat(sprintf("Independent checks passed for %d fixed rows, %d paired contrasts, and %d sign families.\n",
              nrow(errors), nrow(pairs), length(envelopes)))
}

write_reporting_example <- function(validation) {
  seed <- 20261204L
  n <- 4000L
  holdout <- 2000L
  design <- refit_design("weak")
  set.seed(seed)
  draws <- refit_replications(design, n, 200L, holdout)
  index <- which(draws$tie)[1L]
  if (is.na(index)) stop("The reporting example has no qualifying validation tie")
  sample <- draws[index, ]
  z <- stats::qnorm((1 + design$coverage_level) / 2)
  rows <- lapply(c("u", "v"), function(candidate) {
    value <- function(name) sample[[paste(name, candidate, sep = "_")]]
    value_u <- function(name) if (candidate == "u") value(name) else NA_real_
    estimate <- value("estimate")
    se <- value("se")
    estimate_feasible <- value_u("estimate")
    se_feasible <- value_u("se_feasible")
    estimate_group_propensity <- value_u("estimate_group_propensity")
    se_group_propensity <- value_u("se_group_propensity")
    data.frame(candidate, seed, replicate_index = index, overlap = design$overlap,
               n, validation_n = holdout, truth = design$tau,
               mse_tolerance = design$mse_tolerance, brier_tolerance = design$brier_tolerance,
               mse = value("mse"), brier = value("brier"), estimate, se,
               lower = estimate - z * se, upper = estimate + z * se,
               estimate_fold_one = value("estimate_fold_one"), estimate_fold_two = value("estimate_fold_two"),
               q_min_fold_one = value("q_min_fold_one"), q_max_fold_one = value("q_max_fold_one"),
               q_min_fold_two = value("q_min_fold_two"), q_max_fold_two = value("q_max_fold_two"),
               coverage = value("coverage"),
               true_propensity_min = min(design$cells$e), true_propensity_max = max(design$cells$e),
               q_min_fold_one_group_propensity = value_u("q_min_fold_one_group_propensity"),
               q_max_fold_one_group_propensity = value_u("q_max_fold_one_group_propensity"),
               q_min_fold_two_group_propensity = value_u("q_min_fold_two_group_propensity"),
               q_max_fold_two_group_propensity = value_u("q_max_fold_two_group_propensity"),
               estimate_feasible, se_feasible,
               lower_feasible = estimate_feasible - z * se_feasible,
               upper_feasible = estimate_feasible + z * se_feasible,
               estimate_group_propensity, se_group_propensity,
               lower_group_propensity = estimate_group_propensity - z * se_group_propensity,
               upper_group_propensity = estimate_group_propensity + z * se_group_propensity)
  })
  utils::write.csv(do.call(rbind, rows), file.path(validation, "reporting_example.csv"), row.names = FALSE, na = "")
}
