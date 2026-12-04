args_all <- commandArgs(FALSE)
this_file <- sub("^--file=", "", grep("^--file=", args_all, value = TRUE))
source(file.path(dirname(this_file), "work-lib.R"))

args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 1L) stop("Usage: Rscript work-clean.R <id>")

id <- args[[1L]]
workspace <- Sys.getenv("WORK_WORKSPACE", unset = path.expand("~/projects"))
task_dir <- file.path(workspace, ".tasks", id)

if (!dir.exists(task_dir)) {
  stop("Work environment '", id, "' does not exist at ", task_dir)
}

m <- jsonlite::read_json(file.path(task_dir, "manifest.json"))

message("Work environment: ", id)
message()

to_close <- character()

for (pkg in names(m$packages)) {

  info <- m$packages[[pkg]]
  wt_dir <- file.path(task_dir, "worktrees", pkg)

  message("--- ", pkg, " (branch: ", info$branch, ") ---")

  repo <- repo_from_remote(file.path(workspace, pkg))
  pr <- gh_pr_for_branch(repo, info$branch)

  if (is.null(pr)) {
    message("  no PR found for branch ", info$branch)
  } else {
    message("  PR #", pr$number, " ", pr$state)
  }

  # A merge closes the issues its trailers name only if GitHub linked them,
  # and GitHub has silently stopped linking them before.
  if (identical(pr$state, "MERGED")) {

    for (issue in closing_issues(pr$body)) {

      state <- gh_issue_state(repo, issue)
      message("  issue #", issue, " ", state)

      if (identical(state, "OPEN")) {
        to_close <- c(
          to_close,
          sprintf(
            "gh issue close %s --repo %s --reason completed --comment %s",
            issue, repo, shQuote(paste0("Fixed by #", pr$number, "."))
          )
        )
      }
    }
  }

  if (!dir.exists(wt_dir)) {
    message("  worktree missing at ", wt_dir)
    message()
    next
  }

  porcelain <- git_capture(wt_dir, c("status", "--porcelain"))
  if (is.null(porcelain$status) && length(porcelain$out) > 0L) {
    message("  uncommitted changes (", length(porcelain$out), " file(s))")
  }

  ahead <- git_capture(wt_dir, c("rev-list", "--count", "@{u}..HEAD"))
  if (!is.null(ahead$status)) {
    message("  no upstream set — cannot check unpushed commits")
  } else if (!identical(ahead$out, "0")) {
    message("  ", ahead$out, " unpushed commit(s)")
  }

  message()
}

if (length(to_close)) {

  message("---")
  message("Issues a merged PR left open (close them before removing):")
  message()

  for (cmd in to_close) {
    message("  ", cmd)
  }

  message()
}

message("---")
message("Removal commands (run after confirming with the user):")
message()

for (pkg in names(m$packages)) {

  pkg_dir <- file.path(workspace, pkg)
  wt_dir <- file.path(task_dir, "worktrees", pkg)
  message("  git -C ", pkg_dir, " worktree remove ", wt_dir)
}

# The TMPDIR link work-create.R puts in /tmp; an env older than it points
# TMPDIR inside the task, which the rm -rf below covers.
renviron <- file.path(task_dir, ".Renviron")

if (file.exists(renviron)) {

  tmp_dir <- sub(
    "^TMPDIR=", "", grep("^TMPDIR=", readLines(renviron), value = TRUE)
  )

  if (length(tmp_dir) && nzchar(Sys.readlink(tmp_dir))) {
    message("  rm ", tmp_dir)
  }
}

message("  rm -rf ", task_dir)
