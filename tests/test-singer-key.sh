#!/usr/bin/env bash
# Super+M (dotfiles/rice/bin/rice-singer) with a make-believe window manager.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
fail() { printf 'not ok - %s\n' "$1" >&2; exit 1; }
mkdir -p "$work/bin" "$work/singer"
# focused: the window with the keyboard; nodes: all windows there are.
cat >"$work/bin/bspc" <<'BSPC'
#!/bin/bash
cd "$FAKE"
case "$*" in
  'query -N -n focused') cat focused ;;
  'query -N -n '*) grep -x "$4" nodes ;;
  'node last.window -f') echo last >focused ;;
  'node '*' -f') grep -qx "$2" nodes && echo "$2" >focused ;;
esac
BSPC
printf '#!/bin/bash\ncat "$FAKE/found"\n' >"$work/bin/xdotool"
printf '#!/bin/bash\necho "$*" >>"$FAKE/notes"\n' >"$work/bin/notify-send"
chmod +x "$work/bin/"*
export FAKE="$work" AGENT_SINGER="$work/singer" XDG_RUNTIME_DIR="$work" PATH="$work/bin:$PATH"
press() { "$ROOT/dotfiles/rice/bin/rice-singer"; }
echo 0x00A00001 >"$work/focused"; echo 0x00A00001 >"$work/nodes"; : >"$work/found"

press; grep -q 'not on this computer' "$work/notes" || fail 'says nothing when the program is missing'
printf '#!/bin/bash\necho opened >"$FAKE/opened"\n' >"$work/singer/open"; chmod +x "$work/singer/open"
press; [[ -f "$work/opened" ]] || fail 'does not open the program'
# 41943043 = 0x02800003 is a hidden window, 41943044 the real one.
printf '41943043\n41943044\n' >"$work/found"; echo 0x02800004 >>"$work/nodes"
press; [[ "$(cat "$work/focused")" == 0x02800004 ]] || fail 'does not go to the window'
press; [[ "$(cat "$work/focused")" == 0x00A00001 ]] || fail 'does not go back'
press; echo 0x02800004 >"$work/nodes"
press; [[ "$(cat "$work/focused")" == last ]] || fail 'the window it came from is closed: goes nowhere'
grep -A1 -x 'super + m' "$ROOT/dotfiles/rice/sxhkdrc" | grep -q rice-singer || fail 'no key'
echo 'ok - Super+M goes to the singing window and back'
