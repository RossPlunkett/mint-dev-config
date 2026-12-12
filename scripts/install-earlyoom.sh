#!/usr/bin/env bash
set -euo pipefail

# earlyoom kills the biggest process before RAM and swap run out, instead of leaving the
# kernel OOM killer to fire after the desktop has already frozen. Bootstrap runs it;
# --disable stops it and restores the package's default settings.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mode="${1:---enable}"
conf=/etc/default/earlyoom
backup=/etc/default/earlyoom.mint-dev-config.bak

case "$mode" in
    --enable)
        command -v earlyoom >/dev/null || sudo apt-get install -y earlyoom
        if ! sudo cmp -s "$ROOT/dotfiles/earlyoom/earlyoom" "$conf"; then
            # Keep the first non-managed file so --disable can put it back.
            if sudo test -e "$conf" && ! sudo test -e "$backup"; then
                sudo cp -p "$conf" "$backup"
            fi
            sudo install -D -m 0644 "$ROOT/dotfiles/earlyoom/earlyoom" "$conf"
        fi
        sudo systemctl enable earlyoom.service
        sudo systemctl restart earlyoom.service
        printf 'earlyoom running: %s\n' "$(sed -n 's/^EARLYOOM_ARGS=//p' "$ROOT/dotfiles/earlyoom/earlyoom")"
        ;;
    --disable)
        sudo systemctl disable --now earlyoom.service || true
        if sudo test -e "$backup"; then
            sudo mv "$backup" "$conf"
        fi
        printf 'earlyoom stopped; previous settings restored where a backup existed.\n'
        ;;
    *)
        printf 'Usage: %s [--enable|--disable]\n' "$0" >&2
        exit 2
        ;;
esac
