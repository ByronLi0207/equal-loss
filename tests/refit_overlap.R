source("analysis/refit_bootstrap.R")
source("analysis/refit_overlap.R")

good <- refit_design("good")
weak <- refit_design("weak", v_scale = good$c / refit_design("weak")$c)
joint <- refit_fixed_overlap_support(good, weak)
probability <- joint$probability
stopifnot(all(probability >= 0), abs(sum(probability) - 1) < 1e-14)
for (name in c("good", "weak")) {
  design <- get(name)
  mass <- drop(rowsum(probability, joint[[name]], reorder = TRUE))
  stopifnot(max(abs(mass - design$atoms$probability)) < 1e-14)
}
atom_good <- good$atoms[joint$good, ]
atom_weak <- weak$atoms[joint$weak, ]
stopifnot(identical(atom_good$cell, atom_weak$cell), identical(atom_good$noise, atom_weak$noise),
          isTRUE(all.equal(atom_good$y - good$tau * atom_good$a,
                           atom_weak$y - weak$tau * atom_weak$a, tolerance = 1e-14)),
          abs(sum(probability[atom_good$a != atom_weak$a]) - 0.22) < 1e-14)

result <- refit_fixed_overlap_scenario(n = 401L, validation_n = 201L, replicates = 50L, seed = 52L)
stopifnot(nrow(result) == 8L, length(unique(result$v_coefficient)) == 1L,
          identical(unique(result$true_propensity_min), c(0.3, 0.5 - 0.42)),
          abs(subset(result, overlap == "weak" & subset == "all" & candidate == "u")$population_mse - 1.0084) < 1e-14,
          abs(subset(result, overlap == "weak" & subset == "all" & candidate == "v")$population_mse - 1.002944) < 1e-14)
for (candidate in c("u", "v")) {
  rows <- result[result$subset == "all" & result$candidate == candidate, ]
  good_row <- rows[rows$overlap == "good", ]
  weak_row <- rows[rows$overlap == "weak", ]
  stopifnot(abs(weak_row$coverage_diff_vs_good - (weak_row$coverage - good_row$coverage)) < 1e-14,
            abs(weak_row$paired_mcse_vs_good -
                  sqrt((weak_row$discordant_vs_good / 50 - weak_row$coverage_diff_vs_good^2) / 49)) < 1e-14)
}
stopifnot(all(is.na(result$coverage_diff_vs_good[result$subset == "tie"])))
