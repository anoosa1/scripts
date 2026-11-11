#!/bin/sh

# Pick a Bitwarden login with bemenu, then copy its password, TOTP or username.
#
# The master password is read from the first line of the pass entry
# $BWMENU_PASS (default "bitwarden"), falling back to a bemenu prompt.
# The session key is cached in $XDG_RUNTIME_DIR so the vault stays unlocked
# until it is locked again.
#
# Env:
#   BWMENU_PASS    pass entry holding the master password (default "bitwarden")
#   BWMENU_CLEAR   seconds before the clipboard is cleared (default 15, 0 = never)

PASS_ENTRY="${BWMENU_PASS:-bitwarden}"
CLEAR_AFTER="${BWMENU_CLEAR:-15}"
SESSION_FILE="${XDG_RUNTIME_DIR:-/tmp}/bwmenu-session"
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

unlock() {
    if [ -z "${BW_SESSION:-}" ] && [ -r "$SESSION_FILE" ]; then
        BW_SESSION="$(cat "$SESSION_FILE")"
    fi
    export BW_SESSION

    case "$(bw status 2>/dev/null | jq -r .status)" in
        unlocked) return 0 ;;
        unauthenticated) die "Not logged in. Run 'bw login' in a terminal first." ;;
    esac

    PW="$(pass show "$PASS_ENTRY" 2>/dev/null | head -n 1)"
    if [ -n "$PW" ]; then
        FROM_PASS=1
    else
        FROM_PASS=0
        PW="$(bemenu -i -p 'Master password:' -x indicator </dev/null)"
        [ -n "$PW" ] || exit 0
    fi

    BW_SESSION="$(BW_PASSWORD="$PW" bw unlock --raw --passwordenv BW_PASSWORD 2>/dev/null)"
    PW=""
    if [ -z "$BW_SESSION" ]; then
        [ "$FROM_PASS" = 1 ] && die "Unlock failed: wrong password in pass entry '$PASS_ENTRY'."
        die "Unlock failed (wrong password?)"
    fi
    export BW_SESSION

    (umask 077; printf '%s' "$BW_SESSION" > "$SESSION_FILE")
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

unlock
if [ "$SYNC" = 1 ]; then
    bw sync >/dev/null 2>&1 || notify-send "bwmenu" "Sync failed, using cached vault."
fi

# One line per login: label<TAB>has_totp<TAB>id. Duplicate labels get "(#n)".
ITEMS="$(bw list items 2>/dev/null | jq -r --arg sep "$SEP" '
    map(select(.type == 1) | {
        id,
        totp: (if (.login.totp // "") != "" then 1 else 0 end),
        label: (.name + (if (.login.username // "") != "" then $sep + .login.username else "" end))
    })
    | group_by(.label)
    | map(if length > 1
          then to_entries | map(.value + {label: "\(.value.label)  (#\(.key + 1))"})
          else . end)
    | flatten
    | sort_by(.label | ascii_downcase)
    | .[] | [.label, .totp, .id] | @tsv')"

[ -n "$ITEMS" ] || die "No login items found (or listing the vault failed)."

CHOICE="$(printf '%s\n' "$ITEMS" | cut -f 1 | bemenu -i -l 15 -p 'Bitwarden:')"
[ -n "$CHOICE" ] || exit 0

LINE="$(printf '%s\n' "$ITEMS" | C="$CHOICE" awk -F '\t' '$1 == ENVIRON["C"] { print; exit }')"
[ -n "$LINE" ] || die "No such item: $CHOICE"
HAS_TOTP="$(printf '%s' "$LINE" | cut -f 2)"
ID="$(printf '%s' "$LINE" | cut -f 3)"
NAME="${CHOICE%%"$SEP"*}"

if [ "$HAS_TOTP" = 1 ]; then
    FIELDS="Password
TOTP
Username"
else
    FIELDS="Password
Username"
fi

FIELD="$(printf '%s\n' "$FIELDS" | bemenu -i -l 3 -p "$NAME:")"
case "$FIELD" in
    Password) VALUE="$(bw get password "$ID" 2>/dev/null)" ;;
    TOTP)     VALUE="$(bw get totp "$ID" 2>/dev/null)" ;;
    Username) VALUE="$(bw get username "$ID" 2>/dev/null)" ;;
    *) exit 0 ;;
esac
[ -n "$VALUE" ] || die "No $FIELD for $NAME."

printf '%s' "$VALUE" | wl-copy
if [ "$FIELD" = Username ]; then
    notify-send "bwmenu" "Username copied to clipboard!"
else
    clear_later "$VALUE"
    notify-send "bwmenu" "$FIELD copied, clearing in ${CLEAR_AFTER}s."
fi
