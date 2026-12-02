# Two arm-specific linear regressions on a single continuous covariate.
continuous_refit_design <- function(overlap = c("good", "weak")) {
  overlap <- match.arg(overlap)
  shift <- if (overlap == "good") 0.20 else 0.42
  b <- 0.20
  c <- b * sqrt(1 - 4 * shift^2 / 3)
  list(overlap = overlap, shift = shift, b = b, c = c, tau = 1, nominal_coverage = 0.95,
       mse_tolerance = 0.005, mse = 1 + c^2 / 3, brier = 0.25, bias_u = 0, bias_v = 4 * b * shift / 3)
}

continuous_refit_sample <- function(n, design) {
  u <- stats::runif(n, -1, 1)
  v <- stats::runif(n, -1, 1)
  a <- stats::rbinom(n, size = 1L, prob = 0.5 + design$shift * u)
  y <- design$b * u + design$c * v + design$tau * a + sample(c(-1, 1), n, replace = TRUE)
  data.frame(u, v, a, y)
}

continuous_refit_fit <- function(sample, feature) {
  x <- sample[[feature]]
  fit_arm <- function(arm) {
    keep <- sample$a == arm
    y <- sample$y[keep]
    covariate <- x[keep]
    if (length(y) == 0L) return(c(intercept = mean(sample$y), slope = 0, fallback = 1))
    centered <- covariate - mean(covariate)
    spread <- sum(centered^2)
    if (spread == 0) return(c(intercept = mean(y), slope = 0, fallback = 1))
    slope <- sum(centered * (y - mean(y))) / spread
    c(intercept = mean(y) - slope * mean(covariate), slope = slope, fallback = 0)
  }
  beta <- vapply(0:1, fit_arm, numeric(3L))
  list(beta = beta[1:2, , drop = FALSE], q = (sum(sample$a) + 0.5) / (nrow(sample) + 1),
       fallback = any(beta[3L, ] != 0L))
}

continuous_refit_candidate <- function(first, second, validation, feature) {
  fits <- lapply(list(second, first), continuous_refit_fit, feature = feature)
  predict <- function(sample, fit) {
    x <- sample[[feature]]
    list(m0 = fit$beta[1L, 1L] + fit$beta[2L, 1L] * x,
         m1 = fit$beta[1L, 2L] + fit$beta[2L, 2L] * x)
  }
  score <- function(sample, fit) {
    outcome <- predict(sample, fit)
    aipw_score(sample$y, sample$a, rep(fit$q, nrow(sample)), outcome$m0, outcome$m1)
  }
  scores <- c(score(first, fits[[1L]]), score(second, fits[[2L]]))
  validation_mse <- vapply(fits, function(fit) {
    outcome <- predict(validation, fit)
    observed <- ifelse(validation$a == 1L, outcome$m1, outcome$m0)
    mean((validation$y - observed)^2)
  }, numeric(1L))
  list(estimate = mean(scores), se = stats::sd(scores) / sqrt(length(scores)),
       mse = stats::weighted.mean(validation_mse, c(nrow(first), nrow(second))),
       fallback = any(vapply(fits, `[[`, logical(1L), "fallback")))
}

# The least-squares estimating equations give this influence function for the
# pooled-propensity AIPW center when the two folds have equal size.
continuous_refit_sandwich_se <- function(observed, feature) {
  fit <- continuous_refit_fit(observed, feature)
  if (fit$fallback) return(NA_real_)
  x <- observed[[feature]]
  n <- nrow(observed)
  x_mean <- mean(x)
  influence <- fit$beta[1L, 2L] - fit$beta[1L, 1L] + (fit$beta[2L, 2L] - fit$beta[2L, 1L]) * x
  for (arm in 0:1) {
    in_arm <- observed$a == arm
    a_x <- x[in_arm]
    arm_n <- length(a_x)
    arm_mean <- mean(a_x)
    centered <- a_x - arm_mean
    # h' M_a^-1 E[h], with h = (1, x) and M_a the arm's unnormalized Gram matrix.
    leverage <- (1 + (x_mean - arm_mean) * centered / mean(centered^2)) * n / arm_n
    residual <- observed$y[in_arm] - fit$beta[1L, arm + 1L] - fit$beta[2L, arm + 1L] * a_x
    influence[in_arm] <- influence[in_arm] + (2 * arm - 1) * leverage * residual
  }
  sqrt(sum((influence - mean(influence))^2)) / n
}

continuous_normal_reference <- function(design, n) {
  ordinary_sd <- 2 * sqrt(design$mse)
  if_sd_u <- ordinary_sd / sqrt(1 - 4 * design$shift^2 / 3)
  z <- stats::qnorm((1 + design$nominal_coverage) / 2)
  coverage <- function(bias, sampling_sd, interval_sd) {
    shift <- sqrt(n) * abs(bias) / sampling_sd
    width <- z * interval_sd / sampling_sd
    stats::pnorm(width - shift) - stats::pnorm(-width - shift)
  }
  data.frame(score_sd = ordinary_sd, if_sd_u, if_sd_v = ordinary_sd,
             normal_score_u = coverage(design$bias_u, if_sd_u, ordinary_sd),
             normal_score_v = coverage(design$bias_v, ordinary_sd, ordinary_sd),
             normal_sandwich_u = coverage(design$bias_u, if_sd_u, if_sd_u),
             normal_sandwich_v = coverage(design$bias_v, ordinary_sd, ordinary_sd))
}

continuous_refit_draws <- function(design, n, validation_n, replicates, seed,
                                   sample_rows = continuous_refit_sample) {
  if (n %% 2L != 0L) stop("The continuous sandwich experiment requires equal estimation folds.")
  set.seed(seed)
  z <- stats::qnorm((1 + design$nominal_coverage) / 2)
  replicate(replicates, {
    first <- sample_rows(n %/% 2L, design)
    second <- sample_rows(n %/% 2L, design)
    validation <- sample_rows(validation_n, design)
    u <- continuous_refit_candidate(first, second, validation, "u")
    v <- continuous_refit_candidate(first, second, validation, "v")
    error_u <- abs(u$estimate - design$tau)
    error_v <- abs(v$estimate - design$tau)
    hit_u <- error_u <= z * u$se
    hit_v <- error_v <= z * v$se
    choose_v <- v$mse < u$mse
    observed <- rbind(first, second)
    sandwich_u <- continuous_refit_sandwich_se(observed, "u")
    sandwich_v <- continuous_refit_sandwich_se(observed, "v")
    c(hit_u = hit_u, hit_v = hit_v, hit_selected = if (choose_v) hit_v else hit_u,
      hit_sandwich_u = error_u <= z * sandwich_u, hit_sandwich_v = error_v <= z * sandwich_v,
      estimate_u = u$estimate, estimate_v = v$estimate,
      se_u = u$se, se_v = v$se, sandwich_u = sandwich_u, sandwich_v = sandwich_v,
      choose_v = choose_v, near_tie = abs(u$mse - v$mse) <= design$mse_tolerance,
      fallback_u = u$fallback, fallback_v = v$fallback)
  })
}

continuous_random_comparison <- function(hit_u, hit_v, choice_v) {
  n <- length(choice_v)
  if (n == 0L) return(data.frame(coverage_u = NA_real_, coverage_v = NA_real_,
                                 mse_selected_coverage = NA_real_, matched_random_coverage = NA_real_,
                                 mse_minus_matched_random = NA_real_, paired_mcse_vs_matched_random = NA_real_))
  p <- mean(choice_v)
  contrast <- hit_v - hit_u
  expected <- mean(hit_u) + p * mean(contrast)
  selected <- mean(ifelse(choice_v, hit_v, hit_u))
  # The difference is a sample covariance. Center both factors to account for
  # estimation of the choice frequency and candidate coverages on the same draws.
  paired <- (choice_v - p) * (contrast - mean(contrast))
  data.frame(coverage_u = mean(hit_u), coverage_v = mean(hit_v), mse_selected_coverage = selected,
             matched_random_coverage = expected, mse_minus_matched_random = selected - expected,
             paired_mcse_vs_matched_random = stats::sd(paired) / sqrt(n))
}

continuous_refit_comparators <- function(draws) {
  modes <- list(score = c("hit_u", "hit_v"), sandwich = c("hit_sandwich_u", "hit_sandwich_v"))
  widths <- list(score = c("se_u", "se_v"), sandwich = c("sandwich_u", "sandwich_v"))
  scopes <- list(all = rep(TRUE, ncol(draws)), tie = as.logical(draws["near_tie", ]))
  rows <- lapply(names(modes), function(interval) {
    hits <- draws[modes[[interval]], , drop = FALSE]
    do.call(rbind, lapply(names(scopes), function(subset) {
      take <- which(scopes[[subset]])
      choose_v <- draws["choose_v", take]
      hit_u <- hits[1L, take]
      hit_v <- hits[2L, take]
      available_u <- !is.na(hit_u)
      available_v <- !is.na(hit_v)
      both <- available_u & available_v
      selected <- ifelse(choose_v, hit_v, hit_u)
      selected_available <- !is.na(selected)
      random <- continuous_random_comparison(hit_u[both], hit_v[both], choose_v[both])
      average <- function(x) if (length(x)) mean(x) else NA_real_
      ci_se <- widths[[interval]]
      selected_cover_count <- sum(selected[selected_available])
      data.frame(interval, subset, count = sum(both), unavailable = sum(!both),
                 tie_count = sum(draws["near_tie", ]), choose_v_count = sum(choose_v[both]),
                 empirical_sd_u = stats::sd(draws["estimate_u", take[available_u]]),
                 empirical_sd_v = stats::sd(draws["estimate_v", take[available_v]]),
                 mean_se_u = average(draws[ci_se[1L], take[available_u]]),
                 mean_se_v = average(draws[ci_se[2L], take[available_v]]),
                 coverage_u = average(hit_u[available_u]), coverage_v = average(hit_v[available_v]),
                 mse_selected_coverage = average(selected[selected_available]),
                 matched_random_coverage = random$matched_random_coverage,
                 mse_minus_matched_random = random$mse_minus_matched_random,
                 paired_mcse_vs_matched_random = random$paired_mcse_vs_matched_random,
                 reps_subset = length(take), available_count_u = sum(available_u), cover_count_u = sum(hit_u[available_u]),
                 available_count_v = sum(available_v), cover_count_v = sum(hit_v[available_v]),
                 mse_selected_choose_v_count = sum(choose_v), mse_selected_available_count = sum(selected_available),
                 mse_selected_cover_count = selected_cover_count,
                 mse_selected_availability_rate = average(selected_available),
                 mse_selected_operational_coverage = if (length(take)) selected_cover_count / length(take) else NA_real_,
                 matched_random_count = sum(both), coverage_u_both_available = random$coverage_u,
                 coverage_v_both_available = random$coverage_v,
                 mse_selected_coverage_both_available = random$mse_selected_coverage)
    }))
  })
  do.call(rbind, rows)
}

continuous_refit_scenario <- function(overlap, n, validation_n, replicates, seed) {
  design <- continuous_refit_design(overlap)
  draws <- continuous_refit_draws(design, n, validation_n, replicates, seed)
  total_ties <- sum(draws["near_tie", ])
  subsets <- list(all = rep(TRUE, replicates), tie = as.logical(draws["near_tie", ]))
  rows <- lapply(names(subsets), function(subset) {
    take <- subsets[[subset]]
    count <- sum(take)
    reference <- draws["hit_u", take]
    hits <- draws[c("hit_u", "hit_v", "hit_selected"), take, drop = FALSE]
    metrics <- lapply(seq_len(nrow(hits)), function(i) {
      hit <- hits[i, ]
      p <- if (count > 0L) mean(hit) else NA_real_
      wilson <- refit_wilson_interval(sum(hit), count)
      paired <- refit_interval_pair(hit, reference)
      data.frame(method = c("u", "v", "validation_mse")[i], cover_count = sum(hit), coverage = p,
                 coverage_mcse = sqrt(p * (1 - p) / count), wilson_lower = wilson[["lower"]],
                 wilson_upper = wilson[["upper"]], coverage_diff_vs_u = paired$coverage_diff,
                 paired_mcse_vs_u = paired$paired_mcse, discordant_vs_u = paired$discordant)
    })
    data.frame(overlap, n, validation_n, seed, replicates, subset, count, tie_count = total_ties,
               choose_v_count = sum(draws["choose_v", take]), fallback_u = sum(draws["fallback_u", take]),
               fallback_v = sum(draws["fallback_v", take]), shift = design$shift, b = design$b, c = design$c,
               truth = design$tau, nominal_coverage = design$nominal_coverage, mse_tolerance = design$mse_tolerance,
               population_mse = design$mse, population_brier = design$brier, bias_u = design$bias_u,
               bias_v = design$bias_v, do.call(rbind, metrics))
  })
  comparison <- data.frame(overlap, n, validation_n, replicates, seed,
                           continuous_refit_comparators(draws), continuous_normal_reference(design, n))
  comparison[comparison$subset == "tie", startsWith(names(comparison), "normal_")] <- NA_real_
  list(selection = do.call(rbind, rows), comparators = comparison)
}

run_continuous_refit <- function(validation) {
  scenarios <- expand.grid(overlap = c("good", "weak"), n = c(1000L, 4000L), stringsAsFactors = FALSE)
  tables <- Map(function(overlap, n, seed) {
    continuous_refit_scenario(overlap, n, validation_n = 2000L, replicates = 2000L, seed = seed)
  }, scenarios$overlap, scenarios$n, 20261209L + seq_len(nrow(scenarios)) - 1L)
  files <- c(selection = "refit_continuous_selection.csv", comparators = "refit_continuous_comparators.csv")
  for (field in names(files)) {
    utils::write.csv(do.call(rbind, lapply(tables, `[[`, field)), file.path(validation, files[[field]]), row.names = FALSE)
  }
}
