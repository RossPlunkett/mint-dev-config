#!/usr/bin/env bash
set -euo pipefail

# Talking to this machine, and it talking back. Bootstrap runs it: nothing takes memory until somebody talks.
#   (default)   speech to text (voice-listen.service) for dictation (voice-type), and 5 to 8 on the number pad for it (voice-key)
#   --speak     also the voices (voice-speak.service): needs ~/dev/OmniVoice and an NVIDIA card
#   --disable   stops both and removes the services; models and voices are kept
# They start with the machine, except where an office hosts the voices (agent-office voice host): there they start and
# stop with that office, and this only brings them up to date.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mode="${1:-}"
units="$HOME/.config/systemd/user"
autostart="$HOME/.config/autostart/voice-key.desktop"
export PATH="$HOME/.local/bin:$PATH"

case "$mode" in
    ''|--speak) ;;
    --disable)
        for unit in voice-listen voice-speak; do
            systemctl --user disable --now "$unit.service" 2>/dev/null || true
            rm -f "$units/$unit.service"
        done
        rm -f "$autostart"
        pkill -u "$UID" -f '^/usr/bin/python3 .*/voice-key$' || true
        systemctl --user daemon-reload
        exit 0 ;;
    *) printf 'Usage: %s [--speak|--disable]\n' "$0" >&2; exit 2 ;;
esac

# The sound system remembers a mute by the program's name, for every later line of the voice: not for this one. Each
# release reads its own of the two files.
changed=''
for to in main.lua.d/51-agent-office-voice.lua wireplumber.conf.d/51-agent-office-voice.conf; do
    from="$ROOT/dotfiles/wireplumber/${to##*/}" to="$HOME/.config/wireplumber/$to"
    cmp -s "$from" "$to" || { install -D -m 0644 "$from" "$to"; changed=1; }
done
if [[ -n "$changed" ]]; then systemctl --user try-restart wireplumber.service 2>/dev/null || true; fi

hosts=''
if grep -Eqs '"mode": *"host"' "$HOME"/.agent-office-*/.agent-office/voice.json "$HOME/agent-office/.agent-office/voice.json"; then hosts=1; fi
if [[ -n "$hosts" ]]; then "$ROOT/voice/install-listen.sh"; else "$ROOT/voice/install-listen.sh" --at-login; fi
enable=()

if [[ "$mode" == --speak ]]; then
    speak="$HOME/dev/OmniVoice"
    [[ -d "$speak/.git" ]] || git clone https://github.com/RossPlunkett/OmniVoice.git "$speak"
    [[ -x "$speak/.venv/bin/python" ]] || uv venv -q "$speak/.venv" --python 3.12
    uv pip install -q --python "$speak/.venv/bin/python" -e "$speak" fastapi uvicorn loguru soundfile
    mkdir -p "$HOME/.agent-voice/voices"
    install -D -m 0644 "$ROOT/dotfiles/systemd/voice-speak.service" "$units/voice-speak.service"
    enable+=(voice-speak.service)
fi

systemctl --user daemon-reload
if [[ -n "$hosts" ]]; then
    for unit in voice-listen.service "${enable[@]}"; do systemctl --user disable "$unit" 2>/dev/null || true; done
    for unit in "${enable[@]}"; do systemctl --user try-restart "$unit"; done
    printf 'Speech to text%s starts and stops with the office on this machine: agent-office start\n' "${enable[*]:+ and the voices}"
    exit 0
fi
for unit in "${enable[@]}"; do
    systemctl --user enable "$unit"
    systemctl --user restart "$unit"
    printf 'Started %s. The first start downloads its model.\n' "$unit"
done

# 7 on the number pad, from this session on. It waits for a key another program still has, and there is only ever one.
mkdir -p "$(dirname "$autostart")"
sed "s|@HOME@|$HOME|g" "$ROOT/dotfiles/applications/voice-key.desktop" >"$autostart"
if /usr/bin/python3 -c 'import Xlib' 2>/dev/null; then
    if [[ -n "${DISPLAY:-}" ]]; then setsid -f "$HOME/.local/bin/voice-key" >/dev/null 2>&1 || true; fi
    printf 'Hold 7 on the number pad (Num Lock on), talk, and let go: the words are typed into the window in front. 8 also presses Enter; 5 and 6 are 7 and 8, answered in the robot voice.\n'
else
    printf 'For the key on the number pad: sudo apt-get install python3-xlib\n'
fi
