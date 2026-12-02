# Run from the project root in a clean R session.
source("R/fixed.R")

near <- function(x, y, tol = 1e-11) {
  stopifnot(isTRUE(all.equal(x, y, tolerance = tol, check.attributes = FALSE)))
}

error_mentions <- function(expr, expected) {
  error <- tryCatch({ force(expr); NULL }, error = identity)
  stopifnot(inherits(error, "error"), grepl(expected, conditionMessage(error), fixed = TRUE))
}

near(aipw_score(c(3, 0), c(1, 0), c(.5, .5), c(1, 1), c(2, 2)), c(3, 3))
near(aipw_score(2, TRUE, .8, 1, 3), .75)
near(aipw_score(0L, 1L, .5, -2000000000L, 2000000000L), 0)
near(aipw_score(-2000000000L, 1L, .5, 2000000000L, 2000000000L), -8e9)
near(aipw_score(c(-1, 1, -1, 1), c(0, 0, 1, 1), rep(.5, 4), rep(-1e16, 4), rep(1e16, 4)),
     c(2, -2, -2, 2))
near(aipw_score(1, 1, .5, -1e308, 1e308), 2)
near(aipw_score(6e307, 1, .5, -1e308, 1e308) / 1e308, 1.2)
near(aipw_score(1e300, 1, 1e-300, 0, 1e300) / 1e300, 1)
near(aipw_score(2^52 + 1, 1, .75, 0, 2^54), 4 / 3)
near(aipw_score((1 - .1) * 2^54, 1, .1, 0, 2^54), 5)
near(aipw_score(4503599627370494.5, 1, .5 + 2^-53, 0, 2^53 - 1) / 2^-52,
     -.5 / (.5 + 2^-53))
large_outcome <- 1e308 - 1e299
near(aipw_score(large_outcome, 1, 1e-9, -1e308, 1e308) / 1e308,
     2 + ((large_outcome - 1e308) / 1e-9) / 1e308)
near(aipw_score(-8.5e307, 1, .95, -8e307, 1.1e308) / 1e308, (-.85 - .05 * 1.1 + .95 * .8) / .95)
stopifnot(identical(aipw_score(2^-1073, 1, .5, -1e308, 1e308), 2^-1072))
error_mentions(aipw_score(c(3, 0), 1, .5, 1, 2), "same length")
error_mentions(aipw_score(3, 2, .5, 1, 2), "binary")
error_mentions(aipw_score(3, 1, 1, 1, 2), "strictly between")
error_mentions(aipw_score(Inf, 1, .5, 1, 2), "finite")
error_mentions(aipw_score(numeric(0), integer(0), numeric(0), numeric(0), numeric(0)), "non-empty")
near(aipw_stratum_bias(1, .25, .5, 1, -.5), .25)
near(aipw_stratum_bias(1, .5, .5, 2, -2), 0)
near(aipw_stratum_bias(1, 1e-200, 1e-200, 0, 1e200), 0)
error_mentions(aipw_stratum_bias(.8, .25, .5, 1, -.5), "sum to one")
error_mentions(aipw_stratum_bias(1, 1.01, .5, 1, -.5), "between zero and one")

cancelling <- fixed_design()
midway <- fixed_design(alignment = "partial")
reinforcing <- fixed_design(alignment = "reinforcing")
near(cancelling$e, c(.12, .30, .70, .88))
near(cancelling$q, c(.20, .38, .62, .80))
near(abs(cancelling$d0), abs(reinforcing$d0))
near(abs(cancelling$d1), abs(reinforcing$d1))
stopifnot(min(fixed_design(overlap = "weak")$e) < min(cancelling$e))
error_mentions(fixed_design(249), "at least 250")
error_mentions(fixed_design(250.5), "integer")
error_mentions(fixed_design(overlap = "unknown"), "arg")
for (rate in c("faster", "critical", "slower")) {
  expected <- c(faster = .75, critical = .5, slower = .25)[[rate]]
  small <- fixed_design(250, rate = rate)
  large <- fixed_design(1000, rate = rate)
  product <- function(design) max(abs(design$q - design$e)) * max(abs(design$d0))
  near(product(large) / product(small), 4^-expected)
}

m0 <- fixed_moments(cancelling)
m1 <- fixed_moments(midway)
m2 <- fixed_moments(reinforcing)
near(m0$truth, 1)
near(m0$bias, 0)
stopifnot(m1$bias > m0$bias, m1$bias < m2$bias, nrow(m2$atoms) == 16L)
near(m2$envelope, m2$bias)
near(m2$atoms$weight |> sum(), 1)
near(m0$mse, 1.1225)
near(m0$mse, m2$mse)
near(m0$brier, .1642)
near(m0$brier, m2$brier)
near(m0$variance - m2$variance, m2$bias^2)
near(m2$variance, m2$conditional_variance)
near(sum(m2$atoms$weight * m2$atoms$score) - m2$truth, m2$bias)

# A common level can round the absolute outcome without changing its known noise.
source("analysis/independent.R")
large_level <- data.frame(stratum = "A", w = 1, e = .25, q = .5,
                          m0 = 1e16, m1 = 1e16, d0 = 0, d1 = 0)
large_moments <- fixed_moments(large_level)
near(large_moments$atoms$score, c(2, -2, -2, 2))
near(c(large_moments$variance, large_moments$mse), c(4, 1))
near(c(large_moments$conditional_variance, large_moments$conditional_mse), c(4, 1))
near(reference_from_cells(large_level)[c("variance", "mse")], c(4, 1))

# Opposite arm errors cancel here even though the attainable envelope is positive.
opposite_arms <- transform(large_level, e = .4, d0 = 1, d1 = -1)
opposite_moments <- fixed_moments(opposite_arms)
near(c(opposite_moments$score_mean, opposite_moments$bias, opposite_moments$envelope), c(0, 0, .4))
near(c(opposite_moments$variance, opposite_moments$mse), c(4, 2))
near(c(opposite_moments$conditional_variance, opposite_moments$conditional_mse), c(4, 2))
near(reference_from_cells(opposite_arms)[c("bias", "variance", "mse")], c(0, 4, 2))
same_arms <- fixed_moments(transform(opposite_arms, d1 = 1))
near(same_arms$bias, opposite_moments$envelope)
near(same_arms$score_mean, opposite_moments$envelope)
near(same_arms$mse, opposite_moments$mse)

opposing_means <- fixed_moments(transform(large_level, e = .5, m0 = 0, m1 = 0, d0 = -1e16, d1 = 1e16))
near(opposing_means$atoms$score, c(2, -2, -2, 2))
near(c(opposing_means$variance, opposing_means$conditional_variance, opposing_means$bias), c(4, 4, 0))

rare <- data.frame(stratum = "A", w = 1, e = 1e-200, q = 1e-200,
                   m0 = 0, m1 = 1, d0 = 0, d1 = 0)
rare_moments <- fixed_moments(rare)
near(rare_moments$variance / 1e200, 1)
near(rare_moments$conditional_variance / 1e200, 1)
near(rare_moments$score_sd / 1e100, 1)

integer_levels <- transform(rare, e = .5, q = .5, m0 = -2000000000L, m1 = 2000000000L, d0 = 0L, d1 = 0L)
integer_moments <- fixed_moments(integer_levels)
near(c(integer_moments$truth, integer_moments$variance), c(4e9, 4))
integer_errors <- fixed_moments(transform(integer_levels, m0 = 0L, m1 = 0L, d0 = -2000000000L, d1 = 2000000000L))
near(c(integer_errors$truth, integer_errors$variance), c(0, 4))

# Impossible arms do not enter the moments, even if their hypothetical scores would overflow.
control_only <- transform(rare, e = 0, q = 1e-310)
control_moments <- fixed_moments(control_only)
near(c(control_moments$variance, control_moments$conditional_variance, control_moments$mse), c(1, 1, 1))
stopifnot(nrow(control_moments$atoms) == 2L, all(control_moments$atoms$treatment == 0L))
treated_only <- transform(control_only, e = 1, q = 1 - .Machine$double.eps, d0 = 1e295)
treated_moments <- fixed_moments(treated_only)
near(c(treated_moments$variance, treated_moments$conditional_variance, treated_moments$mse), c(1, 1, 1))
near(treated_moments$score_mean / 1e295, -1)
stopifnot(nrow(treated_moments$atoms) == 2L, all(treated_moments$atoms$treatment == 1L))

# Distinguish an impossible stratum from a positive probability that underflows when multiplied.
zero_stratum <- transform(control_only, stratum = "B", w = 0, e = .5, m0 = -1e308, m1 = 1e308)
near(fixed_moments(rbind(control_only, zero_stratum))$variance, control_moments$variance)
tiny_stratum <- transform(rare, stratum = "B", w = 1e-150, e = 1e-180)
tiny_mass <- fixed_moments(rbind(control_only, tiny_stratum))
near(c(tiny_mass$variance, tiny_mass$conditional_variance) / 1e70, c(1, 1))
stopifnot(nrow(tiny_mass$atoms) == 6L)

propensity_oracle <- reinforcing
propensity_oracle$q <- propensity_oracle$e
near(fixed_moments(propensity_oracle)$bias, 0)
outcome_oracle <- reinforcing
outcome_oracle$d0 <- outcome_oracle$d1 <- 0
near(fixed_moments(outcome_oracle)$bias, 0)
bad_masses <- cancelling
bad_masses$w <- rep(.5, nrow(bad_masses))
error_mentions(fixed_moments(bad_masses), "sum to one")
error_mentions(fixed_moments(cancelling[-3]), "required columns")

# All arm-specific sign choices yield attainable extrema; the analytic sum
# uses only the pointwise magnitudes and the strata and treatment masses.
independent_signs <- expand.grid(rep(list(c(-1, 1)), 2L * nrow(cancelling)))
biases <- apply(independent_signs, 1L, function(signs) {
  design <- cancelling
  design$d0 <- design$d0 * signs[1:4]
  design$d1 <- design$d1 * signs[5:8]
  fitted <- fixed_moments(design)
  sum(fitted$atoms$weight * fitted$atoms$score) - fitted$truth
})
near(range(biases), c(-m2$envelope, m2$envelope))

# An overall factual loss budget allows its error to move across cells.
budget <- factual_mse_bias_bound(1, .25, .5, .04)
near(budget$bias_bound, sqrt(.04 * .25^2 * (1 / (.25 * .5^2) + 1 / (.75 * .5^2))))
near(.75 * budget$d0^2 + .25 * budget$d1^2, .04)
near(aipw_stratum_bias(1, .25, .5, budget$d0, budget$d1), budget$bias_bound)
near(factual_mse_bias_bound(1, .5, .5, .04)$bias_bound, 0)
near(factual_mse_bias_bound(1, .25, .5, 0)$d1, 0)
extreme <- factual_mse_bias_bound(1, .5, 1e-310, 1e-100)
near(extreme$bias_bound / 1e260, sqrt(.5))
near(extreme$d1 / 1e-50, -sqrt(2))
near((.5 * extreme$d0^2 + .5 * extreme$d1^2) / 1e-100, 1)
near(aipw_stratum_bias(1, .5, 1e-310, extreme$d0, extreme$d1) / extreme$bias_bound, 1)
rare_extreme <- factual_mse_bias_bound(c(1, 1e-250), c(.5, .5), c(.5, 1e-310), 1e-100)
near(rare_extreme$bias_bound / 1e135, sqrt(.5))
near(rare_extreme$d1[2] / 1e75, -sqrt(2))
near(factual_mse_bias_bound(1, .5, 1e-310, 0)$bias_bound, 0)
error_mentions(factual_mse_bias_bound(1, .25, .5, -1), "nonnegative")
error_mentions(factual_mse_bias_bound(1, 0, .5, .04), "interior")

if (file.exists("analysis/fixed_study.R")) {
  source("R/diagnostics.R")
  source("analysis/fixed_study.R")

  # Match expanded observations and keep the same intervals under large ATE shifts.
  set.seed(46L)
  z <- stats::qnorm(.975)
  count_panel <- stats::rmultinom(60L, 250L, m2$atoms$weight)
  reference <- fixed_replicates(250L, count_panel, m2, z)
  sample_se <- apply(count_panel, 2L, function(counts) stats::sd(rep(m2$atoms$score, counts)) / sqrt(250))
  near(reference$summary$mean_se, mean(sample_se))
  stopifnot(any(reference$covered), any(!reference$covered))
  for (location in c(1e8, 1e9)) {
    shifted_moment <- fixed_moments(transform(reinforcing, m1 = m1 + location))
    shifted <- fixed_replicates(250L, count_panel, shifted_moment, z)
    near(shifted$summary$mean_se, mean(sample_se))
    near(shifted_moment$variance, m2$variance)
    near(shifted_moment$conditional_variance, m2$conditional_variance)
    near(shifted$summary$empirical_sd, reference$summary$empirical_sd)
    near(shifted$summary$mc_bias, reference$summary$mc_bias)
    stopifnot(identical(shifted$covered, reference$covered), identical(shifted$centered, reference$centered))
  }

  out_dir <- tempfile("fixed-study-")
  study <- run_fixed_study(out_dir, replicates = 20L, seed = 45L, sample_sizes = c(250L, 500L))
  stopifnot(file.exists(file.path(out_dir, "fixed_coverage.csv")),
            nrow(study$coverage) == 2L * 4L * 2L * 3L,
            nrow(study$strata) == 4L * nrow(study$coverage),
            nrow(study$pairs) == 2L * 4L * 2L * 2L,
            all(study$coverage$coverage >= 0 & study$coverage$coverage <= 1),
            all(study$coverage$mean_width > 0),
            all(study$checks$passed))
  with(study$pairs, {
    near(both_covered + baseline_only + comparison_only + neither_covered, replicates)
    near(coverage_diff, (baseline_only - comparison_only) / replicates)
    contrast_variance <- (baseline_only + comparison_only - replicates * coverage_diff^2) / (replicates - 1)
    near(paired_mcse, sqrt(contrast_variance / replicates))
    near(centered_both_covered + centered_baseline_only + centered_comparison_only + centered_neither_covered, replicates)
    near(centered_coverage_diff, (centered_baseline_only - centered_comparison_only) / replicates)
    centered_variance <- (centered_baseline_only + centered_comparison_only -
                          replicates * centered_coverage_diff^2) / (replicates - 1)
    near(centered_paired_mcse, sqrt(centered_variance / replicates))
  })
  anchors <- subset(study$coverage, n == 250L)
  groups <- split(anchors, list(anchors$overlap, anchors$alignment))
  for (group in groups) {
    stopifnot(length(unique(group$cover_count)) == 1L,
              length(unique(group$centered_cover_count)) == 1L,
              length(unique(group$mean_se)) == 1L)
  }
  risk <- study$risk_bounds
  near(risk$excess_mse, risk$attained_excess_mse)
  near(risk$bias_bound, risk$attained_bias)
  stopifnot(nrow(study$critical_limit) == 6L, all(study$critical_limit$shift_error < .0001))
  near(study$arm_signs$bias[1L], study$arm_signs$bias[2L])
  near(study$arm_signs$excess_mse[1L], study$arm_signs$excess_mse[2L])
  stopifnot(abs(diff(study$arm_signs$score_sd)) > .001)
  unlink(out_dir, recursive = TRUE)
}
cat("Fixed-design numerical and input checks passed.\n")
