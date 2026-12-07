#!/bin/sh
# Runs `claude plugin validate` on the marketplace and on each plugin, and
# fails on an error, on a warning other than the missing version (the plugins
# carry none on purpose, see CLAUDE.md), or on a blocking directory finding.
# The directory's advice, such as a missing icon, only concerns a listing in
# Claude's plugin directory and is printed without failing.
# Usage: tools/validate.sh
cd "$(dirname "$0")/.." || exit 1
status=0
for t in . plugins/*; do
  claude plugin validate --json "$t" 2>/dev/null | node -e '
    let s = ""; process.stdin.on("data", (d) => (s += d)).on("end", () => {
      const t = process.argv[1];
      let r;
      try { r = JSON.parse(s); } catch { console.log(`FAIL ${t}: no report`); process.exit(1); }
      const m = r.manifest || {};
      const bad = [
        ...(m.errors || []).map((e) => `error: ${e.path}: ${e.message}`),
        ...(m.warnings || []).filter((w) => !/(^|→ )version$/.test(w.path)).map((w) => `warning: ${w.path}: ${w.message}`),
        ...((r.directory || {}).findings || []).filter((f) => f.blocking).map((f) => `blocking: ${f.code}: ${f.message}`),
      ];
      const advice = ((r.directory || {}).findings || []).filter((f) => !f.blocking);
      for (const f of advice) console.log(`note ${t}: ${f.code}`);
      if (!r.success || bad.length) {
        console.log(`FAIL ${t}`); for (const b of bad) console.log(`  ${b}`); process.exit(1);
      }
      console.log(`ok   ${t}`);
    });
  ' "$t" || status=1
done
exit $status
