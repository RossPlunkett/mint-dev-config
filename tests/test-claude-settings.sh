#!/usr/bin/env bash
# scripts/install-claude-settings.sh: adds its two keys, keeps the rest and a person's own choice.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
export CLAUDE_CONFIG_DIR="$tmp/claude"; file="$CLAUDE_CONFIG_DIR/settings.json"; run="$ROOT/scripts/install-claude-settings.sh"
is() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if eval(sys.argv[2]) else 1)' "$file" "$1" || { echo "FAILED: $2" >&2; exit 1; }; }
"$run" >/dev/null; is 'd=={"permissions":{"defaultMode":"auto","denyInsteadOfPrompting":True}}' 'a new file'
before="$(stat -c %Y.%i "$file")"; [[ -z "$("$run")" && "$(stat -c %Y.%i "$file")" == "$before" ]] || { echo 'FAILED: a second run changes nothing' >&2; exit 1; }
printf '{"model":"opus","permissions":{"allow":["Bash(ls:*)"],"defaultMode":"plan"}}' >"$file"; chmod 600 "$file"
"$run" >/dev/null; is 'd["model"]=="opus" and d["permissions"]=={"allow":["Bash(ls:*)"],"defaultMode":"plan","denyInsteadOfPrompting":True}' 'the rest and an own choice stay'
[[ "$(stat -c %a "$file")" == 600 ]] || { echo 'FAILED: the rights of the file' >&2; exit 1; }
"$run" --force >/dev/null; is 'd["permissions"]["defaultMode"]=="auto"' '--force'
printf '{ broken' >"$file"; if "$run" 2>/dev/null; then echo 'FAILED: a broken file is refused' >&2; exit 1; fi
[[ "$(cat "$file")" == '{ broken' ]] || { echo 'FAILED: a broken file is left alone' >&2; exit 1; }
echo 'claude settings: ok'
