#!/usr/bin/env bash
# Speech to text on this machine, for dictation (voice-type) and the office alike: one service of yours, on loopback only,
# that holds no model until somebody talks. Parakeet on the processor; no graphics card. A second run changes nothing.
#   (default)    puts the files and the service in place, and starts it again only where it runs with older ones
#   --start      and starts it
#   --at-login   and starts it now and with every login
# The same file is in mint-dev-config and in new-agent-office (voice/): change both.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$here/fetch.sh"
export PATH="$HOME/.local/bin:$PATH"
units="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
home="$HOME/.local/share/voice-listen"
unit="$units/voice-listen.service"
health="${VOICE_LISTEN_URL:-http://127.0.0.1:8182}/health"
start='' login=''
case "${1:-}" in '') ;; --start) start=1 ;; --at-login) start=1 login=1 ;; *) printf 'Usage: %s [--start|--at-login]\n' "$0" >&2; exit 2 ;; esac

need() { command -v "$1" >/dev/null || { printf 'voice: %s is missing: %s\n' "$1" "$2" >&2; exit 1; }; }
need curl 'sudo apt-get install curl'
need ffmpeg 'sudo apt-get install ffmpeg'
need uv 'curl -LsSf https://astral.sh/uv/install.sh | sh'
need systemctl 'the service needs systemd'

# Beside whatever runs now, which goes on until all of it is here.
packages "$home/venv" "$here/listen-requirements.txt"
model=https://huggingface.co/csukuangfj/sherpa-onnx-nemo-parakeet-tdt-0.6b-v2-int8/resolve/84b478d541cdbf0c296a7ab5f1e20a6f8f998114
while read -r sum file; do fetch "$home/ears/$file" "$sum" "$model/$file"; done <<'FILES'
ec182b70dd42113aff6c5372c75cac58c952443eb22322f57bbd7f53977d497d tokens.txt
77a29f3e5ac7d37074e0af465391b80f314015d5b97f0f90c6c7767f1d56f428 joiner.int8.onnx
4d097bae3bac5c96018d5293ba39f1b657296102b142affda40378f38b020f41 decoder.int8.onnx
92a10bd9c23936ea0566c29f963bc57c2a5df4261b6a8921c39abea66557ca8b encoder.int8.onnx
FILES

new="$(mktemp -d)"
trap 'rm -rf "$new"' EXIT
cat >"$new/unit" <<'UNIT'
[Unit]
Description=Speech to text on this machine (dictation and the office crew)

[Service]
ExecStart=%h/.local/share/voice-listen/venv/bin/python -u %h/.local/share/voice-listen/listen-server.py
Restart=on-failure
RestartSec=5
Nice=5
UNIT
if [[ -n "$login" ]]; then printf '\n[Install]\nWantedBy=default.target\n' >>"$new/unit"; fi
changed=''
if ! cmp -s "$here/listen-server.py" "$home/listen-server.py" || ! cmp -s "$new/unit" "$unit"; then
    changed=1
    for f in "$home/listen-server.py" "$unit"; do [[ ! -f "$f" ]] || cp "$f" "$new/was-$(basename "$f")"; done
    install -m 0644 "$here/listen-server.py" "$home/listen-server.py"
    install -D -m 0644 "$new/unit" "$unit"
    systemctl --user daemon-reload
fi
runs() { systemctl --user -q is-active voice-listen.service; }
new() { curl -fsS -m 2 "$health" 2>/dev/null | grep -q Parakeet; }
if [[ -n "$login" ]]; then systemctl --user enable -q voice-listen.service; fi
# The files may be new already and the one running from before: a run cut off before it started the new one.
if runs; then [[ -z "$changed" ]] && new || systemctl --user restart voice-listen.service
elif [[ -n "$start" ]]; then systemctl --user start voice-listen.service
else exit 0; fi

for _ in {1..40}; do
    if new; then up=1; break; fi
    sleep 0.25
done
if [[ -z "${up:-}" ]]; then
    printf 'voice: the new listening service does not answer; see: journalctl --user -u voice-listen\n' >&2
    if [[ -f "$new/was-listen-server.py" && -f "$new/was-voice-listen.service" ]]; then
        cp "$new/was-listen-server.py" "$home/listen-server.py"
        cp "$new/was-voice-listen.service" "$unit"
        systemctl --user daemon-reload
        systemctl --user restart voice-listen.service
        printf 'voice: the one from before is back.\n' >&2
    fi
    exit 1
fi

# Whisper listened before: nothing uses it any more. It was downloaded for this service alone.
rm -rf "$home/.venv"
cache="${HF_HUB_CACHE:-${HF_HOME:-$HOME/.cache/huggingface}/hub}"
rm -rf "$cache/models--Systran--faster-whisper-small.en" "$cache/models--mobiuslabsgmbh--faster-whisper-large-v3-turbo"
printf 'voice: speech to text is ready; it takes memory only while somebody talks\n'
