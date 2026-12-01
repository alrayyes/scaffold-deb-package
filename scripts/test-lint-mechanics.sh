#!/usr/bin/env bash
# lint-mechanics.sh checks the whole tree when run bare (CI), and only the
# Markdown it is given when the pre-push hook passes the pushed files, so a push
# that changed one document doesn't start a JVM over all of them. A fake
# ltex-cli-plus in the script's cache directory records what it was handed. The
# hook's glob is checked statically.
set -euo pipefail

# A hook run from a linked worktree exports GIT_DIR, and git obeys it over the
# directory it is told to work in, so the git commands below would hit the real
# repository.
for var in $(git rev-parse --local-env-vars); do unset "$var"; done

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

failed=0
fail() {
  echo "FAIL: $1"
  failed=1
}

# The script caches ltex under a pinned version; the fake goes where it looks.
version=$(sed -n 's/^VERSION=//p' "$root/scripts/lint-mechanics.sh")
home_dir="$tmp/cache/ltex-ls-plus/$version/ltex-ls-plus-$version"
mkdir -p "$home_dir/bin" "$home_dir/jdk-fake" "$tmp/repo/scripts" "$tmp/repo/.claude"
cp "${SCRIPT:-$root/scripts/lint-mechanics.sh}" "$tmp/repo/scripts/lint-mechanics.sh"
cat >"$home_dir/bin/ltex-cli-plus" <<FAKE
#!/usr/bin/env bash
printf '%s\n' "\$@" | grep -v '^--' >"$tmp/seen"
FAKE
chmod +x "$home_dir/bin/ltex-cli-plus"

cd "$tmp/repo"
git init -q
echo '{}' >.ltex.json
for f in README.md docs.md CHANGELOG.md .claude/x.md; do echo hi >"$f"; done
echo hi >docs.md.bak
git add -A

# run [args…]: what the fake ltex saw, space-joined and sorted.
run() {
  rm -f "$tmp/seen"
  XDG_CACHE_HOME="$tmp/cache" scripts/lint-mechanics.sh "$@" >/dev/null 2>&1
  echo "$?" >"$tmp/status"
  [ -f "$tmp/seen" ] && LC_ALL=C sort "$tmp/seen" | tr '\n' ' ' || echo none
}

[ "$(run)" = "README.md docs.md " ] || fail "bare run is not the whole tree minus exclusions: $(run)"
[ "$(run docs.md)" = "docs.md " ] || fail "a pushed file is not the only one checked: $(run docs.md)"
[ "$(run docs.md src/main.go)" = "docs.md " ] || fail "a non-Markdown file reached ltex: $(run docs.md src/main.go)"
[ "$(run CHANGELOG.md .claude/x.md)" = "none" ] || fail "excluded files were checked: $(run CHANGELOG.md .claude/x.md)"
[ "$(run README.md docs.md)" = "README.md docs.md " ] || fail "only the first of two pushed files was checked: $(run README.md docs.md)"
[ "$(run docs.md.bak)" = "none" ] || fail "a file that merely contains a Markdown name was checked"
run CHANGELOG.md >/dev/null
[ "$(cat "$tmp/status")" = 0 ] || fail "a push with no prose must exit 0"
[ "$(run README.md .ltex.json)" = "README.md docs.md " ] || fail "a push with Markdown and .ltex.json did not check the whole tree: $(run README.md .ltex.json)"
[ "$(run docs.md scripts/lint-mechanics.sh)" = "README.md docs.md " ] || fail "a push with Markdown and the script did not check the whole tree"
[ "$(run .ltex.json)" = "README.md docs.md " ] || fail "a config-only push did not check the whole tree: $(run .ltex.json)"
[ "$(run scripts/lint-mechanics.sh)" = "README.md docs.md " ] || fail "a script-only push did not check the whole tree"

cd "$root"
job=$(awk '/^    - name: mechanics$/{p=1;print;next} /^    - name:/{p=0} p' lefthook.yml)
grep -q 'glob:' <<<"$job" || fail "the mechanics hook has no glob, so every push starts a JVM"
grep -Fq '{push_files}' <<<"$job" || fail "the mechanics hook does not pass the pushed files"
grep -Fq '.ltex.json' <<<"$job" || fail "the mechanics hook ignores a change to .ltex.json"
grep -Fq 'lint-mechanics.sh' <<<"$job" || fail "the mechanics hook does not run lint-mechanics.sh"

# A hook's environment points git at the repository being pushed. These cases
# may not touch it: here a throwaway one stands in.
if [ -z "${LINT_TEST_IN_HOOK:-}" ]; then
  decoy="$tmp/decoy"
  git init -q "$decoy"
  echo kept >"$decoy/kept"
  git -C "$decoy" add kept
  git -C "$decoy" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -qm kept
  snapshot() {
    cat "$decoy/.git/config"
    git -C "$decoy" for-each-ref
    git -C "$decoy" ls-files --stage
  }
  before=$(snapshot)
  LINT_TEST_IN_HOOK=1 GIT_DIR="$decoy/.git" "$root/scripts/test-lint-mechanics.sh" >/dev/null 2>&1 || fail "the cases fail under a hook's GIT_DIR"
  [ "$(snapshot)" = "$before" ] || fail "the cases changed the repository a hook's GIT_DIR names"
fi

exit "$failed"
