test_prepare_aipw <- function() {
  input <- tempfile("experiment ", tmpdir = ".work", fileext = ".csv")
  output <- tempfile("predictions ", tmpdir = ".work", fileext = ".csv")
  stdout <- tempfile(tmpdir = ".work")
  stderr <- tempfile(tmpdir = ".work")
  on.exit(unlink(c(input, output, stdout, stderr)))
  run <- function(args) {
    status <- system2(file.path(R.home("bin"), "Rscript"),
                      c("--vanilla", shQuote(c("scripts/compare-aipw.R", args))),
                      stdout = stdout, stderr = stderr)
    list(status = status, stdout = readLines(stdout), stderr = readLines(stderr))
  }

  rows <- c(" Customer ID , MONTH , Offered , Probability , Profit , X , Z",
            "T1,2026-10,0,.4,11,0,1", "T2,10/2/2026,0,.4,10,1,-2",
            "T3,2026-10-03,0,.4,15,2,1",
            "T4,2026-10,1,.6,16,0,1", "T5,2026-10,1,.6,15,1,-2",
            "T6,2026-10,1,.6,20,2,1", "",
            "0012,2026/11/2,0,.4,20,2,3",
            '"M\u00fcnchen|2",2026-11-03,1,.6,"1,250.5","1,250",-1',
            "Outside,2026-12,0,.4,,bad,")
  writeLines(enc2utf8(c(paste0("\ufeff", rows[1L]), rows[-1L])), input, useBytes = TRUE)
  args <- c("--prepare", input, "--output", output, "--id", "customer id",
            "--date", "month", "--treatment", "offered", "--probability", "probability",
            "--outcome", "profit", "--train", "2026-10", "--holdout", "2026-11",
            "--unit", "USD per customer", "--model-a", "~ x", "--model-b", "~ X + z")

  help <- run(c("--prepare", "--help"))
  stopifnot(help$status == 0L, any(grepl("--categorical", help$stdout, fixed = TRUE)))
  result <- run(c(args, "--format", "csv"))
  stopifnot(result$status == 0L, length(result$stderr) == 0L,
            grepl("2 held-out rows", result$stdout[1L], fixed = TRUE),
            grepl(basename(output), result$stdout[2L], fixed = TRUE),
            identical(readBin(output, "raw", n = 3L), as.raw(c(239, 187, 191))))
  saved <- readLines(output, encoding = "UTF-8")
  csv <- saved
  csv[1L] <- sub("^\ufeff", "", csv[1L])
  p <- read.csv(text = csv, check.names = FALSE, encoding = "UTF-8",
                colClasses = c("Customer ID" = "character"))
  stopifnot(identical(names(p), c("Customer ID", "y", "a", "q", "m0_a", "m1_a", "m0_b", "m1_b")),
            identical(enc2utf8(p[["Customer ID"]]), enc2utf8(c("0012", "M\u00fcnchen|2"))),
            identical(p$y, c(20, 1250.5)), identical(p$a, 0:1),
            identical(p$q, c(.4, .6)))
  # Training z is orthogonal to the intercept and x in each arm. The
  # fitted lines are 10 + 2x and 15 + 2x. Model B adds z to each line.
  stopifnot(max(abs(as.matrix(p[5:8]) - rbind(c(14, 19, 17, 22),
                                             c(2510, 2515, 2509, 2514)))) < 1e-9)
  pair <- run(c("--diagnostics", "--details", output))
  scores <- read.csv(text = pair$stdout)
  # A minus B removes the shared observed outcome. Differences are -3/.6
  # in the control row and -1/.6 in the treated row.
  stopifnot(pair$status == 0L, abs(scores$delta_ate + 10 / 3) < 1e-9)

  markdown <- run(c(args, "--format", "markdown"))
  stopifnot(markdown$status == 1L, length(markdown$stdout) == 0L,
            any(grepl("set --format to csv", markdown$stderr, fixed = TRUE)),
            identical(readLines(output, encoding = "UTF-8"), saved))

  reject <- function(data, line, column, fix, command = args) {
    writeLines(enc2utf8(data), input, useBytes = TRUE)
    result <- run(command)
    stopifnot(result$status == 1L, length(result$stdout) == 0L,
              length(result$stderr) == 1L, grepl(basename(input), result$stderr, fixed = TRUE),
              grepl(sprintf("line %d, column '%s'", line, column), result$stderr, fixed = TRUE),
              grepl(fix, result$stderr, fixed = TRUE),
              identical(readLines(output, encoding = "UTF-8"), saved))
  }
  bad <- rows
  bad[9L] <- sub("2026/11/2", "11/31/2026", bad[9L], fixed = TRUE)
  reject(bad, 9L, "MONTH", "Use YYYY-MM")
  bad[9L] <- sub("2026/11/2", "17/11/2026", rows[9L], fixed = TRUE)
  reject(bad, 9L, "MONTH", "For day-first dates, re-export the column as YYYY-MM-DD")
  day_first <- c(rows[1L], "T1,02/10/2026,0,.4,11,0,1", "H1,2/11/2026,1,.6,20,2,3")
  day_first_hint <- paste("Slash dates ending in the year are read month first.",
                          "For day-first dates, re-export the column as YYYY-MM-DD.")
  reject(day_first, 1L, "MONTH",
         paste("no rows for the training month. Some dates would fall in 2026-10 if read day first.",
               day_first_hint))
  february_train <- args
  february_train[match("--train", args) + 1L] <- "2026-02"
  reject(day_first, 1L, "MONTH",
         paste("no rows for the holdout month. Some dates would fall in 2026-11 if read day first.",
               day_first_hint), february_train)

  bad <- rows
  bad[9L] <- sub(",20,", ",,", bad[9L], fixed = TRUE)
  reject(bad, 9L, "Profit", "If the outcome is pending, wait until it is available and re-export")

  writeLines(enc2utf8(rows), input, useBytes = TRUE)
  guessed_header <- args
  guessed_header[match("--outcome", args) + 1L] <- "Profit (USD)"
  unavailable <- run(guessed_header)
  stopifnot("missing mapping shows the requested name and exported headers" =
              unavailable$status == 1L && length(unavailable$stdout) == 0L &&
              length(unavailable$stderr) == 1L &&
              grepl("line 1, column 'Profit (USD)'", unavailable$stderr, fixed = TRUE) &&
              grepl("Available headers are 'Customer ID', 'MONTH', 'Offered', 'Probability', 'Profit'",
                    unavailable$stderr, fixed = TRUE))

  excel <- rows
  excel[1L] <- sub(" X ", " Prior Orders ", excel[1L], fixed = TRUE)
  excel[nzchar(excel)] <- paste0(excel[nzchar(excel)], ',"",')
  excel[1L] <- paste0("\ufeff", excel[1L])
  write_excel <- function(data) {
    writeBin(charToRaw(enc2utf8(paste0(paste(data, collapse = "\r\n"), "\r\n"))), input)
  }
  excel_args <- args
  excel_args[match(c("--model-a", "--model-b"), args) + 1L] <-
    c("~ `Prior Orders`", "~ `Prior Orders` + z")
  write_excel(excel)
  padded <- run(excel_args)
  stopifnot("BOM and CRLF export discards empty trailing columns with identical predictions" =
              padded$status == 0L && length(padded$stderr) == 0L &&
              identical(readLines(output, encoding = "UTF-8"), saved))

  advising <- c(
    '\ufeffCustomer ID,Appointment Date,Offered,Probability,Profit,X,Z,Appointment_Date',
    'T1,1/10/2026,0,.4,11,0,1,unused', 'T2,02/10/2026,0,.4,10,1,-2,unused',
    'T3,2026-10-03,0,.4,15,2,1,unused',
    'T4,2026/10/01,1,.6,16,0,1,unused', 'T5,2026-10,1,.6,15,1,-2,unused',
    'T6,3/10/2026,1,.6,20,2,1,unused', '',
    '0012,02/11/2026,0,.4,20,2,3,unused',
    '"M\u00fcnchen|2",3/11/2026,1,.6,"1,250.5","1,250",-1,unused',
    'FEB-T1,10/02/2026,0,.4,11,0,1,unused', 'FEB-T2,10/02/2026,0,.4,10,1,-2,unused',
    'FEB-T3,10/02/2026,0,.4,15,2,1,unused', 'FEB-T4,10/02/2026,1,.6,16,0,1,unused',
    'FEB-T5,10/02/2026,1,.6,15,1,-2,unused', 'FEB-T6,10/02/2026,1,.6,20,2,1,unused',
    'FEB-H1,11/02/2026,0,.4,20,2,3,unused', 'FEB-H2,11/02/2026,1,.6,22,3,2,unused'
  )
  advising_args <- args
  advising_args[match("--date", args) + 1L] <- "Appointment Date"
  write_excel(advising)
  month_first <- run(advising_args)
  wrong_cohort <- readLines(output, encoding = "UTF-8")
  stopifnot(month_first$status == 0L, all(startsWith(wrong_cohort[2:3], '"FEB-H')))
  day_first_option <- c("--date-order", "dmy")
  day_first_run <- run(c(advising_args, day_first_option))
  if (day_first_run$status != 0L) {
    stop(paste(c("explicit day-first dates select the intended advising cohort",
                 sprintf("--prepare exit %d: %s", day_first_run$status, day_first_run$stderr)), collapse = "\n"))
  }
  stopifnot("explicit day-first dates equal ISO dates and keep the exact date header" =
              identical(readLines(output, encoding = "UTF-8"), saved))
  stopifnot("explicit month first preserves the default interpretation" =
              identical(run(c(advising_args, "--date-order", "mdy")), month_first) &&
              identical(readLines(output, encoding = "UTF-8"), wrong_cohort))
  write_excel(c(advising, "LEAP,29/2/2024,0,.4,,bad,,unused"))
  stopifnot("a real leap day outside the selected months is accepted" =
              run(c(advising_args, day_first_option))$status == 0L &&
              identical(readLines(output, encoding = "UTF-8"), saved))
  for (bad_date in c("29/2/2026", "31/11/2026", "11/31/2026", "")) {
    bad_advising <- advising
    bad_advising[9L] <- sub("02/11/2026", bad_date, bad_advising[9L], fixed = TRUE)
    reject(bad_advising, 9L, "Appointment Date", "D/M/YYYY (day first)",
           c(advising_args, day_first_option))
  }
  guessed_date <- advising_args
  guessed_date[match("--date", guessed_date) + 1L] <- "appointment-date"
  reject(advising, 1L, "appointment-date", "matches more than one header", c(guessed_date, day_first_option))
  february_rows <- c(advising[1L], advising[11:18])
  reject(february_rows, 1L, "Appointment Date", "Some dates would fall in 2026-10 if read month first.",
         c(advising_args, day_first_option))

  reject_order <- function(command, fix) {
    result <- run(command)
    stopifnot(result$status == 1L, length(result$stdout) == 0L, length(result$stderr) == 1L,
              grepl(fix, result$stderr, fixed = TRUE), identical(readLines(output, encoding = "UTF-8"), saved))
  }
  reject_order(c(advising_args, "--date-order", "ymd"), "use mdy or dmy for --date-order")
  fold_options <- match(c("--date", "--train", "--holdout"), advising_args)
  fold_args <- advising_args[-c(fold_options, fold_options + 1L)]
  reject_order(c(fold_args, "--folds", "2", day_first_option), "omit --date-order with --folds")
  write_excel(advising[1:2])
  reject_order(c(advising_args, day_first_option), "expected at least two data rows, found 1")

  timestamps <- rows
  timestamps[1L] <- paste0("\ufeff", sub("MONTH", "Assigned At", timestamps[1L], fixed = TRUE))
  timestamps[2L] <- sub("2026-10", "2026-10-01T00:05:00.125+02:00", timestamps[2L], fixed = TRUE)
  timestamps[3L] <- sub("10/2/2026", "2026-10-02t08:15:00z", timestamps[3L], fixed = TRUE)
  timestamps[9L] <- sub("2026/11/2", "2026-11-01T00:05:00+02:00", timestamps[9L], fixed = TRUE)
  timestamps[10L] <- sub("2026-11-03", "2026-11-30T23:58:59-05:00", timestamps[10L], fixed = TRUE)
  timestamps[11L] <- sub("2026-12", "2026-12-01T00:04:00+02:00", timestamps[11L], fixed = TRUE)
  timestamps[nzchar(timestamps)] <- paste0(timestamps[nzchar(timestamps)], ",bad")
  timestamps[1L] <- sub(",bad$", ",Assigned_At", timestamps[1L])
  timestamp_args <- args
  timestamp_args[match("--date", args) + 1L] <- "Assigned At"
  write_excel(timestamps)
  timestamp_run <- run(timestamp_args)
  if (timestamp_run$status != 0L) {
    stop("offset timestamps should keep the written month: ", timestamp_run$stderr)
  }
  stopifnot(!length(timestamp_run$stderr), identical(readLines(output, encoding = "UTF-8"), saved))
  for (value in c("2026-11-31T00:01:00Z", "2026-11-01T24:00:00Z", "2026-11-01T00:05:60Z",
                  "2026-11-01T00:05:00+02:60", "2026-11-01T00:05:00", "")) {
    malformed <- timestamps
    malformed[9L] <- sub("2026-11-01T00:05:00+02:00", value, malformed[9L], fixed = TRUE)
    reject(malformed, 9L, "Assigned At", "use a valid date", timestamp_args)
  }
  ambiguous_time <- timestamp_args
  ambiguous_time[match("--date", timestamp_args) + 1L] <- "assigned-at"
  reject(timestamps, 1L, "assigned-at", "matches more than one header", ambiguous_time)
  write_excel(timestamps[1:2])
  reject_order(timestamp_args, "expected at least two data rows, found 1")

  populated_tail <- excel
  populated_tail[9L] <- paste0(populated_tail[9L], "keep this")
  write_excel(populated_tail)
  unnamed <- run(excel_args)
  stopifnot("a value under a blank trailing header is reported at its row and column" =
              unnamed$status == 1L && length(unnamed$stdout) == 0L &&
              grepl("line 9, column 9", unnamed$stderr, fixed = TRUE) &&
              grepl("Name the column or remove it from the CSV", unnamed$stderr, fixed = TRUE) &&
              identical(readLines(output, encoding = "UTF-8"), saved))

  short_tail <- excel
  short_tail[9L] <- sub(",$", "", short_tail[9L])
  write_excel(short_tail)
  ragged <- run(excel_args)
  stopifnot("row width is validated before dropping any empty trailing columns" =
              ragged$status == 1L && length(ragged$stdout) == 0L &&
              grepl("line 9, column 9", ragged$stderr, fixed = TRUE) &&
              grepl("expected 9 fields, found 8", ragged$stderr, fixed = TRUE))

  bad[9L] <- sub("2026/11/2", "2026-10", rows[9L], fixed = TRUE)
  bad[10L] <- sub("2026-11-03", "2026-10-03", rows[10L], fixed = TRUE)
  reject(bad, 1L, "MONTH", "no rows for the holdout month. Check --holdout")
  bad[9L] <- sub("0012", "T1", rows[9L], fixed = TRUE)
  reject(bad, 9L, "Customer ID", "unique")
  bad[9L] <- sub(".4", "1", rows[9L], fixed = TRUE)
  reject(bad, 9L, "Probability", "strictly between")
  bad <- rows
  bad[10L] <- sub("1,250", "1,25", bad[10L], fixed = TRUE)
  reject(bad, 10L, "Profit", "decimal point")
  bad <- rows
  bad[10L] <- sub('"1,250",-1', '"1,25",-1', bad[10L], fixed = TRUE)
  reject(bad, 10L, "X", "decimal point")
  bad <- paste0(rows, c(", Channel", rep(",email", 6L), "", ",store", ",email", ","))
  bad[8L] <- ""
  factor_args <- c(args, "--categorical", "channel")
  factor_args[match("--model-b", factor_args) + 1L] <- "~ x + z + channel"
  reject(bad, 9L, "Channel", "absent from control training rows", factor_args)

  near_one <- rows
  near_one[10L] <- sub(",.6,", ",0.99999999999999989,", near_one[10L], fixed = TRUE)
  writeLines(enc2utf8(near_one), input, useBytes = TRUE)
  stopifnot(run(args)$status == 0L)
  stopifnot(run(c("--details", output))$status == 0L)

  sample_args <- args[-(match("--unit", args) + 0:1)]
  sample_args[2L] <- "examples/crm-offer.csv"
  sample_args[match(c("--id", "--date", "--treatment", "--probability", "--outcome",
                      "--model-a", "--model-b"), sample_args) + 1L] <-
    c("customer_id", "campaign_month", "offer_assigned", "offer_probability", "net_margin_30d_usd",
      "~ prior_30d_net_margin_usd + prior_30d_orders + assignment_channel",
      "~ prior_30d_net_margin_usd + prior_30d_orders + assignment_channel + prior_30d_app_sessions")
  sample <- run(c(sample_args, "--categorical", "assignment_channel"))
  stopifnot(sample$status == 0L, grepl("24 held-out rows", sample$stdout[1L], fixed = TRUE))
  comparison <- run(c("--details", output))
  estimates <- read.csv(text = comparison$stdout)
  # Fit each arm independently with the normal equations, then use the
  # observed-arm residual and its signed inverse probability weight.
  stopifnot(comparison$status == 0L, all(estimates$n == 24L),
            max(abs(estimates$ate - c(13.3280768, 13.9996527))) < 1e-6)
}

test_prepare_aipw()

test_crossfit_aipw <- function() {
  input <- tempfile(tmpdir = ".work", fileext = ".csv")
  output <- tempfile(tmpdir = ".work", fileext = ".csv")
  stdout <- tempfile(tmpdir = ".work")
  stderr <- tempfile(tmpdir = ".work")
  on.exit(unlink(c(input, output, stdout, stderr)))
  rows <- data.frame(
    "Customer ID" = sprintf("%04d", 1:8),
    "Offer Assigned" = c("FALSE", "TRUE", "fail", "pass", "false", "true", "FAIL", "PASS"),
    "Offer_Probability" = rep(c("25%", "75%"), 4),
    "Offer Probability" = "unused",
    "Net Margin" = c(2, 12, 3, 16, 6, 20, 11, 25),
    "Prior Spend" = rep(0:3, each = 2),
    "Other export field" = "unused",
    check.names = FALSE
  )
  write.csv(rows, input, row.names = FALSE)
  args <- c("--prepare", input, "--folds", "2", "--output", output,
            "--id", "Customer ID", "--treatment", "offer-assigned", "--probability", "offer_probability",
            "--outcome", "Net Margin", "--model-a", "~ prior_spend", "--model-b", "~ 1")
  run <- function(command) {
    system2(file.path(R.home("bin"), "Rscript"),
            c("--vanilla", shQuote(c("scripts/compare-aipw.R", command))), stdout = stdout, stderr = stderr)
  }
  status <- run(args)
  if (status != 0L) stop(paste(readLines(stderr), collapse = "\n"), call. = FALSE)
  summary <- readLines(stdout)
  stopifnot(length(readLines(stderr)) == 0L,
            identical(summary[1L], "Prepared out-of-fold predictions for 8 rows using 2 folds."),
            grepl("ID 'Customer ID', treatment 'Offer Assigned', probability 'Offer_Probability', outcome 'Net Margin', predictors 'Prior Spend'",
                  summary[2L], fixed = TRUE))
  predictions <- read.csv(output, fileEncoding = "UTF-8-BOM", check.names = FALSE,
                          colClasses = c("Customer ID" = "character"))
  stopifnot(identical(names(predictions), c("Customer ID", "y", "a", "q", "m0_a", "m1_a", "m0_b", "m1_b")),
            identical(predictions[["Customer ID"]], rows[["Customer ID"]]),
            identical(predictions$a, rep(0:1, 4L)),
            identical(predictions$q, rep(c(.25, .75), 4L)),
            all(predictions$y == rows[["Net Margin"]]))

  # Fold 1 trains on control x = 1, 3 and treated x = 1, 2. Fold 2 uses the complements.
  fold <- c(1, 1, 2, 2, 1, 2, 2, 1)
  x <- rows[["Prior Spend"]]
  expected <- cbind(ifelse(fold == 1, 4 * x - 1, 2 * x + 2),
                    ifelse(fold == 1, 4 * x + 12, 13 / 3 * x + 12),
                    ifelse(fold == 1, 7, 4), ifelse(fold == 1, 18, 18.5))
  stopifnot(max(abs(as.matrix(predictions[5:8]) - expected)) < 1e-10)

  ambiguous <- rows
  ambiguous[["Offer_Assigned"]] <- ambiguous[["Offer Assigned"]]
  write.csv(ambiguous, input, row.names = FALSE)
  stopifnot(run(args) == 1L, any(grepl("matches more than one header", readLines(stderr), fixed = TRUE)))
  saved_output <- readBin(output, "raw", n = file.size(output))
  write.csv(rows, input, row.names = FALSE)
  for (folds in c("1", "5", "2.5")) {
    invalid <- args
    invalid[match("--folds", args) + 1L] <- folds
    stopifnot(run(invalid) == 1L, any(grepl("--folds", readLines(stderr), fixed = TRUE)),
              identical(readBin(output, "raw", n = file.size(output)), saved_output))
  }

  office_rows <- c(
    '" Record\u00a0ID "," Treatment\tFlag "," Chance\u00a0of Offer ","\u00a0Margin\u00a0"',
    '"0001",false,40%,100', "", '"0002",true,60%,124',
    '"0003",fail,40%,104', '"0004",pass,60%,132'
  )
  bytes <- charToRaw(paste0(paste(office_rows, collapse = "\r\n"), "\r\n"))
  writeBin(c(as.raw(c(0xef, 0xbb, 0xbf)), bytes), input)
  office_args <- c("--prepare", input, "--folds", "2", "--output", output,
                   "--id", "record_id", "--treatment", "treatment_flag",
                   "--probability", "chance-of-offer", "--outcome", "margin",
                   "--model-a", "~ 1", "--model-b", "~ 1")
  stopifnot("prepare resolves quoted header aliases with tabs and non-breaking spaces" =
              run(office_args) == 0L)
  csv <- readLines(output, encoding = "UTF-8")
  csv[1L] <- sub("^\ufeff", "", csv[1L])
  office_predictions <- read.csv(text = csv, encoding = "UTF-8", check.names = FALSE,
                                 colClasses = c("character", rep("numeric", 7L)))
  stopifnot(identical(office_predictions[[1L]], sprintf("%04d", 1:4)),
            identical(office_predictions$a, c(0, 1, 0, 1)),
            identical(office_predictions$q, c(.4, .6, .4, .6)),
            identical(office_predictions$y, c(100, 124, 104, 132)))
}

test_crossfit_aipw()

test_crossfit_diagnostics <- function() {
  input <- tempfile(tmpdir = ".work", fileext = ".csv")
  output <- tempfile(tmpdir = ".work", fileext = ".csv")
  stdout <- tempfile(tmpdir = ".work")
  stderr <- tempfile(tmpdir = ".work")
  on.exit(unlink(c(input, output, stdout, stderr)))

  header <- "Transaction ID,Test-Arm,Choice Probability,Net Sales,Prior Amount"
  check_rejection <- function(rows, formula, messages) {
    writeLines(c(header, rows), input)
    args <- c("--prepare", input, "--folds", "2", "--output", output,
              "--id", "transaction_id", "--treatment", "test_arm", "--probability", "choice_probability",
              "--outcome", "net_sales", "--model-a", formula, "--model-b", "~ 1")
    status <- system2(file.path(R.home("bin"), "Rscript"),
                      c("--vanilla", shQuote(c("scripts/compare-aipw.R", args))),
                      stdout = stdout, stderr = stderr)
    error <- readLines(stderr)
    status == 1L && length(readLines(stdout)) == 0L && !file.exists(output) &&
      length(error) == 1L && all(vapply(messages, grepl, logical(1), x = error, fixed = TRUE))
  }

  counts_fix <- "Re-export with at least two rows in each treatment group."
  single_row <- check_rejection("0007,FAIL,30%,12,1", "~ 1",
                                c("line 1, column 'Test-Arm'", "--folds 2", "1 control and 0 treated", counts_fix))
  missing_arm <- check_rejection(c("0007,FAIL,30%,12,1", "0008,FALSE,30%,15,2", "0009,fail,30%,20,3"),
                                 "~ 1", c("line 1, column 'Test-Arm'", "--folds 2", "3 control and 0 treated", counts_fix))
  small_arm <- check_rejection(c("0007,FAIL,30%,12,1", "0008,FALSE,30%,15,2", "",
                                 "0009,TRUE,30%,20,3", "0010,fail,30%,21,4"),
                               "~ 1", c("line 1, column 'Test-Arm'", "--folds 2", "3 control and 1 treated", counts_fix))
  invalid_predictor <- check_rejection(
    c("0001,FAIL,30%,12,-1", "0002,PASS,70%,13,1", "0003,FALSE,30%,15,2", "0004,TRUE,70%,20,2",
      "0005,fail,30%,21,3", "0006,pass,70%,23,3", "0007,FAIL,30%,22,4", "0008,PASS,70%,26,4"),
    "~ log(prior_amount)",
    c("line 2, column 'Prior Amount'", "model A", "log(prior_amount)", "Use values in the domain of the formula")
  )
  stopifnot("a single-row export identifies the treatment column and required counts" = single_row,
            "a missing arm requests both treatment groups" = missing_arm,
            "one member in an arm cannot be fixed by lowering the fold count" = small_arm,
            "a non-finite held-out prediction identifies the original predictor" = invalid_predictor)
}

test_crossfit_diagnostics()

test_crossfit_percent_roundtrip <- function() {
  input <- tempfile(tmpdir = ".work", fileext = ".csv")
  output <- tempfile(tmpdir = ".work", fileext = ".csv")
  stdout <- tempfile(tmpdir = ".work")
  stderr <- tempfile(tmpdir = ".work")
  on.exit(unlink(c(input, output, stdout, stderr)))

  writeLines(c('"Transaction ID","Test-Arm","Choice Probability","Net Sales"',
               "0007,FAIL,25%,7", "0008,PASS,99.99999999999999%,20", "",
               "0009,FALSE,25%,11", "0010,TRUE,99.99999999999999%,30"), input)
  run <- function(args) {
    system2(file.path(R.home("bin"), "Rscript"),
            c("--vanilla", shQuote(c("scripts/compare-aipw.R", args))), stdout = stdout, stderr = stderr)
  }
  prepared <- run(c("--prepare", input, "--folds", "2", "--output", output,
                    "--id", "transaction_id", "--treatment", "test_arm", "--probability", "choice_probability",
                    "--outcome", "net_sales", "--model-a", "~ 1", "--model-b", "~ 1"))
  stopifnot("a percentage one double below one is accepted" = prepared == 0L && length(readLines(stderr)) == 0L)
  predictions <- read.csv(output, fileEncoding = "UTF-8-BOM")
  stopifnot(identical(predictions$q, rep(c(.25, 1 - .Machine$double.eps / 2), 2L)))
  compared <- run(c("--details", output))
  stopifnot(compared == 0L, length(readLines(stderr)) == 0L)
  estimates <- read.csv(text = readLines(stdout))
  stopifnot(all(estimates$ate == (20 + 30 - 7 - 11) / 2))
}

test_crossfit_percent_roundtrip()
