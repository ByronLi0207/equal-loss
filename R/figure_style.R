# Base R adaptation of the editorial figure template's white page and typefaces.
figure_ink <- "#2a2a2a"
figure_dek <- "#565656"
figure_note <- "#656565"
figure_grid <- "#d9d9d9"
figure_blue <- "#006699"
figure_gray <- "#777777"
figure_light <- "#b3b3b3"
figure_credit <- "ByronLi0207/equal-loss"

figure_typefaces <- function() {
  if (capabilities("aqua")) {
    directories <- c("/System/Library/Fonts/Supplemental", "/Library/Fonts")
    register <- function(alias, files, faces, fallback) {
      available <- vapply(directories, function(directory) all(file.exists(file.path(directory, files))), logical(1))
      if (!any(available)) return(fallback)
      do.call(grDevices::quartzFonts, setNames(list(grDevices::quartzFont(faces)), alias))
      alias
    }
    sans <- register("FigureArial", c("Arial.ttf", "Arial Bold.ttf", "Arial Italic.ttf", "Arial Bold Italic.ttf"),
                     c("ArialMT", "Arial-BoldMT", "Arial-ItalicMT", "Arial-BoldItalicMT"), "sans")
    serif <- register("FigureGeorgia", c("Georgia.ttf", "Georgia Bold.ttf", "Georgia Italic.ttf", "Georgia Bold Italic.ttf"),
                      c("Georgia", "Georgia-Bold", "Georgia-Italic", "Georgia-BoldItalic"), "serif")
    return(list(device = "quartz", sans = sans, serif = serif))
  }

  if (!capabilities("cairo")) {
    return(list(device = getOption("bitmapType"), sans = "sans", serif = "serif"))
  }
  font_match <- Sys.which("fc-match")
  choose <- function(families, fallback) {
    if (!nzchar(font_match)) return(fallback)
    for (family in families) {
      # Fontconfig may return a substitute. Require the named family itself.
      matched <- tryCatch(system2(font_match, c("-f", shQuote("%{family}\\n"), shQuote(family)),
                                  stdout = TRUE, stderr = FALSE),
                          warning = function(w) character(), error = function(e) character())
      names <- trimws(unlist(strsplit(matched, ",", fixed = TRUE)))
      if (family %in% names) return(family)
    }
    fallback
  }
  list(device = "cairo", sans = choose(c("Arial", "Liberation Sans", "DejaVu Sans"), "sans"),
       serif = choose(c("Georgia", "Liberation Serif", "DejaVu Serif"), "serif"))
}

figure_text <- function(x, y, label, size = 1, color = figure_ink, font = 1, adj = c(0, 0.5),
                        family = graphics::par("family")) {
  graphics::text(x, y, label, cex = size, col = color, font = font, adj = adj, family = family, xpd = NA)
}

with_figure <- function(path, height, title, subtitle, note, source, draw,
                        title_size = 2.24, subtitle_size = 1.17, footer_size = 0.95) {
  typefaces <- figure_typefaces()
  grDevices::png(path, width = 1600, height = height, res = 144, pointsize = 12,
                 type = typefaces$device, bg = "white")
  on.exit(grDevices::dev.off())
  graphics::par(family = typefaces$sans, mar = rep(0, 4), xaxs = "i", yaxs = "i", bg = "white")
  graphics::plot.new()
  graphics::plot.window(xlim = c(0, 1), ylim = c(0, 1))
  graphics::segments(0.07, 0.957, 0.93, 0.957, col = figure_ink, lwd = 0.8)
  title_step <- 61 * title_size / 2.24
  for (i in seq_along(title)) {
    figure_text(0.07, 0.927 - (i - 1) * title_step / height, title[i], title_size, font = 2, adj = c(0, 1))
  }
  subtitle_step <- 31 * subtitle_size / 1.17
  for (i in seq_along(subtitle)) {
    figure_text(0.07, 0.927 - (length(title) * title_step + 12 + (i - 1) * subtitle_step) / height,
                subtitle[i], subtitle_size, figure_dek, font = 3, adj = c(0, 1), family = typefaces$serif)
  }
  draw()
  footer_scale <- footer_size / 0.95
  figure_text(0.07, 0.027 + 94 * footer_scale / height, note, footer_size, figure_note, adj = c(0, 1))
  figure_text(0.07, 0.027 + 66 * footer_scale / height, paste("Source:", source), footer_size, figure_note, adj = c(0, 1))
  figure_text(0.07, 0.027 + 32 * footer_scale / height, figure_credit, 0.88 * footer_scale, font = 2, adj = c(0, 1))
  graphics::segments(0.07, 0.027, 0.93, 0.027, col = figure_ink, lwd = 0.8)
}
