#!/usr/bin/env bash
# voice-type's word to the programs that speak: a short tap is told, a dropped recording too. No microphone, no service.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"; work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
fail() { printf 'not ok - %s\n' "$1" >&2; exit 1; }
mkdir -p "$work/bin" "$work/run"; for c in notify-send curl paplay pw-record; do printf '#!/bin/sh\nexit 0\n' >"$work/bin/$c"; chmod +x "$work/bin/$c"; done
export HOME="$work" PATH="$work/bin:$PATH" XDG_RUNTIME_DIR="$work/run"
"$ROOT/dotfiles/local-bin/voice-type" stop; [[ ! -e "$work/run/voice-type/tapped" ]] || fail 'the end of a recording counts as a tap'
"$ROOT/dotfiles/local-bin/voice-type" cancel; [[ -e "$work/run/voice-type/tapped" ]] || fail 'a short tap is not told'
printf 'ok - a short tap on the key is told to whoever speaks\n'
