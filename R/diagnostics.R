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
  tau <- design$m1 - 1.0 * design$m0
  magnitude <- abs(design$d0)
  if (max(abs(tau - tau[1L])) > 1e-12 ||
      max(abs(magnitude - abs(design$d1))) > 1e-12) {
    stop("shared-sign limit requires constant treatment effects and equal arm error magnitudes")
  }
  contribution <- with(design, magnitude * (w * ((q - e) / q + (q - e) / (1 - q))))
  aligned_sign <- ifelse(contribution < 0, -1, 1)
  root_mass0 <- with(design, sqrt(w) * sqrt(1 - e))
  root_mass1 <- with(design, sqrt(w) * sqrt(e))
  noise0 <- root_mass0 / (1 - design$q)
  noise1 <- root_mass1 / design$q
  mean0 <- noise0 * magnitude * aligned_sign
  mean1 <- -noise1 * magnitude * aligned_sign
  within <- sum(noise0^2 + noise1^2)
  second_moment <- within + sum(mean0^2 + mean1^2)
  max_abs_bias <- sum(abs(contribution))
  # The centered formula also avoids cancellation when nearly all variation is in the bias.
  variance_at_limit <- within + sum((mean0 - root_mass0 * max_abs_bias)^2 +
                                     (mean1 - root_mass1 * max_abs_bias)^2)
  if (!is.finite(variance_at_limit) || variance_at_limit <= 0) {
    stop("score variance must be positive and finite")
  }
  list(max_abs_bias = max_abs_bias, second_moment = second_moment,
       variance_at_limit = variance_at_limit,
       max_standardized_bias = (max_abs_bias / sqrt(variance_at_limit)) * sqrt(n),
       aligned_sign = aligned_sign)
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
  level <- rep_len(level, max(sizes))
  critical <- stats::qnorm((1 - level) / 2, lower.tail = FALSE)
  shift <- (abs(bias) / score_sd) * sqrt(n)
  coverage <- stats::pnorm(critical - shift) - stats::pnorm(-critical - shift)
  # For very narrow intervals the density ratio gives the probability up to
  # second order in the interval width, avoiding both CDF subtractions.
  narrow <- level < sqrt(.Machine$double.eps)
  coverage[narrow] <- (level * exp(-(shift / sqrt(2))^2))[narrow]
  coverage[shift == 0] <- level[shift == 0]
  coverage
}
