figure_ink <- "#292929"
figure_gray <- "#666666"
figure_grid <- "#d9d9d9"
figure_blue <- "#006699"
figure_reference <- "#888888"

figure_text <- function(x, y, label, size = 1, color = figure_ink, font = 1,
                        adj = c(0.5, 0.5), srt = 0) {
  graphics::text(x, y, label, cex = size, col = color, font = font, adj = adj, srt = srt)
}

with_figure <- function(path, height, draw) {
  device <- if (capabilities("aqua")) "quartz" else getOption("bitmapType")
  grDevices::png(path, width = 1600, height = height, res = 144, pointsize = 12,
                 type = device, bg = "white")
  on.exit(grDevices::dev.off())
  graphics::par(family = "sans", mar = rep(0, 4), xaxs = "i", yaxs = "i")
  graphics::plot.new()
  graphics::plot.window(xlim = c(0, 1), ylim = c(0, 1))
  draw()
}
