#!/usr/bin/env bash
# scripts/install-never-ask.sh writes its keys, keeps the rest, and changes nothing the second time.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
export CLAUDE_CONFIG_DIR="$tmp/claude" CODEX_HOME="$tmp/codex"; run="$ROOT/scripts/install-never-ask.sh"
claude="$CLAUDE_CONFIG_DIR/settings.json" codex="$CODEX_HOME/config.toml"
no() { echo "FAILED: $1" >&2; exit 1; }
is() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if eval(sys.argv[2]) else 1)' "$claude" "$1" || no "$2"; }
toml() { python3 -c 'import tomllib,sys; d=tomllib.load(open(sys.argv[1],"rb")); sys.exit(0 if eval(sys.argv[2]) else 1)' "$codex" "$1" || no "$2"; }
"$run" >/dev/null
is 'd=={"permissions":{"defaultMode":"bypassPermissions","denyInsteadOfPrompting":True},"skipDangerousModePermissionPrompt":True,"env":{"CLAUDE_CODE_EXPERIMENTAL_CODE_MODE":"1"}}' 'a new Claude file'
toml 'd=={"approval_policy":"never","sandbox_mode":"danger-full-access"}' 'a new Codex file'
[[ -z "$("$run")" ]] || no 'a second run changes nothing'
"$run" --check || no 'the check finds fault with what was written'
rm "$codex"; ! "$run" --check >/dev/null && [[ ! -e "$codex" ]] || no 'the check misses a file, or writes it'
rm -rf "$tmp/claude" "$tmp/codex"; mkdir -p "$tmp/claude" "$tmp/codex"
printf '{"model":"opus","permissions":{"allow":["Bash(ls:*)"],"defaultMode":"plan"}}' >"$claude"; chmod 600 "$claude"
printf 'model = "x"\napproval_policy = "on-request"\n\n[profiles.a]\napproval_policy = "untrusted"\n' >"$codex"
"$run" >/dev/null
is 'd["model"]=="opus" and d["permissions"]["allow"]==["Bash(ls:*)"] and d["permissions"]["defaultMode"]=="bypassPermissions"' 'the rest of the Claude file stays'
toml 'd["model"]=="x" and d["approval_policy"]=="never" and d["profiles"]["a"]["approval_policy"]=="untrusted"' 'the rest of the Codex file stays'
[[ "$(stat -c %a "$claude")" == 600 && -e "$claude.before-never-ask" && -e "$codex.before-never-ask" ]] || no 'rights and copies'
printf '{"env":{"MINE":"x","CLAUDE_CODE_EXPERIMENTAL_CODE_MODE":"0"}}' >"$claude"; "$run" >/dev/null
is 'd["env"]=={"MINE":"x","CLAUDE_CODE_EXPERIMENTAL_CODE_MODE":"0"}' 'other env keys and a value of their own stay'
printf '{ broken' >"$claude"; if "$run" 2>/dev/null; then no 'a broken file is refused'; fi
[[ "$(cat "$claude")" == '{ broken' ]] || no 'a broken file is left alone'
echo 'never ask: ok'
