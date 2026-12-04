workspace <- Sys.getenv("WORK_WORKSPACE", unset = path.expand("~/projects"))
task_base <- file.path(workspace, ".tasks")

manifests <- Sys.glob(file.path(task_base, "*", "manifest.json"))

if (length(manifests) == 0L) {
  message("No work environments.")
  quit(save = "no")
}

rows <- lapply(manifests, function(path) {

  m <- jsonlite::read_json(path)
  pkgs <- paste(names(m$packages), collapse = ", ")
  if (pkgs == "") pkgs <- "(none)"

  data.frame(ID = m$id, Status = m$status, Packages = pkgs)
})

print(do.call(rbind, rows), row.names = FALSE)
