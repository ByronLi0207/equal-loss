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
  writeLines(enc2utf8(rows), input, useBytes = TRUE)
  args <- c("--prepare", input, "--output", output, "--id", "customer id",
            "--date", "month", "--treatment", "offered", "--probability", "probability",
            "--outcome", "profit", "--train", "2026-10", "--holdout", "2026-11",
            "--unit", "USD per customer", "--model-a", "~ x", "--model-b", "~ X + z")

  help <- run(c("--prepare", "--help"))
  stopifnot(help$status == 0L, any(grepl("--categorical", help$stdout, fixed = TRUE)))
  result <- run(args)
  stopifnot(result$status == 0L, length(result$stderr) == 0L,
            grepl("2 held-out rows", result$stdout[1L], fixed = TRUE),
            grepl(output, result$stdout[2L], fixed = TRUE),
            identical(readBin(output, "raw", n = 3L), as.raw(c(239, 187, 191))))
  csv <- readLines(output, encoding = "UTF-8")
  csv[1L] <- sub("^\ufeff", "", csv[1L])
  p <- read.csv(text = csv, check.names = FALSE, encoding = "UTF-8",
                colClasses = c("Customer ID" = "character"))
  stopifnot(identical(names(p), c("Customer ID", "y", "a", "q", "m0_a", "m1_a", "m0_b", "m1_b",
                                  "Training month", "Holdout month", "Outcome unit",
                                  "Model A formula", "Model B formula")),
            identical(enc2utf8(p[["Customer ID"]]), enc2utf8(c("0012", "M\u00fcnchen|2"))),
            identical(p$y, c(20, 1250.5)), identical(p$a, 0:1),
            identical(p$q, c(.4, .6)), all(p[["Training month"]] == "2026-10"),
            all(p[["Holdout month"]] == "2026-11"), all(p[["Outcome unit"]] == "USD per customer"),
            all(p[["Model A formula"]] == "~ x"), all(p[["Model B formula"]] == "~ X + z"))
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
  md <- readLines(output, encoding = "UTF-8")
  stopifnot(markdown$status == 0L, any(grepl("USD per customer", md, fixed = TRUE)),
            any(grepl("| Customer ID | Observed outcome", md, fixed = TRUE)),
            any(grepl("M\u00fcnchen&#124;2", md, fixed = TRUE)))

  reject <- function(data, line, column, fix, command = args) {
    writeLines(enc2utf8(data), input, useBytes = TRUE)
    result <- run(command)
    stopifnot(result$status == 1L, length(result$stdout) == 0L,
              length(result$stderr) == 1L, grepl(input, result$stderr, fixed = TRUE),
              grepl(sprintf("line %d, column '%s'", line, column), result$stderr, fixed = TRUE),
              grepl(fix, result$stderr, fixed = TRUE),
              identical(readLines(output, encoding = "UTF-8"), md))
  }
  bad <- rows
  bad[9L] <- sub("2026/11/2", "11/31/2026", bad[9L], fixed = TRUE)
  reject(bad, 9L, "MONTH", "Use YYYY-MM")
  bad[9L] <- sub("2026/11/2", "2026-10", rows[9L], fixed = TRUE)
  bad[10L] <- sub("2026-11-03", "2026-10-03", rows[10L], fixed = TRUE)
  reject(bad, 1L, "MONTH", "holdout month")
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

  sample_args <- args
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
