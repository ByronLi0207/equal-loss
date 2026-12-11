test_prepare_csv2 <- function() {
  directory <- tempfile("prepare-csv2-", tmpdir = ".work")
  dir.create(directory)
  on.exit(unlink(directory, recursive = TRUE))
  input <- file.path(directory, "meters.csv")
  output <- file.path(directory, "predictions.csv")
  stdout <- file.path(directory, "stdout")
  stderr <- file.path(directory, "stderr")
  args <- c("--prepare", input, "--output", output, "--id", "Meter ID",
            "--treatment", "Assigned", "--probability", "Assignment Chance", "--outcome", "Peak kWh",
            "--model-a", "~ `Prior peak kWh`", "--model-b", "~ 1")
  month <- c("--date", "Month", "--train", "2026-10", "--holdout", "2026-11")
  format <- c("--input-format", "csv2")
  run <- function(rows, options, command = args) {
    writeBin(charToRaw(enc2utf8(paste0("\ufeff", paste(rows, collapse = "\r\n"), "\r\n"))), input)
    system2(file.path(R.home("bin"), "Rscript"),
            c("--vanilla", shQuote(c("scripts/compare-aipw.R", command, options))),
            stdout = stdout, stderr = stderr)
  }
  meters <- c('Meter ID;Month;Assigned;Assignment Chance;Peak kWh;Prior peak kWh;Prior_peak_kWh',
              '0001;2026-10;0;37,5%;10,0;1,000;unused',
              '0002;2026-10;0;37,5%;12,0;2,000;unused',
              '0003;2026-10;1;62,5%;11,0;1,000;unused',
              '0004;2026-10;1;62,5%;13,0;2,000;unused',
              '0005;2026-11;FALSE;37,5%;1,240e1;1,240;unused',
              '"Qu\u00e9bec; 06";2026-11;TRUE;62,5%;15,5;2,500;unused')
  status <- run(meters, c(month, format))
  if (status != 0L) {
    stop("preparing the original decimal-comma meter export failed: ", paste(readLines(stderr), collapse = "\n"))
  }
  csv <- readLines(output, encoding = "UTF-8")
  csv[1L] <- sub("^\ufeff", "", csv[1L])
  predictions <- read.csv(text = csv, encoding = "UTF-8", check.names = FALSE,
                          colClasses = c("Meter ID" = "character"))
  stopifnot(length(readLines(stderr)) == 0L,
            identical(enc2utf8(predictions[["Meter ID"]]), c("0005", "Qu\u00e9bec; 06")),
            identical(predictions$y, c(12.4, 15.5)), identical(predictions$q, c(.375, .625)),
            identical(predictions$a, 0:1),
            isTRUE(all.equal(predictions$m0_a, c(10.48, 13))),
            isTRUE(all.equal(predictions$m1_a, c(11.48, 14))))
  saved <- readBin(output, "raw", n = file.size(output))
  reject <- function(rows, problem, options = c(month, format)) {
    stopifnot(run(rows, options) == 1L,
              any(grepl(problem, readLines(stderr), fixed = TRUE)),
              identical(readBin(output, "raw", n = file.size(output)), saved))
  }
  missing <- meters
  missing[6L] <- sub(";37,5%;", ";;", missing[6L], fixed = TRUE)
  reject(missing, "line 6, column 'Assignment Chance': missing value")
  grouped <- meters
  grouped[7L] <- sub(";2,500;", ";1.234,50;", grouped[7L], fixed = TRUE)
  reject(grouped, "line 7, column 'Prior peak kWh': expected a finite number")
  ambiguous <- meters
  ambiguous[1L] <- sub(";Prior peak kWh;", ";Prior-peak-kWh;", ambiguous[1L], fixed = TRUE)
  reject(ambiguous, "matches more than one header")
  reject(meters[1:2], "expected at least two data rows, found 1")
  reject(c("Meter ID,Month,Assigned,Assignment Chance,Peak kWh,Prior peak kWh",
           "0001,2026-10,0,0.375,10,1"), "expected a semicolon-separated header")
  reject(meters, "use csv2 for --input-format", c(month, "--input-format", "auto"))
  intercept <- args
  intercept[match("--model-a", args) + 1L] <- "~ 1"
  stopifnot(run(meters, c("--folds", "2", format), intercept) == 0L,
            grepl("Prepared out-of-fold predictions for 6 rows", readLines(stdout)[1L], fixed = TRUE))
}

test_prepare_csv2()
