#!/usr/bin/env bash
# agent-office setup on a new machine, whole, with stand-ins for GitHub, Tailscale, sudo, systemd, npm and the office:
# a first run, one cut off at each step and run again, and what it says when something is missing. Every repository is in
# a scratch directory; no account, service or office of this machine is asked for anything.
#
# OFFICE_CHECKOUT=<a new-agent-office checkout with node_modules> lets that office's own join edit the list of offices,
# instead of the stand-in here.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
prog="$ROOT/dotfiles/local-bin/agent-office"
top="$(mktemp -d)"
trap 'cat "$top"/*/on/* 2>/dev/null | xargs -r kill 2>/dev/null || true; rm -rf "$top"' EXIT
fail() { printf 'not ok - %s\n' "$1" >&2; [[ ! -f "${WORK:-}/screen" ]] || sed 's/^/    /' "$WORK/screen" >&2; exit 1; }
pass() { printf 'ok - %s\n' "$1"; }
export GIT_CONFIG_NOSYSTEM=1 REAL_NODE="$(command -v node || true)" OFFICE_CHECKOUT="${OFFICE_CHECKOUT:-}"

# ---- the stand-ins --------------------------------------------------------------------------------------
bin="$top/bin"; mkdir "$bin"
# Each says what it was asked. When $WORK/cut names that, the setup is killed there: before it is done, or after.
stub() {
    printf '#!/usr/bin/env bash\nsaid="%s $*"; echo "$said" >>"$WORK/calls"\n' "$1" >"$bin/$1"
    cat >>"$bin/$1" <<'EOF'
cut() { [[ -f "$WORK/cut" ]] || return 0; read -r when what <"$WORK/cut"; [[ "$when" == "$1" && "$said" == $what ]] || return 0; rm "$WORK/cut"; kill -9 "$(cat "$WORK/pid")"; exit 1; }
cut before
EOF
    printf '%s\nstatus=$?; cut after; exit $status\n' "$2" >>"$bin/$1"
    chmod +x "$bin/$1"
}
stub gh '[[ ! -e "$WORK/offline" ]] || exit 1
case "$1 $2" in
    "auth status") [[ -e "$WORK/github" ]] ;;
    "auth login") [[ ! -e "$WORK/no-github" ]] && touch "$WORK/github" ;;
    "auth setup-git") ;;
    "api user") echo "me 7+me@users.noreply.github.com" ;;
    "repo clone") git clone -q "$WORK/hub/codex.git" "$4" ;;
    "repo create") [[ ! -e "$WORK/hub/${3#*/}" ]] && printf %s "$6" >"$WORK/hub/${3#*/}" ;;
    "repo view") cat "$WORK/hub/${3#*/}" 2>/dev/null ;;
    *) false ;;
esac'
stub npm 'if [[ "$1" == run ]]; then [[ ! -e "$WORK/lid" ]] || rm "$WORK/lid" "$WORK/approved"; mkdir -p dist/server/server/intake; touch dist/server/server/intake/adopt.js dist/server/server/{cli,join,install-cli,tailnet-listener}.js; fi'
stub sudo 'case "$1" in
    -n) [[ -e "$WORK/approved" ]] ;;
    -v) read -r -s -p "[sudo] password: " _ </dev/tty; touch "$WORK/approved" ;;
    *) "$@" ;;
esac'
stub hostname 'echo Attic.lan'
stub ss '[[ "$*" != *5100 ]] || echo LISTEN'
stub tailscale 'case "$*" in
    "status --json") cat "$WORK/status" ;;
    "serve status --json") cat "$WORK/serve" 2>/dev/null || echo "{}" ;;
    up*) [[ ! -e "$WORK/no-tailscale" ]] && cp "$WORK/signed-in" "$WORK/status" ;;
    serve*) echo "{\"Web\": {\"attic.fixture.ts.net:443\": {\"Handlers\": {\"/\": {\"Proxy\": \"${!#}\"}}}}}" >"$WORK/serve" ;;
esac'
stub systemctl '[[ "$1" == --user ]] || exit 0
shift; [[ "$1" != -q ]] || shift
case "$1" in
    stop) [[ ! -s "$WORK/on/$2" ]] || kill "$(cat "$WORK/on/$2")" 2>/dev/null; rm -f "$WORK/on/$2" ;;
    is-active) [[ -e "$WORK/on/$2" ]] && echo active || { echo inactive; false; } ;;
    enable) [[ ! -e "$WORK/no-startup" ]] ;;
esac'
stub loginctl 'case "$*" in *show-user*) [[ ! -e "$WORK/linger" ]] || echo yes ;; *enable-linger*) touch "$WORK/linger" ;; esac'
stub systemd-run 'while (($#)); do
    case "$1" in --unit=*) unit="${1#*=}"; shift ;; -E) [[ "$2" == PATH=* ]] || export "$2"; shift 2 ;; -p) shift 2 ;; -*) shift ;; *) break ;; esac
done
setsid "$@" >"$WORK/log" 2>&1 </dev/null & echo $! >"$WORK/on/$unit"; sleep 0.3'
stub node 'case "$2" in
    install-cli) ;;
    join) shift 2
        if [[ -n "$OFFICE_CHECKOUT" ]]; then
            cd "$OFFICE_CHECKOUT" && "$REAL_NODE" --import tsx src/server/cli.ts join "$@"
        else
            python3 - "$AGENT_OFFICE_CODEX" "$@" <<PY
import json, subprocess, sys
at, name, _, port, _, repo = sys.argv[1:7]
host = sys.argv[8] if len(sys.argv) > 8 else name
book = json.load(open(at + "/codex.json"))
if any(o["name"] == name for o in book["offices"]): sys.exit()
book["offices"].append({"name": name, "machine": name, "tailscaleHostname": host, "port": int(port), "dataRepo": repo})
json.dump(book, open(at + "/codex.json", "w"))
for step in ("commit -qam join", "push -q origin HEAD:main"): subprocess.run(["git", "-C", at, *step.split()], check=True)
PY
        fi ;;
    describe-machine) [[ ! -e "$WORK/no-profile" ]] && echo "$3 $4 $5" >"$WORK/profile" ;;
    adopt-settings) [[ ! -e "$WORK/no-settings" && ! -e "$WORK/args" ]] && echo "$3 $4" >"$WORK/settings" ;;
    voice) mkdir -p "$AGENT_OFFICE_HOME/.agent-office"; [[ "$3" != on ]] || echo "{\"mode\": \"on\"}" >"$AGENT_OFFICE_HOME/.agent-office/voice.json" ;;
    *) env >"$WORK/env"; echo "$*" >"$WORK/args"
        mkdir -p "$AGENT_OFFICE_HOME/.agent-office"; echo 4242 >"$AGENT_OFFICE_HOME/.agent-office/hook-port"
        trap "exit 0" TERM; while :; do sleep 0.1; done ;;
esac'
stub curl 'case "$*" in
    *localhost:51*) ls "$WORK"/on/agent-office-*.service >/dev/null 2>&1 && [[ -e "$WORK/args" ]] ;;
    *4242/office/status/links) cat "$WORK/links" ;;
    *https://github.com/*) [[ ! -e "$WORK/offline" ]] ;;
    *100.64.0.2:4700*) ;;
    *) false ;;
esac'

# ---- one new machine, and somebody at it ------------------------------------------------------------------
n=0
machine() {
    WORK="$top/$((n += 1))"
    export WORK
    mkdir -p "$WORK/home/.claude" "$WORK/hub" "$WORK/on"
    echo '{}' >"$WORK/home/.claude/.credentials.json"
    git init -q --bare -b main "$WORK/hub/codex.git"
    git clone -q "$WORK/hub/codex.git" "$WORK/seed" 2>/dev/null
    echo '{"version": 1, "head": "x230", "offices": [
  {"name": "x230", "machine": "x230", "port": 4700, "lan": null, "remote": null, "dataRepo": "Me/agent-office-data-x230", "metered": false, "backups": true, "robot": "spindle"},
  {"name": "studio", "machine": "studio", "port": 5000, "lan": null, "remote": null, "dataRepo": "Me/agent-office-data-studio", "metered": false, "backups": true, "robot": "ledger", "voice": true}]}' >"$WORK/seed/codex.json"
    git -C "$WORK/seed" add -A
    git -C "$WORK/seed" -c user.name=t -c user.email=t@t commit -qm seed
    git -C "$WORK/seed" push -q origin HEAD:main 2>/dev/null
    git init -q -b dev "$WORK/hub/office"
    mkdir "$WORK/hub/office/deploy"
    echo 'install_worker_tools() { sudo echo tools; }' >"$WORK/hub/office/deploy/worker-tools.sh"
    git -C "$WORK/hub/office" add -A
    git -C "$WORK/hub/office" -c user.name=t -c user.email=t@t commit -qm office
    echo '{"BackendState": "NeedsLogin"}' >"$WORK/status"
    echo '{"BackendState": "Running", "Self": {"DNSName": "attic.fixture.ts.net.", "UserID": 1}, "Peer": {
  "a": {"DNSName": "x230.fixture.ts.net.", "UserID": 1, "Online": true, "TailscaleIPs": ["100.64.0.2"]},
  "b": {"DNSName": "studio.fixture.ts.net.", "UserID": 1, "Online": false, "TailscaleIPs": ["100.64.0.3"]}}}' >"$WORK/signed-in"
    echo '{"x230":"green","studio":"red"}' >"$WORK/links"
}
everything=$'Name=\n[sudo] password: =mine\nnew office password=long enough\nagain:=long enough'
setup() { # [the answers]
    rm -f "$WORK/screen" "$WORK/screen.status"
    env -i HOME="$WORK/home" PATH="$bin:/usr/bin:/bin" TERM=dumb WORK="$WORK" ANSWERS="${1-$everything}" GIT_CONFIG_NOSYSTEM=1 \
        REAL_NODE="$REAL_NODE" OFFICE_CHECKOUT="$OFFICE_CHECKOUT" AGENT_OFFICE_REPO="$WORK/hub/office" AGENT_OFFICE_LINK_WAIT=0 ${MARK:+"$MARK"} \
        python3 "$ROOT/tests/at-terminal.py" "$WORK/screen" "$prog" setup ${ARGS:-}
}
says() { [[ "$(cat "$WORK/screen")" == *"$1"* ]] || fail "it does not say '$1':"; }
offices() { git --git-dir "$WORK/hub/codex.git" show main:codex.json | python3 -c 'import json, sys; print(*[o["name"] for o in json.load(sys.stdin)["offices"]])'; }
works() { # one office, one entry, one repository, and all of it as it should be
    [[ "$(offices)" == 'x230 studio attic' ]] || fail "$1: the offices are $(offices)"
    [[ "$(ls "$WORK/hub")" == $'agent-office-data-attic\ncodex.git\noffice' ]] || fail "$1: the repositories are $(ls "$WORK/hub")"
    [[ "$(ls "$WORK/on")" == agent-office-attic.service ]] || fail "$1: there runs: $(ls "$WORK/on")"
    [[ "$(cat "$WORK/args")" == 'bin/agent-office.js --port 5101 --host tailnet --no-open' ]] || fail "$1: the office runs as $(cat "$WORK/args")"
    grep -q '"mode": "on"' "$WORK/home/.agent-office-attic/.agent-office/voice.json" || fail "$1: the voice is not on"
    [[ "$(cat "$WORK/profile")" == 'attic 5101 Me/agent-office-data-attic' ]] || fail "$1: no profile of the machine"
    [[ "$(cat "$WORK/settings")" == 'attic Me/agent-office-data-attic' && "$(cat "$WORK/screen")" == *'It is ready to work.'* && "$(cat "$WORK/screen")" != *'Intake floor'* ]] \
        || fail "$1: the office was not given its settings before its first start, or sends for an interview:"
    [[ -e "$WORK/linger" && "$(cat "$WORK/home/.config/systemd/user/agent-office-startup.service")" == *"$prog\" startup boot"* ]] || fail "$1: it does not start with the computer"
    says 'The office attic is running.'; says 'It starts by itself with the computer.'
}

machine
setup || fail 'a first run failed:'
works 'a first run'
for want in AGENT_OFFICE_ME=attic AGENT_OFFICE_MACHINE=attic "AGENT_OFFICE_HOME=$WORK/home/.agent-office-attic" 'AGENT_OFFICE_PASSWORD=long enough'; do
    grep -qxF "$want" "$WORK/env" || fail "the office runs without $want"
done
says 'Linked to: x230'; says 'https://attic.fixture.ts.net'
[[ "$(cat "$WORK/screen")" != *'Still to do'* ]] || fail 'something is left to do:'
! grep -q 'long enough' "$WORK/screen" "$WORK/calls" || fail 'the password is on the screen or a command line'
! grep -q 'funnel\|voice host' "$WORK/calls" || fail 'it opened the office to the internet, or made it the host of the voices'
[[ "$(grep -c '^sudo -v' "$WORK/calls")" == 1 ]] || fail 'the password of the computer is asked for more than once'
[[ "$(sed -n '/That is all I need/,$p' "$WORK/screen")" != *password:* ]] || fail 'it asks something after the questions'
[[ "$(git --git-dir "$WORK/hub/codex.git" log -1 --format='%an %ae')" == 'me 7+me@users.noreply.github.com' && ! -s "$WORK/home/.gitconfig" ]] || fail 'without a name for Git the list was changed by nobody'
python3 - "$WORK/hub/codex.git" <<'PY' || fail 'the entry is wrong'
import json, subprocess, sys
new = json.loads(subprocess.check_output(["git", "--git-dir", sys.argv[1], "show", "main:codex.json"]))["offices"][-1]
assert (new["machine"], new["port"], new.get("tailscaleHostname", "attic"), new["dataRepo"]) == ("attic", 5101, "attic", "Me/agent-office-data-attic") and "voice" not in new
PY
[[ "$(HOME="$WORK/home" "$prog" machine)" == attic ]] || fail 'the computer decides which machine this is, not its file'
pass 'a new machine: every question first, then an office that runs, is listed and is linked'

: >"$WORK/calls"
setup '' || fail 'a second run failed:'
works 'a second run'
! grep -qE '^(npm|sudo|systemd-run|gh repo|gh auth login|tailscale (up|set|serve --bg)|node bin/agent-office.js voice)' "$WORK/calls" || fail "a second run did again: $(cat "$WORK/calls")"
rm "$WORK/home/.agent-office-attic/.agent-office/voice.json"
setup '' && [[ ! -e "$WORK/home/.agent-office-attic/.agent-office/voice.json" ]] || fail 'voice that was turned off came back:'
pass 'run again it asks nothing, does nothing twice, and leaves the office alone'

for cut in 'gh auth login*' 'gh repo clone*' 'gh repo create*' 'sudo -v' 'tailscale up*' 'tailscale serve --bg*' 'npm ci*' 'npm run build' \
    'node bin/agent-office.js join*' 'node bin/agent-office.js describe-machine*' 'node bin/agent-office.js adopt-settings*' 'sudo echo tools' 'systemd-run*' 'node bin/agent-office.js voice on' 'node bin/agent-office.js voice keys on'; do
    for when in before after; do
        machine
        echo "$when $cut" >"$WORK/cut"
        if setup; then fail "it was not cut off $when $cut"; fi
        [[ ! -e "$WORK/cut" ]] || fail "it never came to $cut:"
        setup || fail "cut off $when $cut, it does not go on:"
        works "cut off $when $cut and run again"
        cat "$WORK"/on/* | xargs -r kill 2>/dev/null || true
    done
done
pass 'cut off at any step and run again, it goes on: one repository, one entry, one office'

# ---- names ----------------------------------------------------------------------------------------------------
machine
echo 'Agent Office data (of another machine)' >"$WORK/hub/agent-office-data-attic"
setup $'Name=x230\nName=My Office\nName=\nName=attic\ninstalled again?=no\nName=cellar\n[sudo] password: =mine\nnew office password=short\nagain:=short\nnew office password=long enough\nagain:=long enough' || fail 'a second name does not work:'
says 'x230 is taken'; says 'Use only small letters'; says 'attic is taken'; says 'at least 8 characters'; says 'The office cellar is running.'
[[ "$(offices)" == 'x230 studio cellar' && "$(cat "$WORK/hub/agent-office-data-attic")" == 'Agent Office data (of another machine)' ]] || fail 'the other machine lost its name'
pass 'a name that is wrong, listed, or just taken by another machine is asked for again'

# ---- what is missing --------------------------------------------------------------------------------------------
machine; touch "$WORK/no-github"
if setup; then fail 'it went on without GitHub'; fi
says 'You are not signed in to GitHub'; says 'agent-office setup again'
[[ ! -e "$WORK/home/.config/mint-dev-config/office" ]] || fail 'without GitHub it kept a name'
pass 'without GitHub it stops, says so, and has changed nothing'

machine; touch "$WORK/offline"
if setup; then fail 'it went on without internet'; fi
says 'This computer has no internet'
[[ "$(cat "$WORK/screen")" != *'signed in'* && "$(cat "$WORK/screen")" != *'Sign in'* ]] || fail 'without internet it speaks of signing in:'
pass 'without internet it says that, and asks for no sign-in'

machine; touch "$WORK/lid"
setup "$everything"$'\n[sudo] password: =mine' || fail 'after the computer slept it does not go on:'
works 'after the computer slept'; says 'This computer slept'
[[ "$(sed -n '/That is all I need/,$p' "$WORK/screen")" == *'needed once more'*'[sudo] password:'* ]] || fail 'it asks without saying why:'
pass 'where the computer slept meanwhile, it says why it needs the password once more'

machine; touch "$WORK/no-profile"
setup || fail 'without a profile there is no office:'
says 'do not know yet what this computer can do'
rm "$WORK/no-profile"; setup '' || fail 'the profile later:'
works 'the profile later'
pass 'a profile that could not be written down stops nothing, and is made up for later'

machine; touch "$WORK/no-settings"
setup || fail 'without the settings of the head there is no office:'
says 'say hello to the agent on the Intake floor'; says 'The office attic is running.'
pass 'where the settings of the head cannot be taken, it says who asks for them'

machine; touch "$WORK/no-tailscale"
setup || fail 'without Tailscale there is no office:'
says 'The office attic is running.'; says 'Type: agent-office tailscale'
rm "$WORK/no-tailscale"
setup '[sudo] password: =mine' || fail 'Tailscale later does not work:'
works 'Tailscale later'
pass 'without Tailscale the office runs, and it says what to type; run again it links'

machine; touch "$WORK/no-startup"
setup || fail 'without startup there is no office:'
says 'The office attic is running.'; says 'It does not start by itself with the computer yet. Type agent-office startup on.'
[[ "$(cat "$WORK/screen")" != *'as you chose'* && ! -e "$WORK/home/.config/systemd/user/agent-office-startup.service" ]] || fail 'what systemd did not take is said to be the person'"'"'s choice, or left behind:'
rm "$WORK/no-startup"; touch "$WORK/home/.config/mint-dev-config/office-startup-off"
setup '' || fail 'a run after startup off failed:'
says 'as you chose'
pass 'it says the office does not start with the computer, and as chosen only where the person chose it'

machine; echo '{"x230":"red"}' >"$WORK/links"; rm "$WORK/home/.claude/.credentials.json"
sed -i 's/"UserID": 1}, "Peer"/"UserID": 1, "KeyExpiry": "2099-01-01T00:00:00Z"}, "Peer"/' "$WORK/signed-in"
setup || fail 'an office that does not link is a failure:'
says 'x230 has not linked yet'; says 'claude auth login'; says 'Disable key expiry'
pass 'what is left for the person is said at the end, each with what to type'

machine
for MARK in CLAUDECODE=1 AGENT_OFFICE_WORKER_ID=w1; do
    if setup; then fail "an agent ($MARK) added an office"; fi
    says 'An agent cannot add an office'
done
unset MARK
[[ "$(offices)" == 'x230 studio' && ! -s "$WORK/calls" ]] || fail 'an agent changed something'
pass 'an agent cannot run it'

# ---- from another computer (new-machine) --------------------------------------------------------------------------
answered() { # nobody at the terminal: the answers on standard input
    rm -f "$WORK/screen" "$WORK/screen.status"
    env -i HOME="$WORK/home" PATH="$bin:/usr/bin:/bin" TERM=dumb WORK="$WORK" GIT_CONFIG_NOSYSTEM=1 REAL_NODE="$REAL_NODE" OFFICE_CHECKOUT="$OFFICE_CHECKOUT" \
        AGENT_OFFICE_REPO="$WORK/hub/office" AGENT_OFFICE_LINK_WAIT=0 GIVEN="$1" \
        python3 "$ROOT/tests/at-terminal.py" "$WORK/screen" bash -c 'set -o pipefail; printf "%s\n" "$GIVEN" | "$0" setup --answers 2>&1 | cat' "$prog"
}
machine; touch "$WORK/github" "$WORK/approved"
answered $'name=attic\npassword=long enough' || fail 'answers on standard input:'
works 'answers on standard input'
[[ "$(cat "$WORK/home/.agent-office-attic/password")" == 'long enough' ]] && ! grep -q 'long enough' "$WORK/screen" "$WORK/calls" || fail 'the password is not kept, or shown'
! grep -q '^sudo -v' "$WORK/calls" || fail 'it asks for a password that this computer does not need'
machine; touch "$WORK/approved"
answered $'name=attic\npassword=long enough' && fail 'it went on without GitHub'
[[ "$(cat "$WORK/screen.status")" == 3 ]] || fail 'without GitHub it does not say that a person is needed:'
machine; touch "$WORK/github" "$WORK/approved"
answered $'name=x230\npassword=long enough' && fail 'it took a name that is taken'
[[ "$(cat "$WORK/screen.status")" == 3 ]] || fail 'for a name that is taken it does not say that a person is needed:'; says 'x230 is taken'
pass 'with its answers given it asks nothing, and ends where only a person can go on'

# ---- a computer installed again, and offices that are gone ------------------------------------------------------
listed() { # an office in the list already: name, port, Tailscale peer (none, off or on)
    python3 - "$WORK/seed/codex.json" "$WORK/signed-in" "$@" <<'PY'
import json, sys
codex, status, name, port, peer = sys.argv[1:]
book = json.load(open(codex))
book["offices"].append({"name": name, "machine": name, "port": int(port), "lan": None, "remote": None, "dataRepo": f"Me/agent-office-data-{name}", "metered": False, "backups": True, "robot": "pinwheel"})
json.dump(book, open(codex, "w"), indent=2)
if peer != "none":
    st = json.load(open(status))
    st["Peer"][name] = {"DNSName": f"{name}.fixture.ts.net.", "UserID": 1, "Online": peer == "on", "TailscaleIPs": ["100.64.0.9"]}
    json.dump(st, open(status, "w"))
PY
    git -C "$WORK/seed" -c user.name=t -c user.email=t@t commit -qam "$1"
    git -C "$WORK/seed" push -q origin HEAD:main 2>/dev/null
    echo "Agent Office data (made by the computer before)" >"$WORK/hub/agent-office-data-$1"
}
commits() { git --git-dir "$WORK/hub/codex.git" rev-list --count main; }

machine; listed attic 5104 off
setup $'Name=\ninstalled again?=yes\n[sudo] password: =mine\nPress Enter when you are done=\nnew office password=long enough\nagain:=long enough' || fail 'a computer installed again does not get its office back:'
says 'The office attic is running.'
[[ "$(offices)" == 'x230 studio attic' && "$(commits)" == 2 ]] || fail "the list was changed: $(offices)"
[[ "$(ls "$WORK/hub")" == $'agent-office-data-attic\ncodex.git\noffice' && "$(cat "$WORK/hub/agent-office-data-attic")" == 'Agent Office data (made by the computer before)' ]] \
    || fail 'its repository was made again or changed'
! grep -q '^gh repo create' "$WORK/calls" || fail 'it tried to make the repository again'
[[ "$(cat "$WORK/args")" == 'bin/agent-office.js --port 5104 --host tailnet --no-open' ]] || fail "it runs on another port than the list says: $(cat "$WORK/args")"
setup '' || fail 'run again after it was installed again:'
says 'The office attic is running.'
[[ "$(cat "$WORK/profile")" == 'attic 5104 Me/agent-office-data-attic' ]] || fail 'its profile is not looked after'
pass 'a computer installed again takes its name back, with the repository and the entry that are there'

machine; listed attic 5104 off
# Its old self was not removed there, so Tailscale gives it another name.
sed -i 's/"DNSName": "attic.fixture/"DNSName": "attic-1.fixture/; s/\("attic": {"DNSName": "attic\)-1/\1/' "$WORK/signed-in"
setup $'Name=\ninstalled again?=yes\n[sudo] password: =mine\nPress Enter when you are done=\nnew office password=long enough\nagain:=long enough' || fail 'a computer that Tailscale calls attic-1:'
says 'choose Remove from its menu'; says 'The office attic is running.'; says 'Tailscale calls this computer attic-1'
# Removed there only when it is not connected: a connected one is another computer, which would be cut off.
[[ "$(grep -c 'is not connected' "$WORK/screen")" == 2 ]] || fail 'it says to remove a computer there without looking whether it is connected:'
grep -q '^node bin/agent-office.js join attic .*--tailscale-hostname attic-1' "$WORK/calls" || fail 'the list is not told what Tailscale calls it'
setup '' || fail 'attic-1 run again:'
[[ "$(cat "$WORK/screen")" != *'calls this computer'* ]] || fail 'it says so a second time:'
pass 'with its old self still on Tailscale it works under the name it got there, and says once how to rename it'

machine; echo 'Agent Office data (made before the disk was wiped)' >"$WORK/hub/agent-office-data-attic"
setup $'Name=\ninstalled again?=yes\n[sudo] password: =mine\nPress Enter when you are done=\nnew office password=long enough\nagain:=long enough' || fail 'installed again after a setup that stopped halfway:'
works 'installed again after a setup that stopped halfway'
[[ "$(cat "$WORK/hub/agent-office-data-attic")" == *'before the disk was wiped)' ]] || fail 'its repository was made again'
machine; echo 'Agent Office data (another)' >"$WORK/hub/agent-office-data-attic"
sed -i 's/"Peer": {/"Peer": {"z": {"DNSName": "attic.fixture.ts.net.", "UserID": 1, "Online": true, "TailscaleIPs": ["100.64.0.9"]},/; s/"Self": {"DNSName": "attic\./"Self": {"DNSName": "attic-1./' "$WORK/signed-in"
setup $'Name=\ninstalled again?=yes\n[sudo] password: =mine\nPress Enter when you are done=\nName=cellar\n[sudo] password: =mine\nnew office password=long enough\nagain:=long enough' || fail 'the data of a computer that is on:'
says 'The office attic is on, on another computer'; says 'The office cellar is running.'
pass 'saved data without an office in the list is taken only on a yes, and never from a computer that is on'

machine; listed attic 5104 off
setup $'Name=\ninstalled again?=no\nName=cellar\n[sudo] password: =mine\nnew office password=long enough\nagain:=long enough' || fail 'no is not another name:'
says 'Choose another name.'; says 'The office cellar is running.'
pass 'a computer that is not that one chooses another name'

machine; listed attic 5104 on; cp "$WORK/signed-in" "$WORK/status"
setup $'Name=attic\nName=cellar\n[sudo] password: =mine\nnew office password=long enough\nagain:=long enough' || fail 'an office that is on:'
says 'attic is taken'; says 'The office cellar is running.'
[[ "$(cat "$WORK/screen")" != *'installed again?'* ]] || fail 'it asked to take over an office that is on'
grep -qx 'repo=Me/agent-office-data-cellar' "$WORK/home/.config/mint-dev-config/office" && [[ -e "$WORK/hub/agent-office-data-cellar" ]] || fail 'the new office got the data of the one that is on'
machine; listed attic 5104 on
setup $'Name=\ninstalled again?=yes\n[sudo] password: =mine\nPress Enter when you are done=\nnew office password=long enough\nagain:=long enough\nName=cellar\n[sudo] password: =mine\nnew office password=long enough\nagain:=long enough' || fail 'an office that turns out to be on:'
says 'The office attic is on, on another computer'; says 'The office cellar is running.'
[[ "$(cat "$WORK/screen")" != *'it is off'* ]] || fail 'before this computer is on Tailscale it says the other is off:'
[[ "$(offices)" == 'x230 studio attic cellar' && ! -e "$WORK/on/agent-office-attic.service" ]] || fail 'an office that is on was taken over'
pass 'an office that is on is never taken over'

machine; listed old 4700 none
setup || fail 'a first run beside an office that is gone:'
[[ "$(cat "$WORK/screen")" != *'Still to do'* ]] || fail 'an office that is gone is a thing to do here:'
pass 'an office in the list that is not on Tailscale is no thing to do for this computer'

machine
for ARGS in attic '--project o/r'; do
    if setup; then fail "setup $ARGS went on"; fi
    says 'It asks for the name'
done
unset ARGS
[[ ! -e "$WORK/home/.config/mint-dev-config/office" && ! -s "$WORK/calls" ]] || fail 'setup with an argument changed something'
pass 'a name or an option after setup is refused in words, and nothing is done'
