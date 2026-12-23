#!/usr/bin/env bash
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

failures=0
check_command() {
    if command -v "$1" >/dev/null 2>&1; then
        printf 'ok   %s\n' "$1"
    else
        printf 'MISS %s\n' "$1"
        failures=$((failures + 1))
    fi
}

for command in git node npm bun uv trafilatura cmake ninja g++ i3 gnome-terminal nvim lazygit docker tailscale gh codex claude omp pi railway coderabbit opencode blender drawio dot tmux btop htop ncdu ranger tig glab Xvfb yt-dlp obs kdenlive luarocks nload cava playwright-cli bspwm sxhkd polybar rofi kitty feh dunst envsubst; do
    check_command "$command"
done

if command -v nvim >/dev/null 2>&1; then
    nvim_version="$(nvim --version | sed -n '1s/^NVIM v//p')"
    printf 'info Neovim %s (requires 0.11+)\n' "$nvim_version"
    if [[ "$(printf '%s\n' 0.11 "$nvim_version" | sort -V | head -n1)" != 0.11 ]]; then
        printf 'OLD  Neovim %s is below 0.11\n' "$nvim_version"
        failures=$((failures + 1))
    fi
fi

picom_version="$("$HOME/.local/bin/picom" --version 2>/dev/null | cut -d' ' -f1)"
if [[ "$picom_version" == v13 ]]; then
    printf 'ok   picom %s (bspwm rice)\n' "$picom_version"
else
    printf 'MISS picom v13 in ~/.local/bin (scripts/install-picom.sh)\n'
    failures=$((failures + 1))
fi

if [[ -x "$HOME/.local/kitty.app/bin/kitty" ]]; then
    printf 'ok   %s (~/.local/kitty.app)\n' "$("$HOME/.local/kitty.app/bin/kitty" --version | cut -d' ' -f1-2)"
else
    printf 'MISS kitty in ~/.local/kitty.app (scripts/install-kitty.sh)\n'
    failures=$((failures + 1))
fi

# Low-latency audio (scripts/install-audio.sh); relogin and reboot complete it.
if id -nG | grep -qw pipewire; then
    printf 'ok   pipewire group, realtime priority %s\n' "$(ulimit -r)"
elif getent group pipewire | grep -qw "$USER"; then
    printf 'info pipewire group added; log out to get realtime priority\n'
else
    printf 'MISS pipewire group (scripts/install-audio.sh)\n'
    failures=$((failures + 1))
fi
if grep -qw preempt=full /proc/cmdline && grep -qw threadirqs /proc/cmdline; then
    printf 'ok   kernel preempt=full threadirqs\n'
elif [[ -e /etc/default/grub.d/60-low-latency-audio.cfg ]]; then
    printf 'info reboot to boot with preempt=full threadirqs\n'
else
    printf 'MISS low-latency kernel options (scripts/install-audio.sh)\n'
    failures=$((failures + 1))
fi
if [[ -e "${AUDIO_GOVERNOR_UNIT:-/etc/systemd/system/cpu-performance.service}" ]]; then
    printf 'info cpu-performance.service from an earlier version is still here; scripts/install-audio.sh removes it\n'
fi
check_command pw-jack

# Builds step back for the sound (scripts/install-background.sh). Nothing is broken without it, so it is no failure.
if [[ -x "$HOME/.local/bin/quiet-run" ]] && cmp -s "$ROOT/dotfiles/systemd/background.slice" "$HOME/.config/systemd/user/background.slice"; then
    printf 'ok   builds step back for the sound (quiet-run, background.slice)\n'
else
    printf 'MISS builds that step back for the sound (scripts/install-background.sh)\n'
fi
# Comes from outside only in the tests.
cgroup="${CGROUP_ROOT:-/sys/fs/cgroup}"
if ! grep -qsw io "$cgroup/user.slice/user-$UID.slice/user@$UID.service/cgroup.controllers"; then
    printf 'info disk weight does not reach your services; scripts/install-background.sh and a restart change that\n'
elif grep -qs 'enable=1' "$cgroup/io.cost.qos" || grep -qsF '[bfq]' /sys/block/*/queue/scheduler; then
    printf 'ok   disk weight reaches your services\n'
else
    printf 'info disk weight reaches your services, but no disk here goes by it (that takes the bfq scheduler or io.cost)\n'
fi

# Cable and Wi-Fi at once (scripts/install-network.sh).
if cmp -s "$ROOT/dotfiles/network/90-wired-and-wifi.conf" /etc/sysctl.d/90-wired-and-wifi.conf; then
    printf 'ok   cable and Wi-Fi work side by side\n'
else
    printf 'MISS cable and Wi-Fi side by side (scripts/install-network.sh)\n'
fi

# Early OOM killer (scripts/install-earlyoom.sh).
if systemctl is-active --quiet earlyoom.service && cmp -s "$ROOT/dotfiles/earlyoom/earlyoom" /etc/default/earlyoom; then
    printf 'ok   earlyoom running with the recorded settings\n'
else
    printf 'MISS earlyoom running with dotfiles/earlyoom/earlyoom (scripts/install-earlyoom.sh)\n'
    failures=$((failures + 1))
fi

# Tailscale, over which this machine's Agent Office links to the others (scripts/install-tailscale.sh).
if command -v tailscale >/dev/null 2>&1; then
    if systemctl -q is-enabled tailscaled 2>/dev/null; then
        printf 'ok   Tailscale starts with the machine\n'
    else
        printf 'MISS Tailscale at boot (scripts/install-tailscale.sh)\n'
        failures=$((failures + 1))
    fi
    office="$("$ROOT/dotfiles/local-bin/agent-office" machine 2>/dev/null)"
    if wrong="$("$ROOT/scripts/tailscale-check.py" ${office:+--me "$office"})"; then
        printf 'ok   Tailscale signed in\n'
        if ! tailscale debug prefs 2>/dev/null | grep -q "\"OperatorUser\": *\"$(id -un)\""; then
            printf 'MISS Tailscale answers this user without sudo (scripts/install-tailscale.sh)\n'
            failures=$((failures + 1))
        fi
        if "$ROOT/scripts/tailscale-check.py" --expires; then
            printf 'MISS key expiry is on: this machine drops out of Tailscale after some months. Disable it at https://login.tailscale.com/admin/machines\n'
            failures=$((failures + 1))
        fi
    else
        printf 'MISS Tailscale (scripts/install-tailscale.sh)\n%s\n' "$wrong"
        failures=$((failures + 1))
    fi
fi

# Battery warnings (scripts/install-battery-warn.sh), only where there is a battery.
if compgen -G '/sys/class/power_supply/BAT*/capacity' >/dev/null; then
    if systemctl --user is-active --quiet battery-warn.timer; then
        printf 'ok   low-battery warnings\n'
    else
        printf 'MISS low-battery warnings (scripts/install-battery-warn.sh)\n'
        failures=$((failures + 1))
    fi
fi

if ((failures)); then
    printf '\nDoctor found %d missing command(s).\n' "$failures" >&2
    exit 1
fi

printf '\nDevelopment toolchain checks passed.\n'
