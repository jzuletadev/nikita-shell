#!/usr/bin/env bash
# ~/nikita-shell/scripts/ocr.sh
#
# Copy the text in a region of the screen (Spanish and English, tesseract): drag over
# it, and what is read goes to the clipboard with a notification. Escape does nothing.
# SUPER+SHIFT+T and the launcher ("Copy text from the screen") run it.

set -uo pipefail

fail() {
    notify-send -a Desktop -i dialog-warning-symbolic "Copying the text didn't work" "$1"
    exit 1
}

command -v tesseract >/dev/null ||
    fail "tesseract isn't installed: sudo pacman -S tesseract tesseract-data-eng tesseract-data-spa"

geo=$(slurp) || exit 0

# The picture is only for reading: in the session's own folder, gone afterwards.
dir=$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/nikita-ocr.XXXXXX") || fail "No place for a temporary file."
trap 'rm -rf "$dir"' EXIT

# Twice the size: screen text is too small for tesseract as it is.
grim -s 2 -g "$geo" "$dir/region.png" 2>"$dir/error" || fail "$(tail -n1 "$dir/error")"
tesseract "$dir/region.png" "$dir/text" -l spa+eng 2>"$dir/error" || fail "$(tail -n1 "$dir/error")"
# $() drops the trailing blank lines; the page break tesseract ends with goes first.
text=$(tr -d '\f' < "$dir/text.txt")
if [ -z "${text//[[:space:]]/}" ]; then
    notify-send -a Desktop -i edit-find-symbolic "No text found" "Try a larger or clearer region."
    exit 0
fi

printf '%s' "$text" | wl-copy || fail "The clipboard didn't take it."
# Notifications read markup: what was on screen must show as it is.
shown=${text:0:200}
shown=${shown//&/\&amp;}
shown=${shown//</\&lt;}
shown=${shown//>/\&gt;}
notify-send -a Desktop -i edit-paste-symbolic -- "Text copied" "$shown"
