git_capture <- function(wt_dir, args) {

  out <- suppressWarnings(
    system2(
      "git",
      c("-C", wt_dir, args),
      stdout = TRUE,
      stderr = FALSE
    )
  )

  list(out = out, status = attr(out, "status"))
}

repo_from_remote <- function(pkg_dir) {

  res <- git_capture(pkg_dir, c("remote", "get-url", "origin"))
  if (!is.null(res$status) || length(res$out) == 0L) return(NULL)

  sub(".*github\\.com[:/](.*?)(\\.git)?$", "\\1", trimws(res$out))
}

gh_pr_for_branch <- function(repo, branch) {

  if (is.null(repo)) return(NULL)

  out <- suppressWarnings(
    system2(
      "gh",
      c(
        "pr", "list",
        "--repo", repo,
        "--head", branch,
        "--state", "all",
        "--json", "number,state,url,body",
        "--limit", "1"
      ),
      stdout = TRUE,
      stderr = FALSE
    )
  )

  if (!is.null(attr(out, "status")) || length(out) == 0L) return(NULL)

  prs <- jsonlite::fromJSON(
    paste(out, collapse = "\n"),
    simplifyVector = FALSE
  )

  if (length(prs) == 0L) NULL else prs[[1L]]
}

closing_issues <- function(body) {

  if (!length(body)) return(character())

  refs <- regmatches(
    body,
    gregexpr("(?i)\\b(close|fix|resolve)[a-z]* #[0-9]+", body, perl = TRUE)
  )[[1L]]

  unique(sub(".*#", "", refs))
}

gh_issue_state <- function(repo, number) {

  out <- suppressWarnings(
    system2(
      "gh",
      c(
        "issue", "view", number,
        "--repo", repo,
        "--json", "state",
        "--jq", ".state"
      ),
      stdout = TRUE,
      stderr = FALSE
    )
  )

  if (!is.null(attr(out, "status")) || length(out) == 0L) "UNKNOWN" else out
}

default_branch <- function(dir) {

  res <- git_capture(
    dir,
    c("symbolic-ref", "--short", "refs/remotes/origin/HEAD")
  )

  if (!is.null(res$status) || length(res$out) == 0L) return("main")

  sub("^origin/", "", res$out)
}
