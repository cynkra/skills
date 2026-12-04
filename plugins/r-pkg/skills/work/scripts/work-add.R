args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 3L) {
  stop("Usage: Rscript work-add.R <id> <pkg> <branch> [<base>]")
}

id <- args[[1L]]
pkg <- args[[2L]]
branch <- args[[3L]]
base <- if (length(args) >= 4L) args[[4L]]

workspace <- Sys.getenv("WORK_WORKSPACE", unset = path.expand("~/projects"))
task_dir <- file.path(workspace, ".tasks", id)
pkg_dir <- file.path(workspace, pkg)
wt_dir <- file.path(task_dir, "worktrees", pkg)

if (!dir.exists(task_dir)) {
  stop("Work environment '", id, "' does not exist at ", task_dir)
}
if (!file.exists(file.path(pkg_dir, ".git"))) {
  stop("'", pkg, "' is not a git repo at ", pkg_dir)
}
if (dir.exists(wt_dir)) {
  stop("Package '", pkg, "' already added to work environment '", id, "'")
}

if (is.null(base)) {
  add <- c("worktree", "add", wt_dir, "-b", branch)
} else {

  start <- paste0("origin/", base)
  found <- system2(
    "git",
    c("-C", pkg_dir, "rev-parse", "--verify", "--quiet", start),
    stdout = FALSE
  )
  if (!identical(found, 0L)) {
    stop("'", start, "' not found in ", pkg_dir, "; fetch origin first")
  }

  add <- c("worktree", "add", "--no-track", "-b", branch, wt_dir, start)
}

status <- system2("git", c("-C", pkg_dir, add))

if (!identical(status, 0L)) {
  stop("git worktree add failed (exit ", status, "); manifest not updated")
}

if (!is.null(base)) {
  system2(
    "git",
    c(
      "-C", pkg_dir, "config",
      paste0("branch.", branch, ".gh-merge-base"), base
    )
  )
}

manifest_path <- file.path(task_dir, "manifest.json")
manifest <- jsonlite::read_json(manifest_path)
manifest$packages[[pkg]] <- c(
  list(branch = branch),
  if (!is.null(base)) list(base = base)
)

jsonlite::write_json(
  manifest,
  manifest_path,
  pretty = TRUE,
  auto_unbox = TRUE,
  null = "null"
)

message(
  "Added '", pkg, "' to work environment '", id,
  "' on branch '", branch, "'",
  if (!is.null(base)) paste0(", from '", base, "', which its PR targets")
)
message("Worktree: ", wt_dir)
