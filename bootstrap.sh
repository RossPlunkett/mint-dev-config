#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DRY_RUN=0
WITH_PROJECTS=0
SKIP_BUILD=0
SKIP_ANDROID_STUDIO=0
source "$ROOT/lib/release.sh"
source "$ROOT/lib/install.sh"

usage() {
    cat <<'EOF'
Usage: ./bootstrap.sh [options]

Configure a Linux Mint 22.3 or 27 + i3 development workstation.

Options:
  --dry-run        Print intended actions without changing the machine
  --with-projects  Clone the project repositories (dev branch if present)
  --skip-build     Clone projects but skip npm/JUCE bootstrap builds
  --skip-android-studio
                   Leave out Android Studio (1.6 GB)
  -h, --help       Show this help
EOF
}

while (($#)); do
    case "$1" in
        --dry-run) DRY_RUN=1 ;;
        --with-projects) WITH_PROJECTS=1 ;;
        --skip-build) SKIP_BUILD=1 ;;
        --skip-android-studio) SKIP_ANDROID_STUDIO=1 ;;
        -h|--help) usage; exit 0 ;;
        *) printf 'Unknown option: %s\n' "$1" >&2; usage >&2; exit 2 ;;
    esac
    shift
done

manifest_items() {
    sed -e 's/[[:space:]]*#.*$//' -e '/^[[:space:]]*$/d' "$1"
}

print_manifest() {
    local label="$1" path="$2"
    printf '\n%s:\n' "$label"
    manifest_items "$path" | sed 's/^/  - /'
}

printf 'Target: Linux Mint %s with i3\n' "$(supported_names)"
printf 'Repository: %s\n' "$ROOT"
print_manifest 'APT packages' "$ROOT/manifests/apt.txt"
print_manifest 'Homebrew formulae' "$ROOT/manifests/brew.txt"
print_manifest 'Flatpak applications' "$ROOT/manifests/flatpak.txt"

if ((WITH_PROJECTS)); then
    printf '\nProject checkouts:\n'
    awk -F '\t' '!/^#/ && NF == 3 { printf "  - %s/%s (%s)\n", $1, $2, $3 }' "$ROOT/manifests/repositories.tsv"
fi

cat <<'EOF'

Installation phases:
  - Docker APT repository
  - Tailscale APT repository
  - Google Chrome APT repository
  - Linux audio and JUCE build dependencies
  - The recommended NVIDIA driver, where there is an NVIDIA card and no driver yet
  - Low-latency audio: pipewire group (realtime), preempt=full threadirqs
  - Always on: no sleep or lid suspend, screen stays lit and unlocked
  - Dictation (7 and 8 on the number pad): speech to text on the processor, 0.8 GB, in memory only while used
  - The number pad for the Agent Office while Num Lock is on, where an office with voice is installed
  - One desk: all your computers go quiet while you talk to one of them
  - Network: a cable and Wi-Fi side by side, and ssh to tailnet machines by their short names
  - clip: the clipboards of your other machines, from any of them
  - bell: a word from a program on one machine to the session on another
  - Low-battery warnings at 15, 10 and 5%, on a machine with a battery
  - earlyoom: kills the biggest process (Chrome/node first) before memory runs out
  - Homebrew CLI tools (Node deliberately excluded)
  - NVM + Node 22, Bun, and Pi with the recorded UI/subagents/Claude bridge profile
  - Claude Code, standalone Codex and OMP, Railway CLI, and CodeRabbit
  - uv, trafilatura, and OpenCode
  - Blender 5.2.2 LTS with Blender MCP, and draw.io
  - Playwright and its CLI, with Chromium
  - RossPlunkett/nvim with Neovim 0.11+
  - Matt Pocock curated skills for coding agents
  - GNOME Terminal, i3, CopyQ commands, and portable shell config
  - bspwm rice session: picom v13 built from source, current kitty, 14 switchable rices and their Omarchy wallpapers
  - JetBrains Mono, Monofur, 3270 and HeavyData Nerd Fonts, and Courier Prime
EOF
((SKIP_ANDROID_STUDIO)) || printf '%s\n' '  - Android Studio, on a computer with a screen'

if ((WITH_PROJECTS)); then
    printf '%s\n' '  - npm ci for every locked Node project'
    ((SKIP_BUILD)) || printf '%s\n' '  - csoundfreak/builddesktop.sh initial JUCE build' '  - Wicked Engine + Editor (Release) at drift-native'\''s pin'
fi

if ((DRY_RUN)); then
    printf '\nDry run complete; no changes made.\n'
    exit 0
fi

ubuntu_base >/dev/null || exit 1

printf '\nBeginning workstation installation.\n'
install_apt_packages
# The computer works without it, on the free driver.
install_nvidia_driver || printf 'The NVIDIA driver is not installed; the rest goes on. Later: sudo ubuntu-drivers install\n'
install_flatpaks
install_desktop_apps
install_homebrew
install_node_tools
install_editor_and_skills
"$ROOT/install-config.sh"
"$ROOT/scripts/install-rice.sh"
"$ROOT/scripts/install-audio.sh"
"$ROOT/scripts/install-earlyoom.sh"
"$ROOT/scripts/install-network.sh"
"$ROOT/scripts/install-battery-warn.sh"
"$ROOT/scripts/install-always-on.sh"
# Without it the rest of the machine is as good; it says itself what it misses.
"$ROOT/scripts/install-voice.sh" || printf 'Dictation is not installed yet. Once that is put right: %s/scripts/install-voice.sh\n' "$ROOT"
"$ROOT/scripts/install-robot-voices.sh" || printf 'The robot voices are not installed. Later: %s/scripts/install-robot-voices.sh\n' "$ROOT"
"$ROOT/scripts/install-voice-keys.sh"
"$ROOT/scripts/install-one-desk.sh"
((SKIP_ANDROID_STUDIO)) || install_android_studio

if ((WITH_PROJECTS)); then
    if github_access_ready; then
        clone_projects
        "$ROOT/scripts/link-dev-skills.sh"
        ((SKIP_BUILD)) || build_projects
    else
        cat <<'EOF'

Skipping private project checkouts because GitHub CLI is not authenticated.
After the required reboot, run `gh auth login`, then rerun this command.
EOF
    fi
fi

# A fresh login may predate these directories; check the newly installed CLIs now.
export PATH="$HOME/.local/bin:$HOME/.opencode/bin:$PATH"
# What it misses may only need the restart or a sign-in: the way on is said all the same.
missing=0
"$ROOT/doctor.sh" || missing=$?
printf '\nMachine-specific sign-in steps: %s/AUTH_CHECKLIST.md\n' "$ROOT"
if [[ -z "$("$ROOT/dotfiles/local-bin/agent-office" machine)" ]]; then
    printf '\nFor an Agent Office on this computer: restart it, open a terminal and type\n    agent-office setup\n'
fi
exit "$missing"
