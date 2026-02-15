#!/bin/sh

BOOKMARKS="${XDG_DATA_HOME:-$HOME/.local/share}/bookmarks"

help() {
    echo "Options:"
    echo "  -c, --copy      Copy bookmark to clipboard."
    echo "  -d, --delete    Delete a bookmark."
    echo "  -h, --help      Display this help message and exit."
    echo "  -s, --save      Save a new bookmark from clipboard or selected text."
    echo "  -t, --type      Type a selected bookmark."
    exit 0
}

case "$1" in
  -c|--copy)
    BOOKMARK="$(cat "$BOOKMARKS" | bemenu -i -l 50 | cut -d' ' -f1)"
    if [ -z "$BOOKMARK" ]; then
      notify-send "Nothing selected."
    else
      wl-copy --trim-newline $BOOKMARK &&
      notify-send "Bookmark copied to clipboard!"
    fi
    ;;
  -d|--delete)
    BOOKMARK="$(cat "${BOOKMARKS}" | bemenu -i -l 50)"
    BOOKMARK_LINE="$(grep -n "^$BOOKMARK$" "${BOOKMARKS}" | cut -d : -f 1)"
    if [ -z "$BOOKMARK" ]; then
      notify-send "Nothing selected."
    else
      sed -i "${BOOKMARK_LINE}d" "${BOOKMARKS}"
      notify-send "Bookmark deleted!"
    fi
    ;;
  -t|--type)
    BOOKMARK="$(cat "${BOOKMARKS}" | bemenu -i -l 50 | cut -d' ' -f1)"
    if [ -z "$BOOKMARK" ]; then
      notify-send "Nothing selected."
    else
      wtype "${BOOKMARK}"
      notify-send "Bookmark typed!"
    fi
    ;;
  -s|--save)
    BOOKMARK="$(wl-paste --primary)"
    if grep -q "^$BOOKMARK$" "$BOOKMARKS"; then
      notify-send "Bookmark already exists." "$BOOKMARK"
    else
      BOOKMARK_NAME="$(bemenu -i -p 'Bookmark name:')" &&
      echo "$BOOKMARK # $BOOKMARK_NAME" >> $BOOKMARKS &&
      notify-send "Bookmark added." "$BOOKMARK"
    fi
    ;;
  *|h|--help)
    echo -e "Usage: bookmarks.sh [OPTIONS]"
    help
    ;;
esac
