test_compare_aipw <- function() {
  script <- "../../../scripts/compare-aipw.R"
  original_directory <- getwd()
  # Use relative shell arguments so the C locale can run this test from any checkout path.
  dir.create(".work", showWarnings = FALSE)
  scratch <- tempfile("aipw test ", tmpdir = ".work")
  dir.create(scratch)
  on.exit({
    setwd(original_directory)
    unlink(scratch, recursive = TRUE)
  })

  work <- file.path(scratch, "empty directory")
  dir.create(work)
  setwd(work)
  input <- "../held out predictions.csv"
  stdout <- "../stdout"
  stderr <- "../stderr"
  run <- function(args = input) {
    status <- system2(file.path(R.home("bin"), "Rscript"),
                      c("--vanilla", shQuote(c(script, args))),
                      stdout = stdout, stderr = stderr)
    list(status = status, stdout = readLines(stdout), stderr = readLines(stderr))
  }

  campaign_path <- "../../../examples/campaign-spend.csv"
  campaign <- readLines(campaign_path)
  precision_summary <- run(campaign_path)
  precision_csv <- read.csv(text = run(c("--details", campaign_path))$stdout)
  interval_width <- with(precision_csv, ci_upper - ci_lower)
  stopifnot("default comparison recommends the narrower interval and exports its width ratio" =
              precision_summary$status == 0L &&
              any(grepl("Width ratio (B/A) is 0.613401.", precision_summary$stdout, fixed = TRUE)) &&
              "Recommendation: prefer B for precision (38.7% narrower interval). The paired 95% interval includes zero." %in%
                precision_summary$stdout &&
              isTRUE(all.equal(precision_csv$interval_width_ratio_to_a,
                               interval_width / interval_width[1L], tolerance = 1e-13)))

  one_large_weight <- sub(",.25,", ",0.000001,", campaign, fixed = TRUE)
  writeLines(one_large_weight, input)
  comparison_warning <- run()
  stopifnot("comparison warns on a dominant weight" =
              comparison_warning$status == 0L && length(comparison_warning$stdout) == 6L &&
              length(comparison_warning$stderr) == 1L &&
              grepl(basename(input), comparison_warning$stderr, fixed = TRUE) &&
              grepl("treated", comparison_warning$stderr, fixed = TRUE) &&
              identical(run(c("--details", input))$stderr, comparison_warning$stderr) &&
              identical(run(c("--diagnostics", input))$stderr, comparison_warning$stderr))

  predictions <- data.frame(y = 0:4, a = c(0, 0, 0, 1, 1), q = .5,
                            m0_a = 0, m1_a = 1, m0_b = 1, m1_b = 2)
  write.csv(predictions, input, row.names = FALSE)
  named_columns <- run(c("--details", input))
  count_summary <- run()
  write.csv(predictions, input)
  stopifnot("base R CSV row names do not affect the results" =
              named_columns$status == 0L && identical(run(c("--details", input)), named_columns))
  stopifnot("comparison summary reports the total and both arm counts" =
              count_summary$status == 0L &&
              "Compared 5 rows (3 control, 2 treated)." %in% count_summary$stdout)

  permit <- readLines("../../../examples/permit-review-week.csv")
  short <- c("Permit ID,Intake Date,y,a,q,m0_a,m1_a,m0_b,m1_b", permit[-1L])
  writeLines(short, input)
  details_args <- c("--details", input)
  short_result <- run(details_args)
  score_args <- c("--scores", input, "--id", "Permit ID", "--output", "../permit scores.csv")
  short_scores_result <- run(score_args)
  short_scores <- readLines("../permit scores.csv", encoding = "UTF-8")
  writeLines(paste0(permit, c(",Assignment probability", rep(",invalid", length(permit) - 1L))), input)
  stopifnot("mixed prediction headers fall back to existing long names and keep the exact q column" =
              short_result$status == 0L && identical(run(details_args), short_result) &&
              short_scores_result$status == 0L && identical(run(score_args), short_scores_result) &&
              identical(readLines("../permit scores.csv", encoding = "UTF-8"), short_scores))

  long <- paste0("Permit ID,Intake Date,Observed outcome,Treatment assigned,Assignment probability,",
                 "Model A control prediction,Model A treatment prediction,",
                 "Model B control prediction,Model B treatment prediction")
  writeLines(paste0(c(long, permit[-1L]), c(",q", rep(",invalid", length(permit) - 1L))), input)
  stopifnot("a complete long-name schema still permits a spare short-name column" =
              identical(run(details_args), short_result))

  parcel_header <- c("Parcel ID", "Y", "Treatment assigned", "Q", "Model A control prediction",
                     "m1_a", "m0_b", "m1_b", "Assignment probability", '"Extra; notes"')
  parcel_rows <- c(
    '000017;1,240;FALSE;40,0%;1,20;2,10;1,25;2,05;unused;ok',
    '"000018;Montr\u00e9al";2,600;TRUE;,6;1,30;2,50;1,35;2,57;unused;"Closed ""ok"""',
    '000019;1,360;0;4,0e-1;1,40;2,10;1,37;2,20;unused;ok',
    '000020;2,520;1;60\u202f%;1,30;2,60;1,32;2,54;unused;ok'
  )
  csv2 <- c(paste(parcel_header, collapse = ";"), parcel_rows)
  write_csv2 <- function(lines) {
    writeBin(charToRaw(enc2utf8(paste0("\ufeff", paste(lines, collapse = "\r\n"), "\r\n"))), input)
  }
  parcel_scores <- "../parcel scores.csv"
  parcel_report <- "../parcel report.md"
  parcel_score_args <- c("--scores", input, "--id", "Parcel ID", "--output", parcel_scores)
  parcel_report_args <- c("--report", input, "--output", parcel_report, "--unit", "minutes per parcel",
                          "--holdout", "2026-W49", "--holdout-method", "Frozen prediction models",
                          "--model-a-version", "route-v1", "--model-b-version", "route-v2")
  csv2_option <- c("--input-format", "csv2")
  write_csv2(csv2)
  score_csv2 <- run(c(parcel_score_args, csv2_option))
  report_csv2 <- run(c(parcel_report_args, csv2_option))
  if (score_csv2$status != 0L || report_csv2$status != 0L) {
    stop(paste(c("explicit CSV2 report and scores read the original parcel export",
                 sprintf("--scores exit %d: %s", score_csv2$status, score_csv2$stderr),
                 sprintf("--report exit %d: %s", report_csv2$status, report_csv2$stderr)), collapse = "\n"))
  }
  localized_scores <- readLines(parcel_scores, encoding = "UTF-8")
  localized_report <- readLines(parcel_report, encoding = "UTF-8")
  canonical <- c(paste(c(parcel_header[-10L], "notes"), collapse = ","),
                 '000017,1.24,0,.4,1.20,2.10,1.25,2.05,unused,ok',
                 '"000018;Montr\u00e9al",2.60,1,.6,1.30,2.50,1.35,2.57,unused,ok',
                 '000019,1.36,0,.4,1.40,2.10,1.37,2.20,unused,ok',
                 '000020,2.52,1,.6,1.30,2.60,1.32,2.54,unused,ok')
  writeLines(enc2utf8(canonical), input, useBytes = TRUE)
  stopifnot("CSV2 decimals, percentages and exponents equal canonical CSV predictions" =
              identical(run(parcel_score_args), score_csv2) &&
              identical(run(parcel_report_args), report_csv2) &&
              identical(readLines(parcel_scores, encoding = "UTF-8"), localized_scores) &&
              identical(readLines(parcel_report, encoding = "UTF-8"), localized_report) &&
              startsWith(localized_scores[2L], '"000017",0.833333333333333') &&
              startsWith(localized_scores[3L], '"000018;Montr\u00e9al",'))

  long_csv2 <- csv2
  long_csv2[1L] <- paste(c("Parcel ID", "Observed outcome", "Treatment assigned", "Q",
                          "Model A control prediction", "Model A treatment prediction",
                          "Model B control prediction", "Model B treatment prediction",
                          "Assignment probability", '"Extra; notes"'), collapse = ";")
  write_csv2(long_csv2)
  stopifnot("CSV2 keeps the exact Q even when all long names are present" =
              identical(run(c(parcel_score_args, csv2_option)), score_csv2) &&
              identical(run(c(parcel_report_args, csv2_option)), report_csv2) &&
              identical(readLines(parcel_scores, encoding = "UTF-8"), localized_scores) &&
              identical(readLines(parcel_report, encoding = "UTF-8"), localized_report))

  reject_csv2 <- function(lines, args, problem) {
    write_csv2(lines)
    result <- run(c(args, csv2_option))
    stopifnot(result$status == 1L, length(result$stdout) == 0L, length(result$stderr) == 1L,
              grepl(problem, result$stderr, fixed = TRUE),
              identical(readLines(parcel_scores, encoding = "UTF-8"), localized_scores),
              identical(readLines(parcel_report, encoding = "UTF-8"), localized_report))
  }
  for (bad_outcome in c("1.240", "1.234,56", "1\u202f240,00")) {
    wrong_number <- csv2
    wrong_number[2L] <- sub("1,240", bad_outcome, wrong_number[2L], fixed = TRUE)
    reject_csv2(wrong_number, parcel_report_args,
                "line 2, column 'y': expected a finite number. Use a decimal comma")
  }
  missing_probability <- csv2
  missing_probability[2L] <- sub("40,0%", "", missing_probability[2L], fixed = TRUE)
  reject_csv2(missing_probability, parcel_score_args, "line 2, column 'q': missing value")
  reject_csv2(csv2[1:2], parcel_score_args, "expected at least two data rows, found 1")
  reject_csv2(canonical, parcel_score_args, "expected a semicolon-separated header")
  reject_csv2(c("Equal-loss run,1,,,,,,", "", canonical), parcel_score_args,
              "this CSV contains saved settings. Omit --input-format csv2")
  reject_csv2(csv2, c("--report", input, "--output", parcel_report, "--run-record", "missing.csv"),
              "omit --input-format when using --run-record")

  writeLines(sub(",.40,", ",0.000001,", one_large_weight, fixed = TRUE), input)
  concentrated <- run(c("--diagnostics", "--details", input))
  concentrated_report <- read.csv(text = paste(concentrated$stdout, collapse = "\n"))
  treated_weights <- 1 / c(1e-6, 1e-6, .64, .80)
  expected_ess <- sum(treated_weights)^2 / sum(treated_weights^2)
  stopifnot("diagnostics warn on joint weight concentration" =
              concentrated$status == 0L && concentrated_report$treated_max_weight_share < .5 &&
              length(concentrated$stderr) == 1L && grepl("treated", concentrated$stderr, fixed = TRUE) &&
              isTRUE(all.equal(concentrated_report$treated_weight_ess, expected_ess)))

  csv <- c(" note , M1_b , Y , Q , A , M0_A , m1_a , m0_B , export_status ",
           '"North, zone","1,485.5","1,300.25",.25,0,"1,250.25","1,460.5","1,350.25",ok',
           "", "  ",
           '"Closed ""ok""","1,695.5","1,575.5",0.40,1,"1,340.5","1,455.5","1,340.5",ok',
           "West,1520,1350,6e-1,0,1425,1550,1275,",
           "East,1900,1800,.8,1,1510,1700,1500,ok")
  bytes <- charToRaw(paste0(paste(csv, collapse = "\r\n"), "\r\n"))
  writeBin(c(as.raw(c(0xef, 0xbb, 0xbf)), bytes), input)
  result <- run(c("--details", input))
  stopifnot(result$status == 0L, length(result$stderr) == 1L,
            grepl("control", result$stderr, fixed = TRUE), grepl("treated", result$stderr, fixed = TRUE),
            length(result$stdout) == 3L, length(list.files(all.files = TRUE, no.. = TRUE)) == 0L)
  comparison <- read.csv(text = paste(result$stdout, collapse = "\n"))
  stopifnot(identical(names(comparison),
                      c("candidate", "n", "mse", "ate", "se", "ci_lower", "ci_upper", "q_min", "q_max",
                        "interval_width_ratio_to_a")),
            identical(comparison$candidate, c("a", "b")))

  y <- c(1300.25, 1575.5, 1350, 1800)
  treated <- c(FALSE, TRUE, FALSE, TRUE)
  q <- c(.25, .4, .6, .8)
  controls <- list(c(1250.25, 1340.5, 1425, 1510), c(1350.25, 1340.5, 1275, 1500))
  treatments <- list(c(1460.5, 1455.5, 1550, 1700), c(1485.5, 1695.5, 1520, 1900))
  rows <- seq_along(y)
  n <- length(rows)
  for (candidate in seq_len(nrow(comparison))) {
    m0 <- controls[[candidate]]
    m1 <- treatments[[candidate]]
    # Sum the treated and control corrections separately from the prediction contrast.
    estimate <- function(i) {
      treated_rows <- i[treated[i]]
      control_rows <- i[!treated[i]]
      positive <- sum((y[treated_rows] - m1[treated_rows]) / q[treated_rows])
      negative <- sum((y[control_rows] - m0[control_rows]) / (1 - q[control_rows]))
      mean(m1[i] - m0[i]) + (positive - negative) / length(i)
    }
    ate <- estimate(rows)
    # The leave-one-out jackknife estimates the standard error of the mean score.
    omitted <- vapply(rows, function(i) estimate(rows[-i]), numeric(1))
    se <- sqrt((n - 1) / n * sum((omitted - mean(omitted))^2))
    residuals <- c(y[treated] - m1[treated], y[!treated] - m0[!treated])
    mse <- sum(residuals^2) / n
    margin <- 1.959963984540054 * se
    expected <- c(n, mse, ate, se, ate - margin, ate + margin, range(q))
    actual <- unlist(comparison[candidate, c("n", "mse", "ate", "se", "ci_lower", "ci_upper", "q_min", "q_max")],
                     use.names = FALSE)
    stopifnot(isTRUE(all.equal(actual, expected, tolerance = 1e-10)))
  }

  diagnostics <- run(c("--diagnostics", "--details", input))
  stopifnot(diagnostics$status == 0L, length(diagnostics$stdout) == 2L)
  stopifnot(identical(run(c("--details", "--diagnostics", input)), diagnostics))
  report <- read.csv(text = paste(diagnostics$stdout, collapse = "\n"))
  stopifnot(identical(names(report), c(
    "n", "delta_ate", "delta_se", "delta_ci_lower", "delta_ci_upper",
    "control_n", "control_q_min", "control_q_max", "control_weight_min", "control_weight_max",
    "control_max_weight_share", "treated_n", "treated_q_min", "treated_q_max", "treated_weight_min",
    "treated_weight_max", "treated_max_weight_share", "control_weight_ess", "treated_weight_ess"
  )))
  # The shared outcome term cancels. Hand-calculated contrasts follow the CSV row order.
  contrasts <- c(-175 / 3, 360, 255, 40)
  delta <- sum(contrasts) / n
  omitted <- vapply(rows, function(i) sum(contrasts[-i]) / (n - 1), numeric(1))
  delta_se <- sqrt((n - 1) / n * sum((omitted - delta)^2))
  margin <- 1.959963984540054 * delta_se
  expected <- c(n, delta, delta_se, delta - margin, delta + margin,
                2, .25, .6, 4 / 3, 5 / 2, 15 / 23, 2, .4, .8, 5 / 4, 5 / 2, 2 / 3,
                529 / 289, 9 / 5)
  stopifnot(isTRUE(all.equal(unlist(report, use.names = FALSE), expected, tolerance = 1e-10)),
            length(diagnostics$stderr) == 1L,
            grepl("control", diagnostics$stderr, ignore.case = TRUE),
            grepl("treated", diagnostics$stderr, ignore.case = TRUE),
            grepl("overlap", diagnostics$stderr, ignore.case = TRUE))
  paired_summary <- run(c("--diagnostics", input))
  stopifnot(paired_summary$status == 0L,
            grepl("A minus B", paired_summary$stdout[1L], fixed = TRUE),
            any(grepl("interval includes zero", paired_summary$stdout, ignore.case = TRUE)),
            identical(paired_summary$stderr, diagnostics$stderr))

  # Four zero differences and four 0.25 differences give an SE of 0.125 / sqrt(7).
  paired_header <- "y,a,q,m0_a,m1_a,m0_b,m1_b"
  writeLines(c(paired_header, sprintf("%d,0,.5,99,99,99,99", 100:103),
               sprintf("%d,1,1e-15,98.75,99,99,99", 120:123)), input)
  paired_small <- run(c("--diagnostics", "--details", input))
  stopifnot(paired_small$status == 0L, length(paired_small$stderr) == 0L)
  paired_small_report <- read.csv(text = paste(paired_small$stdout, collapse = "\n"))
  expected_se <- .125 / sqrt(7)
  expected_interval <- .125 + c(-1, 1) * 1.959963984540054 * expected_se
  stopifnot("paired interval keeps small differences between large scores" =
              paired_small_report$delta_ate == .125 &&
              abs(paired_small_report$delta_se - expected_se) < 1e-14 &&
              abs(paired_small_report$delta_ci_lower - expected_interval[1L]) < 1e-14 &&
              abs(paired_small_report$delta_ci_upper - expected_interval[2L]) < 1e-14)

  # Equal weights in a two-row arm sit exactly at the alert threshold.
  paired_rows <- c(rep("0,0,.5,0,5,0,0", 2L), rep("0,1,.5,-5,0,0,0", 2L))
  writeLines(c(paired_header, paired_rows), input)
  paired_summary <- run(c("--diagnostics", input))
  stopifnot(paired_summary$status == 0L, length(paired_summary$stderr) == 0L,
            any(grepl("interval excludes zero", paired_summary$stdout, ignore.case = TRUE)))
  paired_rows[1L] <- "0,0,.5,0,6,0,0"
  writeLines(c(paired_header, paired_rows), input)
  different <- run()
  stopifnot("a paired interval excluding zero takes priority over a narrower model" =
              different$status == 0L &&
              "Recommendation: review the difference between estimates. The paired 95% interval excludes zero." %in%
                different$stdout)
  paired_rows[1L] <- "0,0,.6,0,5,0,0"
  writeLines(c(paired_header, paired_rows), input)
  one_warning <- run(c("--diagnostics", input))
  stopifnot(one_warning$status == 0L, length(one_warning$stderr) == 1L,
            grepl("control", one_warning$stderr, ignore.case = TRUE),
            !grepl("treated", one_warning$stderr, ignore.case = TRUE))

  # An individual difference and a group weight total can exceed the numeric range.
  writeLines(c(paired_header, "0,0,.5,0,1e308,0,-1e308", "0,0,.5,0,0,0,0",
               rep("0,1,1e-308,0,0,0,0", 2L)), input)
  large <- run(c("--diagnostics", "--details", input))
  stopifnot(large$status == 0L, length(large$stderr) == 0L)
  large_report <- read.csv(text = paste(large$stdout, collapse = "\n"))
  stopifnot(abs(large_report$delta_ate / 5e307 - 1) < 1e-13,
            abs(large_report$delta_se / 5e307 - 1) < 1e-13,
            large_report$treated_max_weight_share == .5, large_report$treated_weight_ess == 2)

  # One row per arm with zero predictions gives zero loss, effect and uncertainty.
  run_boundary <- function(data_rows) {
    writeLines(c("y,a,q,m0_a,m1_a,m0_b,m1_b", data_rows), input)
    result <- run(c("--details", input))
    stopifnot(result$status == 0L, length(result$stderr) == 1L,
              grepl("treated", result$stderr, fixed = TRUE))
    read.csv(text = paste(result$stdout, collapse = "\n"))
  }
  zero <- run_boundary(c("0,0,.5,0,0,0,0", "0,1,.5,0,0,0,0"))
  stopifnot(all(zero$n == 2L), all(zero[c("mse", "ate", "se", "ci_lower", "ci_upper")] == 0))
  tie <- run()
  stopifnot(tie$status == 0L, all(is.na(zero$interval_width_ratio_to_a)),
            any(grepl("Width ratio (B/A) is undefined.", tie$stdout, fixed = TRUE)),
            "Recommendation: both intervals are equally wide. The paired 95% interval includes zero." %in% tie$stdout)

  # The scores are 2^52 and 2^52 +/- 1. The SE of each two-row mean is 1/2.
  nearby <- run_boundary(c("0,False,50%,0,4503599627370496,0,4503599627370496",
                           "4503599627370497,True,50%,0,4503599627370497,2,4503599627370497"))
  nearby_summary <- run()
  stopifnot("large integer scores one unit apart give equal interval widths" =
              isTRUE(all.equal(nearby$se, c(.5, .5))) &&
              identical(nearby$interval_width_ratio_to_a, c(1L, 1L)) &&
              nearby_summary$status == 0L &&
              "Recommendation: both intervals are equally wide. The paired 95% interval includes zero." %in%
                nearby_summary$stdout)

  # The widths are proportional to SE even when their ratio exceeds double precision.
  width_rows <- function(a, b) {
    c(sprintf("0,0,.5,0,%g,0,%g", c(a, -a), c(b, -b)),
      sprintf("0,1,.5,%g,0,%g,0", c(-a, a), c(-b, b)))
  }
  for (a in c(1e-200, 1e200)) {
    b <- 1 / a
    writeLines(c(paired_header, width_rows(a, b)), input)
    extreme <- run()
    ratio <- read.csv(text = run(c("--details", input))$stdout)$interval_width_ratio_to_a
    expected <- if (a < b) "exceeds the numeric range" else "is below the numeric range"
    stopifnot(extreme$status == 0L, isTRUE(all.equal(ratio, c(1, b / a))),
              any(grepl(paste("Width ratio (B/A)", expected), extreme$stdout, fixed = TRUE)),
              any(grepl("more than 99.9% narrower interval", extreme$stdout, fixed = TRUE)))
  }

  # The two scores are +/- scale, so the standard error of their mean is scale.
  for (scale in c(1e200, 1e-200)) {
    spread <- run_boundary(c(sprintf("0,0,.5,0,%g,0,%g", scale, -scale),
                             sprintf("0,1,.5,%g,0,%g,0", scale, -scale)))
    stopifnot(all(spread$mse == 0), all(spread$ate == 0),
              all(abs(spread$se / scale - 1) < 1e-13),
              all(abs(spread$ci_upper / scale - 1.959963984540054) < 1e-13),
              all(abs(spread$ci_lower / scale + 1.959963984540054) < 1e-13))
  }

  # The largest squared residual overflows, but its mean after averaging does not.
  large_loss <- run_boundary(c("1.5e154,0,.5,0,0,0,0", "0,1,.5,0,0,0,0"))
  stopifnot(all(abs(large_loss$mse / 1.125e308 - 1) < 1e-13),
            all(abs(large_loss$se / 1.5e154 - 1) < 1e-13))

  # Average the residual squares before rounding to a subnormal number.
  tiny_loss <- run_boundary(c(rep("1.5e-162,0,.5,0,0,0,0", 3L),
                              "2e-162,1,.5,0,0,0,0"))
  stopifnot(all(tiny_loss$mse == 2^-1074))

  writeLines(c(paired_header, "1e-170,0,.5,0,0,1e-170,1e-170",
               "2e-170,0,.5,0,0,2e-170,2e-170", "",
               "3e-170,1,.5,0,0,3e-170,3e-170",
               "4e-170,1,.5,0,0,4e-170,4e-170"), input)
  tiny_loss_error <- run(c("--details", input))
  stopifnot("positive MSE that rounds to zero reports its CSV location and how to rescale" =
              tiny_loss_error$status == 1L && length(tiny_loss_error$stdout) == 0L &&
              length(tiny_loss_error$stderr) == 1L &&
              grepl(basename(input), tiny_loss_error$stderr, fixed = TRUE) &&
              grepl("line 6, column 'm1_a'", tiny_loss_error$stderr, fixed = TRUE) &&
              grepl("rounds to zero", tiny_loss_error$stderr, fixed = TRUE) &&
              grepl("Use smaller units", tiny_loss_error$stderr, fixed = TRUE))

  expect_error <- function(result, line, column, reason) {
    location <- paste0("^.*line ", line, ", column (", column, ")")
    stopifnot(result$status == 1L, length(result$stdout) == 0L,
              length(result$stderr) == 1L, grepl(location, result$stderr, ignore.case = TRUE),
              grepl(basename(input), result$stderr, fixed = TRUE),
              grepl(reason, result$stderr, fixed = TRUE))
  }
  header <- "y,a,q,m0_a,m1_a,m0_b,m1_b"
  for (treatment in 0:1) {
    row <- sprintf("1,%d,.5,1,1,1,1", treatment)
    writeLines(c(header, row, row), input)
    result <- run()
    stopifnot(result$status == 1L, length(result$stdout) == 0L,
              length(result$stderr) == 1L,
              grepl("at least one control row (0) and one treated row (1)", result$stderr, fixed = TRUE))
  }

  valid_row <- "1,0,.5,1,2,1,2"
  writeLines(c(header, valid_row), input)
  one_row <- run()
  stopifnot("one data row reports the actual row count and how to fix it" =
              one_row$status == 1L && length(one_row$stdout) == 0L && length(one_row$stderr) == 1L &&
              grepl(basename(input), one_row$stderr, fixed = TRUE) &&
              grepl("line 1", one_row$stderr, fixed = TRUE) &&
              !grepl("line 3", one_row$stderr, fixed = TRUE) &&
              grepl("expected at least two data rows, found 1", one_row$stderr, fixed = TRUE) &&
              grepl("Add data rows below the header", one_row$stderr, fixed = TRUE))

  header_names <- strsplit(header, ",", fixed = TRUE)[[1L]]
  for (labels in list(header_names, paste0('"', header_names, '"'))) {
    writeLines(c("", paste(labels, collapse = ";"), "1;0;.5;1;2;1;2", "2;1;.5;2;3;2;3"), input)
    semicolon_csv <- run()
    stopifnot("semicolon-delimited CSV identifies the header and asks for commas" =
                semicolon_csv$status == 1L && length(semicolon_csv$stdout) == 0L &&
                length(semicolon_csv$stderr) == 1L &&
                grepl(basename(input), semicolon_csv$stderr, fixed = TRUE) &&
                grepl("line 2", semicolon_csv$stderr, fixed = TRUE) &&
                grepl("semicolon", semicolon_csv$stderr, ignore.case = TRUE) &&
                grepl("comma-separated CSV", semicolon_csv$stderr, fixed = TRUE) &&
                grepl("period as the decimal mark", semicolon_csv$stderr, fixed = TRUE))
  }

  writeLines(c("", 'y,a,q,m1_a,"outcome; notes"', "1,0,.5,1,ok", "2,1,.5,2,ok"), input)
  missing_columns <- run()
  stopifnot("CSV header error lists every missing required column" =
              missing_columns$status == 1L && length(missing_columns$stdout) == 0L &&
              length(missing_columns$stderr) == 1L &&
              grepl(basename(input), missing_columns$stderr, fixed = TRUE) &&
              grepl("line 2", missing_columns$stderr, fixed = TRUE) &&
              all(vapply(c("'m0_a'", "'m0_b'", "'m1_b'"), grepl, logical(1),
                         x = missing_columns$stderr, fixed = TRUE)) &&
              grepl("rename existing headers to match", missing_columns$stderr, fixed = TRUE) &&
              !grepl("semicolon", missing_columns$stderr, ignore.case = TRUE))

  bad_row <- function(row, column, reason, args = input) {
    writeLines(c(header, valid_row, "", row), input)
    expect_error(run(args), 4L, column, reason)
  }
  writeLines(c("", "y,a,q,m0_a,m1_a,m0_b", "1,0,.5,1,2,1"), input)
  expect_error(run(), 2L, "['\"]?m1_b", "required column is missing")
  writeLines(paste0(header, ", Y "), input)
  expect_error(run(), 1L, "['\"]?y|8", "duplicate column name")
  bad_row("1,1,.5,1,2,1", "['\"]?m1_b|7", "expected 7 fields, found 6")
  bad_row("1,200,1,.5,1,2,1,2", "8", "expected 7 fields, found 8")
  bad_row('"1,25",1,.5,1,2,1,2', "['\"]?y|1", "expected a finite number")
  bad_row("1e999,1,.5,1,2,1,2", "['\"]?y|1", "expected a finite number")
  localized_row <- function(outcome, probability) {
    writeLines(c(header, valid_row, "", paste(outcome, "PASS", probability, "1,2,1,2", sep = ",")), input,
               useBytes = TRUE)
    run(c("--details", input))
  }
  period <- localized_row('"1,250.50"', "50%")
  spaced_percent <- localized_row('"1,250.50"', '"50\u202f%"')
  comma_percent <- localized_row("2", '"0,050%"')
  comma_outcome <- localized_row('"0,050"', "50%")
  grouped_zero <- localized_row('"0,000"', "50%")
  plain_zero <- localized_row("0", "50%")
  precise_percent <- localized_row("2", '99.99999999999999%')
  precise_decimal <- localized_row("2", '0.9999999999999999')
  precise_exponent <- localized_row("2", '9.999999999999999e-1')
  precise_diagnostics <- run(c("--diagnostics", "--details", input))
  csv_field <- function(result, column) {
    fields <- strsplit(result$stdout, ",", fixed = TRUE)
    fields[[2L]][match(column, fields[[1L]])]
  }
  check_numeric_cases <- c(
    "a narrow no-break space before the percent sign has no effect" =
      period$status == 0L && identical(spaced_percent, period),
    "a zero-prefixed comma in a percentage is rejected at its CSV row and column" =
      comma_percent$status == 1L &&
      any(grepl("line 4, column 'q': expected a finite number. Use a decimal point", comma_percent$stderr,
                fixed = TRUE)),
    "a zero-prefixed comma in an outcome is rejected at its CSV row and column" =
      comma_outcome$status == 1L &&
      any(grepl("line 4, column 'y': expected a finite number. Use a decimal point", comma_outcome$stderr,
                fixed = TRUE)),
    "grouped and ungrouped zero agree" =
      plain_zero$status == 0L && identical(grouped_zero, plain_zero),
    "a probability one representable step below one survives percent and scientific input" =
      precise_decimal$status == 0L && identical(precise_percent, precise_decimal) &&
      identical(precise_exponent, precise_decimal),
    "comparison and diagnostic CSVs keep a probability just below one" =
      precise_percent$status == 0L && precise_diagnostics$status == 0L &&
      csv_field(precise_percent, "q_max") == "0.99999999999999989" &&
      csv_field(precise_diagnostics, "treated_q_max") == "0.99999999999999989"
  )
  if (any(!check_numeric_cases)) stop(paste(names(check_numeric_cases)[!check_numeric_cases], collapse = "\n"))
  bad_row("1,2,.5,1,2,1,2", "['\"]?a|2", "expected 0 or 1")
  bad_row("1,1,1,1,2,1,2", "'q'", "expected a probability strictly between 0 and 1",
          c("--diagnostics", input))
  bad_row("1,1,,1,2,1,2", "'q'", "missing value. Supply a fitted probability",
          c("--diagnostics", "--details", input))
  writeLines(c(header, valid_row, "", "0,1,1e-309,0,0,0,0"), input)
  unrepresentable_weight <- run(c("--diagnostics", input))
  expect_error(unrepresentable_weight, 4L, "'q'", "Check the fitted probability")
  stopifnot(identical(run(), unrepresentable_weight))
  bad_row("1,1,.5,1,2,NA,2", "'m0_b'", "missing value. Supply the fitted outcome")
  bad_row("1,1e-1000,.5,1,2,1,2", "'a'", "outside the finite numeric range")
  bad_row('1,1,".5"0,1,2,1,2', "['\"]?q|3", "Use double quotes around values with commas")
  bytes <- charToRaw(paste0(header, "\r\n", valid_row, "\r\n", "1,0,.6,"))
  writeBin(c(bytes, as.raw(0), charToRaw("1,2,1,2\r\n")), input)
  expect_error(run(), 3L, "8", "NUL byte")

  excel_rows <- paste0(header, "\r\n", valid_row, "\r\n", "2,1,.5,2,3,2,3\r\n")
  excel_boms <- list("UTF-16LE" = c(0xff, 0xfe), "UTF-16BE" = c(0xfe, 0xff),
                     "UTF-32LE" = c(0xff, 0xfe, 0, 0), "UTF-32BE" = c(0, 0, 0xfe, 0xff))
  for (encoding in names(excel_boms)) {
    bytes <- iconv(excel_rows, from = "UTF-8", to = encoding, toRaw = TRUE)[[1L]]
    writeBin(c(as.raw(excel_boms[[encoding]]), bytes), input)
    expect_error(run(), 1L, "1", "Save the CSV as UTF-8")
  }

  bytes <- charToRaw(paste0(header, ",note,region\r\n", valid_row, ",,\r\n\r\n",
                            valid_row, ',"Montr\u00e9al, QC","'))
  writeBin(c(bytes, as.raw(0xff), charToRaw('"\r\n')), input)
  expect_error(run(), 4L, "9", "Save the CSV as UTF-8")

  writeLines(c(header, valid_row, "", "1,1,1e-310,0,0,0,0"), input)
  result <- run()
  stopifnot(result$status == 1L, length(result$stdout) == 0L,
            grepl("line 4, columns 'y', 'q', 'm0_a', 'm1_a'", result$stderr, fixed = TRUE),
            grepl("Check the propensity and outcome scale", result$stderr, fixed = TRUE))

  writeLines(c(header, valid_row, "1e200,1,.5,0,0,0,0"), input)
  result <- run()
  stopifnot(result$status == 1L, length(result$stdout) == 0L,
            grepl("candidate a", result$stderr, fixed = TRUE),
            grepl("mse", result$stderr, fixed = TRUE),
            grepl("Rescale the outcomes and predictions", result$stderr, fixed = TRUE))

  result <- run(character())
  stopifnot(result$status == 2L, length(result$stdout) == 0L,
            identical(result$stderr, "Usage: Rscript --vanilla scripts/compare-aipw.R [--details] <predictions.csv>"))

  help <- run("--help")
  stopifnot(help$status == 0L, length(help$stderr) == 0L,
            identical(help$stdout[1L], result$stderr),
            any(grepl("y,a,q,m0_a,m1_a,m0_b,m1_b", help$stdout, fixed = TRUE)))
  stopifnot(any(grepl("--diagnostics", help$stdout, fixed = TRUE)),
            any(grepl("50%", help$stdout, fixed = TRUE)))
  stopifnot("help explains how to export decimal-comma inputs" = all(c(
    'Use a period as the decimal mark. A quoted "1,240" is read as 1240.',
    'If a comma is the decimal mark in your source, export 1.240 instead of "1,240".'
  ) %in% help$stdout))

  summary <- run("../../../examples/campaign-spend.csv")
  stopifnot(summary$status == 0L, length(summary$stderr) == 0L,
            grepl("^Estimated average treatment effects.*158\\..*52\\.", summary$stdout[1L]),
            any(grepl("prediction error.*2087\\.5", summary$stdout)),
            any(grepl("nominal 95% intervals", summary$stdout, ignore.case = TRUE)),
            any(grepl("--details", summary$stdout, fixed = TRUE)))

  readme <- readLines("../../../README.md", encoding = "UTF-8")
  example_end <- match(tail(summary$stdout, 1L), readme)
  next_section <- match("## More commands", readme)
  example_note <- readme[seq.int(example_end + 1L, next_section - 1L)]
  usage <- readLines("../../../docs/usage.md", encoding = "UTF-8")
  stopifnot("README example explains A minus B and links to small-sample interval guidance" =
              any(grepl("A minus B", example_note, fixed = TRUE)) &&
              any(grepl("less than 95% of the time](docs/usage.md#interpret-the-intervals)",
                        example_note, fixed = TRUE)) &&
              "## Interpret the intervals" %in% usage)
}

test_compare_aipw()
