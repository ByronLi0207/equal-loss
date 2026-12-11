batch_fields <- c("prediction_csv", "run_record")

read_batch_file <- function(path, line, column, output, read) {
  label <- encodeString(path, quote = "'")
  tryCatch({
    check_output_path(output, path)
    read(path)
  }, error = function(error) {
    message <- conditionMessage(error)
    if (startsWith(message, "cannot read CSV file ")) {
      message <- paste0(message, ". Check the path in the list and use the original CSV")
    }
    if (!grepl(label, message, fixed = TRUE)) message <- paste0(label, ": ", message)
    csv_error(line, encodeString(column, quote = "'"), message)
  })
}

batch_entry <- function(paths, line, output) {
  run <- read_batch_file(paths[["run_record"]], line, "run_record", output, read_run_record)
  read_batch_file(paths[["prediction_csv"]], line, "prediction_csv", output, function(path) {
    data <- read_predictions(path, run)
    a <- comparison_statistics(data, "a")
    b <- comparison_statistics(data, "b")
    paired <- paired_statistics(data)
    tolerance <- if (!is.null(run$tolerance)) read_tolerance(run$tolerance)
    weights <- weight_concentration_groups(list(control = arm_statistics(data, 0),
                                                treated = arm_statistics(data, 1)))
    row <- data.frame(
      "Campaign ID" = run$`campaign-id`, "Holdout month" = run$holdout,
      "Outcome unit" = run$unit, "Holdout rows" = paired[["n"]],
      "Model A effect" = a[["ate"]], "Model B effect" = b[["ate"]],
      "A minus B" = paired[["delta_ate"]], "95% interval lower" = paired[["delta_ci_lower"]],
      "95% interval upper" = paired[["delta_ci_upper"]],
      "Tolerance" = if (is.null(tolerance)) "Not set" else run$tolerance,
      "Tolerance decision" = paired_tolerance_decision(paired, tolerance),
      check.names = FALSE
    )
    list(row = row, weights = weights)
  })
}

markdown_cell <- function(value) {
  for (special in c("&", "\\", "<", ">", "|", "`", "*", "_", "[", "]", "~")) {
    value <- gsub(special, paste0("&#", utf8ToInt(special), ";"), value, fixed = TRUE)
  }
  value
}

batch_markdown <- function(summary, input, conclusion, weights) {
  settings <- c("Holdout month", "Outcome unit", "Tolerance")
  common <- settings[vapply(summary[settings], function(values) length(unique(values)) == 1L, logical(1))]
  context <- vapply(common, function(label) {
    paste0("- ", label, ": ", markdown_cell(summary[[label]][1L]))
  }, character(1))
  bounds <- c("95% interval lower", "95% interval upper")
  intervals <- vapply(seq_len(nrow(summary)), function(i) {
    paired <- c(delta_ci_lower = summary[[bounds[1L]]][i], delta_ci_upper = summary[[bounds[2L]]][i])
    tolerance <- if (summary$Tolerance[i] != "Not set") read_tolerance(summary$Tolerance[i])
    format_paired_interval(paired, tolerance)
  }, character(1))
  summary[[bounds[1L]]] <- intervals
  names(summary)[match(bounds[1L], names(summary))] <- "95% interval for A minus B"
  table <- summary[setdiff(names(summary), c(common, bounds[2L]))]
  cells <- lapply(table, function(column) {
    if (is.numeric(column)) sprintf("%.6g", column) else markdown_cell(column)
  })
  cells[["95% interval for A minus B"]] <- intervals
  row <- function(values) paste0("| ", paste(values, collapse = " | "), " |")
  lines <- c("# Campaign comparison", "", conclusion, "",
             paste0("- Campaign list: ", markdown_cell(gsub("[\r\n]", " ", basename(input)))), context,
             "- Intervals are nominal 95% Wald intervals for A minus B.",
             "- Each tolerance applies on both sides of zero.", "",
             row(names(table)), row(ifelse(vapply(table, is.numeric, logical(1)), "---:", "---")),
             paste0("| ", do.call(paste, c(unname(cells), sep = " | ")), " |"))
  flagged <- which(lengths(weights) > 0L)
  if (length(flagged)) {
    campaign <- markdown_cell(summary[["Campaign ID"]][flagged])
    month <- summary[["Holdout month"]][flagged]
    groups <- vapply(weights[flagged], paste, character(1), collapse = ", ")
    lines <- c(lines, "", "## Concentrated weights", "", sprintf("- %s (%s): %s.", campaign, month, groups),
               "", "Check treatment overlap for these campaign runs.")
  }
  lines
}

batch_command <- function(args) {
  if (identical(args, "--help")) {
    cat(sub("^ +", "Usage: ", batch_usage), "",
        "Use a CSV with prediction_csv and run_record columns. Paths are relative to the list file.",
        "Write one row per campaign and holdout month. CSV is the default format.",
        "Set --format markdown to write a Markdown table instead.", sep = "\n")
    return(0L)
  }
  if (!length(args) || startsWith(args[1L], "--")) {
    cat("Supply a campaign list CSV. See --batch --help.\n", file = stderr())
    return(2L)
  }
  input <- args[1L]
  tryCatch({
    options <- parse_prediction_output_options(args[-1L], "--batch", c("--output", "--format"))
    format <- if (is.null(options$format)) "csv" else options$format
    if (!format %in% c("csv", "markdown")) stop("use csv or markdown for --format")
    check_output_path(options$output, input)
    list_table <- read_csv_table(input, batch_fields, min_rows = 1L)
    paths <- list_table$data[, match(batch_fields, list_table$header), drop = FALSE]
    lines <- list_table$lines[-1L]
    source(file.path(script_root(), "R", "fixed.R"))
    entries <- lapply(seq_along(lines), function(i) {
      files <- setNames(field_values(paths[i, ], preserve_quoted_spaces = TRUE), batch_fields)
      blank <- which(!nzchar(trimws(files)))[1L]
      if (!is.na(blank)) {
        csv_error(lines[i], encodeString(batch_fields[blank], quote = "'"), "supply a path to the saved CSV")
      }
      # Unix file paths are bytes, even when R is running in the C locale.
      if (.Platform$OS.type == "unix" && !l10n_info()[["UTF-8"]]) {
        Encoding(files) <- "unknown"
      }
      relative <- !grepl("^(?:[/~]|[A-Za-z]:[/\\\\]|\\\\\\\\)", files, perl = TRUE)
      files[relative] <- file.path(dirname(input), files[relative])
      batch_entry(setNames(path.expand(files), batch_fields), lines[i], options$output)
    })
    summary <- do.call(rbind, lapply(entries, `[[`, "row"))
    duplicate <- anyDuplicated(summary[c("Campaign ID", "Holdout month")])
    if (duplicate) {
      csv_error(lines[duplicate], "'run_record'",
                "duplicate campaign ID and holdout month. List each campaign and month once")
    }
    decisions <- c("Within tolerance" = "within tolerance", "Outside tolerance" = "outside tolerance",
                   "Crosses tolerance boundary" = "crossing a tolerance boundary",
                   "No tolerance set" = "without a tolerance")
    counts <- table(factor(summary[["Tolerance decision"]], levels = names(decisions)))
    present <- counts > 0L
    conclusion <- sprintf("Compared %d %s (%s).", nrow(summary),
                          if (nrow(summary) == 1L) "campaign" else "campaigns",
                          paste(counts[present], decisions[present], collapse = ", "))
    if (format == "markdown") {
      output <- batch_markdown(summary, input, conclusion, lapply(entries, `[[`, "weights"))
    } else {
      output <- csv_output_lines(summary)
      output[1L] <- paste0("\ufeff", output[1L])
    }
    write_output_lines(output, options$output)
    cat(conclusion, "\n", sep = "")
    cat("Wrote ", options$output, ".\n", sep = "")
    for (i in seq_along(entries)) {
      groups <- entries[[i]]$weights
      if (length(groups)) {
        cat(sprintf("Warning: campaign %s, %s: concentrated weights in %s. Check treatment overlap.\n",
                    encodeString(summary[["Campaign ID"]][i], quote = "'"), summary[["Holdout month"]][i],
                    paste(groups, collapse = ", ")), file = stderr())
      }
    }
    0L
  }, error = function(error) {
    message <- conditionMessage(error)
    if (!startsWith(message, "cannot read CSV file ")) {
      message <- paste0(encodeString(input, quote = "'"), ": ", message)
    }
    cat("Error: ", message, "\n", sep = "", file = stderr())
    1L
  })
}
