test_report_aipw <- function() {
  input <- tempfile("report input ", tmpdir = ".work", fileext = ".csv")
  output <- tempfile("report output ", tmpdir = ".work", fileext = ".md")
  stdout <- tempfile(tmpdir = ".work")
  stderr <- tempfile(tmpdir = ".work")
  on.exit(unlink(c(input, output, stdout, stderr)))
  run <- function(args) {
    status <- system2(file.path(R.home("bin"), "Rscript"),
                      c("--vanilla", shQuote(c("scripts/compare-aipw.R", args))),
                      stdout = stdout, stderr = stderr)
    list(status = status, stdout = readLines(stdout), stderr = readLines(stderr))
  }

  rows <- c(" Customer ID , Y , A , Q , M0_A , M1_A , M0_B , M1_B ",
            '0001,"1,258",0,.5,1257,1260,1258,1260', "",
            "0002,1259,0,.5,1260,1262,1259,1262",
            "0003,1265,1,.5,1260,1264,1260,1266",
            "0004,1265,1,.5,1262,1267,1262,1266")
  writeLines(enc2utf8(c(paste0("\ufeff", rows[1L]), rows[-1L])), input, useBytes = TRUE)
  original <- readBin(input, "raw", n = file.size(input))
  args <- c("--report", input, "--output", output, "--unit", "CAD per customer",
            "--train", "2026-09", "--holdout", "2026-10",
            "--model-a", "~ `prior orders`", "--model-b", "~ `prior orders` + sessions")
  help <- run(c("--report", "--help"))
  stopifnot(help$status == 0L, any(grepl("--unit", help$stdout, fixed = TRUE)))
  result <- run(args)
  stopifnot("report gives the paired conclusion before its path" =
              result$status == 0L && length(result$stderr) == 0L &&
              length(result$stdout) == 2L && startsWith(result$stdout[1L], "A minus B is 0.25") &&
              grepl("The interval includes zero.", result$stdout[1L], fixed = TRUE) &&
              startsWith(result$stdout[2L], "Wrote ") && endsWith(result$stdout[2L], paste0(basename(output), ".")))
  saved <- readLines(output, encoding = "UTF-8")
  stopifnot("report identifies the periods, arms, units, formulas and source predictions" =
              sum(grepl(basename(input), saved, fixed = TRUE)) == 1L &&
              sum(grepl("CAD per customer", saved, fixed = TRUE)) == 1L &&
              all(c("- Training month: 2026-09", "- Holdout month: 2026-10",
                    "- Holdout rows: 4 (2 control, 2 treated)",
                    "- Model A formula: `` ~ `prior orders` ``",
                    "- Model B formula: `` ~ `prior orders` + sessions ``") %in% saved),
            identical(readBin(input, "raw", n = file.size(input)), original))
  table <- saved[startsWith(saved, "|")]
  stopifnot(length(table) == 5L,
            table[1L] == "| Model | Estimated effect | Nominal 95% Wald interval | Mean squared prediction error |",
            tail(saved, 1L) == tail(table, 1L))
  cells <- lapply(strsplit(substring(table[-(1:2)], 2L), "|", fixed = TRUE), trimws)
  stopifnot(identical(vapply(cells, `[`, character(1), 1L), c("A", "B", "A minus B")),
            identical(vapply(cells, `[`, character(1), 4L), c("1.75", "0.5", "N/A")))
  # At q = .5 the observed residual is added twice in treatment and
  # subtracted twice in control. The scores are (1, 4, 6, 1) and (2, 3, 4, 2).
  # Their sample variances are 6 and 11/12. The paired mean is 1/4 with SE 3/4.
  effects <- c(3, 2.75, .25)
  margins <- 1.959963984540054 * c(sqrt(1.5), sqrt(11/48), .75)
  for (i in seq_along(cells)) {
    endpoints <- as.numeric(strsplit(gsub("[\\[\\]]", "", cells[[i]][3L], perl = TRUE), ",")[[1L]])
    stopifnot(as.numeric(cells[[i]][2L]) == effects[i],
              max(abs(endpoints - (effects[i] + c(-1, 1) * margins[i]))) < 1e-5)
  }

  reject <- function(command, fix) {
    error <- run(command)
    stopifnot(error$status == 1L, length(error$stdout) == 0L,
              length(error$stderr) == 1L, grepl(basename(input), error$stderr, fixed = TRUE),
              grepl(fix, error$stderr, fixed = TRUE), identical(readLines(output), saved))
  }
  reject(args[-(match("--unit", args) + 0:1)], "supply --unit")
  later_train <- args
  later_train[match("--train", args) + 1L] <- "2026-11"
  reject(later_train, "training before holdout")
  same_path <- args
  same_path[match("--output", args) + 1L] <- input
  reject(same_path, "different from the input")
  stopifnot(identical(readBin(input, "raw", n = file.size(input)), original))
  writeLines(sub("0002,1259", '0002,"1,25"', rows, fixed = TRUE), input)
  reject(args, "line 4, column 'y': expected a finite number. Use a decimal point")

  writeLines(sub("0002,1259,0,.5", "0002,1259,0,.999", rows, fixed = TRUE), input)
  warning <- run(args)
  warned_report <- readLines(output)
  weight_note <- tail(warned_report, 1L)
  weight_values <- regmatches(weight_note, regexec(
    "^Concentrated weights in control \\(max share ([0-9.]+)%, weight ESS ([0-9.]+) of 2\\)\\.",
    weight_note
  ))[[1L]]
  stopifnot("report lists weight concentration below the table for the affected group" =
              length(weight_values) == 3L && sum(startsWith(warned_report, "|")) == 5L,
            abs(as.numeric(weight_values[2L]) - 100 * 500 / 501) < 1e-4,
            abs(as.numeric(weight_values[3L]) - 501^2 / (500^2 + 1)) < 1e-5,
            "terminal gives the conclusion, report path and a brief warning" =
              warning$status == 0L && length(warning$stdout) == 2L &&
              startsWith(warning$stdout[1L], "A minus B is ") &&
              startsWith(warning$stdout[2L], "Wrote ") &&
              endsWith(warning$stdout[2L], paste0(basename(output), ".")) &&
              identical(warning$stderr, "Warning: concentrated weights. See the report for details."))

  interval_text <- function(line) regmatches(line, regexpr("\\[[^]]+\\]", line))
  check_tolerance_interval <- function(scores, tolerance, expected, verdict) {
    arms <- c(0, 0, 1, 1)
    # At q = .5, the paired score is m1_a in control and -m1_a in treatment.
    writeLines(c("y,a,q,m0_a,m1_a,m0_b,m1_b",
                 sprintf("0,%d,.5,0,%.17g,0,0", arms, (1 - 2 * arms) * scores)), input)
    result <- run(c(args, "--tolerance", tolerance))
    report <- readLines(output)
    interval <- interval_text(report[startsWith(report, "| A minus B |")])
    endpoints <- as.numeric(strsplit(substring(interval, 2L, nchar(interval) - 1L), ",")[[1L]])
    limit <- as.numeric(tolerance)
    stopifnot("displayed paired interval agrees with the tolerance verdict" =
                result$status == 0L && length(result$stderr) == 0L &&
                identical(interval, interval_text(result$stdout[1L])) &&
                grepl(verdict, result$stdout[1L], fixed = TRUE) && verdict %in% report &&
                identical(sign(endpoints + limit), sign(expected + limit)) &&
                identical(sign(endpoints - limit), sign(expected - limit)))
  }

  offsets <- (0:3) / 10
  margin <- qnorm(.975) * sd(offsets) / sqrt(length(offsets))
  lower <- -0.5000001
  scores <- lower + offsets - mean(offsets) + margin
  expected <- lower + c(0, 2 * margin)
  crosses <- "The paired interval crosses a tolerance boundary."
  outside <- "The paired interval is entirely outside the tolerance."
  check_tolerance_interval(scores, "0.5", expected, crosses)
  check_tolerance_interval(-scores, "0.5", -rev(expected), crosses)
  above <- 0.5 + .Machine$double.eps / 2
  check_tolerance_interval(rep(above, 4), "0.5", rep(above, 2), outside)
  check_tolerance_interval(rep(0.5000001, 4), "0.50000005", rep(0.5000001, 2), outside)
  check_tolerance_interval(rep(0.5, 4), "0.5", rep(0.5, 2), "The paired interval is within the tolerance.")
}

test_report_aipw()
