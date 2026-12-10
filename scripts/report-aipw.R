report_help <- function() {
  cat("Usage: Rscript --vanilla scripts/compare-aipw.R --report <predictions.csv>",
      "       --output <report.md> --unit <outcome unit>",
      "       --train <YYYY-MM> --holdout <YYYY-MM>",
      "       --model-a '~ predictor' --model-b '~ predictor + another'", "",
      "Write one Markdown table for model A, model B and their paired difference.",
      "Use the months, outcome unit and formulas from the prediction preparation.",
      "The report lists any groups with concentrated weights below the table.",
      sep = "\n")
}

parse_report_options <- function(args) {
  required <- c("--output", "--unit", "--train", "--holdout", "--model-a", "--model-b")
  if (length(args) %% 2L != 0L) stop("give each option a value. See --report --help")
  keys <- args[seq_along(args) %% 2L == 1L]
  values <- args[seq_along(args) %% 2L == 0L]
  bad <- which(!keys %in% required | startsWith(values, "--") | !nzchar(trimws(values)))[1L]
  if (!is.na(bad)) stop("check option ", keys[bad], " and its value. See --report --help")
  duplicate <- anyDuplicated(keys)
  if (duplicate) stop("set ", keys[duplicate], " once")
  missing <- setdiff(required, keys)
  if (length(missing)) stop("supply ", missing[1L], ". See --report --help")
  if (any(grepl("[\r\n]", values[keys != "--output"]))) {
    stop("put each report setting on one line")
  }
  options <- as.list(setNames(values, substring(keys, 3L)))
  month_pattern <- "^[0-9]{4}-(0[1-9]|1[0-2])$"
  if (!all(grepl(month_pattern, c(options$train, options$holdout))) ||
      options$train >= options$holdout) {
    stop("use YYYY-MM for --train and --holdout, with training before holdout")
  }
  for (key in c("model-a", "model-b")) {
    if (!startsWith(trimws(options[[key]]), "~")) stop("use a formula starting with ~ for --", key)
  }
  options
}

markdown_code <- function(value) {
  ticks <- regmatches(value, gregexpr("`+", value))[[1L]]
  fence <- strrep("`", max(c(0L, nchar(ticks))) + 1L)
  if (length(ticks)) value <- paste0(" ", value, " ")
  paste0(fence, value, fence)
}

write_model_report <- function(input, options, comparisons, paired, arms, weight_warnings) {
  path <- options$output
  if (normalizePath(input, mustWork = TRUE) == normalizePath(path, mustWork = FALSE)) {
    stop("choose an --output path different from the input")
  }
  if (dir.exists(path) || !dir.exists(dirname(path))) {
    stop("choose an --output file in an existing directory: ", encodeString(path, quote = "'"))
  }

  model_row <- function(label, stats) {
    sprintf("| %s | %.6g | [%.6g, %.6g] | %.6g |", label, stats["ate"],
            stats["ci_lower"], stats["ci_upper"], stats["mse"])
  }
  lines <- c(
    "# Held-out model comparison", "",
    paste0("- Prediction file: ", markdown_code(gsub("[\r\n]", " ", basename(input)))),
    paste0("- Outcome unit: ", markdown_code(options$unit),
           ". Mean squared prediction error uses squared outcome units."),
    paste("- Training month:", options$train),
    paste("- Holdout month:", options$holdout),
    sprintf("- Holdout rows: %d (%d control, %d treated)",
            paired["n"], arms$control["n"], arms$treated["n"]),
    paste("- Model A formula:", markdown_code(options$`model-a`)),
    paste("- Model B formula:", markdown_code(options$`model-b`)), "",
    "| Model | Estimated effect | Nominal 95% Wald interval | Mean squared prediction error |",
    "| --- | ---: | ---: | ---: |",
    model_row("A", comparisons[, "a"]), model_row("B", comparisons[, "b"]),
    sprintf("| A minus B | %.6g | [%.6g, %.6g] | N/A |", paired["delta_ate"],
            paired["delta_ci_lower"], paired["delta_ci_upper"])
  )
  if (length(weight_warnings)) {
    lines <- c(lines, "", paste0("Concentrated weights in ", paste(weight_warnings, collapse = ", "),
                                 ". Check fitted probabilities and treatment overlap."))
  }
  scratch <- tempfile(tmpdir = dirname(path))
  on.exit(unlink(scratch))
  write_error <- function(...) {
    stop("could not write ", encodeString(path, quote = "'"), ". Check the output path and permissions")
  }
  tryCatch(writeLines(enc2utf8(lines), scratch, useBytes = TRUE),
           error = write_error, warning = write_error)
  if (!suppressWarnings(file.rename(scratch, path))) write_error()
}
