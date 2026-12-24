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
mkdir "$work/on" "$work/activating" "$work/failed"
# Never this machine's own: it would really start things at boot here.
stub loginctl 'echo "loginctl $*" >>"$WORK/calls"
case "$*" in *show-user*) [[ ! -e "$WORK/linger" ]] || echo yes ;; *enable-linger*) [[ ! -e "$WORK/no-linger" ]] && touch "$WORK/linger" ;; esac'
stub systemctl 'echo "$*" >>"$WORK/calls"
shift; [[ "$1" == -q ]] && shift; verb="$1"; shift
for unit in "$@"; do
    case "$verb" in
        start | restart) touch "$WORK/on/$unit"; rm -f "$WORK/old" ;;
        stop) [[ ! -s "$WORK/on/$unit" ]] || kill -TERM "$(cat "$WORK/on/$unit")"; rm -f "$WORK/on/$unit" "$WORK/activating/$unit" ;;
        is-active) [[ ! -e "$WORK/activating/$unit" ]] || { echo activating; exit 3; }
            [[ -e "$WORK/on/$unit" ]] && echo active || { echo inactive; exit 3; } ;;
        show) [[ ! -e "$WORK/cgroups/$unit" ]] || echo "/$unit" ;;
        is-failed) [[ -e "$WORK/failed/$unit" ]] && echo failed || { echo inactive; exit 1; } ;;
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
unit=agent-office-masterpad.service startup=agent-office-startup.service keys=agent-office-voice-keys.service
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
grep -qxF AGENT_OFFICE_PTY_SCOPE=agent-office-ptys-masterpad "$work/env" || fail 'the terminals run in the unit of the office, and end with it'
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
# The person's own keys come with every start, but no Anthropic or Claude one: the owner allows none for agents.
mkdir -p "$HOME/.config/mint-dev-config"
printf 'OPENROUTER_API_KEY=or-kept\nANTHROPIC_API_KEY=sk-ant-x\nexport ANTHROPIC_BASE_URL=http://x\nCLAUDE_CODE_OAUTH_TOKEN=t\n' \
    >"$HOME/.config/mint-dev-config/private.env"
ANTHROPIC_AUTH_TOKEN=from-outside AGENT_OFFICE_MACHINE=x230 timeout 2 "$prog" serve >/dev/null 2>&1 || true
grep -qxF OPENROUTER_API_KEY=or-kept "$work/env" || fail 'the office does not get the keys in private.env'
! grep -qE '^(ANTHROPIC|CLAUDE)_' "$work/env" || fail "an Anthropic or Claude key reaches the office: $(grep -E '^(ANTHROPIC|CLAUDE)_' "$work/env" | cut -d= -f1)"
rm "$HOME/.config/mint-dev-config/private.env"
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
[[ "$(grep ' stop ' "$work/calls" | tr '\n' ',')" == "--user stop $startup,--user stop $keys,--user stop $unit,--user stop voice-speak.service voice-listen.service,--user stop agent-office-ptys-masterpad_*.scope," ]] || fail "stopped in this order: $(cat "$work/calls")"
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

# ---- with the computer -------------------------------------------------------------------------------
boot() { # what systemd does with the startup service: active while it runs, failed when it fails
    rm -f "$work/failed/$startup"
    (AGENT_OFFICE_BOOT_WAIT=0.1 "$prog" startup boot >"$work/boot" 2>&1 9>&- & echo $! >"$work/on/$startup"
     wait $! || touch "$work/failed/$startup"; rm -f "$work/on/$startup") &
    booting=$!
    sleep 0.3
}
login() { DISPLAY=:0 "$prog" startup login; }
starts() { wc -l <"$work/runs"; }
unit_file="$HOME/.config/systemd/user/$startup" login_file="$HOME/.config/autostart/agent-office.desktop"
: >"$work/calls"
[[ "$("$prog" startup)" == *off* ]] || fail 'startup is on before anything turned it on'
"$prog" startup on >/dev/null
grep -q "^ExecStart=\"$prog\" startup boot" "$unit_file" && grep -q "$prog\" startup login" "$login_file" || fail 'startup on made no service or no login entry'
grep -qxF -- "--user enable -q $startup" "$work/calls" && [[ -e "$work/linger" ]] || fail "startup on asked for: $(cat "$work/calls")"
[[ "$("$prog" startup)" == *'on: the office starts with the computer' && -z "$(on)" ]] || fail 'startup on does not say so, or started something'
if command -v systemd-analyze >/dev/null; then
    wrong="$(systemd-analyze --user verify "$unit_file" 2>&1 | grep "$startup" || true)"
    [[ -z "$wrong" ]] || fail "systemd does not like it: $wrong"
fi

# Nobody logs in: the office and its voices, without the number pad, which has no desktop yet. Then somebody does.
rm "$HOME/.local/state/agent-office/stopped"
rm -f "$work/args"; : >"$work/runs"
boot; wait "$booting"
[[ "$(on)" == "$unit voice-listen.service voice-speak.service " ]] || fail "at boot there run: $(on)"
login >/dev/null
[[ "$(on)" == "$unit $all " && "$(starts)" == 1 ]] || fail "after the login there run: $(on)"
grep -qxF -- '--user import-environment DISPLAY' "$work/calls" || fail 'the number pad does not get the desktop'
pass 'the office starts with the computer, and a login later adds what needs the desktop'

# Stopped, it stays off through a login, until the computer starts again.
"$prog" stop >/dev/null
login; boot; wait "$booting"
[[ -z "$(on)" ]] || fail "after stop and a login there run: $(on)"
[[ "$("$prog" status)" == *'you stopped it'* ]] || fail 'status does not say that it was stopped'
echo another-start >"$HOME/.local/state/agent-office/stopped"
rm -f "$work/args"; : >"$work/runs"
boot; login >/dev/null & login >/dev/null; "$prog" start >/dev/null; wait
[[ "$(on)" == "$unit $all " && "$(starts)" == 1 ]] || fail "started from everywhere at once, $(starts) offices started, and there run: $(on)"
pass 'stop holds until the next start of the computer, and starts at once make one office'

# A slow disk: the computer's start has the office loading, a start from a terminal waits for it but never stops it.
"$prog" stop >/dev/null; rm -f "$work/args"; : >"$work/runs"
touch "$work/on/$unit"
out="$(AGENT_OFFICE_START_WAIT=1 "$prog" start 2>&1)" || fail "a start beside a loading office failed: $out"
[[ -e "$work/on/$unit" && "$(starts)" == 0 && "$out" == *'still starting'* ]] || fail "a start beside a loading office says '$out', and there run: $(on)"
"$prog" stop >/dev/null; touch "$work/args"
# A login that comes before the computer's start (nobody lingers) starts it itself, as patient with a slow disk.
stub node 'sleep 2; env >"$WORK/env"; echo "$*" >"$WORK/args"; trap "exit 0" TERM; while :; do sleep 0.1; done'
rm "$HOME/.local/state/agent-office/stopped" "$work/args"
AGENT_OFFICE_START_WAIT=1 login >/dev/null 2>&1 || fail 'a login gave up on an office that is still loading'
[[ -e "$work/on/$unit" ]] || fail "a login stopped an office that was still loading; there run: $(on)"
stub node 'env >"$WORK/env"; echo "$*" >"$WORK/args"; trap "exit 0" TERM; while :; do sleep 0.1; done'
"$prog" stop >/dev/null
pass 'a start that finds the office still loading leaves it be'

# No password yet: it waits, says so, and comes up when there is one, with the number pad of who is logged in.
"$prog" stop >/dev/null; rm "$HOME/.local/state/agent-office/stopped" "$data/password" "$work/args"; : >"$work/runs"
boot; login >/dev/null & logged=$!
[[ "$("$prog" status)" == *'as soon as it has a password'* && "$(starts)" == 0 ]] || fail "without a password status says: $("$prog" status)"
printf 'long enough\nlong enough\n' | "$prog" password >/dev/null
wait "$booting" "$logged"
[[ "$(on)" == "$unit $all " && "$(starts)" == 1 ]] || fail "with a password there run: $(on)"
boot; "$prog" stop >/dev/null
rm "$data/password"; rm "$HOME/.local/state/agent-office/stopped"
boot; "$prog" stop >/dev/null; wait "$booting"
[[ -z "$(on)" ]] || fail 'stop does not stop what waits for a password'
printf 'long enough' >"$data/password"
pass 'an office without a password comes up as soon as it has one'

# One that is down for good at boot is left down, and status says where to look.
rm "$HOME/.local/state/agent-office/stopped" "$work/args"
mv "$work/bin/systemd-run" "$work/systemd-run"; stub systemd-run 'echo "$*" >>"$WORK/runs"'
boot; wait "$booting" || true
: >"$work/runs"; login
[[ "$(starts)" == 0 && "$("$prog" status)" == *'did not come up with the computer'* ]] || fail "a broken office: $("$prog" status)"
mv "$work/systemd-run" "$work/bin/systemd-run"; rm "$work/failed/$startup"
pass 'an office that cannot start at boot stays down, and status says so'

# Off is the person's: an update leaves it, and one set up before this gets it on.
"$prog" startup off >/dev/null
[[ ! -e "$unit_file" && ! -e "$login_file" && "$("$prog" startup)" == *off* ]] || fail 'startup off leaves something'
git init -q -b dev "$work/origin"
git -C "$work/origin" -c user.name=t -c user.email=t@t commit -q --allow-empty -m office
git clone -q "$work/origin" "$work/clone"; mv "$work/clone/.git" "$install/.git"; echo dist >>"$install/.git/info/exclude"
stub npm ''
update() { AGENT_OFFICE_REPO="$work/origin" "$prog" update --anyway >/dev/null 2>&1 || fail 'update failed'; }
update
[[ ! -e "$unit_file" ]] || fail 'update turned startup on again'
rm "$HOME/.config/mint-dev-config/office-startup-off" "$work/linger"; touch "$work/no-linger"
stub sudo 'exit 1'
update
[[ -e "$unit_file" && "$("$prog" status)" == *'only once you log in'* ]] || fail 'update does not turn startup on, or does not say what is missing'
rm "$work/no-linger"; update
[[ "$("$prog" status)" == *'on: the office starts with the computer'* ]] || fail 'the next update does not put it right'
pass 'an update turns it on where nobody said off'

# An update stops the office and not its agents' terminals: those from before, in the office's own unit, are moved out of it
# first, with what runs in them and what an agent started and detached. Without that nothing is stopped.
export AGENT_OFFICE_CGROUPS="$work/cgroups"
mkdir -p "$work/cgroups/$unit"
stub busctl '[[ ! -e "$WORK/no-move" ]] || { echo "Access denied" >&2; exit 1; }
echo "busctl $*" >>"$WORK/calls"
while [[ "$1" != *au ]]; do shift; done; [[ "$1" != ssau ]] || shift 2
for pid in "${@:3:$2}"; do echo "$pid" >>"$WORK/moved"; sed -i "/^$pid\$/d" "$WORK"/cgroups/*/cgroup.procs; done'
"$prog" start >/dev/null
bash -c 'exec -a agent-office-ptys bash -c "sleep 60 & echo \$! >\"$WORK/below\"; wait"' & host=$!
(AGENT_OFFICE_WORKER_ID=w1 setsid -f bash -c 'echo $$ >"$WORK/detached"; exec sleep 60')
sleep 60 & other=$!
sleep 0.3
below="$(cat "$work/below")" detached="$(cat "$work/detached")"
printf '%s\n' "$(cat "$work/on/$unit")" "$host" "$below" "$detached" "$other" >"$work/cgroups/$unit/cgroup.procs"
: >"$work/calls"; touch "$work/no-move"
if out=$(AGENT_OFFICE_REPO="$work/origin" "$prog" update --anyway 2>&1); then fail 'an update went on without its terminals'; fi
[[ "$out" == *'Access denied'*'nothing was changed'* && "$(on)" == "$unit "* ]] && ! grep -q ' stop ' "$work/calls" || fail "terminals that can't be moved: $out"
rm "$work/no-move"; update
[[ "$(sort "$work/moved")" == "$(printf '%s\n' "$host" "$below" "$detached" | sort)" ]] || fail "moved: $(cat "$work/moved"), not $host $below $detached"
grep -qE "StartTransientUnit .* agent-office-ptys-masterpad_before-[0-9]+\.scope fail" "$work/calls" || fail "not in a scope that stop ends: $(cat "$work/calls")"
[[ "$(on)" == "$unit "* ]] && grep -q "stop $unit" "$work/calls" && ! grep -q 'stop agent-office-ptys' "$work/calls" || fail "the update ended the terminals, or did not restart the office: $(cat "$work/calls")"
kill "$host" "$below" "$detached" "$other"
: >"$work/cgroups/$unit/cgroup.procs"; : >"$work/calls"; update
! grep -q busctl "$work/calls" || fail 'an office whose terminals are apart already had some moved'
"$prog" stop >/dev/null
grep -qxF -- '--user stop agent-office-ptys-masterpad_*.scope' "$work/calls" || fail 'stop leaves the terminals'
pass "an update leaves the agents' terminals running, also those in the unit of an older start"

# An update whose build fails stopped the office, but nobody did: a login brings it back.
"$prog" start >/dev/null
stub npm 'exit 1'
if AGENT_OFFICE_REPO="$work/origin" "$prog" update --anyway >/dev/null 2>&1; then fail 'an update whose build failed succeeded'; fi
[[ "$("$prog" status)" != *'you stopped it'* ]] || fail 'after a failed update status says the person stopped the office'
login >/dev/null
[[ "$(on)" == "$unit "* ]] || fail "after a failed update and a login there run: $(on)"
# But who stops it while an update builds has stopped it.
stub npm '"$WORK/bin/office" stop'
update
[[ -z "$(on)" && "$("$prog" status)" == *'you stopped it'* ]] || fail "a stop while the update builds is forgotten: $(on) $("$prog" status)"
stub npm ''
pass 'an update that fails leaves the office to the next login, and a stop while it builds stays a stop'

# What the update would cut off holds it up (the office's own bin/office-busy.js says it, with 3), but for --now.
origin() { git -C "$work/origin" -c user.name=t -c user.email=t@t "$@"; }
mkdir -p "$work/origin/bin"; echo busy >"$work/origin/bin/office-busy.js"; origin add bin; origin commit -q -m busy; update
cp "$work/bin/node" "$work/node-before"
stub node '[[ "$1" != */office-busy.js ]] || { echo "Kirk is running a build"; [[ "$*" == *--now ]] && exit 0; exit 3; }
trap "exit 0" TERM; while :; do sleep 0.1; done'
"$prog" start >/dev/null; : >"$work/calls"
if out=$(AGENT_OFFICE_REPO="$work/origin" "$prog" update --anyway 2>&1); then fail 'an update went over a running build'; fi
[[ "$out" == *'Kirk is running a build'*'nothing was changed'*'update --now'* && "$(on)" == "$unit "* ]] && ! grep -q ' stop ' "$work/calls" || fail "a held up update: $out"
out=$(AGENT_OFFICE_REPO="$work/origin" "$prog" update --now --anyway 2>&1) || fail "update --now failed: $out"
[[ "$out" == *'updated to'* ]] && grep -q "stop $unit" "$work/calls" || fail "update --now did not update: $out"
"$prog" stop >/dev/null
origin rm -q bin/office-busy.js; origin commit -q -m free; AGENT_OFFICE_REPO="$work/origin" "$prog" update --now --anyway >/dev/null 2>&1 || fail 'update failed'
cp "$work/node-before" "$work/bin/node"
pass 'an update waits for what still runs, and --now goes over it'

# The office's skills reach the person's own sessions: linked, passed on to Claude Code, gone with the office. What is the
# person's stays, folder or link.
skill() { mkdir -p "$1/$2"; printf -- '---\nname: %s\n---\n%s\n' "$2" "$3" >"$1/$2/SKILL.md"; }
shared="$HOME/.agents/skills" claude="$HOME/.claude/skills" theirs="$install/pi-comms/skills"
[[ -z "$(ls "$shared")" ]] || fail 'skills were linked before the office had any'
printf '%s\n' pi-comms deploy >>"$install/.git/info/exclude"
mkdir -p "$install/deploy"; echo 'install_worker_tools() { :; }' >"$install/deploy/worker-tools.sh"
for name in talk-to-me interview-me zoom-in other-machines offsite fry-me; do skill "$theirs" "$name" office; done
skill "$shared" zoom-in mine
mkdir -p "$claude"; skill "$claude" offsite 'from before'; ln -s "$HOME/agent-office-old/pi-comms/skills/talk-to-me" "$shared/talk-to-me"
update; update
for name in talk-to-me interview-me other-machines offsite; do
    [[ "$(readlink "$shared/$name")" == "$theirs/$name" && "$(readlink "$claude/$name")" == "$shared/$name" ]] || fail "after an update $name is not linked"
done
aside=("${XDG_STATE_HOME:-$HOME/.local/state}"/agent-office/skills-set-aside/offsite-*)
[[ ${#aside[@]} == 1 && "$(tail -n 1 "${aside[0]}/SKILL.md")" == 'from before' ]] || fail "an offsite skill from before was not put away: ${aside[*]}"
[[ ! -L "$shared/zoom-in" && "$(tail -n 1 "$shared/zoom-in/SKILL.md")" == mine ]] || fail "a skill of the person's was replaced"
[[ ! -e "$shared/fry-me" ]] || fail 'a skill for the office alone was linked'
rm "$shared/interview-me"; ln -s "$HOME/dev/interview-me" "$shared/interview-me"
update
[[ "$(readlink "$shared/interview-me")" == "$HOME/dev/interview-me" ]] || fail "a link of the person's was replaced"
rm -f "$shared/interview-me" "$claude/interview-me"
AGENT_OFFICE_REPO="$work/origin" "$prog" install >/dev/null 2>&1 || fail 'install failed'
[[ "$(readlink "$shared/interview-me")" == "$theirs/interview-me" && -e "$claude/interview-me/SKILL.md" ]] || fail 'install does not link the skills'
# An install by another name knows its own links again at the next update.
ln -s "$install" "$HOME/office"
for _ in 1 2; do out=$(AGENT_OFFICE_INSTALL_DIR="$HOME/office" AGENT_OFFICE_REPO="$work/origin" "$prog" update --anyway 2>&1) || fail "update of $HOME/office failed: $out"; done
[[ "$out" != *'talk-to-me of your own'* && "$(readlink "$shared/talk-to-me")" == "$HOME/office/pi-comms/skills/talk-to-me" ]] || fail "an install by another name took its own link for the person's: $out"
for name in talk-to-me interview-me; do rm "$shared/$name"; done
update; rm "$HOME/office"
mv "$theirs" "$work/theirs"
"$ROOT/dotfiles/local-bin/sync-skills" >/dev/null
[[ ! -L "$shared/talk-to-me" && ! -L "$claude/talk-to-me" && ! -L "$shared/interview-me" && -e "$claude/zoom-in/SKILL.md" ]] || fail 'the skills of an office that is gone are still there'
pass "the office's skills come with install and update, and never in place of the person's"

# The worker tools may wait long for the computer's password: who stops the office meanwhile has stopped it.
"$prog" start >/dev/null
echo 'install_worker_tools() { "$WORK/bin/office" stop; }' >"$install/deploy/worker-tools.sh"
update
[[ -z "$(on)" && "$("$prog" status)" == *'you stopped it'* ]] || fail "a stop while the update installs the tools is forgotten: $("$prog" status)"
echo 'install_worker_tools() { :; }' >"$install/deploy/worker-tools.sh"
pass 'a stop near the end of an update stays a stop'

# Words can be said from any folder: the office is found, whatever is around the caller.
printf '%s\n' '#!/usr/bin/env bash' 'printf "%s|" "$PWD" "$AGENT_OFFICE_HOME" "$@"' >"$work/bin/node"
mkdir -p "$work/elsewhere"
[[ "$(cd "$work/elsewhere" && "$prog" voice say --level firm $'One.\n\nTwo.')" == "$install|$data|bin/agent-office.js|voice|say|--level|firm|"$'One.\n\nTwo.|' ]] || fail "voice say does not reach the office from another folder: $(cd "$work/elsewhere" && "$prog" voice say hi)"
pass 'voice say works from a folder that has no office'
rm -r "$install/.git"
pass 'a failed update is no stop of the person'"'"'s'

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
mkdir -p "$talk/dotfiles"; cp -r "$ROOT/scripts" "$ROOT/voice" "$talk/"; cp -r "$ROOT/dotfiles/systemd" "$ROOT/dotfiles/applications" "$ROOT/dotfiles/wireplumber" "$talk/dotfiles/"
sed -Ei "s/^[0-9a-f]{64} /$(printf file | sha256sum | cut -d' ' -f1) /" "$talk/voice/install-listen.sh"
listen="$HOME/.local/share/voice-listen"
install_voice() { : >"$work/calls"; "$talk/scripts/install-voice.sh"; }
touch "$work/offline"
if out="$(install_voice 2>&1)"; then fail 'it installed without internet'; fi
[[ "$out" == *'no internet, or it broke off'*'run this again'* ]] || fail "without internet it says: $out"
for to in main.lua.d/51-agent-office-voice.lua wireplumber.conf.d/51-agent-office-voice.conf; do
    cmp -s "$ROOT/dotfiles/wireplumber/${to##*/}" "$HOME/.config/wireplumber/$to" || fail "the sound system may still remember a mute for the voice: $to"
done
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
