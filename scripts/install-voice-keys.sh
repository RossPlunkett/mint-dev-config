#!/usr/bin/env bash
set -euo pipefail

# Gives the number pad to this machine's Agent Office while Num Lock is on (its `agent-office voice keys on`), in every
# program. Only where an installed office has voice on; elsewhere it changes nothing. Bootstrap runs it, and so does the
# office's launcher after an install.
#
#   install-voice-keys.sh                        the offices these launchers install (agent-office, office-5379)
#   install-voice-keys.sh <checkout> <project>   an office kept somewhere else: its program, and the folder it was started in
#
# Undo: agent-office voice keys off
if (($# == 2)); then offices=("$1|$2")
elif (($# == 0)); then offices=("$HOME/agent-office-x230|$HOME/.agent-office-x230" "$HOME/agent-office-masterpad|$HOME/.agent-office-masterpad" "$HOME/agent-office-5379|$HOME/.agent-office-5379")
    # A machine that agent-office setup made.
    name="$(sed -n 's/^name=//p' "$HOME/.config/mint-dev-config/office" 2>/dev/null || true)"
    [[ -z "$name" ]] || offices=("$HOME/agent-office-$name|$HOME/.agent-office-$name" "${offices[@]}")
else sed -n '4,12s/^# \{0,1\}//p' "$0" >&2; exit 2; fi

for office in "${offices[@]}"; do
    checkout="${office%%|*}" project="${office#*|}"
    [[ -f "$project/.agent-office/voice.json" && -f "$checkout/dist/server/server/cli.js" ]] || continue
    if [[ ! -f "$checkout/voice/number-pad.py" ]]; then
        printf 'skip    %s is too old for the number pad: update it first\n' "$checkout"
        continue
    fi
    if ! /usr/bin/python3 -c 'import Xlib' 2>/dev/null; then
        printf 'The number pad needs python3-xlib: sudo apt install python3-xlib\n' >&2
        exit 1
    fi
    # Node 22 from NVM, as for the rest of this workstation.
    if [[ -s "$HOME/.nvm/nvm.sh" ]] && ! command -v node >/dev/null; then
        export NVM_DIR="$HOME/.nvm"
        # shellcheck disable=SC1091
        source "$NVM_DIR/nvm.sh" >/dev/null
    fi
    # It says itself why it can't, as in a session without X11; the rest of a setup goes on.
    node "$checkout/bin/agent-office.js" voice keys on -d "$project" || true
    exit 0
done
printf 'skip    no installed office with voice on: the number pad stays the desktop'\''s\n'
