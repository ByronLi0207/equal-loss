# Empirical covariates with known synthetic assignment and potential outcomes.
semisynthetic_refit_design <- function(fixture = "data/statcan_cma_2019.csv") {
  lines <- readLines(fixture, encoding = "UTF-8")
  if (length(lines)) lines[1L] <- sub("^\ufeff", "", lines[1L])
  rates <- utils::read.csv(text = lines, encoding = "UTF-8")
  missing <- setdiff(c("year", "dguid", "employment_rate", "participation_rate"), names(rates))
  if (length(missing)) stop("The CMA fixture is missing required columns: ", paste(missing, collapse = ", "), ".")
  valid_rate <- function(x) is.numeric(x) && all(is.finite(x) & x >= 0 & x <= 100)
  if (nrow(rates) != 33L || anyNA(rates$year) || !all(rates$year == 2019L) ||
      length(rates$dguid) != 33L || anyDuplicated(rates$dguid) ||
      !all(grepl("^2011S0503[0-9]{3}$", rates$dguid)) ||
      !valid_rate(rates$employment_rate) || !valid_rate(rates$participation_rate)) {
    stop("Use the fixture of 33 whole CMAs with complete 2019 employment and participation rates.")
  }
  u_center <- mean(rates$employment_rate)
  v_center <- mean(rates$participation_rate)
  u_scale <- max(abs(rates$employment_rate - u_center))
  v_scale <- max(abs(rates$participation_rate - v_center))
  if (u_scale == 0 || v_scale == 0) stop("Both rates must vary across CMAs.")
  u <- (rates$employment_rate - u_center) / u_scale
  v <- (rates$participation_rate - v_center) / v_scale
  # Both treatment strata have positive mass at every CMA, so rank of the
  # standardized support detects an affine relation in either arm's projection.
  if (qr(cbind(1, u, v), tol = sqrt(.Machine$double.eps))$rank < 3L) {
    stop("Employment and participation rates must not have an affine relationship.")
  }
  shift <- 0.42
  e <- 0.5 + shift * u
  arm_mass <- cbind(1 - e, e) / nrow(rates)
  project <- function(response, predictor) {
    vapply(seq_len(ncol(arm_mass)), function(arm) {
      weight <- arm_mass[, arm]
      response_mean <- stats::weighted.mean(response, weight)
      predictor_centered <- predictor - stats::weighted.mean(predictor, weight)
      slope <- sum(weight * predictor_centered * (response - response_mean)) /
        sum(weight * predictor_centered^2)
      response_mean + slope * predictor_centered
    }, numeric(nrow(rates)))
  }
  predict_u <- project(u, v)
  predict_v <- project(v, u)
  omitted_u_risk <- sum(arm_mass * (u - predict_u)^2)
  omitted_v_risk <- sum(arm_mass * (v - predict_v)^2)
  if (min(omitted_u_risk, omitted_v_risk) <= 0) stop("Both rates need residual variation after projection.")
  b <- 0.20
  c <- b * sqrt(omitted_u_risk / omitted_v_risk)
  # Each arm's weighted residual has mean zero. The pooled-q score's
  # limiting bias is the difference in fitted arm contrasts averaged over CMAs.
  bias_u <- c * mean(predict_v[, 2L] - predict_v[, 1L])
  bias_v <- b * mean(predict_u[, 2L] - predict_u[, 1L])
  list(support = data.frame(u, v, e), shift = shift, b = b, c = c, tau = 1,
       nominal_coverage = 0.95, mse_tolerance = 0.005, mse_u = 1 + c^2 * omitted_v_risk,
       mse_v = 1 + b^2 * omitted_u_risk, brier = mean(e) * (1 - mean(e)),
       bias_u = bias_u, bias_v = bias_v,
       u_center = u_center, v_center = v_center, u_scale = u_scale, v_scale = v_scale,
       covariate_correlation = stats::cor(u, v))
}

semisynthetic_refit_sample <- function(n, design) {
  x <- design$support[sample.int(nrow(design$support), n, replace = TRUE), ]
  a <- stats::rbinom(n, size = 1L, prob = x$e)
  y <- design$b * x$u + design$c * x$v + design$tau * a + sample(c(-1, 1), n, replace = TRUE)
  data.frame(u = x$u, v = x$v, a, y)
}

run_semisynthetic_refit <- function(validation, fixture = "data/statcan_cma_2019.csv") {
  design <- semisynthetic_refit_design(fixture)
  n <- 4000L
  validation_n <- 2000L
  replicates <- 2000L
  seed <- 20261230L
  draws <- continuous_refit_draws(design, n, validation_n, replicates, seed, semisynthetic_refit_sample)
  comparison <- continuous_refit_comparators(draws)
  configuration <- with(design, data.frame(
    table = "14-10-0096-01", year = 2019L, cmas = nrow(support), n, validation_n, replicates, seed,
    employment_center = u_center, employment_scale = u_scale,
    participation_center = v_center, participation_scale = v_scale,
    shift, true_propensity_min = min(support$e), true_propensity_max = max(support$e),
    b, c, truth = tau, nominal_coverage, mse_tolerance,
    population_mse_u = mse_u, population_mse_v = mse_v, population_brier = brier, bias_u, bias_v
  ))
  table <- cbind(configuration, comparison, tie_rate = comparison$tie_count / replicates,
                 covariate_correlation = design$covariate_correlation)
  utils::write.csv(table, file.path(validation, "refit_semisynthetic_selection.csv"), row.names = FALSE, na = "")
  invisible(table)
}
