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

  csv <- c(" note , M1_b , Y , Q , A , M0_A , m1_a , m0_B ",
           '"North, zone","1,485.5","1,300.25",.25,0,"1,250.25","1,460.5","1,350.25"',
           "", "  ",
           '"Closed ""ok""","1,695.5","1,575.5",0.40,1,"1,340.5","1,455.5","1,340.5"',
           "West,1520,1350,6e-1,0,1425,1550,1275",
           "East,1900,1800,.8,1,1510,1700,1500")
  bytes <- charToRaw(paste0(paste(csv, collapse = "\r\n"), "\r\n"))
  writeBin(c(as.raw(c(0xef, 0xbb, 0xbf)), bytes), input)
  result <- run()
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

  expect_error <- function(result, line, column, reason) {
    location <- paste0("^.*line ", line, ", column (", column, ")")
    stopifnot(result$status == 1L, length(result$stdout) == 0L,
              length(result$stderr) == 1L, grepl(location, result$stderr, ignore.case = TRUE),
              grepl(reason, result$stderr, fixed = TRUE))
  }
  header <- "y,a,q,m0_a,m1_a,m0_b,m1_b"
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
  bad_row('1,1,".5"0,1,2,1,2', "['\"]?q|3", "malformed CSV field")
  bytes <- charToRaw(paste0(header, "\r\n", valid_row, "\r\n", "1,0,.6,"))
  writeBin(c(bytes, as.raw(0), charToRaw("1,2,1,2\r\n")), input)
  expect_error(run(), 3L, "8", "NUL byte")

  result <- run(character())
  stopifnot(result$status == 2L, length(result$stdout) == 0L,
            length(result$stderr) == 1L, grepl("^Usage:", result$stderr))
}

test_compare_aipw()
