#!/usr/bin/env bash
# Tailscale for the Agent Offices, with stand-ins for tailscale, sudo and systemctl: what is said when it is wrong, the
# one step that sets it up, and an update that would cut offices off. This machine's own Tailscale is never asked.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
fail() { printf 'not ok - %s\n' "$1" >&2; exit 1; }
pass() { printf 'ok - %s\n' "$1"; }
mkdir -p "$work/bin" "$work/home/office-codex"
unset "${!AGENT_OFFICE_@}" "${!OFFICE_5379_@}" PORT
export HOME="$work/home" PATH="$work/bin:$PATH" WORK="$work"
stub() { printf '#!/usr/bin/env bash\n%s\n' "$2" >"$work/bin/$1"; chmod +x "$work/bin/$1"; }
stub sudo 'echo "sudo $*" >>"$WORK/calls"; "$@"'
stub systemctl 'echo "systemctl $*" >>"$WORK/calls"; [[ "$*" != *is-enabled* || -e "$WORK/enabled" ]]; r=$?; [[ "$*" != *"enable --now"* ]] || touch "$WORK/enabled"; exit $r'
stub loginctl 'echo yes'
stub tailscale 'case "$*" in
    "status --json") cat "$WORK/status" ;;
    "serve status --json") cat "$WORK/serve" 2>/dev/null || echo "{}" ;;
    *) echo "tailscale $*" >>"$WORK/calls"
        case "$1" in
            up) cp "$WORK/good" "$WORK/status" ;;
            serve) [[ ! -e "$WORK/no-https" ]] || exit 1
                echo "{\"Web\": {\"x230.fixture.ts.net:443\": {\"Handlers\": {\"/\": {\"Proxy\": \"${!#}\"}}}}}" >"$WORK/serve" ;;
        esac ;;
esac'
check() { "$ROOT/scripts/tailscale-check.py" --me x230 --port 4700 "$@"; }
node() { printf '{"HostName": "%s", "DNSName": "%s.fixture.ts.net.", "UserID": 1%s}' "$1" "$1" "${2:-}"; }
status() { printf '{"BackendState": "%s", "Self": %s, "Peer": {%s}}' "$1" "$2" "$3" >"$work/status"; }
both="\"a\": $(node railway-1), \"b\": $(node raspberrypi)"
echo '{"version": 1, "offices": [{"name": "x230", "machine": "x230"}, {"name": "head", "machine": "railway-1"}, {"name": "raspberrypi", "machine": "raspberrypi"}]}' >"$HOME/office-codex/codex.json"
says() { # <the words> <the fix>, of the status now
    local out
    if out="$(check)"; then fail "nothing is wrong, instead of: $1"; fi
    [[ "$out" == *"$1"*$'\n    '*"$2"* && "$(wc -l <<<"$out")" == 2 ]] || fail "instead of '$1' and '$2' it says: $out"
}

up="sudo tailscale up --ssh --hostname=x230 --operator=$(id -un)"
soon="$(date -u -d '+5 days' +%FT%TZ)" past="$(date -u -d '-1 day' +%FT%TZ)" far="$(date -u -d '+100 days' +%FT%TZ)"
: >"$work/status"; says 'not running' 'sudo systemctl enable --now tailscaled'
status Stopped "$(node x230)" ''; says 'switched off' 'sudo tailscale up'
status NeedsLogin '{}' ''; says 'signed out' "$up"
status NeedsLogin "$(node x230 ", \"KeyExpiry\": \"$past\"")" ''; says 'has expired' "$up --force-reauth"
status NeedsMachineAuth "$(node x230)" ''; says 'let into' 'Approve x230'
status Running "$(node x230 ", \"KeyExpiry\": \"$soon\"")" "$both"; says "runs out on ${soon%T*}" 'Disable Key Expiry for x230'
check --links >/dev/null || fail 'a sign-in that runs out next week cuts nobody off today'
status Running "$(node x230-1)" "$both"; says 'called x230-1' 'sudo tailscale set --hostname=x230'
status Running "$(node x230)" "\"p\": $(node phone)"; says 'another account' "$up --force-reauth"
status Running "$(node x230)" "\"a\": $(node railway-1)"; says 'raspberrypi is not on your Tailscale' 'On raspberrypi: sudo tailscale up'
# The office here is found by its machine as well as its name, as the office finds itself.
sed -i 's/"name": "x230"/"name": "laptop"/' "$HOME/office-codex/codex.json"
says 'raspberrypi is not on your Tailscale' 'On raspberrypi: sudo tailscale up'
sed -i 's/"name": "laptop"/"name": "x230"/' "$HOME/office-codex/codex.json"
status Running "$(node x230)" "\"a\": $(node railway-1), \"b\": $(node raspberrypi | sed 's/"UserID": 1/"UserID": 2/')"; says 'under another account' 'On raspberrypi:'
status Running "$(node x230 ", \"KeyExpiry\": \"$far\"")" "$both"
[[ -z "$(check)" ]] || fail 'something is wrong with a good one'
cp "$work/status" "$work/good"
pass 'whatever is wrong with Tailscale is said, with the one command that puts it right'

# The one step: started at boot, signed in with the office's name, no sudo from then on, the page over https.
status NeedsLogin '{}' ''; : >"$work/calls"
out="$("$ROOT/scripts/install-tailscale.sh" --me x230 --port 4700)"
grep -qx "$up" "$work/calls" && grep -q 'sudo systemctl enable --now tailscaled' "$work/calls" || fail "signing in ran: $(cat "$work/calls")"
grep -qx 'tailscale serve --bg --yes --https=443 http://127.0.0.1:4700' "$work/calls" || fail 'the page is not served'
[[ "$out" == *'https://x230.fixture.ts.net'* && "$out" == *'Disable key expiry'* ]] || fail "it says: $out"
: >"$work/calls"
"$ROOT/scripts/install-tailscale.sh" --me x230 --port 4700 >/dev/null
! grep -qE 'tailscale (up|serve)|enable --now' "$work/calls" || fail "a second run ran: $(cat "$work/calls")"
sed -i 's/4700/3000/' "$work/serve"
[[ "$("$ROOT/scripts/install-tailscale.sh" --me x230 --port 4700)" == *'something else'* ]] && ! grep -q 'tailscale serve' "$work/calls" || fail 'what was served there before is taken away'
rm "$work/serve"; touch "$work/no-https"
out="$("$ROOT/scripts/install-tailscale.sh" --me x230 --port 4700)" || fail 'an account without certificates stops it'
[[ "$out" == *admin/dns* && "$out" == *'http://x230.fixture.ts.net:4700'* ]] || fail "without certificates it says: $out"
! grep -rq 'funnel' "$work/calls" || fail 'funnel was used'
# A machine the others know by another name keeps it while no list of offices says so.
mv "$HOME/office-codex" "$work/away"; status Running "$(node felixpad)" "$both"
[[ "$(check --name)" == felixpad ]] || fail 'it would be renamed'
mv "$work/away" "$HOME/office-codex"
pass 'one step sets it up, does nothing twice, and never opens it to the internet'

# An update that would leave the office without the others is refused before anything stops or changes.
origin="$work/origin" export_git=(-c user.name=t -c user.email=t@t)
git init -q -b dev "$origin"; echo dist >"$origin/.gitignore"; git -C "$origin" add -A; git -C "$origin" "${export_git[@]}" commit -q --allow-empty -m old
for launcher in agent-office office-5379; do
    case "$launcher" in
        agent-office) install="$HOME/agent-office-x230"; run() { AGENT_OFFICE_MACHINE=x230 "$ROOT/dotfiles/local-bin/agent-office" "$@"; } ;;
        *) install="$HOME/agent-office-5379"; run() { "$ROOT/dotfiles/local-bin/office-5379" "$@"; } ;;
    esac
    git -C "$origin" checkout -q dev; git clone -q "$origin" "$install"
done
mkdir -p "$origin/src/server"; touch "$origin/src/server/tailnet-listener.ts"
git -C "$origin" add -A; git -C "$origin" "${export_git[@]}" commit -q -m 'over Tailscale only'
stub npm 'echo "npm $*" >>"$WORK/calls"; mkdir -p dist/server/server; touch dist/server/server/{cli,install-cli}.js'
stub node 'echo "node $*" >>"$WORK/calls"'
for launcher in agent-office office-5379; do
    case "$launcher" in
        agent-office) install="$HOME/agent-office-x230" me=x230; run() { AGENT_OFFICE_MACHINE=x230 "$ROOT/dotfiles/local-bin/agent-office" "$@"; } ;;
        *) install="$HOME/agent-office-5379" me=inspiron; run() { "$ROOT/dotfiles/local-bin/office-5379" "$@"; } ;;
    esac
    : >"$work/calls"; before="$(git -C "$install" rev-parse HEAD)"
    status NeedsLogin '{}' ''
    if out="$(run update 2>&1)"; then fail "$launcher took the update while signed out"; fi
    [[ "$out" == *'nothing was changed'*'signed out'*"$launcher tailscale"* && "$(git -C "$install" rev-parse HEAD)" == "$before" ]] || fail "$launcher update says: $out"
    ! grep -q npm "$work/calls" || fail "$launcher built a refused update"
    if [[ "$me" == x230 ]]; then
        status Running "$(node x230)" "\"a\": $(node railway-1)"
        if out="$(run update 2>&1)"; then fail 'updated although raspberrypi would be cut off'; fi
        [[ "$out" == *'raspberrypi is not on your Tailscale'* ]] || fail "it says: $out"
    fi
    run update --anyway >/dev/null 2>&1 || fail "$launcher update --anyway refused"
    [[ -f "$install/src/server/tailnet-listener.ts" ]] || fail "$launcher did not update"
    grep -qx 'node bin/agent-office.js install-cli' "$work/calls" || fail "$launcher does not put the office's commands on PATH"
    status NeedsLogin '{}' ''
    run update >/dev/null 2>&1 || fail "$launcher: the next update is refused too, with nothing left to lose"
done
pass 'an update that would cut offices off is refused, before anything stops or changes'
