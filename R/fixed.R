# Finite-support AIPW calculations for the equal-loss experiments.

finite_vectors <- function(values) {
  lengths <- lengths(values)
  if (!all(lengths == lengths[[1L]])) stop("Inputs must have the same length.", call. = FALSE)
  if (!lengths[[1L]]) stop("Inputs must be non-empty.", call. = FALSE)
  valid <- vapply(values, function(x) is.numeric(x) && is.null(dim(x)) && all(is.finite(x)), logical(1))
  if (!all(valid)) stop("Inputs must be finite numeric vectors.", call. = FALSE)
}

strict_propensity <- function(q) {
  if (any(q <= 0 | q >= 1)) stop("Working propensities must be strictly between zero and one.", call. = FALSE)
}

# The unnormalized augmented inverse probability weighting score.
aipw_score <- function(y, a, q, m0, m1) {
  if (is.logical(a) && is.null(dim(a))) a <- as.integer(a)
  finite_vectors(list(y, a, q, m0, m1))
  if (any(!a %in% 0:1)) stop("Treatment must be binary.", call. = FALSE)
  strict_propensity(q)
  score <- m1 - m0 + ifelse(a == 1, (y - m1) / q, (m0 - y) / (1 - q))
  if (any(!is.finite(score))) stop("The AIPW score is outside the finite numeric range.", call. = FALSE)
  score
}

# The signed contribution of each stratum to the population ATE bias.
aipw_stratum_bias <- function(w, e, q, d0, d1) {
  finite_vectors(list(w, e, q, d0, d1))
  if (any(w < 0) || abs(sum(w) - 1) > 1e-12) {
    stop("Stratum masses must be nonnegative and sum to one.", call. = FALSE)
  }
  if (any(e < 0 | e > 1)) stop("True propensities must be between zero and one.", call. = FALSE)
  strict_propensity(q)
  bias <- w * (q - e) * (d1 / q + d0 / (1 - q))
  if (any(!is.finite(bias))) stop("The bias is outside the finite numeric range.", call. = FALSE)
  bias
}

fixed_design <- function(n = 4000L, overlap = c("good", "weak"),
                         rate = c("fixed", "faster", "critical", "slower"),
                         alignment = c("cancelling", "partial", "reinforcing")) {
  overlap <- match.arg(overlap)
  rate <- match.arg(rate)
  alignment <- match.arg(alignment)
  if (!is.numeric(n) || length(n) != 1L || !is.finite(n) || n != floor(n)) {
    stop("Sample size must be a finite integer.", call. = FALSE)
  }
  if (n < 250L) stop("Sample size must be at least 250.", call. = FALSE)

  e <- switch(overlap, good = c(.12, .30, .70, .88), weak = c(.03, .12, .88, .97))
  q_anchor <- switch(overlap, good = c(.20, .38, .62, .80), weak = c(.11, .20, .80, .89))
  exponent <- c(fixed = 0, faster = 3/8, critical = 1/4, slower = 1/8)[[rate]]
  scale <- (250 / n)^exponent
  q <- e + scale * (q_anchor - e)
  direction <- switch(alignment,
                      cancelling = c(1, 1, 1, 1),
                      partial = c(1, 1, 1, -1),
                      reinforcing = c(1, 1, -1, -1))
  d <- .35 * scale * direction
  data.frame(stratum = LETTERS[1:4], w = rep(.25, 4L), e = e, q = q,
             m0 = c(-1, 0, .7, 1.4), m1 = c(0, 1, 1.7, 2.4), d0 = d, d1 = d)
}

fixed_moments <- function(design) {
  required <- c("stratum", "w", "e", "q", "m0", "m1", "d0", "d1")
  if (!is.data.frame(design) || !all(required %in% names(design))) {
    stop("Design must be a data frame with the required columns.", call. = FALSE)
  }
  if (anyNA(design$stratum) || anyDuplicated(design$stratum)) {
    stop("Stratum labels must be present and unique.", call. = FALSE)
  }
  finite_vectors(as.list(design[setdiff(required, "stratum")]))
  bias <- with(design, aipw_stratum_bias(w, e, q, d0, d1))
  truth <- with(design, sum(w * (m1 - m0)))
  envelope <- with(design, sum(w * abs(q - e) * (abs(d1) / q + abs(d0) / (1 - q))))

  # Directly enumerate the joint support of X, A and independent Rademacher noise.
  support <- expand.grid(index = seq_len(nrow(design)), treatment = 0:1, noise = c(-1, 1))
  x <- design[support$index, ]
  a <- support$treatment
  y <- ifelse(a == 1, x$m1, x$m0) + support$noise
  g0 <- x$m0 + x$d0
  g1 <- x$m1 + x$d1
  weight <- x$w * ifelse(a == 1, x$e, 1 - x$e) / 2
  score <- aipw_score(y, a, x$q, g0, g1)
  score_mean <- sum(weight * score)
  score_variance <- sum(weight * (score - score_mean)^2)

  # An independent calculation from arm-conditional means and unit outcome variance.
  conditional_mean0 <- with(design, (m1 + d1) - (m0 + d0) + d0 / (1 - q))
  conditional_mean1 <- with(design, (m1 + d1) - (m0 + d0) - d1 / q)
  conditional_mean <- with(design, sum(w * ((1 - e) * conditional_mean0 + e * conditional_mean1)))
  conditional_variance <- with(design, sum(w * (
    (1 - e) * (1 / (1 - q)^2 + (conditional_mean0 - conditional_mean)^2) +
    e * (1 / q^2 + (conditional_mean1 - conditional_mean)^2)
  )))
  mse <- sum(weight * (y - ifelse(a == 1, g1, g0))^2)
  brier <- sum(weight * (a - x$q)^2)
  conditional_mse <- with(design, sum(w * (1 + (1 - e) * d0^2 + e * d1^2)))
  conditional_brier <- with(design, sum(w * (e * (1 - e) + (q - e)^2)))
  atoms <- data.frame(stratum = x$stratum, treatment = a, noise = support$noise,
                      weight = weight, score = score, y = y)
  list(truth = truth, bias = sum(bias), score_mean = score_mean,
       score_sd = sqrt(score_variance), variance = score_variance,
       conditional_mean = conditional_mean, conditional_variance = conditional_variance,
       mse = mse, brier = brier, conditional_mse = conditional_mse,
       conditional_brier = conditional_brier, envelope = envelope,
       stratum_bias = bias, atoms = atoms)
}
