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
