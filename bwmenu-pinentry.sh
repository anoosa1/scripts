#!/bin/sh

# Minimal pinentry for rbw. The master password is read from the first line
# of the pass entry $BWMENU_PASS (default "bitwarden"); anything else (2FA
# codes, a retry after a wrong password, a missing pass entry) is asked for
# with bemenu.
#
# Use it in rbw with: rbw config set pinentry /path/to/bwmenu-pinentry.sh

PASS_ENTRY="${BWMENU_PASS:-bitwarden}"
PROMPT="PIN"
ERROR=""

echo "OK Pleased to meet you"

while IFS= read -r LINE; do
    case "$LINE" in
        "SETPROMPT "*)
            PROMPT="${LINE#SETPROMPT }"
            echo "OK"
            ;;
        "SETERROR "*)
            ERROR="${LINE#SETERROR }"
            echo "OK"
            ;;
        GETPIN)
            PIN=""
            if [ "$PROMPT" = "Master Password" ] && [ -z "$ERROR" ]; then
                PIN="$(pass show "$PASS_ENTRY" 2>/dev/null | head -n 1)"
            fi
            if [ -z "$PIN" ]; then
                PIN="$(bemenu -p "${ERROR:+$ERROR - }$PROMPT:" -x indicator </dev/null)"
            fi
            if [ -n "$PIN" ]; then
                printf 'D %s\nOK\n' "$PIN"
            else
                echo "ERR 83886179 Operation cancelled"
            fi
            PIN=""
            ;;
        BYE)
            echo "OK"
            exit 0
            ;;
        *)
            echo "OK"
            ;;
    esac
done
