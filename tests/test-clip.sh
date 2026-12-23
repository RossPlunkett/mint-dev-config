#!/usr/bin/env bash
# clip, whole, with stand-ins for ssh, tailscale and loginctl. The other machines are folders here. First with a stand-in
# for xclip, then with the real one on X displays of this test's own (Xvfb): never the clipboard in use.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
pids=()
trap 'for p in "${pids[@]}"; do kill "$p" 2>/dev/null || true; done; rm -rf "${work:?}"' EXIT
fail() { printf 'not ok - %s\n' "$1" >&2; exit 1; }
pass() { printf 'ok - %s\n' "$1"; }
unset DISPLAY XAUTHORITY WAYLAND_DISPLAY
real="$PATH"
export work PATH="$work/bin:$PATH" HOME="$work/home"
mkdir -p "$work/bin" "$HOME" "$work/boards"
log="$work/arguments"; : >"$log"

cat >"$work/bin/tailscale" <<'S'
#!/bin/sh
printf 'tailscale %s\n' "$*" >>"$work/arguments"
cat "$work/status"
S
# As the real one, it ends only when nothing holds its output or its errors any more.
cat >"$work/bin/ssh" <<'S'
#!/bin/bash
printf 'ssh %s\n' "$*" >>"$work/arguments"
name="${@: -2:1}" command="${@: -1}" path="$work/bin:/usr/bin:/bin"
[[ "${@: -3:1}" == -- && " $* " == *' BatchMode=yes '* && " $* " == *' ConnectTimeout='* ]] || exit 255
# The machine at that address shows its key; ssh takes it only when Tailscale vouches for it under that name, as ssh does.
for a; do case "$a" in HostName=*) at="${a#*=}" ;; HostKeyAlias=*) alias="${a#*=}" ;; KnownHostsCommand=*) known="${a#*=}" ;; StrictHostKeyChecking=*) strict="${a#*=}" ;; esac; done
[[ ! -e "$work/$name/impostor" ]] || at=impostor
[[ "${strict:-}" == yes && -n "${known:-}" ]] && eval "${known//%H/$alias}" | grep -qxF "$alias ssh-ed25519 KEY-${at:-}" ||
    { echo 'Host key verification failed.' >&2; exit 255; }
[[ ! -e "$work/$name/refuses" ]] || { printf 'Permission denied\033]0;x\007 (publickey).\n' >&2; exit 255; }
[[ ! -e "$work/$name/waits" ]] || sleep 2
# Tailscale SSH in check mode: a banner with where to confirm, which ssh shows only from LogLevel INFO on; then it waits for that.
if [[ -e "$work/$name/checks" ]]; then
    [[ " $* " =~ \ LogLevel=(QUIET|FATAL|ERROR)\  ]] || printf '# Tailscale SSH requires an additional check.\n# To authenticate, visit: https://login.tailscale.com/a/l1234\n' >&2
    while [[ ! -e "$work/$name/confirmed" ]]; do sleep 0.1; done
fi
[[ ! -e "$work/$name/noisy" ]] || head -c 30000000 /dev/zero >&2
[[ ! -e "$work/$name/bin" ]] || path="$work/$name/bin"
echo 'a greeting from its bashrc'
set -o pipefail
{ /usr/bin/env -i work="$work" HOME="$work/$name" PATH="$path" CLIP_PROC="$work/$name/proc" MACHINE="$name" /bin/sh -c "$command" 2>&1 1>&3 | cat >&2; } 3>&1 |
    if [[ -e "$work/$name/breaks" ]]; then head -c 90; else cat; fi
S
cat >"$work/bin/loginctl" <<'S'
#!/bin/sh
case "$1" in
    show-user) cat "$work/${MACHINE:-here}/sessions" 2>/dev/null ;;
    show-session) printf 'Display=%s\nClass=user\nState=active\n' "$2" ;;
esac
S
# A clipboard is a folder with one file, named after its target.
cat >"$work/bin/xclip" <<'S'
#!/bin/bash
printf 'xclip %s\n' "$*" >>"$work/arguments"
[[ "$1 $2" == '-selection clipboard' && "$4" == -t ]] || exit 9
board="${work:?}/boards/${DISPLAY:?}" file="${5//\//_}"
[[ -d "$board" ]] || { echo "Error: Can't open display: $DISPLAY" >&2; exit 1; }
[[ -z "${XAUTHORITY:-}" ]] || printf '%s\n' "$XAUTHORITY" >"$board.key"
if [[ "$3" == -i ]]; then find "$board" -type f -delete; cat >"$board/$file"; exit; fi
if [[ "$5" == TARGETS && -n "$(ls "$board")" ]]; then echo TARGETS; ls "$board" | sed 's,^\(text\|image\)_,\1/,'; exit; fi
[[ -e "$board/$file" ]] || { echo "Error: target $5 not available" >&2; exit 1; }
cat "$board/$file"
S
chmod +x "$work/bin/"*

# machine <name> <display>: on, with somebody logged in there: a program of that desktop, and one on another display.
machine() {
    mkdir -p "$work/$1/proc/100" "$work/$1/proc/90" "$work/boards/$2"
    printf '%s\n' "$2" >"$work/$1/sessions"; : >"$work/$1/key"
    printf 'DISPLAY=:99\0' >"$work/$1/proc/90/environ"; echo xterm >"$work/$1/proc/90/comm"
    printf 'A=b\0DISPLAY=%s.0\0XAUTHORITY=%s\0' "$2" "$work/$1/key" >"$work/$1/proc/100/environ"; echo bspwm >"$work/$1/proc/100/comm"
}
machine oak :41; machine elm :42; mkdir -p "$work/fir/proc" "$work/boards/:40"
python3 - >"$work/status" <<'P'
import json
peer = lambda n, ip, on=True, user=1, os="linux": {"DNSName": f"{n}.example.ts.net.", "TailscaleIPs": [ip], "Online": on, "UserID": user, "OS": os,
                                                    "sshHostKeys": [f"ssh-ed25519 KEY-{ip}"]}
print(json.dumps({"BackendState": "Running", "MagicDNSSuffix": "example.ts.net", "Self": peer("desk", "100.64.0.1"), "Peer": {str(i): p for i, p in enumerate([
    peer("oak", "100.64.0.2"), peer("elm", "100.64.0.3"), peer("fir", "100.64.0.4"), peer("ash", "100.64.0.5", False),
    peer("phone", "100.64.0.6", os="android"), peer("stranger", "100.64.0.7", user=2), peer("-oProxyCommand=x", "100.64.0.8"),
    # Shared in from somebody else's tailnet, with a name of yours.
    {**peer("oak", "100.64.0.9", user=3), "DNSName": "oak.elsewhere.ts.net.", "Tags": ["tag:office"]}])}}))
P
clip() { DISPLAY="${here-:40}" timeout 30 "$ROOT/dotfiles/local-bin/clip" "$@"; }
text="$work/text" png="$work/png" got="$work/got"
printf 'SECRET "one" '\''two'\'' $HOME `id` \\n %%s\n\ttäb – 日本 🙂\n\n\n' >"$text"
{ printf '\211PNG\r\n\032\n'; head -c 300000 /dev/urandom; } >"$png"
board() { printf '%s/boards/%s/%s' "$work" "$1" "$2"; }
# holds <display> [<target> <file>]: what is on that clipboard now; nothing without a file.
holds() { find "${work:?}/boards/${1:?}" -type f -delete; [[ -z "${2:-}" ]] || cp "$3" "$(board "$1" "$2")"; }
same() { cmp -s "$1" "$2" || fail "$3"; }

out="$(clip </dev/null)"
[[ "$out" == *'This machine is desk.'* && "$out" == *'oak: ready'* && "$out" == *'fir: nobody is logged in'* && "$out" == *'ash: it is off'* && "$out" == *'clip to <name>'* ]] || fail "clip alone says: $out"
[[ "$out" != *phone* && "$out" != *stranger* && "$out" != *Proxy* ]] || fail 'clip shows machines that are not yours'
pass 'clip alone says which machines can be reached, and how to use it'

holds :40 UTF8_STRING "$text"
clip to oak </dev/null >"$got"; same "$text" "$(board :41 UTF8_STRING)" 'text changed on its way to another machine'
grep -qx "$work/oak/key" "$work/boards/:41.key" || fail 'not the key of the desktop there'
[[ ! -e "$(board :42 UTF8_STRING)" ]] || fail 'a machine that was not named got it'
holds :40; clip from oak </dev/null >"$got"; same "$text" "$(board :40 UTF8_STRING)" 'text changed on its way here'
! grep -q SECRET "$got" || fail 'clip from shows the content'
holds :40; clip from oak --print </dev/null >"$got"; same "$text" "$got" '--print changes the text'
[[ -z "$(ls "$work/boards/:40")" ]] || fail '--print changed the clipboard here'
clip to elm <"$text" >/dev/null; same "$text" "$(board :42 UTF8_STRING)" 'text from a file changed'
holds :41; holds :42; cat "$text" | clip to elm oak >/dev/null; same "$text" "$(board :42 UTF8_STRING)" 'piped text changed'; same "$text" "$(board :41 UTF8_STRING)" 'piped text changed'
printf 'caf\351' >"$work/latin"; holds :41 STRING "$work/latin"; [[ "$(clip from oak --print)" == café ]] || fail 'old text not turned into UTF-8'
pass 'text goes both ways, byte for byte, from the clipboard and from a pipe'

holds :40 image_png "$png"
clip to oak elm </dev/null >/dev/null; same "$png" "$(board :41 image_png)" 'the image changed'; same "$png" "$(board :42 image_png)" 'the image changed'
holds :40; clip from elm </dev/null >/dev/null; same "$png" "$(board :40 image_png)" 'the image changed on its way here'
clip from elm --print >"$got"; same "$png" "$got" '--print changes the image'
holds :41; clip to oak <"$png" >/dev/null; same "$png" "$(board :41 image_png)" 'a piped image is not that image there'
pass 'images go both ways'

boards() { (cd "$work/boards"; find . -type f ! -name '*.key' -exec sha1sum {} + | sort); }
# refused <what clip says> <command ...>: it fails, says so, and no clipboard changes.
refused() {
    local want="$1" before; shift
    before="$(boards)"
    if "$@" >"$got" 2>&1; then fail "went through, not refused with \"$want\": $* ($(head -c 300 "$got"))"; fi
    grep -qF -- "$want" "$got" || fail "$* says: $(cat "$got")"
    [[ "$before" == "$(boards)" ]] || fail "$* changed a clipboard"
}
holds :41 UTF8_STRING "$text"; holds :40
refused 'clipboard is empty' clip to oak </dev/null
refused 'piped in is empty' clip to oak < <(:)
holds :40 UTF8_STRING "$text"; holds :42
refused 'elm: its clipboard is empty' clip from elm </dev/null
holds :42 text_uri-list "$text"; refused 'not text or a PNG image' clip from elm </dev/null
refused 'not text or a PNG image' clip to oak < <(printf '\377\000\001')
head -c 20000001 /dev/zero | tr '\0' a >"$work/big"
refused 'more than 20 MB' clip to oak <"$work/big"
holds :42 UTF8_STRING "$work/big"; refused 'more than 20 MB' clip from elm </dev/null
holds :42 UTF8_STRING "$text"; : >"$work/elm/breaks"; refused 'broke halfway' clip from elm </dev/null; rm "$work/elm/breaks"
holds :42 UTF8_STRING "$text"; : >"$work/elm/noisy"; (ulimit -f 20000; clip from elm --print >"$got" 2>/dev/null) || fail 'what a machine says on its errors fills this one'
same "$text" "$got" 'a noisy machine'; rm "$work/elm/noisy"
holds :42; rmdir "$work/boards/:42"; refused 'does not let clip in' clip from elm </dev/null; mkdir "$work/boards/:42"
pass 'when the source is empty, too big, broken or of another kind, no clipboard changes'

refused 'fir: nobody is logged in' clip from fir </dev/null
refused 'fir: nobody is logged in' clip to fir </dev/null
refused 'ash: it is off' clip from ash </dev/null
: >"$work/elm/refuses"; refused 'elm: ssh does not get in: Permission denied (publickey).' clip to elm </dev/null; rm "$work/elm/refuses"
: >"$work/elm/impostor"; refused 'elm: ssh does not get in: Host key verification failed.' clip to elm </dev/null; rm "$work/elm/impostor"
mkdir "$work/elm/bin"; ln -s /usr/bin/python3 "$work/elm/bin/python3"
refused 'elm: xclip is missing' clip to elm </dev/null; mv "$work/elm/bin" "$work/elm/no-bin"
holds :41; holds :42
if clip to oak ash elm </dev/null >"$got" 2>"$got.err"; then fail 'one machine that is off is not told by the exit status'; fi
[[ "$(cat "$got.err")" == 'ash: it is off'* ]] || fail "one off: $(cat "$got.err")"
same "$text" "$(board :41 UTF8_STRING)" 'one that is off kept it from the others'; same "$text" "$(board :42 UTF8_STRING)" 'one that is off kept it from the others'
touch "$work/oak/waits" "$work/elm/waits" "$work/fir/waits"; SECONDS=0
if clip to all </dev/null >"$got" 2>&1; then fail 'all: one without a desktop is not told by the exit status'; fi
((SECONDS < 5)) || fail 'one after the other'
grep -q '^oak: the text is on' "$got" && grep -q '^elm: the text is on' "$got" && grep -q '^fir: nobody' "$got" || fail "all: $(cat "$got")"
rm "$work/oak/waits" "$work/elm/waits" "$work/fir/waits"
holds :42; : >"$work/elm/checks"; clip to elm </dev/null >"$got" 2>"$got.err" & asking=$!
for _ in $(seq 100); do grep -q 'login.tailscale.com/a/l1234' "$got.err" && break; sleep 0.1; done
grep -q '^clip: elm: .*https://login.tailscale.com/a/l1234$' "$got.err" || fail "Tailscale's check is not shown while it waits: $(cat "$got.err")"
: >"$work/elm/confirmed"; wait "$asking" || fail "confirmed in Tailscale, and still: $(cat "$got.err")"
same "$text" "$(board :42 UTF8_STRING)" 'after the check'; rm "$work/elm/checks" "$work/elm/confirmed"
pass 'a machine that is off, closed, without a desktop or without xclip is named, and the others get it'

before="$(grep -c '^ssh' "$log")"
for name in birch phone stranger -oProxyCommand=x --print 'oak;id' '$(id)' ../oak desk; do
    code=0; clip to "$name" </dev/null >"$got" 2>&1 || code=$?; ((code == 2)) || fail "clip to $name: $code $(cat "$got")"
done
for words in 'from oak elm' 'oak' 'to' 'from' 'from all' 'to all oak' 'to oak birch'; do
    code=0; clip $words </dev/null >"$got" 2>&1 || code=$?; ((code == 2)) || fail "clip $words: $code $(cat "$got")"
done
[[ "$(grep -c '^ssh' "$log")" == "$before" ]] || fail 'ssh was asked for a name that is not known'
pass 'unknown names, machines that are not yours and names like options never reach ssh'

# Without a word from loginctl the desktop's own programs tell. Here, in a terminal without DISPLAY, the same.
: >"$work/oak/sessions"; clip from oak --print >"$got"; same "$text" "$got" 'the desktop there is not found by its programs'
holds :41; mkdir -p "$work/proc-here/7"; export CLIP_PROC="$work/proc-here"
here='' refused 'nobody is logged in' clip to oak </dev/null
printf 'DISPLAY=:40\0' >"$work/proc-here/7/environ"; echo i3 >"$work/proc-here/7/comm"
here='' clip to oak </dev/null >/dev/null; same "$text" "$(board :41 UTF8_STRING)" 'the desktop here is not found by its programs'
pass 'the desktop is found by its session, else by its programs'

! grep -q 'SECRET\|日本' "$log" || fail 'the content was in a command line'
pass 'the content is never in a command line'

for command in Xvfb xclip; do
    PATH="$real" command -v "$command" >/dev/null || { printf 'skip - the real xclip needs %s\n' "$command"; exit 0; }
done
rm "$work/bin/xclip"
display() {
    Xvfb -displayfd 3 -screen 0 640x480x24 -noreset -nolisten tcp 3>"$work/display" >/dev/null 2>&1 &
    pids+=($!)
    for _ in $(seq 50); do [[ -s "$work/display" ]] && break; sleep 0.1; done
    shown=":$(cat "$work/display")"; rm "$work/display"
    [[ "$shown" != : && "$shown" != :0 ]] || fail 'no X display of its own'
}
display; here="$shown"; display; machine oak "$shown"; rm "$work/oak/key"
refused 'clipboard is empty' clip to oak </dev/null
clip to oak <"$text" >/dev/null; clip from oak --print >"$got"; same "$text" "$got" 'xclip there does not hold the text'
clip from oak </dev/null >/dev/null; DISPLAY="$here" xclip -selection clipboard -o -t UTF8_STRING >"$got"; same "$text" "$got" 'xclip here does not hold the text'
clip to oak <"$png" >/dev/null; clip from oak </dev/null >/dev/null; clip from oak --print >"$got"; same "$png" "$got" 'xclip there does not hold the image'
DISPLAY="$here" xclip -selection clipboard -o -t image/png >"$got"; same "$png" "$got" 'xclip here does not hold the image'
pass 'the real xclip keeps text and images after ssh has ended'
