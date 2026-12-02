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

continuous_refit_scenario <- function(overlap, n, validation_n, replicates, seed) {
  design <- continuous_refit_design(overlap)
  set.seed(seed)
  z <- stats::qnorm((1 + design$nominal_coverage) / 2)
  draws <- replicate(replicates, {
    n_first <- n %/% 2L
    first <- continuous_refit_sample(n_first, design)
    second <- continuous_refit_sample(n - n_first, design)
    validation <- continuous_refit_sample(validation_n, design)
    u <- continuous_refit_candidate(first, second, validation, "u")
    v <- continuous_refit_candidate(first, second, validation, "v")
    hit_u <- abs(u$estimate - design$tau) <= z * u$se
    hit_v <- abs(v$estimate - design$tau) <= z * v$se
    choose_v <- v$mse < u$mse
    c(hit_u = hit_u, hit_v = hit_v, hit_selected = if (choose_v) hit_v else hit_u,
      choose_v = choose_v, near_tie = abs(u$mse - v$mse) <= design$mse_tolerance,
      fallback_u = u$fallback, fallback_v = v$fallback)
  })
  total_ties <- sum(draws["near_tie", ])
  subsets <- list(all = rep(TRUE, replicates), tie = draws["near_tie", ])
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
  do.call(rbind, rows)
}

run_continuous_refit <- function(validation) {
  scenarios <- expand.grid(overlap = c("good", "weak"), n = c(1000L, 4000L), stringsAsFactors = FALSE)
  tables <- Map(function(overlap, n, seed) {
    continuous_refit_scenario(overlap, n, validation_n = 2000L, replicates = 2000L, seed = seed)
  }, scenarios$overlap, scenarios$n, 20261209L + seq_len(nrow(scenarios)) - 1L)
  utils::write.csv(do.call(rbind, tables), file.path(validation, "refit_continuous_selection.csv"), row.names = FALSE)
}
