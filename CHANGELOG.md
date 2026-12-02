# Changelog

## Unreleased

- Stabilized rowwise AIPW scores under cancellation and overflow, and checked actual estimation sizes before summarizing refits.
- Separated selected, candidate and joint interval denominators. Reported empty-cell fallback frequencies in original and bootstrap refits.
- Added a paired expansion of the spline candidate set and a held-out propensity screen with a weaker-assignment comparison. Tightened the article introduction and figure annotations.
- Stabilized extreme-propensity bounds, near-cancelling scores and small-level normal coverage. Preserved available interval results when sparse samples prevent a sandwich estimate.
- Added single-setting replay for the main refit stream, an overlap comparison at fixed outcome signal, and nonlinear model selection without risk calibration. Validated dates and rank in the public covariate extract.
- Made the fixed validation losses follow the selected plot, checked refit tie membership, and reconstructed paired coverage gaps from counts. Simplified secondary plot controls and enlarged the cover's factual MSE subtitle.
- Stabilized refit score variance at large treatment effects and corrected fold weighting for grouped propensities. Checked validation sample totals and fixed integer and impossible-arm boundary errors.
- Added a choice-frequency-matched random comparison, continuous sandwich and Gaussian references, and a semi-synthetic experiment using archived Canadian covariates.
- Labeled the sample-size axes, clarified the simulated effect and coverage level, placed plot controls by the chart, and tightened the cover.
- Centered the fixed simulation variance and tested location invariance at large effects. Corrected the training contribution for unequal folds and validated holdout counts before scoring.
- Added four-scenario paired interval comparisons, the equal-risk perturbation with two biased candidates, and model selection coverage for continuous covariates.
- Added an R usage example and group overlap diagnostics. Made refit render failures clear and recoverable, recorded the distinct simulation seeds and linked figure CSV downloads.
- Named the error patterns in the lead figures, used explicit fonts through the R style, and exposed the overlap and error-rate controls next to the chart.
- Preserved known residual noise when enumerating scores at large outcome baselines. Clarified the armwise sign bound and the fixed normal-reference width.
- Reported zero-hit uncertainty and small positive analytic coverage separately. Added regression checks for incomplete browser data and recovery after selecting another slice.
- Added the foldwise reporting example, a group-propensity comparator, separate Brier fits and a paired sandwich and full-refit bootstrap benchmark.
- Tightened the article introduction and comparison controls, and improved plot-source legibility and cover spacing.
- Corrected the browser comparison for each coverage mode and added hit counts and Monte Carlo intervals for refit results.
- Made runtime-lock parsing compatible with CRLF, standardized the common-draw comparisons across rates, and handled extreme propensity and sparse pairing cases.
- Added the total-loss bound, critical-rate limit, variance examples and validation sensitivity. The U-only refit now has a feasible standard-error comparison.
- Simplified the article controls and refined the coverage cover.

## 0.1.0

- Added the equal-loss fixed-model study with exact score moments and signed-bias bounds.
- Added paired simulations across overlap, alignment and nuisance-error regimes, plus a separately refitted cross-fitting study.
- Added a static explorer, reproducible validation tables and numerical regression tests.
