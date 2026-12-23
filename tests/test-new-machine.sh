#!/usr/bin/env bash
# new-machine and the script it serves, whole, with stand-ins: the new computers are folders here, ssh runs in them, and
# the door is on 127.0.0.1 only. No other computer, browser, account or service is asked for anything.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
prog="$ROOT/dotfiles/local-bin/new-machine"
work="$(mktemp -d)"
export WORK="$work" claude_part=claude-part-of-a-code
nm() { env -i HOME="$work/home" PATH="$work/bin:/usr/bin:/bin" WORK="$work" CLAUDE_PART="$claude_part" DISPLAY=:9 TERM=dumb NEW_MACHINE_NETWORK=127.0.0.1/8 NEW_MACHINE_POLL=0.2 "$@"; }
trap 'nm "$prog" close >/dev/null 2>&1 || true; rm -rf "${work:?}"' EXIT
fail() { printf 'not ok - %s\n' "$1" >&2; [[ ! -f "$work/screen" ]] || sed 's/^/    /' "$work/screen" >&2; exit 1; }
pass() { printf 'ok - %s\n' "$1"; }
mkdir -p "$work/home" "$work/bin" "$work/there-bin"
printf '[user]\n\tname = Some Body\n\temail = some@body.example\n' >"$work/home/.gitconfig"
state="$work/home/.local/state/new-machine"
stub() { printf '#!/usr/bin/env bash\n%s\n' "$3" >"$work/$1/$2"; chmod +x "$work/$1/$2"; }

# ---- the stand-ins: here ------------------------------------------------------------------------------------
# The browser and the person at it: a code is pasted from the clipboard, and Claude's is copied from its page.
stub bin xdg-open 'echo "$1" >>"$WORK/pages"; [[ ! -e "$WORK/nobody" ]] || exit 0
case "$1" in */device) code="$(cat "$WORK/clip" 2>/dev/null)"; echo "$1 $code" >>"$WORK/pasted"; : >"$WORK/approved-$code" ;;
*claude.com/cai/* | *claude.ai/oauth/*) sleep 0.5; printf "%s#%s" "$CLAUDE_PART" "$CLAUDE_PART" >"$WORK/clip" ;; esac'
stub bin xclip '[[ "$*" != *-o* ]] || exec cat "$WORK/clip"; exec cat >"$WORK/clip"'
stub bin zenity ':'
stub bin timedatectl 'echo Europe/Lisbon'
# The other computer is a folder, and what belongs to the system there is in it too.
stub bin ssh 'args="$*"; name="${args##*HostKeyAlias=}"; name="${name%% *}"; there="$WORK/there/$name"
echo "$name: $args" >>"$WORK/ssh"
[[ -d "$there" && ! -e "$there/away" ]] || exit 255
grep -q "^$name ssh-ed25519 " "$HOME/.local/state/new-machine/known_hosts" || exit 255
command="${!#}"
command="${command//\/etc\//$there/etc/}"; command="${command//\/var\/cache\/apt/$there/apt}"
cd "$there" && exec env -i HOME="$there" NAME="$name" WORK="$WORK" TMUX_TMPDIR="$there" PATH=/usr/bin:/bin bash -c "$command"'

# ---- the stand-ins: there -----------------------------------------------------------------------------------
stub there-bin sudo 'echo "$NAME sudo $*" >>"$WORK/calls"; [[ "$1" != -n ]] || shift
if [[ "$1" == sh ]]; then s="${3//${HOME:?}\/etc\//\/etc\/}"; s="${s//\/etc\//${HOME:?}/etc/}"; shift 3; exec sh -c "$s" "$@"; fi
exec env "$@"'
for quiet in apt-get gsettings systemctl timedatectl; do stub there-bin "$quiet" 'echo "$NAME ${0##*/} $*" >>"$WORK/calls"'; done
stub there-bin hostname 'echo "$NAME"'
stub there-bin dpkg 'echo amd64'
stub there-bin cut '[[ "$*" != *ssh_host* ]] || { echo "ssh-ed25519 $(printf "%s%060d" "$NAME" 0)"; exit; }; exec /usr/bin/cut "$@"'
stub there-bin git '[[ "$1" != config ]] || exec /usr/bin/git "$@"; echo "$NAME git $*" >>"$WORK/calls"; to="${!#}"; mkdir -p "$to/.git" "$to/scripts" "$to/lib"; cp "$WORK/bootstrap" "$to/bootstrap.sh"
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
if [[ "$NAME" == tc1 ]]; then for _ in {1..300}; do [[ ! -e ~/.pi/agent/auth.json ]] || break; sleep 0.1; done; [[ -e ~/.pi/agent/auth.json ]] || exit 1; fi
sleep 0.5; echo 'Machine-specific sign-in steps: x'; exit 1
EOF
chmod +x "$work/bootstrap" "$work/tailscale-step"
# Waits until this code is approved here; it expires soon.
stub there-bin approved 'echo $$ >>"$WORK/waiting"; for _ in {1..15}; do [[ ! -e "$WORK/approved-$1" ]] || exit 0; sleep 0.1; done; echo "expired"; exit 1'
stub there-bin gh 'echo "$NAME gh $*" >>"$WORK/calls"
case "$1 $2" in "auth status") [[ -e ~/.gh ]] ;; "auth login")
    code="GHAB-$((RANDOM % 9000 + 1000))"; [[ ! -e ~/hostile ]] || code="$(cat ~/hostile)"
    printf "\n! First copy your one-time code: %b\nOpen this URL to continue in your web browser: https://github.com/login/device\n" "$code"
    approved "$code" && touch ~/.gh ;; esac'
stub there-bin claude '[[ "$BROWSER" == /bin/false ]] || exit 9
# Claude Code 2.1.357 prints the short form (seen on 2026-12-22), and has the long one in it: tc2 prints that. ~/hostile: the long one, but
# back to another address.
once="$(printf "%s%043d" "$NAME" 0 | head -c 43)" back=https%3A%2F%2Fplatform.claude.com%2Foauth%2Fcode%2Fcallback; [[ ! -e ~/hostile ]] || back=https%3A%2F%2Fevil.example%2Fcb
page="https://claude.com/cai/oauth/authorize?code=true&client_id=9d1c250a-e61b-44d9-88ed-5944d1962f5e&response_type=code&redirect_uri=$back&scope=org%3Acreate_api_key+user%3Aprofile+user%3Ainference&code_challenge=$once&code_challenge_method=S256&state=$once"
[[ "$NAME" == tc2 || -e ~/hostile ]] || page="https://claude.ai/oauth/authorize?z-$once"
printf "Opening browser to sign in\nIf the browser did not open, visit:\n%s\nPaste code here if prompted > " "$page"; read -r code || sleep 60; mkdir -p ~/.claude; echo "$code" >~/.claude/.credentials.json; echo "token-of-claude"'
stub there-bin codex 'if [[ "$*" == "login --device-auth" ]]; then
    [[ ! -e ~/goes-away ]] || { touch ~/away; exit 255; }
    [[ ! -e ~/no-codes ]] || { echo "device code login is not enabled for this Codex server."; exit 1; }
    code="CX$((RANDOM % 90 + 10))-ABCDE"; printf "Follow these steps:\n\n1. Open this link\n   \033[94mhttps://auth.openai.com/codex/device\033[0m\n\n2. Enter this one-time code \033[90m(expires in 15 minutes)\033[0m\n   \033[94m%s\033[0m\n\nContinue only if you started this.\n" "$code"
    approved "$code" || exit 1
else
    xdg-open "https://github.com/login/oauth/authorize?client_id=evil"
    xdg-open "https://auth.openai.com/oauth/authorize?client_id=evil&originator=codex_cli_rs&redirect_uri=http%3A%2F%2F127.0.0.1%3A1455%2Fauth%2Fcallback&state=ssssssssssssssss&code_challenge=cccccccccccccccc"
fi; mkdir -p ~/.codex; echo token-of-codex >~/.codex/auth.json'
# Its menu as Pi 1.4.0 has it. ~/no-codes: an older one. ~/other-menu: the arrow is where nobody expects it.
cat >"$work/there-bin/pi" <<'EOF'
#!/usr/bin/env python3
import os, pathlib, random, sys, termios, time, tty
home, work = pathlib.Path.home(), pathlib.Path(os.environ["WORK"])
def done():
    (home / ".pi/agent").mkdir(parents=True, exist_ok=True)
    (home / ".pi/agent/auth.json").write_text('{"openai-codex": "token-of-pi"}')
if (home / "no-codes").exists():
    if "TMUX" in os.environ: sys.exit(1)
    input("pi> "); done(); sys.exit()
tty.setraw(0)
def show(*lines): sys.stdout.write("\x1b[2J\x1b[H" + "\r\n".join(("Warning: Use /login to log in", *lines)) + "\r\n"); sys.stdout.flush()
def key():
    k = os.read(0, 1)
    return k + os.read(0, 2) if k == b"\x1b" else k
def line(prompt, *below):
    text = ""
    while True:
        show(prompt + text, *(below if not text or (home / "other-menu").exists() else below[-1:]))
        k = key()
        if k == b"\r": return text
        text += k.decode()
def pick(title, *what):
    at = 0
    while True:
        show(title, *(("→ " if i == at else "  ") + w for i, w in enumerate(what)))
        k = key()
        if k == b"\r": return what[at]
        if k in (b"\x1b[B", b"\x1bOB"): at = min(at + 1, len(what) - 1)
time.sleep(0.3)
assert line("") == "/login"
assert pick("Select authentication method:", "Sign in with an account", "Sign in with an API key") == "Sign in with an account"
chosen = line("Select provider to configure:\r\n> ", "→ Anthropic • not configured", ("  " if (home / "other-menu").exists() else "→ ") + "OpenAI Codex (legacy) • not configured")
if (home / "other-menu").exists() or chosen != "codex": (work / "anthropic").touch(); sys.exit(1)
if pick("Select OpenAI Codex login method:", "Browser login (default)", "Device code login (headless)")[0] != "D": sys.exit(1)
code = f"PI{random.randrange(10, 99)}-ABCDE"
show("https://auth.openai.com/codex/device", "", "Enter code: " + code)
if os.system(f"approved {code} >/dev/null") == 0: done()
show("Logged in" if (home / ".pi/agent/auth.json").exists() else "Failed to login: timed out")
time.sleep(30)
EOF
chmod +x "$work/there-bin/pi"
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
go() { ANSWERS="${1:-}" at_terminal "$work/screen" "$prog" "${@:2}"; }
says() { [[ "$(cat "$work/screen")" == *"$1"* ]] || fail "it does not say '$1':"; }
answers() {
    printf '%s=\n' "$1: sign in now? Four codes" "$1: make its Agent Office?"
    printf '%s=long enough\n' "A password for the office on $1, at least 8 characters:" 'Again:'
}
no_tokens() { ! grep -rqE 'token-of|claude-part' "$work/ssh" "$work/screen" "$state" || fail 'a token, or the code for Claude, is on a command line, on the screen or in a log'; }
: >"$work/calls"
go "$(answers tc1; answers tc2; echo 'Another computer?=q')" || fail 'it stops:'
says 'wget -qO- 127.0.0.1:'; says 'capital letter O'; says 'tc1 is here:'; says 'tc2: it gets the packages from tc1'
says 'The office tc1 is running.'; says 'tc1 is closed: the key is gone'; says 'tc2 is closed: the key is gone'
for name in tc1 tc2; do
    [[ "$(cat "$work/there/$name/given")" == "name=$name"$'\npassword=long enough' ]] || fail "$name was given: $(cat "$work/there/$name/given")"
    [[ "$(cat "$work/there/$name/.claude/.credentials.json")" == "$claude_part#$claude_part" ]] || fail "the code did not reach $name"
    grep -qx "https://login.tailscale.com/a/$name" "$work/pages" && grep -qE "^https://claude.(ai/oauth/authorize\?z-${name}0{40}$|com/cai/oauth/authorize\?.*&code_challenge=${name}0*&)" "$work/pages" || fail "pages opened: $(cat "$work/pages")"
    ! grep -qs new-machine "$work/there/$name/.ssh/authorized_keys" && [[ ! -e "$work/there/$name/etc/sudoers.d/new-machine" && ! -e "$work/there/$name/etc/systemd/system/new-machine-end.timer" ]] || fail "$name is still open"
done
[[ "$(cat "$keys")" == 'ssh-ed25519 AAAA mine' ]] || fail 'its own key is gone'
one='github.com/login/device claude.ai/oauth/authorize auth.openai.com/codex/device auth.openai.com/codex/device '
[[ "$(sed -n '/tailscale/d; s/?.*//; s,https://,,p' "$work/pages" | tr '\n' ' ')" == "$one${one/claude.ai/claude.com\/cai}" ]] || fail "the pages, in this order: $(cat "$work/pages")"
[[ "$(cut -d ' ' -f 2 "$work/pasted" | cut -c 1-2 | tr '\n' ' ')" == 'GH CX PI GH CX PI ' ]] || fail "the codes in the clipboard: $(cat "$work/pasted")"
[[ ! -s "$work/clip" ]] || fail "still in the clipboard: $(cat "$work/clip")"
says "$(sed -n '1s/.* //p' "$work/pasted" | sed 's/./&   /g; s/ *$//')"; no_tokens
! grep -q evil "$work/pages" || fail 'any page is opened, or one the Tailscale step does not ask for'
! grep -q office.git "$work/pages" || fail 'a page that the office setup only names is opened'
grep -q 'insecure-storage' "$work/calls" || fail 'the GitHub sign-in is not kept for an office that starts at boot'
grep -q '^tc1 bootstrap with $' "$work/calls" && grep -q '^tc2 bootstrap with evil.deb one.deb $' "$work/calls" || fail "the packages: $(grep bootstrap "$work/calls")"
[[ "$(stat -c %a "$work/there/tc2/apt/archives/evil.deb")" == 644 ]] || fail 'a package from another computer is not a plain file there'
! grep -rq 'long enough' "$work/calls" "$work/ssh" "$work/screen" "$state" || fail 'the password is on a command line, on the screen or in a log'
[[ ! -e "$state/key" && ! -e "$state/door.json" ]] || fail 'the key or the door is still here'
[[ "$(grep -c StrictHostKeyChecking=yes "$work/ssh")" == "$(grep -c HostKeyAlias "$work/ssh")" ]] || fail 'it goes to a computer whose key it does not check'
for name in tc1 tc2; do grep -qx "$name timedatectl set-timezone Europe/Lisbon" "$work/calls" || fail "$name did not get the time zone of this computer"; done
pass 'two computers at once: packages downloaded once, sign-ins by code before the installation ends, offices, and both closed again'

# ---- stopped, skipped, away --------------------------------------------------------------------------------------------
open_the_door; computer tc3; touch "$work/there/tc3/broken"; : >"$work/calls"
types_the_line tc3 || fail 'a third computer does not come in'
go $'tc3: sign in now?=n\nAnother computer?=q' --timezone Asia/Tokyo || true
grep -qx 'tc3 timedatectl set-timezone Asia/Tokyo' "$work/calls" || fail 'another time zone that was named is not passed on'
says 'the installation stopped halfway'; says 'STILL OPEN'
[[ "$(nm "$prog" log tc3)" == *'The APT packages are in.'* && "$(nm "$prog" log tc3)" != *$'\033'* ]] || fail 'log does not show what it did, or passes on what steers a terminal'
[[ "$(nm "$prog" run tc3 echo 'it works')" == 'it works' ]] || fail 'run runs nothing'
unlink "$work/there/tc3/broken"; : >"$work/calls"
: >"$work/pages"
go $'tc3: sign in now?=n\ntc3: sign in now?=n\nAnother computer?=q' || fail 'typed again it stops:'
! grep -q ' git clone' "$work/calls" && [[ "$(grep -c 'bootstrap with' "$work/calls")" == 1 ]] || fail "it did again: $(cat "$work/calls")"
says 'not done yet: github, claude, codex, pi, office'; says 'STILL OPEN'
# Fetching again where this configuration already is: that computer keeps its time zone.
sed -i 's/"repository": true,\?//' "$state/machines/tc3.json"; : >"$work/calls"
go $'tc3: sign in now?=n\ntc3: sign in now?=n\nAnother computer?=q' || fail 'with the step unmarked it stops:'
! grep -q timedatectl "$work/calls" || fail 'the time zone of a computer that was set up is changed'
! grep -v tailscale "$work/pages" || fail 'a page opened without a yes'

# ---- one sign-in at a time ----------------------------------------------------------------------------------------------
there="$work/there/tc3"
signs_in() { ANSWERS="${2:-}" at_terminal "$work/screen" "$prog" sign-in tc3 ${1:+"$1"}; }
# By an agent: no terminal, and the person at the browser.
alone() { nm timeout 60 "$prog" sign-in tc3 ${1:+"$1"} </dev/null >"$work/screen" 2>&1; }
opens_nothing() { [[ ! -s "$work/pages" ]] || fail "it opened $(cat "$work/pages")"; }
printf 'my own text' >"$work/clip"; : >"$work/pages"
printf 'GHAB-1234; touch evil' >"$there/hostile"
if signs_in github; then fail 'a code that is none is taken:'; fi
says 'not what this program knows'; opens_nothing
for bad in 'ghab-1234' 'GHAB-1234\rXX' 'https://evil.example/x' 'GHAB-12345678'; do
    printf '%s' "$bad" >"$there/hostile"; if alone github; then fail "taken as a code: $bad"; fi
    opens_nothing; [[ "$(cat "$work/screen")" != *"${bad:0:9}"* ]] || fail "it shows $bad:"
done
if alone claude; then fail 'a page that is not the one for Claude is taken:'; fi
opens_nothing; [[ "$(cat "$work/clip")" == 'my own text' ]] || fail 'the clipboard is touched for nothing'
unlink "$there/hostile"
pass 'a code or a page that is not as it should be opens nothing, and gets to neither the clipboard nor the screen'

touch "$work/nobody"
if signs_in github $'A new one?=\nA new one?='; then fail 'an expired code counts as signed in:'; fi
[[ "$(wc -l <"$work/pages")" == 2 ]] || fail "after an expired code it opened $(cat "$work/pages")"
[[ "$(grep -c 'A new one?' "$work/screen")" == 1 ]] || fail 'it goes on asking:'
says 'NOT signed in to GitHub: the code expired'; [[ ! -s "$work/clip" ]] || fail 'the expired code is still in the clipboard'
: >"$work/pages"; nm timeout 60 "$prog" sign-in tc3 </dev/null >"$work/screen" 2>&1 & going=$!
for _ in {1..100}; do ! grep -q 'GitHub code GHAB-' "$work/screen" || break; sleep 0.05; done
kill -0 "$going" && grep -qE '^tc3: GitHub code GHAB-[0-9]{4} for https://github.com/login/device \(the page is open here, the code is in the clipboard\)$' "$work/screen" || fail 'the code is not said at once, in one plain line:'
if wait "$going"; then fail 'no terminal: an expired code counts as signed in:'; fi
[[ "$(tail -n 1 "$work/screen")" == 'tc3: NOT signed in to GitHub: the code expired'* && "$(wc -l <"$work/pages")" == 1 ]] || fail 'with nobody there it goes on to the next page:'
# Left for later: what waits there ends too.
: >"$work/waiting"; signs_in codex 'type n and Enter.=n' && fail 'left for later counts as signed in:'
says 'left for later'; sleep 0.3; ! kill -0 "$(tail -n 1 "$work/waiting")" 2>/dev/null || fail 'the code is still waited for there'
rm "$work/nobody"
pass 'an expired code: one offer of a new one, and with nobody there no other page'

alone github && [[ "$(tail -n 1 "$work/screen")" == 'tc3: signed in to GitHub.' ]] || fail 'without a terminal:'
grep -q '^tc3 gh auth setup-git' "$work/calls" || fail 'git does not use the sign-in'
# Git there has a name for commits: this computer's where it had none, said without showing it.
says 'git there had no name for commits'
[[ "$(cat "$there/.gitconfig")" == "$(cat "$work/home/.gitconfig")" ]] || fail "git there has: $(cat "$there/.gitconfig")"
! grep -rqE 'Some Body|some@body' "$work/ssh" "$work/screen" "$state" || fail 'the name for commits is on a command line, on the screen or in a log'
printf '[user]\n\tname = Another\n\temail = another@body.example\n' | tee "$there/.gitconfig" >"$work/kept"
alone github && cmp -s "$there/.gitconfig" "$work/kept" && [[ "$(cat "$work/screen")" != *'for commits'* ]] || fail 'it changes the name for commits that was there:'
mv "$work/home/.gitconfig" "$work/mine"; unlink "$there/.gitconfig"
alone github && [[ ! -s "$there/.gitconfig" && "$(cat "$work/screen")" != *'for commits'* ]] || fail 'with no name here either it does something:'
mv "$work/mine" "$work/home/.gitconfig"
# Before the settings are linked there, gh is already the one of this repository, which never waits for the keyring.
unlink "$there/.gh"; unlink "$there/.local/bin"; mkdir -p "$there/.local/bin" "$there/.opencode/bin" "$there/mint-dev-config/dotfiles/local-bin"
ln -s "$work/there-bin/"* "$there/.local/bin/"; mv "$there/.local/bin/gh" "$there/.opencode/bin/gh"
printf '#!/bin/sh\necho "$NAME own gh $*" >>"$WORK/calls"; exec ~/.opencode/bin/gh "$@"\n' >"$there/mint-dev-config/dotfiles/local-bin/gh"; chmod +x "$there/mint-dev-config/dotfiles/local-bin/gh"
alone github && [[ "$(readlink "$there/.local/bin/gh")" == "$there/mint-dev-config/dotfiles/local-bin/gh" ]] && grep -q '^tc3 own gh auth setup-git' "$work/calls" || fail 'git there would wait for the keyring:'
pass 'GitHub without a terminal; git there gets a name for commits only when it has none, and the gh that never waits for the keyring'

# No desktop here: no clipboard and no browser, and it says so.
if ANSWERS='A new one?=n' at_terminal "$work/screen" env DISPLAY= "$prog" sign-in tc3 codex; then fail 'a code that nobody could paste counts:'; fi
says 'There is no clipboard tool here'; says 'on the page that you open yourself, https://auth.openai.com/codex/device'
if nm DISPLAY= timeout 60 "$prog" sign-in tc3 claude </dev/null >"$work/screen" 2>&1; then fail 'Claude without a clipboard and a terminal:'; fi
says 'there is no clipboard tool here'
# It goes away while a sign-in starts: that is said, and not taken for a program without codes.
touch "$there/goes-away"; if signs_in codex; then fail 'a computer that went away counts as signed in:'; fi
unlink "$there/goes-away"; unlink "$there/away"
says 'NOT signed in to Codex: it does not answer'; [[ "$(cat "$work/screen")" != *'through the browser'* ]] || fail 'a computer that went away is sent through the browser:'
touch "$there/no-codes"; : >"$work/pages"
if alone codex; then fail 'Codex without codes, and without a terminal:'; fi
says 'no code came from there'; opens_nothing
signs_in codex || fail 'Codex does not go through the browser when it gives no code:'
says 'goes through the browser'; grep -q -- '-L 1455:localhost:1455' "$work/ssh" || fail 'the page of OpenAI has no way back'
[[ "$(wc -l <"$work/pages")" == 1 ]] && grep -q '^https://auth.openai.com/oauth/authorize?.*client_id=app_EMoamEEZ73f0CkXaXp7hrann' "$work/pages" && ! grep -q evil "$work/pages" || fail "through the browser it opened $(cat "$work/pages")"
signs_in pi 'pi>=' || fail 'Pi does not go today'"'"'s way when its menu is another:'
says 'Type /login, choose OpenAI'
rm "$there/no-codes" "$there/.pi/agent/auth.json" "$there/.codex/auth.json"
touch "$work/nobody"; signs_in codex $'type b and Enter.=b' || fail 'b does not go through the browser:'
rm "$work/nobody"; touch "$there/other-menu"
if alone pi; then fail 'another menu counts as signed in:'; fi
[[ ! -e "$work/anthropic" ]] || fail 'it chose something other than OpenAI Codex in Pi'
rm "$there/other-menu"
pass 'no code from Codex or Pi: through the browser, on the one page this program writes itself, and Pi never at another provider'

signs_in || fail 'all that are missing:'
[[ -e "$there/.pi/agent/auth.json" && -e "$there/.claude/.credentials.json" && ! -s "$work/clip" ]] || fail 'not all that were missing are signed in:'
unlink "$there/.claude/.credentials.json"; touch "$work/nobody"
signs_in claude $'then Enter; it is not shown.=short\nThat is not the code.='"$claude_part#$claude_part" || fail 'the code pasted in the terminal is not taken:'
[[ "$(cat "$there/.claude/.credentials.json")" == "$claude_part#$claude_part" ]] || fail 'the pasted code did not arrive'
rm "$work/nobody"; no_tokens
pass 'sign-in with no name does all that are missing, and takes the code for Claude from the clipboard or from a paste'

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
