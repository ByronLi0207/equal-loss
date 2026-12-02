# Editorial chart layout in base R, using the supplied white-page figure style.
figure_ink <- "#2a2a2a"
figure_dek <- "#565656"
figure_note <- "#818181"
figure_grid <- "#dedede"
figure_blue <- "#006699"
figure_gray <- "#777777"
figure_light <- "#b3b3b3"
figure_credit <- "ByronLi0207/equal-loss"

figure_text <- function(x, y, label, size = 1, color = figure_ink, font = 1, adj = c(0, 0.5)) {
  graphics::text(x, y, label, cex = size, col = color, font = font, adj = adj, xpd = NA)
}

coverage_percent <- function(value) sprintf("%.2f%%", 100 * value)
figure_count <- function(value) format(value, big.mark = ",", trim = TRUE)

with_figure <- function(path, height, title, subtitle, note, source, draw) {
  device <- if (Sys.info()[["sysname"]] == "Darwin") "quartz" else "cairo"
  grDevices::png(path, width = 1600, height = height, res = 144, pointsize = 12,
                 type = device, bg = "white")
  on.exit(grDevices::dev.off())
  graphics::par(family = "sans", mar = rep(0, 4), xaxs = "i", yaxs = "i", bg = "white")
  graphics::plot.new()
  graphics::plot.window(xlim = c(0, 1), ylim = c(0, 1))
  graphics::segments(0.07, 0.957, 0.93, 0.957, col = figure_ink, lwd = 0.8)
  for (i in seq_along(title)) {
    figure_text(0.07, 0.927 - (i - 1) * 61 / height, title[i], 2.24, font = 2, adj = c(0, 1))
  }
  for (i in seq_along(subtitle)) {
    figure_text(0.07, 0.927 - (length(title) * 61 + 12 + (i - 1) * 31) / height,
                subtitle[i], 1.12, figure_dek, font = 3, adj = c(0, 1))
  }
  draw()
  figure_text(0.07, 0.027 + 94 / height, paste("Note:", note), 0.83, figure_note, adj = c(0, 1))
  figure_text(0.07, 0.027 + 66 / height, paste("Source:", source), 0.83, figure_note, adj = c(0, 1))
  figure_text(0.07, 0.027 + 32 / height, figure_credit, 0.88, font = 2, adj = c(0, 1))
  graphics::segments(0.07, 0.027, 0.93, 0.027, col = figure_ink, lwd = 0.8)
}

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
  title <- c("With equal prediction loss, AIPW coverage",
             sprintf("fell from %s to %s.", coverage_percent(focal$coverage[1L]), coverage_percent(focal$coverage[3L])))
  subtitle <- c(sprintf("Share of %s paired runs per size in which the nominal %.0f%% interval covered the true effect.",
                        figure_count(focal$replicates[1L]), 100 * nominal),
                sprintf("Fixed nuisance models with better overlap. Labels mark coverage at %s observations.",
                        figure_count(focus_n)))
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
    figure_text(0.51, 0.186, "Observations per simulation", 0.93, figure_dek, adj = c(0.5, 0.5))
  })

  cover_subtitle <- c(sprintf("Share of %s paired runs in which the nominal %.0f%% AIPW interval covered the true effect.",
                              figure_count(focal$replicates[1L]), 100 * nominal),
                     sprintf("Fixed nuisance models with better overlap and %s observations in each run.",
                             figure_count(focus_n)))
  with_figure(file.path(figures, "cover.png"), 1200, title, cover_subtitle, note, fixed_sources, function() {
    limits <- c(0.278, 0.871)
    x <- function(rate) limits[1L] + rate * diff(limits)
    ticks <- c(0, 0.25, 0.50, 0.75, 1)
    for (value in ticks) {
      graphics::segments(x(value), 0.309, x(value), 0.647, col = figure_grid, lty = 3, lwd = 0.8)
      figure_text(x(value), 0.267, sprintf("%.0f%%", 100 * value), 1.1, figure_note, adj = c(0.5, 0.5))
    }
    graphics::segments(x(nominal), 0.309, x(nominal), 0.647, col = figure_dek, lty = 2, lwd = 1.05)
    figure_text(x(nominal) - 0.009, 0.641, sprintf("Nominal coverage, %.0f%%", 100 * nominal),
                1.01, figure_dek, adj = c(1, 0.5))
    for (i in c(1L, 3L)) {
      center <- if (i == 1L) 0.548 else 0.413
      end <- x(focal$coverage[i])
      graphics::rect(x(0), center - 0.039, end, center + 0.039, col = c(figure_light, figure_ink, figure_blue)[i], border = NA)
      figure_text(x(0) - 0.011, center, paste(pattern_labels[i], "errors"), 1.12, adj = c(1, 0.5))
      figure_text(end + 0.011, center, coverage_percent(focal$coverage[i]), 1.18)
    }
  })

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
              "Sample sizes are equally spaced on a log scale. The faint line marks nominal coverage.",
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
    figure_text(0.49, 0.148, "Observations per simulation", 0.82, figure_dek, adj = c(0.5, 0.5))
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
    figure_text(0.51, 0.191, "Observations per simulation", 0.9, figure_dek, adj = c(0.5, 0.5))
  })
}
