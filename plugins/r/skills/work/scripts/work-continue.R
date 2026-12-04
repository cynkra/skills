args_all <- commandArgs(FALSE)
this_file <- sub("^--file=", "", grep("^--file=", args_all, value = TRUE))
source(file.path(dirname(this_file), "work-lib.R"))

args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 1L) stop("Usage: Rscript work-continue.R <id>")

id <- args[[1L]]
workspace <- Sys.getenv("WORK_WORKSPACE", unset = path.expand("~/projects"))
task_dir <- file.path(workspace, ".tasks", id)

if (!dir.exists(task_dir)) {
  stop("Work environment '", id, "' does not exist at ", task_dir)
}

m <- jsonlite::read_json(file.path(task_dir, "manifest.json"))

message("Resuming work environment: ", m$id)
message("Status:  ", m$status)
message("Created: ", m$created)
message("Spec:    ", m$spec %||% "(none)")
message("Library: ", file.path(task_dir, "library"))
message("R env:   start R from ", task_dir)
message()

if (length(m$packages) == 0L) {

  message("No packages added yet.")
  message("Next: 'work add ", id, " <pkg> <branch>'.")
  quit(save = "no")
}

next_step <- function(uncommitted, has_commits, unpushed, pr) {

  if (uncommitted) {
    return("edits in progress -> /commit when ready")
  }

  if (!is.null(pr)) {
    if (identical(pr$state, "MERGED")) {
      return("PR merged -> 'work finish' then 'work clean'")
    }
    return("PR open -> check CI, address review; merge only when asked")
  }

  if (unpushed || has_commits) {
    return("commits present, no PR -> /pr to push and open")
  }

  "clean worktree, no commits yet -> implement"
}

for (pkg in names(m$packages)) {

  info <- m$packages[[pkg]]
  pkg_dir <- file.path(workspace, pkg)
  wt_dir <- file.path(task_dir, "worktrees", pkg)

  message(
    "--- ", pkg, " (branch: ", info$branch,
    if (!is.null(info$base)) paste0(", base: ", info$base), ") ---"
  )
  message("  worktree: ", wt_dir)

  if (!dir.exists(wt_dir)) {
    message(
      "  worktree MISSING -- re-add with 'work add ", id, " ", pkg,
      " ", info$branch, if (!is.null(info$base)) paste0(" ", info$base),
      "' or investigate"
    )
    message()
    next
  }

  porcelain <- git_capture(wt_dir, c("status", "--porcelain"))
  uncommitted <- is.null(porcelain$status) && length(porcelain$out) > 0L
  if (uncommitted) {
    message("  uncommitted changes (", length(porcelain$out), " file(s))")
  }

  ahead <- git_capture(wt_dir, c("rev-list", "--count", "@{u}..HEAD"))
  unpushed <- is.null(ahead$status) && !identical(ahead$out, "0")
  if (is.null(ahead$status)) {
    if (unpushed) message("  ", ahead$out, " unpushed commit(s)")
  } else {
    message("  no upstream set")
  }

  since <- if (is.null(info$base)) {
    default_branch(pkg_dir)
  } else {
    paste0("origin/", info$base)
  }
  own <- git_capture(
    wt_dir,
    c("rev-list", "--count", paste0(since, "..HEAD"))
  )
  has_commits <- is.null(own$status) && !identical(own$out, "0")

  pr <- gh_pr_for_branch(repo_from_remote(pkg_dir), info$branch)
  if (is.null(pr)) {
    message("  no PR found for branch ", info$branch)
  } else {
    message("  PR #", pr$number, " ", pr$state, " ", pr$url)
  }

  message("  next: ", next_step(uncommitted, has_commits, unpushed, pr))
  message()
}

message("---")
message("cd into a worktree above, re-read the issue / spec for intent,")
message("then resume at the indicated step.")
