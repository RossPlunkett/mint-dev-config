#!/usr/bin/env bash
set -euo pipefail

# Tailscale on this machine, for good: started at boot, signed in once, and this machine's Agent Office (if it has one)
# linked to the others over it by itself. Run it again whenever something is wrong; what is right already stays as it is.
#
#   install-tailscale.sh [--me <office>] [--port <the office's port>]      asks for sudo, and once for the sign-in
#
# With an office, agent-office tailscale (office-5379 tailscale) gives both. It never opens anything to the internet.
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
me='' port=''
while (($#)); do
    case "$1" in
        --me) me="${2:?--me needs an office}"; shift 2 ;;
        --port) port="${2:?--port needs a port}"; shift 2 ;;
        *) sed -n '4,9s/^# \{0,1\}//p' "$0" >&2; exit 2 ;;
    esac
done
check() { "$here/tailscale-check.py" ${me:+--me "$me"} ${port:+--port "$port"} "$@"; }
command -v tailscale >/dev/null || { printf 'Tailscale is missing. bootstrap.sh installs it, or: sudo apt-get install tailscale\n' >&2; exit 1; }

name="$(check --name)" user="$(id -un)"
if ! systemctl -q is-enabled tailscaled 2>/dev/null || ! systemctl -q is-active tailscaled; then sudo systemctl enable --now tailscaled; fi
for _ in 1 2 3 4 5; do state="$(check --state)"; [[ "$state" == none || "$state" == NoState || "$state" == Starting ]] || break; sleep 1; done
case "$state" in
    Running) ;;
    # Everything it was told before still holds.
    Stopped) sudo tailscale up ;;
    *)
        printf 'Open the link that comes now, and sign in with the account your other machines use.\n'
        sudo tailscale up --ssh --hostname="$name" --operator="$user" ;;
esac
# SSH from your own machines, the name the other offices look for, and this user may ask Tailscale to serve the page.
sudo tailscale set --ssh --hostname="$name" --operator="$user"

if [[ -n "$port" ]]; then
    serving="$(tailscale serve status --json 2>/dev/null | python3 -c '
import json, sys
try: web = (json.load(sys.stdin) or {}).get("Web") or {}
except ValueError: web = {}
print(next((s["Handlers"]["/"].get("Proxy", "something") for at, s in web.items() if at.endswith(":443") and "/" in (s.get("Handlers") or {})), ""))')"
    if [[ -n "$serving" && "$serving" != "http://127.0.0.1:$port" ]]; then
        printf 'Tailscale serves something else at https on this machine (%s): the office keeps to http. To give it the address: tailscale serve --bg --https=443 http://127.0.0.1:%s\n' "$serving" "$port"
    elif [[ -z "$serving" ]] && ! timeout 60 tailscale serve --bg --yes --https=443 "http://127.0.0.1:$port"; then
        printf 'The page has no https address, which a phone needs for its microphone. Turn on MagicDNS and HTTPS Certificates at\n    https://login.tailscale.com/admin/dns\nand run this again. (Machine names then stand in the public register of certificates.) The offices link without it.\n'
    fi
    page="$(check --page)"
    [[ -z "$page" ]] || printf 'This office, from your other machines: %s\n' "$page"
fi

if tailscale status --json 2>/dev/null | python3 -c 'import json, sys; sys.exit(0 if (json.load(sys.stdin).get("Self") or {}).get("KeyExpiry") else 1)'; then
    printf 'One thing only you can do, or this machine drops out after some months: open\n    https://login.tailscale.com/admin/machines\nfind %s, and choose "Disable key expiry" from its menu (the three dots).\n' "$name"
fi
check && printf 'Tailscale is up, now and at every start of this machine.\n'
