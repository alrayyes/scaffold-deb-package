#!/usr/bin/env sh
set -eu

# prose.yml filters itself with `paths:`, so a script it runs but doesn't list
# can break and land green, then fail the next Markdown pull request (#57).
# Both `paths:` lists have to be identical and name every script the jobs run.

cd "$(dirname "$0")/.."

node -e '
const text = require("fs").readFileSync(".github/workflows/prose.yml", "utf8");
let failed = false;
const check = (ok, message) => { console.log((ok ? "ok   " : "FAIL ") + message); failed ||= !ok; };

const lists = [...text.matchAll(/^ +paths:\n((?: +(?:- |#).*\n)+)/gm)].map((m) =>
  m[1].split("\n").map((l) => l.trim()).filter((l) => l.startsWith("- ")).map((l) => l.slice(2).replace(/"/g, "")),
);
check(lists.length === 2, "prose.yml has a paths list for push and for pull_request");
check(JSON.stringify(lists[0]) === JSON.stringify(lists[1]), "both paths lists are identical");

const jobs = text.slice(text.indexOf("\njobs:")).replace(/^ *#.*$/gm, "");
const scripts = [...new Set(jobs.match(/scripts\/[\w.-]+/g) || [])];
check(scripts.length > 0, "prose.yml runs at least one script");
for (const script of scripts) {
  check(lists.every((l) => l.includes(script)), script + " is in both paths lists");
}
process.exit(failed ? 1 : 0);
'
