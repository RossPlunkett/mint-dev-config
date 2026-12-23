#!/usr/bin/env bash
set -euo pipefail

# Low-latency audio for the Ross-o-Fone native host (JUCE standalone on PipeWire's
# JACK bridge). Bootstrap runs it; --disable undoes it. Takes effect after a reboot.
#   - the user joins `pipewire`, which pipewire-bin's limits.d grants rtprio 95 + memlock;
#   - the kernel boots with preempt=full threadirqs (GRUB drop-in, appends only missing options);
# It leaves the CPU's speed alone: running it flat out turns the fans up over the music. Earlier
# versions did that with cpu-performance.service; where that unit is found, it is removed.
# The host's 128-sample quantum is requested per run by csoundfreak's `npm run native-audio:host`
# (pw-jack -p 128); the desktop's default quantum is left alone.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mode="${1:---enable}"
grub_conf=/etc/default/grub.d/60-low-latency-audio.cfg
# Both come from outside only in the tests.
governor_unit="${AUDIO_GOVERNOR_UNIT:-/etc/systemd/system/cpu-performance.service}"
cpu_sysfs="${CPU_SYSFS:-/sys/devices/system/cpu}"

runs_flat_out() { grep -qsx performance "$cpu_sysfs"/cpu[0-9]*/cpufreq/scaling_governor; }

# Hands the governor back without a restart: first to the desktop's own power daemon,
# else to what the driver starts with. Under intel_pstate and amd-pstate-epp "powersave" means
# "as needed"; under any other driver it means "always slowest", so there only schedutil will do.
hand_governor_back() {
    local file default
    runs_flat_out || return 0
    if systemctl is-active --quiet power-profiles-daemon.service; then
        sudo systemctl restart power-profiles-daemon.service || true
    fi
    for file in "$cpu_sysfs"/cpu[0-9]*/cpufreq/scaling_governor; do
        [[ "$(cat "$file" 2>/dev/null)" == performance ]] || continue
        case "$(cat "${file%/*}/scaling_driver" 2>/dev/null)" in
            intel_pstate|amd-pstate-epp) default=powersave ;;
            *)
                grep -qsw schedutil "${file%/*}/scaling_available_governors" || continue
                default=schedutil
                ;;
        esac
        sudo tee "$file" <<<"$default" >/dev/null || true
    done
    if runs_flat_out; then
        printf 'The CPU keeps running at full speed until the next restart.\n'
    fi
}

remove_governor_unit() {
    [[ -e "$governor_unit" ]] || return 0
    sudo systemctl disable --now cpu-performance.service || true
    sudo rm -f "$governor_unit"
    sudo systemctl daemon-reload
    printf 'Removed cpu-performance.service, which kept the CPU at full speed.\n'
    hand_governor_back
}

case "$mode" in
    --enable)
        remove_governor_unit
        sudo usermod -aG pipewire "$USER"
        if ! sudo cmp -s "$ROOT/dotfiles/audio/60-low-latency-audio.cfg" "$grub_conf"; then
            sudo install -D -m 0644 "$ROOT/dotfiles/audio/60-low-latency-audio.cfg" "$grub_conf"
            sudo update-grub
        fi
        printf 'Low-latency audio configured; log out for realtime limits, reboot for the kernel options.\n'
        ;;
    --disable)
        remove_governor_unit
        sudo gpasswd -d "$USER" pipewire || true
        if sudo test -e "$grub_conf"; then
            sudo rm -f "$grub_conf"
            sudo update-grub
        fi
        ;;
    *)
        printf 'Usage: %s [--enable|--disable]\n' "$0" >&2
        exit 2
        ;;
esac
