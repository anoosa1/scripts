#!/bin/sh

# Pick a Bitwarden login with bemenu, then copy its password, TOTP or username.
#
# Uses rbw, whose agent keeps the vault unlocked in memory, so the menu opens
# instantly. Point rbw's pinentry at bwmenu-pinentry.sh to have the master
# password read from pass.
#
# Env:
#   BWMENU_CLEAR   seconds before the clipboard is cleared (default 15, 0 = never)

CLEAR_AFTER="${BWMENU_CLEAR:-15}"
SEP="  —  "

help() {
    echo "Usage: bwmenu.sh [OPTIONS]"
    echo "Options:"
    echo "  -s, --sync      Sync the vault before listing items."
    echo "  -h, --help      Display this help message and exit."
    exit 0
}

die() {
    notify-send "bwmenu" "$1"
    exit 1
}

# Clear the clipboard later, but only if it still holds the secret.
clear_later() {
    [ "$CLEAR_AFTER" -gt 0 ] 2>/dev/null || return 0
    (
        sleep "$CLEAR_AFTER"
        [ "$(wl-paste -n 2>/dev/null)" = "$1" ] && wl-copy --clear
    ) >/dev/null 2>&1 &
}

case "${1:-}" in
    -h|--help) help ;;
    -s|--sync) SYNC=1 ;;
    "") SYNC=0 ;;
    *) echo "Unknown option: $1"; help ;;
esac

if ! rbw unlocked >/dev/null 2>&1; then
    ERR="$(rbw unlock 2>&1)" || die "Unlock failed: $ERR"
fi
if [ "$SYNC" = 1 ]; then
    rbw sync >/dev/null 2>&1 || notify-send "bwmenu" "Sync failed, using cached vault."
fi

# One line per login: label<TAB>id. Duplicate labels get "(#n)".
ITEMS="$(rbw list --raw 2>/dev/null | jq -r --arg sep "$SEP" '
    map(select(.type == "Login") | {
        id,
        label: ((.name // "") + (if (.user // "") != "" then $sep + .user else "" end))
    })
    | group_by(.label)
    | map(if length > 1
          then to_entries | map(.value + {label: "\(.value.label)  (#\(.key + 1))"})
          else . end)
    | flatten
    | sort_by(.label | ascii_downcase)
    | .[] | [.label, .id] | @tsv')"

[ -n "$ITEMS" ] || die "No login items found (or listing the vault failed)."

CHOICE="$(printf '%s\n' "$ITEMS" | cut -f 1 | bemenu -i -l 15 -p 'Bitwarden:')"
[ -n "$CHOICE" ] || exit 0

ID="$(printf '%s\n' "$ITEMS" | C="$CHOICE" awk -F '\t' '$1 == ENVIRON["C"] { print $2; exit }')"
[ -n "$ID" ] || die "No such item: $CHOICE"
NAME="${CHOICE%%"$SEP"*}"

ENTRY="$(rbw get --raw "$ID" 2>/dev/null)" || die "Failed to read $NAME."

if [ -n "$(printf '%s' "$ENTRY" | jq -r '.data.totp // empty')" ]; then
    FIELDS="Password
TOTP
Username"
else
    FIELDS="Password
Username"
fi

FIELD="$(printf '%s\n' "$FIELDS" | bemenu -i -l 3 -p "$NAME:")"
case "$FIELD" in
    Password) VALUE="$(printf '%s' "$ENTRY" | jq -r '.data.password // empty')" ;;
    TOTP)     VALUE="$(rbw code "$ID" 2>/dev/null)" ;;
    Username) VALUE="$(printf '%s' "$ENTRY" | jq -r '.data.username // empty')" ;;
    *) exit 0 ;;
esac
ENTRY=""
[ -n "$VALUE" ] || die "No $FIELD for $NAME."

printf '%s' "$VALUE" | wl-copy
if [ "$FIELD" = Username ]; then
    notify-send "bwmenu" "Username copied to clipboard!"
else
    clear_later "$VALUE"
    notify-send "bwmenu" "$FIELD copied, clearing in ${CLEAR_AFTER}s."
fi
