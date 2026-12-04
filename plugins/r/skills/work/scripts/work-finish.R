args_all <- commandArgs(FALSE)
this_file <- sub("^--file=", "", grep("^--file=", args_all, value = TRUE))
source(file.path(dirname(this_file), "work-lib.R"))

args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 1L) stop("Usage: Rscript work-finish.R <id>")

id <- args[[1L]]
workspace <- Sys.getenv("WORK_WORKSPACE", unset = path.expand("~/projects"))
task_dir <- file.path(workspace, ".tasks", id)

if (!dir.exists(task_dir)) {
  stop("Work environment '", id, "' does not exist at ", task_dir)
}

manifest_path <- file.path(task_dir, "manifest.json")
m <- jsonlite::read_json(manifest_path)

message("Work environment: ", id)
message()

all_merged <- length(m$packages) > 0L

for (pkg in names(m$packages)) {

  info <- m$packages[[pkg]]
  pkg_dir <- file.path(workspace, pkg)
  wt_dir <- file.path(task_dir, "worktrees", pkg)

  message("--- ", pkg, " (branch: ", info$branch, ") ---")

  if (!dir.exists(wt_dir)) {
    message("  worktree missing at ", wt_dir)
    all_merged <- FALSE
    message()
    next
  }

  porcelain <- git_capture(wt_dir, c("status", "--porcelain"))
  if (is.null(porcelain$status) && length(porcelain$out) > 0L) {
    message("  uncommitted changes (", length(porcelain$out), " file(s))")
    all_merged <- FALSE
  }

  ahead <- git_capture(wt_dir, c("rev-list", "--count", "@{u}..HEAD"))
  if (!is.null(ahead$status)) {
    message("  no upstream set")
    all_merged <- FALSE
  } else if (!identical(ahead$out, "0")) {
    message("  ", ahead$out, " unpushed commit(s)")
    all_merged <- FALSE
  }

  pr <- gh_pr_for_branch(repo_from_remote(pkg_dir), info$branch)
  if (is.null(pr)) {
    message("  no PR found for branch ", info$branch)
    all_merged <- FALSE
  } else {
    message("  PR #", pr$number, " ", pr$state, " ", pr$url)
    if (!identical(pr$state, "MERGED")) all_merged <- FALSE
  }

  message()
}

message("---")

if (all_merged) {

  m$status <- "completed"
  jsonlite::write_json(
    m,
    manifest_path,
    pretty = TRUE,
    auto_unbox = TRUE,
    null = "null"
  )
  message("All PRs merged. Manifest status set to 'completed'.")
  message("Run 'work clean ", id, "' to remove worktrees and the task dir.")

} else {
  message("Not all packages are ready. See per-package status above.")
}
