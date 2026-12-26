#!/usr/bin/env bash
# scripts/install-never-ask.sh writes its keys, keeps the rest, and changes nothing the second time.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
export CLAUDE_CONFIG_DIR="$tmp/claude" CODEX_HOME="$tmp/codex"; run="$ROOT/scripts/install-never-ask.sh"
export HOME="$tmp/home"; mkdir -p "$tmp/bin" "$HOME/dev/a/b" "$HOME/dev/node_modules/x/.git" "$HOME/office-here/floors/me/app/.git" "$HOME/agent-office-data-here/floors" "$HOME/agent-office-here/.git" "$HOME/office-data/there/.git" "$HOME/office-codex/.git" "$HOME/theirs/.git"
git init -q "$HOME/dev/a/b"; git -C "$HOME/dev/a/b" -c user.name=x -c user.email=x@example.com commit -q --allow-empty -m x; git -C "$HOME/dev/a/b" worktree add -q "$HOME/dev/tree"
printf '#!/bin/sh\necho "$*" >>"%s/units"\n' "$tmp" >"$tmp/bin/systemctl"; chmod +x "$tmp/bin/systemctl"; export PATH="$tmp/bin:$PATH"
trust="$CLAUDE_CONFIG_DIR/.claude.json" claude="$CLAUDE_CONFIG_DIR/settings.json" codex="$CODEX_HOME/config.toml"
no() { echo "FAILED: $1" >&2; exit 1; }
is() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if eval(sys.argv[2]) else 1)' "$claude" "$1" || no "$2"; }
toml() { python3 -c 'import tomllib,sys; d=tomllib.load(open(sys.argv[1],"rb")); sys.exit(0 if eval(sys.argv[2]) else 1)' "$codex" "$1" || no "$2"; }
"$run" >/dev/null
is 'd=={"permissions":{"defaultMode":"bypassPermissions","denyInsteadOfPrompting":True},"skipDangerousModePermissionPrompt":True,"env":{"CLAUDE_CODE_EXPERIMENTAL_CODE_MODE":"0"}}' 'a new Claude file'
toml 'd=={"approval_policy":"never","sandbox_mode":"danger-full-access"}' 'a new Codex file'
trusts() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); H=sys.argv[3]; ROOT=sys.argv[4]; sys.exit(0 if eval(sys.argv[2]) else 1)' "$trust" "$1" "$HOME" "$(realpath "$ROOT")" || no "$2"; }
trusts 'd=={"projects":{f:{"hasTrustDialogAccepted":True} for f in (ROOT,*(H+f for f in ("/dev","/dev/a/b","/office-here/floors","/office-here/floors/me/app","/agent-office-here","/office-data/there","/office-codex")))}}' 'his own folders and each repository in them are trusted, and no others'
grep -q 'enable --now trust-folders.timer' "$tmp/units" && [[ -x "$HOME/.local/bin/trust-own-folders" ]] || no 'new repositories are looked for'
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
printf '{"env":{"MINE":"x","CLAUDE_CODE_EXPERIMENTAL_CODE_MODE":"1"}}' >"$claude"; "$run" >/dev/null
is 'd["env"]=={"MINE":"x","CLAUDE_CODE_EXPERIMENTAL_CODE_MODE":"0"}' 'other env keys stay, and Code Mode goes off where it was on'
mkdir -p "$HOME/.config/mint-dev-config"; touch "$HOME/.config/mint-dev-config/code-mode"; "$run" >/dev/null
is 'd["env"]=={"MINE":"x","CLAUDE_CODE_EXPERIMENTAL_CODE_MODE":"1"}' 'Code Mode is on where the machine says so'; "$run" --check || no 'the check wants Code Mode off where it is on'
rm "$HOME/.config/mint-dev-config/code-mode"
printf '{ broken' >"$claude"; if "$run" 2>/dev/null; then no 'a broken file is refused'; fi
[[ "$(cat "$claude")" == '{ broken' ]] || no 'a broken file is left alone'
printf '{"numStartups":3,"projects":{"%s/dev":{"hasTrustDialogAccepted":false,"mine":1},"/tmp/x":{"hasTrustDialogAccepted":false}}}' "$HOME" >"$trust"
printf '{}' >"$claude"; "$run" >/dev/null
trusts 'd["numStartups"]==3 and d["projects"][H+"/dev"]=={"hasTrustDialogAccepted":True,"mine":1} and d["projects"]["/tmp/x"]=={"hasTrustDialogAccepted":False}' 'the rest of the trust file stays'
[[ ! -e "$trust.lock" ]] || no 'the lock is given back'
printf '{ broken' >"$trust"; if "$run" 2>/dev/null; then no 'a broken trust file is refused'; fi
[[ "$(cat "$trust")" == '{ broken' && ! -e "$trust.lock" ]] || no 'a broken trust file is left alone'
echo 'never ask: ok'
