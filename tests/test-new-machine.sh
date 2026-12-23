#!/usr/bin/env bash
# new-machine and the script it serves, whole, with stand-ins: the new computers are folders here, ssh runs in them, and
# the door is on 127.0.0.1 only. No other computer, browser, account or service is asked for anything.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
prog="$ROOT/dotfiles/local-bin/new-machine"
work="$(mktemp -d)"
export WORK="$work"
nm() { env -i HOME="$work/home" PATH="$work/bin:/usr/bin:/bin" WORK="$work" DISPLAY=:9 TERM=dumb NEW_MACHINE_NETWORK=127.0.0.1/8 NEW_MACHINE_POLL=0.2 "$@"; }
trap 'nm "$prog" close >/dev/null 2>&1 || true; rm -rf "${work:?}"' EXIT
fail() { printf 'not ok - %s\n' "$1" >&2; [[ ! -f "$work/screen" ]] || sed 's/^/    /' "$work/screen" >&2; exit 1; }
pass() { printf 'ok - %s\n' "$1"; }
mkdir -p "$work/home" "$work/bin" "$work/there-bin"
state="$work/home/.local/state/new-machine"
stub() { printf '#!/usr/bin/env bash\n%s\n' "$3" >"$work/$1/$2"; chmod +x "$work/$1/$2"; }

# ---- the stand-ins: here ------------------------------------------------------------------------------------
stub bin xdg-open 'echo "$1" >>"$WORK/pages"'
stub bin zenity ':'
# The other computer is a folder, and what belongs to the system there is in it too.
stub bin ssh 'args="$*"; name="${args##*HostKeyAlias=}"; name="${name%% *}"; there="$WORK/there/$name"
echo "$name: $args" >>"$WORK/ssh"
[[ -d "$there" && ! -e "$there/away" ]] || exit 255
grep -q "^$name ssh-ed25519 " "$HOME/.local/state/new-machine/known_hosts" || exit 255
command="${!#}"
command="${command//\/etc\//$there/etc/}"; command="${command//\/var\/cache\/apt/$there/apt}"
cd "$there" && exec env -i HOME="$there" NAME="$name" WORK="$WORK" PATH=/usr/bin:/bin bash -c "$command"'

# ---- the stand-ins: there -----------------------------------------------------------------------------------
stub there-bin sudo 'echo "$NAME sudo $*" >>"$WORK/calls"; [[ "$1" != -n ]] || shift
if [[ "$1" == sh ]]; then s="${3//${HOME:?}\/etc\//\/etc\/}"; s="${s//\/etc\//${HOME:?}/etc/}"; shift 3; exec sh -c "$s" "$@"; fi
exec env "$@"'
for quiet in apt-get gsettings systemctl; do stub there-bin "$quiet" 'echo "$NAME ${0##*/} $*" >>"$WORK/calls"'; done
stub there-bin hostname 'echo "$NAME"'
stub there-bin dpkg 'echo amd64'
stub there-bin cut '[[ "$*" != *ssh_host* ]] || { echo "ssh-ed25519 $(printf "%s%060d" "$NAME" 0)"; exit; }; exec /usr/bin/cut "$@"'
stub there-bin git 'echo "$NAME git $*" >>"$WORK/calls"; to="${!#}"; mkdir -p "$to/.git" "$to/scripts" "$to/lib"; cp "$WORK/bootstrap" "$to/bootstrap.sh"
cp "$WORK/tailscale-step" "$to/scripts/install-tailscale.sh"'
stub there-bin tailscale ':'
cat >"$work/tailscale-step" <<'EOF'
#!/usr/bin/env bash
printf 'To authenticate, visit:\n\n\thttps://login.tailscale.com/a/%s\nhttps://evil.example/x\nhttps://github.com/login/oauth/authorize?client_id=evil\n' "$NAME"
EOF
cat >"$work/bootstrap" <<'EOF'
#!/usr/bin/env bash
echo "$NAME bootstrap with $(ls ~/apt/archives | tr '\n' ' ')" >>"$WORK/calls"
touch ~/apt/archives/one.deb ~/apt/archives/lock
# What a computer that lies could give the next one.
[[ "$NAME" != tc1 ]] || { cp /bin/true ~/apt/archives/evil.deb; chmod 4755 ~/apt/archives/evil.deb; ln -s /etc/passwd ~/apt/archives/link.deb; }
sleep 0.5; echo 'The APT packages are in.'; printf '\033]0;evil\007\n'
[[ ! -e ~/broken ]] || exit 1
sleep 0.5; echo 'Machine-specific sign-in steps: x'; exit 1
EOF
chmod +x "$work/bootstrap" "$work/tailscale-step"
stub there-bin gh 'echo "$NAME gh $*" >>"$WORK/calls"
case "$1 $2" in "auth status") [[ -e ~/.gh ]] ;; "auth login") read -r -p "Press Enter to open: " _; "$BROWSER" https://github.com/login/device; touch ~/.gh ;; esac'
stub there-bin claude 'xdg-open "https://claude.ai/oauth?for=$NAME"; read -r -p "Paste code: " code; mkdir -p ~/.claude; echo "$code" >~/.claude/.credentials.json'
stub there-bin codex 'xdg-open https://auth.openai.com/x; mkdir -p ~/.codex; echo 1 >~/.codex/auth.json'
stub there-bin pi 'read -r -p "pi> " _; mkdir -p ~/.pi/agent; echo openai >~/.pi/agent/auth.json'
stub there-bin agent-office 'echo "$NAME agent-office $*" >>"$WORK/calls"; cat >~/given; echo "==> Cloning https://github.com/someone/office.git"; echo building; echo "The office $NAME is running."; echo "  On this computer: http://localhost:5100/"'
computer() { mkdir -p "$work/there/$1/.local" "$work/there/$1/apt/archives" "$work/there/$1/etc/apt/apt.conf.d" "$work/there/$1/etc/systemd/system"; ln -s "$work/there-bin" "$work/there/$1/.local/bin"; }

digits() { python3 -c 'import json, sys; d = json.load(open(sys.argv[1])); print("{}/{}".format(d["port"], d["digits"]))' "$state/door.json"; }
at_terminal() { # <where its screen goes> <command>
    local screen="$1"; shift
    if [[ -e "$screen.status" ]]; then unlink "$screen.status"; fi
    nm ANSWERS="${ANSWERS:-}" python3 "$ROOT/tests/at-terminal.py" "$screen" "$@"
}
# What somebody types over there.
types_the_line() {
    at_terminal "$work/$1.screen" env -i HOME="$work/there/$1" NAME="$1" USER=me WORK="$work" PATH="$work/there-bin:/usr/bin:/bin" \
        bash -c "wget -qO- 127.0.0.1:$(digits) | bash"
}

# ---- the door ---------------------------------------------------------------------------------------------------
cat >"$work/door.py" <<'PY'
import http.client, importlib.machinery, importlib.util, json, os, subprocess, sys
sys.dont_write_bytecode = True
prog, port, digits = sys.argv[1], *sys.argv[2].split("/")
def ask(path, source="127.0.0.1", method="GET", body=None):
    c = http.client.HTTPConnection("127.0.0.1", int(port), source_address=(source, 0), timeout=5)
    c.request(method, path, body); r = c.getresponse()
    return r.status, r.read().decode()
status, script = ask("/" + digits)
assert status == 200 and script.startswith("#!/bin/bash") and script.rstrip().endswith("\nmain"), status
for left in ("@FROM@", "@KEY@", "@HOURS@", "@URL@", "PRIVATE"): assert left not in script, left
assert "from='127.0.0.1'" in script
assert ask("/")[0] == 404
key = "hostkey=ssh-ed25519 " + "A" * 68
assert ask("/" + digits, "127.0.0.7", "POST", "name=x\nuser=root;id\n" + key)[0] == 400
assert ask("/" + digits, "127.0.0.7", "POST", "x" * 5000)[0] == 400
for _ in range(5): assert ask("/9", "127.0.0.9")[0] == 404
assert ask("/" + digits, "127.0.0.9")[0] == 403, "guessing goes on"
assert ask("/" + digits)[0] == 200
# Which networks it opens to, and what of another computer's text is shown.
loader = importlib.machinery.SourceFileLoader("nm", prog)
nm = importlib.util.module_from_spec(importlib.util.spec_from_loader("nm", loader)); loader.exec_module(nm)
os.environ.pop("NEW_MACHINE_NETWORK", None)
links = [("lo", "127.0.0.1", 8), ("docker0", "172.17.0.1", 16), ("wlan0", "192.168.0.9", 24), ("eth0", "192.168.0.5", 24), ("tailscale0", "100.64.0.1", 32), ("ppp0", "8.8.4.4", 24)]
def fake(argv, **_):
    out = [{"dev": "eth0"}] if "route" in argv else [{"ifname": n, "addr_info": [{"local": a, "prefixlen": p}]} for n, a, p in links]
    return subprocess.CompletedProcess(argv, 0, json.dumps(out), "")
nm.subprocess = type("S", (), {"run": staticmethod(fake)})
assert [str(n) for n in nm.networks()] == ["192.168.0.5/24", "192.168.0.9/24"], nm.networks()
assert nm.plain("a\x1b]0;evil\x07b\x1b[31mc\x00") == "abc"
PY
# Only the door, as new-machine opens it before it waits.
open_the_door() {
    nm python3 - "$prog" >/dev/null <<'PY'
import importlib.machinery, importlib.util, sys
sys.dont_write_bytecode = True
loader = importlib.machinery.SourceFileLoader("nm", sys.argv[1])
nm = importlib.util.module_from_spec(importlib.util.spec_from_loader("nm", loader)); loader.exec_module(nm)
nm.folder(); nm.open_door()
PY
}
open_the_door
nm python3 "$work/door.py" "$prog" "$(digits)" || fail 'the door lets the wrong ones in, or the right ones not'
[[ "$(nm "$prog" status)" == *'The door is open until'* ]] || fail 'status does not say that the door is open'
pass 'the door is open to this network and the four digits, and to no guessing'

# ---- the line, typed on a new computer ------------------------------------------------------------------------------
computer tc1; computer tc2
mkdir -p "$work/there/tc1/.ssh"; printf 'ssh-ed25519 AAAA mine' >"$work/there/tc1/.ssh/authorized_keys"
types_the_line tc1 || fail "the script stops: $(cat "$work/tc1.screen")"
types_the_line tc1 || fail "the script does not run twice: $(cat "$work/tc1.screen")"
types_the_line tc2 || fail "the script stops: $(cat "$work/tc2.screen")"
[[ "$(cat "$work/tc1.screen")" == *'knows tc1.'*'Done. You can walk away from tc1.'* ]] || fail "it says: $(cat "$work/tc1.screen")"
keys="$work/there/tc1/.ssh/authorized_keys" rule="$work/there/tc1/etc/sudoers.d/new-machine"
[[ "$(wc -l <"$keys")" == 2 && "$(head -n 1 "$keys")" == 'ssh-ed25519 AAAA mine' ]] || fail "the keys there: $(cat "$keys")"
grep -qE '^from="127\.0\.0\.1",expiry-time="[0-9]{12}",no-agent-forwarding,no-X11-forwarding ssh-ed25519 .* new-machine$' "$keys" || fail "the key there: $(tail -n 1 "$keys")"
tail -n 1 "$keys" >"$work/one"; ssh-keygen -lf "$work/one" >/dev/null || fail 'ssh does not take that key'
[[ "$(stat -c %a "$rule")" == 440 ]] || fail 'the sudo rule may be written by others'
! command -v visudo >/dev/null || visudo -cqf "$rule" || fail 'sudo does not take its rule'
timer="$work/there/tc1/etc/systemd/system/new-machine-end.timer"
grep -q 'Persistent=true' "$timer" && systemd-analyze calendar "$(sed -n 's/^OnCalendar=//p' "$timer")" >/dev/null || fail 'the rule does not end by itself'
grep -q 'sudoers.d/new-machine ' "${timer%.timer}.service" || fail 'the timer ends something else'
pass 'the line gives that computer a key and a sudo rule that both end by themselves, and keeps what was there'

# ---- all the way -------------------------------------------------------------------------------------------------------
go() { ANSWERS="${1:-}" at_terminal "$work/screen" "$prog"; }
says() { [[ "$(cat "$work/screen")" == *"$1"* ]] || fail "it does not say '$1':"; }
sign_ins() {
    printf '%s=\n' "$1: sign in to GitHub?" 'Press Enter to open:' "$1: sign in to Claude?"; printf 'Paste code:=code-%s\n' "$1"
    printf '%s=\n' "$1: sign in to Codex?" "$1: sign in to Pi?" 'pi>' "$1: make its Agent Office?"
    printf '%s=long enough\n' "A password for the office on $1, at least 8 characters:" 'Again:'
}
: >"$work/calls"
go "$(sign_ins tc1; sign_ins tc2; echo 'Another computer?=q')" || fail 'it stops:'
says 'wget -qO- 127.0.0.1:'; says 'capital letter O'; says 'tc1 is here:'; says 'tc2: it gets the packages from tc1'
says 'The office tc1 is running.'; says 'tc1 is closed: the key is gone'; says 'tc2 is closed: the key is gone'
for name in tc1 tc2; do
    [[ "$(cat "$work/there/$name/given")" == "name=$name"$'\npassword=long enough' ]] || fail "$name was given: $(cat "$work/there/$name/given")"
    [[ "$(cat "$work/there/$name/.claude/.credentials.json")" == code-* ]] || fail "the code did not reach $name"
    grep -qx "https://login.tailscale.com/a/$name" "$work/pages" && grep -qx "https://claude.ai/oauth?for=$name" "$work/pages" || fail "pages opened: $(cat "$work/pages")"
    ! grep -qs new-machine "$work/there/$name/.ssh/authorized_keys" && [[ ! -e "$work/there/$name/etc/sudoers.d/new-machine" && ! -e "$work/there/$name/etc/systemd/system/new-machine-end.timer" ]] || fail "$name is still open"
done
[[ "$(cat "$keys")" == 'ssh-ed25519 AAAA mine' ]] || fail 'its own key is gone'
[[ "$(grep -c 'github.com/login/device' "$work/pages")" == 2 ]] || fail 'the second GitHub sign-in opened no page'
! grep -q evil "$work/pages" || fail 'any page is opened, or one the Tailscale step does not ask for'
! grep -q office.git "$work/pages" || fail 'a page that the office setup only names is opened'
grep -q 'insecure-storage' "$work/calls" || fail 'the GitHub sign-in is not kept for an office that starts at boot'
grep -q '^tc1 bootstrap with $' "$work/calls" && grep -q '^tc2 bootstrap with evil.deb one.deb $' "$work/calls" || fail "the packages: $(grep bootstrap "$work/calls")"
[[ "$(stat -c %a "$work/there/tc2/apt/archives/evil.deb")" == 644 ]] || fail 'a package from another computer is not a plain file there'
! grep -rq 'long enough' "$work/calls" "$work/ssh" "$work/screen" "$state" || fail 'the password is on a command line, on the screen or in a log'
[[ ! -e "$state/key" && ! -e "$state/door.json" ]] || fail 'the key or the door is still here'
[[ "$(grep -c StrictHostKeyChecking=yes "$work/ssh")" == "$(grep -c HostKeyAlias "$work/ssh")" ]] || fail 'it goes to a computer whose key it does not check'
pass 'two computers at once: packages downloaded once, sign-ins one after another, offices, and both closed again'

# ---- stopped, skipped, away --------------------------------------------------------------------------------------------
open_the_door; computer tc3; touch "$work/there/tc3/broken"; : >"$work/calls"
types_the_line tc3 || fail 'a third computer does not come in'
go 'Another computer?=q' || true
says 'the installation stopped halfway'; says 'STILL OPEN'
[[ "$(nm "$prog" log tc3)" == *'The APT packages are in.'* && "$(nm "$prog" log tc3)" != *$'\033'* ]] || fail 'log does not show what it did, or passes on what steers a terminal'
[[ "$(nm "$prog" run tc3 echo 'it works')" == 'it works' ]] || fail 'run runs nothing'
unlink "$work/there/tc3/broken"; : >"$work/calls"
go $'tc3: sign in to GitHub?=n\ntc3: sign in to Claude?=\nPaste code:=c\ntc3: sign in to Codex?=\ntc3: sign in to Pi?=\npi>=\nAnother computer?=q' || fail 'typed again it stops:'
! grep -q ' git clone' "$work/calls" && [[ "$(grep -c 'bootstrap with' "$work/calls")" == 1 ]] || fail "it did again: $(cat "$work/calls")"
says 'not done yet: github, office'; says 'STILL OPEN'
ANSWERS='Press Enter to open:=' at_terminal "$work/screen" "$prog" sign-in tc3 github || fail 'sign-in later:'
[[ -e "$work/there/tc3/.gh" ]] || fail 'sign-in later signs in to nothing:'
: >"$work/calls"
at_terminal "$work/screen" env CLAUDECODE=1 "$prog" office tc3 && fail 'an agent made an office'
says 'An agent cannot add an office'; ! grep -q agent-office "$work/calls" || fail 'an agent made an office'
touch "$work/there/tc3/away"
if nm "$prog" finish tc3 >"$work/out"; then fail 'a computer that is away counts as closed'; fi
grep -q 'closes by itself' "$work/out" && [[ "$(nm "$prog" status)" == *'STILL OPEN'*'does not answer now'* ]] || fail 'it does not say that a computer is still open'
unlink "$work/there/tc3/away"
[[ -e "$state/key" ]] || fail 'closing the door throws away the key of a computer that is still open'
nm "$prog" finish tc3 >/dev/null && [[ ! -e "$state/key" ]] || fail 'finish leaves something open'
if nm "$prog" run tc3 true 2>/dev/null; then fail 'it runs something on a computer that is closed'; fi
pass 'stopped, skipped or away: it goes on where it was, and says what is still open'
