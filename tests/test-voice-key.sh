#!/usr/bin/env bash
set -euo pipefail
# voice-key on a hidden X server: 5 and 6 tapped or held with Num Lock on record and type; with Num Lock off the key is the program's.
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
five="$(xmodmap -pke | awk '/ KP_5( |$)/{print $2; exit}')"
six="$(xmodmap -pke | awk '/ KP_6( |$)/{print $2; exit}')"
lock="$(xmodmap -pke | awk '/ Num_Lock( |$)/{print $2; exit}')"
# The key goes down and is up again after $2 seconds; then $3 seconds of nothing.
press() { xdotool keydown "$1" sleep "$2" keyup "$1"; sleep "$3"; }
tap() { press "$1" 0.05 "${2:-0.6}"; }
did() { [[ "$(xargs <"$work/calls")" == "$1" ]] || fail "$2 did: $(xargs <"$work/calls")"; }
new() { sleep 0.4; : >"$work/calls"; }
press "$six" 0.6 0.5; did '' 'a key with Num Lock off'
xdotool key "$lock"; sleep 0.2
new; press "$six" 0.7 0.1; did 'start meant' 'the moment after letting go'; sleep 0.5; did 'start meant stop good' 'holding 6'
new; press "$five" 0.7 0.6; did 'start meant send good' 'holding 5'
new; tap "$six"; did 'start meant free' 'one tap'; tap "$six"; did 'start meant free stop good' 'a tap, and one more'
new; tap "$six"; tap "$five"; did 'start meant free send good' 'begun on 6, ended on 5'
new; press "$five" 0.7 0.1; tap "$five" 0.8; did 'start meant free' 'a hold and a quick tap'; tap "$five"; did 'start meant free send good' 'and the tap that ends it'
new; tap "$six"; xdotool keydown "$five" sleep 0.9; did 'start meant free' 'a key held while it records'
xdotool keyup "$five"; sleep 0.6; did 'start meant free send good' 'letting that one go'
new; tap "$six"; press "$six" 0.7 0.1; tap "$six" 0.8; did 'start meant free free' 'a hold while it records, and a quick tap'; tap "$six"; did 'start meant free free stop good' 'and the tap that ends it'
new; press "$six" 0.7 0.1; press "$six" 0.7 0.6; did 'start meant stop good' 'two holds, one soon after the other'
new; tap "$six" 0.1; tap "$six" 0.7; did 'start meant free' 'two quick taps'; tap "$six" 0.1; tap "$six" 0.7; did 'start meant free stop good' 'two quick taps to end it'
nine="$(xmodmap -pke | awk '/ KP_9( |$)/{print $2; exit}')"
new; xdotool keydown "$five" sleep 0.8 key "$nine"; sleep 0.2; did 'start meant cancel' '9 with the key held'; xdotool keyup "$five"; sleep 0.6; did 'start meant cancel' 'letting go after 9'
new; tap "$six"; press "$nine" 0.8 0.3; did 'start meant free cancel' '9 with nothing held'; new; tap "$six"; tap "$six"; did 'start meant free stop good' 'the recording after that'
new; press "$five" 0.7 0.1; press "$nine" 0.05 0.6; did 'start meant cancel' '9 just after letting go'; new; press "$nine" 0.05 0.3; did '' '9 with nothing recording'
new; xdotool key Caps_Lock; press "$six" 0.7 0.6; did 'start meant stop good' 'holding 6 with Caps Lock on'; xdotool key Caps_Lock
! XDG_RUNTIME_DIR="$work" "$work/bin/voice-key" 2>/dev/null || fail 'a second one ran beside the first'
xdotool key "$lock"; sleep 2.6; locked() { xset q | grep -o 'Num Lock: *[a-z]*' | grep -o '[a-z]*$'; }
[[ "$(locked)" == off ]] || fail 'put Num Lock on where nobody asked to keep it'
HOME="$work" XDG_RUNTIME_DIR="$work" "$ROOT/dotfiles/local-bin/num-lock" keep >/dev/null; sleep 2.6
[[ "$(locked)" == on ]] || fail 'num-lock keep does not keep it on'
: >"$work/num-lock.off"; xdotool key "$lock"; sleep 2.6; [[ "$(locked)" == off ]] || fail 'Num Lock switched off by hand was put on again'
printf 'ok - 5 and 6 on the number pad, tapped or held with Num Lock on, record and type, 5 sends, and 9 throws away\n'
