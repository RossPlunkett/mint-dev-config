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
    # This computer only: another one that is switched off is a remark.
    theirs="$("$ROOT/scripts/tailscale-check.py" --theirs ${office:+--me "$office"})"
    [[ -z "$theirs" ]] || printf 'info other computers, nothing to do here:\n%s\n' "$theirs"
    if wrong="$("$ROOT/scripts/tailscale-check.py" --own ${office:+--me "$office"})"; then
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

# One desk: all computers quiet while you talk to one (scripts/install-one-desk.sh).
if systemctl --user is-active --quiet one-desk.service; then
    printf 'ok   one desk: %s\n' "$("$ROOT/dotfiles/local-bin/one-desk" status 2>&1)"
else
    printf 'MISS one desk, quiet while you talk (scripts/install-one-desk.sh)\n'
    failures=$((failures + 1))
fi

# The lid (scripts/install-always-on.sh), only where there is one.
if compgen -G "${LID_STATE:-/proc/acpi/button/lid/*/state}" >/dev/null; then
    if cmp -s "$ROOT/dotfiles/systemd/logind-always-on.conf" "${LOGIND_CONF:-/etc/systemd/logind.conf.d/50-always-on.conf}"; then
        printf 'ok   closing the lid does nothing\n'
    elif [[ -e "$HOME/.config/mint-dev-config/allow-idle" ]]; then
        printf 'info always-on is switched off here, the lid too (scripts/install-always-on.sh)\n'
    else
        printf 'MISS closing the lid puts it to sleep (scripts/install-always-on.sh)\n'
        failures=$((failures + 1))
    fi
fi

# The graphics chip for agents over ssh.
for group in render video; do
    if id -nG | grep -qw "$group"; then
        printf 'ok   %s group\n' "$group"
    elif getent group "$group" | grep -qw "$USER"; then
        printf 'info %s group added; log out to have it\n' "$group"
    else
        printf 'MISS %s group (sudo usermod -aG %s %s)\n' "$group" "$group" "$USER"
        failures=$((failures + 1))
    fi
done

if said="$("$ROOT/scripts/install-never-ask.sh" --check 2>&1)"; then
    printf 'ok   agents never ask\n'
else
    printf '%s\nMISS agents never ask (scripts/install-never-ask.sh)\n' "$said"
    failures=$((failures + 1))
fi

# A repository that is not here needs no skill.
if said="$("$ROOT/scripts/link-dev-skills.sh" --check)"; then
    printf 'ok   development skills of the checkouts here\n'
else
    printf '%s\n' "$said" | sed -n 's/ is not linked$//p' | sed 's/^/MISS development skill /; s/$/ (scripts\/link-dev-skills.sh)/'
    failures=$((failures + 1))
fi

# Sign-ins (AUTH_CHECKLIST.md): only whether they are there, nothing of what is in them.
signed_in() {
    local name="$1"; shift
    if "$@" >/dev/null 2>&1; then
        printf 'ok   signed in: %s\n' "$name"
    else
        printf 'MISS sign-in: %s\n' "$name"
        failures=$((failures + 1))
    fi
}
signed_in GitHub timeout 20 gh auth status --hostname github.com
signed_in Claude test -s "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/.credentials.json"
signed_in Codex test -s "${CODEX_HOME:-$HOME/.codex}/auth.json"
# Pi thinks through Claude's sign-in by itself (claude-bridge); its own is for other providers.
pi_auth="${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}/auth.json"
if grep -qs '"type"' "$pi_auth"; then
    printf 'ok   signed in: Pi\n'
else
    printf 'info Pi has no sign-in of its own; it uses the one of Claude (pi, then /login, for OpenAI and others)\n'
fi

if ((failures)); then
    printf '\nDoctor found %d thing(s) missing.\n' "$failures" >&2
    exit 1
fi

printf '\nDevelopment toolchain checks passed.\n'
