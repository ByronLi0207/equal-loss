source("analysis/continuous_refit.R")
source("analysis/semisynthetic_refit.R")

design <- semisynthetic_refit_design()
support <- design$support
stopifnot(nrow(support) == 33L, abs(mean(support$u)) < 1e-14, abs(mean(support$v)) < 1e-14,
          max(abs(support$u)) == 1, max(abs(support$v)) == 1)
stopifnot(max(abs(range(support$e) - c(0.08, 0.8684243792325055))) < 1e-12)

# Independently solve each weighted arm regression over the 33-point population.
population <- function(feature) {
  x <- cbind(1, support[[feature]])
  predictions <- sapply(0:1, function(a) {
    means <- design$b * support$u + design$c * support$v + a * design$tau
    probability <- if (a == 1L) support$e else 1 - support$e
    x %*% stats::lm.wfit(x, means, probability)$coefficients
  })
  mu0 <- design$b * support$u + design$c * support$v
  mu1 <- mu0 + design$tau
  mse <- 1 + mean((1 - support$e) * (mu0 - predictions[, 1L])^2 +
                    support$e * (mu1 - predictions[, 2L])^2)
  bias <- mean(predictions[, 2L] - predictions[, 1L] +
                 2 * (support$e * (mu1 - predictions[, 2L]) -
                        (1 - support$e) * (mu0 - predictions[, 1L]))) - design$tau
  c(mse, bias)
}
stopifnot(max(abs(population("u") - c(design$mse_u, design$bias_u))) < 1e-12,
          max(abs(population("v") - c(design$mse_v, design$bias_v))) < 1e-12,
          abs(design$mse_u - design$mse_v) < 1e-12, abs(design$mse_u - 1.000379191973442) < 1e-12,
          abs(design$bias_v - 0.004719945679200575) < 1e-12, design$brier == 0.25)

draws <- continuous_refit_draws(design, n = 200L, validation_n = 100L, replicates = 20L,
                               seed = 77L, sample_rows = semisynthetic_refit_sample)
comparison <- continuous_refit_comparators(draws)
stopifnot(nrow(comparison) == 4L, all(comparison$count[comparison$subset == "all"] == 20L),
          all(comparison$unavailable == 0L), identical(comparison$tie_count, rep(sum(draws["near_tie", ]), 4)))
