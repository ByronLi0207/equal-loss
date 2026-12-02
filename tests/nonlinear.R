source("analysis/nonlinear_refit.R")
low <- nonlinear_population(0.35, 0.13)
high <- nonlinear_population(0.35, 0.30)
stopifnot(low$population_mse_u < low$population_mse_v, high$population_mse_u > high$population_mse_v)
for (signal in c(0.13, 0.30)) {
  fine <- nonlinear_population(0.35, signal, 16384L)
  base <- nonlinear_population(0.35, signal)
  stopifnot(max(abs(unlist(fine - base))) < 1e-8)
}

# With known spline coefficients and both arms represented, fitting is exact.
x <- seq(-1, 1, length.out = 40L)
h <- nonlinear_refit_basis(x)
a <- rep(0:1, length.out = length(x))
coef <- c(0.2, -0.3, 0.8, -0.5, 0.6)
y <- drop(h %*% coef) + a
fit <- nonlinear_arm_fit(h, y, a)
stopifnot(!fit$fallback, abs(fit$q - 0.5) < 1e-13,
          max(abs(fit$coef[, 1L] - coef)) < 1e-11,
          max(abs(fit$coef[, 2L] - (coef + c(1, 0, 0, 0, 0)))) < 1e-11,
          nonlinear_sandwich_se(h, y, a) < 1e-12,
          is.na(nonlinear_sandwich_se(h, y, rep(0L, length(a)))))
