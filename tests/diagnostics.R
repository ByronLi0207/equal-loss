if (!exists("shared_sign_limit", mode = "function")) source("R/diagnostics.R")

fixture <- data.frame(
  stratum = c("Low", "High"), w = c(.5, .5), e = c(.25, .75),
  q = c(.5, .5), m0 = c(0, 2), m1 = c(1, 3),
  d0 = c(.2, .2), d1 = c(.2, .2)
)
result <- shared_sign_limit(fixture, n = 100)
stopifnot(isTRUE(all.equal(result$max_abs_bias, .2)),
          isTRUE(all.equal(result$second_moment, 4.16)),
          isTRUE(all.equal(result$variance_at_limit, 4.12)),
          isTRUE(all.equal(result$max_standardized_bias, 2 / sqrt(4.12))),
          identical(result$aligned_sign, c(1, -1)))
integer_effect <- data.frame(w = 1, e = .4, q = .5, m0 = -2000000000L, m1 = 2000000000L, d0 = 1L, d1 = 1L)
integer_limit <- shared_sign_limit(integer_effect, n = 4000)
stopifnot(isTRUE(all.equal(integer_limit, shared_sign_limit(transform(integer_effect, m0 = 0, m1 = 0), n = 4000))),
          isTRUE(all.equal(integer_limit$max_abs_bias, .4)))
stopifnot(isTRUE(all.equal(coverage_reference(0, 2, 100), .95)),
          isTRUE(all.equal(coverage_reference(-.2, 2, 100), coverage_reference(.2, 2, 100))),
          coverage_reference(.2, 2, 100) < .95,
          coverage_reference(1, 2, 1e5) < 1e-8)
stopifnot(isTRUE(all.equal(coverage_reference(1e308, 1e308, 4), coverage_reference(1, 1, 4))),
          coverage_reference(1e308, 1, 4, 1 - .Machine$double.eps / 2) == 0)
stopifnot(identical(coverage_reference(0, 2, 100, 1e-20), 1e-20),
          isTRUE(all.equal(coverage_reference(c(0, .2), 2, 100, 1e-20) / 1e-20, c(1, exp(-.5)))),
          isTRUE(all.equal(coverage_reference(.2, 2, 100, c(.95, 1e-20)),
                           c(coverage_reference(.2, 2, 100), 1e-20 * exp(-.5)))))
rejects <- function(expr) inherits(try(force(expr), silent = TRUE), "try-error")
stopifnot(rejects(coverage_reference(0, 0, 100)),
          rejects(coverage_reference(Inf, 2, 100)),
          rejects(coverage_reference(0, 2, 0)),
          rejects(coverage_reference(0, 2, 100, 1)),
          rejects(coverage_reference(rep(0, 2), rep(2, 3), 100)))
invalid <- fixture
invalid$m1[2] <- 4
stopifnot(rejects(shared_sign_limit(invalid, 100)))
invalid <- fixture
invalid$q[1] <- 0
stopifnot(rejects(shared_sign_limit(invalid, 100)))
invalid <- fixture
invalid$d0[1] <- .3
stopifnot(rejects(shared_sign_limit(invalid, 100)))
null <- fixture
null$q <- null$e
stopifnot(shared_sign_limit(null, 100)$max_standardized_bias == 0)
rare <- fixture[1L, ]
rare$w <- 1
rare$e <- rare$q <- 1e-200
rare$d0 <- rare$d1 <- 0
rare_limit <- shared_sign_limit(rare, 4000)
stopifnot(isTRUE(all.equal(rare_limit$second_moment / 1e200, 1)),
          isTRUE(all.equal(rare_limit$variance_at_limit / 1e200, 1)),
          rare_limit$max_standardized_bias == 0)
cat("Sharp shared-sign limit and normal coverage reference checks passed.\n")
