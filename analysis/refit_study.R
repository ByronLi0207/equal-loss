# Refit studies with pooled and candidate-specific propensities.
refit_grid_config <- function() {
  scenarios <- expand.grid(n = c(1000L, 4000L, 8000L), overlap = c("good", "weak"), stringsAsFactors = FALSE)
  list(scenarios = scenarios, reps = 6000L, validation_n = 2000L, seed = 20261203L)
}

refit_grid_seed <- function(seed) {
  set.seed(seed, kind = "Mersenne-Twister", normal.kind = "Inversion", sample.kind = "Rejection")
}

# Replay the archived stream through the requested scenario. Only the target
# scenario needs fitted models because estimation itself uses no random draws.
replay_refit_summary <- function(overlap, n) {
  grid <- refit_grid_config()
  scenarios <- grid$scenarios
  index <- which(scenarios$overlap == overlap & scenarios$n == n)
  if (length(overlap) != 1L || length(n) != 1L || length(index) != 1L) {
    stop("Choose one overlap and sample size from the main refit grid.")
  }
  refit_grid_seed(grid$seed)
  for (i in seq_len(index)) {
    design <- refit_design(scenarios$overlap[i])
    counts <- refit_count_draws(design, scenarios$n[i], grid$reps, grid$validation_n)
  }
  draws <- refit_draws(design, counts$fold_one, counts$fold_two, counts$holdout, grid$validation_n)
  cbind(refit_summarize(draws, design, n), seed = grid$seed, rng_grid_index = index)
}

run_refit_study <- function(output_dir = "validation") {
  dir.create(output_dir, showWarnings = FALSE, recursive = TRUE)
  grid <- refit_grid_config()
  overlaps <- unique(grid$scenarios$overlap)
  validation_n <- grid$validation_n
  reps <- grid$reps
  seed <- grid$seed
  perturbation_n <- 4000L
  v_scale <- 1.5
  refit_grid_seed(seed)
  main_designs <- lapply(overlaps, refit_design)
  perturbed_designs <- lapply(overlaps, refit_design, v_scale = v_scale)
  summarize_design <- function(design, sizes) {
    table <- lapply(sizes, function(n) {
      draws <- refit_replications(design, n, reps, validation_n)
      refit_summarize(draws, design, n)
    })
    do.call(rbind, table)
  }
  write_result <- function(table, name) {
    utils::write.csv(table, file.path(output_dir, name), row.names = FALSE, na = "")
  }
  collect <- function(designs, f, ...) do.call(rbind, lapply(designs, f, ...))
  results <- do.call(rbind, lapply(seq_len(nrow(grid$scenarios)), function(i) {
    scenario <- grid$scenarios[i, ]
    summary <- summarize_design(refit_design(scenario$overlap), scenario$n)
    cbind(summary, seed, rng_grid_index = i)
  }))
  write_result(results, "refit_summary.csv")

  all_designs <- c(main_designs, perturbed_designs)
  populations <- collect(all_designs, function(design) {
    cbind(v_scale = design$v_scale, refit_population(design))
  })
  write_result(populations, "refit_population.csv")
  perturbed <- collect(perturbed_designs, summarize_design, sizes = perturbation_n)
  write_result(cbind(v_scale = v_scale, perturbed), "refit_perturbed.csv")
  parameters <- collect(all_designs, function(design) {
    data.frame(overlap = design$overlap, v_scale = design$v_scale,
               shift = design$s, u_coefficient = design$b, v_coefficient = design$c,
               propensity_min = min(design$cells$e), propensity_max = max(design$cells$e),
               treatment_effect = design$tau, mse_tolerance = design$mse_tolerance,
               brier_tolerance = design$brier_tolerance,
               nominal_coverage = design$coverage_level, validation_n = validation_n,
               noise_sd = 1, propensity_pseudocount_per_arm = 0.5,
               folds = 2L, replications = reps, seed = seed)
  })
  write_result(parameters, "refit_parameters.csv")
  support <- collect(all_designs, function(design) {
    cbind(overlap = design$overlap, v_scale = design$v_scale, design$atoms)
  })
  write_result(support, "refit_support.csv")

  sensitivity_seed <- 20261204L
  validation_sizes <- c(500L, 2000L, 8000L, 20000L)
  mse_tolerances <- c(0.001, 0.005, 0.01)
  set.seed(sensitivity_seed)
  sensitivity <- collect(main_designs, function(design) {
    refit_sensitivity(design, n = perturbation_n, reps = reps,
                      validation_sizes = validation_sizes, mse_tolerances = mse_tolerances)
  })
  write_result(cbind(seed = sensitivity_seed, sensitivity), "refit_sensitivity.csv")

  heterogeneity_seed <- 20261205L
  effect_modifier <- 0.1
  set.seed(heterogeneity_seed)
  heterogeneous_designs <- lapply(overlaps, refit_design, effect_modifier = effect_modifier)
  heterogeneous <- collect(heterogeneous_designs, function(design) {
    population <- refit_population(design)
    cbind(seed = heterogeneity_seed, effect_modifier = effect_modifier,
          population_mse_u = population$factual_mse[population$candidate == "u"],
          population_mse_v = population$factual_mse[population$candidate == "v"],
          population_bias_u = population$bias[population$candidate == "u"],
          population_bias_v = population$bias[population$candidate == "v"],
          summarize_design(design, perturbation_n))
  })
  write_result(heterogeneous, "refit_heterogeneous.csv")

  independent_seed <- 20261206L
  set.seed(independent_seed)
  independent_design <- refit_independent_design()
  independent <- summarize_design(independent_design, perturbation_n)
  write_result(cbind(seed = independent_seed, independent), "refit_independent_propensity.csv")
  independent_population_table <- function(design) {
    cbind(shift = design$s, u_coefficient = design$b, v_coefficient = design$c,
          uv_effect_modifier = design$effect_modifier, noise_sd = 1,
          propensity_pseudocount_per_arm = 0.5, folds = 2L, nominal_coverage = design$coverage_level,
          refit_population(design))
  }
  independent_population <- independent_population_table(independent_design)
  write_result(independent_population, "refit_independent_population.csv")

  interaction_seed <- 20261208L
  interaction_n <- 40000L
  interaction_designs <- list(u_centered = independent_design,
                              both_biased = refit_independent_design(interaction = 0.25))
  set.seed(interaction_seed)
  # The treatment and covariate law is shared; only the recorded outcomes change.
  p <- independent_design$atoms$probability
  fold_one <- stats::rmultinom(reps, interaction_n / 2L, p)
  fold_two <- stats::rmultinom(reps, interaction_n / 2L, p)
  holdout <- stats::rmultinom(reps, validation_n, p)
  interaction_draws <- lapply(interaction_designs, refit_draws, fold_one, fold_two, holdout, validation_n)
  paired_u <- with(interaction_draws,
                   as.numeric(both_biased$coverage_u) - as.numeric(u_centered$coverage_u))
  interaction <- do.call(rbind, lapply(names(interaction_designs), function(scenario) {
    design <- interaction_designs[[scenario]]
    summary <- refit_summarize(interaction_draws[[scenario]], design, interaction_n)
    # The scenario-specific loss subsets need not contain the same repetitions.
    compare <- summary$subset == "all" & scenario == "both_biased"
    cbind(seed = interaction_seed, scenario = scenario, uv_effect_modifier = design$effect_modifier, summary,
          coverage_u_delta_vs_control = ifelse(compare, mean(paired_u), NA_real_),
          paired_mcse_u_delta_vs_control = ifelse(compare, stats::sd(paired_u) / sqrt(reps), NA_real_))
  }))
  write_result(interaction, "refit_independent_nonzero_bias.csv")
  interaction_population <- do.call(rbind, lapply(names(interaction_designs), function(scenario) {
    cbind(scenario = scenario, independent_population_table(interaction_designs[[scenario]]))
  }))
  write_result(interaction_population, "refit_independent_nonzero_population.csv")

  invisible(list(summary = results, empirical_perturbation = perturbed,
                 population = populations, sensitivity = sensitivity, heterogeneous = heterogeneous,
                 independent = independent, independent_population = independent_population,
                 interaction = interaction, interaction_population = interaction_population))
}

if (sys.nframe() == 0L) {
  source("R/refit.R")
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) > 1L) stop("Usage: Rscript analysis/refit_study.R [output_directory]")
  run_refit_study(if (length(args)) args[[1]] else "validation")
}
