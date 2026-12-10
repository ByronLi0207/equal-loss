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

# Evaluate the weighted residual when the usual score has lost precision.
aipw_score_repair <- function(y, a, q, m0, m1) {
  # Use the smaller weight without rounding 1 - q when q is close to zero.
  baseline <- if (q <= .5) m1 else m0
  other <- if (q <= .5) m0 else m1
  weight <- if (q <= .5) q else 1 - q
  values <- c(y, baseline, other)
  # Leave headroom for Dekker splitting and summation in the largest inputs.
  scale <- if (max(abs(values)) > 2^995) 2^30 else 1
  scaled <- values / scale
  split <- function(value) {
    expanded <- (2^27 + 1) * value
    high <- expanded - (expanded - value)
    c(high, value - high)
  }
  weight_parts <- split(weight)
  product_parts <- function(value) {
    product <- value * weight
    parts <- split(value)
    remainder <- ((product - parts[1L] * weight_parts[1L]) - parts[2L] * weight_parts[1L]) -
      parts[1L] * weight_parts[2L]
    c(product, parts[2L] * weight_parts[2L] - remainder)
  }

  # Keep the rounding error from each addition as a separate summand.
  terms <- c(scaled[1L], -scaled[2L], product_parts(scaled[2L]), -product_parts(scaled[3L]))
  partials <- numeric()
  for (term in terms) {
    low_parts <- numeric()
    for (part in partials) {
      if (abs(part) > abs(term)) {
        swap <- term
        term <- part
        part <- swap
      }
      total <- term + part
      low <- part - (total - term)
      if (low != 0) low_parts <- c(low_parts, low)
      term <- total
    }
    partials <- c(low_parts, term)
  }
  residual <- sum(partials) * scale
  if (scale != 1) {
    # Restore any subnormal bits lost when the inputs were scaled down.
    remainder <- values - scaled * scale
    residual <- residual + (remainder[1L] - remainder[2L] + weight * (remainder[2L] - remainder[3L]))
  }
  if (a == 1) residual / q else -residual / (1 - q)
}

# The unnormalized augmented inverse probability weighting score.
aipw_score <- function(y, a, q, m0, m1) {
  if (is.logical(a) && is.null(dim(a))) a <- as.integer(a)
  finite_vectors(list(y, a, q, m0, m1))
  if (any(!a %in% 0:1)) stop("Treatment must be binary.", call. = FALSE)
  strict_propensity(q)
  # Every subtraction uses a fitted mean. Promote these to avoid integer overflow.
  m0 <- 1.0 * m0
  m1 <- 1.0 * m1
  contrast <- m1 - m0
  adjustment <- ifelse(a == 1, (y - m1) / q, (m0 - y) / (1 - q))
  score <- contrast + adjustment
  cancelled <- abs(score) < sqrt(.Machine$double.eps) * pmax(abs(contrast), abs(adjustment))
  repair <- which(!is.finite(score) | cancelled)
  score[repair] <- vapply(repair, function(i) aipw_score_repair(y[i], a[i], q[i], m0[i], m1[i]), numeric(1))
  if (any(!is.finite(score))) {
    stop(errorCondition("The AIPW score is outside the finite numeric range.",
                        row = which(!is.finite(score))[1L], class = "aipw_score_range_error"))
  }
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
  difference <- q - e
  arm_bias <- function(error, propensity) {
    active <- which(w > 0 & difference != 0 & error != 0)
    result <- numeric(length(w))
    result[active] <- w[active] * (difference[active] / propensity[active]) * error[active]
    # Recover a finite product if an intermediate ratio overflowed or a product underflowed.
    extreme <- active[!is.finite(result[active]) | result[active] == 0]
    result[extreme] <- sign(difference[extreme]) * sign(error[extreme]) * exp(
      log(w[extreme]) + log(abs(difference[extreme])) + log(abs(error[extreme])) - log(propensity[extreme])
    )
    result
  }
  bias <- arm_bias(d1, q) + arm_bias(d0, 1 - q)
  if (any(!is.finite(bias))) stop("The bias is outside the finite numeric range.", call. = FALSE)
  bias
}

# Maximize absolute bias on a shell of fixed factual excess squared-error risk.
factual_mse_bias_bound <- function(w, e, q, excess_mse) {
  finite_vectors(list(w, e, q))
  if (any(w < 0) || abs(sum(w) - 1) > 1e-12 || any(e <= 0 | e >= 1)) {
    stop("The risk bound requires probability weights and interior true propensities.", call. = FALSE)
  }
  strict_propensity(q)
  if (!is.numeric(excess_mse) || length(excess_mse) != 1L ||
      !is.finite(excess_mse) || excess_mse < 0) {
    stop("excess_mse must be a finite nonnegative scalar.", call. = FALSE)
  }
  d0 <- d1 <- numeric(length(w))
  if (excess_mse == 0) return(list(bias_bound = 0, d0 = d0, d1 = d1))
  active <- which(w > 0)
  w_root <- sqrt(w[active])
  e <- e[active]
  q <- q[active]
  root_mass0 <- w_root * sqrt(1 - e)
  root_mass1 <- w_root * sqrt(e)
  difference <- q - e
  if (all(difference == 0)) {
    # Any direction attains zero bias. Use the highest-mass cell to spend the budget.
    if (max(root_mass0) >= max(root_mass1)) {
      index <- which.max(root_mass0)
      d0[active[index]] <- sqrt(excess_mse) / root_mass0[index]
    } else {
      index <- which.max(root_mass1)
      d1[active[index]] <- sqrt(excess_mse) / root_mass1[index]
    }
    return(list(bias_bound = 0, d0 = d0, d1 = d1))
  }

  # The gradient itself can overflow even when the risk-scaled bound is finite.
  log_numerator <- log(w_root) + log(abs(difference))
  log_gradient <- c(log_numerator - log1p(-q) - log(sqrt(1 - e)),
                    log_numerator - log(q) - log(sqrt(e)))
  log_scale <- max(log_gradient)
  relative_gradient <- log_gradient - log_scale
  log_norm <- log(sum(exp(2 * relative_gradient))) / 2
  log_budget <- log(excess_mse) / 2
  log_direction <- relative_gradient - log_norm
  log_masses <- log(c(root_mass0, root_mass1))
  errors <- rep(sign(difference), 2L) * exp(log_budget + log_direction - log_masses)
  d0[active] <- head(errors, length(active))
  d1[active] <- tail(errors, length(active))
  bound <- exp(log_scale + log_budget + log_norm)
  if (!all(is.finite(c(bound, d0, d1)))) {
    stop("The attainable risk bound is outside the finite numeric range.", call. = FALSE)
  }
  list(bias_bound = bound, d0 = d0, d1 = d1)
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
  design <- design[design$w > 0, , drop = FALSE]
  effect <- with(design, m1 - 1.0 * m0)
  truth <- sum(design$w * effect)
  envelope <- with(design, sum(aipw_stratum_bias(w, e, q, sign(q - e) * abs(d0), sign(q - e) * abs(d1))))

  # Combine the working errors before introducing the realized unit noise.
  blended_error <- with(design, q * d0 + (1 - q) * d1)
  control <- design$e < 1
  treated <- design$e > 0
  mean0 <- mean1 <- numeric(nrow(design))
  mean0[control] <- effect[control] - truth + blended_error[control] / (1 - design$q[control])
  mean1[treated] <- effect[treated] - truth - blended_error[treated] / design$q[treated]

  # Directly enumerate the joint support of X, A and independent Rademacher noise.
  support <- expand.grid(index = seq_len(nrow(design)), treatment = 0:1, noise = c(-1, 1))
  propensity <- design$e[support$index]
  arm_mass <- ifelse(support$treatment == 1L, propensity, 1 - propensity)
  possible <- arm_mass > 0
  support <- support[possible, , drop = FALSE]
  arm_mass <- arm_mass[possible]
  x <- design[support$index, , drop = FALSE]
  a <- support$treatment
  weight <- x$w * arm_mass / 2
  root_weight <- sqrt(x$w) * sqrt(arm_mass) / sqrt(2)
  residual <- support$noise - ifelse(a == 1, x$d1, x$d0)
  arm_mean <- ifelse(a == 1, mean1[support$index], mean0[support$index])
  noise_score <- ifelse(a == 1, support$noise / x$q, -support$noise / (1 - x$q))
  score_minus_truth <- arm_mean + noise_score
  score <- truth + score_minus_truth
  if (any(!is.finite(score))) stop("The AIPW score is outside the finite numeric range.", call. = FALSE)

  # Center the arm means before adding noise so a large common mean cannot erase it.
  anchor <- arm_mean[which.max(root_weight)]
  scaled_score <- root_weight * ((arm_mean - anchor) + noise_score)
  mean_from_anchor <- sum(root_weight * scaled_score)
  score_variance <- sum((scaled_score - root_weight * mean_from_anchor)^2)

  # An independent calculation from arm-conditional means and unit outcome variance.
  root_mass0 <- with(design, sqrt(w) * sqrt(1 - e))
  root_mass1 <- with(design, sqrt(w) * sqrt(e))
  scaled_mean0 <- scaled_mean1 <- numeric(nrow(design))
  scaled_mean0[control] <- root_mass0[control] * (mean0[control] - anchor)
  scaled_mean1[treated] <- root_mass1[treated] * (mean1[treated] - anchor)
  conditional_mean_from_anchor <- sum(root_mass0 * scaled_mean0 + root_mass1 * scaled_mean1)
  # Multiplying by the square root of the arm mass before squaring preserves rare-arm moments.
  conditional_variance <- sum((root_mass0 / (1 - design$q))^2 + (root_mass1 / design$q)^2 +
                                (scaled_mean0 - root_mass0 * conditional_mean_from_anchor)^2 +
                                (scaled_mean1 - root_mass1 * conditional_mean_from_anchor)^2)
  mse <- sum((root_weight * residual)^2)
  brier <- sum(weight * (a - x$q)^2)
  conditional_mse <- with(design, sum(w + (root_mass0 * d0)^2 + (root_mass1 * d1)^2))
  conditional_brier <- with(design, sum(w * (e * (1 - e) + (q - e)^2)))
  # The stored absolute outcome may round away noise that is still known in this design.
  y <- ifelse(a == 1, x$m1, x$m0) + support$noise
  atoms <- data.frame(stratum = x$stratum, treatment = a, noise = support$noise,
                      weight = weight, score = score, y = y, score_minus_truth = score_minus_truth)
  list(truth = truth, bias = sum(bias), score_mean = truth + (anchor + mean_from_anchor),
       score_sd = sqrt(score_variance), variance = score_variance,
       conditional_mean = truth + (anchor + conditional_mean_from_anchor), conditional_variance = conditional_variance,
       mse = mse, brier = brier, conditional_mse = conditional_mse,
       conditional_brier = conditional_brier, envelope = envelope,
       stratum_bias = bias, atoms = atoms)
}
