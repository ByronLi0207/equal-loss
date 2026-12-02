# Study charts using the shared white-page layout in R/figure_style.R.
coverage_percent <- function(value) sprintf("%.2f%%", 100 * value)
figure_count <- function(value) format(value, big.mark = ",", trim = TRUE)

series_plot <- function(sizes, nominal, left, right, bottom, top, tick_sizes = sizes,
                        tick_levels = c(0, 0.25, 0.50, 0.75, 1), tick_size = 0.86) {
  x <- function(n) left + (log2(n) - log2(min(sizes))) / diff(log2(range(sizes))) * (right - left)
  y <- function(rate) bottom + rate * (top - bottom)
  for (value in tick_levels) {
    graphics::segments(left, y(value), right, y(value), col = figure_grid, lwd = 0.7)
    figure_text(left - 0.012, y(value), sprintf("%.0f%%", 100 * value), tick_size,
                figure_note, adj = c(1, 0.5))
  }
  graphics::segments(left, y(nominal), right, y(nominal), col = figure_light, lty = 3, lwd = 1.25)
  for (n in tick_sizes) {
    figure_text(x(n), bottom - 0.027, figure_count(n), tick_size, figure_note, adj = c(0.5, 0.5))
  }
  list(x = x, y = y)
}

coverage_series <- function(plot, sizes, coverage, color, style, width = 2.2, point_size = 0.52) {
  sorted <- order(sizes)
  x <- plot$x(sizes[sorted])
  y <- plot$y(coverage[sorted])
  graphics::lines(x, y, col = color, lty = style, lwd = width)
  graphics::points(x, y, col = color, pch = c(16, 17, 15)[style], cex = point_size)
}

label_series_ends <- function(plot, max_n, values, labels, colors, leader = 0.014, size = 0.8) {
  index <- order(values)
  positions <- pmax(0.03, values[index])
  for (i in seq_along(positions)[-1L]) positions[i] <- max(positions[i], positions[i - 1L] + 0.13)
  positions <- positions - max(0, tail(positions, 1L) - 1.06)
  x <- plot$x(max_n)
  for (i in seq_along(index)) {
    j <- index[i]
    graphics::segments(x, plot$y(values[j]), x + leader, plot$y(positions[i]), col = colors[j], lwd = 0.8)
    figure_text(x + leader + 0.003, plot$y(positions[i]), labels[j], size, colors[j])
  }
}

make_figures <- function(validation, figures) {
  read <- function(name) utils::read.csv(file.path(validation, paste0(name, ".csv")))
  fixed <- read("fixed_coverage")
  pairs <- read("fixed_pairs")
  refit <- read("refit_summary")
  sizes <- sort(unique(fixed$n))
  nominal <- fixed$nominal_coverage[1L]
  patterns <- c("cancelling", "partial", "reinforcing")
  pattern_labels <- c("Cancelling", "Partial", "Reinforcing")
  colors <- c(figure_gray, figure_ink, figure_blue)
  same_design <- with(fixed, overlap == "good" & rate == "fixed")
  focus_n <- 4000L
  focal <- fixed[same_design & fixed$n == focus_n, ]
  focal <- focal[match(patterns, focal$alignment), ]
  focus_pair <- subset(pairs, overlap == "good" & rate == "fixed" & n == focus_n & comparison == "reinforcing")
  sample_axis <- expression("Observations per simulation (" * log[2] * " scale)")
  title <- c(sprintf("Coverage was %s with cancelling errors", coverage_percent(focal$coverage[1L])),
             sprintf("and %s with reinforcing errors.", coverage_percent(focal$coverage[3L])))
  subtitle <- c("Fixed working models have equal expected prediction losses.",
                sprintf("Better overlap, %s paired runs per size, nominal %.0f%% AIPW intervals.",
                        figure_count(focal$replicates[1L]), 100 * nominal))
  note <- sprintf("The paired gap at %s observations was %.2f percentage points (Monte Carlo SE %.2f points).",
                  figure_count(focus_n), 100 * focus_pair$coverage_diff, 100 * focus_pair$paired_mcse)
  fixed_sources <- "validation/fixed_coverage.csv and validation/fixed_pairs.csv."

  with_figure(file.path(figures, "equal-loss.png"), 940, title, subtitle, note, fixed_sources, function() {
    plot <- series_plot(sizes, nominal, 0.124, 0.895, 0.256, 0.668)
    graphics::segments(plot$x(focus_n), plot$y(0), plot$x(focus_n), plot$y(1),
                       col = figure_light, lty = 3, lwd = 1)
    for (i in seq_along(patterns)) {
      rows <- fixed[same_design & fixed$alignment == patterns[i], ]
      coverage_series(plot, rows$n, rows$coverage, colors[i], i)
      position <- plot$y(focal$coverage[i])
      graphics::points(plot$x(focus_n), position, pch = c(16, 17, 15)[i], cex = 0.9, col = colors[i])
      label_offset <- if (i == 3L) 0.016 else 0.031
      figure_text(plot$x(focus_n) + 0.010, position + label_offset,
                  paste(pattern_labels[i], coverage_percent(focal$coverage[i])), 0.98, colors[i])
    }
    figure_text(0.51, 0.186, sample_axis, 0.99, figure_dek, adj = c(0.5, 0.5))
  })

  cover_subtitle <- c("Equal expected prediction losses. Better overlap and fixed working models.",
                      sprintf("Nominal %.0f%% AIPW intervals across %s paired runs of %s observations.",
                              100 * nominal, figure_count(focal$replicates[1L]), figure_count(focus_n)))
  cover_note <- sprintf("Paired gap %.2f percentage points. Monte Carlo SE %.2f points.",
                        100 * focus_pair$coverage_diff, 100 * focus_pair$paired_mcse)
  with_figure(file.path(figures, "cover.png"), 1200, title, cover_subtitle, cover_note, fixed_sources, function() {
    limits <- c(0.236, 0.855)
    x <- function(rate) limits[1L] + rate * diff(limits)
    ticks <- c(0, 0.25, 0.50, 0.75, 1)
    chart_bottom <- 0.235
    chart_top <- 0.66
    for (value in ticks) {
      graphics::segments(x(value), chart_bottom, x(value), chart_top, col = figure_grid, lty = 3, lwd = 0.8)
      figure_text(x(value), 0.208, sprintf("%.0f%%", 100 * value), 1.15, figure_note, adj = c(0.5, 0.5))
    }
    figure_text(x(nominal), 0.687, sprintf("Nominal %.0f%%", 100 * nominal),
                1.20, figure_dek, adj = c(0.5, 0.5))
    for (i in c(1L, 3L)) {
      center <- if (i == 1L) 0.552 else 0.397
      end <- x(focal$coverage[i])
      fill <- if (i == 1L) figure_light else figure_blue
      graphics::rect(x(0), center - 0.066, end, center + 0.066, col = fill, border = NA)
      figure_text(x(0) - 0.014, center, pattern_labels[i], 1.43, adj = c(1, 0.5))
      figure_text(end + 0.016, center, coverage_percent(focal$coverage[i]), 1.47, font = 2)
    }
    graphics::segments(x(nominal), chart_bottom, x(nominal), chart_top, col = figure_dek, lty = 2, lwd = 1.05)
  }, title_size = 2.55, footer_size = 1.35)

  slow_end <- subset(fixed, n == max(sizes) & rate == "slower" & alignment == "reinforcing")
  slower_values <- slow_end$coverage[match(c("good", "weak"), slow_end$overlap)]
  grid_title <- c(sprintf("At %s observations, slower error decay left", figure_count(max(sizes))),
                  sprintf("coverage at %s versus %s.", coverage_percent(slower_values[1L]),
                          coverage_percent(slower_values[2L])))
  grid_subtitle <- c(sprintf("Coverage of nominal %.0f%% intervals by overlap and nuisance-error decay.", 100 * nominal),
                     "The title compares better and weaker overlap under reinforcing errors.")
  rates <- c("fixed", "faster", "critical", "slower")
  rate_labels <- c("Fixed errors", "Faster decay", "Critical decay", "Slower decay")
  with_figure(file.path(figures, "rate-grid.png"), 1440, grid_title, grid_subtitle,
              "The faint line marks nominal coverage.",
              "validation/fixed_coverage.csv.", function() {
    lefts <- c(0.122, 0.313, 0.504, 0.695)
    bottoms <- c(0.530, 0.215)
    panel_height <- 0.185
    for (j in seq_along(bottoms)) {
      overlap <- c("good", "weak")[j]
      bottom <- bottoms[j]
      figure_text(0.07, bottom + panel_height + 0.059, c("Better overlap", "Weaker overlap")[j], 1.0, font = 2)
      for (k in seq_along(rates)) {
        left <- lefts[k]
        right <- left + 0.144
        figure_text(left, bottom + panel_height + 0.025, rate_labels[k], 0.76, font = 2)
        plot <- series_plot(sizes, nominal, left, right, bottom, bottom + panel_height,
                            sizes[c(1L, 3L, length(sizes))], c(0, 0.5, 1), 0.63)
        ends <- numeric(length(patterns))
        for (i in seq_along(patterns)) {
          rows <- fixed[fixed$overlap == overlap & fixed$rate == rates[k] & fixed$alignment == patterns[i], ]
          coverage_series(plot, rows$n, rows$coverage, colors[i], i, width = 1.65, point_size = 0.38)
          ends[i] <- rows$coverage[rows$n == max(sizes)]
        }
        if (k == length(rates)) label_series_ends(plot, max(sizes), ends, pattern_labels, colors, 0.012, 0.62)
      }
    }
    figure_text(0.49, 0.148, sample_axis, 0.9, figure_dek, adj = c(0.5, 0.5))
  })

  refit_focus <- subset(refit, overlap == "good" & n == focus_n & subset == "tie")
  refit_title <- c("After refitting, near-tied models had",
                   sprintf("%s and %s coverage.", coverage_percent(refit_focus$coverage_u),
                           coverage_percent(refit_focus$coverage_v)))
  refit_subtitle <- c(sprintf("Share of qualifying runs that covered the true effect, among %s paired runs per sample size.",
                             figure_count(refit_focus$reps_total)),
                      sprintf("U-only and V-only compared across %s near ties at %s observations with better overlap.",
                              figure_count(refit_focus$reps_subset), figure_count(focus_n)))
  with_figure(file.path(figures, "refit.png"), 1080, refit_title, refit_subtitle,
              "A near tie meets both validation-loss tolerances. The faint line marks nominal coverage.",
              "validation/refit_summary.csv, subset = tie.", function() {
    candidates <- c("u", "v", "correct")
    labels <- c("U-only", "V-only", "Correct model")
    refit_colors <- c(figure_gray, figure_blue, figure_ink)
    for (j in 1:2) {
      overlap <- c("good", "weak")[j]
      left <- c(0.122, 0.575)[j]
      rows <- refit[refit$overlap == overlap & refit$subset == "tie", ]
      ns <- sort(unique(rows$n))
      figure_text(left, 0.687, c("Better overlap", "Weaker overlap")[j], 1.04, font = 2)
      plot <- series_plot(ns, nominal, left, left + 0.249, 0.267, 0.647, tick_size = 0.77)
      ends <- numeric(length(candidates))
      for (i in seq_along(candidates)) {
        coverage <- rows[[paste0("coverage_", candidates[i])]]
        coverage_series(plot, rows$n, coverage, refit_colors[i], i)
        ends[i] <- coverage[rows$n == max(ns)]
      }
      label_series_ends(plot, max(ns), ends, labels, refit_colors, 0.012, 0.74)
    }
    figure_text(0.51, 0.191, sample_axis, 0.97, figure_dek, adj = c(0.5, 0.5))
  })
}
