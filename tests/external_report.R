test_external_report <- function() {
  folder <- tempfile("external report ", tmpdir = ".work")
  dir.create(folder)
  on.exit(unlink(folder, recursive = TRUE))
  input <- file.path(folder, "November folds.csv")
  output <- file.path(folder, "November report.md")
  stdout <- file.path(folder, "stdout")
  stderr <- file.path(folder, "stderr")
  run <- function(args) {
    status <- system2(file.path(R.home("bin"), "Rscript"),
                      c("--vanilla", shQuote(c("scripts/compare-aipw.R", args))),
                      stdout = stdout, stderr = stderr)
    list(status = status, stdout = readLines(stdout), stderr = readLines(stderr))
  }
  writeLines(enc2utf8(c(
    "\ufeff Member ID , Y , A , Q , M0_A , M1_A , M0_B , M1_B ",
    '00000001,"1,200",0,.25,1200,1205,1200,1204',
    "",
    "00000002,1250,0,.5,1251,1255,1252,1255",
    "00000003,1220,1,.25,1214,1219,1216,1220",
    "00000004,1270,1,.5,1262,1272,1264,1269"
  )), input, useBytes = TRUE)
  args <- c("--report", input, "--output", output, "--unit", "CAD per member",
            "--holdout", "2026-11", "--holdout-method", "Two folds within November",
            "--model-a-version", "margin-v3", "--model-b-version", "margin-sessions-v4")
  result <- run(c(args, "--train", "2026-11", "--tolerance", "4"))
  stopifnot(result$status == 0L,
            identical(result$stderr, "Warning: concentrated weights. See the report for details."),
            startsWith(result$stdout[1L], "A minus B is 1 "),
            grepl("The paired interval is within the tolerance.", result$stdout[1L], fixed = TRUE),
            identical(chartr("\\", "/", result$stdout[2L]), paste0("Wrote ", chartr("\\", "/", output), ".")))
  report <- readLines(output)
  table <- report[startsWith(report, "|")]
  settings <- report[seq_len(match(table[1L], report) - 1L)]
  stopifnot(report[3L] == "The paired interval is within the tolerance.",
            all(c("- Prediction file: `November folds.csv`", "- Training month: 2026-11",
                  "- Holdout month: 2026-11", "- Holdout rows: 4 (2 control, 2 treated)",
                  "- Holdout method: `Two folds within November`", "- Model A version: `margin-v3`",
                  "- Model B version: `margin-sessions-v4`", "- Tolerance range: [-4, 4]",
                  "- Outcome unit: `CAD per member`. Mean squared prediction error uses squared outcome units.")
                %in% settings),
            length(table) == 5L, startsWith(tail(report, 1L), "Concentrated weights in "))
  cells <- lapply(strsplit(substring(table[-(1:2)], 2L), "|", fixed = TRUE), trimws)
  # Hand scores from the observed residuals are (5, 6, 9, 6) and (4, 7, 4, 7).
  # Their paired differences (1, -1, 5, -1) have mean 1 and sample variance 8.
  paired_limits <- as.numeric(strsplit(gsub("[\\[\\]]", "", cells[[3L]][3L], perl = TRUE), ",")[[1L]])
  stopifnot(identical(vapply(cells, `[`, character(1), 1L), c("A", "B", "A minus B")),
            identical(as.numeric(vapply(cells, `[`, character(1), 2L)), c(6.5, 5.5, 1)),
            max(abs(paired_limits - (1 + c(-1, 1) * qnorm(.975) * sqrt(8 / 4)))) < 1e-5,
            identical(vapply(cells, `[`, character(1), 4L), c("1.5", "1.25", "N/A")))

  result <- run(args)
  report <- readLines(output)
  stopifnot(result$status == 0L, report[3L] == "The interval includes zero.",
            !any(startsWith(report, "- Training month:")),
            identical(report[startsWith(report, "|")], table))

  reject <- function(command, fix, file = input) {
    result <- run(command)
    stopifnot(result$status == 1L, length(result$stdout) == 0L,
              length(result$stderr) == 1L, grepl(basename(file), result$stderr, fixed = TRUE),
              grepl(fix, result$stderr, fixed = TRUE), identical(readLines(output), report))
  }
  reject(args[-(match("--model-b-version", args) + 0:1)], "supply --model-b-version")
  invalid_holdout <- args
  invalid_holdout[match("--holdout", args) + 1L] <- "2026-13"
  reject(invalid_holdout, "use YYYY-MM for --holdout")
  reject(c(args, "--train", "2026-12"), "training in or before the holdout month")
  reject(c(args, "--model-a", "~ sessions"), "omit --model-a")
  reject(c(args, "--run-record", "settings.csv"), "omit --run-record")

  weekly <- args
  holdout <- match("--holdout", weekly) + 1L
  weekly[holdout] <- "2026-W49"
  result <- run(c(weekly, "--train", "2026-W48"))
  stopifnot("external reports accept and label weekly holdouts" = result$status == 0L)
  report <- readLines(output)
  stopifnot(all(c("- Training week: 2026-W48", "- Holdout week: 2026-W49") %in% report),
            identical(report[startsWith(report, "|")], table))
  result <- run(weekly)
  report <- readLines(output)
  stopifnot(result$status == 0L, "- Holdout week: 2026-W49" %in% report,
            !any(startsWith(report, "- Training week:")))
  invalid_week <- weekly
  invalid_week[holdout] <- "2025-W53"
  reject(invalid_week, "YYYY-Www")
  reject(c(weekly, "--train", "2026-12"), "training in or before the holdout week")
  reject(c(weekly, "--train", "2026-W50"), "training in or before the holdout week")
  reject(c(weekly, "--train", "2025-W53"), "training in or before the holdout week")
  weekly[holdout] <- "2026-W53"
  result <- run(c(weekly, "--train", "2026-W53"))
  report <- readLines(output)
  stopifnot(result$status == 0L,
            all(c("- Training week: 2026-W53", "- Holdout week: 2026-W53") %in% report))

  annotated <- file.path(folder, "saved settings.csv")
  prepared <- run(c("--prepare", "examples/retention.csv", "--output", annotated,
                    "--id", "loyalty_id", "--date", "assignment_date", "--treatment", "offer_assigned",
                    "--probability", "offer_probability", "--outcome", "margin_30d_cad",
                    "--train", "2026-09", "--holdout", "2026-10",
                    "--model-a", "~ prior_margin_30d_cad", "--model-b", "~ app_sessions_30d",
                    "--campaign-id", "RETENTION-OCT", "--snapshot-date", "2026-12-02",
                    "--unit", "CAD per member"))
  stopifnot(prepared$status == 0L)
  args[2L] <- annotated
  reject(args, "the CSV contains saved settings", annotated)
}

test_external_report()
