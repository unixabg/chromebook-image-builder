#!/bin/bash
# Find the kernel archive for one system in the releases of a GitHub repo.
#
# usage: find_kernel.sh <owner/name> <release tag or "latest"> <family>
#
#   family  the KERNEL column of configs/systems.conf, e.g. mt81xx
#
# Prints one line of JSON: tag, name, url and digest of the archive (digest
# is empty where GitHub has none). Needs gh and jq, and GH_TOKEN for gh.
#
# An archive belongs to a family if its name has the family in it, as in
# linux-6.18.71-stb-cbm-velvet-mt81xx-20261227-r189.tar.gz.
#
#   latest  the newest release with an archive for the family. Drafts and
#           prereleases are skipped.
#   a tag   that release. If none of its archives names a family and there
#           is only one, that one is used - so a release of one kernel, like
#           hexdump0815's, works too.

set -euo pipefail

REPO=$1
RELEASE=$2
FAMILY=$3

fail() { echo "ERROR: $*" >&2; exit 1; }

[[ "$REPO" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || fail "kernel_repo must be owner/name, got '$REPO'"
[[ "$RELEASE" =~ ^[A-Za-z0-9._+-]+$ ]] || fail "kernel_release must be a release tag or latest, got '$RELEASE'"
[[ "$FAMILY" =~ ^[A-Za-z0-9_]+$ ]] || fail "'$FAMILY' is not a kernel family"

# the release's kernel archives, those for the family first in line
JQ_ARCHIVES='
  def archives: [ .assets[] | select(.name | endswith(".tar.gz")) ];
  def family: [ archives[] | select(.name | test("-" + $family + "[-.]")) ];
  def line($tag): { tag: $tag, name: .name, url: .browser_download_url, digest: (.digest // "") };
'

if [[ "$RELEASE" == "latest" ]]; then
  RELEASES=$(gh api --paginate "repos/${REPO}/releases?per_page=100" | jq -s 'add // []') \
    || fail "could not read the releases of $REPO - does it exist, and is it public?"
  FOUND=$(jq -c --arg family "$FAMILY" "$JQ_ARCHIVES"'
    [ .[] | select((.draft or .prerelease) | not) | select(family | length > 0) ]
    | sort_by(.published_at) | last // empty
    | .tag_name as $tag | family[] | line($tag)' <<< "$RELEASES")
  [[ -n "$FOUND" ]] || fail "no release of $REPO has a kernel for $FAMILY (a .tar.gz with -$FAMILY- in its name; prereleases need their tag)"
else
  TAG=$(jq -rn --arg t "$RELEASE" '$t | @uri')
  JSON=$(gh api "repos/${REPO}/releases/tags/${TAG}") \
    || fail "$REPO has no release '$RELEASE' - check the tag, and that the repository is public"
  FOUND=$(jq -c --arg family "$FAMILY" --arg tag "$RELEASE" "$JQ_ARCHIVES"'
    family[] | line($tag)' <<< "$JSON")
  if [[ -z "$FOUND" ]]; then
    # chromebook-kernel-builder names a family in every archive; a single
    # one from there without this family is for other devices
    FOUND=$(jq -c --arg family "$FAMILY" --arg tag "$RELEASE" "$JQ_ARCHIVES"'
      archives | select(length == 1) | .[0] | select(.name | contains("-velvet-") | not)
      | line($tag)' <<< "$JSON")
  fi
  if [[ -z "$FOUND" ]]; then
    echo "files in release $RELEASE of $REPO:" >&2
    jq -r '.assets[].name | "  " + .' <<< "$JSON" >&2
    fail "release $RELEASE of $REPO has no kernel for $FAMILY"
  fi
fi

if (( $(wc -l <<< "$FOUND") > 1 )); then
  jq -r '"  " + .tag + ": " + .name' <<< "$FOUND" >&2
  fail "more than one kernel for $FAMILY in this release of $REPO"
fi

[[ "$(jq -r .url <<< "$FOUND")" == "https://github.com/${REPO}/releases/download/"* ]] \
  || [[ "$(jq -r '.url | ascii_downcase' <<< "$FOUND")" == "https://github.com/${REPO,,}/releases/download/"* ]] \
  || fail "unexpected download address: $(jq -r .url <<< "$FOUND")"

echo "$FOUND"
