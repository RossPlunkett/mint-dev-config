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

# The model: a tmux that is a picker which takes keys, and an office-codex that says which two models there are.
export TMUX_PANE=%1; printf '❯ \n' >"$tmp/plan"
cat >"$tmp/bin/tmux" <<'PY'
#!/usr/bin/env python3
import json, os, sys
f = os.environ["T"] + "/term.json"; t = json.load(open(f))
rows, efforts = ["Default (recommended)  Opus 5.6 with 1M context", "Sonnet                 Sonnet 5.6", "Opus                   Opus 5.6", "Haiku                  Haiku 5.5"], ["low", "medium", "high"]
if sys.argv[1] == "capture-pane":
    if t["open"] and t["late"]: t["late"] -= 1; json.dump(t, open(f, "w")); t["open"] = False
    if t["open"]:
        print(" Select model")
        for i, r in enumerate(rows): print(" %s %d. %s%s" % ("❯" if i == t["at"] else " ", i + 1, r, " ✔" if i == t["on"] else ""))
        print(" ◐ %s effort ← → to adjust\n %s" % (t["effort"].capitalize(), t["foot"]))
    else: print("%s\n❯ %s" % (t["said"], t["line"]))
    sys.exit()
k = sys.argv[-1]; t["keys"].append(k)
if k == "Enter":
    if t["line"] == "/model": t.update(open=True, at=t["on"], line="")
    else: t["line"] = ""
elif not t["open"]: t["line"] = "" if k in ("\x15", "\x1b") else t["line"] + k
elif k == "\x1b[A": t["at"] -= 1
elif k == "\x1b[B": t["at"] += 1
elif k in ("\x1b[C", "\x1b[D"): t["effort"] = efforts[efforts.index(t["effort"]) + (1 if k == "\x1b[C" else -1)]
elif k == "\x1b": t["open"] = False
elif k == "s": t.update(open=False, on=t["at"], said="Set model to %s for this session only" % rows[t["at"]].split("  ")[-1].strip())
json.dump(t, open(f, "w"))
PY
cat >"$tmp/bin/office-codex" <<'SH'
#!/bin/sh
[ -s "$T/rows" ] || exit 2
cat "$T/rows"
SH
chmod +x "$tmp/bin"/*
rows() { echo "{\"orchestrator\":[{\"office\":\"a\",\"here\":true,\"working\":{\"model\":\"claude/claude-$1\",\"effort\":\"medium\"},\"person\":{\"model\":\"claude/claude-opus-5-6\",\"effort\":\"medium\"}}]}" >"$tmp/rows"; }
on() { printf '{"open":false,"at":0,"on":%s,"effort":"high","line":"","said":"%s","keys":[],"foot":"%s","late":%s}' "$1" "${3:-}" "${2:-s to use this session only}" "${4:-0}" >"$tmp/term.json"; }
now() { python3 -c 'import json, os; t = json.load(open(os.environ["T"] + "/term.json")); print(t["on"], t["effort"], t["open"], repr(t["line"]), len(t["keys"]))'; }
rows sonnet-5-6
on 2; "$run" --model working >"$tmp/said" || no "down: $(cat "$tmp/said")"
[[ "$(now)" == "1 medium False '' "* ]] || no "Sonnet, medium, for this session: $(now)"
"$run" --model person >"$tmp/said" || no "up: $(cat "$tmp/said")"
[[ "$(now)" == "2 medium False '' "* ]] || no "Opus, not its 1M row: $(now)"
on 1 '' 'Set model to Opus 5.6 for this session only' 3; "$run" --model person >"$tmp/said" || no "a slow picker: $(cat "$tmp/said")"
[[ "$(now)" == "2 medium False '' "* ]] || no "the words of an earlier change are not taken for this one: $(now)"
on 3; "$run" --model working >"$tmp/said" || no "a third model: $(cat "$tmp/said")"
[[ "$(now)" == "3 high False '' "* ]] || no "somebody's model stays: $(now)"
on 2 'Enter to set as default'; if "$run" --model working >"$tmp/said"; then no 'a picker without "this session only"'; fi
[[ "$(now)" == "2 high False '' "* ]] || no "left by Escape: $(now)"
on 2 'Enter to set as default'; "$run" --model working "$tmp/h.md" >"$tmp/said" || no 'it goes on with the compaction'
grep -q 'The model was not changed to Sonnet 5.6' <(python3 -c 'import json, os; print(*json.load(open(os.environ["T"] + "/term.json"))["keys"])') || no 'and the session is told'
rows opus-5-6; on 2; "$run" --model working >"$tmp/said"; [[ "$(now)" == *" 0" ]] || no 'one model for both: nothing is typed'
: >"$tmp/rows"; on 2; "$run" --model working >"$tmp/said"; [[ "$(now)" == *" 0" ]] || no 'no list: nothing is typed'
echo 'ok - a session compacts itself, changes its model for this session only, and never types over the person'
