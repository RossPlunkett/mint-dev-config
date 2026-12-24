#!/usr/bin/env bash
# One desk: while you talk to one of your computers, all of them are quiet (dotfiles/local-bin/one-desk). One user
# service on each machine, over Tailscale. Run again after a change to it; --disable takes it away, and what it had
# muted comes back.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
units="$HOME/.config/systemd/user"
case "${1:---enable}" in
    --enable)
        mkdir -p "$HOME/.local/bin"
        ln -sfn "$ROOT/dotfiles/local-bin/one-desk" "$HOME/.local/bin/one-desk"
        install -D -m 0644 "$ROOT/dotfiles/systemd/one-desk.service" "$units/one-desk.service"
        { systemctl --user daemon-reload && systemctl --user enable one-desk.service && systemctl --user restart one-desk.service; } 2>/dev/null ||
            printf 'One desk is not running: no systemd user session (run this again in one).\n' >&2
        ;;
    --disable)
        systemctl --user disable --now one-desk.service || true
        rm -f "$units/one-desk.service"
        systemctl --user daemon-reload
        ;;
    *) printf 'Usage: %s [--enable|--disable]\n' "$0" >&2; exit 2 ;;
esac
