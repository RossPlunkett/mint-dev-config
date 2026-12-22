#!/usr/bin/env bash
set -euo pipefail

# Cable and Wi-Fi at the same time in one network: without this the cable gets an address and carries nothing.
# The reason is in the file it installs. Takes effect the next time the cable is plugged in.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source="$ROOT/dotfiles/network/90-wired-and-wifi.conf"
target=/etc/sysctl.d/90-wired-and-wifi.conf

if cmp -s "$source" "$target"; then
    printf 'ok      %s\n' "$target"
else
    sudo install -D -m 0644 "$source" "$target"
    sudo sysctl -q -p "$target"
    printf 'set     cable and Wi-Fi work side by side\n'
fi
