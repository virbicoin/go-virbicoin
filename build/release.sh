#!/usr/bin/env bash
#
# release.sh — Semi-automated helper for the VirBiCoin release cycle.
#
# Branch model (go-ethereum style):
#   - main          : Mainline development. Always vX.Y.Z + "unstable".
#   - dev           : Feature integration and verification.
#   - release/X.Y   : Maintenance line. Stable commits and release tags live here.
#
# Release cycle:
#   1. Development : main is vX.Y.Z + "unstable"
#   2. Release     : merge main into release/X.Y, flip to "stable", tag, publish
#   3. Post-release: bump main's patch number for the next development cycle
#                    (main stays "unstable")
#
# Usage:
#   build/release.sh            Release main's unstable version as a stable build
#                               on release/X.Y, then advance main to the next
#                               unstable patch.
#   build/release.sh --dry-run  Print the steps without making any changes,
#                               pushes, or releases.
#
# Requirements:
#   - Clean working tree (no uncommitted changes)
#   - Run from the main branch, and main must be exactly origin/main
#   - The release tag must not exist yet, locally or on origin: a release never
#     moves a tag
#   - A GPG key that git can sign with: the commits are signed (-S) and the
#     tag is a signed, annotated tag (-s)
#   - GITHUB_TOKEN must be set (~/.gvbc_token.env is sourced automatically)
#   - goreleaser must be installed
#
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

VERSION_FILE="params/version.go"
REPO="virbicoin/go-virbicoin"
DRY_RUN=0
case "$#:${1:-}" in
  0:) ;;
  1:--dry-run) DRY_RUN=1 ;;
  *) printf 'Usage: %s [--dry-run]\n' "$0" >&2; exit 1 ;;
esac

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mWarning:\033[0m %s\n' "$*" >&2; }
err()  { printf '\033[1;31mError:\033[0m %s\n' "$*" >&2; exit 1; }
run()  { if [[ $DRY_RUN -eq 1 ]]; then printf '   (dry-run) %s\n' "$*"; else eval "$*"; fi; }
# A condition a real run must meet. A dry run only warns, so it still shows the steps.
must() { if [[ $DRY_RUN -eq 1 ]]; then warn "$1 A real run stops here."; else err "$1"; fi; }

# GitHub API call. The token reaches curl on stdin, not in its arguments, where
# other users of the host could read it; -f makes an HTTP error fail the call.
github_api() {
  printf 'header = "Authorization: token %s"\n' "$GITHUB_TOKEN" |
    curl -fsS --config - -X "$1" "https://api.github.com/repos/${REPO}/$2"
}

# --- Load token ---
if [[ -z "${GITHUB_TOKEN:-}" && -f "$HOME/.gvbc_token.env" ]]; then
  # shellcheck disable=SC1091
  source "$HOME/.gvbc_token.env"
fi

# --- Preflight checks ---
command -v goreleaser >/dev/null || err "goreleaser is not installed"
[[ -n "${GITHUB_TOKEN:-}" ]] || err "GITHUB_TOKEN is not set (check ~/.gvbc_token.env)"

branch="$(git rev-parse --abbrev-ref HEAD)"
[[ "$branch" == "main" ]] || err "Run from the main branch (current: $branch)"

if [[ -n "$(git status --porcelain)" ]]; then
  err "Working tree has uncommitted changes. Commit or stash them first."
fi

# --- Read the current version ---
get_field() { grep -E "^\s*$1\s*=" "$VERSION_FILE" | head -1 | sed -E 's/.*=\s*//; s/\s*\/\/.*//; s/"//g; s/\s*$//'; }
MAJOR="$(get_field VersionMajor)"
MINOR="$(get_field VersionMinor)"
PATCH="$(get_field VersionPatch)"
META="$(get_field VersionMeta)"
# The numbers end up in commands below, so they must be plain numbers.
for n in "$MAJOR" "$MINOR" "$PATCH"; do
  [[ "$n" =~ ^[0-9]+$ ]] || err "Could not read a plain version number from ${VERSION_FILE} (got: ${MAJOR}.${MINOR}.${PATCH})"
done

CUR_TAG="v${MAJOR}.${MINOR}.${PATCH}"
RELEASE_BRANCH="release/${MAJOR}.${MINOR}"
log "Current version: ${CUR_TAG} (${META})"
log "Release branch:  ${RELEASE_BRANCH}"

[[ "$META" == "unstable" ]] || err "VersionMeta is not 'unstable' (current: ${META}). It may already be released."

NEXT_PATCH=$((PATCH + 1))
NEXT_TAG="v${MAJOR}.${MINOR}.${NEXT_PATCH}"

# --- The release starts from what is on GitHub, and never moves a tag ---
# ls-remote only reads origin, so a dry run checks this too.
remote_main="$(git ls-remote origin refs/heads/main)" || err "Could not read origin (git ls-remote)"
remote_main="${remote_main%%[[:space:]]*}"
if [[ "$(git rev-parse main)" != "$remote_main" ]]; then
  must "main ($(git rev-parse --short main)) is not origin/main (${remote_main:0:9}). Pull, or review and push main first."
fi
if git rev-parse -q --verify "refs/tags/${CUR_TAG}" >/dev/null; then
  must "Tag ${CUR_TAG} already exists locally. If it was never pushed, delete it by hand (git tag -d ${CUR_TAG})."
fi
remote_tag="$(git ls-remote origin "refs/tags/${CUR_TAG}")" || err "Could not read origin (git ls-remote)"
[[ -z "$remote_tag" ]] || must "Tag ${CUR_TAG} is already on origin. A release never moves a published tag."

# Cleanup: always return to main on exit
cleanup() { git checkout main >/dev/null 2>&1 || true; }
trap cleanup EXIT

# release/X.Y carries the stable flip and main carries the next patch bump. Both
# edit the same const block of version.go, so the merge conflicts on that file
# (v1.9.40 stopped here). Take main's copy, which step 2 then pins to stable;
# any other conflict needs a person.
merge_main() {
  git merge --no-edit -S main && return 0
  # A merge can stop without a conflict (a signing failure, for example), and
  # then there may be no merge to abort.
  git rev-parse -q --verify MERGE_HEAD >/dev/null || err "Merging main into ${RELEASE_BRANCH} failed (see the message above)."
  local conflicts
  conflicts="$(git diff --name-only --diff-filter=U)"
  if [[ "$conflicts" != "$VERSION_FILE" ]]; then
    git merge --abort
    [[ -n "$conflicts" ]] || err "Merging main into ${RELEASE_BRANCH} failed (see the message above)."
    err "Merging main into ${RELEASE_BRANCH} conflicts outside ${VERSION_FILE}: $(echo $conflicts). Merge by hand, push ${RELEASE_BRANCH}, then rerun."
  fi
  log "  ${VERSION_FILE} conflicts as expected; taking main's copy"
  git checkout --theirs "$VERSION_FILE"
  git add "$VERSION_FILE"
  git commit --no-edit -S || { git merge --abort; err "Could not commit the merge of main into ${RELEASE_BRANCH} (see the message above)."; }
}

# --- 0) Fetch latest ---
log "[0/6] Fetch the latest from the remote"
run "git fetch origin --prune"
if [[ $DRY_RUN -eq 0 && "$(git rev-parse origin/main)" != "$(git rev-parse main)" ]]; then
  err "main is not origin/main after the fetch. Pull, or review and push main first."
fi

# --- 1) Prepare release/X.Y and merge main ---
log "[1/6] Merge main into ${RELEASE_BRANCH}"
if git show-ref --verify --quiet "refs/remotes/origin/${RELEASE_BRANCH}"; then
  run "git checkout -B \"$RELEASE_BRANCH\" \"origin/${RELEASE_BRANCH}\""
  run "merge_main"
else
  log "  ${RELEASE_BRANCH} does not exist; creating it from main"
  run "git checkout -B \"$RELEASE_BRANCH\" main"
fi

# --- 2) Flip to stable and commit on release/X.Y ---
log "[2/6] Set ${CUR_TAG} to stable and commit (${RELEASE_BRANCH})"
# The merge can leave version.go at the previous release (the stable-flip
# commit on release/X.Y reverts main's patch bump), so pin both fields
# explicitly instead of only rewriting "unstable".
run "sed -i -E 's/(VersionPatch\s*=\s*)[0-9]+/\\1${PATCH}/' \"$VERSION_FILE\""
run "sed -i -E 's/(VersionMeta\s*=\s*)\"unstable\"/\\1\"stable\"/' \"$VERSION_FILE\""
run "gofmt -w \"$VERSION_FILE\""
run "git add \"$VERSION_FILE\""
if [[ $DRY_RUN -eq 1 ]] || ! git diff --cached --quiet; then
  run "git commit -S -m \"Release ${CUR_TAG}: set VersionMeta to stable\""
else
  log "  version.go already at ${CUR_TAG} stable after the merge; skipping commit"
fi

# --- 3) Delete any existing draft for this tag ---
# Before the tag is pushed, so the new draft from step 5 is the only one.
log "[3/6] Check for and delete an existing draft for ${CUR_TAG}"
if [[ $DRY_RUN -eq 0 ]]; then
  releases="$(github_api GET 'releases?per_page=100')" || err "Could not list the releases on GitHub (see the curl error above)"
  RID="$(CUR_TAG="$CUR_TAG" python3 -c 'import json, os, sys
for r in json.load(sys.stdin):
    if r.get("tag_name") == os.environ["CUR_TAG"] and r.get("draft"):
        print(r["id"]); break' <<<"$releases")" || err "Could not read the release list from GitHub"
  if [[ -n "$RID" ]]; then
    [[ "$RID" =~ ^[0-9]+$ ]] || err "Unexpected release id from GitHub: $RID"
    github_api DELETE "releases/${RID}" >/dev/null || err "Could not delete the draft ${RID} (see the curl error above)"
    echo "   Deleted the existing draft (${RID})"
  else
    echo "   No existing draft"
  fi
else
  echo "   (dry-run) Skipping draft check/delete"
fi

# --- 4) Tag and push ---
# A signed, annotated tag; the branch and the tag go up together or not at all,
# and nothing is forced.
log "[4/6] Create the signed tag ${CUR_TAG} and push it with ${RELEASE_BRANCH}"
run "git tag -s \"$CUR_TAG\" -m \"Release ${CUR_TAG}\""
run "git push --atomic origin \"$RELEASE_BRANCH\" \"refs/tags/${CUR_TAG}\""

# --- 5) Build the draft release with GoReleaser (on release/X.Y) ---
log "[5/6] Build the ${CUR_TAG} draft with GoReleaser (auto changelog)"
run "goreleaser release --skip=validate --clean"

# --- 6) Advance main to the next development cycle (unstable) ---
log "[6/6] Bump main to ${NEXT_TAG} unstable for the next development cycle"
run "git checkout main"
run "sed -i -E 's/(VersionPatch\s*=\s*)[0-9]+/\\1${NEXT_PATCH}/' \"$VERSION_FILE\""
# main is already unstable, so only the patch number changes
run "gofmt -w \"$VERSION_FILE\""
run "git add \"$VERSION_FILE\""
run "git commit -S -m \"Begin next development cycle: ${NEXT_TAG} unstable\""
run "git push origin main"

log "Done: released ${CUR_TAG} (draft) from ${RELEASE_BRANCH} and bumped main to ${NEXT_TAG} unstable"
echo "   Review the draft on the GitHub releases page and publish it when ready."
