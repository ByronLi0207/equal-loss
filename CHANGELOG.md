# Changelog

## Unreleased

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
- Added a static explorer, reproducible validation tables and package-level tests.
