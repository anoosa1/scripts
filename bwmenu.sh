#!/bin/sh

# Pick a Bitwarden login with bemenu, then copy its password, TOTP or username,
# or autofill it: type username, Tab, password and copy the TOTP (if any).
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
    echo "  -a, --autofill  Autofill the selected login without asking."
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

# Copy a secret and clear it later.
copy_secret() {
    printf '%s' "$1" | wl-copy
    clear_later "$1"
}

# Type username, Tab, password into the focused window and copy the TOTP.
autofill() {
    USERNAME="$(printf '%s' "$ENTRY" | jq -r '.data.username // empty')"
    PASSWORD="$(printf '%s' "$ENTRY" | jq -r '.data.password // empty')"
    [ -n "$PASSWORD" ] || die "No password for $NAME."

    # Let focus return to the previous window after bemenu closes.
    sleep 0.2
    if [ -n "$USERNAME" ]; then
        printf '%s' "$USERNAME" | wtype -
        wtype -k Tab
    fi
    printf '%s' "$PASSWORD" | wtype -
    PASSWORD=""

    if [ "$HAS_TOTP" = 1 ]; then
        TOTP="$(rbw code "$ID" 2>/dev/null)"
        [ -n "$TOTP" ] || die "Login typed, but getting the TOTP failed."
        copy_secret "$TOTP"
        notify-send "bwmenu" "Login typed, TOTP copied, clearing in ${CLEAR_AFTER}s."
    else
        notify-send "bwmenu" "Login typed!"
    fi
}

SYNC=0
AUTOFILL=0
for ARG in "$@"; do
    case "$ARG" in
        -a|--autofill) AUTOFILL=1 ;;
        -s|--sync) SYNC=1 ;;
        -h|--help) help ;;
        *) echo "Unknown option: $ARG"; help ;;
    esac
done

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
    HAS_TOTP=1
    FIELDS="Autofill
Password
TOTP
Username"
else
    HAS_TOTP=0
    FIELDS="Autofill
Password
Username"
fi

if [ "$AUTOFILL" = 1 ]; then
    FIELD="Autofill"
else
    FIELD="$(printf '%s\n' "$FIELDS" | bemenu -i -l 4 -p "$NAME:")"
fi

case "$FIELD" in
    Autofill) autofill; exit 0 ;;
    Password) VALUE="$(printf '%s' "$ENTRY" | jq -r '.data.password // empty')" ;;
    TOTP)     VALUE="$(rbw code "$ID" 2>/dev/null)" ;;
    Username) VALUE="$(printf '%s' "$ENTRY" | jq -r '.data.username // empty')" ;;
    *) exit 0 ;;
esac
ENTRY=""
[ -n "$VALUE" ] || die "No $FIELD for $NAME."

if [ "$FIELD" = Username ]; then
    printf '%s' "$VALUE" | wl-copy
    notify-send "bwmenu" "Username copied to clipboard!"
else
    copy_secret "$VALUE"
    notify-send "bwmenu" "$FIELD copied, clearing in ${CLEAR_AFTER}s."
fi
