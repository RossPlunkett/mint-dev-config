#!/usr/bin/env bash
# Failure paths of dotfiles/local-bin/agent-office, in scratch directories: it never signals an office
# it did not start from its own install clone, so a running office is never touched here. Then a whole day of one that
# hosts the voices, with stand-ins for systemd, node and curl: no real service is ever asked for.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
prog="$ROOT/dotfiles/local-bin/agent-office"
work="$(mktemp -d)"
trap 'kill $(cat "$work"/on/* 2>/dev/null) 2>/dev/null || true; rm -rf "$work"' EXIT
mkdir -p "$work/bin" "$work/home"
unset "${!AGENT_OFFICE_@}" DISPLAY XAUTHORITY XDG_CONFIG_HOME XDG_STATE_HOME
export HOME="$work/home" PATH="$work/bin:$PATH" WORK="$work" AGENT_OFFICE_MACHINE=x230
stub() { printf '#!/usr/bin/env bash\n%s\n' "$2" >"$work/bin/$1"; chmod +x "$work/bin/$1"; }
# Every unit is a file in $work/on while it runs. The office's holds the process it is. One in $work/activating waits
# to be started again after a crash.
mkdir "$work/on" "$work/activating"
stub systemctl 'echo "$*" >>"$WORK/calls"
shift; [[ "$1" == -q ]] && shift; verb="$1"; shift
for unit in "$@"; do
    case "$verb" in
        start | restart) touch "$WORK/on/$unit"; rm -f "$WORK/old" ;;
        stop) [[ ! -s "$WORK/on/$unit" ]] || kill -TERM "$(cat "$WORK/on/$unit")"; rm -f "$WORK/on/$unit" "$WORK/activating/$unit" ;;
        is-active) [[ ! -e "$WORK/activating/$unit" ]] || { echo activating; exit 3; }
            [[ -e "$WORK/on/$unit" ]] && echo active || { echo inactive; exit 3; } ;;
    esac
done'
fail() { printf 'not ok - %s\n' "$1" >&2; exit 1; }
pass() { printf 'ok - %s\n' "$1"; }

out=$(AGENT_OFFICE_INSTALL_DIR="$work/none" "$prog" stop)
[[ "$out" == 'not running' ]] || fail "stop with nothing installed says: $out"
pass 'stop with nothing installed reports not running'

if AGENT_OFFICE_INSTALL_DIR="$work/none" "$prog" start 2>/dev/null; then fail 'start of an unbuilt install succeeded'; fi
pass 'start refuses an install that is not built'

if AGENT_OFFICE_INSTALL_DIR="$HOME/dev/new-agent-office" "$prog" status 2>/dev/null; then fail 'the development checkout was accepted as an office'; fi
pass 'the development checkout is never run as an office'

if AGENT_OFFICE_MACHINE=nowhere AGENT_OFFICE_INSTALL_DIR="$work/none" "$prog" status 2>/dev/null; then fail 'unknown machine accepted'; fi
pass 'unknown machine without a profile stops'

"$prog" help | grep -q 'stop | exit | quit' || fail 'help lists the stop aliases'
pass 'help lists run/start and exit/quit aliases'

grep -q 'env "${EXTRA_ENV\[@\]}" AGENT_OFFICE_INSTALLED=1 ' "$prog" || fail 'start marks the office as installed'
pass 'start marks the office as installed, so it records its home for office-tasks'

# ---- an office that hosts the voices, under systemd ------------------------------------------------
stub systemd-run 'echo "$*" >>"$WORK/runs"
while (($#)); do
    case "$1" in
        --unit=*) unit="${1#*=}"; shift ;;
        -E) export "${2?}"; shift 2 ;;
        -p) shift 2 ;;
        -*) shift ;;
        *) break ;;
    esac
done
export PATH="$WORK/bin:$PATH"
setsid "$@" >"$WORK/log" 2>&1 </dev/null &
echo $! >"$WORK/on/$unit"'
stub node 'env >"$WORK/env"; echo "$*" >"$WORK/args"; trap "exit 0" TERM; while :; do sleep 0.1; done'
stub curl 'for f in "$WORK"/on/agent-office-masterpad.service; do [[ -e "$f" && -e "$WORK/args" ]]; done'
stub tailscale 'cat "$WORK/tailscale"'
echo '{"BackendState": "NeedsLogin"}' >"$work/tailscale"
export AGENT_OFFICE_MACHINE=masterpad
unit=agent-office-masterpad.service keys=agent-office-voice-keys.service
install="$HOME/agent-office-masterpad" data="$HOME/.agent-office-masterpad"
mkdir -p "$install/dist/server/server" "$data/.agent-office" "$HOME/.config/systemd/user"
touch "$install/dist/server/server/cli.js"
ln -s "$prog" "$work/bin/office"
on() { ls "$work/on" | tr '\n' ' '; }

[[ "$("$prog" machine)" == masterpad ]] || fail 'masterpad is not in the table'
if out=$("$prog" start 2>&1); then fail 'an office on the network started without a password'; fi
[[ "$out" == *'agent-office password'* && ! -e "$work/runs" ]] || fail "start without a password says: $out"
if printf 'long enough\nnot the same\n' | "$prog" password >/dev/null 2>&1; then fail 'two different passwords were taken'; fi
if printf 'short\nshort\n' | "$prog" password >/dev/null 2>&1; then fail 'a short password was taken'; fi
printf ' spaced out \n spaced out \n' | "$prog" password >/dev/null
[[ "$(cat "$data/password")" == ' spaced out ' ]] || fail "the password is not kept as typed: '$(cat "$data/password")'"
printf 'long enough\nlong enough\n' | "$prog" password >/dev/null
[[ "$(cat "$data/password")" == 'long enough' && "$(stat -c %a "$data/password")" == 600 ]] || fail 'the password is not kept for this user alone'
pass 'an office on the network does not start before it has a password of its own'

AGENT_OFFICE_UNLOCKED=1 "$prog" start >/dev/null
[[ "$(on)" == "$unit " ]] || fail "started without voices, there run: $(on)"
[[ "$(cat "$work/args")" == 'bin/agent-office.js --port 5000 --host 127.0.0.1 --no-open' ]] || fail "an office from before Tailscale got: $(cat "$work/args")"
for want in AGENT_OFFICE_ME=masterpad AGENT_OFFICE_MACHINE=masterpad AGENT_OFFICE_INSTALLED=1 AGENT_OFFICE_N8N=off PORT=5000 \
    "AGENT_OFFICE_HOME=$data" "AGENT_OFFICE_PROJECTS=$HOME/office-masterpad/floors" 'AGENT_OFFICE_PASSWORD=long enough'; do
    grep -qxF "$want" "$work/env" || fail "the office runs without $want"
done
! grep -q AGENT_OFFICE_UNLOCKED "$work/env" || fail 'the office runs unlocked'
! grep -q 'long enough' "$work/runs" || fail 'the password is on a command line'
grep -q 'StartLimitBurst=' "$work/runs" || fail 'an office that keeps failing is started again forever'
"$prog" stop >/dev/null
[[ -z "$(on)" ]] || fail "after stop there run: $(on)"
touch "$install/dist/server/server/tailnet-listener.js"
rm "$work/args"
"$prog" start >/dev/null
[[ "$(cat "$work/args")" == *' --host tailnet '* ]] || fail "the office listens elsewhere than here and on Tailscale: $(cat "$work/args")"
"$prog" stop >/dev/null
# x230 needs no password: one unlocked keeps to this machine, as the office itself does without --host.
x230="$HOME/agent-office-x230"
mkdir -p "$x230/dist/server/server" && touch "$x230/dist/server/server/tailnet-listener.js"
AGENT_OFFICE_UNLOCKED=1 AGENT_OFFICE_MACHINE=x230 timeout 2 "$prog" serve >/dev/null 2>&1 || true
[[ "$(cat "$work/args")" == *' --host 127.0.0.1 '* ]] || fail "an unlocked office is open to the tailnet: $(cat "$work/args")"
! grep -q voice "$work/calls" || fail 'an office that hosts no voices touched them'
pass 'the office runs under systemd as masterpad, with its password, never unlocked'

# Between two crashes there is no office process, but systemd is about to start one again.
touch "$work/activating/$unit"
[[ "$("$prog" stop)" != 'not running' && ! -e "$work/activating/$unit" ]] || fail 'an office about to be started again was left to come back after stop'
pass 'stop also stops an office that systemd is about to start again'

printf '{\n  "mode": "host"\n}\n' >"$data/.agent-office/voice.json"
"$prog" start >/dev/null
[[ "$(on)" == "$unit voice-listen.service voice-speak.service " ]] || fail "started with voices, there run: $(on)"
# An older install, or one moved over from another office, put them in startup.
grep -qxF -- '--user disable -q voice-speak.service voice-listen.service' "$work/calls" || fail 'the voices still start at boot'
printf '[Unit]\nConditionPathExists=/another/.agent-office/voice.json\n' >"$HOME/.config/systemd/user/$keys"
[[ "$("$prog" start)" == *'already running'* && "$(wc -l <"$work/runs")" == 3 ]] || fail 'a second office started'
[[ ! -e "$work/on/$keys" && "$("$prog" status)" == *"not this office's"* ]] || fail "another office's number pad was taken"
printf '[Unit]\nConditionPathExists=%s/.agent-office/voice.json\n' "$data" >"$HOME/.config/systemd/user/$keys"
"$prog" restart >/dev/null
[[ "$(on)" == "$unit $keys voice-listen.service voice-speak.service " ]] || fail "with the number pad, there run: $(on)"
[[ "$(office)" == *running*'voices    on'*'speech    on'*'numberpad on'* ]] || fail "status says: $(office)"
: >"$work/calls"
office stop >/dev/null
[[ -z "$(on)" ]] || fail "after stop there run: $(on)"
[[ "$(grep ' stop ' "$work/calls" | tr '\n' ',')" == "--user stop $keys,--user stop $unit,--user stop voice-speak.service voice-listen.service," ]] || fail "stopped in this order: $(cat "$work/calls")"
[[ "$(office)" == *stopped*'voices    off'* ]] || fail "status after stop says: $(office)"
! grep -qE 'enable|WantedBy' "$work/calls" "$work/runs" || fail 'something was put in startup'
pass 'the voices, speech to text and the number pad start and stop with the office that hosts them'

# However the office ends: for good, they go with it; for a crash it is started again from, they stay.
grep -q "ExecStopPost=-$prog ended" "$work/runs" || fail 'nobody hears that the office ended'
all="$keys voice-listen.service voice-speak.service"
for u in $all; do touch "$work/on/$u"; done
touch "$work/activating/$unit"
"$prog" ended wait & waiting=$!
sleep 2.5
[[ "$(on)" == "$all " ]] || fail "after a crash there run: $(on)"
rm "$work/activating/$unit"; touch "$work/on/$unit"
wait "$waiting"
[[ "$(on)" == "$unit $all " ]] || fail "started again, there run: $(on)"
touch "$work/activating/$unit"
"$prog" ended wait & waiting=$!
sleep 1.5
rm "$work/activating/$unit" "$work/on/$unit"
wait "$waiting"
[[ -z "$(on)" ]] || fail "after the last crash there run: $(on)"
pass 'the voices go when the office ends for good, and stay for a crash it is started again from'

# ---- installing the voices: at boot for dictation alone, with the office where one hosts them ---------
for command in ffmpeg setsid; do stub "$command" ''; done
stub nvidia-smi 'exit 1'
stub sleep ''
stub uv 'if [[ $1 == venv ]]; then mkdir -p "$3/bin"; ln -sf /bin/true "$3/bin/python"; else echo "uv $*" >>"$WORK/calls"; fi'
# Downloads are small files here, with sums of their own; the service answers once it runs.
stub curl 'for u; do [[ "${last:-}" != -o ]] || out="$u"; last="$u"; done
if [[ "$u" == */health ]]; then [[ -e "$WORK/on/voice-listen.service" && ! -e "$WORK/mute" ]] && [[ ! -e "$WORK/old" ]] && echo Parakeet
else echo "download $(basename "$u")" >>"$WORK/calls"; [[ ! -e "$WORK/offline" ]] || exit 6; printf file >"$out"; fi'
talk="$work/talk"
mkdir -p "$talk/dotfiles"; cp -r "$ROOT/scripts" "$ROOT/voice" "$talk/"; cp -r "$ROOT/dotfiles/systemd" "$ROOT/dotfiles/applications" "$talk/dotfiles/"
sed -Ei "s/^[0-9a-f]{64} /$(printf file | sha256sum | cut -d' ' -f1) /" "$talk/voice/install-listen.sh"
listen="$HOME/.local/share/voice-listen"
install_voice() { : >"$work/calls"; "$talk/scripts/install-voice.sh"; }
touch "$work/offline"
if out="$(install_voice 2>&1)"; then fail 'it installed without internet'; fi
[[ "$out" == *'no internet, or it broke off'*'run this again'* ]] || fail "without internet it says: $out"
rm "$work/offline"
install_voice >/dev/null
grep -q 'disable voice-listen.service' "$work/calls" && ! grep -q ' enable ' "$work/calls" && [[ -z "$(on)" ]] || fail 'the voices were put in startup beside an office that hosts them'
rm "$data/.agent-office/voice.json"
# Whisper listened before.
mkdir -p "$listen/.venv" "$HOME/.cache/huggingface/hub/models--Systran--faster-whisper-small.en"
install_voice >/dev/null
grep -q ' enable -q voice-listen.service' "$work/calls" && [[ -e "$work/on/voice-listen.service" ]] || fail 'dictation without an office does not start with the machine'
[[ -s "$listen/ears/encoder.int8.onnx" && ! -e "$listen/.venv" && -z "$(ls "$HOME/.cache/huggingface/hub")" ]] || fail 'Whisper is still there, or Parakeet is not'
install_voice >/dev/null
! grep -qE 'download|uv|restart' "$work/calls" || fail "a second run did again: $(cat "$work/calls")"
# Cut off once the new files were in place, before the service was started again: the one running is from before.
touch "$work/old"
install_voice >/dev/null 2>&1 && grep -q restart "$work/calls" || fail 'cut off before the restart, it never starts the new service'
echo older >"$listen/listen-server.py"; touch "$work/mute"
if install_voice >/dev/null 2>&1; then fail 'a service that does not answer was taken for a good one'; fi
[[ "$(cat "$listen/listen-server.py")" == older && "$(grep -c restart "$work/calls")" == 2 ]] || fail 'the service from before is not back'
rm "$work/mute"
pass 'dictation alone starts with the machine; the voices of an office come with it'

# ---- the short name ---------------------------------------------------------------------------------
links="$work/links"
mkdir "$links"
HOME="$links" "$ROOT/install-config.sh" --no-dconf >/dev/null 2>&1
[[ "$(readlink "$links/.local/bin/office")" == "$prog" && "$(readlink "$links/.local/bin/agent-office")" == "$prog" ]] || fail 'office is not agent-office on masterpad'
rm -r "$links"; mkdir "$links"
AGENT_OFFICE_MACHINE=other HOME="$links" "$ROOT/install-config.sh" --no-dconf >/dev/null 2>&1
[[ ! -e "$links/.local/bin/office" && "$(readlink "$links/.local/bin/agent-office")" == "$prog" ]] || fail 'a new machine did not get agent-office'
for command in '' start status; do
    if out="$(AGENT_OFFICE_MACHINE=other HOME="$links" "$prog" $command 2>&1)"; then fail "agent-office $command went on without an office"; fi
    [[ "$out" == *'agent-office setup'* ]] || fail "without an office it says: $out"
done
rm -r "$links"; mkdir -p "$links/agent-office-5379"
AGENT_OFFICE_MACHINE=other HOME="$links" "$ROOT/install-config.sh" --no-dconf >/dev/null 2>&1
[[ "$(readlink "$links/.local/bin/agent-office")" == */office-5379 ]] || fail 'the 5379 lost its own launcher'
pass 'office is the short name on masterpad only, the 5379 keeps its launcher, and a new machine is told to set up'
