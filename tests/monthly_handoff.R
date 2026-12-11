test_monthly_handoff <- function() {
  input <- tempfile("retention export, ", tmpdir = ".work", fileext = ".csv")
  annotated <- tempfile("retention predictions ", tmpdir = ".work", fileext = ".csv")
  unbounded <- tempfile(tmpdir = ".work", fileext = ".csv")
  plain <- tempfile(tmpdir = ".work", fileext = ".csv")
  report <- tempfile("retention report ", tmpdir = ".work", fileext = ".md")
  stdout <- tempfile(tmpdir = ".work")
  stderr <- tempfile(tmpdir = ".work")
  on.exit(unlink(c(input, annotated, unbounded, plain, report, stdout, stderr)))
  old_locale <- Sys.getenv("LC_ALL", unset = NA_character_)
  Sys.setenv(LC_ALL = "C")
  on.exit(if (is.na(old_locale)) Sys.unsetenv("LC_ALL") else Sys.setenv(LC_ALL = old_locale), add = TRUE)

  run <- function(args) {
    status <- system2(file.path(R.home("bin"), "Rscript"),
                      c("--vanilla", shQuote(c("scripts/compare-aipw.R", args))),
                      stdout = stdout, stderr = stderr)
    list(status = status, stdout = readLines(stdout, encoding = "UTF-8"),
         stderr = readLines(stderr, encoding = "UTF-8"))
  }
  omit <- function(args, key) args[-(match(key, args) + 0:1)]
  bytes <- function(path) readBin(path, "raw", n = file.size(path))
  write_utf8 <- function(rows, path) writeLines(enc2utf8(rows), path, useBytes = TRUE)

  training <- expand.grid(x = 0:1, z = c(-1, 1), channel = c("app", "sms", "email"),
                          region = c("east", "west"), a = 0:1)
  probabilities <- c(app = .25, sms = .50, email = .75)
  training_y <- with(training, 10 + 3 * a + 2 * x + 4 * (channel == "sms") +
                       2 * (channel == "email") + (region == "west") + z)
  keys <- c("00000101", "M\u00fcnchen,102", " 00000103 ", "00000104")
  header <- paste(" Loyalty ID , ASSIGNMENT DATE , OFFERED , Probability , Margin CAD ,",
                  " Prior Orders , App Sessions , CRM Channel , Region ")
  rows <- c(paste0("\ufeff", header),
            with(training, paste(seq_along(a), "2026-09-15", a, probabilities[channel],
                                 training_y, x, z, channel, region, sep = ",")), "",
            paste0('"', keys, '",', c("10/2/2026,0,.25,14,2,1,app,east",
                                      '2026/10/3,1,.25,"1,250.5",4,-1,app,west',
                                      "2026-10-04,0,.50,18,1,-1,sms,east",
                                      "2026-10,1,.75,19,3,1,email,east")))
  write_utf8(rows, input)
  campaign <- '000042, "Fall" `trial`'
  formula_a <- "~ `prior orders` + `crm channel` + region"
  formula_b <- paste(formula_a, "+ `app sessions`")
  prepare <- c("--prepare", input, "--output", annotated, "--id", "loyalty id",
               "--date", "Assignment Date", "--treatment", "offered", "--probability", "probability",
               "--outcome", "margin cad", "--categorical", "CRM Channel", "--categorical", "region",
               "--train", "2026-09", "--holdout", "2026-10", "--model-a", formula_a, "--model-b", formula_b,
               "--campaign-id", campaign, "--snapshot-date", "2026-11-04", "--unit", "CAD per customer",
               "--tolerance", "0.50")
  made <- run(prepare)
  stopifnot(made$status == 0L, length(made$stderr) == 0L, length(made$stdout) == 2L,
            grepl("4 held-out rows using 48 training rows", made$stdout[1L], fixed = TRUE),
            endsWith(made$stdout[2L], paste0(basename(annotated), ".")))
  saved <- bytes(annotated)
  stopifnot(identical(head(saved, 3L), as.raw(c(239, 187, 191))))
  lines <- readLines(annotated, encoding = "UTF-8")
  lines[1L] <- sub("^\ufeff", "", lines[1L])
  stopifnot(lines[1L] == "Equal-loss run,1,,,,,,", sum(!nzchar(lines)) == 1L)
  csv <- read.csv(text = lines, header = FALSE, colClasses = "character", encoding = "UTF-8")
  split <- which(csv$V1 == "Loyalty ID")
  settings <- csv[seq.int(2L, split - 1L), 1:2]
  stopifnot(ncol(csv) == 8L, nrow(csv) - split == length(keys),
            sum(csv$V1 == "Source CSV") == 1L,
            endsWith(gsub("\\", "/", settings$V2[settings$V1 == "Source CSV"], fixed = TRUE), basename(input)),
            identical(settings$V2[settings$V1 == "Campaign ID"], campaign),
            identical(settings$V2[settings$V1 == "Snapshot date"], "2026-11-04"),
            identical(tolower(settings$V2[settings$V1 == "Categorical column"]), c("crm channel", "region")),
            identical(as.numeric(settings$V2[settings$V1 == "Tolerance"]), .5),
            identical(settings$V2[settings$V1 %in% c("Model A formula", "Model B formula")], c(formula_a, formula_b)))
  mappings <- c("ID column" = "loyalty id", "Date column" = "assignment date",
                "Treatment column" = "offered", "Probability column" = "probability",
                "Outcome column" = "margin cad")
  stopifnot(identical(tolower(settings$V2[match(names(mappings), settings$V1)]), unname(mappings)),
            identical(unlist(csv[split, ], use.names = FALSE),
                      c("Loyalty ID", "Observed outcome", "Treatment assigned", "Assignment probability",
                        "Model A control prediction", "Model A treatment prediction",
                        "Model B control prediction", "Model B treatment prediction")),
            identical(enc2utf8(csv$V1[(split + 1L):nrow(csv)]), enc2utf8(keys)))

  # The balanced training grid makes sessions orthogonal to each term in the
  # smaller model. Both arms gain exactly z in model B. At the observed q,
  # the A-minus-B score is -z/(1-q) for controls and z/q for treated rows.
  scores <- c(-4 / 3, -4, 2, 4 / 3)
  se <- stats::sd(scores) / sqrt(length(scores))
  ci <- mean(scores) + c(-1, 1) * 1.959963984540054 * se
  diagnostics <- run(c("--diagnostics", "--details", annotated))
  stopifnot(diagnostics$status == 0L)
  pair <- read.csv(text = diagnostics$stdout)
  stopifnot(abs(pair$delta_ate - mean(scores)) < 1e-10, abs(pair$delta_se - se) < 1e-10,
            max(abs(c(pair$delta_ci_lower, pair$delta_ci_upper) - ci)) < 1e-10)

  bad_date <- prepare
  bad_date[match("--snapshot-date", prepare) + 1L] <- "2026-02-30"
  for (command in list(omit(prepare, "--snapshot-date"), omit(prepare, "--unit"), bad_date)) {
    failure <- run(command)
    stopifnot(failure$status == 1L, !length(failure$stdout),
              grepl(basename(input), failure$stderr, fixed = TRUE), identical(bytes(annotated), saved))
  }

  no_tolerance <- omit(prepare, "--tolerance")
  no_tolerance[match("--output", no_tolerance) + 1L] <- unbounded
  stopifnot(run(no_tolerance)$status == 0L)
  unlink(input)
  crossed <- "The paired interval crosses a tolerance boundary."
  unbounded_args <- c("--report", unbounded, "--output", report)
  without_tolerance <- run(unbounded_args)
  stopifnot(without_tolerance$status == 0L,
            endsWith(without_tolerance$stdout[1L], "The interval includes zero."),
            !any(grepl("tolerance", readLines(report), ignore.case = TRUE)))
  later_tolerance <- run(c(unbounded_args, "--tolerance", "0.50"))
  stopifnot(later_tolerance$status == 0L, endsWith(later_tolerance$stdout[1L], crossed))

  report_args <- c("--report", annotated, "--output", report)
  result <- run(report_args)
  stopifnot(result$status == 0L, length(result$stdout) == 2L,
            endsWith(result$stdout[1L], crossed),
            endsWith(result$stdout[2L], paste0(basename(report), ".")))
  report_before <- bytes(report)
  rendered <- readLines(report, encoding = "UTF-8")
  table <- which(startsWith(rendered, "|"))
  stopifnot(length(table) == 5L,
            sum(grepl(basename(input), rendered[seq_len(min(table) - 1L)], fixed = TRUE)) == 1L,
            sum(grepl(campaign, rendered[seq_len(min(table) - 1L)], fixed = TRUE)) == 1L,
            sum(grepl("- Snapshot date:", rendered, fixed = TRUE)) == 1L,
            sum(grepl("CAD per customer", rendered, fixed = TRUE)) == 1L,
            any(grepl(crossed, rendered[-seq_len(max(table))], fixed = TRUE)))

  reject_report <- function(command, message) {
    failure <- run(command)
    stopifnot(failure$status == 1L, !length(failure$stdout),
              grepl(basename(command[2L]), failure$stderr, fixed = TRUE),
              grepl(message, failure$stderr, ignore.case = TRUE), identical(bytes(report), report_before))
  }
  reject_report(c(report_args, "--tolerance", "1"), "tolerance")
  reject_report(c(report_args, "--unit", "USD per customer"), "unit")
  invalid <- lines
  invalid[1L] <- "\ufeffEqual-loss run,99,,,,,,"
  write_utf8(invalid, annotated)
  reject_report(report_args, "line 1.*column.*version")
  invalid <- lines[!grepl('^"Outcome column",', lines)]
  invalid[1L] <- paste0("\ufeff", invalid[1L])
  write_utf8(invalid, annotated)
  reject_report(report_args, "line .*column.*missing saved setting.*Outcome column")
  invalid <- sub('^"Holdout month","2026-10"', '"Holdout month","2026-09"', lines)
  invalid[1L] <- paste0("\ufeff", invalid[1L])
  write_utf8(invalid, annotated)
  reject_report(report_args, "line .*column.*holdout month after the training month")

  plain_args <- c("--report", plain, "--output", report, "--unit", "CAD per customer",
                  "--train", "2026-09", "--holdout", "2026-10",
                  "--model-a", formula_a, "--model-b", formula_b, "--tolerance", "0.50")
  writeLines(c("y,a,q,m0_a,m1_a,m0_b,m1_b", "10,0,.5,0,0,0,0", "11,1,.5,0,0,0,0"), plain)
  for (limit in c("-0.50", "Inf", "0,50", "1e-999")) {
    bad_limit <- plain_args
    bad_limit[length(bad_limit)] <- limit
    reject_report(bad_limit, "tolerance")
  }
  exact <- run(c(omit(plain_args, "--tolerance"), "--tolerance", "0"))
  stopifnot(exact$status == 0L, endsWith(exact$stdout[1L], "The paired interval is within the tolerance."),
            "- Tolerance range: [0, 0]" %in% readLines(report))

  # At q = .5 these four rows all have a paired score equal to difference.
  # The point interval touching the band is inside. The just-larger point
  # rounds to the same text but is entirely outside.
  for (difference in c(.50, -.50, .50000001, -.75)) {
    writeLines(c("y,a,q,m0_a,m1_a,m0_b,m1_b",
                 paste(c(10, 11, 12, 13), rep(0:1, each = 2), .5,
                       sprintf("%.10f", rep(c(difference, -difference), each = 2L)), 0, 0, 0,
                       sep = ",")), plain)
    decision <- if (abs(difference) <= .50) "The paired interval is within the tolerance." else
      "The paired interval is entirely outside the tolerance."
    result <- run(plain_args)
    stopifnot(result$status == 0L, endsWith(result$stdout[1L], decision),
              any(grepl(decision, readLines(report), fixed = TRUE)))
  }
}

test_monthly_handoff()
