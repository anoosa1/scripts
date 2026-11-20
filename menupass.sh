#!/bin/sh

# SUDO_ASKPASS helper. Use the first line of the pass entry SUDO_PASS
# (default "sudo") after confirmation if its GPG key is already unlocked.

pass_entry="${SUDO_PASS:-sudo}"
pass_file="${PASSWORD_STORE_DIR:-$HOME/.password-store}/$pass_entry.gpg"

entry_key_is_unlocked() {
    [ -r "$pass_file" ] && [ -f "$pass_file" ] || return 1

    # Match the entry's recipient key IDs to keygrips usable by gpg-agent.
    # --list-only reads the recipients without decrypting the password.
    {
        gpg --batch --list-only --status-fd 1 --decrypt <"$pass_file"
        gpg-connect-agent 'KEYINFO --list' /bye
        gpg --batch --with-colons --with-keygrip --list-keys
    } 2>/dev/null | awk '
        $1 == "[GNUPG:]" && $2 == "ENC_TO" { recipients[$3] = 1 }
        $1 == "S" && $2 == "KEYINFO" && $4 == "D" && ($7 == "1" || $8 == "C") {
            unlocked[$3] = 1
        }
        /^pub:|^sub:/ { split($0, key, ":"); key_id = key[5] }
        /^grp:/ {
            split($0, grip, ":")
            if (key_id in recipients && grip[10] in unlocked)
                found = 1
        }
        END { exit !found }
    '
}

if entry_key_is_unlocked; then
    choice="$(printf '%s\n' Deny Accept | bemenu --prompt "Allow sudo? $1" --list 2 --no-exec)" || exit 1
    [ "$choice" = Accept ] || exit 1

    # Fall back to manual entry if the GPG cache expires during confirmation.
    if password="$(PASSWORD_STORE_GPG_OPTS="${PASSWORD_STORE_GPG_OPTS:+$PASSWORD_STORE_GPG_OPTS }--batch --pinentry-mode error" \
        pass show -- "$pass_entry" </dev/null 2>/dev/null)"; then
        password="${password%%'
'*}"
        if [ -n "$password" ]; then
            printf '%s\n' "$password"
            exit 0
        fi
    fi
fi

exec bemenu --prompt "$1" --password indicator --no-exec </dev/null
