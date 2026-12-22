#!/usr/bin/env bash
set -euo pipefail

# Talking to this machine, and it talking back. Opt-in; bootstrap does not run it.
#   (default)   speech to text (voice-listen.service) for dictation (voice-type), and 7 on the number pad for it (voice-key)
#   --speak     also the voices (voice-speak.service): needs ~/dev/OmniVoice and an NVIDIA card
#   --disable   stops both and removes the services; models and voices are kept
# They start with the machine, except where an office hosts the voices (agent-office voice host): there they start and
# stop with that office, and this only brings them up to date.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mode="${1:-}"
units="$HOME/.config/systemd/user"
home="$HOME/.local/share/voice-listen"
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

command -v ffmpeg >/dev/null || { printf 'ffmpeg is missing: sudo apt-get install ffmpeg\n' >&2; exit 1; }
mkdir -p "$home"
[[ -x "$home/.venv/bin/python" ]] || uv venv -q "$home/.venv" --python 3.12
packages=(faster-whisper==1.2.1)
# The CUDA libraries it needs; the driver itself is per machine.
if command -v nvidia-smi >/dev/null && nvidia-smi >/dev/null 2>&1; then packages+=('nvidia-cublas-cu12' 'nvidia-cudnn-cu12==9.*'); fi
uv pip install -q --python "$home/.venv/bin/python" "${packages[@]}"
install -m 0644 "$ROOT/voice/listen-server.py" "$home/listen-server.py"
install -D -m 0644 "$ROOT/dotfiles/systemd/voice-listen.service" "$units/voice-listen.service"
enable=(voice-listen.service)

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
if grep -Eqs '"mode": *"host"' "$HOME"/.agent-office-*/.agent-office/voice.json "$HOME/agent-office/.agent-office/voice.json"; then
    for unit in "${enable[@]}"; do systemctl --user disable "$unit" 2>/dev/null || true; done
    systemctl --user try-restart "${enable[@]}"
    printf 'Installed %s. They start and stop with the office on this machine: agent-office start\n' "${enable[*]}"
    exit 0
fi
systemctl --user enable "${enable[@]}"
systemctl --user restart "${enable[@]}"
printf 'Started %s. The first start downloads its model.\n' "${enable[*]}"

# 7 on the number pad, from this session on. It waits for a key another program still has, and there is only ever one.
mkdir -p "$(dirname "$autostart")"
sed "s|@HOME@|$HOME|g" "$ROOT/dotfiles/applications/voice-key.desktop" >"$autostart"
if /usr/bin/python3 -c 'import Xlib' 2>/dev/null; then
    if [[ -n "${DISPLAY:-}" ]]; then setsid -f "$HOME/.local/bin/voice-key" >/dev/null 2>&1 || true; fi
    printf 'Hold 7 on the number pad (Num Lock on), talk, and let go: the words are typed into the window in front. 8 also presses Enter.\n'
else
    printf 'For the key on the number pad: sudo apt-get install python3-xlib\n'
fi
