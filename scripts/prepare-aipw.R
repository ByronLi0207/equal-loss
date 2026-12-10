prepare_options <- c("output", "id", "date", "treatment", "probability", "outcome",
                     "train", "holdout", "unit", "model-a", "model-b")

prepare_help <- function() {
  cat("Usage: Rscript --vanilla scripts/compare-aipw.R --prepare <experiment.csv>",
      "       --output <path> --id <column> --date <column>",
      "       --treatment <column> --probability <column> --outcome <column>",
      "       --train <YYYY-MM> --holdout <YYYY-MM> --unit <outcome unit>",
      "       --model-a '~ predictor' --model-b '~ predictor + another'",
      "       [--categorical <column>] [--format csv|markdown]", "",
      "Fit each formula separately in the control and treated training rows.",
      "Write predictions for the same held-out units with their original IDs.",
      "Use the recorded assignment probabilities between 0 and 1.",
      "Predictors are numeric unless listed with --categorical (repeat as needed).",
      sep = "\n")
}

parse_prepare_options <- function(args) {
  if (length(args) %% 2L != 0L) stop("give each option a value. See --prepare --help")
  keys <- args[seq_along(args) %% 2L == 1L]
  values <- args[seq_along(args) %% 2L == 0L]
  allowed <- paste0("--", c(prepare_options, "categorical", "format"))
  bad <- which(!keys %in% allowed | startsWith(values, "--") | !nzchar(trimws(values)))[1L]
  if (!is.na(bad)) stop("check option ", keys[bad], " and its value. See --prepare --help")
  keys <- substring(keys, 3L)
  single <- keys[keys != "categorical"]
  if (anyDuplicated(single)) stop("set --", single[anyDuplicated(single)], " once")
  missing <- setdiff(prepare_options, keys)
  if (length(missing)) stop("supply --", missing[1L], ". See --prepare --help")
  options <- as.list(setNames(values[keys != "categorical"], single))
  options$categorical <- values[keys == "categorical"]
  if (any(grepl("[\r\n]", unlist(options[c("unit", "model-a", "model-b")])))) {
    stop("put each unit or formula value on one line")
  }
  if (is.null(options$format)) options$format <- "csv"
  if (!options$format %in% c("csv", "markdown")) stop("set --format to csv or markdown")
  month_pattern <- "^[0-9]{4}-(0[1-9]|1[0-2])$"
  if (!all(grepl(month_pattern, c(options$train, options$holdout))) ||
      options$train >= options$holdout) {
    stop("use YYYY-MM for --train and --holdout, with training before holdout")
  }
  options
}

experiment_months <- function(values, column, lines) {
  dates <- sub("^([0-9]{4}-[0-9]{2})$", "\\1-01", values)
  dates <- sub("^([0-9]{4})/([0-9]{1,2})/([0-9]{1,2})$", "\\1-\\2-\\3", dates)
  dates <- sub("^([0-9]{1,2})/([0-9]{1,2})/([0-9]{4})$", "\\3-\\1-\\2", dates)
  valid_shape <- grepl("^[0-9]{4}-[0-9]{1,2}-[0-9]{1,2}$", dates)
  dates <- as.Date(ifelse(valid_shape, dates, NA_character_), format = "%Y-%m-%d")
  bad <- which(is.na(dates))[1L]
  if (!is.na(bad)) {
    csv_error(lines[bad], column, "use a valid date. Use YYYY-MM, YYYY-MM-DD, YYYY/MM/DD or M/D/YYYY")
  }
  format(dates, "%Y-%m")
}

prepare_formula <- function(text, label) {
  formula <- tryCatch(stats::as.formula(text, env = asNamespace("stats")), error = function(error) NULL)
  if (is.null(formula) || length(formula) != 2L) {
    stop("use a formula starting with ~ for --model-", label)
  }
  formula
}

predict_experiment <- function(formula, variables, data, outcome, training, holdout,
                               lines, labels, label, arm) {
  frame <- data[variables]
  rownames(frame) <- as.character(lines)
  for (variable in names(frame)[vapply(frame, is.character, logical(1))]) {
    absent <- which(!frame[[variable]][holdout] %in% frame[[variable]][training])[1L]
    if (!is.na(absent)) {
      csv_error(lines[holdout[absent]], encodeString(labels[[variable]], quote = "'"),
                paste("category absent from", arm, "training rows. Choose training rows with this value or remove the predictor"))
    }
  }
  formula <- call("~", quote(.experiment_outcome), formula[[2L]])
  formula <- stats::as.formula(formula, env = asNamespace("stats"))
  fit_error <- function(error) {
    stop("model ", label, ", ", arm, " training rows (starting at line ",
         lines[training[1L]], "), formula ", deparse1(formula[[3L]]),
         ": ", conditionMessage(error), ". Check the formula and its predictor columns")
  }
  training_data <- frame[training, , drop = FALSE]
  training_data$.experiment_outcome <- outcome[training]
  model <- tryCatch(stats::lm(formula, data = training_data,
                             na.action = stats::na.fail), error = fit_error, warning = fit_error)
  if (anyNA(stats::coef(model))) {
    stop("model ", label, ", ", arm, " training rows (starting at line ", lines[training[1L]],
         "): some terms cannot be fitted. Use more varied training rows or remove redundant terms")
  }
  predicted <- tryCatch(stats::predict(model, newdata = frame[holdout, , drop = FALSE]),
                        error = function(error) {
                          stop("model ", label, ", ", arm, " predictions (starting at line ",
                               lines[holdout[1L]], "): ", conditionMessage(error),
                               ". Check the formula and its predictor columns")
                        })
  bad <- which(!is.finite(predicted))[1L]
  if (!is.na(bad)) {
    csv_error(lines[holdout[bad]], paste0("'model ", label, " formula'"),
              "prediction is not finite. Check the formula and the predictor values")
  }
  predicted
}

markdown_text <- function(value) {
  value <- gsub("&", "&amp;", value, fixed = TRUE)
  value <- gsub("|", "&#124;", value, fixed = TRUE)
  value <- gsub("<", "&lt;", value, fixed = TRUE)
  gsub(">", "&gt;", value, fixed = TRUE)
}

write_experiment <- function(result, options, input) {
  path <- options$output
  if (normalizePath(input, mustWork = TRUE) == normalizePath(path, mustWork = FALSE)) {
    stop("choose an --output path different from the input")
  }
  if (dir.exists(path) || !dir.exists(dirname(path))) {
    stop("choose an --output file in an existing directory: ", encodeString(path, quote = "'"))
  }
  scratch <- tempfile(tmpdir = dirname(path))
  on.exit(unlink(scratch))
  if (options$format == "csv") {
    quote_csv <- function(value) paste0('"', gsub('"', '""', value, fixed = TRUE), '"')
    columns <- lapply(result, function(column) {
      if (!is.numeric(column)) return(quote_csv(column))
      text <- sprintf("%.15g", column)
      # Keep a probability just below 1, and other values that need more digits.
      rounded <- as.numeric(text) != column
      text[rounded] <- sprintf("%.17g", column[rounded])
      text
    })
    lines <- c(paste0("\ufeff", paste(quote_csv(names(result)), collapse = ",")),
               do.call(paste, c(unname(columns), sep = ",")))
  } else {
    values <- lapply(result[seq_len(8L)], function(column) {
      if (is.numeric(column)) sprintf("%.6g", column) else markdown_text(column)
    })
    headings <- c(markdown_text(names(result)[1L]), "Observed outcome", "Treatment (0 or 1)",
                  "Assignment probability", "A control prediction", "A treated prediction",
                  "B control prediction", "B treated prediction")
    row <- function(values) paste0("| ", paste(values, collapse = " | "), " |")
    metadata <- result[-seq_len(8L)]
    lines <- c("# Held-out predictions", "",
               paste("- ", names(metadata), ": ", markdown_text(unlist(metadata[1L, ])), sep = ""),
               "", row(headings), row(rep("---", length(headings))),
               paste0("| ", do.call(paste, c(unname(values), sep = " | ")), " |"))
  }
  write_error <- function(...) {
    stop("could not write ", encodeString(path, quote = "'"), ". Check the output path and permissions")
  }
  tryCatch(writeLines(enc2utf8(lines), scratch, useBytes = TRUE),
           error = write_error, warning = write_error)
  if (!suppressWarnings(file.rename(scratch, path))) write_error()
}

prepare_experiment <- function(input, options) {
  raw_columns <- unlist(options[c("id", "date", "treatment", "probability", "outcome")])
  columns <- tolower(trimws(raw_columns))
  if (anyDuplicated(columns)) stop("use different columns for ID, date, treatment, probability and outcome")
  formulas <- Map(prepare_formula, options[c("model-a", "model-b")], c("a", "b"))
  variables <- lapply(formulas, all.vars)
  predictors <- unique(unlist(variables, use.names = FALSE))
  predictor_keys <- tolower(trimws(predictors))
  if (any(predictor_keys %in% c(columns, ".", ".experiment_outcome"))) {
    stop("list the pre-treatment predictors in each formula. Leave out the ID, date, treatment, probability and outcome")
  }
  categorical <- tolower(trimws(options$categorical))
  if (any(!categorical %in% predictor_keys)) stop("use --categorical only for columns in a model formula")
  table <- read_csv_table(input, unique(c(columns, predictor_keys)))
  idx <- match(columns, table$header)
  fields <- table$data
  lines <- table$lines[-1L]
  label <- function(index) encodeString(table$labels[index], quote = "'")
  metadata <- list("Training month" = options$train, "Holdout month" = options$holdout,
                   "Outcome unit" = options$unit, "Model A formula" = options[["model-a"]],
                   "Model B formula" = options[["model-b"]])
  predicted_columns <- c("y", "a", "q", "m0_a", "m1_a", "m0_b", "m1_b")
  if (columns["id"] %in% tolower(c(predicted_columns, names(metadata)))) {
    csv_error(table$lines[1L], label(idx[1L]), "this name is used in the output. Rename the ID column")
  }
  months <- experiment_months(field_values(fields[, idx[2L]]), label(idx[2L]), lines)
  if (!options$train %in% months) {
    csv_error(table$lines[1L], label(idx[2L]), "no rows for the training month. Check --train")
  }
  if (!options$holdout %in% months) {
    csv_error(table$lines[1L], label(idx[2L]), "no rows for the holdout month. Check --holdout")
  }
  keep <- months %in% c(options$train, options$holdout)
  fields <- fields[keep, , drop = FALSE]
  lines <- lines[keep]
  training <- which(months[keep] == options$train)
  holdout <- which(months[keep] == options$holdout)
  ids <- field_values(fields[, idx[1L]], preserve_quoted_spaces = TRUE)
  missing_id <- which(!nzchar(trimws(ids)))[1L]
  if (!is.na(missing_id)) csv_error(lines[missing_id], label(idx[1L]), "supply an ID")
  duplicate <- anyDuplicated(ids)
  if (duplicate) csv_error(lines[duplicate], label(idx[1L]), "use a unique ID across both months")
  treatment <- numeric_column(fields[, idx[3L]], table$labels[idx[3L]], lines, role = "a")
  q <- numeric_column(fields[, idx[4L]], table$labels[idx[4L]], lines, role = "assignment_probability")
  y <- numeric_column(fields[, idx[5L]], table$labels[idx[5L]], lines, role = "y")
  for (period in list(training, holdout)) {
    if (!all(0:1 %in% treatment[period])) {
      csv_error(lines[period[1L]], label(idx[3L]), "include both treatment groups in each month")
    }
  }
  predictor_indices <- match(predictor_keys, table$header)
  labels <- setNames(table$labels[predictor_indices], predictors)
  data <- setNames(lapply(seq_along(predictors), function(i) {
    field <- fields[, predictor_indices[i]]
    if (!predictor_keys[i] %in% categorical) {
      return(numeric_column(field, labels[i], lines, role = "predictor"))
    }
    value <- field_values(field)
    missing <- which(!nzchar(value))[1L]
    if (!is.na(missing)) csv_error(lines[missing], label(predictor_indices[i]), "supply a category")
    value
  }), predictors)
  data <- as.data.frame(data, check.names = FALSE)
  if (!length(data)) data <- data.frame(row.names = seq_along(lines))
  result <- data.frame(id = ids[holdout], y = y[holdout], a = treatment[holdout], q = q[holdout])
  names(result)[1L] <- table$labels[idx[1L]]
  for (model in seq_along(formulas)) {
    for (arm in 0:1) {
      name <- paste0("m", arm, "_", letters[model])
      result[[name]] <- predict_experiment(
        formulas[[model]], variables[[model]], data, y, training[treatment[training] == arm],
        holdout, lines, labels, LETTERS[model], c("control", "treated")[arm + 1L])
    }
  }
  result[names(metadata)] <- metadata
  write_experiment(result, options, input)
  cat(sprintf("Prepared predictions for %d held-out rows using %d training rows.\n",
              length(holdout), length(training)))
  cat("Wrote ", options$output, ".\n", sep = "")
}

prepare_command <- function(args) {
  if (identical(args, "--help")) {
    prepare_help()
    return(0L)
  }
  if (!length(args) || startsWith(args[1L], "--")) {
    cat("Supply an experiment CSV. See --prepare --help.\n", file = stderr())
    return(2L)
  }
  tryCatch({
    prepare_experiment(args[1L], parse_prepare_options(args[-1L]))
    0L
  }, error = function(error) {
    message <- conditionMessage(error)
    if (!startsWith(message, "cannot read CSV file ")) {
      message <- paste0(encodeString(args[1L], quote = "'"), ": ", message)
    }
    cat("Error: ", message, "\n", sep = "", file = stderr())
    1L
  })
}
