#!/bin/sh
# A merge made with GITHUB_TOKEN starts no workflows, so release.yml never ran
# for a Dependabot bump. The job holds RELEASE_TOKEN, so it must only ever act
# on a pull request Dependabot opened from a branch in this repository.
set -eu

workflow="$(dirname "$0")/../.github/workflows/dependabot-auto-merge.yml"

fail() {
	echo "$workflow: $1" >&2
	exit 1
}

has() {
	grep -qxF -- "$1" "$workflow" || fail "$2"
}

has 'on: pull_request_target' "doesn't read the Actions secret via pull_request_target"
has 'permissions: {}' "gives GITHUB_TOKEN permissions"
has "    if: github.event.pull_request.user.login == 'dependabot[bot]' && github.event.pull_request.head.repo.full_name == github.repository" \
	"isn't gated on a Dependabot pull request from this repository"
# The ${{ }} is GitHub's, meant literally.
# shellcheck disable=SC2016
has '          GH_TOKEN: ${{ secrets.RELEASE_TOKEN }}' "doesn't merge with RELEASE_TOKEN"
if grep -v '^ *#' "$workflow" | grep -qE 'actions/checkout|github\.actor'; then
	fail "checks out code, or gates on the actor"
fi
