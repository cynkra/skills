#!/bin/sh
# Prints a templated skill's text for its shell injection:
#   render-skill.sh <skill-dir>
# render.mjs does the work; if Node or the script cannot run, print the
# template unrendered with a note, so that the skill still loads.
dir="$1"
here=$(dirname "$0")
node "$here/render.mjs" "$dir" 2>/dev/null && exit 0
echo "> The skill renderer could not run; this is the template unrendered. Treat each block as its default text."
cat "$dir/template.md.njk" 2>/dev/null || echo "(the template is missing too)"
exit 0
