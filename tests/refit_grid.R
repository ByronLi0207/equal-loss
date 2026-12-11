source("analysis/refit_study.R")

# Replaying a later scenario independently must recover its historical stream.
published <- utils::read.csv("validation/refit_summary.csv")
names_to_compare <- c("tie_count", "reps_subset", "cover_count_u", "cover_count_v", "both_covered")
for (scenario in list(c("good", 4000L), c("weak", 8000L))) {
  overlap <- scenario[1L]
  n <- as.integer(scenario[2L])
  replay <- replay_refit_summary(overlap, n)
  reference <- published[published$overlap == overlap & published$n == n, ]
  stopifnot(isTRUE(all.equal(replay[names_to_compare], reference[names_to_compare], check.attributes = FALSE)))
  if (overlap == "good") stopifnot(replay$tie_count[1L] == 3651L)
}
stopifnot(inherits(try(replay_refit_summary("good", 7L), silent = TRUE), "try-error"))
