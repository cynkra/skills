#!/bin/sh
# Copies the skill renderer and the text helpers (case-audit.py, join-lines.py)
# from the workflow plugin, their canonical home, into every other plugin that
# has a templated skill, so that each plugin carries
# what its own skills need (an installed plugin cannot reach another's files).
#   tools/sync-renderer.sh          copy
#   tools/sync-renderer.sh --check  only report copies that differ; exit 1 if any
set -eu
cd "$(dirname "$0")/.."
src=plugins/workflow
files="scripts/render.mjs scripts/render-skill.sh scripts/case-audit.py scripts/join-lines.py profile.schema.yml package.json package-lock.json"
status=0
for p in plugins/*/; do
  p=${p%/}
  [ "$p" = "$src" ] && continue
  ls "$p"/skills/*/template.md.njk >/dev/null 2>&1 || continue
  for f in $files; do
    if [ "${1:-}" = "--check" ]; then
      cmp -s "$src/$f" "$p/$f" || { echo "differs: $p/$f"; status=1; }
    else
      mkdir -p "$(dirname "$p/$f")"; cp "$src/$f" "$p/$f"; echo "copied: $p/$f"
    fi
  done
done
exit $status
