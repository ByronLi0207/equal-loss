source("analysis/independent.R", local = TRUE)
rows <- heterogeneous_sign_check()
stopifnot(nrow(rows) == 2L,
          isTRUE(all.equal(rows$truth, c(1, 1))),
          isTRUE(all.equal(rows$factual_mse, c(1.04, 1.04))),
          max(abs(rows$exact_bias)) < 1e-12,
          isTRUE(all.equal(rows$variance, c(4.76, 5.56))),
          isTRUE(all.equal(rows$reference_variance, rows$variance)),
          isTRUE(all.equal(rows$local_bias_covariance, c(-.2, .2))))
cat("Heterogeneous treatment effect and conditional score variance checks passed.\n")
