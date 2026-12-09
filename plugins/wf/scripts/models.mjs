// The model tiers of ../models.yml, for the renderer, the pi extension and
// tools/check-pi.mjs. All three read the map and match a family's pattern
// through this module, so they agree.
import os from "node:os";
import path from "node:path";
import fs from "node:fs";
import { fileURLToPath } from "node:url";

export const pluginRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
export const TIERS = ["light", "standard", "strong"];

// The user's config: facts about the machine rather than the project.
export const userConfigPath = () =>
  process.env.CLAUDE_SKILLS_USER_CONFIG || path.join(os.homedir(), ".config", "claude-skills", "user.yml");

// The tier map, as { tier: { claude, <provider>: pattern } }; {} if the file
// or the yaml package is missing.
export async function loadTiers() {
  try {
    const yaml = (await import("yaml")).default;
    return yaml.parse(fs.readFileSync(path.join(pluginRoot, "models.yml"), "utf8")) || {};
  } catch {
    return {};
  }
}

// A version is numbers of one or two digits joined by dots or hyphens, as
// in 4-5 or 6.2. A date stamp such as 20251001 is not a version, so a dated
// snapshot of a model does not count as a newer version.
const VERSION = "(\\d{1,2}(?:[.-]\\d{1,2})*)";
const patternRe = (pattern) =>
  new RegExp("^" + pattern.split("*").map((s) => s.replace(/[.+?^${}()|[\]\\]/g, "\\$&")).join(VERSION) + "$");
const versionOf = (s) => s.split(/[.-]/).map(Number);
const newer = (a, b) => {
  for (let i = 0; i < Math.max(a.length, b.length); i++) {
    const d = (a[i] ?? -1) - (b[i] ?? -1);
    if (d) return d > 0;
  }
  return false;
};

// The newest of ids that the pattern matches, or "" if none does.
export function newest(pattern, ids) {
  if (!pattern) return "";
  const re = patternRe(pattern);
  let best = "", bestVersion = null;
  for (const id of ids) {
    const m = id.match(re);
    if (!m) continue;
    const v = versionOf(m.slice(1).join("."));
    if (!bestVersion || newer(v, bestVersion)) { best = id; bestVersion = v; }
  }
  return best;
}

// Each tier's model for a provider whose models are ids, as
// { tier: "<provider>/<id>" }, with "" for a tier that has no match.
export async function resolveTiers(provider, ids) {
  const tiers = await loadTiers();
  return Object.fromEntries(TIERS.map((t) => {
    const id = newest((tiers[t] || {})[provider], ids);
    return [t, id ? `${provider}/${id}` : ""];
  }));
}
