# Refit study and a prespecified stronger-V perturbation of the exact-risk match.
run_refit_study <- function(output_dir = "validation") {
  dir.create(output_dir, showWarnings = FALSE, recursive = TRUE)
  overlaps <- c("good", "weak")
  sample_sizes <- c(1000L, 4000L, 8000L)
  validation_n <- 2000L
  reps <- 6000L
  seed <- 20261203L
  perturbation_n <- 4000L
  v_scale <- 1.5
  RNGkind("Mersenne-Twister", "Inversion", "Rejection")
  set.seed(seed)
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
  results <- collect(main_designs, summarize_design, sizes = sample_sizes)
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
  invisible(list(summary = results, empirical_perturbation = perturbed, population = populations))
}

if (sys.nframe() == 0L) {
  source("R/refit.R")
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) > 1L) stop("Usage: Rscript analysis/refit_study.R [output_directory]")
  run_refit_study(if (length(args)) args[[1]] else "validation")
}
