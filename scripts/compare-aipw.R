csv_error <- function(line, column, message) {
  label <- if (length(column) == 1L) "column" else "columns"
  stop(sprintf("line %d, %s %s: %s", line, label, paste(column, collapse = ", "), message),
       call. = FALSE)
}

prediction_checksum <- function(bytes) {
  if ("bytes" %in% names(formals(tools::md5sum))) return(tools::md5sum(bytes = bytes))
  scratch <- tempfile()
  on.exit(unlink(scratch))
  writeBin(bytes, scratch)
  unname(tools::md5sum(scratch))
}

read_csv_lines <- function(path, checksum = NULL, delimiter = ",") {
  unreadable <- function(condition) {
    stop("cannot read CSV file ", encodeString(path, quote = "'"), call. = FALSE)
  }
  bytes <- tryCatch(readBin(path, "raw", n = file.size(path)),
                    error = unreadable, warning = unreadable)
  if (!is.null(checksum) && !identical(prediction_checksum(bytes), checksum)) {
    stop("the prediction CSV does not match the run record. Use the original files from the same --prepare run",
         call. = FALSE)
  }
  bom <- head(bytes, 2L)
  if (identical(bom, as.raw(c(0xff, 0xfe))) || identical(bom, as.raw(c(0xfe, 0xff))) ||
      identical(head(bytes, 4L), as.raw(c(0x00, 0x00, 0xfe, 0xff)))) {
    csv_error(1L, 1L, "expected UTF-8 but found a UTF-16 or UTF-32 byte order mark. Save the CSV as UTF-8")
  }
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
    fields <- csv_fields(lines[bad], bad, use_bytes = TRUE, delimiter = delimiter)[[1L]]
    column <- which(!validUTF8(fields))[1L]
    csv_error(bad, column, "invalid UTF-8. Save the CSV as UTF-8")
  }
  lines
}

csv_fields <- function(lines, line_numbers, use_bytes = FALSE, delimiter = ",") {
  # Keep final empty fields and let the quote-aware pattern consume a delimiter.
  records <- paste0(lines, delimiter)
  has_quotes <- grepl('"', lines, fixed = TRUE, useBytes = use_bytes)
  fields <- vector("list", length(lines))
  fields[!has_quotes] <- strsplit(records[!has_quotes], delimiter, fixed = TRUE, useBytes = use_bytes)
  if (!any(has_quotes)) return(fields)

  records <- records[has_quotes]
  line_numbers <- line_numbers[has_quotes]
  index_type <- if (use_bytes) "bytes" else "chars"
  pattern <- sprintf('\\G(?:[ \t]*"(?:[^"]++|"")*+"[ \t]*|[^"%s]*)%s', delimiter, delimiter)
  matches <- gregexpr(pattern, records, perl = TRUE, useBytes = use_bytes)
  consumed <- vapply(matches, function(match) sum(pmax(0L, attr(match, "match.length"))), integer(1))
  bad <- which(consumed != nchar(records, type = index_type))[1L]
  if (!is.na(bad)) {
    separator <- if (delimiter == ";") "semicolons" else "commas"
    csv_error(line_numbers[bad], sum(matches[[bad]] > 0L) + 1L,
              paste("malformed CSV field. Use double quotes around values with", separator,
                    "and double any internal quotes"))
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

probabilities_near_one <- function(text, numbers) {
  # The decimal parser can lose the small complement of a probability near one.
  rows <- which(numbers >= .99 & numbers <= 1)
  if (!length(rows)) return(numbers)
  mantissa <- sub("[eE].*$", "", text[rows])
  exponent <- sub("^[^eE]*[eE]?", "", text[rows])
  exponent[!nzchar(exponent)] <- "0"
  fractional <- sub("^[^.]*\\.?", "", mantissa)
  digits <- sub("^0+", "", gsub("[+.]", "", mantissa))
  # For these near-one values, all significant digits are fractional below one.
  below_one <- nchar(digits) + as.numeric(exponent) == nchar(fractional)
  digits <- digits[below_one]
  # The decimal complement is the nines' complement plus one in the last place.
  complement <- as.numeric(paste0("0.", chartr("0123456789", "9876543210", digits)))
  numbers[rows[below_one]] <- 1 - (complement + 10^(-nchar(digits)))
  numbers
}

numeric_column <- function(fields, name, line_numbers, role = name, decimal_comma = FALSE) {
  values <- trimws(field_values(fields), whitespace = "[\\h\\v]")
  numeric_values <- values
  if (role == "a") {
    treatment <- tolower(values)
    numeric_values[treatment %in% c("true", "pass")] <- "1"
    numeric_values[treatment %in% c("false", "fail")] <- "0"
  }
  probability <- role %in% c("q", "assignment_probability")
  percent <- probability & endsWith(values, "%")
  numeric_values[percent] <- trimws(sub("%$", "", values[percent]), whitespace = "[\\h\\v]")
  column <- encodeString(name, quote = "'")
  if (decimal_comma) {
    pattern <- "^[+-]?(?:[0-9]+(?:,[0-9]*)?|,[0-9]+)(?:[eE][+-]?[0-9]+)?$"
    invalid <- !grepl(pattern, numeric_values, perl = TRUE)
    number_text <- sub(",", ".", numeric_values, fixed = TRUE)
  } else {
    pattern <- "^[+-]?(?:[0-9]+(?:\\.[0-9]*)?|[0-9]{1,3}(?:,[0-9]{3})+(?:\\.[0-9]*)?|\\.[0-9]+)(?:[eE][+-]?[0-9]+)?$"
    # A nonzero value beginning with a zero and a single comma looks like a decimal.
    comma_decimal <- grepl("^[+-]?0+,[0-9]*[1-9][0-9]*(?:[eE][+-]?[0-9]+)?$", numeric_values, perl = TRUE)
    invalid <- comma_decimal | !grepl(pattern, numeric_values, perl = TRUE)
    number_text <- gsub(",", "", numeric_values, fixed = TRUE)
  }
  number_text[invalid] <- NA_character_
  if (any(percent)) {
    # Pad the integer part and move the decimal point two places before rounding.
    padded <- sub("^([+-]?)([0-9]*)(?:\\.|(?=[eE]|$))", "\\100\\2.", number_text[percent], perl = TRUE)
    number_text[percent] <- sub("([0-9]{2})\\.", ".\\1", padded)
  }
  numbers <- suppressWarnings(as.numeric(number_text))
  bad <- which(!is.finite(numbers))[1L]
  if (!is.na(bad)) {
    if (toupper(values[bad]) %in% c("", "NA", "N/A", "#N/A", "NULL")) {
      replacement <- switch(role,
                            y = paste("the observed outcome from the source data.",
                                      "If the outcome is pending, wait until it is available and re-export."),
                            a = "the recorded treatment (0 or 1)",
                            q = "a fitted probability strictly between 0 and 1",
                            assignment_probability = "the assignment probability strictly between 0 and 1",
                            predictor = "a numeric predictor", "the fitted outcome")
      csv_error(line_numbers[bad], column, paste("missing value. Supply", replacement))
    }
    fix <- if (decimal_comma) {
      "Use a decimal comma, for example 1,24, and omit thousands separators"
    } else if (probability) {
      "Use a decimal point, for example 0.0005 or 0.05%"
    } else {
      "Use a decimal point, for example 0.050, and quote numbers with thousands separators"
    }
    csv_error(line_numbers[bad], column, paste("expected a finite number.", fix))
  }
  zero <- which(numbers == 0)
  bad <- zero[which(grepl("^[^eE]*[1-9]", numeric_values[zero]))[1L]]
  if (!is.na(bad)) {
    csv_error(line_numbers[bad], column, "value is outside the finite numeric range. Check the exponent")
  }
  if (role == "a") {
    bad <- which(!numbers %in% 0:1)[1L]
    if (!is.na(bad)) csv_error(line_numbers[bad], column, "expected 0 or 1")
  }
  if (probability) {
    numbers <- probabilities_near_one(number_text, numbers)
    bad <- which(numbers <= 0 | numbers >= 1)[1L]
    if (!is.na(bad)) {
      csv_error(line_numbers[bad], column,
                "expected a probability strictly between 0 and 1. Check that the source probability is greater than 0% and less than 100%")
    }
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
run_record_fields <- c(version = "Run record version", checksum = "Prediction checksum")
prediction_fields <- c(y = "Observed outcome", a = "Treatment assigned", q = "Assignment probability",
                       m0_a = "Model A control prediction", m1_a = "Model A treatment prediction",
                       m0_b = "Model B control prediction", m1_b = "Model B treatment prediction")
score_fields <- c("score_a", "score_b", "score_a_minus_b")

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

read_run_settings <- function(lines, numbers, sidecar = FALSE) {
  fields <- csv_fields(lines, numbers)
  labels <- if (sidecar) c(run_record_fields, run_labels) else run_labels
  width <- if (sidecar) 2L else 8L
  settings <- list(categorical = character())
  for (i in seq_along(fields)) {
    values <- field_values(fields[[i]], preserve_quoted_spaces = TRUE)
    if (length(values) != width || any(nzchar(values[-(1:2)]))) {
      csv_error(numbers[i], 1L, "expected one saved setting and its value. Use the original --prepare CSV")
    }
    label <- values[1L]
    key <- names(labels)[match(label, labels)]
    if (is.na(key)) csv_error(numbers[i], 1L, "unknown saved setting. Use the original --prepare CSV")
    if (key != "categorical" && !is.null(settings[[key]])) {
      csv_error(numbers[i], 1L, "duplicate saved setting. Use the original --prepare CSV")
    }
    value <- values[2L]
    if (!nzchar(trimws(value))) csv_error(numbers[i], 2L, paste("supply a value for", label))
    if (key == "version" && value != run_version) {
      csv_error(numbers[i], 2L, "unsupported run record version. Use a compatible version of equal-loss")
    }
    if (key == "checksum" && !grepl("^[0-9a-f]{32}$", value)) {
      csv_error(numbers[i], 2L, "expected a prediction checksum. Use the original run record")
    }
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
  missing <- setdiff(names(labels), c(names(settings), "tolerance"))
  if (length(missing)) {
    csv_error(tail(c(1L, numbers), 1L) + 1L, 1L,
              paste0("missing saved setting '", labels[[missing[1L]]], "'. Use the original --prepare CSV"))
  }
  if (settings$train >= settings$holdout) {
    holdout_row <- which(vapply(fields, function(row) field_values(row[1L]) == run_labels[["holdout"]], logical(1)))
    csv_error(numbers[holdout_row], 2L, "use a holdout month after the training month")
  }
  settings
}

read_csv_table <- function(path, required, allow_run = FALSE, alternate = NULL, checksum = NULL,
                           min_rows = 2L, delimiter = ",") {
  lines <- read_csv_lines(path, checksum, delimiter)
  line_numbers <- which(nzchar(trimws(lines)))
  if (!length(line_numbers)) csv_error(1L, 1L, "expected a CSV header")
  settings <- NULL
  first <- line_numbers[1L]
  if (allow_run && grepl("^Equal-loss run,[^,]*,,,,,,$", lines[first])) {
    if (delimiter == ";") {
      csv_error(first, 1L, "this CSV contains saved settings. Omit --input-format csv2")
    }
    if (!is.null(checksum)) {
      csv_error(first, 1L, "this CSV already contains saved settings. Omit --run-record")
    }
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
    alternate <- NULL
  }
  header_line <- line_numbers[1L]
  # Delimiters inside quoted column names do not indicate the export format.
  unquoted_header <- gsub('"(?:[^"]++|"")*+"', "", lines[header_line], perl = TRUE)
  if (delimiter == "," && grepl(";", unquoted_header, fixed = TRUE) &&
      !grepl(",", unquoted_header, fixed = TRUE)) {
    stop(sprintf(paste("The header at line %d uses semicolons as separators.",
                       "Re-export as a comma-separated CSV with a period as the decimal mark."),
                 header_line), call. = FALSE)
  }
  if (delimiter == ";" && !grepl(";", unquoted_header, fixed = TRUE) &&
      grepl(",", unquoted_header, fixed = TRUE)) {
    csv_error(header_line, 1L, "expected a semicolon-separated header for --input-format csv2")
  }
  fields <- csv_fields(lines[line_numbers], line_numbers, delimiter = delimiter)
  labels <- field_values(fields[[1L]])
  header <- tolower(labels)
  unnamed <- !nzchar(header)
  # Base R write.csv() uses an empty quoted header for its leading row names.
  if (trimws(fields[[1L]][1L]) == '""') unnamed[1L] <- FALSE
  last_named <- max(c(1L, which(!unnamed)))
  keep_columns <- seq_len(last_named)
  blank <- which(unnamed[keep_columns])[1L]
  if (!is.na(blank)) {
    csv_error(header_line, blank, "expected a column name. Name the column or remove it from the CSV")
  }
  duplicate <- anyDuplicated(header[keep_columns])
  if (duplicate) csv_error(header_line, duplicate, "duplicate column name")
  required_columns <- match(tolower(required), header)
  if (!is.null(alternate) && anyNA(required_columns)) {
    alternate_columns <- match(tolower(alternate), header)
    # For default CSV, preserve a complete long-name schema with spare short-name columns.
    if (delimiter == ";" || anyNA(alternate_columns)) {
      missing_columns <- is.na(required_columns)
      required_columns[missing_columns] <- alternate_columns[missing_columns]
    } else {
      required_columns <- alternate_columns
    }
  }
  missing <- required[is.na(required_columns)]
  if (length(missing)) {
    problem <- if (length(missing) == 1L) "required column is missing." else "required columns are missing."
    available <- encodeString(labels[nzchar(labels)], quote = "'")
    found <- if (length(available)) paste0("Available headers are ", paste(available, collapse = ", "), ".")
    csv_error(header_line, encodeString(missing, quote = "'"),
              paste(c(problem, "Add the missing columns or rename existing headers to match.", found),
                    collapse = " "))
  }
  width <- lengths(fields)
  bad <- which(width != length(header))[1L]
  if (!is.na(bad)) {
    csv_error(line_numbers[bad], min(width[bad], length(header)) + 1L,
              sprintf("expected %d fields, found %d", length(header), width[bad]))
  }
  n_rows <- length(fields) - 1L
  if (n_rows < min_rows) {
    if (min_rows == 1L) csv_error(header_line + 1L, 1L, "add a data row below the header")
    stop(sprintf(paste("header at line %d: expected at least two data rows, found %d.",
                       "Add data rows below the header."),
                 header_line, n_rows), call. = FALSE)
  }
  data <- matrix(unlist(fields[-1L], use.names = FALSE), ncol = length(header), byrow = TRUE)
  if (last_named < length(header)) {
    for (column in seq.int(last_named + 1L, length(header))) {
      populated <- which(nzchar(field_values(data[, column], preserve_quoted_spaces = TRUE)))[1L]
      if (!is.na(populated)) {
        csv_error(line_numbers[populated + 1L], column,
                  "value under a blank header. Name the column or remove it from the CSV")
      }
    }
    data <- data[, keep_columns, drop = FALSE]
    header <- header[keep_columns]
    labels <- labels[keep_columns]
  }
  list(data = data, header = header, labels = labels, lines = line_numbers, settings = settings,
       required_columns = required_columns)
}

read_predictions <- function(path, run = NULL, scores = FALSE, id = NULL, csv2 = FALSE) {
  required <- names(prediction_fields)
  friendly <- unname(prediction_fields)
  table <- if (is.null(run)) {
    read_csv_table(path, required, allow_run = TRUE, alternate = friendly,
                   delimiter = if (csv2) ";" else ",")
  } else {
    read_csv_table(path, c(run$id, friendly), allow_run = TRUE, checksum = run$checksum)
  }
  # A saved run also requires its ID before the prediction columns.
  columns <- tail(table$required_columns, length(required))
  line_numbers <- table$lines
  predictions <- setNames(lapply(seq_along(required), function(i) {
    index <- columns[i]
    label <- if (table$header[index] == required[i]) required[i] else table$labels[index]
    numeric_column(table$data[, index], label, line_numbers[-1L], role = required[i], decimal_comma = csv2)
  }), required)
  if (!all(0:1 %in% predictions$a)) {
    stop("column 'a': include at least one control row (0) and one treated row (1)", call. = FALSE)
  }
  attr(predictions, "line_numbers") <- line_numbers[-1L]
  attr(predictions, "run_settings") <- table$settings
  if (scores) {
    candidates <- setdiff(which(nzchar(table$header)), columns)
    if (!is.null(run)) {
      recorded_id <- run[["id"]]
      if (!is.null(id) && tolower(trimws(id)) != tolower(trimws(recorded_id))) {
        stop("--id conflicts with the saved ID column. Omit --id to use the run record")
      }
      id <- recorded_id
    }
    if (is.null(id)) id <- table$settings$id
    if (is.null(id) && length(candidates) != 1L) {
      csv_error(line_numbers[1L], "'ID'", "supply --id with the name of the original ID column")
    }
    index <- if (is.null(id)) candidates else match(tolower(trimws(id)), table$header)
    if (!index %in% candidates) {
      csv_error(line_numbers[1L], encodeString(id, quote = "'"),
                "choose an existing ID column with --id")
    }
    label <- table$labels[index]
    if (tolower(label) %in% score_fields) {
      csv_error(line_numbers[1L], encodeString(label, quote = "'"),
                "this name is used in the score output. Rename the ID column")
    }
    ids <- field_values(table$data[, index], preserve_quoted_spaces = TRUE)
    blank <- which(!nzchar(trimws(ids)))[1L]
    if (!is.na(blank)) csv_error(line_numbers[blank + 1L], encodeString(label, quote = "'"), "supply an ID")
    duplicate <- anyDuplicated(ids)
    if (duplicate) csv_error(line_numbers[duplicate + 1L], encodeString(label, quote = "'"), "use a unique ID")
    attr(predictions, "ids") <- setNames(list(ids), label)
  }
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
  limits <- range(scores)
  if (limits[2L] - limits[1L] <= max(abs(limits)) / 2) {
    # Nearby scores subtract exactly. Center them before the mean can round away their spread.
    scores <- scores - limits[1L]
  }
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

paired_scores <- function(data) {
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
  list(differences = differences, scale = scale)
}

paired_estimate <- function(differences) {
  c(delta_ate = mean(differences), delta_se = score_standard_error(differences))
}

paired_statistics <- function(data) {
  scores <- paired_scores(data)
  effect <- paired_estimate(scores$differences) * scores$scale
  estimate <- effect[["delta_ate"]]
  margin <- stats::qnorm(.975) * effect[["delta_se"]]
  statistics <- c(n = length(scores$differences), effect,
                  delta_ci_lower = estimate - margin, delta_ci_upper = estimate + margin)
  if (any(!is.finite(statistics))) {
    stop("The paired result exceeds the finite numeric range. Rescale the outcomes and predictions to smaller units.",
         call. = FALSE)
  }
  statistics
}

precision_recommendation <- function(data, se) {
  # The paired interval's relation to zero is unaffected by the score scale.
  paired <- paired_estimate(paired_scores(data)$differences)
  if (abs(paired[["delta_ate"]]) > stats::qnorm(.975) * paired[["delta_se"]]) {
    return(paste("Recommendation: review the difference between estimates.",
                 "The paired 95% interval excludes zero."))
  }
  if (se[["a"]] == se[["b"]]) {
    return(paste("Recommendation: both intervals are equally wide.",
                 "The paired 95% interval includes zero."))
  }
  narrower <- which.min(se)
  wider <- max(se)
  reduction <- sprintf("%.3g%%", 100 * ((wider - se[narrower]) / wider))
  if (se[narrower] > 0 && reduction == "100%") reduction <- "more than 99.9%"
  sprintf(paste("Recommendation: prefer %s for precision (%s narrower interval).",
                "The paired 95%% interval includes zero."),
          toupper(names(se)[narrower]), reduction)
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

paired_conclusion <- function(paired, tolerance_note = NULL) {
  if (!is.null(tolerance_note)) return(tolerance_note)
  excludes_zero <- paired["delta_ci_lower"] > 0 || paired["delta_ci_upper"] < 0
  sprintf("The interval %s zero.", if (excludes_zero) "excludes" else "includes")
}

format_detail_numbers <- function(statistics) {
  text <- sprintf("%.15g", statistics)
  probability <- grepl("(^|\\.)q_(min|max)$", names(statistics))
  rounded_to_one <- probability & text == "1" & statistics < 1
  text[rounded_to_one] <- sprintf("%.17g", statistics[rounded_to_one])
  text
}

print_diagnostics <- function(paired, arms, details, tolerance_note = NULL,
                              paired_interval = format_paired_interval(paired)) {
  if (details) {
    arm_columns <- setdiff(names(arms[[1L]]), "weight_ess")
    statistics <- c(paired, unlist(lapply(arms, `[`, arm_columns)),
                    unlist(lapply(arms, `[`, "weight_ess")))
    columns <- sub("\\.", "_", names(statistics))
    cat(paste(columns, collapse = ","), paste(format_detail_numbers(statistics), collapse = ","), sep = "\n")
  } else {
    cat(sprintf(paste("A minus B is %.6g (SE %.6g, nominal 95%% Wald interval %s).",
                      "%s"),
                paired["delta_ate"], paired["delta_se"], paired_interval,
                paired_conclusion(paired, tolerance_note)), "\n", sep = "")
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

check_output_path <- function(path, input, option = "--output", ignore_case = FALSE) {
  identity <- function(file) {
    file <- path.expand(file)
    if (file.exists(file)) return(normalizePath(file, winslash = "/", mustWork = TRUE))
    file.path(normalizePath(dirname(file), winslash = "/", mustWork = FALSE), basename(file))
  }
  paths <- c(identity(input), identity(path))
  if (ignore_case) paths <- tolower(paths)
  if (paths[1L] == paths[2L]) {
    stop("choose an ", option, " path different from the input: ", encodeString(input, quote = "'"))
  }
  if (dir.exists(path) || !dir.exists(dirname(path))) {
    stop("choose an ", option, " file in an existing directory: ", encodeString(path, quote = "'"))
  }
}

output_error <- function(path) {
  stop("could not write ", encodeString(path, quote = "'"), ". Check the output path and permissions")
}

stage_output_lines <- function(lines, path) {
  scratch <- tempfile(tmpdir = dirname(path))
  write_error <- function(...) {
    unlink(scratch)
    output_error(path)
  }
  tryCatch(writeLines(enc2utf8(lines), scratch, useBytes = TRUE),
           error = write_error, warning = write_error)
  scratch
}

publish_output <- function(scratch, path) {
  if (!suppressWarnings(file.rename(scratch, path))) output_error(path)
}

write_output_lines <- function(lines, path) {
  scratch <- stage_output_lines(lines, path)
  on.exit(unlink(scratch))
  publish_output(scratch, path)
}

quote_csv <- function(value) paste0('"', gsub('"', '""', value, fixed = TRUE), '"')

csv_output_lines <- function(result) {
  columns <- lapply(result, function(column) {
    if (!is.numeric(column)) return(quote_csv(column))
    text <- sprintf("%.15g", column)
    # Keep a probability just below 1, and other values that need more digits.
    rounded <- as.numeric(text) != column
    text[rounded] <- sprintf("%.17g", column[rounded])
    text
  })
  c(paste(quote_csv(names(result)), collapse = ","), do.call(paste, c(unname(columns), sep = ",")))
}

parse_prediction_output_options <- function(args, mode, allowed) {
  if (length(args) %% 2L != 0L) stop("give each option a value. See ", mode, " --help")
  keys <- args[seq_along(args) %% 2L == 1L]
  values <- args[seq_along(args) %% 2L == 0L]
  bad <- which(!keys %in% allowed | startsWith(values, "--") | !nzchar(trimws(values)))[1L]
  if (!is.na(bad)) stop("check option ", keys[bad], " and its value. See ", mode, " --help")
  duplicate <- anyDuplicated(keys)
  if (duplicate) stop("set ", keys[duplicate], " once")
  if (!"--output" %in% keys) stop("supply --output. See ", mode, " --help")
  as.list(setNames(values, substring(keys, 3L)))
}

score_usage <- paste("       Rscript --vanilla scripts/compare-aipw.R --scores <predictions.csv>",
                     "--output <scores.csv> [--id <column>] [--run-record <settings.csv> | --input-format csv2]")

write_scores <- function(input, options, data) {
  path <- options$output
  check_output_path(path, input)
  if (!is.null(options$`run-record`)) check_output_path(path, options$`run-record`)
  ids <- attr(data, "ids")
  a <- comparison_scores(data, "a")
  b <- comparison_scores(data, "b")
  paired <- paired_scores(data)
  difference <- paired$differences * paired$scale
  bad <- which(!is.finite(difference))[1L]
  if (!is.na(bad)) {
    csv_error(attr(data, "line_numbers")[bad], "'score_a_minus_b'",
              "paired AIPW score exceeds the finite numeric range. Use larger outcome units")
  }
  lines <- csv_output_lines(c(ids, setNames(list(a, b, difference), score_fields)))
  lines[1L] <- paste0("\ufeff", lines[1L])
  write_output_lines(lines, path)
  cat(sprintf("Exported AIPW scores for %d rows.\n", length(a)))
  cat("Wrote ", path, ".\n", sep = "")
}

args <- commandArgs(trailingOnly = TRUE)
if (identical(head(args, 1L), "--prepare")) {
  source(file.path(script_root(), "scripts", "prepare-aipw.R"))
  quit(save = "no", status = prepare_command(args[-1L]))
}
usage <- "Usage: Rscript --vanilla scripts/compare-aipw.R [--details] <predictions.csv>"
diagnostics_usage <- "       Rscript --vanilla scripts/compare-aipw.R --diagnostics [--details] <predictions.csv>"
report_usage <- "       Rscript --vanilla scripts/compare-aipw.R --report <predictions.csv> [options]"
batch_usage <- "       Rscript --vanilla scripts/compare-aipw.R --batch <list.csv> --output <file> [--format csv|markdown]"
if (identical(args, "--help")) {
  cat(usage, diagnostics_usage, report_usage, score_usage, batch_usage, "",
      "Compare two outcome models using predictions on the same held-out observations.",
      "The CSV needs y,a,q,m0_a,m1_a,m0_b,m1_b and rows from both treatment groups.",
      'Use a period as the decimal mark. A quoted "1,240" is read as 1240.',
      'If a comma is the decimal mark in your source, export 1.240 instead of "1,240".',
      "Use --details for CSV output with standard errors and the fitted probability range.",
      "Use --diagnostics for the paired A minus B estimate and nominal 95% Wald interval.",
      "Add --details for one CSV row with the paired result and both groups' weight diagnostics.",
      "Use --report --help for a three-row Markdown report with the experiment settings.",
      "Use --batch --help to summarize a list of predictions and run records.",
      sprintf("Comparisons warn on stderr if one row carries more than %.0f%% of its group's weight",
              100 * weight_share_limit),
      sprintf("or if a group's weight effective sample size is below %.0f%% of its row count.",
              100 * weight_ess_fraction_limit),
      sep = "\n")
  quit(save = "no", status = 0L)
}
if (identical(head(args, 1L), "--batch")) {
  source(file.path(script_root(), "scripts", "report-aipw.R"))
  source(file.path(script_root(), "scripts", "batch-aipw.R"))
  quit(save = "no", status = batch_command(args[-1L]))
}
report <- identical(head(args, 1L), "--report")
scores <- identical(head(args, 1L), "--scores")
diagnostics <- details <- FALSE
if (report || scores) {
  mode <- args[1L]
  source(file.path(script_root(), "scripts", "report-aipw.R"))
  args <- args[-1L]
  if (identical(args, "--help")) {
    if (report) {
      report_help()
    } else {
      cat(sub("^ +", "Usage: ", score_usage), "",
          "Write the original ID and each row's AIPW scores in outcome units.",
          "Use --id to select the ID when the CSV has extra columns.",
          "Use --run-record to verify the original prediction CSV and use the saved ID column.",
          "Use --input-format csv2 for plain semicolon-separated predictions with decimal commas.",
          sep = "\n")
    }
    quit(save = "no", status = 0L)
  }
  if (!length(args) || startsWith(args[1L], "--")) {
    cat("Supply a predictions CSV. See ", mode, " --help.\n", sep = "", file = stderr())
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
  score_options <- if (scores) {
    parse_prediction_output_options(args[-1L], "--scores",
                                    c("--output", "--id", "--input-format", "--run-record"))
  }
  prediction_options <- if (scores) score_options else report_options
  input_format <- prediction_options$`input-format`
  run_record <- prediction_options$`run-record`
  if (!is.null(input_format) && input_format != "csv2") stop("use csv2 for --input-format")
  if (!is.null(input_format) && !is.null(run_record)) {
    stop("omit --input-format when using --run-record")
  }
  run <- if (!is.null(run_record)) read_run_record(run_record)
  source(file.path(script_root(), "R", "fixed.R"))
  data <- read_predictions(args[1L], run, scores, score_options$id, csv2 = identical(input_format, "csv2"))
  if (scores) {
    write_scores(args[1L], score_options, data)
    quit(save = "no", status = 0L)
  }
  if (report) {
    if (is.null(run)) run <- attr(data, "run_settings")
    report_options <- apply_report_settings(report_options, run)
  }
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
  # Both intervals have the same multiplier. Work with SEs to retain precision.
  se <- comparisons["se", ]
  ratios <- if (se[["a"]] > 0) se / se[["a"]] else c(a = NA_real_, b = NA_real_)
  if (details) {
    comparisons <- rbind(comparisons, interval_width_ratio_to_a = ratios)
    rows <- vapply(colnames(comparisons), function(candidate) {
      paste(c(candidate, format_detail_numbers(comparisons[, candidate])), collapse = ",")
    }, character(1))
    cat(paste(c("candidate", rownames(comparisons)), collapse = ","), rows, sep = "\n")
  } else {
    a <- comparisons[, "a"]
    b <- comparisons[, "b"]
    ratio <- ratios[["b"]]
    ratio_text <- if (is.na(ratio)) {
      "is undefined"
    } else if (is.infinite(ratio)) {
      "exceeds the numeric range"
    } else if (ratio == 0 && se[["b"]] > 0) {
      "is below the numeric range"
    } else {
      sprintf("is %.6g", ratio)
    }
    cat(sprintf("Estimated average treatment effects are %.6g for model A and %.6g for model B.",
                a["ate"], b["ate"]),
        sprintf("Mean squared prediction errors are %.6g for model A and %.6g for model B.",
                a["mse"], b["mse"]),
        sprintf(paste("Nominal 95%% intervals are [%.6g, %.6g] for model A and [%.6g, %.6g] for model B.",
                      "Width ratio (B/A) %s."),
                a["ci_lower"], a["ci_upper"], b["ci_lower"], b["ci_upper"], ratio_text),
        precision_recommendation(data, se),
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
