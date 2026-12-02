# A propensity screen uses the same independent holdout as the outcome loss.
choose_after_brier_screen <- function(mse, brier, tolerance) {
  eligible <- which(brier - min(brier) <= tolerance)
  eligible[[which.min(mse[eligible])]]
}

selection_policy_summary <- function(draws, interval, tau, reference) {
  candidates <- names(draws[[1L]]$fits)
  policies <- names(draws[[1L]]$choices)
  repetitions <- length(draws)
  if (!(reference %in% policies)) stop("The paired reference must name one of the selection policies.")
  field <- function(name) {
    vapply(draws, function(draw) vapply(draw$fits, `[[`, numeric(1L), name), numeric(length(candidates)))
  }
  score_estimates <- field("estimate")
  score_se <- field(interval)
  choices <- vapply(draws, function(draw) draw$choices, integer(length(policies)))
  available <- is.finite(score_se) & score_se >= 0 & is.finite(score_estimates)
  hit <- abs(score_estimates - tau) <= stats::qnorm(0.975) * score_se
  hit[!available] <- NA
  selected <- function(values, policy) values[cbind(choices[match(policy, policies), ], seq_len(repetitions))]
  refer <- selected(hit, reference)
  selection_counts <- function(policy) {
    counts <- tabulate(choices[match(policy, policies), ], nbins = length(candidates))
    setNames(as.list(counts), paste0("selected_", candidates))
  }
  measure_candidate <- function(name, values) {
    as.list(setNames(values, paste0(name, "_", candidates)))
  }
  overall <- c(measure_candidate("mean_mse", rowMeans(field("mse"))),
               measure_candidate("available", rowSums(available)),
               measure_candidate("hit", rowSums(hit, na.rm = TRUE)),
               measure_candidate("fallback", rowSums(field("fallback"))))
  if ("brier" %in% names(draws[[1L]]$fits[[1L]])) {
    overall <- c(overall, measure_candidate("mean_brier", rowMeans(field("brier"))))
  }
  rows <- lapply(policies, function(policy) {
    hit_policy <- selected(hit, policy)
    valid <- !is.na(hit_policy)
    hits <- sum(hit_policy, na.rm = TRUE)
    joint <- valid & !is.na(refer)
    count <- sum(valid)
    pair <- refit_interval_pair(hit_policy[joint], refer[joint])
    rate <- if (count > 0L) hits / count else NA_real_
    data.frame(interval = if (interval == "se") "score" else interval, policy, reference, repetitions,
               available_count = count,
               unavailable_count = repetitions - count, cover_count = hits, coverage = rate,
               mcse = sqrt(rate * (1 - rate) / count), operational_coverage = hits / repetitions,
               paired_count = sum(joint), coverage_diff_vs_reference = pair$coverage_diff,
               paired_mcse_vs_reference = pair$paired_mcse,
               mean_estimate = mean(selected(score_estimates, policy)),
               as.data.frame(selection_counts(policy)), as.data.frame(overall))
  })
  do.call(rbind, rows)
}

run_expanded_spline_selection <- function(validation) {
  n <- 2000L
  validation_n <- 2000L
  repetitions <- 1200L
  seed <- 20270102L
  tau <- 1
  set.seed(seed)
  # Replay the higher-signal R5 design, with the same folds and validation draws.
  draws <- replicate(repetitions, {
    sample <- nonlinear_refit_sample(n + validation_n, 0.35, 0.30, tau)
    u <- nonlinear_refit_basis(sample$u)
    v <- nonlinear_refit_basis(sample$v)
    designs <- list(u = u, v = v, uv = cbind(u, v[, -1L, drop = FALSE]))
    fits <- lapply(designs, nonlinear_refit_candidate, sample$y, sample$a, n)
    losses <- vapply(fits, `[[`, numeric(1L), "mse")
    list(fits = fits, choices = c(single_feature_mse = which.min(unname(losses[1:2])),
                                  expanded_mse = which.min(unname(losses)), prespecified_uv = 3L))
  }, simplify = FALSE)
  table <- rbind(selection_policy_summary(draws, "se", tau, "single_feature_mse"),
                 selection_policy_summary(draws, "sandwich", tau, "single_feature_mse"))
  utils::write.csv(data.frame(n, validation_n, seed, tau, table),
                   file.path(validation, "refit_nonlinear_expanded.csv"), row.names = FALSE, na = "")
}

screen_sample <- function(n, v_assignment) {
  u <- stats::runif(n, -1, 1)
  v <- stats::runif(n, -1, 1)
  w <- stats::runif(n, -1, 1)
  e <- stats::plogis(1.4 * u + 0.50 * sin(pi * u) + v_assignment * (1.1 * v - 0.40 * sin(pi * v)))
  a <- stats::rbinom(n, 1L, e)
  y <- 0.38 * sin(pi * u) + 0.40 * (v + 0.30 * cos(pi * v)) + 0.80 * cos(pi * w) +
    a * (1 + 0.30 * u - 0.20 * v) + sample(c(-1, 1), n, replace = TRUE)
  list(u = u, v = v, w = w, a = a, y = y)
}

screen_candidate <- function(h, x, a, y, n) {
  one <- seq_len(n / 2L)
  two <- one + n / 2L
  holdout <- seq.int(n + 1L, length(a))
  score_fold <- function(train, assess) {
    arm_fit <- nonlinear_arm_fit(h[train, , drop = FALSE], y[train], a[train])
    ps_fit <- suppressWarnings(stats::glm.fit(x[train, , drop = FALSE], a[train], family = stats::binomial()))
    ps_fallback <- !ps_fit$converged || ps_fit$rank < ncol(x) || any(!is.finite(ps_fit$coefficients))
    q <- function(rows) {
      if (ps_fallback) return(rep(arm_fit$q, length(rows)))
      prediction <- stats::plogis(drop(x[rows, , drop = FALSE] %*% ps_fit$coefficients))
      pmin(pmax(prediction, 0.01), 0.99)
    }
    pred <- h[assess, , drop = FALSE] %*% arm_fit$coef
    validation <- h[holdout, , drop = FALSE] %*% arm_fit$coef
    factual <- validation[cbind(seq_along(holdout), a[holdout] + 1L)]
    list(score = aipw_score(y[assess], a[assess], q(assess), pred[, 1L], pred[, 2L]),
         mse = mean((y[holdout] - factual)^2), brier = mean((a[holdout] - q(holdout))^2),
         fallback = as.numeric(ps_fallback || arm_fit$fallback))
  }
  first <- score_fold(two, one)
  second <- score_fold(one, two)
  score <- c(first$score, second$score)
  list(estimate = mean(score), se = stats::sd(score) / sqrt(n), mse = (first$mse + second$mse) / 2,
       brier = (first$brier + second$brier) / 2, fallback = max(first$fallback, second$fallback))
}

brier_screen_scenario <- function(v_assignment, n, validation_n, repetitions, seed) {
  refit_validate_simulation(n, repetitions, validation_n)
  if (n %% 2L != 0L) stop("The Brier screen benchmark uses equal estimation folds.")
  tolerance <- 0.005
  tau <- 1
  set.seed(seed)
  draws <- replicate(repetitions, {
    sample <- screen_sample(n + validation_n, v_assignment)
    features <- list(uv = c("u", "v"), uw = c("u", "w"), vw = c("v", "w"))
    fits <- lapply(features, function(vars) {
      left <- sample[[vars[1L]]]
      right <- sample[[vars[2L]]]
      h <- cbind(nonlinear_refit_basis(left), nonlinear_refit_basis(right)[, -1L, drop = FALSE])
      x <- cbind(1, left, sin(pi * left), right, sin(pi * right))
      screen_candidate(h, x, sample$a, sample$y, n)
    })
    mse <- vapply(fits, `[[`, numeric(1L), "mse")
    brier <- vapply(fits, `[[`, numeric(1L), "brier")
    list(fits = fits, choices = c(unrestricted_mse = which.min(unname(mse)), minimum_brier = which.min(unname(brier)),
                                  screened_mse = choose_after_brier_screen(mse, brier, tolerance),
                                  prespecified_uv = 1L))
  }, simplify = FALSE)
  data.frame(n, validation_n, seed, tau, v_assignment, brier_tolerance = tolerance,
             selection_policy_summary(draws, "se", tau, "unrestricted_mse"))
}

run_brier_screen <- function(validation) {
  scenarios <- lapply(c(1, 0.25), brier_screen_scenario,
                      n = 1600L, validation_n = 1600L, repetitions = 1000L, seed = 20270107L)
  utils::write.csv(do.call(rbind, scenarios), file.path(validation, "refit_brier_screen.csv"),
                   row.names = FALSE, na = "")
}
