#!/usr/bin/env bash
# bell, with a stand-in for ssh: the other machine is a folder here.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"; listener=''
trap '[[ -z "$listener" ]] || kill "$listener" 2>/dev/null || true; rm -rf "$work"' EXIT
fail() { printf 'not ok - %s\n' "$1" >&2; exit 1; }
pass() { printf 'ok - %s\n' "$1"; }
mkdir -p "$work/bin" "$work/here" "$work/oak"
cat >"$work/bin/ssh" <<'S'
#!/usr/bin/env bash
while [[ "$1" == -* ]]; do if [[ "$1" == -- ]]; then shift; break; fi; shift 2; done
[[ "$1" == oak ]] || { echo "ssh: no route to $1" >&2; exit 255; }
HOME="$OAK" exec sh -c "$2"
S
chmod +x "$work/bin/ssh"
export PATH="$work/bin:$PATH" OAK="$work/oak" HOME="$work/here"; unset XDG_STATE_HOME TMUX BELL_AS
bell() { "$ROOT/dotfiles/local-bin/bell" "$@" </dev/null; }
box="$work/oak/.local/state/offsite/inbox"

[[ "$(BELL_AS=offsite-roof bell oak needs a "'decision'" '$(touch nope)' '"x"; rm -rf /')" == 'rang oak' ]] || fail 'it does not say that it rang'
[[ "$(cat "$box")" == [0-2][0-9]:[0-5][0-9]" $(hostname) offsite-roof: needs a 'decision' \$(touch nope) \"x\"; rm -rf /" ]] || fail "changed on its way: $(cat "$box")"
[[ "$(stat -c %a "$box")" == 600 && ! -e nope ]] || fail 'the mailbox is open to others, or the words ran'
pass 'one line reaches the other machine as it was said'
printf 'two\nlines\n' | "$ROOT/dotfiles/local-bin/bell" oak >/dev/null; [[ "$(wc -l <"$box")" == 2 && "$(tail -n 1 "$box")" == *': two lines' ]] || fail 'piped words are not one line'
pass 'what is piped in becomes one line'

"$ROOT/dotfiles/local-bin/bell" --listen >"$work/heard" & listener=$!
sleep 1; bell "$(hostname)" "all done" >/dev/null
for _ in $(seq 30); do [[ -s "$work/heard" ]] && break; sleep .1; done
[[ "$(cat "$work/heard")" == *": all done" ]] || fail 'the listener did not hear it'
pass 'a listener hears a ring at once'

! out="$(bell elm hello 2>&1)" || fail 'an unreachable machine was rung'
[[ "$out" == *'elm did not hear it'*'no route'* ]] || fail "why is not said: $out"
for bad in '-oProxyCommand=x' 'a b' ''; do ! bell "$bad" hello >/dev/null 2>&1 || [[ -z "$bad" ]] || fail "taken as a machine: $bad"; done
! bell oak '  ' >/dev/null 2>&1 || fail 'nothing was said, and it rang'
[[ "$(bell)" == *'Last rings here:'*': all done' ]] || fail 'bell alone does not show the last rings'
pass 'what cannot be rung is said, and bell alone shows the last rings'
