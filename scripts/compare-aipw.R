csv_error <- function(line, column, message) {
  label <- if (length(column) == 1L) "column" else "columns"
  stop(sprintf("line %d, %s %s: %s", line, label, paste(column, collapse = ", "), message),
       call. = FALSE)
}

read_csv_lines <- function(path) {
  unreadable <- function(condition) {
    stop("cannot read CSV file ", encodeString(path, quote = "'"), call. = FALSE)
  }
  bytes <- tryCatch(readBin(path, "raw", n = file.size(path)),
                    error = unreadable, warning = unreadable)
  nul <- grepRaw(as.raw(0), bytes, fixed = TRUE)[1L]
  if (!is.na(nul)) {
    breaks <- which(bytes[seq_len(nul - 1L)] == as.raw(10))
    csv_error(length(breaks) + 1L, paste(nul - max(c(0L, breaks)), "(byte)"),
              "unexpected NUL byte")
  }
  if (identical(head(bytes, 3L), as.raw(c(0xef, 0xbb, 0xbf)))) bytes <- bytes[-(1:3)]
  lines <- strsplit(rawToChar(bytes), "\n", fixed = TRUE, useBytes = TRUE)[[1L]]
  lines <- sub("\r$", "", lines, useBytes = TRUE)
  Encoding(lines) <- "UTF-8"
  bad <- which(!validUTF8(lines))[1L]
  if (!is.na(bad)) {
    fields <- csv_fields(lines[bad], bad, use_bytes = TRUE)[[1L]]
    column <- which(!validUTF8(fields))[1L]
    csv_error(bad, column, "invalid UTF-8. Save the CSV as UTF-8")
  }
  lines
}

csv_fields <- function(lines, line_numbers, use_bytes = FALSE) {
  # Keep final empty fields and let the quote-aware pattern consume a delimiter.
  records <- paste0(lines, ",")
  has_quotes <- grepl('"', lines, fixed = TRUE, useBytes = use_bytes)
  fields <- vector("list", length(lines))
  fields[!has_quotes] <- strsplit(records[!has_quotes], ",", fixed = TRUE, useBytes = use_bytes)
  if (!any(has_quotes)) return(fields)

  records <- records[has_quotes]
  line_numbers <- line_numbers[has_quotes]
  index_type <- if (use_bytes) "bytes" else "chars"
  pattern <- '\\G(?:[ \t]*"(?:[^"]++|"")*+"[ \t]*|[^",]*),'
  matches <- gregexpr(pattern, records, perl = TRUE, useBytes = use_bytes)
  consumed <- vapply(matches, function(match) sum(pmax(0L, attr(match, "match.length"))), integer(1))
  bad <- which(consumed != nchar(records, type = index_type))[1L]
  if (!is.na(bad)) {
    csv_error(line_numbers[bad], sum(matches[[bad]] > 0L) + 1L,
              "malformed CSV field. Use double quotes around values with commas and double any internal quotes")
  }
  fields[has_quotes] <- lapply(regmatches(records, matches), function(record) {
    substr(record, 1L, nchar(record, type = index_type) - 1L)
  })
  fields
}

field_values <- function(fields, preserve_quoted_spaces = FALSE) {
  values <- trimws(fields)
  quoted <- startsWith(values, '"')
  values[quoted] <- gsub('""', '"',
                        substring(values[quoted], 2L, nchar(values[quoted]) - 1L),
                        fixed = TRUE)
  if (!preserve_quoted_spaces) values[quoted] <- trimws(values[quoted])
  values
}

numeric_column <- function(fields, name, line_numbers, role = name) {
  values <- field_values(fields)
  column <- encodeString(name, quote = "'")
  pattern <- "^[+-]?(?:[0-9]+(?:\\.[0-9]*)?|[0-9]{1,3}(?:,[0-9]{3})+(?:\\.[0-9]*)?|\\.[0-9]+)(?:[eE][+-]?[0-9]+)?$"
  numbers <- suppressWarnings(as.numeric(gsub(",", "", values, fixed = TRUE)))
  bad <- which(!grepl(pattern, values, perl = TRUE) | !is.finite(numbers))[1L]
  if (!is.na(bad)) {
    if (toupper(values[bad]) %in% c("", "NA", "N/A", "#N/A", "NULL")) {
      replacement <- switch(role, y = "the observed outcome", a = "the recorded treatment (0 or 1)",
                            q = "a fitted probability strictly between 0 and 1",
                            assignment_probability = "the assignment probability strictly between 0 and 1",
                            predictor = "a numeric predictor", "the fitted outcome")
      csv_error(line_numbers[bad], column, paste("missing value. Supply", replacement))
    }
    csv_error(line_numbers[bad], column,
              "expected a finite number. Use a decimal point and quote numbers with thousands separators")
  }
  zero <- which(numbers == 0)
  bad <- zero[which(grepl("^[^eE]*[1-9]", values[zero]))[1L]]
  if (!is.na(bad)) {
    csv_error(line_numbers[bad], column, "value is outside the finite numeric range. Check the exponent")
  }
  if (role == "a") {
    bad <- which(!numbers %in% 0:1)[1L]
    if (!is.na(bad)) csv_error(line_numbers[bad], column, "expected 0 or 1")
  }
  if (role %in% c("q", "assignment_probability")) {
    bad <- which(numbers <= 0 | numbers >= 1)[1L]
    if (!is.na(bad)) csv_error(line_numbers[bad], column, "expected a probability strictly between 0 and 1")
  }
  numbers
}

run_labels <- c(source = "Source CSV", `campaign-id` = "Campaign ID", `snapshot-date` = "Snapshot date",
                id = "ID column", date = "Date column", treatment = "Treatment column",
                probability = "Probability column", outcome = "Outcome column",
                categorical = "Categorical column", unit = "Outcome unit", train = "Training month",
                holdout = "Holdout month", `model-a` = "Model A formula", `model-b` = "Model B formula",
                tolerance = "Tolerance")
run_version <- "1"
prediction_fields <- c(y = "Observed outcome", a = "Treatment assigned", q = "Assignment probability",
                       m0_a = "Model A control prediction", m1_a = "Model A treatment prediction",
                       m0_b = "Model B control prediction", m1_b = "Model B treatment prediction")

valid_snapshot <- function(value) {
  grepl("^[0-9]{4}-[0-9]{2}-[0-9]{2}$", value) &&
    !is.na(as.Date(value, format = "%Y-%m-%d"))
}

month_pattern <- "^[0-9]{4}-(0[1-9]|1[0-2])$"

read_tolerance <- function(value) {
  number <- suppressWarnings(as.numeric(value))
  if (!grepl("^[+]?(?:[0-9]+(?:\\.[0-9]*)?|\\.[0-9]+)(?:[eE][+-]?[0-9]+)?$", trimws(value), perl = TRUE) ||
      !is.finite(number) || (number == 0 && grepl("^[^eE]*[1-9]", value))) return(NA_real_)
  number
}

tolerance_fix <- "use a finite nonnegative tolerance in outcome units with a decimal point"

read_run_settings <- function(lines, numbers) {
  fields <- csv_fields(lines, numbers)
  settings <- list(categorical = character())
  for (i in seq_along(fields)) {
    values <- field_values(fields[[i]], preserve_quoted_spaces = TRUE)
    if (length(values) != 8L || any(nzchar(values[3:8]))) {
      csv_error(numbers[i], 1L, "expected one saved setting and its value. Use the original --prepare CSV")
    }
    label <- values[1L]
    key <- names(run_labels)[match(label, run_labels)]
    if (is.na(key)) csv_error(numbers[i], 1L, "unknown saved setting. Use the original --prepare CSV")
    if (key != "categorical" && !is.null(settings[[key]])) {
      csv_error(numbers[i], 1L, "duplicate saved setting. Use the original --prepare CSV")
    }
    value <- values[2L]
    if (!nzchar(trimws(value))) csv_error(numbers[i], 2L, paste("supply a value for", label))
    if (key == "snapshot-date" && !valid_snapshot(value)) {
      csv_error(numbers[i], 2L, "use a valid snapshot date in YYYY-MM-DD format")
    }
    if (key %in% c("train", "holdout") && !grepl(month_pattern, value)) {
      csv_error(numbers[i], 2L, paste("use YYYY-MM for", label))
    }
    if (key %in% c("model-a", "model-b") && !startsWith(trimws(value), "~")) {
      csv_error(numbers[i], 2L, paste("use a formula starting with ~ for", label))
    }
    if (key == "tolerance" && is.na(read_tolerance(value))) csv_error(numbers[i], 2L, tolerance_fix)
    settings[[key]] <- c(settings[[key]], value)
  }
  missing <- setdiff(names(run_labels), c(names(settings), "tolerance"))
  if (length(missing)) {
    csv_error(tail(numbers, 1L) + 1L, 1L,
              paste0("missing saved setting '", run_labels[[missing[1L]]], "'. Use the original --prepare CSV"))
  }
  if (settings$train >= settings$holdout) {
    holdout_row <- which(vapply(fields, function(row) field_values(row[1L]) == run_labels[["holdout"]], logical(1)))
    csv_error(numbers[holdout_row], 2L, "use a holdout month after the training month")
  }
  settings
}

read_csv_table <- function(path, required, allow_run = FALSE) {
  lines <- read_csv_lines(path)
  line_numbers <- which(nzchar(trimws(lines)))
  if (!length(line_numbers)) csv_error(1L, 1L, "expected a CSV header")
  settings <- NULL
  first <- line_numbers[1L]
  if (allow_run && grepl("^Equal-loss run,[^,]*,,,,,,$", lines[first])) {
    if (lines[first] != paste0("Equal-loss run,", run_version, ",,,,,,")) {
      csv_error(first, 2L, "unsupported run record version. Use a compatible version of equal-loss")
    }
    separator <- which(seq_along(lines) > first & !nzchar(trimws(lines)))[1L]
    if (is.na(separator) || separator == first + 1L) {
      csv_error(first + 1L, 1L, "expected saved settings followed by a blank line. Use the original --prepare CSV")
    }
    numbers <- seq.int(first + 1L, separator - 1L)
    settings <- read_run_settings(lines[numbers], numbers)
    line_numbers <- line_numbers[line_numbers > separator]
    if (!length(line_numbers)) csv_error(separator + 1L, 1L, "expected a prediction header")
    required <- c(settings$id, unname(prediction_fields))
  }
  header_line <- line_numbers[1L]
  # Delimiters inside quoted column names do not indicate the export format.
  unquoted_header <- gsub('"(?:[^"]++|"")*+"', "", lines[header_line], perl = TRUE)
  if (grepl(";", unquoted_header, fixed = TRUE) && !grepl(",", unquoted_header, fixed = TRUE)) {
    stop(sprintf(paste("The header at line %d uses semicolons as separators.",
                       "Re-export as a comma-separated CSV with a period as the decimal mark."),
                 header_line), call. = FALSE)
  }
  fields <- csv_fields(lines[line_numbers], line_numbers)
  labels <- field_values(fields[[1L]])
  header <- tolower(labels)
  unnamed <- !nzchar(header)
  # Base R write.csv() uses an empty quoted header for its leading row names.
  if (trimws(fields[[1L]][1L]) == '""') unnamed[1L] <- FALSE
  blank <- which(unnamed)[1L]
  if (!is.na(blank)) csv_error(header_line, blank, "expected a column name")
  duplicate <- anyDuplicated(header)
  if (duplicate) csv_error(header_line, duplicate, "duplicate column name")
  required_keys <- tolower(required)
  missing <- required[match(setdiff(required_keys, header), required_keys)]
  if (length(missing)) {
    problem <- if (length(missing) == 1L) "required column is missing." else "required columns are missing."
    csv_error(header_line, encodeString(missing, quote = "'"),
              paste(problem, "Add the missing columns or rename existing headers to match."))
  }
  width <- lengths(fields)
  bad <- which(width != length(header))[1L]
  if (!is.na(bad)) {
    csv_error(line_numbers[bad], min(width[bad], length(header)) + 1L,
              sprintf("expected %d fields, found %d", length(header), width[bad]))
  }
  n_rows <- length(fields) - 1L
  if (n_rows < 2L) {
    stop(sprintf(paste("header at line %d: expected at least two data rows, found %d.",
                       "Add data rows below the header."),
                 header_line, n_rows), call. = FALSE)
  }
  data <- matrix(unlist(fields[-1L], use.names = FALSE), ncol = length(header), byrow = TRUE)
  list(data = data, header = header, labels = labels, lines = line_numbers, settings = settings)
}

read_predictions <- function(path) {
  required <- names(prediction_fields)
  table <- read_csv_table(path, required, allow_run = TRUE)
  columns <- if (is.null(table$settings)) required else tolower(prediction_fields)
  line_numbers <- table$lines
  predictions <- setNames(lapply(seq_along(required), function(i) {
    index <- match(columns[i], table$header)
    label <- if (is.null(table$settings)) required[i] else table$labels[index]
    numeric_column(table$data[, index], label, line_numbers[-1L], role = required[i])
  }), required)
  if (!all(0:1 %in% predictions$a)) {
    stop("column 'a': include at least one control row (0) and one treated row (1)", call. = FALSE)
  }
  attr(predictions, "line_numbers") <- line_numbers[-1L]
  attr(predictions, "run_settings") <- table$settings
  predictions
}

comparison_scores <- function(data, candidate) {
  m0 <- data[[paste0("m0_", candidate)]]
  m1 <- data[[paste0("m1_", candidate)]]
  tryCatch(aipw_score(data$y, data$a, data$q, m0, m1),
           aipw_score_range_error = function(error) {
             line <- attr(data, "line_numbers")[error$row]
             stop(sprintf(paste("line %d, columns 'y', 'q', 'm0_%s', 'm1_%s': AIPW score exceeds",
                                "the finite numeric range. Check the propensity and outcome scale."),
                          line, candidate, candidate), call. = FALSE)
           })
}

score_standard_error <- function(scores) {
  spread <- stats::sd(scores)
  score_scale <- 1
  if (!is.finite(spread) || spread < sqrt(.Machine$double.xmin)) {
    magnitude <- max(abs(scores))
    if (magnitude > 0) {
      # Power-of-two scaling preserves differences between nearby scores.
      score_scale <- 2^min(floor(log2(magnitude)), .Machine$double.max.exp - 1L)
      scaled <- scores / score_scale
      spread <- stats::sd(scaled - scaled[1L])
    }
  }
  (spread / sqrt(length(scores))) * score_scale
}

comparison_statistics <- function(data, candidate) {
  m0 <- data[[paste0("m0_", candidate)]]
  m1 <- data[[paste0("m1_", candidate)]]
  scores <- comparison_scores(data, candidate)
  n <- length(scores)
  residuals <- data$y - ifelse(data$a == 1, m1, m0)
  mse <- mean(residuals^2)
  if (!is.finite(mse) || mse < .Machine$double.xmin) {
    scale <- max(abs(residuals))
    if (is.finite(scale) && scale > 0) {
      # Average squared residuals on a safe scale before converting back.
      mse <- (mean((residuals / scale)^2) * scale) * scale
      if (mse == 0) {
        row <- which.max(abs(residuals))
        column <- paste0(if (data$a[row] == 1) "m1_" else "m0_", candidate)
        csv_error(attr(data, "line_numbers")[row], paste0("'", column, "'"),
                  paste("Mean squared prediction error rounds to zero despite a nonzero residual.",
                        "Use smaller units to make the outcomes and predictions larger."))
      }
    }
  }
  ate <- mean(scores)
  se <- score_standard_error(scores)
  margin <- stats::qnorm(.975) * se
  statistics <- c(n = n, mse = mse, ate = ate, se = se, ci_lower = ate - margin,
                  ci_upper = ate + margin, q_min = min(data$q), q_max = max(data$q))
  bad <- which(!is.finite(statistics))[1L]
  if (!is.na(bad)) {
    stop(sprintf(paste("candidate %s: %s exceeds the finite numeric range.",
                       "Rescale the outcomes and predictions to smaller units."),
                 candidate, names(statistics)[bad]),
         call. = FALSE)
  }
  statistics
}

paired_statistics <- function(data) {
  differences_at_scale <- function(scale) {
    # The shared outcome cancels before weighting the prediction differences.
    m0 <- data$m0_a / scale - data$m0_b / scale
    m1 <- data$m1_a / scale - data$m1_b / scale
    if (any(!is.finite(m0) | !is.finite(m1))) return(NULL)
    tryCatch(aipw_score(numeric(length(m0)), data$a, data$q, m0, m1),
             aipw_score_range_error = identity)
  }

  scale <- 1
  differences <- differences_at_scale(scale)
  if (!is.numeric(differences)) {
    # A prediction or score difference can overflow even when the interval fits.
    scale <- 2
    differences <- differences_at_scale(scale)
  }
  if (inherits(differences, "aipw_score_range_error")) {
    line <- attr(data, "line_numbers")[differences$row]
    stop(sprintf(paste("line %d, columns 'q', 'm0_a', 'm1_a', 'm0_b', 'm1_b':",
                       "Paired AIPW score exceeds the finite numeric range.",
                       "Check fitted probabilities or use larger units to make the predictions smaller."),
                 line), call. = FALSE)
  }
  estimate <- mean(differences) * scale
  se <- score_standard_error(differences) * scale
  margin <- stats::qnorm(.975) * se
  statistics <- c(n = length(differences), delta_ate = estimate, delta_se = se,
                  delta_ci_lower = estimate - margin, delta_ci_upper = estimate + margin)
  if (any(!is.finite(statistics))) {
    stop("The paired result exceeds the finite numeric range. Rescale the outcomes and predictions to smaller units.",
         call. = FALSE)
  }
  statistics
}

arm_statistics <- function(data, treatment) {
  rows <- which(data$a == treatment)
  q <- data$q[rows]
  weights <- 1 / (if (treatment == 1) q else 1 - q)
  bad <- which(!is.finite(weights))[1L]
  if (!is.na(bad)) {
    csv_error(attr(data, "line_numbers")[rows[bad]], "'q'",
              "inverse probability weight exceeds the finite numeric range. Check the fitted probability")
  }
  maximum <- max(weights)
  # Scale before summing or squaring so large finite weights do not overflow.
  scaled <- weights / maximum
  total <- sum(scaled)
  c(n = length(rows), q_min = min(q), q_max = max(q), weight_min = min(weights),
    weight_max = maximum, max_weight_share = 1 / total, weight_ess = total^2 / sum(scaled^2))
}

weight_share_limit <- 0.5
weight_ess_fraction_limit <- 0.6

weight_concentration_groups <- function(arms) {
  flagged <- vapply(arms, function(arm) {
    arm["max_weight_share"] > weight_share_limit ||
      arm["weight_ess"] < weight_ess_fraction_limit * arm["n"]
  }, logical(1))
  vapply(names(arms)[flagged], function(group) {
    arm <- arms[[group]]
    sprintf("%s (max share %.6g%%, weight ESS %.6g of %d)",
            group, 100 * arm["max_weight_share"], arm["weight_ess"], arm["n"])
  }, character(1))
}

format_paired_interval <- function(paired, tolerance = NULL) {
  endpoints <- paired[c("delta_ci_lower", "delta_ci_upper")]
  displayed <- sprintf("%.6g", endpoints)
  if (!is.null(tolerance)) {
    for (format in c("%.15g", "%.17g")) {
      rounded <- as.numeric(displayed)
      # Preserve whether each endpoint lies below, on or above each boundary.
      different_side <- !is.finite(rounded) |
        sign(rounded + tolerance) != sign(endpoints + tolerance) |
        sign(rounded - tolerance) != sign(endpoints - tolerance)
      if (!any(different_side)) break
      displayed[different_side] <- sprintf(format, endpoints[different_side])
    }
  }
  sprintf("[%s, %s]", displayed[1L], displayed[2L])
}

print_diagnostics <- function(paired, arms, details, tolerance_note = NULL,
                              paired_interval = format_paired_interval(paired)) {
  if (details) {
    arm_columns <- setdiff(names(arms[[1L]]), "weight_ess")
    statistics <- c(paired, unlist(lapply(arms, `[`, arm_columns)),
                    unlist(lapply(arms, `[`, "weight_ess")))
    columns <- sub("\\.", "_", names(statistics))
    cat(paste(columns, collapse = ","), paste(sprintf("%.15g", statistics), collapse = ","), sep = "\n")
  } else {
    excludes_zero <- paired["delta_ci_lower"] > 0 || paired["delta_ci_upper"] < 0
    conclusion <- if (is.null(tolerance_note)) {
      sprintf("The interval %s zero.", if (excludes_zero) "excludes" else "includes")
    } else {
      tolerance_note
    }
    cat(sprintf(paste("A minus B is %.6g (SE %.6g, nominal 95%% Wald interval %s).",
                      "%s"),
                paired["delta_ate"], paired["delta_se"], paired_interval, conclusion), "\n", sep = "")
  }
}

script_root <- function() {
  script <- sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE)[1L])
  # The Unix R launcher encodes whitespace in the script argument.
  if (.Platform$OS.type == "unix") {
    script <- gsub("~+~", " ", script, fixed = TRUE, useBytes = TRUE)
    script <- gsub("~t~", "\t", script, fixed = TRUE, useBytes = TRUE)
    script <- gsub("~n~", "\n", script, fixed = TRUE, useBytes = TRUE)
  }
  dirname(dirname(normalizePath(script, mustWork = TRUE)))
}

validate_months <- function(train, holdout) {
  if (!all(grepl(month_pattern, c(train, holdout))) || train >= holdout) {
    stop("use YYYY-MM for --train and --holdout, with training before holdout")
  }
}

check_output_path <- function(path, input) {
  if (normalizePath(input, mustWork = TRUE) == normalizePath(path, mustWork = FALSE)) {
    stop("choose an --output path different from the input")
  }
  if (dir.exists(path) || !dir.exists(dirname(path))) {
    stop("choose an --output file in an existing directory: ", encodeString(path, quote = "'"))
  }
}

write_output_lines <- function(lines, path) {
  scratch <- tempfile(tmpdir = dirname(path))
  on.exit(unlink(scratch))
  write_error <- function(...) {
    stop("could not write ", encodeString(path, quote = "'"), ". Check the output path and permissions")
  }
  tryCatch(writeLines(enc2utf8(lines), scratch, useBytes = TRUE),
           error = write_error, warning = write_error)
  if (!suppressWarnings(file.rename(scratch, path))) write_error()
}

args <- commandArgs(trailingOnly = TRUE)
if (identical(head(args, 1L), "--prepare")) {
  source(file.path(script_root(), "scripts", "prepare-aipw.R"))
  quit(save = "no", status = prepare_command(args[-1L]))
}
usage <- "Usage: Rscript --vanilla scripts/compare-aipw.R [--details] <predictions.csv>"
diagnostics_usage <- "       Rscript --vanilla scripts/compare-aipw.R --diagnostics [--details] <predictions.csv>"
report_usage <- "       Rscript --vanilla scripts/compare-aipw.R --report <predictions.csv> [options]"
if (identical(args, "--help")) {
  cat(usage, diagnostics_usage, report_usage, "",
      "Compare two outcome models using predictions on the same held-out observations.",
      "The CSV needs y,a,q,m0_a,m1_a,m0_b,m1_b and rows from both treatment groups.",
      'Use a period as the decimal mark. A quoted "1,240" is read as 1240.',
      'If a comma is the decimal mark in your source, export 1.240 instead of "1,240".',
      "Use --details for CSV output with standard errors and the fitted probability range.",
      "Use --diagnostics for the paired A minus B estimate and nominal 95% Wald interval.",
      "Add --details for one CSV row with the paired result and both groups' weight diagnostics.",
      "Use --report --help for a three-row Markdown report with the experiment settings.",
      sprintf("Warn on stderr in any mode if one row carries more than %.0f%% of its group's weight",
              100 * weight_share_limit),
      sprintf("or if a group's weight effective sample size is below %.0f%% of its row count.",
              100 * weight_ess_fraction_limit),
      sep = "\n")
  quit(save = "no", status = 0L)
}
report <- identical(head(args, 1L), "--report")
diagnostics <- details <- FALSE
if (report) {
  source(file.path(script_root(), "scripts", "report-aipw.R"))
  args <- args[-1L]
  if (identical(args, "--help")) {
    report_help()
    quit(save = "no", status = 0L)
  }
  if (!length(args) || startsWith(args[1L], "--")) {
    cat("Supply a predictions CSV. See --report --help.\n", file = stderr())
    quit(save = "no", status = 2L)
  }
} else {
  diagnostics <- identical(head(args, 1L), "--diagnostics") ||
    identical(head(args, 2L), c("--details", "--diagnostics"))
  if (diagnostics) args <- args[-match("--diagnostics", args)]
  details <- length(args) > 0L && args[1L] == "--details"
  if (details) args <- args[-1L]
  if (length(args) != 1L || (diagnostics && args[1L] %in% c("--details", "--diagnostics"))) {
    cat(if (diagnostics) c(usage, diagnostics_usage) else usage, sep = "\n", file = stderr())
    quit(save = "no", status = 2L)
  }
}
tryCatch({
  report_options <- if (report) parse_report_options(args[-1L])
  source(file.path(script_root(), "R", "fixed.R"))
  data <- read_predictions(args[1L])
  if (report) report_options <- apply_report_settings(report_options, attr(data, "run_settings"))
  if (diagnostics || report) paired <- paired_statistics(data)
  if (!diagnostics) {
    comparisons <- vapply(c("a", "b"), function(candidate) {
      comparison_statistics(data, candidate)
    }, numeric(8L))
  }
  arms <- list(control = arm_statistics(data, 0), treated = arm_statistics(data, 1))
  weight_warnings <- weight_concentration_groups(arms)
  if (report) {
    tolerance <- if (!is.null(report_options$tolerance)) read_tolerance(report_options$tolerance)
    tolerance_note <- paired_tolerance_note(paired, tolerance)
    paired_interval <- format_paired_interval(paired, tolerance)
    write_model_report(args[1L], report_options, comparisons, paired, arms, weight_warnings,
                       tolerance_note, paired_interval)
    print_diagnostics(paired, arms, FALSE, tolerance_note, paired_interval)
    cat("Wrote ", report_options$output, ".\n", sep = "")
    if (length(weight_warnings)) {
      cat("Warning: concentrated weights. See the report for details.\n", file = stderr())
    }
    quit(save = "no", status = 0L)
  }
  if (length(weight_warnings)) {
    cat(sprintf(paste("Warning: %s, column 'q': concentrated weights in %s.",
                      "Check fitted probabilities and treatment overlap.\n"),
                encodeString(args[1L], quote = "'"), paste(weight_warnings, collapse = ", ")),
        file = stderr())
  }
  if (diagnostics) {
    print_diagnostics(paired, arms, details)
    quit(save = "no", status = 0L)
  }
  if (details) {
    rows <- vapply(colnames(comparisons), function(candidate) {
      paste(c(candidate, sprintf("%.15g", comparisons[, candidate])), collapse = ",")
    }, character(1))
    cat(paste(c("candidate", rownames(comparisons)), collapse = ","), rows, sep = "\n")
  } else {
    a <- comparisons[, "a"]
    b <- comparisons[, "b"]
    cat(sprintf("Estimated average treatment effects are %.6g for model A and %.6g for model B.",
                a["ate"], b["ate"]),
        sprintf("Mean squared prediction errors are %.6g for model A and %.6g for model B.",
                a["mse"], b["mse"]),
        sprintf("Nominal 95%% intervals are [%.6g, %.6g] for model A and [%.6g, %.6g] for model B.",
                a["ci_lower"], a["ci_upper"], b["ci_lower"], b["ci_upper"]),
        sprintf("Compared %d rows (%d control, %d treated).",
                a["n"], arms$control["n"], arms$treated["n"]),
        "See README.md for when to use these intervals. Use --details for the full CSV output.",
        sep = "\n")
  }
}, error = function(error) {
  message <- conditionMessage(error)
  if (!startsWith(message, "cannot read CSV file ")) {
    message <- paste0(encodeString(args[1L], quote = "'"), ": ", message)
  }
  cat("Error: ", message, "\n", sep = "", file = stderr())
  quit(save = "no", status = 1L)
})
