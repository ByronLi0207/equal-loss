source("analysis/continuous_refit.R")

design <- continuous_refit_design("weak")
s <- design$shift
b <- design$b
control_residual <- function(u) b * (u + 2 * s / 3)
treated_residual <- function(u) b * (u - 2 * s / 3)
risk_v <- 1 + stats::integrate(function(u) {
  ((0.5 + s * u) * treated_residual(u)^2 + (0.5 - s * u) * control_residual(u)^2) / 2
}, -1, 1)$value
risk_u <- 1 + stats::integrate(function(v) (design$c * v)^2 / 2, -1, 1)$value
stopifnot(abs(risk_u - risk_v) < 1e-13, abs(design$mse - risk_v) < 1e-13)
mean_u_treated <- stats::integrate(function(u) u * (0.5 + s * u), -1, 1)$value
stopifnot(abs(2 * b * mean_u_treated - design$bias_v) < 1e-13)

set.seed(321L)
first <- continuous_refit_sample(61L, design)
second <- continuous_refit_sample(46L, design)
validation <- continuous_refit_sample(53L, design)
manual_fold <- function(training, assessment, name) {
  training$x <- training[[name]]
  assessment$x <- assessment[[name]]
  m0 <- stats::predict(stats::lm(y ~ x, data = training, subset = a == 0L), newdata = assessment)
  m1 <- stats::predict(stats::lm(y ~ x, data = training, subset = a == 1L), newdata = assessment)
  q <- (sum(training$a) + 0.5) / (nrow(training) + 1)
  list(score = m1 - m0 + assessment$a * (assessment$y - m1) / q -
         (1 - assessment$a) * (assessment$y - m0) / (1 - q),
       mse = mean((assessment$y - ifelse(assessment$a == 1L, m1, m0))^2))
}
for (name in c("u", "v")) {
  scores <- c(manual_fold(second, first, name)$score, manual_fold(first, second, name)$score)
  val <- (nrow(first) * manual_fold(second, validation, name)$mse +
            nrow(second) * manual_fold(first, validation, name)$mse) / length(scores)
  actual <- continuous_refit_candidate(first, second, validation, name)
  stopifnot(abs(actual$estimate - mean(scores)) < 1e-13,
            abs(actual$se - stats::sd(scores) / sqrt(length(scores))) < 1e-13,
            abs(actual$mse - val) < 1e-13,
            !actual$fallback)
}

# Numerical differentiation of the full-sample arm regressions and covariate mean.
observed <- rbind(first, second)
x <- cbind(1, observed$u)
probability <- rep(1 / nrow(observed), nrow(observed))
g_functional <- function(p) {
  arm <- function(a) {
    use <- observed$a == a
    stats::lm.wfit(x[use, , drop = FALSE], observed$y[use], p[use])$coefficients
  }
  drop(crossprod(p, x) %*% (arm(1L) - arm(0L)))
}
step <- 1e-6
derivatives <- vapply(seq_len(nrow(observed)), function(i) {
  path <- as.numeric(seq_len(nrow(observed)) == i) - probability
  (g_functional(probability + step * path) - g_functional(probability - step * path)) / (2 * step)
}, numeric(1L))
expected <- sqrt(sum(probability * derivatives^2) / nrow(observed))
stopifnot(abs(continuous_refit_sandwich_se(observed, "u") - expected) < 1e-9)

# Integrate the population influence variance directly for the U-only fit.
second_moment <- function(a) {
  direction <- 2 * a - 1
  m <- matrix(c(1 / 2, direction * s / 3, direction * s / 3, 1 / 6), 2L)
  leverage <- solve(m, c(1, 0))
  stats::integrate(function(u) (0.5 + direction * s * u) * (leverage[1L] + leverage[2L] * u)^2 / 2,
                   -1, 1)$value
}
reference <- continuous_normal_reference(design, 4000L)
population_sd <- sqrt(risk_u * (second_moment(0L) + second_moment(1L)))
stopifnot(abs(reference$if_sd_u - population_sd) < 1e-12,
          abs(reference$normal_score_u - (2 * stats::pnorm(stats::qnorm(.975) * 2 * sqrt(risk_u) / population_sd) - 1)) < 1e-12,
          abs(reference$normal_sandwich_u - 0.95) < 1e-12)

choice <- c(TRUE, TRUE, FALSE, FALSE)
u_hits <- c(FALSE, TRUE, TRUE, TRUE)
v_hits <- c(TRUE, TRUE, FALSE, FALSE)
comparison <- continuous_random_comparison(u_hits, v_hits, choice)
independent_cover <- mean(vapply(utils::combn(seq_along(choice), sum(choice), simplify = FALSE), function(pick) {
  mean(ifelse(seq_along(choice) %in% pick, v_hits, u_hits))
}, numeric(1L)))
stopifnot(comparison$matched_random_coverage == independent_cover,
          comparison$mse_selected_coverage == 1,
          comparison$mse_minus_matched_random == 1 - independent_cover)
