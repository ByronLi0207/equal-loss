prepare_options <- c("output", "id", "date", "treatment", "probability", "outcome",
                     "train", "holdout", "model-a", "model-b")

prepare_help <- function() {
  cat("Usage: Rscript --vanilla scripts/compare-aipw.R --prepare <experiment.csv>",
      "       --output <path> --id <column> --date <column>",
      "       --treatment <column> --probability <column> --outcome <column>",
      "       --train <YYYY-MM> --holdout <YYYY-MM>",
      "       --model-a '~ predictor' --model-b '~ predictor + another'",
       "       [--categorical <column>]",
       "       [--campaign-id <id> --snapshot-date <YYYY-MM-DD> --unit <outcome unit>",
       "        [--tolerance <difference>] [--run-record <settings.csv>]]", "",
      "Fit each formula separately in the control and treated training rows.",
      "Write a CSV of held-out predictions with the original IDs.",
      "Use the recorded assignment probabilities between 0 and 1.",
      "Predictors are numeric unless listed with --categorical (repeat as needed).",
       "Set the campaign ID, snapshot date and unit together to save the report settings.",
       "Use --run-record to save settings separately and start the predictions CSV with its header.",
      sep = "\n")
}

parse_prepare_options <- function(args) {
  if (length(args) %% 2L != 0L) stop("give each option a value. See --prepare --help")
  keys <- args[seq_along(args) %% 2L == 1L]
  values <- args[seq_along(args) %% 2L == 0L]
  record_options <- c("campaign-id", "snapshot-date", "unit", "tolerance")
  allowed <- paste0("--", c(prepare_options, "categorical", "format", record_options, "run-record"))
  bad <- which(!keys %in% allowed | startsWith(values, "--") | !nzchar(trimws(values)))[1L]
  if (!is.na(bad)) stop("check option ", keys[bad], " and its value. See --prepare --help")
  keys <- substring(keys, 3L)
  single <- keys[keys != "categorical"]
  if (anyDuplicated(single)) stop("set --", single[anyDuplicated(single)], " once")
  missing <- setdiff(prepare_options, keys)
  if (length(missing)) stop("supply --", missing[1L], ". See --prepare --help")
  options <- as.list(setNames(values[keys != "categorical"], single))
  options$categorical <- values[keys == "categorical"]
  if (any(grepl("[\r\n]", unlist(options[c("model-a", "model-b")])))) {
    stop("put each formula on one line")
  }
  if (!is.null(options$format) && options$format != "csv") stop("set --format to csv")
  validate_months(options$train, options$holdout)
  if (any(c(setdiff(record_options, "unit"), "run-record") %in% keys)) {
    missing <- setdiff(record_options[1:3], keys)
    if (length(missing)) stop("supply --", missing[1L], " to save the report settings")
    if (any(grepl("[\r\n]", values[keys != "output"]))) stop("put each saved setting on one line")
    if (!valid_snapshot(options$`snapshot-date`)) stop("use a valid --snapshot-date in YYYY-MM-DD format")
    if (!is.null(options$tolerance) && is.na(read_tolerance(options$tolerance))) stop(tolerance_fix)
  }
  options
}

year_last_slash_date <- "^([0-9]{1,2})/([0-9]{1,2})/([0-9]{4})$"

experiment_months <- function(values, column, lines) {
  dates <- sub("^([0-9]{4}-[0-9]{2})$", "\\1-01", values)
  dates <- sub("^([0-9]{4})/([0-9]{1,2})/([0-9]{1,2})$", "\\1-\\2-\\3", dates)
  dates <- sub(year_last_slash_date, "\\3-\\1-\\2", dates)
  valid_shape <- grepl("^[0-9]{4}-[0-9]{1,2}-[0-9]{1,2}$", dates)
  dates <- as.Date(ifelse(valid_shape, dates, NA_character_), format = "%Y-%m-%d")
  bad <- which(is.na(dates))[1L]
  if (!is.na(bad)) {
    csv_error(lines[bad], column,
              paste("use a valid date. Use YYYY-MM, YYYY-MM-DD, YYYY/MM/DD or M/D/YYYY (month first).",
                    "For day-first dates, re-export the column as YYYY-MM-DD."))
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

write_experiment <- function(result, path, input, settings = NULL, run_record = NULL) {
  check_output_path(path, input)
  preamble <- character()
  if (!is.null(settings)) {
    settings <- settings[names(run_labels)]
    labels <- rep(unname(run_labels), lengths(settings))
    values <- unlist(settings, use.names = FALSE)
    if (is.null(run_record)) {
      preamble <- c(paste0("Equal-loss run,", run_version, ",,,,,,"),
                    paste0(quote_csv(labels), ",", quote_csv(values), ",,,,,,"), "")
    }
  }
  lines <- c(preamble, csv_output_lines(result))
  lines[1L] <- paste0("\ufeff", lines[1L])
  if (is.null(run_record)) {
    write_output_lines(lines, path)
  } else {
    check_output_path(run_record, input, "--run-record")
    predictions_file <- stage_output_lines(lines, path)
    on.exit(unlink(predictions_file))
    # The final paths may not exist yet. Use the staged file to test case sensitivity.
    case_alias <- file.path(dirname(predictions_file), toupper(basename(predictions_file)))
    check_output_path(run_record, path, "--run-record", ignore_case = file.exists(case_alias))
    checksum <- unname(tools::md5sum(predictions_file))
    record <- list(Setting = c(unname(run_record_fields), labels),
                   Value = c(run_version, checksum, values))
    record_lines <- csv_output_lines(record)
    record_lines[1L] <- paste0("\ufeff", record_lines[1L])
    record_file <- stage_output_lines(record_lines, run_record)
    on.exit(unlink(record_file), add = TRUE)
    publish_output(predictions_file, path)
    check_output_path(run_record, path, "--run-record")
    publish_output(record_file, run_record)
  }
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
  required <- trimws(c(raw_columns, predictors))
  table <- read_csv_table(input, required[!duplicated(c(columns, predictor_keys))])
  idx <- match(columns, table$header)
  fields <- table$data
  lines <- table$lines[-1L]
  label <- function(index) encodeString(table$labels[index], quote = "'")
  recorded <- !is.null(options$`campaign-id`)
  predicted_columns <- if (recorded) unname(prediction_fields) else names(prediction_fields)
  if (columns["id"] %in% tolower(predicted_columns)) {
    csv_error(table$lines[1L], label(idx[1L]), "this name is used in the output. Rename the ID column")
  }
  date_values <- field_values(fields[, idx[2L]])
  months <- experiment_months(date_values, label(idx[2L]), lines)
  periods <- c(train = "training", holdout = "holdout")
  for (option in names(periods)) {
    month <- options[[option]]
    if (month %in% months) next
    slash_dates <- date_values[grepl(year_last_slash_date, date_values)]
    swapped_months <- format(as.Date(slash_dates, format = "%d/%m/%Y"), "%Y-%m")
    fix <- paste0("Check --", option)
    if (month %in% swapped_months) {
      fix <- paste("Some dates would fall in", month, "if read day first.",
                   "Slash dates ending in the year are read month first.",
                   "For day-first dates, re-export the column as YYYY-MM-DD.")
    }
    csv_error(table$lines[1L], label(idx[2L]), paste("no rows for the", periods[[option]], "month.", fix))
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
  settings <- NULL
  if (recorded) {
    if (grepl("[\r\n]", input)) stop("use a source CSV path on one line")
    settings <- options
    settings$source <- input
    settings[c("id", "date", "treatment", "probability", "outcome")] <- as.list(table$labels[idx])
    settings$categorical <- table$labels[match(unique(categorical), table$header)]
    names(result)[-1L] <- predicted_columns
  }
  write_experiment(result, options$output, input, settings, options$`run-record`)
  cat(sprintf("Prepared predictions for %d held-out rows using %d training rows.\n",
              length(holdout), length(training)))
  cat("Wrote ", options$output, ".\n", sep = "")
  if (!is.null(options$`run-record`)) cat("Wrote ", options$`run-record`, ".\n", sep = "")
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
