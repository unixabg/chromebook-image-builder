#!/bin/bash
# Download a kernel archive, check it, and make the imagebuilder use it
# instead of the kernel it would download itself.
#
# usage: use_kernel.sh <imagebuilder dir> <system> <arch> <url> [sha256:digest]
#
# Prints the kernel's version on the last line. Changes only the cloned
# systems/<system>/get-files.sh: the line that downloads the kernel copies
# the checked archive instead. Run it before scripts/get-files.sh.

set -euo pipefail

IB=$1
SYSTEM=$2
ARCH=$3
URL=$4
DIGEST=${5:-}

fail() { echo "ERROR: $*" >&2; exit 1; }

GET_FILES="$IB/systems/$SYSTEM/get-files.sh"
[[ -f "$GET_FILES" ]] || fail "$GET_FILES not found"

# the one line that downloads the kernel, e.g.
#   wget -v https://... -O ${DOWNLOAD_DIR}/kernel-chromebook_kukui-${2}.tar.gz
WGET="^[[:space:]]*wget .*https?://.* -O (\\$\\{DOWNLOAD_DIR\\}/kernel-${SYSTEM}-[^ ]+\\.tar\\.gz)[[:space:]]*\$"
COUNT=$(grep -cE "$WGET" "$GET_FILES" || true)
[[ "$COUNT" == 1 ]] || fail "expected one line that downloads the kernel in systems/$SYSTEM/get-files.sh, found $COUNT"

DIR=$(mktemp -d)
ARCHIVE="$DIR/kernel.tar.gz"
echo "downloading $URL" >&2
curl -fsSL --retry 3 -o "$ARCHIVE" "$URL" || fail "could not download $URL"
if [[ "$DIGEST" == sha256:* ]]; then
  echo "${DIGEST#sha256:}  $ARCHIVE" | sha256sum -c --quiet - >&2 || fail "the download does not match GitHub's checksum"
  echo "checksum OK" >&2
fi

LIST="$DIR/list"
tar tzf "$ARCHIVE" > "$LIST" 2>/dev/null || fail "the archive is damaged or not a .tar.gz"

# Only boot/ and lib/modules/ files. A bare lib/ would replace the image's
# lib link with a directory when it is unpacked, and nothing would run.
OTHER=$(grep -vE '^(boot/|lib/modules/)' "$LIST" | head -5 || true)
[[ -z "$OTHER" ]] || fail "the archive may only have boot/ and lib/modules/ in it, found: $(echo $OTHER)"
! grep -qE '(^|/)\.\.(/|$)' "$LIST" || fail "the archive has .. in a path"

# the image as the system's boot files expect it
case "$ARCH" in
  aarch64) IMAGE=Image ;;
  armv7l)  IMAGE=zImage ;;
  *) fail "no own kernels for $ARCH" ;;
esac
# the imagebuilder takes the version from every *Image-* file in boot/
KVER=$(sed -nE 's,^boot/[^/]*Image-([^/]+)$,\1,p' "$LIST" | sort -u)
[[ -n "$KVER" ]] || fail "the archive has no kernel (boot/$IMAGE-<version>)"
[[ "$(wc -l <<< "$KVER")" == 1 ]] || fail "the archive has more than one kernel: $(echo $KVER)"
[[ "$KVER" =~ ^[A-Za-z0-9._+-]+$ ]] || fail "unexpected kernel version '$KVER'"
grep -qxF "boot/$IMAGE-$KVER" "$LIST" || fail "the archive has no boot/$IMAGE-$KVER, which $ARCH systems need"

has() { awk -v p="$1" -v s="$2" 'index($0, p) == 1 && substr($0, length($0) - length(s) + 1) == s { f = 1 } END { exit !f }' "$LIST"; }
has "lib/modules/$KVER/" "" || fail "the archive has no modules for $KVER"
has "boot/dtb-$KVER/" ".dtb" || fail "the archive has no device trees (boot/dtb-$KVER/*.dtb)"
if grep -qE '^[^#]*boot/vmlinux\.kpart-' "$GET_FILES"; then
  grep -qxF "boot/vmlinux.kpart-$KVER" "$LIST" || fail "the archive has no boot/vmlinux.kpart-$KVER, which $SYSTEM needs"
fi

sed -i -E "s#$WGET#cp -v $ARCHIVE \\1#" "$GET_FILES"
grep -qF "cp -v $ARCHIVE " "$GET_FILES" || fail "could not change systems/$SYSTEM/get-files.sh"
echo "systems/$SYSTEM/get-files.sh now uses it:" >&2
grep -F "cp -v $ARCHIVE " "$GET_FILES" >&2

echo "$KVER"
