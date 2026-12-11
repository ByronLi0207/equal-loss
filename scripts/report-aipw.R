report_help <- function() {
  cat("Usage: Rscript --vanilla scripts/compare-aipw.R --report <predictions.csv>",
      "       --output <report.md> [--tolerance <difference>]", "",
      "Write one Markdown table for model A, model B and their paired difference.",
      "The report uses the settings saved in the prediction CSV during --prepare.",
      "For a plain prediction CSV, supply --unit, --train, --holdout, --model-a and --model-b.",
      "Set --tolerance in outcome units to judge the paired interval against a symmetric range.",
      "The report lists any groups with concentrated weights below the table.",
      sep = "\n")
}

report_settings <- c("unit", "train", "holdout", "model-a", "model-b")

parse_report_options <- function(args) {
  allowed <- paste0("--", c("output", report_settings, "tolerance"))
  if (length(args) %% 2L != 0L) stop("give each option a value. See --report --help")
  keys <- args[seq_along(args) %% 2L == 1L]
  values <- args[seq_along(args) %% 2L == 0L]
  bad <- which(!keys %in% allowed | startsWith(values, "--") | !nzchar(trimws(values)))[1L]
  if (!is.na(bad)) stop("check option ", keys[bad], " and its value. See --report --help")
  duplicate <- anyDuplicated(keys)
  if (duplicate) stop("set ", keys[duplicate], " once")
  if (!"--output" %in% keys) stop("supply --output. See --report --help")
  if (any(grepl("[\r\n]", values[keys != "--output"]))) {
    stop("put each report setting on one line")
  }
  options <- as.list(setNames(values, substring(keys, 3L)))
  if (!is.null(options$tolerance) && is.na(read_tolerance(options$tolerance))) stop(tolerance_fix)
  options
}

apply_report_settings <- function(options, settings) {
  if (is.null(settings)) {
    missing <- setdiff(report_settings, names(options))
    if (length(missing)) stop("supply --", missing[1L], ". See --report --help")
  } else {
    for (key in intersect(names(options), report_settings)) {
      if (options[[key]] != settings[[key]]) stop("--", key, " conflicts with the saved setting. Omit it or rerun --prepare")
    }
    if (!is.null(settings$tolerance)) {
      if (!is.null(options$tolerance) && read_tolerance(options$tolerance) != read_tolerance(settings$tolerance)) {
        stop("--tolerance conflicts with the saved setting. Omit it or rerun --prepare")
      }
      options$tolerance <- settings$tolerance
    }
    options[report_settings] <- settings[report_settings]
    options$run <- settings
  }
  validate_months(options$train, options$holdout)
  for (key in c("model-a", "model-b")) {
    if (!startsWith(trimws(options[[key]]), "~")) stop("use a formula starting with ~ for --", key)
  }
  options
}

paired_tolerance_note <- function(paired, value) {
  if (is.null(value)) return(NULL)
  tolerance <- read_tolerance(value)
  lower <- paired[["delta_ci_lower"]]
  upper <- paired[["delta_ci_upper"]]
  if (lower >= -tolerance && upper <= tolerance) return("The paired interval is within the tolerance.")
  if (upper < -tolerance || lower > tolerance) return("The paired interval is entirely outside the tolerance.")
  "The paired interval crosses a tolerance boundary."
}

markdown_code <- function(value) {
  ticks <- regmatches(value, gregexpr("`+", value))[[1L]]
  fence <- strrep("`", max(c(0L, nchar(ticks))) + 1L)
  if (length(ticks)) value <- paste0(" ", value, " ")
  paste0(fence, value, fence)
}

write_model_report <- function(input, options, comparisons, paired, arms, weight_warnings, tolerance_note) {
  path <- options$output
  check_output_path(path, input)

  model_row <- function(label, stats) {
    sprintf("| %s | %.6g | [%.6g, %.6g] | %.6g |", label, stats["ate"],
            stats["ci_lower"], stats["ci_upper"], stats["mse"])
  }
  run_context <- character()
  if (!is.null(options$run)) {
    record <- options$run
    roles <- c(id = "ID", date = "date", treatment = "treatment", probability = "probability", outcome = "outcome")
    mapping <- vapply(names(roles), function(key) {
      paste(roles[[key]], markdown_code(record[[key]]))
    }, character(1))
    run_context <- c(paste("- Source CSV:", markdown_code(record$source)),
                     paste("- Campaign ID:", markdown_code(record$`campaign-id`)),
                     paste("- Snapshot date:", record$`snapshot-date`),
                     paste("- Column mapping:", paste(mapping, collapse = ", ")))
    if (length(record$categorical)) {
      predictors <- vapply(record$categorical, markdown_code, character(1))
      run_context <- c(run_context, paste("- Categorical predictors:", paste(predictors, collapse = ", ")))
    }
    run_context <- c(run_context, paste("- Run record version:", run_version))
  }
  tolerance_range <- NULL
  if (!is.null(tolerance_note)) {
    value <- sub("^\\+", "", trimws(options$tolerance))
    lower <- if (read_tolerance(value) == 0) value else paste0("-", value)
    tolerance_range <- paste0("- Tolerance range: [", lower, ", ", value, "]")
  }
  lines <- c(
    "# Held-out model comparison", "",
    paste0("- Prediction file: ", markdown_code(gsub("[\r\n]", " ", basename(input)))),
    run_context,
    paste0("- Outcome unit: ", markdown_code(options$unit),
           ". Mean squared prediction error uses squared outcome units."),
    paste("- Training month:", options$train),
    paste("- Holdout month:", options$holdout),
    sprintf("- Holdout rows: %d (%d control, %d treated)",
            paired["n"], arms$control["n"], arms$treated["n"]),
    paste("- Model A formula:", markdown_code(options$`model-a`)),
    paste("- Model B formula:", markdown_code(options$`model-b`)),
    tolerance_range, "",
    "| Model | Estimated effect | Nominal 95% Wald interval | Mean squared prediction error |",
    "| --- | ---: | ---: | ---: |",
    model_row("A", comparisons[, "a"]), model_row("B", comparisons[, "b"]),
    sprintf("| A minus B | %.6g | [%.6g, %.6g] | N/A |", paired["delta_ate"],
            paired["delta_ci_lower"], paired["delta_ci_upper"])
  )
  if (!is.null(tolerance_note)) lines <- c(lines, "", tolerance_note)
  if (length(weight_warnings)) {
    lines <- c(lines, "", paste0("Concentrated weights in ", paste(weight_warnings, collapse = ", "),
                                 ". Check fitted probabilities and treatment overlap."))
  }
  write_output_lines(lines, path)
}
