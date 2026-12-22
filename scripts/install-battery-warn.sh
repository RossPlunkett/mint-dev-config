#!/usr/bin/env bash
# Low-battery warnings in any session (bspwm has no battery applet): installs the
# battery-warn user timer, which raises sticky dunst notifications at 15/10/5 %.
# --disable removes it. A machine without a battery gets no timer.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
unit_dir="$HOME/.config/systemd/user"
has_battery() {
    local d
    for d in "${BATTERY_SYSFS:-/sys/class/power_supply}"/BAT*; do
        [[ -r $d/capacity ]] && return 0
    done
    return 1
}
if [[ ${1:-} == --disable ]] || ! has_battery; then
    if [[ -e "$unit_dir/battery-warn.timer" ]]; then
        systemctl --user disable --now battery-warn.timer 2>/dev/null || true
        rm -f "$unit_dir/battery-warn.service" "$unit_dir/battery-warn.timer"
        systemctl --user daemon-reload || true
        printf 'removed battery-warn timer\n'
    else
        printf 'skip    battery warnings (no battery, or switched off)\n'
    fi
    exit 0
fi
mkdir -p "$HOME/.local/bin"
ln -sfn "$ROOT/dotfiles/local-bin/battery-warn" "$HOME/.local/bin/battery-warn"
install -D -m 0644 "$ROOT/dotfiles/systemd/battery-warn.service" "$unit_dir/battery-warn.service"
install -D -m 0644 "$ROOT/dotfiles/systemd/battery-warn.timer" "$unit_dir/battery-warn.timer"
systemctl --user daemon-reload
systemctl --user enable --now battery-warn.timer
printf 'enabled battery-warn timer (15/10/5 %% warnings)\n'
