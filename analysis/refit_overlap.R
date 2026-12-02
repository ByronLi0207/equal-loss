# Couple both overlap designs through the same covariates, noise and uniform assignment draw.
refit_fixed_overlap_support <- function(good, weak) {
  atoms <- expand.grid(cell = seq_len(nrow(good$cells)), noise = c(-1, 1),
                       good_a = 0:1, weak_a = 0:1)
  e_good <- good$cells$e[atoms$cell]
  e_weak <- weak$cells$e[atoms$cell]
  lower <- pmax(ifelse(atoms$good_a == 1L, 0, e_good), ifelse(atoms$weak_a == 1L, 0, e_weak))
  upper <- pmin(ifelse(atoms$good_a == 1L, e_good, 1), ifelse(atoms$weak_a == 1L, e_weak, 1))
  atom_ids <- function(design, treatment) {
    match(paste(atoms$cell, treatment, atoms$noise),
          with(design$atoms, paste(cell, a, noise)))
  }
  data.frame(good = atom_ids(good, atoms$good_a), weak = atom_ids(weak, atoms$weak_a),
             probability = good$cells$mass[atoms$cell] * pmax(upper - lower, 0) / 2)
}

refit_fixed_overlap_scenario <- function(n, validation_n, replicates, seed) {
  refit_validate_simulation(n, replicates, validation_n)
  if (length(validation_n) != 1L) stop("Provide one validation sample size.")
  good <- refit_design("good")
  weak <- refit_design("weak", v_scale = good$c / refit_design("weak")$c)
  designs <- list(good = good, weak = weak)
  support <- refit_fixed_overlap_support(good, weak)
  set.seed(seed)
  fold_one <- stats::rmultinom(replicates, n %/% 2L, support$probability)
  fold_two <- stats::rmultinom(replicates, n - n %/% 2L, support$probability)
  holdout <- stats::rmultinom(replicates, validation_n, support$probability)
  draws <- lapply(names(designs), function(overlap) {
    ids <- support[[overlap]]
    counts <- function(joint) rowsum(joint, ids, reorder = TRUE)
    refit_draws(designs[[overlap]], counts(fold_one), counts(fold_two), counts(holdout), validation_n)
  })
  names(draws) <- names(designs)

  candidates <- c("u", "v")
  pairs <- lapply(candidates, function(candidate) {
    field <- paste0("coverage_", candidate)
    refit_interval_pair(draws$weak[[field]], draws$good[[field]])
  })
  names(pairs) <- candidates
  feasible_pair <- refit_interval_pair(draws$weak$coverage_feasible_u, draws$good$coverage_feasible_u)

  rows <- lapply(names(designs), function(overlap) {
    design <- designs[[overlap]]
    summary <- refit_summarize(draws[[overlap]], design, n)
    population <- refit_population(design)
    compare <- overlap == "weak" & summary$subset == "all"
    by_candidate <- lapply(candidates, function(candidate) {
      exact <- population[population$candidate == candidate, ]
      field <- function(name) summary[[paste(name, candidate, sep = "_")]]
      feasible <- function(name) if (candidate == "u") summary[[name]] else NA_real_
      pair <- pairs[[candidate]]
      data.frame(overlap, subset = summary$subset, candidate, n, validation_n, replicates, seed,
                 reps_subset = summary$reps_subset, tie_count = summary$tie_count, tie_rate = summary$tie_rate,
                 mse_tolerance = design$mse_tolerance, brier_tolerance = design$brier_tolerance,
                 truth = design$tau, nominal_coverage = design$coverage_level,
                 u_coefficient = design$b, v_coefficient = design$c, propensity_shift = design$s,
                 true_propensity_min = min(design$cells$e), true_propensity_max = max(design$cells$e),
                 population_mse = exact$factual_mse, population_brier = exact$brier, population_bias = exact$bias,
                 mean_holdout_mse = field("mean_mse"), mean_holdout_brier = field("mean_brier"),
                 cover_count = field("cover_count"), coverage = field("coverage"),
                 coverage_mcse = field("coverage_mcse"), mean_width = field("mean_width"),
                 mean_se = field("mean_se"), empirical_sd = field("empirical_sd"),
                 cover_count_feasible = feasible("cover_count_feasible_u"),
                 coverage_feasible = feasible("coverage_feasible_u"),
                 mean_width_feasible = 2 * stats::qnorm((1 + design$coverage_level) / 2) * feasible("mean_se_feasible_u"),
                 mse_selected_v_count = summary$mse_selected_v_count,
                 mse_selected_v_rate = summary$mse_selected_v_rate,
                 mse_selected_coverage = summary$mse_selected_coverage,
                 coverage_diff_vs_good = ifelse(compare, pair$coverage_diff, NA_real_),
                 paired_mcse_vs_good = ifelse(compare, pair$paired_mcse, NA_real_),
                 discordant_vs_good = ifelse(compare, pair$discordant, NA_integer_),
                 coverage_feasible_diff_vs_good = ifelse(compare & candidate == "u", feasible_pair$coverage_diff, NA_real_),
                 paired_mcse_feasible_vs_good = ifelse(compare & candidate == "u", feasible_pair$paired_mcse, NA_real_))
    })
    do.call(rbind, by_candidate)
  })
  do.call(rbind, rows)
}

run_refit_fixed_overlap <- function(validation) {
  table <- refit_fixed_overlap_scenario(n = 4000L, validation_n = 2000L, replicates = 6000L, seed = 20261231L)
  utils::write.csv(table, file.path(validation, "refit_fixed_signal_overlap.csv"), row.names = FALSE, na = "")
  invisible(table)
}
