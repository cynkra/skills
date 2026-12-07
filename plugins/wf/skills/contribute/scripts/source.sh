#!/bin/bash
# Finds the repo that this skill's plugin was installed from, and local
# clones of it:
#   source.sh <skill-dir>
# Prints `repo: <owner/name or url>` (or `repo: unknown`), then one
# `clone: <path> (<branch>, clean|dirty)` line per clone found under $HOME.
# Claude Code's own copies under ~/.claude are installs, never clones to edit.
dir=$(cd "$1" 2>/dev/null && pwd -P) || { echo "repo: unknown"; exit 0; }
# Resolve symlinks in HOME too, as pwd -P did for the skill, so the paths compare.
home=$(cd "$HOME" && pwd -P)
plugins="$home/.claude/plugins"

norm() {
  # Reduces a GitHub URL, SSH or HTTPS, to owner/name; any other URL stays as is.
  printf '%s\n' "$1" | sed -E 's#^(git@github\.com:|ssh://git@github\.com/|https?://github\.com/)##; s#\.git$##; s#/$##'
}

repo=""
src=""
top=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)
case "$dir" in
  "$home/.claude/"*) top="" ;;
esac
if [ -n "$top" ] && [ -f "$top/.claude-plugin/marketplace.json" ]; then
  # Linked into .claude/skills from a clone: that clone is the source.
  url=$(git -C "$top" remote get-url upstream 2>/dev/null || git -C "$top" remote get-url origin 2>/dev/null)
  [ -n "$url" ] && repo=$(norm "$url")
else
  # A marketplace install: ~/.claude/plugins/cache/<marketplace>/<plugin>/...
  mkt=$(printf '%s\n' "$dir" | sed -nE "s#^$plugins/cache/([^/]+)/.*#\1#p")
  if [ -n "$mkt" ] && [ -f "$plugins/known_marketplaces.json" ]; then
    repo=$(node -e '
      const m = require(process.argv[1])[process.argv[2]] || {};
      const s = m.source || {};
      process.stdout.write(s.repo || s.url || "");
    ' "$plugins/known_marketplaces.json" "$mkt" 2>/dev/null)
    # A marketplace added from a folder records the folder, which is a clone.
    src=$(node -e '
      const m = require(process.argv[1])[process.argv[2]] || {};
      process.stdout.write((m.source || {}).path || "");
    ' "$plugins/known_marketplaces.json" "$mkt" 2>/dev/null)
    if [ -z "$repo" ] && [ -n "$src" ]; then
      repo=$(git -C "$src" remote get-url upstream 2>/dev/null || git -C "$src" remote get-url origin 2>/dev/null)
    fi
    if [ -z "$repo" ] && [ -d "$plugins/marketplaces/$mkt" ]; then
      repo=$(git -C "$plugins/marketplaces/$mkt" remote get-url origin 2>/dev/null)
    fi
    [ -n "$repo" ] && repo=$(norm "$repo")
  fi
fi
echo "repo: ${repo:-unknown}"
[ -n "$repo" ] || exit 0

{ [ -n "$src" ] && echo "$src/.claude-plugin/marketplace.json"
find "$HOME" -maxdepth 6 \
  \( -name Library -o -name node_modules -o -name .Trash -o -name .cache \
     -o -name .git -o -path "$HOME/.claude" \) -prune \
  -o -path '*/.claude-plugin/marketplace.json' -print 2>/dev/null; } | sort -u |
while read -r f; do
  c=$(dirname "$(dirname "$f")")
  [ "$(git -C "$c" rev-parse --show-toplevel 2>/dev/null)" = "$c" ] || continue
  for r in $(git -C "$c" remote 2>/dev/null); do
    if [ "$(norm "$(git -C "$c" remote get-url "$r")")" = "$repo" ]; then
      b=$(git -C "$c" branch --show-current)
      [ -n "$(git -C "$c" status --porcelain)" ] && s=dirty || s=clean
      echo "clone: $c (${b:-detached}, $s)"
      break
    fi
  done
done
exit 0
