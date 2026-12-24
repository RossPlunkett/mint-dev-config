#!/usr/bin/env bash
set -euo pipefail
# voice-key on a hidden X server: 7 held with Num Lock on records, letting go types; with Num Lock off the key is the program's.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail() { printf 'not ok - %s\n' "$1" >&2; exit 1; }
if ! command -v Xvfb >/dev/null || ! command -v xdotool >/dev/null || ! /usr/bin/python3 -c 'import Xlib' 2>/dev/null; then
    printf 'skip - voice-key: needs Xvfb, xdotool and python3-xlib\n'; exit 0
fi
work="$(mktemp -d)"; server='' key=''
trap '[[ -z "$key" ]] || kill $key 2>/dev/null || true; [[ -z "$server" ]] || kill $server 2>/dev/null || true; rm -rf "$work"' EXIT
mkdir "$work/bin"
cp "$ROOT/dotfiles/local-bin/voice-key" "$work/bin/voice-key"
printf '#!/bin/sh\necho "$@" >>"%s/calls"\n' "$work" >"$work/bin/voice-type"; chmod +x "$work/bin/voice-type"; : >"$work/calls"
exec 9>"$work/number"; Xvfb -displayfd 9 -screen 0 320x240x24 -nolisten tcp >/dev/null 2>&1 & server=$!
for _ in {1..50}; do [[ -s "$work/number" ]] && break; sleep 0.1; done
[[ -s "$work/number" ]] || fail 'no hidden X server'
export DISPLAY=":$(cat "$work/number")"
HOME="$work" XDG_RUNTIME_DIR="$work" "$work/bin/voice-key" & key=$!
sleep 0.7
code="$(xmodmap -pke | awk '/ KP_7( |$)/{print $2; exit}')"
eight="$(xmodmap -pke | awk '/ KP_8( |$)/{print $2; exit}')"
five="$(xmodmap -pke | awk '/ KP_5( |$)/{print $2; exit}')"
six="$(xmodmap -pke | awk '/ KP_6( |$)/{print $2; exit}')"
lock="$(xmodmap -pke | awk '/ Num_Lock( |$)/{print $2; exit}')"
hold() { xdotool keydown "${2:-$code}" sleep "$1" keyup "${2:-$code}"; sleep 0.3; }
hold 0.5; [[ ! -s "$work/calls" ]] || fail 'took the key with Num Lock off'
xdotool key "$lock"; sleep 0.2
hold 0.9; [[ "$(xargs <"$work/calls")" == 'start meant stop good' ]] || fail "holding 7 did: $(xargs <"$work/calls")"
: >"$work/calls"; hold 0.5 "$eight"; [[ "$(xargs <"$work/calls")" == 'start meant send good' ]] || fail "holding 8 did: $(xargs <"$work/calls")"
: >"$work/calls"; hold 0.5 "$five"; [[ "$(xargs <"$work/calls")" == 'start meant stop fast' ]] || fail "holding 5 did: $(xargs <"$work/calls")"
: >"$work/calls"; hold 0.5 "$six"; [[ "$(xargs <"$work/calls")" == 'start meant send fast' ]] || fail "holding 6 did: $(xargs <"$work/calls")"
: >"$work/calls"; hold 0.05; [[ "$(xargs <"$work/calls")" == 'start cancel' ]] || fail "a slip did: $(xargs <"$work/calls")"
: >"$work/calls"; xdotool key Caps_Lock; hold 0.5; [[ "$(xargs <"$work/calls")" == 'start meant stop good' ]] || fail 'Caps Lock got in the way'
! XDG_RUNTIME_DIR="$work" "$work/bin/voice-key" 2>/dev/null || fail 'a second one ran beside the first'
# Two taps record with nothing held; then what each order of taps does.
did() { [[ "$(xargs <"$work/calls")" == "$1" ]] || fail "$2 did: $(xargs <"$work/calls")"; }
free() { : >"$work/calls"; xdotool key "$code" sleep 0.1 key "$code"; sleep 0.6; did 'start meant free' 'two taps'; }
free; xdotool key "$code"; sleep 0.8; did 'start meant free' 'one tap while it records'
xdotool keydown "$eight" sleep 0.8 keyup "$eight"; sleep 0.8; did 'start meant free' 'one long press while it records'
xdotool key "$code" sleep 0.1 key "$code"; sleep 0.8; did 'start meant free stop good' '7 twice'
free; xdotool key "$eight" sleep 0.1 key "$eight"; sleep 0.8; did 'start meant free send good' '8 twice'
free; xdotool key "$code" sleep 0.08 key "$code" sleep 0.08 key "$code"; sleep 0.8; did 'start meant free send good' '7 three times'
free; xdotool key "$code" sleep 0.1 keydown "$code" sleep 0.8; did 'start meant free send good' '7 twice, the second held'; xdotool keyup "$code"; sleep 0.5; did 'start meant free send good' 'letting go after it'
free; xdotool key "$code" sleep 0.7 key "$code"; sleep 0.8; did 'start meant free' 'two slow taps'; xdotool key "$code" sleep 0.1 key "$eight"; sleep 0.8; did 'start meant free' 'a tap on each key'
xdotool key "$eight" sleep 0.1 key "$eight" sleep 0.08 key "$eight"; sleep 0.8; did 'start meant free send good' '8 three times'
free; xdotool key "$code"; sleep 0.1; xdotool key "$eight" sleep 0.1 key "$eight"; sleep 0.8; did 'start meant free send good' 'ended on 8'
: >"$work/calls"; xdotool key "$five" sleep 0.1 key "$five"; sleep 0.6; xdotool key "$six" sleep 0.1 key "$six"; sleep 0.8; did 'start meant free send fast' '5 twice, then 6 twice'
: >"$work/calls"; hold 0.5; did 'start meant stop good' 'holding 7 afterwards'
xdotool key "$lock"; sleep 2.6; locked() { xset q | grep -o 'Num Lock: *[a-z]*' | grep -o '[a-z]*$'; }
[[ "$(locked)" == off ]] || fail 'put Num Lock on where nobody asked to keep it'
HOME="$work" XDG_RUNTIME_DIR="$work" "$ROOT/dotfiles/local-bin/num-lock" keep >/dev/null; sleep 2.6
[[ "$(locked)" == on ]] || fail 'num-lock keep does not keep it on'
: >"$work/num-lock.off"; xdotool key "$lock"; sleep 2.6; [[ "$(locked)" == off ]] || fail 'Num Lock switched off by hand was put on again'
printf 'ok - 5 to 8 on the number pad, held with Num Lock on, record and type, 6 and 8 send, 5 and 6 ask for the robot voice\n'
