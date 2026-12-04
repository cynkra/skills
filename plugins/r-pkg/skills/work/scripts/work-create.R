args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 1L) {
  stop("Usage: Rscript work-create.R <id> [<spec>]")
}

id <- args[[1L]]
spec_arg <- if (length(args) >= 2L) args[[2L]] else NULL

workspace <- Sys.getenv("WORK_WORKSPACE", unset = path.expand("~/projects"))
task_dir <- file.path(workspace, ".tasks", id)

if (dir.exists(task_dir)) {
  stop(
    "Work environment '", id, "' already exists at ", task_dir, ". ",
    "It belongs to the session that created it: adopting it needs ",
    "explicit operator approval, so ask the user before touching it."
  )
}

# A spec is a URL, recorded as given, or a local path, recorded absolute.
spec <- if (is.null(spec_arg) || grepl("^[a-z]+://", spec_arg)) {
  spec_arg
} else {
  if (!file.exists(spec_arg)) stop("Spec path does not exist: ", spec_arg)
  normalizePath(spec_arg)
}

dir.create(file.path(task_dir, "library"), recursive = TRUE)
dir.create(file.path(task_dir, "worktrees"))
dir.create(file.path(task_dir, "scratch"))

baseline <- .libPaths()[[1L]]
for (pkg in list.dirs(baseline, full.names = TRUE, recursive = FALSE)) {
  file.symlink(pkg, file.path(task_dir, "library", basename(pkg)))
}

# R reads .Renviron from its working directory before it creates the
# session tempdir, so R started from the task root writes its temp files
# into scratch/. It gets there through a short link in /tmp: Chromium puts a
# lock socket under TMPDIR, a socket path holds at most 107 characters, and
# e2e test setups can nest Chromium's TMPDIR two levels under R's tempdir,
# so a TMPDIR inside the task is too long for Chromium to start.
tmp_link <- tempfile("tk-", tmpdir = "/tmp")

if (!file.symlink(file.path(task_dir, "scratch"), tmp_link)) {
  stop("Could not link ", tmp_link, " to the task's scratch/")
}

writeLines(sprintf("TMPDIR=%s", tmp_link), file.path(task_dir, ".Renviron"))

# The task's .Renviron and .Rprofile shadow the user's, so load those back,
# after the task library is in place: whatever ~/.Rprofile loads must come
# from it, or the baseline version of a package under work gets in first.
writeLines(
  c(
    sprintf('.libPaths("%s")', file.path(task_dir, "library")),
    'if (file.exists("~/.Renviron")) readRenviron("~/.Renviron")',
    'if (file.exists("~/.Rprofile")) source("~/.Rprofile")'
  ),
  file.path(task_dir, ".Rprofile")
)

jsonlite::write_json(
  list(
    id = id,
    created = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
    status = "active",
    spec = spec,
    packages = setNames(list(), character())
  ),
  file.path(task_dir, "manifest.json"),
  pretty = TRUE,
  auto_unbox = TRUE,
  null = "null"
)

message("Work environment '", id, "' created at ", task_dir)
if (!is.null(spec)) message("Linked spec: ", spec)
message("Start R from ", task_dir, " to use the task library.")
