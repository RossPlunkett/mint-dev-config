#!/usr/bin/env bash
set -euo pipefail

# Builds, agents and copies step back for the sound: the command quiet-run, the slice it uses, and a system
# setting that hands disk weight down to the user's services. Bootstrap runs it; --disable undoes it.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mode="${1:---enable}"
command_link="$HOME/.local/bin/quiet-run"
slice_link="$HOME/.config/systemd/user/background.slice"
# Comes from outside only in the tests.
delegate_conf="${USER_DELEGATE_CONF:-/etc/systemd/system/user@.service.d/60-mint-dev-config-delegate.conf}"

# A link from any checkout of this repository is ours.
ours() { [[ "$(readlink "$2")" == */"${1#"$ROOT"/}" ]]; }
# A file of the person's own at that place is kept beside it, and comes back with --disable.
put() {
    mkdir -p "$(dirname "$2")"
    if ! ours "$@" && [[ -e "$2" || -L "$2" ]]; then mv --backup=numbered "$2" "$2.before-quiet-run"; fi
    ln -sfn "$1" "$2"
}
take_away() {
    ours "$@" || return 0
    rm "$2"
    [[ ! -e "$2.before-quiet-run" && ! -L "$2.before-quiet-run" ]] || mv "$2.before-quiet-run" "$2"
}

case "$mode" in
    --enable)
        put "$ROOT/dotfiles/local-bin/quiet-run" "$command_link"
        put "$ROOT/dotfiles/systemd/background.slice" "$slice_link"
        systemctl --user daemon-reload || true
        if ! cmp -s "$ROOT/dotfiles/systemd/user-delegate.conf" "$delegate_conf"; then
            sudo install -D -m 0644 "$ROOT/dotfiles/systemd/user-delegate.conf" "$delegate_conf"
            sudo systemctl daemon-reload
            printf 'Disk weight counts after the next restart.\n'
        fi
        printf 'Builds step back for the sound: cmake, ninja, make and cargo in a new terminal, anything else with quiet-run.\n'
        ;;
    --disable)
        take_away "$ROOT/dotfiles/local-bin/quiet-run" "$command_link"
        take_away "$ROOT/dotfiles/systemd/background.slice" "$slice_link"
        systemctl --user daemon-reload || true
        if [[ -e "$delegate_conf" ]]; then
            sudo rm -f "$delegate_conf"
            sudo rmdir --ignore-fail-on-non-empty "$(dirname "$delegate_conf")"
            sudo systemctl daemon-reload
        fi
        ;;
    *)
        printf 'Usage: %s [--enable|--disable]\n' "$0" >&2
        exit 2
        ;;
esac
