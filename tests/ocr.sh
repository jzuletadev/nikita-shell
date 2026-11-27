#!/usr/bin/env bash
# ~/nikita-shell/tests/ocr.sh
#
# ocr.sh with a fake region, picture, reader, clipboard and notifications.

set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
fail=0
check() { # name, expected, got
    [ "$2" = "$3" ] || { echo "$1: expected $2, got $3"; fail=1; }
}
fake() { # name, body
    printf '#!/bin/sh\n%s\n' "$2" > "$tmp/$1"
    chmod +x "$tmp/$1"
}
fake slurp '[ -z "$NO_REGION" ] && echo "0,0 10x10"'
fake grim 'exit 0'
fake tesseract 'printf "$READS" > "$2.txt"'
fake wl-copy 'cat > "$OUT/clip"'
fake notify-send 'for a; do echo "$a"; done >> "$OUT/said"'
export PATH="$tmp:$PATH" OUT="$tmp" XDG_RUNTIME_DIR="$tmp"

READS='Hola <b> & adios\n\n\f' scripts/ocr.sh; check read 0 $?
check clipboard 'Hola <b> & adios' "$(cat "$tmp/clip")"
check "escaped for the notification" 'Hola &lt;b&gt; &amp; adios' "$(tail -n1 "$tmp/said")"

rm -f "$tmp/clip" "$tmp/said"
READS=' \n\f' scripts/ocr.sh; check blank 0 $?
check "clipboard untouched" no "$([ -e "$tmp/clip" ] && echo yes || echo no)"
check "says so" yes "$(grep -qx 'No text found' "$tmp/said" && echo yes || echo no)"

rm -f "$tmp/said"
NO_REGION=1 READS=x scripts/ocr.sh; check escape 0 $?
check "quiet on escape" no "$([ -e "$tmp/said" ] && echo yes || echo no)"
check "nothing left behind" "" "$(find "$tmp" -maxdepth 1 -name 'nikita-ocr.*')"

exit $fail
