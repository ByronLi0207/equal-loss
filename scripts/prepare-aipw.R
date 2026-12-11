prepare_options <- c("output", "id", "date", "treatment", "probability", "outcome",
                     "train", "holdout", "model-a", "model-b")
prepare_month_options <- c("date", "train", "holdout")

prepare_help <- function() {
  cat("Usage: Rscript --vanilla scripts/compare-aipw.R --prepare <experiment.csv>",
      "       --output <path> --id <column>",
      "       --treatment <column> --probability <column> --outcome <column>",
      "       (--date <column> --train <YYYY-MM> --holdout <YYYY-MM> [--date-order mdy|dmy] | --folds <K>)",
      "       --model-a '~ predictor' --model-b '~ predictor + another'",
       "       [--categorical <column>] [--input-format csv2]",
       "       [--campaign-id <id> --snapshot-date <YYYY-MM-DD> --unit <outcome unit>",
       "        [--tolerance <difference>] [--run-record <settings.csv>]]", "",
      "Fit each formula separately in the control and treated training rows.",
      "Write a CSV of held-out predictions with the original IDs.",
      "For month splits, year-last slash dates are month first unless you set --date-order dmy.",
      "Timestamps with Z or a signed UTC offset use the calendar date written in the source.",
      "With --folds, hold out each fold once and use all rows in the CSV.",
      "Use the recorded assignment probabilities between 0 and 1.",
      "Predictors are numeric unless listed with --categorical (repeat as needed).",
      "Use --input-format csv2 for semicolon-separated experiments with decimal commas.",
       "In month mode, set the campaign ID, snapshot date and unit together to save report settings.",
       "Use --run-record to save settings separately and start the predictions CSV with its header.",
      sep = "\n")
}

parse_prepare_options <- function(args) {
  if (length(args) %% 2L != 0L) stop("give each option a value. See --prepare --help")
  keys <- args[seq_along(args) %% 2L == 1L]
  values <- args[seq_along(args) %% 2L == 0L]
  record_options <- c("campaign-id", "snapshot-date", "unit", "tolerance")
  allowed <- paste0("--", c(prepare_options, "date-order", "folds", "categorical", "format", "input-format",
                           record_options, "run-record"))
  bad <- which(!keys %in% allowed | startsWith(values, "--") | !nzchar(trimws(values)))[1L]
  if (!is.na(bad)) stop("check option ", keys[bad], " and its value. See --prepare --help")
  keys <- substring(keys, 3L)
  single <- keys[keys != "categorical"]
  if (anyDuplicated(single)) stop("set --", single[anyDuplicated(single)], " once")
  required <- if ("folds" %in% keys) setdiff(prepare_options, prepare_month_options) else prepare_options
  missing <- setdiff(required, keys)
  if (length(missing)) stop("supply --", missing[1L], ". See --prepare --help")
  options <- as.list(setNames(values[keys != "categorical"], single))
  options$categorical <- values[keys == "categorical"]
  if (any(grepl("[\r\n]", unlist(options[c("model-a", "model-b")])))) {
    stop("put each formula on one line")
  }
  if (!is.null(options$format) && options$format != "csv") stop("set --format to csv")
  if (!is.null(options$`input-format`) && options$`input-format` != "csv2") {
    stop("use csv2 for --input-format")
  }
  saved_record <- intersect(c(setdiff(record_options, "unit"), "run-record"), keys)
  if (is.null(options$folds)) {
    validate_months(options$train, options$holdout)
    if (!is.null(options$`date-order`) && !options$`date-order` %in% c("mdy", "dmy")) {
      stop("use mdy or dmy for --date-order")
    }
  } else {
    conflicts <- intersect(c(prepare_month_options, "date-order", saved_record), keys)
    if (length(conflicts)) stop("omit --", conflicts[1L], " with --folds")
    folds <- suppressWarnings(as.integer(options$folds))
    if (!grepl("^[0-9]+$", options$folds) || is.na(folds) || folds < 2L) {
      stop("set --folds to an integer of at least 2")
    }
    options$folds <- folds
  }
  if (length(saved_record)) {
    missing <- setdiff(record_options[1:3], keys)
    if (length(missing)) stop("supply --", missing[1L], " to save the report settings")
    if (any(grepl("[\r\n]", values[keys != "output"]))) stop("put each saved setting on one line")
    if (!valid_snapshot(options$`snapshot-date`)) stop("use a valid --snapshot-date in YYYY-MM-DD format")
    if (!is.null(options$tolerance) && is.na(read_tolerance(options$tolerance))) stop(tolerance_fix)
  }
  options
}

year_last_slash_date <- "^([0-9]{1,2})/([0-9]{1,2})/([0-9]{4})$"

experiment_months <- function(values, column, lines, day_first = FALSE) {
  hour_minute <- "(?:[01][0-9]|2[0-3]):[0-5][0-9]"
  timestamp <- paste0("^([0-9]{4}-[0-9]{2}-[0-9]{2})[Tt]", hour_minute,
                      ":[0-5][0-9](?:\\.[0-9]+)?(?:[Zz]|[+-]", hour_minute, ")$")
  # Keep the source's calendar date for reporting by local assignment month.
  dates <- sub(timestamp, "\\1", values, perl = TRUE)
  dates <- sub("^([0-9]{4}-[0-9]{2})$", "\\1-01", dates)
  dates <- sub("^([0-9]{4})/([0-9]{1,2})/([0-9]{1,2})$", "\\1-\\2-\\3", dates)
  year_month_day <- if (day_first) "\\3-\\2-\\1" else "\\3-\\1-\\2"
  dates <- sub(year_last_slash_date, year_month_day, dates)
  valid_shape <- grepl("^[0-9]{4}-[0-9]{1,2}-[0-9]{1,2}$", dates)
  dates <- as.Date(ifelse(valid_shape, dates, NA_character_), format = "%Y-%m-%d")
  bad <- which(is.na(dates))[1L]
  if (!is.na(bad)) {
    fix <- if (day_first) {
      "D/M/YYYY (day first). For month-first slash dates, use --date-order mdy."
    } else {
      "M/D/YYYY (month first). For day-first dates, re-export the column as YYYY-MM-DD."
    }
    csv_error(lines[bad], column, paste("use a valid date. Use YYYY-MM, YYYY-MM-DD, YYYY/MM/DD or", fix,
                                       "For timestamps, use YYYY-MM-DDTHH:MM:SS with Z or a signed HH:MM offset."))
  }
  format(dates, "%Y-%m")
}

experiment_month_rows <- function(table, date_column, options) {
  label <- encodeString(table$labels[date_column], quote = "'")
  date_values <- field_values(table$data[, date_column])
  day_first <- identical(options$`date-order`, "dmy")
  months <- experiment_months(date_values, label, table$lines[-1L], day_first)
  periods <- c(train = "training", holdout = "holdout")
  for (option in names(periods)) {
    month <- options[[option]]
    if (month %in% months) next
    slash_dates <- date_values[grepl(year_last_slash_date, date_values)]
    swapped_order <- if (day_first) "%m/%d/%Y" else "%d/%m/%Y"
    swapped_months <- format(as.Date(slash_dates, format = swapped_order), "%Y-%m")
    fix <- paste0("Check --", option)
    if (month %in% swapped_months) {
      fix <- if (day_first) {
        paste("Some dates would fall in", month, "if read month first.",
              "Use --date-order mdy for month-first slash dates.")
      } else {
        paste("Some dates would fall in", month, "if read day first.",
              "Slash dates ending in the year are read month first.",
              "For day-first dates, re-export the column as YYYY-MM-DD.")
      }
    }
    csv_error(table$lines[1L], label, paste("no rows for the", periods[[option]], "month.", fix))
  }
  list(training = which(months == options$train), holdout = which(months == options$holdout))
}

prepare_column_indices <- function(table, columns) {
  keys <- tolower(trimws(columns))
  indices <- match(keys, table$header)
  separator_alias <- function(names) {
    gsub("[\\h_-]+", "_", trimws(names, whitespace = "[\\h]"), perl = TRUE)
  }
  header_aliases <- separator_alias(table$header)
  for (i in which(is.na(indices))) {
    alias <- separator_alias(keys[i])
    candidates <- which(header_aliases == alias)
    if (length(candidates) > 1L) {
      labels <- paste(encodeString(table$labels[candidates], quote = "'"), collapse = ", ")
      csv_error(table$lines[1L], encodeString(columns[i], quote = "'"),
                paste0("matches more than one header (", labels, "). Use the exact exported header."))
    }
    if (length(candidates) == 1L) indices[i] <- candidates
  }
  missing <- columns[is.na(indices)]
  if (length(missing)) {
    problem <- if (length(missing) == 1L) "required column is missing." else "required columns are missing."
    available <- encodeString(table$labels[nzchar(table$labels)], quote = "'")
    csv_error(table$lines[1L], encodeString(unique(trimws(missing)), quote = "'"),
              paste0(problem, " Add the missing columns or rename existing headers to match.",
                     " Available headers are ", paste(available, collapse = ", "), "."))
  }
  indices
}

experiment_folds <- function(treatment, folds, header_line, column) {
  counts <- tabulate(treatment + 1L, nbins = 2L)
  smaller <- min(counts)
  if (smaller < folds) {
    fix <- if (smaller < 2L) {
      "Re-export with at least two rows in each treatment group."
    } else {
      sprintf("Lower --folds to %d or re-export with enough rows in both groups.", smaller)
    }
    csv_error(header_line, column,
              sprintf("--folds %d needs at least %d rows in each treatment group. Found %d control and %d treated. %s",
                      folds, folds, counts[1L], counts[2L], fix))
  }
  # Shuffle within each arm before balancing. Use the same split for both models.
  set.seed(2026L, kind = "Mersenne-Twister", normal.kind = "Inversion", sample.kind = "Rejection")
  assignment <- integer(length(treatment))
  for (arm in 0:1) {
    rows <- which(treatment == arm)
    assignment[rows[sample.int(length(rows))]] <- rep_len(seq_len(folds), length(rows))
  }
  assignment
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
  prediction_warnings <- list()
  predicted <- tryCatch(
    withCallingHandlers(stats::predict(model, newdata = frame[holdout, , drop = FALSE]),
                        warning = function(condition) {
                          prediction_warnings[[length(prediction_warnings) + 1L]] <<- condition
                          invokeRestart("muffleWarning")
                        }),
    error = function(error) {
      stop("model ", label, ", ", arm, " predictions (starting at line ",
           lines[holdout[1L]], "): ", conditionMessage(error),
           ". Check the formula and its predictor columns")
    })
  bad <- which(!is.finite(predicted))[1L]
  if (!is.na(bad)) {
    columns <- unique(encodeString(labels[variables], quote = "'"))
    if (!length(columns)) columns <- paste0("'model ", label, " formula'")
    csv_error(lines[holdout[bad]], columns,
              paste0("model ", label, ", ", arm, " prediction is not finite for ", deparse1(formula[[3L]]),
                     ". Use values in the domain of the formula or revise the formula."))
  }
  for (condition in prediction_warnings) warning(condition)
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
  crossfit <- !is.null(options$folds)
  csv2 <- identical(options$`input-format`, "csv2")
  roles <- c("id", if (!crossfit) "date", "treatment", "probability", "outcome")
  raw_columns <- unlist(options[roles])
  formulas <- Map(prepare_formula, options[c("model-a", "model-b")], c("a", "b"))
  variables <- lapply(formulas, all.vars)
  predictors <- unique(unlist(variables, use.names = FALSE))
  predictor_keys <- tolower(trimws(predictors))
  if (any(predictor_keys %in% c(tolower(trimws(raw_columns)), ".", ".experiment_outcome"))) {
    stop("list the pre-treatment predictors in each formula. Leave out the ID, date, treatment, probability and outcome")
  }
  table <- read_csv_table(input, character(), min_rows = if (crossfit) 1L else 2L,
                          delimiter = if (csv2) ";" else ",")
  selected <- prepare_column_indices(table, c(raw_columns, predictors))
  idx <- setNames(head(selected, length(raw_columns)), roles)
  predictor_indices <- tail(selected, length(predictors))
  if (anyDuplicated(idx)) stop("use different columns for ID, date, treatment, probability and outcome")
  if (any(predictor_indices %in% idx)) {
    stop("list the pre-treatment predictors in each formula. Leave out the ID, date, treatment, probability and outcome")
  }
  categorical <- unique(prepare_column_indices(table, options$categorical))
  if (any(!categorical %in% predictor_indices)) stop("use --categorical only for columns in a model formula")
  label <- function(index) encodeString(table$labels[index], quote = "'")
  recorded <- !is.null(options$`campaign-id`)
  predicted_columns <- if (recorded) unname(prediction_fields) else names(prediction_fields)
  id_column <- idx[["id"]]
  if (table$header[id_column] %in% tolower(predicted_columns)) {
    csv_error(table$lines[1L], label(id_column), "this name is used in the output. Rename the ID column")
  }
  keep <- seq_len(nrow(table$data))
  if (!crossfit) {
    months <- experiment_month_rows(table, idx[["date"]], options)
    keep <- sort(c(months$training, months$holdout))
  }
  fields <- table$data[keep, , drop = FALSE]
  lines <- table$lines[keep + 1L]
  ids <- field_values(fields[, id_column], preserve_quoted_spaces = TRUE)
  missing_id <- which(!nzchar(trimws(ids)))[1L]
  if (!is.na(missing_id)) csv_error(lines[missing_id], label(id_column), "supply an ID")
  duplicate <- anyDuplicated(ids)
  if (duplicate) {
    scope <- if (crossfit) "across all rows" else "across both months"
    csv_error(lines[duplicate], label(id_column), paste("use a unique ID", scope))
  }
  treatment_column <- idx[["treatment"]]
  treatment <- numeric_column(fields[, treatment_column], table$labels[treatment_column], lines,
                              role = "a", decimal_comma = csv2)
  probability_column <- idx[["probability"]]
  q <- numeric_column(fields[, probability_column], table$labels[probability_column], lines,
                      role = "assignment_probability", decimal_comma = csv2)
  outcome_column <- idx[["outcome"]]
  y <- numeric_column(fields[, outcome_column], table$labels[outcome_column], lines,
                      role = "y", decimal_comma = csv2)
  if (crossfit) {
    assignment <- experiment_folds(treatment, options$folds, table$lines[1L], label(treatment_column))
    evaluation <- seq_along(ids)
    holdouts <- split(evaluation, assignment)
  } else {
    monthly_training <- match(months$training, keep)
    holdout <- match(months$holdout, keep)
    for (period in list(monthly_training, holdout)) {
      if (!all(0:1 %in% treatment[period])) {
        csv_error(lines[period[1L]], label(treatment_column), "include both treatment groups in each month")
      }
    }
    evaluation <- holdout
    holdouts <- list(holdout)
  }
  labels <- setNames(table$labels[predictor_indices], predictors)
  data <- setNames(lapply(seq_along(predictors), function(i) {
    field <- fields[, predictor_indices[i]]
    if (!predictor_indices[i] %in% categorical) {
      return(numeric_column(field, labels[i], lines, role = "predictor", decimal_comma = csv2))
    }
    value <- field_values(field)
    missing <- which(!nzchar(value))[1L]
    if (!is.na(missing)) csv_error(lines[missing], label(predictor_indices[i]), "supply a category")
    value
  }), predictors)
  data <- as.data.frame(data, check.names = FALSE)
  if (!length(data)) data <- data.frame(row.names = seq_along(lines))
  result <- data.frame(id = ids[evaluation], y = y[evaluation], a = treatment[evaluation], q = q[evaluation])
  names(result)[1L] <- table$labels[id_column]
  prediction_names <- setdiff(names(prediction_fields), c("y", "a", "q"))
  predicted <- matrix(NA_real_, nrow = length(ids), ncol = length(prediction_names),
                      dimnames = list(NULL, prediction_names))
  for (fold in seq_along(holdouts)) {
    training <- if (crossfit) which(assignment != fold) else monthly_training
    holdout <- holdouts[[fold]]
    for (model in seq_along(formulas)) {
      for (arm in 0:1) {
        name <- paste0("m", arm, "_", letters[model])
        group <- c("control", "treated")[arm + 1L]
        training_label <- if (crossfit) paste("fold", fold, group) else group
        predicted[holdout, name] <- predict_experiment(
          formulas[[model]], variables[[model]], data, y, training[treatment[training] == arm],
          holdout, lines, labels, LETTERS[model], training_label)
      }
    }
  }
  result <- cbind(result, as.data.frame(predicted[evaluation, , drop = FALSE]))
  settings <- NULL
  if (recorded) {
    if (grepl("[\r\n]", input)) stop("use a source CSV path on one line")
    settings <- options
    settings$source <- input
    settings[roles] <- as.list(table$labels[idx])
    settings$categorical <- table$labels[categorical]
    names(result)[-1L] <- predicted_columns
  }
  write_experiment(result, options$output, input, settings, options$`run-record`)
  if (crossfit) {
    cat(sprintf("Prepared out-of-fold predictions for %d rows using %d folds.\n", length(ids), options$folds))
  } else {
    cat(sprintf("Prepared predictions for %d held-out rows using %d training rows.\n",
                length(evaluation), length(monthly_training)))
  }
  if (crossfit || any(tolower(trimws(c(raw_columns, predictors))) != table$header[selected])) {
    roles[roles == "id"] <- "ID"
    mapping <- paste(roles, label(idx))
    if (length(predictor_indices)) {
      mapping <- c(mapping, paste("predictors", paste(label(unique(predictor_indices)), collapse = ", ")))
    }
    cat("Used columns: ", paste(mapping, collapse = ", "), ".\n", sep = "")
  }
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
