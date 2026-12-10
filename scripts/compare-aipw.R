csv_error <- function(line, column, message) {
  stop(sprintf("line %d, column %s: %s", line, column, message), call. = FALSE)
}

read_csv_lines <- function(path) {
  unreadable <- function(condition) {
    stop("cannot read CSV file ", encodeString(path, quote = "'"), call. = FALSE)
  }
  bytes <- tryCatch(readBin(path, "raw", n = file.size(path)),
                    error = unreadable, warning = unreadable)
  nul <- match(as.raw(0), bytes)
  if (!is.na(nul)) {
    breaks <- which(bytes[seq_len(nul - 1L)] == as.raw(10))
    csv_error(length(breaks) + 1L, paste(nul - max(c(0L, breaks)), "(byte)"),
              "unexpected NUL byte")
  }
  if (identical(head(bytes, 3L), as.raw(c(0xef, 0xbb, 0xbf)))) bytes <- bytes[-(1:3)]
  lines <- strsplit(rawToChar(bytes), "\n", fixed = TRUE, useBytes = TRUE)[[1L]]
  lines <- sub("\r$", "", lines, useBytes = TRUE)
  Encoding(lines) <- "UTF-8"
  bad <- which(!validUTF8(lines))[1L]
  if (!is.na(bad)) csv_error(bad, 1L, "expected a UTF-8 record")
  lines
}

csv_fields <- function(lines, line_numbers) {
  # The appended delimiter makes every match consume a byte, even a final empty field.
  records <- paste0(lines, ",")
  pattern <- '\\G(?:[ \t]*"(?:[^"]++|"")*+"[ \t]*|[^",]*),'
  matches <- gregexpr(pattern, records, perl = TRUE)
  consumed <- vapply(matches, function(match) sum(pmax(0L, attr(match, "match.length"))), integer(1))
  bad <- which(consumed != nchar(records))[1L]
  if (!is.na(bad)) {
    csv_error(line_numbers[bad], sum(matches[[bad]] > 0L) + 1L, "malformed CSV field")
  }
  regmatches(records, matches)
}

field_values <- function(fields) {
  values <- trimws(sub(",$", "", fields))
  quoted <- startsWith(values, '"')
  values[quoted] <- gsub('""', '"', substring(values[quoted], 2L, nchar(values[quoted]) - 1L),
                         fixed = TRUE)
  trimws(values)
}

numeric_column <- function(fields, name, line_numbers) {
  values <- field_values(fields)
  pattern <- "^[+-]?(?:[0-9]+(?:\\.[0-9]*)?|[0-9]{1,3}(?:,[0-9]{3})+(?:\\.[0-9]*)?|\\.[0-9]+)(?:[eE][+-]?[0-9]+)?$"
  numbers <- suppressWarnings(as.numeric(gsub(",", "", values, fixed = TRUE)))
  bad <- which(!grepl(pattern, values, perl = TRUE) | !is.finite(numbers))[1L]
  if (!is.na(bad)) csv_error(line_numbers[bad], paste0("'", name, "'"), "expected a finite number")
  if (name == "a") {
    bad <- which(!numbers %in% 0:1)[1L]
    if (!is.na(bad)) csv_error(line_numbers[bad], "'a'", "expected 0 or 1")
  }
  if (name == "q") {
    bad <- which(numbers <= 0 | numbers >= 1)[1L]
    if (!is.na(bad)) csv_error(line_numbers[bad], "'q'", "expected a probability strictly between 0 and 1")
  }
  numbers
}

read_predictions <- function(path) {
  required <- c("y", "a", "q", "m0_a", "m1_a", "m0_b", "m1_b")
  lines <- read_csv_lines(path)
  line_numbers <- which(nzchar(trimws(lines)))
  if (!length(line_numbers)) csv_error(1L, 1L, "expected a CSV header")
  fields <- csv_fields(lines[line_numbers], line_numbers)
  header <- tolower(field_values(fields[[1L]]))
  blank <- which(!nzchar(header))[1L]
  if (!is.na(blank)) csv_error(line_numbers[1L], blank, "expected a column name")
  duplicate <- anyDuplicated(header)
  if (duplicate) csv_error(line_numbers[1L], duplicate, "duplicate column name")
  missing <- setdiff(required, header)
  if (length(missing)) {
    csv_error(line_numbers[1L], paste0("'", missing[1L], "'"), "required column is missing")
  }
  width <- lengths(fields)
  bad <- which(width != length(header))[1L]
  if (!is.na(bad)) {
    csv_error(line_numbers[bad], min(width[bad], length(header)) + 1L,
              sprintf("expected %d fields, found %d", length(header), width[bad]))
  }
  if (length(fields) < 3L) {
    csv_error(tail(line_numbers, 1L) + 1L, 1L, "expected at least two data rows")
  }
  data <- matrix(unlist(fields[-1L], use.names = FALSE), ncol = length(header), byrow = TRUE)
  setNames(lapply(required, function(name) {
    numeric_column(data[, match(name, header)], name, line_numbers[-1L])
  }), required)
}

comparison_row <- function(data, candidate) {
  y <- data$y
  a <- data$a
  q <- data$q
  m0 <- data[[paste0("m0_", candidate)]]
  m1 <- data[[paste0("m1_", candidate)]]
  scores <- aipw_score(y, a, q, m0, m1)
  n <- length(y)
  mse <- mean((y - ifelse(a == 1, m1, m0))^2)
  ate <- mean(scores)
  se <- stats::sd(scores) / sqrt(n)
  margin <- stats::qnorm(.975) * se
  statistics <- c(n, mse, ate, se, ate - margin, ate + margin, range(q))
  if (any(!is.finite(statistics))) {
    stop(sprintf("candidate %s has summary values outside the finite numeric range", candidate),
         call. = FALSE)
  }
  paste(c(candidate, sprintf("%.15g", statistics)), collapse = ",")
}

args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 1L) {
  cat("Usage: Rscript --vanilla compare-aipw.R <predictions.csv>\n", file = stderr())
  quit(save = "no", status = 2L)
}
tryCatch({
  script <- sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE)[1L])
  # The Unix R launcher encodes whitespace in the script argument.
  if (.Platform$OS.type == "unix") {
    script <- gsub("~+~", " ", script, fixed = TRUE, useBytes = TRUE)
    script <- gsub("~t~", "\t", script, fixed = TRUE, useBytes = TRUE)
    script <- gsub("~n~", "\n", script, fixed = TRUE, useBytes = TRUE)
  }
  repo <- dirname(dirname(normalizePath(script, mustWork = TRUE)))
  source(file.path(repo, "R", "fixed.R"))
  data <- read_predictions(args[1L])
  rows <- vapply(c("a", "b"), function(candidate) comparison_row(data, candidate), character(1))
  cat(c("candidate,n,mse,ate,se,ci_lower,ci_upper,q_min,q_max", rows), sep = "\n")
}, error = function(error) {
  cat("Error: ", conditionMessage(error), "\n", sep = "", file = stderr())
  quit(save = "no", status = 1L)
})
