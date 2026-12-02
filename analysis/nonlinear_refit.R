# Nonlinear response and assignment on independent uniform covariates.
nonlinear_refit_basis <- function(x) {
  cbind(1, splines::ns(x, knots = c(-0.5, 0, 0.5), Boundary.knots = c(-1, 1)))
}

nonlinear_treatment <- function(u) stats::plogis(2.6 * u + 0.55 * sin(pi * u))
nonlinear_confounder <- function(u) u + 0.45 * sin(2 * pi * u)
nonlinear_prognostic <- function(v) cos(pi * v)

nonlinear_refit_sample <- function(n, b, c, tau) {
  u <- stats::runif(n, -1, 1)
  v <- stats::runif(n, -1, 1)
  a <- stats::rbinom(n, 1L, nonlinear_treatment(u))
  y <- b * nonlinear_confounder(u) + c * nonlinear_prognostic(v) + tau * a + sample(c(-1, 1), n, replace = TRUE)
  list(u = u, v = v, a = a, y = y)
}

nonlinear_population <- function(b, c, grid_n = 8192L) {
  x <- -1 + (2 * seq_len(grid_n) - 1) / grid_n
  h <- nonlinear_refit_basis(x)
  f <- b * nonlinear_confounder(x)
  g <- c * nonlinear_prognostic(x)
  e <- nonlinear_treatment(x)
  mass <- cbind(1 - e, e) / grid_n
  u_fit <- vapply(1:2, function(arm) {
    drop(h %*% stats::lm.wfit(h, f, mass[, arm])$coefficients)
  }, numeric(grid_n))
  arm_f <- colSums(mass * f) / colSums(mass)
  v_fit <- drop(h %*% stats::lm.fit(h, g)$coefficients)
  risk_u <- 1 + mean((g - mean(g))^2) + sum(mass * (f - u_fit)^2)
  risk_v <- 1 + mean((g - v_fit)^2) + sum(mass * sweep(matrix(f, grid_n, 2L), 2L, arm_f)^2)
  data.frame(population_mse_u = risk_u, population_mse_v = risk_v,
             population_brier = mean(e) * (1 - mean(e)),
             population_bias_u = mean(u_fit[, 2L] - u_fit[, 1L]), population_bias_v = unname(diff(arm_f)),
             propensity_min = nonlinear_treatment(-1), propensity_max = nonlinear_treatment(1))
}

nonlinear_arm_fit <- function(h, y, a) {
  fallback <- FALSE
  coefficients <- vapply(0:1, function(arm) {
    in_arm <- a == arm
    if (!any(in_arm)) {
      fallback <<- TRUE
      return(c(mean(y), rep(0, ncol(h) - 1L)))
    }
    fit <- stats::lm.fit(h[in_arm, , drop = FALSE], y[in_arm])
    fallback <<- fallback || fit$rank < ncol(h)
    fit$coefficients[is.na(fit$coefficients)] <- 0
    unname(fit$coefficients)
  }, numeric(ncol(h)))
  list(coef = coefficients, q = (sum(a) + 0.5) / (length(a) + 1), fallback = fallback)
}

nonlinear_sandwich_se <- function(h, y, a) {
  fit <- nonlinear_arm_fit(h, y, a)
  if (fit$fallback) return(NA_real_)
  n <- length(y)
  prediction <- h %*% fit$coef
  influence <- prediction[, 2L] - prediction[, 1L]
  for (arm in 0:1) {
    in_arm <- a == arm
    h_arm <- h[in_arm, , drop = FALSE]
    arm_qr <- qr(h_arm)
    if (arm_qr$rank < ncol(h_arm)) return(NA_real_)
    pivot <- arm_qr$pivot
    r <- qr.R(arm_qr)
    direction <- backsolve(r, forwardsolve(t(r), n * colMeans(h)[pivot]))
    leverage <- drop(h_arm[, pivot, drop = FALSE] %*% direction)
    residual <- y[in_arm] - prediction[in_arm, arm + 1L]
    influence[in_arm] <- influence[in_arm] + (2 * arm - 1) * leverage * residual
  }
  sqrt(sum((influence - mean(influence))^2)) / n
}

nonlinear_refit_candidate <- function(h, y, a, n) {
  halves <- split(seq_len(n), rep(1:2, each = n / 2L))
  held_out <- seq.int(n + 1L, length(y))
  assess <- function(train, test) {
    fit <- nonlinear_arm_fit(h[train, , drop = FALSE], y[train], a[train])
    pred <- h[test, , drop = FALSE] %*% fit$coef
    val <- h[held_out, , drop = FALSE] %*% fit$coef
    observed <- val[cbind(seq_along(held_out), a[held_out] + 1L)]
    list(scores = aipw_score(y[test], a[test], rep(fit$q, length(test)), pred[, 1L], pred[, 2L]),
         mse = mean((y[held_out] - observed)^2), fallback = fit$fallback)
  }
  one <- assess(halves[[2L]], halves[[1L]])
  two <- assess(halves[[1L]], halves[[2L]])
  scores <- c(one$scores, two$scores)
  estimation <- seq_len(n)
  list(estimate = mean(scores), se = stats::sd(scores) / sqrt(n), mse = (one$mse + two$mse) / 2,
       sandwich = nonlinear_sandwich_se(h[estimation, , drop = FALSE], y[estimation], a[estimation]),
       fallback = one$fallback || two$fallback)
}

nonlinear_refit_scenario <- function(c, n, validation_n, reps, seed) {
  refit_validate_simulation(n, reps, validation_n)
  if (n %% 2L != 0L) stop("The nonlinear benchmark uses equal estimation folds.")
  b <- 0.35
  tau <- 1
  nominal <- 0.95
  tolerance <- 0.005
  z <- stats::qnorm((1 + nominal) / 2)
  set.seed(seed)
  total <- n + validation_n
  draws <- replicate(reps, {
    sample <- nonlinear_refit_sample(total, b, c, tau)
    u_fit <- nonlinear_refit_candidate(nonlinear_refit_basis(sample$u), sample$y, sample$a, n)
    v_fit <- nonlinear_refit_candidate(nonlinear_refit_basis(sample$v), sample$y, sample$a, n)
    err_u <- abs(u_fit$estimate - tau)
    err_v <- abs(v_fit$estimate - tau)
    c(hit_u = err_u <= z * u_fit$se, hit_v = err_v <= z * v_fit$se,
      hit_sandwich_u = err_u <= z * u_fit$sandwich, hit_sandwich_v = err_v <= z * v_fit$sandwich,
      estimate_u = u_fit$estimate, estimate_v = v_fit$estimate, se_u = u_fit$se, se_v = v_fit$se,
      sandwich_u = u_fit$sandwich, sandwich_v = v_fit$sandwich,
      choose_v = v_fit$mse < u_fit$mse, near_tie = abs(u_fit$mse - v_fit$mse) <= tolerance,
      fallback_u = u_fit$fallback, fallback_v = v_fit$fallback)
  })
  comparisons <- continuous_refit_comparators(draws)
  data.frame(b, c, n, validation_n, reps, seed, truth = tau, nominal, tolerance,
             fallback_reps_u = sum(draws["fallback_u", ]), fallback_reps_v = sum(draws["fallback_v", ]),
             nonlinear_population(b, c), comparisons,
             selected_noncoverage = 1 - comparisons$mse_selected_coverage)
}

run_nonlinear_refit <- function(validation) {
  # Reuse latent draws across the two outcome signals. Neither signal is fitted to tie the risks.
  scenarios <- lapply(c(0.13, 0.30), nonlinear_refit_scenario,
                      n = 2000L, validation_n = 2000L, reps = 1200L, seed = 20270102L)
  utils::write.csv(do.call(rbind, scenarios), file.path(validation, "refit_nonlinear_selection.csv"),
                   row.names = FALSE, na = "")
  sparse <- nonlinear_refit_scenario(0.13, n = 16L, validation_n = 20L, reps = 100L, seed = 42L)
  utils::write.csv(sparse, file.path(validation, "refit_sparse_selection.csv"), row.names = FALSE, na = "")
}
