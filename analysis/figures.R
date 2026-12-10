figure_count <- function(value) format(value, big.mark = ",", trim = TRUE)
figure_points <- c(16, 17, 15)

series_plot <- function(sizes, nominal, left, right, bottom, top, tick_sizes = sizes,
                        tick_levels = c(0, 0.25, 0.50, 0.75, 1), tick_size = 0.86,
                        show_y_ticks = TRUE) {
  x <- function(n) left + (log2(n) - log2(min(sizes))) / diff(log2(range(sizes))) * (right - left)
  y <- function(rate) bottom + rate * (top - bottom)
  for (value in tick_levels) {
    graphics::segments(left, y(value), right, y(value), col = figure_grid, lwd = 0.7)
    if (show_y_ticks) {
      figure_text(left - 0.012, y(value), sprintf("%.0f%%", 100 * value), tick_size,
                  figure_gray, adj = c(1, 0.5))
    }
  }
  graphics::segments(left, y(nominal), right, y(nominal), col = figure_reference, lty = 4, lwd = 1.25)
  for (n in tick_sizes) {
    figure_text(x(n), bottom - 0.043, figure_count(n), tick_size, figure_gray)
  }
  list(x = x, y = y)
}

coverage_series <- function(plot, sizes, coverage, color, style, width = 2.2, point_size = 0.62) {
  sorted <- order(sizes)
  x <- plot$x(sizes[sorted])
  y <- plot$y(coverage[sorted])
  graphics::lines(x, y, col = color, lty = style, lwd = width)
  graphics::points(x, y, col = color, pch = figure_points[style], cex = point_size)
}

coverage_legend <- function(labels, colors, nominal) {
  labels <- c(labels, sprintf("Nominal %.0f%%", 100 * nominal))
  graphics::legend(0.5, 0.975, legend = labels,
                   col = c(colors, figure_reference), lty = 1:4, pch = c(figure_points, NA),
                   lwd = c(2.2, 2.2, 2.2, 1.25), horiz = TRUE, bty = "n",
                   xjust = 0.5, text.col = figure_ink, seg.len = 2.5, x.intersp = 1.25,
                   text.width = max(graphics::strwidth(labels)) + 0.014)
}

make_figures <- function(validation, figures) {
  read <- function(name) {
    utils::read.csv(file.path(validation, paste0(name, ".csv")), fileEncoding = "UTF-8-BOM")
  }
  fixed <- read("fixed_coverage")
  refit <- read("refit_summary")
  sizes <- sort(unique(fixed$n))
  nominal <- fixed$nominal_coverage[1L]
  patterns <- c("cancelling", "partial", "reinforcing")
  pattern_labels <- c("Cancelling", "Partial", "Reinforcing")
  colors <- c(figure_gray, figure_ink, figure_blue)
  sample_axis <- expression("Sample size (" * log[2] * " scale)")

  with_figure(file.path(figures, "equal-loss.png"), 660, function() {
    rows <- subset(fixed, overlap == "good" & rate == "fixed")
    focus_n <- 4000L
    coverage_legend(pattern_labels, colors, nominal)
    plot <- series_plot(sizes, nominal, 0.115, 0.945, 0.195, 0.845)
    graphics::segments(plot$x(focus_n), plot$y(0), plot$x(focus_n), plot$y(1),
                       col = figure_grid, lty = 3)
    for (i in seq_along(patterns)) {
      series <- rows[rows$alignment == patterns[i], ]
      coverage_series(plot, series$n, series$coverage, colors[i], i)
      focal <- series$coverage[series$n == focus_n]
      position <- plot$y(focal)
      graphics::points(plot$x(focus_n), position, pch = figure_points[i], cex = 0.98, col = colors[i])
      offset <- if (position + 0.036 > plot$y(1)) -0.036 else 0.036
      figure_text(plot$x(focus_n) + 0.015, position + offset,
                  sprintf("%.2f%%", 100 * focal), 0.95, colors[i], adj = c(0, 0.5))
    }
    figure_text(0.033, 0.52, "Coverage", srt = 90)
    figure_text(0.53, 0.07, sample_axis)
  })

  rates <- c("fixed", "faster", "critical", "slower")
  rate_labels <- c("Fixed errors", "Faster decay", "Critical decay", "Slower decay")
  overlaps <- c("good", "weak")
  overlap_labels <- c("Better overlap", "Weaker overlap")
  with_figure(file.path(figures, "rate-grid.png"), 900, function() {
    coverage_legend(pattern_labels, colors, nominal)
    lefts <- c(0.115, 0.325, 0.535, 0.745)
    bottoms <- c(0.525, 0.165)
    panel_height <- 0.275
    panel_width <- 0.165
    for (k in seq_along(rates)) {
      figure_text(lefts[k] + panel_width / 2, 0.855, rate_labels[k], font = 2)
    }
    for (j in seq_along(overlaps)) {
      bottom <- bottoms[j]
      ticks <- if (j == 1L) integer() else sizes[c(1L, 3L, length(sizes))]
      figure_text(0.966, bottom + panel_height / 2, overlap_labels[j], font = 2, srt = 270)
      for (k in seq_along(rates)) {
        left <- lefts[k]
        plot <- series_plot(sizes, nominal, left, left + panel_width, bottom, bottom + panel_height,
                            ticks, c(0, 0.5, 1), show_y_ticks = k == 1L)
        for (i in seq_along(patterns)) {
          rows <- fixed[fixed$overlap == overlaps[j] & fixed$rate == rates[k] & fixed$alignment == patterns[i], ]
          coverage_series(plot, rows$n, rows$coverage, colors[i], i, width = 1.85, point_size = 0.52)
        }
      }
    }
    figure_text(0.033, 0.48, "Coverage", srt = 90)
    figure_text(0.513, 0.055, sample_axis)
  })

  with_figure(file.path(figures, "refit.png"), 660, function() {
    refit_colors <- c(figure_gray, figure_blue, figure_ink)
    coverage_legend(c("U-only", "V-only", "Correct model"), refit_colors, nominal)
    candidates <- c("u", "v", "correct")
    for (j in seq_along(overlaps)) {
      left <- c(0.115, 0.575)[j]
      right <- left + 0.36
      rows <- refit[refit$overlap == overlaps[j] & refit$subset == "tie", ]
      ns <- sort(unique(rows$n))
      figure_text((left + right) / 2, 0.855, overlap_labels[j], font = 2)
      plot <- series_plot(ns, nominal, left, right, 0.195, 0.78, show_y_ticks = j == 1L)
      for (i in seq_along(candidates)) {
        coverage <- rows[[paste0("coverage_", candidates[i])]]
        coverage_series(plot, rows$n, coverage, refit_colors[i], i)
      }
    }
    figure_text(0.033, 0.49, "Coverage among near ties", srt = 90)
    figure_text(0.525, 0.07, sample_axis)
  })
}
