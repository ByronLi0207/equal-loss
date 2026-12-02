palette <- c(cancelling = "#08745E", partial = "#805817", reinforcing = "#C04B27",
             u = "#08745E", v = "#C04B27", correct = "#233D8E")
ink <- "#172E28"
muted <- "#465C54"
grid_color <- "#DDE8E2"

with_png <- function(path, width, height, draw) {
  device <- if (Sys.info()[["sysname"]] == "Darwin") "quartz" else "cairo"
  grDevices::png(path, width = width, height = height, res = 140,
                 pointsize = 12, type = device, bg = "#F6FAF7")
  on.exit(grDevices::dev.off())
  graphics::par(family = "sans", col = ink, col.axis = muted, col.lab = ink,
                mgp = c(2.4, .58, 0), xaxs = "i", yaxs = "i", tcl = -.24, las = 1)
  draw()
}

coverage_axes <- function(sizes, nominal, labels = sizes, ylabel = TRUE, compact = FALSE) {
  graphics::plot.new()
  x <- log2(sizes)
  graphics::plot.window(xlim = c(min(x) - .10, max(x) + .14), ylim = c(-.03, 1.055))
  ticks <- seq(0, 1, by = .25)
  graphics::abline(h = ticks, col = grid_color)
  graphics::abline(h = nominal, col = muted, lty = 3, lwd = 1.6)
  graphics::axis(1, at = log2(labels), labels = format(labels, big.mark = ","),
                 col = grid_color, cex.axis = if (compact) .70 else .85)
  graphics::axis(2, at = ticks, labels = if (ylabel) paste0(100 * ticks, "%") else FALSE,
                 col = grid_color, cex.axis = if (compact) .70 else .85)
}

coverage_line <- function(n, coverage, style, name, width = 2.5) {
  order <- order(n)
  graphics::lines(log2(n[order]), coverage[order], col = palette[[name]], lwd = width, lty = style)
  graphics::points(log2(n[order]), coverage[order], col = palette[[name]], pch = c(16, 17, 15)[style], cex = .64)
}

make_figures <- function(validation, figures) {
  read <- function(name) utils::read.csv(file.path(validation, paste0(name, ".csv")))
  fixed <- read("fixed_coverage")
  pairs <- read("fixed_pairs")
  strata <- read("fixed_strata")
  refit <- read("refit_summary")
  sizes <- sort(unique(fixed$n))
  nominal <- fixed$nominal_coverage[1L]
  patterns <- c("cancelling", "partial", "reinforcing")
  patterns_text <- c("Cancelling", "Partial", "Reinforcing")
  same_design <- with(fixed, overlap == "good" & rate == "fixed")
  baseline <- fixed[same_design & fixed$n == 4000 & fixed$alignment == "cancelling", ]
  aligned <- fixed[same_design & fixed$n == 4000 & fixed$alignment == "reinforcing", ]
  pair <- subset(pairs, overlap == "good" & rate == "fixed" & n == 4000 & comparison == "reinforcing")
  signs <- subset(strata, overlap == "good" & rate == "fixed" & n == 4000)

  with_png(file.path(figures, "equal-loss.png"), 1510, 680, function() {
    graphics::layout(matrix(1:2, nrow = 1L), widths = c(1.48, 1))
    graphics::par(oma = c(2.7, .6, 3.2, .6), mar = c(3.7, 4.3, 3.55, 1.15))
    coverage_axes(sizes, nominal)
    graphics::rect(log2(baseline$n) - .13, -.03, log2(baseline$n) + .13, 1.055,
                   col = grDevices::adjustcolor("#83B99F", .22), border = NA)
    for (i in c(2, 1, 3)) {
      rows <- fixed[same_design & fixed$alignment == patterns[i], ]
      coverage_line(rows$n, rows$coverage, i, patterns[i])
    }
    graphics::title(main = "Coverage of the AIPW interval", xlab = "Sample size", col.main = ink, adj = 0, cex.main = 1.14)
    graphics::legend("bottomleft", inset = c(.02, .10), legend = patterns_text,
                     col = palette[patterns], lty = 1:3, lwd = 2.5, pch = c(16, 17, 15),
                     bty = "n", text.col = ink, cex = .84)
    graphics::text(log2(baseline$n), 1.02, sprintf("%.2f%%", 100 * baseline$coverage), col = palette[1L], cex = .78)
    graphics::text(log2(aligned$n), .095, sprintf("%.2f%%", 100 * aligned$coverage), col = palette[3L], cex = .78)

    graphics::par(mar = c(3.7, 3.8, 3.55, 1.85))
    cap <- max(abs(signs$bias)) * 1.43
    graphics::plot.new()
    graphics::plot.window(xlim = c(-cap, cap), ylim = c(.45, 4.74))
    graphics::abline(v = pretty(c(-cap, cap)), col = grid_color)
    graphics::abline(v = 0, col = muted, lwd = 1.35)
    for (i in 1:4) {
      stratum <- LETTERS[i]
      y <- 5 - i
      for (pattern in c("cancelling", "reinforcing")) {
        value <- signs$bias[signs$stratum == stratum & signs$alignment == pattern]
        dy <- if (pattern == "cancelling") .1 else -.1
        graphics::rect(min(0, value), y + dy - .065, max(0, value), y + dy + .065,
                       col = palette[[pattern]], border = NA)
      }
    }
    graphics::axis(1, col = grid_color, cex.axis = .85)
    graphics::axis(2, at = 4:1, labels = LETTERS[1:4], tick = FALSE, cex.axis = .90)
    graphics::title(main = "Signed contribution by stratum", xlab = "Bias contribution (outcome units)",
                    col.main = ink, adj = 0, cex.main = 1.14)
    graphics::legend("top", legend = c("Cancelling", "Reinforcing"), fill = palette[c(1, 3)],
                     border = NA, bty = "n", horiz = TRUE, text.col = ink, cex = .82)
    graphics::mtext("Same prediction loss, different ATE coverage", 3, line = 1.2, outer = TRUE,
                   adj = .012, col = ink, cex = 1.45, font = 2)
    graphics::mtext(sprintf("Fixed models   |   %s paired repetitions per size   |   n = %s: %.2f pp gap (MCSE %.2f pp)",
                           format(pair$replicates, big.mark = ","), format(baseline$n, big.mark = ","),
                           100 * pair$coverage_diff, 100 * pair$paired_mcse),
                   1, line = .75, outer = TRUE, adj = .015, col = muted, cex = .90)
  })

  with_png(file.path(figures, "rate-grid.png"), 1700, 925, function() {
    graphics::par(mfrow = c(2, 4), oma = c(3.7, 1.4, 3, .8), mar = c(2.1, 3.3, 2.25, .95))
    for (overlap in c("good", "weak")) {
      for (rate in c("fixed", "faster", "critical", "slower")) {
        coverage_axes(sizes, nominal, labels = sizes[c(1L, 3L, length(sizes))],
                      ylabel = rate == "fixed", compact = TRUE)
        for (i in c(2, 1, 3)) {
          select <- fixed$overlap == overlap & fixed$rate == rate & fixed$alignment == patterns[i]
          coverage_line(fixed$n[select], fixed$coverage[select], i, patterns[i], width = 2)
        }
        graphics::title(main = paste(tools::toTitleCase(overlap), tools::toTitleCase(rate), sep = " / "),
                        col.main = ink, cex.main = .94)
      }
    }
    graphics::mtext("Coverage across overlap and nuisance-error regimes", 3, line = 1.05,
                   outer = TRUE, adj = 0, col = ink, font = 2, cex = 1.46)
    graphics::mtext("Green solid: cancelling    |    Gold dashed: partial    |    Orange dotted: reinforcing    |    Gray reference: nominal", 1,
                   line = 2.0, outer = TRUE, adj = 0, col = muted, cex = .84)
  })

  with_png(file.path(figures, "refit.png"), 1510, 665, function() {
    graphics::par(mfrow = c(1, 2), oma = c(3.4, 1.1, 3.2, .5), mar = c(3.8, 4.2, 2.4, 1.5))
    for (overlap in c("good", "weak")) {
      rows <- refit[refit$overlap == overlap & refit$subset == "tie", ]
      ns <- sort(unique(rows$n))
      coverage_axes(ns, nominal)
      for (i in 1:3) {
        candidate <- c("u", "v", "correct")[i]
        coverage_line(rows$n, rows[[paste0("coverage_", candidate)]], i, candidate)
      }
      graphics::title(main = paste(tools::toTitleCase(overlap), "overlap"), xlab = "Estimation sample size",
                      col.main = ink, cex.main = 1.08)
      if (overlap == "good") {
        graphics::legend("bottomleft", inset = c(.05, .1), legend = c("U-only", "V-only", "Correctly specified"),
                         col = palette[c("u", "v", "correct")], lty = 1:3, lwd = 2.5,
                         pch = c(16, 17, 15), bty = "n", text.col = ink, cex = .88)
      }
    }
    graphics::mtext("The gap survives refitting in the calibrated design", 3, line = 1.05,
                   outer = TRUE, adj = .02, col = ink, font = 2, cex = 1.40)
    graphics::mtext("Coverage conditional on the U-only and V-only validation losses falling within the declared tolerances.",
                   1, line = 1.1, outer = TRUE, adj = .02, col = muted, cex = .88)
  })
}
