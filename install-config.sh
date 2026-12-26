#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APPLY_DCONF=1
[[ "${1:-}" == "--no-dconf" ]] && APPLY_DCONF=0
BACKUP_DIR="$HOME/.config-backups/$(date +%Y%m%d-%H%M%S)"

link_file() {
    local source="$1" target="$2"
    mkdir -p "$(dirname "$target")"

    if [[ -L "$target" && "$(readlink -f "$target")" == "$(readlink -f "$source")" ]]; then
        printf 'ok      %s\n' "$target"
        return
    fi

    if [[ -e "$target" || -L "$target" ]]; then
        local relative="${target#"$HOME"/}"
        mkdir -p "$BACKUP_DIR/$(dirname "$relative")"
        mv "$target" "$BACKUP_DIR/$relative"
        printf 'backup  %s\n' "$target"
    fi

    ln -s "$source" "$target"
    printf 'linked  %s\n' "$target"
}

# Retire only links owned by this checkout; leave independently managed files alone.
for retired in \
    "dotfiles/i3/ROFWorkflow.sh|.config/i3/ROFWorkflow.sh" \
    "dotfiles/i3/monitor-layout.sh|.config/i3/monitor-layout.sh" \
    "dotfiles/local-bin/karaoke-workflow|.local/bin/karaoke-workflow" \
    "dotfiles/t3/keybindings.json|.t3/userdata/keybindings.json"; do
    source="$ROOT/${retired%%|*}"
    target="$HOME/${retired#*|}"
    if [[ -L "$target" && "$(readlink -m "$target")" == "$source" ]]; then
        relative="${target#"$HOME"/}"
        mkdir -p "$BACKUP_DIR/$(dirname "$relative")"
        mv "$target" "$BACKUP_DIR/$relative"
        printf 'retired %s\n' "$target"
    fi
done

link_file "$ROOT/dotfiles/bashrc" "$HOME/.bashrc"
link_file "$ROOT/dotfiles/profile" "$HOME/.profile"
link_file "$ROOT/dotfiles/i3/config" "$HOME/.config/i3/config"
link_file "$ROOT/dotfiles/i3/i3KillAll.sh" "$HOME/.config/i3/i3KillAll.sh"
link_file "$ROOT/dotfiles/i3/screenshot.sh" "$HOME/.config/i3/screenshot.sh"
link_file "$ROOT/dotfiles/local-bin/chrome-clean" "$HOME/.local/bin/chrome-clean"
link_file "$ROOT/dotfiles/local-bin/chrome-clean-link" "$HOME/.local/bin/chrome-clean-link"
link_file "$ROOT/dotfiles/local-bin/o" "$HOME/.local/bin/o"
link_file "$ROOT/dotfiles/local-bin/one-desk" "$HOME/.local/bin/one-desk"
link_file "$ROOT/dotfiles/local-bin/sync-skills" "$HOME/.local/bin/sync-skills"
link_file "$ROOT/dotfiles/local-bin/session-idle" "$HOME/.local/bin/session-idle"
link_file "$ROOT/dotfiles/local-bin/voice-type" "$HOME/.local/bin/voice-type"
link_file "$ROOT/dotfiles/local-bin/new-machine" "$HOME/.local/bin/new-machine"
link_file "$ROOT/dotfiles/local-bin/gh" "$HOME/.local/bin/gh"
link_file "$ROOT/dotfiles/local-bin/clip" "$HOME/.local/bin/clip"
link_file "$ROOT/dotfiles/local-bin/bell" "$HOME/.local/bin/bell"
link_file "$ROOT/dotfiles/local-bin/num-lock" "$HOME/.local/bin/num-lock"
link_file "$ROOT/dotfiles/local-bin/tailnet-host-keys" "$HOME/.local/bin/tailnet-host-keys"
link_file "$ROOT/dotfiles/local-bin/voice-key" "$HOME/.local/bin/voice-key"
link_file "$ROOT/dotfiles/local-bin/battery-warn" "$HOME/.local/bin/battery-warn"
link_file "$ROOT/dotfiles/local-bin/office-open" "$HOME/.local/bin/office-open"
link_file "$ROOT/dotfiles/local-bin/office-5379" "$HOME/.local/bin/office-5379"
link_file "$ROOT/dotfiles/local-bin/sesh" "$HOME/.local/bin/sesh"
# agent-office: the 5379's own launcher where its office is, the program for every other machine elsewhere.
office_machine="$("$ROOT/dotfiles/local-bin/agent-office" machine)"
if [[ -z "$office_machine" && (-e "$HOME/agent-office-5379" || -e "$HOME/.agent-office-5379") ]]; then
  link_file "$ROOT/dotfiles/local-bin/office-5379" "$HOME/.local/bin/agent-office"
else
  link_file "$ROOT/dotfiles/local-bin/agent-office" "$HOME/.local/bin/agent-office"
  # Its short name there.
  [[ "$office_machine" != masterpad ]] || link_file "$ROOT/dotfiles/local-bin/agent-office" "$HOME/.local/bin/office"
fi
link_file "$ROOT/dotfiles/local-bin/playwright" "$HOME/.local/bin/playwright"
link_file "$ROOT/dotfiles/local-bin/playwright-cli" "$HOME/.local/bin/playwright-cli"
link_file "$ROOT/dotfiles/mcp/mcp.json" "$HOME/.config/mcp/mcp.json"
link_file "$ROOT/dotfiles/copyq/copyq-commands.ini" "$HOME/.config/copyq/copyq-commands.ini"

# bspwm rice: a third login session beside Cinnamon and i3. Only the tracked files
# are links; wallpapers (scripts/install-rice.sh) and rendered state stay local.
link_file "$ROOT/dotfiles/bspwm/bspwmrc" "$HOME/.config/bspwm/bspwmrc"
for path in sxhkdrc nvim.lua bin templates; do
    link_file "$ROOT/dotfiles/rice/$path" "$HOME/.config/rice/$path"
done
for env in "$ROOT"/dotfiles/rice/themes/*/theme.env; do
    theme="$(basename "$(dirname "$env")")"
    link_file "$env" "$HOME/.config/rice/themes/$theme/theme.env"
done

# OMP rewrites its own config, so it gets a copy, and only when it has none.
if [[ ! -e "$HOME/.omp/agent/config.yml" ]]; then
    install -D -m 0600 "$ROOT/dotfiles/omp/config.yml" "$HOME/.omp/agent/config.yml"
    printf 'copied  %s\n' "$HOME/.omp/agent/config.yml"
fi

# A copy, not a link: ssh refuses a file its group may write. The person's own ~/.ssh/config stays and goes first.
install -d -m 0700 "$HOME/.ssh"
install -m 0600 "$ROOT/dotfiles/ssh/tailnet.conf" "$HOME/.ssh/mint-dev-config.conf"
if ! grep -qs '^Include mint-dev-config\.conf$' "$HOME/.ssh/config"; then
    (umask 077; printf '\nMatch all\nInclude mint-dev-config.conf\n' >>"$HOME/.ssh/config")
    printf 'set     ssh reaches tailnet machines by their short names\n'
fi

# Links open through chrome-clean-link. The launcher needs an absolute path.
mkdir -p "$HOME/.local/share/applications"
sed "s|@HOME@|$HOME|g" "$ROOT/dotfiles/applications/chrome-clean-link.desktop" \
    >"$HOME/.local/share/applications/chrome-clean-link.desktop"
# Super+D → office: tunnel to the Agent Office and open it incognito.
sed "s|@HOME@|$HOME|g" "$ROOT/dotfiles/applications/office.desktop" \
    >"$HOME/.local/share/applications/office.desktop"
# Super+D → sesh: the TODO agent's session in a kitty window.
sed "s|@HOME@|$HOME|g" "$ROOT/dotfiles/applications/sesh.desktop" \
    >"$HOME/.local/share/applications/sesh.desktop"
# Num Lock on at every login (bspwm, i3 and Cinnamon all start what is here); Super+N switches it.
mkdir -p "$HOME/.config/autostart"
sed "s|@HOME@|$HOME|g" "$ROOT/dotfiles/applications/num-lock.desktop" >"$HOME/.config/autostart/num-lock.desktop"
if command -v xdg-mime >/dev/null 2>&1; then
    for mime in text/html x-scheme-handler/http x-scheme-handler/https; do
        xdg-mime default chrome-clean-link.desktop "$mime"
    done
    printf 'set     default browser to chrome-clean-link\n'
else
    printf 'skip    xdg-mime is not installed\n'
fi

# git 2.53 cuts a push of more than 1 MB into pieces and starts it without the sign-in: GitHub refuses it (HTTP 401),
# for good. This way it goes in one piece, up to 500 MB. A value of your own stays.
if command -v git >/dev/null 2>&1; then
    git config --global http.postBuffer >/dev/null || git config --global http.postBuffer 524288000
    printf 'set     git sends a push in one piece\n'
fi

if ((APPLY_DCONF)); then
    if command -v dconf >/dev/null 2>&1; then
        dconf load /org/gnome/terminal/legacy/ <"$ROOT/desktop/gnome-terminal.dconf"
        printf 'loaded  GNOME Terminal profile\n'
    else
        printf 'skip    dconf is not installed\n'
    fi
fi
