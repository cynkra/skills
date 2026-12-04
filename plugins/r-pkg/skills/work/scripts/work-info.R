args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 1L) stop("Usage: Rscript work-info.R <id>")

id <- args[[1L]]
workspace <- Sys.getenv("WORK_WORKSPACE", unset = path.expand("~/projects"))
task_dir <- file.path(workspace, ".tasks", id)

if (!dir.exists(task_dir)) {
  stop("Work environment '", id, "' does not exist at ", task_dir)
}

m <- jsonlite::read_json(file.path(task_dir, "manifest.json"))

message("Work:    ", m$id)
message("Status:  ", m$status)
message("Created: ", m$created)
message("Spec:    ", m$spec %||% "(none)")
message()

if (length(m$packages) > 0L) {

  message("Packages:")

  for (pkg in names(m$packages)) {

    info <- m$packages[[pkg]]
    message(
      "  ", pkg, ": branch=", info$branch,
      if (!is.null(info$base)) paste0(" base=", info$base)
    )
    message("    worktree: ", file.path(task_dir, "worktrees", pkg))
  }

} else {
  message("No packages added yet.")
}

message()
message("Library: ", file.path(task_dir, "library"))
message("R env:   start R from ", task_dir)
