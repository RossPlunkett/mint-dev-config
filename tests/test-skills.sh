#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
fail() { printf 'not ok - %s\n' "$1" >&2; exit 1; }
pass() { printf 'ok - %s\n' "$1"; }
fixture="$work/config"
remote="$work/upstream"
mkdir -p "$fixture/scripts" "$fixture/manifests" "$fixture/fallback-skills/example/demo" "$remote/skills/demo" "$work/home"
cp "$ROOT/scripts/install-skills.sh" "$fixture/scripts/install-skills.sh"
mkdir -p "$fixture/dotfiles/local-bin"
cp "$ROOT/dotfiles/local-bin/sync-skills" "$fixture/dotfiles/local-bin/"
printf '%s\n' '---' 'name: demo' 'description: Upstream fixture.' '---' 'Upstream instructions.' >"$remote/skills/demo/SKILL.md"
printf 'upstream reference\n' >"$remote/skills/demo/reference.txt"
printf '%s\n' '---' 'name: demo' 'description: Fallback fixture.' '---' 'Bundled fallback instructions.' >"$fixture/fallback-skills/example/demo/SKILL.md"
printf 'bundled reference\n' >"$fixture/fallback-skills/example/demo/reference.txt"
git -C "$remote" init --quiet
git -C "$remote" add .
git -C "$remote" -c user.name=Fixture -c user.email=fixture@example.invalid commit --quiet -m fixture
printf 'example\t%s\tskills/demo\tdemo\n' "$remote" >"$fixture/manifests/skills.tsv"
HOME="$work/home" bash "$fixture/scripts/install-skills.sh" >/dev/null
cmp "$remote/skills/demo/SKILL.md" "$work/home/.agents/skills/demo/SKILL.md" || fail 'upstream skill not preferred'
cmp "$remote/skills/demo/reference.txt" "$work/home/.agents/skills/demo/reference.txt" || fail 'upstream resource missing'
cmp "$remote/skills/demo/SKILL.md" "$work/home/.claude/skills/demo/SKILL.md" || fail 'skill not linked for Claude'
[[ ! -e "$work/home/.codex/skills" && ! -e "$work/home/.config/opencode/skills" ]] || fail 'duplicate compatibility folders created'
[[ ! -e "$work/home/.pi/agent/skills" && ! -e "$work/home/.omp/agent/skills" ]] || fail 'duplicate native skill locations created'
pass 'online installation prefers upstream and preserves skill resources across agent surfaces'

# Download failure must select the complete bundled copy, including resources.
printf 'example\t%s\tskills/demo\tdemo\n' "$work/missing-upstream" >"$fixture/manifests/skills.tsv"
HOME="$work/home" bash "$fixture/scripts/install-skills.sh" >/dev/null 2>&1
cmp "$fixture/fallback-skills/example/demo/SKILL.md" "$work/home/.agents/skills/demo/SKILL.md" || fail 'offline fallback unavailable'
cmp "$fixture/fallback-skills/example/demo/reference.txt" "$work/home/.agents/skills/demo/reference.txt" || fail 'offline fallback resource missing'
pass 'failed upstream download installs complete bundled fallback'

# A successful checkout that no longer contains the skill also needs fallback.
printf 'example\t%s\tskills/removed\tdemo\n' "$remote" >"$fixture/manifests/skills.tsv"
HOME="$work/home" bash "$fixture/scripts/install-skills.sh" >/dev/null 2>&1
cmp "$fixture/fallback-skills/example/demo/SKILL.md" "$work/home/.agents/skills/demo/SKILL.md" || fail 'missing upstream skill fallback unavailable'
pass 'missing upstream skill uses bundled fallback'

mkdir -p "$work/protected/.agents/skills/demo"
printf 'local custom instructions\n' >"$work/protected/.agents/skills/demo/SKILL.md"
HOME="$work/protected" bash "$fixture/scripts/install-skills.sh" >/dev/null 2>&1
[[ "$(cat "$work/protected/.agents/skills/demo/SKILL.md")" == 'local custom instructions' ]] || fail 'custom skill overwritten'
pass 'existing custom skill is preserved'

# A bundled skill never clones and installs from this repository.
mkdir -p "$fixture/fallback-skills/personal/mine" "$work/bundled"
printf '%s\n' '---' 'name: mine' 'description: Bundled fixture.' '---' >"$fixture/fallback-skills/personal/mine/SKILL.md"
printf 'personal\tbundled\tmine\tmine\n' >"$fixture/manifests/skills.tsv"
output="$(HOME="$work/bundled" bash "$fixture/scripts/install-skills.sh" 2>&1)"
cmp "$fixture/fallback-skills/personal/mine/SKILL.md" "$work/bundled/.agents/skills/mine/SKILL.md" || fail 'bundled skill not installed'
[[ "$output" != *fetch* && "$output" == *bundled* ]] || fail 'bundled skill attempted a download'
printf 'example\t%s\tskills/removed\tdemo\n' "$remote" >"$fixture/manifests/skills.tsv"
pass 'bundled skill installs without a download'

# Migrate the previous backing store and native aliases without leaving duplicates.
legacy="$work/legacy"
old_store="$legacy/.local/share/mint-dev-config-skills"
mkdir -p "$old_store/demo" "$legacy/.agents/skills" "$legacy/.pi/agent/skills" "$legacy/.omp/agent/skills" "$legacy/.claude/skills"
cp "$remote/skills/demo/SKILL.md" "$old_store/demo/SKILL.md"
for dir in .agents/skills .pi/agent/skills .omp/agent/skills .claude/skills; do
    ln -s "$old_store/demo" "$legacy/$dir/demo"
done
HOME="$legacy" bash "$fixture/scripts/install-skills.sh" >/dev/null 2>&1
[[ -d "$legacy/.agents/skills/demo" && ! -L "$legacy/.agents/skills/demo" ]] || fail 'shared skill not materialized'
[[ ! -e "$legacy/.pi/agent/skills" && ! -e "$legacy/.omp/agent/skills" && ! -e "$old_store" ]] || fail 'legacy duplicate skills remain'
cmp "$fixture/fallback-skills/example/demo/SKILL.md" "$legacy/.claude/skills/demo/SKILL.md" || fail 'compatibility link not migrated'
pass 'legacy skill aliases migrate to one shared copy without native duplicates'

# Shared skills reach Claude; an agent's own skills stay where they are.
mixed="$work/mixed"
mkdir -p "$mixed/.agents/skills/byhand" "$mixed/.agents/skills/synced/account" "$mixed/.codex/skills/codexonly"
printf 'by hand\n' >"$mixed/.agents/skills/byhand/SKILL.md"
mkdir -p "$mixed/.claude"
ln -s "$mixed/.agents/skills" "$mixed/.claude/skills"
HOME="$mixed" "$ROOT/dotfiles/local-bin/sync-skills" >/dev/null
[[ -d "$mixed/.claude/skills" && ! -L "$mixed/.claude/skills" ]] || fail 'Claude did not get its own folder back'
[[ -d "$mixed/.claude/skills/synced/account" && ! -e "$mixed/.agents/skills/synced" ]] || fail 'synced account skills still shared'
[[ "$(cat "$mixed/.claude/skills/byhand/SKILL.md")" == 'by hand' ]] || fail 'hand-added skill not linked'
mkdir -p "$mixed/.claude/skills/claudeonly"
rm -r "$mixed/.agents/skills/byhand"
HOME="$mixed" "$ROOT/dotfiles/local-bin/sync-skills" >/dev/null
[[ ! -L "$mixed/.claude/skills/byhand" && -d "$mixed/.claude/skills/claudeonly" && ! -e "$mixed/.agents/skills/claudeonly" ]] || fail 'removal or Claude-only skill mishandled'
[[ -d "$mixed/.codex/skills/codexonly" ]] || fail 'Codex-only skill moved'
pass 'shared skills reach Claude and agent-only skills stay put'
