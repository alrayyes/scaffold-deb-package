#!/bin/sh
# A merge made with GITHUB_TOKEN starts no workflows, so release.yml never ran
# for a Dependabot bump. pull_request_target holds secrets, so the job must
# also never check out the pull request's code.
set -eu

workflow="$(dirname "$0")/../.github/workflows/dependabot-auto-merge.yml"

fail() {
	echo "$workflow: $1" >&2
	exit 1
}

grep -qx 'on: pull_request_target' "$workflow" || fail "doesn't run on pull_request_target"
# The ${{ }} is GitHub's, meant literally.
# shellcheck disable=SC2016
grep -qF 'GH_TOKEN: ${{ secrets.RELEASE_TOKEN }}' "$workflow" || fail "doesn't merge with RELEASE_TOKEN"
grep -qF "if: github.actor == 'dependabot[bot]'" "$workflow" || fail "isn't gated on Dependabot"
if grep -qF 'actions/checkout' "$workflow"; then
	fail "checks out code in a pull_request_target job"
fi
