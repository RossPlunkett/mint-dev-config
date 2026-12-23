#!/usr/bin/env bash
set -euo pipefail

# The default for every machine: never sleep while logged in, ignore the lid, and
# keep the screen lit and unlocked. Bootstrap runs it; --disable undoes it.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mode="${1:---enable}"
unit_dir="$HOME/.config/systemd/user"
logind_conf=/etc/systemd/logind.conf.d/50-always-on.conf
# X sessions read this through dotfiles/local-bin/session-idle.
allow_idle="$HOME/.config/mint-dev-config/allow-idle"
power=org.cinnamon.settings-daemon.plugins.power
saver=org.cinnamon.desktop.screensaver
session=org.cinnamon.desktop.session
# Cinnamon: schema, key, value.
settings=(
    "$power sleep-inactive-ac-timeout 0"
    "$power sleep-inactive-ac-type nothing"
    "$power sleep-inactive-battery-timeout 0"
    "$power sleep-inactive-battery-type nothing"
    "$power sleep-display-ac 0"
    "$power sleep-display-battery 0"
    "$power idle-dim-ac false"
    "$power idle-dim-battery false"
    "$power lid-close-ac-action nothing"
    "$power lid-close-battery-action nothing"
    "$power lock-on-suspend false"
    "$saver lock-enabled false"
    "$saver idle-activation-enabled false"
    "$session idle-delay 0"
)

# Reads to the end: grep -q stops early, and with pipefail that counted as "no such schema".
has_schema() { gsettings list-schemas 2>/dev/null | grep -x "$1" >/dev/null; }

case "$mode" in
    --enable)
        rm -f "$allow_idle"
        for entry in "${settings[@]}"; do
            read -r schema key value <<<"$entry"
            ! has_schema "$schema" || gsettings set "$schema" "$key" "$value"
        done
        install -D -m 0644 "$ROOT/dotfiles/systemd/keep-awake.service" "$unit_dir/keep-awake.service"
        systemctl --user daemon-reload
        systemctl --user enable --now keep-awake.service
        sudo install -D -m 0644 "$ROOT/dotfiles/systemd/logind-always-on.conf" "$logind_conf"
        sudo systemctl kill -s HUP systemd-logind
        ;;
    --disable)
        install -D -m 0644 /dev/null "$allow_idle"
        for entry in "${settings[@]}"; do
            read -r schema key value <<<"$entry"
            ! has_schema "$schema" || gsettings reset "$schema" "$key"
        done
        systemctl --user disable --now keep-awake.service || true
        rm -f "$unit_dir/keep-awake.service"
        systemctl --user daemon-reload
        sudo rm -f "$logind_conf"
        sudo systemctl kill -s HUP systemd-logind
        ;;
    *)
        printf 'Usage: %s [--enable|--disable]\n' "$0" >&2
        exit 2
        ;;
esac

# Apply to a running i3 or bspwm session now; other sessions pick it up at login.
if [[ -n "${DISPLAY:-}" ]] && pgrep -x 'i3|bspwm' >/dev/null; then
    "$ROOT/dotfiles/local-bin/session-idle"
fi
