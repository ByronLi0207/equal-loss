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

  csv <- c(" note , M1_b , Y , Q , A , M0_A , m1_a , m0_B , export_status ",
           '"North, zone","1,485.5","1,300.25",.25,0,"1,250.25","1,460.5","1,350.25",ok',
           "", "  ",
           '"Closed ""ok""","1,695.5","1,575.5",0.40,1,"1,340.5","1,455.5","1,340.5",ok',
           "West,1520,1350,6e-1,0,1425,1550,1275,",
           "East,1900,1800,.8,1,1510,1700,1500,ok")
  bytes <- charToRaw(paste0(paste(csv, collapse = "\r\n"), "\r\n"))
  writeBin(c(as.raw(c(0xef, 0xbb, 0xbf)), bytes), input)
  result <- run(c("--details", input))
  stopifnot(result$status == 0L, length(result$stderr) == 0L,
            length(result$stdout) == 3L, length(list.files(all.files = TRUE, no.. = TRUE)) == 0L)
  comparison <- read.csv(text = paste(result$stdout, collapse = "\n"))
  stopifnot(identical(names(comparison),
                      c("candidate", "n", "mse", "ate", "se", "ci_lower", "ci_upper", "q_min", "q_max")),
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
    actual <- unlist(comparison[candidate, -1L], use.names = FALSE)
    stopifnot(isTRUE(all.equal(actual, expected, tolerance = 1e-10)))
  }

  # One row per arm with zero predictions gives zero loss, effect and uncertainty.
  run_boundary <- function(data_rows) {
    writeLines(c("y,a,q,m0_a,m1_a,m0_b,m1_b", data_rows), input)
    result <- run(c("--details", input))
    stopifnot(result$status == 0L, length(result$stderr) == 0L)
    read.csv(text = paste(result$stdout, collapse = "\n"))
  }
  zero <- run_boundary(c("0,0,.5,0,0,0,0", "0,1,.5,0,0,0,0"))
  stopifnot(all(zero$n == 2L), all(zero[c("mse", "ate", "se", "ci_lower", "ci_upper")] == 0))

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

  expect_error <- function(result, line, column, reason) {
    location <- paste0("^.*line ", line, ", column (", column, ")")
    stopifnot(result$status == 1L, length(result$stdout) == 0L,
              length(result$stderr) == 1L, grepl(location, result$stderr, ignore.case = TRUE),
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
  bad_row <- function(row, column, reason) {
    writeLines(c(header, valid_row, "", row), input)
    expect_error(run(), 4L, column, reason)
  }
  writeLines(c("", "y,a,q,m0_a,m1_a,m0_b", "1,0,.5,1,2,1"), input)
  expect_error(run(), 2L, "['\"]?m1_b", "required column is missing")
  writeLines(paste0(header, ", Y "), input)
  expect_error(run(), 1L, "['\"]?y|8", "duplicate column name")
  bad_row("1,1,.5,1,2,1", "['\"]?m1_b|7", "expected 7 fields, found 6")
  bad_row("1,200,1,.5,1,2,1,2", "8", "expected 7 fields, found 8")
  bad_row('"1,25",1,.5,1,2,1,2', "['\"]?y|1", "expected a finite number")
  bad_row("1e999,1,.5,1,2,1,2", "['\"]?y|1", "expected a finite number")
  bad_row("1,2,.5,1,2,1,2", "['\"]?a|2", "expected 0 or 1")
  bad_row("1,1,1,1,2,1,2", "['\"]?q|3", "expected a probability strictly between 0 and 1")
  bad_row("1,1,,1,2,1,2", "'q'", "missing value. Supply a fitted probability")
  bad_row("1,1,.5,1,2,NA,2", "'m0_b'", "missing value. Supply the fitted outcome")
  bad_row("1,1e-1000,.5,1,2,1,2", "'a'", "outside the finite numeric range")
  bad_row('1,1,".5"0,1,2,1,2', "['\"]?q|3", "Use double quotes around values with commas")
  bytes <- charToRaw(paste0(header, "\r\n", valid_row, "\r\n", "1,0,.6,"))
  writeBin(c(bytes, as.raw(0), charToRaw("1,2,1,2\r\n")), input)
  expect_error(run(), 3L, "8", "NUL byte")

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

  summary <- run("../../../examples/campaign-spend.csv")
  stopifnot(summary$status == 0L, length(summary$stderr) == 0L,
            grepl("^Estimated average treatment effects.*158\\..*52\\.", summary$stdout[1L]),
            any(grepl("prediction error.*2087\\.5", summary$stdout)),
            any(grepl("nominal 95% intervals", summary$stdout, ignore.case = TRUE)),
            any(grepl("--details", summary$stdout, fixed = TRUE)))
}

test_compare_aipw()
