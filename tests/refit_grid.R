source("analysis/refit_study.R")

# Replaying a later scenario independently must recover its historical stream.
for (scenario in list(c("good", 4000L), c("weak", 8000L))) {
  overlap <- scenario[1L]
  n <- as.integer(scenario[2L])
  replay <- replay_refit_summary(overlap, n)
  reference <- subset(utils::read.csv("validation/refit_summary.csv"), overlap == replay$overlap[1L] & n == replay$n[1L])
  names_to_compare <- c("tie_count", "reps_subset", "cover_count_u", "cover_count_v", "both_covered")
  stopifnot(isTRUE(all.equal(replay[names_to_compare], reference[names_to_compare], check.attributes = FALSE)))
}
stopifnot(replay_refit_summary("good", 4000L)$tie_count[1L] == 3651L)
stopifnot(inherits(try(replay_refit_summary("good", 7L), silent = TRUE), "try-error"))
