#!/usr/bin/env bash
# voice-type's word to the programs that speak: a short tap is told, a dropped recording too. No microphone, no service.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"; work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
fail() { printf 'not ok - %s\n' "$1" >&2; exit 1; }
mkdir -p "$work/bin" "$work/run"; for c in notify-send curl paplay pw-record; do printf '#!/bin/sh\nexit 0\n' >"$work/bin/$c"; chmod +x "$work/bin/$c"; done
printf '#!/bin/sh\nexit 3\n' >"$work/bin/typist"; chmod +x "$work/bin/typist"
export VOICE_TYPE_TYPIST="$work/bin/typist" HOME="$work" PATH="$work/bin:$PATH" XDG_RUNTIME_DIR="$work/run"
"$ROOT/dotfiles/local-bin/voice-type" stop; [[ ! -e "$work/run/voice-type/tapped" ]] || fail 'the end of a recording counts as a tap'
"$ROOT/dotfiles/local-bin/voice-type" cancel; [[ -e "$work/run/voice-type/tapped" ]] || fail 'a short tap is not told'
printf 'ok - a short tap on the key is told to whoever speaks\n'
# The voice the answers are wanted in goes where the office reads it; a voice-key from before says none, which leaves no word.
answers="$work/run/voice-type/answers"
mkdir "$work/real"; cp /bin/sleep "$work/real/pw-record"
ended() { "$work/real/pw-record" 5 & printf '%s' "$!" >"$work/run/voice-type/pid"; sleep 0.1; : >"$work/run/voice-type/said.wav"; "$ROOT/dotfiles/local-bin/voice-type" "$@" >/dev/null 2>&1; }
ended stop; [[ ! -e "$answers" ]] || fail 'no word, yet a choice was written'
ended stop fast; [[ "$(cat "$answers")" == fast ]] || fail 'the robot voice is not asked for'
ended send good; [[ "$(cat "$answers")" == good ]] || fail 'the good voice is not back'
printf 'ok - the key says which voice answers\n'
# One desk: `start` says nothing until voice-key says it is meant, which it does at once; a toggle does too, by the recorder's process.
printf '#!/bin/sh\necho "$*" >>"%s/desk"\n' "$work" >"$work/bin/one-desk"; chmod +x "$work/bin/one-desk"
ln -sf /bin/sleep "$work/bin/rec"; printf '#!/bin/sh\nexec "%s/bin/pw-record" 30\n' "$work" >"$work/bin/start-rec"
rm "$work/bin/pw-record"; cp /bin/sleep "$work/pw-record.bin"; printf '#!/bin/sh\nexec "%s/pw-record.bin" 5\n' "$work" >"$work/bin/pw-record"; chmod +x "$work/bin/pw-record"
said() { sleep 0.3; [[ "$(sed 's/--while [0-9]*/--while PID/' "$work/desk" 2>/dev/null | xargs)" == "$1" ]] || fail "$2: $(cat "$work/desk" 2>/dev/null)"; rm -f "$work/desk"; }
"$ROOT/dotfiles/local-bin/voice-type" start; said '' 'a tap quiets'
"$ROOT/dotfiles/local-bin/voice-type" cancel; rm -f "$work/desk"
"$ROOT/dotfiles/local-bin/voice-type" toggle; said 'talking voice-type --while PID' 'a toggle does not quiet'
kill "$(cat "$work/run/voice-type/pid")" 2>/dev/null || true; rm -f "$work/run/voice-type/pid"
printf 'ok - dictation quiets your computers when it is meant\n'
