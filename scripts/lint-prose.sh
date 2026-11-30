#!/usr/bin/env bash
# Holds the prose this repository owns to house style.
#
# One script rather than a block in the workflow and a copy in the hook, so
# the hook and CI cannot end up checking different files or disagreeing about
# what is worth failing on.
#
# Not under .github/ despite the workflow that calls it too. A git hook is the
# main caller, and filing hook infrastructure under .github/ is what suggests
# it only runs in CI.
set -uo pipefail

cd "$(dirname "$0")/.."

./scripts/check-vale-pins.sh || exit 1

# Pinned, and the same version the workflow's cache key implies. Vale ships a
# single static binary and no JDK, unlike ltex-ls-plus below — this scaffold
# has no Go toolchain to `go install` it with, so this is a plain download
# instead, the same shape as the ltex-ls-plus fetch in lint-mechanics.sh.
VALE_VERSION=3.19.0

CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/vale/$VALE_VERSION"
if [ ! -x "$CACHE/vale" ]; then
  echo "Fetching vale $VALE_VERSION"
  mkdir -p "$CACHE"
  url="https://github.com/errata-ai/vale/releases/download/v${VALE_VERSION}/vale_${VALE_VERSION}_Linux_64-bit.tar.gz"
  curl -fsSL "$url" | tar -xz -C "$CACHE" vale
fi
export PATH="$CACHE:$PATH"

# Vale ships no opinions of its own; the styles it checks against are
# downloaded rather than committed. Without them it reports nothing at all and
# exits 0, which reads exactly like a pass.
if [ ! -d styles/Google ] || [ ! -d styles/proselint ]; then
  echo "Fetching Vale's style packages"
  vale sync
fi

# The prose this repository wrote. A bare `vale .` also reads the generated
# changelog and the README of every downloaded style package, and holds all of
# them to house rules they were never written to.
#
# With arguments, those are the files: the pre-commit hook passes the staged
# list so a commit is judged on its own content. With none, the whole tree.
if [ "$#" -gt 0 ]; then
  files="$*"
else
  files=$(git ls-files '*.md' | grep -v '^CHANGELOG.md$' | grep -v '^\.claude/')
fi

echo "Checking:"
echo "$files"

# VALE_REPORT is where CI wants a copy for the job summary. Locally there is
# nowhere to put one, and the terminal already has it.
# shellcheck disable=SC2086
vale --output=line $files | tee "${VALE_REPORT:-/dev/null}"

# Errors are the tier worth failing on — a misspelt product name, or a term
# this repository has already decided how to spell. Warnings are advice, and
# style advice that blocks a commit teaches people to skip the hooks.
#
# Decided by a second run rather than by reading the output above: the line
# format prints file, position, rule and message and no severity at all, so
# grepping it for ":error:" matched nothing and this could not fail however
# wrong the prose was.
# shellcheck disable=SC2086
if ! vale --minAlertLevel=error --output=line $files >/dev/null; then
  echo "Vale reported errors"
  exit 1
fi
