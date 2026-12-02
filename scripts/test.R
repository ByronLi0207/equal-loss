options(warn = 2)
for (path in sort(list.files("R", pattern = "[.]R$", full.names = TRUE))) source(path)
for (path in sort(list.files("tests", pattern = "[.]R$", full.names = TRUE))) {
  cat("Testing", basename(path), "\n")
  sys.source(path, envir = new.env(parent = globalenv()))
}
