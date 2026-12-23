#!/usr/bin/env bash
# compact-self types /compact and then the handoff, only when the turn is over and nothing stands in the input line.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"; run="$ROOT/fallback-skills/personal/smart-compact/scripts/compact-self"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT; mkdir "$tmp/bin"
no() { echo "FAILED: $1" >&2; exit 1; }
# A tmux whose screen is the next line of the plan each time it is looked at, and a sleep that takes no time.
cat >"$tmp/bin/tmux" <<'SH'
#!/bin/sh
if [ "$1" = capture-pane ]; then n=$(cat "$T/n"); echo $((n + 1)) >"$T/n"; l=$(sed -n "${n}p" "$T/plan"); [ -n "$l" ] || l=$(tail -n 1 "$T/plan"); printf "$l\n"
else echo "$n$*" >>"$T/typed"; fi
SH
printf '#!/bin/sh\n' >"$tmp/bin/sleep"; chmod +x "$tmp/bin"/*
export T="$tmp" PATH="$tmp/bin:$PATH" TMUX_PANE=%1; echo handoff >"$tmp/h.md"
go() { echo 1 >"$tmp/n"; : >"$tmp/typed"; "$run" "$tmp/h.md" >"$tmp/said" 2>&1; }
printf '%s\n' 'x' '❯ \n esc to interrupt' '❯ half a sent' '❯ \033[2mTry something\033[0m' '❯ ' >"$tmp/plan"
go || no "a quiet window: $(cat "$tmp/said")"
[[ "$(cat "$tmp/n")" -gt 5 ]] || no 'it typed while a turn ran, or over what the person was typing'
[[ "$(grep -c -- '-l /compact ' "$tmp/typed")" == 1 && "$(grep -c -- "-l Read $tmp/h.md" "$tmp/typed")" == 1 ]] || no 'both lines, once each'
[[ "$(grep -n 'compact ' "$tmp/typed" | head -1 | cut -d: -f1)" == 1 ]] || no 'compact comes first'
printf '%s\n' '❯ still typing' >"$tmp/plan"; if go; then no 'it gives up at a line that is never empty'; fi
[[ ! -s "$tmp/typed" ]] || no 'nothing is typed into a line that is not empty'
rm "$tmp/h.md"; if go; then no 'without a handoff nothing happens'; fi
echo handoff >"$tmp/h.md"; if env -u TMUX_PANE -u KITTY_WINDOW_ID "$run" "$tmp/h.md" >"$tmp/said"; then no 'no terminal'; fi
grep -q 'no terminal' "$tmp/said" || no 'it says that it cannot type'
echo 'ok - a session compacts itself, and never types over the person'
