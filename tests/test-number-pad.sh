#!/usr/bin/env bash
# The number pad's shortcut and its setup, in scratch directories, and on an X display of this test's own (Xvfb): never
# the desktop in use, its services or its offices.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
pids=()
trap 'for p in "${pids[@]}"; do kill "$p" 2>/dev/null || true; done; rm -rf "$work"' EXIT
fail() { printf 'not ok - %s\n' "$1" >&2; exit 1; }
pass() { printf 'ok - %s\n' "$1"; }
stub() { printf '#!/bin/sh\n%s\n' "$2" >"$work/bin/$1"; chmod +x "$work/bin/$1"; }
mkdir -p "$work/bin" "$work/home"

# Setup: the office with voice on, and no other.
stub node "echo \"\$*\" >>'$work/node'"
setup() { HOME="$work/home" PATH="$work/bin:$PATH" "$ROOT/scripts/install-voice-keys.sh" "$@"; }
[[ "$(setup)" == skip* && ! -e "$work/node" ]] || fail 'number pad turned on without an office'
office="$work/home/agent-office-x230"
mkdir -p "$office/dist/server/server" "$office/voice" "$work/home/.agent-office-x230/.agent-office"
touch "$office/dist/server/server/cli.js"
[[ "$(setup)" == skip* && ! -e "$work/node" ]] || fail 'number pad turned on for an office without voice'
touch "$work/home/.agent-office-x230/.agent-office/voice.json"
[[ "$(setup)" == *'too old'* && ! -e "$work/node" ]] || fail 'number pad turned on for an office that lacks it'
touch "$office/voice/number-pad.py"
if /usr/bin/python3 -c 'import Xlib' 2>/dev/null; then
    setup >/dev/null
    [[ "$(cat "$work/node")" == "$office/bin/agent-office.js voice keys on -d $work/home/.agent-office-x230" ]] || fail "number pad setup ran: $(cat "$work/node" 2>/dev/null)"
fi
pass 'the number pad is set up where an office has voice on, and only there'

# The launcher hands its voice command to this machine's own office.
rm -f "$work/node"
AGENT_OFFICE_MACHINE=x230 HOME="$work/home" PATH="$work/bin:$PATH" "$ROOT/dotfiles/local-bin/agent-office" voice keys status
[[ "$(cat "$work/node")" == 'bin/agent-office.js voice keys status' ]] || fail 'agent-office voice not passed on'
pass 'agent-office voice reaches the installed office'

for command in Xvfb sxhkd xdotool xset setxkbmap; do
    command -v "$command" >/dev/null || { printf 'skip - Super+N needs %s\n' "$command"; exit 0; }
done
Xvfb -displayfd 3 -screen 0 640x480x24 -noreset -nolisten tcp 3>"$work/display" >/dev/null 2>&1 &
pids+=($!)
for _ in $(seq 50); do [[ -s "$work/display" ]] && break; sleep 0.1; done
export DISPLAY=":$(cat "$work/display")"
[[ "$DISPLAY" != : && "$DISPLAY" != :0 ]] || fail 'no X display of its own'
setxkbmap us
stub notify-send "for said; do :; done; echo \"\$said\" >>'$work/said'"
stub systemctl "[ -e '$work/on' ]"
ln -s "$ROOT/dotfiles/local-bin/num-lock" "$work/bin/num-lock"
HOME="$work/home" PATH="$work/bin:$PATH" SXHKD_SHELL=/bin/sh sxhkd -c "$ROOT/dotfiles/rice/sxhkdrc" >/dev/null 2>&1 &
pids+=($!)
sleep 0.5
touch "$work/said" "$work/on"
press() {
    local before; before="$(wc -l <"$work/said")"
    xdotool key super+n
    for _ in $(seq 50); do (($(wc -l <"$work/said") > before)) && break; sleep 0.1; done
    tail -n 1 "$work/said"
}
locked() { xset q | grep -o 'Num Lock: *[a-z]*' | grep -o '[a-z]*$'; }
[[ "$(press)" == 'The office has the number pad.' && "$(locked)" == on ]] || fail 'Super+N does not give the number pad to the office'
[[ "$(press)" == 'The program in front has the number pad.' && "$(locked)" == off ]] || fail 'Super+N does not give the number pad back'
rm "$work/on"
[[ "$(press)" == 'The number pad types numbers.' ]] || fail 'Super+N speaks of an office that is not there'
before="$(wc -l <"$work/said")"
PATH="$work/bin:$PATH" num-lock on; [[ "$(locked)" == on ]] || fail 'num-lock on switched it off'
xdotool key Num_Lock; PATH="$work/bin:$PATH" num-lock on
[[ "$(locked)" == on && "$(wc -l <"$work/said")" == "$before" ]] || fail 'num-lock on does not put it on quietly'
pass 'Super+N switches Num Lock and says who has the number pad'
