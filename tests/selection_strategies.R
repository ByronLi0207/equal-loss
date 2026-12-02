source("analysis/nonlinear_refit.R")
source("analysis/refit_bootstrap.R")
source("analysis/selection_strategies.R")

stopifnot(choose_after_brier_screen(c(1.08, 1.00, 1.03), c(0.18, 0.20, 0.19), 0.005) == 1L,
          choose_after_brier_screen(c(1.08, 1.00, 1.03), c(0.18, 0.20, 0.181), 0.005) == 3L)

set.seed(791L)
sample <- screen_sample(240L, 1)
h <- cbind(nonlinear_refit_basis(sample$u), nonlinear_refit_basis(sample$v)[, -1L, drop = FALSE])
x <- with(sample, cbind(1, u, sin(pi * u), v, sin(pi * v)))
fit <- screen_candidate(h, x, sample$a, sample$y, 160L)
y <- sample$y
validation <- seq.int(161L, 240L)
y[validation] <- y[validation] + 20
changed <- screen_candidate(h, x, sample$a, y, 160L)
stopifnot(identical(fit$estimate, changed$estimate), identical(fit$se, changed$se),
          identical(fit$brier, changed$brier), fit$mse < changed$mse)

example <- brier_screen_scenario(1, n = 120L, validation_n = 100L, repetitions = 4L, seed = 321L)
stopifnot(identical(example$policy, c("unrestricted_mse", "minimum_brier", "screened_mse", "prespecified_uv")),
          all(example$paired_count == example$repetitions),
          isTRUE(all.equal(example$coverage_diff_vs_reference, example$coverage - example$coverage[1L])),
          all(example$selected_uv + example$selected_uw + example$selected_vw == example$repetitions),
          all(example$cover_count <= example$available_count),
          all(example$available_count + example$unavailable_count == example$repetitions),
          example$selected_uv[example$policy == "prespecified_uv"] == 4L)

candidate <- list(estimate = 1, se = 0.12, mse = 1.1, fallback = FALSE)
unavailable <- candidate
unavailable$se <- Inf
trial <- list(fits = list(u = candidate, v = unavailable), choices = c(choice_u = 1L, choice_v = 2L))
missing <- selection_policy_summary(list(trial, trial), "se", 1, "choice_u")
stopifnot(identical(missing$available_count, c(2L, 0L)), identical(missing$cover_count, c(2L, 0L)),
          identical(missing$paired_count, c(2L, 0L)), is.na(missing$coverage[2L]))
