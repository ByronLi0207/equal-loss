# Reproducible fixed-nuisance coverage experiment using exact finite support.

fixed_replicates <- function(n, counts, moment, z) {
  replications <- ncol(counts)
  score <- moment$atoms$score
  estimate <- drop(crossprod(score, counts)) / n
  second_moment <- drop(crossprod(score^2, counts)) / n
  standard_error <- sqrt(pmax(second_moment - estimate^2, 0) / (n - 1))
  covered <- abs(estimate - moment$truth) <= z * standard_error
  centered <- abs(estimate - moment$truth - moment$bias) <= z * standard_error
  coverage <- mean(covered)
  standardized_bias <- moment$bias * sqrt(n) / moment$score_sd
  shift <- abs(standardized_bias)

  list(covered = covered, summary = data.frame(
    truth = moment$truth, cover_count = sum(covered), coverage = coverage,
    coverage_mcse = sqrt(coverage * (1 - coverage) / replications),
    bias = moment$bias, mc_bias = mean(estimate - moment$truth), score_sd = moment$score_sd,
    empirical_sd = stats::sd(estimate), mean_se = mean(standard_error),
    mean_width = 2 * z * mean(standard_error), standardized_bias = standardized_bias,
    normal_coverage = stats::pnorm(z - shift) - stats::pnorm(-z - shift),
    centered_coverage = mean(centered), centered_cover_count = sum(centered),
    mse = moment$mse, brier = moment$brier, envelope = moment$envelope
  ))
}

fixed_pair <- function(first, second) {
  difference <- as.numeric(first) - as.numeric(second)
  data.frame(coverage_diff = mean(difference),
             paired_mcse = stats::sd(difference) / sqrt(length(difference)),
             both_covered = sum(first & second), baseline_only = sum(first & !second),
             comparison_only = sum(!first & second), neither_covered = sum(!first & !second))
}

fixed_reference_checks <- function(moment, context, alignment) {
  observed <- c(moment$score_mean, moment$score_mean, moment$variance,
                moment$mse, moment$brier, sum(moment$atoms$weight))
  expected <- c(moment$truth + moment$bias, moment$conditional_mean, moment$conditional_variance,
                moment$conditional_mse, moment$conditional_brier, 1)
  data.frame(context, alignment = alignment,
             check = c("score_bias_identity", "score_mean_mixture", "score_variance_mixture",
                       "outcome_mse_mixture", "propensity_brier_mixture", "support_mass"),
             computed = observed, reference = expected)
}

cross_alignment_checks <- function(designs, moments, context) {
  cancelling <- designs[["cancelling"]]
  reinforcing <- designs[["reinforcing"]]
  # Check both double-robust corners by enumerating the whole score support.
  propensity_oracle <- reinforcing
  propensity_oracle$q <- propensity_oracle$e
  outcome_oracle <- reinforcing
  outcome_oracle$d0 <- outcome_oracle$d1 <- 0
  true_propensity <- fixed_moments(propensity_oracle)
  true_outcome <- fixed_moments(outcome_oracle)

  # Enumerate all arm-by-stratum signs and compare to the sharp analytic endpoints.
  signs <- as.matrix(expand.grid(rep(list(c(-1, 1)), 2 * nrow(cancelling))))
  common <- with(cancelling, w * (q - e))
  signs_to_bias <- with(cancelling, c(common * abs(d0) / (1 - q), common * abs(d1) / q))
  bounds <- range(signs %*% signs_to_bias)
  bias <- vapply(moments, `[[`, numeric(1), "bias")
  mse <- vapply(moments, `[[`, numeric(1), "mse")
  brier <- vapply(moments, `[[`, numeric(1), "brier")
  variance <- vapply(moments, `[[`, numeric(1), "variance")
  centered_second <- variance + bias^2
  bound <- moments[["reinforcing"]]$envelope
  data.frame(context, alignment = "all",
             check = c("propensity_oracle_mean", "outcome_oracle_mean", "sign_envelope_lower",
                       "sign_envelope_upper", "reinforcing_attains_envelope", "cancelling_bias_zero",
                       "equal_prediction_mse", "equal_propensity_brier", "true_center_second_moment"),
             computed = c(true_propensity$score_mean, true_outcome$score_mean, bounds[1L], bounds[2L],
                          bias[["reinforcing"]], bias[["cancelling"]], diff(range(mse)),
                          diff(range(brier)), diff(range(centered_second))),
             reference = c(true_propensity$truth, true_outcome$truth, -bound, bound, bound, 0, 0, 0, 0))
}

run_fixed_study <- function(out_dir, replicates = 6000L, seed = 20261202L,
                            sample_sizes = c(250L, 500L, 1000L, 2000L, 4000L, 8000L)) {
  is_integer <- function(x) is.numeric(x) && all(is.finite(x)) &&
    all(x >= 0 & x <= .Machine$integer.max & x == floor(x))
  if (!is.character(out_dir) || length(out_dir) != 1L || is.na(out_dir) || !nzchar(out_dir)) {
    stop("Output directory must be a non-empty path.", call. = FALSE)
  }
  if (!is_integer(replicates) || length(replicates) != 1L || replicates < 2L) {
    stop("At least two integer repetitions are required.", call. = FALSE)
  }
  if (!is_integer(seed) || length(seed) != 1L) stop("Seed must be a single nonnegative integer.", call. = FALSE)
  if (!is_integer(sample_sizes) || !length(sample_sizes) || any(sample_sizes < 250L) || anyDuplicated(sample_sizes)) {
    stop("Sample sizes must be distinct integers of at least 250.", call. = FALSE)
  }
  existing_kind <- RNGkind()
  existing_seed <- get0(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  on.exit({
    do.call(RNGkind, as.list(existing_kind))
    if (is.null(existing_seed)) rm(list = ".Random.seed", envir = .GlobalEnv)
    else assign(".Random.seed", existing_seed, envir = .GlobalEnv)
  })
  set.seed(seed, kind = "Mersenne-Twister", normal.kind = "Inversion", sample.kind = "Rejection")

  nominal <- .95
  z <- stats::qnorm((1 + nominal) / 2)
  alignments <- c("cancelling", "partial", "reinforcing")
  # Good overlap with fixed errors is first, preserving the pilot's random stream.
  grid <- expand.grid(n = sample_sizes, overlap = c("good", "weak"),
                      rate = c("fixed", "faster", "critical", "slower"), stringsAsFactors = FALSE)
  tables <- lapply(seq_len(nrow(grid)), function(i) {
    context <- grid[i, c("overlap", "rate", "n")]
    rownames(context) <- NULL
    n <- context$n
    designs <- setNames(lapply(alignments, function(alignment) {
      fixed_design(n, context$overlap, context$rate, alignment)
    }), alignments)
    moments <- lapply(designs, fixed_moments)
    counts <- stats::rmultinom(replicates, n, moments[["cancelling"]]$atoms$weight)
    estimates <- lapply(moments, function(moment) fixed_replicates(n, counts, moment, z))
    coverage <- lapply(alignments, function(alignment) {
      data.frame(seed = seed, replicates = replicates, context, alignment = alignment,
                 nominal_coverage = nominal, estimates[[alignment]]$summary)
    })
    pairs <- lapply(alignments[-1L], function(comparison) {
      pair <- fixed_pair(estimates[["cancelling"]]$covered, estimates[[comparison]]$covered)
      data.frame(context, baseline = "cancelling", comparison = comparison, replicates = replicates, pair)
    })
    strata <- lapply(alignments, function(alignment) {
      data.frame(context, alignment = alignment, designs[[alignment]], bias = moments[[alignment]]$stratum_bias)
    })
    checks <- lapply(alignments, function(alignment) {
      fixed_reference_checks(moments[[alignment]], context, alignment)
    })
    checks[[length(checks) + 1L]] <- cross_alignment_checks(designs, moments, context)
    lapply(list(coverage = coverage, pairs = pairs, strata = strata, checks = checks), function(rows) do.call(rbind, rows))
  })
  result <- lapply(names(tables[[1L]]), function(tab) {
    do.call(rbind, lapply(tables, `[[`, tab))
  })
  names(result) <- names(tables[[1L]])
  result$checks$absolute_error <- with(result$checks, abs(computed - reference))
  result$checks$tolerance <- 1e-11 * pmax(abs(result$checks$reference), 1)
  result$checks$passed <- with(result$checks, absolute_error <= tolerance)
  if (!all(result$checks$passed)) stop("An analytic fixed-design check failed.", call. = FALSE)

  result$config <- data.frame(
    parameter = c("seed", "replicates_per_row", "sample_sizes", "nominal_coverage", "strata",
                  "outcome_noise", "nuisance_anchor_n", "propensity_error_anchor", "outcome_error_anchor",
                  "exponents_per_nuisance", "arm_sign_patterns", "enumerated_arm_sign_configurations",
                  "overlaps", "random_stream_order"),
    value = c(seed, replicates, paste(sample_sizes, collapse = ","), nominal, 4,
              "Rademacher(-1,+1), independent", 250, .08, .35,
              "fixed=0,faster=3/8,critical=1/4,slower=1/8",
              "cancelling=++++,partial=+++-,reinforcing=++--", 2^8,
              "good=e(.12,.30,.70,.88),weak=e(.03,.12,.88,.97)",
              "sample size varies first, then overlap, then nuisance rate")
  )
  if (!dir.exists(out_dir)) dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
  if (!dir.exists(out_dir)) stop("Cannot create the output directory.", call. = FALSE)
  for (table in names(result)) {
    utils::write.csv(result[[table]], file.path(out_dir, paste0("fixed_", table, ".csv")), row.names = FALSE)
  }
  invisible(result)
}
