report_help <- function() {
  cat("Usage: Rscript --vanilla scripts/compare-aipw.R --report <predictions.csv>",
      "       --output <report.md> [--run-record <settings.csv>] [--tolerance <difference>]", "",
      "Write one Markdown table for model A, model B and their paired difference.",
      "Use --run-record for the settings saved in a separate file during --prepare.",
      "If the prediction CSV contains settings, the report uses them directly.",
      "Without saved settings, supply --unit, --train, --holdout, --model-a and --model-b.",
      "Set --tolerance in outcome units to judge the paired interval against a symmetric range.",
      "The report lists any groups with concentrated weights below the table.",
      sep = "\n")
}

report_settings <- c("unit", "train", "holdout", "model-a", "model-b")

parse_report_options <- function(args) {
  allowed <- paste0("--", c("output", report_settings, "tolerance", "run-record"))
  options <- parse_prediction_output_options(args, "--report", allowed)
  if (any(grepl("[\r\n]", options[setdiff(names(options), c("output", "run-record"))]))) {
    stop("put each report setting on one line")
  }
  if (!is.null(options$tolerance) && is.na(read_tolerance(options$tolerance))) stop(tolerance_fix)
  options
}

read_run_record <- function(path) {
  tryCatch({
    lines <- read_csv_lines(path)
    numbers <- which(nzchar(trimws(lines)))
    if (!length(numbers)) csv_error(1L, 1L, "expected a run record header. Use the original --run-record CSV")
    first <- numbers[1L]
    header <- field_values(csv_fields(lines[first], first)[[1L]])
    if (!identical(tolower(header), c("setting", "value"))) {
      csv_error(first, "1 and 2", "expected Setting and Value. Use the original --run-record CSV")
    }
    read_run_settings(lines[numbers[-1L]], numbers[-1L], sidecar = TRUE)
  }, error = function(error) {
    message <- conditionMessage(error)
    if (!startsWith(message, "cannot read CSV file ")) {
      message <- paste0(encodeString(path, quote = "'"), ": ", message)
    }
    stop(message, call. = FALSE)
  })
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

paired_tolerance_note <- function(paired, tolerance) {
  if (is.null(tolerance)) return(NULL)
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

write_model_report <- function(input, options, comparisons, paired, arms, weight_warnings,
                               tolerance_note, paired_interval) {
  path <- options$output
  check_output_path(path, input)
  separate_record <- !is.null(options$`run-record`)
  if (separate_record) check_output_path(path, options$`run-record`)

  model_row <- function(label, stats) {
    sprintf("| %s | %.6g | [%.6g, %.6g] | %.6g |", label, stats["ate"],
            stats["ci_lower"], stats["ci_upper"], stats["mse"])
  }
  run_context <- character()
  column_context <- character()
  if (!is.null(options$run)) {
    record <- options$run
    roles <- c(id = "ID", date = "date", treatment = "treatment", probability = "probability", outcome = "outcome")
    mapping <- vapply(names(roles), function(key) {
      paste(roles[[key]], markdown_code(record[[key]]))
    }, character(1))
    run_context <- c(paste("- Source CSV:", markdown_code(record$source)),
                     paste("- Campaign ID:", markdown_code(record$`campaign-id`)),
                     paste("- Snapshot date:", record$`snapshot-date`))
    column_context <- paste("- Column mapping:", paste(mapping, collapse = ", "))
    if (length(record$categorical)) {
      predictors <- vapply(record$categorical, markdown_code, character(1))
      column_context <- c(column_context, paste("- Categorical predictors:", paste(predictors, collapse = ", ")))
    }
    if (!separate_record) {
      run_context <- c(run_context, column_context, paste("- Run record version:", run_version))
      column_context <- character()
    }
  }
  tolerance_range <- NULL
  if (!is.null(tolerance_note)) {
    value <- sub("^\\+", "", trimws(options$tolerance))
    lower <- if (read_tolerance(value) == 0) value else paste0("-", value)
    tolerance_range <- paste0("- Tolerance range: [", lower, ", ", value, "]")
  }
  lines <- c(
    "# Held-out model comparison", "",
    if (separate_record) c(paired_conclusion(paired, tolerance_note), ""),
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
    sprintf("| A minus B | %.6g | %s | N/A |", paired["delta_ate"], paired_interval)
  )
  if (!separate_record && !is.null(tolerance_note)) lines <- c(lines, "", tolerance_note)
  if (length(weight_warnings)) {
    lines <- c(lines, "", paste0("Concentrated weights in ", paste(weight_warnings, collapse = ", "),
                                 ". Check fitted probabilities and treatment overlap."))
  }
  if (length(column_context)) lines <- c(lines, "", column_context)
  write_output_lines(lines, path)
}
