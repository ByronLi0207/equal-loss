# Changelog

## Unreleased

- Corrected the browser comparison for each coverage mode and added hit counts and Monte Carlo intervals for refit results.
- Made runtime-lock parsing compatible with CRLF, standardized the common-draw comparisons across rates, and handled extreme propensity and sparse pairing cases.
- Added the total-loss bound, critical-rate limit, variance examples and validation sensitivity. The U-only refit now has a feasible standard-error comparison.
- Simplified the article controls and refined the coverage cover.

## 0.1.0

- Added the equal-loss fixed-model study with exact score moments and signed-bias bounds.
- Added paired simulations across overlap, alignment and nuisance-error regimes, plus a separately refitted cross-fitting study.
- Added a static explorer, reproducible validation tables and package-level tests.
