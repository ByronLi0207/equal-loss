# Two-fold refits with prespecified arm-specific outcome regressions.
refit_design <- function(overlap = c("good", "weak"),
                         mse_tolerance = 0.005, brier_tolerance = 0.005, v_scale = 1) {
  overlap <- match.arg(overlap)
  nonnegative_scalar <- function(x) is.numeric(x) && length(x) == 1L && is.finite(x) && x >= 0
  if (!nonnegative_scalar(mse_tolerance) || !nonnegative_scalar(brier_tolerance)) {
    stop("Validation loss tolerances must be finite nonnegative scalars.")
  }
  if (!nonnegative_scalar(v_scale)) stop("The V signal scale must be a finite nonnegative scalar.")
  s <- if (overlap == "good") 0.20 else 0.42
  b <- 0.10
  c <- v_scale * b * sqrt(1 - 4 * s^2)
  tau <- 1
  cells <- expand.grid(u = c(-1, 1), v = c(-1, 1))
  cells$mass <- 1 / nrow(cells)
  cells$e <- 0.5 + s * cells$u
  atoms <- expand.grid(cell = seq_len(nrow(cells)), a = 0:1, noise = c(-1, 1))
  atoms$u <- cells$u[atoms$cell]
  atoms$v <- cells$v[atoms$cell]
  atoms$y <- b * atoms$u + c * atoms$v + tau * atoms$a + atoms$noise
  e <- cells$e[atoms$cell]
  atoms$probability <- cells$mass[atoms$cell] * ifelse(atoms$a == 1, e, 1 - e) / 2
  list(overlap = overlap, cells = cells, atoms = atoms, s = s, b = b, c = c,
       tau = tau, coverage_level = 0.95, mse_tolerance = mse_tolerance,
       brier_tolerance = brier_tolerance, v_scale = v_scale)
}

refit_model_groups <- function(design, candidate) {
  cells <- design$cells
  if (candidate == "u") return(cells$u)
  if (candidate == "v") return(cells$v)
  seq_len(nrow(cells))
}

refit_fit <- function(counts, design, candidate = c("u", "v", "correct")) {
  candidate <- match.arg(candidate)
  atoms <- design$atoms
  if (!is.matrix(counts) || !is.numeric(counts) || nrow(counts) != nrow(atoms) ||
      ncol(counts) < 1 || any(!is.finite(counts)) || any(counts < 0 | counts != floor(counts)) ||
      any(colSums(counts) == 0)) {
    stop("Training counts must be a matrix of nonnegative atom counts with nonempty columns.")
  }
  cell_groups <- refit_model_groups(design, candidate)
  groups <- cell_groups[atoms$cell]
  arm <- atoms$a
  total <- colSums(counts)
  weighted_outcomes <- atoms$y * counts
  pooled <- colSums(weighted_outcomes) / total
  outcome_model <- function(treated) {
    fallback <- rep(FALSE, ncol(counts))
    in_arm <- arm == treated
    arm_total <- colSums(counts[in_arm, , drop = FALSE])
    pooled_arm <- colSums(weighted_outcomes[in_arm, , drop = FALSE]) / pmax(arm_total, 1)
    pooled_arm[arm_total == 0] <- pooled[arm_total == 0]
    fitted <- matrix(NA_real_, nrow(design$cells), ncol(counts))
    for (group in unique(cell_groups)) {
      in_group <- groups == group & in_arm
      group_total <- colSums(counts[in_group, , drop = FALSE])
      estimate <- colSums(weighted_outcomes[in_group, , drop = FALSE]) / pmax(group_total, 1)
      empty <- group_total == 0
      estimate[empty] <- pooled_arm[empty]
      fallback <- fallback | empty
      idx <- cell_groups == group
      fitted[idx, ] <- rep(estimate, each = sum(idx))
    }
    list(fitted = fitted, fallback = fallback)
  }
  prop_group <- if (candidate == "correct") cell_groups else rep(1, nrow(design$cells))
  q <- matrix(NA_real_, nrow(design$cells), ncol(counts))
  for (group in unique(prop_group)) {
    idx <- prop_group == group
    in_group <- idx[atoms$cell]
    group_total <- colSums(counts[in_group, , drop = FALSE])
    group_treated <- colSums(counts[in_group & arm == 1, , drop = FALSE])
    # Jeffreys smoothing keeps every estimated propensity inside the open unit interval.
    estimate <- (group_treated + 0.5) / (group_total + 1)
    q[idx, ] <- rep(estimate, each = sum(idx))
  }
  m0 <- outcome_model(0)
  m1 <- outcome_model(1)
  list(q = q, m0 = m0$fitted, m1 = m1$fitted, fallback = m0$fallback | m1$fallback)
}

refit_atom_scores <- function(atoms, fit) {
  m0 <- fit$m0[atoms$cell, , drop = FALSE]
  m1 <- fit$m1[atoms$cell, , drop = FALSE]
  q <- fit$q[atoms$cell, , drop = FALSE]
  a <- atoms$a
  y <- atoms$y
  observed_prediction <- a * m1 + (1 - a) * m0
  list(score = m1 - m0 + a * (y - m1) / q - (1 - a) * (y - m0) / (1 - q),
       squared_error = (y - observed_prediction)^2, brier = (a - q)^2)
}

refit_population <- function(design) {
  cells <- design$cells
  atoms <- design$atoms
  p <- atoms$probability
  truth_m0 <- with(cells, design$b * u + design$c * v)
  sd_at <- function(score) sqrt(sum(p * (score - sum(p * score))^2))
  rows <- lapply(c("u", "v", "correct"), function(candidate) {
    if (candidate == "u") {
      m0 <- design$b * cells$u
      m1 <- m0 + design$tau
    } else if (candidate == "v") {
      m0 <- design$c * cells$v - 2 * design$b * design$s
      m1 <- design$c * cells$v + design$tau + 2 * design$b * design$s
    } else {
      m0 <- truth_m0
      m1 <- truth_m0 + design$tau
    }
    q <- if (candidate == "correct") cells$e else rep(0.5, nrow(cells))
    fit <- list(m0 = matrix(m0), m1 = matrix(m1), q = matrix(q))
    moment <- refit_atom_scores(atoms, fit)
    center <- sum(p * moment$score)
    bias <- if (candidate == "v") 4 * design$b * design$s else 0
    # Outcome estimation within U changes the first-order variance when the working
    # propensity is pooled. The added training term replaces q by e(U) in the score.
    adjusted <- moment$score
    if (candidate == "u") {
      fit$q <- matrix(cells$e)
      adjusted <- refit_atom_scores(atoms, fit)$score
    }
    if_sd <- sd_at(adjusted)
    data.frame(overlap = design$overlap, candidate = candidate, truth = design$tau,
               factual_mse = sum(p * moment$squared_error), brier = sum(p * moment$brier),
               bias = bias, enumerated_bias = center - design$tau,
               score_sd = sd_at(moment$score), if_sd = if_sd, bias_per_if_sd = bias / if_sd)
  })
  do.call(rbind, rows)
}

refit_evaluate <- function(fold_one, fold_two, holdout, design, candidate, population) {
  predict_one <- refit_fit(fold_two, design, candidate)
  predict_two <- refit_fit(fold_one, design, candidate)
  one <- refit_atom_scores(design$atoms, predict_one)
  two <- refit_atom_scores(design$atoms, predict_two)
  n_one <- colSums(fold_one)
  n_two <- colSums(fold_two)
  n <- n_one + n_two
  estimate <- (colSums(fold_one * one$score) + colSums(fold_two * two$score)) / n
  second <- (colSums(fold_one * one$score^2) + colSums(fold_two * two$score^2)) / n
  se <- sqrt(pmax(second - estimate^2, 0) / (n - 1))
  z <- stats::qnorm((1 + design$coverage_level) / 2)
  error <- estimate - design$tau
  holdout_loss <- function(name) {
    loss_one <- colSums(holdout * one[[name]])
    loss_two <- colSums(holdout * two[[name]])
    (n_one * loss_one + n_two * loss_two) / (colSums(holdout) * n)
  }
  list(estimate = estimate, se = se, width = 2 * z * se,
       coverage = abs(error) <= z * se,
       coverage_if = abs(error) <= z * population$if_sd / sqrt(n),
       coverage_centered_if = abs(error - population$bias) <= z * population$if_sd / sqrt(n),
       mse = holdout_loss("squared_error"), brier = holdout_loss("brier"),
       fallback = predict_one$fallback | predict_two$fallback)
}

refit_replications <- function(design, n, reps, validation_n = 2000L) {
  whole_with_minimum <- function(x, minimum) {
    is.numeric(x) && length(x) == 1L && is.finite(x) && x >= minimum &&
      x == floor(x) && x <= .Machine$integer.max
  }
  if (!whole_with_minimum(n, 2) || !whole_with_minimum(reps, 1) ||
      !whole_with_minimum(validation_n, 1)) {
    stop("Sample and repetition counts must be whole numbers with two nonempty training folds.")
  }
  population <- refit_population(design)
  p <- design$atoms$probability
  n_one <- n %/% 2
  fold_one <- stats::rmultinom(reps, n_one, p)
  fold_two <- stats::rmultinom(reps, n - n_one, p)
  holdout <- stats::rmultinom(reps, validation_n, p)
  columns <- lapply(seq_len(nrow(population)), function(i) {
    suffix <- population$candidate[i]
    values <- refit_evaluate(fold_one, fold_two, holdout, design, suffix, population[i, ])
    names(values) <- paste(names(values), suffix, sep = "_")
    values
  })
  draws <- as.data.frame(do.call(c, columns))
  draws$tie <- abs(draws$mse_u - draws$mse_v) <= design$mse_tolerance &
    abs(draws$brier_u - draws$brier_v) <= design$brier_tolerance
  attr(draws, "validation_n") <- validation_n
  draws
}

refit_summarize <- function(draws, design, n) {
  total <- nrow(draws)
  ties <- sum(draws$tie)
  rate <- ties / total
  validation_n <- attr(draws, "validation_n")
  if (is.null(validation_n)) validation_n <- NA_integer_
  summarize_subset <- function(subset, keep) {
    sample <- draws[keep, , drop = FALSE]
    count <- nrow(sample)
    mean_when_present <- function(x) if (count) mean(x) else NA_real_
    sd_when_replicated <- function(x) if (count >= 2L) stats::sd(x) else NA_real_
    paired <- as.numeric(sample$coverage_u) - as.numeric(sample$coverage_v)
    common <- list(overlap = design$overlap, n = n, validation_n = validation_n,
                   subset = subset, reps_total = total, reps_subset = count, tie_count = ties,
                   tie_rate = rate, tie_mcse = sqrt(rate * (1 - rate) / total),
                   mse_tolerance = design$mse_tolerance, brier_tolerance = design$brier_tolerance,
                   u_only_covered = sum(paired == 1), v_only_covered = sum(paired == -1),
                   both_covered = sum(sample$coverage_u & sample$coverage_v),
                   neither_covered = sum(!sample$coverage_u & !sample$coverage_v),
                   coverage_diff = mean_when_present(paired),
                   paired_mcse = sd_when_replicated(paired) / sqrt(count))
    fields <- lapply(c("u", "v", "correct"), function(candidate) {
      col <- function(name) sample[[paste(name, candidate, sep = "_")]]
      coverage <- mean_when_present(col("coverage"))
      metrics <- list(cover_count = sum(col("coverage")), coverage = coverage,
                      coverage_mcse = sqrt(coverage * (1 - coverage) / count),
                      coverage_if = mean_when_present(col("coverage_if")),
                      coverage_centered_if = mean_when_present(col("coverage_centered_if")),
                      bias = mean_when_present(col("estimate") - design$tau),
                      empirical_sd = sd_when_replicated(col("estimate")), mean_se = mean_when_present(col("se")),
                      mean_width = mean_when_present(col("width")), mean_mse = mean_when_present(col("mse")),
                      mean_brier = mean_when_present(col("brier")), fallback_rate = mean_when_present(col("fallback")))
      names(metrics) <- paste(names(metrics), candidate, sep = "_")
      metrics
    })
    as.data.frame(c(common, do.call(c, fields)))
  }
  rbind(summarize_subset("all", rep(TRUE, total)), summarize_subset("tie", draws$tie))
}
