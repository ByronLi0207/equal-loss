# The shared-sign subfamily keeps both arm errors equal in each stratum.
shared_sign_limit <- function(design, n) {
  required <- c("w", "e", "q", "m0", "m1", "d0", "d1")
  if (!is.data.frame(design) || !all(required %in% names(design)) ||
      !nrow(design) || !all(vapply(design[required], is.numeric, logical(1))) ||
      !all(is.finite(unlist(design[required], use.names = FALSE)))) {
    stop("design must contain finite numeric w, e, q, m0, m1, d0 and d1 columns")
  }
  if (!is.numeric(n) || length(n) != 1L || !is.finite(n) || n < 2 || n != floor(n)) {
    stop("n must be an integer of at least two")
  }
  if (any(design$w < 0) || abs(sum(design$w) - 1) > 1e-12 ||
      any(design$e <= 0 | design$e >= 1 | design$q <= 0 | design$q >= 1)) {
    stop("design requires probability weights and interior true and working propensities")
  }
  tau <- design$m1 - design$m0
  magnitude <- abs(design$d0)
  if (max(abs(tau - tau[1L])) > 1e-12 ||
      max(abs(magnitude - abs(design$d1))) > 1e-12) {
    stop("shared-sign limit requires constant treatment effects and equal arm error magnitudes")
  }
  contribution <- with(design, w * (q - e) * magnitude * (1 / q + 1 / (1 - q)))
  second_moment <- with(design, sum(w * (1 + magnitude^2) * (e / q^2 + (1 - e) / (1 - q)^2)))
  max_abs_bias <- sum(abs(contribution))
  variance_at_limit <- second_moment - max_abs_bias^2
  if (!is.finite(variance_at_limit) || variance_at_limit <= 0) {
    stop("score variance must be positive and finite")
  }
  list(max_abs_bias = max_abs_bias, second_moment = second_moment,
       variance_at_limit = variance_at_limit,
       max_standardized_bias = sqrt(n) * max_abs_bias / sqrt(variance_at_limit),
       aligned_sign = ifelse(contribution < 0, -1, 1))
}

coverage_reference <- function(bias, score_sd, n, level = .95) {
  inputs <- list(bias, score_sd, n, level)
  if (!all(vapply(inputs, function(x) is.numeric(x) && length(x) > 0L && all(is.finite(x)), logical(1)))) {
    stop("bias, score_sd, n and level must be finite nonempty numeric inputs")
  }
  sizes <- lengths(inputs)
  if (any(!sizes %in% c(1L, max(sizes)))) stop("inputs must have common length or be scalars")
  if (any(score_sd <= 0) || any(n < 2 | n != floor(n)) || any(level <= 0 | level >= 1)) {
    stop("score_sd must be positive, n an integer of at least two, and level between zero and one")
  }
  critical <- stats::qnorm((1 + level) / 2)
  shift <- abs(bias) * sqrt(n) / score_sd
  stats::pnorm(critical - shift) - stats::pnorm(-critical - shift)
}
