#!/usr/bin/env bash
set -euo pipefail
# voice-typist on a hidden X server: every letter reaches the window, also while the next dictation's key is held.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail() { printf 'not ok - %s\n' "$1" >&2; exit 1; }
if ! command -v Xvfb >/dev/null || ! command -v xdotool >/dev/null || ! /usr/bin/python3 -c 'import Xlib' 2>/dev/null; then
    printf 'skip - voice-typist: needs Xvfb, xdotool and python3-xlib\n'; exit 0
fi
work="$(mktemp -d)"; pids=()
trap 'for p in "${pids[@]}"; do kill "$p" 2>/dev/null || true; done; rm -rf "$work"' EXIT
mkdir "$work/bin"; cp "$ROOT/dotfiles/local-bin/voice-key" "$work/bin/"; printf '#!/bin/sh\nexit 0\n' >"$work/bin/voice-type"; chmod +x "$work/bin/voice-type"
exec 9>"$work/number"; Xvfb -displayfd 9 -screen 0 320x240x24 -nolisten tcp >/dev/null 2>&1 & pids+=($!)
for _ in {1..50}; do [[ -s "$work/number" ]] && break; sleep 0.1; done
[[ -s "$work/number" ]] || fail 'no hidden X server'
export DISPLAY=":$(cat "$work/number")"
# The window in front: writes down what is typed into it.
/usr/bin/python3 - "$work/got" <<'PY' & pids+=($!)
import sys
from Xlib import X, XK, display
d = display.Display(); w = d.screen().root.create_window(0, 0, 99, 99, 0, X.CopyFromParent, event_mask=X.KeyPressMask | X.ExposureMask)
w.map(); d.sync(); out = open(sys.argv[1], 'w')
while True:
    e = d.next_event()
    if e.type == X.Expose:
        w.set_input_focus(X.RevertToParent, X.CurrentTime); d.sync(); out.write('^'); out.flush()
    elif e.type == X.MappingNotify:
        d.refresh_keyboard_mapping(e)
    elif e.type == X.KeyPress:
        plain = d.keycode_to_keysym(e.detail, 0)
        sym = d.keycode_to_keysym(e.detail, int(bool(e.state & X.ShiftMask) != bool(e.state & X.LockMask and chr(plain & 255).isalpha())))
        if sym == XK.XK_Return: out.write('\n')
        elif sym >= 0x1000100: out.write(chr(sym - 0x1000000))
        elif 32 <= sym < 256: out.write(chr(sym))
        out.flush()
PY
for _ in {1..50}; do [[ -s "$work/got" ]] && break; sleep 0.1; done
xdotool key Num_Lock
HOME="$work" XDG_RUNTIME_DIR="$work" "$work/bin/voice-key" & pids+=($!)
sleep 0.7
eight="$(xmodmap -pke | awk '/ KP_8( |$)/{print $2; exit}')"
typist() { printf '%s' "$1" | "$ROOT/dotfiles/local-bin/voice-typist" "${@:2}"; }
got() { sleep 0.3; tr -d '^' <"$work/got"; }
text="$(for i in {1..60}; do printf 'Word %d, "Yes" & no (50%%)? ' "$i"; done)"
typist "$text"; [[ "$(got)" == "$text" ]] || fail "typed: $(got | head -c 200)"
before="$(wc -c <"$work/got")"
# The key goes down in the middle of it, twice, and stays down for a while.
typist "$text" --enter & t=$!
for _ in 1 2; do sleep 0.4; xdotool keydown "$eight"; sleep 0.8; xdotool keyup "$eight"; done
wait "$t"; sleep 0.3
[[ "$(tail -c "+$((before + 1))" "$work/got")" == "$text" ]] || fail "letters were lost while the key was held: $(( ${#text} + 1 - $(wc -c <"$work/got") + before )) of ${#text}"
before="$(wc -c <"$work/got")"; xdotool keydown Shift_L; typist 'quiet' & t=$!; sleep 0.4
[[ "$(wc -c <"$work/got")" == "$before" ]] || fail 'typed while Shift was held'
xdotool keyup Shift_L; wait "$t"; xdotool key Caps_Lock; typist 'Ab'; xdotool key Caps_Lock; typist 'café – ok'; sleep 0.3
[[ "$(tail -c "+$((before + 1))" "$work/got")" == *'quietAb'*'caf'*' ok' ]] || fail "Shift, Caps Lock or a rare letter: $(tail -c "+$((before + 1))" "$work/got")"
if [[ -n "${SHOW_OLD:-}" ]]; then
    before="$(wc -c <"$work/got")"; printf '%s' "$text" | xdotool type --clearmodifiers --delay 4 --file - & t=$!
    sleep 0.4; xdotool keydown "$eight"; sleep 0.8; xdotool keyup "$eight"; wait "$t"; sleep 0.3
    printf 'xdotool alone lost %d of %d letters\n' "$(( ${#text} - $(wc -c <"$work/got") + before ))" "${#text}"
fi
printf 'ok - every letter reaches the window, also while the next dictation is begun\n'
