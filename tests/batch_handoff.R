test_batch_handoff <- function() {
  directory <- tempfile("batch handoff ", tmpdir = ".work")
  dir.create(directory)
  on.exit(unlink(directory, recursive = TRUE))
  list_file <- file.path(directory, "monthly list.csv")
  csv_file <- file.path(directory, "manager summary.csv")
  markdown_file <- file.path(directory, "manager summary.md")
  stdout <- file.path(directory, "stdout")
  stderr <- file.path(directory, "stderr")
  previous_locale <- Sys.getenv("LC_ALL", unset = NA_character_)
  Sys.setenv(LC_ALL = "C")
  on.exit(if (is.na(previous_locale)) Sys.unsetenv("LC_ALL") else Sys.setenv(LC_ALL = previous_locale), add = TRUE)

  run <- function(args) {
    status <- system2(file.path(R.home("bin"), "Rscript"),
                      c("--vanilla", shQuote(c("scripts/compare-aipw.R", args))),
                      stdout = stdout, stderr = stderr)
    list(status = status, stdout = readLines(stdout, encoding = "UTF-8"),
         stderr = readLines(stderr, encoding = "UTF-8"))
  }
  batch <- function(output = csv_file, options = character()) {
    run(c("--batch", list_file, "--output", output, options))
  }
  quote_field <- function(value) paste0('"', gsub('"', '""', value, fixed = TRUE), '"')
  bytes <- function(path) readBin(path, "raw", n = file.size(path))
  write_csv <- function(lines, path, sep = "\n") {
    # Under the C locale, readLines() keeps the BOM on lines read from a fixture.
    lines[1L] <- paste0("\ufeff", sub("^\ufeff", "", lines[1L]))
    writeBin(charToRaw(enc2utf8(paste0(paste(lines, collapse = sep), sep))), path)
  }
  slash <- function(path) gsub("\\", "/", path, fixed = TRUE)

  archives <- list(
    list(campaign = "000042", contributions = c(-.03, .07, .12, .04)),
    list(campaign = 'WINBACK "North", C\u00f4te_[East|West]', contributions = c(.89, .84, 1.10, .95)),
    list(campaign = "WINBACK-ON", contributions = c(.20, .40, .60, .80)),
    list(campaign = "000042", contributions = c(-.60, .32, .45, .71))
  )
  months <- c(rep("2026-11", 3L), "2026-12")
  units <- c(rep("CAD per member", 3L), "USD per member")
  prediction_names <- paste0("predictions, ", seq_along(archives), ".csv")
  record_names <- paste0("run record ", seq_along(archives), ".csv")
  prediction_files <- file.path(directory, prediction_names)
  record_files <- file.path(directory, record_names)
  treatment <- c(0, 0, 1, 1)
  # At q = .5, adding d to the treated prediction contributes d for
  # controls and -d for treated rows. Model B predicts 1250 in both arms.
  score_b <- c(-16, -18, 30, 30)
  for (i in seq_along(archives)) {
    change <- (1 - 2 * treatment) * archives[[i]]$contributions
    write_csv(c(paste(c("member_id", "Observed outcome", "Treatment assigned", "Assignment probability",
                        "Model A control prediction", "Model A treatment prediction",
                        "Model B control prediction", "Model B treatment prediction"), collapse = ","),
                sprintf('"%08d",%s,%d,.5,1250,%.2f,1250,1250', seq_along(treatment),
                        c('"1,258"', "1259", "1265", "1265"), treatment, 1250 + change)),
              prediction_files[i])
    settings <- c("Run record version" = "1", "Prediction checksum" = unname(tools::md5sum(prediction_files[i])),
                  "Source CSV" = "monthly-export.csv", "Campaign ID" = archives[[i]]$campaign,
                  "Snapshot date" = "2027-01-05", "ID column" = "member_id", "Date column" = "assignment_date",
                  "Treatment column" = "winback_assigned", "Probability column" = "assignment_probability",
                  "Outcome column" = "margin_30d_cad", "Outcome unit" = units[i], "Training month" = "2026-10",
                  "Holdout month" = months[i], "Model A formula" = "~ prior_orders_30d",
                  "Model B formula" = "~ prior_orders_30d + app_sessions_30d")
    if (i < 4L) settings <- c(settings, Tolerance = "0.50")
    write_csv(c("Setting,Value", paste(quote_field(names(settings)), quote_field(unname(settings)), sep = ",")),
              record_files[i])
  }

  # Relative files resolve from the list directory. An absolute path can appear in the same list.
  header <- " Run_Record , PREDICTION_CSV "
  absolute <- normalizePath(prediction_files[3L], winslash = "/", mustWork = TRUE)
  if (validUTF8(absolute)) Encoding(absolute) <- "UTF-8"
  rows <- paste(quote_field(record_names), quote_field(c(prediction_names[1:2], absolute, prediction_names[4L])),
                sep = ",")
  write_csv(c(header, rows[1L], "", rows[-1L]), list_file)
  help <- run(c("--batch", "--help"))
  stopifnot(help$status == 0L, any(grepl("prediction_csv", help$stdout, fixed = TRUE)))

  read_summary <- function() {
    stopifnot(identical(head(bytes(csv_file), 3L), as.raw(c(239, 187, 191))))
    lines <- readLines(csv_file, encoding = "UTF-8")
    lines[1L] <- sub("^\ufeff", "", lines[1L])
    read.csv(text = lines, check.names = FALSE, colClasses = "character", encoding = "UTF-8")
  }
  result <- batch()
  stopifnot("terminal prints the conclusion before the written file" =
              result$status == 0L, length(result$stderr) == 0L, length(result$stdout) == 2L,
            grepl("4", result$stdout[1L], fixed = TRUE), !startsWith(result$stdout[1L], "Wrote "),
            identical(slash(result$stdout[2L]), paste0("Wrote ", slash(csv_file), ".")))
  headers <- c("Campaign ID", "Holdout month", "Outcome unit", "Holdout rows", "Model A effect", "Model B effect",
               "A minus B", "95% interval lower", "95% interval upper", "Tolerance", "Tolerance decision")
  decisions <- c("Within tolerance", "Outside tolerance", "Crosses tolerance boundary", "No tolerance set")
  summary <- read_summary()
  stopifnot("CSV retains the original campaign keys and each run's settings in list order" =
              identical(names(summary), headers),
            identical(summary[["Campaign ID"]], vapply(archives, `[[`, character(1), "campaign")),
            identical(summary[["Holdout month"]], months), identical(summary[["Outcome unit"]], units),
            identical(summary[["Holdout rows"]], rep("4", 4L)),
            identical(summary[["Tolerance"]], c(rep("0.50", 3L), "Not set")),
            identical(summary[["Tolerance decision"]], decisions))
  for (i in seq_along(archives)) {
    difference <- archives[[i]]$contributions
    center <- mean(difference)
    interval <- center + c(-1, 1) * 1.959963984540054 * sd(difference) / sqrt(length(difference))
    expected <- c(mean(score_b + difference), mean(score_b), center, interval)
    actual <- as.numeric(summary[i, headers[5:9]])
    stopifnot("effects and paired endpoints agree with the independently calculated scores" =
                max(abs(actual - expected)) < 1e-10)
  }

  markdown <- c("--format", "markdown")
  stopifnot(batch(markdown_file, markdown)$status == 0L)
  lines <- readLines(markdown_file, encoding = "UTF-8")
  table <- lines[startsWith(lines, "|")]
  stopifnot("Markdown retains varying settings and writes one data row per campaign and holdout month" =
              length(table) == 6L, grepl("Holdout month", table[1L], fixed = TRUE),
            grepl("Outcome unit", table[1L], fixed = TRUE), grepl("| Tolerance |", table[1L], fixed = TRUE),
            grepl("USD per member", tail(table, 1L), fixed = TRUE), !"## Concentrated weights" %in% lines)

  write_csv(c(header, rows[1:3]), list_file)
  result <- batch(markdown_file, markdown)
  stopifnot(result$status == 0L)
  lines <- readLines(markdown_file, encoding = "UTF-8")
  table_at <- which(startsWith(lines, "|"))
  settings <- lines[seq_len(min(table_at) - 1L)]
  stopifnot("Markdown puts shared settings above a narrow table" =
              length(table_at) == 5L, sum(grepl("CAD per member", settings, fixed = TRUE)) == 1L,
            result$stdout[1L] %in% settings, sum(grepl(basename(list_file), settings, fixed = TRUE)) == 1L,
            sum(grepl("2026-11", settings, fixed = TRUE)) == 1L,
            sum(grepl("0.50", settings, fixed = TRUE)) == 1L,
            !grepl("Holdout month|Outcome unit|\\| Tolerance \\|", lines[min(table_at)]),
            all(vapply(decisions[1:3], function(decision) any(grepl(decision, lines[table_at], fixed = TRUE)), logical(1))))
  cells <- function(line) trimws(strsplit(substring(line, 2L), "|", fixed = TRUE)[[1L]])
  columns <- cells(lines[table_at[1L]])
  for (i in 1:3) {
    row <- setNames(cells(lines[table_at[i + 2L]]), columns)
    interval <- gsub("[\\[\\]]", "", row[["95% interval for A minus B"]], perl = TRUE)
    endpoints <- as.numeric(strsplit(interval, ",", fixed = TRUE)[[1L]])
    stopifnot("Markdown agrees with CSV to its displayed precision" =
                max(abs(as.numeric(row[c("Model A effect", "Model B effect", "A minus B")]) -
                          as.numeric(summary[i, headers[5:7]]))) < 1e-5,
              max(abs(endpoints - as.numeric(summary[i, headers[8:9]]))) < 1e-5)
  }

  write_csv(c(header, rows[1L]), list_file)
  result <- batch()
  stopifnot("a list can contain just one pair" = result$status == 0L, nrow(read_summary()) == 1L)
  original <- bytes(csv_file)
  reject <- function(lines, line, column = NULL, fix = NULL) {
    write_csv(lines, list_file)
    result <- batch()
    error <- paste(result$stderr, collapse = " ")
    stopifnot(result$status == 1L, !length(result$stdout), identical(bytes(csv_file), original),
              grepl(basename(list_file), slash(error), fixed = TRUE),
              grepl(paste0("line ", line, ", column"), error, fixed = TRUE),
              is.null(column) || grepl(column, tolower(error), fixed = TRUE),
              is.null(fix) || grepl(fix, tolower(error)))
  }
  reject(c("prediction_csv,wrong", "file.csv,settings.csv"), 1L, "run_record")
  reject(header, 2L)
  reject(c(header, rows[1L], paste0(quote_field(record_names[2L]), ",")), 3L, "prediction_csv")
  reject(c(header, rows[1L], paste(quote_field(record_names[2L]), '"missing.csv"', sep = ",")),
         3L, "prediction_csv", "missing.csv")
  reject(c(header, rows[1L], paste('"absent.csv"', quote_field(prediction_names[2L]), sep = ",")),
         3L, "run_record", "absent.csv")
  reject(c(header, rows[1L], paste(quote_field(record_names[1L]), quote_field(prediction_names[2L]), sep = ",")),
         3L, "prediction_csv", "does not match")
  reject(c(header, rows[1L], rows[1L]), 3L, fix = "duplicate")

  write_csv(c(header, rows[1L]), list_file)
  for (input in c(list_file, prediction_files[1L], record_files[1L])) {
    original_input <- bytes(input)
    result <- batch(input)
    stopifnot("batch cannot overwrite a file it reads" = result$status == 1L,
              !length(result$stdout), identical(bytes(input), original_input))
  }
  result <- batch(options = c("--format", "xlsx"))
  stopifnot(result$status == 1L, !length(result$stdout), identical(bytes(csv_file), original),
            grepl("format", paste(result$stderr, collapse = " "), fixed = TRUE))

  # Update each record's checksum after simulating a run with unequal assignment probabilities.
  update_probabilities <- function(i, control, treated) {
    values <- readLines(prediction_files[i], encoding = "UTF-8")
    values[2L] <- sub(",0,[^,]*,", paste0(",0,", control, ","), values[2L])
    values[4L] <- sub(",1,[^,]*,", paste0(",1,", treated, ","), values[4L])
    write_csv(values, prediction_files[i], sep = "\r\n")
    record <- readLines(record_files[i], encoding = "UTF-8")
    record[3L] <- paste(quote_field("Prediction checksum"),
                        quote_field(unname(tools::md5sum(prediction_files[i]))), sep = ",")
    write_csv(record, record_files[i], sep = "\r\n")
  }
  update_probabilities(2L, ".5", ".01")
  write_csv(c(header, rows[2L]), list_file, sep = "\r\n")
  result <- batch(markdown_file, markdown)
  heading <- "## Concentrated weights"
  review <- "Check treatment overlap for these campaign runs."
  treated <- "treated (max share 98.0392%, weight ESS 1.03998 of 2)"
  control <- "control (max share 83.3333%, weight ESS 1.38462 of 2)"
  north <- paste0('- WINBACK "North", C\u00f4te&#95;&#91;East&#124;West&#93; (2026-11): ', treated, ".")
  lines <- readLines(markdown_file, encoding = "UTF-8")
  stopifnot("a one-entry Markdown handoff includes the warning for its escaped UTF-8 campaign ID" =
              result$status == 0L, length(result$stderr) == 1L,
            grepl(treated, result$stderr, fixed = TRUE),
            identical(tail(lines, 5L), c(heading, "", north, "", review)))

  update_probabilities(4L, ".9", ".01")
  write_csv(c(header, rows[c(4L, 1L, 2L, 3L)]), list_file)
  result <- batch(markdown_file, markdown)
  december <- paste0("- 000042 (2026-12): ", control, ", ", treated, ".")
  lines <- readLines(markdown_file, encoding = "UTF-8")
  stopifnot("warnings follow list order, apply only to the flagged month, and list both affected groups" =
              result$status == 0L, length(result$stderr) == 2L,
            identical(tail(lines, 6L), c(heading, "", december, north, "", review)))

  previous_markdown <- bytes(markdown_file)
  update_probabilities(2L, ".5", '"0,050"')
  result <- batch(markdown_file, markdown)
  stopifnot("an invalid probability leaves the previous Markdown handoff in place" =
              result$status == 1L, !length(result$stdout),
            grepl("line 4, column 'prediction_csv'", result$stderr, fixed = TRUE),
            grepl("line 4, column 'Assignment probability': expected a finite number", result$stderr, fixed = TRUE),
            identical(bytes(markdown_file), previous_markdown))
}

test_batch_handoff()
